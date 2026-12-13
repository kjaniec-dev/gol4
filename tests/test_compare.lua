-- F-02 regression suite: the comparator must never report a parity PASS from
-- incomplete evidence. The first test reproduces the original false-positive
-- (one matching sample out of 60 frames used to PASS).
local T = require("tests.lib")
local trace = require("tools.lib.trace")
local imp = require("tools.lib.import")
local compare = require("tools.lib.compare")

local SC = {
  name = "compare-fixture",
  seed = 1,
  players = 1,
  ticks = 60,
  events = { { tick = 1, player = 1, mask = 8 } }, -- hold right
}

local function gol4(ticks)
  local sc = { name = SC.name, seed = SC.seed, players = SC.players, ticks = ticks, events = SC.events }
  return trace.capture(sc)
end

-- Reference frames 0..n-1 at exact 60 fps: frame f aligns to tick f+1. The
-- synthetic reference is derived from the G3 walk-right trace (fixed-point,
-- scale=1) so these comparator-logic tests stay robust to movement tuning.
-- Regenerated for G3: the G2 placeholder was a flat 1 px/tick; G3 walk ramps.
local _, BASE_R = gol4(60)
local function ref_records(n)
  local rows = {}
  for f = 0, n - 1 do
    local st = BASE_R[f + 1].state
    rows[#rows + 1] = { frame = f, state = { p1_x = st.p1_x, p1_y = st.p1_y } }
  end
  return rows
end

local function ref_header(rows, scenario)
  return imp.build_reference_header({
    rom_revision = "SYNTHETIC-FIXTURE", emulator = "synthetic", fps = "60",
    scenario = scenario or SC.name, evidence_class = "ESTIMATED",
  }, { "p1_x", "p1_y" }, #rows, "synthetic")
end

local function run(ref_rows, gh, gr, opts)
  opts = opts or {}
  opts.vars = opts.vars or { "p1_x", "p1_y" }
  opts.scale = opts.scale or 1 -- fixtures are fixed-point (G3 regeneration)
  return compare.run(ref_header(ref_rows), ref_rows, gh, gr, opts)
end

return {
  { name = "compare: REGRESSION sparse coverage must not PASS (F-02)", fn = function()
    local gh, gr = gol4(60)
    local sparse = { { frame = 30, state = { p1_x = BASE_R[31].state.p1_x, p1_y = BASE_R[31].state.p1_y } } }
    local report = run(sparse, gh, gr)
    T.ok(not report.pass, "one matching sample out of 60 frames must not PASS")
    T.eq(report.missing_frames, 59)
    T.eq(report.vars.p1_x.compared, 1)
    T.eq(report.vars.p1_x.expected, 60)
    T.ok(report.vars.p1_x.coverage < 0.02)
  end },
  { name = "compare: full-coverage matching traces still PASS", fn = function()
    local gh, gr = gol4(60)
    local report = run(ref_records(60), gh, gr)
    T.ok(report.pass)
    T.eq(report.missing_frames, 0)
    T.eq(report.vars.p1_x.compared, 60)
    T.eq(report.vars.p1_x.coverage, 1)
    T.eq(report.vars.p1_x.max_abs_diff, 0)
  end },
  { name = "compare: truncated GOL4 trace fails with missing-frame report", fn = function()
    local gh, gr = gol4(30)
    local report = run(ref_records(60), gh, gr)
    T.ok(not report.pass)
    T.eq(report.missing_frames, 30)
    T.eq(report.aligned_frames, 30)
  end },
  { name = "compare: missing reference state values fail and are reported", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    rows[11].state.p1_y = nil -- frame 10 lacks p1_y
    local report = run(rows, gh, gr)
    T.ok(not report.pass)
    T.eq(report.vars.p1_y.missing_values_ref, 1)
    T.eq(report.vars.p1_y.compared, 59)
    T.ok(not report.vars.p1_y.pass)
    T.ok(report.vars.p1_x.pass, "fully covered variable still passes individually")
  end },
  { name = "compare: missing GOL4 state values fail and are reported", fn = function()
    local gh, gr = gol4(60)
    gr[20].state.p1_x = nil
    local report = run(ref_records(60), gh, gr)
    T.ok(not report.pass)
    T.eq(report.vars.p1_x.missing_values_gol4, 1)
  end },
  { name = "compare: duplicate reference frames are rejected", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    rows[10].frame = rows[9].frame
    T.throws(function() run(rows, gh, gr) end)
  end },
  { name = "compare: duplicate GOL4 ticks are rejected", fn = function()
    local gh, gr = gol4(60)
    gr[10].tick = gr[9].tick
    T.throws(function() run(ref_records(60), gh, gr) end)
  end },
  { name = "compare: invalid frame/tick indices are rejected", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    rows[5].frame = -1
    T.throws(function() run(rows, gh, gr) end)
    rows[5].frame = 4.5
    T.throws(function() run(rows, gh, gr) end)
    local gh2, gr2 = gol4(60)
    gr2[5].tick = 0
    T.throws(function() run(ref_records(60), gh2, gr2) end)
  end },
  { name = "compare: out-of-order or gapped reference frames are rejected", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    rows[3], rows[4] = rows[4], rows[3]
    T.throws(function() run(rows, gh, gr) end)
    local gapped = ref_records(60)
    table.remove(gapped, 30) -- interior hole in the declared interval
    T.throws(function() run(gapped, gh, gr) end)
  end },
  { name = "compare: invalid tolerance/scale/timebase are rejected", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    T.throws(function() run(rows, gh, gr, { tolerance = -1 }) end)
    T.throws(function() run(rows, gh, gr, { tolerance = "abc" }) end)
    T.throws(function() run(rows, gh, gr, { scale = 0 }) end)
    T.throws(function() run(rows, gh, gr, { scale = -256 }) end)
    gh.tick_hz = 0
    T.throws(function() run(rows, gh, gr) end)
  end },
  { name = "compare: mismatched scenarios require an explicit documented mapping", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    local hdr = ref_header(rows, "some-other-scenario")
    T.throws(function()
      compare.run(hdr, rows, gh, gr, { vars = { "p1_x", "p1_y" } })
    end)
    local report = compare.run(hdr, rows, gh, gr, {
      vars = { "p1_x", "p1_y" },
      scale = 1,
      scenario_mapping = "owner note: 'some-other-scenario' is the same walk-right protocol as compare-fixture",
    })
    T.ok(report.pass)
    T.ok(report.scenario_mapping ~= nil)
  end },
  { name = "compare: undeclared comparison variables are rejected", fn = function()
    local gh, gr = gol4(60)
    T.throws(function()
      run(ref_records(60), gh, gr, { vars = { "p9_x" } })
    end)
  end },
  { name = "compare: input-only reference traces are rejected clearly", fn = function()
    local gh, gr = gol4(60)
    local rows = {}
    for f = 0, 59 do rows[#rows + 1] = { frame = f, inputs = { 8 } } end
    local ok, err = pcall(run, rows, gh, gr)
    T.ok(not ok)
    T.ok(tostring(err):find("state", 1, true), "error should mention missing state: " .. tostring(err))
  end },
  { name = "compare: explicit partial mode never qualifies as a parity PASS", fn = function()
    local gh, gr = gol4(60)
    local sparse = { { frame = 30, state = { p1_x = BASE_R[31].state.p1_x, p1_y = BASE_R[31].state.p1_y } } }
    local report = run(sparse, gh, gr, { allow_partial = true })
    T.ok(not report.pass, "partial comparison must not be a parity PASS")
    T.eq(report.partial, true)
    T.eq(report.within_tolerance_on_compared, true)
    T.eq(report.missing_frames, 59)
  end },
  { name = "compare: divergence detection preserved under full coverage", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    for _, r in ipairs(rows) do r.state.p1_x = r.state.p1_x + 1 end
    local strict = run(rows, gh, gr, { tolerance = 0 })
    T.ok(not strict.pass)
    T.eq(strict.vars.p1_x.first_divergence, 0)
    local loose = run(rows, gh, gr, { tolerance = 1 })
    T.ok(loose.pass)
  end },
  -- F-02b: comparator integrity -------------------------------------------
  { name = "compare: REGRESSION declared 60 records but only 10 present must not PASS (F-02b)", fn = function()
    local gh, gr = gol4(60) -- gh.ticks declares 60
    local rows = ref_records(10) -- the same 10 matching records on both sides
    local hdr = imp.build_reference_header({
      rom_revision = "SYNTHETIC-FIXTURE", emulator = "synthetic", fps = "60",
      scenario = SC.name, evidence_class = "ESTIMATED",
    }, { "p1_x", "p1_y" }, 60, "synthetic") -- declares 60 frames
    local short = {}
    for t = 1, 10 do short[t] = gr[t] end
    local ok, err = pcall(compare.run, hdr, rows, gh, short, { vars = { "p1_x", "p1_y" } })
    T.ok(not ok, "truncated traces with inflated declared counts must be rejected, never PASS")
    T.ok(tostring(err):find("declares", 1, true),
      "error should name the declared-count mismatch: " .. tostring(err))
  end },
  { name = "compare: one-sided declared-count mismatch is rejected (F-02b)", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    local hdr = ref_header(rows)
    hdr.frames = 61 -- reference lies about its record count
    T.throws(function()
      compare.run(hdr, rows, gh, gr, { vars = { "p1_x", "p1_y" } })
    end)
    local gh2, gr2 = gol4(60)
    gh2.ticks = 59 -- GOL4 lies about its record count
    T.throws(function() run(rows, gh2, gr2) end)
  end },
  { name = "compare: invalid declared counts are rejected (F-02b)", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    local nan, inf = 0 / 0, math.huge
    for _, bad in ipairs({ 60.5, -1, nan, inf, "60" }) do
      local hdr = ref_header(rows)
      hdr.frames = bad
      T.throws(function()
        compare.run(hdr, rows, gh, gr, { vars = { "p1_x", "p1_y" } })
      end)
      local gh2, gr2 = gol4(60)
      gh2.ticks = bad
      T.throws(function() run(rows, gh2, gr2) end)
    end
  end },
  { name = "compare: non-finite tolerance/scale are rejected (F-02b)", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    local nan, inf = 0 / 0, math.huge
    for _, bad in ipairs({ nan, inf, -inf }) do
      T.throws(function() run(rows, gh, gr, { tolerance = bad }) end)
      T.throws(function() run(rows, gh, gr, { scale = bad }) end)
    end
  end },
  { name = "compare: non-finite timebase values are rejected (F-02b)", fn = function()
    local gh, gr = gol4(60)
    local rows = ref_records(60)
    local nan, inf = 0 / 0, math.huge
    for _, bad in ipairs({ nan, inf, -inf }) do
      gh.tick_hz = bad
      T.throws(function() run(rows, gh, gr) end)
    end
    gh.tick_hz = 60
    local hdr = ref_header(rows)
    for _, bad in ipairs({ nan, inf, -inf }) do
      hdr.source.fps.num = bad
      T.throws(function()
        compare.run(hdr, rows, gh, gr, { vars = { "p1_x", "p1_y" } })
      end)
      hdr.source.fps.num = 60
      hdr.source.fps.den = bad
      T.throws(function()
        compare.run(hdr, rows, gh, gr, { vars = { "p1_x", "p1_y" } })
      end)
      hdr.source.fps.den = 1
    end
    rows[5].frame = inf
    T.throws(function() run(rows, gh, gr) end)
    rows[5].frame = 4
    gr[5].tick = inf
    T.throws(function() run(rows, gh, gr) end)
    gr[5].tick = 5
    T.throws(function() run(rows, gh, gr, { interval = { first = 0, last = inf } }) end)
    T.throws(function() run(rows, gh, gr, { interval = { first = nan, last = 59 } }) end)
  end },
  { name = "compare: REGRESSION non-finite state samples must not PASS (F-02b)", fn = function()
    local gh, gr = gol4(60)
    local nan, inf = 0 / 0, math.huge
    -- A NaN diff never exceeds tolerance: without validation this used to PASS.
    local rows = ref_records(60)
    rows[31].state.p1_x = nan
    T.throws(function() run(rows, gh, gr) end)
    rows[31].state.p1_x = inf
    T.throws(function() run(rows, gh, gr) end)
    rows[31].state.p1_x = -inf
    T.throws(function() run(rows, gh, gr) end)
    rows[31].state.p1_x = "95" -- non-numeric samples are rejected too
    T.throws(function() run(rows, gh, gr) end)
    local rows2 = ref_records(60)
    gr[31].state.p1_x = nan
    T.throws(function() run(rows2, gh, gr) end)
    gr[31].state.p1_x = inf
    T.throws(function() run(rows2, gh, gr) end)
    gr[31].state.p1_x = -inf
    T.throws(function() run(rows2, gh, gr) end)
  end },
}
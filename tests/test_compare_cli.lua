-- F-02b CLI regression: tools/compare.lua must reject invalid explicit
-- --tolerance/--scale arguments instead of silently falling back to defaults,
-- and must refuse traces whose declared record counts do not match their
-- contents. Assertions are on the combined stdout/stderr text: an invalid
-- invocation must print an error and must never print COMPARE PASS.
-- (Output text is checked rather than exit-status encoding, which differs
-- between POSIX wait statuses and Windows exit codes.)
local T = require("tests.lib")
local trace = require("tools.lib.trace")
local imp = require("tools.lib.import")

local TMP = "build/test_tmp"

local SC = {
  name = "compare-cli-fixture",
  seed = 1,
  players = 1,
  ticks = 60,
  events = { { tick = 1, player = 1, mask = 8 } }, -- hold right
}

-- Synthetic fixtures: 60 matching records derived from the G3 walk-right trace
-- (fixed-point, scale=1), plus truncated variants whose headers still declare 60.
T.mkdir_p(TMP)
local gh, gr = trace.capture(SC)
trace.write_jsonl(TMP .. "/cli_gol4.jsonl", gh, gr)
local rows = {}
for f = 0, 59 do
  local st = gr[f + 1].state
  rows[#rows + 1] = { frame = f, state = { p1_x = st.p1_x, p1_y = st.p1_y } }
end
local function ref_header(nframes)
  return imp.build_reference_header({
    rom_revision = "SYNTHETIC-FIXTURE", emulator = "synthetic", fps = "60",
    scenario = SC.name, evidence_class = "ESTIMATED",
  }, { "p1_x", "p1_y" }, nframes, "synthetic")
end
trace.write_jsonl(TMP .. "/cli_ref.jsonl", ref_header(60), rows)
local short_rows = {}
for i = 1, 10 do short_rows[i] = rows[i] end
trace.write_jsonl(TMP .. "/cli_ref_short.jsonl", ref_header(60), short_rows)
local short_ticks = {}
for t = 1, 10 do short_ticks[t] = gr[t] end
trace.write_jsonl(TMP .. "/cli_gol4_short.jsonl", gh, short_ticks)

local BASE = "--ref " .. TMP .. "/cli_ref.jsonl --gol4 " .. TMP .. "/cli_gol4.jsonl --vars p1_x,p1_y"

-- 2>&1 merges stderr into stdout on both POSIX sh and Windows cmd.exe
-- (LuaJIT's io.popen uses cmd.exe on Windows).
local function run_cli(args)
  local p = assert(io.popen("luajit tools/compare.lua " .. args .. " 2>&1"))
  local out = p:read("*a")
  p:close()
  return out
end

local function assert_rejected(out, context)
  T.ok(out:find("error:", 1, true), context .. ": expected an error, got: " .. out)
  T.ok(not out:find("COMPARE PASS", 1, true), context .. ": must not PASS, got: " .. out)
end

return {
  { name = "cli: valid comparison still PASSes (control)", fn = function()
    local out = run_cli(BASE .. " --tolerance 0 --scale 1")
    T.ok(out:find("COMPARE PASS", 1, true), "control comparison must PASS, got: " .. out)
  end },
  { name = "cli: REGRESSION invalid --tolerance is rejected, never defaulted (F-02b)", fn = function()
    for _, bad in ipairs({ "abc", "nan", "inf", "-inf", "1e999", "-1" }) do
      assert_rejected(run_cli(BASE .. " --tolerance " .. bad), "--tolerance " .. bad)
    end
  end },
  { name = "cli: --tolerance without a value is rejected (F-02b)", fn = function()
    assert_rejected(run_cli(BASE .. " --tolerance"), "--tolerance (no value)")
  end },
  { name = "cli: REGRESSION invalid --scale is rejected, never defaulted (F-02b)", fn = function()
    for _, bad in ipairs({ "abc", "nan", "inf", "1e999", "0", "-256" }) do
      assert_rejected(run_cli(BASE .. " --scale " .. bad), "--scale " .. bad)
    end
  end },
  { name = "cli: --scale without a value is rejected (F-02b)", fn = function()
    assert_rejected(run_cli(BASE .. " --scale"), "--scale (no value)")
  end },
  { name = "cli: REGRESSION declared 60 records but only 10 present must not PASS (F-02b)", fn = function()
    local ref_short = "--ref " .. TMP .. "/cli_ref_short.jsonl"
    local gol4_short = "--gol4 " .. TMP .. "/cli_gol4_short.jsonl"
    local gol4_full = "--gol4 " .. TMP .. "/cli_gol4.jsonl"
    local ref_full = "--ref " .. TMP .. "/cli_ref.jsonl"
    local vars = " --vars p1_x,p1_y"
    assert_rejected(run_cli(ref_short .. " " .. gol4_full .. vars), "ref declares 60, contains 10")
    assert_rejected(run_cli(ref_full .. " " .. gol4_short .. vars), "gol4 declares 60, contains 10")
    assert_rejected(run_cli(ref_short .. " " .. gol4_short .. vars), "both declare 60, contain 10")
  end },
}

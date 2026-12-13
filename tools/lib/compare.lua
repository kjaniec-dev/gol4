-- Compare a normalized reference trace against a GOL4 trace.
-- Offline tooling: floats are allowed here (reports only); the simulation
-- itself remains integer/fixed-point.
--
-- Alignment: reference frame f -> GOL4 tick via the reference's rational fps
-- (tools/lib/trace.align_tick). GOL4 state values are Q8.8 fixed point and
-- are converted to reference units by dividing by `scale` (default 256).
--
-- Evidence contract (F-02): a parity PASS requires COMPLETE coverage of the
-- declared comparison interval. By default the interval spans BOTH traces
-- (the reference frame span union the frame span implied by the full GOL4
-- tick capture), so sparse or truncated evidence can never PASS. An explicit
-- opts.interval {first, last} (reference frames) may narrow it deliberately.
-- Every frame in the interval must exist in the reference, align to an
-- existing GOL4 tick, and carry values for every requested variable on both
-- sides. Duplicate/invalid/out-of-order indices and interior gaps are
-- rejected; missing coverage is reported. Partial comparison must be
-- explicitly requested (allow_partial) and can never be a parity PASS.

local trace = require("tools.lib.trace")

local compare = {}

local function fail(msg)
  error("compare: " .. msg, 2)
end

local function validate_indices(records, key, min_value, label)
  if #records == 0 then
    fail(label .. " trace has no records")
  end
  local prev
  for i, r in ipairs(records) do
    local idx = r[key]
    if type(idx) ~= "number" or idx ~= math.floor(idx) or idx < min_value then
      fail(string.format("%s record %d has invalid %s: %s", label, i, key, tostring(idx)))
    end
    if prev and idx <= prev then
      fail(string.format("%s records have duplicate/out-of-order %s at record %d (%s after %s)",
        label, key, i, tostring(idx), tostring(prev)))
    end
    prev = idx
  end
end

local function contains(list, v)
  for _, x in ipairs(list) do
    if x == v then return true end
  end
  return false
end

-- Largest reference frame f with align_tick(f, ...) <= n (exact integers).
local function last_frame_for_ticks(n, fps_num, fps_den, tick_hz)
  return math.ceil((2 * n - 1) * fps_num / (2 * tick_hz * fps_den)) - 1
end

function compare.run(ref_header, ref_records, gol4_header, gol4_records, opts)
  local ok, err = trace.validate_reference(ref_header)
  if not ok then
    fail("refusing reference trace without evidence metadata: " .. tostring(err))
  end
  if gol4_header.format ~= trace.FORMAT or gol4_header.version ~= trace.VERSION
    or gol4_header.kind ~= "gol4" then
    fail("second trace must be a valid GOL4 trace")
  end
  opts = opts or {}
  local vars = opts.vars
  if type(vars) ~= "table" or #vars == 0 then
    fail("specify at least one variable to compare")
  end
  local tolerance = opts.tolerance == nil and 0 or opts.tolerance
  local scale = opts.scale == nil and 256 or opts.scale
  if type(tolerance) ~= "number" or tolerance < 0 then
    fail("tolerance must be a number >= 0")
  end
  if type(scale) ~= "number" or scale <= 0 then
    fail("scale must be a number > 0")
  end
  local tick_hz = gol4_header.tick_hz
  if type(tick_hz) ~= "number" or tick_hz ~= math.floor(tick_hz) or tick_hz <= 0 then
    fail("GOL4 trace has invalid tick_hz")
  end

  -- Scenario compatibility: identical names, or an explicit documented mapping.
  local scenario_mapping
  if ref_header.source.scenario ~= gol4_header.scenario then
    if type(opts.scenario_mapping) ~= "string" or #opts.scenario_mapping == 0 then
      fail(string.format(
        "scenario mismatch: reference '%s' vs GOL4 '%s'; provide an explicit documented scenario_mapping",
        tostring(ref_header.source.scenario), tostring(gol4_header.scenario)))
    end
    scenario_mapping = opts.scenario_mapping
  end

  validate_indices(ref_records, "frame", 0, "reference")
  validate_indices(gol4_records, "tick", 1, "GOL4")

  -- Traces must be internally contiguous (no interior holes).
  local ref_first, ref_last = ref_records[1].frame, ref_records[#ref_records].frame
  if ref_last - ref_first + 1 ~= #ref_records then
    fail("reference frames are not contiguous (interior gaps)")
  end
  local n_ticks = #gol4_records
  if gol4_records[1].tick ~= 1 or gol4_records[n_ticks].tick ~= n_ticks then
    fail("GOL4 ticks must be exactly 1..N (capture is incomplete or reordered)")
  end

  -- Declared comparison interval (reference frames).
  local fps = ref_header.source.fps
  local first, last
  if opts.interval ~= nil then
    if type(opts.interval) ~= "table" or type(opts.interval.first) ~= "number"
      or type(opts.interval.last) ~= "number"
      or opts.interval.first ~= math.floor(opts.interval.first)
      or opts.interval.last ~= math.floor(opts.interval.last)
      or opts.interval.first < 0 or opts.interval.last < opts.interval.first then
      fail("interval must be {first >= 0, last >= first} in reference frames")
    end
    first, last = opts.interval.first, opts.interval.last
    if ref_first < first or ref_last > last then
      fail("reference frames lie outside the declared interval")
    end
  else
    -- Default: union of the reference span and the span implied by the full
    -- GOL4 capture. Sparse reference data cannot shrink the requirement.
    first = math.min(ref_first, 0)
    last = math.max(ref_last, last_frame_for_ticks(n_ticks, fps.num, fps.den, tick_hz))
  end
  local expected = last - first + 1

  -- Required variables must be declared and actually present in the reference.
  if type(ref_header.vars) == "table" and #ref_header.vars > 0 then
    for _, v in ipairs(vars) do
      if not contains(ref_header.vars, v) then
        fail("variable '" .. v .. "' is not declared in the reference trace")
      end
    end
  end
  for _, v in ipairs(vars) do
    local found = false
    for _, r in ipairs(ref_records) do
      if type(r.state) == "table" and r.state[v] ~= nil then
        found = true
        break
      end
    end
    if not found then
      fail("variable '" .. v .. "' has no state values in the reference trace "
        .. "(input-only fm2 import? state comparison needs a RAM-watch CSV)")
    end
  end

  local by_tick = {}
  for _, r in ipairs(gol4_records) do
    if type(r.state) ~= "table" then
      fail("GOL4 record tick " .. tostring(r.tick) .. " has no state")
    end
    by_tick[r.tick] = r
  end

  local stats = {}
  for _, v in ipairs(vars) do
    stats[v] = {
      compared = 0, sum_diff = 0, max_abs_diff = 0, first_divergence = nil,
      missing_values_ref = 0, missing_values_gol4 = 0,
    }
  end

  local aligned, unaligned = 0, 0
  for _, r in ipairs(ref_records) do
    if type(r.state) ~= "table" then
      fail("reference frame " .. tostring(r.frame) .. " has no state values "
        .. "(input-only fm2 import? state comparison needs a RAM-watch CSV)")
    end
    local tick = trace.align_tick(r.frame, fps.num, fps.den, tick_hz)
    local g = by_tick[tick]
    if not g then
      unaligned = unaligned + 1
    else
      aligned = aligned + 1
      for _, v in ipairs(vars) do
        local st = stats[v]
        local rv, gv = r.state[v], g.state[v]
        if rv == nil then
          st.missing_values_ref = st.missing_values_ref + 1
        elseif gv == nil then
          st.missing_values_gol4 = st.missing_values_gol4 + 1
        else
          local diff = math.abs(gv / scale - rv)
          st.compared = st.compared + 1
          st.sum_diff = st.sum_diff + diff
          if diff > st.max_abs_diff then
            st.max_abs_diff = diff
          end
          if diff > tolerance and st.first_divergence == nil then
            st.first_divergence = r.frame
          end
        end
      end
    end
  end

  -- Frames required by the interval but absent from the reference trace,
  -- plus present reference frames with no GOL4 counterpart.
  local missing_frames = (expected - #ref_records) + unaligned

  local report_vars = {}
  local all_complete = missing_frames == 0
  local no_divergence = true
  for _, v in ipairs(vars) do
    local st = stats[v]
    local complete = st.compared == expected
      and st.missing_values_ref == 0 and st.missing_values_gol4 == 0
    local vpass = complete and st.first_divergence == nil
    if not complete then all_complete = false end
    if st.first_divergence ~= nil then no_divergence = false end
    report_vars[v] = {
      compared = st.compared,
      expected = expected,
      coverage = st.compared / expected,
      missing_values_ref = st.missing_values_ref,
      missing_values_gol4 = st.missing_values_gol4,
      max_abs_diff = st.max_abs_diff,
      mean_abs_diff = st.compared > 0 and (st.sum_diff / st.compared) or 0,
      first_divergence = st.first_divergence,
      pass = vpass,
    }
  end

  local partial = opts.allow_partial == true and not all_complete
  return {
    -- A parity PASS requires complete coverage AND no divergence.
    pass = all_complete and no_divergence,
    partial = partial,
    within_tolerance_on_compared = no_divergence,
    mode = partial and "partial" or "strict",
    aligned_frames = aligned,
    missing_frames = missing_frames,
    reference_frames = #ref_records,
    interval = { first = first, last = last },
    tolerance = tolerance,
    scale = scale,
    scenario_mapping = scenario_mapping,
    vars = report_vars,
  }
end

return compare
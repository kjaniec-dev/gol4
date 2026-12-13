-- Compare a normalized reference trace against a GOL4 trace.
-- Offline tooling: floats are allowed here (reports only); the simulation
-- itself remains integer/fixed-point.
--
-- Alignment: reference frame f -> GOL4 tick via the reference's rational fps
-- (tools/lib/trace.align_tick). GOL4 state values are Q8.8 fixed point and
-- are converted to reference units by dividing by `scale` (default 256).

local trace = require("tools.lib.trace")

local compare = {}

function compare.run(ref_header, ref_records, gol4_header, gol4_records, opts)
  local ok, err = trace.validate_reference(ref_header)
  assert(ok, "refusing reference trace without evidence metadata: " .. tostring(err))
  assert(gol4_header.kind == "gol4", "second trace must be a GOL4 trace")
  opts = opts or {}
  local vars = opts.vars
  assert(type(vars) == "table" and #vars > 0, "specify at least one variable to compare")
  local tolerance = opts.tolerance or 0
  local scale = opts.scale or 256

  local by_tick = {}
  for _, r in ipairs(gol4_records) do
    by_tick[r.tick] = r
  end

  local fps = ref_header.source.fps
  local stats = {}
  for _, v in ipairs(vars) do
    stats[v] = { compared = 0, sum_diff = 0, max_abs_diff = 0, first_divergence = nil }
  end

  local aligned = 0
  for _, r in ipairs(ref_records) do
    local tick = trace.align_tick(r.frame, fps.num, fps.den, gol4_header.tick_hz or 60)
    local g = by_tick[tick]
    if g then
      aligned = aligned + 1
      for _, v in ipairs(vars) do
        local rv, gv = r.state[v], g.state[v]
        if rv ~= nil and gv ~= nil then
          local st = stats[v]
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

  local pass = aligned > 0
  local report_vars = {}
  for _, v in ipairs(vars) do
    local st = stats[v]
    local vpass = st.compared > 0 and st.first_divergence == nil
    if not vpass then pass = false end
    report_vars[v] = {
      compared = st.compared,
      max_abs_diff = st.max_abs_diff,
      mean_abs_diff = st.compared > 0 and (st.sum_diff / st.compared) or 0,
      first_divergence = st.first_divergence,
      pass = vpass,
    }
  end

  return {
    pass = pass,
    aligned_frames = aligned,
    reference_frames = #ref_records,
    tolerance = tolerance,
    scale = scale,
    vars = report_vars,
  }
end

return compare
#!/usr/bin/env luajit
-- Compare a reference trace against a GOL4 trace with explicit timebase
-- alignment and per-variable tolerance. Exit 0 = within tolerance.
--
-- Usage:
--   luajit tools/compare.lua --ref build/reference.jsonl \
--     --gol4 build/gol4_trace.jsonl --vars p1_x,p1_y \
--     [--tolerance 0] [--scale 256] [--report build/report.json] \
--     [--scenario-mapping "<documented correspondence>"] [--allow-partial]
--
-- A PASS requires complete coverage of the declared interval (see
-- tools/lib/compare.lua). --allow-partial explicitly permits incomplete
-- coverage and can never report a parity PASS.
package.path = "./?.lua;./?/init.lua;" .. package.path

local cli = require("tools.lib.cli")
local trace = require("tools.lib.trace")
local compare = require("tools.lib.compare")
local json = require("tools.lib.json")

local a = cli.parse(arg)
if not a.ref or not a.gol4 then cli.die("--ref and --gol4 are required") end
if not a.vars then cli.die("--vars v1,v2,... is required") end

local rh, rr = trace.read_jsonl(a.ref)
local gh, gr = trace.read_jsonl(a.gol4)

local vars = {}
for v in a.vars:gmatch("[^,]+") do
  vars[#vars + 1] = v:match("^%s*(.-)%s*$")
end

local ok, report = pcall(compare.run, rh, rr, gh, gr, {
  vars = vars,
  tolerance = tonumber(a.tolerance or "0"),
  scale = tonumber(a.scale or "256"),
  allow_partial = a["allow-partial"] == true,
  scenario_mapping = a["scenario-mapping"],
})
if not ok then cli.die(tostring(report)) end

if a.report then
  cli.write_file(a.report, json.encode(report) .. "\n")
end
print(string.format("mode=%s aligned %d/%d reference frames; interval [%d,%d]; missing=%d; tolerance=%g scale=%g",
  report.mode, report.aligned_frames, report.reference_frames,
  report.interval.first, report.interval.last, report.missing_frames,
  report.tolerance, report.scale))
for _, v in ipairs(vars) do
  local s = report.vars[v]
  print(string.format(
    "  %s: compared=%d/%d coverage=%.3f missing_ref=%d missing_gol4=%d max_diff=%g mean_diff=%g first_divergence=%s %s",
    v, s.compared, s.expected, s.coverage, s.missing_values_ref, s.missing_values_gol4,
    s.max_abs_diff, s.mean_abs_diff, tostring(s.first_divergence), s.pass and "PASS" or "FAIL"))
end
if report.partial then
  print("PARTIAL COMPARISON (explicitly requested) — NOT a parity PASS")
end
print(report.pass and "COMPARE PASS" or "COMPARE FAIL")
os.exit(report.pass and 0 or 1)
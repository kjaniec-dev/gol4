#!/usr/bin/env luajit
-- Headless G5 match simulator / report. Runs full matches across seeds and prints
-- termination, result, score and goal-event integrity. Offline evidence tooling;
-- the sim never requires tools. Usage: luajit tools/match_sim.lua [seeds...]
package.path = "./?.lua;./?/init.lua;" .. package.path

local sim = require("src.sim.sim")
local md = require("src.data.match")

local seeds = {}
for _, a in ipairs(arg or {}) do seeds[#seeds + 1] = tonumber(a) end
if #seeds == 0 then seeds = { 1, 2, 3, 4, 5, 6, 7, 8 } end

local all_ok = true
for _, seed in ipairs(seeds) do
  local w = sim.new({ match = true, seed = seed })
  local goals, entries, prev = 0, 0, w.match.phase
  local first_goal = 0
  local finished = false
  for _ = 1, 20000 do
    sim.step(w, { 0 })
    local m = w.match
    if m.phase == md.PHASE.GOAL and prev ~= md.PHASE.GOAL then entries = entries + 1 end
    prev = m.phase
    local total = m.score[1] + m.score[2]
    if total > goals then
      if first_goal == 0 then first_goal = w.tick end
      goals = total
    end
    if m.phase == md.PHASE.FULLTIME then finished = true break end
  end
  local m = w.match
  local ok = finished and goals == entries and m.result >= 1 and m.result <= 3
  all_ok = all_ok and ok
  local res = ({ "WIN", "LOSE", "DRAW" })[m.result] or "?"
  print(string.format(
    "seed=%-3d ticks=%-6d score=%2d-%-2d result=%-4s goals=%-2d events=%-2d first=%-5d %s",
    seed, w.tick, m.score[1], m.score[2], res, goals, entries, first_goal,
    ok and "OK" or "FAIL"))
end
print(all_ok and "ALL MATCHES TERMINATE CLEANLY" or "SOAK FAILURE")
os.exit(all_ok and 0 or 1)

#!/usr/bin/env luajit
-- FAST-baseline equivalence trace (slow-arcade spike; tooling only). Plays full
-- matches and prints a rolling hash over EVERY tick's canonical state, with the
-- v14 additions stripped and the header normalized, so the rescue candidate
-- (8d9cd07, state v13) and this tree's FAST + AUTO can be compared exactly:
--
--   GOL4_ROOT=<8d9cd07 checkout> luajit tools/fast_trace.lua > a
--   luajit tools/fast_trace.lua > b && cmp a b
local root = os.getenv("GOL4_ROOT") or "."
package.path = root .. "/?.lua;" .. package.path
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local P = require("tools.lib.pilot")

local function canon(w)
  local s = state.serialize(w)
  s = s:gsub("^gol4%-state%-v%d+\n", "")
  return (s:gsub("m%.profile=[^\n]*\n", ""):gsub("m%.control=[^\n]*\n", "")
    :gsub("p%d+%.burst=[^\n]*\n", "")
    :gsub("m%.cmd=[^\n]*\n", ""):gsub("m%.cmd_tick=[^\n]*\n", ""))
end

local seeds = tonumber(arg and arg[1]) or 4
for seed = 1, seeds do
  for _, policy in ipairs({ "pilot", "random", "idle" }) do
    local w = sim.new({ match = true, seed = seed })
    local ap, r, mask = P.new_pilot(), seed * 7919, 0
    local roll = 0
    for t = 1, 19000 do
      if policy == "pilot" then
        mask = P.pilot(ap, w)
      elseif policy == "random" then
        if t % 7 == 0 then
          r = (r * 16807) % 2147483647
          mask = math.floor(r / 64) % 64 -- direction + A + B bits, no START
        end
      end
      sim.step(w, { mask })
      roll = (roll * 31 + state.hash32(canon(w))) % 4294967296
      if w.match.phase == 5 then break end
    end
    print(string.format("seed=%d %-6s tick=%d score=%d-%d trace=%08x",
      seed, policy, w.tick, w.match.score[1], w.match.score[2], roll))
  end
end

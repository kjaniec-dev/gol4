-- G5 set-piece replay: the human captain dribbles DOWN from the kickoff toward
-- the near touchline and plays a pass into empty space over it, producing a
-- THROW-IN (restart kind 2) awarded to the opposing team, which then resolves
-- back to live play. Demonstrates the G4 out-of-play contract consumed exactly
-- once by the G5 rules. Asserted in tests/test_match_play.lua.
--
-- G5 rescue re-author: passes now go to the teammate the held direction points
-- at, so the original "press DOWN+A at the kickoff" found a teammate below the
-- captain instead of rolling out. Dribbling to the touchline first leaves no
-- teammate in the DOWN cone, so the pass goes into space and out of play.
local input = require("src.sim.input")
local D = input.mask({ "down" })
local DA = input.mask({ "down", "a" })
return {
  name = "g5-setpieces",
  match = true,
  seed = 1,
  players = 1,
  ticks = 300,
  events = {
    { tick = 61, player = 1, mask = D },   -- dribble toward the near touchline
    { tick = 110, player = 1, mask = DA }, -- pass into space over the touchline
    { tick = 111, player = 1, mask = D },
    { tick = 240, player = 1, mask = 0 },
  },
}

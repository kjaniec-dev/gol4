-- G5 set-piece replay: the human passes the ball out over the near touchline,
-- producing a THROW-IN (restart kind 2) awarded to the opposing team, which then
-- resolves back to live play. Demonstrates the G4 out-of-play contract consumed
-- exactly once by the G5 rules. Asserted in tests/test_match.lua.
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
    { tick = 61, player = 1, mask = DA }, -- pass out over the near touchline
    { tick = 62, player = 1, mask = D },
    { tick = 200, player = 1, mask = 0 },
  },
}

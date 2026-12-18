-- G5 match gameplay GIF scenario: kickoff -> hustle dribble -> shot -> GOAL! ->
-- conceding-team kickoff. Captured frame-by-frame by `love . --g5gif` (main.lua)
-- and assembled by tools/make_evidence_g5.py. Render-side evidence only.
local input = require("src.sim.input")
local R = input.mask({ "right" })
local RB = input.mask({ "right", "b" })
return {
  name = "g5-gameplay",
  match = true,
  seed = 1,
  players = 1,
  ticks = 240,
  stride = 2,
  events = {
    { tick = 61, player = 1, mask = R },
    { tick = 63, player = 1, mask = 0 },
    { tick = 65, player = 1, mask = R },
    { tick = 67, player = 1, mask = 0 },
    { tick = 69, player = 1, mask = R },
    { tick = 152, player = 1, mask = RB },
    { tick = 153, player = 1, mask = R },
    { tick = 212, player = 1, mask = 0 },
  },
}

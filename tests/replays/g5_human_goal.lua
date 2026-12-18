-- G5 human-scoring replay: the human captain takes the kickoff, triple-taps right
-- into a hustle dribble to outrun the chasing defenders, and shoots close to the
-- right goal (team 1 attacks right in half 1). Demonstrates a HUMAN goal against
-- the minimal AI. Asserted in tests/test_match.lua (score[1] >= 1).
local input = require("src.sim.input")
local R = input.mask({ "right" })
local RB = input.mask({ "right", "b" })
return {
  name = "g5-human-goal",
  match = true,
  seed = 1,
  players = 1,
  ticks = 300,
  events = {
    { tick = 61, player = 1, mask = R },   -- kickoff whistle: start the run
    { tick = 63, player = 1, mask = 0 },
    { tick = 65, player = 1, mask = R },   -- double-tap -> dash
    { tick = 67, player = 1, mask = 0 },
    { tick = 69, player = 1, mask = R },   -- triple-tap -> hustle
    { tick = 152, player = 1, mask = RB }, -- shoot toward the right goal
    { tick = 153, player = 1, mask = R },
    { tick = 212, player = 1, mask = 0 },
  },
}

-- G4 gameplay GIF scenario: acquire the ball -> walk dribble -> double-tap dash
-- dribble -> shot -> ballistic flight / bounce / roll (camera follows the free
-- ball). Captured frame-by-frame by `love . --gif` (main.lua) and assembled by
-- tools/make_evidence_g4.py. Render-side evidence only; feeds nothing into sim.
local input = require("src.sim.input")

local UP = input.mask({ "up" })
local RIGHT = input.mask({ "right" })
local B = input.mask({ "b" })

return {
  name = "g4-gameplay",
  seed = 20261213,
  players = 1,
  ticks = 140,
  stride = 1, -- capture every tick
  events = {
    -- approach + acquire the ball (24 px above centre)
    { tick = 1, player = 1, mask = UP },
    { tick = 30, player = 1, mask = 0 },        -- brief rest (gait decays)
    -- double-tap dash dribble right
    { tick = 45, player = 1, mask = RIGHT },
    { tick = 47, player = 1, mask = 0 },
    { tick = 49, player = 1, mask = RIGHT },
    -- shot right: ball flies, bounces, rolls; camera follows the free ball
    { tick = 75, player = 1, mask = RIGHT + B },
    { tick = 76, player = 1, mask = RIGHT },
    { tick = 95, player = 1, mask = 0 },
  },
}
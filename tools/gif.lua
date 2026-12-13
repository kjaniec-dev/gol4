-- G3 gameplay GIF scenario: a continuous movement + jump sequence captured
-- frame-by-frame by `love . --gif` (main.lua) and assembled into an animated GIF
-- by tools/make_evidence.py. Demonstrates walk -> dash -> jump -> landing ->
-- recovery -> turn. Render-side evidence only; feeds nothing into the sim.
local input = require("src.sim.input")

local RIGHT = input.mask({ "right" })
local LEFT = input.mask({ "left" })
local AB = input.mask({ "a", "b" })

return {
  name = "g3-gameplay",
  seed = 20261213,
  players = 1,
  ticks = 150,
  stride = 1, -- capture every tick
  events = {
    -- double-tap dash right
    { tick = 1, player = 1, mask = RIGHT },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = RIGHT },
    -- dashing jump
    { tick = 40, player = 1, mask = input.mask({ "right", "a", "b" }) },
    { tick = 41, player = 1, mask = RIGHT },
    { tick = 75, player = 1, mask = 0 },
    -- turn and walk left
    { tick = 95, player = 1, mask = LEFT },
    { tick = 130, player = 1, mask = 0 },
    -- straight-up jump
    { tick = 135, player = 1, mask = AB },
    { tick = 136, player = 1, mask = 0 },
  },
}

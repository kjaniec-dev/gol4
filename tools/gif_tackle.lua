-- G5 F-07 tackling GIF, segment B (SUCCESSFUL attempt): the same chase, pressed
-- in range -- the early press commits a forward slide and the active window
-- connects against the MOVING carrier (steal at tick 201, carrier knocked down,
-- ball at the tackler's feet, control stable). Mirrors tests/replays/tackling.lua.
-- Captured by `love . --tacklegif`; render-side evidence only.
local input = require("src.sim.input")
return {
  name = "tackle-steal",
  match = true,
  seed = 7,
  players = 1,
  ticks = 245,
  stride = 1,
  capture_from = 175,
  capture_to = 245,
  events = {
    { tick = 1, player = 1, mask = 0 },
    { tick = 61, player = 1, mask = input.mask({ "b" }) }, -- shoot: team 2 intercepts
    { tick = 62, player = 1, mask = 0 },
    { tick = 63, player = 1, mask = input.mask({ "right" }) },
    { tick = 64, player = 1, mask = 0 },
    { tick = 65, player = 1, mask = input.mask({ "right" }) },
    { tick = 66, player = 1, mask = 0 },
    { tick = 67, player = 1, mask = input.mask({ "right" }) }, -- hustle overshoot
    { tick = 118, player = 1, mask = 0 },
    { tick = 119, player = 1, mask = input.mask({ "right" }) },
    { tick = 120, player = 1, mask = 0 },
    { tick = 121, player = 1, mask = input.mask({ "right" }) },
    { tick = 122, player = 1, mask = 0 },
    { tick = 123, player = 1, mask = input.mask({ "right" }) },
    { tick = 148, player = 1, mask = 0 },
    { tick = 149, player = 1, mask = input.mask({ "right" }) },
    { tick = 150, player = 1, mask = 0 },
    { tick = 151, player = 1, mask = input.mask({ "right" }) },
    { tick = 152, player = 1, mask = 0 },
    { tick = 153, player = 1, mask = input.mask({ "right" }) },
    { tick = 191, player = 1, mask = input.mask({ "left", "up" }) }, -- turn: chase
    { tick = 197, player = 1, mask = input.mask({ "left", "up", "a" }) }, -- early press
    { tick = 198, player = 1, mask = input.mask({ "left" }) },
    { tick = 199, player = 1, mask = input.mask({ "left", "down" }) },
    { tick = 203, player = 1, mask = 0 }, -- slide connects at 201; hold the steal
  },
}

-- G5 F-07 tackling replay: the human captain shoots to hand team 2 the ball,
-- overshoots the interceptor, then chases the fleeing carrier from behind.
-- An A press at carrier distance ~23 (ball ~32, OUTSIDE the immediate reach)
-- commits a forward slide; the active window re-checks contact every tick and
-- the lunge connects on its first re-check (steal at tick 201, carrier 9
-- knocked down, ball placed at the tackler's feet). Demonstrates the forgiving
-- human reach + active slide window against a MOVING AI carrier under full AI.
-- Semantic assertions in tests/test_tackle.lua; golden hash in expected.lua.
local input = require("src.sim.input")
return {
  name = "g5-tackling",
  match = true,
  seed = 7,
  players = 1,
  ticks = 240,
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

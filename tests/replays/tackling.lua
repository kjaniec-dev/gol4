-- G5 F-07 tackling replay (re-authored for F-08 AI fairness): the human captain
-- shoots to hand team 2 the ball, overshoots the interceptor, then chases the
-- fleeing carrier from behind. An A press at ball distance ~26 (OUTSIDE the
-- immediate 18 px reach) commits a forward slide at tick 200; the active window
-- re-checks contact every tick and the lunge connects at tick 203 (carrier 9
-- knocked down, ball placed at the tackler's feet, control stable on player 1).
-- Demonstrates the forgiving human reach + active slide window against a MOVING
-- AI carrier under full AI. The F-08 contextual-gait / chase-radius / fair-pressure
-- AI changes moved the carrier trajectory, so this timeline was re-generated
-- deterministically (seed 11) to keep the same window-steal demonstration.
-- Semantic assertions in tests/test_tackle.lua; golden hash in expected.lua.
local input = require("src.sim.input")
return {
  name = "g5-tackling",
  match = true,
  seed = 11,
  players = 1,
  ticks = 211,
  events = {
    { tick = 1, player = 1, mask = 0 },
    { tick = 61, player = 1, mask = input.mask({ "b" }) }, -- shoot: team 2 intercepts
    { tick = 62, player = 1, mask = 0 },
    { tick = 66, player = 1, mask = input.mask({ "right" }) },
    { tick = 67, player = 1, mask = 0 },
    { tick = 68, player = 1, mask = input.mask({ "right" }) },
    { tick = 69, player = 1, mask = 0 },
    { tick = 70, player = 1, mask = input.mask({ "right" }) }, -- hustle overshoot
    { tick = 90, player = 1, mask = input.mask({ "right", "down" }) },
    { tick = 91, player = 1, mask = input.mask({ "right" }) },
    { tick = 93, player = 1, mask = input.mask({ "right", "down" }) },
    { tick = 103, player = 1, mask = input.mask({ "down" }) },
    { tick = 104, player = 1, mask = input.mask({ "left", "down" }) },
    { tick = 117, player = 1, mask = 0 },
    { tick = 121, player = 1, mask = input.mask({ "left", "down" }) },
    { tick = 122, player = 1, mask = 0 },
    { tick = 123, player = 1, mask = input.mask({ "left", "down" }) },
    { tick = 124, player = 1, mask = 0 },
    { tick = 125, player = 1, mask = input.mask({ "left", "down" }) },
    { tick = 146, player = 1, mask = input.mask({ "left" }) }, -- turn: chase
    { tick = 197, player = 1, mask = input.mask({ "left", "a" }) }, -- early press
    { tick = 198, player = 1, mask = input.mask({ "left", "up", "a" }) },
    { tick = 201, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 203, player = 1, mask = input.mask({ "left" }) }, -- slide connects at 203
    { tick = 204, player = 1, mask = 0 }, -- hold the steal
  },
}
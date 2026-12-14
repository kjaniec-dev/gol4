-- G4 golden replay: dribbling. P1 acquires the ball and dribbles through walk,
-- double-tap dash and chained double-tap hustle (touch cadence per gait), a
-- down lane shift while dashing, deceleration to rest (ball at feet), and a
-- turn. Dribble touches, control radius and possession are canonical state:
-- the cross-platform dribbling regression gate.
local input = require("src.sim.input")

local UP = input.mask({ "up" })
local RIGHT = input.mask({ "right" })
local LEFT = input.mask({ "left" })
local RD = input.mask({ "right", "down" })

return {
  name = "g4-dribbling",
  seed = 20261213,
  players = 1,
  ticks = 360,
  events = {
    -- approach + acquire
    { tick = 1, player = 1, mask = UP },
    -- walk dribble right
    { tick = 30, player = 1, mask = RIGHT },
    -- double-tap dash dribble
    { tick = 80, player = 1, mask = 0 },
    { tick = 82, player = 1, mask = RIGHT },
    -- chained double-tap hustle dribble
    { tick = 120, player = 1, mask = 0 },
    { tick = 122, player = 1, mask = RIGHT },
    -- lane shift down while hustling, then back right
    { tick = 160, player = 1, mask = RD },
    { tick = 200, player = 1, mask = RIGHT },
    -- decelerate to rest: ball settles at the feet
    { tick = 240, player = 1, mask = 0 },
    -- turn and walk-dribble left
    { tick = 260, player = 1, mask = LEFT },
    { tick = 330, player = 1, mask = 0 },
  },
}
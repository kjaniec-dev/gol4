-- G4 golden replay: free-ball physics. P1 acquires the ball, shoots it right
-- (ballistic flight -> bounce sequence -> rolling -> boundary/out hook),
-- retrieves it, floats it straight up (A+B, no direction) and heel-lifts it
-- left (left+A+B). The full ball trajectory + possession transitions are part
-- of the canonical hash: the cross-platform ball-physics regression gate.
local input = require("src.sim.input")

local UP = input.mask({ "up" })
local RIGHT = input.mask({ "right" })
local LEFT = input.mask({ "left" })
local AB = input.mask({ "a", "b" })

return {
  name = "g4-ball-physics",
  seed = 20261213,
  players = 1,
  ticks = 360,
  events = {
    -- approach the ball (24 px above centre) and acquire it
    { tick = 1, player = 1, mask = UP },
    { tick = 30, player = 1, mask = RIGHT },      -- turn right, dribble a step
    -- basic shot (B): flight + bounces + roll toward the right boundary
    { tick = 40, player = 1, mask = input.mask({ "right", "b" }) },
    { tick = 41, player = 1, mask = RIGHT },
    { tick = 60, player = 1, mask = 0 },
    -- dash after the ball (double-tap right) all the way to the boundary
    { tick = 70, player = 1, mask = RIGHT },
    { tick = 72, player = 1, mask = 0 },
    { tick = 74, player = 1, mask = RIGHT },
    { tick = 230, player = 1, mask = 0 },         -- arrive / re-acquire at rest
    -- vertical float (A+B, no direction): lose control, ball bounces in place
    { tick = 245, player = 1, mask = AB },
    { tick = 246, player = 1, mask = 0 },
    -- heel lift left (left + A+B): sideways-up release
    { tick = 300, player = 1, mask = input.mask({ "left", "a", "b" }) },
    { tick = 301, player = 1, mask = LEFT },
    { tick = 320, player = 1, mask = 0 },
    -- let the lifted ball fly / bounce / roll; everything settles
    { tick = 350, player = 1, mask = LEFT },
    { tick = 358, player = 1, mask = 0 },
  },
}
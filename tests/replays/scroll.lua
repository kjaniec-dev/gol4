-- G2 golden replay: a scripted run across the whole pitch exercising camera
-- follow, dead zone, clamping at both ends and vertical scroll. The camera
-- offset trace is asserted in tests/test_camera.lua; the final canonical hash
-- (players + camera) is the cross-platform regression gate.
local input = require("src.sim.input")

return {
  name = "g2-scroll",
  seed = 20261213,
  players = 2,
  ticks = 760,
  events = {
    { tick = 1, player = 1, mask = input.mask({ "left" }) },
    { tick = 150, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 200, player = 1, mask = input.mask({ "left" }) },
    { tick = 260, player = 1, mask = 0 }, -- idle at left clamp: camera must freeze
    { tick = 300, player = 1, mask = input.mask({ "right" }) },
    { tick = 340, player = 1, mask = input.mask({ "right", "down" }) },
    { tick = 400, player = 1, mask = input.mask({ "right" }) },
    { tick = 720, player = 1, mask = 0 }, -- idle at right clamp
    { tick = 1, player = 2, mask = input.mask({ "down" }) },
    { tick = 120, player = 2, mask = input.mask({ "up" }) },
    { tick = 240, player = 2, mask = 0 },
    { tick = 450, player = 2, mask = input.mask({ "start" }) }, -- pause
    { tick = 451, player = 2, mask = 0 },
    { tick = 480, player = 2, mask = input.mask({ "start" }) }, -- resume
    { tick = 481, player = 2, mask = 0 },
  },
}

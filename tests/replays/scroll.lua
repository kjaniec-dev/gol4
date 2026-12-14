-- G2 golden replay (adapted for G3 movement): a scripted run across the whole
-- pitch exercising camera follow, dead zone, clamping at both ends and vertical
-- scroll. The camera offset trace is asserted in tests/test_camera.lua; the final
-- canonical hash (players + camera) is the cross-platform regression gate.
--
-- G3 adaptation: the provisional walk is slower than the G2 placeholder, so the
-- long traversals now use the G3 double-tap DASH to still cross the pitch and
-- reach both endpoint clamps (preserving the replay's original intent). The
-- up/down segments while dashing also exercise the lane shift (MV-06).
local input = require("src.sim.input")

return {
  name = "g2-scroll",
  seed = 20261213,
  players = 2,
  ticks = 760,
  events = {
    -- dash left (double-tap) toward the left clamp
    { tick = 1, player = 1, mask = input.mask({ "left" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "left" }) },
    { tick = 150, player = 1, mask = input.mask({ "left", "up" }) }, -- lane shift up
    { tick = 200, player = 1, mask = input.mask({ "left" }) },
    { tick = 260, player = 1, mask = 0 }, -- idle at left clamp: camera must freeze
    -- dash right (double-tap) toward the right clamp
    { tick = 300, player = 1, mask = input.mask({ "right" }) },
    { tick = 302, player = 1, mask = 0 },
    { tick = 304, player = 1, mask = input.mask({ "right" }) },
    { tick = 340, player = 1, mask = input.mask({ "right", "down" }) }, -- lane shift down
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

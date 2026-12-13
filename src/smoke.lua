-- Canonical G1 smoke scenario, shared by the headless replay tool
-- (tools/replay.lua) and the LÖVE smoke mode (main.lua --smoke).
-- Both must produce the identical canonical state hash: that is the
-- render-independence / cross-platform determinism gate.
local input = require("src.sim.input")

return {
  name = "g1-smoke",
  seed = 20261213,
  players = 2,
  ticks = 300,
  events = {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 31, player = 1, mask = input.mask({ "right", "down" }) },
    { tick = 61, player = 1, mask = 0 },
    { tick = 61, player = 2, mask = input.mask({ "left", "a" }) },
    { tick = 91, player = 2, mask = input.mask({ "left" }) },
    { tick = 121, player = 1, mask = input.mask({ "b" }) },
    { tick = 122, player = 1, mask = 0 },
    { tick = 150, player = 1, mask = input.mask({ "start" }) }, -- pause
    { tick = 151, player = 1, mask = 0 },
    { tick = 180, player = 1, mask = input.mask({ "start" }) }, -- resume
    { tick = 181, player = 1, mask = 0 },
    { tick = 200, player = 2, mask = input.mask({ "up", "b" }) },
    { tick = 240, player = 2, mask = 0 },
  },
}
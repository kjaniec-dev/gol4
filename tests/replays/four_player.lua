-- Second golden replay: 4 players, simultaneous presses, pause, edges.
local input = require("src.sim.input")

return {
  name = "g1-four-player",
  seed = 424242,
  players = 4,
  ticks = 240,
  events = {
    { tick = 1, player = 4, mask = input.mask({ "up" }) },
    { tick = 1, player = 2, mask = input.mask({ "left" }) },
    { tick = 1, player = 1, mask = input.mask({ "right", "a" }) },
    { tick = 1, player = 3, mask = input.mask({ "down", "b" }) },
    { tick = 2, player = 1, mask = input.mask({ "right" }) },
    { tick = 2, player = 3, mask = input.mask({ "down" }) },
    { tick = 60, player = 2, mask = input.mask({ "left", "up", "start" }) },
    { tick = 61, player = 2, mask = input.mask({ "left", "up" }) },
    { tick = 90, player = 2, mask = input.mask({ "left", "up", "start" }) },
    { tick = 91, player = 2, mask = input.mask({ "left", "up" }) },
    { tick = 120, player = 1, mask = input.mask({ "a", "b" }) },
    { tick = 121, player = 1, mask = 0 },
    { tick = 180, player = 3, mask = input.mask({ "select", "right" }) },
    { tick = 200, player = 3, mask = 0 },
    { tick = 220, player = 4, mask = 0 },
  },
}
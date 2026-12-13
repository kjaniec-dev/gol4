-- G3 golden replay: a scripted movement sequence exercising the full movement
-- system — walk, double-tap dash, chained double-tap hustle, diagonal movement,
-- lane shift while dashing, deceleration to rest, and a turn. Two players move
-- simultaneously to cover ordered multi-player input. The final canonical hash
-- (movement state + camera) is the cross-platform regression gate.
local input = require("src.sim.input")

return {
  name = "g3-movement",
  seed = 20261213,
  players = 2,
  ticks = 360,
  events = {
    -- P1: walk right, double-tap to dash, triple-tap to hustle
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) },   -- dash
    { tick = 7, player = 1, mask = 0 },
    { tick = 9, player = 1, mask = input.mask({ "right" }) },   -- hustle
    { tick = 60, player = 1, mask = input.mask({ "right", "down" }) }, -- diagonal + lane shift
    { tick = 120, player = 1, mask = input.mask({ "right" }) },
    { tick = 180, player = 1, mask = 0 },                        -- decelerate to rest
    { tick = 220, player = 1, mask = input.mask({ "left" }) },   -- turn / walk left
    { tick = 300, player = 1, mask = 0 },
    -- P2: walk up, double-tap dash up, diagonal, stop
    { tick = 1, player = 2, mask = input.mask({ "up" }) },
    { tick = 3, player = 2, mask = 0 },
    { tick = 5, player = 2, mask = input.mask({ "up" }) },       -- dash up
    { tick = 90, player = 2, mask = input.mask({ "up", "left" }) },
    { tick = 150, player = 2, mask = input.mask({ "up" }) },
    { tick = 240, player = 2, mask = 0 },
    { tick = 330, player = 2, mask = input.mask({ "down" }) },
    { tick = 355, player = 2, mask = 0 },
  },
}

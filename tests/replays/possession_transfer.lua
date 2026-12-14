-- G4 golden replay: possession transfer. P1 acquires the free ball, returns to
-- the centre line and passes right to idle P2 (first-touch reception / pickup
-- by the receiver), then approaches and steals it back with the minimal
-- slide-tackle (A near the carrier), and shoots. Covers kick lock, receiver
-- pickup, direct transfer and the tackle in one deterministic timeline.
local input = require("src.sim.input")

local UP = input.mask({ "up" })
local DOWN = input.mask({ "down" })
local RIGHT = input.mask({ "right" })
local A = input.mask({ "a" })
local B = input.mask({ "b" })

return {
  name = "g4-possession-transfer",
  seed = 20261213,
  players = 2,
  ticks = 420,
  events = {
    -- P1: approach + acquire the ball (24 px above centre)
    { tick = 1, player = 1, mask = UP },
    -- return to the centre line with the ball
    { tick = 30, player = 1, mask = DOWN },
    -- face right toward P2 (idle at centre + 32)
    { tick = 70, player = 1, mask = RIGHT },
    -- basic pass right (A): ball rolls to P2, who receives it
    { tick = 80, player = 1, mask = input.mask({ "right", "a" }) },
    { tick = 81, player = 1, mask = RIGHT },
    -- close on P2, stop beside the carrier
    { tick = 125, player = 1, mask = 0 },
    -- minimal slide-tackle steal (A near the opposing carrier)
    { tick = 140, player = 1, mask = A },
    { tick = 141, player = 1, mask = 0 },
    -- shoot the stolen ball right (B)
    { tick = 200, player = 1, mask = B },
    { tick = 201, player = 1, mask = 0 },
    -- let the shot fly / bounce / roll; P2 stays idle throughout
    { tick = 400, player = 1, mask = RIGHT },
    { tick = 415, player = 1, mask = 0 },
  },
}
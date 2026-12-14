-- Canonical G4 runtime smoke scenario, shared by the headless replay tool
-- (tools/replay.lua, `make smoke`) and the LÖVE smoke mode (main.lua --smoke).
-- Both must produce the identical canonical state hash: the render-independence
-- / cross-platform determinism gate for the ball systems.
--
-- Representative G4 coverage in one deterministic timeline (2 players):
--   * natural pickup (P1 walks into the free ball),
--   * walk + double-tap dash dribbling, including a DIAGONAL lane shift
--     (review F-01: Euclidean lead keeps possession),
--   * basic pass + receiver pickup (P2), kicker re-acquisition lock,
--   * minimal slide-tackle steal (review F-02: grounded carrier, ball at feet),
--   * jump WITH ball (carry + landing recovery),
--   * vertical float (A+B) + bounce + re-acquire,
--   * shot: ballistic flight -> boundary crossing -> out-of-play event
--     (review F-03: first crossing recorded, pending until G5 consumes it),
--   * dash chase + re-acquire at the boundary, idle rest.
local input = require("src.sim.input")

local UP = input.mask({ "up" })
local DOWN = input.mask({ "down" })
local RIGHT = input.mask({ "right" })
local RD = input.mask({ "right", "down" })
local A = input.mask({ "a" })
local B = input.mask({ "b" })
local AB = input.mask({ "a", "b" })

return {
  name = "g4-smoke",
  seed = 20261213,
  players = 2,
  ticks = 440,
  events = {
    -- P1 approaches + acquires the ball (24 px above centre)
    { tick = 1, player = 1, mask = UP },
    -- return to the centre line with the ball, face P2 (idle at centre + 32)
    { tick = 30, player = 1, mask = DOWN },
    { tick = 70, player = 1, mask = RIGHT },
    -- basic pass right (A): P2 receives it
    { tick = 80, player = 1, mask = RIGHT + A },
    { tick = 81, player = 1, mask = RIGHT },
    -- close on P2, stop beside the carrier, minimal slide-tackle steal (A)
    { tick = 125, player = 1, mask = 0 },
    { tick = 140, player = 1, mask = A },
    { tick = 141, player = 1, mask = 0 },
    -- walk dribble right; double-tap dash; chained double-tap hustle
    -- (re-presses within TAP_WINDOW of the previous press escalate the gait)
    { tick = 150, player = 1, mask = RIGHT },
    { tick = 156, player = 1, mask = 0 },
    { tick = 158, player = 1, mask = RIGHT },
    { tick = 164, player = 1, mask = 0 },
    { tick = 166, player = 1, mask = RIGHT },
    -- DIAGONAL hustle lane shift (F-01), then back right, then rest
    { tick = 180, player = 1, mask = RD },
    { tick = 200, player = 1, mask = RIGHT },
    { tick = 215, player = 1, mask = 0 },
    -- jump WITH ball (up+A+B): carry, land, recovery crouch
    { tick = 240, player = 1, mask = UP + AB },
    { tick = 241, player = 1, mask = 0 },
    -- vertical float (A+B, no direction): release, bounce, re-acquire
    { tick = 280, player = 1, mask = AB },
    { tick = 281, player = 1, mask = 0 },
    -- shot right (B): flight -> boundary crossing -> pending out event
    { tick = 310, player = 1, mask = RIGHT + B },
    { tick = 311, player = 1, mask = RIGHT },
    -- dash chase (release + same-dir re-press within the tap window)
    { tick = 316, player = 1, mask = 0 },
    { tick = 318, player = 1, mask = RIGHT },
    -- re-acquire at the boundary, then rest (event stays pending for G5)
    { tick = 400, player = 1, mask = 0 },
  },
}

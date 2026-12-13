-- G3 golden replay: a scripted jump sequence exercising the fixed-point Z axis —
-- a directional jump, a dashing jump (carries dash momentum), a straight-up jump,
-- landing crouch + recovery, and a second jump after recovery. The jump
-- trajectory (z / vz per tick) is part of the canonical hash, so this is the
-- cross-platform jump-trajectory regression gate.
local input = require("src.sim.input")

return {
  name = "g3-jump",
  seed = 20261213,
  players = 1,
  ticks = 240,
  events = {
    -- directional jump to the right (hold right + A+B)
    { tick = 1, player = 1, mask = input.mask({ "right", "a", "b" }) },
    { tick = 2, player = 1, mask = input.mask({ "right" }) },
    { tick = 40, player = 1, mask = 0 },
    -- dashing jump: double-tap dash right, then A+B mid-dash
    { tick = 60, player = 1, mask = input.mask({ "right" }) },
    { tick = 62, player = 1, mask = 0 },
    { tick = 64, player = 1, mask = input.mask({ "right" }) },   -- dash
    { tick = 80, player = 1, mask = input.mask({ "right", "a", "b" }) }, -- dashing jump
    { tick = 81, player = 1, mask = input.mask({ "right" }) },
    { tick = 120, player = 1, mask = 0 },
    -- straight-up jump (no direction)
    { tick = 150, player = 1, mask = input.mask({ "a", "b" }) },
    { tick = 151, player = 1, mask = 0 },
    -- jump again after landing recovery
    { tick = 200, player = 1, mask = input.mask({ "a", "b" }) },
    { tick = 201, player = 1, mask = 0 },
    { tick = 235, player = 1, mask = 0 },
  },
}

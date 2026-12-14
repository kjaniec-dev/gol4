-- F-02 regression: pause/resume input semantics. Paused ticks update input masks
-- (START toggle + pause presentation) but do not run movement, so a direction
-- pressed+held during pause must still work on resume, without stale dash/hustle
-- or an unintended jump. Covers idle, walking, dashing and airborne states.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local movement = require("src.data.movement")

local function step(w, mask) sim.step(w, { mask }) end
local RIGHT = input.mask({ "right" })
local START = input.mask({ "start" })
local AB = input.mask({ "a", "b" })

-- pause, hold `held` for n paused ticks, resume while still holding `held`.
local function pause_hold_resume(w, held, n)
  step(w, START)                       -- pause
  for _ = 1, n do step(w, held) end    -- paused: input updates, movement frozen
  step(w, held + START)                -- resume while held
end

return {
  { name = "pause-input: idle -> hold RIGHT during pause -> resume walks (F-02)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, 0)
    pause_hold_resume(w, RIGHT, 3)
    step(w, RIGHT); step(w, RIGHT)
    local p = w.players[1]
    T.eq(p.gait, movement.GAIT_WALK)
    T.eq(p.state, movement.STATE.WALK)
    T.ok(p.vx > 0, "held direction must move after resume")
  end },

  { name = "pause-input: walking -> pause -> keep holding -> resume keeps walking", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    for _ = 1, 10 do step(w, RIGHT) end
    T.eq(w.players[1].gait, movement.GAIT_WALK)
    pause_hold_resume(w, RIGHT, 3)
    step(w, RIGHT); step(w, RIGHT)
    local p = w.players[1]
    T.eq(p.gait, movement.GAIT_WALK)
    T.ok(p.vx > 0)
  end },

  { name = "pause-input: dashing -> pause -> keep holding -> resume keeps dashing", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, RIGHT); step(w, 0); step(w, RIGHT)   -- double-tap dash
    for _ = 1, 8 do step(w, RIGHT) end
    T.eq(w.players[1].gait, movement.GAIT_DASH)
    pause_hold_resume(w, RIGHT, 3)
    step(w, RIGHT); step(w, RIGHT)
    local p = w.players[1]
    T.eq(p.gait, movement.GAIT_DASH, "established dash persists while held across pause")
    T.eq(p.vx, movement.tier_speed(movement.GAIT_DASH, p.run_rank))
  end },

  { name = "pause-input: airborne -> pause -> resume continues ballistic, no re-jump", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, RIGHT + AB)                  -- directional jump
    step(w, RIGHT); step(w, RIGHT)       -- airborne
    local z_before = w.players[1].z
    T.ok(z_before > 0)
    pause_hold_resume(w, RIGHT, 3)
    T.eq(w.players[1].z, z_before, "pause freezes elevation")
    step(w, RIGHT)                       -- first movement tick after resume
    local p = w.players[1]
    T.ok(p.z ~= z_before, "ballistic motion resumes")
    T.ok(p.vz < movement.JUMP_VZ, "no re-jump on resume")
    -- run to landing
    for _ = 1, 40 do step(w, RIGHT) end
    T.eq(w.players[1].z, 0, "must land after resume")
  end },

  { name = "pause-input: double-tap during pause does NOT cause artificial dash", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, 0)
    step(w, START)                       -- pause
    step(w, RIGHT); step(w, 0); step(w, RIGHT)  -- double-tap while paused
    step(w, RIGHT + START)               -- resume holding RIGHT
    step(w, RIGHT); step(w, RIGHT)
    T.eq(w.players[1].gait, movement.GAIT_WALK, "paused taps must not dash")
  end },

  { name = "pause-input: A+B held during pause does NOT jump on resume", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, 0)
    pause_hold_resume(w, AB, 3)
    step(w, AB); step(w, AB)
    T.eq(w.players[1].z, 0, "A+B held during pause must not trigger a jump")
  end },

  { name = "pause-input: fresh A+B press AFTER resume does jump", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, 0)
    step(w, START)                       -- pause
    step(w, 0); step(w, 0)               -- paused, nothing held
    step(w, START)                       -- resume (no A+B)
    step(w, 0)                           -- first movement tick, grounded
    step(w, AB)                          -- fresh A+B press after resume
    T.ok(w.players[1].z > 0, "a fresh post-resume A+B must jump")
  end },

  { name = "pause-input: stale tap memory cleared on resume (no stale escalation)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, RIGHT); step(w, 0); step(w, RIGHT)   -- dash, tap_tick recent
    pause_hold_resume(w, RIGHT, 2)
    -- release then a single re-press shortly after resume: tap memory was cleared,
    -- so this is a fresh single press (walk), not an escalation off a stale tap.
    step(w, 0)
    step(w, RIGHT)
    T.eq(w.players[1].gait, movement.GAIT_WALK)
  end },

  { name = "pause-input: paused ticks do not advance tick or position (presentation)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    for _ = 1, 10 do step(w, RIGHT) end
    step(w, START)                       -- pause
    local tick0, x0 = w.tick, w.players[1].x
    for _ = 1, 20 do step(w, RIGHT) end  -- paused
    T.eq(w.tick, tick0)
    T.eq(w.players[1].x, x0)
    T.ok(w.paused)
  end },
}

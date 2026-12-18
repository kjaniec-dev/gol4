-- GOL4 player movement tuning (G3). Data-driven so measured values can replace
-- provisional ones without code changes (MASTER_PLAN §1, measurement queue #2).
--
-- Evidence classes (docs/REFERENCE_SOURCES.md):
--   * DOCUMENTED: behaviour stated by reference sources (S1 manual controls
--     table, S4/S9/S10/S11 move lists, S2 run-rank speed ordering). The *shape*
--     of the movement model (8-dir walk, double-tap dash, chained double-tap
--     hustle, A+B jump, landing crouch, run-rank ordering) is DOCUMENTED.
--   * PROVISIONAL (ESTIMATED): every numeric constant below. The original has
--     NOT been executed here (no ROM / emulator), so no speed, acceleration,
--     tap window, jump height/gravity or frame count is measured. Each value is
--     reference-informed and tagged; pending measurement queue #2. Do NOT treat
--     any of these as parity.
--
-- All values are Q8.8 fixed-point integers (src.sim.fixed) unless noted as a
-- plain tick count. The simulation is a pure function of (state, inputs); this
-- module holds only constants and pure helpers.

local fx = require("src.sim.fixed")

local movement = {}

-- Ground gait tiers. DOCUMENTED chain (S1/S9/S11): hold = walk; double-tap a
-- direction = dash/run; double-tap again while dashing = hustle/hyper-dash.
movement.GAIT_IDLE = 0
movement.GAIT_WALK = 1
movement.GAIT_DASH = 2
movement.GAIT_HUSTLE = 3

-- Movement states (canonical + animation). Explicit state machine.
-- G5 adds DOWN / GETUP (minimal knockdown recovery; full combat is G8).
movement.STATE = { IDLE = 0, WALK = 1, DASH = 2, HUSTLE = 3, JUMP = 4, LAND = 5, DOWN = 6, GETUP = 7 }
movement.STATE_NAMES = {
  [0] = "idle", [1] = "walk", [2] = "dash", [3] = "hustle",
  [4] = "jump", [5] = "land", [6] = "down", [7] = "getup",
}

-- Base per-axis speeds (px/tick), before the run-rank multiplier.
-- PROVISIONAL (ESTIMATED): reference-informed to the Kunio feel (walk ~0.75,
-- dash ~1.5, hustle ~2.5 px/frame at 60 Hz). Pending measurement queue #2.
movement.WALK_SPEED = fx.from_ratio(3, 4)    -- 0.75  -> 192
movement.DASH_SPEED = fx.from_ratio(3, 2)    -- 1.5   -> 384
movement.HUSTLE_SPEED = fx.from_ratio(5, 2)  -- 2.5   -> 640

-- Acceleration / deceleration (px/tick^2). PROVISIONAL (ESTIMATED): a short
-- ramp (a few ticks) rather than instant, for a responsive-but-retro feel.
-- Turning ramps the velocity vector through zero via the same accel.
movement.ACCEL = fx.from_ratio(1, 2)     -- 0.5 -> 128
movement.FRICTION = fx.from_ratio(1, 2)  -- 0.5 -> 128 (decel toward rest)

-- Diagonal factor applied to each axis when both axes are active.
-- PROVISIONAL (ESTIMATED / UNKNOWN): the original's diagonal normalization is
-- not documented. Default 1.0 = classic Technos model (full per-axis speed on
-- diagonals, so the diagonal resultant is sqrt(2) x cardinal). Set to ~181/256
-- (0.707) if measurement shows the original normalizes diagonals. This is NOT a
-- modern analog convenience; it reproduces the classic 8-dir behaviour.
movement.DIAG = fx.from_int(1)  -- 1.0 -> 256

-- Double-tap window (ticks). PROVISIONAL (ESTIMATED): ~12 ticks (200 ms) is a
-- typical NES dash window. A same-direction press within this window of the
-- previous press escalates the gait. Pending measurement queue #2.
movement.TAP_WINDOW = 12

-- Jump (A+B). PROVISIONAL (ESTIMATED): initial vertical velocity and gravity.
-- Apex / air-time are derived by the discrete integration in sim.lua and are
-- captured by the jump-trajectory replay; they are not measured values.
movement.JUMP_VZ = fx.from_int(3)          -- 3.0 px/tick upward -> 768
movement.JUMP_GRAVITY = fx.from_ratio(1, 4) -- 0.25 px/tick^2    -> 64

-- Landing crouch / get-up duration (ticks). DOCUMENTED character (S4: landing
-- from a jump is a crouch state); duration PROVISIONAL (ESTIMATED).
movement.LAND_TICKS = 8

-- Run-rank speed model (MV-11). DOCUMENTED ordering (S2 surface x weather table),
-- dry grass/dirt column: run A > B = C = D; walk A < B < C < D (the inverted walk
-- ordering is as transcribed in S2; counter-intuitive, verify by measurement).
-- Wet/sand columns reorder these and are deferred to G11/G12 (no surface/weather
-- system in G3). Multiplier MAGNITUDES are PROVISIONAL (ESTIMATED); only the
-- ordering is DOCUMENTED. Applied to dash/hustle (RUN) and walk (WALK).
movement.RUN_MULT = {
  A = fx.from_ratio(5, 4),  -- 1.25 (fastest dry run)
  B = fx.from_int(1),       -- 1.0
  C = fx.from_int(1),       -- 1.0
  D = fx.from_int(1),       -- 1.0
}
movement.WALK_MULT = {
  A = fx.from_ratio(4, 5),   -- 0.8 (slowest dry walk)
  B = fx.from_ratio(9, 10),  -- 0.9
  C = fx.from_int(1),        -- 1.0
  D = fx.from_ratio(11, 10), -- 1.1 (fastest dry walk)
}

-- Provisional per-slot run ranks for the local placeholder players so a
-- 4-player session exercises all four ranks (real roster values are G13).
-- Player 1 = B echoes the placeholder Kunio (AT-02). PROVISIONAL (ESTIMATED).
movement.DEFAULT_RANKS = { "B", "A", "C", "D" }

-- Stable integer codes for canonical serialization of run_rank (F-01). run_rank
-- directly affects speed, so it is future-affecting state and must be hashed.
movement.RANK_CODE = { A = 1, B = 2, C = 3, D = 4 }

-- Supported run ranks are exactly A-D (attributes.RUN_TYPES). Pure validation.
function movement.valid_rank(rank)
  return type(rank) == "string" and movement.RANK_CODE[rank] ~= nil
end

-- Base speed for a gait tier (before rank multiplier).
local function base_speed(gait)
  if gait == movement.GAIT_DASH then return movement.DASH_SPEED end
  if gait == movement.GAIT_HUSTLE then return movement.HUSTLE_SPEED end
  return movement.WALK_SPEED
end

-- Effective per-axis speed for a gait tier and run rank (fixed-point).
-- Pure / headless-testable. Idle returns 0.
function movement.tier_speed(gait, rank)
  if gait == movement.GAIT_IDLE then return 0 end
  local mult = (gait == movement.GAIT_WALK) and movement.WALK_MULT[rank] or movement.RUN_MULT[rank]
  return fx.mul(base_speed(gait), mult)
end

-- Resolve an 8-direction unit vector from an input mask. Opposing directions
-- cancel deterministically (left+right -> 0 on x; up+down -> 0 on y).
-- Returns dx, dy each in {-1, 0, 1}. Pure.
function movement.dir_from_mask(mask, input)
  local dx, dy = 0, 0
  if input.has(mask, "right") then dx = dx + 1 end
  if input.has(mask, "left") then dx = dx - 1 end
  if input.has(mask, "down") then dy = dy + 1 end
  if input.has(mask, "up") then dy = dy - 1 end
  return dx, dy
end

-- Octant facing code from a direction vector; -1 when no direction.
-- 0=right 1=downright 2=down 3=downleft 4=left 5=upleft 6=up 7=upright.
function movement.octant(dx, dy)
  if dx == 0 and dy == 0 then return -1 end
  if dx > 0 then
    if dy > 0 then return 1 elseif dy < 0 then return 7 else return 0 end
  elseif dx < 0 then
    if dy > 0 then return 3 elseif dy < 0 then return 5 else return 4 end
  else
    if dy > 0 then return 2 else return 6 end
  end
end

-- Move a fixed-point value toward a target by at most `step` (no overshoot).
-- Pure integer math; deterministic across platforms.
function movement.approach(v, target, step)
  if v < target then
    local n = v + step
    return n > target and target or n
  elseif v > target then
    local n = v - step
    return n < target and target or n
  end
  return v
end

return movement

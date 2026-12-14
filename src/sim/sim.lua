-- GOL4 deterministic simulation core (G1 foundation, G2 pitch/camera, G3 movement).
--
-- Pure function of (initial state, seed, ordered per-tick input masks).
-- Fixed 60 Hz tick; integer/fixed-point math only; no wall-clock, no love,
-- no render/audio feedback. Runs headless (see tests/ and tools/replay.lua).
--
-- G3 replaces the G2 placeholder D-pad motion with a reference-informed player
-- movement system (src/data/movement.lua holds every tuning constant, all
-- PROVISIONAL/ESTIMATED pending measurement queue #2):
--   * 8-direction walk with explicit facing and movement states;
--   * tick-based double-tap dash, chained double-tap hustle (S1/S9/S11);
--   * fixed-point acceleration / deceleration / turning;
--   * A+B jump on a separate fixed-point Z axis with gravity, directional /
--     dashing takeoff, landing crouch + recovery; ground (x,y) is independent
--     of sprite elevation (z) and the camera follows ground only;
--   * run-rank speed model (dry ordering, S2); playable pitch boundaries;
--   * deterministic simultaneous / opposing directional input resolution.
-- No ball, possession, passing/shooting, AI, combat or rules (G4+).
--
-- CLOCK NOTE: the GOL4 sim clock is exactly 60 ticks/second by definition.
-- It is NOT the original emulator frame clock (NTSC NES ~60.0988 fps).
-- Reference traces carry their own rational fps; tools/compare.lua aligns
-- them to GOL4 ticks explicitly. Never assume 1 emulator frame == 1 tick.

local fx = require("src.sim.fixed")
local rng = require("src.sim.rng")
local input = require("src.sim.input")
local pitch = require("src.data.pitch")
local movement = require("src.data.movement")
local camera = require("src.sim.camera")

local sim = {}

sim.TICK_HZ = 60

-- Playable pitch boundaries (G2, measurement queue #1). Movement is clamped to
-- this rectangle; the provisional speed/accel constants live in data/movement.
sim.X_MIN = fx.from_int(pitch.PLAY_X0)
sim.X_MAX = fx.from_int(pitch.PLAY_X1)
sim.Y_MIN = fx.from_int(pitch.PLAY_Y0)
sim.Y_MAX = fx.from_int(pitch.PLAY_Y1)

local ONE = fx.from_int(1)

local function start_x(i)
  return fx.from_int(pitch.CENTER_X + 32 * (i - 1))
end

function sim.new(opts)
  opts = opts or {}
  local seed = opts.seed or 0
  local players = opts.players or 1
  assert(players == math.floor(players) and players >= 1 and players <= input.MAX_PLAYERS,
    "players must be 1..4")
  local world = {
    tick = 0,
    paused = false,
    rng = rng.new(seed),
    players = {},
    last_events = {},
    cam = camera.new(),
  }
  for i = 1, players do
    local x, y = start_x(i), fx.from_int(pitch.CENTER_Y)
    local rank = (opts.ranks and opts.ranks[i]) or movement.DEFAULT_RANKS[i] or "B"
    assert(movement.valid_rank(rank),
      "invalid run rank for player " .. i .. ": " .. tostring(rank) .. " (expected A-D)")
    world.players[i] = {
      id = i,
      x = x, y = y, z = 0,          -- ground position + separate elevation
      vx = 0, vy = 0, vz = 0,       -- fixed-point velocity
      px = x, py = y, pz = 0,       -- previous tick: render interpolation only
      mask = 0,
      face = 2,                     -- octant facing; start facing the camera (down)
      gait = movement.GAIT_IDLE,    -- unlocked ground tier (double-tap chain)
      state = movement.STATE.IDLE,
      tap_dir = -1, tap_tick = -1000, -- double-tap memory
      last_dir_tick = -1000,        -- last tick a direction was held (idle decay, F-03)
      land_timer = 0,               -- landing crouch / recovery ticks remaining
      run_rank = rank,
    }
  end
  return world
end

-- Clamp to the playable rectangle and kill velocity pushing into a boundary.
local function clamp_pos(p)
  p.x = fx.clamp(p.x, sim.X_MIN, sim.X_MAX)
  p.y = fx.clamp(p.y, sim.Y_MIN, sim.Y_MAX)
  if p.x <= sim.X_MIN and p.vx < 0 then p.vx = 0 end
  if p.x >= sim.X_MAX and p.vx > 0 then p.vx = 0 end
  if p.y <= sim.Y_MIN and p.vy < 0 then p.vy = 0 end
  if p.y >= sim.Y_MAX and p.vy > 0 then p.vy = 0 end
end

-- Advance one player's movement by one tick. Pure fixed-point; deterministic.
local function step_player(p, prev_mask, mask, tick)
  p.px, p.py, p.pz = p.x, p.y, p.z

  local dx, dy = movement.dir_from_mask(mask, input)
  local dir = movement.octant(dx, dy)
  local pdx, pdy = movement.dir_from_mask(prev_mask, input)
  local prev_dir = movement.octant(pdx, pdy)

  if dir >= 0 then
    p.face = dir
    p.last_dir_tick = tick
  elseif (tick - p.last_dir_tick) > movement.TAP_WINDOW then
    -- Sustained idle forgets the unlocked sprint tier (F-03): a fresh start
    -- after a full stop is walk again. Brief releases (the tap chain) keep it.
    p.gait = movement.GAIT_IDLE
  end

  -- Gait escalation on a fresh (neutral -> direction) press (F-03):
  --   * double-tap (same direction within TAP_WINDOW) escalates walk->dash->hustle;
  --   * a single re-press of the SAME direction maintains the established tier,
  --     so a dash held longer than TAP_WINDOW can still hustle on the next
  --     double-tap (the documented "double-tap again while dashing", S9/S11);
  --   * a press of a NEW direction starts walk.
  -- Gait is only *used* while a direction is held; a direction change while held
  -- keeps the gait so up/down lane shifts work while dashing (MV-06).
  if dir >= 0 and prev_dir < 0 then
    if dir == p.tap_dir and (tick - p.tap_tick) <= movement.TAP_WINDOW then
      if p.gait < movement.GAIT_HUSTLE then p.gait = p.gait + 1 end
    elseif dir == p.tap_dir then
      if p.gait < movement.GAIT_WALK then p.gait = movement.GAIT_WALK end
    else
      p.gait = movement.GAIT_WALK
    end
    p.tap_dir = dir
    p.tap_tick = tick
  end

  -- Jump: A+B held with at least one newly pressed this tick, grounded and not
  -- in landing recovery. Directional / dashing takeoff carries the gait speed.
  local ab_held = input.has(mask, "a") and input.has(mask, "b")
  local ab_new = ab_held and not (input.has(prev_mask, "a") and input.has(prev_mask, "b"))
  local grounded = (p.z == 0 and p.vz == 0)
  if ab_new and grounded and p.land_timer == 0 then
    p.vz = movement.JUMP_VZ
    if dir >= 0 then
      local gait = p.gait >= movement.GAIT_WALK and p.gait or movement.GAIT_WALK
      local sp = movement.tier_speed(gait, p.run_rank)
      local diag = (dx ~= 0 and dy ~= 0) and movement.DIAG or ONE
      p.vx = fx.mul(dx * sp, diag)
      p.vy = fx.mul(dy * sp, diag)
    end
  end

  local airborne = (p.z > 0 or p.vz ~= 0)
  if airborne then
    -- Ballistic Z; horizontal momentum preserved (no modern air control).
    p.vz = p.vz - movement.JUMP_GRAVITY
    p.z = p.z + p.vz
    if p.z <= 0 then
      p.z = 0
      p.vz = 0
      p.land_timer = movement.LAND_TICKS
      p.vx = 0
      p.vy = 0
    end
    p.x = p.x + p.vx
    p.y = p.y + p.vy
  elseif p.land_timer > 0 then
    -- Landing crouch / get-up: stationary until recovery completes.
    p.land_timer = p.land_timer - 1
  else
    -- Ground movement: ramp the velocity vector toward the target (accel),
    -- or toward rest (friction). Turning ramps through zero naturally.
    local target = (dir >= 0) and movement.tier_speed(p.gait, p.run_rank) or 0
    local tvx, tvy = 0, 0
    if dir >= 0 then
      local diag = (dx ~= 0 and dy ~= 0) and movement.DIAG or ONE
      tvx = fx.mul(dx * target, diag)
      tvy = fx.mul(dy * target, diag)
    end
    local step = (target == 0) and movement.FRICTION or movement.ACCEL
    p.vx = movement.approach(p.vx, tvx, step)
    p.vy = movement.approach(p.vy, tvy, step)
    p.x = p.x + p.vx
    p.y = p.y + p.vy
  end
  clamp_pos(p)

  -- Explicit movement state for animation + canonical hash.
  if p.z > 0 or p.vz ~= 0 then
    p.state = movement.STATE.JUMP
  elseif p.land_timer > 0 then
    p.state = movement.STATE.LAND
  elseif dir >= 0 and p.gait >= movement.GAIT_WALK then
    p.state = p.gait -- WALK/DASH/HUSTLE codes match the gait tier values
  else
    p.state = movement.STATE.IDLE
  end
end

-- Advance one tick. masks: array of per-player bitmasks (see src.sim.input).
function sim.step(world, masks)
  input.validate(masks)
  assert(#masks == #world.players, "input player count mismatch")

  local prev = {}
  for i, p in ipairs(world.players) do
    prev[i] = p.mask -- previous tick's snapshot
  end
  local events = input.frame(prev, masks)
  for i, p in ipairs(world.players) do
    p.mask = masks[i]
  end
  world.last_events = events

  -- START press edge toggles pause (provisional M-03 behavior; full pause
  -- semantics are G15/G18). The toggle tick itself does not advance.
  local toggled = false
  for _, ev in ipairs(events) do
    if ev.button == "start" and ev.edge == "pressed" then
      toggled = true
    end
  end
  if toggled then
    world.paused = not world.paused
    if not world.paused then
      -- Resume boundary (F-02). Paused ticks update input masks (so the START
      -- toggle and pause presentation work) but do NOT run movement, so a
      -- direction pressed+held during pause would otherwise be seen as already
      -- held on resume and leave the player idle. Re-baseline deterministically:
      --   * forget stale tap memory -> no artificial dash/hustle from paused input;
      --   * seed walk for a held direction so held movement works after resume;
      --   * an established (pre-pause) gait is preserved while still held.
      -- Jump stays edge-triggered from the mask history, so A+B held during pause
      -- does NOT re-trigger a jump on resume.
      for i, p in ipairs(world.players) do
        p.tap_dir = -1
        p.tap_tick = -1000
        local dx, dy = movement.dir_from_mask(masks[i], input)
        if movement.octant(dx, dy) >= 0 and p.gait == movement.GAIT_IDLE then
          p.gait = movement.GAIT_WALK
        end
      end
    end
  end
  if toggled or world.paused then
    return world
  end

  world.tick = world.tick + 1
  for i, p in ipairs(world.players) do -- deterministic id-ascending order
    step_player(p, prev[i], masks[i], world.tick)
  end
  -- Camera follows the controlled player's GROUND position (player 1). Jump
  -- elevation (z) never feeds the camera. Pure sim state: render reads it,
  -- never writes it; paused ticks above leave it frozen.
  camera.follow(world.cam, world.players[1])
  return world
end

-- Seeded random draw helper for future systems and tests.
function sim.roll(world, n)
  return rng.int(world.rng, n)
end

return sim

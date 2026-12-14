-- GOL4 deterministic simulation core (G1 foundation, G2 pitch/camera, G3
-- movement, G4 ball physics & dribbling).
--
-- Pure function of (initial state, seed, ordered per-tick input masks).
-- Fixed 60 Hz tick; integer/fixed-point math only; no wall-clock, no love,
-- no render/audio feedback. Runs headless (see tests/ and tools/replay.lua).
--
-- G3 movement (src/data/movement.lua, PROVISIONAL pending queue #2):
--   * 8-direction walk with explicit facing and movement states;
--   * tick-based double-tap dash, chained double-tap hustle (S1/S9/S11);
--   * fixed-point acceleration / deceleration / turning;
--   * A+B jump on a separate fixed-point Z axis with gravity, directional /
--     dashing takeoff, landing crouch + recovery; ground (x,y) is independent
--     of sprite elevation (z);
--   * run-rank speed model (dry ordering, S2); playable pitch boundaries;
--   * deterministic simultaneous / opposing directional input resolution.
-- G3 movement is UNCHANGED when the player does not have the ball.
--
-- G4 ball (src/sim/ball.lua + src/data/ball.lua, PROVISIONAL pending queue #3):
--   * deterministic free-ball physics: gravity, bounce restitution, ground
--     friction, air drag, bounce->roll->rest, boundary clamp + first-crossing
--     out-of-play event (consume_out; set pieces are G5);
--   * explicit possession: height-aware grounded pickup, deterministic
--     nearest/lowest-id tie-break, kicker re-acquisition lock, control-radius
--     loss, direct transfer via the minimal slide-tackle steal;
--   * dribbling through periodic touches (walk/dash/hustle cadence), not rigid
--     attachment; jump-with-ball carries the ball;
--   * context actions (REFERENCE_SPEC §4, DOCUMENTED): A pass / B shoot /
--     A+B float (no dir), heel lift (horizontal dir), jump WITH ball (u/d or
--     dash), A near an opposing carrier = minimal slide-tackle steal.
--     Single A/B presses are delayed AB_WINDOW ticks so a staggered second
--     button resolves as A+B, never as separate pass+shot. A+B without
--     possession remains exactly the G3 jump.
-- No match lifecycle, scoring, AI, keepers, advanced combat, special shots or
-- surface/weather systems (G5+).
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
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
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
    ball = ballmod.new(),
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
      -- G4 action intent / pose state (canonical: timers gate re-kick).
      pend_a = -1000, pend_b = -1000, -- pending single-button intent press ticks
      action = balldata.ACTION.NONE,
      action_timer = 0,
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

-- G3 jump takeoff (shared by the no-ball A+B jump and the G4 jump-with-ball).
-- Directional / dashing takeoff carries the gait speed; pure fixed-point.
local function takeoff(p, dir, dx, dy)
  p.vz = movement.JUMP_VZ
  if dir >= 0 then
    local gait = p.gait >= movement.GAIT_WALK and p.gait or movement.GAIT_WALK
    local sp = movement.tier_speed(gait, p.run_rank)
    local diag = (dx ~= 0 and dy ~= 0) and movement.DIAG or ONE
    p.vx = fx.mul(dx * sp, diag)
    p.vy = fx.mul(dy * sp, diag)
  end
end

-- Advance one player's movement by one tick. Pure fixed-point; deterministic.
-- G3 behavior is unchanged when the player has no ball; with the ball, the
-- A+B jump is replaced by the G4 context action (resolver below).
local function step_player(p, prev_mask, mask, tick, has_ball)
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
  -- With possession, A+B is a G4 context action (float / lift / jump-with-ball)
  -- resolved after movement; the plain G3 jump never fires for a carrier.
  local ab_held = input.has(mask, "a") and input.has(mask, "b")
  local ab_new = ab_held and not (input.has(prev_mask, "a") and input.has(prev_mask, "b"))
  local grounded = (p.z == 0 and p.vz == 0)
  if ab_new and grounded and p.land_timer == 0 and not has_ball then
    takeoff(p, dir, dx, dy)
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

-- G4 context actions (REFERENCE_SPEC §4). Resolved AFTER movement so the
-- current tick's facing / gait / position are authoritative. Deterministic
-- precedence per player:
--   1. A+B edge (both held, >=1 newly pressed):
--        with ball, grounded: dash or u/d direction -> jump WITH ball (keep
--          control); horizontal walk direction -> heel lift (release);
--          no direction -> vertical float (release).
--        without ball: the plain G3 jump (handled in step_player).
--      A+B always cancels pending single-button intents: it can NEVER fire a
--      separate pass and shot.
--   2. single A intent, AB_WINDOW ticks after the press (staggered A+B within
--      the window was consumed above): pass with ball; minimal slide-tackle
--      steal near an opposing carrier; first-touch pass on a reachable free
--      ball; otherwise nothing.
--   3. single B intent, same window: shot with ball / on a reachable free
--      ball; otherwise nothing (shoulder tackle is G8).
-- Kicks/tackles require grounded + landing recovery complete + action recovery
-- complete (review F-02: one eligibility contract for every A/B/A+B ball
-- action, matching the G3 jump's landing gate). Aerial actions are G9. The
-- slide-tackle steal additionally requires a GROUNDED carrier and a ball at
-- foot-control height: a grounded slide cannot reach an airborne carrier's
-- carried ball. In G4 training every other player is an opponent (teams G5+).
local function can_kick_free(b, p, tick)
  if b.owner ~= 0 or b.z > balldata.PICKUP_MAX_Z then return false end
  if b.lock_player == p.id and (tick - b.lock_tick) <= balldata.KICK_LOCK then
    return false
  end
  return ballmod.dist2(b.x, b.y, p.x, p.y) <= balldata.radius2(balldata.KICK_RADIUS)
end

local function do_pass(world, p, fdx, fdy, tick)
  local b = world.ball
  if b.owner == p.id then
    ballmod.kick(b, p.id, fdx, fdy, balldata.PASS_SPEED, balldata.PASS_VZ, tick)
    p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
  elseif b.owner ~= 0 then
    -- Minimal slide-tackle steal: direct transfer, no knockdown (G8).
    -- Grounded reach only (review F-02): the carrier must be grounded and the
    -- ball at foot-control height (same height model as pickup). An airborne
    -- carrier's carried ball is unreachable; aerial combat is G9.
    local carrier = world.players[b.owner]
    if carrier.z == 0 and carrier.vz == 0
        and b.z <= balldata.PICKUP_MAX_Z
        and ballmod.dist2(b.x, b.y, p.x, p.y) <= balldata.radius2(balldata.TACKLE_RANGE) then
      ballmod.give(b, p.id)
      p.action, p.action_timer = balldata.ACTION.SLIDE, balldata.SLIDE_TICKS
    end
  elseif can_kick_free(b, p, tick) then
    ballmod.kick(b, p.id, fdx, fdy, balldata.PASS_SPEED, balldata.PASS_VZ, tick)
    p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
  end
end

local function do_shot(world, p, fdx, fdy, tick)
  local b = world.ball
  if b.owner == p.id or can_kick_free(b, p, tick) then
    ballmod.kick(b, p.id, fdx, fdy, balldata.SHOT_SPEED, balldata.SHOT_VZ, tick)
    p.action, p.action_timer = balldata.ACTION.SHOOT, balldata.KICK_RECOVER
  end
end

local function resolve_actions(world, prev_masks, masks, tick)
  local b = world.ball
  for i, p in ipairs(world.players) do
    local mask, prev = masks[i], prev_masks[i]
    local a_now, b_now = input.has(mask, "a"), input.has(mask, "b")
    local a_new = a_now and not input.has(prev, "a")
    local b_new = b_now and not input.has(prev, "b")
    if a_new then p.pend_a = tick end
    if b_new then p.pend_b = tick end

    local dx, dy = movement.dir_from_mask(mask, input)
    local dir = movement.octant(dx, dy)
    local face = (dir >= 0) and dir or p.face
    local fdx, fdy = balldata.face_dir(face)
    local grounded = (p.z == 0 and p.vz == 0)
    local has_ball = (b.owner == p.id)

    local ab_new = a_now and b_now
      and not (input.has(prev, "a") and input.has(prev, "b"))
    if ab_new then
      -- A+B consumes any pending single-button intents (precedence rule 1).
      p.pend_a, p.pend_b = -1000, -1000
      -- Review F-02: context actions obey the same eligibility contract as
      -- single-button kicks and the G3 jump -- grounded, landing recovery
      -- complete, action recovery complete. No float/heel-lift/jump-with-ball
      -- out of a landing crouch or a kick/slide pose.
      if has_ball and grounded and p.land_timer == 0 and p.action_timer == 0 then
        if dir >= 0 and (p.gait >= movement.GAIT_DASH or dy ~= 0) then
          -- Jump WITH ball (u/d direction, or any direction while dashing):
          -- G3 takeoff, control kept; the ball is carried while airborne.
          takeoff(p, dir, dx, dy)
        elseif dx ~= 0 then
          -- Heel lift: release the ball sideways-up (DOCUMENTED f/b+A+B).
          ballmod.kick(b, p.id, (dx > 0) and 1 or -1, 0,
            balldata.HEEL_SPEED, balldata.HEEL_VZ, tick)
          p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
        else
          -- Vertical float: release straight up (DOCUMENTED A+B, no direction).
          ballmod.kick(b, p.id, 0, 0, 0, balldata.FLOAT_VZ, tick)
          p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
        end
      end
      -- Without possession the G3 jump already ran in step_player.
    end

    -- Single-button intents expire after the combo window (precedence 2/3).
    -- Review F-02: landing recovery gates kicks too (the crouch is a recovery
    -- state, same contract as the A+B context actions above).
    if p.pend_a >= 0 and (tick - p.pend_a) >= balldata.AB_WINDOW then
      p.pend_a = -1000
      if grounded and p.land_timer == 0 and p.action_timer == 0 then
        do_pass(world, p, fdx, fdy, tick)
      end
    end
    if p.pend_b >= 0 and (tick - p.pend_b) >= balldata.AB_WINDOW then
      p.pend_b = -1000
      if grounded and p.land_timer == 0 and p.action_timer == 0 then
        do_shot(world, p, fdx, fdy, tick)
      end
    end

    if p.action_timer > 0 then
      p.action_timer = p.action_timer - 1
      if p.action_timer == 0 then p.action = balldata.ACTION.NONE end
    end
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
        -- G4: stale single-button intents from before the pause are cleared
        -- too (same F-02 principle: paused input must not fire delayed actions).
        p.pend_a = -1000
        p.pend_b = -1000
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
  local b = world.ball
  for i, p in ipairs(world.players) do -- deterministic id-ascending order
    step_player(p, prev[i], masks[i], world.tick, b.owner == p.id)
  end
  -- G4: context actions (post-movement facing/gait), then ball physics, then
  -- pickup. All deterministic id-ascending; render never feeds back.
  resolve_actions(world, prev, masks, world.tick)
  if b.owner ~= 0 then
    ballmod.step_held(b, world.players[b.owner], world.tick)
  else
    ballmod.step_free(b, world.tick)
  end
  ballmod.resolve_pickup(b, world.players, world.tick)
  -- Camera follows the controlled player's GROUND position (player 1), as
  -- approved in G2/G3. G4 PROVISIONAL extension (original free-ball camera
  -- logic UNKNOWN, queue #1/#3): while the ball is FREE and moving/flying,
  -- the camera follows the ball's ground position instead, so passes/shots
  -- stay readable; a resting or possessed ball returns follow to player 1.
  -- Elevation (z) never feeds the camera. Pure sim state; paused ticks freeze it.
  local target = world.players[1]
  if b.owner == 0 and (b.vx ~= 0 or b.vy ~= 0 or b.z > 0 or b.vz ~= 0) then
    target = b
  end
  camera.follow(world.cam, target)
  return world
end

-- Seeded random draw helper for future systems and tests.
function sim.roll(world, n)
  return rng.int(world.rng, n)
end

return sim

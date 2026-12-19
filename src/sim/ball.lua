-- GOL4 deterministic ball simulation (G4). Pure fixed-point; no love, no
-- wall-clock, no render feedback. Runs headless. All tuning constants live in
-- src/data/ball.lua (PROVISIONAL/ESTIMATED, measurement queue #3).
--
-- Model (DOCUMENTED shape, S1/S4/S9/S10; numbers ESTIMATED):
--   * free ball: fixed-point X/Y/Z, gravity, bounce restitution, ground
--     friction, air drag, bounce->roll->rest transitions, playable-boundary
--     clamp + first-crossing out-of-play event (set pieces are G5);
--   * possession: explicit owner; field players control with their FEET
--     (only keepers catch, S4 — keeper mechanics are G7). Pickup is
--     height-aware and grounded-only; simultaneous pickup resolves by nearest
--     distance then lowest player id (deterministic);
--   * dribbling: periodic touches toward a lead point at EUCLIDEAN reach ahead
--     of the owner (cadence per gait; diagonal lead normalized, review F-01),
--     NOT rigid attachment; control is lost when the ball leaves the control
--     radius (sharp turns at speed);
--   * jump-with-ball carries the ball; float/heel-lift release it.

local fx = require("src.sim.fixed")
local balldata = require("src.data.ball")
local movement = require("src.data.movement")
local pitch = require("src.data.pitch")
local matchdata = require("src.data.match")
local feel = require("src.data.feel")

local ball = {}

-- Pure geometry helpers (re-exported from data/ball for sim-side callers).
ball.dist2 = balldata.dist2
ball.radius2 = balldata.radius2

-- Octant-snapped aim unit vector for targeted kicks (review F-06). Chooses the
-- nearest of the eight arcade kick directions to the target vector (dx, dy)
-- using the 22.5-degree octant boundaries: tan(22.5) = sqrt(2)-1 ~ 106/256
-- (balldata.AIM_TAN22). Per-axis sign snapping turned any tiny vertical offset
-- into a 45-degree kick; this keeps a mostly-horizontal target horizontal (and
-- mostly-vertical vertical) so passes/shots meaningfully reach the selected
-- teammate / goal mouth while preserving the original 8-direction character.
-- Ties on a boundary resolve toward the cardinal axis. Pure integer math.
function ball.aim_unit(dx, dy)
  if dx == 0 and dy == 0 then return 0, 0 end
  local sx = (dx > 0) and 1 or (dx < 0) and -1 or 0
  local sy = (dy > 0) and 1 or (dy < 0) and -1 or 0
  local ax, ay = math.abs(dx), math.abs(dy)
  if ax == 0 then return 0, sy end
  if ay == 0 then return sx, 0 end
  if ay * fx.SCALE <= ax * balldata.AIM_TAN22 then return sx, 0 end
  if ax * fx.SCALE <= ay * balldata.AIM_TAN22 then return 0, sy end
  return sx, sy
end

local X_MIN = fx.from_int(pitch.PLAY_X0)
local X_MAX = fx.from_int(pitch.PLAY_X1)
local Y_MIN = fx.from_int(pitch.PLAY_Y0)
local Y_MAX = fx.from_int(pitch.PLAY_Y1)

function ball.new()
  return {
    x = fx.from_int(balldata.START_X),
    y = fx.from_int(balldata.START_Y),
    z = 0,
    vx = 0, vy = 0, vz = 0,
    px = fx.from_int(balldata.START_X), -- render interpolation only
    py = fx.from_int(balldata.START_Y),
    pz = 0,
    owner = 0,                  -- player id, 0 = free
    state = balldata.STATE.ROLL,
    touch_timer = 0,            -- ticks until the next dribble touch
    lock_player = 0,            -- kicker who cannot re-acquire until lock expires
    lock_tick = -1000,
    last_touch = 0,             -- last player to touch the ball (0 = none)
    -- F-08: tick the current owner acquired the ball (match-only AI tackle grace;
    -- inert -1000 in training). Canonical: it gates future AI tackle decisions.
    settle = -1000,
    -- Environmental hooks (G11/G12): canonical flags, no G4 mechanics.
    wet = balldata.WET_DEFAULT,
    electrified = balldata.ELECTRIFIED_DEFAULT,
    buried = balldata.BURIED_DEFAULT,
    -- Out-of-play boundary event (G5 set pieces consume this; review F-03).
    -- The FIRST free-ball crossing is recorded and kept until consume_out();
    -- later contacts never overwrite it. out_x/out_y are the clamped crossing
    -- position, out_z the elevation at the crossing tick, out_player the
    -- last-touch identity. All fields are canonical (future-affecting).
    out_side = balldata.OUT.NONE,
    out_tick = -1000,
    out_x = 0,
    out_y = 0,
    out_z = 0,
    out_player = 0,
    -- G5: swept goal-line crossing record (paired with the FIRST out event).
    -- line_y/line_z are interpolated AT the goal-line plane (not the clamped
    -- end position), so goal-mouth / crossbar tests use the actual crossing.
    -- Canonical; consumed/cleared by the match rules. NONE when no crossing.
    line_side = balldata.OUT.NONE,
    line_tick = -1000,
    line_y = 0,
    line_z = 0,
  }
end

-- G5: record a swept goal-line crossing for the FIRST boundary event. Uses the
-- pre-step position (px/py/pz) and the post-step, pre-clamp position (x/y/z) to
-- interpolate the exact y/z at the goal-line plane. Only records while no out
-- event is pending, so it stays paired with that event. Pure fixed-point.
local function line_cross(b, tick)
  if b.out_side ~= balldata.OUT.NONE then return end
  local x0, x1 = b.px, b.x
  local side, plane = balldata.OUT.NONE, 0
  if x0 >= X_MIN and x1 < X_MIN then
    side, plane = balldata.OUT.LEFT, X_MIN
  elseif x0 <= X_MAX and x1 > X_MAX then
    side, plane = balldata.OUT.RIGHT, X_MAX
  end
  if side == balldata.OUT.NONE then return end
  local dx = x1 - x0
  if dx == 0 then return end
  local t = fx.clamp(fx.div(plane - x0, dx), 0, fx.from_int(1))
  b.line_side, b.line_tick = side, tick
  b.line_y = b.py + fx.mul(b.y - b.py, t)
  b.line_z = b.pz + fx.mul(b.z - b.pz, t)
end

-- Consume/clear the swept goal-line record (match rules). Returns the record or
-- nil. The ONLY way line fields are cleared besides repositioning.
function ball.consume_line(b)
  if b.line_side == balldata.OUT.NONE then return nil end
  local ev = { side = b.line_side, tick = b.line_tick, y = b.line_y, z = b.line_z }
  b.line_side, b.line_tick = balldata.OUT.NONE, -1000
  b.line_y, b.line_z = 0, 0
  return ev
end

-- G5: clear all motion / possession / boundary hooks for a fresh placement
-- (kickoff / set piece). Keeps the G4 environmental flags (wet/electrified/buried)
-- and last_touch identity. The caller sets position + owner afterwards.
function ball.reset_placement(b)
  b.z, b.vz = 0, 0
  b.vx, b.vy = 0, 0
  b.touch_timer = 0
  b.lock_player, b.lock_tick = 0, -1000
  b.settle = -1000 -- F-08: fresh placement clears the acquisition grace stamp
  b.out_side, b.out_tick = balldata.OUT.NONE, -1000
  b.out_x, b.out_y, b.out_z, b.out_player = 0, 0, 0, 0
  b.line_side, b.line_tick = balldata.OUT.NONE, -1000
  b.line_y, b.line_z = 0, 0
  b.state = balldata.STATE.HELD
end

-- Clamp a free ball to the playable rectangle; record the FIRST boundary
-- crossing as a pending out-of-play event (review F-03). PROVISIONAL boundary
-- behavior (wall-stop) until G5 rules: the event contract, not the stop, is
-- the milestone deliverable. A pending event is never overwritten by later
-- contacts; only consume_out() clears it. Simultaneous corner crossings
-- resolve deterministically to the goal-line side (x axis checked first) --
-- a PROVISIONAL resolution rule; G5 may refine it using out_player.
local function clamp_free(b, tick)
  local side = balldata.OUT.NONE
  if b.x < X_MIN then
    b.x, b.vx = X_MIN, 0
    side = balldata.OUT.LEFT
  elseif b.x > X_MAX then
    b.x, b.vx = X_MAX, 0
    side = balldata.OUT.RIGHT
  end
  if b.y < Y_MIN then
    b.y, b.vy = Y_MIN, 0
    if side == balldata.OUT.NONE then side = balldata.OUT.FAR end
  elseif b.y > Y_MAX then
    b.y, b.vy = Y_MAX, 0
    if side == balldata.OUT.NONE then side = balldata.OUT.NEAR end
  end
  if side ~= balldata.OUT.NONE and b.out_side == balldata.OUT.NONE then
    b.out_side, b.out_tick = side, tick
    b.out_x, b.out_y, b.out_z = b.x, b.y, b.z
    b.out_player = b.last_touch
  end
end

-- Consume the pending out-of-play event (G5 set-piece placement). Returns
-- { side, tick, x, y, z, player } with the recorded crossing data, or nil when
-- nothing is pending, and resets the hook so the next crossing records a fresh
-- event. This is the ONLY way a pending event is cleared (review F-03: no
-- accidental overwrite, no silent loss before consumption).
function ball.consume_out(b)
  if b.out_side == balldata.OUT.NONE then return nil end
  local ev = {
    side = b.out_side,
    tick = b.out_tick,
    x = b.out_x,
    y = b.out_y,
    z = b.out_z,
    player = b.out_player,
  }
  b.out_side, b.out_tick = balldata.OUT.NONE, -1000
  b.out_x, b.out_y, b.out_z = 0, 0, 0
  b.out_player = 0
  return ev
end

-- Possessed ball: clamp to the playable rectangle WITHOUT recording a boundary
-- event. Whether a carrier can dribble the ball out of play is a G5 rules
-- decision (original behavior UNKNOWN); the G4 contract covers free-ball
-- crossings only. A pending free-ball event is untouched while the ball is held.
local function clamp_held(b)
  b.x = fx.clamp(b.x, X_MIN, X_MAX)
  b.y = fx.clamp(b.y, Y_MIN, Y_MAX)
end

-- One tick of FREE-ball physics (ground roll or ballistic flight).
function ball.step_free(b, tick)
  b.px, b.py, b.pz = b.x, b.y, b.z
  if b.z > 0 or b.vz ~= 0 then
    -- Ballistic flight: gravity + mild per-axis air drag.
    b.vz = b.vz - balldata.GRAVITY
    b.z = b.z + b.vz
    b.vx = movement.approach(b.vx, 0, balldata.AIR_DRAG)
    b.vy = movement.approach(b.vy, 0, balldata.AIR_DRAG)
    b.x = b.x + b.vx
    b.y = b.y + b.vy
    if b.z <= 0 then
      b.z = 0
      local impact = -b.vz
      local rebound = fx.mul(impact, balldata.BOUNCE_REST)
      if rebound >= balldata.BOUNCE_MIN_VZ then
        -- Bounce: restitution + horizontal damping.
        b.vz = rebound
        b.vx = fx.mul(b.vx, balldata.BOUNCE_HDAMP)
        b.vy = fx.mul(b.vy, balldata.BOUNCE_HDAMP)
      else
        -- Too slow to bounce again: settle into rolling.
        b.vz = 0
      end
    end
    b.state = (b.z > 0 or b.vz ~= 0) and balldata.STATE.FLY or balldata.STATE.ROLL
  else
    -- Ground roll: friction toward rest, snap below REST_EPS.
    b.vx = movement.approach(b.vx, 0, balldata.ROLL_FRICTION)
    b.vy = movement.approach(b.vy, 0, balldata.ROLL_FRICTION)
    if math.abs(b.vx) < balldata.REST_EPS and math.abs(b.vy) < balldata.REST_EPS then
      b.vx, b.vy = 0, 0
    end
    b.x = b.x + b.vx
    b.y = b.y + b.vy
    b.state = balldata.STATE.ROLL
  end
  line_cross(b, tick)
  clamp_free(b, tick)
end

-- Kick impulse (pass / shot / float / heel lift / free-ball first touch).
-- Releases possession and locks the kicker out of re-acquiring for KICK_LOCK
-- ticks; other players may intercept immediately. Per-axis diagonal speed is
-- the classic Technos model (consistent with movement.DIAG = 1).
function ball.kick(b, kicker, dx, dy, speed, vz, tick)
  b.vx = dx * speed
  b.vy = dy * speed
  b.vz = vz
  b.owner = 0
  b.lock_player = kicker
  b.lock_tick = tick
  b.last_touch = kicker
  b.touch_timer = 0
  b.state = (vz ~= 0 or b.z > 0) and balldata.STATE.FLY or balldata.STATE.ROLL
end

-- Direct possession transfer (minimal slide-tackle steal; no knockdown — G8).
function ball.give(b, player_id)
  b.owner = player_id
  b.state = balldata.STATE.HELD
  b.touch_timer = 0
  b.lock_player = 0
  b.lock_tick = -1000
  b.last_touch = player_id
end

-- Height-aware, grounded-only pickup eligibility for one player. G5: the
-- goalkeeper (p.is_gk) catches with a larger reach/height (only keeper catches,
-- DOCUMENTED S4; full keeper mechanics G7). Field players use the G4 foot model.
-- G5 rescue live-pass protection, ONE rule shared by pickup (eligible) and by
-- kicks at action resolution (ball.can_kick, review R3): while a pass is live,
-- the receiver's teammates let it run through, and nobody but the receiver
-- touches it within KICK_GRACE ticks of the kick. pass_to is 0 in training and
-- outside a live pass, so this never applies there.
local function pass_blocks(b, p, tick, pass_to, pass_team, tune)
  if pass_to == 0 or p.id == pass_to then return false end
  if pass_team == p.team then return true end
  return (tick - b.lock_tick) < tune.KICK_GRACE
end

local function eligible(b, p, tick, pass_to, pass_team, tune)
  tune = tune or feel
  if p.down_timer > 0 or p.getup_timer > 0 then return false end -- incapacitated (F-01)
  if p.z ~= 0 or p.vz ~= 0 then return false end -- feet only, no aerial grabs
  local max_z = p.is_gk and matchdata.GK_CATCH_MAX_Z or balldata.PICKUP_MAX_Z
  local radius = p.is_gk and matchdata.GK_CATCH_RADIUS or balldata.PICKUP_RADIUS
  -- G5 rescue: the intended receiver of a live pass reaches a little further
  -- (match only; pass_to is 0 in training and outside a live pass).
  if pass_to ~= 0 and p.id == pass_to and not p.is_gk then radius = tune.RECEIVE_PICKUP end
  -- Profiles: an opponent has to get closer to cut out a live pass.
  if pass_to ~= 0 and p.team ~= pass_team and not p.is_gk then
    radius = tune.INTERCEPT_RADIUS or radius
  end
  -- G5 rescue: other teammates of the receiver let a live pass run through to
  -- it (no team-mate "stealing" the pass in the lane). Opponents still intercept.
  if pass_blocks(b, p, tick, pass_to, pass_team, tune) then return false end
  if b.z > max_z then return false end
  if b.lock_player == p.id and (tick - b.lock_tick) <= balldata.KICK_LOCK then
    return false
  end
  return ball.dist2(b.x, b.y, p.x, p.y) <= balldata.radius2(radius)
end

-- Resolve pickup of a free ball: nearest eligible player wins; exact distance
-- ties break by lowest player id (players iterate id-ascending). Deterministic.
function ball.resolve_pickup(b, players, tick, pass_to, tune)
  if b.owner ~= 0 then return nil end
  pass_to = pass_to or 0
  local pass_team = (pass_to ~= 0 and players[pass_to]) and players[pass_to].team or -1
  local best, best_d2 = nil, nil
  for _, p in ipairs(players) do
    if eligible(b, p, tick, pass_to, pass_team, tune) then
      local d2 = ball.dist2(b.x, b.y, p.x, p.y)
      if not best or d2 < best_d2 then
        best, best_d2 = p, d2
      end
    end
  end
  if best then
    ball.give(b, best.id)
    return best.id
  end
  return nil
end

-- Place the ball at the owner's feet (idle control / carry). Facing offset.
local function at_feet(b, p)
  local dx, dy = balldata.face_dir(p.face)
  b.x = p.x + dx * balldata.FOOT_OFF * fx.SCALE
  b.y = p.y + dy * balldata.FOOT_OFF * fx.SCALE
  b.vx, b.vy = 0, 0
  clamp_held(b)
end

-- F-07: a direct steal must land the ball at the stealer's feet. The human
-- slide reach measures to the ball OR the carrier, so ownership can transfer
-- while the ball is on the far side of the carrier (beyond CONTROL_RADIUS);
-- without placement, step_held would instantly pop it loose again.
ball.place_at_feet = at_feet

-- One tick of POSSESSED-ball control (dribble touches / carry / idle).
-- Returns true if control was lost this tick (ball becomes free).
function ball.step_held(b, p, _tick)
  b.px, b.py, b.pz = b.x, b.y, b.z
  if p.z > 0 or p.vz ~= 0 then
    -- Jump WITH ball: carried at the owner's feet, elevation follows.
    local dx, dy = balldata.face_dir(p.face)
    b.x = p.x + dx * balldata.FOOT_OFF * fx.SCALE
    b.y = p.y + dy * balldata.FOOT_OFF * fx.SCALE
    b.z = p.z
    b.vx, b.vy, b.vz = p.vx, p.vy, p.vz
    clamp_held(b)
    b.state = balldata.STATE.HELD
    return false
  end
  b.z, b.vz = 0, 0

  -- Control loss: ball left the control radius (e.g. sharp turn at speed).
  if ball.dist2(b.x, b.y, p.x, p.y) > balldata.radius2(balldata.CONTROL_RADIUS) then
    b.owner = 0
    b.state = balldata.STATE.ROLL
    return true
  end

  local moving = (p.vx ~= 0 or p.vy ~= 0)
  if not moving then
    -- Idle: ball rests at the feet (stationary control, not a touch).
    at_feet(b, p)
    b.touch_timer = 0
    b.state = balldata.STATE.HELD
    return false
  end

  -- Dribble touch cadence by gait tier (walk/dash/hustle).
  b.touch_timer = b.touch_timer - 1
  if b.touch_timer <= 0 then
    local gait = p.gait >= movement.GAIT_WALK and p.gait or movement.GAIT_WALK
    local period = balldata.TOUCH_PERIOD[gait] or balldata.TOUCH_PERIOD[1]
    local dx, dy = balldata.face_dir(p.face)
    -- Touch toward a lead point at EUCLIDEAN DRIBBLE_REACH ahead of the owner
    -- (review F-01): diagonal facings scale each axis by DIAG_LEAD ~ 1/sqrt(2)
    -- so the target stays inside the Euclidean control radius. Velocity =
    -- owner velocity + (target - ball) / period. The ball stays ahead but
    -- inside the control radius; friction between touches shrinks the lead.
    local reach = balldata.DRIBBLE_REACH * fx.SCALE
    if dx ~= 0 and dy ~= 0 then
      reach = fx.mul(reach, balldata.DIAG_LEAD)
    end
    local tx = p.x + dx * reach
    local ty = p.y + dy * reach
    local per = fx.from_int(period)
    b.vx = p.vx + fx.div(tx - b.x, per)
    b.vy = p.vy + fx.div(ty - b.y, per)
    b.touch_timer = period
    b.last_touch = p.id
  end
  -- Ground roll between touches (friction + boundary).
  b.vx = movement.approach(b.vx, 0, balldata.ROLL_FRICTION)
  b.vy = movement.approach(b.vy, 0, balldata.ROLL_FRICTION)
  b.x = b.x + b.vx
  b.y = b.y + b.vy
  clamp_held(b)
  b.state = balldata.STATE.HELD
  -- Re-check control after the touch integration.
  if ball.dist2(b.x, b.y, p.x, p.y) > balldata.radius2(balldata.CONTROL_RADIUS) then
    b.owner = 0
    b.state = balldata.STATE.ROLL
    return true
  end
  return false
end

-- G5 rescue: MATCH-mode dribble (src/data/feel.lua; training keeps the G4
-- step_held above, byte-identical). The ball stays under control while
-- turning: it swings around the feet at BALL_FOLLOW px/tick toward a lead point
-- in the facing direction instead of popping loose. The touch cycle pushes the
-- lead out to TOUCH_LEAD and lets it shrink back to FOOT_LEAD, so the dribble
-- still reads as touches. Control is lost only to tackles / knockdowns / kicks.
function ball.step_held_match(b, p, tick, tune)
  tune = tune or feel
  b.px, b.py, b.pz = b.x, b.y, b.z
  if p.z > 0 or p.vz ~= 0 then
    return ball.step_held(b, p, tick) -- jump WITH ball: unchanged carry
  end
  b.z, b.vz = 0, 0
  local moving = (p.vx ~= 0 or p.vy ~= 0)
  local lead = tune.FOOT_LEAD
  if moving then
    local gait = p.gait >= movement.GAIT_WALK and p.gait or movement.GAIT_WALK
    local period = tune.TOUCH_PERIOD[gait] or tune.TOUCH_PERIOD[1]
    b.touch_timer = b.touch_timer - 1
    if b.touch_timer <= 0 or b.touch_timer > period then
      b.touch_timer = period
      b.last_touch = p.id
    end
    -- the lead shrinks linearly from TOUCH_LEAD (just touched) to FOOT_LEAD
    lead = tune.FOOT_LEAD + math.floor((tune.TOUCH_LEAD - tune.FOOT_LEAD) * b.touch_timer / period)
  else
    b.touch_timer = 0
  end
  local dx, dy = balldata.face_dir(p.face)
  local reach = lead * fx.SCALE
  if dx ~= 0 and dy ~= 0 then reach = fx.mul(reach, balldata.DIAG_LEAD) end
  -- offset of the ball from the feet (last tick), swung toward the target offset
  local rx, ry = b.x - p.px, b.y - p.py
  local step = tune.BALL_FOLLOW * fx.SCALE
  rx = movement.approach(rx, dx * reach, step)
  ry = movement.approach(ry, dy * reach, step)
  local nx, ny = p.x + rx, p.y + ry
  b.vx, b.vy = nx - b.x, ny - b.y
  b.x, b.y = nx, ny
  clamp_held(b)
  b.state = balldata.STATE.HELD
  return false
end

-- exported for the pickup-rule regressions (tests/test_rescue.lua)
ball.eligible = eligible

-- May player p kick the FREE ball this tick (first-time pass / shot)? The G4
-- reach + own-kick lock, plus (review R3) the same live-pass protection as
-- pickup, enforced at action resolution. Training: pass_to = 0 -> the G4 rule.
function ball.can_kick(b, p, tick, pass_to, pass_team, tune)
  if b.owner ~= 0 or b.z > balldata.PICKUP_MAX_Z then return false end
  if b.lock_player == p.id and (tick - b.lock_tick) <= balldata.KICK_LOCK then
    return false
  end
  if pass_blocks(b, p, tick, pass_to or 0, pass_team or -1, tune or feel) then return false end
  return ball.dist2(b.x, b.y, p.x, p.y) <= balldata.radius2(balldata.KICK_RADIUS)
end

return ball

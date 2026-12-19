-- GOL4 deterministic simulation core (G1 foundation, G2 pitch/camera, G3
-- movement, G4 ball physics & dribbling, G5 playable match).
--
-- Pure function of (initial state, seed, ordered per-tick input masks).
-- Fixed 60 Hz tick; integer/fixed-point math only; no wall-clock, no love,
-- no render/audio feedback. Runs headless (see tests/ and tools/replay.lua).
--
-- Two modes:
--   * TRAINING (default, sim.new{players=N}): the G1-G4 world. One entity per
--     local controller (1..4), no teams / AI / match. Behavior is UNCHANGED from
--     G4 so the committed G1-G4 replays stay byte-identical (modulo the v7
--     canonical serialization growth).
--   * MATCH (sim.new{match=true}): G5. Twelve entities (two 6-player rosters),
--     one human-controlled captain (controller 1) + minimal AI for the rest,
--     a deterministic match state machine (kickoff/play/goal/restart/half-time/
--     full-time), the never-stopping clock + provisional stoppage, goal detection
--     through the goal mouth, set pieces, scoring, switching and minimal combat.
--     Controller slots (1..4) are separate from entity ids; G5 uses one slot.
--
-- G3 movement (src/data/movement.lua, PROVISIONAL pending queue #2) and G4 ball
-- (src/sim/ball.lua + src/data/ball.lua, PROVISIONAL pending queue #3) are reused
-- verbatim. G5 match/AI/combat tuning is PROVISIONAL (src/data/match.lua).
--
-- Match tempo comes from world.tune (src/data/profiles.lua): one engine, three
-- profiles. sim.new{match=true, profile="classic"|"balanced"|"fast",
-- control="auto"|"captain"}; the defaults are fast + auto (the G5 rescue).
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
local md = require("src.data.match")
local matchmod = require("src.sim.match")
local aimod = require("src.sim.ai")
local profiles = require("src.data.profiles")
local play = require("src.sim.play")

local sim = {}

sim.TICK_HZ = 60

sim.X_MIN = fx.from_int(pitch.PLAY_X0)
sim.X_MAX = fx.from_int(pitch.PLAY_X1)
sim.Y_MIN = fx.from_int(pitch.PLAY_Y0)
sim.Y_MAX = fx.from_int(pitch.PLAY_Y1)

local ONE = fx.from_int(1)

local function start_x(i)
  return fx.from_int(pitch.CENTER_X + 32 * (i - 1))
end

-- Shared per-entity field defaults (canonical). Training uses team 0.
local function base_fields(id, x, y, rank)
  return {
    id = id,
    x = x, y = y, z = 0,
    vx = 0, vy = 0, vz = 0,
    px = x, py = y, pz = 0,
    mask = 0,
    face = 2,
    gait = movement.GAIT_IDLE,
    state = movement.STATE.IDLE,
    tap_dir = -1, tap_tick = -1000,
    last_dir_tick = -1000,
    land_timer = 0,
    run_rank = rank,
    pend_a = -1000, pend_b = -1000,
    action = balldata.ACTION.NONE,
    action_timer = 0,
    -- G5 canonical match/AI/combat fields (default inert in training).
    team = 0, slot = 0, role = "", is_gk = false,
    name = "", number = 0, kit = id, power = 0,
    home_x = x, home_y = y, attack_dir = 0,
    ai_mask = 0, ai_tx = x, ai_ty = y, ai_decide = -1000,
    ai_rel = 0, ai_hold = 0, ai_action = 0,
    -- F-08 canonical AI fairness fields (inert in training: no AI runs there).
    ai_tackle = -1000, -- tick of this AI player's last tackle attempt (cooldown)
    ai_gait = movement.GAIT_IDLE, -- desired gait tier for the current AI role
    ai_intent = 0, -- F-08 delta: committed AI action kind (revalidated at resolution)
    ai_target = 0, -- G5 rescue: forced AI / keeper pass receiver (inert in training)
    down_timer = 0, getup_timer = 0,
    slide_timer = 0, -- F-07 active human slide window (match only; inert in training)
    dive_timer = 0, -- review R1: keeper dive (never a tackle; inert in training)
  }
end

function sim.new(opts)
  opts = opts or {}
  local seed = opts.seed or 0
  local world = {
    tick = 0,
    paused = false,
    rng = rng.new(seed),
    players = {},
    ball = ballmod.new(),
    last_events = {},
    cam = camera.new(),
    match = nil,
    controlled = 0,
    controllers = 0,
  }
  if opts.match then
    world.controllers = opts.controllers or 1
    assert(world.controllers >= 1 and world.controllers <= input.MAX_PLAYERS,
      "controllers must be 1..4")
    world.tune = profiles.get(opts.profile or "fast")
    matchmod.setup(world, opts)
    world._ctrl_prev = {}
    for i = 1, world.controllers do world._ctrl_prev[i] = 0 end
    return world
  end
  local players = opts.players or 1
  assert(players == math.floor(players) and players >= 1 and players <= input.MAX_PLAYERS,
    "players must be 1..4")
  world.controllers = players
  for i = 1, players do
    local x, y = start_x(i), fx.from_int(pitch.CENTER_Y)
    local rank = (opts.ranks and opts.ranks[i]) or movement.DEFAULT_RANKS[i] or "B"
    assert(movement.valid_rank(rank),
      "invalid run rank for player " .. i .. ": " .. tostring(rank) .. " (expected A-D)")
    world.players[i] = base_fields(i, x, y, rank)
  end
  world._ctrl_prev = {}
  for i = 1, players do world._ctrl_prev[i] = 0 end
  return world
end

local function clamp_pos(p)
  p.x = fx.clamp(p.x, sim.X_MIN, sim.X_MAX)
  p.y = fx.clamp(p.y, sim.Y_MIN, sim.Y_MAX)
  if p.x <= sim.X_MIN and p.vx < 0 then p.vx = 0 end
  if p.x >= sim.X_MAX and p.vx > 0 then p.vx = 0 end
  if p.y <= sim.Y_MIN and p.vy < 0 then p.vy = 0 end
  if p.y >= sim.Y_MAX and p.vy > 0 then p.vy = 0 end
end

-- Ground speed for a gait tier. Training: the G3 PROVISIONAL tiers (unchanged).
-- Match (G5 rescue, src/data/feel.lua): jog / sprint / burst with the run-rank
-- RUN multiplier, and a carry penalty while dribbling.
-- `ai`: AI entities sprint at their own (profile) speed.
local function gait_speed(p, gait, tune, has_ball, ai)
  if not tune then return movement.tier_speed(gait, p.run_rank) end
  if gait == movement.GAIT_IDLE then return 0 end
  local base = tune.JOG_SPEED
  if gait == movement.GAIT_DASH then base = ai and tune.AI_SPRINT or tune.SPRINT_SPEED
  elseif gait == movement.GAIT_HUSTLE then base = tune.BURST_SPEED end
  local sp = fx.mul(base, movement.RUN_MULT[p.run_rank])
  if has_ball then sp = fx.mul(sp, tune.CARRY_MULT) end
  return sp
end

local function takeoff(p, dir, dx, dy, tune)
  p.vz = movement.JUMP_VZ
  if dir >= 0 then
    local gait = p.gait >= movement.GAIT_WALK and p.gait or movement.GAIT_WALK
    local sp = gait_speed(p, gait, tune, false)
    local diag = (dx ~= 0 and dy ~= 0) and movement.DIAG or ONE
    p.vx = fx.mul(dx * sp, diag)
    p.vy = fx.mul(dy * sp, diag)
  end
end

-- G5 minimal knockdown (full combat G8). Incapacitated, then a get-up crouch.
-- Consistent possession loss (review F-01): a knocked-down carrier drops the
-- ball at its feet; stale action intents and tap memory are cleared so nothing
-- fires during incapacity or leaks out after recovery.
local function knockdown(world, p)
  p.down_timer = md.DOWN_TICKS
  p.getup_timer = 0
  p.slide_timer = 0 -- F-07: a downed player never keeps sliding
  p.dive_timer = 0
  p.vx, p.vy, p.vz = 0, 0, 0
  p.z = 0
  p.gait = movement.GAIT_IDLE
  p.action, p.action_timer = balldata.ACTION.NONE, 0
  p.pend_a, p.pend_b = -1000, -1000
  p.tap_dir, p.tap_tick = -1, -1000
  local b = world.ball
  if b.owner == p.id then
    b.owner = 0
    b.state = balldata.STATE.ROLL
    b.vx, b.vy, b.vz = 0, 0, 0
    b.z = 0
    b.touch_timer = 0
  end
end

-- Advance one player's movement by one tick. Pure fixed-point; deterministic.
-- G3 behavior is unchanged when the player has no ball; with the ball, the
-- A+B jump is replaced by the G4 context action (resolver below). G5: a
-- downed/getting-up player is incapacitated (match only; training timers are 0).
local function step_player(p, prev_mask, mask, tick, has_ball, tune, cap)
  p.px, p.py, p.pz = p.x, p.y, p.z
  local tap_window = tune and tune.TAP_WINDOW or movement.TAP_WINDOW

  if p.down_timer > 0 then
    p.down_timer = p.down_timer - 1
    p.vx, p.vy, p.vz = 0, 0, 0
    p.z = 0
    p.state = movement.STATE.DOWN
    if p.down_timer == 0 then p.getup_timer = md.GETUP_TICKS end
    clamp_pos(p)
    return
  end
  if p.getup_timer > 0 then
    p.getup_timer = p.getup_timer - 1
    p.vx, p.vy = 0, 0
    p.state = movement.STATE.GETUP
    if p.getup_timer == 0 then
      -- Recovery complete (review F-01): a direction held through the down /
      -- get-up must walk immediately on the next live tick (same re-baseline
      -- rule as pause-resume). Fresh tap memory so no stale dash leaks out.
      local dx, dy = movement.dir_from_mask(mask, input)
      if movement.octant(dx, dy) >= 0 then p.gait = movement.GAIT_WALK end
      p.tap_dir, p.tap_tick = -1, -1000
    end
    clamp_pos(p)
    return
  end

  -- F-07 committed slide (match only; slide_timer is always 0 in training):
  -- the player lunges at the fixed slide velocity in the committed facing;
  -- direction input is ignored until the active window ends. The window is
  -- decremented + contact-checked in resolve_actions (same tick order as the
  -- G4 action model). Presentation: the SLIDE action pose overrides the legs.
  -- Review R1: a keeper dive moves the same committed way but is a separate
  -- state (dive_timer): it never runs the human slide-tackle contact check.
  if p.slide_timer > 0 or p.dive_timer > 0 then
    p.x = p.x + p.vx
    p.y = p.y + p.vy
    clamp_pos(p)
    return
  end

  local dx, dy = movement.dir_from_mask(mask, input)
  local dir = movement.octant(dx, dy)
  local pdx, pdy = movement.dir_from_mask(prev_mask, input)
  local prev_dir = movement.octant(pdx, pdy)

  if dir >= 0 then
    p.face = dir
    p.last_dir_tick = tick
  elseif (tick - p.last_dir_tick) > tap_window then
    p.gait = movement.GAIT_IDLE
  end

  if dir >= 0 and prev_dir < 0 then
    local same = (dir == p.tap_dir)
    if tune and tune.TAP_SLOP and p.tap_dir >= 0 then
      local turn = (dir - p.tap_dir) % 8
      same = turn <= 1 or turn == 7 -- a thumb rolling one octant still double-taps
    end
    if same and (tick - p.tap_tick) <= tap_window then
      if p.gait < movement.GAIT_HUSTLE then p.gait = p.gait + 1 end
    elseif dir == p.tap_dir then
      if p.gait < movement.GAIT_WALK then p.gait = movement.GAIT_WALK end
    elseif tune and p.gait >= movement.GAIT_WALK and (tick - p.last_dir_tick) <= tap_window then
      -- G5 rescue: a quick change of direction through neutral keeps the
      -- established sprint (a d-pad turn must not drop you back to a jog).
      p.gait = p.gait -- unchanged
    else
      p.gait = movement.GAIT_WALK
    end
    p.tap_dir = dir
    p.tap_tick = tick
  end
  -- F-08 gait governor, enforced at the movement step for AI entities (cap is
  -- nil for the human and in training): an AI arriving at its target and
  -- re-pressing within the tap window must not escalate past its role's tier.
  if cap and p.gait > cap then p.gait = cap end
  -- Profiles: a burst is a short kick of pace, not a permanent top gear. It
  -- drops to a sprint when spent and comes back once fully recovered.
  -- p.burst > 0: ticks spent of the current burst; < 0: ticks left to recover.
  if tune and tune.BURST_TICKS > 0 then
    if p.gait == movement.GAIT_HUSTLE and p.burst >= 0 and p.burst < tune.BURST_TICKS then
      p.burst = p.burst + 1
    else
      if p.gait == movement.GAIT_HUSTLE then p.gait = movement.GAIT_DASH end
      if p.burst > 0 then p.burst = -2 * p.burst elseif p.burst < 0 then p.burst = p.burst + 1 end
    end
  end

  local ab_held = input.has(mask, "a") and input.has(mask, "b")
  local ab_new = ab_held and not (input.has(prev_mask, "a") and input.has(prev_mask, "b"))
  local grounded = (p.z == 0 and p.vz == 0)
  if ab_new and grounded and p.land_timer == 0 and not has_ball then
    takeoff(p, dir, dx, dy, tune)
  end

  local airborne = (p.z > 0 or p.vz ~= 0)
  if airborne then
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
    p.land_timer = p.land_timer - 1
  else
    local target = (dir >= 0) and gait_speed(p, p.gait, tune, has_ball, cap ~= nil) or 0
    local tvx, tvy = 0, 0
    if dir >= 0 then
      local diag = (dx ~= 0 and dy ~= 0) and movement.DIAG or ONE
      -- G5 rescue: match diagonals are normalized (no 41% faster diagonal run).
      if tune and dx ~= 0 and dy ~= 0 then diag = balldata.DIAG_LEAD end
      tvx = fx.mul(dx * target, diag)
      tvy = fx.mul(dy * target, diag)
    end
    local step
    if tune then
      step = (target == 0) and tune.FRICTION or tune.ACCEL
    else
      step = (target == 0) and movement.FRICTION or movement.ACCEL
    end
    p.vx = movement.approach(p.vx, tvx, step)
    p.vy = movement.approach(p.vy, tvy, step)
    p.x = p.x + p.vx
    p.y = p.y + p.vy
  end
  clamp_pos(p)

  if p.z > 0 or p.vz ~= 0 then
    p.state = movement.STATE.JUMP
  elseif p.land_timer > 0 then
    p.state = movement.STATE.LAND
  elseif dir >= 0 and p.gait >= movement.GAIT_WALK then
    p.state = p.gait
  else
    p.state = movement.STATE.IDLE
  end
end

-- Free-ball kick reach (G4) + live-pass protection (review R3: the same rule
-- as pickup, applied at resolution). Training has no match -> the G4 rule.
local function can_kick_free(world, b, p, tick)
  local pass_to, pass_team = 0, -1
  local m = world.match
  if m and m.pass_to ~= 0 then
    pass_to = m.pass_to
    pass_team = world.players[pass_to].team
  end
  return ballmod.can_kick(b, p, tick, pass_to, pass_team, world.tune)
end

-- Review R3: committed AI intent semantics at resolution. An AI button press
-- (resolved AB_WINDOW ticks after the decision) may act on a FREE ball only
-- when it was committed for that action and the ball is still the AI's own
-- last touch (e.g. a pass committed while dribbling). A stale TACKLE / PASS /
-- SHOOT intent whose situation changed never becomes a first-time kick.
local function ai_free_kick_ok(world, p, intent)
  if not world.match or p.id == world.controlled then return true end
  return p.ai_intent == intent and world.ball.last_touch == p.id
end

-- F-07: resolve a human slide contact against the current carrier. Returns
-- "steal", "keeper" (immunity: the attacker goes down instead) or nil. One
-- shared eligibility contract for the immediate A check and every tick of the
-- active slide window: opposing carrier, grounded carrier, ball at foot-control
-- height, and reach to the ball OR the carrier (the dribble lead can put the
-- ball on the far side of a fleeing carrier). PROVISIONAL reach, queue #4.
local function human_contact(world, p)
  local b = world.ball
  if b.owner == 0 or b.owner == p.id then return nil end
  local carrier = world.players[b.owner]
  if carrier.team == p.team then return nil end
  if carrier.z ~= 0 or carrier.vz ~= 0 then return nil end
  if b.z > balldata.PICKUP_MAX_Z then return nil end
  local r2 = ballmod.radius2(md.HUMAN_TACKLE_RANGE)
  if ballmod.dist2(b.x, b.y, p.x, p.y) <= r2
      or ballmod.dist2(carrier.x, carrier.y, p.x, p.y) <= r2 then
    return carrier.is_gk and "keeper" or "steal"
  end
  return nil
end

-- F-07: apply a resolved human slide contact (shared by the immediate A check
-- and the active window). Success stops the slide and transfers the ball;
-- keeper immunity downs the attacker instead (DOCUMENTED S4).
local function apply_human_contact(world, p, hit)
  local b = world.ball
  p.slide_timer = 0
  if hit == "keeper" then
    knockdown(world, p)
    p.action, p.action_timer = balldata.ACTION.SLIDE, balldata.SLIDE_TICKS
  else
    local carrier = world.players[b.owner]
    ballmod.give(b, p.id)
    ballmod.place_at_feet(b, p) -- the steal lands the ball at the tackler's feet
    b.z, b.vz = 0, 0
    b.settle = world.tick -- F-08 delta: stamp at the transition so later same-tick
    -- AI actions see the fresh acquisition grace (no same-tick re-steal of a steal).
    knockdown(world, carrier)
    -- G5 rescue: a successful tackle is rewarded -- short recovery so the new
    -- owner can play on at once (a whiff still costs the full committed slide).
    p.action, p.action_timer = balldata.ACTION.SLIDE, world.tune.STEAL_RECOVER
    p.vx, p.vy = 0, 0
  end
end

-- G5 rescue: a planned match pass. The held direction (dx, dy; 0,0 = facing)
-- picks the receiver unless the AI / keeper forced one (p.ai_target). The ball
-- is played to the receiver's run at an arriving pace; the pass is recorded
-- (canonical m.pass_to / pass_tick / pass_dir) so the receiver runs onto it and,
-- for the human team, control hands to the receiver at the kick.
local function match_pass(world, p, dx, dy, tick, held)
  local b = world.ball
  local m = world.match
  local forced = nil
  if p.id ~= world.controlled and p.ai_target ~= 0 then
    local q = world.players[p.ai_target]
    if q and q.team == p.team and q.down_timer == 0 and q.getup_timer == 0 then forced = q end
  end
  local plan = play.plan_pass(world, p, dx, dy, forced)
  ballmod.kick(b, p.id, 0, 0, 0, balldata.PASS_VZ, tick)
  b.vx, b.vy = plan.vx, plan.vy
  m.pass_to, m.pass_tick, m.pass_dir = plan.to, tick, held
  -- A teammate / keeper played this pass: the reception assist compares against
  -- what the HUMAN holds right now, not the AI kicker's mask.
  if p.id ~= world.controlled and (matchmod.is_captain(world) or world.tune.STRICT_CONTROL) then
    m.pass_dir = world._ctrl_prev[1] % 16
  end
  if plan.to ~= 0 and p.team == 1 and world.players[plan.to].team == 1
      and not matchmod.is_captain(world) then
    matchmod.set_controlled(world, plan.to)
  end
end

-- Action buffer (profiles): an A/B press made while a pass is still rolling to
-- the human waits for the ball and plays first time. Returns "wait", "drop" (the
-- pass was cut out: a stale press must not become a tackle) or nil (resolve now).
local function buffered(world, p, tick, pend)
  local n = world.tune and world.tune.ACTION_BUFFER or 0
  if n == 0 or p.id ~= world.controlled then return nil end
  local b = world.ball
  if b.owner == p.id or can_kick_free(world, b, p, tick) then return nil end
  if b.owner == 0 and world.match.pass_to == p.id and (tick - pend) < n then return "wait" end
  if (tick - pend) > balldata.AB_WINDOW then return "drop" end
  return nil
end

local function do_pass(world, p, fdx, fdy, tick, dx_in, dy_in, held)
  local b = world.ball
  -- Review R3: the same committed-intent rule on the AI's OWN ball. A TACKLE
  -- committed before the AI collected a loose ball has nothing left to tackle:
  -- it cancels and never turns into an instant pass.
  if world.match and b.owner == p.id and p.id ~= world.controlled
      and p.ai_intent == md.AI_INTENT.TACKLE then
    return
  end
  if b.owner == p.id then
    if world.match then
      match_pass(world, p, dx_in, dy_in, tick, held)
    else
      ballmod.kick(b, p.id, fdx, fdy, balldata.PASS_SPEED, balldata.PASS_VZ, tick)
    end
    p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
  elseif b.owner ~= 0 then
    local carrier = world.players[b.owner]
    local eligible_team = (not world.match) or (carrier.team ~= p.team)
    if eligible_team then
      if world.match and p.id == world.controlled then
        -- F-07 human slide: forgiving reach (ball OR carrier) with an immediate
        -- contact check; near but out of reach, the press commits a forward
        -- slide whose active window re-checks contact every tick (resolve_actions).
        local hit = human_contact(world, p)
        if hit then
          apply_human_contact(world, p, hit)
        else
          local trigger = ballmod.radius2(md.SLIDE_TRIGGER)
          if ballmod.dist2(b.x, b.y, p.x, p.y) <= trigger
              or ballmod.dist2(carrier.x, carrier.y, p.x, p.y) <= trigger then
            p.slide_timer = md.SLIDE_ACTIVE
            p.action, p.action_timer = balldata.ACTION.SLIDE, md.SLIDE_ACTIVE + md.SLIDE_RECOVER
            p.vx, p.vy = fdx * md.SLIDE_SPEED, fdy * md.SLIDE_SPEED
          else
            -- G5 rescue: out of tackle reach, A switches to a clearly
            -- better-placed teammate (manual switch on defence). Captain mode:
            -- A sends the nearest teammate to press instead.
            if matchmod.is_captain(world) then
              matchmod.command(world, md.CMD.PRESS)
            else
              matchmod.manual_switch(world)
            end
          end
        end
      elseif world.match then
        -- F-08 AI tackle (match only), revalidated AT EXECUTION (delta review).
        -- The intent was committed up to AB_WINDOW ticks ago; possession may have
        -- changed since, so a stale intent must not bypass the acquisition grace /
        -- cooldown, tackle an immune keeper, or hit a carrier now out of reach /
        -- airborne. Only a committed TACKLE intent may steal (a stale PASS intent
        -- whose owner changed does nothing here -- no unintended tackle). Keeps the
        -- G4 ball-only 14 px reach + instant check (no lunge). A successful steal
        -- lands the ball at the stealer's feet and stamps the acquisition grace at
        -- the transition (so later same-tick actions see it). Training is untouched.
        if p.ai_intent == md.AI_INTENT.TACKLE then
          local valid = not carrier.is_gk
              and (tick - b.settle) >= world.tune.AI_SETTLE_TICKS
              and (tick - p.ai_tackle) >= world.tune.AI_TACKLE_COOLDOWN
              and carrier.z == 0 and carrier.vz == 0
              and b.z <= balldata.PICKUP_MAX_Z
              and ballmod.dist2(b.x, b.y, p.x, p.y) <= balldata.radius2(balldata.TACKLE_RANGE)
          p.ai_tackle = tick -- stamp the attempt AFTER evaluating the cooldown
          if valid then
            ballmod.give(b, p.id)
            ballmod.place_at_feet(b, p)
            b.z, b.vz = 0, 0
            b.settle = tick -- stamp at the actual transition (same-tick ordering)
            p.action, p.action_timer = balldata.ACTION.SLIDE, md.AI_TACKLE_RECOVER
            knockdown(world, carrier)
          else
            -- Stale / invalid attempt: cancel cleanly. An AI never knocks itself
            -- down attacking an immune keeper (the human immunity contract is
            -- separate, in apply_human_contact). A whiff still costs the committed
            -- recovery (fair anti-spam), but no ball and no knockdown.
            p.action, p.action_timer = balldata.ACTION.SLIDE, md.AI_TACKLE_RECOVER
          end
        end
      elseif carrier.z == 0 and carrier.vz == 0
          and b.z <= balldata.PICKUP_MAX_Z
          and ballmod.dist2(b.x, b.y, p.x, p.y) <= balldata.radius2(balldata.TACKLE_RANGE) then
        -- G4 training minimal steal (UNCHANGED): ball-only reach, instant check,
        -- no knockdown / no placement / no cooldown. Byte-identical G4 contract.
        ballmod.give(b, p.id)
        p.action, p.action_timer = balldata.ACTION.SLIDE, balldata.SLIDE_TICKS
      end
    elseif p.id == world.controlled then
      matchmod.command(world, md.CMD.PASS) -- captain: call for the ball
    end
  elseif world.match and p.id ~= world.controlled
      and not ai_free_kick_ok(world, p, md.AI_INTENT.PASS) then
    -- Review R3: stale AI intent vs a ball that is now free. A committed TACKLE
    -- whiffs (same committed recovery as an invalid F-08 attempt); a stale PASS
    -- simply cancels. Either way the AI never kicks a ball it did not own.
    if p.ai_intent == md.AI_INTENT.TACKLE then
      p.ai_tackle = tick
      p.action, p.action_timer = balldata.ACTION.SLIDE, md.AI_TACKLE_RECOVER
    end
  elseif can_kick_free(world, b, p, tick) then
    if world.match then
      match_pass(world, p, dx_in, dy_in, tick, held) -- first-time pass, same targeting
    else
      ballmod.kick(b, p.id, fdx, fdy, balldata.PASS_SPEED, balldata.PASS_VZ, tick)
    end
    p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
  elseif world.match and b.owner == 0 and p.id == world.controlled then
    if matchmod.is_captain(world) then
      -- our pass is on its way to a teammate: ask for the return; else chase it
      matchmod.command(world, matchmod.own_pass_live(world) and md.CMD.PASS or md.CMD.PRESS)
    else
      matchmod.manual_switch(world) -- loose ball out of reach: A switches
    end
  end
end

local function do_shot(world, p, fdx, fdy, tick, dy_in)
  local b = world.ball
  local free_ok = b.owner == 0 and ai_free_kick_ok(world, p, md.AI_INTENT.SHOOT)
    and can_kick_free(world, b, p, tick)
  if b.owner == p.id or free_ok then
    if world.match then
      -- G5 rescue: an aimed shot. The human's UP/DOWN picks the side of the
      -- goal; neutral (and the AI) shoots away from the keeper.
      local aim = (p.id == world.controlled) and dy_in or 0
      local running = p.gait >= movement.GAIT_DASH
      local vx, vy, vz = play.plan_shot(world, p, aim, matchmod.opp_goal_x(world, p.team), running)
      ballmod.kick(b, p.id, 0, 0, 0, vz, tick)
      b.vx, b.vy = vx, vy
      world.match.pass_to = 0
    else
      ballmod.kick(b, p.id, fdx, fdy, balldata.SHOT_SPEED, balldata.SHOT_VZ, tick)
    end
    p.action, p.action_timer = balldata.ACTION.SHOOT, balldata.KICK_RECOVER
  elseif world.match and b.owner ~= 0 then
    -- F-08 delta review: an AI B intent is a SHOOT committed while it owned the
    -- ball. If possession changed before resolution, the stale shot must NOT become
    -- a shoulder attack (or self-knockdown on a keeper). The shoulder is a human
    -- action; a stale AI shot simply cancels.
    if p.id ~= world.controlled and p.ai_intent == md.AI_INTENT.SHOOT then
      return
    end
    -- G5 minimal shoulder tackle (B near an opposing carrier): power compare.
    local carrier = world.players[b.owner]
    if carrier.team == p.team and p.id == world.controlled then
      matchmod.command(world, md.CMD.SHOOT) -- captain: tell the carrier to shoot
    elseif carrier.team ~= p.team and carrier.z == 0 and carrier.vz == 0
        and ballmod.dist2(b.x, b.y, p.x, p.y) <= balldata.radius2(md.SHOULDER_RANGE) then
      if carrier.is_gk then
        knockdown(world, p)
      elseif p.power >= carrier.power then
        knockdown(world, carrier) -- drops the ball (consistent possession loss)
      else
        knockdown(world, p)
      end
      p.action, p.action_timer = balldata.ACTION.SLIDE, balldata.SLIDE_TICKS
    end
  elseif world.match and p.id == world.controlled and matchmod.own_pass_live(world) then
    matchmod.command(world, md.CMD.SHOOT) -- captain: finish this pass
  end
end

local function resolve_actions(world, prev_masks, masks, tick, ctl_start)
  local b = world.ball
  for i, p in ipairs(world.players) do
    local mask, prev = masks[i], prev_masks[i]
    -- Review R2: masks were assembled at the start of the tick. If a pass or a
    -- manual switch handed control during THIS tick's resolution, the entity's
    -- assembled mask belongs to its previous owner (AI <-> human): its button
    -- edges must not register as the new owner's pending A/B (no manufactured
    -- human action, no human press leaking into the AI). Its movement already
    -- ran; the new owner's next physical press resolves normally.
    local handed = world.match ~= nil
      and ((p.id == ctl_start) ~= (p.id == world.controlled))
    if p.down_timer > 0 or p.getup_timer > 0 then
      -- Incapacitated (review F-01): a downed / getting-up player cannot pass,
      -- shoot, float, tackle or jump with the ball. Pending intents are cleared
      -- every tick so nothing fires during incapacity or leaks out after
      -- recovery; an existing pose timer still expires for presentation.
      p.pend_a, p.pend_b = -1000, -1000
      p.slide_timer = 0 -- F-07: incapacity cancels any committed slide
      p.dive_timer = 0
      if p.action_timer > 0 then
        p.action_timer = p.action_timer - 1
        if p.action_timer == 0 then p.action = balldata.ACTION.NONE end
      end
    else
      -- F-07 active slide window: the committed lunge re-checks contact every
      -- tick so a press does not need perfect timing. Runs for any sliding
      -- player -- a control handoff never cancels a physically committed slide.
      if p.slide_timer > 0 then
        p.slide_timer = p.slide_timer - 1
        local hit = human_contact(world, p)
        if hit then apply_human_contact(world, p, hit) end
      end
      -- Review R1: a keeper dive only counts down. Saves happen through the
      -- keeper's catch (pickup); a dive can never steal from / knock down a
      -- carrier, and so never bypasses the acquisition grace.
      if p.dive_timer > 0 then p.dive_timer = p.dive_timer - 1 end

      local a_now, b_now = input.has(mask, "a"), input.has(mask, "b")
      if handed then a_now, b_now = false, false end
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
        p.pend_a, p.pend_b = -1000, -1000
        if has_ball and grounded and p.land_timer == 0 and p.action_timer == 0 then
          if dir >= 0 and (p.gait >= movement.GAIT_DASH or dy ~= 0) then
            takeoff(p, dir, dx, dy, world.tune)
          elseif dx ~= 0 then
            ballmod.kick(b, p.id, (dx > 0) and 1 or -1, 0,
              balldata.HEEL_SPEED, balldata.HEEL_VZ, tick)
            p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
          else
            ballmod.kick(b, p.id, 0, 0, 0, balldata.FLOAT_VZ, tick)
            p.action, p.action_timer = balldata.ACTION.KICK, balldata.KICK_RECOVER
          end
        end
      end

      local ready_a = p.pend_a >= 0 and (tick - p.pend_a) >= balldata.AB_WINDOW
      local ready_b = p.pend_b >= 0 and (tick - p.pend_b) >= balldata.AB_WINDOW
      local hold_a = ready_a and buffered(world, p, tick, p.pend_a)
      local hold_b = ready_b and buffered(world, p, tick, p.pend_b)
      if ready_a and hold_a ~= "wait" then
        p.pend_a = -1000
        if not hold_a and grounded and p.land_timer == 0 and p.action_timer == 0 then
          do_pass(world, p, fdx, fdy, tick, dx, dy, mask % 16)
        end
      end
      if ready_b and hold_b ~= "wait" then
        p.pend_b = -1000
        if not hold_b and grounded and p.land_timer == 0 and p.action_timer == 0 then
          do_shot(world, p, fdx, fdy, tick, dy)
        end
      end

      if p.action_timer > 0 then
        p.action_timer = p.action_timer - 1
        if p.action_timer == 0 then p.action = balldata.ACTION.NONE end
      end
    end
  end
end

-- Assemble per-entity effective masks from controller input + AI.
local function effective_masks(world, masks)
  local eff = {}
  for i, p in ipairs(world.players) do
    if world.match then
      if p.id == world.controlled then
        eff[i] = masks[1]
      elseif p.team ~= 0 then
        eff[i] = p.ai_mask
      else
        eff[i] = 0
      end
    else
      eff[i] = masks[i]
    end
  end
  return eff
end

-- Advance one tick. masks: array of per-CONTROLLER bitmasks (1..4). In training
-- there is one entity per controller; in match, controller 1 drives the
-- controlled entity and the AI drives the rest.
function sim.step(world, masks)
  input.validate(masks)
  assert(#masks == world.controllers, "input controller count mismatch")

  -- Entity input history (last tick's effective mask) for AI / training edges.
  local prev = {}
  for i, p in ipairs(world.players) do
    prev[i] = p.mask
  end
  -- Physical controller history is SEPARATE from entity history (review F-02):
  -- it drives START edges and, in match, the controlled entity's button edges,
  -- so an AI->human handoff never reads stale AI input as a fresh press. Keep a
  -- canonical COPY; never retain the caller-owned mask array (review F-04).
  local ctrl_prev = world._ctrl_prev
  local events = input.frame(ctrl_prev, masks)
  local ctrl_copy = {}
  for i = 1, world.controllers do ctrl_copy[i] = masks[i] end
  world._ctrl_prev = ctrl_copy
  world.last_events = events

  local eff = effective_masks(world, masks)
  for i, p in ipairs(world.players) do
    p.mask = eff[i]
  end

  local toggled = false
  for _, ev in ipairs(events) do
    if ev.button == "start" and ev.edge == "pressed" then
      toggled = true
    end
  end
  if toggled then
    world.paused = not world.paused
    if not world.paused then
      for i, p in ipairs(world.players) do
        p.tap_dir = -1
        p.tap_tick = -1000
        p.pend_a = -1000
        p.pend_b = -1000
        local dx, dy = movement.dir_from_mask(eff[i], input)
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

  -- G5: switching + AI decisions before movement (may change the controlled id).
  if world.match then
    matchmod.switch(world)
    aimod.update(world)
    eff = effective_masks(world, masks)
    for i, p in ipairs(world.players) do
      p.mask = eff[i]
    end
    -- The controlled entity reads PHYSICAL controller history for its edges
    -- (movement taps + A/B/AB), not its previous AI mask. On a handoff tick a
    -- controller-held button is therefore not a new edge (no artificial pass /
    -- shot / jump); set_controlled seeds walk so held movement stays responsive.
    for i, p in ipairs(world.players) do
      if p.id == world.controlled then prev[i] = ctrl_prev[1] end
    end
    -- G5 rescue: pass reception assist. While a pass to the controlled player
    -- is live and the player is not steering somewhere new (no direction, or
    -- still the direction held at the kick), the receiver runs onto the ball.
    -- Any different direction hands movement straight back to the player.
    local m = world.match
    local r = world.players[world.controlled]
    if m.phase == md.PHASE.PLAY and m.pass_to == world.controlled and b.owner == 0
        and r.down_timer == 0 and r.getup_timer == 0 and r.slide_timer == 0 then
      local held = masks[1] % 16
      if held == 0 or held == m.pass_dir then
        local tx, ty = play.intercept_point(b, r.x, r.y)
        local am = aimod.dir_mask_to(r, tx, ty)
        local i = world.controlled
        eff[i] = eff[i] - held + am
        r.mask = eff[i]
        if am ~= 0 and r.gait < movement.GAIT_DASH then r.gait = movement.GAIT_DASH end
        -- the assisted run is not a fresh tap: keep the edge history neutral
        prev[i] = prev[i] - (prev[i] % 16) + am
      end
    end
  end

  -- During non-live match phases entities hold position (setup / celebration).
  local live = (not world.match) or (world.match.phase == md.PHASE.PLAY)
  for i, p in ipairs(world.players) do
    if live then
      local cap = nil
      if world.match and p.id ~= world.controlled then
        cap = (p.ai_gait > movement.GAIT_WALK) and p.ai_gait or movement.GAIT_WALK
      end
      step_player(p, prev[i], eff[i], world.tick, b.owner == p.id, world.tune, cap)
    else
      p.px, p.py, p.pz = p.x, p.y, p.z
      p.vx, p.vy = 0, 0
    end
  end
  -- F-08: remember the owner BEFORE actions resolve so a steal / reception /
  -- pickup this tick is detected as a possession change (acquisition grace).
  local owner_before = b.owner
  if live then
    resolve_actions(world, prev, eff, world.tick, world.controlled)
  end

  if live then
    if b.owner ~= 0 then
      if world.match then
        ballmod.step_held_match(b, world.players[b.owner], world.tick, world.tune)
      else
        ballmod.step_held(b, world.players[b.owner], world.tick)
      end
    else
      ballmod.step_free(b, world.tick)
    end
    ballmod.resolve_pickup(b, world.players, world.tick,
      world.match and world.match.pass_to or 0, world.tune)
    -- Match-only; training never reads b.settle.
    if world.match and b.owner ~= 0 and b.owner ~= owner_before then
      b.settle = world.tick
    end
    -- G5 rescue: a pass ends when anyone takes the ball, the ball dies, or it
    -- times out.
    if world.match and world.match.pass_to ~= 0 then
      local m = world.match
      if b.owner ~= 0 or (world.tick - m.pass_tick) > world.tune.PASS_TIMEOUT
          or (b.vx == 0 and b.vy == 0 and b.z == 0 and b.vz == 0) then
        m.pass_to = 0
      end
    end
  else
    -- Non-live presentation (review F-02): the ball holds at its placement /
    -- celebration spot; no physics, no pickup, no boundary events. FULLTIME is
    -- fully frozen (no gameplay continues, the final result never changes).
    b.px, b.py, b.pz = b.x, b.y, b.z
  end

  if world.match then
    matchmod.tick(world)
    matchmod.expire_command(world)
  end

  local target = world.players[world.match and world.controlled or 1]
  local keep = nil
  if world.match and world.tune.CAM_BALL then
    keep = target
    if b.owner ~= 0 and b.owner ~= target.id then
      -- someone else is on the ball: frame the midpoint of you and the ball
      target = { x = math.floor((keep.x + b.x) / 2), y = math.floor((keep.y + b.y) / 2) }
    end
  end
  if b.owner == 0 and (b.vx ~= 0 or b.vy ~= 0 or b.z > 0 or b.vz ~= 0) then
    target = b
  end
  if world.match then
    camera.follow_match(world.cam, target, target ~= b and target.face or nil, world.tune, keep)
  else
    camera.follow(world.cam, target)
  end
  return world
end

function sim.roll(world, n)
  return rng.int(world.rng, n)
end

-- Build a world from a replay/smoke scenario. Match scenarios (sc.match) use the
-- G5 match world (controllers = sc.players, default 1); training scenarios use
-- the G1-G4 world (one entity per player). Shared by the headless replay tool,
-- the trace harness, the replay tests and the LÖVE runtime smoke so all agree.
function sim.from_scenario(sc)
  if sc.match then
    return sim.new({
      match = true, seed = sc.seed, controllers = sc.players or 1,
      team1 = sc.team1, team2 = sc.team2,
      profile = sc.profile, control = sc.control,
    })
  end
  return sim.new({ seed = sc.seed, players = sc.players })
end

return sim

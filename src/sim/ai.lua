-- GOL4 match AI (G5 placeholder, reworked by the G5 gameplay rescue).
-- Deterministic decisions + the G3 movement / G4 action model: every AI entity
-- is driven through the SAME step_player / resolve_actions path as a human, by
-- synthesizing an input mask. Full tactical AI (commands, personalities, per-team
-- tendencies) is still G6; full goalkeeper mechanics G7. Tuning lives in
-- src/data/match.lua (F-08 fairness, PROVISIONAL) and src/data/feel.lua (rescue
-- DESIGN values -- not parity).
--
-- Team play (rescue): a team keeps a SHAPE that slides with the ball and steps
-- up while attacking. With the ball, forwards run ahead of the carrier in their
-- lanes and step out of opponents' shadows, the midfielder trails as a safe
-- option and the defenders hold. Without it, ONE presser closes goal-side of the
-- carrier, ONE cover marks the most dangerous runner, the rest hold the shape.
-- The AI carrier dribbles at goal, dodges a blocker, passes under pressure (and
-- sometimes unforced to an open forward) and shoots from range at the side away
-- from the keeper. Keepers stand on the ball/goal bisector, react to shots after
-- a short delay and run to the predicted crossing point.
--
-- F-08 / F-08B contracts kept: contextual gait (support / shape jog, only the
-- presser / carrier / runners and receivers sprint), a gait governor (no entity
-- keeps a higher gait than its role), AI never bursts (hustle), the acquisition
-- grace + per-player tackle cooldown + committed recovery, never tackling an
-- immune keeper, AI intents revalidated at execution (src/sim/sim.lua), real-
-- tick keeper hold + safe distribution.

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local movement = require("src.data.movement")
local input = require("src.sim.input")
local ballmod = require("src.sim.ball")
local matchmod = require("src.sim.match")
local play = require("src.sim.play")
local rng = require("src.sim.rng")

local ai = {}

local S = fx.SCALE
local WALK, DASH = movement.GAIT_WALK, movement.GAIT_DASH

local function dist2(ax, ay, bx, by)
  return ballmod.dist2(ax, ay, bx, by)
end
local function r2(px) return ballmod.radius2(px) end

local function incapacitated(q)
  return q.down_timer > 0 or q.getup_timer > 0
end

-- 8-way direction mask toward a target (octant-snapped so runs are straight,
-- not a zig-zag of tiny diagonal corrections), with the AI deadzone.
function ai.dir_mask_to(p, tx, ty)
  if dist2(p.x, p.y, tx, ty) <= r2(md.AI_DEADZONE) then return 0 end
  local dx, dy = ballmod.aim_unit(tx - p.x, ty - p.y)
  local names = {}
  if dx > 0 then names[#names + 1] = "right" elseif dx < 0 then names[#names + 1] = "left" end
  if dy > 0 then names[#names + 1] = "down" elseif dy < 0 then names[#names + 1] = "up" end
  return input.mask(names)
end

-- Movement mask toward a target + gait escalation through the G3 double-tap
-- chain (release one tick, re-press) while below the desired tier.
local function move_mask(p, tx, ty, tier)
  local m = ai.dir_mask_to(p, tx, ty)
  if m == 0 then return 0 end
  if tier >= DASH and p.gait < tier then
    if p.ai_rel == 0 then
      p.ai_rel = 1
      return 0
    end
    p.ai_rel = 0
  end
  return m
end

local function set_target(p, x, y)
  p.ai_tx, p.ai_ty = x, y
end

local function clamp_pitch(x, y)
  return fx.clamp(x, fx.from_int(pitch.PLAY_X0 + 6), fx.from_int(pitch.PLAY_X1 - 6)),
    fx.clamp(y, fx.from_int(pitch.PLAY_Y0 + 6), fx.from_int(pitch.PLAY_Y1 - 6))
end

-- Depth = distance from the player's OWN goal line toward the opponent goal (Q8.8).
local function depth_of(world, p, x)
  return (x - fx.from_int(matchmod.own_goal_x(world, p.team))) * p.attack_dir
end
local function x_at_depth(world, p, d)
  return fx.from_int(matchmod.own_goal_x(world, p.team)) + d * p.attack_dir
end

local ROLE_DEPTH = { -- min / max depth (px) per role in the shape
  MF = { 50, 330 }, FW = { 90, 404 }, DF = { 26, 250 },
}
local PITCH_LEN = pitch.GOAL_R_X - pitch.GOAL_L_X

-- Formation anchor: home slid along with the ball (and up while attacking).
local function anchor(world, p, attacking)
  local tune = world.tune
  local b = world.ball
  local home_d = depth_of(world, p, p.home_x)
  local ball_d = depth_of(world, p, b.x)
  local shift = play.tdiv((ball_d - fx.from_int(PITCH_LEN / 2)) * tune.SHAPE_SHIFT_NUM,
    tune.SHAPE_SHIFT_DEN)
  local d = home_d + shift
  if attacking then d = d + fx.from_int(tune.ATTACK_PUSH) end
  local lim = ROLE_DEPTH[p.role] or ROLE_DEPTH.MF
  d = fx.clamp(d, fx.from_int(lim[1]), fx.from_int(lim[2]))
  local y = p.home_y + play.tdiv(b.y - p.home_y, 3)
  return x_at_depth(world, p, d), y
end

local function nearest_opponent(world, p, x, y)
  local best, bd2
  for _, q in ipairs(world.players) do
    if q.team ~= p.team and q.team ~= 0 and not incapacitated(q) then
      local d2 = dist2(q.x, q.y, x, y)
      if not best or d2 < bd2 then best, bd2 = q, d2 end
    end
  end
  return best, bd2
end

-- Step a support target out of the nearest opponent's shadow (open passing lane).
local function find_space(world, p, x, y)
  local tune = world.tune
  local o, od2 = nearest_opponent(world, p, x, y)
  if o and od2 < r2(tune.LANE_AVOID) then
    local step = fx.from_int(tune.LANE_AVOID)
    if o.y >= y then y = y - step else y = y + step end
  end
  return clamp_pitch(x, y)
end

-- k-th nearest field player of `team` to a point (deterministic, id-ascending ties).
-- `side` (optional, +1/-1 with `beaten` px): players on the wrong side of x
-- (already beaten by the carrier) count as that much further away.
local function ranked(world, team, x, y, exclude, side, beaten)
  local list = {}
  for _, q in ipairs(world.players) do
    if q.team == team and not q.is_gk and q.id ~= exclude and not incapacitated(q) then
      local d2 = dist2(q.x, q.y, x, y)
      if side and (q.x - x) * side > 0 then
        local d = play.isqrt(d2) + fx.from_int(beaten)
        d2 = d * d
      end
      list[#list + 1] = { q = q, d2 = d2 }
    end
  end
  table.sort(list, function(a, c)
    if a.d2 ~= c.d2 then return a.d2 < c.d2 end
    return a.q.id < c.q.id
  end)
  return list
end

-- Captain mode: is p an AI teammate of the human captain? / which command is on?
local function takes_orders(world, p)
  return p.team == 1 and matchmod.is_captain(world)
end
local function order(world, p)
  if not takes_orders(world, p) then return md.CMD.NONE end
  return matchmod.active_command(world)
end

-- Best open teammate to pass to (forward progress + space - distance; clear lane).
local function best_option(world, p, need_forward)
  local best, bscore
  for _, q in ipairs(world.players) do
    if q.team == p.team and q.id ~= p.id and not q.is_gk and not incapacitated(q) then
      local d = play.len(q.x - p.x, q.y - p.y)
      local dpx = fx.to_int(d)
      if dpx >= 32 and dpx <= 180 then
        local _, od2 = nearest_opponent(world, q, q.x, q.y)
        local open = math.floor(math.sqrt(od2 or 0) / S)
        local fwd = fx.to_int((q.x - p.x) * p.attack_dir)
        if open >= 24 and (not need_forward or fwd >= 40)
            and not play.lane_blocked(world, p.team, p.x, p.y, q.x, q.y) then
          local score = fwd + open - play.tdiv(dpx, 3)
          if q.id == world.controlled and takes_orders(world, p) then score = score + 120 end
          if not best or score > bscore then best, bscore = q, score end
        end
      end
    end
  end
  return best
end

local function commit(p, button, intent, target)
  p.ai_action = button
  p.ai_intent = intent
  p.ai_target = target or 0
end

-- ---------------------------------------------------------------------------
-- Goalkeeper. Stands on the ball/goal-centre bisector a little off the line,
-- comes for loose balls in its box, holds a caught ball GK_HOLD ticks (real
-- ticks, F-08B) then plays it to the best open teammate.
local function gk_rest(world, p)
  local tune = world.tune
  local b = world.ball
  local gx = matchmod.own_goal_x(world, p.team)
  local cy = fx.from_int(pitch.CENTER_Y)
  local y = cy + play.tdiv((b.y - cy) * tune.GK_ANGLE_NUM, tune.GK_ANGLE_DEN)
  y = fx.clamp(y, fx.from_int(md.MOUTH_Y0 + 8), fx.from_int(md.MOUTH_Y1 - 8))
  return fx.from_int(gx + p.attack_dir * md.GK_LINE_OFF), y, gx
end

local function gk_decide(world, p)
  local tune = world.tune
  local b = world.ball
  p.ai_gait = WALK
  local rest_x, rest_y, gx = gk_rest(world, p)
  if b.owner == p.id then
    if p.ai_hold == 0 then p.ai_hold = world.tick end
    set_target(p, rest_x, fx.from_int(pitch.CENTER_Y))
    local called = order(world, p) == md.CMD.PASS
      and not incapacitated(world.players[world.controlled])
    if (world.tick - p.ai_hold) >= tune.GK_HOLD or called then
      local mate = called and world.players[world.controlled] or best_option(world, p, false)
      if not mate then
        -- no open option: the F-08B safe target (nearest mate >= GK_DIST_MIN)
        local bestq, bd2
        for _, q in ipairs(world.players) do
          if q.team == p.team and q.id ~= p.id and not q.is_gk and not incapacitated(q) then
            local d2 = dist2(p.x, p.y, q.x, q.y)
            if d2 >= r2(md.GK_DIST_MIN) and (not bestq or d2 < bd2) then bestq, bd2 = q, d2 end
          end
        end
        mate = bestq
      end
      if mate then
        set_target(p, mate.x, mate.y)
        commit(p, input.BIT.a, md.AI_INTENT.PASS, mate.id)
      else
        commit(p, input.BIT.b, md.AI_INTENT.SHOOT)
      end
      -- ai_hold is NOT reset here: a release eaten by the action gate retries
      -- on the next decision; it clears once the ball has actually left.
    end
    return
  end
  p.ai_hold = 0
  local tx, ty = rest_x, rest_y
  if b.owner == 0 and dist2(b.x, b.y, fx.from_int(gx), b.y) < r2(md.GK_BOX_DEPTH) then
    -- ordered clamp bounds regardless of attack direction (review F-03)
    local bx = gx + p.attack_dir * md.GK_BOX_DEPTH
    local lo, hi = gx, bx
    if lo > hi then lo, hi = hi, lo end
    tx = fx.clamp(b.x, fx.from_int(lo), fx.from_int(hi))
    ty = b.y
    p.ai_gait = DASH
  end
  set_target(p, tx, ty)
end

-- Per-tick keeper shot reaction: once GK_REACT ticks have passed since the
-- kick, a ball heading into the mouth makes the keeper DIVE laterally toward the
-- predicted crossing point (a committed slide: fixed velocity, input ignored,
-- lying pose), or step across when it is close. Returns true when it reacted.
local function gk_react(world, p)
  local tune = world.tune
  local b = world.ball
  if b.owner ~= 0 or b.vx == 0 then return false end
  if p.dive_timer > 0 or p.action_timer > 0 then return false end
  local smin = tune.GK_SHOT_MIN
  if b.vx * b.vx + b.vy * b.vy < smin * smin then return false end
  local toward = (b.vx < 0) == (p.attack_dir > 0)
  if not toward then return false end
  if b.last_touch ~= 0 and world.players[b.last_touch].team == p.team then return false end
  if (world.tick - b.lock_tick) < tune.GK_REACT then return false end
  local cy = play.crossing_y(b, p.x)
  if not cy then return false end
  if cy < fx.from_int(md.MOUTH_Y0 - 16) or cy > fx.from_int(md.MOUTH_Y1 + 16) then return false end
  local gap = cy - p.y
  local reach = fx.from_int(tune.GK_DIVE_MIN)
  if math.abs(gap) <= reach then
    p.ai_gait = DASH
    set_target(p, p.x, cy)
    return true
  end
  -- commit to the dive: just long enough to reach the line of the ball
  local ticks = play.tdiv(math.abs(gap) - fx.from_int(6), tune.GK_DIVE_SPEED) + 1
  if ticks > tune.GK_DIVE_TICKS then ticks = tune.GK_DIVE_TICKS end
  if ticks < 2 then ticks = 2 end
  p.dive_timer = ticks -- review R1: a dive, never a slide tackle
  p.vx = 0
  p.vy = (gap > 0) and tune.GK_DIVE_SPEED or -tune.GK_DIVE_SPEED
  p.action, p.action_timer = 3, ticks + tune.GK_DIVE_RECOVER -- SLIDE pose
  p.ai_mask = 0
  return true
end

-- ---------------------------------------------------------------------------
-- AI carrier: shoot in range, pass under pressure or to an open runner,
-- otherwise dribble at goal and dodge a blocker.
local function carrier_decide(world, p)
  local tune = world.tune
  p.ai_gait = DASH
  local gx = fx.from_int(matchmod.opp_goal_x(world, p.team))
  local cy = fx.from_int(pitch.CENTER_Y)
  local dgoal2 = dist2(p.x, p.y, gx, cy)
  local off_y = math.abs(p.y - cy)
  local orders = takes_orders(world, p)
  local cmd = order(world, p)
  local captain = world.players[world.controlled]
  if cmd == md.CMD.PASS and not incapacitated(captain) then
    set_target(p, captain.x, captain.y)
    commit(p, input.BIT.a, md.AI_INTENT.PASS, captain.id)
    return
  end
  if cmd == md.CMD.SHOOT and dgoal2 <= r2(md.CMD_SHOOT_RANGE) then
    set_target(p, gx, cy)
    commit(p, input.BIT.b, md.AI_INTENT.SHOOT)
    return
  end
  -- Waiting for orders, a teammate carries the ball at a jog and leaves the
  -- shooting (beyond point-blank) to the captain's call.
  if orders and cmd ~= md.CMD.SHOOT then p.ai_gait = WALK end
  if dgoal2 <= r2(tune.AI_SHOOT_CLOSE)
      or (not orders and dgoal2 <= r2(tune.AI_SHOOT) and off_y <= fx.from_int(56)) then
    set_target(p, gx, cy)
    commit(p, input.BIT.b, md.AI_INTENT.SHOOT)
    return
  end
  -- pressure: an opponent close and not behind us
  local opp, od2 = nearest_opponent(world, p, p.x, p.y)
  local pressured = opp and od2 <= r2(tune.AI_PRESSURE)
    and (opp.x - p.x) * p.attack_dir > -fx.from_int(6)
  local passing = cmd ~= md.CMD.SHOOT -- told to shoot: drive on into range
  if passing and pressured then
    local mate = best_option(world, p, false)
    if mate then
      set_target(p, mate.x, mate.y)
      commit(p, input.BIT.a, md.AI_INTENT.PASS, mate.id)
      return
    end
  elseif passing and rng.int(world.rng, tune.AI_FORWARD_PASS) == 0 then
    local mate = best_option(world, p, not orders)
    if mate and orders and mate.id ~= captain.id then mate = nil end
    if mate then
      set_target(p, mate.x, mate.y)
      commit(p, input.BIT.a, md.AI_INTENT.PASS, mate.id)
      return
    end
  end
  -- dribble at goal (aim a little in front of the mouth), dodging a blocker
  local tx = gx - p.attack_dir * fx.from_int(24)
  local ty = cy
  if opp and play.lane_blocked(world, p.team, p.x, p.y, tx, ty)
      and od2 <= r2(64) then
    local step = fx.from_int(tune.AI_DODGE)
    ty = (opp.y >= p.y) and (p.y - step) or (p.y + step)
    tx = p.x + p.attack_dir * fx.from_int(24)
  end
  set_target(p, clamp_pitch(tx, ty))
end

-- ---------------------------------------------------------------------------
local function support_decide(world, p, carrier)
  local tune = world.tune
  local cd = depth_of(world, p, carrier.x)
  local ax, ay = anchor(world, p, true)
  local tx, ty = ax, ay
  if p.role == "FW" then
    local want = cd + fx.from_int(tune.RUN_AHEAD)
    local cap = fx.from_int(PITCH_LEN - tune.FW_GOAL_GAP)
    if want > cap then want = cap end
    local ad = depth_of(world, p, ax)
    if want > ad then tx = x_at_depth(world, p, want) end
    ty = p.home_y
  elseif p.role == "MF" then
    tx = x_at_depth(world, p, cd - fx.from_int(tune.SUPPORT_BACK))
    local side = fx.from_int(tune.SUPPORT_SIDE)
    ty = (carrier.y < fx.from_int(pitch.CENTER_Y)) and (carrier.y + side) or (carrier.y - side)
  end
  tx, ty = find_space(world, p, tx, ty)
  set_target(p, tx, ty)
  -- make the run at a sprint when well behind it, otherwise jog into shape
  p.ai_gait = (dist2(p.x, p.y, tx, ty) > r2(48)
    and (tx - p.x) * p.attack_dir > 0) and DASH or WALK
end

local function defend_decide(world, p, carrier)
  local tune = world.tune
  local b = world.ball
  -- A PRESS order sends a teammate even when the captain himself is closest.
  local press = order(world, p) == md.CMD.PRESS
  local list = ranked(world, p.team, carrier.x, carrier.y, press and world.controlled or nil,
    tune.GOAL_SIDE > 0 and p.attack_dir or nil, tune.GOAL_SIDE)
  local rank = 0
  for i, e in ipairs(list) do if e.q.id == p.id then rank = i end end
  local own_gx = fx.from_int(matchmod.own_goal_x(world, p.team))
  local cy = fx.from_int(pitch.CENTER_Y)
  if rank == 1 then
    -- presser: close down goal-side of the carrier
    local d2 = dist2(p.x, p.y, carrier.x, carrier.y)
    p.ai_gait = (d2 <= r2(tune.AI_CHASE_RADIUS)) and DASH or WALK
    local held = world.tick - b.settle -- ticks the carrier has had the ball
    local gap = tune.PRESS_GAP
    local danger = dist2(carrier.x, carrier.y, own_gx, cy) <= r2(tune.DANGER)
    if tune.CONTAIN_GAP > 0 and not press and not danger then
      -- Profiles: react, close down, then stand off goal-side until the next
      -- honest tackle chance instead of swarming the carrier.
      if held < tune.AI_REACT then p.ai_gait = WALK end
      if held < tune.AI_SETTLE_TICKS or (world.tick - p.ai_tackle) < tune.AI_TACKLE_COOLDOWN then
        gap = tune.CONTAIN_GAP
      end
    end
    local ux, uy = play.scale_to(own_gx - carrier.x, cy - carrier.y, fx.from_int(gap))
    set_target(p, carrier.x + ux, carrier.y + uy)
    -- F-08 fair pressure: never an immune keeper, respect the acquisition grace
    -- and this player's cooldown, only within reach of the ball.
    if not carrier.is_gk
        and (world.tick - b.settle) >= tune.AI_SETTLE_TICKS
        and (world.tick - p.ai_tackle) >= tune.AI_TACKLE_COOLDOWN
        and dist2(p.x, p.y, b.x, b.y) <= r2(md.AI_TACKLE_RANGE) then
      commit(p, input.BIT.a, md.AI_INTENT.TACKLE)
    end
    return
  end
  if rank == 2 then
    -- cover: mark the most dangerous other attacker, goal-side
    local mark, md2
    for _, q in ipairs(world.players) do
      if q.team ~= p.team and q.team ~= 0 and not q.is_gk and q.id ~= carrier.id
          and not incapacitated(q) then
        local d2 = dist2(q.x, q.y, own_gx, cy)
        if not mark or d2 < md2 then mark, md2 = q, d2 end
      end
    end
    if mark then
      local ux, uy = play.scale_to(own_gx - mark.x, cy - mark.y, fx.from_int(tune.COVER_GAP))
      local tx, ty = clamp_pitch(mark.x + ux, mark.y + uy)
      set_target(p, tx, ty)
      p.ai_gait = (dist2(p.x, p.y, tx, ty) > r2(56)) and DASH or WALK
      return
    end
  end
  -- hold the defensive shape (no push), dropping a little
  local ax, ay = anchor(world, p, false)
  local d = depth_of(world, p, ax) - fx.from_int(16)
  if d < fx.from_int(26) then d = fx.from_int(26) end
  set_target(p, clamp_pitch(x_at_depth(world, p, d), ay))
  p.ai_gait = WALK
end

local function loose_decide(world, p)
  local tune = world.tune
  local b = world.ball
  local m = world.match
  if m.pass_to == p.id then
    p.ai_gait = DASH
    set_target(p, play.intercept_point(b, p.x, p.y))
    return
  end
  -- Profiles: opponents need a moment to read a pass before they go for it.
  if m.pass_to ~= 0 and world.players[m.pass_to].team ~= p.team
      and (world.tick - m.pass_tick) < tune.AI_REACT then
    p.ai_gait = WALK
    return
  end
  local press = order(world, p) == md.CMD.PRESS
  local list = ranked(world, p.team, b.x, b.y, press and world.controlled or nil)
  if list[1] and list[1].q.id == p.id then
    local d2 = list[1].d2
    p.ai_gait = (d2 <= r2(tune.AI_CHASE_RADIUS)) and DASH or WALK
    set_target(p, play.intercept_point(b, p.x, p.y))
    return
  end
  local ours = b.last_touch ~= 0 and world.players[b.last_touch].team == p.team
  p.ai_gait = WALK
  set_target(p, clamp_pitch(anchor(world, p, ours)))
end

local function decide(world, p)
  local b = world.ball
  if p.is_gk then gk_decide(world, p) return end
  if b.owner == p.id then carrier_decide(world, p) return end
  if b.owner == 0 then loose_decide(world, p) return end
  local carrier = world.players[b.owner]
  if carrier.team == p.team then
    support_decide(world, p, carrier)
  else
    defend_decide(world, p, carrier)
  end
end

-- Per-tick AI update. Called before movement each tick. Decisions refresh on a
-- staggered cadence (keepers and live pass receivers every tick); the action
-- button is a one-tick edge (p.ai_action).
function ai.update(world)
  if not world.match then return end
  local tune = world.tune
  local live = (world.match.phase == md.PHASE.PLAY)
  local m = world.match
  for _, p in ipairs(world.players) do
    if p.team ~= 0 and p.id ~= world.controlled then
      if not live or incapacitated(p) then
        p.ai_mask, p.ai_action = 0, 0
      else
        local decide_tick = (world.tick - p.ai_decide) >= tune.AI_DECIDE_TICKS
        if order(world, p) ~= md.CMD.NONE and (p.ai_decide <= m.cmd_tick
            or (world.ball.owner == p.id and world.tick - p.ai_decide >= md.CMD_RETRY)) then
          decide_tick = true -- a captain's command is answered at once
        end
        if decide_tick then
          p.ai_decide = world.tick
          p.ai_action = 0
          p.ai_intent = md.AI_INTENT.NONE
          p.ai_target = 0
          decide(world, p)
        elseif p.is_gk and world.ball.owner ~= p.id then
          gk_decide(world, p) -- keepers position every tick (no RNG use)
        elseif m.pass_to == p.id and world.ball.owner == 0 then
          p.ai_gait = DASH
          set_target(p, play.intercept_point(world.ball, p.x, p.y))
        end
        if p.is_gk then gk_react(world, p) end
        -- F-08 gait governor: never keep a gait above the role's tier.
        local tier = p.ai_gait
        if p.gait > tier then p.gait = tier end
        local mm = move_mask(p, p.ai_tx, p.ai_ty, tier)
        -- a keeper on the ground after a dive stays down until it recovers
        if p.is_gk and p.action == 3 and p.action_timer > 0 then mm = 0 end
        p.ai_mask = mm
        if decide_tick and p.ai_action ~= 0 then
          p.ai_mask = mm + p.ai_action
        end
      end
    end
  end
end

return ai

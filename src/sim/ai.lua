-- GOL4 minimal playable AI (G5 placeholder). Deterministic decisions + the G3
-- movement / G4 action model: every AI entity is driven through the SAME
-- step_player / resolve_actions path as a human, by synthesizing an input mask.
-- Full tactical AI (formations roaming, commands, personality obedience,
-- per-team tendencies) is G6; full goalkeeper mechanics are G7. Nothing here is
-- a parity claim — all tuning is PROVISIONAL (ESTIMATED) in src/data/match.lua.
--
-- Design goals (task): teammates hold shape / support / move to reachable passes
-- (never all chase at once); opponents chase / intercept / tackle / dribble /
-- pass / shoot / recover; keepers position / catch / release. Competent enough to
-- score against an idle human team, beatable by a human.

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local movement = require("src.data.movement")
local input = require("src.sim.input")
local ballmod = require("src.sim.ball")
local matchmod = require("src.sim.match")
local rng = require("src.sim.rng")

local ai = {}

-- Seeded positional jitter (px) so different seeds play different matches.
-- PROVISIONAL: the original AI RNG is UNKNOWN; this is GOL4's own seeded model.
local function jitter(world, amp)
  return (rng.int(world.rng, 2 * amp + 1) - amp) * fx.SCALE
end

local function sign(v)
  if v > 0 then return 1 elseif v < 0 then return -1 end
  return 0
end

local function dir_mask(dx, dy)
  local names = {}
  if dx > 0 then names[#names + 1] = "right" elseif dx < 0 then names[#names + 1] = "left" end
  if dy > 0 then names[#names + 1] = "down" elseif dy < 0 then names[#names + 1] = "up" end
  return input.mask(names)
end

local function toward(ax, ay, bx, by)
  return sign(bx - ax), sign(by - ay)
end

local function dist2(ax, ay, bx, by)
  return ballmod.dist2(ax, ay, bx, by)
end

local function nearest(world, team, x, y, exclude)
  return matchmod.nearest_field(world, team, x, y, exclude)
end

-- Movement mask toward a target with a deadzone + gait escalation. Reuses the G3
-- double-tap chain: while below the desired tier it alternates release/press to
-- climb walk->dash->hustle, then holds. PROVISIONAL driver.
local function move_mask(p, tx, ty, tier)
  local dx, dy = toward(p.x, p.y, tx, ty)
  if dx == 0 and dy == 0 then return 0 end
  if dist2(p.x, p.y, tx, ty) <= ballmod.radius2(md.AI_DEADZONE) then return 0 end
  if tier >= movement.GAIT_DASH and p.gait < tier then
    if p.ai_rel == 0 then
      p.ai_rel = 1
      return 0 -- release tick (creates the re-press edge next tick)
    end
    p.ai_rel = 0
  end
  return dir_mask(dx, dy)
end

local function set_target(p, x, y)
  p.ai_tx, p.ai_ty = x, y
end

-- Explicit deterministic integer halving for AI target midpoints (review F-04).
-- Ordinary `/ 2` could leave a fractional Q8.8 value (odd sum) that integer
-- serialization silently truncates, hiding future-affecting state from the hash.
-- fx.div truncates toward zero exactly on every platform.
local TWO = fx.from_int(2)
local function half(v)
  return fx.div(v, TWO)
end

-- Goalkeeper placeholder (G7 owns full mechanics). Position on the goal line,
-- track the ball y, catch reachable incoming balls, hold then release.
local function gk_decide(world, p)
  local b = world.ball
  local gx = matchmod.own_goal_x(world, p.team)
  local dir = p.attack_dir
  local rest_x = fx.from_int(gx + dir * md.GK_LINE_OFF)
  if b.owner == p.id then
    p.ai_hold = p.ai_hold + 1
    set_target(p, rest_x, fx.from_int(pitch.CENTER_Y))
    if p.ai_hold >= md.GK_HOLD_TICKS then
      local mate = nearest(world, p.team, p.x, p.y, p.id)
      if mate then
        set_target(p, mate.x, mate.y)
        p.ai_action = input.BIT.a
      else
        p.ai_action = input.BIT.b
      end
      p.ai_hold = 0
    end
    return
  end
  p.ai_hold = 0
  local ty = fx.clamp(b.y, fx.from_int(md.MOUTH_Y0), fx.from_int(md.MOUTH_Y1))
  local tx = rest_x
  if b.owner == 0 and dist2(b.x, b.y, fx.from_int(gx), b.y) < ballmod.radius2(md.GK_BOX_DEPTH) then
    -- Ordered bounds regardless of attack direction (review F-03): for the
    -- right-side keeper gx + dir*depth < gx, which inverted fx.clamp and pinned
    -- the target to the goal line instead of tracking the ball into the box.
    local bx = gx + dir * md.GK_BOX_DEPTH
    local lo, hi = gx, bx
    if lo > hi then lo, hi = hi, lo end
    tx = fx.clamp(b.x, fx.from_int(lo), fx.from_int(hi))
    ty = b.y
  end
  set_target(p, tx, ty)
end

-- Carrier AI: dribble toward the opponent goal, shoot in range, pass under pressure.
local function carrier_decide(world, p)
  local gx = fx.from_int(matchmod.opp_goal_x(world, p.team))
  local gy = fx.from_int(pitch.CENTER_Y)
  local d2goal = dist2(p.x, p.y, gx, gy)
  local opp, opp_d2 = nearest(world, (p.team == 1) and 2 or 1, p.x, p.y, nil)
  if d2goal <= ballmod.radius2(md.AI_SHOOT_RANGE) then
    set_target(p, gx, gy)
    p.ai_action = input.BIT.b
    return
  end
  if opp and opp_d2 <= ballmod.radius2(md.AI_PASS_PRESSURE) then
    local mate = nearest(world, p.team, gx, gy, p.id)
    if mate then
      set_target(p, mate.x, mate.y)
      p.ai_action = input.BIT.a
      return
    end
  end
  set_target(p, gx, gy)
end

local function decide(world, p)
  local b = world.ball
  local owner_team = (b.owner ~= 0) and world.players[b.owner].team or 0
  if p.is_gk then gk_decide(world, p) return end

  if owner_team == p.team then
    if b.owner == p.id then
      carrier_decide(world, p)
    else
      local shift = fx.from_int(md.AI_SUPPORT_SHIFT) * p.attack_dir
      local ty = fx.clamp(b.y, fx.from_int(pitch.PLAY_Y0), fx.from_int(pitch.PLAY_Y1))
      set_target(p, p.home_x + shift + jitter(world, 6), half(p.home_y + ty) + jitter(world, 6))
    end
    return
  end

  if b.owner == 0 then
    local chaser = nearest(world, p.team, b.x, b.y, nil)
    if chaser and chaser.id == p.id then
      set_target(p, b.x, b.y)
    else
      set_target(p, p.home_x + jitter(world, 6), p.home_y + jitter(world, 6))
    end
    return
  end

  local carrier = world.players[b.owner]
  local chaser = nearest(world, p.team, carrier.x, carrier.y, nil)
  if chaser and chaser.id == p.id then
    set_target(p, carrier.x, carrier.y)
    if dist2(p.x, p.y, carrier.x, carrier.y) <= ballmod.radius2(md.AI_TACKLE_RANGE) then
      p.ai_action = input.BIT.a
    end
  else
    local gx = fx.from_int(matchmod.own_goal_x(world, p.team))
    set_target(p, half(p.home_x + gx) + jitter(world, 6), half(p.home_y + b.y) + jitter(world, 6))
  end
end

-- Per-tick AI update. Called before movement each tick. Decisions refresh on a
-- staggered cadence; the action button is a one-tick edge (p.ai_action).
function ai.update(world)
  if not world.match then return end
  local live = (world.match.phase == md.PHASE.PLAY)
  for _, p in ipairs(world.players) do
    if p.team ~= 0 and p.id ~= world.controlled then
      if not live or p.down_timer > 0 or p.getup_timer > 0 then
        p.ai_mask, p.ai_action = 0, 0
      else
        local decide_tick = (world.tick - p.ai_decide) >= md.AI_DECIDE_TICKS
        if decide_tick then
          p.ai_decide = world.tick
          p.ai_action = 0
          decide(world, p)
        end
        local mm = move_mask(p, p.ai_tx, p.ai_ty, movement.GAIT_DASH)
        p.ai_mask = mm
        if decide_tick and p.ai_action ~= 0 then
          p.ai_mask = mm + p.ai_action
        end
      end
    end
  end
end

return ai

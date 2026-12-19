-- Scripted "intentional player" for GOL4 match measurement and evidence capture
-- (tools only; the game never requires tools/). Drives the controlled player
-- purely through physical controller masks, the way a person would: chase and
-- tackle the carrier, dribble at goal with a double-tap sprint, pass toward an
-- OPEN teammate by holding the direction to that teammate + A when pressured,
-- shoot (B) inside ~105 px. Reads only fields shared by the baseline (5060a37)
-- and the rescue candidate so the same policy measures both builds.
--
-- It is supporting evidence about controls turning intent into outcomes, NOT a
-- claim about human enjoyment.
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")

local A, B = input.BIT.a, input.BIT.b

local S = fx.SCALE
local function px(v) return v / S end
local function dist(ax, ay, bx, by)
  local dx, dy = (ax - bx) / S, (ay - by) / S
  return math.sqrt(dx * dx + dy * dy)
end
local function speed(p) return math.sqrt(p.vx * p.vx + p.vy * p.vy) / S end

local function opp_goal_x(w, team)
  local first = (w.match.half == 1)
  local dir = (team == 1) == first and 1 or -1
  return dir > 0 and pitch.GOAL_R_X or pitch.GOAL_L_X, dir
end

local function field(w, team)
  local t = {}
  for _, p in ipairs(w.players) do
    if p.team == team and not p.is_gk then t[#t + 1] = p end
  end
  return t
end

local function nearest_opp(w, p)
  local best, bd
  for _, q in ipairs(w.players) do
    if q.team ~= p.team and q.team ~= 0 and q.down_timer == 0 then
      local d = dist(q.x, q.y, p.x, p.y)
      if not best or d < bd then best, bd = q, d end
    end
  end
  return best, bd
end

-- Direction mask from p toward a target (8-way, 2 px deadzone).
local function dir_names(p, tx, ty)
  local n = {}
  if tx > p.x + 2 * S then n[#n + 1] = "right" elseif tx < p.x - 2 * S then n[#n + 1] = "left" end
  if ty > p.y + 6 * S then n[#n + 1] = "down" elseif ty < p.y - 6 * S then n[#n + 1] = "up" end
  return n
end

-- The open teammate the player would choose: ahead of the ball, not marked
-- (nearest opponent > 24 px), clear-ish lane. Returns nil when nobody is open.
local function choose_receiver(w, p, gdir)
  local best, bscore
  for _, q in ipairs(field(w, p.team)) do
    if q.id ~= p.id and q.down_timer == 0 and q.getup_timer == 0 then
      local d = dist(q.x, q.y, p.x, p.y)
      local _, od = nearest_opp(w, q)
      local ahead = (q.x - p.x) / S * gdir
      if d >= 32 and d <= 170 and od > 24 and ahead > -20 then
        local score = ahead + od * 0.5 - d * 0.2
        if not best or score > bscore then best, bscore = q, score end
      end
    end
  end
  return best
end

local function new_pilot()
  return { press_cd = 0, last_dir = 0, tapped = false, held = 0, intent = nil }
end

-- One tick of the intentional-player policy. Returns the controller mask and an
-- optional event { kind = "pass"|"shot"|"tackle", target = id, dir = names }.
local function pilot(ap, w)
  local p = w.players[w.controlled]
  local b = w.ball
  local gx, gdir = opp_goal_x(w, p.team)
  local gxf, gyf = gx * S, pitch.CENTER_Y * S
  if ap.press_cd > 0 then ap.press_cd = ap.press_cd - 1 end
  local names, ev
  local btn = 0

  if b.owner == p.id then
    local dgoal = dist(p.x, p.y, gxf, gyf)
    local _, od = nearest_opp(w, p)
    local ready = ap.press_cd == 0 and p.action_timer == 0
    if dgoal <= 105 and ready then
      names = dir_names(p, gxf, gyf)
      btn = B
      ev = { kind = "shot" }
      ap.press_cd = 24
    elseif od and od <= 40 and ready then
      local mate = choose_receiver(w, p, gdir)
      if mate then
        names = dir_names(p, mate.x, mate.y)
        if #names == 0 then names = { gdir > 0 and "right" or "left" } end
        btn = A
        ev = { kind = "pass", target = mate.id, dx = mate.x - p.x, dy = mate.y - p.y }
        ap.press_cd = 24
      else
        names = dir_names(p, gxf, p.y + ((p.y < gyf) and -30 * S or 30 * S))
      end
    else
      names = dir_names(p, gxf, gyf)
    end
  elseif b.owner ~= 0 and w.players[b.owner].team ~= p.team then
    local c = w.players[b.owner]
    names = dir_names(p, c.x, c.y)
    if ap.press_cd == 0 and p.action_timer == 0
        and (dist(c.x, c.y, p.x, p.y) <= 22 or dist(b.x, b.y, p.x, p.y) <= 22) then
      btn = A
      ev = { kind = "tackle" }
      ap.press_cd = 20
    end
  else
    names = dir_names(p, b.x, b.y)
  end

  -- Sprint like a person: when starting to move in a new direction, double-tap
  -- once (press, release one tick, press again). Same physical input on both builds.
  local m = input.mask(names)
  if m ~= 0 then
    if m ~= ap.last_dir then ap.tapped = false; ap.held = 0 end
    ap.held = ap.held + 1
    if not ap.tapped and ap.held == 3 then
      m = 0 -- the release tick of the double-tap
      ap.tapped = true
    end
  end
  ap.last_dir = (m ~= 0) and m or ap.last_dir
  if m == 0 and #names == 0 then ap.last_dir = 0 end
  return m + btn, ev
end


return {
  pilot = pilot, new_pilot = new_pilot, dist = dist, speed = speed, px = px,
  field = field, opp_goal_x = opp_goal_x, dir_names = dir_names,
  nearest_opp = nearest_opp, A = A, B = B,
}

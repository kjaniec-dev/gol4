-- GOL4 match-mode play mechanics (G5 gameplay rescue): directional passing,
-- aimed shooting and pass reception. Pure, deterministic integer math (Q8.8
-- positions, exact integer square roots); no love, no floats in decisions that
-- reach the canonical state beyond IEEE-exact integer arithmetic.
--
-- Tuning comes from world.tune (src/data/profiles.lua).
-- Design (src/data/feel.lua, evidence class DESIGN -- not parity):
--   * the held direction chooses the pass receiver (cone + distance + open
--     lane); no direction = facing. Nobody in the cone = pass into space;
--   * the ball is played to where the receiver will be, at a pace that arrives
--     at ARRIVE_SPEED (rolling friction from src/data/ball.lua);
--   * shots aim inside a post: UP/DOWN pick the side, neutral picks the side
--     away from the keeper; a seeded error grows with distance;
--   * the receiver runs to the closest reachable point on the ball's path.

local fx = require("src.sim.fixed")
local balldata = require("src.data.ball")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local rng = require("src.sim.rng")

local play = {}

local S = fx.SCALE

-- Exact floor(sqrt(n)) for a non-negative integer n < 2^52. The float sqrt is
-- only a starting guess; the correction loops make the result exact, so every
-- platform returns the same integer.
function play.isqrt(n)
  if n <= 0 then return 0 end
  local x = math.floor(math.sqrt(n))
  while x * x > n do x = x - 1 end
  while (x + 1) * (x + 1) <= n do x = x + 1 end
  return x
end
local isqrt = play.isqrt

-- Integer division truncating toward zero (operands are exact integers).
local function tdiv(a, b)
  local q = a / b
  if q >= 0 then return math.floor(q) end
  return -math.floor(-q)
end
play.tdiv = tdiv

-- Length of a Q8.8 vector, in Q8.8.
function play.len(dx, dy)
  return isqrt(dx * dx + dy * dy)
end

-- Scale a Q8.8 vector to length `speed` (Q8.8). Zero vector stays zero.
function play.scale_to(dx, dy, speed)
  local l = play.len(dx, dy)
  if l == 0 then return 0, 0 end
  return tdiv(dx * speed, l), tdiv(dy * speed, l)
end

-- Q8.8 unit vector for an 8-way input direction (cardinal 256, diagonal 181).
function play.unit8(dx, dy)
  if dx ~= 0 and dy ~= 0 then return dx * 181, dy * 181 end
  return dx * S, dy * S
end

-- Ground-pass launch speed (Q8.8) so a rolling ball covers `d` (Q8.8) and
-- arrives at ARRIVE_SPEED: v0^2 = arrive^2 + 2 * friction * d. With friction in
-- Q8.8 px/tick^2 the Q16.16 product 2*f*d is exact.
function play.pass_speed(d, tune)
  local a = tune.ARRIVE_SPEED
  local v = isqrt(a * a + 2 * balldata.ROLL_FRICTION * d)
  if v < tune.PASS_SPEED_MIN then v = tune.PASS_SPEED_MIN end
  if v > tune.PASS_SPEED_MAX then v = tune.PASS_SPEED_MAX end
  return v
end

local function incapacitated(q)
  return q.down_timer > 0 or q.getup_timer > 0
end

-- Is an opponent of `team` standing in the lane from (ax,ay) to (bx,by)?
local function lane_blocked(world, team, ax, ay, bx, by)
  local vx, vy = bx - ax, by - ay
  local l2 = vx * vx + vy * vy
  if l2 == 0 then return false end
  local w = world.tune.PASS_LANE_WIDTH * S
  for _, o in ipairs(world.players) do
    if o.team ~= team and o.team ~= 0 and not incapacitated(o) then
      local ox, oy = o.x - ax, o.y - ay
      local t = ox * vx + oy * vy
      if t > 0 and t < l2 then
        -- squared perpendicular distance = |o|^2 - t^2/l2, compared exactly:
        -- (|o|^2 * l2 - t^2) < w^2 * l2
        local o2 = ox * ox + oy * oy
        if o2 * l2 - t * t < w * w * l2 then return true end
      end
    end
  end
  return false
end
play.lane_blocked = lane_blocked

-- Where a teammate will be after the pass travels (lead on its velocity).
local function lead_point(q, d, tune)
  local t = math.floor(fx.to_int(d) / tune.LEAD_DIV)
  if t > tune.LEAD_MAX then t = tune.LEAD_MAX end
  return q.x + q.vx * t, q.y + q.vy * t
end

-- Choose the receiver for a pass from p along the 8-way direction (dx, dy).
-- Returns the teammate (or nil) and its score. Deterministic: id-ascending,
-- strict > on score.
function play.pick_receiver(world, p, dx, dy)
  local tune = world.tune
  local ux, uy = play.unit8(dx, dy)
  local best, best_score = nil, nil
  for _, q in ipairs(world.players) do
    if q.team == p.team and q.id ~= p.id and not q.is_gk and not incapacitated(q) then
      local vx, vy = q.x - p.x, q.y - p.y
      local d = play.len(vx, vy)
      if d >= tune.PASS_MIN * S and d <= tune.PASS_MAX * S then
        local cos_q = tdiv(vx * ux + vy * uy, d) -- Q8.8 cosine
        if cos_q >= tune.PASS_CONE_COS then
          local score = cos_q - tdiv(fx.to_int(d) * tune.PASS_DIST_WEIGHT, 5)
          local lx, ly = lead_point(q, d, tune)
          if lane_blocked(world, p.team, p.x, p.y, lx, ly) then
            score = score - tune.PASS_LANE_PENALTY
          end
          if not best or score > best_score then best, best_score = q, score end
        end
      end
    end
  end
  return best, best_score
end

-- Teammate nearest a world point (a space-pass runner), within `r` px.
local function runner_for(world, p, x, y, r)
  local best, bd2
  for _, q in ipairs(world.players) do
    if q.team == p.team and q.id ~= p.id and not q.is_gk and not incapacitated(q) then
      local dx, dy = q.x - x, q.y - y
      local d2 = dx * dx + dy * dy
      if d2 <= (r * S) * (r * S) and (not best or d2 < bd2) then best, bd2 = q, d2 end
    end
  end
  return best
end

-- Plan a pass. `target` (optional) forces the receiver (AI / keeper choice).
-- Returns { vx, vy, to } -- the ball velocity (Q8.8) and the receiver id (0 =
-- nobody runs onto it).
function play.plan_pass(world, p, dx, dy, target)
  local tune = world.tune
  local q = target
  if not q then
    if dx == 0 and dy == 0 then dx, dy = balldata.face_dir(p.face) end
    q = play.pick_receiver(world, p, dx, dy)
  end
  local b = world.ball
  local ox, oy = b.x, b.y
  if q then
    local d = play.len(q.x - ox, q.y - oy)
    local tx, ty = lead_point(q, d, tune)
    tx = fx.clamp(tx, fx.from_int(pitch.PLAY_X0 + 4), fx.from_int(pitch.PLAY_X1 - 4))
    ty = fx.clamp(ty, fx.from_int(pitch.PLAY_Y0 + 4), fx.from_int(pitch.PLAY_Y1 - 4))
    local dd = play.len(tx - ox, ty - oy)
    local vx, vy = play.scale_to(tx - ox, ty - oy, play.pass_speed(dd, tune))
    if vx == 0 and vy == 0 then
      vx, vy = play.scale_to(q.x - ox, q.y - oy, tune.PASS_SPEED_MIN)
    end
    return { vx = vx, vy = vy, to = q.id }
  end
  -- Into space along the held direction.
  local ux, uy = play.unit8(dx, dy)
  local len = tune.SPACE_PASS * S
  local vx, vy = play.scale_to(ux, uy, play.pass_speed(len, tune))
  local lx = ox + tdiv(ux * tune.SPACE_PASS, 1)
  local ly = oy + tdiv(uy * tune.SPACE_PASS, 1)
  local r = runner_for(world, p, lx, ly, tune.SPACE_RECEIVER)
  return { vx = vx, vy = vy, to = r and r.id or 0 }
end

-- Plan a shot at the opponent goal. aim_dy: -1 = top side, +1 = bottom side,
-- 0 = away from the keeper. Returns vx, vy, vz (Q8.8). Consumes one seeded RNG
-- draw (deterministic order: only when a shot is actually taken).
function play.plan_shot(world, p, aim_dy, goal_x, running)
  local tune = world.tune
  local b = world.ball
  local gx = fx.from_int(goal_x)
  local top = md.MOUTH_Y0 + tune.SHOT_POST_IN
  local bot = md.MOUTH_Y1 - tune.SHOT_POST_IN
  local ty
  if aim_dy < 0 then
    ty = top
  elseif aim_dy > 0 then
    ty = bot
  else
    -- the side away from the defending keeper
    local gk
    for _, q in ipairs(world.players) do
      if q.is_gk and q.team ~= p.team then gk = q end
    end
    if gk and tune.SMART_AIM then
      local function miss(post) -- keeper's distance from the shot line (Q8.8)
        local vx, vy = gx - b.x, fx.from_int(post) - b.y
        local cross = (gk.x - b.x) * vy - (gk.y - b.y) * vx
        return math.floor(math.abs(cross) / math.max(1, play.len(vx, vy)))
      end
      ty = (miss(top) >= miss(bot)) and top or bot
    elseif gk and gk.y > fx.from_int(pitch.CENTER_Y) then ty = top
    elseif gk and gk.y < fx.from_int(pitch.CENTER_Y) then ty = bot
    else ty = (b.y > fx.from_int(pitch.CENTER_Y)) and top or bot end
  end
  local d = play.len(gx - b.x, fx.from_int(ty) - b.y)
  local e = math.floor(fx.to_int(d) / tune.SHOT_ERR_DIV)
  local err = rng.int(world.rng, 2 * e + 1) - e
  local tyf = fx.from_int(ty + err)
  local spd = running and tune.SHOT_SPEED_RUN or tune.SHOT_SPEED
  local vx, vy = play.scale_to(gx - b.x, tyf - b.y, spd)
  local vz = (d > tune.SHOT_LONG * S) and tune.SHOT_VZ_LONG or tune.SHOT_VZ
  return vx, vy, vz
end

-- Closest reachable point on a moving free ball's remaining path to (rx, ry).
-- Rolling distance left = v^2 / (2 * friction). Returns a Q8.8 world point.
function play.intercept_point(b, rx, ry)
  local vx, vy = b.vx, b.vy
  local v = play.len(vx, vy)
  if v < balldata.REST_EPS then return b.x, b.y end
  local remaining = tdiv(v * v, 2 * balldata.ROLL_FRICTION) -- Q8.8
  local s = tdiv((rx - b.x) * vx + (ry - b.y) * vy, v)     -- Q8.8 along the path
  if s < 0 then s = 0 end
  if s > remaining then s = remaining end
  return b.x + tdiv(vx * s, v), b.y + tdiv(vy * s, v)
end

-- Predicted y where a free ball crosses the goal-line plane x = line_x (Q8.8),
-- or nil when it is not heading there. Straight-line (drag ignored).
function play.crossing_y(b, line_x)
  if b.vx == 0 then return nil end
  local dx = line_x - b.x
  if (dx > 0) ~= (b.vx > 0) then return nil end
  return b.y + tdiv(b.vy * dx, b.vx)
end

return play

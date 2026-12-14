-- G5 review F-03 regressions: the goalkeeper box clamp uses ordered lower/upper
-- bounds regardless of attack direction (the right-side keeper previously inverted
-- fx.clamp and pinned its target to the goal line). Verify keeper positioning and
-- interception on BOTH sides in BOTH halves. Placeholder keeper scope (full keeper
-- mechanics remain G7). All headless / deterministic.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local matchmod = require("src.sim.match")

local function live_match(seed)
  local w = sim.new({ match = true, seed = seed or 1 })
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  return w
end

local function second_half(seed)
  local w = live_match(seed)
  for _ = 1, 20000 do
    sim.step(w, { 0 })
    if w.match.phase == md.PHASE.HALFTIME then break end
  end
  for _ = 1, md.HALFTIME_TICKS + md.KICKOFF_TICKS + 2 do sim.step(w, { 0 }) end
  return w
end

-- Force a fresh keeper decision with a free ball at (bx, CENTER_Y) and return the
-- keeper's resulting target x. The ball is placed inside the keeper's box.
local function keeper_target_x(w, gk_id, bx)
  local gk = w.players[gk_id]
  gk.ai_decide = -1000
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = fx.from_int(bx), fx.from_int(pitch.CENTER_Y), 0
  b.px, b.py, b.pz = b.x, b.y, 0
  b.vx, b.vy, b.vz = 0, 0, 0
  b.lock_player, b.lock_tick = 0, -1000
  sim.step(w, { 0 })
  return gk.ai_tx, b.x
end

-- Roll a free ball toward a goal and assert the defending keeper catches it before
-- it crosses (no goal from this ball).
local function intercepts(w, gk_id, bx, vx)
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = fx.from_int(bx), fx.from_int(pitch.CENTER_Y), 0
  b.px, b.py, b.pz = b.x, b.y, 0
  b.vx, b.vy, b.vz = fx.from_int(vx), 0, 0
  b.last_touch = 1
  b.out_side, b.line_side = 0, 0
  b.lock_player, b.lock_tick = 0, -1000
  w.players[gk_id].ai_decide = -1000
  local s1, s2 = w.match.score[1], w.match.score[2]
  for _ = 1, 80 do
    sim.step(w, { 0 })
    if b.owner == gk_id then return true, s1, s2 end
  end
  return false, s1, s2
end

local cases = {}
local function case(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

case("keeper: half-1 box clamp tracks the ball on BOTH sides (ordered bounds)", function()
  local w = live_match(1)
  -- left keeper (team 1, attacks right, defends left goal x=32, box 32..92)
  local tx, bx = keeper_target_x(w, 6, pitch.GOAL_L_X + 30)
  T.eq(tx, bx, "left keeper targets the ball x inside its box")
  -- right keeper (team 2, attacks left, defends right goal x=480, box 420..480)
  local w2 = live_match(1)
  local tx2, bx2 = keeper_target_x(w2, 12, pitch.GOAL_R_X - 30)
  T.eq(tx2, bx2, "right keeper targets the ball x inside its box (F-03 inverted clamp)")
end)

case("keeper: half-2 box clamp tracks the ball on BOTH sides after sides switch", function()
  local w = second_half(1)
  T.eq(w.match.half, 2)
  T.eq(w.match.attack[1], -1, "team 1 attacks left in half 2 (defends right)")
  -- team 1 keeper now defends the RIGHT goal
  local tx, bx = keeper_target_x(w, 6, pitch.GOAL_R_X - 30)
  T.eq(tx, bx, "half-2 right-side keeper (team 1) tracks the ball")
  -- team 2 keeper now defends the LEFT goal
  local w2 = second_half(1)
  local tx2, bx2 = keeper_target_x(w2, 12, pitch.GOAL_L_X + 30)
  T.eq(tx2, bx2, "half-2 left-side keeper (team 2) tracks the ball")
end)

case("keeper: half-1 intercepts a mirrored incoming ball on both sides", function()
  local w = live_match(1)
  local caught = intercepts(w, 12, pitch.GOAL_R_X - 40, 2) -- toward right goal
  T.ok(caught, "right keeper catches the incoming ball")
  local w2 = live_match(1)
  local caught2 = intercepts(w2, 6, pitch.GOAL_L_X + 40, -2) -- toward left goal
  T.ok(caught2, "left keeper catches the incoming ball")
end)

case("keeper: half-2 intercepts a mirrored incoming ball on both sides", function()
  local w = second_half(1)
  local s1, s2 = w.match.score[1], w.match.score[2]
  local caught = intercepts(w, 6, pitch.GOAL_R_X - 40, 2) -- team 1 now defends right
  T.ok(caught, "half-2 right-side keeper (team 1) catches")
  T.eq(w.match.score[1], s1, "no goal conceded from the test ball")
  T.eq(w.match.score[2], s2)
  local w2 = second_half(1)
  local caught2 = intercepts(w2, 12, pitch.GOAL_L_X + 40, -2) -- team 2 defends left
  T.ok(caught2, "half-2 left-side keeper (team 2) catches")
end)

case("keeper: stays within ordered box bounds on both sides during play", function()
  for _, gk_id in ipairs({ 6, 12 }) do
    local w = live_match(1)
    local gk = w.players[gk_id]
    local gx = matchmod.own_goal_x(w, gk.team)
    local dir = gk.attack_dir
    local lo = math.min(gx, gx + dir * md.GK_BOX_DEPTH)
    local hi = math.max(gx, gx + dir * md.GK_BOX_DEPTH)
    for _ = 1, 300 do
      sim.step(w, { 0 })
      local x = fx.to_number(gk.x)
      T.ok(x >= lo - 4 and x <= hi + 4,
        "keeper " .. gk_id .. " inside ordered box [" .. lo .. "," .. hi .. "], x=" .. x)
    end
  end
end)

return cases

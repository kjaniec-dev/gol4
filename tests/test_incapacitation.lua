-- G5 review F-01 regressions: incapacitated (downed / getting-up) players cannot
-- acquire, pass, shoot, float, tackle or jump with the ball; knockdown drops the
-- ball consistently; stale intents never fire during incapacity or after recovery;
-- held movement works once recovery completes; switching prefers eligible players;
-- keeper immunity and the G4 action contracts are preserved. All headless/deterministic.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local movement = require("src.data.movement")

local function live_match(seed)
  local w = sim.new({ match = true, seed = seed or 1 })
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  return w
end

-- Freeze auto-switching so a test can pin the controlled entity.
local function pin_control(w, id)
  w.controlled = id
  w.match.switch_tick = w.tick + 100000
end

-- Move every player except `keep` far away so AI cannot interfere.
local function isolate(w, keep)
  for _, p in ipairs(w.players) do
    if p.id ~= keep then
      p.x, p.y = fx.from_int(60), fx.from_int(200)
      p.px, p.py = p.x, p.y
    end
  end
end

local cases = {}
local function case(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

case("incapacitated: a downed player cannot pick up a free ball", function()
  local w = live_match(1)
  local p = w.players[4]
  p.down_timer = md.DOWN_TICKS
  -- place the ball at the player's EXACT Q8.8 position (a to_number->from_int
  -- round-trip is lossy for fractional fixed-point positions).
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = p.x, p.y, 0
  b.px, b.py, b.pz = p.x, p.y, 0
  b.vx, b.vy, b.vz = 0, 0, 0
  b.lock_player, b.lock_tick = 0, -1000
  sim.step(w, { 0 })
  T.neq(w.ball.owner, p.id, "downed player must not acquire the ball")
end)

case("incapacitated: a getting-up player cannot pick up a free ball", function()
  local w = live_match(1)
  local p = w.players[4]
  p.getup_timer = md.GETUP_TICKS
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = p.x, p.y, 0
  b.px, b.py, b.pz = p.x, p.y, 0
  b.vx, b.vy, b.vz = 0, 0, 0
  b.lock_player, b.lock_tick = 0, -1000
  sim.step(w, { 0 })
  T.neq(w.ball.owner, p.id, "getting-up player must not acquire the ball")
end)

case("incapacitated: a downed owner cannot pass (pending A never fires)", function()
  local w = live_match(1)
  pin_control(w, 1)
  isolate(w, 1)
  local p = w.players[1]
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = p.x, p.y
  p.down_timer = md.DOWN_TICKS -- incapacitated while holding (gate must block)
  local A = input.mask({ "a" })
  for _ = 1, 12 do
    sim.step(w, { A })
    T.eq(w.ball.owner, 1, "downed owner must not pass")
    T.eq(p.action, balldata.ACTION.NONE, "no kick pose while downed")
  end
end)

case("incapacitated: a downed owner cannot float/jump with the ball (A+B)", function()
  local w = live_match(1)
  pin_control(w, 1)
  isolate(w, 1)
  local p = w.players[1]
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = p.x, p.y
  p.down_timer = md.DOWN_TICKS
  local AB = input.mask({ "a", "b" })
  for _ = 1, 12 do
    sim.step(w, { AB })
    T.eq(w.ball.owner, 1, "downed owner must not float/jump with the ball")
    T.eq(p.z, 0, "downed player stays grounded")
  end
end)

case("incapacitated: stale pending action does not fire after recovery", function()
  local w = live_match(1)
  pin_control(w, 1)
  isolate(w, 1)
  local p = w.players[1]
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = p.x, p.y
  p.down_timer = md.DOWN_TICKS
  p.pend_a = w.tick -- intent recorded just before knockdown
  for _ = 1, md.DOWN_TICKS + md.GETUP_TICKS + 12 do
    sim.step(w, { 0 })
    T.eq(w.ball.owner, 1, "stale intent must never fire during/after recovery")
  end
  T.eq(p.pend_a, -1000, "pending intent cleared")
end)

case("incapacitated: held movement works once recovery completes", function()
  local w = live_match(1)
  pin_control(w, 1)
  -- ball held far away by the opponent keeper: no steal / switch interference
  ballmod.give(w.ball, 12)
  w.ball.x, w.ball.y = w.players[12].x, w.players[12].y
  local p = w.players[1]
  p.down_timer = md.DOWN_TICKS
  -- G5 rescue: control normally hands over from a downed player at once (see
  -- the next case). Keep every other team-1 field player down for longer so
  -- there is nobody to hand to, and the F-01 recovery contract stays testable.
  for id = 2, 5 do w.players[id].down_timer = 10 * md.DOWN_TICKS end
  local R = input.mask({ "right" })
  for _ = 1, md.DOWN_TICKS + md.GETUP_TICKS + 2 do sim.step(w, { R }) end
  T.eq(p.down_timer, 0)
  T.eq(p.getup_timer, 0)
  local x0 = p.x
  for _ = 1, 20 do sim.step(w, { R }) end
  T.ok(p.x > x0, "held direction moves the player after recovery")
  T.ok(p.gait >= movement.GAIT_WALK, "gait at least walk after recovery")
end)

case("incapacitated: control hands over at once from a knocked-down player (G5 rescue)", function()
  local w = live_match(1)
  pin_control(w, 1)
  ballmod.give(w.ball, 12)
  w.ball.x, w.ball.y = w.players[12].x, w.players[12].y
  w.players[1].down_timer = md.DOWN_TICKS
  sim.step(w, { 0 })
  T.neq(w.controlled, 1, "a downed controlled player does not keep control")
  local c = w.players[w.controlled]
  T.eq(c.team, 1)
  T.ok(not c.is_gk, "never the keeper")
  T.eq(c.down_timer, 0, "control goes to an able teammate")
end)

case("incapacitated: knockdown drops the ball (consistent possession loss)", function()
  local w = live_match(1)
  pin_control(w, 1)
  -- isolate everyone except the tackler (1) and carrier (7)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 7 then
      p.x, p.y = fx.from_int(60), fx.from_int(200); p.px, p.py = p.x, p.y
    end
  end
  local carrier, tackler = w.players[7], w.players[1]
  carrier.x, carrier.y = fx.from_int(200), fx.from_int(112)
  carrier.px, carrier.py = carrier.x, carrier.y
  -- Tackler BEHIND (left) at dist 12: inside SHOULDER_RANGE (14) but outside
  -- PICKUP_RADIUS (10). The carrier dribbles right (away), so the dropped ball
  -- is not instantly re-acquired. Fire the shoulder on the first tick (preset
  -- pending B past the A/B window) to avoid carrier drift during the delay.
  tackler.x, tackler.y = fx.from_int(188), fx.from_int(112)
  tackler.px, tackler.py = tackler.x, tackler.y
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  tackler.pend_b = w.tick - balldata.AB_WINDOW
  sim.step(w, { 0 })
  T.ok(carrier.down_timer > 0, "carrier knocked down")
  T.eq(w.ball.owner, 0, "knockdown releases the ball")
  T.neq(w.ball.owner, 7, "carrier no longer owns the ball")
end)

case("incapacitated: switching prefers eligible players (skips getting-up)", function()
  local w = live_match(1)
  local b = w.ball
  b.owner = 0
  b.x, b.y = w.players[4].x, w.players[4].y
  b.px, b.py = b.x, b.y
  w.players[4].getup_timer = md.GETUP_TICKS
  w.match.switch_tick = -1000
  sim.step(w, { 0 })
  T.neq(w.controlled, 4, "must not switch to a getting-up player")
  T.eq(w.players[w.controlled].getup_timer, 0, "controlled player is eligible")
  T.eq(w.players[w.controlled].down_timer, 0, "controlled player is eligible")
end)

case("incapacitated: keeper immunity preserved (slide downs attacker, keeper keeps ball)", function()
  local w = live_match(1)
  pin_control(w, 1)
  local gk = w.players[12]
  local p = w.players[1]
  p.x, p.y = gk.x - fx.from_int(6), gk.y
  p.px, p.py = p.x, p.y
  ballmod.give(w.ball, 12)
  w.ball.x, w.ball.y = gk.x, gk.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  sim.step(w, { input.mask({ "a" }) })
  for _ = 1, balldata.AB_WINDOW + 1 do sim.step(w, { 0 }) end
  T.ok(p.down_timer > 0, "attacker knocked down by keeper immunity")
  T.eq(w.ball.owner, 12, "keeper keeps the ball")
end)

return cases

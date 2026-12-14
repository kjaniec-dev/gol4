-- G4 possession tests: pickup of a reachable free ball, height-aware and
-- grounded-only eligibility, deterministic simultaneous pickup (nearest then
-- lowest id), kicker re-acquisition lock, dribble touch cadence per gait,
-- control-radius loss, idle ball-at-feet, jump-with-ball carry, and direct
-- transfer. Constants PROVISIONAL (ESTIMATED); asserts the model, not parity.
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local ballmod = require("src.sim.ball")
local balldata = require("src.data.ball")
local movement = require("src.data.movement")

local function run(ticks, events, players, opts)
  local o = opts or {}
  o.seed = o.seed or 1
  o.players = players or 1
  local w = sim.new(o)
  local tl = input.timeline(ticks, o.players, events or {})
  for t = 1, ticks do sim.step(w, tl[t]) end
  return w
end

-- Place a free ball at a world position (test setup helper). x/y/z in world px.
local function set_ball(w, x, y, z)
  local b = w.ball
  b.x, b.y = fx.from_int(x), fx.from_int(y)
  b.z = fx.from_int(z or 0)
  b.vx, b.vy, b.vz = 0, 0, 0
  b.owner = 0
  b.state = (z and z > 0) and balldata.STATE.FLY or balldata.STATE.ROLL
  b.lock_player, b.lock_tick = 0, -1000
end

local cases = {}

cases[#cases + 1] = { name = "possession: walking into a reachable free ball acquires it", fn = function()
  -- ball 24 px above centre; P1 walks up into it
  local w = run(40, { { tick = 1, player = 1, mask = input.mask({ "up" }) } })
  T.eq(w.ball.owner, 1, "P1 must pick the ball up")
  T.eq(w.ball.state, balldata.STATE.HELD)
end }

cases[#cases + 1] = { name = "possession: a ball too high to control is not picked up", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  -- ball directly overhead but above PICKUP_MAX_Z
  set_ball(w, 256, 112, fx.to_int(balldata.PICKUP_MAX_Z) + 2)
  sim.step(w, { 0 })
  T.eq(w.ball.owner, 0, "high ball must not be picked up")
end }

cases[#cases + 1] = { name = "possession: a low-enough ball at the feet is picked up", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  set_ball(w, 256, 112, fx.to_int(balldata.PICKUP_MAX_Z))
  sim.step(w, { 0 })
  T.eq(w.ball.owner, 1, "ball within height limit at the feet is picked up")
end }

cases[#cases + 1] = { name = "possession: an airborne player cannot pick up (feet only)", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  set_ball(w, 256, 112, 0)
  -- launch P1 into the air over the ball
  local p = w.players[1]
  p.z, p.vz = fx.from_int(10), fx.from_int(1)
  sim.step(w, { 0 })
  T.eq(w.ball.owner, 0, "airborne player must not grab the ball")
end }

cases[#cases + 1] = { name = "possession: simultaneous pickup breaks ties by lowest player id", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  -- both players exactly equidistant from the ball
  w.players[1].x, w.players[1].y = fx.from_int(250), fx.from_int(112)
  w.players[2].x, w.players[2].y = fx.from_int(262), fx.from_int(112)
  set_ball(w, 256, 112, 0)
  sim.step(w, { 0, 0 })
  T.eq(w.ball.owner, 1, "exact distance tie -> lowest id wins")
end }

cases[#cases + 1] = { name = "possession: simultaneous pickup prefers the nearer player", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  -- P2 is nearer even though P1 has the lower id
  w.players[1].x, w.players[1].y = fx.from_int(248), fx.from_int(112)
  w.players[2].x, w.players[2].y = fx.from_int(260), fx.from_int(112)
  set_ball(w, 256, 112, 0)
  sim.step(w, { 0, 0 })
  T.eq(w.ball.owner, 2, "nearer player wins regardless of id")
end }

cases[#cases + 1] = { name = "possession: kicker cannot re-acquire during the lock, others can", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  local b = w.ball
  -- P1 kicks the ball; it stays right at P1's feet
  set_ball(w, 256, 112, 0)
  ballmod.kick(b, 1, 0, 0, 0, 0, 1) -- zero-speed kick, lock P1 at tick 1
  w.players[1].x, w.players[1].y = fx.from_int(256), fx.from_int(112)
  w.players[2].x, w.players[2].y = fx.from_int(400), fx.from_int(112)
  -- within the lock window P1 (at the ball) is blocked; P2 is far away
  local blocked = ballmod.resolve_pickup(b, w.players, 1 + balldata.KICK_LOCK)
  T.eq(blocked, nil, "kicker locked out during the window")
  T.eq(b.owner, 0)
  -- after the lock expires P1 may re-acquire
  local got = ballmod.resolve_pickup(b, w.players, 1 + balldata.KICK_LOCK + 1)
  T.eq(got, 1, "kicker re-acquires after the lock")
end }

cases[#cases + 1] = { name = "possession: a receiver may intercept a kicked ball immediately", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  local b = w.ball
  set_ball(w, 288, 112, 0)
  ballmod.kick(b, 1, 1, 0, balldata.PASS_SPEED, 0, 1)
  w.players[2].x, w.players[2].y = fx.from_int(288), fx.from_int(112)
  local got = ballmod.resolve_pickup(b, w.players, 2)
  T.eq(got, 2, "non-kicker intercepts immediately (no lock)")
end }

cases[#cases + 1] = { name = "possession: dribble touch cadence shortens with gait tier", fn = function()
  T.ok(balldata.TOUCH_PERIOD[movement.GAIT_WALK] > balldata.TOUCH_PERIOD[movement.GAIT_DASH])
  T.ok(balldata.TOUCH_PERIOD[movement.GAIT_DASH] > balldata.TOUCH_PERIOD[movement.GAIT_HUSTLE])
end }

cases[#cases + 1] = { name = "possession: dribbling keeps the ball ahead within the control radius", fn = function()
  local w = run(120, {
    { tick = 1, player = 1, mask = input.mask({ "up" }) },     -- acquire
    { tick = 30, player = 1, mask = input.mask({ "right" }) }, -- dribble right
  })
  local b, p = w.ball, w.players[1]
  T.eq(b.owner, 1, "control retained while walking straight")
  local d2 = ballmod.dist2(b.x, b.y, p.x, p.y)
  T.ok(d2 <= balldata.radius2(balldata.CONTROL_RADIUS), "ball inside control radius")
  T.ok(b.x > p.x, "ball is led ahead in the facing direction")
end }

cases[#cases + 1] = { name = "possession: idle carrier rests the ball at the feet", fn = function()
  local w = run(60, {
    { tick = 1, player = 1, mask = input.mask({ "up" }) },
    { tick = 30, player = 1, mask = 0 }, -- stop
  })
  local b, p = w.ball, w.players[1]
  T.eq(b.owner, 1)
  T.eq(b.vx, 0)
  T.eq(b.vy, 0)
  local dx, dy = balldata.face_dir(p.face)
  T.eq(b.x, p.x + dx * balldata.FOOT_OFF * fx.SCALE, "ball at the facing foot offset")
  T.eq(b.y, p.y + dy * balldata.FOOT_OFF * fx.SCALE)
end }

cases[#cases + 1] = { name = "possession: ball outside the control radius is lost", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local b, p = w.ball, w.players[1]
  ballmod.give(b, 1)
  -- put the ball far beyond the control radius
  b.x, b.y = p.x + fx.from_int(balldata.CONTROL_RADIUS + 5), p.y
  local lost = ballmod.step_held(b, p, 1)
  T.ok(lost, "control must be lost")
  T.eq(b.owner, 0)
  T.eq(b.state, balldata.STATE.ROLL)
end }

cases[#cases + 1] = { name = "possession: jump-with-ball carries the ball at the owner's elevation", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local b, p = w.ball, w.players[1]
  ballmod.give(b, 1)
  -- launch the carrier upward (jump-with-ball)
  p.z, p.vz = fx.from_int(8), fx.from_int(2)
  p.vx, p.vy = 0, 0
  ballmod.step_held(b, p, 1)
  T.eq(b.owner, 1, "control kept during jump-with-ball")
  T.eq(b.z, p.z, "ball elevation follows the carrier")
  T.eq(b.state, balldata.STATE.HELD)
end }

cases[#cases + 1] = { name = "possession: direct transfer (give) moves ownership cleanly", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  local b = w.ball
  ballmod.give(b, 1)
  T.eq(b.owner, 1)
  ballmod.give(b, 2)
  T.eq(b.owner, 2)
  T.eq(b.state, balldata.STATE.HELD)
  T.eq(b.lock_player, 0, "transfer clears the kick lock")
end }

return cases
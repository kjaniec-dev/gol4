-- G4 ball physics tests: ground rolling / friction / stopping, ballistic
-- trajectories, bounce sequences, bounce->roll->rest transitions, air drag,
-- boundary clamping + out-of-play hooks, and determinism. All constants are
-- PROVISIONAL (ESTIMATED); these assert the *model* and internal consistency,
-- not original parity.
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local ballmod = require("src.sim.ball")
local balldata = require("src.data.ball")
local state = require("src.sim.state")
local pitch = require("src.data.pitch")

local function free_ball(x, y, vx, vy, vz)
  local b = ballmod.new()
  b.x, b.y = fx.from_int(x), fx.from_int(y)
  b.z = 0
  b.vx, b.vy, b.vz = vx or 0, vy or 0, vz or 0
  return b
end

local cases = {}

cases[#cases + 1] = { name = "ball: ground roll decelerates by ROLL_FRICTION each tick", fn = function()
  local b = free_ball(256, 112, fx.from_int(2), 0, 0)
  local v0 = b.vx
  ballmod.step_free(b, 1)
  T.eq(b.vx, v0 - balldata.ROLL_FRICTION)
  T.eq(b.z, 0)
  T.eq(b.state, balldata.STATE.ROLL)
end }

cases[#cases + 1] = { name = "ball: rolling ball stops exactly and snaps below REST_EPS", fn = function()
  local b = free_ball(256, 112, fx.from_int(1), 0, 0)
  local last_v = b.vx
  local ticks = 0
  while b.vx ~= 0 and ticks < 1000 do
    ballmod.step_free(b, ticks + 1)
    T.ok(b.vx <= last_v, "speed must never increase while rolling")
    last_v = b.vx
    ticks = ticks + 1
  end
  T.eq(b.vx, 0, "ball must come to exact rest")
  T.eq(b.vy, 0)
  T.ok(ticks < 1000, "friction must stop the ball in bounded time")
  -- a sub-epsilon speed snaps to rest on the next tick
  local slow = free_ball(256, 112, balldata.REST_EPS - 1, 0, 0)
  ballmod.step_free(slow, 1)
  T.eq(slow.vx, 0)
end }

cases[#cases + 1] = { name = "ball: ballistic flight applies GRAVITY per tick", fn = function()
  local b = free_ball(256, 112, 0, 0, balldata.FLOAT_VZ)
  local vz = b.vz
  local z = b.z
  for t = 1, 5 do
    ballmod.step_free(b, t)
    vz = vz - balldata.GRAVITY
    z = z + vz
    T.eq(b.vz, vz, "vz at tick " .. t)
    T.eq(b.z, z, "z at tick " .. t)
  end
  T.eq(b.state, balldata.STATE.FLY)
end }

cases[#cases + 1] = { name = "ball: float apex and air time are the derived discrete values", fn = function()
  -- FLOAT_VZ = 3.0, GRAVITY = 0.25: discrete apex 16.5 px, back to ground at
  -- tick 24 (same integration as the G3 jump). Derived, NOT measured.
  local b = free_ball(256, 112, 0, 0, balldata.FLOAT_VZ)
  local apex, apex_tick, land_tick = 0, 0, 0
  for t = 1, 200 do
    ballmod.step_free(b, t)
    if b.z > apex then apex, apex_tick = b.z, t end
    if b.z == 0 and t > 1 and land_tick == 0 then land_tick = t end
    if land_tick > 0 and b.vz == 0 then break end
  end
  T.eq(apex, fx.from_ratio(33, 2), "derived apex 16.5 px")
  T.ok(apex_tick >= 11 and apex_tick <= 13)
  T.ok(land_tick >= 23 and land_tick <= 25, "derived air time ~24 ticks")
end }

cases[#cases + 1] = { name = "ball: bounce restitution and horizontal damping on impact", fn = function()
  -- Drop from a known height with horizontal speed; check the rebound.
  local b = free_ball(256, 112, fx.from_int(2), 0, 0)
  b.z = fx.from_int(20)
  b.vz = 0
  local impact_vz, pre_vx
  for t = 1, 200 do
    local prev_vz = b.vz
    local prev_vx = b.vx
    ballmod.step_free(b, t)
    if prev_vz < 0 and b.vz > 0 then
      -- gravity applies on the impact tick before the rebound is computed
      impact_vz = -(prev_vz - balldata.GRAVITY)
      pre_vx = prev_vx
      break
    end
  end
  T.ok(impact_vz, "a bounce must occur")
  T.eq(b.vz, fx.mul(impact_vz, balldata.BOUNCE_REST), "rebound = impact * restitution")
  -- air drag applies for the impact tick before the bounce damping
  T.eq(b.vx, fx.mul(pre_vx - balldata.AIR_DRAG, balldata.BOUNCE_HDAMP),
    "horizontal speed damped on bounce")
end }

cases[#cases + 1] = { name = "ball: a full float produces a decaying bounce sequence then roll/rest", fn = function()
  local b = free_ball(256, 112, fx.from_int(1), 0, balldata.FLOAT_VZ)
  local bounces = 0
  local prev_vz = b.vz
  local settled = false
  for t = 1, 600 do
    ballmod.step_free(b, t)
    if prev_vz < 0 and b.vz > 0 then bounces = bounces + 1 end
    prev_vz = b.vz
    if b.z == 0 and b.vz == 0 and b.vx == 0 and b.vy == 0 then
      settled = true
      break
    end
  end
  T.ok(settled, "ball must settle to rest in bounded time")
  T.ok(bounces >= 2 and bounces <= 5, "expected a few decaying bounces, got " .. bounces)
end }

cases[#cases + 1] = { name = "ball: sub-minimum rebound transitions to rolling (no micro-bounces)", fn = function()
  local b = free_ball(256, 112, 0, 0, 0)
  b.z = fx.from_int(1) -- tiny drop: impact ~0.5 -> rebound ~0.25 < BOUNCE_MIN_VZ
  b.vz = 0
  for t = 1, 20 do
    ballmod.step_free(b, t)
    if b.z == 0 then break end
  end
  T.eq(b.z, 0)
  T.eq(b.vz, 0, "tiny impact must settle, not micro-bounce")
  T.eq(b.state, balldata.STATE.ROLL)
end }

cases[#cases + 1] = { name = "ball: air drag decelerates horizontal flight speed", fn = function()
  local b = free_ball(256, 112, fx.from_int(3), 0, balldata.FLOAT_VZ)
  local v0 = b.vx
  ballmod.step_free(b, 1)
  T.eq(b.vx, v0 - balldata.AIR_DRAG)
  T.ok(b.vx < v0)
end }

cases[#cases + 1] = { name = "ball: boundary clamp + out-of-play hook on all four sides", fn = function()
  local sides = {
    { x = pitch.PLAY_X0 - 5, y = 112, vx = fx.from_int(-3), vy = 0, side = balldata.OUT.LEFT },
    { x = pitch.PLAY_X1 + 5, y = 112, vx = fx.from_int(3), vy = 0, side = balldata.OUT.RIGHT },
    { x = 256, y = pitch.PLAY_Y0 - 5, vx = 0, vy = fx.from_int(-3), side = balldata.OUT.FAR },
    { x = 256, y = pitch.PLAY_Y1 + 5, vx = 0, vy = fx.from_int(3), side = balldata.OUT.NEAR },
  }
  for _, s in ipairs(sides) do
    local b = free_ball(s.x, s.y, s.vx, s.vy, 0)
    ballmod.step_free(b, 7)
    T.ok(b.x >= fx.from_int(pitch.PLAY_X0) and b.x <= fx.from_int(pitch.PLAY_X1), "x clamped")
    T.ok(b.y >= fx.from_int(pitch.PLAY_Y0) and b.y <= fx.from_int(pitch.PLAY_Y1), "y clamped")
    T.eq(b.out_side, s.side, "out side recorded")
    T.eq(b.out_tick, 7, "out tick recorded")
  end
end }

cases[#cases + 1] = { name = "ball: out hook defaults to none and survives serialization", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  T.eq(w.ball.out_side, balldata.OUT.NONE)
  T.ok(state.serialize(w):find("ball.out_side=0", 1, true))
end }

cases[#cases + 1] = { name = "ball: identical physics inputs are deterministic across runs", fn = function()
  local function play()
    local w = sim.new({ seed = 9, players = 1 })
    local tl = input.timeline(120, 1, {
      { tick = 1, player = 1, mask = input.mask({ "up" }) },
      { tick = 30, player = 1, mask = input.mask({ "right", "b" }) },
      { tick = 31, player = 1, mask = input.mask({ "right" }) },
      { tick = 60, player = 1, mask = 0 },
    })
    for t = 1, 120 do sim.step(w, tl[t]) end
    return state.hash(w)
  end
  T.eq(play(), play())
end }

cases[#cases + 1] = { name = "ball: environmental hooks default dry/normal/unburied and are canonical", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  T.eq(w.ball.wet, 0)
  T.eq(w.ball.electrified, 0)
  T.eq(w.ball.buried, 0)
  local h0 = state.hash(w)
  -- each hook is future-affecting canonical state: flipping it changes the hash
  w.ball.wet = 2
  T.neq(state.hash(w), h0)
  w.ball.wet = 0
  w.ball.electrified = 1
  T.neq(state.hash(w), h0)
  w.ball.electrified = 0
  w.ball.buried = 1
  T.neq(state.hash(w), h0)
end }

return cases
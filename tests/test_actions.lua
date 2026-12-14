-- G4 context-action tests: pass / shot impulses, float / heel-lift trajectories,
-- jump-with-ball, A+B action precedence (simultaneous, staggered within/beyond
-- the combo window, held buttons), minimal slide-tackle steal, kick recovery
-- gate, free-ball first touch, aerial no-op, and pause/resume intent handling.
-- Constants PROVISIONAL (ESTIMATED); asserts the documented model, not parity.
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local ballmod = require("src.sim.ball")
local balldata = require("src.data.ball")
local movement = require("src.data.movement")

local A = input.mask({ "a" })
local B = input.mask({ "b" })
local AB = input.mask({ "a", "b" })
local RIGHT = input.mask({ "right" })
local UP = input.mask({ "up" })
local START = input.mask({ "start" })

local function step(w, mask, n)
  for _ = 1, (n or 1) do
    local masks = {}
    for i = 1, #w.players do masks[i] = (i == 1) and mask or 0 end
    sim.step(w, masks)
  end
end

-- P1 walks up into the ball and acquires it (ball starts 24 px above centre).
local function acquire(players)
  local w = sim.new({ seed = 1, players = players or 1 })
  step(w, UP, 40)
  assert(w.ball.owner == 1, "setup: P1 must acquire the ball")
  return w
end

-- Let a carrier decelerate to rest (ball settles at the feet).
local function settle(w) step(w, 0, 6) end

-- Press a single button for one tick, then wait out the combo window so the
-- delayed single action fires. Returns the world.
local function fire_single(w, btn)
  step(w, btn, 1)
  step(w, 0, balldata.AB_WINDOW)
end

local cases = {}

cases[#cases + 1] = { name = "actions: A with ball fires a ground pass impulse in the facing direction", fn = function()
  local w = acquire()
  step(w, RIGHT, 2) -- face right
  fire_single(w, A)
  local b = w.ball
  T.eq(b.owner, 0, "pass releases possession")
  T.eq(b.lock_player, 1)
  T.eq(b.vz, 0, "basic pass is flat")
  -- same-tick ground friction applies after the impulse
  T.eq(b.vx, balldata.PASS_SPEED - balldata.ROLL_FRICTION)
  T.eq(b.vy, 0)
  T.eq(w.players[1].action, balldata.ACTION.KICK)
end }

cases[#cases + 1] = { name = "actions: B with ball fires a shot impulse (fast, low arc)", fn = function()
  local w = acquire()
  step(w, RIGHT, 2)
  fire_single(w, B)
  local b = w.ball
  T.eq(b.owner, 0)
  T.eq(b.vx, balldata.SHOT_SPEED - balldata.AIR_DRAG)
  T.eq(b.vz, balldata.SHOT_VZ - balldata.GRAVITY)
  T.ok(b.vz > 0, "shot has a low upward arc")
  T.eq(b.state, balldata.STATE.FLY)
  T.eq(w.players[1].action, balldata.ACTION.SHOOT)
end }

cases[#cases + 1] = { name = "actions: shot uses the last facing when no direction is held", fn = function()
  local w = acquire() -- facing up
  settle(w)
  fire_single(w, B)
  T.ok(w.ball.vy < 0, "shot travels in the facing (up) direction")
end }

cases[#cases + 1] = { name = "actions: A+B with ball, no direction = vertical float (lose control)", fn = function()
  local w = acquire()
  settle(w)
  step(w, AB, 1)
  local b, p = w.ball, w.players[1]
  T.eq(b.owner, 0, "float releases control")
  T.eq(b.vx, 0)
  T.eq(b.vy, 0)
  T.eq(b.vz, balldata.FLOAT_VZ - balldata.GRAVITY)
  T.eq(p.z, 0, "player does NOT jump on a float")
  T.eq(p.vz, 0)
end }

cases[#cases + 1] = { name = "actions: horizontal direction + A+B = heel lift sideways-up", fn = function()
  local w = acquire()
  settle(w)
  step(w, input.mask({ "left", "a", "b" }), 1)
  local b = w.ball
  T.eq(b.owner, 0)
  T.ok(b.vx < 0, "heel lift goes left")
  T.eq(b.vx, -balldata.HEEL_SPEED + balldata.AIR_DRAG)
  T.eq(b.vz, balldata.HEEL_VZ - balldata.GRAVITY)
end }

cases[#cases + 1] = { name = "actions: up + A+B with ball = jump WITH ball (keep control)", fn = function()
  local w = acquire()
  settle(w)
  step(w, input.mask({ "up", "a", "b" }), 1)
  local p = w.players[1]
  T.eq(p.vz, movement.JUMP_VZ, "carrier jumps")
  T.eq(w.ball.owner, 1, "control kept on jump-with-ball")
  step(w, UP, 3)
  T.ok(p.z > 0, "carrier is airborne")
  T.eq(w.ball.owner, 1)
  T.eq(w.ball.z, p.z, "ball carried at the carrier's elevation")
end }

cases[#cases + 1] = { name = "actions: dash + A+B with ball = dashing jump with ball", fn = function()
  local w = acquire()
  settle(w)
  -- double-tap right into dash
  step(w, RIGHT, 1); step(w, 0, 1); step(w, RIGHT, 3)
  T.eq(w.players[1].gait, movement.GAIT_DASH)
  step(w, input.mask({ "right", "a", "b" }), 1)
  local p = w.players[1]
  T.eq(p.vz, movement.JUMP_VZ)
  T.eq(p.vx, movement.tier_speed(movement.GAIT_DASH, p.run_rank), "carries dash momentum")
  T.eq(w.ball.owner, 1, "control kept")
end }

cases[#cases + 1] = { name = "actions: A+B without possession remains the G3 jump", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  step(w, AB, 1)
  -- G3 jump integrates gravity on the takeoff tick (same as test_jump).
  T.eq(w.players[1].vz, movement.JUMP_VZ - movement.JUMP_GRAVITY, "plain G3 jump")
  T.ok(w.players[1].z > 0, "carrier-free A+B lifts the player")
  T.eq(w.ball.owner, 0, "no ball involved")
end }

cases[#cases + 1] = { name = "actions: simultaneous A+B never fires separate pass and shot", fn = function()
  local w = acquire()
  settle(w)
  step(w, AB, 1)
  local b = w.ball
  -- a float, not a pass (vx=0) and not a shot (no SHOT pose / high speed)
  T.eq(b.vx, 0)
  T.eq(b.vz, balldata.FLOAT_VZ - balldata.GRAVITY)
  T.eq(w.players[1].action, balldata.ACTION.KICK)
  T.eq(w.players[1].pend_a, -1000, "pending A consumed")
  T.eq(w.players[1].pend_b, -1000, "pending B consumed")
end }

cases[#cases + 1] = { name = "actions: staggered A then B within the window resolves as A+B", fn = function()
  for _, gap in ipairs({ 1, 2 }) do
    local w = acquire()
    settle(w)
    step(w, A, 1)          -- A pressed
    step(w, 0, gap - 1)    -- short stagger (A released)
    step(w, input.mask({ "a", "b" }), 1) -- both held, B new -> A+B
    local b = w.ball
    T.eq(b.vx, 0, "no separate pass (gap " .. gap .. ")")
    T.eq(b.vz, balldata.FLOAT_VZ - balldata.GRAVITY, "float fired (gap " .. gap .. ")")
    T.eq(b.owner, 0)
  end
end }

cases[#cases + 1] = { name = "actions: staggered B then A within the window resolves as A+B", fn = function()
  local w = acquire()
  settle(w)
  step(w, B, 1)
  step(w, input.mask({ "a", "b" }), 1)
  T.eq(w.ball.vx, 0, "no separate shot")
  T.eq(w.ball.vz, balldata.FLOAT_VZ - balldata.GRAVITY)
end }

cases[#cases + 1] = { name = "actions: A held beyond the window fires pass, then B is separate", fn = function()
  local w = acquire()
  settle(w)
  step(w, RIGHT, 2)
  step(w, A, 1)
  step(w, 0, balldata.AB_WINDOW) -- pass fires here (window expired)
  T.eq(w.ball.owner, 0, "pass released the ball")
  T.ok(w.ball.vx > 0, "pass impulse applied")
  -- B pressed later with A no longer held is its own intent (no ball -> no-op)
  local vx_before = w.ball.vx
  step(w, B, 1)
  step(w, 0, balldata.AB_WINDOW)
  T.ok(w.ball.vx <= vx_before, "no shot re-impulse on a free far ball")
end }

cases[#cases + 1] = { name = "actions: held A+B fires once, not every tick", fn = function()
  local w = acquire()
  settle(w)
  step(w, AB, 1)
  T.eq(w.ball.owner, 0)
  local z1 = w.ball.z
  step(w, AB, 8) -- keep holding
  T.eq(w.ball.owner, 0, "no re-fire while held")
  T.ok(w.ball.z ~= z1 or w.ball.vz ~= 0, "ball continues ballistically")
  T.eq(w.players[1].z, 0, "carrier does not jump from a held float")
end }

cases[#cases + 1] = { name = "actions: A near an opposing carrier steals (minimal slide tackle)", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  ballmod.give(w.ball, 2)
  w.players[2].x, w.players[2].y = fx.from_int(280), fx.from_int(112)
  w.ball.x, w.ball.y = w.players[2].x, w.players[2].y -- ball at the carrier's feet
  w.players[1].x, w.players[1].y = fx.from_int(272), fx.from_int(112) -- within reach
  fire_single(w, A)
  T.eq(w.ball.owner, 1, "ball stolen by P1")
  T.eq(w.players[1].action, balldata.ACTION.SLIDE)
end }

cases[#cases + 1] = { name = "actions: A far from the carrier does not steal", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  ballmod.give(w.ball, 2)
  w.players[2].x, w.players[2].y = fx.from_int(400), fx.from_int(112)
  w.ball.x, w.ball.y = w.players[2].x, w.players[2].y
  w.players[1].x, w.players[1].y = fx.from_int(256), fx.from_int(112)
  fire_single(w, A)
  T.eq(w.ball.owner, 2, "out of reach -> no steal")
end }

cases[#cases + 1] = { name = "actions: kick recovery gates an immediate second kick", fn = function()
  local w = acquire()
  step(w, RIGHT, 2)
  fire_single(w, A) -- pass, sets KICK_RECOVER
  T.ok(w.players[1].action_timer > 0)
  -- B within recovery must not fire a shot pose
  fire_single(w, B)
  T.ok(w.players[1].action ~= balldata.ACTION.SHOOT, "recovery blocks the second kick")
end }

cases[#cases + 1] = { name = "actions: B near a free ball first-touch shoots without owning it", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local b = w.ball
  -- beyond PICKUP_RADIUS (10) but within KICK_RADIUS (12): kickable, not grabbable
  b.x, b.y = fx.from_int(267), fx.from_int(112)
  b.owner = 0
  step(w, 0, 1)
  T.eq(b.owner, 0, "setup: ball is not picked up at this distance")
  fire_single(w, B)
  T.eq(b.owner, 0, "first touch does not grant possession")
  T.eq(b.lock_player, 1)
  -- a shot impulse fired (low arc), in whatever direction P1 faces
  T.eq(b.vz, balldata.SHOT_VZ - balldata.GRAVITY, "shot impulse applied to the free ball")
  T.eq(w.players[1].action, balldata.ACTION.SHOOT)
end }

cases[#cases + 1] = { name = "actions: aerial carrier cannot pass/shot (aerial actions are G9)", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  ballmod.give(w.ball, 1)
  local p = w.players[1]
  p.z, p.vz = fx.from_int(10), fx.from_int(1)
  fire_single(w, A)
  T.eq(w.ball.owner, 1, "no aerial pass in G4")
end }

cases[#cases + 1] = { name = "actions: pause clears a pending single-button intent", fn = function()
  local w = acquire()
  settle(w)
  step(w, RIGHT, 2)
  step(w, A, 1)              -- pending A
  step(w, START, 1)          -- pause (toggle tick does not advance)
  T.ok(w.paused)
  step(w, 0, 1)
  step(w, START, 1)          -- resume
  T.ok(not w.paused)
  step(w, 0, balldata.AB_WINDOW + 2)
  T.eq(w.ball.owner, 1, "stale pending pass must not fire after resume")
end }

cases[#cases + 1] = { name = "actions: A+B held during pause does not re-float on resume", fn = function()
  local w = acquire()
  settle(w)
  step(w, AB, 1)             -- float fires
  T.eq(w.ball.owner, 0)
  step(w, input.mask({ "a", "b", "start" }), 1) -- pause while holding A+B
  step(w, AB, 1)
  step(w, input.mask({ "a", "b", "start" }), 1) -- resume
  step(w, AB, 3)
  T.eq(w.ball.owner, 0, "no re-float")
  T.eq(w.players[1].z, 0, "no jump from held A+B across pause")
end }

-- Staggered PHYSICAL presses routed through the runtime edge latch (sub-tick
-- taps survive; each press is visible >= 1 tick). A pressed, then B one tick
-- later, must resolve as A+B (float), never as separate pass + shot.
cases[#cases + 1] = { name = "actions: staggered physical A then B via latch resolves as A+B", fn = function()
  local latch = require("src.input.latch")
  local w = acquire()
  settle(w)
  local edges = latch.new(1)
  local function tick(snapshot)
    sim.step(w, latch.consume(edges, snapshot))
  end
  latch.press(edges, 1, "a")          -- physical A press
  tick({ 0 })                          -- delivered as A for one tick
  latch.press(edges, 1, "b")          -- physical B press one tick later
  tick({ input.mask({ "a" }) })        -- A still held, B latched -> A+B (float fires)
  tick({ input.mask({ "a", "b" }) })   -- held: no re-fire, ball continues ballistically
  T.eq(w.ball.vx, 0, "no separate pass impulse")
  T.eq(w.ball.owner, 0)
  T.eq(w.ball.vz, balldata.FLOAT_VZ - 2 * balldata.GRAVITY, "float fired, not pass+shot")
  T.eq(w.players[1].action, balldata.ACTION.KICK, "float pose, not shoot")
end }

return cases
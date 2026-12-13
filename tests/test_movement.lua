-- G3 movement tests: 8-direction walk, facing, diagonal model, double-tap
-- dash/hustle (activation, timeout, cancellation), accel/decel/turning, run-rank
-- speeds, lane shift, boundaries, and deterministic movement replays.
-- All tuning constants are PROVISIONAL (ESTIMATED); these tests assert the
-- *model* (documented behaviour) and internal consistency, not original parity.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local movement = require("src.data.movement")
local fx = require("src.sim.fixed")

local function run(ticks, events, players, opts)
  local o = opts or {}
  o.seed = o.seed or 1
  o.players = players or 1
  local w = sim.new(o)
  local tl = input.timeline(ticks, o.players, events or {})
  for t = 1, ticks do sim.step(w, tl[t]) end
  return w
end

local function hold(mask, ticks)
  return run(ticks, { { tick = 1, player = 1, mask = mask } })
end

-- octant -> {dx, dy, mask names}
local DIRS = {
  [0] = { 1, 0, { "right" } },
  [1] = { 1, 1, { "right", "down" } },
  [2] = { 0, 1, { "down" } },
  [3] = { -1, 1, { "left", "down" } },
  [4] = { -1, 0, { "left" } },
  [5] = { -1, -1, { "left", "up" } },
  [6] = { 0, -1, { "up" } },
  [7] = { 1, -1, { "right", "up" } },
}

local cases = {}

-- All eight directions move the right way and set facing.
for oct = 0, 7 do
  local d = DIRS[oct]
  cases[#cases + 1] = {
    name = "movement: direction octant " .. oct .. " moves and faces correctly",
    fn = function()
      local w = hold(input.mask(d[3]), 12)
      local p = w.players[1]
      T.eq(p.face, oct, "facing octant")
      if d[1] > 0 then T.ok(p.vx > 0) elseif d[1] < 0 then T.ok(p.vx < 0) else T.eq(p.vx, 0) end
      if d[2] > 0 then T.ok(p.vy > 0) elseif d[2] < 0 then T.ok(p.vy < 0) else T.eq(p.vy, 0) end
      T.eq(p.state, movement.STATE.WALK)
    end,
  }
end

cases[#cases + 1] = { name = "movement: opposing directions cancel deterministically", fn = function()
  local lr = hold(input.mask({ "left", "right" }), 12)
  T.eq(lr.players[1].vx, 0)
  T.eq(lr.players[1].x, fx.from_int(256)) -- no horizontal drift
  local ud = hold(input.mask({ "up", "down" }), 12)
  T.eq(ud.players[1].vy, 0)
  -- left+right+up resolves to up only
  local mix = hold(input.mask({ "left", "right", "up" }), 12)
  T.eq(mix.players[1].vx, 0)
  T.ok(mix.players[1].vy < 0)
  T.eq(mix.players[1].face, 6)
end }

cases[#cases + 1] = { name = "movement: diagonal uses equal per-axis components (classic DIAG=1)", fn = function()
  local w = hold(input.mask({ "right", "down" }), 12)
  local p = w.players[1]
  T.eq(p.vx, p.vy)
  T.ok(p.vx > 0)
  -- per-axis component equals the cardinal walk speed (no normalization)
  local card = hold(input.mask({ "right" }), 12)
  T.eq(p.vx, card.players[1].vx)
end }

cases[#cases + 1] = { name = "movement: walk reaches the rank-scaled target speed after the accel ramp", fn = function()
  local w = hold(input.mask({ "right" }), 12)
  local p = w.players[1]
  T.eq(p.vx, movement.tier_speed(movement.GAIT_WALK, p.run_rank))
end }

cases[#cases + 1] = { name = "movement: acceleration ramps by ACCEL on the first tick", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  sim.step(w, { input.mask({ "right" }) })
  local p = w.players[1]
  local target = movement.tier_speed(movement.GAIT_WALK, p.run_rank)
  T.eq(p.vx, movement.approach(0, target, movement.ACCEL))
  T.ok(p.vx < target, "first tick must not instantly reach full speed")
end }

cases[#cases + 1] = { name = "movement: double-tap activates dash", fn = function()
  local w = run(30, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) },
  })
  local p = w.players[1]
  T.eq(p.gait, movement.GAIT_DASH)
  T.eq(p.state, movement.STATE.DASH)
  T.eq(p.vx, movement.tier_speed(movement.GAIT_DASH, p.run_rank))
end }

cases[#cases + 1] = { name = "movement: chained double-tap activates hustle", fn = function()
  local w = run(30, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) },
    { tick = 7, player = 1, mask = 0 },
    { tick = 9, player = 1, mask = input.mask({ "right" }) },
  })
  local p = w.players[1]
  T.eq(p.gait, movement.GAIT_HUSTLE)
  T.eq(p.state, movement.STATE.HUSTLE)
  T.eq(p.vx, movement.tier_speed(movement.GAIT_HUSTLE, p.run_rank))
end }

cases[#cases + 1] = { name = "movement: hustle is the cap (further taps do not exceed it)", fn = function()
  local ev = {}
  local t = 1
  for _ = 1, 6 do
    ev[#ev + 1] = { tick = t, player = 1, mask = input.mask({ "right" }) }
    ev[#ev + 1] = { tick = t + 2, player = 1, mask = 0 }
    t = t + 4
  end
  local w = run(t + 5, ev)
  T.eq(w.players[1].gait, movement.GAIT_HUSTLE)
end }

cases[#cases + 1] = { name = "movement: double-tap outside the window does NOT dash (timeout)", fn = function()
  local gap = movement.TAP_WINDOW + 4
  local w = run(60, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 3 + gap, player = 1, mask = input.mask({ "right" }) },
  })
  T.eq(w.players[1].gait, movement.GAIT_WALK)
  T.eq(w.players[1].state, movement.STATE.WALK)
end }

cases[#cases + 1] = { name = "movement: holding a direction from rest is walk, not dash", fn = function()
  local w = hold(input.mask({ "right" }), 30)
  T.eq(w.players[1].gait, movement.GAIT_WALK)
end }

cases[#cases + 1] = { name = "movement: releasing the direction cancels the sprint (decel to rest)", fn = function()
  -- dash, hold, then release
  local w = run(60, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) },
    { tick = 30, player = 1, mask = 0 },
  })
  local p = w.players[1]
  T.eq(p.vx, 0, "must decelerate to rest after release")
  T.eq(p.state, movement.STATE.IDLE)
end }

cases[#cases + 1] = { name = "movement: after a full stop a single press is walk again (sprint reset)", fn = function()
  local gap = movement.TAP_WINDOW + 4
  local w = run(80, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) }, -- dash
    { tick = 20, player = 1, mask = 0 },                       -- stop
    { tick = 20 + gap, player = 1, mask = input.mask({ "right" }) }, -- fresh single press
  })
  T.eq(w.players[1].gait, movement.GAIT_WALK)
end }

cases[#cases + 1] = { name = "movement: stopping decelerates by FRICTION", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  for _ = 1, 12 do sim.step(w, { input.mask({ "right" }) }) end
  local v0 = w.players[1].vx
  sim.step(w, { 0 })
  T.eq(w.players[1].vx, movement.approach(v0, 0, movement.FRICTION))
end }

cases[#cases + 1] = { name = "movement: turning ramps the velocity vector through zero", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  for _ = 1, 12 do sim.step(w, { input.mask({ "right" }) }) end
  T.ok(w.players[1].vx > 0)
  sim.step(w, { input.mask({ "left" }) })
  -- velocity must decrease toward the reversed target (not teleport)
  T.ok(w.players[1].vx < movement.tier_speed(movement.GAIT_WALK, w.players[1].run_rank))
  for _ = 1, 20 do sim.step(w, { input.mask({ "left" }) }) end
  T.ok(w.players[1].vx < 0, "must eventually move left")
end }

cases[#cases + 1] = { name = "movement: lane shift up/down while dashing keeps the dash gait (MV-06)", fn = function()
  local w = run(40, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) }, -- dash right
    { tick = 15, player = 1, mask = input.mask({ "right", "up" }) }, -- lane shift
  })
  local p = w.players[1]
  T.eq(p.gait, movement.GAIT_DASH)
  T.ok(p.vy < 0, "lane shift moves up")
  T.ok(p.vx > 0, "still moving right")
end }

cases[#cases + 1] = { name = "movement: run-rank speed ordering (dry) A>B=C=D run, A<B<C<D walk", fn = function()
  local function speed(gait, rank) return movement.tier_speed(gait, rank) end
  local R = movement.GAIT_DASH
  T.ok(speed(R, "A") > speed(R, "B"))
  T.eq(speed(R, "B"), speed(R, "C"))
  T.eq(speed(R, "C"), speed(R, "D"))
  local W = movement.GAIT_WALK
  T.ok(speed(W, "A") < speed(W, "B"))
  T.ok(speed(W, "B") < speed(W, "C"))
  T.ok(speed(W, "C") < speed(W, "D"))
end }

cases[#cases + 1] = { name = "movement: per-rank replays differ by rank (4 players exercise A-D)", fn = function()
  local w = run(40, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 1, player = 2, mask = input.mask({ "right" }) },
    { tick = 1, player = 3, mask = input.mask({ "right" }) },
    { tick = 1, player = 4, mask = input.mask({ "right" }) },
  }, 4)
  -- ranks B,A,C,D -> distinct walk speeds. Dry walk ordering A<B<C<D means
  -- rank A is the SLOWEST walker, D the fastest. Compare distance moved (the
  -- players start at different x offsets, so absolute x is not comparable).
  local function disp(p) return p.x - fx.from_int(256 + 32 * (p.id - 1)) end
  T.eq(w.players[2].run_rank, "A")
  T.eq(w.players[1].run_rank, "B")
  T.ok(disp(w.players[2]) < disp(w.players[1]), "rank A walks slower than B")
  T.ok(disp(w.players[1]) < disp(w.players[3]), "rank B walks slower than C")
  T.ok(disp(w.players[3]) < disp(w.players[4]), "rank C walks slower than D")
end }

cases[#cases + 1] = { name = "movement: positions clamp to the playable boundary under dash", fn = function()
  local w = run(400, {
    { tick = 1, player = 1, mask = input.mask({ "left" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "left", "up" }) },
  })
  T.eq(w.players[1].x, sim.X_MIN)
  T.eq(w.players[1].y, sim.Y_MIN)
end }

cases[#cases + 1] = { name = "movement: deterministic movement replay (same seed+inputs => same hash)", fn = function()
  local state = require("src.sim.state")
  local ev = {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) },
    { tick = 40, player = 1, mask = input.mask({ "right", "down" }) },
    { tick = 80, player = 1, mask = 0 },
  }
  local a = run(120, ev)
  local b = run(120, ev)
  T.eq(state.hash(a), state.hash(b))
end }

-- F-03: escalation from an ESTABLISHED dash held longer than TAP_WINDOW.
-- Provisional rule: a single re-press of the same direction maintains the tier;
-- a double-tap escalates it; sustained idle decays it; a new direction resets it.
local function dash_then_hold(hold_ticks)
  local ev = {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) }, -- dash
  }
  return ev, 5 + hold_ticks
end

cases[#cases + 1] = { name = "movement: sustained dash + double-tap escalates to hustle (F-03)", fn = function()
  local hold_ticks = movement.TAP_WINDOW + 20
  local ev, t = dash_then_hold(hold_ticks)
  -- release, then a fresh double-tap well after the original dash taps
  ev[#ev + 1] = { tick = t + 1, player = 1, mask = 0 }
  ev[#ev + 1] = { tick = t + 2, player = 1, mask = input.mask({ "right" }) }
  ev[#ev + 1] = { tick = t + 4, player = 1, mask = 0 }
  ev[#ev + 1] = { tick = t + 5, player = 1, mask = input.mask({ "right" }) }
  local w = run(t + 12, ev)
  T.eq(w.players[1].gait, movement.GAIT_HUSTLE)
  T.eq(w.players[1].state, movement.STATE.HUSTLE)
end }

cases[#cases + 1] = { name = "movement: sustained dash + brief-release re-press keeps dash (F-03)", fn = function()
  local hold_ticks = movement.TAP_WINDOW + 20
  local ev, t = dash_then_hold(hold_ticks)
  ev[#ev + 1] = { tick = t + 1, player = 1, mask = 0 }        -- brief release
  ev[#ev + 1] = { tick = t + 2, player = 1, mask = input.mask({ "right" }) } -- single re-press
  local w = run(t + 8, ev)
  T.eq(w.players[1].gait, movement.GAIT_DASH, "same-direction re-press maintains the tier")
end }

cases[#cases + 1] = { name = "movement: sustained hustle + double-tap stays capped at hustle (F-03)", fn = function()
  local ev = {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = input.mask({ "right" }) },
    { tick = 7, player = 1, mask = 0 },
    { tick = 9, player = 1, mask = input.mask({ "right" }) }, -- hustle
  }
  local t = 9 + movement.TAP_WINDOW + 20
  ev[#ev + 1] = { tick = t + 1, player = 1, mask = 0 }
  ev[#ev + 1] = { tick = t + 2, player = 1, mask = input.mask({ "right" }) }
  ev[#ev + 1] = { tick = t + 4, player = 1, mask = 0 }
  ev[#ev + 1] = { tick = t + 5, player = 1, mask = input.mask({ "right" }) }
  local w = run(t + 12, ev)
  T.eq(w.players[1].gait, movement.GAIT_HUSTLE)
end }

cases[#cases + 1] = { name = "movement: sustained idle decays the sprint tier (F-03)", fn = function()
  local ev, t = dash_then_hold(10)
  ev[#ev + 1] = { tick = t + 1, player = 1, mask = 0 } -- release and stay idle
  local w = run(t + 1 + movement.TAP_WINDOW + 5, ev)
  T.eq(w.players[1].gait, movement.GAIT_IDLE, "long idle forgets the sprint tier")
  T.eq(w.players[1].vx, 0)
end }

cases[#cases + 1] = { name = "movement: direction change while dashing resets to walk (F-03)", fn = function()
  local ev, t = dash_then_hold(10)
  -- change to a NEW direction (up) from neutral
  ev[#ev + 1] = { tick = t + 1, player = 1, mask = 0 }
  ev[#ev + 1] = { tick = t + 2, player = 1, mask = input.mask({ "up" }) }
  local w = run(t + 8, ev)
  T.eq(w.players[1].gait, movement.GAIT_WALK, "a new direction starts walk")
end }

cases[#cases + 1] = { name = "movement: slow double-tap from idle never dashes (timeout, F-03)", fn = function()
  local gap = movement.TAP_WINDOW + 5
  local w = run(60, {
    { tick = 1, player = 1, mask = input.mask({ "right" }) },
    { tick = 3, player = 1, mask = 0 },
    { tick = 3 + gap, player = 1, mask = input.mask({ "right" }) },
  })
  T.eq(w.players[1].gait, movement.GAIT_WALK)
end }

return cases

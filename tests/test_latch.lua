-- F-03 regression suite: physical press/release edges must survive polling
-- gaps. The latch guarantees a short press is visible for at least one sim
-- tick, without duplicating edges across multiple ticks per rendered frame.
--
-- Defined resolution for multiple physical events within one sim tick:
--   * press (+release) before consumption  -> pressed for exactly one tick,
--     released on the following tick (minimum 1-tick press).
--   * press+release+press before consumption -> net state held (no extra
--     edges); re-trigger buffering is G3 scope, not G1.
--   * release+press of an already-held button -> net state held, no edge.
-- Replay inputs bypass the latch entirely (sim.step takes masks), so golden
-- hashes are unaffected.
local T = require("tests.lib")
local latch = require("src.input.latch")
local input = require("src.sim.input")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local movement = require("src.data.movement")

return {
  { name = "latch: short press survives until consumed", fn = function()
    local l = latch.new(1)
    latch.press(l, 1, "a")
    T.table_eq(latch.consume(l, { 0 }), { 16 }) -- physical already up!
    T.table_eq(latch.consume(l, { 0 }), { 0 })  -- release seen next tick
  end },
  { name = "latch: consume clears the latch (no duplicate presses)", fn = function()
    local l = latch.new(1)
    latch.press(l, 1, "a")
    T.table_eq(latch.consume(l, { 0 }), { 16 })
    T.table_eq(latch.consume(l, { 0 }), { 0 })
    T.table_eq(latch.consume(l, { 0 }), { 0 })
  end },
  { name = "latch: held buttons stay stable across many consumes", fn = function()
    local l = latch.new(1)
    latch.press(l, 1, "right")
    for _ = 1, 5 do
      T.table_eq(latch.consume(l, { 8 }), { 8 })
    end
  end },
  { name = "latch: simultaneous A+B preserved", fn = function()
    local l = latch.new(1)
    latch.press(l, 1, "a")
    latch.press(l, 1, "b")
    T.table_eq(latch.consume(l, { 0 }), { 48 })
  end },
  { name = "latch: press+release+press within one tick resolves to net held", fn = function()
    local l = latch.new(1)
    latch.press(l, 1, "a") -- press, (release), press again before consume
    latch.press(l, 1, "a")
    T.table_eq(latch.consume(l, { 16 }), { 16 })
    T.table_eq(latch.consume(l, { 16 }), { 16 }) -- still held, no new edge
  end },
  { name = "latch: players are independent (up to 4)", fn = function()
    local l = latch.new(4)
    latch.press(l, 2, "b")
    latch.press(l, 4, "up")
    T.table_eq(latch.consume(l, { 0, 0, 0, 0 }), { 0, 32, 0, 1 })
    T.table_eq(latch.consume(l, { 0, 0, 0, 0 }), { 0, 0, 0, 0 })
  end },
  { name = "latch: invalid player/button rejected", fn = function()
    local l = latch.new(2)
    T.throws(function() latch.press(l, 3, "a") end)
    T.throws(function() latch.press(l, 0, "a") end)
    T.throws(function() latch.press(l, 1, "bogus") end)
    T.throws(function() latch.consume(l, { 0 }) end) -- count mismatch
  end },
  { name = "latch: sub-tick tap yields exactly one press and one release edge", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local l = latch.new(1)
    latch.press(l, 1, "a") -- physical press AND release before the tick
    sim.step(w, latch.consume(l, { 0 }))
    T.table_eq(w.last_events, { { player = 1, button = "a", edge = "pressed" } })
    sim.step(w, latch.consume(l, { 0 }))
    T.table_eq(w.last_events, { { player = 1, button = "a", edge = "released" } })
    sim.step(w, latch.consume(l, { 0 }))
    T.table_eq(w.last_events, {})
  end },
  { name = "latch: multiple ticks per frame do not duplicate edges", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local l = latch.new(1)
    latch.press(l, 1, "b")
    -- 3 sim ticks in one rendered frame, button physically held throughout
    sim.step(w, latch.consume(l, { 32 }))
    T.table_eq(w.last_events, { { player = 1, button = "b", edge = "pressed" } })
    sim.step(w, latch.consume(l, { 32 }))
    T.table_eq(w.last_events, {})
    sim.step(w, latch.consume(l, { 32 }))
    T.table_eq(w.last_events, {})
    T.eq(w.tick, 3)
  end },
  { name = "latch: short press with 3 ticks in one frame resolves press/release once", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local l = latch.new(1)
    latch.press(l, 1, "a") -- tap shorter than one tick
    sim.step(w, latch.consume(l, { 0 }))
    T.table_eq(w.last_events, { { player = 1, button = "a", edge = "pressed" } })
    sim.step(w, latch.consume(l, { 0 }))
    T.table_eq(w.last_events, { { player = 1, button = "a", edge = "released" } })
    sim.step(w, latch.consume(l, { 0 }))
    T.table_eq(w.last_events, {})
  end },
  { name = "latch: release+press of held button produces no edge (net-state rule)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local l = latch.new(1)
    sim.step(w, latch.consume(l, { 16 })) -- held
    latch.press(l, 1, "a") -- released and pressed again between ticks
    sim.step(w, latch.consume(l, { 16 }))
    T.table_eq(w.last_events, {}) -- net state unchanged: no re-trigger in G1
  end },
  { name = "latch: latched physical timeline equals direct replay masks", fn = function()
    -- Physical: press right at tick 1, release at tick 4 (polling sees it).
    local l = latch.new(1)
    local w = sim.new({ seed = 7, players = 1 })
    latch.press(l, 1, "right")
    for t = 1, 10 do
      local snapshot = (t <= 3) and { 8 } or { 0 }
      sim.step(w, latch.consume(l, snapshot))
    end
    -- Direct replay with the equivalent ordered mask timeline.
    local w2 = sim.new({ seed = 7, players = 1 })
    local tl = input.timeline(10, 1, {
      { tick = 1, player = 1, mask = 8 },
      { tick = 4, player = 1, mask = 0 },
    })
    for t = 1, 10 do
      sim.step(w2, tl[t])
    end
    T.eq(state.hash(w), state.hash(w2))
  end },
  { name = "latch: physical double-tap (press/release/press) activates dash", fn = function()
    -- Realistic tap timing: each press spans >1 tick so the release is visible.
    local l = latch.new(1)
    local w = sim.new({ seed = 1, players = 1 })
    latch.press(l, 1, "right")
    sim.step(w, latch.consume(l, { 8 })) -- tick 1: press
    sim.step(w, latch.consume(l, { 8 })) -- tick 2: held
    sim.step(w, latch.consume(l, { 0 })) -- tick 3: release
    latch.press(l, 1, "right")
    sim.step(w, latch.consume(l, { 8 })) -- tick 4: press within tap window
    sim.step(w, latch.consume(l, { 8 })) -- tick 5: held
    T.eq(w.players[1].gait, movement.GAIT_DASH)
    T.eq(w.players[1].state, movement.STATE.DASH)
  end },
  { name = "latch: held direction creates no artificial press edges (no free sprint)", fn = function()
    local l = latch.new(1)
    local w = sim.new({ seed = 1, players = 1 })
    latch.press(l, 1, "right")
    for _ = 1, 30 do sim.step(w, latch.consume(l, { 8 })) end
    T.eq(w.players[1].gait, movement.GAIT_WALK, "holding must stay walk, not dash")
  end },
}
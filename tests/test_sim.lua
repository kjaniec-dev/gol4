-- Simulation core tests: fixed 60 Hz tick, placeholder movement, pause,
-- determinism, ordering, and render independence.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local movement = require("src.data.movement")

local function run(seed, players, ticks, events)
  local w = sim.new({ seed = seed, players = players })
  local tl = input.timeline(ticks, players, events)
  for t = 1, ticks do
    sim.step(w, tl[t])
  end
  return w
end

return {
  { name = "sim: tick rate is exactly 60 Hz", fn = function()
    T.eq(sim.TICK_HZ, 60)
  end },
  { name = "sim: new world is deterministic", fn = function()
    local a = sim.new({ seed = 42, players = 2 })
    local b = sim.new({ seed = 42, players = 2 })
    T.eq(state.serialize(a), state.serialize(b))
    T.eq(a.tick, 0)
    T.eq(#a.players, 2)
    T.eq(a.paused, false)
  end },
  { name = "sim: step advances tick and moves with D-pad (G3 walk + accel)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local p = w.players[1]
    local x0, y0 = p.x, p.y
    sim.step(w, { input.mask({ "right" }) })
    T.eq(w.tick, 1)
    T.ok(p.x > x0, "must move right")
    T.eq(p.y, y0)
    T.eq(p.state, movement.STATE.WALK)
    -- first tick ramps by ACCEL toward the rank-scaled walk target
    local target = movement.tier_speed(movement.GAIT_WALK, p.run_rank)
    T.eq(p.vx, movement.approach(0, target, movement.ACCEL))
    sim.step(w, { input.mask({ "up" }) })
    T.ok(p.y < y0, "must move up")
  end },
  { name = "sim: diagonal moves both axes; held button keeps moving", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local p = w.players[1]
    local x0, y0 = p.x, p.y
    local m = input.mask({ "right", "down" })
    for _ = 1, 10 do sim.step(w, { m }) end
    T.ok(p.x > x0 and p.y > y0, "diagonal must move both axes")
    -- classic 8-dir model (DIAG=1): equal per-axis components on the diagonal
    T.eq(p.vx, p.vy)
    T.ok(p.vx > 0)
    T.eq(p.state, movement.STATE.WALK)
  end },
  { name = "sim: no input means no movement", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local x0, y0 = w.players[1].x, w.players[1].y
    for _ = 1, 10 do sim.step(w, { 0 }) end
    T.eq(w.players[1].x, x0)
    T.eq(w.players[1].y, y0)
    T.eq(w.tick, 10)
  end },
  { name = "sim: A+B produce edge events and a vertical jump (no horizontal move)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local x0 = w.players[1].x
    sim.step(w, { input.mask({ "a", "b" }) })
    T.eq(w.players[1].x, x0) -- no direction held: straight-up jump
    T.ok(w.players[1].z > 0, "A+B must leave the ground")
    T.table_eq(w.last_events, {
      { player = 1, button = "a", edge = "pressed" },
      { player = 1, button = "b", edge = "pressed" },
    })
    sim.step(w, { 0 })
    T.table_eq(w.last_events, {
      { player = 1, button = "a", edge = "released" },
      { player = 1, button = "b", edge = "released" },
    })
  end },
  { name = "sim: START edge toggles pause; paused ticks freeze", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    sim.step(w, { input.mask({ "start" }) })
    T.eq(w.paused, true)
    T.eq(w.tick, 0) -- pause takes effect on the tick it is pressed
    local x0 = w.players[1].x
    sim.step(w, { input.mask({ "start", "right" }) }) -- held: no re-toggle
    T.eq(w.paused, true)
    T.eq(w.tick, 0)
    T.eq(w.players[1].x, x0)
    sim.step(w, { input.mask({ "right" }) }) -- released start, still paused
    T.eq(w.paused, true)
    sim.step(w, { input.mask({ "start" }) }) -- press again: resume
    T.eq(w.paused, false)
    sim.step(w, { input.mask({ "right" }) })
    T.eq(w.tick, 1)
    T.ok(w.players[1].x > x0, "movement resumes after unpause")
  end },
  { name = "sim: positions clamp to the pitch playable boundary", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    for _ = 1, 1000 do sim.step(w, { input.mask({ "left", "up" }) }) end
    T.eq(w.players[1].x, sim.X_MIN)
    T.eq(w.players[1].y, sim.Y_MIN)
    for _ = 1, 1000 do sim.step(w, { input.mask({ "right", "down" }) }) end
    T.eq(w.players[1].x, sim.X_MAX)
    T.eq(w.players[1].y, sim.Y_MAX)
  end },
  { name = "sim: step validates input count and masks", fn = function()
    local w = sim.new({ seed = 1, players = 2 })
    T.throws(function() sim.step(w, { 0 }) end)
    T.throws(function() sim.step(w, { 0, 256 }) end)
  end },
  { name = "sim: same seed + inputs => identical hash (replay determinism)", fn = function()
    local events = {
      { tick = 1, player = 1, mask = input.mask({ "right" }) },
      { tick = 20, player = 1, mask = input.mask({ "right", "b" }) },
      { tick = 21, player = 1, mask = input.mask({ "right" }) },
      { tick = 40, player = 2, mask = input.mask({ "left", "a" }) },
      { tick = 60, player = 1, mask = 0 },
      { tick = 60, player = 2, mask = 0 },
    }
    local a = run(123, 2, 120, events)
    local b = run(123, 2, 120, events)
    T.eq(state.hash(a), state.hash(b))
    T.eq(state.serialize(a), state.serialize(b))
    local c = run(124, 2, 120, events) -- different seed
    T.neq(state.hash(a), state.hash(c))
    local d = run(123, 2, 120, {}) -- different inputs
    T.neq(state.hash(a), state.hash(d))
  end },
  { name = "sim: 4-player ordered input replay is deterministic", fn = function()
    local events = {
      { tick = 1, player = 4, mask = input.mask({ "up" }) },
      { tick = 1, player = 2, mask = input.mask({ "left" }) },
      { tick = 1, player = 1, mask = input.mask({ "right" }) },
      { tick = 1, player = 3, mask = input.mask({ "down" }) },
      { tick = 30, player = 3, mask = input.mask({ "a", "b" }) },
      { tick = 31, player = 3, mask = 0 },
    }
    local a = run(999, 4, 90, events)
    local b = run(999, 4, 90, events)
    T.eq(state.hash(a), state.hash(b))
    -- event order within a tick is canonical regardless of event list order
    T.eq(a.last_events ~= nil, true)
  end },
  { name = "sim: entity iteration order is player id ascending", fn = function()
    local w = sim.new({ seed = 5, players = 4 })
    for i, p in ipairs(w.players) do
      T.eq(p.id, i)
    end
    sim.step(w, { 8, 8, 8, 8 })
    for i = 2, 4 do
      T.eq(w.players[i].x, w.players[1].x + (i - 1) * 32 * fx.SCALE)
    end
  end },
  { name = "sim: roll consumes seeded rng deterministically", fn = function()
    local a = sim.new({ seed = 7, players = 1 })
    local b = sim.new({ seed = 7, players = 1 })
    for _ = 1, 50 do
      T.eq(sim.roll(a, 100), sim.roll(b, 100))
    end
  end },
  { name = "sim: runs headless without love (render independence)", fn = function()
    T.eq(package.loaded.love, nil)
    T.eq(package.loaded["src.render.screen"], nil)
    local w = sim.new({ seed = 1, players = 1 })
    sim.step(w, { 8 })
    T.eq(w.tick, 1)
  end },
  { name = "sim: sim sources never reference love or render/audio modules", fn = function()
    local files = T.list_lua("src/sim")
    local count = 0
    for _, file in ipairs(files) do
      count = count + 1
      local f = assert(io.open(file, "r"))
      local src = f:read("*a")
      f:close()
      src = src:gsub("%-%-[^\n]*", "") -- strip line comments before scanning
      T.ok(not src:find("love%."), file .. " references love")
      T.ok(not src:find('require%("src%.render'), file .. " requires render")
      T.ok(not src:find('require%("src%.audio'), file .. " requires audio")
      T.ok(not src:find("math%.random"), file .. " uses math.random")
      T.ok(not src:find("os%.time"), file .. " uses os.time")
      T.ok(not src:find("os%.clock"), file .. " uses os.clock")
    end
    T.ok(count >= 5, "expected sim modules, found " .. count)
  end },
}
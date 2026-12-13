-- GOL4 deterministic simulation core (G1 foundation).
--
-- Pure function of (initial state, seed, ordered per-tick input masks).
-- Fixed 60 Hz tick; integer/fixed-point math only; no wall-clock, no love,
-- no render/audio feedback. Runs headless (see tests/ and tools/replay.lua).
--
-- G2 adds the pitch world, playable boundaries and the deterministic scrolling
-- camera. There is still NO production gameplay: one placeholder entity per
-- local player moves with the D-pad at a provisional speed (full movement is
-- G3) so the boot->match loop, replay determinism and the measurement harness
-- have something real to exercise across the larger pitch.
--
-- CLOCK NOTE: the GOL4 sim clock is exactly 60 ticks/second by definition.
-- It is NOT the original emulator frame clock (NTSC NES ~60.0988 fps).
-- Reference traces carry their own rational fps; tools/compare.lua aligns
-- them to GOL4 ticks explicitly. Never assume 1 emulator frame == 1 tick.

local fx = require("src.sim.fixed")
local rng = require("src.sim.rng")
local input = require("src.sim.input")
local pitch = require("src.data.pitch")
local camera = require("src.sim.camera")

local sim = {}

sim.TICK_HZ = 60

-- PROVISIONAL (ESTIMATED): placeholder movement speed 1 px/tick. NOT a parity
-- claim; real constants come from measurement queue #2 (G3). Bounds are the
-- pitch playable rectangle (G2, measurement queue #1). See docs/MASTER_PLAN.md §3.
sim.SPEED = fx.from_int(1)
sim.X_MIN = fx.from_int(pitch.PLAY_X0)
sim.X_MAX = fx.from_int(pitch.PLAY_X1)
sim.Y_MIN = fx.from_int(pitch.PLAY_Y0)
sim.Y_MAX = fx.from_int(pitch.PLAY_Y1)

local function start_x(i)
  return fx.from_int(pitch.CENTER_X + 32 * (i - 1))
end

function sim.new(opts)
  opts = opts or {}
  local seed = opts.seed or 0
  local players = opts.players or 1
  assert(players == math.floor(players) and players >= 1 and players <= input.MAX_PLAYERS,
    "players must be 1..4")
  local world = {
    tick = 0,
    paused = false,
    rng = rng.new(seed),
    players = {},
    last_events = {},
    cam = camera.new(),
  }
  for i = 1, players do
    local x, y = start_x(i), fx.from_int(pitch.CENTER_Y)
    world.players[i] = {
      id = i,
      x = x, y = y,
      px = x, py = y, -- previous tick position: render interpolation only
      mask = 0,
    }
  end
  return world
end

-- Advance one tick. masks: array of per-player bitmasks (see src.sim.input).
function sim.step(world, masks)
  input.validate(masks)
  assert(#masks == #world.players, "input player count mismatch")

  local prev = {}
  for i, p in ipairs(world.players) do
    prev[i] = p.mask -- previous tick's snapshot
  end
  local events = input.frame(prev, masks)
  for i, p in ipairs(world.players) do
    p.mask = masks[i]
  end
  world.last_events = events

  -- START press edge toggles pause (provisional M-03 behavior; full pause
  -- semantics are G15/G18). The toggle tick itself does not advance.
  local toggled = false
  for _, ev in ipairs(events) do
    if ev.button == "start" and ev.edge == "pressed" then
      toggled = true
    end
  end
  if toggled then
    world.paused = not world.paused
  end
  if toggled or world.paused then
    return world
  end

  world.tick = world.tick + 1
  for _, p in ipairs(world.players) do -- deterministic id-ascending order
    p.px, p.py = p.x, p.y
    local dx, dy = 0, 0
    if input.has(p.mask, "right") then dx = dx + sim.SPEED end
    if input.has(p.mask, "left") then dx = dx - sim.SPEED end
    if input.has(p.mask, "down") then dy = dy + sim.SPEED end
    if input.has(p.mask, "up") then dy = dy - sim.SPEED end
    p.x = fx.clamp(fx.add(p.x, dx), sim.X_MIN, sim.X_MAX)
    p.y = fx.clamp(fx.add(p.y, dy), sim.Y_MIN, sim.Y_MAX)
  end
  -- Camera follows the controlled player (player 1). Pure sim state: render
  -- reads it, never writes it; paused ticks above leave it frozen.
  camera.follow(world.cam, world.players[1])
  return world
end

-- Seeded random draw helper for future systems and tests.
function sim.roll(world, n)
  return rng.int(world.rng, n)
end

return sim
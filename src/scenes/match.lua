-- G5 playable-match scene: owns the match world, the fixed 60 Hz accumulator and
-- the physical-input edge latch. One keyboard OR gamepad is sufficient to play a
-- whole match (controller 1 drives the controlled player; the AI drives the rest).
-- Simulation ticks are decoupled from the render frame rate; interpolation alpha
-- is render-only.
--
-- Controls (production): D-pad move / double-tap dash / triple-tap hustle,
--   Z = A (pass / slide / switch context), X = B (shoot / shoulder), Z+X = jump /
--   lift, Enter = START (pause). At FULL TIME, A = rematch (same settings).
--   B at FULL TIME or while PAUSED = back to the setup screen (profile/control).
-- Debug (not gameplay): R = deterministic reset, F3 = toggle technical readout.
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local mapping = require("src.input.mapping")
local latch = require("src.input.latch")
local draw = require("src.render.draw")
local md = require("src.data.match")
local fxl = require("src.render.fx")
local audio = require("src.audio.audio")
local setup = require("src.scenes.setup")

local match = {}

local DT = 1 / 60
local SEED = 20261214
local world
local edges
local acc = 0
local alpha = 0
local played = 0   -- matches started this session: every rematch gets a new seed
local stale = 0    -- buttons still held from the previous screen (ignored until released)
local leave = false

local function start(seed)
  local sel = setup.selection
  world = sim.new({ match = true, seed = seed, controllers = 1,
    profile = sel.profile, control = sel.control })
  edges = latch.new(1)
  acc, alpha = 0, 0
  leave = false
  stale = mapping.sample(mapping.love_devices())[1]
  fxl.reset()
end

local function new_match()
  start(SEED + played)
  played = played + 1
end

function match.load()
  new_match()
end

-- Drop buttons that were already down when the match started: the Enter that
-- chose START MATCH must not pause it, the A that asked for a rematch must not
-- pass. Each button works normally once it has been released.
local function drop_stale(mask)
  if stale == 0 then return mask end
  local out, still = mask, 0
  for _, name in ipairs(input.BUTTONS) do
    if input.has(stale, name) and input.has(mask, name) then
      out = out - input.BIT[name]
      still = still + input.BIT[name]
    end
  end
  stale = still
  return out
end

function match.update(dt)
  if leave then return "setup" end
  acc = math.min(acc + dt, 0.25)
  local devices = mapping.love_devices()
  while acc >= DT do
    local masks = mapping.sample(devices)
    local snapshot = { drop_stale(masks[1]) }
    sim.step(world, latch.consume(edges, snapshot))
    -- render/audio feedback observes the new state (one-way; never feeds back)
    for _, cue in ipairs(fxl.observe(world)) do audio.play(cue) end
    acc = acc - DT
  end
  alpha = acc / DT
end

function match.draw()
  draw.match(world, alpha)
end

-- Evidence tooling hooks (tools/capture): draw at a fixed interpolation alpha,
-- and restart the match on another seed. Not used by the game loop.
function match.draw_at(a)
  draw.match(world, a)
end

function match.reseed(seed)
  start(seed)
end

function match.world()
  return world
end

-- Menu actions outside live play. Returns true when the press was consumed.
local function menu_press(logical)
  local over = world.match.phase == md.PHASE.FULLTIME
  if over and logical == "a" then
    new_match()
    return true
  elseif logical == "b" and (over or world.paused) then
    leave = true
    return true
  end
  return false
end

function match.keypressed(key)
  if key == "r" then
    start(SEED + played - 1) -- the same match again
    return
  elseif key == "f3" then
    draw.debug = not draw.debug
    return
  end
  for _, name in ipairs(input.BUTTONS) do
    if mapping.KEYBOARD_P1[name] == key then
      if menu_press(name) then return end
      latch.press(edges, 1, name)
    end
  end
end

function match.gamepadpressed(js, button)
  local slot = mapping.player_slot(js)
  if slot ~= 1 then return end
  for _, pair in ipairs(mapping.GAMEPAD_BUTTONS) do
    if pair.pad == button then
      if menu_press(pair.logical) then return end
      latch.press(edges, 1, pair.logical)
    end
  end
end

return match

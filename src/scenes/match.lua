-- G5 playable-match scene: owns the match world, the fixed 60 Hz accumulator and
-- the physical-input edge latch. One keyboard OR gamepad is sufficient to play a
-- whole match (controller 1 drives the controlled player; the AI drives the rest).
-- Simulation ticks are decoupled from the render frame rate; interpolation alpha
-- is render-only.
--
-- Controls (production): D-pad move / double-tap dash / triple-tap hustle,
--   Z = A (pass / slide / switch context), X = B (shoot / shoulder), Z+X = jump /
--   lift, Enter = START (pause). At FULL TIME, A = rematch.
-- Debug (not gameplay): R = deterministic reset, F3 = toggle technical readout.
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local mapping = require("src.input.mapping")
local latch = require("src.input.latch")
local draw = require("src.render.draw")
local md = require("src.data.match")
local fxl = require("src.render.fx")
local audio = require("src.audio.audio")

local match = {}

local DT = 1 / 60
local SEED = 20261214
local world
local edges
local acc = 0
local alpha = 0

local function reset()
  world = sim.new({ match = true, seed = SEED, controllers = 1 })
  edges = latch.new(1)
  acc, alpha = 0, 0
  fxl.reset()
end

function match.load()
  reset()
end

function match.update(dt)
  acc = math.min(acc + dt, 0.25)
  local devices = mapping.love_devices()
  while acc >= DT do
    local masks = mapping.sample(devices)
    local snapshot = { masks[1] }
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
  world = sim.new({ match = true, seed = seed, controllers = 1 })
  edges = latch.new(1)
  acc, alpha = 0, 0
  fxl.reset()
end

function match.world()
  return world
end

local function maybe_rematch(logical)
  if world.match and world.match.phase == md.PHASE.FULLTIME and logical == "a" then
    reset()
    return true
  end
  return false
end

function match.keypressed(key)
  if key == "r" then
    reset()
    return
  elseif key == "f3" then
    draw.debug = not draw.debug
    return
  end
  for _, name in ipairs(input.BUTTONS) do
    if mapping.KEYBOARD_P1[name] == key then
      if maybe_rematch(name) then return end
      latch.press(edges, 1, name)
    end
  end
end

function match.gamepadpressed(js, button)
  local slot = mapping.player_slot(js)
  if slot ~= 1 then return end
  for _, pair in ipairs(mapping.GAMEPAD_BUTTONS) do
    if pair.pad == button then
      if maybe_rematch(pair.logical) then return end
      latch.press(edges, 1, pair.logical)
    end
  end
end

return match

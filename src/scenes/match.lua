-- Placeholder match scene: owns the sim world, the fixed 60 Hz accumulator
-- and the physical-input edge latch (F-03). Simulation ticks are decoupled
-- from the render frame rate; interpolation alpha is render-only.
-- No production gameplay yet (G1).
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local mapping = require("src.input.mapping")
local latch = require("src.input.latch")
local draw = require("src.render.draw")

local match = {}

local DT = 1 / 60 -- render-side accumulator step; sim tick count is integer
local world
local edges
local acc = 0
local alpha = 0

function match.load()
  -- One placeholder entity per local player. Player count is fixed at match
  -- start: connect gamepads before launching (full hot-plug/multitap is G18).
  local n = math.max(1, math.min(4, #love.joystick.getJoysticks()))
  world = sim.new({ seed = 20261213, players = n })
  edges = latch.new(n)
  acc, alpha = 0, 0
end

function match.update(dt)
  -- Clamp to avoid spiral of death after stalls; never feeds the sim.
  acc = math.min(acc + dt, 0.25)
  local devices = mapping.love_devices()
  while acc >= DT do
    local masks = mapping.sample(devices)
    local snapshot = {}
    for i = 1, #world.players do
      snapshot[i] = masks[i]
    end
    -- Consume latched physical presses once per tick: short taps survive,
    -- held buttons never duplicate edges across ticks.
    sim.step(world, latch.consume(edges, snapshot))
    acc = acc - DT
  end
  alpha = acc / DT
end

function match.draw()
  draw.match(world, alpha)
end

function match.world()
  return world
end

-- Physical edge routing (called from main.lua's LÖVE callbacks). Releases
-- need no latching: the next poll observes the up state and the sim derives
-- the released edge from the mask history.
function match.keypressed(key)
  for _, name in ipairs(input.BUTTONS) do
    if mapping.KEYBOARD_P1[name] == key then
      latch.press(edges, 1, name)
    end
  end
end

function match.gamepadpressed(js, button)
  local slot = mapping.player_slot(js)
  if not slot or slot > #world.players then
    return
  end
  for _, pair in ipairs(mapping.GAMEPAD_BUTTONS) do
    if pair.pad == button then
      latch.press(edges, slot, pair.logical)
    end
  end
end

return match
-- Placeholder match scene: owns the sim world and the fixed 60 Hz
-- accumulator. Simulation ticks are decoupled from the render frame rate;
-- interpolation alpha is render-only. No production gameplay yet (G1).
local sim = require("src.sim.sim")
local mapping = require("src.input.mapping")
local draw = require("src.render.draw")

local match = {}

local DT = 1 / 60 -- render-side accumulator step; sim tick count is integer
local world
local acc = 0
local alpha = 0

function match.load()
  -- One placeholder entity per local player: keyboard (P1) or gamepads.
  local n = math.max(1, math.min(4, #love.joystick.getJoysticks()))
  world = sim.new({ seed = 20261213, players = n })
  acc, alpha = 0, 0
end

function match.update(dt)
  -- Clamp to avoid spiral of death after stalls; never feeds the sim.
  acc = math.min(acc + dt, 0.25)
  local devices = mapping.love_devices()
  while acc >= DT do
    local masks = mapping.sample(devices)
    local trimmed = {}
    for i = 1, #world.players do
      trimmed[i] = masks[i]
    end
    sim.step(world, trimmed)
    acc = acc - DT
  end
  alpha = acc / DT
end

function match.draw()
  draw.match(world, alpha)
end

return match
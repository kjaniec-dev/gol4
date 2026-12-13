-- Integer-scaled 256x240 render target with aspect preservation, letterbox
-- centering and Retina/HiDPI correctness. Render-side only: nothing here
-- feeds back into the simulation.
--
-- 256x240 is a PROVISIONAL reference resolution (P-05, ESTIMATED from Famicom
-- hardware output); it will be confirmed by measurement in G2.

local screen = {}

screen.W = 256
screen.H = 240

local canvas

function screen.init()
  love.graphics.setDefaultFilter("nearest", "nearest")
  canvas = love.graphics.newCanvas(screen.W, screen.H)
  canvas:setFilter("nearest", "nearest")
end

function screen.begin_frame()
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 1)
end

function screen.end_frame()
  love.graphics.setCanvas()
  -- Pixel dimensions (not points) keep scaling correct on Retina/HiDPI.
  local pw, ph = love.graphics.getPixelDimensions()
  local scale = math.max(1, math.min(math.floor(pw / screen.W), math.floor(ph / screen.H)))
  local ox = math.floor((pw - screen.W * scale) / 2)
  local oy = math.floor((ph - screen.H * scale) / 2)
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(canvas, ox, oy, 0, scale, scale)
end

return screen
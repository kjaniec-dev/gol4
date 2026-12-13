-- Integer-scaled 256x240 render target with aspect preservation, letterbox
-- centering and Retina/HiDPI correctness. Render-side only: nothing here
-- feeds back into the simulation.
--
-- Coordinate contract (F-01):
--   * The canvas is created with dpiscale = 1, so scene drawing coordinates
--     are exactly canvas pixels (0..255, 0..239), independent of window DPI.
--   * Presentation layout is computed in PHYSICAL PIXELS: integer scale,
--     integer centered offsets (letterbox).
--   * LÖVE drawing commands use DPI-scaled units ("points"), so physical
--     values are divided by love.graphics.getDPIScale() at draw time.
--
-- 256x240 is a PROVISIONAL reference resolution (P-05, ESTIMATED from Famicom
-- hardware output); it will be confirmed by measurement in G2.

local screen = {}

screen.W = 256
screen.H = 240

local canvas

-- Pure layout math (headless-testable). pw/ph: physical pixel dimensions;
-- dpi: love.graphics.getDPIScale(); w/h: canvas size. Returns integer
-- physical scale/offsets plus the DPI-converted drawing values.
function screen.compute_layout(pw, ph, dpi, w, h)
  local scale = math.max(1, math.min(math.floor(pw / w), math.floor(ph / h)))
  local ox = math.floor((pw - w * scale) / 2)
  local oy = math.floor((ph - h * scale) / 2)
  return {
    scale = scale, ox = ox, oy = oy, -- physical pixels
    draw_x = ox / dpi, draw_y = oy / dpi, draw_scale = scale / dpi, -- points
  }
end

function screen.init()
  love.graphics.setDefaultFilter("nearest", "nearest")
  canvas = love.graphics.newCanvas(screen.W, screen.H, { dpiscale = 1 })
  canvas:setFilter("nearest", "nearest")
end

function screen.begin_frame()
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 1)
end

function screen.end_frame()
  love.graphics.setCanvas()
  local pw, ph = love.graphics.getPixelDimensions()
  local dpi = love.graphics.getDPIScale()
  local l = screen.compute_layout(pw, ph, dpi, screen.W, screen.H)
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(canvas, l.draw_x, l.draw_y, 0, l.draw_scale, l.draw_scale)
end

-- Synchronous readback of the render target as a PNG string (G3 evidence
-- capture). Render-only; reads the canvas the scene just drew into. The canvas
-- must not be the active target when newImageData is called.
function screen.capture_png()
  love.graphics.setCanvas()
  return canvas:newImageData():encode("png"):getString()
end

return screen
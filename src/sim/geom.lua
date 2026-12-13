-- Pure world<->screen projection (G2). Fixed-point only; no love, no render
-- feedback. Shared by the sim camera (dead zone is defined in screen space)
-- and the renderer, so both agree on exactly one mapping.
--
-- Model (provisional, see src/data/pitch.lua):
--   sy = wy - cam.y                      (linear depth; playfield rows 0..187)
--   s(sy) = 1 + PERSP/256 * sy/VIEW_H    (horizontal scale grows with depth)
--   sx = VIEW_W/2 + (wx - cam.x) * s(sy) (cam.x = world x at screen centre)
-- World-vertical lines therefore lean away from the screen centre (perspective
-- character measured in reference frames); world-horizontal lines stay
-- horizontal. Sprites are NOT depth-scaled (reference sprites keep one size).

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")

local geom = {}

local HALF_W = fx.from_int(pitch.VIEW_W / 2)
local HALF_H = fx.from_int(pitch.VIEW_H / 2)

-- Q8.8 horizontal scale at a playfield row (sy in fixed-point screen units).
function geom.scale_at(sy)
  return fx.add(fx.from_int(1), fx.mul(pitch.PERSP, fx.div(sy, fx.from_int(pitch.VIEW_H))))
end

-- world -> playfield screen coordinates (fixed-point; render rounds to pixels).
function geom.project(wx, wy, cam)
  local sy = fx.sub(wy, cam.y)
  local sx = fx.add(HALF_W, fx.mul(fx.sub(wx, cam.x), geom.scale_at(sy)))
  return sx, sy
end

-- playfield screen -> world (inverse of project; truncation may lose <1 unit).
function geom.unproject(sx, sy, cam)
  local wx = fx.add(cam.x, fx.div(fx.sub(sx, HALF_W), geom.scale_at(sy)))
  local wy = fx.add(cam.y, sy)
  return wx, wy
end

-- Integer pixel presentation: round a fixed-point screen coord to a canvas px.
function geom.pixel(v)
  return math.floor(v / fx.SCALE + 0.5)
end

function geom.half_w() return HALF_W end
function geom.half_h() return HALF_H end

return geom

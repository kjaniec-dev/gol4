-- Deterministic scrolling camera (G2). Pure sim-side state: updated once per
-- tick from the controlled player's position, included in the canonical state
-- hash so scrolling is covered by replay regression. Render only reads it.
--
-- Behaviour (provisional, measurement queue #1):
--   * follow the controlled player (player 1) with a screen-space dead zone;
--   * move only by the dead-zone overflow, capped at CAM_MAX_* px/tick;
--   * clamp to the world window so nothing outside the stadium is exposed;
--   * integer fixed-point positions: an idle player never moves the camera.

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local geom = require("src.sim.geom")

local camera = {}

local function clamp_cam(cam)
  cam.x = fx.clamp(cam.x, fx.from_int(pitch.VIEW_W / 2), fx.from_int(pitch.WORLD_LEN - pitch.VIEW_W / 2))
  cam.y = fx.clamp(cam.y, fx.from_int(-pitch.STAND_DEPTH), fx.from_int(pitch.WORLD_WID - pitch.VIEW_H))
  return cam
end

function camera.new()
  return clamp_cam({
    x = fx.from_int(pitch.CENTER_X),
    y = fx.from_int(pitch.CENTER_Y - pitch.VIEW_H / 2),
    px = fx.from_int(pitch.CENTER_X),
    py = fx.from_int(pitch.CENTER_Y - pitch.VIEW_H / 2),
  })
end

-- Overflow of a screen coord beyond the dead zone half-extent (0 inside).
local function overflow(delta, half)
  if delta > half then return delta - half end
  if delta < -half then return delta + half end
  return 0
end

local function capped(v, max)
  return fx.clamp(v, fx.from_int(-max), fx.from_int(max))
end

function camera.follow(cam, player)
  cam.px, cam.py = cam.x, cam.y
  local sx, sy = geom.project(player.x, player.y, cam)
  local ox = overflow(fx.sub(sx, geom.half_w()), fx.from_int(pitch.CAM_DZ_X))
  local oy = overflow(fx.sub(sy, geom.half_h()), fx.from_int(pitch.CAM_DZ_Y))
  -- convert the horizontal screen overflow to world units at the player's depth
  local dx = capped(fx.div(ox, geom.scale_at(sy)), pitch.CAM_MAX_X)
  local dy = capped(oy, pitch.CAM_MAX_Y)
  cam.x = fx.add(cam.x, dx)
  cam.y = fx.add(cam.y, dy)
  return clamp_cam(cam)
end

return camera

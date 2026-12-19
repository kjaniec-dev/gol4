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

-- Endpoint framing (F-01): the horizontal clamp is derived from the PROJECTED
-- goal-cage geometry, not the unprojected world bounds. Perspective widens the
-- view at the bottom row, so a clamp of VIEW_W/2 would clip the outer goal post
-- / net at the deepest visible row. We instead require the outermost cage point
-- (net back + lower-panel offset + frame pad) to project inside the playfield
-- at the maximum horizontal scale, keeping a small grass margin. Deterministic:
-- pure fixed-point function of the pitch constants.
local function x_limits()
  local s_max = geom.scale_at(fx.from_int(pitch.VIEW_H))
  local half_span = fx.div(geom.half_w(), s_max) -- VIEW_W / (2 * s_max)
  local margin = fx.from_int(pitch.CAM_FRAME_MARGIN)
  local outer_l = pitch.GOAL_L_X - pitch.NET_DEPTH - pitch.GOAL_FRAME_PAD
  local outer_r = pitch.GOAL_R_X + pitch.NET_DEPTH + pitch.GOAL_FRAME_PAD
  local lo = fx.sub(fx.add(fx.from_int(outer_l), half_span), margin)
  local hi = fx.add(fx.sub(fx.from_int(outer_r), half_span), margin)
  return lo, hi
end

local function y_limits()
  -- Bottom clamp includes the near-side grass runoff (F-06): at the playable
  -- near boundary the player's full sprite + shadow and the touchline itself
  -- must stay above the HUD band, with grass visible below the line.
  return fx.from_int(-pitch.RUNOFF_DEPTH),
    fx.from_int(pitch.WORLD_WID + pitch.RUNOFF_NEAR - pitch.VIEW_H)
end

-- Exposed for tests / framing regression (pure, fixed-point).
function camera.limits()
  local x0, x1 = x_limits()
  local y0, y1 = y_limits()
  return { x0 = x0, x1 = x1, y0 = y0, y1 = y1 }
end

local function clamp_cam(cam)
  local x0, x1 = x_limits()
  local y0, y1 = y_limits()
  cam.x = fx.clamp(cam.x, x0, x1)
  cam.y = fx.clamp(cam.y, y0, y1)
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

-- G5 rescue: MATCH camera (training keeps camera.follow above, unchanged).
-- Same dead zone and clamps, a faster horizontal follow (src/data/feel.lua
-- CAM_MAX_X) so shots and long passes stay on screen, and a small look-ahead
-- along the controlled player's facing so you see where you are going.
-- Profiles: CAM_EASE closes only 1/N of the overflow per tick (no snapping).
-- `keep` (optional) is an entity that must stay on screen whatever is followed.
camera.KEEP_X = 104 -- px from the view centre
function camera.follow_match(cam, target, face, tune, keep)
  local balldata = require("src.data.ball")
  cam.px, cam.py = cam.x, cam.y
  local tx = target.x
  if face then
    local fdx = balldata.face_dir(face)
    tx = tx + fdx * tune.CAM_LOOKAHEAD * fx.SCALE
  end
  local sx, sy = geom.project(tx, target.y, cam)
  local ox = overflow(fx.sub(sx, geom.half_w()), fx.from_int(pitch.CAM_DZ_X))
  local oy = overflow(fx.sub(sy, geom.half_h()), fx.from_int(pitch.CAM_DZ_Y))
  local dx = fx.div(ox, geom.scale_at(sy))
  local dy = oy
  if tune.CAM_EASE > 1 then
    dx, dy = fx.div(dx, fx.from_int(tune.CAM_EASE)), fx.div(dy, fx.from_int(tune.CAM_EASE))
  end
  dx = capped(dx, tune.CAM_MAX_X)
  dy = capped(dy, pitch.CAM_MAX_Y + 1)
  cam.x = fx.add(cam.x, dx)
  cam.y = fx.add(cam.y, dy)
  if keep then
    local m = fx.from_int(camera.KEEP_X)
    local want = fx.clamp(cam.x, keep.x - m, keep.x + m)
    cam.x = cam.x + capped(want - cam.x, tune.CAM_MAX_X)
  end
  return clamp_cam(cam)
end

return camera

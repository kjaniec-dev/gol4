-- Pitch / stadium renderer (G2). Original procedural pixel art: striped grass,
-- perspective markings, grid-net goals, stands and crowd. Render-only: reads
-- sim state (players + camera), never writes it. All drawing happens in the
-- 256x240 canvas coordinate space (screen.lua guarantees integer pixels).

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local geom = require("src.sim.geom")

local pr = {}

local GRASS_A = { 0.20, 0.72, 0.20 }
local GRASS_B = { 0.10, 0.55, 0.28 }
local LINE = { 1, 1, 1 }
local STAND = { 0.16, 0.16, 0.22 }
local STAND_STEP = { 0.24, 0.24, 0.32 }
local CROWD = {
  { 0.90, 0.30, 0.25 }, { 0.95, 0.80, 0.30 }, { 0.30, 0.55, 0.90 },
  { 0.90, 0.90, 0.90 }, { 0.55, 0.35, 0.70 }, { 0.30, 0.75, 0.45 },
}

local stripe -- 258x8 checker band image (alternate mowing stripe)

function pr.init()
  -- Build the dithered mowing band once: 50% checker of GRASS_B over transparent.
  local w = pitch.VIEW_W + 2
  local data = love.image.newImageData(w, pitch.STRIPE_H)
  for y = 0, pitch.STRIPE_H - 1 do
    for x = 0, w - 1 do
      if (x + y) % 2 == 0 then
        data:setPixel(x, y, GRASS_B[1], GRASS_B[2], GRASS_B[3], 1)
      end
    end
  end
  stripe = love.graphics.newImage(data)
  stripe:setFilter("nearest", "nearest")
end

-- project a world point to integer canvas pixels (playfield origin at y=0).
-- Arc samples arrive as fractional world coords; snap them to the world pixel
-- grid first (pixel-art presentation), then project.
local function px(wx, wy, cam)
  local sx, sy = geom.project(
    fx.from_int(math.floor(wx + 0.5)), fx.from_int(math.floor(wy + 0.5)), cam)
  return geom.pixel(sx), geom.pixel(sy)
end

local function line(x0, y0, x1, y1, w)
  love.graphics.setLineWidth(w or 2)
  love.graphics.line(x0, y0, x1, y1)
end

-- World-vertical line (leans with perspective): sample endpoints only, the
-- projection is linear in sy so a straight segment is exact.
local function vline(wx, y0, y1, cam, w)
  local x0, sy0 = px(wx, y0, cam)
  local x1, sy1 = px(wx, y1, cam)
  line(x0, sy0, x1, sy1, w)
end

local function hline(wy, x0, x1, cam, w)
  local sx0, sy = px(x0, wy, cam)
  local sx1, _ = px(x1, wy, cam)
  line(sx0, sy, sx1, sy, w)
end

local function arc(cx, cy, r, a0, a1, cam, w)
  local pts = {}
  local n = 24
  for i = 0, n do
    local a = a0 + (a1 - a0) * i / n
    local x, y = px(cx + r * math.cos(a), cy + r * math.sin(a), cam)
    pts[#pts + 1] = x
    pts[#pts + 1] = y
  end
  love.graphics.setLineWidth(w or 2)
  love.graphics.line(pts)
end

function pr.draw_ground(cam)
  local camx = geom.pixel(cam.x)
  local camy = geom.pixel(cam.y)
  -- grass base over the whole playfield
  love.graphics.setColor(GRASS_A[1], GRASS_A[2], GRASS_A[3], 1)
  love.graphics.rectangle("fill", 0, 0, pitch.VIEW_W, pitch.VIEW_H)
  -- mowing bands: world-horizontal 8px stripes; dither phase scrolls with cam
  love.graphics.setColor(1, 1, 1, 1)
  local first = math.floor(camy / pitch.STRIPE_H) * pitch.STRIPE_H
  for wy = first, camy + pitch.VIEW_H, pitch.STRIPE_H do
    local sy = wy - camy
    if sy >= 0 and sy < pitch.VIEW_H and (wy / pitch.STRIPE_H) % 2 == 1 then
      love.graphics.draw(stripe, -(camx % 2), sy)
    end
  end
  -- stands / crowd above the far touchline (world y < 0)
  local top = -camy -- screen row of world y=0
  if top > 0 then
    local h = math.min(top, pitch.VIEW_H)
    love.graphics.setColor(STAND[1], STAND[2], STAND[3], 1)
    love.graphics.rectangle("fill", 0, 0, pitch.VIEW_W, h)
    love.graphics.setColor(STAND_STEP[1], STAND_STEP[2], STAND_STEP[3], 1)
    for y = 0, h - 1, 6 do
      love.graphics.rectangle("fill", 0, y, pitch.VIEW_W, 2)
    end
    -- deterministic crowd dots (render-only pattern of world x)
    for y = 2, h - 3, 6 do
      for x = 0, pitch.VIEW_W - 1, 4 do
        local wx = x + camx
        local k = (wx * 7 + y * 13) % 11
        if k < 6 then
          local c = CROWD[(wx + y) % #CROWD + 1]
          love.graphics.setColor(c[1], c[2], c[3], 1)
          love.graphics.rectangle("fill", x, y, 2, 3)
        end
      end
    end
  end
end

function pr.draw_markings(cam)
  love.graphics.setColor(LINE[1], LINE[2], LINE[3], 1)
  local y0, y1 = pitch.PLAY_Y0, pitch.PLAY_Y1
  local xl, xr = pitch.GOAL_L_X, pitch.GOAL_R_X
  -- touchlines / goal lines / halfway
  hline(y0, xl, xr, cam)
  hline(y1, xl, xr, cam)
  vline(xl, y0, y1, cam)
  vline(xr, y0, y1, cam)
  vline(pitch.CENTER_X, y0, y1, cam)
  -- centre circle
  arc(pitch.CENTER_X, pitch.CENTER_Y, pitch.CIRCLE_R, 0, 2 * math.pi, cam)
  -- penalty + goal areas, both ends
  for _, side in ipairs({ -1, 1 }) do
    local gx = side < 0 and xl or xr
    local dir = -side -- inward direction
    local bx = gx + dir * pitch.PEN_DEPTH
    local by0 = pitch.CENTER_Y - pitch.PEN_WID / 2
    local by1 = pitch.CENTER_Y + pitch.PEN_WID / 2
    vline(bx, by0, by1, cam)
    hline(by0, gx, bx, cam)
    hline(by1, gx, bx, cam)
    local sx = gx + dir * pitch.GOAL_AREA_DEPTH
    local sy0 = pitch.CENTER_Y - pitch.GOAL_AREA_WID / 2
    local sy1 = pitch.CENTER_Y + pitch.GOAL_AREA_WID / 2
    vline(sx, sy0, sy1, cam)
    hline(sy0, gx, sx, cam)
    hline(sy1, gx, sx, cam)
    -- penalty spot + arc (D) outside the box
    local spotx = gx + dir * pitch.PEN_SPOT
    local cx, cy = px(spotx, pitch.CENTER_Y, cam)
    love.graphics.rectangle("fill", cx - 1, cy - 1, 3, 3)
    local a0 = side < 0 and -math.pi / 3 or math.pi - math.pi / 3
    local a1 = side < 0 and math.pi / 3 or math.pi + math.pi / 3
    arc(spotx, pitch.CENTER_Y, pitch.ARC_R, a0, a1, cam)
  end
end

-- Goal net + frame. back = grid/net (layer 0); front = goal-line frame (layer 2).
function pr.draw_goal(cam, side, pass)
  local gx = side == "L" and pitch.GOAL_L_X or pitch.GOAL_R_X
  local out = side == "L" and -1 or 1
  local y0 = pitch.CENTER_Y - pitch.GOAL_MOUTH / 2
  local y1 = pitch.CENTER_Y + pitch.GOAL_MOUTH / 2
  local nx = gx + out * pitch.NET_DEPTH
  if pass == "back" then
    -- net grid: verticals every 4 world px, horizontals every 8
    love.graphics.setColor(1, 1, 1, 0.85)
    for wx = math.min(gx, nx), math.max(gx, nx), 4 do
      vline(wx, y0, y1, cam, 1)
    end
    for wy = y0, y1, 8 do
      hline(wy, gx, nx, cam, 1)
    end
    -- outer frame
    love.graphics.setColor(1, 1, 1, 1)
    vline(nx, y0, y1, cam, 2)
    hline(y0, gx, nx, cam, 2)
    hline(y1, gx, nx, cam, 2)
  else
    -- goal-line mouth frame (posts): occludes players inside the goal
    love.graphics.setColor(1, 1, 1, 1)
    vline(gx, y0, y1, cam, 3)
    local x0, sy0 = px(gx, y0, cam)
    local x1, sy1 = px(gx, y1, cam)
    love.graphics.rectangle("fill", x0 - 2, sy0 - 2, 5, 5)
    love.graphics.rectangle("fill", x1 - 2, sy1 - 2, 5, 5)
  end
end

return pr

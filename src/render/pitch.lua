-- Pitch / stadium renderer (G2). Original procedural pixel art: striped grass
-- with grass runoff beyond the touchlines, perspective markings, and tall
-- grid-net goal cages with posts, crossbar, double frame and dark outline.
-- Render-only: reads sim state (players + camera), never writes it. All drawing
-- happens in the 256x240 canvas coordinate space (screen.lua guarantees integer
-- pixels). Goal structure / markings character is DOCUMENTED from S21 stills;
-- all quantitative geometry stays PROVISIONAL (src/data/pitch.lua).

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local geom = require("src.sim.geom")

local pr = {}

local GRASS_A = { 0.20, 0.72, 0.20 }
local GRASS_B = { 0.10, 0.55, 0.28 }
local LINE = { 1, 1, 1 }
local OUTLINE = { 0.05, 0.05, 0.08 }
local NET = { 1, 1, 1 }
-- Optional (non-reference) stands variant colours.
local STAND = { 0.16, 0.16, 0.22 }
local STAND_STEP = { 0.24, 0.24, 0.32 }
local CROWD = {
  { 0.90, 0.30, 0.25 }, { 0.95, 0.80, 0.30 }, { 0.30, 0.55, 0.90 },
  { 0.90, 0.90, 0.90 }, { 0.55, 0.35, 0.70 }, { 0.30, 0.75, 0.45 },
}

local stripe -- 258x8 checker band image (alternate mowing stripe)

function pr.init()
  -- Crisp aliased lines for pixel-art presentation.
  love.graphics.setLineStyle("rough")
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

-- Pure stripe-visibility (F-04): world-anchored 8px mowing bands that overlap
-- the playfield, INCLUDING a band whose start row is negative but whose body is
-- still partially visible at the top. Keeps world-space continuity while
-- scrolling. Headless-testable (no love).
function pr.visible_stripes(camy)
  local out = {}
  local first = math.floor(camy / pitch.STRIPE_H) * pitch.STRIPE_H
  for wy = first - pitch.STRIPE_H, camy + pitch.VIEW_H, pitch.STRIPE_H do
    local sy = wy - camy
    if sy < pitch.VIEW_H and sy + pitch.STRIPE_H > 0
      and (wy / pitch.STRIPE_H) % 2 == 1 then
      out[#out + 1] = { wy = wy, sy = sy }
    end
  end
  return out
end

-- Penalty arc (D) geometry (F-02b): the half of the circle centred on the box
-- edge at the pitch centre-line that lies OUTSIDE the box, bulging away from
-- the goal. Left goal (side < 0): angles -pi/2..pi/2 bulge RIGHT (into the
-- field); right goal (side > 0): pi/2..3*pi/2 bulge LEFT. Pure / headless-
-- testable so regression tests exercise the production geometry, not a copy.
function pr.penalty_arc(side)
  local gx = side < 0 and pitch.GOAL_L_X or pitch.GOAL_R_X
  local bx = gx + (-side) * pitch.PEN_DEPTH -- box edge nearest the field
  local a0, a1
  if side < 0 then
    a0, a1 = -math.pi / 2, math.pi / 2 -- bulge right (away from left goal)
  else
    a0, a1 = math.pi / 2, 3 * math.pi / 2 -- bulge left (away from right goal)
  end
  return bx, pitch.CENTER_Y, pitch.ARC_R, a0, a1
end

function pr.draw_ground(cam)
  local camx = geom.pixel(cam.x)
  local camy = geom.pixel(cam.y)
  -- grass base over the whole playfield (extends into the runoff beyond lines)
  love.graphics.setColor(GRASS_A[1], GRASS_A[2], GRASS_A[3], 1)
  love.graphics.rectangle("fill", 0, 0, pitch.VIEW_W, pitch.VIEW_H)
  -- mowing bands: world-horizontal 8px stripes; dither phase scrolls with cam.
  -- Partially visible top stripes are drawn (negative sy clips to the canvas).
  love.graphics.setColor(1, 1, 1, 1)
  for _, b in ipairs(pr.visible_stripes(camy)) do
    love.graphics.draw(stripe, -(camx % 2), b.sy)
  end
  -- Optional, NON-reference stands/crowd variant above the far touchline.
  -- Default (faithful) presentation is plain grass runoff, handled above.
  if pitch.SHOW_STANDS then
    local top = -camy -- screen row of world y=0
    if top > 0 then
      local h = math.min(top, pitch.VIEW_H)
      love.graphics.setColor(STAND[1], STAND[2], STAND[3], 1)
      love.graphics.rectangle("fill", 0, 0, pitch.VIEW_W, h)
      love.graphics.setColor(STAND_STEP[1], STAND_STEP[2], STAND_STEP[3], 1)
      for y = 0, h - 1, 6 do
        love.graphics.rectangle("fill", 0, y, pitch.VIEW_W, 2)
      end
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
    -- penalty spot inside the box
    local spotx = gx + dir * pitch.PEN_SPOT
    local cx, cy = px(spotx, pitch.CENTER_Y, cam)
    love.graphics.rectangle("fill", cx - 1, cy - 1, 3, 3)
    -- penalty arc (D): outside the box, bulging away from the goal (F-02b).
    local acx, acy, ar, aa0, aa1 = pr.penalty_arc(side)
    arc(acx, acy, ar, aa0, aa1, cam)
  end
end

-- One net-cage panel: fine grid net + double white frame with a dark outline.
-- xa/xb are world x (either order), ya/yb world y. Render-only.
local function net_panel(cam, xa, xb, ya, yb)
  local x0, x1 = math.min(xa, xb), math.max(xa, xb)
  -- grid net (1px white, ~4px cells), clipped to the panel by construction
  love.graphics.setColor(NET[1], NET[2], NET[3], 0.9)
  for wx = x0, x1, 4 do
    vline(wx, ya, yb, cam, 1)
  end
  for wy = ya, yb, 4 do
    hline(wy, x0, x1, cam, 1)
  end
  -- projected corner ring for the frame (capture each px explicitly: only the
  -- last call in a table constructor expands to multiple values)
  local ax, ay = px(x0, ya, cam)
  local bx, by = px(x1, ya, cam)
  local cx, cy = px(x1, yb, cam)
  local dx, dy = px(x0, yb, cam)
  -- dark outline halo, then white frame, then an inner white line (double frame)
  love.graphics.setColor(OUTLINE[1], OUTLINE[2], OUTLINE[3], 1)
  love.graphics.setLineWidth(4)
  love.graphics.line(ax, ay, bx, by, cx, cy, dx, dy, ax, ay)
  love.graphics.setColor(LINE[1], LINE[2], LINE[3], 1)
  love.graphics.setLineWidth(2)
  love.graphics.line(ax, ay, bx, by, cx, cy, dx, dy, ax, ay)
  local e, f = px(x0 + 3, ya + 3, cam)
  local g, h = px(x1 - 3, ya + 3, cam)
  local k, l = px(x1 - 3, yb - 3, cam)
  local m, n = px(x0 + 3, yb - 3, cam)
  love.graphics.setLineWidth(1)
  love.graphics.line(e, f, g, h, k, l, m, n, e, f)
end

-- Goal cage + frame. back = net panels + crossbar (layer 0, behind players in
-- the mouth); front = goal-line posts (layer 2, occludes players inside goal).
function pr.draw_goal(cam, side, pass)
  local gx = side == "L" and pitch.GOAL_L_X or pitch.GOAL_R_X
  local out = side == "L" and -1 or 1
  local y0 = pitch.CENTER_Y - pitch.GOAL_MOUTH / 2
  local y1 = pitch.CENTER_Y + pitch.GOAL_MOUTH / 2
  local ybar = y0 + pitch.GOAL_MOUTH * pitch.GOAL_BAR_FRAC
  local back = gx + out * pitch.NET_DEPTH
  -- near (lower) panel is offset outward and wider to suggest depth
  local lx0 = gx + out * pitch.GOAL_LOWER_OFF
  local lx1 = back + out * (pitch.GOAL_LOWER_OFF + pitch.GOAL_LOWER_EXTRA)
  if pass == "back" then
    net_panel(cam, gx, back, y0, ybar)          -- back (upper) panel
    net_panel(cam, lx0, lx1, ybar, y1)          -- near (lower) panel
    -- crossbar divider: dark outline + thick white bar across the cage
    local bx0, bx1 = gx, back + out * (pitch.GOAL_LOWER_OFF + pitch.GOAL_LOWER_EXTRA)
    love.graphics.setColor(OUTLINE[1], OUTLINE[2], OUTLINE[3], 1)
    hline(ybar, math.min(bx0, bx1), math.max(bx0, bx1), cam, 5)
    love.graphics.setColor(LINE[1], LINE[2], LINE[3], 1)
    hline(ybar, math.min(bx0, bx1), math.max(bx0, bx1), cam, 3)
  else
    -- goal-line mouth posts: dark outline + white post, occludes players inside
    love.graphics.setColor(OUTLINE[1], OUTLINE[2], OUTLINE[3], 1)
    vline(gx, y0, y1, cam, 5)
    love.graphics.setColor(LINE[1], LINE[2], LINE[3], 1)
    vline(gx, y0, y1, cam, 3)
    local x0, sy0 = px(gx, y0, cam)
    local x1, sy1 = px(gx, y1, cam)
    love.graphics.setColor(OUTLINE[1], OUTLINE[2], OUTLINE[3], 1)
    love.graphics.rectangle("fill", x0 - 3, sy0 - 3, 7, 7)
    love.graphics.rectangle("fill", x1 - 3, sy1 - 3, 7, 7)
    love.graphics.setColor(LINE[1], LINE[2], LINE[3], 1)
    love.graphics.rectangle("fill", x0 - 2, sy0 - 2, 5, 5)
    love.graphics.rectangle("fill", x1 - 2, sy1 - 2, 5, 5)
  end
end

return pr
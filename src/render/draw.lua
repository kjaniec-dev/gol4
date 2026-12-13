-- Match / boot drawing (G2 pitch, G3 player movement/animation). Composes the
-- original procedural pitch, the depth-sorted entities (players + goal occlusion)
-- and a placeholder HUD band. Render-only: reads sim state, never writes it.
-- Integer pixel presentation is preserved by screen.lua; interpolation happens
-- here at render time only. Player sprites use ground position + Z elevation and
-- directional animation; the ground shadow and depth order stay on the pitch.

local pitch = require("src.data.pitch")
local geom = require("src.sim.geom")
local depth = require("src.render.depth")
local pr = require("src.render.pitch")
local sprites = require("src.render.sprites")
local movement = require("src.data.movement")

local draw = {}

-- Player presentation extents below the projected feet row (F-06 framing):
-- the sprite's boots sit SPRITE_FEET_OFF px below the anchor and the ground
-- shadow ellipse reaches SHADOW_RY px below it. Shared by draw_player and the
-- headless framing regression so the test checks the real presentation.
draw.SPRITE_FEET_OFF = 2
draw.SHADOW_RY = 3

-- Lowest playfield row touched by a player whose feet project to row sy.
-- Pure / headless-testable.
function draw.player_bottom_row(sy)
  return sy + math.max(draw.SPRITE_FEET_OFF, draw.SHADOW_RY)
end

local font
local player_images

function draw.init()
  font = love.graphics.newFont(8)
  pr.init()
  player_images = sprites.build()
end

function draw.boot(elapsed)
  love.graphics.setColor(0.05, 0.05, 0.1)
  love.graphics.rectangle("fill", 0, 0, 256, 240)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(font)
  love.graphics.printf("GOL4", 0, 100, 256, "center")
  love.graphics.printf("G3 player movement — booting match", 0, 120, 256, "center")
  local dots = math.floor(elapsed * 4) % 4
  love.graphics.printf(string.rep(".", dots), 0, 136, 256, "center")
end

local function interp(prev, cur, alpha)
  return prev + (cur - prev) * alpha
end

-- Presentation alpha (F-03). While paused the sim freezes px/x at distinct
-- values, so a changing render alpha would keep drifting the presentation
-- between them. Force a constant alpha (show the current state) so camera and
-- players are completely stationary while paused. Pure / headless-testable.
function draw.effective_alpha(world, alpha)
  if world.paused then return 1 end
  return alpha
end

-- Integer-pixel interpolated camera (render-only; sim camera is authoritative).
-- Pure / headless-testable.
function draw.presented_cam(world, alpha)
  local a = draw.effective_alpha(world, alpha)
  return {
    x = geom.pixel(interp(world.cam.px, world.cam.x, a)) * 256,
    y = geom.pixel(interp(world.cam.py, world.cam.y, a)) * 256,
  }
end

-- Integer-pixel presented player position (render-only). Pure / testable.
-- This is the GROUND position; sprite elevation (z) is applied separately so the
-- shadow and depth ordering stay on the pitch while the sprite lifts.
function draw.player_screen_pos(p, cam, alpha)
  local wx = interp(p.px, p.x, alpha)
  local wy = interp(p.py, p.y, alpha)
  local sx, sy = geom.project(wx, wy, cam)
  return geom.pixel(sx), geom.pixel(sy)
end

-- Interpolated sprite elevation in canvas pixels (render-only). Pure / testable.
function draw.player_elevation_px(p, alpha)
  return geom.pixel(interp(p.pz, p.z, alpha))
end

local function draw_player(p, cam, alpha, tick)
  local x, y = draw.player_screen_pos(p, cam, alpha)
  local zpx = draw.player_elevation_px(p, alpha)
  -- Ground shadow stays on the pitch at the ground position (never lifts).
  love.graphics.setColor(0, 0, 0, 0.28)
  love.graphics.ellipse("fill", x, y, 7, draw.SHADOW_RY)
  -- Directional animation frame; horizontal flip for left-facing views.
  local view, flip = sprites.view_for_face(p.face)
  local anim = sprites.anim_for_state(p.state)
  local idx = sprites.frame_index(anim, tick, p.gait)
  local img = player_images[p.id][view][anim][idx + 1]
  local feet = y - zpx -- sprite feet row lifted by elevation
  local draw_y = feet - sprites.H + draw.SPRITE_FEET_OFF
  love.graphics.setColor(1, 1, 1, 1)
  if flip then
    love.graphics.draw(img, x + sprites.W / 2, draw_y, 0, -1, 1)
  else
    love.graphics.draw(img, x - sprites.W / 2, draw_y)
  end
end

local function draw_hud(world, cam)
  love.graphics.setColor(0, 0, 0, 1)
  love.graphics.rectangle("fill", 0, pitch.VIEW_H, pitch.VIEW_W, pitch.HUD_H)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("fill", 0, pitch.VIEW_H - 2, pitch.VIEW_W, 2)
  love.graphics.setFont(font)
  -- placeholder HUD (full score/clock/portraits HUD is G5)
  for i = 1, #world.players do
    local kit = sprites.KITS[i] or sprites.KITS[1]
    love.graphics.setColor(kit.j[1], kit.j[2], kit.j[3], 1)
    love.graphics.rectangle("fill", 6 + (i - 1) * 12, pitch.VIEW_H + 6, 8, 8)
  end
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.print("GOL4 G3", 6, pitch.VIEW_H + 20)
  love.graphics.printf(string.format("tick %d", world.tick), 0, pitch.VIEW_H + 6, pitch.VIEW_W, "center")
  love.graphics.printf(string.format("cam %d,%d", geom.pixel(cam.x), geom.pixel(cam.y)),
    0, pitch.VIEW_H + 20, pitch.VIEW_W - 6, "right")
  -- G3 movement readout (placeholder HUD; full score/clock/portraits is G5)
  local p1 = world.players[1]
  if p1 then
    love.graphics.printf(string.format("P1 %s  z%d", movement.STATE_NAMES[p1.state] or "?", geom.pixel(p1.z)),
      0, pitch.VIEW_H + 34, pitch.VIEW_W - 6, "right")
  end
  if world.paused then
    love.graphics.printf("PAUSED (START to resume)", 0, pitch.VIEW_H + 34, pitch.VIEW_W, "center")
  end
end

function draw.match(world, alpha)
  -- Pause-stable presentation alpha (F-03): constant while paused.
  local a = draw.effective_alpha(world, alpha)
  local cam = draw.presented_cam(world, alpha)
  pr.draw_ground(cam)
  pr.draw_markings(cam)
  for _, e in ipairs(depth.build(world)) do
    if e.kind == "goal_net" then
      pr.draw_goal(cam, e.side, "back")
    elseif e.kind == "goal_frame" then
      pr.draw_goal(cam, e.side, "front")
    else
      draw_player(world.players[e.id], cam, a, world.tick)
    end
  end
  draw_hud(world, cam)
end

return draw

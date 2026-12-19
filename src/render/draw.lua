-- Match / boot drawing (G2 pitch, G3 player movement/animation, G4 ball).
-- Composes the original procedural pitch, the depth-sorted entities (players
-- + ball + goal occlusion) and a placeholder HUD band. Render-only: reads sim
-- state, never writes it. Integer pixel presentation is preserved by
-- screen.lua; interpolation happens here at render time only. Player sprites
-- use ground position + Z elevation and directional animation; the ground
-- shadow and depth order stay on the pitch. The ball renders with its own
-- rolling animation and an elevation-independent ground shadow.

local pitch = require("src.data.pitch")
local geom = require("src.sim.geom")
local depth = require("src.render.depth")
local pr = require("src.render.pitch")
local sprites = require("src.render.sprites")
local ballart = require("src.render.ball")
local balldata = require("src.data.ball")
local font = require("src.render.font")
local md = require("src.data.match")
local fxl = require("src.render.fx")
local profiles = require("src.data.profiles")
local matchmod = require("src.sim.match")
local play = require("src.sim.play")
local movement = require("src.data.movement")
local input = require("src.sim.input")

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

local player_images
local ball_images

-- Debug mode toggle (technical readout). Off by default; the match HUD shows
-- only gameplay information. Toggled by the match scene (debug key).
draw.debug = false

function draw.init()
  pr.init()
  player_images = sprites.build()
  ball_images = ballart.build()
end

function draw.boot(elapsed)
  love.graphics.setColor(0.05, 0.05, 0.1)
  love.graphics.rectangle("fill", 0, 0, 256, 240)
  font.printf("GOL4", 0, 96, 256, { 1, 1, 1, 1 })
  font.printf("STREET CUP", 0, 112, 256, { 1, 0.85, 0.2, 1 })
  font.printf("BOOTING MATCH", 0, 128, 256, { 0.7, 0.9, 1, 1 })
  local dots = math.floor(elapsed * 4) % 4
  font.printf(string.rep(".", dots), 0, 140, 256, { 1, 1, 1, 1 })
end

-- Match setup screen (slow-arcade spike).
local PROFILE_NOTE = {
  classic = "SLOW. TIME TO THINK.",
  balanced = "A LITTLE MORE PACE.",
  fast = "QUICK AND HECTIC.",
}
local HELP = {
  auto = {
    "YOU CONTROL WHOEVER HAS THE BALL",
    "BALL: A PASS  B SHOOT",
    "DEFEND: A NEAR THE BALL TACKLE",
    "        A FAR AWAY SWITCH PLAYER",
  },
  captain = {
    "YOU ARE THE CAPTAIN ALL MATCH",
    "BALL: A PASS  B SHOOT",
    "MATE HAS IT: A PASS TO ME  B SHOOT",
    "DEFEND: A NEAR TACKLE  FAR PRESS",
  },
}
function draw.setup(sel, row)
  local gold, white, grey, blue = { 1, 0.85, 0.2, 1 }, { 1, 1, 1, 1 }, { 0.6, 0.6, 0.65, 1 }, { 0.7, 0.9, 1, 1 }
  love.graphics.setColor(0.05, 0.05, 0.1)
  love.graphics.rectangle("fill", 0, 0, 256, 240)
  font.printf("STREET CUP", 0, 20, 256, gold)
  local function option(y, id, label, value)
    local on = row == id
    font.print(label, 28, y, on and white or grey)
    font.printf(on and ("< " .. value .. " >") or value, 108, y, 120, on and gold or white)
    if on then font.print(">", 16, y, gold) end
  end
  option(56, "profile", "GAMEPLAY", profiles.LABEL[sel.profile])
  font.printf(PROFILE_NOTE[sel.profile], 108, 68, 120, blue)
  option(88, "control", "CONTROL", profiles.CONTROL_LABEL[sel.control])
  local on = row == "start"
  font.printf(on and "> START MATCH" or "START MATCH", 0, 112, 256, on and gold or white)
  for i, line in ipairs(HELP[sel.control]) do
    font.print(line, 14, 138 + (i - 1) * 12, i == 1 and blue or white)
  end
  font.print("DOUBLE-TAP A DIRECTION TO SPRINT", 14, 190, white)
  font.printf("Z: A   X: B   ENTER: START", 0, 218, 256, grey)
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

-- G4 ball presentation (render-only, pure / headless-testable).
-- Ground position interpolates px/py; elevation lifts the sprite but NEVER
-- the shadow or the depth order.
function draw.ball_screen_pos(b, cam, alpha)
  local wx = interp(b.px, b.x, alpha)
  local wy = interp(b.py, b.y, alpha)
  local sx, sy = geom.project(wx, wy, cam)
  return geom.pixel(sx), geom.pixel(sy)
end

function draw.ball_elevation_px(b, alpha)
  return geom.pixel(interp(b.pz, b.z, alpha))
end

-- Ball shadow radius (canvas px). Constant on the pitch, independent of
-- elevation (same convention as the player ground shadow).
draw.BALL_SHADOW_RX = 4
draw.BALL_SHADOW_RY = 2
-- Sprite bottom offset below the projected ground anchor (ball sits ON grass).
draw.BALL_FEET_OFF = 1

local function draw_ball(b, cam, alpha, tick)
  local x, y = draw.ball_screen_pos(b, cam, alpha)
  local zpx = draw.ball_elevation_px(b, alpha)
  -- Ground shadow stays on the pitch at the ground position (never lifts).
  love.graphics.setColor(0, 0, 0, 0.28)
  love.graphics.ellipse("fill", x, y, draw.BALL_SHADOW_RX, draw.BALL_SHADOW_RY)
  local set = (b.wet > 0) and ball_images.wet or ball_images.dry
  local img = set[ballart.frame(b, tick) + 1]
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(img, x - ballart.W / 2, y - zpx - ballart.H + draw.BALL_FEET_OFF)
end

local function draw_player(p, cam, alpha, tick)
  local x, y = draw.player_screen_pos(p, cam, alpha)
  local zpx = draw.player_elevation_px(p, alpha)
  -- Ground shadow stays on the pitch at the ground position (never lifts).
  love.graphics.setColor(0, 0, 0, 0.28)
  love.graphics.ellipse("fill", x, y, 7, draw.SHADOW_RY)
  -- Directional animation frame; horizontal flip for left-facing views.
  -- G4: an active action pose (kick/shoot/slide) overrides movement animation.
  local view, flip = sprites.view_for_face(p.face)
  local anim = sprites.anim_for_action(p.action or 0) or sprites.anim_for_state(p.state)
  local idx = sprites.frame_index(anim, tick, p.gait)
  local img = player_images[p.kit or p.id][view][anim][idx + 1]
  local feet = y - zpx -- sprite feet row lifted by elevation
  local draw_y = feet - sprites.H + draw.SPRITE_FEET_OFF
  love.graphics.setColor(1, 1, 1, 1)
  if flip then
    love.graphics.draw(img, x + sprites.W / 2, draw_y, 0, -1, 1)
  else
    love.graphics.draw(img, x - sprites.W / 2, draw_y)
  end
end

-- G5: clear controlled-player indicator (a small marker above the sprite).
-- Render-only; reads world.controlled. Pure position math via the same projection.
local function draw_controlled_marker(world, cam, alpha)
  if not world.match then return end
  local p = world.players[world.controlled]
  if not p then return end
  local x, y = draw.player_screen_pos(p, cam, alpha)
  local zpx = draw.player_elevation_px(p, alpha)
  local top = y - zpx - sprites.H - 4
  love.graphics.setColor(1, 0.85, 0.2, 1)
  love.graphics.polygon("fill", x - 3, top, x + 3, top, x, top + 3)
end

-- Who would the A button involve right now? With the ball: the pass receiver for
-- the held direction. Without it in AUTO: the manual-switch target (only when A
-- would switch, not tackle). Captain mode: the teammate on the ball. Pure.
function draw.action_target(world)
  local m, b = world.match, world.ball
  if not m or m.phase ~= md.PHASE.PLAY then return nil end
  local c = world.players[world.controlled]
  if b.owner == c.id then
    local dx, dy = movement.dir_from_mask(c.mask, input)
    if dx == 0 and dy == 0 then dx, dy = balldata.face_dir(c.face) end
    return (play.pick_receiver(world, c, dx, dy))
  end
  if matchmod.is_captain(world) then
    local o = b.owner ~= 0 and world.players[b.owner]
    return o and o.team == 1 and o or nil
  end
  if b.owner ~= 0 and world.players[b.owner].team == 2 then
    local o = world.players[b.owner]
    local near = balldata.radius2(md.SLIDE_TRIGGER)
    if balldata.dist2(b.x, b.y, c.x, c.y) > near and balldata.dist2(o.x, o.y, c.x, c.y) > near then
      return matchmod.switch_target(world)
    end
  end
  return nil
end

-- Small white chevron over the A-button target, and an edge arrow when the
-- controlled player or the ball is off screen.
local function draw_readability(world, cam, alpha)
  if not world.match then return end
  local t = draw.action_target(world)
  if t then
    local x, y = draw.player_screen_pos(t, cam, alpha)
    local top = y - sprites.H - 4
    love.graphics.setColor(1, 1, 1, 0.85)
    love.graphics.polygon("line", x - 3, top, x + 3, top, x, top + 3)
  end
  local function edge(x, y, r, g, bl)
    if x >= 0 and x <= pitch.VIEW_W then return end
    local ex, s = (x < 0) and 4 or pitch.VIEW_W - 4, (x < 0) and 1 or -1
    local ey = math.max(20, math.min(pitch.VIEW_H - 20, y))
    love.graphics.setColor(r, g, bl, 1)
    love.graphics.polygon("fill", ex, ey, ex + 5 * s, ey - 4, ex + 5 * s, ey + 4)
  end
  local bx, by = draw.ball_screen_pos(world.ball, cam, alpha)
  edge(bx, by, 1, 1, 1)
  local px, py = draw.player_screen_pos(world.players[world.controlled], cam, alpha)
  edge(px, py, 1, 0.85, 0.2)
end

-- One HUD player card: name, number + position, controller marker ("1" / "C").
-- Names are truncated to 7 chars so two cards fit a panel without touching.
local function player_card(p, x, y, marker, color)
  if not p then return end
  font.print(p.name:sub(1, 7), x, y, color)
  font.print(p.number .. " " .. p.role, x, y + 9, { 0.8, 0.8, 0.8, 1 })
  font.print(marker, x, y + 18, { 1, 0.85, 0.2, 1 })
end

local function nearest_field(world, team, exclude)
  local b = world.ball
  local best, best_d2
  for _, p in ipairs(world.players) do
    if p.team == team and not p.is_gk and p.id ~= exclude then
      local dx, dy = p.x - b.x, p.y - b.y
      local d2 = dx * dx + dy * dy
      if not best or d2 < best_d2 then best, best_d2 = p, d2 end
    end
  end
  return best
end

-- Mini pitch map with the ball dot (center panel). Render-only.
local function minimap(world, x, y, w, h)
  love.graphics.setColor(0.1, 0.55, 0.2, 1)
  love.graphics.rectangle("fill", x, y, w, h)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("line", x, y, w, h)
  love.graphics.line(x + w / 2, y, x + w / 2, y + h)
  love.graphics.circle("line", x + w / 2, y + h / 2, 3)
  local b = world.ball
  local bx = x + math.floor((b.x / 256 - pitch.PLAY_X0) / (pitch.PLAY_X1 - pitch.PLAY_X0) * w)
  local by = y + math.floor((b.y / 256 - pitch.PLAY_Y0) / (pitch.PLAY_Y1 - pitch.PLAY_Y0) * h)
  bx = math.max(x + 1, math.min(x + w - 2, bx))
  by = math.max(y + 1, math.min(y + h - 2, by))
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("fill", bx - 1, by - 1, 3, 3)
end

-- "CLASSIC / AUTO" from the canonical match codes. Pure.
function draw.mode_label(m)
  local p, c
  for name, code in pairs(profiles.CODE) do if code == m.profile then p = name end end
  for name, code in pairs(profiles.CONTROL) do if code == m.control_mode then c = name end end
  return profiles.LABEL[p] .. " / " .. profiles.CONTROL_LABEL[c]
end

local function clock_str(clock)
  local secs = math.floor(clock / 60)
  local m = math.floor(secs / 60)
  local s = secs % 60
  -- display caps at the half length during stoppage (amount not shown; provisional)
  if m >= 2 then m, s = 2, 0 end
  return string.format("%d:%02d", m, s)
end

-- G5 match HUD: three panels inspired by the documented original layout
-- (S21 frames 02-06): own-team player cards + switch arrow, centre clock + half +
-- score + mini pitch, opponent player cards; a message line; GOAL! / HALF TIME /
-- FULL TIME presentations. Technical readout only in debug mode.
local function draw_match_hud(world, debug)
  local m = world.match
  local y = pitch.VIEW_H
  love.graphics.setColor(0, 0, 0, 1)
  love.graphics.rectangle("fill", 0, y, pitch.VIEW_W, pitch.HUD_H)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("fill", 0, y - 2, pitch.VIEW_W, 2)

  local white = { 1, 1, 1, 1 }
  local t1, t2 = m.teams[1], m.teams[2]
  -- panel frames
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("line", 2, y + 2, 98, 48)
  love.graphics.rectangle("line", 104, y + 2, 48, 48)
  love.graphics.rectangle("line", 156, y + 2, 98, 48)

  -- left: controlled + switch candidate (team 1)
  local ctrl = world.players[world.controlled]
  local cand = nearest_field(world, 1, world.controlled)
  player_card(ctrl, 5, y + 5, "1", white)
  font.print(">", 48, y + 14, { 1, 0.85, 0.2, 1 })
  player_card(cand, 54, y + 5, "C", white)

  -- right: opponent nearest + next (team 2)
  local o1 = nearest_field(world, 2, nil)
  local o2 = nearest_field(world, 2, o1 and o1.id)
  player_card(o1, 159, y + 5, "C", white)
  font.print(">", 202, y + 14, { 1, 0.85, 0.2, 1 })
  player_card(o2, 208, y + 5, "C", white)

  -- centre: half flag + clock, score, mini pitch
  font.printf(m.half .. " " .. clock_str(m.clock), 104, y + 4, 48, white)
  font.printf(m.score[1] .. "-" .. m.score[2], 104, y + 13, 48, { 1, 0.85, 0.2, 1 })
  minimap(world, 108, y + 24, 40, 22)

  -- team labels above the panels
  font.print(t1.short, 5, y - 10, white)
  font.print_right(t2.short, 251, y - 10, white)
  -- active profile / control mode, quiet between the team labels
  font.printf(draw.mode_label(m), 0, y - 10, pitch.VIEW_W, { 1, 1, 1, 0.55 })

  -- GOAL! replaces the HUD band (documented original character, S21 frame 06).
  if m.phase == md.PHASE.GOAL then
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, y, pitch.VIEW_W, pitch.HUD_H)
    local who = m.last_goal.team == 1 and t1.short or t2.short
    font.printf("GOAL!", 0, y + 8, pitch.VIEW_W, { 1, 0.6, 0.2, 1 })
    font.printf(who .. (m.last_goal.own and " (OWN)" or ""), 0, y + 24, pitch.VIEW_W, white)
  end

  -- Phase banners / presentations over the playfield (clean, readable).
  local function banner(text, color)
    font.printf(text, 0, 6, pitch.VIEW_W, color or { 0.7, 0.9, 1, 1 })
  end
  local function overlay(lines)
    love.graphics.setColor(0, 0, 0, 0.82)
    love.graphics.rectangle("fill", 48, 64, 160, 64)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle("line", 48, 64, 160, 64)
    local ly = 72
    for _, ln in ipairs(lines) do
      font.printf(ln[1], 48, ly, 160, ln[2])
      ly = ly + 12
    end
  end
  if m.phase == md.PHASE.KICKOFF then
    banner("KICK OFF")
  elseif m.phase == md.PHASE.RESTART then
    local name = m.restart == md.RESTART.THROWIN and "THROW IN"
      or m.restart == md.RESTART.CORNER and "CORNER" or "GOAL KICK"
    banner(name)
  elseif m.phase == md.PHASE.HALFTIME then
    overlay({
      { "HALF TIME", { 1, 0.85, 0.2, 1 } },
      { t1.short .. " " .. m.score[1] .. " - " .. m.score[2] .. " " .. t2.short, white },
    })
  elseif m.phase == md.PHASE.FULLTIME then
    local res = m.result == 1 and "YOU WIN!" or m.result == 2 and "YOU LOSE" or "DRAW"
    overlay({
      { "FULL TIME", { 1, 0.85, 0.2, 1 } },
      { t1.short .. " " .. m.score[1] .. " - " .. m.score[2] .. " " .. t2.short, white },
      { res, { 1, 0.85, 0.2, 1 } },
      { "A REMATCH  B SETUP", { 0.7, 0.9, 1, 1 } },
    })
  end
  if world.paused then
    banner("PAUSED   B SETUP", { 1, 1, 1, 1 })
  end
  if debug then
    font.print("T" .. world.tick .. " C" .. world.controlled, 5, y + 44, { 0.5, 1, 0.5, 1 })
    local b = world.ball
    font.print_right("O" .. b.owner .. " " .. balldata.STATE_NAMES[b.state], 251, y + 44, { 0.5, 1, 0.5, 1 })
  end
end

-- Legacy training HUD (G1-G4): keeps the debug readout for the training scene and
-- the G2/G3/G4 evidence renders. Technical info is debug-only in the match HUD.
local function draw_hud(world, cam)
  if world.match then
    draw_match_hud(world, draw.debug)
    return
  end
  love.graphics.setColor(0, 0, 0, 1)
  love.graphics.rectangle("fill", 0, pitch.VIEW_H, pitch.VIEW_W, pitch.HUD_H)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("fill", 0, pitch.VIEW_H - 2, pitch.VIEW_W, 2)
  for i = 1, #world.players do
    local kit = sprites.KITS[i] or sprites.KITS[1]
    love.graphics.setColor(kit.j[1], kit.j[2], kit.j[3], 1)
    love.graphics.rectangle("fill", 6 + (i - 1) * 12, pitch.VIEW_H + 6, 8, 8)
  end
  love.graphics.setColor(1, 1, 1, 1)
  font.print("GOL4 TRAINING", 6, pitch.VIEW_H + 20)
  font.printf(string.format("TICK %d", world.tick), 0, pitch.VIEW_H + 6, pitch.VIEW_W)
  font.print_right(string.format("CAM %d,%d", geom.pixel(cam.x), geom.pixel(cam.y)),
    pitch.VIEW_W - 6, pitch.VIEW_H + 20)
  local b = world.ball
  if b then
    local label = b.owner ~= 0 and ("P" .. b.owner .. " BALL") or "FREE BALL"
    font.print_right(label, pitch.VIEW_W - 6, pitch.VIEW_H + 34)
  end
  if world.paused then
    font.printf("PAUSED (START TO RESUME)", 0, pitch.VIEW_H + 34, pitch.VIEW_W)
  end
end

function draw.match(world, alpha)
  local a = draw.effective_alpha(world, alpha)
  local cam = draw.presented_cam(world, alpha)
  -- G5 rescue feedback (render-only): camera shake on impacts / goals.
  local sx, sy = fxl.shake_offset(world)
  love.graphics.push()
  love.graphics.translate(sx, sy)
  pr.draw_ground(cam)
  pr.draw_markings(cam)
  fxl.draw_ground(world, cam, function(p) return draw.player_screen_pos(p, cam, a) end)
  for _, e in ipairs(depth.build(world)) do
    if e.kind == "goal_net" then
      pr.draw_goal(cam, e.side, "back")
    elseif e.kind == "goal_frame" then
      pr.draw_goal(cam, e.side, "front")
    elseif e.kind == "ball" then
      draw_ball(world.ball, cam, a, world.tick)
    else
      draw_player(world.players[e.id], cam, a, world.tick)
    end
  end
  fxl.draw_over(world, cam)
  draw_controlled_marker(world, cam, a)
  draw_readability(world, cam, a)
  love.graphics.pop()
  draw_hud(world, cam)
end

return draw

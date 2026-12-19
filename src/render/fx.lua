-- GOL4 match feedback layer (G5 gameplay rescue). RENDER-ONLY: observes the
-- world once per simulation tick (called by the match scene after sim.step),
-- derives presentation events by diffing a private snapshot, and draws them.
-- It never writes simulation state and nothing here feeds back into the sim.
--
-- Feedback it adds (all original procedural drawing):
--   * a ring under the controlled player (and a pulsing ring on a pass receiver);
--   * a flash ring when someone wins the ball;
--   * a short ball trail on shots and hard passes;
--   * an impact burst + small camera shake on knockdowns, a bigger shake on goals;
--   * a dust puff on keeper dives;
--   * one audio cue name per event (played by the scene through src/audio).

local balldata = require("src.data.ball")
local md = require("src.data.match")
local geom = require("src.sim.geom")
local sprites = require("src.render.sprites")
local font = require("src.render.font")

local fx = {}

local TRAIL = 6

local S -- state

function fx.reset()
  S = {
    owner = 0, phase = -1, down = {}, slide = {}, controlled = 0,
    cmd_tick = -1000, effects = {}, trail = {}, shake_until = -1, shake_amp = 0,
  }
end
fx.reset()

local function add(kind, x, y, tick, dur, extra)
  local e = { kind = kind, x = x, y = y, t0 = tick, dur = dur }
  if extra then for k, v in pairs(extra) do e[k] = v end end
  S.effects[#S.effects + 1] = e
end

local function shake(tick, ticks, amp)
  if tick + ticks > S.shake_until or amp > S.shake_amp then
    S.shake_until = tick + ticks
    S.shake_amp = amp
  end
end

-- Observe one simulation tick. Returns a list of audio cue names.
function fx.observe(world)
  local cues = {}
  if not world.match then return cues end
  local b = world.ball
  local m = world.match
  local tick = world.tick

  -- ball trail (render-side ring buffer of recent positions)
  local spd2 = b.vx * b.vx + b.vy * b.vy
  local fast = b.owner == 0 and spd2 >= (3 * 256) * (3 * 256)
  table.insert(S.trail, 1, { x = b.x, y = b.y, z = b.z, fast = fast })
  if #S.trail > TRAIL then S.trail[#S.trail] = nil end

  -- possession changes, kicks
  if b.owner ~= S.owner then
    local prev = S.owner ~= 0 and world.players[S.owner] or nil
    if prev and b.owner == 0 then
      if prev.action == balldata.ACTION.SHOOT then
        cues[#cues + 1] = "shot"
        shake(tick, 4, 1)
      elseif prev.action == balldata.ACTION.KICK then
        cues[#cues + 1] = "kick"
      end
    elseif b.owner ~= 0 then
      local o = world.players[b.owner]
      add("gain", o.x, o.y, tick, 12, { team = o.team, id = o.id })
      if o.is_gk then
        cues[#cues + 1] = "catch"
      elseif prev and prev.team ~= o.team then
        cues[#cues + 1] = "steal"
      else
        cues[#cues + 1] = "trap"
      end
    end
    S.owner = b.owner
  end

  for _, p in ipairs(world.players) do
    -- knockdowns: impact burst + shake
    local was_down = S.down[p.id] or 0
    if p.down_timer > 0 and was_down == 0 then
      add("impact", p.x, p.y, tick, 14)
      cues[#cues + 1] = "tackle"
      shake(tick, 6, 2)
    end
    S.down[p.id] = p.down_timer
    -- keeper dives
    local was_slide = S.slide[p.id] or 0
    if p.dive_timer > 0 and was_slide == 0 then
      add("dust", p.x, p.y, tick, 16)
      cues[#cues + 1] = "dive"
    end
    S.slide[p.id] = p.dive_timer
  end

  -- captain commands: the shout pops up over the captain
  if m.cmd_tick ~= S.cmd_tick then
    if m.cmd ~= md.CMD.NONE then
      add("shout", 0, 0, tick, 36, { text = md.CMD_NAMES[m.cmd], id = world.controlled })
      cues[#cues + 1] = "switch"
    end
    S.cmd_tick = m.cmd_tick
  end

  if world.controlled ~= S.controlled then
    if S.controlled ~= 0 then cues[#cues + 1] = "switch" end
    S.controlled = world.controlled
  end

  if m.phase ~= S.phase then
    if m.phase == md.PHASE.GOAL then
      cues[#cues + 1] = "goal"
      shake(tick, 30, 3)
      add("goalflash", 0, 0, tick, 40)
    elseif m.phase == md.PHASE.PLAY and S.phase ~= -1 then
      cues[#cues + 1] = "whistle"
    elseif m.phase == md.PHASE.HALFTIME or m.phase == md.PHASE.FULLTIME then
      cues[#cues + 1] = "whistle_long"
    end
    S.phase = m.phase
  end

  -- expire effects
  local keep = {}
  for _, e in ipairs(S.effects) do
    if tick - e.t0 <= e.dur then keep[#keep + 1] = e end
  end
  S.effects = keep
  return cues
end

-- Camera shake offset in canvas pixels (render-only, deterministic in tick).
function fx.shake_offset(world)
  if not world.match or world.tick > S.shake_until then return 0, 0 end
  local a = S.shake_amp
  local t = world.tick
  local ox = ((t * 7) % 3 - 1) * a
  local oy = ((t * 5) % 3 - 1) * math.max(1, a - 1)
  return ox, oy
end

local function screen_pos(x, y, cam)
  local sx, sy = geom.project(x, y, cam)
  return geom.pixel(sx), geom.pixel(sy)
end

local function ring(x, y, rx, ry, r, g, bl, a)
  love.graphics.setColor(r, g, bl, a)
  love.graphics.ellipse("line", x, y, rx, ry)
end

-- Ground layer: drawn after the pitch, before players.
function fx.draw_ground(world, cam, pos_of)
  if not world.match then return end
  local m = world.match
  local tick = world.tick
  love.graphics.setLineWidth(1)
  -- controlled player ring (the player you are steering, readable at a glance)
  local c = world.players[world.controlled]
  if c then
    local x, y = pos_of(c)
    ring(x, y + 1, 9, 4, 1, 0.85, 0.2, 0.95)
  end
  -- live pass: pulsing ring on the receiver
  if m.pass_to ~= 0 then
    local r = world.players[m.pass_to]
    if r then
      local x, y = pos_of(r)
      local k = (tick % 12) / 12
      ring(x, y + 1, 9 + 5 * k, 4 + 2 * k, 1, 1, 1, 0.9 - 0.7 * k)
    end
  end
  for _, e in ipairs(S.effects) do
    local age = tick - e.t0
    if e.kind == "gain" then
      local p = world.players[e.id]
      local x, y = pos_of(p)
      local k = age / e.dur
      local col = (e.team == 1) and { 1, 0.9, 0.3 } or { 1, 0.4, 0.3 }
      ring(x, y + 1, 6 + 12 * k, 3 + 5 * k, col[1], col[2], col[3], 1 - k)
    elseif e.kind == "dust" then
      local x, y = screen_pos(e.x, e.y, cam)
      local k = age / e.dur
      love.graphics.setColor(0.85, 0.85, 0.75, 0.6 * (1 - k))
      love.graphics.circle("fill", x - 4 - 6 * k, y, 2 + 2 * k)
      love.graphics.circle("fill", x + 4 + 6 * k, y, 2 + 2 * k)
    end
  end
end

-- Over layer: drawn after players (trail, impacts, goal flash).
function fx.draw_over(world, cam)
  if not world.match then return end
  local tick = world.tick
  -- shot / hard-pass trail
  for i = #S.trail, 2, -1 do
    local t = S.trail[i]
    if t.fast and S.trail[1].fast then
      local x, y = screen_pos(t.x, t.y, cam)
      local z = geom.pixel(t.z)
      local a = 0.45 * (1 - (i - 1) / TRAIL)
      love.graphics.setColor(1, 1, 1, a)
      love.graphics.rectangle("fill", x - 2, y - z - 5, 4, 4)
    end
  end
  for _, e in ipairs(S.effects) do
    local age = tick - e.t0
    if e.kind == "impact" then
      local x, y = screen_pos(e.x, e.y, cam)
      y = y - sprites.H / 2
      local k = age / e.dur
      local r = 4 + 8 * k
      love.graphics.setColor(1, 0.95, 0.4, 1 - k)
      for i = 0, 7 do
        local ang = i * math.pi / 4 + 0.3
        local cx, sy = math.cos(ang), math.sin(ang)
        love.graphics.line(x + cx * r * 0.4, y + sy * r * 0.4, x + cx * r, y + sy * r)
      end
    elseif e.kind == "shout" then
      local p = world.players[e.id]
      local x, y = screen_pos(p.x, p.y, cam)
      font.printf(e.text, x - 40, y - sprites.H - 16, 80, { 1, 1, 1, 1 })
    elseif e.kind == "goalflash" then
      local k = age / e.dur
      if age % 8 < 4 then
        love.graphics.setColor(1, 1, 1, 0.25 * (1 - k))
        love.graphics.rectangle("fill", 0, 0, 256, 188)
      end
    end
  end
end

return fx

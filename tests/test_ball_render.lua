-- G4 ball render tests (pure, headless): depth ordering relative to players and
-- goals, elevation-independent ground shadow, rolling-frame purity / pause
-- stability, action-pose override, sprite integrity, and render-independence
-- (presentation helpers never mutate sim state). No love dependency.
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local depth = require("src.render.depth")
local draw = require("src.render.draw")
local ballart = require("src.render.ball")
local sprites = require("src.render.sprites")
local balldata = require("src.data.ball")
local pitch = require("src.data.pitch")

local function index_of(list, kind, id)
  for i, e in ipairs(list) do
    if e.kind == kind and (id == nil or e.id == id or e.side == id) then return i end
  end
  return nil
end

local cases = {}

cases[#cases + 1] = { name = "ball render: art validates (4 rolling frames, 8x8)", fn = function()
  T.ok(ballart.validate())
  T.eq(#ballart.FRAMES, 4)
  T.eq(ballart.W, 8)
  T.eq(ballart.H, 8)
end }

cases[#cases + 1] = { name = "ball render: depth sorts the ball by ground y among players", fn = function()
  local w = sim.new({ seed = 1, players = 2 })
  w.players[1].y = fx.from_int(150)
  w.players[2].y = fx.from_int(60)
  w.ball.y = fx.from_int(110)
  local list = depth.build(w)
  local i2 = index_of(list, "player", 2)
  local ib = index_of(list, "ball")
  local i1 = index_of(list, "player", 1)
  T.ok(i2 < ib and ib < i1, "ball sorts far-to-near by ground y (2, ball, 1)")
end }

cases[#cases + 1] = { name = "ball render: on a y tie the ball draws in front of players", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  w.players[1].y = fx.from_int(112)
  w.ball.y = fx.from_int(112)
  local list = depth.build(w)
  T.ok(index_of(list, "player", 1) < index_of(list, "ball"), "ball after player on tie")
end }

cases[#cases + 1] = { name = "ball render: ball in the goal mouth is occluded by the frame", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  w.ball.x = fx.from_int(pitch.GOAL_L_X - 5)
  w.ball.y = fx.from_int(pitch.CENTER_Y)
  local list = depth.build(w)
  T.ok(index_of(list, "goal_net", "L") < index_of(list, "ball"))
  T.ok(index_of(list, "ball") < index_of(list, "goal_frame", "L"))
end }

cases[#cases + 1] = { name = "ball render: elevation lifts the sprite but not the ground shadow", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local cam = draw.presented_cam(w, 1)
  local b = w.ball
  b.px, b.py, b.pz = b.x, b.y, 0
  local x0, y0 = draw.ball_screen_pos(b, cam, 1)
  -- raise the ball: ground projection (shadow anchor) must not move
  b.z, b.pz = fx.from_int(20), fx.from_int(20)
  local x1, y1 = draw.ball_screen_pos(b, cam, 1)
  T.eq(x0, x1, "shadow x independent of elevation")
  T.eq(y0, y1, "shadow y independent of elevation")
  T.eq(draw.ball_elevation_px(b, 1), 20, "sprite elevation lifts")
end }

cases[#cases + 1] = { name = "ball render: rolling frame is a pure function of ground x", fn = function()
  local b = { owner = 0, z = 0, vz = 0, vx = fx.from_int(1), vy = 0, x = 0 }
  local f0 = ballart.frame(b, 0)
  b.x = fx.from_int(4) -- one frame step (4 px)
  local f1 = ballart.frame(b, 0)
  T.neq(f0, f1, "rolling advances the frame with travel")
  T.eq(ballart.frame(b, 999), f1, "rolling frame ignores the tick clock")
end }

cases[#cases + 1] = { name = "ball render: held / resting ball shows frame 0; flying spins on tick", fn = function()
  local held = { owner = 1, z = 0, vz = 0, vx = 0, vy = 0, x = fx.from_int(100) }
  T.eq(ballart.frame(held, 5), 0)
  local rest = { owner = 0, z = 0, vz = 0, vx = 0, vy = 0, x = fx.from_int(100) }
  T.eq(ballart.frame(rest, 5), 0)
  local fly = { owner = 0, z = fx.from_int(10), vz = fx.from_int(1), vx = 0, vy = 0, x = 0 }
  T.eq(ballart.frame(fly, 0), 0)
  T.eq(ballart.frame(fly, 4), 1)
end }

cases[#cases + 1] = { name = "ball render: pause freezes the flying-ball frame (stable presentation)", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local b = w.ball
  b.owner, b.z, b.vz = 0, fx.from_int(10), fx.from_int(1)
  local tick0 = w.tick
  local f0 = ballart.frame(b, tick0)
  -- paused presentation uses alpha 1 and a frozen tick
  T.eq(draw.effective_alpha(w, 0.3), 0.3)
  w.paused = true
  T.eq(draw.effective_alpha(w, 0.3), 1, "paused alpha is constant")
  T.eq(ballart.frame(b, tick0), f0, "frozen tick -> stable frame")
end }

cases[#cases + 1] = { name = "ball render: action pose overrides movement animation", fn = function()
  local p = { face = 0, state = 1, gait = 1, action = balldata.ACTION.SHOOT }
  local map = sprites.frame_for(p, 0)
  T.eq(map, sprites.POSES.side.shoot[1], "shoot pose overrides walk")
  p.action = balldata.ACTION.SLIDE
  T.eq(sprites.frame_for(p, 0), sprites.POSES.side.slide[1])
  p.action = balldata.ACTION.KICK
  T.eq(sprites.frame_for(p, 0), sprites.POSES.side.kick[1])
  p.action = balldata.ACTION.NONE
  T.eq(sprites.frame_for(p, 0), sprites.POSES.side.walk[1], "no action -> movement anim")
end }

cases[#cases + 1] = { name = "ball render: presentation helpers never mutate sim state", fn = function()
  local w = sim.new({ seed = 3, players = 2 })
  local tl = input.timeline(60, 2, {
    { tick = 1, player = 1, mask = input.mask({ "up" }) },
    { tick = 30, player = 1, mask = input.mask({ "right", "b" }) },
    { tick = 31, player = 1, mask = input.mask({ "right" }) },
  })
  for t = 1, 60 do sim.step(w, tl[t]) end
  local h0 = state.hash(w)
  -- exercise every pure presentation helper
  local cam = draw.presented_cam(w, 0.5)
  draw.ball_screen_pos(w.ball, cam, 0.5)
  draw.ball_elevation_px(w.ball, 0.5)
  ballart.frame(w.ball, w.tick)
  for _, p in ipairs(w.players) do
    draw.player_screen_pos(p, cam, 0.5)
    sprites.frame_for(p, w.tick)
  end
  depth.build(w)
  T.eq(state.hash(w), h0, "render helpers must not change the canonical hash")
end }

return cases
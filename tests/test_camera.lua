-- G2 camera tests: follow, dead zone, clamping, speed cap, jitter-free idle,
-- pause freeze, determinism, and the golden scrolling replay camera trace.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local camera = require("src.sim.camera")

local function run(ticks, mask, players)
  local w = sim.new({ seed = 7, players = players or 1 })
  for _ = 1, ticks do sim.step(w, { mask }) end
  return w
end

-- Golden camera offsets (fixed-point) for tests/replays/scroll.lua.
-- Regenerated for F-01 endpoint framing: the horizontal clamp is now derived
-- from projected goal-cage geometry (limits x0=23654, x1=107418) instead of the
-- unprojected world window (32768 / 98304), so the clamp-adjacent trace shifts.
-- Regenerated again for G3: the replay's traversals now use the double-tap dash
-- (the provisional walk is slower than the G2 placeholder) so the run still
-- crosses the pitch and reaches both endpoint clamps; vertical offsets reflect
-- the G3 lane-shift / vertical movement.
local SCROLL_CAM = {
  [1] = { 65536, 4608 },
  [100] = { 39635, 4608 },
  [260] = { 23654, -6400 },
  [300] = { 23654, -6400 },
  [450] = { 53659, 256 },
  [480] = { 53659, 256 },
  [700] = { 107418, 256 },
  [760] = { 107418, 256 },
}

return {
  { name = "camera: starts centred and inside the clamp window", fn = function()
    local c = camera.new()
    local L = camera.limits()
    T.eq(c.x, fx.from_int(pitch.CENTER_X))
    T.ok(c.x >= L.x0 and c.x <= L.x1)
    T.ok(c.y >= L.y0 and c.y <= L.y1)
  end },
  { name = "camera: idle player inside the dead zone never moves it", fn = function()
    local w = sim.new({ seed = 7, players = 1 })
    -- settle: player starts at centre => inside dead zone already
    local x0, y0 = w.cam.x, w.cam.y
    for _ = 1, 120 do sim.step(w, { 0 }) end
    T.eq(w.cam.x, x0)
    T.eq(w.cam.y, y0)
  end },
  { name = "camera: follows the player and caps scroll speed", fn = function()
    local w = sim.new({ seed = 7, players = 1 })
    local prev = w.cam.x
    local maxstep = 0
    -- G3 walk is slower than the G2 placeholder; run long enough to leave the
    -- dead zone so the camera actually follows.
    for _ = 1, 120 do
      sim.step(w, { input.mask({ "right" }) })
      local d = math.abs(w.cam.x - prev)
      if d > maxstep then maxstep = d end
      prev = w.cam.x
    end
    T.ok(maxstep <= fx.from_int(pitch.CAM_MAX_X), "scroll speed cap exceeded: " .. maxstep)
    T.ok(w.cam.x > fx.from_int(pitch.CENTER_X), "camera must follow rightward play")
  end },
  { name = "camera: clamps at the left framing limit and stays", fn = function()
    local w = run(500, input.mask({ "left" }))
    T.eq(w.cam.x, camera.limits().x0)
    T.eq(w.players[1].x, fx.from_int(pitch.PLAY_X0))
    local x = w.cam.x
    for _ = 1, 60 do sim.step(w, { input.mask({ "left" }) }) end
    T.eq(w.cam.x, x)
  end },
  { name = "camera: clamps at the right framing limit and stays", fn = function()
    local w = run(600, input.mask({ "right" }))
    T.eq(w.cam.x, camera.limits().x1)
    T.eq(w.players[1].x, fx.from_int(pitch.PLAY_X1))
    local x = w.cam.x
    for _ = 1, 60 do sim.step(w, { input.mask({ "right" }) }) end
    T.eq(w.cam.x, x)
  end },
  { name = "camera: vertical scroll clamps to runoff and near touchline", fn = function()
    local up = run(400, input.mask({ "up" }))
    T.eq(up.cam.y, camera.limits().y0)
    local down = run(400, input.mask({ "down" }))
    T.eq(down.cam.y, fx.from_int(pitch.WORLD_WID + pitch.RUNOFF_NEAR - pitch.VIEW_H))
  end },
  { name = "camera: never exposes outside the stadium window", fn = function()
    local L = camera.limits()
    for _, mask in ipairs({ 0, 1, 2, 4, 8, 3, 12, 9, 6 }) do
      local w = run(300, mask)
      T.ok(w.cam.x >= L.x0 and w.cam.x <= L.x1)
      T.ok(w.cam.y >= L.y0 and w.cam.y <= L.y1)
    end
  end },
  { name = "camera: goal cage stays on screen at both framing limits (F-01)", fn = function()
    local geom = require("src.sim.geom")
    local L = camera.limits()
    -- outermost cage world points (net back + lower panel + frame pad)
    local outer_l = pitch.GOAL_L_X - pitch.NET_DEPTH - pitch.GOAL_FRAME_PAD
    local outer_r = pitch.GOAL_R_X + pitch.NET_DEPTH + pitch.GOAL_FRAME_PAD
    -- at the deepest visible row (max horizontal scale) the cage must not clip
    local deep = fx.from_int(pitch.VIEW_H)
    local camL = { x = L.x0, y = fx.from_int(pitch.CENTER_Y - pitch.VIEW_H / 2) }
    local camR = { x = L.x1, y = camL.y }
    local sxL = geom.project(fx.from_int(outer_l), deep, camL)
    local sxR = geom.project(fx.from_int(outer_r), deep, camR)
    T.ok(geom.pixel(sxL) >= 0, "left cage clipped at left limit: " .. geom.pixel(sxL))
    T.ok(geom.pixel(sxR) <= pitch.VIEW_W, "right cage clipped at right limit: " .. geom.pixel(sxR))
    -- and the goal-line posts themselves are comfortably inside
    local postL = geom.project(fx.from_int(pitch.GOAL_L_X), deep, camL)
    local postR = geom.project(fx.from_int(pitch.GOAL_R_X), deep, camR)
    T.ok(geom.pixel(postL) > 0 and geom.pixel(postR) < pitch.VIEW_W)
  end },
  { name = "camera: near-boundary framing keeps player, shadow and touchline visible (F-06)", fn = function()
    local geom = require("src.sim.geom")
    local draw = require("src.render.draw")
    local sprites = require("src.render.sprites")
    -- drive the controlled player to the near playable boundary; the camera
    -- must settle at its bottom clamp (the worst-case framing)
    local w = run(400, input.mask({ "down" }))
    T.eq(w.players[1].y, fx.from_int(pitch.PLAY_Y1))
    T.eq(w.cam.y, camera.limits().y1)
    local cam = { x = w.cam.x, y = w.cam.y }
    local _, feet = draw.player_screen_pos(w.players[1], cam, 1)
    -- the whole sprite plus ground shadow stays above the HUD separator
    -- (the separator occupies rows VIEW_H-2..VIEW_H-1, the HUD starts at VIEW_H)
    T.ok(feet - sprites.H + draw.SPRITE_FEET_OFF >= 0, "sprite top clipped")
    T.ok(draw.player_bottom_row(feet) <= pitch.VIEW_H - 2,
      "player/shadow hidden behind HUD: bottom row " .. draw.player_bottom_row(feet))
    -- the near touchline itself is visible, with grass runoff below it
    local _, line_sy = geom.project(fx.from_int(pitch.CENTER_X), fx.from_int(pitch.PLAY_Y1), cam)
    local line = geom.pixel(line_sy)
    T.ok(line <= pitch.VIEW_H - 2, "near touchline hidden behind HUD: row " .. line)
    T.ok(pitch.VIEW_H - line >= pitch.RUNOFF_NEAR, "no grass runoff below the near touchline")
  end },
  { name = "camera: pause freezes the camera", fn = function()
    local w = sim.new({ seed = 7, players = 1 })
    for _ = 1, 40 do sim.step(w, { input.mask({ "right" }) }) end
    sim.step(w, { input.mask({ "start" }) })
    local x, y = w.cam.x, w.cam.y
    for _ = 1, 30 do sim.step(w, { input.mask({ "right" }) }) end
    T.eq(w.cam.x, x)
    T.eq(w.cam.y, y)
  end },
  { name = "camera: scrolling replay is deterministic across runs", fn = function()
    local sc = require("tests.replays.scroll")
    local function play()
      local w = sim.new({ seed = sc.seed, players = sc.players })
      local tl = input.timeline(sc.ticks, sc.players, sc.events)
      for t = 1, sc.ticks do sim.step(w, tl[t]) end
      return w
    end
    T.eq(state.hash(play()), state.hash(play()))
  end },
  { name = "camera: scrolling replay matches golden camera offsets", fn = function()
    local sc = require("tests.replays.scroll")
    local w = sim.new({ seed = sc.seed, players = sc.players })
    local tl = input.timeline(sc.ticks, sc.players, sc.events)
    for t = 1, sc.ticks do
      sim.step(w, tl[t])
      local g = SCROLL_CAM[t]
      if g then
        T.eq(w.cam.x, g[1], "cam.x at tick " .. t)
        T.eq(w.cam.y, g[2], "cam.y at tick " .. t)
      end
    end
  end },
  { name = "camera: idle at a clamp is jitter-free for 100 ticks", fn = function()
    local w = run(500, input.mask({ "left" }))
    local x, y = w.cam.x, w.cam.y
    for _ = 1, 100 do sim.step(w, { 0 }) end
    T.eq(w.cam.x, x)
    T.eq(w.cam.y, y)
  end },
}

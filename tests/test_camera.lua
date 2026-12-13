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
local SCROLL_CAM = {
  [1] = { 65536, 4608 },
  [100] = { 50859, 4608 },
  [260] = { 32768, 0 },
  [300] = { 32768, 0 },
  [450] = { 36000, 0 },
  [480] = { 36000, 0 },
  [700] = { 92320, 0 },
  [760] = { 97184, 0 },
}

return {
  { name = "camera: starts centred and inside the clamp window", fn = function()
    local c = camera.new()
    T.eq(c.x, fx.from_int(pitch.CENTER_X))
    T.ok(c.x >= fx.from_int(pitch.VIEW_W / 2) and c.x <= fx.from_int(pitch.WORLD_LEN - pitch.VIEW_W / 2))
    T.ok(c.y >= fx.from_int(-pitch.STAND_DEPTH) and c.y <= fx.from_int(pitch.WORLD_WID - pitch.VIEW_H))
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
    for _ = 1, 60 do
      sim.step(w, { input.mask({ "right" }) })
      local d = math.abs(w.cam.x - prev)
      if d > maxstep then maxstep = d end
      prev = w.cam.x
    end
    T.ok(maxstep <= fx.from_int(pitch.CAM_MAX_X), "scroll speed cap exceeded: " .. maxstep)
    T.ok(w.cam.x > fx.from_int(pitch.CENTER_X), "camera must follow rightward play")
  end },
  { name = "camera: clamps at the left world edge and stays", fn = function()
    local w = run(500, input.mask({ "left" }))
    T.eq(w.cam.x, fx.from_int(pitch.VIEW_W / 2))
    T.eq(w.players[1].x, fx.from_int(pitch.PLAY_X0))
    local x = w.cam.x
    for _ = 1, 60 do sim.step(w, { input.mask({ "left" }) }) end
    T.eq(w.cam.x, x)
  end },
  { name = "camera: clamps at the right world edge and stays", fn = function()
    local w = run(600, input.mask({ "right" }))
    T.eq(w.cam.x, fx.from_int(pitch.WORLD_LEN - pitch.VIEW_W / 2))
    T.eq(w.players[1].x, fx.from_int(pitch.PLAY_X1))
    local x = w.cam.x
    for _ = 1, 60 do sim.step(w, { input.mask({ "right" }) }) end
    T.eq(w.cam.x, x)
  end },
  { name = "camera: vertical scroll clamps to stands and near touchline", fn = function()
    local up = run(400, input.mask({ "up" }))
    T.eq(up.cam.y, fx.from_int(-pitch.STAND_DEPTH))
    local down = run(400, input.mask({ "down" }))
    T.eq(down.cam.y, fx.from_int(pitch.WORLD_WID - pitch.VIEW_H))
  end },
  { name = "camera: never exposes outside the stadium window", fn = function()
    for _, mask in ipairs({ 0, 1, 2, 4, 8, 3, 12, 9, 6 }) do
      local w = run(300, mask)
      T.ok(w.cam.x >= fx.from_int(pitch.VIEW_W / 2))
      T.ok(w.cam.x <= fx.from_int(pitch.WORLD_LEN - pitch.VIEW_W / 2))
      T.ok(w.cam.y >= fx.from_int(-pitch.STAND_DEPTH))
      T.ok(w.cam.y <= fx.from_int(pitch.WORLD_WID - pitch.VIEW_H))
    end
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

-- GOL4 entry point (LÖVE 11.5). G1: boot -> placeholder match scene.
-- The simulation is deterministic and headless-runnable; this file only
-- wires devices, the fixed 60 Hz accumulator (inside the match scene) and
-- rendering together. Physical press edges are routed to the match scene's
-- latch so sub-tick taps are never lost (F-03). Render/audio never feed back
-- into the sim.
--
-- CI smoke mode: `love . --smoke` runs the canonical src/smoke.lua scenario
-- for a fixed number of ticks (no wall-clock dependence), writes the
-- canonical state hash to $GOL4_SMOKE_OUT (or smoke_hash.txt) and quits 0.
-- The hash must equal the headless tools/replay.lua hash on every platform.

local screen = require("src.render.screen")
local draw = require("src.render.draw")
local audio = require("src.audio.audio")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")

local scenes = {
  boot = require("src.scenes.boot"),
  match = require("src.scenes.match"),
}

local current
local smoke

local function set_scene(name)
  current = scenes[name]
  if current.load then
    current.load()
  end
end

function love.load(args)
  screen.init()
  draw.init()
  audio.init()
  for _, a in ipairs(args or {}) do
    if a == "--smoke" then
      local sc = require("src.smoke")
      smoke = {
        scenario = sc,
        world = sim.new({ seed = sc.seed, players = sc.players }),
        tl = input.timeline(sc.ticks, sc.players, sc.events),
        t = 0,
      }
    end
  end
  set_scene("boot")
end

function love.update(dt)
  if smoke then
    -- Fixed ticks per frame: identical input timeline on every machine.
    for _ = 1, 10 do
      if smoke.t < smoke.scenario.ticks then
        smoke.t = smoke.t + 1
        sim.step(smoke.world, smoke.tl[smoke.t])
      end
    end
    if smoke.t >= smoke.scenario.ticks then
      local hash = state.hash(smoke.world)
      local path = os.getenv("GOL4_SMOKE_OUT") or "smoke_hash.txt"
      local f = assert(io.open(path, "wb"))
      f:write(hash .. "\n")
      f:close()
      print("GOL4_SMOKE_HASH=" .. hash)
      love.event.quit(0)
    end
    return
  end
  local next_scene = current.update(dt)
  if next_scene then
    set_scene(next_scene)
  end
end

function love.draw()
  screen.begin_frame()
  if smoke then
    draw.match(smoke.world, 1)
  else
    current.draw()
  end
  screen.end_frame()
end

function love.keypressed(key, _scancode, isrepeat)
  if isrepeat then
    return -- auto-repeat is not a new physical edge
  end
  if key == "f11" then
    love.window.setFullscreen(not love.window.getFullscreen())
  elseif key == "escape" then
    love.event.quit(0)
  elseif current.keypressed then
    current.keypressed(key)
  end
end

function love.gamepadpressed(js, button)
  if current.gamepadpressed then
    current.gamepadpressed(js, button)
  end
end
-- GOL4 entry point (LÖVE 11.5). G1: boot -> placeholder match scene.
-- The simulation is deterministic and headless-runnable; this file only
-- wires devices, the fixed 60 Hz accumulator (inside the match scene) and
-- rendering together. Physical press edges are routed to the match scene's
-- latch so sub-tick taps are never lost (F-03). Render/audio never feed back
-- into the sim.
--
-- CI smoke mode: `love . --smoke` runs the canonical G1 (src/smoke.lua) and
-- G4 (src/smoke_g4.lua) scenarios for a fixed number of ticks (no wall-clock
-- dependence) and writes each canonical state hash to $GOL4_SMOKE_OUT /
-- $GOL4_SMOKE_G4_OUT (or smoke_hash.txt / smoke_hash_g4.txt), then quits 0.
-- Each hash must equal the headless tools/replay.lua hash on every platform.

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
local shots
local gif

local function set_scene(name)
  current = scenes[name]
  if current.load then
    current.load()
  end
end

-- Smoke scenarios run sequentially; each writes its own canonical hash file.
-- The G1 scenario keeps the original env var / file name; the G4 runtime
-- smoke (ball actions + possession) adds a second, separately compared hash.
local function smoke_start(s, sc)
  s.scenario = sc
  s.world = sim.new({ seed = sc.seed, players = sc.players })
  s.tl = input.timeline(sc.ticks, sc.players, sc.events)
  s.t = 0
end

local function smoke_out_path(name)
  if name == "g4-smoke" then
    return os.getenv("GOL4_SMOKE_G4_OUT") or "smoke_hash_g4.txt"
  end
  return os.getenv("GOL4_SMOKE_OUT") or "smoke_hash.txt"
end

function love.load(args)
  screen.init()
  draw.init()
  audio.init()
  for _, a in ipairs(args or {}) do
    if a == "--smoke" then
      smoke = { list = { require("src.smoke"), require("src.smoke_g4") }, idx = 1 }
      smoke_start(smoke, smoke.list[1])
    elseif a == "--shots" then
      shots = { list = require("tools.shots"), idx = 1, phase = "setup" }
    elseif a == "--gif" then
      local sc = require("tools.gif")
      gif = {
        sc = sc,
        world = sim.new({ seed = sc.seed, players = sc.players }),
        tl = input.timeline(sc.ticks, sc.players, sc.events),
        t = 0, frame = 0, capture = false,
      }
    end
  end
  set_scene("boot")
end

-- G2 visual-evidence capture: run each screenshot scenario headlessly-fast
-- (fixed ticks, no wall clock), present it, and write a PNG. Render-only.
local function shots_update()
  local s = shots.list[shots.idx]
  if not s then
    love.event.quit(0)
    return
  end
  if shots.phase == "setup" then
    love.window.setMode(s.w, s.h, { resizable = true, highdpi = true })
    local np = s.players or 2
    shots.world = sim.new({ seed = 20261213, players = np })
    shots.tl = input.timeline(s.ticks, np, s.events)
    for t = 1, s.ticks do
      sim.step(shots.world, shots.tl[t])
    end
    shots.phase = "draw"
  elseif shots.phase == "next" then
    shots.idx = shots.idx + 1
    shots.phase = "setup"
  end
end

local function shots_capture()
  local s = shots.list[shots.idx]
  local dir = os.getenv("GOL4_SHOTS_OUT") or "build/shots"
  love.graphics.captureScreenshot(function(data)
    -- Write via plain io (LÖVE's filesystem is sandboxed to the save dir).
    local encoded = data:encode("png"):getString()
    local f = assert(io.open(dir .. "/" .. s.name .. ".png", "wb"))
    f:write(encoded)
    f:close()
    shots.phase = "next"
  end)
  shots.phase = "wait"
end

function love.update(dt)
  if gif then
    -- Step one sim tick per frame and flag a capture; deterministic, no wall clock.
    if gif.t < gif.sc.ticks then
      gif.t = gif.t + 1
      sim.step(gif.world, gif.tl[gif.t])
      if gif.t % (gif.sc.stride or 1) == 0 then
        gif.capture = true
      end
    else
      love.event.quit(0)
    end
    return
  end
  if shots then
    shots_update()
    return
  end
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
      local path = smoke_out_path(smoke.scenario.name)
      local f = assert(io.open(path, "wb"))
      f:write(hash .. "\n")
      f:close()
      print("GOL4_SMOKE_HASH=" .. hash .. " (" .. smoke.scenario.name .. ")")
      if smoke.idx < #smoke.list then
        smoke.idx = smoke.idx + 1
        smoke_start(smoke, smoke.list[smoke.idx])
      else
        love.event.quit(0)
      end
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
  if gif then
    draw.match(gif.world, 1)
    if gif.capture then
      gif.capture = false
      gif.frame = gif.frame + 1
      local dir = os.getenv("GOL4_GIF_OUT") or "build/gif"
      local f = assert(io.open(string.format("%s/frame_%04d.png", dir, gif.frame), "wb"))
      f:write(screen.capture_png())
      f:close()
    end
  elseif shots then
    if shots.world then
      draw.match(shots.world, 1)
    end
  elseif smoke then
    draw.match(smoke.world, 1)
  else
    current.draw()
  end
  screen.end_frame()
  if shots and shots.phase == "draw" then
    shots_capture()
  end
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
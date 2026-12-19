-- GOL4 entry point (LÖVE 11.5). G1: boot -> match setup -> match scene.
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
  setup = require("src.scenes.setup"),
  match = require("src.scenes.match"),
}

local current
local smoke
local shots
local gif
local g5shots
local g5gif
local tacklegif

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
  s.world = sim.from_scenario(sc)
  s.tl = input.timeline(sc.ticks, sc.players, sc.events)
  s.t = 0
end

local function smoke_out_path(name)
  if name == "g4-smoke" then
    return os.getenv("GOL4_SMOKE_G4_OUT") or "smoke_hash_g4.txt"
  elseif name == "g5-smoke" then
    return os.getenv("GOL4_SMOKE_G5_OUT") or "smoke_hash_g5.txt"
  end
  return os.getenv("GOL4_SMOKE_OUT") or "smoke_hash.txt"
end

function love.load(args)
  screen.init()
  draw.init()
  audio.init()
  for _, a in ipairs(args or {}) do
    if a == "--smoke" then
      smoke = { list = { require("src.smoke"), require("src.smoke_g4"), require("src.smoke_g5") }, idx = 1 }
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
    elseif a == "--g5shots" then
      g5shots = { list = require("tools.g5_shots"), idx = 1, phase = "setup" }
    elseif a == "--g5gif" then
      local sc = require("tools.gif_g5")
      g5gif = {
        sc = sc,
        world = sim.from_scenario(sc),
        tl = input.timeline(sc.ticks, sc.players, sc.events),
        t = 0, frame = 0, capture = false,
      }
    elseif a == "--tacklegif" then
      -- F-07 tackling evidence: two segments (miss, then steal) captured into
      -- one frame sequence; each scenario trims its own capture window.
      tacklegif = {
        list = { require("tools.gif_tackle_whiff"), require("tools.gif_tackle") },
        idx = 1, frame = 0,
      }
      local sc = tacklegif.list[1]
      tacklegif.sc = sc
      tacklegif.world = sim.from_scenario(sc)
      tacklegif.tl = input.timeline(sc.ticks, sc.players, sc.events)
      tacklegif.t = 0
      tacklegif.capture = false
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

-- G5 match evidence capture: build a MATCH world, run to the capture tick, present.
local function g5shots_update()
  local s = g5shots.list[g5shots.idx]
  if not s then
    love.event.quit(0)
    return
  end
  if g5shots.phase == "setup" then
    love.window.setMode(s.w, s.h, { resizable = true, highdpi = true })
    g5shots.world = sim.new({ match = true, seed = s.seed, controllers = 1 })
    local tl = input.timeline(s.ticks, 1, s.events)
    for t = 1, s.ticks do
      sim.step(g5shots.world, tl[t])
    end
    g5shots.phase = "draw"
  elseif g5shots.phase == "next" then
    g5shots.idx = g5shots.idx + 1
    g5shots.phase = "setup"
  end
end

local function g5shots_capture()
  -- Synchronous canvas readback (robust under xvfb; no async callback). Called
  -- from love.draw right after the match is presented into the canvas.
  local s = g5shots.list[g5shots.idx]
  local dir = os.getenv("GOL4_SHOTS_OUT") or "build/shots"
  local f = assert(io.open(dir .. "/" .. s.name .. ".png", "wb"))
  f:write(screen.capture_png())
  f:close()
  g5shots.phase = "next"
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
  if g5gif then
    if g5gif.t < g5gif.sc.ticks then
      g5gif.t = g5gif.t + 1
      sim.step(g5gif.world, g5gif.tl[g5gif.t])
      if g5gif.t % (g5gif.sc.stride or 1) == 0 then
        g5gif.capture = true
      end
    else
      love.event.quit(0)
    end
    return
  end
  if tacklegif then
    if tacklegif.t < tacklegif.sc.ticks then
      tacklegif.t = tacklegif.t + 1
      sim.step(tacklegif.world, tacklegif.tl[tacklegif.t])
      local t = tacklegif.t
      if t >= (tacklegif.sc.capture_from or 1) and t <= (tacklegif.sc.capture_to or tacklegif.sc.ticks)
          and t % (tacklegif.sc.stride or 1) == 0 then
        tacklegif.capture = true
      end
    elseif tacklegif.idx < #tacklegif.list then
      tacklegif.idx = tacklegif.idx + 1
      local sc = tacklegif.list[tacklegif.idx]
      tacklegif.sc = sc
      tacklegif.world = sim.from_scenario(sc)
      tacklegif.tl = input.timeline(sc.ticks, sc.players, sc.events)
      tacklegif.t = 0
    else
      love.event.quit(0)
    end
    return
  end
  if shots then
    shots_update()
    return
  end
  if g5shots then
    g5shots_update()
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
  elseif g5gif then
    draw.match(g5gif.world, 1)
    if g5gif.capture then
      g5gif.capture = false
      g5gif.frame = g5gif.frame + 1
      local dir = os.getenv("GOL4_GIF_OUT") or "build/gif_g5"
      local f = assert(io.open(string.format("%s/frame_%04d.png", dir, g5gif.frame), "wb"))
      f:write(screen.capture_png())
      f:close()
    end
  elseif tacklegif then
    draw.match(tacklegif.world, 1)
    if tacklegif.capture then
      tacklegif.capture = false
      tacklegif.frame = tacklegif.frame + 1
      local dir = os.getenv("GOL4_GIF_OUT") or "build/gif_tackle"
      local f = assert(io.open(string.format("%s/frame_%04d.png", dir, tacklegif.frame), "wb"))
      f:write(screen.capture_png())
      f:close()
    end
  elseif shots then
    if shots.world then
      draw.match(shots.world, 1)
    end
  elseif g5shots then
    if g5shots.world then
      draw.match(g5shots.world, 1)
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
  if g5shots and g5shots.phase == "draw" then
    g5shots_capture()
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
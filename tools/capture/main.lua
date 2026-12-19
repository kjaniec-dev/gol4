-- GOL4 native evidence capture (tools only; never part of the game).
--
--   xvfb-run -a love tools/capture <out_dir> <seed> <windows> [ticks] [profile] [control]
--
-- Drives the REAL interactive match scene (src.scenes.match): the scripted
-- player (tools/lib/pilot.lua) decides a controller mask from the scene's world
-- each tick, the mask is presented as held keys through a love.keyboard.isDown
-- stub (and press edges through scene.keypressed), so input flows through the
-- production device mapping -> edge latch -> deterministic sim -> renderer.
-- One sim tick per update. Frames inside the tick windows ("a-b,c-d", stride 2)
-- are written as PNGs; the final canonical state hash is printed so it can be
-- compared with a headless run of the same policy (tools/rescue_moments.lua).
local src = love.filesystem.getSource()
local root = src:gsub("/tools/capture/?$", "")
package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path

local screen = require("src.render.screen")
local draw = require("src.render.draw")
local audio = require("src.audio.audio")
local state = require("src.sim.state")
local input = require("src.sim.input")
local mapping = require("src.input.mapping")
local P = require("tools.lib.pilot")

-- Headless runs must never sit on LÖVE's error screen: print and exit 1.
function love.errorhandler(msg)
  print("capture error: " .. tostring(msg) .. "\n" .. debug.traceback())
  os.exit(1)
end

local held = {}
love.keyboard.isDown = function(...)
  for _, k in ipairs({ ... }) do
    if held[k] then return true end
  end
  return false
end

local C = {}

function love.load(args)
  C.out = args[1] or (root .. "/build/capture")
  local seed = tonumber(args[2] or "20261214")
  C.windows = {}
  for a, b in (args[3] or "1-300"):gmatch("(%d+)-(%d+)") do
    C.windows[#C.windows + 1] = { tonumber(a), tonumber(b) }
  end
  C.max_ticks = tonumber(args[4] or "0")
  if C.max_ticks == 0 then C.max_ticks = C.windows[#C.windows][2] end
  os.execute("mkdir -p '" .. C.out .. "'")
  screen.init()
  draw.init()
  audio.init()
  C.scene = require("src.scenes.match")
  -- FAST + AUTO by default: the rescue evidence stays reproducible.
  local sel = require("src.scenes.setup").selection
  sel.profile, sel.control = args[5] or "fast", args[6] or "auto"
  C.scene.load()
  if seed ~= 20261214 then C.scene.reseed(seed) end
  C.ap = P.new_pilot()
  C.prev = 0
  C.frame = 0
  C.t = 0
end

local function in_window(tick)
  for _, win in ipairs(C.windows) do
    if tick >= win[1] and tick <= win[2] and (tick - win[1]) % 2 == 0 then return true end
  end
  return false
end

local function step_once()
  local w = C.scene.world()
  local m = P.pilot(C.ap, w)
  for _, name in ipairs(input.BUTTONS) do
    local key = mapping.KEYBOARD_P1[name]
    local on = input.has(m, name)
    if on and not input.has(C.prev, name) then C.scene.keypressed(key) end
    held[key] = on
  end
  C.prev = m
  C.scene.update(1 / 60)
  C.t = C.t + 1
end

function love.update()
  -- fast-forward ticks outside capture windows (up to 600 per frame)
  local n = 0
  repeat
    step_once()
    n = n + 1
  until C.t >= C.max_ticks or in_window(C.scene.world().tick) or n >= 600
end

function love.draw()
  screen.begin_frame()
  C.scene.draw_at(1)
  screen.end_frame()
  local tick = C.scene.world().tick
  if in_window(tick) then
    C.frame = C.frame + 1
    local f = assert(io.open(string.format("%s/frame_%05d.png", C.out, C.frame), "wb"))
    f:write(screen.capture_png())
    f:close()
  end
  if C.t >= C.max_ticks then
    local w = C.scene.world()
    print(string.format("capture done: %d frames, tick %d, score %d-%d, hash %s",
      C.frame, w.tick, w.match.score[1], w.match.score[2], state.hash(w)))
    love.event.quit(0)
  end
end

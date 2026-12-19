-- Match setup (G5 slow-arcade spike): pick the gameplay profile and control mode,
-- then start. Shown after boot, from FULL TIME (B) and from PAUSE (B), so the
-- profiles can be compared without restarting LÖVE. The selection persists for
-- the session and is read by src/scenes/match.lua. Keyboard and gamepad.
local input = require("src.sim.input")
local mapping = require("src.input.mapping")
local latch = require("src.input.latch")
local profiles = require("src.data.profiles")
local draw = require("src.render.draw")

local setup = {}

setup.selection = { profile = profiles.DEFAULT, control = "auto" }
setup.ROWS = { "profile", "control", "start" }

local row = 1
local prev = 0
local edges

function setup.load()
  row = 1
  edges = latch.new(1)
  prev = mapping.sample(mapping.love_devices())[1] -- a held button is not a new press
end

local function cycle(order, cur, dir)
  for i, v in ipairs(order) do
    if v == cur then return order[(i - 1 + dir) % #order + 1] end
  end
  return order[1]
end

local function change(dir)
  local sel = setup.selection
  if setup.ROWS[row] == "profile" then
    sel.profile = cycle(profiles.ORDER, sel.profile, dir)
  elseif setup.ROWS[row] == "control" then
    sel.control = cycle(profiles.CONTROL_ORDER, sel.control, dir)
  end
end

function setup.row()
  return setup.ROWS[row]
end

function setup.update()
  local mask = latch.consume(edges, { mapping.sample(mapping.love_devices())[1] })[1]
  local next_scene
  for _, ev in ipairs(input.edges(prev, mask)) do
    if ev.edge == "pressed" then
      if ev.button == "up" then row = (row - 2) % #setup.ROWS + 1
      elseif ev.button == "down" then row = row % #setup.ROWS + 1
      elseif ev.button == "left" then change(-1)
      elseif ev.button == "right" then change(1)
      elseif ev.button == "start" then next_scene = "match"
      elseif ev.button == "a" then
        if setup.ROWS[row] == "start" then next_scene = "match" else row = row + 1 end
      end
    end
  end
  prev = mask
  return next_scene
end

function setup.draw()
  draw.setup(setup.selection, setup.ROWS[row])
end

function setup.keypressed(key)
  for _, name in ipairs(input.BUTTONS) do
    if mapping.KEYBOARD_P1[name] == key then latch.press(edges, 1, name) end
  end
end

function setup.gamepadpressed(js, button)
  if mapping.player_slot(js) ~= 1 then return end
  for _, pair in ipairs(mapping.GAMEPAD_BUTTONS) do
    if pair.pad == button then latch.press(edges, 1, pair.logical) end
  end
end

return setup

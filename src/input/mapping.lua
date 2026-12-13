-- Device -> logical input mapping (keyboard + gamepad, up to 4 players).
-- Lives OUTSIDE the simulation: the sim only ever sees ordered bitmask
-- snapshots. Player 1 = keyboard OR gamepad 1; players 2-4 = gamepads 2-4.
--
-- Keyboard (P1): arrows = D-pad, Z = A, X = B, Enter = START,
-- Right Shift = SELECT. Gamepad: standard LÖVE gamepad buttons + left stick.
-- Full remapping / 4-player keyboard setups are G18 scope.

local input = require("src.sim.input")

local mapping = {}

mapping.KEYBOARD_P1 = {
  up = "up", down = "down", left = "left", right = "right",
  a = "z", b = "x", start = "return", select = "rshift",
}

-- Ordered pad-button -> logical-button pairs (iteration is deterministic).
mapping.GAMEPAD_BUTTONS = {
  { pad = "dpup", logical = "up" },
  { pad = "dpdown", logical = "down" },
  { pad = "dpleft", logical = "left" },
  { pad = "dpright", logical = "right" },
  { pad = "a", logical = "a" },
  { pad = "b", logical = "b" },
  { pad = "start", logical = "start" },
  { pad = "back", logical = "select" },
}

mapping.AXIS_THRESHOLD = 0.5

local function set_bit(mask, name)
  if input.has(mask, name) then
    return mask
  end
  return mask + input.BIT[name]
end

-- devices: { isKeyDown(key) -> bool,
--            joysticks() -> array of { isGamepadDown(b), getAxis(a) } }
-- The abstraction keeps this module testable headless (see tests).
function mapping.sample(devices)
  local masks = { 0, 0, 0, 0 }

  for _, name in ipairs(input.BUTTONS) do -- canonical order
    local key = mapping.KEYBOARD_P1[name]
    if key and devices.isKeyDown(key) then
      masks[1] = set_bit(masks[1], name)
    end
  end

  local joys = devices.joysticks()
  for j = 1, math.min(#joys, input.MAX_PLAYERS) do
    local js = joys[j]
    for _, pair in ipairs(mapping.GAMEPAD_BUTTONS) do
      if js.isGamepadDown(pair.pad) then
        masks[j] = set_bit(masks[j], pair.logical)
      end
    end
    local lx, ly = js.getAxis("leftx"), js.getAxis("lefty")
    if lx >= mapping.AXIS_THRESHOLD then masks[j] = set_bit(masks[j], "right") end
    if lx <= -mapping.AXIS_THRESHOLD then masks[j] = set_bit(masks[j], "left") end
    if ly >= mapping.AXIS_THRESHOLD then masks[j] = set_bit(masks[j], "down") end
    if ly <= -mapping.AXIS_THRESHOLD then masks[j] = set_bit(masks[j], "up") end
  end

  return masks
end

-- Player slot (1..4) for a connected gamepad joystick, or nil if it is not
-- among the active gamepads. Used to route physical gamepad edge events.
function mapping.player_slot(js)
  local slot = 0
  for _, other in ipairs(love.joystick.getJoysticks()) do
    if other:isGamepad() then
      slot = slot + 1
      if other == js then
        return slot
      end
    end
  end
  return nil
end

-- LÖVE device adapter (only called from the runtime, never from the sim).
function mapping.love_devices()
  return {
    isKeyDown = function(key)
      return love.keyboard.isDown(key)
    end,
    joysticks = function()
      local out = {}
      for _, js in ipairs(love.joystick.getJoysticks()) do
        if js:isGamepad() then
          out[#out + 1] = {
            isGamepadDown = function(b) return js:isGamepadDown(b) end,
            getAxis = function(a) return js:getGamepadAxis(a) end,
          }
        end
      end
      return out
    end,
  }
end

return mapping
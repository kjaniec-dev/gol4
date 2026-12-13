-- Device mapping tests: keyboard/gamepad -> logical masks for up to 4
-- players. Uses stub devices so the mapping is testable headless.
local T = require("tests.lib")
local mapping = require("src.input.mapping")
local input = require("src.sim.input")

local function devices(keys, pads)
  keys = keys or {}
  pads = pads or {}
  local keyset = {}
  for _, k in ipairs(keys) do keyset[k] = true end
  return {
    isKeyDown = function(k) return keyset[k] == true end,
    joysticks = function() return pads end,
  }
end

local function pad(buttons, axes)
  buttons = buttons or {}
  axes = axes or {}
  local bset = {}
  for _, b in ipairs(buttons) do bset[b] = true end
  return {
    isGamepadDown = function(b) return bset[b] == true end,
    getAxis = function(a) return axes[a] or 0 end,
  }
end

return {
  { name = "mapping: no devices yields four zero masks", fn = function()
    T.table_eq(mapping.sample(devices()), { 0, 0, 0, 0 })
  end },
  { name = "mapping: keyboard controls player 1 only", fn = function()
    local m = mapping.sample(devices({ "right", "z", "return" }))
    T.eq(m[1], input.mask({ "right", "a", "start" }))
    T.eq(m[2], 0)
    T.eq(m[3], 0)
    T.eq(m[4], 0)
  end },
  { name = "mapping: full keyboard layout", fn = function()
    local m = mapping.sample(devices({ "up", "down", "left", "right", "z", "x", "return", "rshift" }))
    T.eq(m[1], 255)
  end },
  { name = "mapping: gamepad 1 merges with keyboard for player 1", fn = function()
    local m = mapping.sample(devices({ "z" }, { pad({ "dpright", "b" }) }))
    T.eq(m[1], input.mask({ "right", "a", "b" }))
  end },
  { name = "mapping: gamepads 2-4 map to players 2-4", fn = function()
    local m = mapping.sample(devices({}, {
      pad({}), pad({ "dpleft", "a" }), pad({ "dpup" }), pad({ "start", "back" }),
    }))
    T.eq(m[1], 0)
    T.eq(m[2], input.mask({ "left", "a" }))
    T.eq(m[3], input.mask({ "up" }))
    T.eq(m[4], input.mask({ "start", "select" }))
  end },
  { name = "mapping: fifth gamepad is ignored (4-player cap)", fn = function()
    local m = mapping.sample(devices({}, {
      pad({}), pad({}), pad({}), pad({}), pad({ "a" }),
    }))
    T.table_eq(m, { 0, 0, 0, 0 })
  end },
  { name = "mapping: analog stick respects threshold", fn = function()
    local m = mapping.sample(devices({}, { pad({}, { leftx = 0.49, lefty = -0.49 }) }))
    T.eq(m[1], 0)
    m = mapping.sample(devices({}, { pad({}, { leftx = 0.5, lefty = -0.9 }) }))
    T.eq(m[1], input.mask({ "right", "up" }))
    m = mapping.sample(devices({}, { pad({}, { leftx = -1 }) }))
    T.eq(m[1], input.mask({ "left" }))
  end },
  { name = "mapping: dpad and stick union without double bits", fn = function()
    local m = mapping.sample(devices({}, { pad({ "dpright" }, { leftx = 1 }) }))
    T.eq(m[1], input.mask({ "right" }))
  end },
  { name = "mapping: sampling is deterministic", fn = function()
    local d = devices({ "up", "x" }, { pad({ "dpdown" }), pad({ "a", "b" }) })
    T.table_eq(mapping.sample(d), mapping.sample(d))
  end },
}
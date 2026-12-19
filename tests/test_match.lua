-- F-03 wiring tests: the match scene and main.lua event routing must feed
-- physical edges into the latch so sub-tick presses reach the simulation.
-- Uses a minimal love stub (engine unavailable headless); cleaned up after
-- every case so the render-independence tests still see a love-free env.
local T = require("tests.lib")
local input = require("src.sim.input")

local function make_stub(joysticks)
  local down = {}
  local stub = {
    keyboard = { isDown = function(k) return down[k] == true end },
    joystick = { getJoysticks = function() return joysticks or {} end },
    graphics = {
      setDefaultFilter = function() end,
      newCanvas = function() return { setFilter = function() end } end,
      newFont = function() return {} end,
      setCanvas = function() end,
      clear = function() end,
      setColor = function() end,
      points = function() end,
      rectangle = function() end,
      line = function() end,
      ellipse = function() end,
      draw = function() end,
      setLineWidth = function() end,
      setLineStyle = function() end,
      print = function() end,
      printf = function() end,
      newImage = function() return { setFilter = function() end } end,
    },
    image = {
      newImageData = function()
        return { setPixel = function() end }
      end,
    },
    event = { quit = function() end },
  }
  return stub, down
end

local function make_pad(buttons)
  local bset = {}
  for _, b in ipairs(buttons or {}) do bset[b] = true end
  return {
    isGamepad = function() return true end,
    isGamepadDown = function(_, b) return bset[b] == true end,
    getGamepadAxis = function() return 0 end,
  }
end

local function fresh_match(stub)
  package.loaded["src.scenes.match"] = nil
  package.loaded.love = stub
  _G.love = stub
  local match = require("src.scenes.match")
  match.load()
  return match
end

local function cleanup()
  package.loaded.love = nil
  _G.love = nil
  package.loaded["src.scenes.match"] = nil
  package.loaded["main"] = nil
end

local function guarded(fn)
  local ok, err = pcall(fn)
  cleanup()
  if not ok then error(err, 2) end
end

return {
  { name = "match: sub-tick keyboard tap reaches the sim (REGRESSION F-03)", fn = function()
    guarded(function()
      local stub, down = make_stub()
      local match = fresh_match(stub)
      down["z"] = true
      match.keypressed("z")
      down["z"] = false -- released before any poll: old code lost this
      match.update(1 / 60)
      T.table_eq(match.world().last_events,
        { { player = 1, button = "a", edge = "pressed" } })
      match.update(1 / 60)
      T.table_eq(match.world().last_events,
        { { player = 1, button = "a", edge = "released" } })
    end)
  end },
  { name = "match: held key across multiple ticks per frame edges once", fn = function()
    guarded(function()
      local stub, down = make_stub()
      local match = fresh_match(stub)
      down["right"] = true
      match.update(1 / 60)
      T.table_eq(match.world().last_events,
        { { player = 1, button = "right", edge = "pressed" } })
      match.update(2 / 60) -- two more ticks in one frame
      T.eq(match.world().tick, 3)
      T.table_eq(match.world().last_events, {})
    end)
  end },
  { name = "match: simultaneous A+B tap preserved", fn = function()
    guarded(function()
      local stub, down = make_stub()
      local match = fresh_match(stub)
      down["z"], down["x"] = true, true
      match.keypressed("z")
      match.keypressed("x")
      down["z"], down["x"] = false, false
      match.update(1 / 60)
      T.table_eq(match.world().last_events, {
        { player = 1, button = "a", edge = "pressed" },
        { player = 1, button = "b", edge = "pressed" },
      })
    end)
  end },
  { name = "match: gamepad press routes to the right player slot", fn = function()
    guarded(function()
      local pad1, pad2 = make_pad(), make_pad()
      local stub = make_stub({ pad1, pad2 })
      local match = fresh_match(stub)
      -- G5: one controller drives the controlled entity; pad 1 = controller 1.
      T.eq(match.world().controllers, 1)
      match.gamepadpressed(pad1, "b")
      match.update(1 / 60)
      T.table_eq(match.world().last_events,
        { { player = 1, button = "b", edge = "pressed" } })
      match.update(1 / 60)
      T.table_eq(match.world().last_events,
        { { player = 1, button = "b", edge = "released" } })
    end)
  end },
  { name = "match: gamepad beyond player count is ignored", fn = function()
    guarded(function()
      local pad1 = make_pad()
      local stub = make_stub({ pad1 })
      local match = fresh_match(stub)
      T.eq(match.world().controllers, 1)
      local stray = make_pad() -- not in the connected list
      match.gamepadpressed(stray, "a")
      match.update(1 / 60)
      T.table_eq(match.world().last_events, {})
      -- a second connected pad is slot 2, beyond the single G5 controller
      local pad2 = make_pad()
      local stub2 = make_stub({ pad1, pad2 })
      local match2 = fresh_match(stub2)
      match2.gamepadpressed(pad2, "a")
      match2.update(1 / 60)
      T.table_eq(match2.world().last_events, {})
    end)
  end },
  { name = "match: unmapped keys do not latch", fn = function()
    guarded(function()
      local stub = make_stub()
      local match = fresh_match(stub)
      match.keypressed("f11")
      match.keypressed("q")
      match.update(1 / 60)
      T.table_eq(match.world().last_events, {})
    end)
  end },
  { name = "match: main.lua routes edges and filters key repeats", fn = function()
    guarded(function()
      local stub, down = make_stub()
      package.loaded["src.scenes.match"] = nil
      package.loaded["main"] = nil
      package.loaded.love = stub
      _G.love = stub
      require("main")
      stub.load({})
      stub.update(1.1) -- boot splash -> match setup
      down["return"] = true
      stub.keypressed("return", "return", false)
      stub.update(1 / 60) -- START on the setup screen -> match scene
      local match = require("src.scenes.match")
      stub.update(1 / 60)
      T.ok(not match.world().paused, "the START that began the match does not pause it")
      down["return"] = false
      stub.update(1 / 60)
      down["z"] = true
      stub.keypressed("z", "z", false)
      down["z"] = false
      stub.update(1 / 60)
      T.table_eq(match.world().last_events,
        { { player = 1, button = "a", edge = "pressed" } })
      -- auto-repeat while held must not create extra edges
      down["z"] = true -- key physically held again
      stub.keypressed("z", "z", true)
      stub.update(1 / 60)
      T.table_eq(match.world().last_events, {})
      T.ok(input.has(match.world().players[1].mask, "a"))
    end)
  end },
}
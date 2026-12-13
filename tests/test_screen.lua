-- F-01 regression suite: presentation geometry must be computed in physical
-- pixels and converted to LÖVE drawing units (points) via the DPI scale.
-- Pure layout math is tested directly; canvas creation / draw wiring is
-- tested against a minimal love stub (the engine is unavailable headless).
local T = require("tests.lib")

local W, H = 256, 240

local function with_love(stub, fn)
  package.loaded.love = stub
  _G.love = stub -- engine code references the global `love`
  package.loaded["src.render.screen"] = nil
  local ok, err = pcall(fn)
  package.loaded.love = nil
  _G.love = nil
  package.loaded["src.render.screen"] = nil
  if not ok then error(err, 2) end
end

local function graphics_stub(dpi, pw, ph)
  local calls = { canvases = {}, draws = {} }
  local stub = {
    graphics = {
      setDefaultFilter = function() end,
      newCanvas = function(w, h, settings)
        calls.canvases[#calls.canvases + 1] = { w = w, h = h, settings = settings }
        return { setFilter = function() end }
      end,
      setCanvas = function(c) calls.current_canvas = c end,
      clear = function() end,
      setColor = function() end,
      getPixelDimensions = function() return pw, ph end,
      getDPIScale = function() return dpi end,
      draw = function(_, x, y, _, sx, sy)
        calls.draws[#calls.draws + 1] = { x = x, y = y, sx = sx, sy = sy }
      end,
    },
  }
  return stub, calls
end

local function layout(pw, ph, dpi)
  local screen = require("src.render.screen")
  return screen.compute_layout(pw, ph, dpi, W, H)
end

return {
  { name = "screen: dpi 1 exact 3x window", fn = function()
    local l = layout(768, 720, 1)
    T.eq(l.scale, 3); T.eq(l.ox, 0); T.eq(l.oy, 0)
    T.eq(l.draw_x, 0); T.eq(l.draw_y, 0); T.eq(l.draw_scale, 3)
  end },
  { name = "screen: dpi 2 Retina keeps integer PHYSICAL scale", fn = function()
    local l = layout(1536, 1440, 2) -- 768x720 points on Retina
    T.eq(l.scale, 6)                -- physical pixels: 6x
    T.eq(l.draw_scale, 3)           -- drawing units: 3x
    T.eq(l.draw_x, 0); T.eq(l.draw_y, 0)
  end },
  { name = "screen: dpi 2 letterbox offsets convert to points", fn = function()
    local l = layout(1600, 1500, 2)
    T.eq(l.scale, 6)
    T.eq(l.ox, 32); T.eq(l.oy, 30)      -- physical centering
    T.eq(l.draw_x, 16); T.eq(l.draw_y, 15)
    T.eq(l.draw_scale, 3)
  end },
  { name = "screen: dpi 1 odd window dimensions", fn = function()
    local l = layout(800, 650, 1)
    T.eq(l.scale, 2)                    -- height-limited: floor(650/240)=2
    T.eq(l.ox, 144); T.eq(l.oy, 85)
    T.eq(l.draw_x, 144); T.eq(l.draw_y, 85)
  end },
  { name = "screen: dpi 2 odd physical dimensions", fn = function()
    local l = layout(1537, 1441, 2)
    T.eq(l.scale, 6)
    T.eq(l.ox, 0); T.eq(l.oy, 0)
    T.eq(l.draw_scale, 3)
  end },
  { name = "screen: fractional dpi (Windows 125%) stays integer in pixels", fn = function()
    local l = layout(1000, 750, 1.25)   -- 800x600 points
    T.eq(l.scale, 3)
    T.eq(l.ox, 116); T.eq(l.oy, 15)
    T.near(l.draw_x, 92.8, 1e-9)
    T.near(l.draw_y, 12, 1e-9)
    T.near(l.draw_scale, 2.4, 1e-9)
    T.near(l.draw_scale * 1.25, l.scale, 1e-9)
  end },
  { name = "screen: undersized window clamps scale to 1 (documented crop)", fn = function()
    local l = layout(100, 100, 1)
    T.eq(l.scale, 1)
    T.eq(l.ox, -78); T.eq(l.oy, -70)
  end },
  { name = "screen: aspect ratio preserved (uniform scale)", fn = function()
    local l = layout(1000, 500, 1)
    T.eq(l.scale, 2)                    -- min(floor(1000/256)=3, floor(500/240)=2)
    T.eq(l.draw_scale, 2)
  end },
  { name = "screen: fullscreen-class dimensions", fn = function()
    local l = layout(3840, 2160, 1)
    T.eq(l.scale, 9)
    T.eq(l.ox, 768); T.eq(l.oy, 0)
  end },
  { name = "screen: physical scale invariant across sizes and dpi factors", fn = function()
    for _, dpi in ipairs({ 1, 1.25, 1.5, 2, 3 }) do
      for pw = 200, 2200, 137 do
        for ph = 200, 1600, 173 do
          local l = layout(pw, ph, dpi)
          T.eq(l.scale, math.floor(l.scale))
          T.ok(l.scale >= 1)
          T.near(l.draw_scale * dpi, l.scale, 1e-9)
          T.near(l.draw_x * dpi, l.ox, 1e-9)
          T.near(l.draw_y * dpi, l.oy, 1e-9)
          -- centered letterbox: remainder split evenly (floor)
          T.eq(l.ox, math.floor((pw - W * l.scale) / 2))
          T.eq(l.oy, math.floor((ph - H * l.scale) / 2))
        end
      end
    end
  end },
  { name = "screen: canvas is created 256x240 with dpiscale 1", fn = function()
    local stub, calls = graphics_stub(2, 1536, 1440)
    with_love(stub, function()
      local screen = require("src.render.screen")
      screen.init()
      T.eq(#calls.canvases, 1)
      T.eq(calls.canvases[1].w, 256)
      T.eq(calls.canvases[1].h, 240)
      T.ok(calls.canvases[1].settings, "canvas settings must be passed")
      T.eq(calls.canvases[1].settings.dpiscale, 1)
    end)
  end },
  { name = "screen: end_frame draws in DPI-converted coordinates", fn = function()
    local stub, calls = graphics_stub(2, 1600, 1500)
    with_love(stub, function()
      local screen = require("src.render.screen")
      screen.init()
      screen.begin_frame()
      screen.end_frame()
      T.eq(#calls.draws, 1)
      local d = calls.draws[1]
      T.eq(d.x, 16); T.eq(d.y, 15)
      T.eq(d.sx, 3); T.eq(d.sy, 3)
      -- canvas reset after presentation (nil = back to window)
      T.eq(calls.current_canvas, nil)
    end)
  end },
  { name = "screen: dpi 1 wiring draws physical coordinates unchanged", fn = function()
    local stub, calls = graphics_stub(1, 800, 650)
    with_love(stub, function()
      local screen = require("src.render.screen")
      screen.init()
      screen.begin_frame()
      screen.end_frame()
      local d = calls.draws[1]
      T.eq(d.x, 144); T.eq(d.y, 85); T.eq(d.sx, 2); T.eq(d.sy, 2)
    end)
  end },
  { name = "screen: conf enables highdpi and targets LOVE 11.5", fn = function()
    local stub = {}
    with_love(stub, function()
      dofile("conf.lua")
      local t = { window = {} }
      stub.conf(t)
      T.eq(t.window.highdpi, true)
      T.eq(t.version, "11.5")
      T.eq(t.window.resizable, true)
    end)
  end },
}
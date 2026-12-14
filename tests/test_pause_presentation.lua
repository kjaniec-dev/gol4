-- F-03 regression: pause presentation stability. While paused during active
-- scrolling, the rendered camera and player positions must be completely
-- stationary across render updates (changing interpolation alpha). Pure /
-- headless: exercises the render-side presentation helpers, not LÖVE drawing.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local draw = require("src.render.draw")

-- a world mid-scroll: camera and player have distinct px/x (interpolation active).
-- G3 walk is slower than the G2 placeholder, so run long enough to leave the
-- camera dead zone and be genuinely scrolling when paused.
local function scrolling_world()
  local w = sim.new({ seed = 7, players = 1 })
  for _ = 1, 120 do sim.step(w, { input.mask({ "right" }) }) end
  return w
end

local ALPHAS = { 0, 0.25, 0.5, 0.75, 1 }

return {
  { name = "pause: effective alpha is constant (1) while paused", fn = function()
    local w = scrolling_world()
    sim.step(w, { input.mask({ "start" }) }) -- pause mid-scroll
    T.ok(w.paused)
    for _, a in ipairs(ALPHAS) do T.eq(draw.effective_alpha(w, a), 1) end
  end },
  { name = "pause: presented camera stationary across render alphas", fn = function()
    local w = scrolling_world()
    sim.step(w, { input.mask({ "start" }) })
    local ref = draw.presented_cam(w, 0)
    for _, a in ipairs(ALPHAS) do
      local c = draw.presented_cam(w, a)
      T.eq(c.x, ref.x, "cam.x drift at alpha " .. a)
      T.eq(c.y, ref.y, "cam.y drift at alpha " .. a)
    end
  end },
  { name = "pause: presented player stationary across render alphas", fn = function()
    local w = scrolling_world()
    sim.step(w, { input.mask({ "start" }) })
    local cam = draw.presented_cam(w, 0)
    local p = w.players[1]
    -- draw.match feeds the effective (pause-stable) alpha to the player draw
    local rx, ry = draw.player_screen_pos(p, cam, draw.effective_alpha(w, 0))
    for _, a in ipairs(ALPHAS) do
      local x, y = draw.player_screen_pos(p, cam, draw.effective_alpha(w, a))
      T.eq(x, rx, "player x drift at alpha " .. a)
      T.eq(y, ry, "player y drift at alpha " .. a)
    end
  end },
  { name = "pause: repeated render updates do not move presentation", fn = function()
    local w = scrolling_world()
    sim.step(w, { input.mask({ "start" }) })
    -- simulate several render frames with a cycling alpha while paused ticks run
    local cam0 = draw.presented_cam(w, 0)
    local p = w.players[1]
    local x0, y0 = draw.player_screen_pos(p, cam0, draw.effective_alpha(w, 0))
    for frame = 1, 12 do
      sim.step(w, { input.mask({ "right" }) }) -- paused: sim frozen
      local a = (frame % 4) / 4
      local cam = draw.presented_cam(w, a)
      T.eq(cam.x, cam0.x)
      T.eq(cam.y, cam0.y)
      local x, y = draw.player_screen_pos(p, cam, draw.effective_alpha(w, a))
      T.eq(x, x0)
      T.eq(y, y0)
    end
  end },
  { name = "pause: unpaused presentation still interpolates with alpha", fn = function()
    local w = scrolling_world()
    T.ok(not w.paused)
    local c0 = draw.presented_cam(w, 0)
    local c1 = draw.presented_cam(w, 1)
    T.ok(c0.x ~= c1.x, "active scrolling must interpolate between px and x")
  end },
}
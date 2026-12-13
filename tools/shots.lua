-- G2 screenshot scenarios (render-side evidence). Shared by `love . --shots`
-- (main.lua) which renders each scenario and writes a PNG to $GOL4_SHOTS_OUT
-- (default build/shots). Each entry: window size, sim ticks, input events.
-- The camera reaches its position by actually running the deterministic sim.
local input = require("src.sim.input")

local RIGHT = input.mask({ "right" })
local LEFT = input.mask({ "left" })
local UP = input.mask({ "up" })
local DOWN = input.mask({ "down" })

-- hold a direction from tick 1 to the end of the scenario
local function run_dir(mask, ticks)
  return {
    { tick = 1, player = 1, mask = mask },
    { tick = ticks, player = 1, mask = 0 },
  }
end

return {
  { name = "left_goal", w = 768, h = 720, ticks = 300, events = run_dir(LEFT, 300) },
  { name = "midfield", w = 768, h = 720, ticks = 1, events = {} },
  { name = "right_goal", w = 768, h = 720, ticks = 300, events = run_dir(RIGHT, 300) },
  { name = "scroll_a", w = 768, h = 720, ticks = 120, events = run_dir(RIGHT, 120) },
  { name = "scroll_b", w = 768, h = 720, ticks = 160, events = run_dir(RIGHT, 160) },
  { name = "scroll_c", w = 768, h = 720, ticks = 200, events = run_dir(RIGHT, 200) },
  { name = "window_2x", w = 512, h = 480, ticks = 1, events = {} },
  { name = "window_letterbox", w = 1024, h = 768, ticks = 160, events = run_dir(RIGHT, 160) },
  { name = "window_wide", w = 1280, h = 720, ticks = 1, events = {} },
  -- far touchline: vertical scroll up exposes the grass runoff (default, faithful)
  { name = "far_touchline", w = 768, h = 720, ticks = 200, events = run_dir(UP, 200) },
  -- near touchline: vertical scroll down to the near boundary
  { name = "near_touchline", w = 768, h = 720, ticks = 200, events = run_dir(DOWN, 200) },
  -- pause during active horizontal scrolling (F-03 presentation stability)
  { name = "pause_scroll", w = 768, h = 720, ticks = 120, events = {
    { tick = 1, player = 1, mask = RIGHT },
    { tick = 100, player = 1, mask = input.mask({ "right", "start" }) },
    { tick = 101, player = 1, mask = RIGHT },
    { tick = 120, player = 1, mask = 0 },
  } },
}

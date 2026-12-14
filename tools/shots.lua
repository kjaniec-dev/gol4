-- Screenshot scenarios (render-side evidence). Shared by `love . --shots`
-- (main.lua) which renders each scenario and writes a PNG to $GOL4_SHOTS_OUT
-- (default build/shots). Each entry: window size, sim ticks, input events.
-- The camera/player reach their pose by actually running the deterministic sim.
-- G2 framing scenarios are retained (dash traversals so they still reach the
-- goals with the slower provisional walk) plus G3 movement/jump and G4 ball
-- evidence.
local input = require("src.sim.input")

local RIGHT = input.mask({ "right" })
local LEFT = input.mask({ "left" })
local UP = input.mask({ "up" })
local DOWN = input.mask({ "down" })
local A = input.mask({ "a" })
local B = input.mask({ "b" })
local AB = input.mask({ "a", "b" })

-- hold a direction from tick 1 through the capture tick (active movement)
local function run_dir(mask)
  return { { tick = 1, player = 1, mask = mask } }
end

-- double-tap a direction into dash, then hold through the capture tick
local function dash_dir(mask)
  return {
    { tick = 1, player = 1, mask = mask },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = mask },
  }
end

-- triple-tap into hustle, then hold through the capture tick
local function hustle_dir(mask)
  return {
    { tick = 1, player = 1, mask = mask },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = mask },
    { tick = 7, player = 1, mask = 0 },
    { tick = 9, player = 1, mask = mask },
  }
end

-- directional jump (hold dir + A+B at tick 1), capture at the given tick
local function jump_dir(dir, ticks)
  return {
    { tick = 1, player = 1, mask = input.mask({}) + dir + AB },
    { tick = 2, player = 1, mask = dir },
    { tick = ticks, player = 1, mask = 0 },
  }
end

return {
  -- G2 framing preserved (dash to reach the goals)
  { name = "left_goal", w = 768, h = 720, ticks = 220, events = dash_dir(LEFT, 220) },
  { name = "midfield", w = 768, h = 720, ticks = 1, events = {} },
  { name = "right_goal", w = 768, h = 720, ticks = 220, events = dash_dir(RIGHT, 220) },
  { name = "far_touchline", w = 768, h = 720, ticks = 220, events = dash_dir(UP, 220) },
  { name = "near_touchline", w = 768, h = 720, ticks = 220, events = dash_dir(DOWN, 220) },
  -- G3 movement
  { name = "walk_right", w = 768, h = 720, ticks = 60, events = run_dir(RIGHT, 60) },
  { name = "sprint_right", w = 768, h = 720, ticks = 60, events = dash_dir(RIGHT, 60) },
  { name = "hustle_right", w = 768, h = 720, ticks = 60, events = hustle_dir(RIGHT, 60) },
  { name = "walk_diagonal", w = 768, h = 720, ticks = 60, events = run_dir(RIGHT + DOWN, 60) },
  { name = "walk_up", w = 768, h = 720, ticks = 60, events = run_dir(UP, 60) },
  -- G3 jump: apex (tick 12) and landing crouch (tick 24)
  { name = "jump_apex", w = 768, h = 720, ticks = 12, events = jump_dir(RIGHT, 12) },
  { name = "jump_landing", w = 768, h = 720, ticks = 24, events = jump_dir(RIGHT, 24) },
  { name = "jump_up_apex", w = 768, h = 720, ticks = 12, events = {
    { tick = 1, player = 1, mask = AB }, { tick = 2, player = 1, mask = 0 },
  } },
  -- pause during active dashing scroll (F-03 presentation stability)
  { name = "pause_scroll", w = 768, h = 720, ticks = 60, events = {
    { tick = 1, player = 1, mask = RIGHT },
    { tick = 3, player = 1, mask = 0 },
    { tick = 5, player = 1, mask = RIGHT },
    { tick = 40, player = 1, mask = input.mask({ "right", "start" }) },
    { tick = 41, player = 1, mask = RIGHT },
    { tick = 60, player = 1, mask = 0 },
  } },
  -- window / integer-scale presentation
  { name = "window_2x", w = 512, h = 480, ticks = 1, events = {} },
  { name = "window_letterbox", w = 1024, h = 768, ticks = 60, events = dash_dir(RIGHT, 60) },
  { name = "window_wide", w = 1280, h = 720, ticks = 1, events = {} },

  -- G4 ball physics & dribbling (original art; sim-driven poses). The ball
  -- starts 24 px above centre; P1 walks up to acquire it (~tick 22).
  { name = "ball_rest", w = 768, h = 720, players = 1, ticks = 1, events = {} },
  { name = "dribble_walk", w = 768, h = 720, players = 1, ticks = 60, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = RIGHT } } },
  { name = "dribble_dash", w = 768, h = 720, players = 1, ticks = 80, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = 0 },
    { tick = 45, player = 1, mask = RIGHT }, { tick = 47, player = 1, mask = 0 },
    { tick = 49, player = 1, mask = RIGHT } } },
  { name = "dribble_hustle", w = 768, h = 720, players = 1, ticks = 85, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = 0 },
    { tick = 45, player = 1, mask = RIGHT }, { tick = 47, player = 1, mask = 0 },
    { tick = 49, player = 1, mask = RIGHT }, { tick = 51, player = 1, mask = 0 },
    { tick = 53, player = 1, mask = RIGHT } } },
  -- F-01 evidence: sustained DIAGONAL hustle dribble keeps possession (the
  -- lead target is Euclidean, inside the control radius on every axis pair).
  { name = "dribble_diagonal", w = 768, h = 720, players = 1, ticks = 85, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = 0 },
    { tick = 45, player = 1, mask = RIGHT + DOWN }, { tick = 47, player = 1, mask = 0 },
    { tick = 49, player = 1, mask = RIGHT + DOWN }, { tick = 51, player = 1, mask = 0 },
    { tick = 53, player = 1, mask = RIGHT + DOWN } } },
  { name = "pass", w = 768, h = 720, players = 1, ticks = 46, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = RIGHT },
    { tick = 40, player = 1, mask = RIGHT + A }, { tick = 41, player = 1, mask = RIGHT } } },
  { name = "shot_flight", w = 768, h = 720, players = 1, ticks = 49, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = RIGHT },
    { tick = 40, player = 1, mask = RIGHT + B }, { tick = 41, player = 1, mask = RIGHT } } },
  -- float then step away so the ball bounces freely; capture at the first rebound apex
  { name = "ball_bounce", w = 768, h = 720, players = 1, ticks = 77, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = 0 },
    { tick = 50, player = 1, mask = AB }, { tick = 51, player = 1, mask = LEFT } } },
  { name = "float_apex", w = 768, h = 720, players = 1, ticks = 62, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = 0 },
    { tick = 50, player = 1, mask = AB }, { tick = 51, player = 1, mask = 0 } } },
  { name = "heel_lift", w = 768, h = 720, players = 1, ticks = 58, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = 0 },
    { tick = 50, player = 1, mask = LEFT + AB }, { tick = 51, player = 1, mask = LEFT } } },
  { name = "jump_ball_apex", w = 768, h = 720, players = 1, ticks = 62, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = 0 },
    { tick = 50, player = 1, mask = UP + AB }, { tick = 51, player = 1, mask = UP } } },
  -- 2-player possession transfer: P1 passes to idle P2, who receives it
  { name = "transfer_p2", w = 768, h = 720, players = 2, ticks = 92, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = DOWN },
    { tick = 70, player = 1, mask = RIGHT },
    { tick = 80, player = 1, mask = RIGHT + A }, { tick = 81, player = 1, mask = RIGHT } } },
  -- minimal slide-tackle steal: P1 steals the ball back from P2 (slide pose)
  { name = "tackle_slide", w = 768, h = 720, players = 2, ticks = 146, events = {
    { tick = 1, player = 1, mask = UP }, { tick = 30, player = 1, mask = DOWN },
    { tick = 70, player = 1, mask = RIGHT },
    { tick = 80, player = 1, mask = RIGHT + A }, { tick = 81, player = 1, mask = RIGHT },
    { tick = 125, player = 1, mask = 0 },
    { tick = 140, player = 1, mask = A }, { tick = 141, player = 1, mask = 0 } } },
}

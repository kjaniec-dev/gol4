-- GOL4 match gameplay profiles (G5 slow-arcade spike).
--
-- A profile is a flat table of tuning constants (`world.tune`) read by the ONE
-- match engine: same controls, assets and rules, different tempo. Evidence class
-- of every value: DESIGN (product choices for enjoyment, not parity).
--
--   FAST      the G5 rescue gameplay, unchanged: src/data/feel.lua plus the
--             src/data/match.lua AI constants, every new behaviour switched off.
--   BALANCED  between the two.
--   CLASSIC   slow, readable, time to think. The default on the setup screen.
--
-- sim.new{match=true} without a profile means FAST, so the committed replays and
-- the rescue regressions keep pinning the rescue gameplay. Training has no tune.
--
-- Tables are flattened (no metatables) so a world can be deep-copied by tools,
-- and must never be mutated by the simulation.

local fx = require("src.sim.fixed")
local feel = require("src.data.feel")
local md = require("src.data.match")
local balldata = require("src.data.ball")

local profiles = {}

profiles.ORDER = { "classic", "balanced", "fast" }
profiles.DEFAULT = "classic"                          -- setup screen default
profiles.CODE = { fast = 0, balanced = 1, classic = 2 } -- canonical codes
profiles.LABEL = { fast = "FAST", balanced = "BALANCED", classic = "CLASSIC" }

-- Control modes (orthogonal to the profile).
profiles.CONTROL = { auto = 0, captain = 1 }          -- canonical codes
profiles.CONTROL_ORDER = { "auto", "captain" }
profiles.CONTROL_LABEL = { auto = "AUTO", captain = "CAPTAIN" }

local r = fx.from_ratio

-- FAST: rescue values. The keys below feel.* are engine hooks added by this
-- spike; their values here are the "off" setting that reproduces the rescue.
local fast = {}
for k, v in pairs(feel) do fast[k] = v end
fast.AI_DECIDE_TICKS = md.AI_DECIDE_TICKS
fast.AI_SETTLE_TICKS = md.AI_SETTLE_TICKS
fast.AI_TACKLE_COOLDOWN = md.AI_TACKLE_COOLDOWN
fast.AI_CHASE_RADIUS = md.AI_CHASE_RADIUS
fast.AI_SPRINT = feel.SPRINT_SPEED -- AI sprint speed
fast.AI_REACT = 0          -- ticks before the AI reacts to a turnover / a pass
fast.CONTAIN_GAP = 0       -- px a defender stands off between tackle attempts (0 = always closes in)
fast.GOAL_SIDE = 0         -- px a defender already beaten by the carrier counts as further away
fast.DANGER = 0            -- px from its goal where a defence stops standing off
fast.BURST_TICKS = 0       -- ticks a burst lasts before it drops to a sprint (0 = unlimited)
fast.INTERCEPT_RADIUS = balldata.PICKUP_RADIUS -- px an opponent reaches into a live pass
fast.SMART_AIM = false     -- neutral shots pick the post whose line passes furthest from the keeper
fast.ACTION_BUFFER = 0     -- ticks an early A/B press waits for the incoming pass
fast.TAP_SLOP = false      -- second sprint tap may be one octant off
fast.STRICT_CONTROL = false -- never auto-switch while a direction is held
fast.CAM_EASE = 1          -- camera closes 1/N of the overflow per tick
fast.CAM_BALL = false      -- frame the controlled player AND the ball

local function derive(over)
  local t = {}
  for k, v in pairs(fast) do t[k] = v end
  for k, v in pairs(over) do
    assert(fast[k] ~= nil, "unknown tuning key: " .. k)
    t[k] = v
  end
  return t
end

local classic = derive({
  -- Movement: ~30% slower jog; the sprint is a real step up and outruns the AI.
  JOG_SPEED = r(13, 16),     -- 0.8125
  SPRINT_SPEED = r(21, 16),  -- 1.3125
  BURST_SPEED = r(7, 4), BURST_TICKS = 45, -- 1.75, a short kick of pace
  AI_SPRINT = r(9, 8),       -- 1.125
  ACCEL = r(5, 16), FRICTION = r(5, 16),
  TAP_WINDOW = 22, TAP_SLOP = true,
  TOUCH_PERIOD = { 18, 14, 11 },
  -- Passing / receiving.
  ARRIVE_SPEED = r(2, 1), PASS_SPEED_MIN = r(9, 4), PASS_SPEED_MAX = r(17, 4),
  LEAD_DIV = 2, LEAD_MAX = 50,
  RECEIVE_PICKUP = 15, INTERCEPT_RADIUS = 7, KICK_GRACE = 8, PASS_TIMEOUT = 200,
  ACTION_BUFFER = 24,
  -- Shooting: harder and closer to the post, while everyone else is slower.
  SMART_AIM = true, GK_REACT = 4,
  SHOT_SPEED = r(11, 2), SHOT_SPEED_RUN = r(6, 1), SHOT_POST_IN = 6,
  -- AI: one defender closes down, stands off, then commits.
  AI_DECIDE_TICKS = 14, AI_REACT = 24, AI_SETTLE_TICKS = 54, AI_SHOOT = 106,
  AI_TACKLE_COOLDOWN = 70, CONTAIN_GAP = 30, GOAL_SIDE = 60, DANGER = 150,
  -- Control + camera.
  STRICT_CONTROL = true, SWITCH_COOLDOWN = 60,
  CAM_EASE = 8, CAM_MAX_X = 5, CAM_LOOKAHEAD = 16, CAM_BALL = true,
})

local balanced = derive({
  JOG_SPEED = r(31, 32),     -- 0.969
  SPRINT_SPEED = r(47, 32),  -- 1.469
  BURST_SPEED = r(15, 8), BURST_TICKS = 70, -- 1.875
  AI_SPRINT = r(5, 4),       -- 1.25
  ACCEL = r(3, 8), FRICTION = r(3, 8),
  TAP_WINDOW = 18, TAP_SLOP = true,
  TOUCH_PERIOD = { 16, 12, 10 },
  ARRIVE_SPEED = r(19, 8), PASS_SPEED_MIN = r(21, 8), PASS_SPEED_MAX = r(37, 8),
  LEAD_MAX = 45,
  RECEIVE_PICKUP = 14, INTERCEPT_RADIUS = 8, KICK_GRACE = 7, PASS_TIMEOUT = 175,
  ACTION_BUFFER = 18,
  SMART_AIM = true, GK_REACT = 5,
  SHOT_SPEED = r(21, 4), SHOT_SPEED_RUN = r(23, 4), SHOT_POST_IN = 6,
  AI_DECIDE_TICKS = 13, AI_REACT = 18, AI_SETTLE_TICKS = 44, AI_SHOOT = 118,
  AI_TACKLE_COOLDOWN = 54, CONTAIN_GAP = 24, GOAL_SIDE = 60, DANGER = 150,
  STRICT_CONTROL = true, SWITCH_COOLDOWN = 45,
  CAM_EASE = 5, CAM_MAX_X = 6, CAM_LOOKAHEAD = 20, CAM_BALL = true,
})

profiles.TUNE = { fast = fast, balanced = balanced, classic = classic }

function profiles.get(name)
  local t = profiles.TUNE[name]
  assert(t, "unknown gameplay profile: " .. tostring(name))
  return t
end

return profiles

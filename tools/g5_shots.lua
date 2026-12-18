-- G5 match evidence screenshots (render-side). Shared by `love . --g5shots`
-- (main.lua) which builds each MATCH world, runs the deterministic sim to the
-- capture tick, presents it and writes a PNG to $GOL4_SHOTS_OUT. Render-only.
local input = require("src.sim.input")
local R = input.mask({ "right" })
local RB = input.mask({ "right", "b" })
local D = input.mask({ "down" })
local DA = input.mask({ "down", "a" })

local function hustle_shot(shoot)
  return {
    { tick = 61, player = 1, mask = R },
    { tick = 63, player = 1, mask = 0 },
    { tick = 65, player = 1, mask = R },
    { tick = 67, player = 1, mask = 0 },
    { tick = 69, player = 1, mask = R },
    { tick = shoot, player = 1, mask = RB },
    { tick = shoot + 1, player = 1, mask = R },
  }
end

return {
  -- kickoff setup: both 6-player rosters in their own halves
  { name = "g5_kickoff", w = 768, h = 720, seed = 1, ticks = 30, events = {} },
  -- active gameplay: human hustle-dribbling, AI shaping up
  { name = "g5_play", w = 768, h = 720, seed = 1, ticks = 110,
    events = {
      { tick = 61, player = 1, mask = R },
      { tick = 63, player = 1, mask = 0 },
      { tick = 65, player = 1, mask = R },
      { tick = 67, player = 1, mask = 0 },
      { tick = 69, player = 1, mask = R },
    } },
  -- passing: ball rolled out toward a teammate / touchline
  { name = "g5_pass", w = 768, h = 720, seed = 1, ticks = 80,
    events = { { tick = 61, player = 1, mask = DA }, { tick = 62, player = 1, mask = D } } },
  -- shooting: shot in flight toward the right goal
  { name = "g5_shot", w = 768, h = 720, seed = 1, ticks = 158, events = hustle_shot(152) },
  -- goalkeeper save: keeper has caught the ball (idle match, seed 4)
  { name = "g5_save", w = 768, h = 720, seed = 4, ticks = 876, events = {} },
  -- goal + updated score: GOAL! presentation (human goal, seed 1)
  { name = "g5_goal", w = 768, h = 720, seed = 1, ticks = 160, events = hustle_shot(152) },
  -- updated score visible in the centre panel after the celebration
  { name = "g5_score", w = 768, h = 720, seed = 1, ticks = 285, events = hustle_shot(152) },
  -- half-time presentation (idle match)
  { name = "g5_halftime", w = 768, h = 720, seed = 1, ticks = 7850, events = {} },
  -- full-time result + rematch prompt (idle match)
  { name = "g5_fulltime", w = 768, h = 720, seed = 1, ticks = 18400, events = {} },
}

-- Canonical G5 runtime smoke scenario, shared by the headless replay tool
-- (tools/replay.lua, `make smoke`) and the LÖVE smoke mode (main.lua --smoke).
-- Both must produce the identical canonical state hash: the render-independence
-- / cross-platform determinism gate for the match systems.
--
-- Representative G5 coverage in one deterministic timeline: kickoff setup ->
-- live play, a hustle dribble, a HUMAN shot and goal, the goal celebration ->
-- conceding-team kickoff, and the match clock / phase machine. (AI scoring,
-- set pieces and full-match termination are covered by the dedicated replays
-- and the multi-seed soak in tests/test_match.lua.)
local input = require("src.sim.input")
local R = input.mask({ "right" })
local RB = input.mask({ "right", "b" })
return {
  name = "g5-smoke",
  match = true,
  seed = 1,
  players = 1,
  ticks = 300,
  events = {
    { tick = 61, player = 1, mask = R },
    { tick = 63, player = 1, mask = 0 },
    { tick = 65, player = 1, mask = R },
    { tick = 67, player = 1, mask = 0 },
    { tick = 69, player = 1, mask = R },
    { tick = 152, player = 1, mask = RB },
    { tick = 153, player = 1, mask = R },
    { tick = 212, player = 1, mask = 0 },
  },
}

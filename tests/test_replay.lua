-- Deterministic replay regression tests: seed + ordered input timeline ->
-- golden canonical state hash. Primary regression gate per AGENTS.md.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local expected = require("tests.replays.expected")

local function play(scenario)
  local w = sim.from_scenario(scenario)
  local tl = input.timeline(scenario.ticks, scenario.players, scenario.events)
  for t = 1, scenario.ticks do
    sim.step(w, tl[t])
  end
  return w
end

local scenarios = {
  require("src.smoke"),
  require("src.smoke_g4"),
  require("tests.replays.four_player"),
  require("tests.replays.scroll"),
  require("tests.replays.movement"),
  require("tests.replays.jump"),
  require("tests.replays.ball_physics"),
  require("tests.replays.dribbling"),
  require("tests.replays.possession_transfer"),
  require("tests.replays.g5_kickoff"),
  require("tests.replays.g5_human_goal"),
  require("tests.replays.g5_ai_goal"),
  require("tests.replays.g5_setpieces"),
  require("tests.replays.g5_fullmatch"),
  require("tests.replays.tackling"),
  require("src.smoke_g5"),
}

local cases = {}
for _, sc in ipairs(scenarios) do
  cases[#cases + 1] = {
    name = "replay: " .. sc.name .. " is deterministic across runs",
    fn = function()
      T.eq(state.hash(play(sc)), state.hash(play(sc)))
    end,
  }
  cases[#cases + 1] = {
    name = "replay: " .. sc.name .. " matches golden hash",
    fn = function()
      T.eq(state.hash(play(sc)), expected[sc.name])
    end,
  }
end

cases[#cases + 1] = {
  name = "replay: event list order does not change the outcome",
  fn = function()
    local sc = scenarios[2]
    local reversed = {}
    for i = #sc.events, 1, -1 do
      reversed[#reversed + 1] = sc.events[i]
    end
    -- same-tick events keep their relative order when reversed as a block;
    -- canonical ordering inside sim.step must make the result identical
    local a = play(sc)
    local w = sim.new({ seed = sc.seed, players = sc.players })
    local tl = input.timeline(sc.ticks, sc.players, reversed)
    for t = 1, sc.ticks do
      sim.step(w, tl[t])
    end
    T.eq(state.hash(a), state.hash(w))
  end,
}

return cases
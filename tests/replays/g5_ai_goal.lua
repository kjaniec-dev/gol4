-- G5 AI-scoring replay: an IDLE human team faces the minimal AI. The computer
-- (the Harbor Hawks, team 2) wins the ball, dribbles and scores. Demonstrates AI scoring
-- capability + match lifecycle. Asserted in tests/test_match_play.lua (score[2] >= 1).
-- F-08: the fairer AI pace (contextual gait + acquisition grace + tackle cooldown)
-- builds up slightly slower, so seed 4's first goal moved from ~tick 536 to ~941;
-- the window is extended 700 -> 1000 ticks to capture it. The AI remains fully
-- competent vs an idle human (5-19 goals/match across seeds; tools/match_sim.lua).
return {
  name = "g5-ai-goal",
  match = true,
  seed = 4,
  players = 1,
  ticks = 1000,
  events = {},
}

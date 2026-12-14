-- G5 AI-scoring replay: an IDLE human team faces the minimal AI. The computer
-- (Korea, team 2) wins the ball, dribbles and scores (first goal ~tick 536 for
-- seed 4). Demonstrates AI scoring capability + match lifecycle. Asserted in
-- tests/test_match.lua (score[2] >= 1).
return {
  name = "g5-ai-goal",
  match = true,
  seed = 4,
  players = 1,
  ticks = 700,
  events = {},
}

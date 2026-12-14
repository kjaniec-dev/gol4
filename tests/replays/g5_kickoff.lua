-- G5 kickoff replay: a match world boots into the kickoff setup (both 6-player
-- rosters placed in their own halves), the countdown elapses and live play begins.
-- Idle human (controller 1). Asserts the kickoff -> play transition and that both
-- teams are present. See tests/test_match.lua.
return {
  name = "g5-kickoff",
  match = true,
  seed = 1,
  players = 1,
  ticks = 70,
  events = {},
}

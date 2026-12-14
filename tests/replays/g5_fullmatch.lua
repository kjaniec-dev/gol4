-- G5 full-match replay: an idle-human match played to FULL TIME (both halves +
-- stoppage). The primary termination / no-softlock regression: the match must
-- reach phase FULLTIME with a valid result. Asserted in tests/test_match.lua.
return {
  name = "g5-fullmatch",
  match = true,
  seed = 3,
  players = 1,
  ticks = 17000,
  events = {},
}

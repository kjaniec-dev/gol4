-- G5 full-match replay: an idle-human match played to FULL TIME (both halves +
-- stoppage). The primary termination / no-softlock regression: the match must
-- reach phase FULLTIME with a valid result. Asserted in tests/test_match_play.lua.
-- Bound 20000 ticks: a half can run 7200 + 1800 (capped stoppage) = 9000 ticks,
-- so a full match is at most 2*9000 + 180 (half-time) = 18180 ticks. The G5
-- review remediation (F-06 accurate targeting) lets the AI score more vs an idle
-- human, so seed 3 now reaches the stoppage cap in both halves (18180 ticks);
-- 20000 leaves headroom. FULLTIME is frozen, so extra ticks are stable.
return {
  name = "g5-fullmatch",
  match = true,
  seed = 3,
  players = 1,
  ticks = 20000,
  events = {},
}

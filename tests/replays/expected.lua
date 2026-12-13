-- Golden canonical state hashes for committed replay scenarios.
-- Calibrated once on Linux/LuaJIT; every platform's CI must reproduce them
-- exactly (cross-platform determinism gate). If a change legitimately alters
-- sim behavior, update these in the same PR with an explanation.
--
-- G2 (2026-12-13): hashes regenerated because the sim legitimately changed:
-- pitch-centre start positions, pitch playable bounds, and the scrolling
-- camera added to canonical state (serialization format v2). The G1 scenarios
-- themselves are unchanged; only the world they run in grew.
--   g1-smoke:       4cdd790a (G1) -> 8267f5ce (G2)
--   g1-four-player: 159e5179 (G1) -> 3c01d2b9 (G2)
--
-- G2 review remediation (F-01): the camera horizontal clamp is now derived from
-- projected goal-cage geometry so goals are not clipped at the endpoints. This
-- legitimately changes the scrolling camera trace, so g2-scroll is regenerated.
-- g1-smoke / g1-four-player never reach a clamp and are UNCHANGED.
--   g2-scroll:      921a6ce0 (G2) -> 70d1abed (G2 remediation)
--
-- G3 (2026-12-13): hashes regenerated because the sim legitimately changed:
-- the G2 placeholder D-pad motion is replaced by the G3 movement system
-- (walk/dash/hustle, accel/decel, run-rank speeds, A+B jump on a Z axis) and the
-- canonical serialization grew to v3 (movement fields). All three scenarios use
-- the same seeds/inputs except g2-scroll, whose long traversals now use the G3
-- double-tap dash so the replay still crosses the pitch and reaches both endpoint
-- clamps (the provisional walk is slower than the G2 placeholder). These are
-- intentional movement + canonical-state changes, not regressions.
--   g1-smoke:       8267f5ce (G2) -> 7fdde483 (G3)
--   g1-four-player: 3c01d2b9 (G2) -> 6c279857 (G3)
--   g2-scroll:      70d1abed (G2) -> c197a026 (G3)
-- New G3 golden replays (movement system + jump trajectory):
--   g3-movement:    3466405b (walk/dash/hustle/diagonal/lane-shift/turn, 2 players)
--   g3-jump:        a5ee77c8 (directional/dashing/straight jumps + landing recovery)
return {
  ["g1-smoke"] = "7fdde483",
  ["g1-four-player"] = "6c279857",
  ["g2-scroll"] = "c197a026",
  ["g3-movement"] = "3466405b",
  ["g3-jump"] = "a5ee77c8",
}

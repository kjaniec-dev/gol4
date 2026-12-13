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
return {
  ["g1-smoke"] = "8267f5ce",
  ["g1-four-player"] = "3c01d2b9",
  ["g2-scroll"] = "921a6ce0",
}

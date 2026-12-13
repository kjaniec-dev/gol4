-- Golden canonical state hashes for committed replay scenarios.
-- Calibrated once on Linux/LuaJIT; every platform's CI must reproduce them
-- exactly (cross-platform determinism gate). If a change legitimately alters
-- sim behavior, update these in the same PR with an explanation.
return {
  ["g1-smoke"] = "4cdd790a",
  ["g1-four-player"] = "159e5179",
}
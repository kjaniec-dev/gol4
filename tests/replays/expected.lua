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
--
-- G3 review remediation (2026-12-13): hashes regenerated for two legitimate reasons:
--   (F-01) canonical serialization grew to v4: run_rank (stable integer code) is now
--          hashed because it drives speed and is settable via sim.new(opts.ranks);
--   (F-03) last_dir_tick (idle-decay reference) is now hashed, and the gait rules were
--          refined (same-direction re-press maintains the established tier; sustained
--          idle decays it) so a sustained dash can hustle on the next double-tap;
--   (F-02) pause/resume re-baselines held movement input (seed walk, clear stale taps).
-- Every replay's hash changes at least from the v4 serialization; scenarios with pauses
-- or long idles may also reflect the F-02/F-03 behavior refinements. The g2-scroll camera
-- offset trace is UNCHANGED (asserted in test_camera.lua); only its canonical hash moved.
--   g1-smoke:       7fdde483 (G3) -> f72a8c4b (G3 remediation)
--   g1-four-player: 6c279857 (G3) -> 151e61ba (G3 remediation)
--   g2-scroll:      c197a026 (G3) -> 5f0b7d35 (G3 remediation)
--   g3-movement:    3466405b (G3) -> 8a7dc1d2 (G3 remediation)
--   g3-jump:        a5ee77c8 (G3) -> 0ad149c4 (G3 remediation)
--
-- G4 (2026-12-14): hashes regenerated because the canonical serialization grew to
-- v5: the ball block (position/velocity/owner/state/touch/lock/wet/electrified/buried/
-- out-hook) and per-player action-intent fields (pend_a/pend_b/action/action_timer)
-- are now hashed. This is a serialization change, NOT a behavior change to G1-G3:
-- the ball starts at rest 24 px above pitch centre, clear of every G1-G3 replay
-- path, and no G1-G3 replay presses A/B near the ball or acquires it. Verified:
-- stripping the v5 additions from each G1-G3 replay's final state reproduces its
-- G3-remediation v4 hash EXACTLY (player + camera state byte-identical). The
-- g2-scroll camera offset trace is also UNCHANGED (asserted in test_camera.lua).
--   g1-smoke:       f72a8c4b (G3 remediation) -> 48f3f38a (G4, v5 serialization only)
--   g1-four-player: 151e61ba (G3 remediation) -> bbdf56fd (G4, v5 serialization only)
--   g2-scroll:      5f0b7d35 (G3 remediation) -> cee6074e (G4, v5 serialization only)
--   g3-movement:    8a7dc1d2 (G3 remediation) -> dcdde39b (G4, v5 serialization only)
--   g3-jump:        0ad149c4 (G3 remediation) -> 63059302 (G4, v5 serialization only)
-- New G4 golden replays (ball physics / dribbling / possession transfer):
--   g4-ball-physics:        2d142677 (shot flight+bounces+roll+out hook, float, heel lift)
--   g4-dribbling:           498297f3 (walk/dash/hustle dribble, lane shift, turn, rest)
--   g4-possession-transfer: b2946d7c (pass reception, slide-tackle steal, shot)
-- All hashes independently re-verified with exact-integer Python (FNV-1a-add).
--
-- G4 review remediation (2026-12-14): hashes regenerated because the canonical
-- serialization grew to v6 (review F-03): the boundary-event record
-- (out_x/out_y/out_z/out_player) and last_touch are future-affecting (G5 set
-- pieces consume them) and are now hashed. This is a serialization change, NOT
-- a behavior change to any committed replay: stripping the v6 additions from
-- each replay's final state reproduces its G4 v5 hash EXACTLY (verified for all
-- eight scenarios; player + camera state byte-identical). The F-01 diagonal
-- lead fix changes the g4-dribbling MID-trace (ticks 162-211: the diagonal lane
-- shift is now controlled inside the Euclidean control radius) but the final
-- rest state converges, so its v5 hash was already unchanged. The F-02
-- eligibility gates (airborne steal, landing/kick recovery) never fire in any
-- committed replay. The g2-scroll camera offset trace is UNCHANGED.
--   g1-smoke:               48f3f38a (G4) -> 5e9c26ab (v6 serialization only)
--   g1-four-player:         bbdf56fd (G4) -> 1ac6df94 (v6 serialization only)
--   g2-scroll:              cee6074e (G4) -> ab13b8e5 (v6 serialization only)
--   g3-movement:            dcdde39b (G4) -> 4acd9fe8 (v6 serialization only)
--   g3-jump:                63059302 (G4) -> 8e8a4095 (v6 serialization only)
--   g4-ball-physics:        2d142677 (G4) -> c01f52d5 (v6 serialization only)
--   g4-dribbling:           498297f3 (G4) -> b107736f (v6 serialization only)
--   g4-possession-transfer: b2946d7c (G4) -> 28b07ba2 (v6 serialization only)
-- New G4 runtime smoke replay (headless CI hash source + LÖVE runtime smoke):
--   g4-smoke:               55a1f446 (pickup, walk/dash/hustle + diagonal
--                           dribble, pass reception, slide steal,
--                           jump-with-ball, float, shot + boundary out event,
--                           re-acquire)
-- All hashes independently re-verified with exact-integer Python (FNV-1a-add).
--
-- G5 (2026-12-14): hashes regenerated because the canonical serialization grew to
-- v7: controller slots / controlled entity, the match state-machine block
-- (match=0 in training), per-player team/role/keeper/power/formation-anchor/AI/
-- combat fields, and the ball swept goal-line crossing record are now hashed.
-- This is a serialization change, NOT a behavior change to any G1-G4 replay:
-- stripping the v7 additions from each replay's final state reproduces its G4 v6
-- hash EXACTLY (verified for all nine scenarios; player + ball + camera state
-- byte-identical). Training mode (sim.new{players=N}) runs no AI / match / combat,
-- so the G1-G4 trajectories are untouched. The g2-scroll camera trace is UNCHANGED.
--   g1-smoke:               5e9c26ab (G4) -> 7196176e (v7 serialization only)
--   g1-four-player:         1ac6df94 (G4) -> 8dee6179 (v7 serialization only)
--   g2-scroll:              ab13b8e5 (G4) -> a542fcec (v7 serialization only)
--   g3-movement:            4acd9fe8 (G4) -> 433472cf (v7 serialization only)
--   g3-jump:                8e8a4095 (G4) -> 90ade28d (v7 serialization only)
--   g4-ball-physics:        c01f52d5 (G4) -> a7bfcefc (v7 serialization only)
--   g4-dribbling:           b107736f (G4) -> 31eba5f9 (v7 serialization only)
--   g4-possession-transfer: 28b07ba2 (G4) -> 5205974a (v7 serialization only)
--   g4-smoke:               55a1f446 (G4) -> ae40da78 (v7 serialization only)
-- New G5 golden replays (match lifecycle / scoring / set pieces / AI):
--   g5-kickoff:    70421c44 (kickoff setup -> live play, both rosters)
--   g5-human-goal: 2b666bb9 (hustle dribble + close shot -> HUMAN goal, 1-0)
--   g5-ai-goal:    de6c97d0 (idle human -> AI goal, 0-1)
--   g5-setpieces:  65b1ab34 (pass out -> throw-in consumed once -> play)
--   g5-fullmatch:  9fdb50d9 (idle-human match to FULL TIME, terminates, result 2)
--   g5-smoke:      2b666bb9 (runtime smoke mirrors g5-human-goal)
-- All hashes independently re-verified with exact-integer Python (FNV-1a-add).
return {
  ["g1-smoke"] = "7196176e",
  ["g1-four-player"] = "8dee6179",
  ["g2-scroll"] = "a542fcec",
  ["g3-movement"] = "433472cf",
  ["g3-jump"] = "90ade28d",
  ["g4-ball-physics"] = "a7bfcefc",
  ["g4-dribbling"] = "31eba5f9",
  ["g4-possession-transfer"] = "5205974a",
  ["g4-smoke"] = "ae40da78",
  ["g5-kickoff"] = "70421c44",
  ["g5-human-goal"] = "2b666bb9",
  ["g5-ai-goal"] = "de6c97d0",
  ["g5-setpieces"] = "65b1ab34",
  ["g5-fullmatch"] = "9fdb50d9",
  ["g5-smoke"] = "2b666bb9",
}

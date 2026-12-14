# G4 visual evidence

These are **GOL4 renders** (LÖVE 11.5) and **original GOL4 sprite art**, NOT original-game frames.
Render-side evidence only; nothing here feeds back into the simulation. Original-game reference
stills (S21 gallery) were studied offline for pose character and are **not committed** (AGENTS.md
rule 4). All ball physics / possession / animation tuning is PROVISIONAL (ESTIMATED); no parity is
claimed and nothing is VERIFIED (no emulator run).

Reproduce:
- Art data export: `luajit tools/export_art.lua` (writes `build/sprites.json`, `build/ball.json`).
- Screenshots: `make shots` (`love . --shots`, G4 scenarios in `tools/shots.lua`).
- Gameplay GIF frames: `love . --gif` (G4 scenario `tools/gif.lua`, synchronous canvas readback).
- Contact sheets + GIF assembly + screenshot copy: `python3 tools/make_evidence_g4.py`.

## Files

| File | Shows |
|---|---|
| `ball_frames.png` | original 8×8 ball, 4 rolling frames (patch rotation), dry + wet blue tint (B-04) |
| `action_poses.png` | 5 directional views × kick(pass)/shoot/slide(tackle) — legs only, G3 heads/torsos reused |
| `gameplay.gif` | 140-frame loop: acquire → walk dribble → dash dribble → shot → flight/bounce/roll (camera follows the free ball) |
| `ball_rest.png` | ball at rest on the pitch: readable silhouette + ground shadow |
| `dribble_walk.png` | walking with the ball led ahead (touch control, not rigid attachment) |
| `dribble_dash.png` | double-tap dash dribble (shorter touch cadence) |
| `dribble_hustle.png` | chained double-tap hustle dribble |
| `dribble_diagonal.png` | F-01 evidence: sustained diagonal hustle dribble keeps possession (Euclidean lead inside the control radius) |
| `pass.png` | basic pass (A): ball rolling free, kicker in follow-through pose |
| `shot_flight.png` | basic shot (B): ball in low ballistic flight, shadow on the pitch, HUD `free ball (fly)` |
| `ball_bounce.png` | ball at the first rebound apex after a float (player stepped away so it bounces freely) |
| `float_apex.png` | vertical float (A+B, no direction): ball at apex, carrier grounded, control released |
| `heel_lift.png` | heel lift (left+A+B): ball released sideways-up |
| `jump_ball_apex.png` | jump WITH ball (up+A+B): carrier airborne, ball carried at the feet, shadow stays on the pitch |
| `transfer_p2.png` | possession transfer: P1's pass received by idle P2 (HUD `P2 ball`) |
| `tackle_slide.png` | minimal slide-tackle steal: P1 steals back from P2 (slide pose, HUD `P1 ball`) |

## Notes

- The ball is an original 8×8 white ball with rotating dark patches; the wet variant is a
  presentation-only blue tint (the sim `wet` flag is a G11/G12 hook with no G4 mechanics).
- The ground shadow stays on the pitch while the sprite lifts with Z; depth ordering and the
  camera use the ball's **ground** position, so elevation never changes draw order.
- Dribbling is periodic touches toward a lead point at EUCLIDEAN reach ahead of the carrier (cadence
  per gait; diagonal facings scale each axis by ~1/√2 so the target stays inside the control radius —
  review F-01), not rigid attachment; control is lost if the ball leaves the control radius (sharp
  turns at speed).
- A+B precedence: a single A/B press is delayed `AB_WINDOW` ticks so a staggered second button
  resolves as A+B (float/lift/jump-with-ball), never as separate pass+shot. Without possession,
  A+B remains exactly the G3 jump.
- The camera follows the controlled player as approved in G2/G3; while the ball is **free and
  moving/flying** it follows the ball's ground position (a minimal, explicitly PROVISIONAL
  extension — the original free-ball camera logic is UNKNOWN). A resting/possessed ball returns
  follow to player 1. Existing G1–G3 camera traces are unchanged.
- Player action poses (kick/shoot/slide) reuse the G3 directional heads/torsos; only legs change.
  The G2 pitch/camera/goal rendering, Retina fixes and G3 directional sprite set are preserved.
- Sprite canvas stays the G2-approved 16×24; ball 8×8 and all frame counts/cadences are ESTIMATED,
  pending measurement queue #3/#9.
- **Review remediation (2026-12-14):** all pre-existing evidence files regenerated **byte-identical**
  after the F-01/F-02/F-03 fixes (their scenarios are cardinal dribbles / ungated action paths);
  `dribble_diagonal.png` is new evidence for the F-01 diagonal-lead fix.
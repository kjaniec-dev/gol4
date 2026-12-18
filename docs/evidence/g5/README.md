# G5 — First Playable Match: gameplay evidence

Original GOL4 renders only (clean-room). **No original-game assets are committed**
(AGENTS.md rule 4). Reference frames (S21 gallery) were studied offline for the HUD
layout character and are never included here.

Every screenshot is produced by actually running the deterministic simulation to the
capture tick and presenting it (`love . --g5shots`); the GIF is captured frame-by-frame
(`love . --g5gif`). Nothing here feeds back into the sim.

## Regenerate

```sh
make evidence-g5      # shots-g5 + gif-g5 + tools/make_evidence_g5.py
make evidence-tackle  # gif-tackle + tools/make_evidence_tackle.py (F-07 tackling GIF)
```

Requires LÖVE 11.5 + an X server / xvfb. Inputs: `build/shots/g5_*.png`,
`build/gif_g5/frame_*.png`.

## Contents

| File | Shows |
|---|---|
| `g5_kickoff.png` | Kickoff setup: both 6-player rosters (Nekketsu white/red, Korea red/white) in their own halves; three-panel HUD; controlled-player marker. |
| `g5_play.png` | Active gameplay: human hustle-dribbling, AI teammates/opponents shaping up. |
| `g5_pass.png` | Passing: ball rolled out toward a teammate / the touchline. |
| `g5_shot.png` | Shooting: shot in flight toward the right goal. |
| `g5_save.png` | Goalkeeper save: keeper has caught the ball (idle match, seed 4). |
| `g5_goal.png` | Goal: full-band `GOAL!` presentation (human goal, seed 1). |
| `g5_score.png` | Updated score (1–0) in the centre panel after the celebration. |
| `g5_halftime.png` | Half-time presentation overlay. |
| `g5_fulltime.png` | Full-time result + `A: REMATCH` prompt. |
| `gameplay.gif` | Coherent match sequence: kickoff → hustle dribble → shot → GOAL! → conceding-team kickoff. |
| `tackling.gif` | F-07: an UNSUCCESSFUL human tackle (early, wrong-direction press: visible committed slide, carrier escapes) then a SUCCESSFUL chase steal against a moving AI carrier (slide → active window connects → carrier down → control stable). Captured by `love . --tacklegif` from the committed `g5-tackling` / whiff timelines. |
| `f07-native/` | Focused native N4 retest: report, screenshots and native-runtime GIF through the real interactive scene input path (agent-scripted; owner macOS retest outstanding). |
| `f08-native/` | F-08/F-08B AI fairness, pace & goal-mouth recovery: headless probe before/after (`probe_baseline.txt` / `probe_candidate.txt`), key-moment stills (steal → dash → pass → shot), `f08_attack.gif` and a native-session report through the real interactive scene (agent-scripted; owner macOS acceptance outstanding). |

## Evidence class

All gameplay tuning is **PROVISIONAL (ESTIMATED)**; the match *model* is DOCUMENTED
(S1/S2/S4/S6/S7/S8/S17) and the HUD character is SCREENSHOT-MEASURED (DOCUMENTED) from
S21. **Nothing is VERIFIED** — no emulator was run. See `docs/PARITY_MATRIX.md` (G5 note)
and `docs/REFERENCE_SPEC.md` §17.

## Regeneration history

- **G5 review remediation (2026-12-14):** all screenshots + the gameplay GIF regenerated after the
  F-01..F-06 fixes (incapacitation, input handoff / phase re-baseline, ordered keeper clamp, canonical
  v8, second-half kickoff ownership, octant-targeted passing/shooting). The approved three-panel HUD,
  pixel font and original placeholder assets are unchanged (no art redesign).
- **F-08 / F-08B (2026-12-18):** added `f08-native/` (headless probe before/after + agent-scripted
  native session: steal → acceleration → dribble → pass → shot vs active AI). The G5 match screenshots
  / gameplay GIF above predate F-08 and are retained as the F-06-era record; the F-08 AI-fairness
  behavior is documented by the probe metrics and the native session, not by re-shooting the static
  gallery. No art redesign.

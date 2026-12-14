# G5 — Native acceptance session (complete match)

One consolidated native acceptance session: a **complete match played end-to-end on the
native LÖVE 11.5 runtime** (Linux, xvfb), through the **real interactive match scene** —
physical keyboard → scene input latch → device mapping → deterministic sim → render → HUD.
Time is accelerated (one sim tick per loop iteration, vsync off); nothing here feeds back into
the sim. This is **agent-scripted play** (a ball-chasing autopilot producing real keyboard
edges), **not a human with a physical controller**.

## Result (seed 20261214, the scene's match seed)

| Field | Value |
|---|---|
| Final tick | 18221 |
| Half | 2 (both halves played) |
| Score | NEK 4 – 11 KOR |
| Result | LOSE (valid full-time result) |
| Human goals | 4 (scored through the real human input path) |
| AI goals | 11 |
| Control switches | 84 |
| Shots taken | 119 |
| Pause/resume | exercised in both halves (2) |
| Max down timer | 60 (knockdowns occurred and recovered) |
| Phase | FULLTIME, `pk_hook=false` |

The match reached a valid full-time result with no softlock; the human side scored, control
auto-switched, shots/passes/tackles fired, pause froze and resumed play, and knockdowns
recovered — all through the native runtime input/render path.

## Contents

| File | Shows |
|---|---|
| `full_match.gif` | The complete match, sampled every 60 ticks (303 frames): kickoff → play → goals → half-time → second half → full time. |
| `accept_kickoff.png` | Kickoff setup via the native scene. |
| `accept_goal.png` | A GOAL! band during the session (here an own-goal attribution, `KOR OWN`). |
| `accept_halftime.png` | Half-time presentation. |
| `accept_fulltime.png` | Full-time result `NEK 4 – 11 KOR`, `YOU LOSE`, `A: REMATCH`. |
| `report.txt` | Machine-readable session summary. |

## Regenerate

The driver is agent tooling (not committed game code). It loads `src.scenes.match` from the
repo, stubs `love.keyboard.isDown` with a scripted held-key set, routes real press edges via
`match.keypressed`, and calls `match.update(1/60)` + `match.draw()` per tick until FULLTIME.
Run under `xvfb-run -a love <driver>` with `SDL_VIDEODRIVER=x11 SDL_AUDIODRIVER=dummy`.

## Limitation / remaining acceptance

This session validates the **native Linux runtime** plays a complete match coherently. It is
agent-scripted, not human play. **Owner native hardware acceptance — a human playing the build
on real hardware/controllers, including Apple Silicon — remains outstanding** (the macOS CI job
is headless only). No parity is claimed; nothing is VERIFIED (no emulator run).
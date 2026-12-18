# G5 F-07 — Tackling playability: focused native N4 retest

Owner finding **N4 (FAIL on reviewed HEAD `b94f35f`)**: stealing the ball with Z was
excessively difficult during actual gameplay. This directory records the focused native
retest of the F-07 remediation on the **native LÖVE 11.5 runtime** (Linux, xvfb), through
the **real interactive match scene**: scripted held-key set → `love.keyboard.isDown` stub →
device mapping → scene input latch → deterministic sim → render → HUD. One sim tick per
loop iteration (accelerated); nothing feeds back into the sim.

This is **agent-scripted play** (a chase-tackle-attack autopilot producing real keyboard
edges), **not a human with a physical controller**. The owner's macOS N4 retest remains
the acceptance gate; the full G5 acceptance session does not need repeating (no broader
gameplay regressions: all 514 headless tests pass, G1–G4 trajectories byte-identical,
12-seed soak clean, AI tackle behavior unchanged).

## Result (seed 20261214, the scene's match seed)

| Field | Value |
|---|---|
| Final tick | 18180 |
| Half | 2 (both halves played) |
| Score | NEK 10 – 0 KOR |
| Result | WIN (valid full-time result, no softlock) |
| Tackle presses (A near an opposing carrier) | 12465 (autopilot spam; a human presses far less) |
| Committed slides (active window) | 20 |
| Human slide steals | 37 |
| Whiffed slides (visible miss + recovery) | 17 |
| Control switches | 29 (vs 84 in the original acceptance session — drive stickiness) |
| Shots taken | 170 |
| Human goals | 10 (attacks built from steals, through the real input path) |
| Max down timer | 60 (knockdowns occurred and recovered) |
| Phase | FULLTIME, `pk_hook=false` |

On the reviewed HEAD the same style of ball-chasing play converted ~1.8% of presses into
possession transfers (headless probe, `tools/tackle_probe.lua`), failed attempts showed
**no slide pose at all**, and control flapped mid-attempt (verified 1→2→1 ghost-intent
flap). After F-07: presses inside the forgiving envelope convert, misses are visible and
cost a fair recovery, and control stays stable through the attempt and the follow-up attack.

## Contents

| File | Shows |
|---|---|
| `native_tackling.gif` | Native-runtime capture: a whiffed slide (carrier escapes) then a successful chase steal (carrier down, ball at the stealer's feet), against moving AI carriers. |
| `n4_steal.png` | The decisive steal moment: carrier lying down, ball at the human's feet, control marker on the stealer. |
| `n4_whiff.png` | Aftermath of a whiffed attempt (recovery; play moved on). |
| `n4_shot.png` | Attack building: a shot taken by the human-controlled player after winning the ball. |
| `report.txt` | Machine-readable session summary. |

The primary deliverable GIF (successful + unsuccessful human tackles against moving
opponents, captured through the native engine from the committed `g5-tackling` replay
timeline) is `../tackling.gif` (`make evidence-tackle`).

## Regenerate

The driver is agent tooling (not committed game code), following the G5 acceptance
precedent. It loads `src.scenes.match` from the repo, stubs `love.keyboard.isDown` with a
scripted held-key set, routes real press edges via `match.keypressed`, and calls
`match.update(1/60)` + `match.draw()` per tick until FULLTIME, capturing screenshots and
GIF windows around the first whiff and first steal. Run under
`xvfb-run -a love <driver>` with `SDL_VIDEODRIVER=x11 SDL_AUDIODRIVER=dummy`.

## Limitation / remaining acceptance

This session validates the **native Linux runtime** tackling responsiveness through the
real input/render path. It is agent-scripted, not human play. **Owner macOS N4 retest
(a human playing the build on real hardware) remains outstanding.** No parity is claimed;
nothing is VERIFIED (no emulator run). All F-07 tuning is PROVISIONAL (ESTIMATED).

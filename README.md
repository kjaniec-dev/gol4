# GOL4

Faithful clean-room recreation of the gameplay of *Kunio-kun no Nekketsu
Soccer League* (Famicom, 1993) — "Goal 3". **Parity is the spec**; see
`AGENTS.md` for the working agreement and `docs/MASTER_PLAN.md` for the
roadmap. Current milestone: **G2 — pitch & camera** (provisional geometry;
no production gameplay yet).

## Requirements

- [LÖVE 11.5](https://love2d.org/) (LuaJIT) to run the game.
- LuaJIT only for the headless test suite and measurement tools.
- Optional: `luacheck` for linting.

## Commands

```sh
make test    # headless deterministic test suite (LuaJIT, no LÖVE needed)
make check   # lint + syntax check + tests
make run     # launch the game (love .)
make smoke   # headless capture of the canonical smoke scenario + state hash
make shots   # render G2 screenshot evidence to build/shots (needs LÖVE + X)
```

Controls (G2 placeholder movement): arrows = D-pad, Z = A, X = B, Enter = START
(pause), Right Shift = SELECT; gamepads 1–4 map to players 1–4. F11 toggles
fullscreen, Esc quits. Short button taps are latched so they always reach the
simulation. Connect gamepads before starting a match: the player count is
fixed at match start (full hot-plug/multitap handling is G18).

**Before kickoff** (slow-arcade spike) choose the gameplay profile (Classic / Balanced /
Fast) and the control mode (Auto / Captain): up/down picks a row, left/right changes it,
Enter starts. To change them later, press **B** at full time or while paused; **A** at full
time is a rematch with the same settings. Tuning and evidence: `src/data/profiles.lua`,
`docs/evidence/g5-slow-arcade/README.md`.

In **Captain** mode you keep the captain all match. When a teammate has the ball, **A** calls
for a pass and **B** tells him to shoot; **A** far from an opponent's ball sends a teammate to
press.

Match controls (Auto): the ringed player is yours, the white marker is who A would involve.
- **With the ball:** hold a direction + **A** = pass to the teammate in that
  direction (no-one there: a pass into space for a runner); **B** = shoot (hold
  up/down to aim high/low, otherwise it goes away from the keeper). Double-tap a
  direction to sprint.
- **Receiving:** after your pass, control jumps to the receiver, who runs onto the
  ball by himself unless you steer him somewhere else.
- **Defending:** **A** near the carrier = slide tackle; **A** away from the ball =
  switch to the teammate nearest the ball; **B** = shoulder charge.

## Layout

```
src/sim/      deterministic simulation (fixed-point, seeded RNG, 60 Hz, headless)
              + G2 world projection (geom) and scrolling camera (camera)
src/render/   LÖVE drawing: 256x240 canvas, integer scaling, interpolation;
              G2 pitch/stadium, original sprites, depth sorting / occlusion
src/input/    keyboard/gamepad -> logical masks (sim sees ordered masks only)
src/data/     team/player/attribute/move/surface schemas + G2 pitch geometry
src/scenes/   boot -> placeholder match
src/audio/    audio boundary (placeholder; never feeds the sim)
tests/        headless unit + deterministic replay tests (golden hashes)
tools/        measurement harness (isolated from production runtime)
docs/         master plan, reference spec, parity matrix, sources
```

## Determinism

The simulation is a pure function of (initial state, seed, ordered input
stream) at a fixed 60 Hz tick, using integer/fixed-point math only. Canonical
state hashes are compared across Linux/macOS/Windows in CI, and the LÖVE
runtime smoke test must reproduce the headless hash exactly. The GOL4 sim
clock is deliberately separate from the original emulator frame clock
(NTSC NES ≈ 60.0985 Hz); reference-trace comparison aligns them explicitly.

## Measurement harness

`tools/README.md` + `tools/trace_format.md`: capture GOL4 traces, import
owner-provided emulator traces (FCEUX `.fm2` movies, CSV RAM watches) with
mandatory evidence metadata, and compare with per-variable tolerance. No ROM
or complete RAM map is required to use the tooling; fixtures are synthetic.

## CI

GitHub-hosted runners: lint (Linux), headless tests on Linux/macOS/Windows,
cross-platform canonical hash comparison, and a LÖVE 11.5 smoke test under
xvfb (Linux). Native launch on macOS/Windows is owner acceptance, not a CI
claim.
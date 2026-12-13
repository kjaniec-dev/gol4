# AGENTS.md — GOL4 working agreement

Instructions for any agent (or human) contributing to this repository.

## What this project is

GOL4 is a **faithful clean-room recreation of the gameplay** of the 1993 Famicom game
*Kunio-kun no Nekketsu Soccer League* (Technos Japan, 1993-04-23), commonly called **Goal 3**.

The goal is **gameplay parity with the original**, not a modern reinterpretation of football.
Do not add modern football rules, physics, or "improvements" that the original does not have.

## Technology (fixed)

- **LÖVE 11.5**, **Lua / LuaJIT**.
- 2D pixel-art rendering.
- **Custom deterministic simulation**, **fixed 60 Hz** timestep.
- Keyboard + gamepad; local multiplayer up to **4 players**.
- Targets: **macOS, Linux, Windows**. GitHub-hosted CI.

## Hard rules

1. **Determinism first.** The simulation must be a pure function of (initial state, seeded
   RNG, ordered input stream). No wall-clock time, no `math.random` without the seeded RNG,
   no floating-point non-determinism across platforms in simulation logic. Prefer integer /
   fixed-point math for simulation. Rendering and audio must never feed back into simulation.
2. **Fixed 60 Hz simulation.** Decouple simulation ticks from render frame rate. Accumulator
   loop; interpolation only at render time.
3. **Evidence before parity claims.** Never invent measurements. Classify every reference
   finding as **VERIFIED / DOCUMENTED / ESTIMATED / UNKNOWN** (definitions in
   `docs/REFERENCE_SOURCES.md`). Do not claim parity without evidence recorded in
   `docs/PARITY_MATRIX.md`.
4. **No copyrighted assets.** Use original or appropriately licensed assets only.
   **Never commit** commercial ROMs, extracted sprites/tiles, copyrighted music, or BIOS.
   Reference material is for behavioral study only. `.gitignore` must exclude ROM/asset dumps.
5. **No unnecessary abstraction.** No framework layers, ECS-for-its-own-sake, or speculative
   generality. Keep modules small and direct. Add structure only when a milestone needs it.
6. **No unrequested modern gameplay improvements.** Parity is the spec. If the original is
   "unfair" or quirky, reproduce the quirk; do not fix it.
7. **One milestone per pull request.** Keep PRs scoped to a single milestone (G1…G19).
8. **Independent review before merge. No merge without explicit owner approval.**
   Agents open Draft PRs and stop; they do not merge.
9. **Automated regression tests** accompany every milestone. Deterministic replay tests are
   the primary regression tool (recorded input → expected state hash).

## Repository layout (target)

```
docs/            MASTER_PLAN.md, REFERENCE_SPEC.md, PARITY_MATRIX.md, REFERENCE_SOURCES.md
src/             game code (added from G1)
  sim/           deterministic simulation (pure, fixed-point, seeded RNG)
  render/        LÖVE drawing, camera, interpolation (no sim feedback)
  input/         keyboard/gamepad → ordered input events (up to 4 players)
  data/          teams, players, moves, surfaces (data-driven)
  scenes/        screen flow / menus
tests/           deterministic replay + unit tests
assets/          original/licensed art & audio only
tools/           measurement / replay / parity harness
```

Simulation code must be runnable **headless** (without LÖVE) so tests and the measurement
harness can execute it in CI.

## Workflow per milestone

1. Read `docs/MASTER_PLAN.md` for the milestone's scope, dependencies, acceptance criteria.
2. Check `docs/PARITY_MATRIX.md` for the features touched and their evidence class.
3. If a needed reference value is UNKNOWN/ESTIMATED, **do not guess it into a parity claim**;
   either request owner measurement or implement a clearly-marked provisional constant.
4. Implement with TDD where practical; add deterministic replay tests.
5. Update `docs/PARITY_MATRIX.md` verification status with evidence links.
6. Open a **Draft PR** titled `G<n>: <milestone>`. Stop. Await independent review + owner approval.

## Testing requirements

- **Deterministic replay:** given a seed + recorded input timeline, the sim produces an
  identical state hash across runs and platforms. This is the core regression gate.
- **Unit tests** for sim subsystems (movement, ball, possession, combat, AI decisions).
- **Headless CI** runs the sim tests on Linux (and ideally macOS/Windows) without a GPU.
- **Native acceptance** (where relevant): a human plays the build on real hardware/controllers
  and compares against reference footage/measurements; recorded in the parity matrix.

## Reference documents

- `docs/MASTER_PLAN.md` — roadmap, milestone definitions, measurement strategy, risks.
- `docs/REFERENCE_SPEC.md` — researched original behavior, classified by evidence.
- `docs/PARITY_MATRIX.md` — feature → evidence → confidence → milestone → verification.
- `docs/REFERENCE_SOURCES.md` — source catalog, blockers, conflicts.

## Current state

G0 (reference research & master plan) is complete. **G1 has not started.** Do not begin G1
or merge anything without explicit owner instruction.
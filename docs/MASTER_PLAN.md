# GOL4 — Master Plan

Roadmap for the faithful clean-room recreation of *Kunio-kun no Nekketsu Soccer League*
(Famicom, 1993). Companion documents: `REFERENCE_SPEC.md` (behavior), `PARITY_MATRIX.md`
(feature tracking), `REFERENCE_SOURCES.md` (evidence), `AGENTS.md` (working agreement).

**North star:** gameplay parity with the original. No modern reinterpretation. Every parity
claim must be backed by evidence in the parity matrix.

---

## 1. Guiding principles

- **Deterministic simulation** at a **fixed 60 Hz** tick; integer/fixed-point math; seeded RNG;
  pure function of (state, inputs). Render/audio never feed back into sim. Sim runs headless.
- **Data-driven** teams/players/moves/surfaces so values can be corrected by measurement
  without code changes.
- **Incremental, testable milestones.** Each milestone is independently reviewable and ships
  deterministic replay regression tests.
- **Evidence-gated parity.** UNKNOWN/ESTIMATED values are implemented as clearly-marked
  provisional constants and tracked as `Provisional`/`Blocked` until measured.
- **No copyrighted assets.** Original or licensed art/audio only; no ROMs/extracts committed.
- **Lightweight.** No speculative frameworks or abstraction layers.

## 2. Roadmap sequence review

The owner-proposed G0–G19 sequence is **sound and retained**. The following adjustments are
justified by technical dependencies or reference evidence (not by gameplay "improvements"):

1. **Measurement harness is cross-cutting, starting G1.** Almost every quantitative reference
   value is UNKNOWN (pitch geometry, speeds, physics, frame data). Without an emulator-based
   measurement pipeline, later milestones can only be `Provisional`. Formalize the harness in
   G1/G2 and feed measurements into the parity matrix continuously. *(Evidence: REFERENCE_SPEC
   §2–§16 UNKNOWN rows.)*
2. **G5 must include a minimal steal/knockdown.** A "basic playable match" cannot demonstrate
   possession changes without at least a slide-tackle steal and a knockdown state. Full combat
   (special attacks, strength model, recovery cancels) remains G8. This splits the *minimum*
   possession-transfer mechanic forward into G4/G5 by dependency, keeping G8 as the complete
   combat system. *(Dependency: ball possession §5 cannot be exercised without §7 steal.)*
3. **Attribute/roster data schema defined early (G1 data layer), populated G13.** AI (G6),
   combat (G8), and shots (G10) all consume player stats. Define the schema and a placeholder
   Nekketsu roster early so those systems have a stable contract; full 13-team data + verified
   values land in G13. *(Dependency: §11 stats feed §6/§7/§9/§10.)*
4. **Input abstraction for up to 4 players designed in G1/G3, activated G18.** Designing the
   ordered, per-player input event model early avoids rework when local multiplayer lands late.
   *(Dependency: §15 multiplayer; determinism requires ordered inputs from the start.)*
5. **Minimal scene flow in G1; full menus G15.** G1 needs a boot→match loop to test the sim;
   the complete menu tree (conditions, weather, locker room) is G15. *(Dependency: §1 flow.)*

No reordering of the milestone list itself is required; these are scope clarifications and
cross-cutting workstreams. **No modern gameplay additions are introduced.**

### Milestone overview

| Gate | Theme | Key dependency |
|---|---|---|
| G0 | Reference research & master plan (this PR) | — |
| G1 | Project foundation & CI | LÖVE 11.5, headless sim, determinism |
| G2 | Pitch & camera | **measurement of pitch geometry** |
| G3 | Player movement | input model, **movement constants** |
| G4 | Ball simulation | **ball physics constants**, minimal steal |
| G5 | Basic playable match | G2–G4, minimal knockdown, rules |
| G6 | Team AI | attribute schema, formations, commands |
| G7 | Goalkeepers | keeper model, rules |
| G8 | Combat (full) | strength model, knockdown/recovery |
| G9 | Advanced moves | aerial/combine states, move table |
| G10 | Special shots | timing/probability, terminology mapping |
| G11 | Pitch surfaces | surface friction, humidity |
| G12 | Weather | wind/rain/lightning/tornado constants |
| G13 | Teams & attributes | verified rosters, stat formulas |
| G14 | Tactics & locker room | mood/gifts/strategy math |
| G15 | Menus & friendly matches | full screen flow, 6-team vs |
| G16 | Penalty shootouts | PK rules, 8s timer |
| G17 | Championship campaign | qualification gate, bracket, passwords |
| G18 | Local multiplayer | 4-player input, multitap |
| G19 | Final art/audio/balancing & parity validation | frame data, audio, full matrix |

---

## 3. Measurement strategy (emulator-based)

**Blocker (documented, not fabricated):** the original game has **not** been executed in this
environment. No ROM is present; committing commercial ROMs/assets is prohibited; GameFAQs/
StrategyWiki/DataCrystal are behind Cloudflare (text obtained via search cache only). Therefore
**no quantitative finding is VERIFIED**. The owner must provide emulator access/evidence.

### Required owner-provided resources
- A legal means to run the original (owner-supplied ROM used **offline only**, never committed;
  or original hardware). Recommended emulators with debugging: **Mesen** / **FCEUX** (frame
  advance, RAM watch, cheat search, input display, screenshot).
- The **DataCrystal RAM/ROM map** (S19) or equivalent, to locate player/ball/camera/mood vars.
- Reference video timestamps (S18 and longplays) for motion cross-checks.

### Measurement protocol (per quantity)
1. **Frame-step** a controlled scenario (e.g., walk right on dry grass, no weather).
2. **RAM-watch** the relevant world coordinate; record value per frame → derive speed (px/frame),
   acceleration, and thresholds.
3. **Input-display + frame advance** to measure tap windows (dash double-tap), jump apex frame,
   special-shot success window.
4. **Repeat ≥5 trials**; record min/median/max; note RNG-dependent variance.
5. **Screenshot** pitch boundaries/goal lines to derive geometry; record camera offset per frame.
6. Save raw logs + screenshots under `tools/measurements/` (owner-provided, license-clean) and
   cite them in the parity matrix. Promote the row UNKNOWN → DOCUMENTED(measured) → VERIFIED.

### Priority measurement queue (unblocks earliest milestones)
1. Pitch geometry + camera (G2). 2. Walk/run/sprint/jump constants + tap windows (G3).
3. Ball gravity/bounce/friction/pass/shot speeds + possession radius (G4). 4. Knockdown frames +
strength formula (G5/G8). 5. Special-shot apex window + probability + difficulty modifiers (G10).
6. Stat→behavior formulas (G6/G13). 7. Weather/surface constants (G11/G12). 8. Qualification gate
+ bracket + password algorithm (G17). 9. Animation frame data + audio (G19).

### Interim policy
Until measured, implement **ESTIMATED** provisional constants in `src/data/`, each tagged
`-- PROVISIONAL (ESTIMATED): <reason>, pending measurement <queue#>`. Parity matrix stays
`Provisional`/`Blocked`. **Never** mark `Verified` or claim parity from a guess.

---

## 4. Milestone definitions

Each milestone lists **Scope / Dependencies / Acceptance criteria / Automated tests /
Native acceptance**. "Native acceptance" applies where human/hardware comparison is meaningful.

### G0 — Reference research & master plan *(this PR)*
- **Scope:** research original; produce the five deliverables; measurement strategy; roadmap.
- **Dependencies:** none.
- **Acceptance:** five docs present; findings classified; conflicts logged; no fabricated
  measurements; no gameplay code; Draft PR opened.
- **Automated tests:** none (docs-only). CI may lint markdown links.
- **Native acceptance:** owner reviews research summary & unknowns.

### G1 — Project foundation & CI
- **Scope:** LÖVE 11.5 project skeleton; headless-runnable deterministic sim core (fixed 60 Hz
  accumulator, fixed-point helpers, seeded RNG, ordered input event model for ≤4 players);
  minimal boot→match scene loop; `src/` layout per AGENTS.md; data-layer schema (team/player/
  move/surface) + placeholder Nekketsu roster; GitHub Actions CI (lint + headless sim tests on
  Linux/macOS/Windows); `.gitignore` excluding ROMs/asset dumps; measurement harness scaffold.
- **Dependencies:** G0.
- **Acceptance:** `love .` boots to a placeholder match scene; sim runs headless in CI; two runs
  with same seed+inputs produce identical state hash; no copyrighted assets; CI green on 3 OSes.
- **Automated tests:** determinism replay test (seed+input→hash) across platforms; fixed-point
  unit tests; RNG reproducibility; input-ordering test.
- **Native acceptance:** build launches on macOS/Linux/Windows; controller recognized.

### G2 — Pitch & camera
- **Scope:** pitch geometry, coordinate system, goals/areas, boundaries; horizontal scrolling
  camera with clamping; render interpolation; surface-agnostic pitch model.
- **Dependencies:** G1; **measurement queue #1** (pitch geometry). Until measured, provisional
  geometry tagged ESTIMATED.
- **Acceptance:** pitch renders and scrolls correctly per measured (or provisional) geometry;
  camera follows play; world↔screen coordinate mapping tested; matrix P-rows updated.
- **Automated tests:** camera clamp/scroll unit tests; coordinate transform round-trip; replay
  of a scripted run across the pitch with expected camera offsets.
- **Native acceptance:** scroll feel compared to reference footage (owner).

### G3 — Player movement
- **Scope:** walk/run/hustle, directional & dashing jumps, lane shift, crouch/get-up, run-rank
  speed model; dash double-tap detection; input buffering.
- **Dependencies:** G2; **measurement queue #2**.
- **Acceptance:** movement states match documented behavior; speeds use measured (or tagged
  provisional) constants; run ranks A–D respected; MV-rows updated.
- **Automated tests:** state-machine transitions; tap-window detection; per-rank speed replay;
  jump trajectory hash.
- **Native acceptance:** movement feel vs reference (owner).

### G4 — Ball simulation
- **Scope:** ball ground/aerial states, gravity/bounce/friction/drag, pass/shoot impulses,
  possession pickup, dribble, float/lift, wet/electrified/sand state flags (hooks), **minimal
  slide-tackle steal**.
- **Dependencies:** G3; **measurement queue #3**.
- **Acceptance:** ball behaves per documented model; possession transfers via pass/steal;
  state flags present; B-rows updated; constants measured or tagged provisional.
- **Automated tests:** projectile trajectory hashes; bounce/friction unit tests; possession
  transfer replay; steal mechanic test.
- **Native acceptance:** ball feel vs reference (owner).

### G5 — Basic playable match
- **Scope:** two halves + clock + stoppage (provisional formula), goals/scoring
  (incl. minimal goal detection and a minimal placeholder goalkeeper per §9 amendment 2;
  full keeper mechanics remain G7), set pieces (throw-in/corner), no-referee rules,
  minimal knockdown, win/lose/draw → PK hook, one team vs placeholder AI, score HUD.
- **Dependencies:** G2–G4.
- **Acceptance:** a full match is playable end-to-end deterministically; scoring works; clock
  never stops; draw triggers PK hook; M/GK rows updated.
- **Automated tests:** full-match replay hash; scoring/goal-detection tests; clock/stoppage
  tests; set-piece placement tests.
- **Native acceptance:** a human plays a full match (owner).
- **Implementation note (2026-12-14, Draft PR):** delivered as `g5/playable-match`. Nekketsu
  (human) vs Korea (CPU), 6-player 2-1-2 rosters; one controlled captain + auto-switch; minimal
  deterministic AI + keepers + combat; match state machine (kickoff/play/goal/restart/half-time/
  full-time) with never-stopping clock + provisional stoppage; swept goal-mouth/crossbar scoring
  (own goals, exactly-once); throw-in/corner/goal-kick; win/lose/draw + PK hook + rematch;
  three-panel pixel HUD. Canonical v7; 435 headless tests + 8-seed full-match soak. All constants
  PROVISIONAL (ESTIMATED); nothing VERIFIED. See `PARITY_MATRIX.md` G5 note + `docs/evidence/g5/`.
  Full AI/keeper/combat remain G6/G7/G8.
- **F-07 tackling playability addendum (2026-12-15):** owner N4 FAIL remediated within G5 scope
  (forgiving human slide reach + committed forward slide with active steal window + visible whiff
  recovery + stable control / attack-building switching; AI and training unchanged; canonical v9;
  514 headless tests; new `g5-tackling` replay; `docs/evidence/g5/tackling.gif` + `f07-native/`).
  All new tuning PROVISIONAL (ESTIMATED); nothing VERIFIED. Full combat remains G8.
- **F-08 / F-08B AI fairness, pace & goal-mouth addendum (2026-12-18):** owner blocking feedback
  remediated within G5 scope (contextual AI gait + gait governor; `AI_CHASE_RADIUS` enforced;
  acquisition grace + per-player tackle cooldown + committed recovery; AI never tackles an immune
  keeper; real-tick keeper hold + safe distribution; AI steals place the ball at the feet; handoff
  gait normalization for responsive sprint). Training G1–G4 byte-identical; canonical v10; 531
  headless tests (15 F-08/F-08B regressions); 12-seed soak clean; `docs/evidence/g5/f08-native/`
  (probe before/after + agent-scripted native session). All new tuning PROVISIONAL (ESTIMATED);
  nothing VERIFIED. Full tactical AI remains G6; PR #6 stays Draft.
- **F-08 delta-review addendum (2026-12-18):** independent reviewer reproduced three stale-intent
  failures (delayed AI tackle bypassing a new carrier's grace; self-knockdown vs a far immune keeper;
  same-tick re-steal of a human steal). Remediated minimally: committed AI action kind (`p.ai_intent`)
  revalidated at execution, acquisition grace stamped at the possession transition, stale pass/shot
  intents cancelled, invalid AI keeper attacks cancel without self-knockdown. F-07 mechanics + F-08
  tuning unchanged; canonical v11; all 16 replays serialization-only over v10; 537 headless tests
  (6 delta regressions); 12-seed soak clean. Owner macOS native acceptance outstanding; PR #6 Draft.

### G6 — Team AI
- **Scope:** formation templates (2-1-2/1-2-2/2-2-1), positioning, play-zone roaming, pass/shoot
  decision weights, teammate commands (pass/shoot/tackle/cut/block), personality obedience,
  per-team tendencies (data-driven).
- **Dependencies:** G5; attribute schema (G1); **measurement queue #6** for weights.
- **Acceptance:** AI plays coherently per documented tendencies; commands respected per
  personality; formations correct; AI-rows updated.
- **Automated tests:** formation layout tests; command-response replay; obedience probability
  tests (seeded); decision-weight unit tests.
- **Native acceptance:** AI behavior vs reference footage (owner).

### G7 — Goalkeepers
- **Scope:** keeper catch/block/dive/jump/punch, immunity to direct attacks, sortie behavior
  option, keeper AI positioning, shot-withstand model, Tornado Punch hook.
- **Dependencies:** G5, G6; **measurement queue #4/#7**.
- **Acceptance:** keeper behaves per documented rules; only keeper catches; sortie option works;
  GK-rows updated.
- **Automated tests:** catch/block hitbox tests; immunity test; sortie option replay; shot
  withstand threshold tests.
- **Native acceptance:** keeper feel vs reference (owner).

### G8 — Combat (full)
- **Scope:** slide/shoulder/dropkick, strength comparison, knockdown/stun/recovery windows,
  special combat moves (ExplosiveAtk, Drill, Triple Accel, Mortal Drible, Tsubame), crawl,
  Cameroon body-stop, lightning stun hook.
- **Dependencies:** G3–G5; **measurement queue #4**.
- **Acceptance:** full combat matches documented behavior; strength decides challenges;
  knockdown/recovery frames measured or provisional; CB/SM-rows updated.
- **Automated tests:** strength-comparison unit tests; knockdown duration replay; move hitbox
  tests; recovery-cancel tests.
- **Native acceptance:** combat feel vs reference (owner).

### G9 — Advanced moves
- **Scope:** diving header, overhead/flip kick, aerial header, tornado kick, double-team flip
  kick, ball-riding, piggyback/combine, move-ownership enforcement (IDs 00–12).
- **Dependencies:** G3, G4, G8.
- **Acceptance:** all documented aerial/combine moves executable with correct ownership;
  SM-rows updated.
- **Automated tests:** move execution replay per ID; ownership gate tests; combine-state tests.
- **Native acceptance:** move execution vs reference (owner).

### G10 — Special shots
- **Scope:** special shot (apex+B no-dir), alternate directional shot, Super/Power sequences,
  Hyper Shoot (electrified), difficulty modifiers, teammate special (hold B), net-tear,
  per-character projectile behavior; resolve terminology mapping via measurement.
- **Dependencies:** G9, G4, G7; **measurement queue #5**; conflict #6 resolution.
- **Acceptance:** special shots fire per documented timing/probability; difficulty rules match;
  SS-rows updated; mapping documented.
- **Automated tests:** apex-window detection tests; success-probability replay (seeded);
  difficulty-modifier tests; projectile path hashes.
- **Native acceptance:** shot timing/feel vs reference (owner).

### G11 — Pitch surfaces
- **Scope:** grass/dirt/sand, humidity 0–4, condition Great→Terrible, puddle/mud/sand-bury
  effects on movement & ball, surface×weather speed table, Guinea sand rule.
- **Dependencies:** G4, G5; **measurement queue #7**.
- **Acceptance:** surfaces affect play per documented rules; W-01..03 rows updated.
- **Automated tests:** surface friction tests; humidity effect replay; sand-bury test; speed
  table tests.
- **Native acceptance:** surface feel vs reference (owner).

### G12 — Weather
- **Scope:** wind (force/direction), rain accumulation, lightning (stun/electrify/conduction),
  tornado (suction/toss), weather report data, weather menu hooks.
- **Dependencies:** G11, G4; **measurement queue #7**.
- **Acceptance:** weather effects match documented behavior; W-04..09 rows updated.
- **Automated tests:** wind trajectory tests; rain accumulation replay; lightning stun/electrify
  tests; tornado suction tests (seeded paths).
- **Native acceptance:** weather feel vs reference (owner).

### G13 — Teams & player attributes
- **Scope:** full 13-team rosters, verified stats, run types, personalities, likes/hates, mood
  model, team strength tiers, stat→behavior formulas (measured), victory celebrations data.
- **Dependencies:** G6, G8, G10; **measurement queue #6**; conflicts #4/#5 resolution.
- **Acceptance:** rosters match in-game RAM values; stat formulas measured; AT/T rows updated.
- **Automated tests:** roster data integrity tests; stat-formula unit tests; mood curve tests.
- **Native acceptance:** team behavior vs reference (owner).

### G14 — Tactics & locker room
- **Scope:** locker room menu, strategy editing, talk/salary/phones/player-data, gifts/mood
  deltas, music select, position-suitability faces, no-changes-during-half rule.
- **Dependencies:** G13, G6; **measurement queue #6** (mood/reward math).
- **Acceptance:** locker room functions per documented structure; mood/gift math measured or
  provisional; L-rows updated.
- **Automated tests:** strategy option effect tests; gift mood-delta tests; menu-state tests.
- **Native acceptance:** locker room flow vs reference (owner).

### G15 — Menus & friendly matches
- **Scope:** full main menu & screen flow, title practice, mode/player-count/difficulty select,
  conditions + weather menus, 6-team vs restriction, match setup.
- **Dependencies:** G5, G11, G12, G14.
- **Acceptance:** complete documented screen flow navigable; vs mode 6 teams; M-rows updated.
- **Automated tests:** menu navigation state tests; mode-config validation; scene-flow replay.
- **Native acceptance:** menu flow vs reference (owner).

### G16 — Penalty shootouts
- **Scope:** PK mode (alternating kicks, 8s timer, shooter/keeper), 1P vs CPU / 2P, conditions
  select, league tie-break PK, rounds/sudden-death (measured).
- **Dependencies:** G7, G15; **measurement queue** PK rules.
- **Acceptance:** PK playable per documented rules; PK-rows updated.
- **Automated tests:** PK turn-order tests; 8s timer tests; sudden-death replay; scoring tests.
- **Native acceptance:** PK feel vs reference (owner).

### G17 — Championship campaign
- **Scope:** league vs 12 nations, points-per-win table, qualification gate (resolved), cup
  bracket → final Italy, passwords (encode/decode), travel intros, standings.
- **Dependencies:** G13, G15, G16; **measurement queue #8**; conflicts #2 resolution.
- **Acceptance:** full campaign completable; gate/bracket match measured values; T-rows updated.
- **Automated tests:** points-table tests; qualification gate tests; bracket progression replay;
  password round-trip tests.
- **Native acceptance:** full campaign playthrough (owner).

### G18 — Local multiplayer
- **Scope:** 2–4 player input mapping, league 2P keeper, vs P3/P4 keepers, multitap, SELECT-on-3
  absolute pause, co-op control sharing.
- **Dependencies:** G1 input model, G15, G16; **measurement queue** input mapping; conflict #3.
- **Acceptance:** up to 4 players per documented mode rules; MP-rows updated.
- **Automated tests:** multi-input ordering/determinism tests; per-mode player-count tests;
  pause behavior tests.
- **Native acceptance:** 4-player session on real controllers/multitap (owner).

### G19 — Final art, audio, balancing & parity validation
- **Scope:** original/licensed pixel art (super-deformed proportions), animations (measured frame
  data), original/licensed audio + SFX, weather/celebration visuals, balancing to measured
  values, full parity-matrix validation.
- **Dependencies:** all prior; **measurement queue #9**; no copyrighted assets.
- **Acceptance:** every matrix row `Verified` with evidence or explicitly documented exception;
  art/audio original/licensed; AR-rows updated; parity sign-off.
- **Automated tests:** full-match golden replays across platforms; asset-license check; animation
  frame-count tests; final regression suite.
- **Native acceptance:** side-by-side parity playthrough vs original on all 3 OSes (owner).

---

## 5. Workflow

- **One milestone per PR**, titled `G<n>: <milestone>`, opened as **Draft**.
- **Deterministic replay regression tests** are the primary gate; CI runs headless on 3 OSes.
- **Independent review** before merge; **no merge without explicit owner approval**.
- Update `PARITY_MATRIX.md` verification status with evidence links in every PR.
- Keep changes minimal and direct; no unrequested modern gameplay improvements.
- Agents stop at Draft PR; they do not merge or start the next milestone without instruction.

## 6. Risk register

| Risk | Impact | Mitigation |
|---|---|---|
| No original execution / measurement access | All numeric parity Blocked | Owner-provided emulator evidence; provisional constants tagged; measurement queue |
| Cloudflare-blocked primary sources | Evidence gaps | Exa cache text used; owner to supply DataCrystal RAM map & FAQ PDFs |
| Conflicting sources (formations, gate, roster, terminology) | Wrong implementation | Conflicts logged; resolve by measurement before `Verified` |
| Cross-platform float non-determinism | Replay divergence | Fixed-point/integer sim; headless cross-OS hash tests |
| Scope creep / modern "improvements" | Loss of parity | AGENTS.md hard rules; review gate; parity matrix |
| Copyrighted asset leakage | Legal | .gitignore ROM/asset dumps; license check in CI; clean-room art/audio |
| Late multiplayer rework | Rework cost | Input model designed G1/G3 for ≤4 players |

## 7. Recommended G1 scope (do not start without owner approval)

Foundation only: LÖVE 11.5 skeleton; headless deterministic sim core (60 Hz, fixed-point, seeded
RNG, ordered ≤4-player input model); minimal boot→match scene; data-layer schema + placeholder
Nekketsu roster; measurement-harness scaffold; GitHub Actions CI (lint + headless determinism
tests on Linux/macOS/Windows); `.gitignore` excluding ROMs/asset dumps. **No gameplay systems
beyond the placeholder loop.** Acceptance: identical state hash across runs/OSes; CI green;
build launches on all three platforms.

## 8. G0 completion status

- Deliverables written: `MASTER_PLAN.md`, `REFERENCE_SPEC.md`, `PARITY_MATRIX.md`,
  `REFERENCE_SOURCES.md`, `AGENTS.md`.
- Research classified; conflicts logged; measurement strategy + owner-evidence blockers documented.
- **No gameplay implemented. G1 not started. Nothing merged.**
- *(Superseded: G0 approved and squash-merged as `842c386`; G1 implemented on `g1/foundation`.)*

## 9. Amendments (owner-approved at G1, 2026-12-13)

Concise refinements to the roadmap above; not a separate documentation milestone:

1. **Art arrives incrementally from G2/G3.** Representative original pixel art and
   animations are introduced with the milestones that need them (pitch, movement,
   ball, …); visual work is not deferred wholesale to G19. G19 remains the final
   art/audio/balancing and parity-validation pass.
2. **G5 includes minimal goal detection and goalkeeper behavior.** Enough to make a
   basic playable match honest (goals must be detectable and a keeper must exist);
   the full goalkeeper mechanics remain G7.
3. **Native owner acceptance is performed on macOS.** Linux/Windows rely on
   explicitly documented CI evidence (headless tests + cross-platform hashes; Linux
   LÖVE smoke) until native builds are available. CI never claims native launch on
   platforms where only headless tests ran.
4. **Automated reference measurements are preferred** over manual frame counting
   (emulator Lua scripting scaffolds in `tools/emulator/`; harness in `tools/`).
5. **Missing RAM maps are not absolute blockers.** Measurements may proceed via RAM
   search / visual traces when the DataCrystal map is unavailable; evidence metadata
   must record how each value was obtained.

## 10. G1 status (this branch)

Foundation implemented per §7 with the amendments above: LÖVE 11.5 skeleton
(256×240 integer-scaled canvas, HiDPI, fullscreen), boot→placeholder-match scene,
headless deterministic 60 Hz sim (fixed-point Q8.8, seeded LCG RNG, ordered ≤4-player
input model with edges), data schemas + placeholder Nekketsu roster, measurement
harness scaffold (capture/import/compare + evidence metadata), `make test/check/run`,
GitHub-hosted CI on 3 OSes with cross-platform hash gate and Linux LÖVE smoke.
No production gameplay; no G2 work. See the G1 Draft PR for test totals and evidence.

## 11. G1 acceptance & G2 status (2026-12-13)

**G1 merged:** squash `0c82066e673eac1fe7917b4b961578dbdadf4cda` (PR #2 at owner-approved HEAD
`d51763b3`). Independent review APPROVED; CI at that HEAD all green.

**G1 owner macOS native acceptance (truthful record):** launch/boot PASS; window resize &
centering PASS; fullscreen PASS; movement PASS; A/B PASS; pause/resume PASS; state hash
`4cdd790a` PASS; player rendering visually acceptable; text rendering somewhat pixelated —
accepted for G1, revisit during UI art; **gamepad NOT TESTED (non-blocking)**. No gamepad or
perfect-Retina-text verification is claimed. Linux/Windows rely on documented CI evidence only
(amendment 3).

**G2 (this branch, `g2/pitch-camera`):** pitch world + playable boundaries + perspective
projection + deterministic scrolling camera (sim-side, in the canonical hash); original
procedural pixel-art pitch (striped grass, markings, grid-net goals, stands/crowd), original
16×24 SD player sprites + shadows, depth sorting with goal occlusion; placeholder HUD band.
Geometry is PROVISIONAL (ESTIMATED); presentation character DOCUMENTED screenshot-measured
(REFERENCE_SPEC §2). Tests: pitch/geometry, camera follow/dead-zone/clamp/jitter/pause,
projection round-trip, depth/occlusion, sprite data, plus a new `g2-scroll` golden replay with
a golden camera-offset trace. G1 replay goldens regenerated (world grew; serialization v2 adds
camera): g1-smoke `8267f5ce`, g1-four-player `3c01d2b9`, g2-scroll `921a6ce0`. Visual evidence:
`love . --shots` PNGs (left/mid/right goal, scroll frames, window sizes, stands). No ball
physics, AI, rules, combat, or full movement (G3+). Draft PR; awaiting review + owner approval.

## 12. G2 acceptance & G3 status (2026-12-13)

**G2 merged:** squash `39c84c96cc18858a255349843523d5714d0b9122` (PR #3 at owner-approved exact
HEAD `873f68eb5e2107ca49ba2e2b43ae439196f3b639`). Independent technical & visual review APPROVED;
CI run 49153795248 at that HEAD all 6 jobs green; post-merge main CI (run 49164396676) all green.

**G2 owner macOS native acceptance (truthful record):** N1–N10 all PASS; no additional findings
or visual objections. No gamepad or perfect-Retina-text verification is claimed beyond what G1
recorded. Linux/Windows rely on documented CI evidence only (amendment 3).

**G3 (this branch, `g3/player-movement`):** deterministic player movement & animation replacing
the G2 placeholder. 8-direction walk with facing + explicit states; tick-based double-tap dash and
chained double-tap hustle; fixed-point accel/decel/turning; A+B jump on a separate fixed-point Z
axis (gravity, directional/dashing takeoff, ground shadow on the pitch, landing crouch + recovery,
camera follows ground not elevation); dry run-rank speed model; lane shift; playable boundaries;
deterministic opposing/simultaneous input resolution. Original directional sprite set (5 views ×
idle/walk/run/jump/land) with flip-based mirrors, foot anchoring, depth by ground position,
pause-stable presentation. All tuning constants centralized in `src/data/movement.lua`, tagged
PROVISIONAL (ESTIMATED) pending measurement queue #2; the movement *model* is DOCUMENTED. No ball,
possession, passing/shooting, AI, combat, rules, or G4+ work. Double jump (MV-05) left
Blocked/confirm. Tests: movement/jump/animation suites + `g3-movement`/`g3-jump` golden replays;
G1/G2 goldens regenerated for the intentional movement + serialization-v3 change (g1-smoke
`7fdde483`, g1-four-player `6c279857`, g2-scroll `c197a026`; g2-scroll traversals now dash to still
reach both clamps). Visual evidence: `docs/evidence/g3/` (directional & animation contact sheets,
walk/sprint/jump screenshots, gameplay GIF). Draft PR; awaiting review + owner approval.

**G3 review remediation (2026-12-13, PR #4, CHANGES REQUESTED → addressed):** F-01 `run_rank` made
canonical (integer code, validated at creation) + `last_dir_tick` audited in; serialization v3→v4.
F-02 deterministic pause/resume input (held direction works after resume, no stale dash, no
unintended jump, G2 pause stability preserved). F-03 sustained-dash hustle escalation (same-direction
re-press maintains tier; new direction resets; sustained idle decays). Added `test_pause_input` +
F-01/F-03 regressions (283 headless tests). Goldens regenerated (v4 + behavior): g1-smoke `f72a8c4b`,
g1-four-player `151e61ba`, g2-scroll `5f0b7d35` (camera trace unchanged), g3-movement `8a7dc1d2`,
g3-jump `0ad149c4`. Existing visual evidence byte-identical (no asset redesign). Still Draft; no G4.
**G4 (this branch, `g4/ball-physics`):** deterministic ball physics & dribbling establishing the
foundation for the first playable match (G5). Free ball on fixed-point X/Y/Z with gravity, bounce
restitution, ground friction, air drag, bounce→roll→rest transitions, playable-boundary clamp +
out-of-play hook; explicit possession with height-aware grounded pickup, deterministic nearest/
lowest-id simultaneous tie-break, kicker re-acquisition lock, control-radius loss, and direct
transfer via the minimal slide-tackle steal; dribbling through periodic touches per gait (walk/dash/
hustle), not rigid attachment; jump-with-ball carry; basic pass/shot impulses; vertical float,
heel lift, and a deterministic A+B context precedence (single A/B delayed `AB_WINDOW` so staggered
presses never fire separate pass+shot; A+B without possession stays the G3 jump). Wet/electrified/
sand canonical hooks (no G11/G12 mechanics) + presentation-only wet blue tint. Original 8×8 ball
(4 rolling frames, elevation-independent ground shadow, depth by ground y) + kick/shoot/slide action
poses reusing the G3 heads/torsos. Camera keeps the approved player-follow, with a minimal
PROVISIONAL free-ball-flight extension; G1–G3 camera traces unchanged. All tuning centralized in
`src/data/ball.lua`, tagged PROVISIONAL (ESTIMATED) pending measurement queue #3; the ball *model* is
DOCUMENTED (S1/S2/S4/S9/S10). G3 movement unchanged when the player has no ball. Canonical
serialization v4→v5 (ball block + action-intent fields); G1–G3 goldens regenerated for the
serialization change ONLY (player+camera state verified byte-identical when v5 additions stripped).
New `g4-ball-physics`/`g4-dribbling`/`g4-possession-transfer` golden replays; 348 headless tests.
Playable keyboard-only test scene with deterministic reset (R) and 2-player training toggle (T).
Visual evidence: `docs/evidence/g4/`. No match lifecycle, scoring, AI, keepers, advanced combat,
special shots, or surface/weather systems (G5+). Draft PR; awaiting review + owner approval.

**G4 review remediation (2026-12-14, PR #5, CHANGES REQUESTED → addressed):** narrow fixes within G4
scope; core architecture, canonical state, basic possession, ball art and milestone scope accepted by
review. **F-01** diagonal dribble control: the lead target is now placed at EUCLIDEAN `DRIBBLE_REACH`
(diagonal axes scaled by `DIAG_LEAD = 181/256 ≈ 1/√2`, PROVISIONAL) — the per-axis reach previously put
the diagonal target 14.14 px away, outside the 14 px Euclidean control radius, so straight diagonal
dash/hustle dribbling inherently dropped the ball (reproduced in-sim: loss at tick 17–18). Regression
matrix asserts per-tick possession + distance for all 8 directions × walk/dash/hustle; sharp-turn loss
at speed preserved; G3 movement (incl. `movement.DIAG = 1`) untouched. **F-02** action eligibility:
grounded slide steal now requires a grounded carrier + ball at foot-control height (no stealing an
airborne carrier's carried ball); every A/B/A+B ball action obeys one contract — grounded + landing
recovery complete + action recovery complete (float/heel-lift/jump-with-ball no longer bypass the
crouch or kick/slide pose). Ordinary grounded tackle preserved; no aerial combat (G9). **F-03**
out-of-play contract for G5: first free-ball crossing recorded deterministically (side, clamped
position, elevation, tick, last-touch player); pending event never overwritten/silently lost;
`consume_out()` explicit reset; corner crossings resolve to the goal-line side (PROVISIONAL); all
fields canonical (serialization v5→v6). No scoring/throw-ins/corners/rules (G5). **CI:** macOS moved
to the standard GitHub-hosted `macos-15-intel` runner (arm64 capacity never acquired a runner);
headless jobs split per platform so the Linux LÖVE smoke depends only on Linux headless and the
Linux/Windows hash comparison runs independently of macOS; the full cross-platform comparison is
reported separately and requires every expected hash artifact (missing/cancelled/skipped ≠ PASS;
macOS unavailability reported as an infrastructure blocker for owner native Apple Silicon acceptance).
New `g4-smoke` runtime replay (pickup, walk/dash/hustle + diagonal dribble, pass reception, slide
steal, jump-with-ball, float, shot + boundary out event, re-acquire) gated headless ↔ LÖVE on every
platform; screenshot artifact renamed `g4-screenshots`. Goldens regenerated for the v6 serialization
ONLY — all eight committed replays verified behaviorally byte-identical (strip v6 → exact v5 hash);
the F-01 fix changes the g4-dribbling mid-trace (ticks 162–211) but its final rest state converges.
393 headless tests; existing visual evidence byte-identical + new `dribble_diagonal.png` (F-01).
Still Draft; no G5.

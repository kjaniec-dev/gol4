# GOL4 — Parity Matrix

Tracks every original feature against its reference evidence, confidence, implementation
milestone, and verification status. This is the single source of truth for parity claims.

**Rules**
- **Class** = evidence classification of the *reference finding* (VERIFIED / DOCUMENTED /
  ESTIMATED / UNKNOWN — see `REFERENCE_SOURCES.md`). It is NOT a claim that GOL4 matches yet.
- **Confidence** = how well the sources agree (High = multiple corroborating sources;
  Medium = single reliable source or minor conflicts; Low = conflicting/uncertain).
- **Verification** = status of *GOL4 parity verification*. As of G0 everything is
  `Not started`. A feature may only move to `Verified` when measured against the original
  (emulator/native) with evidence linked. `Provisional` = implemented with ESTIMATED constants,
  not yet parity-confirmed.
- No feature is `Verified` at G0. The original has not been executed here.

Status legend: `Not started` → `Provisional` → `Verified` (or `Blocked` awaiting measurement).

> **G5 gameplay rescue (spike/g5-opus-gameplay-rescue, DESIGN, not parity).** The match
> layer carries owner-requested playability changes: directed passing + reception,
> sticky dribble, aimed shots, keeper reaction/dive, the switching policy + manual
> switch, the reworked AI shape/support/pressure, feedback FX/SFX and ORIGINAL team
> identities. They are classified **DESIGN**: product decisions, not measurements.
> They do not upgrade any row below to VERIFIED. Tuning: `src/data/feel.lua`;
> evidence and before/after numbers: `docs/evidence/g5-rescue/README.md`. Training
> mode (G1–G4) is byte-identical.
>
> **G5 slow-arcade spike (spike/g5-slow-arcade, DESIGN, not parity).** Three tempo
> profiles (Classic / Balanced / Fast = the rescue, unchanged) and two control modes
> (Auto / Captain). No value here is a reference measurement and no row below changes.
> Tuning: `src/data/profiles.lua`; evidence: `docs/evidence/g5-slow-arcade/README.md`.

## 1. Modes & screen flow

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| M-01 | Three main modes (League / Match / PK) | S1,S4,S6 | DOCUMENTED | High | G15,G17,G16 | Not started |
| M-02 | Title screen practice (control Kunio) | S5 | DOCUMENTED | Medium | G15 | Not started |
| M-03 | Menu confirm = A; START/SELECT pause | S1,S5 | DOCUMENTED | High | G1,G15 | Not started (G1: START-pause placeholder only; menus are G15) |
| M-04 | Player-count selection per mode | S1,S4,S6 | DOCUMENTED | High | G15,G18 | Not started |
| M-05 | Difficulty Easy/Normal/Hard | S1,S6,S11 | DOCUMENTED | High | G13,G15 | Not started |
| M-06 | League password continue/encode | S1,S3,S4 | DOCUMENTED | Medium | G17 | Not started |
| M-07 | Match conditions screen (stadium/surface/condition) | S1 | DOCUMENTED | High | G15 | Not started |
| M-08 | Weather submenu (↓ from conditions) | S1 | DOCUMENTED | High | G15,G12 | Not started |
| M-09 | 2×2-min halves + variable stoppage; clock never stops | S7,S8 | DOCUMENTED | Medium | G5,G17 | Provisional (G5: two 2-min halves, count-up clock runs through restarts, pause freezes; stoppage ESTIMATED) |
| M-10 | Stoppage-time formula | S7,S8 | UNKNOWN | Low | G5 | Provisional (G5: ESTIMATED 10s/goal capped 30s; exact formula Blocked on measurement) |
| M-11 | League tie → PK overtime | S4 | DOCUMENTED | Medium | G16,G17 | Provisional (G5: draw sets pk_hook transition only; full shootout G16) |

## 2. Pitch & camera

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| P-01 | Side-scrolling pitch larger than screen | S14,S17 | DOCUMENTED | High | G2 | Provisional (G2: 512×224 world + scrolling camera; dynamic scroll feel unmeasured) |
| P-02 | Pitch length/width, goal/area dimensions | S1 gallery (stills) | ESTIMATED | Low | G2 | Provisional (G2 geometry tagged ESTIMATED; exact dims Blocked on measurement) |
| P-03 | Coordinate system / axes / depth model | S1 gallery (stills) | DOCUMENTED | Medium | G2 | Provisional (G2: world↔screen projection + perspective lean screenshot-measured; origin/axes unmeasured) |
| P-04 | Camera scroll logic & clamping | S14,S1 gallery | UNKNOWN | Low | G2 | Provisional (G2: dead-zone follow + clamp implemented & replay-tested; logic/speed Blocked on measurement) |
| P-05 | Native render target 256×240 | hardware,S1 gallery | DOCUMENTED | Medium | G1,G2 | Provisional (256×240 integer-scaled canvas; screenshot-measured full frame; confirm by emulator) |
| P-06 | Boundaries / throw-in / corner geometry | S7,S1 gallery | UNKNOWN | Low | G2,G5 | Provisional (G2 playable box + clamp; G4 first-crossing contract; G5 throw-in/corner/goal-kick placement + swept goal-mouth/crossbar test; exact geometry Blocked) |

## 3. Movement

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| MV-01 | 8-dir walk | S1,S4,S10 | DOCUMENTED | High | G3 | Provisional (G3: 8-dir walk + facing/states, opposing-input cancel; speeds ESTIMATED) |
| MV-02 | Dash (double-tap direction) | S4,S9,S10 | DOCUMENTED | High | G3 | Provisional (G3: tick-based double-tap dash; window ESTIMATED) |
| MV-03 | Hustle/hyper-dash (double-tap again) | S4,S9,S11 | DOCUMENTED | High | G3 | Provisional (G3: chained double-tap hustle, capped; ESTIMATED) |
| MV-04 | Jump (A+B), directional/dashing jump | S1,S4,S9 | DOCUMENTED | High | G3 | Provisional (G3: A+B on fixed-point Z, directional/dashing takeoff, ground shadow; height/gravity ESTIMATED) |
| MV-05 | Double jump (A+B ×2) | S1 | DOCUMENTED | Low | G3 | Blocked (confirm; not implemented — may be jump-on-teammate/ball, no ball in G3) |
| MV-06 | Lane shift u/d while dashing | S4 | DOCUMENTED | Medium | G3 | Provisional (G3: up/down while dashing keeps gait = diagonal lane shift; speed ESTIMATED) |
| MV-07 | Crouch / get-up state | S4 | DOCUMENTED | Medium | G3,G8 | Provisional (G3: landing crouch + recovery; get-up after fall is G8) |
| MV-08 | Ground crawl (hold dir after dive) | S9,S10,S11 | DOCUMENTED | Medium | G8,G9 | Not started |
| MV-09 | Ball-riding movement | S9,S10,S17 | DOCUMENTED | Medium | G4,G9 | Not started |
| MV-10 | Piggyback/combine movement | S9,S10,S17 | DOCUMENTED | Medium | G9 | Not started |
| MV-11 | Run ranks A–D + surface×weather speed table | S2,S6 | DOCUMENTED | Medium | G3,G13 | Provisional (G3: dry run-rank ordering A>B=C=D run / A<B<C<D walk; magnitudes ESTIMATED; surface×weather table G11/G12) |
| MV-12 | Speeds/accel/jump gravity/tap windows (numbers) | — | UNKNOWN | Low | G3 | Blocked (measure; implemented as tagged ESTIMATED provisionals, not parity) |

## 4. Controls (context-sensitive)

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| C-01 | With-ball ground: A pass / B shoot / lifts / jumps | S1,S4,S9,S10 | DOCUMENTED | High | G4,G5 | Provisional (G4 pass/shot/float/heel-lift/jump-with-ball; G5 teammate-targeted pass + goal-targeted shot; constants ESTIMATED) |
| C-02 | Aerial: pass/shoot/header/flip | S4,S9 | DOCUMENTED | High | G9 | Not started |
| C-03 | Free-ball actions + diving header | S4,S9,S10 | DOCUMENTED | High | G4,G9 | Provisional (G4: free-ball first-touch pass/shoot; diving header G9) |
| C-04 | Teammate commands (A pass / B shoot / hold tackle) | S4,S9,S10,S11 | DOCUMENTED | High | G6 | Not started |
| C-05 | Opponent near: slide/shoulder/dropkick | S4,S9 | DOCUMENTED | High | G8 | Provisional (G4 minimal slide steal; G5 minimal shoulder power-compare + knockdown; dropkick G8) |
| C-06 | Opponent far: cut/block commands | S9,S10 | DOCUMENTED | Medium | G6 | Not started |
| C-07 | Ball-in-flight tornado/flip/dive | S4,S11 | DOCUMENTED | Medium | G9 | Not started |
| C-08 | On-ball / on-teammate action sets | S4,S9,S10 | DOCUMENTED | Medium | G9 | Not started |
| C-09 | Keeper control set | S4,S9,S10 | DOCUMENTED | High | G7 | Not started |
| C-10 | Input windows / reach / context thresholds (numbers) | — | UNKNOWN | Low | G3,G4,G8 | Blocked (measure; G4 AB_WINDOW/reach/radius implemented as tagged ESTIMATED provisionals) |

## 5. Ball

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| B-01 | Ground/aerial ball states, float/lift | S4,S9 | DOCUMENTED | High | G4 | Provisional (G4: fixed-point X/Y/Z, gravity/bounce/friction/drag, roll->rest, float/heel-lift; constants ESTIMATED) |
| B-02 | Only keeper catches by touch | S4 | DOCUMENTED | High | G4,G7 | Provisional (G4 field foot-control; G5 keeper catch (larger reach/height) implemented; full keeper G7) |
| B-03 | Pass/shoot speeds scale with stats | S4 | DOCUMENTED | Medium | G4,G13 | Provisional (G4: basic pass/shot impulses; stat-based power G13) |
| B-04 | Wet ball (blue) slows; mass grows in water | S4,S8 | DOCUMENTED | Medium | G4,G11,G12 | Provisional (G4: canonical wet hook + presentation blue tint; slow/mass mechanics G11/G12) |
| B-05 | Electrified ball shocks airborne players | S4,S8 | DOCUMENTED | Medium | G4,G12 | Provisional (G4: canonical electrified hook; shock mechanics G12) |
| B-06 | Sand buries ball; always slow | S1,S4 | DOCUMENTED | High | G4,G11 | Provisional (G4: canonical buried hook; sand mechanics G11) |
| B-07 | Puddle slip / mud swallow | S1,S8 | DOCUMENTED | Medium | G11,G12 | Not started |
| B-08 | Physics constants (gravity/bounce/friction/drag) | — | UNKNOWN | Low | G4 | Blocked (measure; implemented as tagged ESTIMATED provisionals, not parity) |
| B-09 | Possession pickup radius / dribble cadence | — | UNKNOWN | Low | G4 | Blocked (measure; implemented as tagged ESTIMATED provisionals, not parity) |

## 6. Goalkeeper & rules

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| GK-01 | Keeper immune to direct attacks; sends attackers flying | S4 | DOCUMENTED | High | G7,G8 | Not started |
| GK-02 | Keeper catch/block/withstand model | S4 | DOCUMENTED | Medium | G7 | Not started |
| GK-03 | Keeper sortie option (always/sometimes/never) | S1,S4 | DOCUMENTED | High | G7,G14 | Not started |
| GK-04 | No referee / no fouls | S7,S8 | DOCUMENTED | High | G5 | Provisional (G5: no foul/whistle enforcement; tackling free) |
| GK-05 | Set pieces: throw-in / corner / penalty | S7 | DOCUMENTED | Medium | G5,G16 | Provisional (G5: throw-in/corner/goal-kick implemented; penalty G16) |
| GK-06 | Own-area violent-retention penalty | S7,S8 | DOCUMENTED | Low | G5,G7 | Blocked (confirm trigger; not implemented in G5) |
| GK-07 | Goal detection / keeper AI frames / hitboxes | — | UNKNOWN | Low | G7 | Provisional (G5: swept goal-mouth + crossbar detection, minimal keeper position/catch/release placeholder; G5 F-08B: hold counted in real ticks (~0.75 s, release retried until the ball leaves) + distribution to a teammate >= GK_DIST_MIN away (safe clearance); full keeper G7, Blocked on measurement) |

## 7. Combat

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| CB-01 | Slide tackle steals ball | S4,S9 | DOCUMENTED | High | G8 (min G4) | Provisional (G4 minimal direct-transfer steal; G5 adds victim knockdown + keeper immunity; G5 F-07 adds forgiving human reach (ball OR carrier) + committed forward slide with active steal window, whiff recovery + anti-spam; G5 F-08: AI keeps the G4 ball-only 14 px instant reach but every attempt is committed (cooldown + recovery, hit or miss) and a successful AI steal places the ball at the stealer's feet (no pop-loose); AI never tackles an immune keeper; F-08 delta: AI tackle revalidated at execution (no stale-intent grace bypass / far-keeper self-knockdown / same-tick re-steal), invalid AI keeper attacks cancel without self-knockdown; full combat G8) |
| CB-02 | Shoulder/elbow tackle; strength decides | S4,S2 | DOCUMENTED | High | G8 | Not started |
| CB-03 | Drop kick (Jump+A) | S4 | DOCUMENTED | Medium | G8 | Not started |
| CB-04 | Knockdown/stun + recovery (few seconds) | S7,S4 | DOCUMENTED | Medium | G8 | Provisional (G5: minimal down + get-up crouch recovery; stun/strength model G8) |
| CB-05 | Cameroon body-stops ball | S2 | DOCUMENTED | Low | G8,G13 | Not started |
| CB-06 | Lightning stun | S4,S8 | DOCUMENTED | Medium | G8,G12 | Not started |
| CB-07 | Knockdown frames / hitboxes / strength formula | — | UNKNOWN | Low | G8 | Blocked (measure) |

## 8. Headers / overhead / special moves

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| SM-01 | Diving header | S4,S9,S10 | DOCUMENTED | High | G9 | Not started |
| SM-02 | Overhead/flip kick | S4,S9,S10 | DOCUMENTED | High | G9 | Not started |
| SM-03 | Aerial header shot | S4 | DOCUMENTED | High | G9 | Not started |
| SM-04 | Tornado kick (universal) | S4,S11 | DOCUMENTED | Medium | G9 | Not started |
| SM-05 | Double-team flip kick (strongest) | S4,S5 | DOCUMENTED | Medium | G9 | Not started |
| SM-06 | Move ID table 00–12,FF + ownership | S4,S9 | DOCUMENTED | High | G9,G13 | Not started |
| SM-07 | MortalDrible / ExplosiveAtk / Drill / TripleAccel / Tsubame / TornadoPunch inputs | S4,S11 | DOCUMENTED | Medium | G9 | Not started |
| SM-08 | Per-move frames/hitboxes/damage/paths | — | UNKNOWN | Low | G9 | Blocked (measure) |

## 9. Special shots

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| SS-01 | Special shot: jump apex + B, no direction | S4,S11,S12 | DOCUMENTED | High | G10 | Not started |
| SS-02 | Alternate directional shot (universal) | S4 | DOCUMENTED | Medium | G10 | Not started |
| SS-03 | Super/Power shot sequences (S2) | S2 | DOCUMENTED | Medium | G10 | Not started |
| SS-04 | Hyper Shoot (electrified, high contact) | S9,S11 | DOCUMENTED | Low | G10 | Blocked (mapping) |
| SS-05 | Difficulty affects success (Easy none; Hard Tsubame-only 100%) | S6,S11 | DOCUMENTED | Medium | G10,G13 | Not started |
| SS-06 | Teammate special via hold B | S9,S11 | DOCUMENTED | Medium | G6,G10 | Not started |
| SS-07 | Net-tear on angled super shot | S8 | DOCUMENTED | Low | G10,G19 | Not started |
| SS-08 | Keeper blind-spot glitch | S3 | DOCUMENTED | Low | G7,G10 | Not started |
| SS-09 | Apex window / probability / projectile constants | — | UNKNOWN | Low | G10 | Blocked (measure) |

## 10. AI / formations / commands

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| AI-01 | Control one captain; others AI | S6,S17 | DOCUMENTED | High | G6 | Provisional (G5: one controlled captain + auto-switch; minimal AI for the rest; G5 F-07: control stable during tackle attempts (pending-intent / mid-slide suppression, no ghost intents on handoff), drive stickiness + shot follow-through for attack building; G5 F-08: contextual AI gait (support/keeper walk, chaser-within-AI_CHASE_RADIUS/carrier dash) + gait governor (no permanent sprint / no inherited higher gait), AI_CHASE_RADIUS enforced, acquisition grace + per-player tackle cooldown + committed recovery, never tackle immune keeper, handoff gait normalization; F-08 delta: committed AI action kind revalidated at execution (grace/cooldown/immunity/reach), acquisition stamped at the transition, stale pass/shot intents cancelled; full tactical AI G6) |
| AI-02 | Formations 2-1-2 / 1-2-2 / 2-2-1 | S1,S2,S16 | DOCUMENTED | High | G6,G14 | Provisional (G5: 2-1-2 initial placement for both rosters; full formation/roaming system G6; conflict #1 resolved provisionally) |
| AI-03 | Free position reassignment + suitability face | S4,S7 | DOCUMENTED | Medium | G14 | Not started |
| AI-04 | Strategy options (offense/defense/keeper) | S1,S4,S5 | DOCUMENTED | Medium | G6,G14 | Not started |
| AI-05 | Play-zone ranks A–D roaming | S2 | DOCUMENTED | Medium | G6,G13 | Not started |
| AI-06 | Per-team tendencies (side preference, moves) | S2,S6 | DOCUMENTED | Medium | G6,G13 | Not started |
| AI-07 | AI decision weights / positioning / command latency | — | UNKNOWN | Low | G6 | Blocked (measure) |

## 11. Attributes / personalities

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| AT-01 | Four stats: Power/Shoot/Defense/Run-type | S4,S6 | DOCUMENTED | High | G13 | Not started |
| AT-02 | Nekketsu roster values (transcribed) | S2,S4 | DOCUMENTED | Medium | G13 | Not started (conflict #5; verify RAM) |
| AT-03 | Opponent rosters + super/power shot power | S2 | DOCUMENTED | Medium | G13 | Not started |
| AT-04 | Personalities (obedient/stubborn/disobedient/uncertain) | S2 | DOCUMENTED | High | G6,G13 | Not started |
| AT-05 | Mood index 0–15 @ RAM 0x05d0 + faces | S4 | DOCUMENTED | Medium | G13,G14 | Not started |
| AT-06 | Likes/hates per player | S2 | DOCUMENTED | Medium | G13,G14 | Not started |
| AT-07 | Stat→behavior formulas / mood curve / obedience probs | S4 (explicitly unknown) | UNKNOWN | Low | G6,G8,G13 | Blocked (measure) |

## 12. Surfaces & weather

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| W-01 | Surfaces grass/dirt/sand + humidity 0–4 | S1 | DOCUMENTED | High | G11 | Not started |
| W-02 | Sand = Guinea only, no rain, buries ball | S1,S4 | DOCUMENTED | High | G11 | Not started |
| W-03 | Ground condition Great→Terrible | S1,S4 | DOCUMENTED | High | G11,G15 | Not started |
| W-04 | Weather menu options (rain/wind/dir/storm/tornado) | S1 | DOCUMENTED | High | G12,G15 | Not started |
| W-05 | Wind affects ball flight + movement | S4,S8 | DOCUMENTED | High | G12 | Not started |
| W-06 | Rain accumulates water; puddles/mud | S1,S8 | DOCUMENTED | Medium | G12 | Not started |
| W-07 | Lightning stun + electrify ball + water conduction | S4,S8,S1 | DOCUMENTED | Medium | G12 | Not started |
| W-08 | Tornado suction + toss out of play | S4,S8 | DOCUMENTED | Medium | G12 | Not started |
| W-09 | Weather/surface numeric constants | — | UNKNOWN | Low | G11,G12 | Blocked (measure) |

## 13. Teams & progression

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| T-01 | 13 teams (Nekketsu + 12), 4 continents | S1,S2,S4,S6 | DOCUMENTED | High | G13 | Not started (conflict #4 resolved) |
| T-02 | Points-per-win by difficulty/team | S1 | DOCUMENTED | Medium | G17 | Not started |
| T-03 | Qualification gate (wins/points) | S1,S4,S7,S8 | DOCUMENTED | Low | G17 | Blocked (conflict #2) |
| T-04 | Cup bracket → final vs Italy | S4,S7 | DOCUMENTED | Low | G17 | Blocked (confirm) |
| T-05 | Cup password FF7 859 34D7 | S3 | DOCUMENTED | Medium | G17 | Not started |
| T-06 | Vs mode 6-team restriction | S4,S6 | DOCUMENTED | High | G15,G18 | Not started |
| T-07 | Per-team victory celebrations | S6 | DOCUMENTED | Medium | G13,G19 | Not started |
| T-08 | Travel intro animations (boat/plane) | S7 | DOCUMENTED | Low | G17,G19 | Not started |
| T-09 | Password encoding algorithm | — | UNKNOWN | Low | G17 | Blocked (measure) |

## 14. Locker room / management

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| L-01 | Locker room menu structure | S1 | DOCUMENTED | High | G14 | Not started |
| L-02 | Strategy editing per half | S1,S4,S7 | DOCUMENTED | High | G14 | Not started |
| L-03 | Talk/salary/phones/player-data | S1 | DOCUMENTED | Medium | G14 | Not started |
| L-04 | Gifts/items mood deltas (hex table) | S1 | DOCUMENTED | Medium | G14 | Not started |
| L-05 | Music select + sound test | S1,S3 | DOCUMENTED | Medium | G14,G19 | Not started |
| L-06 | No changes during a half | S7 | DOCUMENTED | High | G14 | Not started |
| L-07 | Mood delta math / reward formula / call contents | — | UNKNOWN | Low | G14 | Blocked (measure) |

## 15. PK & multiplayer

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| PK-01 | Alternating kicks, 8s per turn | S4 | DOCUMENTED | Medium | G16 | Not started |
| PK-02 | PK 1P vs CPU / 2P versus; conditions select | S1,S4 | DOCUMENTED | High | G16 | Not started |
| PK-03 | PK rounds / sudden death / shooter order | — | UNKNOWN | Low | G16 | Blocked (measure) |
| MP-01 | League 1–2 (2P keeper) | S1,S6 | DOCUMENTED | High | G18 | Not started |
| MP-02 | Match 2–4 (P3/P4 keepers) | S1,S4,S6 | DOCUMENTED | High | G18 | Not started (conflict #3) |
| MP-03 | Multitap; SELECT-on-3 absolute pause | S3 | DOCUMENTED | Medium | G18 | Not started |
| MP-04 | Input mapping for 4 controllers | — | UNKNOWN | Low | G18 | Blocked (measure) |

## 16. Art / animation / audio

| ID | Feature | Evidence | Class | Conf. | Milestone | Verification |
|---|---|---|---|---|---|---|
| AR-01 | Super-deformed proportions, distinct faces | S7,S1 gallery | DOCUMENTED | Medium | G19 (min G2) | Provisional (G2 sprite; G3 directional set + idle/walk/run/jump/land animation; distinct faces G19) |
| AR-02 | Sprite reuse from Downtown Nekketsu | S7 | DOCUMENTED | Low | G19 | Not started (clean-room: do not copy) |
| AR-03 | Weather/surface visual effects | S1,S8 | DOCUMENTED | Medium | G11,G12,G19 | Not started |
| AR-04 | Selectable BGM; composers Sawa/Urabe | S1,S6 | DOCUMENTED | Medium | G19 | Not started (original audio only) |
| AR-05 | Sprite px sizes / palettes / frame counts / durations | S1 gallery (stills) | ESTIMATED | Low | G19 | Provisional (G3 16×24 directional set; G4 8×8 ball + action poses; G5 down pose + team/keeper kits + 5×7 pixel font + three-panel HUD; frame counts/cadence ESTIMATED, Blocked on measurement) |
| AR-06 | SFX/BGM track list & tempos | — | UNKNOWN | Low | G19 | Blocked (measure) |

---

## Summary

- **Total tracked features:** 100+ across 16 areas.
- **VERIFIED:** 0 (no original execution yet).
- **DOCUMENTED:** majority of behavioral/structural features (High/Medium confidence).
- **UNKNOWN / Blocked:** all numeric constants, formulas, frame data, and the conflicting
  gates (qualification, stoppage, special-shot mapping). These require the measurement
  pipeline before any `Verified` status.
- **Conflicts logged:** #1 formations, #2 qualification, #3 player count, #4 roster,
  #5 stat transcription, #6 shot terminology (see `REFERENCE_SOURCES.md`).

**Next action for parity:** stand up the measurement harness (`MASTER_PLAN.md`), obtain
owner-provided emulator evidence for the Blocked rows, then promote rows to `Provisional`
as implemented and to `Verified` only with recorded measurement evidence.

**G1 note (2026-12-13):** the measurement harness scaffold now exists (`tools/`,
synthetic fixtures only; no reference measurements performed yet). G1 adds foundation
only — the sole verification change is P-05 → `Provisional` (256×240 canvas implemented,
still ESTIMATED until measured). No gameplay parity is claimed by G1.

**G2 note (2026-12-13):** pitch & camera implemented with **provisional (ESTIMATED)** geometry
and a deterministic scrolling camera; P-01..P-06 and AR-01/AR-05 move to `Provisional`.
Presentation character (256×240, ≈188-row playfield + HUD band, 8-row dither mowing bands,
perspective lean, grid-net goals, ≈16×24 SD sprites) is **DOCUMENTED screenshot-measured**
from S1 gallery stills via `tools/measure_pitch.py`; it is NOT VERIFIED (no emulator run).
All dynamic constants (pitch length, dead zone, scroll speed, vertical range) remain
UNKNOWN/ESTIMATED pending measurement queue #1. No parity is claimed.

**G2 review remediation (2026-12-13, PR #3):** independent review returned CHANGES REQUESTED;
the following visual corrections were made within G2 scope (no G3 work):
- **F-01** goal cages rebuilt with height/depth, posts, crossbar divider, double white frame +
  dark outline and fine grid net (DOCUMENTED character, S21 frames 02/05/06); camera horizontal
  endpoint clamps now derived from **projected** goal geometry so goals are not clipped. New
  framing/projection/occlusion regression tests. `g2-scroll` golden hash regenerated
  (921a6ce0 → 70d1abed) because the clamp legitimately changed; g1 hashes unchanged.
- **F-02** penalty D moved to the **outer box edge**, bulging away from the goal (S21 03/05/06);
  radius provisional (28). Corner arcs not evidenced → not added.
- **F-02b** (final narrow remediation) the D bulge direction was still reversed (arc inside the
  box). Corrected: left-goal D uses angles −π/2..π/2 (bulges right), right-goal D π/2..3π/2
  (bulges left). The arc geometry is now a pure production helper (`pr.penalty_arc`) and the
  regression test samples **it** instead of duplicating the angle choice.
- **F-03** pause presentation made completely stationary (constant render alpha while paused);
  regression test pauses mid-scroll and checks presentation across render updates.
- **F-04** partially visible scrolling grass stripes now rendered; world-space continuity kept;
  targeted regression test.
- **F-05** representative static player sprite redrawn (larger expressive head, compact muscular
  body, separated limbs, shading, strong outline, ground contact). Directional/animation = G3/G19.
- **F-06** (final narrow remediation) near-touchline framing: the controlled player's lower body
  was hidden behind the HUD at the near playable boundary. Added **provisional** near-side grass
  runoff (`RUNOFF_NEAR = 16`, ESTIMATED — sized from sprite/shadow presentation extents, not
  measured) and extended the bottom camera clamp accordingly; the full player, ground shadow and
  near touchline now stay above the HUD with grass visible below the line. Targeted framing
  regression test drives the sim to the near boundary and checks the production presentation
  extents. **No golden hash changes**: no committed replay reaches the near clamp (g2-scroll
  camera-y trace stays within 0..18), so g1-smoke / g1-four-player / g2-scroll are all unchanged.
- **Visual direction** default stadium corrected to **grass runoff** (stands/crowd kept only as an
  optional non-reference `SHOW_STANDS` variant, default off). Striped grass + black HUD retained.
All corrections remain DOCUMENTED-character / ESTIMATED-quantities; **no parity is claimed and
nothing is VERIFIED** (no emulator run). Evidence: `docs/evidence/g2/` (regenerated renders).

**G3 note (2026-12-13):** player movement & animation implemented with **provisional (ESTIMATED)**
constants (`src/data/movement.lua`). MV-01/02/03/04/06/07/11 move to `Provisional`; MV-05 (double
jump) stays `Blocked (confirm)` and is not implemented; MV-12 (numeric constants) stays
`Blocked (measure)`. AR-01/AR-05 updated for the directional sprite set + animation. The movement
*model* (8-dir walk, double-tap dash, chained hustle, A+B jump on a Z axis with ground shadow,
landing crouch, dry run-rank ordering, lane shift) is **DOCUMENTED** (S1/S2/S4/S9/S10/S11); every
speed/accel/tap-window/jump constant and animation cadence is **ESTIMATED**, pending measurement
queue #2. Reference stills (S21) were studied offline for pose character only (never committed).
Accessible primary sources (S1/S2) were re-fetched; S9/S10/S11/S19 are behind a network-approval
gate and could not be re-fetched (G0 transcriptions stand). **No emulator run; no parity claimed;
nothing VERIFIED.** Golden hashes regenerated for the intentional movement + canonical-state (v3)
change; new `g3-movement` / `g3-jump` replays added. Evidence: `docs/evidence/g3/` (directional &
animation contact sheets, walk/sprint/jump screenshots, gameplay GIF).

**G3 review remediation (2026-12-13, PR #4):** independent review returned CHANGES REQUESTED;
the following narrow corrections were made within G3 scope (no asset redesign, no G4 work):
- **F-01** `run_rank` is now canonical (stable integer code A–D→1–4) and validated at world
  creation, since it drives speed and is settable via `sim.new(opts.ranks)`. Audited the new
  movement fields: `last_dir_tick` (F-03 idle-decay reference) is also future-affecting and now
  canonical; render-only `px/py/pz` remain excluded. Serialization bumped **v3→v4**; all golden
  hashes regenerated (at minimum from the v4 fields). Regression: different ranks hash differently
  at tick 0 and diverge under identical inputs; identical ranks stay deterministic.
- **F-02** deterministic pause/resume input semantics: on resume, stale tap memory is cleared and
  a held direction is seeded to walk (held movement works after pause); an established pre-pause
  gait persists while held; A+B held during pause does not re-jump. G2 pause presentation stability
  preserved. Regressions for idle/walking/dashing/airborne resume.
- **F-03** sustained-dash hustle escalation: a single re-press of the same direction maintains the
  established tier, so a dash held longer than `TAP_WINDOW` still hustles on the next double-tap
  (documented "double-tap again while dashing", S9/S11); a new direction resets to walk; sustained
  idle decays the tier. Regressions for sustained-dash escalation, release/cancellation, direction
  change and timeout. The escalation shape is DOCUMENTED; maintain/decay thresholds ESTIMATED.
All corrections remain DOCUMENTED-character / ESTIMATED-quantities; **no parity claimed, nothing
VERIFIED** (no emulator run). Existing visual evidence scenarios are byte-identical after the fixes
(no runtime change to them); `docs/evidence/g3/` unchanged. Goldens: g1-smoke `f72a8c4b`,
g1-four-player `151e61ba`, g2-scroll `5f0b7d35` (camera trace unchanged), g3-movement `8a7dc1d2`,
g3-jump `0ad149c4`.

**G4 note (2026-12-14):** ball physics & dribbling implemented with **provisional (ESTIMATED)**
constants (`src/data/ball.lua`, `src/sim/ball.lua`). B-01/02/03/04/05/06, C-01/03/05, CB-01 and
AR-05 move to `Provisional`; B-08/09 and C-10 (numeric constants) stay `Blocked (measure)`. The ball
*model* (ground/aerial states, gravity/bounce/friction/drag, float/heel-lift, height-aware grounded
pickup with deterministic nearest/lowest-id tie-break, kicker lock, control-radius loss, dribble
touches per gait, jump-with-ball carry, minimal slide-tackle steal, A+B context precedence, wet/
electrified/sand hooks, out-of-play hook) is **DOCUMENTED** (S1/S2/S4/S9/S10); every physics/impulse/
radius/cadence/window constant and the ball sprite size/cadence are **ESTIMATED**, pending measurement
queue #3. Accessible primary sources (S1/S2) were re-fetched and re-confirm the context map, the
toward-goal+A+B lift, and the sprint-jump-with-ball sequence; S9/S10/S11/S19 remain behind a
network-approval gate (G0 transcriptions stand). **No emulator run; no parity claimed; nothing
VERIFIED.** Canonical serialization grew **v4→v5** (ball block + per-player action-intent fields);
all G1–G3 golden hashes regenerated for the serialization change ONLY — verified byte-identical
player+camera state when the v5 additions are stripped (the ball starts at rest clear of every
G1–G3 replay path; no G1–G3 replay acquires or kicks it). The g2-scroll camera trace is unchanged.
New `g4-ball-physics` / `g4-dribbling` / `g4-possession-transfer` replays added; all hashes
independently re-verified with exact-integer Python. G3 movement is unchanged when the player has no
ball. Evidence: `docs/evidence/g4/` (ball rolling contact sheet, action poses, dribble/pass/shot/
flight/bounce/float/heel-lift/jump-with-ball/transfer/tackle screenshots, gameplay GIF).

**G4 review remediation (2026-12-14, PR #5):** independent review returned CHANGES REQUESTED; the
core ball architecture, canonical state, basic possession, original ball art and G4 scope were
accepted. The following narrow corrections were made within G4 scope (no asset redesign, no G5 work):
- **F-01 (P1)** diagonal dribbling control: `DRIBBLE_REACH` is now a EUCLIDEAN lead — diagonal touch
  targets scale each axis by `DIAG_LEAD = 181/256 ≈ 1/√2` (PROVISIONAL/ESTIMATED, queue #3). The
  per-axis reach previously placed the diagonal target 14.14 px ahead, outside the 14 px Euclidean
  `CONTROL_RADIUS`, so ordinary straight diagonal dash/hustle dribbling inherently lost possession
  (reproduced in the actual sim: loss at tick 17–18 without turns or opponents). New regression matrix
  asserts **per-tick possession retention and owner-ball distance** for all 8 directions ×
  walk/dash/hustle through the real simulation; sharp-turn control loss at speed is preserved; the
  approved G3 movement model (incl. provisional `movement.DIAG = 1`) is unchanged.
- **F-02 (P2)** action eligibility consistency: the minimal slide-tackle steal now requires a
  **grounded carrier** and a ball at foot-control height (z ≤ `PICKUP_MAX_Z`) — a grounded slide
  cannot steal an airborne carrier's carried ball. All A/B/A+B ball actions (pass, shot, first touch,
  float, heel lift, jump-with-ball, steal) share one eligibility contract: grounded + landing
  recovery complete + action recovery complete. Ordinary grounded tackle behavior preserved; no
  aerial combat or advanced tackling (G8/G9). Focused regressions added.
- **F-03 (P2)** reliable out-of-play contract for G5: the FIRST free-ball boundary crossing is
  recorded deterministically with side, clamped crossing position, elevation, tick and last-touch
  player identity (`out_x/out_y/out_z/out_player`, `last_touch`); a pending event is never
  overwritten or silently lost before consumption; `ball.consume_out()` defines explicit
  consumption/reset semantics; simultaneous corner crossings resolve to the goal-line side
  (PROVISIONAL rule, G5 may refine via last-touch). Possessed-ball clamping records no event
  (carrier-dribble-out is a G5 rules decision, original UNKNOWN). All event fields are canonical:
  serialization **v5→v6**. No scoring/throw-ins/corners/match rules implemented (G5).
- **CI** macOS dependency removed from the critical path: the headless matrix is split into
  per-platform jobs; macOS tries the standard GitHub-hosted `macos-15-intel` runner (the arm64
  `macos-latest` queue repeatedly never acquired a runner — confirmed infrastructure issue, zero
  executed steps). The Linux LÖVE smoke depends only on the Linux headless result; the Linux/Windows
  hash comparison runs independently of macOS availability; the full cross-platform comparison is
  separately reported and explicitly requires every expected hash artifact — missing/cancelled/
  skipped evidence is never reported as success, and macOS unavailability is reported as an
  infrastructure blocker (owner runs exact-HEAD native Apple Silicon acceptance; any CI exception
  needs explicit owner approval). A new representative `g4-smoke` runtime replay (ball actions +
  possession, incl. diagonal dribble and a boundary out event) is gated headless ↔ LÖVE alongside
  the G1 smoke; the stale `g2-screenshots` artifact is renamed `g4-screenshots`. GitHub-hosted
  runners only.
All corrections remain DOCUMENTED-character / ESTIMATED-quantities; **no parity claimed, nothing
VERIFIED** (no emulator run). Canonical v6 goldens regenerated for the serialization change ONLY:
all eight committed replays verified behaviorally byte-identical (stripping the v6 additions
reproduces each G4 v5 hash exactly; independently re-verified with exact-integer Python). The F-01
fix changes the `g4-dribbling` mid-trace (ticks 162–211, diagonal lane shift now controlled) but its
final rest state converges, so its v5 hash was already unchanged; the F-02 gates never fire in any
committed replay. Goldens: g1-smoke `5e9c26ab`, g1-four-player `1ac6df94`, g2-scroll `ab13b8e5`
(camera trace unchanged), g3-movement `4acd9fe8`, g3-jump `8e8a4095`, g4-ball-physics `c01f52d5`,
g4-dribbling `b107736f`, g4-possession-transfer `28b07ba2`, g4-smoke `55a1f446`. 393 headless tests.
Existing visual evidence byte-identical after regeneration; new `dribble_diagonal.png` evidences the
F-01 fix. Evidence: `docs/evidence/g4/`.

**G5 note (2026-12-14):** first playable match implemented on the G1–G4 foundations. Two
6-player rosters (Nekketsu human vs Korea CPU, documented 2-1-2 shape; names/numbers/stats
DOCUMENTED-as-transcribed, G13 verifies RAM), one controlled captain + auto-switch, minimal
deterministic AI (shape-holding teammates, single nearest chaser, carrier dribble/pass/shoot,
defensive recovery), minimal keepers (line positioning + catch + release, immune to attacks),
minimal combat (slide-steal knockdown + shoulder power compare + get-up). Deterministic match
state machine (kickoff/play/goal/restart/half-time/full-time), never-stopping count-up clock +
PROVISIONAL stoppage (10s/goal cap 30s), pause freezes time, win/lose/draw + PK hook + rematch.
Goal detection uses the **swept goal-line crossing** with mouth + crossbar-height test (own goals,
exactly-once scoring); throw-ins/corners/goal kicks consume the G4 out contract once. Three-panel
pixel-font HUD inspired by the S21 layout (player cards + ▶ switch arrow, half-flag + clock + mini
pitch, GOAL! band) + controlled-player marker; technical readout debug-only (F3). M-09/10/11,
P-06, GK-04/05/07, AI-01/02, CB-01/04, C-01/05, B-02, AR-05 move to `Provisional`; GK-06 stays
`Blocked`. All match/AI/keeper/combat constants are **ESTIMATED** (queues #1/#3/#4/#6); the model
is DOCUMENTED (S1/S2/S4/S6/S7/S8/S17) and the HUD character SCREENSHOT-MEASURED (S21). **No
emulator run; no parity claimed; nothing VERIFIED.** Canonical serialization **v6→v7**
(controllers/controlled + match block + per-player team/AI/combat + ball swept-line record); all
nine G1–G4 goldens regenerated for the serialization change ONLY — verified byte-identical when
the v7 additions are stripped (independently re-verified with exact-integer Python). New G5
replays: g5-kickoff `70421c44`, g5-human-goal `2b666bb9`, g5-ai-goal `de6c97d0`, g5-setpieces
`65b1ab34`, g5-fullmatch `9fdb50d9`, g5-smoke `2b666bb9`. G1–G4 v7 goldens: g1-smoke `7196176e`,
g1-four-player `8dee6179`, g2-scroll `a542fcec`, g3-movement `433472cf`, g3-jump `90ade28d`,
g4-ball-physics `a7bfcefc`, g4-dribbling `31eba5f9`, g4-possession-transfer `5205974a`, g4-smoke
`ae40da78`. **435 headless tests** incl. a multi-seed full-match soak (8 seeds terminate cleanly,
goals == goal-events, no softlock). Evidence: `docs/evidence/g5/` (kickoff/play/pass/shot/save/
goal/score/half-time/full-time screenshots + gameplay GIF).

**G5 review remediation (2026-12-14):** six findings (F-01..F-06) corrected within the existing G5
Draft PR — no G6 work, no CI redesign, no HUD/asset redesign. (F-01) incapacitated players can no
longer act / pick up / be switched to; knockdown consistently drops the ball and clears stale intents;
held movement re-baselines after recovery. (F-02) physical controller edge history is separated from
AI entity history (canonical copy), so control handoffs never fabricate pass/shot/jump/dash/hustle and
held movement stays responsive; held direction works across kickoff/restart/half-time; non-live phases
freeze the ball coherently and FULLTIME continues no gameplay / never changes the result; pause/resume
preserved. (F-03) keeper box clamp uses ordered bounds (mirrored positioning + interception verified on
both sides, both halves; placeholder scope, full keeper G7). (F-04) canonical serialization **v7→v8**
adds controller history, formation identity and the first-half kickoff team; AI midpoints use explicit
integer halving; integer-only fields asserted across a full match. (F-05) second-half kickoff tracked
via `first_kick_team` (opposite team regardless of goals; 0/1/2/3-goal regressions). (F-06) targeted
passes/shots snap to the nearest kick octant (22.5° boundary) instead of per-axis signs; pass reception
requires a distinct intended teammate; human-goal evidence verifies the scorer was under human control
at the decisive shot; separate AI-scoring scenario retained; training G4 kicks untouched.
All corrections remain DOCUMENTED-character / ESTIMATED-quantities; **no parity claimed, nothing
VERIFIED** (no emulator run). Canonical v8 goldens regenerated: the nine G1–G4 replays are
**serialization-only** changes (stripping the v8 additions reproduces each G5 v7 hash exactly;
independently re-verified with exact-integer Python). G5 replays change from both v8 and the behavior
fixes; `g5-fullmatch` bound 17000→20000 ticks (accurate targeting → more AI goals vs idle → stoppage cap
in both halves = 18180 ticks; FULLTIME frozen). Goldens: g1-smoke `b027dbfe`, g1-four-player `1c2644e9`,
g2-scroll `afb0debc` (camera trace unchanged), g3-movement `95cd2e7f`, g3-jump `0d15c731`,
g4-ball-physics `58c49628`, g4-dribbling `c27088c5`, g4-possession-transfer `f3da879a`, g4-smoke
`a564fbe8`, g5-kickoff `2cb22070`, g5-human-goal `cdb212dd`, g5-ai-goal `50ac5175`, g5-setpieces
`21c99a0d`, g5-fullmatch `fbb9526c`, g5-smoke `cdb212dd`. **485 headless tests** incl. dedicated
F-01..F-06 regressions; 12-seed full-match soak terminates cleanly (goals == goal-events). LÖVE runtime
↔ headless hashes agree (G1/G4/G5). Evidence regenerated: `docs/evidence/g5/`.

**G5 F-07 tackling playability (2026-12-15, owner N4 FAIL remediation):** the owner found stealing
with Z excessively difficult during actual gameplay (N4; N1–N3/N5–N8 PASS on reviewed HEAD
`b94f35f`). Headless investigation (`tools/tackle_probe.lua`) classified the difficulty as BOTH
restrictive tuning AND technical defects: (a) the steal was a single-tick check after the 3-tick A+B
combo delay, measured to the BALL only (14 px) while the dribble lead puts the ball up to 10 px ahead
of a fleeing carrier — effective chase reach ~4 px; (b) failed attempts produced NO slide pose, no
movement and no recovery (zero feedback, free spam); (c) auto-switch could yank control on the press
tick or mid-window, and a pending A ghost-fired from the outgoing player (verified 1→2→1 flap).
Remediation (smallest effective changes, match-mode human-controlled ONLY; all values PROVISIONAL /
ESTIMATED in `src/data/match.lua`, measurement queue #4/#6; **no parity claimed, nothing VERIFIED**):
- **Forgiving human reach** `HUMAN_TACKLE_RANGE=18` px to the ball OR the carrier; a successful steal
  places the ball at the tackler's feet (no control-radius pop-loose) and stops the lunge.
- **Committed forward slide** (`SLIDE_TRIGGER=28`, `SLIDE_SPEED=3.0`, `SLIDE_ACTIVE=8`): an A press
  near an opposing carrier commits a visible forward lunge whose active window re-checks contact
  every tick (reference-informed slide character; exact original reach/frames UNKNOWN, G8).
- **Fair recovery + anti-spam** (`SLIDE_RECOVER=10`): the action gate eats presses during recovery;
  a whiff costs the full commitment. Incapacitated players never slide; knockdown cancels a slide.
- **Stable control**: no auto-switch while an A/B intent is pending or a slide is active; handoffs
  clear the outgoing player's pending intents (no ghost tackles); possession-follow still hands
  control to the stealer/receiver.
- **Attack-building switching** (owner addendum): while the human holds a direction, control only
  yields to a teammate under HALF the distance to the ball (`SWITCH_DRIVE_RATIO=4`, far-yield
  suppressed); control stays with the kicker while their own shot/float is airborne (follow-through).
- **Preserved contracts**: keeper immunity (immediate AND through the window), airborne-carrier
  eligibility, knockdown/get-up recovery, deterministic fixed-point sim. **AI difficulty unchanged**
  (AI keeps the G4/G5 ball-only 14 px instant steal, never slides); **training G1–G4 byte-identical**.
Canonical serialization **v8→v9** (`p.slide`, future-affecting). Goldens: 14 of 15 committed replays
are **serialization-only** (stripping `p*.slide` reproduces each v8 hash exactly, independently
re-verified with exact-integer Python); `g5-setpieces` also changes behaviorally (drive stickiness
keeps control on the driving player; throw-in semantics unchanged). New `g5-tackling` golden replay
(full-AI chase steal via the active window, seed 7) + `tests/test_tackle.lua` (26 regressions:
directions × gaits × stationary/moving, whiff/recovery/spam, keeper/airborne/incapacitation, control
stability, AI-unchanged, training-unchanged). **514 headless tests**; 12-seed soak clean; LÖVE runtime
↔ headless hashes agree (G1/G4/G5). Evidence: `docs/evidence/g5/tackling.gif` (miss + steal vs moving
carriers, native engine) + `docs/evidence/g5/f07-native/` (focused native N4 retest through the real
interactive scene: 37 human steals / 20 slides / 17 whiffs, 29 switches, FULLTIME 10–0; agent-scripted,
owner macOS N4 retest outstanding). Full combat remains G8; PR #6 stays Draft.

**G5 F-08 / F-08B AI fairness, match pace, attack-building & goal-mouth recovery (2026-12-18, owner
blocking-feedback remediation):** the owner found (F-08) opponents sprinting constantly and the human
unable to develop an attack or activate sprint before an immediate re-steal, and (F-08B) the ball stuck
near the goal with opponents repeatedly slide-tackling an immune keeper. Headless investigation
(`tools/f08_probe.lua`, identical seeds 1–6 + reproducible input policies) confirmed: `ai.update`
requested `GAIT_DASH` for every AI entity (team-2 dash+hustle 70.0% of live ticks); `AI_CHASE_RADIUS`
was never enforced (5052 chaser dash-ticks beyond it); no reaction delay / tackle cooldown (first AI
tackle 1 tick after a human acquisition, 844 attempts); `gk_decide` incremented `ai_hold` per
`AI_DECIDE_TICKS` so `GK_HOLD_TICKS=45` became a ~7.5 s hold (mean 6.94 s, max 82.5 s); 2278 AI tackles
on the immune keeper (2187 attacker knockdowns); AI steals did not place the ball at the new owner's
feet (pop-loose ping-pong). Remediation (smallest effective changes, match-mode AI only; all values
PROVISIONAL / ESTIMATED in `src/data/match.lua`, measurement queue #6; **no parity claimed, nothing
VERIFIED**):
- **Contextual gait + governor**: support / positioning / keeper WALK; only the active chaser within
  `AI_CHASE_RADIUS` and the carrier DASH; a gait governor downshifts inherited higher gaits (no
  permanent sprint, no handoff dash/hustle leak). AI never hustles in G5. `AI_CHASE_RADIUS` enforced.
- **Fair pressure**: `AI_SETTLE_TICKS=24` acquisition grace, `AI_TACKLE_COOLDOWN=30` per player,
  committed `AI_TACKLE_RECOVER=10` on every attempt (hit or miss); AI never tackles an immune keeper.
- **Attack-building**: the grace gives a real window to accelerate / dribble / pass after a steal or
  reception; handoffs normalize inherited gait to walk (responsive G3 double-tap sprint preserved).
- **F-08B**: keeper hold in real ticks (release retried until the ball leaves) + distribution to a
  teammate `>= GK_DIST_MIN=30` px away; AI steals place the ball at the stealer's feet.
- **Preserved**: G1–G4 training byte-identical (new fields inert in training); human G3 + F-07 slide
  contract; keeper immunity; AI still competent (5–19 goals/match vs idle; 12-seed soak clean).
Canonical serialization **v9→v10** (`p.ai_tackle`, `p.ai_gait`, `ball.settle`, future-affecting). The
nine G1–G4 goldens are **serialization-only** (stripping the v10 additions reproduces each v9 hash
exactly, independently re-verified with exact-integer Python); the seven G5 goldens change behaviorally
(`g5-ai-goal` window 700→1000 ticks for the fairer pace; `g5-tackling` re-authored seed 7→11 to keep the
F-07 window-steal demonstration). **531 headless tests** incl. 15 dedicated F-08/F-08B regressions;
12-seed soak clean; LÖVE runtime ↔ headless hashes agree. Before/after: team-2 AI dash+hustle 70.0%→13.8%,
chase-radius violations 5052→0, AI tackle attempts 844→35, first AI tackle after human gain min 1→20
ticks, keeper hold 6.94 s→0.65 s, AI tackles on immune keeper 2278→0, human pass receptions 293→483.
Evidence: `docs/evidence/g5/f08-native/` (probe before/after + focused native session through the real
interactive scene: 133 steals / 239 sprints / 85 passes / 24 receptions / 128 shots, FULLTIME 23–1;
agent-scripted, owner macOS native acceptance outstanding). Full tactical AI remains G6; PR #6 stays Draft.

**G5 F-08 delta review (2026-12-18, independent reviewer CHANGES REQUESTED → remediated):** the reviewer
reproduced three stale-intent failures with controlled Lua fixtures: (1) a delayed AI tackle bypassed a
NEW carrier's acquisition grace; (2) a delayed AI tackle knocked the attacker down against a far immune
keeper; (3) a human steal was re-stolen by an older AI intent resolving later in the SAME tick (both the
human and the original carrier downed). Root cause: AI tackle eligibility was checked in `ai.decide()`
but not revalidated at action resolution (`AB_WINDOW` ticks later), and the acquisition stamp landed only
after all same-tick actions/pickup resolved. Minimal correction (F-07 mechanics + F-08 tuning unchanged,
no rebalance): record the committed AI action kind (`p.ai_intent` = PASS/TACKLE/SHOOT); revalidate tackle
eligibility AT EXECUTION (current carrier, acquisition grace, cooldown, keeper immunity, height, reach);
stamp the acquisition grace at the actual possession transition (human steal + AI steal) so later
same-tick actions see it; cancel stale AI pass/shot intents (no unintended tackle/shoulder); cancel
invalid AI keeper attacks WITHOUT self-knockdown (human keeper-immunity contract preserved). Canonical
**v10→v11** (`p.ai_intent`, future-affecting, inert 0 in training). **All 16 committed replays are
serialization-only over v10** (stripping `p*.ai_intent` reproduces each v10 hash exactly; Python-verified)
— the stale-intent bugs do not manifest in the committed timelines. **537 headless tests** (6 new delta
regressions covering the three failures, stale pass/shot, and a valid tackle after protection expires);
12-seed soak clean; probe metrics unchanged (team-2 AI dash+hustle 13.9%, AI tackle attempts 36, first AI
tackle after human gain min ~24 t, keeper hold 0.63 s, immune-keeper tackles 0). Evidence refreshed in
`docs/evidence/g5/f08-native/`. Owner macOS native acceptance outstanding; PR #6 stays Draft.
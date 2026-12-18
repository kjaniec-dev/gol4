# G5 F-08 / F-08B — AI fairness, match pace, attack-building & goal-mouth recovery

Owner **blocking** native feedback after F-07 (two findings, remediated together in G5):

- **F-08:** opponents appeared to sprint constantly; the human could not develop an
  attack or activate sprint before the opponent immediately stole the ball. The match
  did not feel fair or enjoyable.
- **F-08B:** the ball became stuck near the goal; opponents repeatedly slide-tackled an
  immune goalkeeper without gaining possession; the human could not acquire the ball for
  several seconds; on recovery the AI immediately stole it and scored.

This directory records the headless investigation/reproduction, the deterministic
before/after measurements, and a focused **native LÖVE 11.5 runtime** acceptance session
(agent-scripted) through the real interactive match scene.

## Confirmed baseline defects (HEAD `9aa9b671`)

1. `ai.update` requested `GAIT_DASH` for **every** AI entity regardless of role/situation
   → permanent sprinting (team-2 AI dash+hustle **70.0%** of live ticks).
2. `AI_CHASE_RADIUS = 200` was defined but **never enforced** (5052 chaser dash-ticks
   beyond it across 6 seeds).
3. No defensive reaction delay / tackle cooldown: the AI re-tackled instantly and for
   free (first AI tackle attempt **1 tick** after a human acquisition; 844 attempts).
4. `gk_decide` incremented `ai_hold` once per `AI_DECIDE_TICKS = 10`, so `GK_HOLD_TICKS
   = 45` produced a **~7.5 s** hold (measured mean 6.94 s, max 82.5 s) instead of 0.75 s.
5. AI repeatedly tackled the **immune goalkeeper** (2278 attempts, 2187 attacker
   knockdowns) — a revolving door of downed attackers congesting the goal mouth.
6. AI tackle transfers (`ball.give`) did **not** place the ball at the new owner's feet →
   control-radius pop-loose / possession ping-pong near the goal.
7. Control handoffs could leak a higher AI gait (dash/hustle) into the human entity.

## Correction (minimal, deterministic; all tuning PROVISIONAL / ESTIMATED)

- **Contextual AI gait:** support / positioning / keeper WALK; only the active chaser
  (within `AI_CHASE_RADIUS`) and the carrier DASH. A **gait governor** downshifts any
  inherited higher gait, so no entity sprints permanently. AI never hustles in G5.
- **`AI_CHASE_RADIUS` enforced:** the nearest chaser sprints only inside it; beyond, it
  walks to reposition.
- **Fair defensive pressure:** `AI_SETTLE_TICKS = 24` acquisition grace (no AI tackle on
  a carrier that just gained the ball), `AI_TACKLE_COOLDOWN = 30` per player, and a
  committed `AI_TACKLE_RECOVER = 10` on every attempt (hit **or** miss). AI **never**
  tackles an immune keeper.
- **Attack-building:** the grace gives the human a real window to accelerate / dribble /
  pass after a steal or reception; handoffs normalize inherited gait to walk so sprint
  activation stays responsive (G3 double-tap contract preserved).
- **F-08B:** keeper hold counted in **real ticks** (release retried until the ball leaves);
  keeper distributes to a teammate `>= GK_DIST_MIN = 30` px away (safe clearance, not into
  a crowd); AI steals **place the ball at the stealer's feet** (no pop-loose).
- **Preserved:** G1–G4 training byte-identical (new canonical fields inert in training);
  human G3 movement + F-07 slide contract; keeper immunity; AI still competent
  (5–19 goals/match vs an idle human; 12-seed soak clean).

Canonical serialization **v9 → v10** (`p.ai_tackle`, `p.ai_gait`, `ball.settle`).

## Delta review (independent reviewer CHANGES REQUESTED → remediated)

The reviewer reproduced three stale-intent failures with controlled Lua fixtures on the initial
F-08 delivery (`adca5c1`):

1. A delayed AI tackle (committed at tick 62, resolved at 65) stole from a human teammate who had
   acquired at tick 62 — bypassing the 24-tick acquisition grace.
2. The same pending tackle, with a goalkeeper acquiring 111 px away, knocked the AI attacker down
   (`down_timer=60`) despite being nowhere near the keeper.
3. A human steal was re-stolen by an older AI intent resolving later in the **same tick**; final
   owner was the second AI, with both the human and the original carrier knocked down.

**Root cause:** AI tackle eligibility was checked in `ai.decide()` but not revalidated at action
resolution (`AB_WINDOW` ticks later), and the acquisition stamp was updated only after all same-tick
actions/pickup resolved.

**Minimal correction (F-07 mechanics + F-08 tuning preserved; no rebalance):**
- Record the committed AI action kind (`p.ai_intent` = PASS/TACKLE/SHOOT).
- Revalidate AI tackle eligibility **at execution**: current carrier, acquisition grace, cooldown,
  keeper immunity, height and reach.
- Stamp the acquisition grace at the actual possession transition (human steal + AI steal), before
  subsequent same-tick actions execute.
- Cancel stale AI pass/shot intents (no unintended tackle / shoulder attack).
- Cancel invalid AI keeper attacks **without** self-knockdown (human keeper-immunity contract kept).

Canonical **v10→v11** (`p.ai_intent`). All 16 committed replays are serialization-only over v10
(the bugs do not manifest in the committed timelines). Six new `tests/test_f08.lua` delta regressions
cover the three failures, stale pass/shot intents, and a valid tackle after protection expires.
Probe metrics are unchanged (see `probe_candidate.txt`, regenerated on the final code): team-2 AI
dash+hustle 13.9%, chase-radius violations 0, AI tackle attempts 36, first AI tackle after human gain
min ~24 t, keeper hold 0.63 s, immune-keeper tackles 0. The native session below was re-captured on
the final code (identical result — the autopilot timeline does not trigger the stale-intent bugs).

## Before / after (identical seeds 1–6, identical reproducible input policies)

Measured by `tools/f08_probe.lua` (see `probe_baseline.txt` / `probe_candidate.txt`).
Button counts are **press edges**, not held frames.

| Metric | Baseline | Candidate |
|---|---|---|
| team-2 AI dash+hustle (% live ticks) | 70.0% | 13.8% |
| team-1 AI dash+hustle | 65.3% | 2.4% |
| chaser dash-ticks beyond `AI_CHASE_RADIUS` | 5052 | 0 |
| AI tackle attempts (6 matches) | 844 | 35 |
| first AI tackle after human gain (min / mean ticks) | 1 / 26.0 | 20 / 58.3 |
| human spells ended by direct AI steal | 26.4% | 20.0% |
| human spells ended by own kick (attack) | 73.6% | 80.0% |
| keeper hold mean / max | 6.94 s / 82.5 s | 0.65 s / 1.65 s* |
| AI tackles on immune keeper / attacker knockdowns | 2278 / 2187 | 0 / 0 |
| human pass receptions | 293 | 483 |
| human attack spells ≥ 60 ticks | 30 | 65 |

\* max 1.65 s is a **goal-kick restart** (45-tick setup countdown + ~54-tick live hold);
the keeper releases within ~0.75 s of *live* play. The "first AI tackle min 20" reflects
the probe's gain clock resetting on a same-team reception; the focused regression
`f08: acquisition grace blocks an immediate AI re-steal` asserts the gate exactly.

## Native acceptance session (agent-scripted, native Linux runtime)

Through the real interactive scene: scripted held keys → `love.keyboard.isDown` stub →
device mapping → scene input latch → deterministic sim → render → HUD. One sim tick per
loop iteration; nothing feeds back into the sim.

| Field | Value |
|---|---|
| seed | 20261214 (the scene's match seed) |
| Final tick / half | 18180 / 2 |
| Score / result | NEK 23 – 1 KOR / WIN |
| Human steals | 133 |
| Sprint activations (walk→dash/hustle) | 239 |
| Passes / receptions | 85 / 24 |
| Shots | 128 |
| Control switches | 132 |
| AI goals | 1 (opponent still scores) |
| Phase | FULLTIME, `pk_hook=false` |

The first human steal (tick 94) is followed by acceleration, a dribble, a teammate pass
and a shot — captured in `f08_attack.gif` and the key-moment stills.

## Contents

| File | Shows |
|---|---|
| `f08_attack.gif` | Native capture: steal → acceleration → dribble → pass → shot vs active AI. |
| `f08_steal.png` | The human steal moment (ball won from the AI carrier). |
| `f08_dash.png` | Acceleration: the controlled player at dash after the steal. |
| `f08_pass.png` | A teammate pass committed by the human-controlled player. |
| `f08_shot.png` | A subsequent shot by the human-controlled player. |
| `f08_fulltime.png` | Full-time result (no softlock). |
| `report.txt` | Machine-readable session summary. |
| `probe_baseline.txt` / `probe_candidate.txt` | Full headless before/after measurements. |
| `ACCEPTANCE_CHECKLIST.md` | Consolidated owner native gameplay acceptance checklist (human play; the gate). |

## Regenerate

Headless: `luajit tools/f08_probe.lua 1 2 3 4 5 6`. Native: the driver is agent tooling
(not committed game code), following the F-07 precedent — it loads `src.scenes.match`,
stubs `love.keyboard.isDown`, routes real press edges via `match.keypressed`, and calls
`match.update(1/60)` + `match.draw()` per tick until FULLTIME, capturing stills + GIF
frames. Run under `xvfb-run -a love <driver>` with `SDL_VIDEODRIVER=x11 SDL_AUDIODRIVER=dummy`.

## Limitation / remaining acceptance

This session validates the **native Linux runtime** through the real input/render path.
It is **agent-scripted, not human play**. **Owner macOS native acceptance (a human playing
the build on real hardware) remains outstanding.** No parity is claimed; nothing is
VERIFIED (no emulator run). All F-08 / F-08B tuning is PROVISIONAL (ESTIMATED). Full
tactical AI remains G6; full keeper mechanics G7; full combat G8. PR #6 stays Draft.
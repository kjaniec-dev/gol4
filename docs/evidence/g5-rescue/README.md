# G5 gameplay rescue — evidence (spike/g5-opus-gameplay-rescue)

Baseline: `5060a37` (`g5/playable-match`, PR #6, unchanged). Evidence class for every
rescue change: **DESIGN (not parity)**. These are product decisions made to make
the match fun; none is a reference measurement. All rescue tuning is in
`src/data/feel.lua`.

## 1. Diagnosis (baseline 5060a37)

Measured with `tools/rescue_probe.lua`: a scripted, intentional player over 8 full
matches. It holds the stick toward an open teammate before passing, shoots inside
105 px and tackles at 22 px. The same probe file runs on both trees, so baseline
and candidate are measured the same way.

| Symptom (owner: "not fun"; passing NOT CONFIRMED) | Root cause found |
|---|---|
| Passes go to the wrong player or to the opponent (held-direction pass test: **9.7 %** reached the intended mate, **82.2 %** reached an opponent) | Pass target = nearest teammate in a coarse octant; no lane check; fixed pass speed, so short passes were overhit and long ones died; any field player could touch the ball in the lane, including the kicker's own presser at the kicker's feet |
| Receptions fail; the receiver stands still | No receiver behaviour: the controlled receiver needed manual input to meet a moving ball, and AI receivers did not intercept |
| A steal is not rewarded (2 s after a steal the team still had the ball only **20 %** of the time) | Full slide recovery even after a successful tackle; the dribble pushed the ball ahead and was lost to the first touch |
| Control jumps around (34 switches/min; **71 %** while the human was driving) | Hysteresis/far-yield rules handed control to slightly nearer teammates mid-run |
| The AI never attacks (11 team-2 shots in 8 matches) | Anchor-only AI shape: no support runs, a single chaser, a keeper with no reaction model |
| Shots feel random or unfair | Shot aimed at the goal centre; the keeper caught everything aimed centrally and could not stop anything else |

## 2. What changed (all match-only; training G1–G4 byte-identical)

- **Directed passing** (`src/sim/play.lua`). The held direction chooses the receiver
  inside a cone, scored on alignment, distance and lane safety. Pass speed comes from
  the distance so the ball arrives at a catchable pace. With nobody in the cone, the
  pass goes into space ahead of a runner. During a live pass only the intended
  receiver (and opponents) may take the ball. A short kick-grace stops the kicker's
  own presser from stealing at the feet.
- **Reception.** The controlled receiver is steered onto the ball's intercept point
  unless the player steers elsewhere. AI receivers intercept every tick.
- **Sticky match dribble.** The ball is touched ahead and reeled back in. It is never
  pushed loose; you lose it only to a tackle or a shoulder.
- **Shots.** Up/down aim at the top/bottom of the goal; neutral aims at the side away
  from the keeper. One seeded error draw grows with distance. Long shots lift.
- **Keeper.** Reaction delay, then a step across or a dive (with a recovery). Hold
  ~0.7 s, then distribute to the best option.
- **Switching** (`src/sim/match.lua`). Possession, a live pass and a knocked-down
  player hand control over at once. A cooldown applies otherwise, and control
  switches only to a *clearly* closer teammate (a higher ratio while you steer).
  The F-07 far-yield rule is gone. **A on defence = manual switch** to the teammate
  nearest the ball.
- **AI** (`src/sim/ai.lua`). A formation shape that shifts with the ball. Forwards
  run ahead, the midfielder supports from the side and behind. One presser
  (goal-side) and one cover marker; everyone else holds shape at a jog. The carrier
  shoots, passes under pressure or dribbles and dodges. All F-08 contracts still hold:
  no AI hustle, the acquisition grace, the tackle cooldown/recovery, intents
  revalidated at execution, and never tackling an immune keeper.
- **Steal reward.** A successful tackle costs only `STEAL_RECOVER` (6) ticks; a
  whiff still costs the full committed slide.
- **Feel / presentation (render/audio only, never feeds the sim).** A ring under
  the controlled player, a pulsing ring on the pass receiver, a flash on gaining
  the ball, a shot trail, an impact burst and a small shake on knockdowns, a goal
  flash and shake, a dust puff on keeper dives (`src/render/fx.lua`). Procedural
  synthesized SFX (`src/audio/audio.lua`) with no sample files. A camera look-ahead
  in the match.
- **Original identity.** Riverside Rockets (RKT) vs Harbor Hawks (HWK): new names,
  numbers, attributes and kits (5/6), and the title "STREET CUP". G1 placeholder
  team/players renamed.

## 3. Before / after (8 seeds, same probe; full output in `probe_baseline.txt` / `probe_candidate.txt`)

| Metric | Baseline | Candidate |
|---|---|---|
| Held-direction pass reaches the intended mate (forked-world test) | 9.7 % | **49.5 %** |
| … reaches an opponent | 82.2 % | **32.1 %** |
| Match passes received by the intended mate | 30.5 % | **55.7 %** |
| Match passes received by any teammate | 36.3 % | **70.5 %** |
| Match passes intercepted | 59.9 % | **29.5 %** |
| Intended reception → shot within 3 s | 38.7 % | **65.8 %** |
| Goals following an intended reception | 25 | **59** |
| Team still has the ball 2 s after a steal | 20.0 % | **36.2 %** |
| Progress toward goal in 2 s after a steal | 42.9 px | **63.4 px** |
| Switches while the human is driving | 71.1 % | **53.9 %** |
| Team-2 (AI) shots / goals in 8 matches | 11 / 4 | **92 / 27** |
| Possession losses | 499 | **151** |
| Field players within 40 px of the ball | 2.11 | 1.97 |
| Ticks with ≥ 5 players crowding the ball | 2.4 % | **1.3 %** |
| Goal-mouth scrambles (≥ 30 ticks) | 0 | 0 |
| Score range per match (scripted player) | 2–11 : 0–2 | 8–16 : 1–9 |

"Ball left within 20° of the intended mate" fell from 84.7 % to 37.7 %. That is
intentional: passes now lead a moving receiver, and with no mate in the cone they go
into space for a runner. So the ball does not leave pointing at the receiver's current
position, yet far more passes arrive.

## 4. GIFs (native LÖVE, real interactive scene, active match)

`gifs/` — captured with `tools/capture` (the production scene + device mapping + edge
latch; the inputs come from the scripted player in `tools/lib/pilot.lua`), seed
20261214. `tools/rescue_moments.lua` found the windows headless. The native capture's
final hash at tick 4700 (`a2b69f21`) equals the headless run's hash, so the GIFs show
exactly the measured moments.

1. `1_steal_sprint_dribble_shot.gif` — ticks 103–213
2. `2_pass_reception_shot.gif` — ticks 1772–1901 (ends in a goal)
3. `3_recovery_counter.gif` — ticks 4469–4630 (one continuous live sequence, no stoppage)
4. `4_auto_switch_defending.gif` — ticks 644–794
5. `5_ai_attack_spacing_pressure.gif` — ticks 370–610
6. `6_keeper_save_release.gif` — ticks 853–1044

The scripted play is supporting evidence only. It is not a substitute for the owner
playing the game.

## 5. Determinism / regression

- Canonical state v11 → v12 (`p.ai_target`; `m.pass_to/pass_tick/pass_dir`), then
  v12 → v13 (`p.dive`, review R1; every replay serialization-only, see §7). All nine
  G1–G4 replays are **serialization-only**: stripping the v12 fields reproduces every
  v11 hash exactly. Every G5 replay changes behaviourally. `g5-setpieces` and
  `g5-tackling` were re-authored; the reasons are given in `tests/replays/expected.lua`.
- New hashes were cross-checked with an independent Python FNV-1a-add.
- The LÖVE runtime smoke hashes equal the headless hashes (G1 `73adcc21`,
  G4 `e754679b`, G5 `8a576f02`).
- Test changes are listed in the PR. No assertion was dropped to make the build green:
  each changed test either moves to the new contract with its reason stated, or pins
  the old contract with a fixture.

## 6. Known limitations

- **The AI is still beatable by a frame-perfect bot.** The scripted player wins
  8–16 : 1–9 because it presses A at exactly 22 px every time. Two quick AI
  ball-protection variants were tried (`AI_PRESSURE` 30 → 40, and treating pressure
  from behind as pressure). Both measured worse: more giveaways, and passing broke
  down. They were reverted. Difficulty is the first thing to tune after the owner
  plays; the knobs are `AI_PRESSURE`, `AI_DODGE` and `GK_REACT` in `feel.lua`.
- **An idle human concedes heavily** (0–24 over a full match; baseline 0–14..18). The
  idle controlled defender leaves a hole.
- **Switch "flaps"** (A→B→A within 0.75 s) rose 8 % → 12 %. They come mostly from
  pass handoffs: control goes to the receiver, then back when the pass is cut out.
- **The keeper is a design placeholder** (reaction + dive), not the G7 keeper. Very
  close shots convert well (~62 % from under 60 px).
- **Procedural SFX are placeholders** until the G19 sound pass. No music.

## 7. Independent review remediation (R1–R3)

An independent review of `e0f7c95` reproduced three regressions. All three are now
fixed, with regressions in `tests/test_rescue_review.lua`. Gameplay direction,
tuning, team identity and presentation are unchanged.

| | Reproduced failure | Fix |
|---|---|---|
| **R1** | The keeper's dive was stored in `slide_timer`, so the human slide-tackle contact check ran for it. A human who picked up a free ball next to a diving keeper had it stolen the next tick and was knocked down for 60 ticks, bypassing the acquisition grace | The keeper dive is its own state (`p.dive_timer`, canonical `p.dive`). It moves like a committed lunge but never runs tackle contact. Saves remain catch-based (pickup) |
| **R2** | Masks are assembled at the start of the tick. A pass or manual switch that handed control mid-tick let the incoming player's AI button edge register as a human pending action (an unintended steal 3 ticks later with no new press) | An entity whose controlled status changed during this tick's action resolution registers no A/B edges that tick. Outgoing intents were already cleared by `set_controlled`; the next physical press works normally |
| **R3** | An older pending AI TACKLE resolved against a ball a human pass had just freed. `can_kick_free` ignored the live-pass rules, so the opponent kicked it to its own teammate inside `KICK_GRACE` | One live-pass rule (`pass_blocks`: teammates let the pass through, plus `KICK_GRACE`) is shared by pickup **and** kicks at resolution (`ball.can_kick`). An AI acts on a free ball only with the matching committed intent on its own last touch; a stale TACKLE whiffs with the committed F-08 recovery. If the AI collected the ball itself while its TACKLE was pending, the tackle cancels instead of becoming an instant pass |

- Regressions: 7 new cases (R1 no-tackle + saves preserved; R2 manual-switch and
  pass handoffs; R3 stale tackle vs a freed pass, plus kick grace / teammate
  pass-through at resolution; R3 pending tackle vs a ball the AI then collects). The
  six that pin a defect fail before the fix and pass now; the saves case passes on
  both and guards against losing keeper saves.
- The last R3 case was found while re-verifying `a898a27`: a human shot collected by an
  opponent with a pending TACKLE was kicked away one tick later. It changes no golden
  and no idle-human soak result (48 seeds), but does change one of the 8 probe matches.
- Full-match invariant check (40 seeds, randomized human input, ~724k ticks): pending
  human actions with no physical press 2 → 0; kicks by a non-receiver inside the kick
  grace 45 → 0; AI kicks of a free ball with a non-matching intent 11 → 0 (`e0f7c95` → now).
- Canonical v12 → v13 (`p.dive`). **All 16 replays are serialization-only:**
  stripping `p.dive` reproduces each v12 hash exactly for 15. In `g5-setpieces` the
  team-1 keeper is mid-dive on the final tick; folding `dive` back into `slide`
  reproduces its v12 hash exactly. No committed trajectory changed.
- In real play the fixed paths do fire, so long matches diverge. Over 8 scripted
  matches the old candidate had 1 keeper dive-tackle and the fixed candidate has 0.
  The probe metrics stay within run-to-run noise (table above).

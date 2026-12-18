# G5 F-08 / F-08B — Consolidated native gameplay acceptance checklist

**For the owner (human play on real hardware, incl. Apple Silicon).** The agent-scripted
native Linux session (`README.md`, `report.txt`) and the headless probe before/after
(`probe_baseline.txt` / `probe_candidate.txt`) are *supporting evidence only* — they do
**not** constitute human acceptance. Play a full match (Nekketsu vs Korea, keyboard or
gamepad) and tick each item. Controls: D-pad move, double-tap dash, triple-tap hustle,
Z = A (pass / slide), X = B (shoot / shoulder), Z+X jump/lift, Enter pause.

Baseline for comparison: reviewed HEAD `adca5c1` (F-08/F-08B initial delivery). Candidate: the
**F-08 delta-review commit** (PR #6 head at delivery — see the delivery note for the exact SHA).
The delta fixes three reviewer-reproduced stale-intent bugs (delayed AI tackle bypassing a new
carrier's grace; attacker self-knockdown vs a far immune keeper; same-tick re-steal of a human steal).

## F-08 — AI fairness, match pace, attack-building

- [ ] **A1 — Opponents no longer sprint constantly.** Off-ball opponents and the keeper
  visibly walk/jog into shape; only the ball carrier and the one active chaser run. No
  whole-team permanent sprint. (Probe: team-2 dash+hustle 70.0% → 13.8%.)
- [ ] **A2 — A steal can start an attack.** After winning the ball with Z, you get a real
  window (~0.4 s) to move before pressure arrives; you are not stripped instantly. You can
  turn and dribble away. (Probe: first AI tackle after gain min 1 → ~24 ticks.)
- [ ] **A3 — Sprint is responsive after a control switch.** When control hands off (e.g. to
  a pass receiver), holding a direction moves immediately and a double-tap dashes promptly;
  you never inherit a "free" dash/hustle, and you are never stuck unable to sprint.
- [ ] **A4 — Passing builds attacks.** A Z pass reaches a teammate who can receive and act;
  you can string a pass → move → shot. Receptions are not instantly re-stolen.
- [ ] **A5 — Defensive pressure is fair, not perfect.** Opponents close and position, but
  tackles are spaced (cooldown) and a whiffed tackle costs a visible recovery; no continuous
  perfectly-timed tackles.
- [ ] **A6 — Opponents stay competent.** The AI still wins the ball, dribbles, passes and
  scores against you (it is not passive/trivial). A full match is competitive.

## F-08B — Goal-mouth congestion & ball recovery

- [ ] **B1 — Keeper releases promptly.** After a catch the keeper distributes within ~0.75 s
  of live play (not several seconds). The ball does not sit stuck in the keeper's hands.
- [ ] **B2 — No repeated tackles on the immune keeper.** Opponents do not pile slide-tackles
  onto a keeper holding the ball (no revolving door of downed attackers at the goal mouth).
- [ ] **B3 — Loose balls near the goal are recoverable.** Both teams can pick up a reachable
  loose ball around either goal; no multi-second dead ball / possession ping-pong.
- [ ] **B4 — You can clear / counter.** When you recover near your own goal you have a real
  chance to clear or start a counterattack before being stripped.
- [ ] **B5 — Goals & boundaries stay correct.** Scoring through the mouth, crossbar, own
  goals, throw-ins / corners / goal kicks all still resolve correctly and exactly once.

## Delta review — stale-intent safety (reviewer-reproduced failures)

- [ ] **D1 — No grace bypass by a delayed tackle.** If you gain the ball just as an opponent
  commits a tackle, the delayed attempt does not strip you during your acquisition grace.
- [ ] **D2 — No self-knockdown on a far keeper.** An opponent whose delayed tackle resolves while
  a keeper holds the ball far away does not knock itself down (and you are not punished nearby).
- [ ] **D3 — Your steal is not instantly re-stolen in the same tick.** After you win the ball, a
  second opponent's older pending tackle does not immediately take it back and down you both.

## Preserved contracts (no regressions)

- [ ] **C1 — G3 movement feel** (walk/dash/hustle, jumps, lane shift) unchanged for the human.
- [ ] **C2 — G4 ball / dribbling** (touches, control radius, pass/shot/float) unchanged.
- [ ] **C3 — F-07 slide tackle** still works (forgiving reach, active window, whiff recovery,
  stable control during the attempt).
- [ ] **C4 — Full match lifecycle**: kickoff → both halves → stoppage → full-time result →
  rematch; pause/resume; no softlock.

## Result

Record: final score / result, any item that FAILs (with a short note + approximate match
time), and overall PASS/FAIL. **Any FAIL on A1–A6, B1–B5 or D1–D3 blocks G5 merge.** Return the
completed checklist; G6 (full tactical AI) does not start until the owner accepts.
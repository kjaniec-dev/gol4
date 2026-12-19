# G5 slow-arcade spike: evidence (spike/g5-slow-arcade)

Base: `8d9cd07` (`spike/g5-opus-gameplay-rescue`, PR #7, unchanged). Evidence class of
every value: **DESIGN (not parity)**. Tuning: `src/data/profiles.lua`.

Question being tested: is the match still "difficult and hectic" because of tempo and
cognitive load rather than individual bugs? The numbers below support that, but only
the owner can answer the real question: **do you want to play another match?**

## 1. Diagnosis

The rescue was tuned with a scripted player that reacts on the same tick. Given human-like
reaction time (the same intentions 9 or 16 ticks late), FAST falls apart:

| FAST, 12 matches each | frame-perfect (8 matches) | 0.15 s late | 0.27 s late |
|---|---|---|---|
| Goals per match (you / AI) | 12.1 / 3.4 | 0.4 / 5.3 | 0.2 / 5.1 |

Causes, beyond raw speed:

1. **Pressing.** Defenders sprint exactly as fast as you, react instantly and try a
   tackle about 1.1-1.3 s after you win the ball.
2. **Control.** About 42 switches per live minute, 30 of them while a direction is held
   and 9-10 of those caused by neither you nor possession.
3. **Camera.** It snaps at up to 6 px/tick and follows you, not the play.
4. **Early button presses are dropped.** Pressing shoot just before the ball arrives did nothing.
5. **Keeper cliff.** Neutral shots scored 82 % from 80 px but 23 % from 100 px, and never
   from 40 px, because the neutral aim could shoot straight across the keeper.

## 2. Profiles (one engine, same rules, controls and assets)

| | CLASSIC | BALANCED | FAST |
|---|---|---|---|
| Jog / sprint / burst (px/tick) | 0.81 / 1.31 / 1.75 | 0.97 / 1.47 / 1.88 | 1.125 / 1.625 / 2.0 |
| AI sprint | 1.125 | 1.25 | 1.625 |
| Burst length | 0.75 s, then a sprint | 1.2 s | unlimited |
| Double-tap window | 22 ticks, one octant of slop | 18, same | 15, exact |
| AI reaction to a turnover or pass | 24 ticks | 18 | 0 |
| No AI tackle after you gain the ball | 54 ticks | 44 | 24 |
| Tackle cooldown / stand-off distance | 70 / 30 px | 54 / 24 px | 30 / none |
| Pass arrival speed | 2.0 | 2.4 | 2.75 |
| Receiver reach / opponent reach | 15 / 7 px | 14 / 8 px | 12 / 10 px |
| Shot speed (standing / running) | 5.5 / 6.0 | 5.25 / 5.75 | 5.0 / 5.5 |
| Early A/B press waits for the ball | 24 ticks | 18 | dropped |
| Auto-switch while steering | never | never | possible |

Why these choices:

- **The ball and shots did not slow down with the players.** Shots are harder than in
  FAST, so they read as powerful against slower legs.
- **The AI is not weaker, it is more readable.** One defender closes down, stands off
  goal-side, then commits. Within 150 px of its own goal it engages at once. Defenders
  you have beaten no longer count as the nearest presser. The tackle grace applies to
  both teams' AI and always ends: standing still loses the ball.
- **The burst is short** because an unlimited burst beat a slower defence every time and
  made passing pointless.

## 3. Control modes

- **AUTO.** Control follows possession and your passes. In CLASSIC and BALANCED nothing
  else takes a player from you while you steer, except that player being knocked down.
  A away from the ball switches to the player with the white marker.
- **CAPTAIN** (experimental). You are Mika (8) for the whole match.

| Situation | A | B |
|---|---|---|
| You have the ball | pass | shoot |
| A teammate has it, or your pass is rolling to him | "pass to me" | "shoot" (he carries it into range first) |
| Opponent has it, close | tackle | shoulder |
| Opponent has it, or the ball is loose, far away | send a teammate to press | - |

AUTO is selectable with any profile. FAST + AUTO is the untouched rescue gameplay.

## 4. Comparison (`make probe-profiles`; full output in `probe.txt`)

12 full matches per column, identical seeds and input policies, AUTO. "Casual" reacts
0.27 s late, "good" 0.15 s late.

| | CLASSIC casual | BALANCED casual | FAST casual | CLASSIC good | BALANCED good | FAST good |
|---|---|---|---|---|---|---|
| Average possession, s | **4.3** | 4.1 | 1.8 | **3.3** | 3.3 | 2.4 |
| Passes received | **82 %** | 76 % | 64 % | **78 %** | 78 % | 71 % |
| Possessions with 2+ received passes | **53 %** | 51 % | 22 % | **35 %** | 40 % | 30 % |
| Winning the ball to an opponent within 24 px, s | **0.58** | 0.60 | 0.42 | **0.57** | 0.57 | 0.37 |
| Winning the ball to first tackle attempt or loss, s | **3.5** | 3.8 | 1.3 | **3.0** | 2.9 | 1.1 |
| Switches while steering, per min | **12.2** | 17.4 | 30.3 | **10.3** | 13.1 | 29.7 |
| ... not from you or possession | **0** | 0 | 9.4 | **0** | 0 | 10.1 |
| Attacking opportunities (you / AI) | **17 / 12** | 9 / 20 | 0.3 / 54 | **21 / 11** | 21 / 11 | 11 / 39 |
| Shots (you / AI) | **6.3 / 8.9** | 4.2 / 17.6 | 0.3 / 21.7 | **13.8 / 4.8** | 11.1 / 6.8 | 2.5 / 22.8 |
| Goals (you / AI) | **3.5 / 2.7** | 1.3 / 2.8 | 0.2 / 5.1 | **4.1 / 1.3** | 3.9 / 1.2 | 0.4 / 5.3 |

A policy that only runs at goal and never passes loses 1.4-6.4 in CLASSIC at the "good"
reaction time, while the passing policy wins 4.1-1.3. Playing together beats running.

These are bots. They measure tempo and control, not enjoyment, and the tuning was done
against them, so treat the exact scores as indicative.

## 5. FAST is the rescue gameplay

- `tools/fast_trace.lua` hashes every tick of the canonical state. Against a clean
  checkout of `8d9cd07`: **18 full matches, 321,169 ticks, identical** (scripted, random
  and idle input).
- Canonical state v13 -> v14: `m.profile`, `m.control`, `m.cmd`, `m.cmd_tick`, `p*.burst`,
  in match worlds only. Training changes only the header line. All 16 replays reproduce
  their v13 hash once those lines are removed (permanent test in `tests/test_profiles.lua`).
- `tools/rescue_probe.lua` and `tools/tackle_probe.lua` print the same output on both trees.
- What FAST does share with the other profiles is presentation: the target marker,
  off-screen arrows, the mode label and the setup screen. A rematch also uses a new seed.

## 6. Known limitations

- **Very slow reactions still lose.** At 0.37 s delay the CLASSIC bot loses about 0-9. If the
  AI is still too strong for you, the first knobs are `AI_SPRINT`, `AI_REACT` and `AI_SHOOT`.
- **A frame-perfect bot still wins easily** by re-tackling high up the pitch.
- **BALANCED with slow reactions is AI-favoured** (1.3-2.8).
- **The captain is on the ball only 11-17 % of the time** in the probes: the bot calls rarely.
  Knocked down, you wait 1.4 s, because control never leaves you.
- **Control still changes on possession** in AUTO: when a teammate wins the ball, you get him.
- Keeper, set pieces and team tactics are still the G5 placeholders.

`screens.png`: the setup screen in three states, then CLASSIC + AUTO and CLASSIC +
CAPTAIN captured from the real match scene in LÖVE.

# GOL4 — Reference Specification

Behavioral specification of *Kunio-kun no Nekketsu Soccer League* (Famicom, Technos Japan,
1993-04-23), researched for the GOL4 clean-room recreation.

**Every finding is classified** VERIFIED / DOCUMENTED / ESTIMATED / UNKNOWN
(definitions: `REFERENCE_SOURCES.md`). Source IDs `[S#]` refer to that catalog.
**Nothing here is VERIFIED yet**: the original game has not been executed in this
environment. Numeric constants (pixels, frames, speeds, probabilities) are UNKNOWN until
the owner supplies emulator measurements (`MASTER_PLAN.md` § Measurement Strategy).

> Normalized terminology used below:
> - **Special Shot / Hissatsu Shot** — a character-unique glowing shot triggered by an
>   aerial kick at the correct timing (S4 calls it "special shot"; S2 "Super Shot").
> - **Alternate Shot** — the universal directional aerial shot (S4); S2's "Power Shot"
>   sequence maps to a directional variant. Exact relationship needs measurement.
> - **Hyper Shoot** — a stronger electrified shot from overhead/jump-header at high contact
>   point (S9/S11). Relationship to Special/Alternate is UNKNOWN.
> These names are used inconsistently across sources (Conflict #6); treat mapping as provisional.

---

## 1. Game modes and screen flow

**DOCUMENTED** [S1 manual][S4 §1b][S5][S6 ja.wiki][S7]

Three top-level modes from the main menu (confirm with **A**):

1. **Nekketsu League / Championship** (1–2 players). Play as Nekketsu (Japan) vs 12 nations.
   2P controls the goalkeeper. A password may be entered to continue (code `000 000 0000`
   shown for new game in S1). Difficulty: Easy / Normal / Hard.
2. **Match / Taisen (friendly)** (2–4 players). Choose from **6 teams** (Nekketsu + 5 strong/
   mid teams). P1/P2 pick teams and control captains; P3/P4 control goalkeepers. P1 chooses
   continent, ground type, ground condition. No meeting/items/captain profile; only 6 players
   to assign (no reserves).
3. **Penalty / PK** (1–2 players). Alternating kicks; 1P vs CPU or 2P versus. P1 chooses
   playfield conditions.

**Screen flow (DOCUMENTED):**
- Boot: Technos logo → message from Misako → title screen with a ball and Kunio running in;
  the player can control Kunio on the title screen as a practice area; START → main menu [S5].
- Main menu → mode → player count → difficulty → (League: password) → team select
  (Match/PK) → match conditions (stadium/surface/condition; ↓ reveals weather menu) →
  locker room (strategy/meeting/etc.) → match [S1][S4].
- Locker room accessible before each half; **no changes during a half** [S7].
- Between League games (not during the cup tournament) a **password** encodes wins/losses [S4].

**Match timing (DOCUMENTED):** two **2-minute halves** (4 min total). A variable amount of
**stoppage time** is added at the end of each half; the exact amount is not displayed and is
computed from goal difference / field situation [S7][S8]. The clock **never stops** (not even
for throw-ins/corners) [S7]. Ties in League are resolved by **penalty-kick overtime** [S4].

**UNKNOWN:** exact stoppage-time formula; exact menu tree ordering/labels in Japanese;
title-screen practice behavior details; password encoding algorithm.

---

## 2. Pitch dimensions, camera, scrolling, coordinate system

**DOCUMENTED (qualitative):** side-scrolling court; you control one lead character across a
horizontally scrolling pitch [S14][S17]. The pitch is larger than the screen and scrolls
horizontally with play. NES/Famicom native resolution is **256×240** (hardware fact, ESTIMATED
as the render target; the game may use a smaller visible area).

**DOCUMENTED (screenshot-measured, G2):** automated pixel probes of published original-game
frames (S1 gallery, native 256×240; `tools/measure_pitch.py --white/--zoom`) establish the
*presentation character*, not dynamic constants:
- Full frame is **256×240**; a bottom **HUD band ≈52 rows** (match frames y≈188..239) leaves a
  **256×≈188 playfield**.
- Grass is drawn as **horizontal mowing bands ≈8 rows**, alternate solid / 50% dither.
- World-vertical lines (goal lines, box edges) **lean away from the screen centre** (left goal
  line down-left, right goal line down-right): a pseudo-depth perspective, not a plain shear.
  World-horizontal lines (touchlines, box tops) stay horizontal. Sprites keep one size at all
  depths (no depth scaling).
- Goals are **tall grid-net cages outside the goal line**, spanning roughly half the visible pitch
  width (exaggerated Kunio-style goal mouth, not real-world proportions). S21 frames 02/05/06 show
  real height/depth: a fine (~4px) white grid net, a **double white frame with a dark outline**, a
  **crossbar divider** splitting a taller back (upper) panel from a near (lower) panel that is offset
  outward to suggest depth, and white **posts** on the goal line. The cage leans with the perspective.
- The **penalty arc (D)** is a bulge on the **outer edge of the penalty box**, centred on the box edge
  at the centre-line and protruding **away from the goal** (S21 frames 03/05/06) — NOT inside the box.
  The penalty spot is a separate dot inside the box. Corner arcs are **not evidenced** in the available
  stills (UNKNOWN); they are not invented.
- Above the far touchline the reference shows **striped grass runoff**, not stands/crowd.
- Players are **super-deformed ≈16×24 px** (large head, compact body) with a small ground shadow.
- The far touchline is sometimes above the screen top ⇒ **vertical scrolling exists** and is
  clamped; still frames cannot give its range.

**UNKNOWN (all dynamic quantitative — requires measurement):**
- Pitch length/width in pixels or tiles; goal mouth size; penalty-area dimensions (exact).
- Coordinate system origin/axes; whether vertical movement is true 2D plane or pseudo-depth.
- Camera scroll logic (dead zone, lead, clamping), scroll speed, vertical scroll range.
- Tile size, sprite-to-world scale, player sprite footprint (exact).
- Boundary behavior (walls vs open), throw-in/corner geometry.

**G2 provisional model (ESTIMATED, implemented in `src/data/pitch.lua`):** world 512×224 with
40-row **grass runoff** above the far touchline (stands/crowd retained only as an optional,
non-reference `SHOW_STANDS` variant, default off); goal lines at x=32/480; playable = goal-line box;
centre circle r=24; penalty depth 96 / width 144; penalty D radius 28 on the box edge; goal mouth 96 /
net depth 24 with a crossbar divider (≈55% mouth height) and an offset near panel; camera dead zone
±48/±32 screen px, max scroll 3/2 px/tick; horizontal scale grows 0.25 over the playfield height
(perspective lean). **Camera horizontal clamps are derived from projected goal-cage geometry** so the
whole goal stays on screen at the endpoints (F-01), not from the unprojected world window. Every
constant is tagged PROVISIONAL pending measurement queue #1.

**G2 review remediation (2026-12-13):** goal cages rebuilt with height/depth/posts/crossbar/double
frame + dark outline (F-01); penalty D moved outside the box (F-02); pause presentation made
stationary (F-03); partially visible scrolling grass stripes fixed (F-04); representative player
sprite redrawn with larger expressive head, shading and stronger silhouette (F-05); default stadium
corrected to grass runoff. All remain DOCUMENTED-character / ESTIMATED-quantities, NOT VERIFIED.

**Measurement needed:** frame-step a match, read player/ball world coordinates from RAM
(DataCrystal map S19, not yet retrieved), record camera offset per frame, derive pitch bounds
from goal-line and sideline positions. `tools/emulator/mesen_capture.lua` now captures
`cam_x/cam_y` alongside player coords once addresses are configured. → G2 blocker (dynamic).

---

## 3. Player movement: walking, running, sprinting, jumping

**DOCUMENTED** [S1 controls][S4 §2b][S9][S10][S11]

- **Walk:** D-pad, 8 directions.
- **Dash / run:** double-tap a direction (`D-pad x2`).
- **Hustle / hyper-dash (sprint):** while dashing, double-tap the direction again
  (`D-pad x2` again) → faster run. S9 calls it "Hyper Dash"; S11 confirms double-tap chaining.
- **Vertical movement while dashing:** press up/down to shift lanes [S4].
- **Jump:** `A+B` simultaneously; directional jump with D-pad held.
- **Dashing jump / fast dashing jump:** jump during dash / hustle.
- **Double jump:** S1 controls table lists "double jump" via double-tap `A+B` (DOCUMENTED,
  needs confirmation; S4 does not list a generic double jump — may be the jump-on-teammate
  or ball mechanic). → CONFIRM.
- **Crouch:** landing from a jump or getting up after a fall is a crouch state [S4].
- **Caterpillar/ground crawl:** after a diving header, hold D-pad to keep rolling ("imomushi"
  worm movement) [S9][S10][S11].
- **Ball-riding ("tamanori"):** jump onto the ball and move while standing on it [S9][S10][S17].
- **Combine / piggyback:** jump onto a teammate to ride/combine; enables double-team moves [S9][S10][S17].

**Run-speed ranks (DOCUMENTED):** each player has a running type **A/B/C/D**
(S6: A=high speed, B=speed, C=normal, D="4WD" strong on bad ground). S2 gives a
surface×weather speed ordering table:
- Dry grass/dirt: run `A > B = C = D`; walk `A < B < C < D`.
- Wet grass/dirt: run & walk `A < B < C < D`.
- Sand: run & walk `A < B < C < D` (always slow).
(The inverted walk ordering is as transcribed in S2; verify — it is counter-intuitive.)

**UNKNOWN:** walk/run/sprint speeds (px/frame), acceleration, dash double-tap window (frames),
jump height/gravity/air time, double-tap detection window, lane-shift speed, crawl speed.
→ G3 measurement.

**G3 research re-check (2026-12-13):** the accessible primary sources were re-fetched for G3.
The kunio.pl manual (S1) controls table re-confirms the ground control chain: D-pad = walk;
"double press of a direction" = run; "continuous pressing of directions" = sprint; A+B = jump;
"double press of A+B" = double jump. The kunio.pl guide (S2) re-confirms the run-rank
surface×weather speed ordering (dry grass/dirt: run `A > B = C = D`, walk `A < B < C < D`).
The Japanese manual transcription (S9), atwiki control tables (S10), ffsky guide (S11) and the
DataCrystal RAM map (S19) are now behind a network-approval gate in this environment and could
not be re-fetched; their G0-transcribed findings stand. **No emulator was run and no ROM is
present, so no numeric movement constant is measured.** Reference stills (S21 gallery) were
studied offline for pose character only (never committed): super-deformed ≈19×29-30 px sprites
(large expressive head ≈⅓ height, compact body), profile head for side facing, back-of-head for
up, forward-leaning run with extended stride, tucked jump, crouch landing; an airborne object's
ground shadow stays on the pitch while the sprite is drawn elevated.

**G3 provisional model (ESTIMATED, implemented in `src/data/movement.lua`):**
- **8-direction walk** with explicit facing (octant) and movement states
  (`idle/walk/dash/hustle/jump/land`). Opposing directions cancel per axis; simultaneous
  perpendicular inputs give diagonals. Diagonal factor `DIAG=1.0` = classic Technos model
  (full per-axis speed on diagonals, resultant √2× cardinal); normalization is UNKNOWN and
  this is the provisional retro choice, NOT a modern analog convenience.
- **Double-tap dash / chained double-tap hustle:** a same-direction press within
  `TAP_WINDOW=12` ticks of the previous press escalates walk→dash→hustle (cap). Holding a
  direction from rest is walk. **G3 remediation (F-03), provisional:** a single re-press of the
  SAME direction maintains the established tier (so a dash held longer than `TAP_WINDOW` can
  still hustle on the next double-tap — the documented "double-tap again while dashing",
  S9/S11); a press of a NEW direction resets to walk; sustained idle (> `TAP_WINDOW` with no
  direction) decays the tier to idle, so a fresh start after a full stop is walk again.
  Direction changes while held keep the gait (up/down **lane shift**, MV-06). This escalation
  shape is DOCUMENTED; the maintain/decay thresholds are ESTIMATED (no emulator measurement).
- **Pause/resume input (F-02), provisional semantics:** paused ticks update input masks (START
  toggle + pause presentation) but do not run movement. On resume, stale tap memory is cleared
  (no artificial dash/hustle from paused input) and a held direction is seeded to walk so held
  movement works; an established pre-pause gait persists while still held. Jump stays
  edge-triggered from mask history, so A+B held during pause does not re-jump on resume.
- **Acceleration/deceleration/turning:** velocity vector ramps toward the target by
  `ACCEL=0.5` px/tick² (friction `0.5` toward rest); turning ramps through zero.
- **Base speeds (px/tick, before rank multiplier):** walk `0.75`, dash `1.5`, hustle `2.5`.
- **Run-rank multipliers (dry ordering, S2):** run `A=1.25, B=C=D=1.0`; walk
  `A=0.8, B=0.9, C=1.0, D=1.1`. Magnitudes ESTIMATED; only the ordering is DOCUMENTED.
  Wet/sand reordering deferred to G11/G12 (no surface/weather system in G3). **run_rank is
  canonical state (F-01):** serialized as a stable integer code (A–D → 1–4) and validated at
  world creation, since it drives speed and is settable via `sim.new(opts.ranks)`.
- **Jump (A+B):** separate fixed-point Z axis; `JUMP_VZ=3.0` px/tick, `JUMP_GRAVITY=0.25`
  px/tick². Discrete integration yields a **derived** apex ≈16.5 px and air time ≈22 ticks
  (NOT measured). Directional/dashing takeoff carries the gait speed; horizontal momentum is
  preserved in air (no air control). Ground (x,y) is independent of elevation (z); the ground
  shadow stays on the pitch and the camera follows ground only. Landing enters a crouch
  (`LAND_TICKS=8`) then recovers; re-jump is blocked during recovery.
- **Double jump (MV-05):** NOT implemented — S1 lists it but S4 does not, and it may be the
  jump-on-teammate/ball mechanic (no ball/teammate in G3). Left `Blocked (confirm)`.
- **Directional sprite set:** five authored views (front/back/side/front-3/4/back-3/4) ×
  idle/walk(2)/run(2)/jump/land on the G2-approved 16×24 canvas; left/diagonal mirrors via
  horizontal flip, not rotation. Walk cadence 6 ticks/frame, run 4 (dash) / 3 (hustle).
  Frame counts/cadence PROVISIONAL (ESTIMATED), pending measurement queue #2/#9.

Every constant is tagged PROVISIONAL pending measurement queue #2. **No parity is claimed.**

---

## 4. Context-sensitive two-button controls

**DOCUMENTED** [S1][S4 §2b][S9][S10][S11]. A = pass-side, B = shoot-side, A+B = jump; meaning
depends on possession/context. Normalized map:

**You have the ball (ground):** A = pass; B = shoot; A+B = float ball straight up (lose
control); f/b+A+B = heel-lift float left/right (lose control); u/d+A+B = jump **with** ball
(keep control); Dash+A+B = dashing jump with ball; Dash + u,u/d,d = feint/defensive dribble
attack (Mortal Drible if owned).

**You have the ball (air):** A = aerial pass; B = aerial shot; f/u/d+B = aerial header shot;
b+B = flip/overhead kick shot.

**No one has the ball (free ball):** A = pass; B = shoot; aerial variants as above;
Crouch+B or f/b+B = diving header (attack+shoot); hold D-pad = keep rolling.

**Teammate has the ball:** A = order pass (D-pad selects target); B = order shoot.
Holding B commands a teammate special shot (S11: must hold, else they jump without kicking).

**Opponent has the ball, near:** A = sliding tackle (steal); B = shoulder/elbow tackle (attack);
Jump+A = drop kick. **Opponent far:** A = order cut+pass; B = order block+shoot.
Hold A / Hold B = order teammate slide / shoulder tackle.

**Ball in flight (passed):** Dash-jump then B / u/d/b+B = tornado kick; f+B = flip kicks;
f/b+B = diving header; hold D-pad = roll.

**On top of the ball:** A/B = nothing; A+B = jump up; u/d+A+B = jump off; f/b+A+B = float
ball; Dash+u,u/d,d = jink/turn.

**On top of a teammate (no ball):** A = pass; B = double-team flip kick; A+B = jump apart.
**With ball:** A = pass; B = shoot; A+B = jump and pass to upper member.

**Goalkeeper:** A/B = shoulder tackle; u/d+A/B = diving block; f/b+B = jumping block;
Jump+A/B = jumping block/punch. Keeper-only **Tornado Punch** [S9][S11].

**System:** START/SELECT = pause; A confirms menus [S1][S5]. 4-player absolute pause via
SELECT on controller 3 [S3].

**UNKNOWN:** exact input buffering windows, tackle reach/frames, command targeting logic,
"context near/far" distance threshold. → G3/G4/G8 measurement.

---

## 5. Ball physics, possession, passing, shooting

**DOCUMENTED (qualitative)** [S4 §1c/1e][S8][S1 stadiums]:
- Only the **goalkeeper can catch** the ball by touching it; field players kick/control [S4].
- Ball has ground and aerial states; can be floated, headed, flipped, ridden.
- **Wet ball:** wet ground can turn the ball **blue**, slowing it; the longer the ball sits in
  water the wetter/heavier it gets [S8][S4].
- **Electrified ball:** lightning electrifies the ball; an electrified ball shocks players who
  touch it **while airborne**, so it must be kept on the ground [S4][S8].
- **Sand:** the ball buries in sand, even on the goal line; always slow [S1][S4].
- **Puddles/mud:** on grass, rain creates slippery puddles (ball slides, tackles miss); on
  dirt, rain creates mud that can swallow players and ball [S1][S8].
- Passing/shooting are context buttons (§4); shots can knock the keeper back or pass through
  him if power > keeper defense [S4].

**UNKNOWN (all constants):** ball gravity, bounce restitution, ground friction, air drag,
pass/shot speeds by stat, spin/curve, wet-ball mass multiplier, electrified-ball behavior
timings, possession pickup radius, dribble touch cadence. → G4 measurement.

**G4 research re-check (2026-12-14):** the accessible primary sources were re-fetched for G4.
The kunio.pl manual (S1) controls table re-confirms the context map: with the ball on the ground
A = pass (`Podanie`), B = shot (`Strzał`); **direction toward the goal + A+B = lifting the ball over
the head** (`Przerzucenie piłki nad głową`); diagonal D-pad with the ball = feint (`Kiwka`); without
the ball A = slide / order pass, B = elbow / order shoot; in the air with the ball A = aerial pass,
B = aerial shot, toward-own-goal+B = overhead kick, toward-goal+B = header. The kunio.pl guide (S2)
re-confirms the Super Shot standing sequence (float A+B → jump to the ball at apex → kick when the
ball is at the foot) and the **sprint variant: sprint-jump WITH the ball via A+B**, then kick at
height — corroborating jump-with-ball on Dash+A+B. S2 team notes corroborate the steal/dribble
model: Senegal steals by slide, England dribbles heavily, Korea shoots from lifted balls, Cameroon
stops the ball with the body. The Japanese manual (S9), atwiki tables (S10), ffsky guide (S11) and
DataCrystal (S19) remain behind the sandbox network-approval gate (HTTP 403 "Approval required")
and could not be re-fetched; their G0 Exa-cache transcriptions stand as the DOCUMENTED basis
(heel-lift f/b+A+B, u/d+A+B jump-with-ball, slide-tackle steal). **No emulator was run and no ROM is
present, so no G4 numeric constant is measured.** Reference stills (S21) were studied offline for
ball/pose character only (never committed).

**G4 provisional model (ESTIMATED, implemented in `src/data/ball.lua` + `src/sim/ball.lua`):**
- **Free ball:** fixed-point X/Y/Z; gravity `0.25` px/tick² (shared with the G3 jump for one arcade
  feel); bounce restitution `0.5` (vertical) + `0.75` horizontal damping on impact; a post-bounce
  rebound below `0.5` px/tick settles into rolling (no infinite micro-bounces); ground roll friction
  `1/32` px/tick², mild air drag `1/64` px/tick²; per-axis speed below `0.125` snaps to rest. A full
  float yields a **derived** apex ≈16.5 px / air time ≈24 ticks and ~3 decaying bounces (NOT measured).
- **Impulses:** basic pass = flat ground roll `3.0` px/tick; basic shot = `5.0` px/tick with a low
  `1.5` px/tick arc; vertical float `3.0` px/tick up; heel lift `2.5` up + `1.5` sideways. Stat-based
  power is G13; special shots G10. Diagonal kicks use full per-axis speed (classic Technos model,
  consistent with `movement.DIAG = 1`).
- **Possession:** explicit owner; field players control with their **feet** (only keepers catch, S4 —
  keeper mechanics G7). Pickup is height-aware (ball z ≤ `6` px) and grounded-only; horizontal pickup
  radius `10` px. Simultaneous pickup resolves by **nearest distance, then lowest player id**
  (deterministic). A kicker is locked out of re-acquiring for `10` ticks (others may intercept
  immediately). Control radius `14` px: the ball leaving it loses possession (sharp turns at speed).
- **Dribbling:** periodic touches toward a lead point at **Euclidean** `10` px ahead of the carrier
  (diagonal facings scale each axis by `181/256 ≈ 1/√2` so the target stays inside the Euclidean
  control radius — review F-01); cadence per gait (walk `10` / dash `7` / hustle `5` ticks). Touch
  velocity = carrier velocity + (target − ball)/period, so the ball stays ahead but inside the control
  radius; friction between touches shrinks the lead. Sustained straight dribbling keeps possession in
  all eight directions at every gait; sharp turns at speed still drop it. The G3 player movement
  diagonal factor (`movement.DIAG = 1`, full per-axis speed) is unchanged.
  Idle carrier rests the ball at a `6` px facing foot offset. Jump-with-ball carries the ball at the
  carrier's elevation; float/heel-lift release it.
- **Context actions (§4):** A pass / B shoot / A+B float (no dir) / horizontal-dir+A+B heel lift /
  u/d-or-dash+A+B jump WITH ball / A near an opposing carrier = minimal slide-tackle steal (direct
  transfer, reach `14` px, no knockdown — G8). Single A/B presses are delayed `AB_WINDOW = 3` ticks so
  a staggered second button resolves as A+B, never as separate pass+shot; A+B without possession is
  exactly the G3 jump. **One eligibility contract for every ball action (review F-02):** grounded +
  landing recovery complete + action recovery complete (kick recovery `8` ticks gates re-kick; the
  landing crouch gates kicks and context actions alike). The slide steal additionally requires a
  **grounded carrier** and a ball at foot-control height (z ≤ `6` px) — a grounded slide cannot reach
  an airborne carrier's carried ball. Aerial actions are G9.
- **Environment hooks (G11/G12):** canonical `wet` (0..4), `electrified` (0/1), `buried` (0/1) flags,
  default dry/normal/unburied, **no G4 mechanics** beyond a presentation-only wet blue tint (B-04).
- **Boundary / out-of-play (review F-03 contract for G5):** the free ball clamps to the playable
  rectangle (provisional wall-stop) and records the **first** crossing as a pending event:
  `out_side` (left/right/far/near), `out_tick`, clamped crossing position `out_x`/`out_y`, elevation
  `out_z`, and `out_player` (last-touch identity, tracked through kicks/pickups/transfers/dribble
  touches). A pending event is never overwritten by later contacts and never silently lost;
  `ball.consume_out()` is the only reset (returns the event, clears the hook, next crossing records
  fresh). Simultaneous corner crossings resolve deterministically to the goal-line side (PROVISIONAL
  rule; G5 may refine using `out_player`). Possessed-ball clamping records no event (whether a carrier
  can dribble the ball out is a G5 rules decision, original UNKNOWN). Set-piece consumption is G5.
  All event fields are canonical (serialization v6).
- **Camera:** follows the controlled player as approved (G2/G3); while the ball is free and
  moving/flying it follows the ball's ground position (minimal PROVISIONAL extension; original
  free-ball camera logic UNKNOWN). Elevation never feeds the camera. G1–G3 camera traces unchanged.
- **Ball art:** original 8×8 white ball, 4 rolling frames (patch rotation), elevation-independent
  ground shadow, depth by ground y; wet blue tint presentation-only. Size/cadence ESTIMATED.

Every constant is tagged PROVISIONAL pending measurement queue #3. **No parity is claimed.**

---

## 6. Goalkeepers and match rules

**DOCUMENTED** [S4 §1c][S7][S6]:
- Keeper is **immune to direct attacks** and always sends attackers flying; stronger at
  withstanding shots/super shots; only player who can catch [S4].
- Scoring: overwhelm keeper with power (knock keeper+ball away, or ball passes through), or
  force a jump/dive block high/wide then follow up before recovery. Keeper cannot be knocked
  over **during** a block attempt [S4].
- Keeper behavior option: always come out / sometimes / never (strategy screen) [S1][S4].
  Some national keepers spontaneously rush out when drawing/losing (S6 per-team notes).
- **No referee; no fouls.** All moves allowed. Tackling is the effective way to steal [S7][S8].
- **Set pieces:** throw-ins, corners, and penalties (for tie-break) [S7].
- **Own-area penalty rule:** violently retaining the ball inside your own area concedes a
  penalty/free kick to the opponent [S7][S8]. (Exact trigger UNKNOWN.)
- **Match length:** 2×2 min + variable stoppage; clock never stops [S7]. League ties → PK [S4].

**UNKNOWN:** keeper AI positioning/reaction frames, catch/block hitboxes, own-area penalty
exact trigger, set-piece placement rules, stoppage formula, goal detection geometry. → G7.

---

## 7. Combat: tackles, knockdowns, recovery

**DOCUMENTED** [S4 §2b][S6][S8][S11]:
- **Slide tackle (A):** steals ball directly; can knock opponent down.
- **Shoulder/elbow tackle (B):** attacks opponent; stronger players knock weaker ones down.
- **Drop kick (Jump+A):** aerial attack.
- **Knockdown / stun:** attacked players fall and are unconscious/incapacitated for a few
  seconds [S7]; recovery via crouch/get-up [S4].
- Strength (Power stat) governs who wins shoulder challenges; weak teams' attackers fall when
  tackling strong teams (S2 team notes: Korea/Thailand attackers fall on slide).
- **Special combat moves** (character-owned): ExplosiveAtk (Bakuretsu), Drill Attack,
  Triple Accel, Mortal Drible, Tsubame Return — see §8/§9.
- Cameroon players **stop the ball with their body** when hit (not just fall) [S2].
- Lightning **stuns/knocks over** players [S4][S8].

**UNKNOWN:** knockdown duration (frames), invincibility/get-up windows, tackle hitboxes/reach,
damage/stun model, strength comparison formula, recovery cancel rules. → G8 measurement.

**G5 F-07 playability note (2026-12-15):** the owner's N4 finding (stealing with Z excessively
difficult in actual play) was remediated with PROVISIONAL (ESTIMATED) human-side values — forgiving
reach to the ball OR carrier, a committed forward slide with a short active steal window, visible
whiff feedback + fair recovery, and stable control during attempts. These are reference-informed
playability values within the DOCUMENTED slide-tackle character (S4/S9), NOT measured parity; the
original reach/frames remain UNKNOWN (G8). The AI keeps the minimal G4/G5 instant ball-only steal
(F-08 later adds AI-side fairness: committed attempts with cooldown/recovery, acquisition grace, and
ball-at-feet placement; see the G5 F-08/F-08B note below).
See `docs/PARITY_MATRIX.md` (G5 F-07 note) + `docs/evidence/g5/f07-native/`.

---

## 8. Headers, overhead kicks, special moves

**DOCUMENTED** [S4 §2c][S9][S10][S11]:
- **Diving header:** near a free ball, f/b+B (or Crouch+B); attacks and shoots; hold D-pad to
  keep rolling afterward.
- **Overhead / flip kick:** near a free ball, jump then back+B; aerial b+B also flip shot.
- **Aerial header shot:** f/u/d+B in air.
- **Tornado kick:** dash-jump then B (or u/d/b+B) near a flying ball; many characters can do it
  even if not listed [S11].
- **Double-team flip kick:** ride a teammate, press B at the kick peak (strongest shot; lowers
  keeper lasting defense) [S5][S4].
- **Character special-move table (IDs from S4 §2c):**

| ID | Name (EN) | Japanese | Input (per S4/S11) |
|---|---|---|---|
| 00 | MortalDrible | hissatsu doriburu | Dash + u,u/d,d while holding ball |
| 01 | ExplosiveAtk | bakuretsu atakku | Crouch/land + B near opponent with ball (S11: landing knee, repeatable) |
| 02 | Tornado Kick | toruneedo kikku | Jump+B near free ball (universal) |
| 03 | TornadoPunch | toruneedo panchi | f/b+B as keeper (second B times the punch) |
| 04 | Drill Attack | doriru attack | Dash+A/B (or Jump+B) near opponent with ball |
| 05 | TsubameRetrn | tsubame gaeshi | Jump while holding ball (aerial somersault) |
| 06 | Triple Accel | toripuru akuseru | double-tap forward (or u/d if no MortalDrible) |
| 07 | MegaDriveSht | mega doraibu shoot | Special shot (Genei) |
| 08 | MolePrncsSht | hime mogura shoot | Special shot (Horibata) |
| 09 | UnstpbleShot | dokanhou shoot | Special shot (Iwakabe) |
| 0A | Bitter Shot | urameshiya shoot | Special shot (Ugajin) |
| 0B | AccurateShot | kicchiri shoot | Special shot (Onitake) |
| 0C | Boring Shot | gariben shoot | Special shot (Kumon) |
| 0D | TosaMoonShot | tosa gatsu wo shoot | Special shot (Kaizuki) |
| 0E | Ninja Shot | ninjya shoot | Special shot (Yoritsune) |
| 0F | Nuts Shot | nattsu shoot | Special shot (Kunio) |
| 10 | Wheelie Shot | uirii shoot | Special shot (Saji) |
| 11 | BnanAlgtrSht | banana wani shoot | Special shot (Tsunewo) |
| 12 | OmegaDrvShot | omega doraibu shoot | Special shot (Carlos) |
| FF | Nothing | — | — |

Each Nekketsu member has **one special shot + up to two other moves**; each other team has a
**unique team special shot** [S4]. A move can only be used if the player owns it (check player
data in locker room) [S9].

**UNKNOWN:** per-move animation frames, hitboxes, damage, success windows, projectile paths.
→ G9 measurement.

---

## 9. Super Shots / Power Shots (special shots)

**DOCUMENTED** [S2 special][S4 §2c][S9][S11][S12]:
- **Basic special shot:** with the ball, jump (A+B) and press **B at the jump apex** with
  **no direction held**; ball glows red and takes a characteristic motion [S4][S12][S11].
  S11: pressing a direction turns it into a ball-lift instead of a man+ball jump.
- **Alternate / directional shot:** press B **with a direction** at the peak; universal across
  characters. Long range → slow arc landing near keeper; mid/near → fast ground bounce that
  can hop over the keeper [S4].
- **S2 "Super Shot" sequence (standing):** float ball (A+B) → jump to ball at apex → kick (B)
  when ball at foot. **Sprint variant:** sprint-jump with ball (A+B) → kick at height.
- **S2 "Power Shot" sequence:** like Super Shot but press the direction **opposite** the
  opponent goal (left/right) before the kick.
- **Hyper Shoot (S9/S11):** a stronger, electrified shot triggered from overhead/jump-header at
  a sufficiently **high contact point**; ball becomes带电 (electrified).
- **Success factors:** stats, items, and **difficulty** affect success. S6: on **Easy**, neither
  side uses special shots. S11: on **Hard**, only players with **Tsubame Return** guarantee
  100% special-shot activation; others need a lift-then-aerial-kick technique. On Normal it
  fires every time.
- **Teammate special shots:** hold B to command (S11); timing matters [S9].
- **Net-tearing:** super shots entering at a certain angle tear the net [S8].
- **Keeper-blind-spot glitch:** a jump shot from the "5" spot left/right of the box makes
  keepers behave incorrectly and let the ball through [S3 glitch].

**UNKNOWN:** exact apex timing window (frames), success probability formula, per-shot
projectile speed/curve/damage, electrification rules, difficulty modifiers, net-tear angle.
→ G10 measurement. **Terminology mapping Super/Power/Hyper is provisional (Conflict #6).**

---

## 10. Team AI, formations, teammate commands

**DOCUMENTED** [S4 §1d][S1 strategy][S6 per-team][S2 zones]:
- You directly control **one field player** (the captain, first MF slot); others are AI [S6][S17].
  In League 2P controls GK; in vs P3/P4 control GKs [S6].
- **Three formations:** **2-1-2, 1-2-2, 2-2-1** (S1/S2/S16; es.wiki "3-1-1" is an error —
  Conflict #1). Players can be reassigned to any position (even a FW as GK); a face expression
  shows position suitability (League only) [S4][S7].
- **Strategy screen AI options** [S4][S1][S5]:
  - Offense **style**: Shots / Defense / Dribbling (S1) — pass vs shoot tendency.
  - Offense **shot frequency**: Many / Few / None (S1); left = more [S4].
  - Defense **style**: Shots / Defense / Dribbling (S1); how much defenders auto slide/tackle [S4].
  - **Keeper sortie**: Always / Sometimes / Never (S1); left = more [S4].
  - S5 describes offense pass-always, shoot always/sometimes/never; defense elbow/both/slide;
    keeper forward/sometimes/stay. (Option labels differ by source; normalize in-game.)
- **Play-zone ranks A–D** [S2]: A = wide zone, often leaves position (MF/FW); B/C = medium;
  D = small zone, rarely leaves (DF). This is an AI roaming tendency per player.
- **Teammate commands** (§4): A order pass (D-pad target), B order shoot, hold A/B order
  tackle; far opponent → cut/block commands [S9][S10].
- **Personality affects command obedience** (§11).
- **Per-team AI tendencies** (S6/S2): e.g. Korea attacks right side, shoots from lifted balls;
  Senegal left side + slides; Brazil left side fast balls; Germany right side solo dribbling;
  England dribbles heavily; Guinea spam Twister/Triple Accel; Mexico central + Drill Attack.
  Keepers of certain teams rush out when drawing/losing.

**UNKNOWN:** AI decision tree/weights, positioning math, command latency, zone geometry,
formation coordinate templates, pass-target selection. → G6 measurement.

---

## 11. Player attributes and personalities

**DOCUMENTED** [S4 §3a][S6][S2 rosters]:
- **Four stats** [S4]: **Power** (tai ryoku, multiples of 5), **Shoot** (shoot ryoku, multiples
  of 3), **Defense** (bougyo ryoku, multiples of 5), **Run type** (sou ryoku type, rank A–D).
  S6 names them 体力 / シュート力 / 防御力 / 走力タイプ. **Exact gameplay effect of each stat is
  explicitly unknown** (S4: "precise function of the stats is currently unknown"). → UNKNOWN formulas.
- **Run types** A/B/C/D as §3 (A fastest dry, D best on bad ground) [S6][S2].
- **Personalities** [S2]: Obedient (responds to every command), Stubborn (responds only to shoot
  commands), Disobedient (usually ignores commands), Uncertain (random behavior).
- **Mood index** [S4 §3b]: RAM `0x05d0`, range **0–15**; faces: 0xC–F ecstatic, 0xA–B smiling,
  0x6–9 indifferent, 0x4–5 frowning, 0x0–3 outraged. Mood affects performance/command response.
- **Likes / hates** per player [S2]; gifts change mood (§14).
- **Nekketsu roster (DOCUMENTED-as-transcribed; S4 vs S2 differ on some names/values — Conflict #5):**

| Player | Pos | No | Pow | Sht | Def | Run | Special shot | Other moves |
|---|---|---|---|---|---|---|---|---|
| Kunio | MF | 9 | 55 | 21 | 25 | B | Nuts Shot | ExplosiveAtk |
| Yoritsune | FW | 8 | 50 | 24 | 20 | A | Ninja Shot | TsubameRetrn |
| Saji | FW | 10 | 55 | 27 | 15 | B | Wheelie Shot | Tornado Kick |
| Horibata | DF | 2 | 60 | 24 | 20 | D | MolePrncsSht | ExplosiveAtk |
| Iwakabe | DF | 3 | 45 | 24 | 20 | B | UnstpbleShot | Drill Attack |
| Genei | GK | 1 | 60 | 21 | 20 | C | MegaDriveSht | MortalDrible, TornadoPunch |
| Ugajin | DF | 4 | 45 | 15 | 20 | D | Bitter Shot | Triple Accel |
| Onitake | MF | 5 | 50 | 15 | 15 | B | AccurateShot | MortalDrible |
| Kumon | DF | 6 | 50 | 27 | 15 | C | Boring Shot | ExplosiveAtk |
| Kaizuki | MF | 7 | 45 | 21 | 15 | D | TosaMoonShot | ExplosiveAtk |
| Tsunewo | FW | 11 | 65 | 21 | 20 | B | BnanAlgtrSht | MortalDrible |
| Carlos | GK | 12 | 65 | 24 | 25 | D | OmegaDrvShot | TornadoPunch, Triple Accel |

- **Opponent teams** have Power/Defense/Run + Super Shot power + Power Shot power + zone +
  personality (S2 full tables). Values transcribed in S2; in-game RAM authoritative.
- **Team strength tiers** [S6]: Strong = Italy, Brazil, Germany; Mid = Argentina, Cameroon;
  rest weaker. Italy strongest overall; Giovanni (Italy GK) strongest player.

**UNKNOWN:** stat→behavior formulas, mood→performance curve, personality obedience probabilities,
exact in-game stat values (verify via RAM). → G13.

---

## 12. Pitch surfaces, rain, wind, lightning, tornadoes

**DOCUMENTED** [S1 stadiums/weather][S4 §1e][S8][S2 speed table]:
- **Surfaces:** **Grass (Gr)**, **Dirt/Earth (Er)**, **Sand (Sn)**.
  - Grass: humidity 0–4; puddles after rain (slippery, ball slides, tackles miss); water
    conducts lightning. Teams: most nations.
  - Dirt: humidity 0–4 (dry→swamp); mud puddles swallow players/ball. Teams: Korea, Thailand,
    Mongolia, Cameroon, Guinea, Senegal, Brazil, Mexico.
  - Sand: humidity fixed 0; only **Guinea** uses it in cup; no rain ever; ball buries; always
    slow. (S1 stadium menu lists surface choice Trawa/Piasek/Plaża = grass/sand/beach.)
- **Stadium/continent:** Asia / Africa / America / Europe [S1].
- **Ground condition:** Great / Good / Bad / Terrible (S1); Good=all dry … Worst=all wet [S4].
- **Weather menu** (↓ from conditions) [S1]: Rain (none/small/med/large/very large), Wind
  (none/small/med/large/very large), Wind direction (left/alternating/right), Storms
  (none/few/med/many), Tornadoes (none/few/med/many).
- **Wind:** affects ball flight trajectory and player movement speed [S8][S4].
- **Rain:** adds water over the match (more by 2nd half); creates puddles/mud; wet ball heavier [S8].
- **Lightning:** strikes without warning; stuns/knocks players; electrifies ball; electrified
  ball shocks airborne players; water conducts it [S4][S8][S1].
- **Tornado:** moves around the field, draws in players/ball, tosses them skyward and out of
  play temporarily [S4][S8].
- **Locker-room weather report:** cloud cover, rain %, wind direction/strength, storms/tornadoes [S1].

**UNKNOWN:** wind force vectors, rain accumulation rate, puddle spawn logic, lightning
frequency/targeting/stun frames, tornado path/suction radius/duration, wet-ball mass curve,
surface friction constants. → G11/G12 measurement.

---

## 13. Teams, international competition, progression

**DOCUMENTED** [S1 standings][S2 rosters][S4 §1b][S6][S7]:
- **13 teams total:** Nekketsu (Japan) + 12 nations across 4 continents (3 each):
  - **Asia:** Korea, Thailand, Mongolia.
  - **Africa:** Cameroon, Guinea, Senegal.
  - **America:** Argentina, Brazil, Mexico.
  - **Europe:** England, Italy, Germany.
  (es.wiki's extra North Korea/Myanmar/Surinam are errors — Conflict #4.)
- **League:** choose which nations to play; accumulate wins/points. **Qualification gate is
  conflicting** (Conflict #2): S4 ≥16 wins + 70 points; S8 ~15 wins; S7 ~30 victories; S1 70 points.
- **Points per win** vary by difficulty and team [S1 table], e.g. Korea +2/+3/+4 (E/N/H),
  Brazil +4/+6/+8, Italy +4/+6/+8, Germany +4/+5/+7, Cameroon +3/+5/+6, etc. (full table in S1).
- **Cup bracket (DOCUMENTED, partial):** playoffs → final vs **Italy** for the Technos Cup [S4].
  S7: quarter vs Cameroon, then Argentina, semi vs Brazil or Germany, final Italy.
  S3 cup-phase password `FF7 859 34D7`. → CONFIRM exact bracket (G17).
- **Travel flavor:** Asia by boat, Europe by plane (intro animations) [S7].
- **Victory celebrations** per team [S6]: Korea eats kimchi & breathes fire; Thailand Muay Thai
  kick; Mongolia human horse; Cameroon Warioba rides an ostrich; England electric guitar;
  Italy Rafaello chases teammates with fireworks; Germany Eckert eats sausages; Brazil carnival
  dance; Mexico cactus; Argentina banana juggle; Senegal guts-pose jump; Guinea just rejoices.
- **Vs mode teams:** only 6 (Nekketsu + 5 strong/mid) selectable [S6][S4]; a hack unlocks all [S8].

**UNKNOWN:** exact qualification gate, full bracket seeding, password algorithm, points table
verification, celebration animations. → G13/G17.

---

## 14. Locker room, tactics, morale, player management

**DOCUMENTED** [S1 locker room][S4 §1d/3b][S7]:
- Locker room (szatnia) before each half. Columns [S1]:
  1. **Strategy** (formation, positions, offense/defense AI, keeper sortie).
  2. **Talk to players** (League only): conversation (randomly please/anger), **salary talk**
     (match rewards), **phones** (call e.g. Technos for remaining games/points to finals),
     **player data** (stats/personality/likes/moves), return.
  3. **Start match**.
  4. **Weather** report.
  5. **Standings** (League only; password at bottom).
  6. **Player data** (League only).
  7. **Music** select (re-selectable after 1st half).
- **Gifts/items** change mood [S1 table] (translated names + hex mood deltas):
  SpcShoe +0x80, SpcSprt +0x10, SpcDrnk +0x20, RubrBts +0x40, NewTowl +0x30,
  ScrtVid (-+-+), IdolBom (--++), TdyBear (+-++), AnimeVd (++-), DryPlum (+++--),
  DrySlmn (++-+-), MskoLve (+-). (Patterns likely per-player like/hate responses; verify.)
- **Mood** 0–15 at RAM `0x05d0` (§11); meeting/items modify it; bad mood → ignores commands [S8][S4].
- **Position suitability** shown by face expression (League only) [S4].
- **No changes during a half** [S7].
- **Sound test** hidden in music select (6th track + hold Left + SELECT) [S3].

**UNKNOWN:** mood delta math per gift/player, salary/reward formula, phone call contents,
conversation RNG, exact strategy option values. → G14 measurement.

---

## 15. Penalty shootouts and local multiplayer

**DOCUMENTED** [S4 §1b][S1][S6][S7]:
- **PK mode:** teams alternate kicks; each player gets a try; per turn a lone shooter at the
  goal line has **8 seconds** to score while the opponent controls the default keeper [S4].
  1P vs CPU or 2P versus. P1 chooses playfield conditions.
- **League tie-break:** penalty-kick overtime [S4].
- **Local multiplayer** [S6][S1][S4]:
  - League: 1–2 players (2P = keeper).
  - Match: 2–4 players; P1/P2 captains, P3/P4 keepers. Co-op pairs described in S7
    (1&3&5 / 2&4&6) but authoritative count is 1–4 (Conflict #3).
  - PK: 1–2 players.
  - 4-player requires a multitap; SELECT on controller 3 = absolute pause [S3].
- **Difficulty** Easy/Normal/Hard affects AI and special-shot usage (Easy disables specials) [S6][S11].

**UNKNOWN:** PK exact rules (rounds, sudden death, shooter selection, keeper AI), 8-second
timer behavior, multitap input mapping, co-op control sharing details. → G16/G18 measurement.

---

## 16. Pixel-art proportions, animation timing, audio

**DOCUMENTED (qualitative)** [S7][S6][S14]:
- Characters are **super-deformed** (small bodies, large heads), same height/build, distinct
  faces; some sprites reused from *Downtown Nekketsu Monogatari* [S7].
- 2D pixel art, side-scrolling; weather/surface visual effects; victory celebrations animated.
- **Audio:** selectable BGM per match (locker room music menu); sound test exists [S1][S3].
  Composers: Kazuo Sawa, Taku Urabe [S6 ru.wiki]. (Do **not** copy original music/assets.)

**UNKNOWN (all quantitative):** sprite dimensions/proportions in pixels, palette counts,
animation frame counts & per-frame durations (walk/run/sprint/jump/tackle/shoot/celebration),
tile sizes, scroll parallax, SFX list, BGM track list/tempos. → G19 + measurement throughout.
**Asset policy:** recreate original art/audio or use licensed originals; never extract/commit
copyrighted material (AGENTS.md).

---

## Cross-cutting open questions (priority for measurement)

1. Pitch geometry & camera (§2) — blocks G2.
2. Movement/jump/dash constants & input windows (§3/§4) — blocks G3.
3. Ball physics constants & possession model (§5) — blocks G4.
4. Stat→behavior formulas (§11) — blocks faithful AI/combat (G6/G8/G13).
5. Special-shot timing/probability & terminology mapping (§9) — blocks G10.
6. Qualification gate & cup bracket (§13) — blocks G17.
7. Weather/surface constants (§12) — blocks G11/G12.
8. Animation frame data & audio (§16) — blocks G19 parity sign-off.

All require the emulator measurement pipeline in `MASTER_PLAN.md`. Until measured, implement
clearly-marked **ESTIMATED** provisional constants and record them as such in the parity matrix;
do **not** label them VERIFIED or claim parity.

---

## 17. G5 playable match (research + provisional model)

**G5 research re-check (2026-12-14):** the accessible primary sources were re-fetched. The
kunio.pl manual (S1) re-confirms the strategy screen (formations **2-1-2 / 1-2-2 / 2-2-1**;
Nekketsu optimal slot order **9,10,11,5,3,12**), the 6-team versus list (Nekketsu, Italy,
Germany, Argentina, Brazil, Cameroon) and the two-half match flow. The kunio.pl guide (S2)
re-confirms **6 players per side** (5 field + 1 GK), per-team default tactics (Nekketsu 2-1-2,
Korea 2-1-2), the transcribed roster stats and the play-zone / personality models. The kunio.pl
review (S17-family) re-confirms the control model: **you control one field player (the captain)**
while teammates are commandable / AI — control effectively transfers with play. The gallery
frames (S21 02–06) were studied offline for the **HUD layout** (never committed): a bottom band
of **three panels** — own-team two player cards (controller number or "C", face, name, position,
boxed jersey number) with a **▶ switch arrow**; a centre panel with a **half-flag + count-up
M:SS clock** and a **mini pitch map** (ball marker + owner number); an opponent two-card panel;
a message line ("いけ!", "ごーる"); and a full-band **"GOAL!"** on scoring. S9/S10/S11/S19 remain
behind the sandbox network-approval gate (G0 transcriptions stand); web search returned 403.
**No emulator was run and no ROM is present, so no G5 numeric constant is measured.**

**DOCUMENTED (model):** two **2-minute halves**, a **never-stopping count-up clock** with variable
stoppage computed from goal difference / field situation (S7/S8); **no referee / no fouls**
(S7/S8); set pieces = **throw-in / corner / penalty tie-break** (S7); **only the keeper catches**
(S4); 6-player rosters in the three formations (S1/S2/S16); control one captain (S6/S17); league
tie → **PK overtime** (S4). HUD three-panel character + GOAL! band is **SCREENSHOT-MEASURED
(DOCUMENTED)** from S21.

**UNKNOWN → PROVISIONAL (ESTIMATED) in G5** (implemented in `src/data/match.lua`,
`src/sim/match.lua`, `src/sim/ai.lua`; pending measurement queues #1/#3/#4/#6):
- **Stoppage formula** (M-10): 10 s per goal in the half, capped at 30 s. Monotonic, deterministic.
- **Kickoff / restart placement & taker**: conceding team kicks off after a goal; set pieces place
  the ball at the crossing and give it to the nearest eligible taker (throw-in = opposing last
  toucher; corner = defender-last; goal kick = keeper). Original details UNKNOWN.
- **Player-switch trigger**: auto-switch to the teammate who gains possession, else the nearest
  field teammate to a loose ball (cooldown + hysteresis); never the keeper. HUD ▶ candidate shown.
- **Goal-mouth / crossbar height**: mouth reuses the G2 cage width; a free ball must cross the
  goal line **below CROSSBAR_Z (16 px)** and within the mouth to score (swept crossing). Possessed
  balls clamp at the line and cannot score (must kick). Own goals credited to the opponent.
- **Minimal AI / keeper / combat**: shape-holding teammates, single nearest chaser, carrier
  dribble/pass/shoot, keeper line-positioning + catch + release, slide-steal knockdown + shoulder
  power compare, keeper immune to attacks. All tuning ESTIMATED; full systems are G6/G7/G8.

**G5 scope delivered:** deterministic match state machine (kickoff/play/goal/restart/half-time/
full-time), scoring + own goals + exactly-once, throw-ins/corners/goal kicks, clock + stoppage +
pause-freeze, win/lose/draw + PK hook, rematch, minimal AI + keepers + combat, three-panel pixel
HUD + controlled-player marker. Canonical serialization **v6→v7**. **No parity claimed; nothing
VERIFIED.** Evidence: `docs/evidence/g5/`.

**G5 review remediation (2026-12-14):** six review findings corrected within G5 scope (no G6
work, no asset/HUD redesign). All remain DOCUMENTED-character / ESTIMATED-quantities; **no parity
claimed, nothing VERIFIED** (no emulator run).
- **F-01 incapacitation:** downed / getting-up players cannot acquire, pass, shoot, float, tackle
  or jump with the ball; a knockdown consistently drops the ball at the carrier's feet and clears
  pending intents + tap memory; stale intents never fire during incapacity or after recovery; held
  movement re-baselines to walk once recovery completes; switching / set-piece takers prefer
  eligible (not downed/getting-up) players. Keeper immunity and the G4 action contracts preserved.
- **F-02 input handoff:** physical controller edge history is kept separate from AI entity history
  (and stored as a canonical copy, never the caller array). The controlled entity reads physical
  controller history for its button/movement edges, so an AI→human handoff never fabricates a pass /
  shot / jump / dash / hustle; `set_controlled` seeds walk so held movement stays responsive. Held
  direction re-baselines when kickoff / restart / half-time becomes live; placement clears stale
  pending intents. Non-live phases freeze the ball and players coherently; **FULLTIME continues no
  gameplay and never changes the result**. Pause/resume behavior preserved.
- **F-03 keeper clamp:** the keeper box uses **ordered** lower/upper bounds regardless of attack
  direction (the right-side keeper previously inverted `fx.clamp`). Mirrored positioning +
  interception verified on both sides in both halves. Placeholder keeper scope (full mechanics G7).
- **F-04 canonical completeness:** serialization **v7→v8** adds the physical controller history
  (`ctrl1..N`), formation identity (`m.form1/m.form2` stable codes) and the original first-half
  kickoff team (`m.firstkick`). AI target midpoints use explicit integer halving (`fx.div`) so no
  fractional Q8.8 value is silently truncated. Integer-only sim fields asserted across a full match.
- **F-05 second-half kickoff:** tracked via `first_kick_team` (never overwritten by post-goal
  kickoffs); the second half always kicks off to the opposite team regardless of goals scored
  (regressions for 0/1/2/3 first-half goals).
- **F-06 targeted kicking:** `aim_unit` snaps the target vector to the nearest of the eight arcade
  kick octants using the 22.5° boundary (`tan 22.5° ≈ 106/256`, `balldata.AIM_TAN22`), instead of
  per-axis signs (which turned any tiny vertical offset into a 45° kick). This is a minimal G5
  targeting assist within the DOCUMENTED 8-direction kick character; advanced targeting is G6.
  Pass reception now requires a **distinct intended teammate** to receive (not kicker re-acquisition);
  human-goal evidence verifies the scoring player was under human control when the decisive shot was
  taken; a separate scenario proves AI scoring. Training-mode G4 kick behavior is untouched.

Canonical v8 goldens regenerated: the nine G1–G4 replays are **serialization-only** changes (stripping
the v8 additions reproduces each G5 v7 hash exactly; independently re-verified with exact-integer
Python). G5 replays change from both v8 and the behavior fixes; `g5-fullmatch` bound raised 17000→20000
ticks (accurate AI targeting scores more vs an idle human, so seed 3 hits the stoppage cap in both
halves = 18180 ticks; FULLTIME is frozen). **485 headless tests** incl. dedicated F-01..F-06
regressions and a 12-seed full-match soak (all terminate cleanly, goals == goal-events). Evidence
regenerated: `docs/evidence/g5/`.

**G5 F-07 tackling playability (2026-12-15):** owner native acceptance N4 FAIL (stealing with Z
excessively difficult during actual gameplay; all other N items PASS on reviewed HEAD `b94f35f`).
Investigation (`tools/tackle_probe.lua`, headless deterministic duels + full-AI hunts) found BOTH
restrictive tuning and technical defects: single-tick steal resolution after the 3-tick A+B delay,
ball-only 14 px reach vs a dribble lead of up to 10 px (effective chase reach ~4 px), zero feedback /
zero cost on failed attempts, and control flapping with ghost-fired pending intents (1→2→1).
Remediation is match-mode, human-controlled only, all values PROVISIONAL (ESTIMATED) in
`src/data/match.lua` (queues #4/#6): forgiving reach (18 px, ball OR carrier) with the ball placed at
the tackler's feet on a steal; a committed forward slide (trigger 28 px, speed 3.0, active window
8 ticks re-checking contact) giving reference-informed slide character and forgiving timing; fair
recovery (10 ticks) that eats spam; stable control during pending intents / active slides and no
ghost intents on handoff; drive-stickiness + shot follow-through so steals build attacks (owner
addendum). Keeper immunity, airborne eligibility, knockdown recovery and determinism preserved; AI
tackle behavior and training G1–G4 unchanged. Canonical **v8→v9** (`p.slide`); 14/15 committed
replays serialization-only, `g5-setpieces` also reflects drive stickiness; new `g5-tackling` golden
replay + 26 `tests/test_tackle.lua` regressions (**514 headless tests**); 12-seed soak clean; runtime
↔ headless hashes agree. Evidence: `docs/evidence/g5/tackling.gif` + `docs/evidence/g5/f07-native/`
(focused native N4 retest, agent-scripted; owner macOS N4 retest outstanding). **No parity claimed;
nothing VERIFIED.** Full combat remains G8; PR #6 stays Draft.

**G5 F-08 / F-08B AI fairness, match pace & goal-mouth recovery (2026-12-18):** owner blocking native
feedback — (F-08) opponents sprinting constantly, the human unable to build an attack or sprint before
an immediate re-steal; (F-08B) the ball stuck near the goal, opponents repeatedly slide-tackling an
immune keeper, immediate AI re-steal on human recovery. Headless reproduction (`tools/f08_probe.lua`)
confirmed the AI requested `GAIT_DASH` for every entity, `AI_CHASE_RADIUS` was unenforced, there was no
reaction delay / tackle cooldown, `GK_HOLD_TICKS` was counted in decide cycles (~7.5 s hold), AI tackled
the immune keeper repeatedly, and AI steals did not place the ball at the feet. Remediation is
match-mode AI only, all values PROVISIONAL (ESTIMATED) in `src/data/match.lua` (queue #6): contextual
gait (support/keeper walk, chaser-within-radius/carrier dash) + a gait governor; `AI_CHASE_RADIUS`
enforced; acquisition grace (24 t) + per-player tackle cooldown (30 t) + committed recovery (10 t); AI
never tackles an immune keeper; real-tick keeper hold + distribution `>= GK_DIST_MIN` (30 px); AI steals
place the ball at the feet; handoff gait normalization. These are reference-informed playability values
within the DOCUMENTED character (S4/S6/S9/S17), NOT measured parity; the original AI gait selection /
reaction timing / keeper hold remain UNKNOWN (G6/G7). Keeper immunity, human G3 + F-07 slide contract,
and training G1–G4 preserved (byte-identical). Canonical **v9→v10** (`p.ai_tackle`, `p.ai_gait`,
`ball.settle`); nine G1–G4 goldens serialization-only, seven G5 goldens behavioral (`g5-tackling`
re-authored). **531 headless tests** (15 F-08/F-08B regressions); 12-seed soak clean; runtime ↔ headless
hashes agree. Before/after: team-2 AI dash+hustle 70.0%→13.8%, AI tackle attempts 844→35, keeper hold
6.94 s→0.65 s, AI tackles on immune keeper 2278→0. Evidence: `docs/evidence/g5/f08-native/` (probe
before/after + agent-scripted native session; owner macOS native acceptance outstanding). **No parity
claimed; nothing VERIFIED.** Full tactical AI remains G6; PR #6 stays Draft.

**G5 F-08 delta review (2026-12-18):** an independent reviewer reproduced three stale-intent failures
with controlled fixtures (delayed AI tackle bypassing a new carrier's acquisition grace; attacker
self-knockdown against a far immune keeper; same-tick re-steal of a human steal by an older AI intent).
Root cause: AI tackle eligibility was checked at decision time but not revalidated at action resolution
(`AB_WINDOW` ticks later), and the acquisition stamp landed after same-tick actions. Minimal correction:
record the committed AI action kind (`p.ai_intent`) and revalidate tackle eligibility at execution
(carrier, grace, cooldown, keeper immunity, height, reach); stamp acquisition at the possession
transition; cancel stale AI pass/shot intents; cancel invalid AI keeper attacks without self-knockdown
(human immunity preserved). These remain reference-informed playability rules within the DOCUMENTED
character (S4/S6/S9), NOT measured parity; original AI reaction/decision timing is UNKNOWN (G6). F-07
mechanics + F-08 tuning unchanged; training G1–G4 byte-identical. Canonical **v10→v11** (`p.ai_intent`);
all 16 committed replays serialization-only over v10 (Python-verified). **537 headless tests** (6 delta
regressions); 12-seed soak clean; probe metrics unchanged. Evidence refreshed in
`docs/evidence/g5/f08-native/`. **No parity claimed; nothing VERIFIED.** PR #6 stays Draft.
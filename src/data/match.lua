-- GOL4 match tuning (G5). Data-driven so measured values can replace provisional
-- ones without code changes (MASTER_PLAN §1, measurement queues #1/#3/#4).
--
-- Evidence classes (docs/REFERENCE_SOURCES.md):
--   * DOCUMENTED: behaviour stated by reference sources. The match *model* is
--     DOCUMENTED: two 2-minute halves with a never-stopping count-up clock and
--     variable stoppage (S7/S8); no referee / no fouls (S7/S8); set pieces =
--     throw-in / corner / penalty tie-break (S7); only the keeper catches (S4);
--     6 players per side (5 field + 1 GK) in formations 2-1-2 / 1-2-2 / 2-2-1
--     (S1/S2/S16); control one captain, others AI (S6/S17); league tie -> PK
--     overtime (S4). HUD three-panel layout + GOAL! band is SCREENSHOT-MEASURED
--     (DOCUMENTED) from S21 gallery frames 02-06 (tools study, not committed).
--   * PROVISIONAL (ESTIMATED): every numeric constant below AND every rule detail
--     the sources leave UNKNOWN (kickoff taker, switch trigger, stoppage formula,
--     set-piece placement, keeper positioning, goal-mouth/crossbar height,
--     knockdown frames). The original has NOT been executed here (no ROM /
--     emulator). Each value is reference-informed and tagged; do NOT treat any of
--     these as parity.
--
-- Tick counts are plain integers (60 ticks = 1 s by definition, src.sim.sim).
-- Distances/heights are plain pixels unless a Q8.8 fixed-point value is noted.

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")

local match = {}

-- Match phases (canonical state machine). Integer codes are stable.
match.PHASE = {
  KICKOFF = 0,   -- setup countdown before a half / after a goal
  PLAY = 1,      -- live play (clock runs)
  GOAL = 2,      -- goal celebration, then conceding-team kickoff
  RESTART = 3,   -- throw-in / corner / goal-kick setup countdown
  HALFTIME = 4,  -- half-time presentation, then second-half kickoff
  FULLTIME = 5,  -- full-time result (+ rematch prompt / PK hook)
}
match.PHASE_NAMES = {
  [0] = "kickoff", [1] = "play", [2] = "goal", [3] = "restart",
  [4] = "halftime", [5] = "fulltime",
}

-- Restart kinds (canonical).
match.RESTART = { NONE = 0, KICKOFF = 1, THROWIN = 2, CORNER = 3, GOALKICK = 4 }

-- Half length: two 2-minute halves (DOCUMENTED S7/S8). 2*60*60 ticks.
match.HALF_TICKS = 2 * 60 * 60 -- 7200

-- Stoppage time (M-10). The exact original formula is UNKNOWN (S7/S8: computed
-- from goal difference / field situation). PROVISIONAL (ESTIMATED) formula:
-- 10 s per goal scored in the half, capped at 30 s. Deterministic, monotonic in
-- the canonical goal count. Pending measurement queue #1.
match.STOP_PER_GOAL = 10 * 60 -- 600 ticks (10 s)
match.STOP_MAX = 30 * 60      -- 1800 ticks (30 s)

-- Phase presentation durations (ticks). PROVISIONAL (ESTIMATED): short arcade
-- countdowns / celebrations. Pending measurement queue #1/#9.
match.KICKOFF_TICKS = 60     -- setup before the whistle
match.GOAL_TICKS = 120       -- GOAL! celebration
match.RESTART_TICKS = 45     -- set-piece setup
match.HALFTIME_TICKS = 180   -- half-time presentation
match.FULLTIME_TICKS = 0     -- full time holds until rematch (no auto-advance)

-- Goal mouth / crossbar. The mouth width reuses the G2 provisional cage width
-- (pitch.GOAL_MOUTH). Crossbar HEIGHT is a G5 gameplay constant: a free ball must
-- cross the goal line below this elevation to score. PROVISIONAL (ESTIMATED):
-- set just below the G3 jump / G4 float apex (~16.5 px) so a floated ball at its
-- apex sails over, while ordinary low shots score. Pending measurement queue #1.
match.CROSSBAR_Z = fx.from_int(16)
match.MOUTH_Y0 = pitch.CENTER_Y - pitch.GOAL_MOUTH / 2
match.MOUTH_Y1 = pitch.CENTER_Y + pitch.GOAL_MOUTH / 2

-- Possessed-ball boundary rule (G5 decision; original UNKNOWN). A carrier clamps
-- at the touchline / goal line and records NO out event and NO goal (G4 contract):
-- to score or to put the ball out the carrier must kick. PROVISIONAL.
-- (Implemented by reusing ball.clamp_held; documented here for the matrix.)

-- Player switching (AI-01 / control). Original trigger UNKNOWN; the HUD shows a
-- controlled player + a switch candidate with a ▶ arrow (S21). PROVISIONAL
-- (ESTIMATED) auto-switch model: control follows possession / the nearest field
-- teammate to a loose ball, with a cooldown + hysteresis to avoid flapping. The
-- keeper is never auto-controlled in G5 single-player (2P keeper is G18).
match.SWITCH_COOLDOWN = 20   -- ticks between auto-switches
match.SWITCH_HYSTERESIS = 8  -- px a candidate must be closer to steal control
match.SWITCH_FAR = 64        -- px: beyond this the current player yields readily
-- F-07 attack-building stickiness: while the human is actively DRIVING the
-- controlled player (a direction is held), control only yields to a teammate
-- whose SQUARED distance to the ball is less than 1/SWITCH_DRIVE_RATIO of the
-- current player's (ratio 4 = the candidate must be under HALF the distance),
-- and the SWITCH_FAR yield rule does not apply. Stops mid-run control yanks
-- that kill attacks, at every distance scale. PROVISIONAL (ESTIMATED), queue #6.
match.SWITCH_DRIVE_RATIO = 4

-- Minimal AI (G5 placeholder; full tactical AI is G6). PROVISIONAL (ESTIMATED).
match.AI_DECIDE_TICKS = 10   -- decision refresh cadence (staggered by id)
match.AI_CHASE_RADIUS = 200  -- px: nearest chaser SPRINTS only within this (F-08 enforced)
match.AI_SHOOT_RANGE = 120   -- px from goal: carrier shoots
match.AI_PASS_PRESSURE = 26  -- px: nearest opponent closer than this -> pass
match.AI_SUPPORT_SHIFT = 48  -- px: teammates shift toward the ball advance
match.AI_TACKLE_RANGE = 14   -- px: reuse the G4 slide reach for AI tackles
match.AI_DEADZONE = 3        -- px: stop moving within this of a target

-- F-08 AI fairness / match pace (G5 remediation; full tactical AI is G6).
-- PROVISIONAL (ESTIMATED): the original AI gait selection, reaction timing and
-- tackle cadence are UNKNOWN (REFERENCE_SPEC §6/§7). These are reference-informed
-- playability values, NOT parity. They apply ONLY to AI-controlled entities in
-- match mode; training (G1-G4) and the human G3 movement contract are untouched.
-- Pending measurement queue #6.
--   * Contextual gait: support / positioning / keeper WALK; only the active
--     chaser (within AI_CHASE_RADIUS) and the ball carrier DASH. No AI entity
--     sprints permanently, and an entity never inherits a higher gait than its
--     current role wants (a control handoff cannot leak dash/hustle).
--   * AI_SETTLE_TICKS: after ANY carrier acquires the ball (steal / reception /
--     pickup), opposing AI may not tackle for this many ticks. Gives the new
--     owner -- especially the human -- a real window to accelerate / dribble /
--     pass before pressure arrives (the "immediate re-steal" fix).
--   * AI_TACKLE_COOLDOWN: minimum ticks between one AI player's tackle attempts
--     (hit OR miss). Stops continuous perfectly-timed tackles / free spam.
--   * AI_TACKLE_RECOVER: pose / action-gate recovery after an AI attempt, so a
--     whiffed tackle is visible and costs commitment (fair anti-spam).
match.AI_SETTLE_TICKS = 24
match.AI_TACKLE_COOLDOWN = 30
match.AI_TACKLE_RECOVER = 10

-- F-08 delta review: an AI button intent is committed up to AB_WINDOW ticks before
-- it resolves, and possession can change in between. Record WHAT the AI intended so
-- resolution can revalidate it (a stale pass/shot must not become a tackle/shoulder,
-- and a stale tackle must re-check grace / cooldown / immunity / reach at execution).
-- Internal action codes (canonical via p.ai_intent; inert 0 in training).
match.AI_INTENT = { NONE = 0, PASS = 1, TACKLE = 2, SHOOT = 3 }

-- Captain control mode (G5 slow-arcade spike, DESIGN): contextual commands to
-- AI teammates. Canonical via m.cmd / m.cmd_tick.
match.CMD = { NONE = 0, PASS = 1, SHOOT = 2, PRESS = 3 }
match.CMD_NAMES = { [1] = "PASS!", [2] = "SHOOT!", [3] = "PRESS!" }
match.CMD_TICKS = 120       -- a command stays active this long (2 s)
match.CMD_SHOOT_RANGE = 150 -- px: a SHOOT command is taken from here, else the carrier drives on
match.CMD_RETRY = 6         -- ticks between attempts to carry a command out

-- Minimal goalkeeper (G5 placeholder; full keeper mechanics are G7).
-- PROVISIONAL (ESTIMATED). Only the keeper catches (DOCUMENTED S4).
match.GK_LINE_OFF = 12       -- px: keeper rests this far in front of the goal line
match.GK_TRACK_CLAMP = 40    -- px: keeper tracks ball y within mouth +/- this
match.GK_CATCH_RADIUS = 14   -- px: grounded catch reach
match.GK_CATCH_MAX_Z = fx.from_int(8) -- px: max ball height for a catch
-- F-08B: GK_HOLD_TICKS is counted in REAL simulation ticks (60 = 1 s), NOT in
-- AI decide cycles. The baseline incremented ai_hold once per AI_DECIDE_TICKS,
-- stretching a 0.75 s hold into ~7.5 s of goal-mouth congestion. See ai.gk_decide.
match.GK_HOLD_TICKS = 45     -- ticks the keeper holds before releasing (0.75 s)
match.GK_BOX_DEPTH = 60      -- px: keeper never leaves this depth from goal line
-- F-08B: keeper distribution. The keeper releases to a teammate at least this
-- far away (px) so it does not hand the ball straight back into a goal-mouth
-- crowd; falls back to the nearest teammate when none qualifies. PROVISIONAL.
match.GK_DIST_MIN = 30

-- Minimal combat (G5; full combat is G8). PROVISIONAL (ESTIMATED). Slide steal
-- (G4) knocks the victim down briefly; shoulder (B) uses a simple power compare.
-- No referee / no fouls (DOCUMENTED S7/S8). Keeper immune to direct attacks
-- (DOCUMENTED S4): tackling a keeper knocks the attacker down instead.
match.DOWN_TICKS = 60        -- ticks incapacitated after a knockdown
match.GETUP_TICKS = 24       -- crouch/get-up recovery before acting again
match.SHOULDER_RANGE = 14    -- px: shoulder tackle reach

-- F-07 human slide-tackle playability (G5 remediation; full combat is G8).
-- PROVISIONAL (ESTIMATED): the original tackle hitboxes/reach/frames are UNKNOWN
-- (REFERENCE_SPEC §7), so these are reference-informed playability values, NOT
-- parity. They apply ONLY to the human-controlled player in match mode; the AI
-- keeps the G4/G5 minimal steal (ball-only reach balldata.TACKLE_RANGE, instant
-- check) so AI difficulty is unchanged, and training mode keeps the G4 contract
-- byte-identical. Pending measurement queue #4.
--   * HUMAN_TACKLE_RANGE: forgiving human slide reach, measured to the ball OR
--     the carrier (the dribble lead puts the ball up to DRIBBLE_REACH ahead of
--     the carrier, so ball-only reach made chase steals nearly impossible).
--   * SLIDE_TRIGGER: max ball/carrier distance at which an A press commits a
--     forward slide attempt instead of doing nothing.
--   * SLIDE_ACTIVE: active steal window (ticks) -- the slide lunges forward and
--     re-checks contact every tick, so the press does not need perfect timing.
--   * SLIDE_RECOVER: post-slide recovery (ticks); the action gate eats A/B
--     presses during it (fair anti-spam cost for a whiffed slide).
--   * SLIDE_SPEED: forward lunge speed (px/tick, Q8.8). A committed slide moves
--     the player at this speed in the facing direction; direction input is
--     ignored while sliding (reference-informed slide character, S4/S9).
match.HUMAN_TACKLE_RANGE = 18
match.SLIDE_TRIGGER = 28
match.SLIDE_ACTIVE = 8
match.SLIDE_RECOVER = 10
match.SLIDE_SPEED = fx.from_int(3) -- 3.0 -> 768 (a real lunge, faster than hustle)

-- Formation templates (DOCUMENTED shapes 2-1-2 / 1-2-2 / 2-2-1, S1/S2/S16).
-- Each template lists 6 slots in roster order [MF captain, FW, FW, DF, DF, GK]
-- as { hx = distance from own goal line toward centre, hy = world y }. Home
-- positions mirror for the team attacking left. Coordinates PROVISIONAL
-- (ESTIMATED) within the DOCUMENTED shape; pending measurement queue #1/#6.
match.FORMATIONS = {
  ["2-1-2"] = {
    { hx = 118, hy = 112 }, -- MF captain
    { hx = 196, hy = 72 },  -- FW
    { hx = 196, hy = 152 }, -- FW
    { hx = 64,  hy = 62 },  -- DF
    { hx = 64,  hy = 162 }, -- DF
    { hx = 14,  hy = 112 }, -- GK
  },
  ["1-2-2"] = {
    { hx = 118, hy = 112 },
    { hx = 196, hy = 72 },
    { hx = 196, hy = 152 },
    { hx = 64,  hy = 112 },
    { hx = 110, hy = 62 },
    { hx = 14,  hy = 112 },
  },
  ["2-2-1"] = {
    { hx = 118, hy = 112 },
    { hx = 196, hy = 112 },
    { hx = 110, hy = 72 },
    { hx = 64,  hy = 62 },
    { hx = 64,  hy = 162 },
    { hx = 14,  hy = 112 },
  },
}
match.DEFAULT_FORMATION = "2-1-2"

-- Stable integer codes for canonical serialization of formation identity (review
-- F-04). The formation template drives home_pos at every kickoff, so it is
-- future-affecting state and must be hashed (not just the derived home_x/home_y).
match.FORMATION_CODE = { ["2-1-2"] = 1, ["1-2-2"] = 2, ["2-2-1"] = 3 }

-- Slot roles in roster order (index 6 = goalkeeper).
match.ROLES = { "MF", "FW", "FW", "DF", "DF", "GK" }
match.CAPTAIN_SLOT = 1
match.GK_SLOT = 6

-- Compute a slot's home world position for a team. attack_dir = +1 (attacks the
-- right goal) or -1 (attacks the left goal). Pure integer math.
function match.home_pos(formation, slot, attack_dir)
  local t = match.FORMATIONS[formation] or match.FORMATIONS[match.DEFAULT_FORMATION]
  local s = t[slot]
  local goal_x = (attack_dir > 0) and pitch.GOAL_L_X or pitch.GOAL_R_X
  return goal_x + attack_dir * s.hx, s.hy
end

-- Stoppage ticks for a half given the goals scored in it (PROVISIONAL formula).
function match.stoppage_ticks(goals_in_half)
  local s = goals_in_half * match.STOP_PER_GOAL
  if s > match.STOP_MAX then s = match.STOP_MAX end
  return s
end

return match

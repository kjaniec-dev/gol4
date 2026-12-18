-- GOL4 ball tuning (G4). Data-driven so measured values can replace provisional
-- ones without code changes (MASTER_PLAN §1, measurement queue #3).
--
-- Evidence classes (docs/REFERENCE_SOURCES.md):
--   * DOCUMENTED: behaviour stated by reference sources. The ball *model* is
--     DOCUMENTED: ground + aerial states, float/heel-lift (S1 "przerzucenie
--     piłki nad głową", S9/S10 heel-lift), jump WITH ball on u/d+A+B and
--     Dash+A+B (S1/S2/S9), field players kick/control with feet (only the
--     keeper catches, S4), slide tackle steals directly (S4/S9), wet ball
--     turns blue and slows (S4/S8), electrified ball shocks airborne touchers
--     (S4/S8), sand buries the ball (S1/S4).
--   * PROVISIONAL (ESTIMATED): every numeric constant below. The original has
--     NOT been executed here (no ROM / emulator), so no gravity, restitution,
--     friction, impulse speed, pickup radius or touch cadence is measured.
--     Each value is reference-informed and tagged; pending measurement
--     queue #3. Do NOT treat any of these as parity.
--
-- All values are Q8.8 fixed-point integers (src.sim.fixed) unless noted as a
-- plain tick count / pixel radius. Pure constants + pure helpers only.

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")

local ball = {}

-- Ball states (canonical + animation). HELD = possessed (dribble control);
-- FLY = airborne free ball; ROLL = grounded free ball (moving or at rest).
ball.STATE = { ROLL = 0, FLY = 1, HELD = 2 }
ball.STATE_NAMES = { [0] = "roll", [1] = "fly", [2] = "held" }

-- Player action pose codes (canonical; timer gates re-kick). KICK = pass /
-- float / lift pose, SHOOT = shot pose, SLIDE = slide-tackle pose.
ball.ACTION = { NONE = 0, KICK = 1, SHOOT = 2, SLIDE = 3 }

-- Presentation size (canvas px). PROVISIONAL (ESTIMATED): an 8x8 ball reads
-- against the 16x24 super-deformed players (S21 stills show a small ball,
-- exact sprite size unmeasured). Pending measurement queue #3/#9.
ball.SIZE = 8

-- Start placement. PROVISIONAL (ESTIMATED): G4 training placement 24 px above
-- pitch centre so the controlled player must approach to acquire it; real
-- kickoff placement is G5. Chosen clear of every G1-G3 replay path.
ball.START_X = pitch.CENTER_X
ball.START_Y = pitch.CENTER_Y - 24

-- Gravity (px/tick^2). PROVISIONAL (ESTIMATED): matches the G3 jump gravity so
-- floated balls and jumping players share one arcade feel. Queue #3.
ball.GRAVITY = fx.from_ratio(1, 4) -- 0.25 -> 64

-- Bounce restitution (vertical) and horizontal damping on ground impact.
-- PROVISIONAL (ESTIMATED): a lively-but-decaying Kunio bounce; ~3 visible
-- bounces from a full float before rolling. Queue #3.
ball.BOUNCE_REST = fx.from_ratio(1, 2)  -- 0.5  -> 128
ball.BOUNCE_HDAMP = fx.from_ratio(3, 4) -- 0.75 -> 192

-- A post-bounce upward velocity below this settles into rolling (no infinite
-- micro-bounces). PROVISIONAL (ESTIMATED). Queue #3.
ball.BOUNCE_MIN_VZ = fx.from_ratio(1, 2) -- 0.5 -> 128

-- Ground rolling friction / air drag (px/tick^2, applied per axis toward 0).
-- PROVISIONAL (ESTIMATED): a passed ball rolls ~2 screens before resting;
-- air drag is mild so flight stays readable. Queue #3.
ball.ROLL_FRICTION = fx.from_ratio(1, 32) -- 0.03125 -> 8
ball.AIR_DRAG = fx.from_ratio(1, 64)      -- 0.015625 -> 4

-- Per-axis speed below which a rolling ball snaps to rest.
-- PROVISIONAL (ESTIMATED). Queue #3.
ball.REST_EPS = fx.from_ratio(1, 8) -- 0.125 -> 32

-- Basic pass / shot impulses (px/tick). DOCUMENTED context (A pass / B shoot,
-- S1/S4); magnitudes PROVISIONAL (ESTIMATED). Pass = flat ground roll; shot =
-- faster, low arc. Stat-based power is G13; special shots G10. Queue #3.
ball.PASS_SPEED = fx.from_int(3)          -- 3.0 -> 768
ball.PASS_VZ = 0                          -- flat ground pass
ball.SHOT_SPEED = fx.from_int(5)          -- 5.0 -> 1280
ball.SHOT_VZ = fx.from_ratio(3, 2)        -- 1.5 -> 384 (low arc)

-- Float (A+B, no direction) and heel lift (f/b+A+B) impulses. DOCUMENTED
-- behaviour (S1/S9/S10: lift loses control); magnitudes PROVISIONAL (ESTIMATED).
-- Float reaches the G3 jump apex so the S2 super-shot sequence (jump to the
-- floated ball at apex) stays physically possible in G10. Queue #3.
ball.FLOAT_VZ = fx.from_int(3)            -- 3.0 -> 768
ball.HEEL_VZ = fx.from_ratio(5, 2)        -- 2.5 -> 640
ball.HEEL_SPEED = fx.from_ratio(3, 2)     -- 1.5 -> 384 horizontal

-- Possession pickup: horizontal radius (px), max ball height for a foot
-- control (px), and the kicker re-acquisition lock (ticks). DOCUMENTED model
-- (field players control with feet, height-aware); numbers PROVISIONAL
-- (ESTIMATED). The lock stops a kicker instantly re-grabbing their own pass;
-- OTHER players may intercept immediately. Queue #3.
ball.PICKUP_RADIUS = 10
ball.PICKUP_MAX_Z = fx.from_int(6)
ball.KICK_LOCK = 10

-- Free-ball first-touch kick reach (px): slightly beyond pickup so a player
-- can pass/shoot a reachable free ball without owning it (S1 free-ball A/B).
-- PROVISIONAL (ESTIMATED). Queue #3.
ball.KICK_RADIUS = 12

-- Dribble control: the ball is controlled through periodic touches, not rigid
-- attachment. CONTROL_RADIUS (px) = max owner-ball EUCLIDEAN distance before
-- control is lost; DRIBBLE_REACH (px) = EUCLIDEAN target lead ahead of the
-- owner; touch cadence per gait (ticks). DOCUMENTED model (dribbling, S1/S2);
-- numbers PROVISIONAL (ESTIMATED). Queue #3.
ball.CONTROL_RADIUS = 14
ball.DRIBBLE_REACH = 10
-- Diagonal lead normalization (review F-01): the lead target is placed at
-- EUCLIDEAN DRIBBLE_REACH, so a diagonal facing scales each axis by 1/sqrt(2).
-- Without this, a per-axis reach of 10 puts the diagonal target 14.14 px away
-- -- outside the 14 px control radius -- and straight diagonal sprint
-- dribbling inherently drops the ball. 181/256 = 0.70703125 is the Q8.8
-- approximation of 1/sqrt(2). PROVISIONAL (ESTIMATED); does NOT touch the G3
-- player movement diagonal factor (movement.DIAG stays the classic per-axis
-- full-speed model). Queue #3.
ball.DIAG_LEAD = fx.from_ratio(181, 256)
ball.TOUCH_PERIOD = { 10, 7, 5 } -- walk / dash / hustle (gait tiers 1..3)
ball.FOOT_OFF = 6                -- idle ball rest offset ahead of facing (px)

-- Minimal slide-tackle steal: reach (px) and slide pose duration (ticks).
-- DOCUMENTED behaviour (A near opponent carrier steals directly, S4/S9);
-- numbers PROVISIONAL (ESTIMATED). Knockdown/stun/strength are G8. Queue #3/#4.
ball.TACKLE_RANGE = 14
ball.SLIDE_TICKS = 10

-- Kick recovery (ticks): pose duration AND re-kick gate after a pass/shot.
-- PROVISIONAL (ESTIMATED). Queue #3.
ball.KICK_RECOVER = 8

-- A+B combo window (ticks): a single A/B press is delayed by this window so a
-- staggered second button resolves as A+B (float/lift/jump), never as separate
-- pass+shot. PROVISIONAL (ESTIMATED): ~3 ticks (50 ms) keeps arcade response
-- while covering realistic staggered physical presses. Queue #3.
ball.AB_WINDOW = 3

-- Environmental state hooks (G11/G12 systems; G4 = canonical flags only).
-- DOCUMENTED behaviour: wet ball blue+slower (S4/S8), electrified shocks
-- airborne touchers (S4/S8), sand buries (S1/S4). No mechanics in G4 beyond
-- the wet presentation tint (render-only). Defaults: dry / normal / not buried.
ball.WET_DEFAULT = 0        -- 0..4 wetness level (hook)
ball.ELECTRIFIED_DEFAULT = 0 -- 0/1 (hook)
ball.BURIED_DEFAULT = 0      -- 0/1 sand burial (hook)

-- Out-of-play boundary side codes (canonical hook; set pieces are G5).
ball.OUT = { NONE = 0, LEFT = 1, RIGHT = 2, FAR = 3, NEAR = 4 }

-- Targeted-kick octant boundary (review F-06): tan(22.5deg) = sqrt(2)-1 as a
-- Q8.8 numerator (106/256 = 0.4140625). A target whose |dy|/|dx| is below this
-- snaps to the horizontal octant, above the reciprocal to the vertical octant,
-- else diagonal. PROVISIONAL (ESTIMATED) aiming assist within the DOCUMENTED
-- 8-direction kick character (S1/S4); the original targeting logic is UNKNOWN
-- (G6 commands). Used by src.sim.ball.aim_unit. Queue #3/#6.
ball.AIM_TAN22 = 106

-- Octant facing -> unit direction vector (shared with movement octants).
local OCT_DIR = {
  [0] = { 1, 0 }, [1] = { 1, 1 }, [2] = { 0, 1 }, [3] = { -1, 1 },
  [4] = { -1, 0 }, [5] = { -1, -1 }, [6] = { 0, -1 }, [7] = { 1, -1 },
}
function ball.face_dir(face)
  local d = OCT_DIR[face] or OCT_DIR[2]
  return d[1], d[2]
end

-- Squared horizontal distance (fixed-point inputs, integer result scaled by
-- 256^2; compared against radius^2 * 256^2). Pure integer math.
function ball.dist2(ax, ay, bx, by)
  local dx, dy = ax - bx, ay - by
  return dx * dx + dy * dy
end

function ball.radius2(r)
  return r * r * fx.SCALE * fx.SCALE
end

return ball
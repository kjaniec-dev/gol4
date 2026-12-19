-- GOL4 match-mode FEEL tuning (G5 gameplay rescue).
--
-- These values are GAMEPLAY DESIGN choices made for enjoyment, NOT reference
-- measurements and NOT parity claims (evidence class: DESIGN). They apply only
-- to MATCH mode (sim.new{match=true}); the G1-G4 training world keeps the G3/G4
-- PROVISIONAL constants in src/data/movement.lua / src/data/ball.lua untouched
-- and byte-identical.
--
-- Why a separate module: the rescue diagnosis (docs/evidence/g5-rescue/) found
-- the match was not fun because of a handful of systemic causes -- slow default
-- movement, passes that ignored the held direction and were intercepted most of
-- the time, unaimable shots, a keeper that could only be beaten by geometry,
-- frequent control yanks and an opponent that rarely attacked. Each constant
-- below belongs to one of those fixes.
--
-- Units: Q8.8 fixed-point (src.sim.fixed) for speeds/accelerations, plain ticks
-- (60 = 1 s) and plain pixels otherwise.

local fx = require("src.sim.fixed")

local feel = {}

-- ---------------------------------------------------------------------------
-- Movement. Holding a direction JOGS at a useful speed straight away (baseline
-- walk was 0.68-0.75 px/tick: a full pitch took ~10 s). Double-tap = sprint,
-- triple-tap = burst. The two-button scheme and the double-tap chain are kept.
feel.JOG_SPEED = fx.from_ratio(9, 8)     -- 1.125 px/tick
feel.SPRINT_SPEED = fx.from_ratio(13, 8) -- 1.625
feel.BURST_SPEED = fx.from_int(2)        -- 2.0  (human only; AI never bursts)
-- A ball carrier is a little slower than a free runner, so a defender who
-- commits can catch a sprinting dribbler -- but a burst still escapes a sprint.
feel.CARRY_MULT = fx.from_ratio(15, 16)
-- Snappy acceleration: jog in 3 ticks, sprint in 4, reverse in ~7.
feel.ACCEL = fx.from_ratio(7, 16)        -- 0.4375 px/tick^2
feel.FRICTION = fx.from_ratio(7, 16)
-- Double-tap window (a little more forgiving than training's 12).
feel.TAP_WINDOW = 15

-- ---------------------------------------------------------------------------
-- Dribbling. The ball stays under control while turning (no pop-loose on a
-- sharp turn); it is lost only to a tackle, a knockdown or your own kick. The
-- visible touch cycle pushes the ball out to TOUCH_LEAD and lets it roll back
-- to FOOT_LEAD, so dribbling still reads as kicking the ball along.
feel.FOOT_LEAD = 6          -- px ahead of the feet when stationary / between touches
feel.TOUCH_LEAD = 11        -- px ahead right after a touch
feel.BALL_FOLLOW = 3        -- px/tick the ball may swing around the feet when turning
feel.TOUCH_PERIOD = { 14, 11, 9 } -- jog / sprint / burst touch cadence (ticks)

-- ---------------------------------------------------------------------------
-- Passing. The held direction picks the teammate: the best-aligned teammate in
-- a cone around the direction (no direction = facing). The ball is played to
-- where the receiver will be, at a pace that arrives with ARRIVE_SPEED, and
-- control hands to the receiver at the kick. With nobody in the cone the ball
-- is played into space along the direction.
feel.PASS_CONE_COS = 164    -- Q8.8 cos(~50 deg): teammates outside are not candidates
feel.PASS_MIN = 16          -- px
feel.PASS_MAX = 230         -- px
feel.PASS_DIST_WEIGHT = 2   -- score = cos_q - dist_px * W / 5 - lane penalty
feel.PASS_LANE_PENALTY = 60 -- an opponent sitting in the lane
feel.PASS_LANE_WIDTH = 10   -- px from the pass line that counts as "in the lane"
feel.ARRIVE_SPEED = fx.from_ratio(11, 4)   -- 2.75 px/tick when the ball reaches the receiver
feel.PASS_SPEED_MIN = fx.from_int(3)      -- 3.0
feel.PASS_SPEED_MAX = fx.from_int(5)      -- 5.0
feel.SPACE_PASS = 72        -- px: length of a pass into space
feel.SPACE_RECEIVER = 110   -- px: a teammate within this of the landing point runs onto it
feel.PASS_TIMEOUT = 150     -- ticks a pass stays "live" for the receiver
feel.LEAD_DIV = 3           -- receiver lead time = dist_px / LEAD_DIV ticks (capped)
feel.LEAD_MAX = 40          -- ticks
feel.RECEIVE_PICKUP = 12    -- px: the intended receiver's foot reach for the pass
-- Kick grace: for the first KICK_GRACE ticks after a pass leaves the boot only
-- its receiver may take it, so a pass is not picked off by the presser standing
-- at the kicker's feet. Further down the lane it can be intercepted normally.
feel.KICK_GRACE = 5

-- ---------------------------------------------------------------------------
-- Shooting. B aims at the goal: hold UP / DOWN for that side of the goal; with
-- neither, the shot goes to the side AWAY from the keeper. A small seeded error
-- grows with distance, so close shots are reliable and long shots are hopeful.
feel.SHOT_SPEED = fx.from_int(5)
feel.SHOT_SPEED_RUN = fx.from_ratio(11, 2) -- 5.5 when shooting at sprint / burst
feel.SHOT_VZ = fx.from_int(1)              -- low drive
feel.SHOT_VZ_LONG = fx.from_int(2)         -- dipping long shot
feel.SHOT_LONG = 170        -- px: beyond this the shot is lofted
feel.SHOT_POST_IN = 8       -- px inside the post the shot aims for
feel.SHOT_ERR_DIV = 18      -- seeded aim error = +/- dist_px / DIV px

-- ---------------------------------------------------------------------------
-- Goalkeeper. Positions on the bisector of the ball and the goal centre
-- (instead of hugging the near post), reacts to a shot after GK_REACT ticks and
-- dives toward the predicted crossing point. Beatable by placement and pace,
-- not by geometry tricks.
feel.GK_REACT = 7           -- ticks after the kick before the dive starts
feel.GK_DIVE_SPEED = fx.from_ratio(9, 4) -- 2.25 px/tick lateral dive
feel.GK_DIVE_TICKS = 12     -- longest dive (ticks)
feel.GK_DIVE_MIN = 10       -- px: closer than this the keeper steps across instead
feel.GK_DIVE_RECOVER = 14   -- ticks on the ground after a dive (a beaten keeper is beaten)
feel.GK_SHOT_MIN = fx.from_int(3)        -- ball speed at or above this counts as a shot on goal
feel.GK_ANGLE_NUM = 1       -- keeper y = centre + (ball_y - centre) * NUM / DEN
feel.GK_ANGLE_DEN = 2
feel.GK_HOLD = 40           -- ticks before distributing

-- ---------------------------------------------------------------------------
-- Control switching. Possession and passes decide control; otherwise control
-- only moves to a clearly better-placed teammate, and never while you steer
-- toward the ball. A on defence (out of tackle reach) switches manually.
feel.SWITCH_COOLDOWN = 30
feel.SWITCH_RATIO = 3       -- idle: candidate's squared distance * RATIO < current's
feel.SWITCH_DRIVE_RATIO = 5 -- steering: much stricter (~45% of the distance)
feel.SWITCH_KEEP = 36       -- px: within this of the ball/carrier, never auto-switch
feel.MANUAL_SWITCH_GAIN = 24 -- px: manual switch only to someone this much closer
feel.SWITCH_BEATEN = 24     -- px: the carrier is this far past you (toward your goal)
feel.SWITCH_FAR_DEF = 90    -- px: or you are this far from the carrier

-- ---------------------------------------------------------------------------
-- Combat reward. A successful slide keeps you moving: short recovery, ball at
-- your feet, carrier down. Misses still cost the full committed slide.
feel.STEAL_RECOVER = 6

-- ---------------------------------------------------------------------------
-- Team AI (shape + roles). Shared by both teams' AI players.
feel.SHAPE_SHIFT_NUM = 3    -- block follows the ball x by NUM/DEN
feel.SHAPE_SHIFT_DEN = 5
feel.ATTACK_PUSH = 28       -- px the whole block steps up while attacking
feel.RUN_AHEAD = 56         -- px forwards run ahead of the carrier
feel.SUPPORT_BACK = 30      -- px the midfielder trails the carrier
feel.SUPPORT_SIDE = 44      -- px the midfielder offsets to the side
feel.FW_GOAL_GAP = 44       -- px forwards stop short of the goal line
feel.LANE_AVOID = 22        -- px: support players step out of an opponent's shadow
feel.COVER_GAP = 14         -- px a cover defender sits goal-side of its mark
feel.PRESS_GAP = 8          -- px the presser stands goal-side of the carrier
feel.AI_SHOOT = 100         -- px from goal: AI shoots
feel.AI_SHOOT_CLOSE = 64    -- px: AI shoots regardless of angle
feel.AI_PRESSURE = 30       -- px: an opponent this close (ahead) pressures the carrier
feel.AI_FORWARD_PASS = 3    -- 1-in-N chance per decision of an unforced forward pass
feel.AI_DODGE = 28          -- px sidestep when a defender blocks the dribble line

-- ---------------------------------------------------------------------------
-- Camera (match): faster follow so shots and long passes stay on screen, with a
-- small look-ahead in the direction of play.
feel.CAM_MAX_X = 6
feel.CAM_LOOKAHEAD = 28     -- px ahead of the controlled player's facing (x)

return feel

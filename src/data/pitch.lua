-- GOL4 pitch & world geometry (G2). Data-driven so measured values can replace
-- provisional ones without code changes (MASTER_PLAN §1).
--
-- Evidence classes (docs/REFERENCE_SOURCES.md):
--   * SCREENSHOT-MEASURED (DOCUMENTED): derived by automated pixel analysis of
--     published original-game frames (S1 gallery, 256x240). Reproducible with
--     tools/measure_pitch.py. NOT VERIFIED: no emulator run in this environment.
--   * PROVISIONAL (ESTIMATED): inferred to match the reference's visual
--     character; pending measurement queue #1 (pitch geometry / camera).
--
-- World coordinates are independent of screen coordinates: x runs along the
-- pitch length (left goal -> right goal), y runs across the pitch width
-- (far touchline -> near touchline). The camera maps a world window onto the
-- 256x188 playfield; the bottom 52 rows are the HUD band.

local pitch = {}

-- Presentation (SCREENSHOT-MEASURED: full frame 256x240; HUD band y188..239).
pitch.VIEW_W = 256
pitch.VIEW_H = 188
pitch.HUD_H = 52

-- World extents.
-- PROVISIONAL (ESTIMATED): pitch ~2 screens long; vertical scroll range small
-- (reference frames show the far touchline sometimes above the screen top).
pitch.WORLD_LEN = 512
pitch.WORLD_WID = 224
-- PROVISIONAL (ESTIMATED): grass runoff depth above the far touchline (world
-- y < 0). Reference frames show striped grass runoff there, NOT stands. The
-- stands/crowd band was an early visual suggestion without reference evidence;
-- it is retained only as an optional presentation variant (SHOW_STANDS).
pitch.RUNOFF_DEPTH = 40
-- PROVISIONAL (ESTIMATED, F-06): grass runoff depth below the near touchline
-- (world y > PLAY_Y1). Extends the bottom camera clamp so the controlled
-- player's full sprite + ground shadow and the near touchline itself stay
-- visible above the HUD band at the playable boundary. Pending measurement
-- queue #1; sized from the sprite/shadow presentation extents, not measured.
pitch.RUNOFF_NEAR = 16
-- Optional presentation variant (default off = faithful grass runoff). Turning
-- this on draws the invented stands/crowd band; it is NOT reference-evidenced.
pitch.SHOW_STANDS = false

-- Goal lines / playable boundary.
-- PROVISIONAL (ESTIMATED): runoff behind each goal line for the net structure.
pitch.GOAL_L_X = 32
pitch.GOAL_R_X = 480
pitch.PLAY_X0 = pitch.GOAL_L_X
pitch.PLAY_X1 = pitch.GOAL_R_X
pitch.PLAY_Y0 = 0
pitch.PLAY_Y1 = pitch.WORLD_WID

-- Markings.
-- PROVISIONAL (ESTIMATED) proportions, character-matched to reference frames.
pitch.CENTER_X = 256
pitch.CENTER_Y = 112
pitch.CIRCLE_R = 24
pitch.PEN_DEPTH = 96
pitch.PEN_WID = 144
pitch.PEN_SPOT = 48
-- Penalty arc (D): DOCUMENTED character (S21 frames 03/05/06) = a bulge on the
-- OUTER edge of the penalty box, centred on the box edge at pitch centre-line,
-- protruding away from the goal. Radius is PROVISIONAL (ESTIMATED ~28px from
-- stills); the arc is drawn as the half of the circle outside the box.
pitch.ARC_R = 28
pitch.GOAL_AREA_DEPTH = 32
pitch.GOAL_AREA_WID = 72
-- Goal mouth / net cage.
-- PROVISIONAL (ESTIMATED): reference nets span roughly half the visible pitch
-- width (exaggerated Kunio-style goals, not real-world proportions). The cage
-- has real height/depth: a fine grid net, a double white frame with a dark
-- outline, and a crossbar divider splitting a back (upper) panel from a near
-- (lower) panel that is offset outward to suggest depth (S21 frames 02/05/06).
pitch.GOAL_MOUTH = 96
pitch.NET_DEPTH = 24
-- Crossbar divider position as a fraction of the mouth height (back panel is
-- the taller upper part). PROVISIONAL (ESTIMATED from stills).
pitch.GOAL_BAR_FRAC = 0.55
-- Near (lower) panel outward offset and extra outer width (depth suggestion).
-- PROVISIONAL (ESTIMATED).
pitch.GOAL_LOWER_OFF = 4
pitch.GOAL_LOWER_EXTRA = 6
-- Outermost cage extent beyond the net back line, used for endpoint framing so
-- the whole goal structure stays on screen at the camera limits (F-01).
-- PROVISIONAL (ESTIMATED): covers lower-panel offset + frame thickness.
pitch.GOAL_FRAME_PAD = 12
-- Grass margin kept outside the projected goal at the camera endpoint.
-- PROVISIONAL (ESTIMATED).
pitch.CAM_FRAME_MARGIN = 6

-- Camera.
-- PROVISIONAL (ESTIMATED): dead zone + max scroll speed pending measurement
-- queue #1. Dead zone is in screen pixels around the playfield centre.
pitch.CAM_DZ_X = 48
pitch.CAM_DZ_Y = 32
pitch.CAM_MAX_X = 3
pitch.CAM_MAX_Y = 2

-- Perspective.
-- PROVISIONAL (ESTIMATED): horizontal scale grows linearly with screen depth
-- (world-vertical lines lean away from the screen centre, as measured in the
-- reference frames: left goal line leans down-left, right goal line down-right).
-- Q8.8 growth over the full playfield height (64/256 = 0.25).
pitch.PERSP = 64

-- Mowing stripes.
-- SCREENSHOT-MEASURED: 8-row horizontal bands, alternate solid / 50% dither.
pitch.STRIPE_H = 8

return pitch

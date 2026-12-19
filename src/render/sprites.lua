-- Original clean-room directional pixel art for G3 (MASTER_PLAN amendment 1),
-- extended with G4 action poses (kick/shoot/slide; legs only, heads/torsos
-- reused — no asset redesign). Hand-authored sprite maps; NOTHING extracted
-- from the original game.
-- Proportions follow the documented super-deformed style (large expressive head,
-- compact body; REFERENCE_SPEC §16, AR-01) on the G2-approved 16x24 canvas.
--
-- G3 evolves the single G2 representative sprite into a coherent directional set
-- with animation: idle / walk / run / jump / land across five views (front, back,
-- side, front-3/4, back-3/4). Left/right and the diagonal mirrors are produced by
-- horizontal flip at draw time, NOT by rotating a front-facing sprite. Pose
-- character (profile head for side, back-of-head for up, forward-leaning run,
-- tucked jump, crouch landing) is DOCUMENTED from reference stills (S21); frame
-- counts / cadence are PROVISIONAL (ESTIMATED), pending measurement queue #2/#9.
--
-- The maps are plain data so they can be validated headless; build() turns them
-- into LÖVE images at init (render-side only).

local sprites = {}

-- Palette keys: '.' transparent, 'o' outline, 's' skin, 'S' skin shade,
-- 'h' hair, 'H' hair highlight, 'j' shirt, 'J' shirt shade, 'k' shorts,
-- 'K' shorts shade, 'c' socks, 'b' boots, 'e' eye, 'w' eye white, 'm' mouth.
sprites.PALETTE = {
  o = { 0.10, 0.08, 0.10 },
  s = { 0.98, 0.76, 0.55 },
  S = { 0.85, 0.60, 0.42 },
  h = { 0.20, 0.13, 0.10 },
  H = { 0.38, 0.26, 0.18 },
  j = { 0.95, 0.95, 0.95 },
  J = { 0.70, 0.70, 0.70 },
  k = { 0.80, 0.15, 0.15 },
  K = { 0.55, 0.10, 0.10 },
  c = { 0.95, 0.95, 0.95 },
  b = { 0.15, 0.12, 0.12 },
  e = { 0.10, 0.08, 0.10 },
  w = { 0.98, 0.98, 0.98 },
  m = { 0.80, 0.50, 0.35 },
}

-- Per-kit colours (shirt/shorts/socks). 1-4 = local-player kits (training),
-- 3 doubles as the goalkeeper kit (green, distinct from both match teams),
-- 5/6 = the G5 match teams (see below). Original placeholders; G13 may refine. Training
-- entities use kit = id, so the G1-G4 local-player identities are preserved.
sprites.KITS = {
  { j = { 0.95, 0.95, 0.95 }, k = { 0.80, 0.15, 0.15 }, c = { 0.95, 0.95, 0.95 } },
  { j = { 0.85, 0.20, 0.20 }, k = { 0.95, 0.95, 0.95 }, c = { 0.85, 0.20, 0.20 } },
  { j = { 0.20, 0.70, 0.35 }, k = { 0.10, 0.40, 0.20 }, c = { 0.95, 0.85, 0.20 } },
  { j = { 0.95, 0.80, 0.25 }, k = { 0.20, 0.20, 0.25 }, c = { 0.95, 0.80, 0.25 } },
  -- G5 rescue match kits (original): 5 = Riverside Rockets (sky blue / white),
  -- 6 = Harbor Hawks (orange / navy). Kits 1-4 stay the local-player identities.
  { j = { 0.35, 0.65, 0.95 }, k = { 0.95, 0.95, 0.95 }, c = { 0.35, 0.65, 0.95 } },
  { j = { 0.95, 0.50, 0.15 }, k = { 0.15, 0.18, 0.40 }, c = { 0.95, 0.50, 0.15 } },
}

sprites.W = 16
sprites.H = 24

-- ---------------------------------------------------------------------------
-- Authored blocks. Each view = head (12 rows) + torso (7 rows) + legs (5 rows).
-- Legs/arms vary per animation frame; the head stays expressive and large.
-- ---------------------------------------------------------------------------

-- FRONT head: face the camera, both eyes, brow + mouth (G2-approved F-05 head).
local FRONT_HEAD = {
  "....oooooo......",
  "...ohhhhhho.....",
  "..ohhHhhHhho....",
  "..ohhhhhhhho....",
  "..osssssssso....",
  "..osssssssso....",
  "..oswwsswwso....",
  "..oseesseeso....",
  "..osssssssso....",
  "..osSmmmmSso....",
  "...osssssso.....",
  "....oooooo......",
}

-- BACK head: back of the head (hair, no face) for facing away (up).
local BACK_HEAD = {
  "....oooooo......",
  "...ohhhhhho.....",
  "..ohhhhhhhho....",
  "..ohHhhhhHho....",
  "..ohhhhhhhho....",
  "..ohhhhhhhho....",
  "..ohhhhhhhho....",
  "..ohhhhhhhho....",
  "..ohhhhhhhho....",
  "...ohhhhhho.....",
  "...osssssso.....",
  "....oooooo......",
}

-- SIDE head (facing right): profile, one eye toward the right, hair at the back.
local SIDE_HEAD = {
  "....oooooo......",
  "...ohhhhhho.....",
  "..ohhHhhhhho....",
  "..ohhhhhhhho....",
  "..ohhhssssso....",
  "..ohhssssssso...",
  "..ohhsssswsso...",
  "..ohhssssesso...",
  "..ohhssssssSo...",
  "..ohhsssmSSo....",
  "...ohssssso.....",
  "....oooooo......",
}

-- FRONT-3/4 head (facing down-right): both eyes but shifted right, cheek shade.
local FRONTDIAG_HEAD = {
  "....oooooo......",
  "...ohhhhhho.....",
  "..ohhHhhHhho....",
  "..ohhhhhhhho....",
  "..osssssssso....",
  "..osssssssso....",
  "..osswwsswso....",
  "..osseesseso....",
  "..osssssssso....",
  "..osSmmmmSso....",
  "...osssssso.....",
  "....oooooo......",
}

-- BACK-3/4 head (facing up-right): mostly hair, a sliver of cheek on the right.
local BACKDIAG_HEAD = {
  "....oooooo......",
  "...ohhhhhho.....",
  "..ohhhhhhhho....",
  "..ohHhhhhHho....",
  "..ohhhhhhhho....",
  "..ohhhhhhhso....",
  "..ohhhhhhhso....",
  "..ohhhhhhhso....",
  "..ohhhhhhhho....",
  "...ohhhhhho.....",
  "...osssssso.....",
  "....oooooo......",
}

-- Torsos (7 rows). Arms at sides for idle; slight swing for walk/run.
local FRONT_TORSO = {
  "..ojjjjjjjjo....",
  ".osjjjjjjjjso...",
  ".osjJjjjjJjso...",
  ".osjJjjjjJjso...",
  "..ojjjjjjjjo....",
  "..okkkkkkkko....",
  "..okKkkkkKko....",
}
local FRONT_TORSO_WA = { -- left arm forward, right arm back
  "..ojjjjjjjjo....",
  ".osjjjjjjjJso...",
  ".osjJjjjjJjso...",
  "..sjJjjjjJjso...",
  "..ojjjjjjjjo....",
  "..okkkkkkkko....",
  "..okKkkkkKko....",
}
local FRONT_TORSO_WB = { -- right arm forward, left arm back
  "..ojjjjjjjjo....",
  ".osJjjjjjjjso...",
  ".osjJjjjjJjso...",
  ".osjJjjjjJjs....",
  "..ojjjjjjjjo....",
  "..okkkkkkkko....",
  "..okKkkkkKko....",
}
local BACK_TORSO = FRONT_TORSO
local BACK_TORSO_WA = FRONT_TORSO_WA
local BACK_TORSO_WB = FRONT_TORSO_WB
local SIDE_TORSO = { -- narrower profile, one arm visible
  "...ojjjjjjo.....",
  "...ojjjjjjso....",
  "...ojJjjjjso....",
  "...ojJjjjjso....",
  "...ojjjjjjo.....",
  "...okkkkkko.....",
  "...okKkkkko.....",
}
local SIDE_TORSO_WA = {
  "...ojjjjjjo.....",
  "...ojjjjjjso....",
  "...ojJjjjJso....",
  "..sojJjjjjso....",
  "...ojjjjjjo.....",
  "...okkkkkko.....",
  "...okKkkkko.....",
}
local SIDE_TORSO_WB = {
  "...ojjjjjjo.....",
  "...ojjjjjjso....",
  "...ojJjjjJso....",
  "...ojJjjjjsoS...",
  "...ojjjjjjo.....",
  "...okkkkkko.....",
  "...okKkkkko.....",
}
local FRONTDIAG_TORSO = FRONT_TORSO
local FRONTDIAG_TORSO_WA = FRONT_TORSO_WA
local FRONTDIAG_TORSO_WB = FRONT_TORSO_WB
local BACKDIAG_TORSO = FRONT_TORSO
local BACKDIAG_TORSO_WA = FRONT_TORSO_WA
local BACKDIAG_TORSO_WB = FRONT_TORSO_WB

-- Legs (5 rows). Idle = together; walk/run = scissor; jump = tucked; land = bent.
local LEGS_IDLE = {
  "...oss..sso.....",
  "...occ..cco.....",
  "...occ..cco.....",
  "..obbo..obbo....",
  "..oooo..oooo....",
}
local LEGS_WALK_A = { -- left foot planted, right foot lifted (stepping)
  "...oss..sso.....",
  "...occ..cco.....",
  "...occ..obbo....",
  "..obbo..oooo....",
  "..oooo..........",
}
local LEGS_WALK_B = { -- right foot planted, left foot lifted
  "...oss..sso.....",
  "...occ..cco.....",
  "..obbo..cco.....",
  "..oooo..obbo....",
  "........oooo....",
}
local LEGS_RUN_A = { -- wide stride, left extended
  "...oss..sso.....",
  "..occ....cco....",
  "..occ.....cco...",
  ".obbo.....obbo..",
  ".oooo.....oooo..",
}
local LEGS_RUN_B = { -- wide stride, right extended
  "...oss..sso.....",
  "..occ....cco....",
  ".cco......occ...",
  ".obbo.....obbo..",
  ".oooo.....oooo..",
}
local LEGS_JUMP = { -- tucked up
  "...oss..sso.....",
  "...occ..cco.....",
  "..obbo..obbo....",
  "..oooo..oooo....",
  "................",
}
local LEGS_LAND = { -- crouch: knees bent, feet wide
  "..oss....sso....",
  "..occ....cco....",
  ".obbo....obbo...",
  ".oooo....oooo...",
  "................",
}
-- Side legs (profile): scissor fore/aft.
local SIDE_LEGS_IDLE = {
  "....oss.sso.....",
  "....occ.cco.....",
  "....occ.cco.....",
  "...obbo.obbo....",
  "...oooo.oooo....",
}
local SIDE_LEGS_WALK_A = {
  "....oss.sso.....",
  "....occ.cco.....",
  "...occ...cco....",
  "...obbo..obbo...",
  "...oooo..oooo...",
}
local SIDE_LEGS_WALK_B = {
  "....oss.sso.....",
  "....occ.cco.....",
  "....occ..cco....",
  "..obbo...obbo...",
  "..oooo...oooo...",
}
local SIDE_LEGS_RUN_A = {
  "....oss.sso.....",
  "...occ...cco....",
  "..occ.....cco...",
  "..obbo....obbo..",
  "..oooo....oooo..",
}
local SIDE_LEGS_RUN_B = {
  "....oss.sso.....",
  "....occ..cco....",
  "..occ.....cco...",
  ".obbo......obbo.",
  ".oooo......oooo.",
}
local SIDE_LEGS_JUMP = {
  "....oss.sso.....",
  "....occ.cco.....",
  "...obbo.obbo....",
  "...oooo.oooo....",
  "................",
}
local SIDE_LEGS_LAND = {
  "...oss...sso....",
  "...occ...cco....",
  "..obbo...obbo...",
  "..oooo...oooo...",
  "................",
}

-- G4 action legs (pass / shoot / slide-tackle). Heads and torsos are REUSED
-- from the G3 set (no asset redesign); only the legs change. Pose character
-- is provisional; frame counts/cadence pending measurement queue #3/#9.
local LEGS_KICK = { -- pass: kicking foot planted forward, short follow-through
  "...oss..sso.....",
  "...occ..cco.....",
  "...occ..cco.....",
  "..obbo.obbbo....",
  "..oooo.ooooo....",
}
local LEGS_SHOOT = { -- shot: kicking leg extended further (big swing)
  "...oss..sso.....",
  "...occ..cco.....",
  "...occ..ccco....",
  "..obbo...obbo...",
  "..oooo...oooo...",
}
local LEGS_SLIDE = { -- slide tackle: low lunge, legs spread wide
  "..oss....sso....",
  ".occ......cco...",
  "obbo.......cco..",
  "oooo.......obbo.",
  "...........oooo.",
}
local SIDE_LEGS_KICK = { -- profile: kicking leg extended forward (right)
  "....oss.sso.....",
  "....occ.cco.....",
  "....occ.ccccbo..",
  "...obbo..oooo...",
  "...oooo.........",
}
local SIDE_LEGS_SHOOT = { -- profile: full follow-through extension
  "....oss.sso.....",
  "...occ..cco.....",
  "...occ..ccccbo..",
  "..obbo...oooo...",
  "..oooo..........",
}
local SIDE_LEGS_SLIDE = { -- profile: horizontal lunge, trailing leg back
  "...oss...sso....",
  "..occ.....cco...",
  ".obbo......ccbo.",
  ".oooo......oooo.",
  "................",
}

local function compose(head, torso, legs)
  local m = {}
  for _, r in ipairs(head) do m[#m + 1] = r end
  for _, r in ipairs(torso) do m[#m + 1] = r end
  for _, r in ipairs(legs) do m[#m + 1] = r end
  return m
end

-- POSES[view][anim] = array of 16x24 frame maps.
sprites.POSES = {
  front = {
    idle = { compose(FRONT_HEAD, FRONT_TORSO, LEGS_IDLE) },
    walk = { compose(FRONT_HEAD, FRONT_TORSO_WA, LEGS_WALK_A),
             compose(FRONT_HEAD, FRONT_TORSO_WB, LEGS_WALK_B) },
    run  = { compose(FRONT_HEAD, FRONT_TORSO_WA, LEGS_RUN_A),
             compose(FRONT_HEAD, FRONT_TORSO_WB, LEGS_RUN_B) },
    jump = { compose(FRONT_HEAD, FRONT_TORSO, LEGS_JUMP) },
    land = { compose(FRONT_HEAD, FRONT_TORSO, LEGS_LAND) },
    kick = { compose(FRONT_HEAD, FRONT_TORSO, LEGS_KICK) },
    shoot = { compose(FRONT_HEAD, FRONT_TORSO, LEGS_SHOOT) },
    slide = { compose(FRONT_HEAD, FRONT_TORSO, LEGS_SLIDE) },
  },
  back = {
    idle = { compose(BACK_HEAD, BACK_TORSO, LEGS_IDLE) },
    walk = { compose(BACK_HEAD, BACK_TORSO_WA, LEGS_WALK_A),
             compose(BACK_HEAD, BACK_TORSO_WB, LEGS_WALK_B) },
    run  = { compose(BACK_HEAD, BACK_TORSO_WA, LEGS_RUN_A),
             compose(BACK_HEAD, BACK_TORSO_WB, LEGS_RUN_B) },
    jump = { compose(BACK_HEAD, BACK_TORSO, LEGS_JUMP) },
    land = { compose(BACK_HEAD, BACK_TORSO, LEGS_LAND) },
    kick = { compose(BACK_HEAD, BACK_TORSO, LEGS_KICK) },
    shoot = { compose(BACK_HEAD, BACK_TORSO, LEGS_SHOOT) },
    slide = { compose(BACK_HEAD, BACK_TORSO, LEGS_SLIDE) },
  },
  side = {
    idle = { compose(SIDE_HEAD, SIDE_TORSO, SIDE_LEGS_IDLE) },
    walk = { compose(SIDE_HEAD, SIDE_TORSO_WA, SIDE_LEGS_WALK_A),
             compose(SIDE_HEAD, SIDE_TORSO_WB, SIDE_LEGS_WALK_B) },
    run  = { compose(SIDE_HEAD, SIDE_TORSO_WA, SIDE_LEGS_RUN_A),
             compose(SIDE_HEAD, SIDE_TORSO_WB, SIDE_LEGS_RUN_B) },
    jump = { compose(SIDE_HEAD, SIDE_TORSO, SIDE_LEGS_JUMP) },
    land = { compose(SIDE_HEAD, SIDE_TORSO, SIDE_LEGS_LAND) },
    kick = { compose(SIDE_HEAD, SIDE_TORSO, SIDE_LEGS_KICK) },
    shoot = { compose(SIDE_HEAD, SIDE_TORSO, SIDE_LEGS_SHOOT) },
    slide = { compose(SIDE_HEAD, SIDE_TORSO, SIDE_LEGS_SLIDE) },
  },
  frontdiag = {
    idle = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO, LEGS_IDLE) },
    walk = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO_WA, LEGS_WALK_A),
             compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO_WB, LEGS_WALK_B) },
    run  = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO_WA, LEGS_RUN_A),
             compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO_WB, LEGS_RUN_B) },
    jump = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO, LEGS_JUMP) },
    land = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO, LEGS_LAND) },
    kick = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO, LEGS_KICK) },
    shoot = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO, LEGS_SHOOT) },
    slide = { compose(FRONTDIAG_HEAD, FRONTDIAG_TORSO, LEGS_SLIDE) },
  },
  backdiag = {
    idle = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO, LEGS_IDLE) },
    walk = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO_WA, LEGS_WALK_A),
             compose(BACKDIAG_HEAD, BACKDIAG_TORSO_WB, LEGS_WALK_B) },
    run  = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO_WA, LEGS_RUN_A),
             compose(BACKDIAG_HEAD, BACKDIAG_TORSO_WB, LEGS_RUN_B) },
    jump = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO, LEGS_JUMP) },
    land = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO, LEGS_LAND) },
    kick = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO, LEGS_KICK) },
    shoot = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO, LEGS_SHOOT) },
    slide = { compose(BACKDIAG_HEAD, BACKDIAG_TORSO, LEGS_SLIDE) },
  },
}

-- Representative front-idle sprite (G2 compat; test_sprites checks this map).
sprites.PLAYER = sprites.POSES.front.idle[1]

-- G5 minimal knockdown pose: a player lying on the ground (view-independent).
-- Original clean-room art; full combat/get-up animation is G8/G19. Get-up reuses
-- the landing crouch (land). PROVISIONAL character.
local DOWN_MAP = {
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "..oooo..........",
  ".ossssoooooooo..",
  ".ossssjjjjjjkkoo",
  ".ossssjjjjjjkkoo",
  "..oooooooooooo..",
  "................",
  "................",
}
for _, anims in pairs(sprites.POSES) do
  anims.down = { DOWN_MAP }
end

-- ---------------------------------------------------------------------------
-- Pure animation helpers (headless-testable; no love).
-- ---------------------------------------------------------------------------

-- Facing octant -> view name + horizontal flip. Side is authored facing right.
local FACE_VIEW = {
  [0] = { "side", false },       -- right
  [1] = { "frontdiag", false },  -- down-right
  [2] = { "front", false },      -- down
  [3] = { "frontdiag", true },   -- down-left
  [4] = { "side", true },        -- left
  [5] = { "backdiag", true },    -- up-left
  [6] = { "back", false },       -- up
  [7] = { "backdiag", false },   -- up-right
}
function sprites.view_for_face(face)
  local v = FACE_VIEW[face] or FACE_VIEW[2]
  return v[1], v[2]
end

-- Movement state code -> animation name.
local STATE_ANIM = {
  [0] = "idle", [1] = "walk", [2] = "run", [3] = "run", [4] = "jump", [5] = "land",
  [6] = "down", [7] = "land", -- G5: knockdown lying; get-up reuses the crouch
}
function sprites.anim_for_state(state)
  return STATE_ANIM[state] or "idle"
end

-- G4 action pose codes (data.ball.ACTION) -> animation name. An active action
-- pose overrides the movement animation (kick/shoot/slide are single-frame).
local ACTION_ANIM = { [1] = "kick", [2] = "shoot", [3] = "slide" }
function sprites.anim_for_action(action)
  return ACTION_ANIM[action]
end

-- Frame cadence (ticks per frame) per animation. PROVISIONAL (ESTIMATED).
-- Hustle (gait 3) cycles the run faster than dash (gait 2).
function sprites.frame_index(anim, tick, gait)
  if anim == "walk" then
    return math.floor(tick / 6) % 2
  elseif anim == "run" then
    local cadence = (gait == 3) and 3 or 4
    return math.floor(tick / cadence) % 2
  end
  return 0 -- idle / jump / land are single-frame
end

-- Resolve the frame map for a player at a tick. Pure. G4: an active action
-- pose (kick/shoot/slide) overrides the movement animation.
function sprites.frame_for(player, tick)
  local view, flip = sprites.view_for_face(player.face)
  local anim = sprites.anim_for_action(player.action or 0)
    or sprites.anim_for_state(player.state)
  local frames = sprites.POSES[view][anim]
  local idx = sprites.frame_index(anim, tick, player.gait)
  return frames[idx + 1], flip
end

function sprites.validate()
  for view, anims in pairs(sprites.POSES) do
    for anim, frames in pairs(anims) do
      for f, map in ipairs(frames) do
        assert(#map == sprites.H, view .. "/" .. anim .. " frame " .. f .. " height mismatch")
        for y, row in ipairs(map) do
          assert(#row == sprites.W, view .. "/" .. anim .. " frame " .. f .. " row " .. y .. " width mismatch")
          for x = 1, #row do
            local ch = row:sub(x, x)
            assert(ch == "." or sprites.PALETTE[ch], "unknown palette key " .. ch)
          end
        end
      end
    end
  end
  for _, kit in ipairs(sprites.KITS) do
    for _, key in ipairs({ "j", "k", "c" }) do
      assert(kit[key] and #kit[key] == 3, "kit missing colour " .. key)
    end
  end
  return true
end

-- Render-side: build images[ kit ][ view ][ anim ][ frame ]. LÖVE present.
function sprites.build()
  sprites.validate()
  local images = {}
  for i, kit in ipairs(sprites.KITS) do
    local shade = {
      J = { kit.j[1] * 0.7, kit.j[2] * 0.7, kit.j[3] * 0.7 },
      K = { kit.k[1] * 0.7, kit.k[2] * 0.7, kit.k[3] * 0.7 },
    }
    images[i] = {}
    for view, anims in pairs(sprites.POSES) do
      images[i][view] = {}
      for anim, frames in pairs(anims) do
        images[i][view][anim] = {}
        for f, map in ipairs(frames) do
          local data = love.image.newImageData(sprites.W, sprites.H)
          for y, row in ipairs(map) do
            for x = 1, #row do
              local ch = row:sub(x, x)
              if ch ~= "." then
                local c = shade[ch] or kit[ch] or sprites.PALETTE[ch]
                data:setPixel(x - 1, y - 1, c[1], c[2], c[3], 1)
              end
            end
          end
          local img = love.graphics.newImage(data)
          img:setFilter("nearest", "nearest")
          images[i][view][anim][f] = img
        end
      end
    end
  end
  return images
end

return sprites

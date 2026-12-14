-- G4 review remediation F-01: diagonal dribbling control.
-- DRIBBLE_REACH is a EUCLIDEAN lead: the diagonal touch target must sit inside
-- the Euclidean CONTROL_RADIUS, so sustained straight diagonal dribbling must
-- not inherently lose possession at any gait. Asserts ACTUAL per-tick
-- possession retention and owner-ball distance through the real simulation
-- (not replay hashes or tuning constants). Sharp-turn control loss at speed
-- is intentional and must be preserved. The G3 movement model (including its
-- provisional diagonal speed factor movement.DIAG) is unchanged.
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local ballmod = require("src.sim.ball")
local balldata = require("src.data.ball")
local movement = require("src.data.movement")
local pitch = require("src.data.pitch")

local DIRS = {
  { name = "right",     dx = 1, dy = 0, mask = input.mask({ "right" }) },
  { name = "downright", dx = 1, dy = 1, mask = input.mask({ "right", "down" }) },
  { name = "down",      dx = 0, dy = 1, mask = input.mask({ "down" }) },
  { name = "downleft",  dx = -1, dy = 1, mask = input.mask({ "left", "down" }) },
  { name = "left",      dx = -1, dy = 0, mask = input.mask({ "left" }) },
  { name = "upleft",    dx = -1, dy = -1, mask = input.mask({ "left", "up" }) },
  { name = "up",        dx = 0, dy = -1, mask = input.mask({ "up" }) },
  { name = "upright",   dx = 1, dy = -1, mask = input.mask({ "right", "up" }) },
}

-- Start far enough from the facing-side boundaries to dribble straight for the
-- whole run (hustle covers ~2.5 px/tick per axis); boundary clamping may still
-- engage late in the run and must not itself drop possession.
local function start_pos(dx, dy)
  local x = (dx > 0) and pitch.PLAY_X0 + 16 or (dx < 0) and pitch.PLAY_X1 - 16 or pitch.CENTER_X
  local y = (dy > 0) and pitch.PLAY_Y0 + 16 or (dy < 0) and pitch.PLAY_Y1 - 16 or pitch.CENTER_Y
  return x, y
end

-- Gait tap sequences (G3 double-tap chain): walk = single press; dash =
-- double-tap; hustle = chained double-tap. Releases are 2 ticks (< TAP_WINDOW).
local function gait_events(mask, gait)
  local ev = { { tick = 1, player = 1, mask = mask } }
  if gait >= movement.GAIT_DASH then
    ev[#ev + 1] = { tick = 3, player = 1, mask = 0 }
    ev[#ev + 1] = { tick = 5, player = 1, mask = mask }
  end
  if gait >= movement.GAIT_HUSTLE then
    ev[#ev + 1] = { tick = 7, player = 1, mask = 0 }
    ev[#ev + 1] = { tick = 9, player = 1, mask = mask }
  end
  return ev
end

local function dist_px(b, p)
  return math.sqrt(ballmod.dist2(b.x, b.y, p.x, p.y)) / fx.SCALE
end

local cases = {}

-- Sustained straight dribbling in ALL eight directions at walk/dash/hustle:
-- possession must be retained on EVERY tick (a final-owner check alone would
-- mask loss+re-pickup flapping) and the ball must stay inside the control
-- radius throughout, led ahead of the carrier once at speed.
for _, d in ipairs(DIRS) do
  for _, gait in ipairs({ movement.GAIT_WALK, movement.GAIT_DASH, movement.GAIT_HUSTLE }) do
    local gname = ({ "walk", "dash", "hustle" })[gait]
    cases[#cases + 1] = {
      name = "dribble F-01: sustained " .. gname .. " " .. d.name .. " keeps possession every tick",
      fn = function()
        local w = sim.new({ seed = 1, players = 1 })
        local p, b = w.players[1], w.ball
        local sx, sy = start_pos(d.dx, d.dy)
        p.x, p.y = fx.from_int(sx), fx.from_int(sy)
        p.px, p.py = p.x, p.y
        ballmod.give(b, 1)
        b.x, b.y = p.x, p.y
        local tl = input.timeline(150, 1, gait_events(d.mask, gait))
        local max_d = 0
        for t = 1, 150 do
          sim.step(w, tl[t])
          -- the tap chain escalates walk->dash->hustle by tick 9
          if t >= 10 then
            T.eq(p.gait, gait, "gait must reach and hold " .. gname .. " (tick " .. t .. ")")
          end
          T.eq(b.owner, 1, "possession lost at tick " .. t .. " (straight " .. gname .. " " .. d.name .. ")")
          local d2 = ballmod.dist2(b.x, b.y, p.x, p.y)
          T.ok(d2 <= balldata.radius2(balldata.CONTROL_RADIUS),
            "ball outside control radius at tick " .. t .. ": " .. dist_px(b, p) .. " px")
          if dist_px(b, p) > max_d then max_d = dist_px(b, p) end
          -- at full speed, well before any boundary, the ball is led ahead
          if t == 30 then
            local lead = (b.x - p.x) * d.dx + (b.y - p.y) * d.dy
            T.ok(lead > 0, "ball must be led ahead at tick " .. t)
          end
        end
        T.eq(b.owner, 1, "final possession")
        T.ok(max_d < balldata.CONTROL_RADIUS, "max distance " .. max_d .. " must stay inside the radius")
      end,
    }
  end
end

-- Sharp turns at hustle speed intentionally drop possession (ball inertia
-- carries it outside the control radius before the next touch can redirect
-- it). Preserved for cardinal AND diagonal carriers; the loss must happen
-- AFTER the turn, not during the preceding straight dribble.
local function turn_case(name, setup_mask, turn_mask)
  cases[#cases + 1] = { name = "dribble F-01: " .. name, fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local p, b = w.players[1], w.ball
    p.x, p.y = fx.from_int(256), fx.from_int(112)
    ballmod.give(b, 1)
    b.x, b.y = p.x, p.y
    local TURN = 40
    local ev = gait_events(setup_mask, movement.GAIT_HUSTLE)
    ev[#ev + 1] = { tick = TURN, player = 1, mask = turn_mask }
    local tl = input.timeline(80, 1, ev)
    local lost = nil
    for t = 1, 80 do
      sim.step(w, tl[t])
      if t < TURN then
        T.eq(b.owner, 1, "straight hustle dribble must keep possession until the turn (tick " .. t .. ")")
      elseif b.owner ~= 1 and not lost then
        lost = t
      end
    end
    T.ok(lost, "sharp turn at hustle must drop possession")
    T.ok(lost - TURN <= 5, "loss must follow the turn promptly (lost at " .. lost .. ")")
    T.eq(b.owner, 0, "ball stays free after the sharp turn")
  end }
end

local RIGHT = input.mask({ "right" })
local LEFT = input.mask({ "left" })
local UP = input.mask({ "up" })
local RD = input.mask({ "right", "down" })
local UL = input.mask({ "up", "left" })

turn_case("hustle right then 180 turn drops the ball", RIGHT, LEFT)
turn_case("hustle right then 90 turn drops the ball", RIGHT, UP)
turn_case("hustle downright then 180 turn drops the ball", RD, UL)

-- The G3 movement model is untouched: diagonal per-axis speed stays the
-- provisional full-speed Technos model (movement.DIAG = 1) while dribbling.
cases[#cases + 1] = { name = "dribble F-01: G3 diagonal speed factor preserved while dribbling", fn = function()
  T.eq(movement.DIAG, fx.from_int(1), "approved provisional diagonal factor must not change")
  local w = sim.new({ seed = 1, players = 1 })
  local p, b = w.players[1], w.ball
  p.x, p.y = fx.from_int(64), fx.from_int(64)
  ballmod.give(b, 1)
  b.x, b.y = p.x, p.y
  local tl = input.timeline(40, 1, gait_events(RD, movement.GAIT_HUSTLE))
  for t = 1, 40 do sim.step(w, tl[t]) end
  local sp = movement.tier_speed(movement.GAIT_HUSTLE, p.run_rank)
  T.eq(p.vx, sp, "per-axis diagonal hustle speed unchanged (x)")
  T.eq(p.vy, sp, "per-axis diagonal hustle speed unchanged (y)")
  T.eq(b.owner, 1)
end }

return cases

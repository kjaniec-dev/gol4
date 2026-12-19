-- G5 review F-06 regressions: targeted passes/shots snap to the nearest kick octant
-- (deterministic integer boundary test) instead of per-axis signs, so a tiny vertical
-- offset no longer produces a 45-degree kick. A DISTINCT intended teammate must
-- actually receive the pass (not re-acquisition by the kicker). Covers horizontal and
-- non-45-degree target offsets. Minimal G5 targeting (advanced tactics remain G6);
-- training-mode G4 kick behavior is untouched (aim only applies in match).
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local ballmod = require("src.sim.ball")
local matchmod = require("src.sim.match")

local function live_match(seed)
  local w = sim.new({ match = true, seed = seed or 1 })
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  return w
end

-- Build a controlled passing scenario: kicker (1) at (200,112) owns the ball, the
-- intended mate (2) is `dx`,`dy` ahead, everyone else is far away. Returns w, mate.
local function pass_setup(dx, dy)
  local w = live_match(1)
  local carrier = w.players[1]
  carrier.x, carrier.y = fx.from_int(200), fx.from_int(112)
  carrier.px, carrier.py = carrier.x, carrier.y
  for _, p in ipairs(w.players) do
    if p.id ~= 1 then
      p.x, p.y = fx.from_int(60), fx.from_int(200); p.px, p.py = p.x, p.y
    end
  end
  local mate = w.players[2]
  mate.x, mate.y = fx.from_int(200 + dx), fx.from_int(112 + dy)
  mate.px, mate.py = mate.x, mate.y
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  return w, mate
end

local cases = {}
local function case(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

-- --- octant aim unit tests ----------------------------------------------------
case("aim: tiny vertical offset snaps horizontal (not 45 degrees)", function()
  local dx, dy = ballmod.aim_unit(fx.from_int(100), fx.from_int(1))
  T.eq(dx, 1); T.eq(dy, 0)
end)
case("aim: tiny horizontal offset snaps vertical", function()
  local dx, dy = ballmod.aim_unit(fx.from_int(1), fx.from_int(100))
  T.eq(dx, 0); T.eq(dy, 1)
end)
case("aim: equal offsets snap diagonal", function()
  local dx, dy = ballmod.aim_unit(fx.from_int(100), fx.from_int(100))
  T.eq(dx, 1); T.eq(dy, 1)
end)
case("aim: below the 22.5-degree boundary stays horizontal", function()
  local dx, dy = ballmod.aim_unit(fx.from_int(100), fx.from_int(40)) -- ~21.8 deg
  T.eq(dx, 1); T.eq(dy, 0)
end)
case("aim: above the 22.5-degree boundary goes diagonal", function()
  local dx, dy = ballmod.aim_unit(fx.from_int(100), fx.from_int(60)) -- ~31 deg
  T.eq(dx, 1); T.eq(dy, 1)
end)
case("aim: signs preserved in all quadrants", function()
  local dx, dy = ballmod.aim_unit(fx.from_int(-100), fx.from_int(1))
  T.eq(dx, -1); T.eq(dy, 0)
  dx, dy = ballmod.aim_unit(fx.from_int(-100), fx.from_int(-100))
  T.eq(dx, -1); T.eq(dy, -1)
  dx, dy = ballmod.aim_unit(fx.from_int(1), fx.from_int(-100))
  T.eq(dx, 0); T.eq(dy, -1)
end)
case("aim: pure axes and zero", function()
  local dx, dy = ballmod.aim_unit(fx.from_int(50), 0)
  T.eq(dx, 1); T.eq(dy, 0)
  dx, dy = ballmod.aim_unit(0, fx.from_int(50))
  T.eq(dx, 0); T.eq(dy, 1)
  dx, dy = ballmod.aim_unit(0, 0)
  T.eq(dx, 0); T.eq(dy, 0)
end)

-- --- targeted reception -------------------------------------------------------
case("pass: a DISTINCT intended teammate receives (not the kicker)", function()
  local w, mate = pass_setup(12, 0)
  -- the intended target is the nearest team-1 field player to the opponent goal
  local target = matchmod.nearest_field(w, 1, fx.from_int(pitch.GOAL_R_X), fx.from_int(pitch.CENTER_Y), 1)
  T.eq(target.id, mate.id, "mate is the intended pass target")
  sim.step(w, { input.mask({ "a" }) })
  local received, kicker_regrab = false, false
  for t = 1, 60 do
    sim.step(w, { 0 })
    if w.ball.owner == mate.id then received = true end
    if w.ball.owner == 1 and t > 4 then kicker_regrab = true end
  end
  T.ok(received, "the intended teammate actually received the pass")
  T.ok(not kicker_regrab, "pass not merely re-acquired by the original kicker")
end)

case("pass: a small non-45 vertical offset still reaches the teammate", function()
  local w, mate = pass_setup(12, 3) -- dy=3 over dx=12 -> horizontal octant
  sim.step(w, { input.mask({ "a" }) })
  local released_vy, received = nil, false
  for _ = 1, 60 do
    sim.step(w, { 0 })
    -- capture the kick velocity on the tick the ball leaves the kicker
    if released_vy == nil and w.ball.owner ~= 1 then released_vy = w.ball.vy end
    if w.ball.owner == mate.id then received = true end
  end
  T.eq(released_vy, 0, "small offset kicks horizontally, not at 45 degrees")
  T.ok(received, "teammate receives the non-45-degree pass")
end)

case("pass: reception is robust across seeds", function()
  for _, seed in ipairs({ 1, 2, 3, 4, 5 }) do
    local w = sim.new({ match = true, seed = seed })
    for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
    local carrier = w.players[1]
    carrier.x, carrier.y = fx.from_int(200), fx.from_int(112)
    carrier.px, carrier.py = carrier.x, carrier.y
    for _, p in ipairs(w.players) do
      if p.id ~= 1 then p.x, p.y = fx.from_int(60), fx.from_int(200); p.px, p.py = p.x, p.y end
    end
    local mate = w.players[2]
    mate.x, mate.y = fx.from_int(212), fx.from_int(112); mate.px, mate.py = mate.x, mate.y
    ballmod.give(w.ball, 1)
    w.ball.x, w.ball.y = carrier.x, carrier.y; w.ball.px, w.ball.py = w.ball.x, w.ball.y
    w.controlled = 1; w.match.switch_tick = w.tick + 100000
    sim.step(w, { input.mask({ "a" }) })
    local received = false
    for _ = 1, 60 do sim.step(w, { 0 }); if w.ball.owner == mate.id then received = true end end
    T.ok(received, "seed " .. seed .. ": intended mate receives")
  end
end)

-- --- targeted shot ------------------------------------------------------------
case("shot: a close central shot heads into the goal mouth, not at 45", function()
  local w = live_match(1)
  local p = w.players[1]
  p.x, p.y = fx.from_int(400), fx.from_int(118) -- 6 px below centre, 80 px from goal
  p.px, p.py = p.x, p.y
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = p.x, p.y
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  sim.step(w, { input.mask({ "b" }) })
  for _ = 1, 4 do sim.step(w, { 0 }) end
  T.ok(w.ball.vx > 0, "shot travels toward the opponent goal")
  -- G5 rescue: shots aim inside a post (away from the keeper) rather than at the
  -- centre, so vy is not 0 -- but the shot must still head into the goal mouth.
  local b = w.ball
  local cross = b.y + b.vy * (fx.from_int(pitch.GOAL_R_X) - b.x) / b.vx
  T.ok(cross >= fx.from_int(md.MOUTH_Y0) and cross <= fx.from_int(md.MOUTH_Y1),
    "the shot's line crosses inside the goal mouth")
  T.ok(math.abs(b.vy) < b.vx, "not a 45-degree shot from a central position")
end)

return cases

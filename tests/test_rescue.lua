-- G5 gameplay rescue regressions (DESIGN contracts, not parity): directed
-- passing + reception, live-pass pickup rules, sticky match dribble, aimed shots,
-- keeper dive, manual switch, render-side feedback purity and the exact integer
-- helpers. All headless and deterministic.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local play = require("src.sim.play")
local feel = require("src.data.feel")

local A = input.BIT.a
local B = input.BIT.b
local U = input.mask({ "up" })
local D = input.mask({ "down" })
local R = input.mask({ "right" })

local cases = {}
local function case(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

local function live_match(seed)
  local w = sim.new({ match = true, seed = seed or 1 })
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  return w
end

local function place(p, x, y)
  p.x, p.y = fx.from_int(x), fx.from_int(y)
  p.px, p.py = p.x, p.y
  p.vx, p.vy, p.vz, p.z = 0, 0, 0, 0
end

local function freeze(w, p)
  p.ai_decide = w.tick + 100000
  p.ai_tx, p.ai_ty = p.x, p.y
end

-- Everyone except `keep` parked far away and frozen; human (1) owns the ball.
local function setup(keep, hx, hy)
  local w = live_match(1)
  local k = {}
  for _, id in ipairs(keep) do k[id] = true end
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and not k[p.id] and not p.is_gk then place(p, 60, 200 + (p.id % 2) * 10); freeze(w, p) end
  end
  local h = w.players[1]
  place(h, hx or 240, hy or 112)
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = h.x, h.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  w.match.switch_tick = -1000
  return w, h
end

local function press(w, held, button)
  sim.step(w, { held + button })
  for _ = 1, balldata.AB_WINDOW do sim.step(w, { held }) end
end

-- --- exact integer helpers ------------------------------------------------------
case("rescue: play.isqrt is the exact integer square root", function()
  for _, n in ipairs({ 0, 1, 2, 3, 4, 15, 16, 17, 99, 100, 65535, 65536, 1000000, 2147395600, 2147483647 }) do
    local r = play.isqrt(n)
    T.ok(r * r <= n and (r + 1) * (r + 1) > n, "isqrt(" .. n .. ") = " .. r)
  end
end)

-- --- directed passing -------------------------------------------------------------
case("rescue: the held direction chooses the receiver (up vs down)", function()
  for _, dir in ipairs({ { U, 2, "up" }, { D, 4, "down" } }) do
    local w = setup({ 2, 4 })
    place(w.players[2], 270, 62)  -- upper-right teammate
    place(w.players[4], 270, 162) -- lower-right teammate
    freeze(w, w.players[2]); freeze(w, w.players[4])
    press(w, dir[1] + R, A)
    T.eq(w.match.pass_to, dir[3] and dir[2], "holding " .. dir[3] .. " picks that teammate")
    local got = false
    for _ = 1, 90 do
      sim.step(w, { 0 })
      if w.ball.owner == dir[2] then got = true break end
    end
    T.ok(got, "the " .. dir[3] .. " teammate receives the pass")
  end
end)

case("rescue: a pass hands control to the receiver, who runs onto the ball", function()
  local w = setup({ 3 })
  place(w.players[3], 330, 112)
  freeze(w, w.players[3])
  press(w, R, A)
  T.eq(w.match.pass_to, 3)
  T.eq(w.controlled, 3, "control follows the pass")
  -- knock the receiver 24 px off the ball's path: with no input he must come back
  local r = w.players[3]
  local b = w.ball
  place(r, 330, 136)
  local function off_path()
    return math.abs(r.y - play.crossing_y(b, r.x))
  end
  local d0 = off_path()
  for _ = 1, 8 do sim.step(w, { 0 }) end
  T.ok(off_path() < d0, "the receiver moves onto the ball's path with no input")
end)

case("rescue: a teammate in the lane lets the pass through to the receiver", function()
  local w = setup({ 2, 3 })
  place(w.players[2], 280, 112) -- standing in the lane, NOT the target
  place(w.players[3], 340, 112) -- intended receiver
  -- live pass to 3 (after the kick grace): teammate 2 may not take it, 3 may
  w.match.pass_to = 3
  w.ball.owner = 0
  w.ball.lock_tick = w.tick
  local later = w.tick + feel.KICK_GRACE + 1
  local function ball_at(p)
    w.ball.x, w.ball.y, w.ball.z = p.x, p.y, 0
  end
  ball_at(w.players[2])
  T.ok(not ballmod.eligible(w.ball, w.players[2], later, 3, 1),
    "a non-receiving teammate cannot take a live pass, even when it is at its feet")
  ball_at(w.players[3])
  T.ok(ballmod.eligible(w.ball, w.players[3], later, 3, 1), "the receiver can")
end)

case("rescue: an opponent at the kicker's feet cannot steal inside the kick grace", function()
  local w = setup({ 7 })
  w.match.pass_to = 3
  w.ball.owner = 0
  w.ball.lock_tick = w.tick
  local opp = w.players[7]
  place(opp, 244, 112) -- at the kicker's feet, the ball within reach
  w.ball.z = 0
  T.ok(not ballmod.eligible(w.ball, opp, w.tick + 1, 3, 1), "presser blocked during the grace")
  T.ok(ballmod.eligible(w.ball, opp, w.tick + feel.KICK_GRACE, 3, 1), "and eligible after it")
end)

-- --- sticky dribble ----------------------------------------------------------------
case("rescue: the match dribble never pushes the ball loose", function()
  local w = setup({}, 120, 112)
  for t = 1, 180 do
    local m = R
    if t % 40 < 20 then m = R + U elseif t % 40 < 30 then m = R + D end
    sim.step(w, { m })
    T.eq(w.ball.owner, 1, "still in possession at tick " .. t)
  end
end)

-- --- shots ----------------------------------------------------------------------------
case("rescue: up/down aim the shot at the top/bottom of the goal mouth", function()
  local function shot_cross(held)
    local w = setup({}, 380, 112)
    press(w, held, B)
    local b = w.ball
    T.ok(b.vx > 0, "shot toward goal")
    return b.y + b.vy * (fx.from_int(pitch.GOAL_R_X) - b.x) / b.vx
  end
  local up = shot_cross(U)
  local down = shot_cross(D)
  T.ok(up < fx.from_int(pitch.CENTER_Y), "UP aims above the centre")
  T.ok(down > fx.from_int(pitch.CENTER_Y), "DOWN aims below the centre")
  T.ok(up >= fx.from_int(md.MOUTH_Y0 - 8), "UP stays near the mouth")
  T.ok(down <= fx.from_int(md.MOUTH_Y1 + 8), "DOWN stays near the mouth")
end)

case("rescue: the keeper reacts to a placed shot (step or dive)", function()
  local w = setup({}, 400, 112)
  local gk = w.players[12]
  local y0 = gk.y
  press(w, U, B)
  local moved = false
  for _ = 1, 40 do
    sim.step(w, { 0 })
    if gk.slide_timer > 0 or math.abs(gk.y - y0) > fx.from_int(4) or w.ball.owner == 12 then moved = true end
  end
  T.ok(moved, "the keeper moved across / dived / caught")
end)

-- --- manual switch -----------------------------------------------------------------
case("rescue: A on defence switches to the teammate nearest the ball", function()
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 3 and p.id ~= 8 and not p.is_gk then place(p, 60, 200); freeze(w, p) end
  end
  local carrier = w.players[8]
  place(carrier, 300, 60)
  freeze(w, carrier)
  ballmod.give(w.ball, 8)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  place(w.players[1], 150, 180) -- far from the ball
  place(w.players[3], 280, 80)  -- close to the ball
  freeze(w, w.players[3])
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000 -- no automatic switching
  press(w, 0, A)
  T.eq(w.controlled, 3, "manual switch to the nearest teammate")
end)

-- --- feedback layer purity -------------------------------------------------------
case("rescue: the render-side feedback observer never changes the simulation", function()
  local fxl = require("src.render.fx")
  local a = sim.new({ match = true, seed = 5 })
  local b = sim.new({ match = true, seed = 5 })
  fxl.reset()
  for t = 1, 1500 do
    local m = (t % 90 < 45) and R or (R + U)
    if t % 37 == 0 then m = m + A end
    if t % 113 == 0 then m = m + B end
    sim.step(a, { m })
    fxl.observe(a)
    sim.step(b, { m })
  end
  T.eq(state.hash(a), state.hash(b), "observed and unobserved worlds stay identical")
end)

-- --- training untouched ---------------------------------------------------------
case("rescue: training mode has no live-pass state and inert ai_target", function()
  local w = sim.new({ seed = 3, players = 2 })
  for _ = 1, 120 do sim.step(w, { R + A, D }) end
  T.eq(w.match, nil, "no match block in training")
  for _, p in ipairs(w.players) do T.eq(p.ai_target, 0) end
end)

return cases

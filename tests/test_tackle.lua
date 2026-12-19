-- G5 F-07 tackling-playability regressions: forgiving human slide reach (ball
-- OR carrier), the committed forward slide with an active steal window, whiff
-- feedback + recovery + anti-spam, stable control during tackle attempts, and
-- the preserved contracts (keeper immunity, airborne eligibility, incapacitation,
-- AI ball-only reach / no-lunge contract, training G4 contract unchanged). F-08
-- adds AI-side fairness (contextual gait, grace, cooldown) in tests/test_f08.lua;
-- the AI reach/slide mechanics below are preserved. All headless and
-- deterministic; duel setups freeze the surrounding AI so mechanics are isolated.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local feel = require("src.data.feel")
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local matchmod = require("src.sim.match")

local A = input.mask({ "a" })
local L = input.mask({ "left" })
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

local function dist_px(ax, ay, bx, by)
  return math.sqrt(ballmod.dist2(ax, ay, bx, by)) / fx.SCALE
end

-- Freeze a player's AI where it stands (no re-decide, deadzone stop).
local function freeze(w, p)
  p.ai_decide = w.tick + 100000
  p.ai_tx, p.ai_ty = p.x, p.y
end

-- Isolated duel: human captain (1) vs carrier (7). Everyone else frozen far
-- away; control pinned. opts: cx/cy carrier, hx/hy human, cface/hface facings,
-- stationary (carrier holds still) or flee (carrier dashes left, no decisions).
local function duel(opts)
  opts = opts or {}
  local w = live_match(opts.seed or 1)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 7 then
      place(p, 60, 200)
      freeze(w, p)
    end
  end
  local carrier, human = w.players[7], w.players[1]
  place(carrier, opts.cx or 240, opts.cy or 112)
  carrier.face = opts.cface or 4
  place(human, opts.hx or 256, opts.hy or 112)
  human.face = opts.hface or 4
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  if opts.flee then
    carrier.ai_decide = w.tick + 100000
    carrier.ai_tx = fx.from_int(40)
    carrier.ai_ty = carrier.y
  else
    freeze(w, carrier)
  end
  return w, carrier, human
end

-- Press A (with an optional held direction), then run out the A+B combo window.
local function press_a(w, held)
  sim.step(w, { A + (held or 0) })
  for _ = 1, balldata.AB_WINDOW do sim.step(w, { held or 0 }) end
end

-- --- immediate reach: ball OR carrier ----------------------------------------
case("tackle: stationary carrier, steal via CARRIER reach when the ball is far side", function()
  -- carrier faces left; idle ball rests 6 px to its left. Human 16 px to the
  -- RIGHT: ball distance 22 (> 18), carrier distance 16 (<= 18) -> steal.
  local w, carrier, human = duel({ hx = 256, hface = 4 })
  press_a(w)
  T.eq(w.ball.owner, 1, "carrier-distance reach steals")
  T.ok(carrier.down_timer > 0, "carrier knocked down")
  T.eq(human.slide_timer, 0, "no active window needed on immediate contact")
  T.ok(dist_px(w.ball.x, w.ball.y, human.x, human.y) <= balldata.FOOT_OFF + 0.01,
    "ball placed at the tackler's feet")
  -- the steal must STICK (no instant control-loss pop-loose)
  for _ = 1, 10 do sim.step(w, { 0 }) end
  T.eq(w.ball.owner, 1, "possession retained after the steal")
end)
case("tackle: stationary carrier, immediate steal from all 8 directions at dist 16", function()
  local dirs = {
    { 1, 0, 16 }, { -1, 0, 16 }, { 0, 1, 16 }, { 0, -1, 16 },
    { 1, 1, 11 }, { -1, 1, 11 }, { 1, -1, 11 }, { -1, -1, 11 }, -- 11*sqrt2 ~ 15.6
  }
  for _, d in ipairs(dirs) do
    local w = duel({ hx = 240 + d[1] * d[3], hy = 112 + d[2] * d[3] })
    press_a(w)
    T.eq(w.ball.owner, 1, string.format("steal from offset (%d,%d)", d[1], d[2]))
  end
end)
case("tackle: beyond the trigger radius an A press does nothing (no auto-success)", function()
  local w, carrier, human = duel({ hx = 240 + 30, hface = 4 }) -- carrier dist 30 > 28
  press_a(w)
  for _ = 1, md.SLIDE_ACTIVE + md.SLIDE_RECOVER do sim.step(w, { 0 }) end
  T.eq(w.ball.owner, 7, "no steal from beyond the trigger radius")
  T.eq(human.slide_timer, 0)
  T.eq(human.action, balldata.ACTION.NONE, "no slide pose committed")
  T.eq(carrier.down_timer, 0)
end)
case("tackle: walk / dash / hustle approaches all convert against a stationary carrier", function()
  for _, gait in ipairs({ "walk", "dash", "hustle" }) do
    local w = duel({ hx = 240 + 24, hface = 4 })
    local human = w.players[1]
    local steal = false
    for t = 1, 60 do
      local m = L
      if gait ~= "walk" and (t == 2 or (gait == "hustle" and t == 4)) then m = 0 end
      if t == 1 then m = m + A end -- press early: the window must forgive it
      sim.step(w, { m })
      if w.ball.owner == 1 then steal = true break end
    end
    T.ok(steal, gait .. " approach converts (early press forgiven)")
    T.ok(human.action == balldata.ACTION.SLIDE or w.ball.owner == 1)
  end
end)

-- --- active window vs a MOVING carrier ----------------------------------------
case("tackle: chase from behind, early press connects through the active window", function()
  local w, carrier, human = duel({ hx = 280, hface = 4, flee = true })
  local press_tick, steal_tick, slide_seen = nil, nil, false
  for t = 1, 120 do
    local m = L
    if t == 2 or t == 4 then m = 0 end -- double-tap chain -> hustle
    local dc = dist_px(carrier.x, carrier.y, human.x, human.y)
    if not press_tick and dc <= 26 and human.action_timer == 0 then
      m = m + A
      press_tick = t
    end
    sim.step(w, { m })
    if human.slide_timer > 0 then slide_seen = true end
    if w.ball.owner == 1 and not steal_tick then steal_tick = t end
    if steal_tick then break end
  end
  T.ok(press_tick, "press happened")
  T.ok(slide_seen, "the attempt committed a visible slide")
  T.ok(steal_tick, "chase steal connected")
  T.ok(steal_tick > press_tick + balldata.AB_WINDOW,
    "steal came from the active window, not the immediate check")
  T.ok(carrier.down_timer > 0, "fleeing carrier knocked down")
  T.eq(human.slide_timer, 0, "slide ends on contact")
  T.eq(human.vx, 0, "steal stops the lunge")
  -- G5 rescue: a successful tackle is rewarded with a SHORT recovery (a whiff
  -- still costs the full committed slide, asserted elsewhere).
  T.eq(human.action_timer, feel.STEAL_RECOVER - 1, "short reward recovery after the connect")
  T.ok(dist_px(w.ball.x, w.ball.y, human.x, human.y) <= balldata.FOOT_OFF + 0.01,
    "ball at the tackler's feet")
  T.eq(w.controlled, 1, "control stayed with the tackler")
end)
case("tackle: the slide is committed -- direction input is ignored during the window", function()
  -- whiff setup: human faces RIGHT, carrier 22 px to the left. The slide lunges
  -- right; holding LEFT during the window must not steer it.
  local w, carrier, human = duel({ hx = 262, hface = 0 })
  press_a(w, R)
  T.ok(human.slide_timer > 0, "slide committed")
  local x0 = human.x
  for _ = 1, md.SLIDE_ACTIVE - 1 do
    sim.step(w, { L }) -- fight the slide with opposite input
    T.eq(human.x - x0 > 0, true, "still lunging in the committed direction")
    x0 = human.x
  end
  T.eq(w.ball.owner, 7, "wrong-direction slide whiffs")
  T.eq(carrier.down_timer, 0)
end)

-- --- whiff feedback, recovery, anti-spam --------------------------------------
case("tackle: a whiffed slide shows the pose, costs recovery, and eats spam", function()
  local w, carrier, human = duel({ hx = 262, hface = 0 })
  press_a(w, R)
  T.eq(human.action, balldata.ACTION.SLIDE, "attempt is VISIBLE (slide pose)")
  T.eq(human.action_timer, md.SLIDE_ACTIVE + md.SLIDE_RECOVER - 1,
    "full commitment: active window + recovery")
  T.eq(w.ball.owner, 7, "whiff did not steal")
  -- spam A through the recovery: no new slide may start
  local slides = 0
  for _ = 1, md.SLIDE_ACTIVE + md.SLIDE_RECOVER + 2 do
    sim.step(w, { A })
    if human.slide_timer == md.SLIDE_ACTIVE then slides = slides + 1 end
  end
  T.eq(slides, 0, "A presses during recovery are eaten (anti-spam)")
  T.eq(human.action_timer, 0, "recovery completed")
  -- after recovery a fresh attempt works: walk back into reach and steal
  local steal = false
  for _ = 1, 120 do
    sim.step(w, { L })
    if dist_px(carrier.x, carrier.y, human.x, human.y) <= 16 and human.action_timer == 0 then
      press_a(w)
      if w.ball.owner == 1 then steal = true break end
    end
  end
  T.ok(steal, "a fresh attempt after recovery converts")
end)

-- --- keeper immunity (preserved) ----------------------------------------------
local function keeper_duel(hx)
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 12 then place(p, 60, 200); freeze(w, p) end
  end
  local gk, human = w.players[12], w.players[1]
  place(gk, 200, 112)
  freeze(w, gk)
  place(human, hx, 112)
  human.face = 4
  ballmod.give(w.ball, 12)
  w.ball.x, w.ball.y = gk.x, gk.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  return w, gk, human
end
case("tackle: keeper immunity preserved on immediate contact", function()
  local w, gk, human = keeper_duel(206)
  press_a(w)
  T.ok(human.down_timer > 0, "attacker downed by keeper immunity")
  T.eq(w.ball.owner, 12, "keeper keeps the ball")
  T.eq(gk.down_timer, 0, "keeper never knocked down")
end)
case("tackle: keeper immunity preserved through the active slide window", function()
  local w, gk, human = keeper_duel(222) -- 22 px: outside reach, inside trigger
  press_a(w)
  T.ok(human.slide_timer > 0, "slide committed toward the keeper")
  local down_tick = nil
  for t = 1, md.SLIDE_ACTIVE + 2 do
    sim.step(w, { 0 })
    if human.down_timer > 0 and not down_tick then down_tick = t end
  end
  T.ok(down_tick, "contact during the window downs the attacker")
  T.eq(human.slide_timer, 0, "knockdown cancels the slide")
  T.eq(w.ball.owner, 12, "keeper keeps the ball")
  T.eq(gk.down_timer, 0)
end)

-- --- airborne eligibility (preserved) -----------------------------------------
case("tackle: an airborne carrier cannot be stolen from (window whiffs)", function()
  local w, carrier = duel({ hx = 256, hface = 4 })
  carrier.vz = fx.from_int(3) -- full jump: ~24 ticks airborne, beyond the window
  press_a(w)
  for _ = 1, md.SLIDE_ACTIVE + md.SLIDE_RECOVER do sim.step(w, { 0 }) end
  T.eq(w.ball.owner, 7, "no steal while the carrier is airborne")
  T.eq(carrier.down_timer, 0, "airborne carrier not knocked down")
end)
case("tackle: a carrier landing INSIDE the window becomes stealable", function()
  local w, carrier = duel({ hx = 260, hface = 4 }) -- carrier dist 20
  carrier.vz = fx.from_int(1) -- short hop: lands ~7 ticks after the press
  press_a(w)
  T.eq(w.ball.owner, 7, "airborne at the immediate check: no steal yet")
  local steal_tick = nil
  for t = 1, md.SLIDE_ACTIVE + 2 do
    sim.step(w, { 0 })
    if w.ball.owner == 1 and not steal_tick then steal_tick = t end
  end
  T.ok(steal_tick, "landing inside the active window connects")
  T.ok(carrier.down_timer > 0)
end)

-- --- incapacitation (preserved) ------------------------------------------------
case("tackle: downed and getting-up players cannot slide", function()
  for _, timer in ipairs({ "down_timer", "getup_timer" }) do
    local w, _, human = duel({ hx = 250, hface = 4 })
    human[timer] = (timer == "down_timer") and md.DOWN_TICKS or md.GETUP_TICKS
    press_a(w)
    for _ = 1, md.SLIDE_ACTIVE do sim.step(w, { A }) end
    T.eq(human.slide_timer, 0, timer .. ": no slide")
    T.eq(w.ball.owner, 7, timer .. ": no steal")
    T.eq(human.pend_a, -1000, timer .. ": intents cleared")
  end
end)
case("tackle: a knockdown mid-slide cancels the slide and freezes movement", function()
  local w, _, human = keeper_duel(222)
  press_a(w)
  for _ = 1, md.SLIDE_ACTIVE + 2 do sim.step(w, { 0 }) end
  T.ok(human.down_timer > 0, "downed by keeper contact")
  T.eq(human.slide_timer, 0)
  local x0 = human.x
  for _ = 1, 10 do sim.step(w, { R }) end
  T.eq(human.x, x0, "no movement while downed")
end)

-- --- control stability ---------------------------------------------------------
case("tackle: no auto-switch while the controlled player is mid-slide", function()
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 2 then place(p, 60, 200); freeze(w, p) end
  end
  local human, mate = w.players[1], w.players[2]
  place(human, 224, 112)
  place(mate, 211, 112) -- 11 px from the loose ball: nearer than the human
  freeze(w, mate)
  local b = w.ball
  b.owner = 0
  b.x, b.y = fx.from_int(200), fx.from_int(112)
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz, b.z = 0, 0, 0, 0
  w.controlled = 1
  w.match.switch_tick = -1000 -- cooldown long expired
  human.slide_timer = md.SLIDE_ACTIVE
  human.action, human.action_timer = balldata.ACTION.SLIDE, md.SLIDE_ACTIVE + md.SLIDE_RECOVER
  human.vx = fx.from_int(3) -- sliding RIGHT, away from the ball
  for _ = 1, md.SLIDE_ACTIVE do
    sim.step(w, { 0 })
    T.eq(w.controlled, 1, "control stable during the committed slide")
  end
  sim.step(w, { 0 }) -- slide over: the nearer teammate may take over
  T.eq(w.controlled, 2, "normal auto-switch resumes after the slide")
end)
case("tackle: no auto-switch while an A/B intent is pending in the combo window", function()
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 2 then place(p, 60, 200); freeze(w, p) end
  end
  local human, mate = w.players[1], w.players[2]
  -- G5 rescue: the human is outside SWITCH_KEEP (never auto-switch when close to
  -- the ball) and the mate is clearly closer, so only the pending intent holds.
  place(human, 250, 112)
  place(mate, 211, 112)
  freeze(w, mate)
  local b = w.ball
  b.owner = 0
  b.x, b.y = fx.from_int(200), fx.from_int(112)
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz, b.z = 0, 0, 0, 0
  w.controlled = 1
  w.match.switch_tick = -1000
  human.pend_a = w.tick -- intent pending inside the combo window
  sim.step(w, { 0 })
  T.eq(w.controlled, 1, "pending intent holds control")
  for _ = 1, balldata.AB_WINDOW + 1 do sim.step(w, { 0 }) end
  T.eq(w.controlled, 2, "after the intent resolves, switching resumes")
end)
case("tackle: a control handoff clears the outgoing player's pending intents", function()
  local w = live_match(1)
  w.players[1].pend_a = w.tick
  w.players[1].pend_b = w.tick
  matchmod.set_controlled(w, 2)
  T.eq(w.players[1].pend_a, -1000, "no ghost A intent on the old player")
  T.eq(w.players[1].pend_b, -1000, "no ghost B intent on the old player")
end)
case("tackle: press-then-switch never ghost-fires a tackle from the old player", function()
  -- the reviewed-HEAD flap: press A, a nearer teammate steals control mid-window,
  -- the old player's pending A fires anyway. Now the intent holds control.
  local w, carrier, human = duel({ cx = 200, hx = 213, hface = 4, flee = false })
  local mate = w.players[2]
  place(mate, 240, 112) -- initially farther from the ball than the human
  freeze(w, mate)
  w.match.switch_tick = w.tick - md.SWITCH_COOLDOWN + 1 -- expires next tick
  sim.step(w, { A }) -- press while still controlled
  T.eq(w.controlled, 1)
  T.ok(human.pend_a >= 0, "intent registered on the presser")
  mate.x = fx.from_int(196) -- now nearer to the ball
  for _ = 1, balldata.AB_WINDOW + 2 do sim.step(w, { 0 }) end
  T.eq(w.controlled, 1, "no mid-attempt control flap")
  T.eq(w.ball.owner, 1, "the presser's tackle resolved")
  T.ok(carrier.down_timer > 0)
end)

-- --- AI reach / slide contract preserved (F-08 fairness lives in test_f08) ------
local function ai_tackle_setup(ball_dist)
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 7 then place(p, 60, 200); freeze(w, p) end
  end
  local carrier, chaser = w.players[1], w.players[7]
  place(carrier, 200, 112)
  carrier.face = 4 -- ball rests at (194,112)
  freeze(w, carrier)
  place(chaser, 194 + ball_dist, 112)
  freeze(w, chaser)
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  chaser.pend_a = w.tick - balldata.AB_WINDOW -- fire the AI tackle next tick
  chaser.ai_intent = md.AI_INTENT.TACKLE -- a genuinely committed tackle intent
  chaser.ai_tackle = -1000 -- cooldown ready
  w.ball.settle = w.tick - md.AI_SETTLE_TICKS -- acquisition grace expired
  return w, carrier, chaser
end
case("tackle: AI keeps the ball-only 14 px reach (no carrier-distance assist)", function()
  local w, carrier, chaser = ai_tackle_setup(16) -- ball 16, carrier only 10
  sim.step(w, { 0 })
  for _ = 1, md.SLIDE_ACTIVE do sim.step(w, { 0 }) end
  T.eq(w.ball.owner, 1, "AI does NOT steal at ball distance 16")
  T.eq(chaser.slide_timer, 0, "AI never commits a slide")
  T.eq(carrier.down_timer, 0)
end)
case("tackle: AI still steals at ball distance 13 (G4/G5 minimal steal intact)", function()
  local w, carrier, chaser = ai_tackle_setup(13)
  sim.step(w, { 0 })
  T.eq(w.ball.owner, 7, "AI steal at ball distance 13")
  T.eq(chaser.slide_timer, 0, "AI steal is instant, no lunge")
  T.ok(carrier.down_timer > 0, "victim knockdown preserved")
end)

-- --- training G4 contract unchanged ---------------------------------------------
case("tackle: training mode keeps the G4 ball-only 14 px instant steal", function()
  local function training_steal(dist)
    local w = sim.new({ seed = 1, players = 2 })
    local p1, p2 = w.players[1], w.players[2]
    place(p2, 288, 112)
    p2.face = 4
    place(p1, 282 + dist, 112)
    p1.face = 4
    ballmod.give(w.ball, 2)
    w.ball.x, w.ball.y = fx.from_int(282), fx.from_int(112)
    w.ball.px, w.ball.py = w.ball.x, w.ball.y
    sim.step(w, { A, 0 })
    for _ = 1, balldata.AB_WINDOW do sim.step(w, { 0, 0 }) end
    for _ = 1, md.SLIDE_ACTIVE do sim.step(w, { 0, 0 }) end
    return w
  end
  local w13 = training_steal(13)
  T.eq(w13.ball.owner, 1, "training steal at 13 px")
  T.eq(w13.players[1].slide_timer, 0, "no slide window in training")
  T.eq(w13.players[2].down_timer, 0, "no knockdown in training")
  local w15 = training_steal(15)
  T.eq(w15.ball.owner, 2, "training reach stays 14: no steal at 15 px")
  T.eq(w15.players[1].slide_timer, 0, "no slide attempt in training")
end)

-- --- phase resets ----------------------------------------------------------------
case("tackle: kickoff and set-piece placement cancel committed slides", function()
  local w, _, human = duel({ hx = 262, hface = 0 })
  press_a(w, R)
  T.ok(human.slide_timer > 0)
  matchmod.begin_kickoff(w, 1)
  for _, p in ipairs(w.players) do T.eq(p.slide_timer, 0, "kickoff resets slide") end
  -- set piece: a loose ball crossing the touchline during a slide
  local w2 = duel({ hx = 262, hface = 0 })
  press_a(w2, R)
  T.ok(w2.players[1].slide_timer > 0)
  local b = w2.ball
  b.owner = 0
  b.x, b.y = fx.from_int(256), fx.from_int(pitch.PLAY_Y1 - 1)
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz, b.z = 0, fx.from_int(5), 0, 0
  sim.step(w2, { 0 })
  T.eq(w2.match.phase, md.PHASE.RESTART, "throw-in restart placed")
  for _, p in ipairs(w2.players) do T.eq(p.slide_timer, 0, "restart resets slide") end
end)

-- --- F-07 switching: attack-building stickiness --------------------------------
local function loose_ball_setup(hx, mx)
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 2 then place(p, 60, 200); freeze(w, p) end
  end
  local human, mate = w.players[1], w.players[2]
  place(human, hx, 112)
  place(mate, mx, 112)
  freeze(w, mate)
  local b = w.ball
  b.owner = 0
  b.x, b.y = fx.from_int(200), fx.from_int(112)
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz, b.z = 0, 0, 0, 0
  b.state = balldata.STATE.ROLL
  w.controlled = 1
  w.match.switch_tick = -1000
  return w, human, mate
end
case("switch: driving the player makes control sticky (no mid-run yank)", function()
  -- human 40 px from the ball, mate 20 px. G5 rescue ratios: idle needs the mate
  -- under ~58% of the distance (yes), steering needs under ~45% (no).
  local w = loose_ball_setup(240, 220)
  sim.step(w, { L }) -- human actively drives toward the ball
  T.eq(w.controlled, 1, "no yank while the human is driving")
  sim.step(w, { 0 }) -- release: normal hysteresis resumes
  T.eq(w.controlled, 2, "released control yields to the nearer teammate")
end)
case("switch: never to a teammate who is not clearly closer (no far-yield)", function()
  -- G5 rescue: the F-07 "far-yield" (hand control to anyone nearer once you are
  -- > 64 px away) is removed by design -- a barely-nearer teammate taking over
  -- was the main source of surprise switches. Human 80 px, mate 70 px.
  local w = loose_ball_setup(280, 270)
  sim.step(w, { L })
  T.eq(w.controlled, 1, "no switch while driving")
  for _ = 1, 40 do sim.step(w, { 0 }) end
  T.eq(w.controlled, 1, "no switch when idle either: the mate is not clearly closer")
end)
case("switch: idle control goes to a clearly closer teammate (G5 rescue)", function()
  local w = loose_ball_setup(280, 230) -- human 80 px, mate 30 px
  sim.step(w, { 0 })
  T.eq(w.controlled, 2, "a clearly closer teammate takes over")
end)
case("switch: control stays with the kicker while their own shot is airborne", function()
  local w = loose_ball_setup(240, 215)
  local b = w.ball
  -- the controlled player's shot is in flight toward the mate's side
  b.state = balldata.STATE.FLY
  b.z, b.vz = fx.from_int(4), fx.from_int(1)
  b.vx = fx.from_int(3)
  b.last_touch = 1
  sim.step(w, { 0 })
  T.eq(w.controlled, 1, "follow-through keeps control during the flight")
  -- ball lands (ROLL): normal loose-ball switching resumes
  b.z, b.vz = 0, 0
  b.state = balldata.STATE.ROLL
  sim.step(w, { 0 })
  T.eq(w.controlled, 2, "after landing the nearer teammate takes over")
end)
case("switch: after a steal the human keeps control and can build the attack", function()
  local w, _, human = duel({ cx = 200, hx = 213, hface = 4 })
  press_a(w)
  T.eq(w.ball.owner, 1, "steal")
  T.eq(w.controlled, 1, "control stays with the stealer")
  -- movement is immediate; the action recovery only gates the next kick
  local x0 = human.x
  for _ = 1, 5 do sim.step(w, { R }) end
  T.ok(human.x > x0, "the stealer dribbles away immediately")
  -- once recovery completes, a shot fires through the same controller
  for _ = 1, md.SLIDE_RECOVER do sim.step(w, { R }) end
  sim.step(w, { R + input.mask({ "b" }) })
  for _ = 1, balldata.AB_WINDOW do sim.step(w, { R }) end
  T.eq(w.ball.owner, 0, "shot released the ball")
  T.eq(w.ball.last_touch, 1, "the stealer took the shot")
  T.eq(human.action, balldata.ACTION.SHOOT, "shot pose")
  T.eq(w.controlled, 1, "control stable through the follow-through")
end)

-- --- the committed golden replay --------------------------------------------------
case("tackle: g5-tackling replay semantics (window steal vs a moving AI carrier)", function()
  local sc = require("tests.replays.tackling")
  local w = sim.from_scenario(sc)
  local tl = input.timeline(sc.ticks, sc.players, sc.events)
  local press_tick, slide_tick, steal_tick, tackler = nil, nil, nil, nil
  local prev_owner = w.ball.owner
  for t = 1, sc.ticks do
    local mask = tl[t][1]
    if not press_tick and t > 66 and mask >= 16 and mask % 32 >= 16 then
      press_tick, tackler = t, w.controlled
    end
    sim.step(w, tl[t])
    if tackler then
      local p = w.players[tackler]
      if p.slide_timer > 0 and not slide_tick then slide_tick = t end
      if prev_owner ~= 0 and w.players[prev_owner].team == 2
          and w.ball.owner == tackler and p.action == balldata.ACTION.SLIDE and not steal_tick then
        steal_tick = t
      end
    end
    prev_owner = w.ball.owner
  end
  T.eq(press_tick, 195, "the press is the A at tick 195")
  T.eq(tackler, 3, "control had passed to the nearest defender")
  T.eq(slide_tick, 198, "the early press commits a slide after the A/B window")
  T.eq(steal_tick, 199, "the active window connects on a re-check")
  T.ok(steal_tick > press_tick + balldata.AB_WINDOW, "the steal came from the active window")
  T.eq(w.ball.owner, tackler, "the tackler keeps the stolen ball")
  T.ok(w.players[7].down_timer > 0, "the carrier was knocked down")
  T.eq(w.controlled, tackler, "control stable through the attempt")
end)

return cases

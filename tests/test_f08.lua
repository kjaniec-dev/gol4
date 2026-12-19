-- G5 F-08 / F-08B regressions: AI fairness, match pace and attack-building
-- playability + goal-mouth congestion / ball recovery. Covers contextual AI gait
-- (support/keeper walk, chaser/carrier dash), the gait governor (no permanent
-- sprint / no inherited higher gait), AI_CHASE_RADIUS enforcement, the acquisition
-- grace + per-player tackle cooldown + committed recovery, never tackling an immune
-- keeper, AI steals landing the ball at the feet, real-tick keeper hold + safe
-- distribution, responsive human sprint across handoffs, both goal mouths / halves,
-- and the preserved training contract. All headless and deterministic.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local movement = require("src.data.movement")
local matchmod = require("src.sim.match")

local A = input.BIT.a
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

local function isolate(w, keep1, keep2)
  for _, p in ipairs(w.players) do
    if p.id ~= keep1 and p.id ~= keep2 then place(p, 60, 200); freeze(w, p) end
  end
end

-- Force an AI player to re-decide on the next tick.
local function force_decide(w, p)
  p.ai_decide = w.tick - md.AI_DECIDE_TICKS
end

-- --- contextual gait ----------------------------------------------------------
case("f08: support AI walks, carrier dashes, keeper walks (contextual gait)", function()
  local w = live_match(1)
  -- carrier 7 (team2), team1 chaser 3 near it, team1 cover 4 goal-side, team1
  -- shape player 2 far away. G5 rescue: one presser + one cover defend; the rest
  -- hold the shape at a jog (the cover may sprint only to recover to its mark).
  for _, p in ipairs(w.players) do
    if p.id ~= 7 and p.id ~= 3 and p.id ~= 2 and p.id ~= 4 then place(p, 60, 200); freeze(w, p) end
  end
  place(w.players[4], 200, 140) -- second-nearest team1 -> the cover
  local carrier = w.players[7]
  place(carrier, 240, 112)
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  place(w.players[3], 220, 112) -- nearest team1 -> the chaser
  place(w.players[2], 120, 60) -- off-ball support (not the chaser)
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  for _ = 1, md.AI_DECIDE_TICKS + 2 do sim.step(w, { 0 }) end
  T.eq(carrier.ai_gait, movement.GAIT_DASH, "carrier attacks at a dash")
  T.eq(w.players[3].ai_gait, movement.GAIT_DASH, "active chaser within radius dashes")
  T.eq(w.players[2].ai_gait, movement.GAIT_WALK, "off-ball shape player walks (jogs)")
  -- the cover's mark (frozen attackers far away) is > 56 px off: it may sprint to
  -- recover, but never bursts
  T.ok(w.players[4].ai_gait <= movement.GAIT_DASH, "cover never bursts")
  T.eq(w.players[6].ai_gait, movement.GAIT_WALK, "keeper positions at a walk")
  T.eq(w.players[12].ai_gait, movement.GAIT_WALK, "keeper positions at a walk")
end)

case("f08: AI never sustains hustle; dash is a minority of live ticks", function()
  local w = live_match(3)
  local hustle, dash, total = 0, 0, 0
  for _ = 1, 1200 do
    sim.step(w, { 0 })
    if w.match.phase == md.PHASE.PLAY then
      for _, p in ipairs(w.players) do
        if p.id ~= w.controlled and p.down_timer == 0 and p.getup_timer == 0 then
          total = total + 1
          if p.gait == movement.GAIT_HUSTLE then hustle = hustle + 1 end
          if p.gait >= movement.GAIT_DASH then dash = dash + 1 end
        end
      end
    end
  end
  T.eq(hustle, 0, "G5 AI never hustles (hustle stays a human / G6 tool)")
  T.ok(dash * 100 < total * 40, "dash is a minority of AI live ticks (no permanent sprint)")
end)

case("f08: AI_CHASE_RADIUS is enforced (chaser beyond it walks)", function()
  local w = live_match(1)
  -- loose ball far from every team1 player: nearest chaser is beyond the radius
  isolate(w, 1, 2)
  local b = w.ball
  b.owner = 0
  b.x, b.y = fx.from_int(pitch.PLAY_X1 - 10), fx.from_int(112)
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz, b.z = 0, 0, 0, 0
  place(w.players[2], pitch.PLAY_X0 + 10, 112) -- far left, ball far right
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  force_decide(w, w.players[2])
  sim.step(w, { 0 })
  local d = math.sqrt(ballmod.dist2(w.players[2].x, w.players[2].y, b.x, b.y)) / fx.SCALE
  T.ok(d > md.AI_CHASE_RADIUS, "setup: chaser is beyond the chase radius")
  T.eq(w.players[2].ai_gait, movement.GAIT_WALK, "chaser beyond radius walks, not dashes")
end)

case("f08: gait governor downshifts an inherited higher gait", function()
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 7 and p.id ~= 3 and p.id ~= 2 and p.id ~= 4 then place(p, 60, 200); freeze(w, p) end
  end
  place(w.players[4], 200, 140) -- the cover (G5 rescue role), so 2 holds the shape
  local carrier = w.players[7]
  place(carrier, 240, 112)
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  place(w.players[3], 220, 112) -- the chaser
  place(w.players[2], 120, 60) -- support (walk role)
  w.players[2].gait = movement.GAIT_HUSTLE -- inherited higher gait
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  force_decide(w, w.players[2])
  sim.step(w, { 0 })
  T.ok(w.players[2].gait <= movement.GAIT_WALK, "support never keeps an inherited hustle")
end)

-- --- fair defensive pressure --------------------------------------------------
-- Human carrier (1) with an AI chaser (7) in tackle reach; others frozen far.
local function pressure_setup()
  local w = live_match(1)
  isolate(w, 1, 7)
  place(w.players[1], 200, 112); w.players[1].face = 4
  place(w.players[7], 205, 112) -- carrier dist 5, ball (at feet 194) dist 11
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  w.players[7].ai_tackle = -1000
  return w
end

case("f08: acquisition grace blocks an immediate AI re-steal", function()
  local w = pressure_setup()
  w.ball.settle = w.tick -- fresh human acquisition
  force_decide(w, w.players[7])
  sim.step(w, { 0 })
  T.eq(w.players[7].ai_action, 0, "AI does not attempt a tackle during the grace")
  T.eq(w.ball.owner, 1, "human keeps the ball during the grace")
  -- once the grace expires the AI may tackle again (still competent)
  w.ball.settle = w.tick - md.AI_SETTLE_TICKS
  force_decide(w, w.players[7])
  sim.step(w, { 0 })
  T.eq(w.players[7].ai_action, A, "AI may tackle after the grace expires")
end)

case("f08: per-player tackle cooldown blocks spam", function()
  local w = pressure_setup()
  w.ball.settle = w.tick - md.AI_SETTLE_TICKS -- grace expired
  w.players[7].ai_tackle = w.tick -- just attempted
  force_decide(w, w.players[7])
  sim.step(w, { 0 })
  T.eq(w.players[7].ai_action, 0, "cooldown blocks an immediate re-attempt")
  w.players[7].ai_tackle = w.tick - md.AI_TACKLE_COOLDOWN
  force_decide(w, w.players[7])
  sim.step(w, { 0 })
  T.eq(w.players[7].ai_action, A, "cooldown elapsed -> attempt allowed")
end)

case("f08: AI never tackles an immune goalkeeper", function()
  local w = live_match(1)
  isolate(w, 12, 2) -- keeper 12 (team2) owns; team1 AI chaser 2 adjacent
  local gk = w.players[12]
  place(gk, 400, 112)
  place(w.players[2], 405, 112)
  ballmod.give(w.ball, 12)
  w.ball.x, w.ball.y = gk.x, gk.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick - md.AI_SETTLE_TICKS -- grace expired
  w.players[2].ai_tackle = -1000
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  for _ = 1, 40 do
    force_decide(w, w.players[2])
    sim.step(w, { 0 })
    T.eq(w.players[2].ai_action, 0, "AI never attempts a tackle on the immune keeper")
    T.eq(w.players[2].down_timer, 0, "no attacker knockdown from tackling the keeper")
  end
end)

case("f08: an AI steal lands the ball at the stealer's feet (no pop-loose)", function()
  local w = live_match(1)
  isolate(w, 2, 7) -- team1 AI carrier 2, team2 AI stealer 7
  local carrier, stealer = w.players[2], w.players[7]
  place(carrier, 200, 112); carrier.face = 4
  place(stealer, 197, 112) -- ball at carrier feet (194): stealer ball-dist 3
  ballmod.give(w.ball, 2)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick - md.AI_SETTLE_TICKS
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  stealer.pend_a = w.tick - balldata.AB_WINDOW -- fire the AI tackle next tick
  stealer.ai_intent = md.AI_INTENT.TACKLE -- a genuinely committed tackle intent
  stealer.ai_tackle = -1000
  sim.step(w, { 0 })
  T.eq(w.ball.owner, 7, "AI steal transferred the ball")
  local d = math.sqrt(ballmod.dist2(w.ball.x, w.ball.y, stealer.x, stealer.y)) / fx.SCALE
  T.ok(d <= balldata.CONTROL_RADIUS, "ball placed within the stealer's control radius")
  for _ = 1, 6 do sim.step(w, { 0 }) end
  T.eq(w.ball.owner, 7, "steal STICKS (no control-radius pop-loose / ping-pong)")
  T.ok(carrier.down_timer > 0, "victim knockdown preserved")
end)

-- --- goalkeeper hold / distribution (F-08B) -----------------------------------
local function first_release(w, gk_id, horizon)
  for t = 1, horizon do
    sim.step(w, { 0 })
    if w.ball.owner ~= gk_id then return t end
  end
  return nil
end

case("f08b: keeper releases in real ticks (~0.75s), not ~7.5s", function()
  local w = live_match(1)
  local gk = w.players[12]
  place(gk, fx.to_int(gk.x), 112)
  ballmod.give(w.ball, 12)
  w.ball.x, w.ball.y = gk.x, gk.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick
  local rel = first_release(w, 12, 200)
  T.ok(rel, "keeper released within 200 ticks")
  T.ok(rel <= md.GK_HOLD_TICKS + 2 * md.AI_DECIDE_TICKS + 6,
    "release near the intended hold (got " .. tostring(rel) .. " ticks)")
  T.ok(rel < 450, "not the baseline ~7.5s (450-tick) hold")
end)

case("f08b: both keepers release quickly (both goal mouths)", function()
  for _, gk_id in ipairs({ 6, 12 }) do
    local w = live_match(1)
    local gk = w.players[gk_id]
    ballmod.give(w.ball, gk_id)
    w.ball.x, w.ball.y = gk.x, gk.y
    w.ball.px, w.ball.py = w.ball.x, w.ball.y
    w.ball.settle = w.tick
    local rel = first_release(w, gk_id, 200)
    T.ok(rel and rel <= md.GK_HOLD_TICKS + 2 * md.AI_DECIDE_TICKS + 6,
      "keeper " .. gk_id .. " released promptly (got " .. tostring(rel) .. ")")
  end
end)

case("f08b: keeper release works in the second half (sides switched)", function()
  local w = live_match(1)
  w.match.half = 2
  matchmod.begin_kickoff(w, 2)
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  local gk = w.players[6] -- team1 keeper now defends the right goal
  ballmod.give(w.ball, 6)
  w.ball.x, w.ball.y = gk.x, gk.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick
  local rel = first_release(w, 6, 200)
  T.ok(rel and rel <= md.GK_HOLD_TICKS + 2 * md.AI_DECIDE_TICKS + 6,
    "second-half keeper released promptly (got " .. tostring(rel) .. ")")
end)

case("f08b: keeper distributes to a teammate at least GK_DIST_MIN away when available", function()
  local w = live_match(1)
  for _, p in ipairs(w.players) do
    if p.id ~= 12 then place(p, 60, 200); freeze(w, p) end
  end
  -- let the keeper settle at its rest position first (it walks there on its own)
  for _ = 1, 80 do sim.step(w, { 0 }) end
  local gk = w.players[12]
  local gx, gy = fx.to_int(gk.x), fx.to_int(gk.y)
  -- a teammate crowding the keeper (< GK_DIST_MIN) and an open one (>= GK_DIST_MIN)
  place(w.players[9], gx + 10, gy); freeze(w, w.players[9])
  place(w.players[8], gx - 60, gy); freeze(w, w.players[8])
  ballmod.give(w.ball, 12)
  w.ball.x, w.ball.y = gk.x, gk.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick
  -- capture the keeper's chosen distribution target on the release decision
  local target_d = nil
  for _ = 1, 120 do
    sim.step(w, { 0 })
    if gk.ai_action == A then
      target_d = math.sqrt(ballmod.dist2(gk.x, gk.y, gk.ai_tx, gk.ai_ty)) / fx.SCALE
      break
    end
  end
  T.ok(target_d, "keeper decided to distribute")
  T.ok(target_d >= md.GK_DIST_MIN,
    "keeper chose a teammate >= GK_DIST_MIN away (got " .. string.format("%.1f", target_d) .. ")")
end)

-- --- human sprint across handoffs ---------------------------------------------
case("f08: a control handoff caps inherited gait and sprint stays responsive", function()
  local w = live_match(1)
  local p = w.players[2]
  place(p, 200, 112)
  place(w.players[1], 60, 200); freeze(w, w.players[1])
  ballmod.give(w.ball, 2) -- possession-follow keeps control on 2
  w.ball.x, w.ball.y = p.x, p.y -- ball at the new owner's feet (no pop-loose)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  p.gait = movement.GAIT_HUSTLE -- inherited higher gait from a prior AI role
  matchmod.set_controlled(w, 2)
  w.match.switch_tick = w.tick + 100000
  T.ok(p.gait <= movement.GAIT_WALK, "handoff never inherits dash/hustle")
  -- responsive sprint: hold, release, re-press (the G3 double-tap) -> dash
  sim.step(w, { R })
  sim.step(w, { 0 })
  sim.step(w, { R })
  T.ok(p.gait >= movement.GAIT_DASH, "double-tap dashes promptly after a handoff")
  T.eq(w.controlled, 2, "control stable while building the attack")
end)

-- --- preserved contracts / determinism ----------------------------------------
case("f08: training mode keeps AI fairness fields inert (G1-G4 untouched)", function()
  local w = sim.new({ seed = 1, players = 2 })
  for _ = 1, 60 do sim.step(w, { R, R }) end
  for _, p in ipairs(w.players) do
    T.eq(p.ai_tackle, -1000, "no AI tackle stamp in training")
    T.eq(p.ai_gait, 0, "no AI role gait in training")
    T.eq(p.ai_intent, 0, "no AI action intent in training")
  end
  T.eq(w.ball.settle, -1000, "no acquisition grace in training")
end)

case("f08: identical seed + inputs reproduce the same canonical hash", function()
  local function run()
    local w = sim.new({ match = true, seed = 9 })
    local tl = input.timeline(900, 1, {
      { tick = 61, player = 1, mask = R },
      { tick = 120, player = 1, mask = 0 },
      { tick = 200, player = 1, mask = A },
      { tick = 201, player = 1, mask = 0 },
    })
    for t = 1, 900 do sim.step(w, tl[t]) end
    return require("src.sim.state").hash(w)
  end
  T.eq(run(), run(), "F-08 AI is deterministic")
end)

-- --- F-08 delta review: revalidate AI tackle eligibility at execution ----------
-- Freeze every player except the listed ids.
local function solo(w, ids)
  for _, p in ipairs(w.players) do
    local keep = false
    for _, id in ipairs(ids) do if p.id == id then keep = true end end
    if not keep then place(p, 60, 200); freeze(w, p) end
  end
end

local function commit_tackle(w, p)
  p.pend_a = w.tick -- resolves AB_WINDOW ticks later
  p.ai_intent = md.AI_INTENT.TACKLE
  p.ai_tackle = -1000
end

case("f08 delta: stale AI tackle revalidates the acquisition grace (no bypass)", function()
  local w = live_match(1)
  solo(w, { 1, 2, 7 })
  place(w.players[1], 200, 112); w.players[1].face = 4
  place(w.players[7], 205, 112)
  place(w.players[2], 200, 112); w.players[2].face = 4
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1; w.match.switch_tick = w.tick + 100000
  w.ball.settle = w.tick - 100
  commit_tackle(w, w.players[7]) -- valid intent vs the ORIGINAL carrier
  sim.step(w, { 0 })
  -- human teammate 2 acquires before the delayed intent resolves
  ballmod.give(w.ball, 2)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick
  sim.step(w, { 0 }); sim.step(w, { 0 }) -- intent resolves here
  T.eq(w.ball.owner, 2, "acquisition grace blocks the stale tackle")
  T.eq(w.players[2].down_timer, 0, "new carrier is not knocked down")
end)

case("f08 delta: stale AI tackle cancels vs an immune keeper without self-knockdown", function()
  local w = live_match(1)
  solo(w, { 1, 6, 7 })
  place(w.players[1], 200, 112)
  place(w.players[7], 205, 112)
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1; w.match.switch_tick = w.tick + 100000
  w.ball.settle = w.tick - 100
  commit_tackle(w, w.players[7])
  sim.step(w, { 0 })
  -- the keeper acquires far away (nowhere near the attacker)
  place(w.players[6], 316, 112)
  ballmod.give(w.ball, 6)
  w.ball.x, w.ball.y = w.players[6].x, w.players[6].y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick
  sim.step(w, { 0 }); sim.step(w, { 0 })
  T.eq(w.ball.owner, 6, "keeper keeps the ball")
  T.eq(w.players[7].down_timer, 0, "AI does not knock itself down on a far immune keeper")
end)

case("f08 delta: a human steal is not re-stolen by a same-tick stale AI intent", function()
  local w = live_match(1)
  solo(w, { 1, 7, 8 })
  place(w.players[7], 200, 112); w.players[7].face = 4 -- AI carrier
  place(w.players[1], 197, 112); w.players[1].face = 0 -- human tackler
  place(w.players[8], 191, 112) -- second AI with an older pending intent
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1; w.match.switch_tick = w.tick + 100000
  w.ball.settle = w.tick - 100
  commit_tackle(w, w.players[8])
  w.players[8].pend_a = w.tick - 1
  w.players[1].pend_a = w.tick - 1 -- human A resolves the same tick (id 1 before 8)
  sim.step(w, { 0 }); sim.step(w, { 0 }); sim.step(w, { 0 })
  T.eq(w.ball.owner, 1, "human keeps the steal (no same-tick re-steal)")
  T.eq(w.players[1].down_timer, 0, "human is not knocked down by the stale intent")
  T.ok(w.players[7].down_timer > 0, "original carrier knocked down")
end)

case("f08 delta: a stale AI pass intent does not become a tackle", function()
  local w = live_match(1)
  solo(w, { 1, 7 })
  place(w.players[7], 200, 112); w.players[7].face = 4
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = w.players[7].x, w.players[7].y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1; w.match.switch_tick = w.tick + 100000
  w.players[7].pend_a = w.tick
  w.players[7].ai_intent = md.AI_INTENT.PASS -- intended a pass while owning
  sim.step(w, { 0 })
  ballmod.give(w.ball, 1) -- possession changed to the opponent before resolution
  w.ball.x, w.ball.y = w.players[1].x, w.players[1].y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick - 100 -- grace expired: only the intent gate prevents a tackle
  sim.step(w, { 0 }); sim.step(w, { 0 })
  T.eq(w.ball.owner, 1, "stale pass did not become an unintended tackle")
end)

case("f08 delta: a stale AI shot intent does not become a shoulder attack", function()
  local w = live_match(1)
  solo(w, { 1, 7 })
  place(w.players[7], 200, 112)
  place(w.players[1], 203, 112) -- within shoulder reach once it owns the ball
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = w.players[7].x, w.players[7].y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1; w.match.switch_tick = w.tick + 100000
  w.players[7].pend_b = w.tick
  w.players[7].ai_intent = md.AI_INTENT.SHOOT -- intended a shot while owning
  sim.step(w, { 0 })
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = fx.from_int(203), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = w.tick - 100
  sim.step(w, { 0 }); sim.step(w, { 0 })
  T.eq(w.ball.owner, 1, "stale shot did not dispossess the new carrier")
  T.eq(w.players[1].down_timer, 0, "no shoulder knockdown from a stale shot")
  T.eq(w.players[7].down_timer, 0, "AI does not knock itself down")
end)

case("f08 delta: a valid AI tackle still connects after protection expires", function()
  local w = live_match(1)
  solo(w, { 1, 7 })
  place(w.players[1], 200, 112); w.players[1].face = 4
  place(w.players[7], 205, 112)
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = fx.from_int(194), fx.from_int(112)
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1; w.match.switch_tick = w.tick + 100000
  w.ball.settle = w.tick - md.AI_SETTLE_TICKS -- grace expired
  commit_tackle(w, w.players[7])
  sim.step(w, { 0 }); sim.step(w, { 0 }); sim.step(w, { 0 })
  T.eq(w.ball.owner, 7, "valid tackle connects once the grace expires")
  T.ok(w.players[1].down_timer > 0, "carrier knocked down")
  local d = math.sqrt(ballmod.dist2(w.ball.x, w.ball.y, w.players[7].x, w.players[7].y)) / fx.SCALE
  T.ok(d <= balldata.CONTROL_RADIUS, "ball placed at the stealer's feet")
end)

return cases
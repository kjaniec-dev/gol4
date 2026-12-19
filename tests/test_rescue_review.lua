-- G5 rescue independent-review regressions (R1-R3), reproduced against the
-- candidate simulation with controlled fixtures:
--   R1  a keeper dive must never act as a human slide tackle (no steal / no
--       knockdown of a player who just picked the ball up next to the keeper);
--       keeper saves (catching a free ball) are preserved.
--   R2  a control handoff in the middle of a tick (pass / manual switch) must not
--       turn the incoming player's AI button edge into a human pending action.
--   R3  an older pending AI TACKLE intent must not kick the ball after a human
--       pass freed it (committed intent semantics + live-pass protection at
--       action resolution, not only at pickup).
-- The AI's button press is injected by wrapping ai.update (the only way the sim
-- receives AI masks), so the fixtures do not depend on AI decision tuning.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local aimod = require("src.sim.ai")
local feel = require("src.data.feel")

local A = input.BIT.a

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

local function park_except(w, keep)
  local k = {}
  for _, id in ipairs(keep) do k[id] = true end
  for _, p in ipairs(w.players) do
    if not k[p.id] and not p.is_gk then
      place(p, 60 + p.id * 4, 200)
      freeze(w, p)
    end
  end
end

-- Inject an AI button press for entity `id` on the given ticks (after the real
-- AI ran), recording the committed intent exactly as ai.commit would.
local function with_injected_ai(inject, fn)
  local orig = aimod.update
  aimod.update = function(world)
    orig(world)
    local e = inject[world.tick]
    if e then
      local p = world.players[e.id]
      if p.id ~= world.controlled then
        p.ai_mask = p.ai_mask + e.button
        p.ai_action = e.button
        p.ai_intent = e.intent
      end
    end
  end
  local ok, err = pcall(fn)
  aimod.update = orig
  if not ok then error(err, 0) end
end

local function diving(p)
  return (p.dive_timer or 0) > 0 or p.slide_timer > 0
end

-- --- R1 -------------------------------------------------------------------------
case("review R1: a diving keeper never tackles a player who picks up the ball", function()
  local w = live_match(1)
  park_except(w, { 1 })
  local gk = w.players[12]
  local h = w.players[1]
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  place(h, 300, 200)
  -- a real shot toward the right goal, off-centre, so the keeper's own
  -- reaction model commits a dive
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = fx.from_int(400), fx.from_int(128), 0
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz = fx.from_int(5), 0, 0
  b.state = balldata.STATE.ROLL
  b.last_touch, b.lock_player, b.lock_tick = 1, 1, w.tick - 30
  local dived = false
  for _ = 1, 20 do
    sim.step(w, { 0 })
    if diving(gk) then dived = true break end
  end
  T.ok(dived, "fixture: the keeper dives at the shot")
  -- the ball dies at the human's feet, right next to the diving keeper
  place(h, math.floor(gk.x / fx.SCALE) - 8, math.floor(gk.y / fx.SCALE))
  b.x, b.y, b.z = h.x, h.y, 0
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz = 0, 0, 0
  b.lock_player, b.lock_tick = 0, -1000
  sim.step(w, { 0 })
  T.eq(b.owner, 1, "the human picks the ball up")
  T.ok(diving(gk), "fixture: the keeper is still mid-dive")
  for _ = 1, 30 do
    sim.step(w, { 0 })
    T.eq(h.down_timer, 0, "the human is never knocked down by the dive")
    T.eq(b.owner, 1, "the dive never steals the ball")
  end
end)

case("review R1: keeper dives still save (catch a free ball)", function()
  local saves = 0
  for _, y in ipairs({ 98, 104, 120, 126 }) do
    local w = live_match(1)
    park_except(w, {})
    w.match.switch_tick = w.tick + 100000
    local gk = w.players[12]
    local b = w.ball
    b.owner = 0
    b.x, b.y, b.z = fx.from_int(410), fx.from_int(y), 0
    b.px, b.py = b.x, b.y
    b.vx, b.vy, b.vz = fx.from_int(4), 0, 0
    b.state = balldata.STATE.ROLL
    b.last_touch, b.lock_player, b.lock_tick = 1, 1, w.tick - 30
    for _ = 1, 40 do
      sim.step(w, { 0 })
      if b.owner == gk.id then saves = saves + 1 break end
      if w.match.phase ~= md.PHASE.PLAY then break end
    end
  end
  T.ok(saves >= 2, "keeper saves on at least half of the off-centre shots (got " .. saves .. ")")
end)

-- --- R2 -------------------------------------------------------------------------
local function defence_setup()
  local w = live_match(1)
  park_except(w, { 1, 3, 8 })
  local carrier = w.players[8]
  place(carrier, 300, 60)
  freeze(w, carrier)
  ballmod.give(w.ball, 8)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = -1000
  place(w.players[1], 150, 180) -- far from the ball: A = manual switch
  place(w.players[3], 290, 66)  -- inside human tackle reach of the carrier
  freeze(w, w.players[3])
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000 -- no automatic switching
  return w
end

case("review R2: a mid-tick manual switch never inherits the AI's button edge", function()
  local w = defence_setup()
  local t0 = w.tick + 1
  local resolve = t0 + balldata.AB_WINDOW -- the human's A resolves -> manual switch
  with_injected_ai({ [resolve] = { id = 3, button = A, intent = md.AI_INTENT.TACKLE } }, function()
    sim.step(w, { A })
    for _ = 1, balldata.AB_WINDOW do sim.step(w, { 0 }) end
  end)
  T.eq(w.tick, resolve)
  T.eq(w.controlled, 3, "fixture: control moved to player 3 on the resolve tick")
  T.ok(w.players[3].pend_a < 0, "no pending human action manufactured from the AI edge")
  for _ = 1, 12 do
    sim.step(w, { 0 }) -- no further physical press
    T.eq(w.ball.owner, 8, "no unintended steal without a new button press")
    T.eq(w.players[8].down_timer, 0, "the carrier is not knocked down")
  end
  -- a genuine new press from the human still works on the new player
  sim.step(w, { A })
  for _ = 1, balldata.AB_WINDOW + 1 do sim.step(w, { 0 }) end
  T.eq(w.ball.owner, 3, "a real press after the handoff tackles normally")
end)

case("review R2: a mid-tick pass handoff never inherits the receiver's AI edge", function()
  local w = live_match(1)
  park_except(w, { 1, 3, 8 })
  local h = w.players[1]
  place(h, 240, 112)
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = h.x, h.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  place(w.players[3], 320, 112)
  freeze(w, w.players[3])
  local opp = w.players[8]
  place(opp, 326, 118) -- an opponent right by the receiver
  freeze(w, opp)
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  local R = input.mask({ "right" })
  local resolve = w.tick + 1 + balldata.AB_WINDOW
  with_injected_ai({ [resolve] = { id = 3, button = input.BIT.b, intent = md.AI_INTENT.SHOOT } }, function()
    sim.step(w, { R + A })
    for _ = 1, balldata.AB_WINDOW do sim.step(w, { R }) end
  end)
  T.eq(w.controlled, 3, "fixture: control followed the pass on the kick tick")
  T.ok(w.players[3].pend_b < 0, "the receiver's AI B edge did not become a human shot/shoulder")
  for _ = 1, 10 do
    sim.step(w, { 0 })
    T.eq(opp.down_timer, 0, "no manufactured shoulder charge")
  end
end)

-- --- R3 -------------------------------------------------------------------------
case("review R3: a pending AI tackle cannot kick a ball a human pass just freed", function()
  local w = live_match(1)
  park_except(w, { 1, 3, 7, 8 })
  local h = w.players[1]
  place(h, 240, 112)
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = h.x, h.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = -1000
  place(w.players[3], 320, 112) -- the human's receiver
  freeze(w, w.players[3])
  local opp = w.players[7]
  place(opp, 246, 114) -- tight on the carrier, ball within kick reach
  opp.ai_tackle = -1000
  freeze(w, opp)
  place(w.players[8], 240, 40) -- opp's teammate: a target for a stolen kick
  freeze(w, w.players[8])
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  local R = input.mask({ "right" })
  local press = w.tick + 1
  with_injected_ai({ [press] = { id = 7, button = A, intent = md.AI_INTENT.TACKLE } }, function()
    sim.step(w, { R + A })
    for _ = 1, balldata.AB_WINDOW do sim.step(w, { R }) end
  end)
  local b = w.ball
  T.ok(b.last_touch ~= 7, "the stale tackle intent did not kick the freed ball")
  T.eq(opp.action == balldata.ACTION.KICK, false, "no kick action from the tackler")
  T.eq(w.match.pass_to, 3, "the human pass is still live after the resolve tick")
  local got = false
  for _ = 1, 60 do
    sim.step(w, { 0 })
    if b.owner ~= 0 then got = true break end
  end
  T.ok(got, "the pass was collected")
  T.eq(b.owner, 3, "the intended receiver collected the pass")
end)

case("review R3: kick grace and teammate pass-through also hold for kicks at resolution", function()
  -- a HUMAN (controlled) teammate who is not the receiver cannot first-time kick a
  -- live pass meant for someone else, and nobody can kick inside the kick grace
  local w = live_match(1)
  park_except(w, { 1, 2, 3 })
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = fx.from_int(260), fx.from_int(112), 0
  b.px, b.py = b.x, b.y
  b.vx, b.vy, b.vz = fx.from_int(2), 0, 0
  b.last_touch, b.lock_player, b.lock_tick = 1, 1, w.tick
  w.match.pass_to, w.match.pass_tick = 3, w.tick
  place(w.players[2], 262, 112)
  local q = w.players[2]
  T.ok(not ballmod.can_kick(b, q, w.tick + feel.KICK_GRACE + 1, 3, 1),
    "a teammate cannot kick a live pass meant for the receiver")
  local opp = w.players[7]
  place(opp, 262, 112)
  T.ok(not ballmod.can_kick(b, opp, w.tick + 1, 3, 1), "no kick inside the kick grace")
  T.ok(ballmod.can_kick(b, opp, w.tick + feel.KICK_GRACE, 3, 1), "an opponent may intercept after it")
end)

case("review R3: a pending AI tackle never becomes a pass once the AI collects the ball", function()
  -- the human shoots into an opponent whose TACKLE is still pending: the
  -- opponent may collect the ball, but the stale intent must not kick it away
  local w = live_match(1)
  park_except(w, { 1, 7, 8 })
  local h, opp = w.players[1], w.players[7]
  place(h, 240, 112)
  place(opp, 248, 112)
  freeze(w, opp)
  place(w.players[8], 300, 60) -- opp's teammate: a target for a stale kick
  freeze(w, w.players[8])
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = h.x, h.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.ball.settle = -1000
  w.controlled = 1
  w.match.switch_tick = w.tick + 100000
  local press = w.tick + 1
  with_injected_ai({ [press + 1] = { id = 7, button = A, intent = md.AI_INTENT.TACKLE } }, function()
    sim.step(w, { input.BIT.b })
    for _ = 1, balldata.AB_WINDOW do sim.step(w, { 0 }) end
    T.eq(w.ball.owner, 7, "fixture: the opponent collects the shot")
    T.ok(opp.pend_a >= 0, "fixture: its older tackle is still pending")
    for _ = 1, 4 do
      sim.step(w, { 0 })
      T.eq(w.ball.owner, 7, "the stale tackle does not kick the collected ball")
    end
  end)
  T.eq(w.match.pass_to, 0, "no pass was manufactured")
end)

return cases

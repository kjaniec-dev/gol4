-- G5 review F-02 regressions: held movement survives kickoff / restart / half-time
-- boundaries; physical controller edge history is separate from AI entity history
-- so a control handoff never fabricates pass / shot / jump / dash / hustle; held
-- movement stays responsive across a switch; stale pending actions never cross a
-- placement boundary; non-live phases present a coherent frozen ball / players;
-- FULLTIME continues no gameplay and never changes the result; pause/resume holds.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local matchmod = require("src.sim.match")
local movement = require("src.data.movement")

local PH = md.PHASE
local R = input.mask({ "right" })

local function new_match(seed) return sim.new({ match = true, seed = seed or 1 }) end
local function live_match(seed)
  local w = new_match(seed)
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  return w
end
local function pin_control(w, id)
  w.controlled = id
  w.match.switch_tick = w.tick + 100000
end
local function isolate(w, keep)
  for _, p in ipairs(w.players) do
    if p.id ~= keep then
      p.x, p.y = fx.from_int(60), fx.from_int(200); p.px, p.py = p.x, p.y
    end
  end
end
-- Force a throw-in restart (ball out over the near touchline, team1 last touch).
local function force_throwin(w)
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = fx.from_int(pitch.CENTER_X), fx.from_int(pitch.PLAY_Y1 - 2), 0
  b.px, b.py, b.pz = b.x, b.y, 0
  b.vx, b.vy, b.vz = 0, fx.from_int(5), 0
  b.last_touch = 1
  b.out_side, b.line_side = 0, 0
  sim.step(w, { 0 })
end

local cases = {}
local function case(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

case("phase: held direction during kickoff works once play resumes", function()
  local w = new_match(1)
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { R }) end
  T.eq(w.match.phase, PH.PLAY)
  local p = w.players[w.controlled]
  local x0 = p.x
  for _ = 1, 20 do sim.step(w, { R }) end
  T.ok(p.x > x0, "held right moves the player after the whistle")
  T.ok(p.gait >= movement.GAIT_WALK, "gait at least walk")
end)

case("phase: held direction during a restart works once play resumes", function()
  local w = live_match(1)
  force_throwin(w)
  T.eq(w.match.phase, PH.RESTART)
  -- hold right through the whole restart countdown
  for _ = 1, md.RESTART_TICKS + 1 do sim.step(w, { R }) end
  T.eq(w.match.phase, PH.PLAY)
  local p = w.players[w.controlled]
  local x0 = p.x
  for _ = 1, 20 do sim.step(w, { R }) end
  T.ok(p.x > x0, "held right moves the player after the restart")
end)

case("phase: held A across kickoff does not fire an artificial pass", function()
  local w = new_match(1)
  local A = input.mask({ "a" })
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { A }) end
  local captain = matchmod.captain_id(1)
  T.eq(w.ball.owner, captain, "captain still owns the kickoff ball")
  for _ = 1, 8 do
    sim.step(w, { A })
    T.eq(w.ball.owner, captain, "held A must not fabricate a pass on the first live ticks")
  end
end)

case("phase: control handoff with held A does not fire an artificial pass", function()
  local w = live_match(1)
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = w.players[7].x, w.players[7].y
  local A = input.mask({ "a" })
  for _ = 1, 20 do sim.step(w, { A }) end -- A held, no edge after the first
  w.match.switch_tick = -1000
  ballmod.give(w.ball, 3) -- team-1 mate gains possession -> control transfers
  w.ball.x, w.ball.y = w.players[3].x, w.players[3].y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  sim.step(w, { A }) -- switching resolves inside the tick
  T.eq(w.controlled, 3)
  for _ = 1, 8 do
    sim.step(w, { A })
    T.eq(w.ball.owner, 3, "handoff must not fabricate a pass from a held A")
    T.eq(w.players[3].action, balldata.ACTION.NONE, "no artificial kick pose")
  end
end)

case("phase: control handoff with held A+B does not fabricate a jump", function()
  local w = live_match(1)
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = w.players[7].x, w.players[7].y
  local AB = input.mask({ "a", "b" })
  for _ = 1, 20 do sim.step(w, { AB }) end
  w.match.switch_tick = -1000
  ballmod.give(w.ball, 3)
  w.ball.x, w.ball.y = w.players[3].x, w.players[3].y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  for _ = 1, 8 do
    sim.step(w, { AB })
    T.eq(w.players[3].z, 0, "handoff must not fabricate a jump from held A+B")
  end
end)

case("phase: control handoff keeps held movement responsive (walk, no artificial dash)", function()
  local w = live_match(1)
  isolate(w, 1)
  local mate = w.players[3]
  mate.x, mate.y = fx.from_int(250), fx.from_int(112)
  mate.px, mate.py = mate.x, mate.y
  mate.gait = movement.GAIT_IDLE
  for _ = 1, 10 do sim.step(w, { R }) end -- hold right (captain controlled)
  -- reset the mate to a clean idle state right before the handoff so the test
  -- measures the seeded walk, not an AI-escalated gait inherited from before.
  mate.x, mate.y = fx.from_int(250), fx.from_int(112)
  mate.px, mate.py = mate.x, mate.y
  mate.gait = movement.GAIT_IDLE
  w.match.switch_tick = -1000
  ballmod.give(w.ball, 3) -- handoff to the mate
  w.ball.x, w.ball.y = mate.x, mate.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  sim.step(w, { R }) -- switching resolves inside the tick
  T.eq(w.controlled, 3)
  local x0 = mate.x
  for _ = 1, 15 do sim.step(w, { R }) end
  T.ok(mate.x > x0, "newly controlled player moves immediately with held right")
  T.eq(mate.gait, movement.GAIT_WALK, "seeded walk, no artificial dash/hustle")
end)

case("phase: stale pending action does not carry across kickoff", function()
  local w = live_match(1)
  pin_control(w, 1)
  isolate(w, 1)
  local p = w.players[1]
  ballmod.give(w.ball, 1)
  w.ball.x, w.ball.y = p.x, p.y
  p.pend_a = w.tick
  matchmod.begin_kickoff(w, 1)
  T.eq(p.pend_a, -1000, "kickoff placement clears pending intents")
  for _ = 1, md.KICKOFF_TICKS + 10 do
    sim.step(w, { 0 })
    T.eq(w.ball.owner, matchmod.captain_id(1), "no stale kick after kickoff")
  end
end)

case("phase: stale pending action does not carry across a restart placement", function()
  local w = live_match(1)
  local p = w.players[w.controlled]
  p.pend_a = w.tick
  p.pend_b = w.tick
  force_throwin(w)
  T.eq(w.match.phase, PH.RESTART)
  for _, q in ipairs(w.players) do
    T.eq(q.pend_a, -1000, "restart placement clears pending A")
    T.eq(q.pend_b, -1000, "restart placement clears pending B")
  end
end)

case("phase: non-live kickoff holds a coherent ball and players", function()
  local w = new_match(1)
  sim.step(w, { R }) -- still in kickoff countdown
  T.eq(w.match.phase, PH.KICKOFF)
  local b = w.ball
  T.eq(b.x, fx.from_int(pitch.CENTER_X), "ball holds at the centre spot")
  T.eq(b.y, fx.from_int(pitch.CENTER_Y))
  for _, p in ipairs(w.players) do
    T.eq(p.vx, 0, "players hold position during kickoff")
    T.eq(p.vy, 0)
  end
end)

case("phase: FULLTIME continues no gameplay and never changes the result", function()
  local w = new_match(1)
  for _ = 1, 20000 do
    sim.step(w, { 0 })
    if w.match.phase == PH.FULLTIME then break end
  end
  T.eq(w.match.phase, PH.FULLTIME)
  for _ = 1, 60 do sim.step(w, { R }) end -- let the camera settle, input held
  local score1, score2 = w.match.score[1], w.match.score[2]
  local result, clock = w.match.result, w.match.clock
  local b = w.ball
  local bx, by, bz, bowner = b.x, b.y, b.z, b.owner
  local pos = {}
  for _, p in ipairs(w.players) do pos[p.id] = { p.x, p.y, p.z } end
  for _ = 1, 300 do sim.step(w, { R }) end
  T.eq(w.match.score[1], score1, "score frozen")
  T.eq(w.match.score[2], score2, "score frozen")
  T.eq(w.match.result, result, "final result never changes")
  T.eq(w.match.clock, clock, "clock stopped at full time")
  T.eq(b.x, bx, "ball frozen"); T.eq(b.y, by); T.eq(b.z, bz)
  T.eq(b.owner, bowner, "no pickup at full time")
  for _, p in ipairs(w.players) do
    T.eq(p.x, pos[p.id][1], "player x frozen at full time")
    T.eq(p.y, pos[p.id][2], "player y frozen at full time")
    T.eq(p.z, pos[p.id][3], "player z frozen at full time")
  end
end)

case("phase: pause freezes and resume re-baselines held movement", function()
  local w = live_match(1)
  for _ = 1, 10 do sim.step(w, { R }) end
  local c = w.match.clock
  sim.step(w, { input.mask({ "start" }) }) -- pause
  T.ok(w.paused)
  for _ = 1, 30 do sim.step(w, { R }) end
  T.eq(w.match.clock, c, "clock frozen while paused")
  sim.step(w, { input.mask({ "start" }) }) -- resume (right still held)
  T.ok(not w.paused)
  local p = w.players[w.controlled]
  local x0 = p.x
  for _ = 1, 15 do sim.step(w, { R }) end
  T.ok(w.match.clock > c, "clock resumes")
  T.ok(p.x > x0, "held right moves the player after resume")
end)

return cases

-- G5 playable-match tests: roster/initialization, controller mapping, switching,
-- passing, AI, goal-mouth/crossbar geometry, attribution/own goals, duplicate
-- prevention, set pieces, restart ownership, keeper interception, tackle/recovery,
-- clock/stoppage, half/full-time transitions, results, pause, rematch, canonical
-- completeness, and a multi-seed full-match soak (termination / no softlock /
-- no repeated scoring). All deterministic; headless.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local ballmod = require("src.sim.ball")
local balldata = require("src.data.ball")
local matchmod = require("src.sim.match")
local roster = require("src.data.roster")

local PH = md.PHASE

local function new_match(seed)
  return sim.new({ match = true, seed = seed or 1 })
end

-- Step past the kickoff countdown into live play.
local function live_match(seed)
  local w = new_match(seed)
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  return w
end

local function play(sc)
  local w = sim.from_scenario(sc)
  local tl = input.timeline(sc.ticks, sc.players, sc.events)
  for t = 1, sc.ticks do sim.step(w, tl[t]) end
  return w
end

local cases = {}
local function case(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

-- --- roster / initialization -------------------------------------------------
case("match: two 6-player rosters, stable ids, team ownership", function()
  local w = new_match(1)
  T.eq(#w.players, 12)
  T.eq(w.controllers, 1)
  for team = 1, 2 do
    local count = 0
    for _, p in ipairs(w.players) do
      if p.team == team then count = count + 1 end
    end
    T.eq(count, 6)
  end
  T.eq(w.players[1].team, 1)
  T.eq(w.players[7].team, 2)
  T.ok(w.players[6].is_gk and w.players[12].is_gk, "slot 6 of each team is the keeper")
  T.ok(not w.players[1].is_gk)
end)
case("match: roster validates and uses documented formations", function()
  for _, t in ipairs(roster.TEAMS) do
    T.ok(roster.validate(t), t.id)
    T.eq(t.formation, "2-1-2")
  end
end)
case("match: formation homes are in each team's own half", function()
  local w = new_match(1)
  for _, p in ipairs(w.players) do
    if not p.is_gk and p.slot ~= md.CAPTAIN_SLOT then
      if p.team == 1 then
        T.ok(p.home_x < fx.from_int(pitch.CENTER_X), "team1 home in left half")
      else
        T.ok(p.home_x > fx.from_int(pitch.CENTER_X), "team2 home in right half")
      end
    end
  end
end)
case("match: human controls the team-1 captain at kickoff", function()
  local w = new_match(1)
  T.eq(w.controlled, matchmod.captain_id(1))
  T.eq(w.players[w.controlled].role, "MF")
end)

-- --- controller mapping / switching -----------------------------------------
case("match: controller 1 drives the controlled entity", function()
  local w = live_match(1)
  local id = w.controlled
  local x0 = w.players[id].x
  for _ = 1, 20 do sim.step(w, { input.mask({ "right" }) }) end
  T.ok(w.players[id].x > x0, "controlled entity moved with controller 1")
end)
case("match: control follows a teammate who gains possession", function()
  local w = live_match(1)
  ballmod.give(w.ball, 3) -- a team-1 field player
  sim.step(w, { 0 })
  T.eq(w.controlled, 3)
end)
case("match: never auto-switches to the goalkeeper", function()
  local w = live_match(1)
  ballmod.give(w.ball, 6) -- team-1 keeper
  for _ = 1, 40 do sim.step(w, { 0 }) end
  T.ok(w.players[w.controlled].is_gk == false, "keeper is never auto-controlled")
end)
case("match: loose ball switches to the nearest field teammate", function()
  local w = live_match(1)
  local b = w.ball
  b.owner = 0
  -- put the ball next to team-1 player 4
  b.x, b.y = w.players[4].x, w.players[4].y
  b.px, b.py = b.x, b.y
  w.match.switch_tick = -1000
  sim.step(w, { 0 })
  T.eq(w.controlled, 4)
end)

-- --- passing / reception -----------------------------------------------------
case("match: a pass reaches a DISTINCT intended teammate (not the kicker)", function()
  local w = live_match(1)
  local carrier = w.players[w.controlled]
  -- isolate the intended mate ahead of the kicker; everyone else far away
  for _, p in ipairs(w.players) do
    if p.id ~= carrier.id then
      p.x, p.y = fx.from_int(60), fx.from_int(200); p.px, p.py = p.x, p.y
    end
  end
  local mate = w.players[2]
  mate.x, mate.y = carrier.x + fx.from_int(12), carrier.y
  mate.px, mate.py = mate.x, mate.y
  ballmod.give(w.ball, carrier.id)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.match.switch_tick = w.tick + 100000
  -- the intended target is the nearest team-1 field player to the opponent goal
  local gx = fx.from_int(matchmod.opp_goal_x(w, carrier.team))
  local target = matchmod.nearest_field(w, carrier.team, gx, fx.from_int(pitch.CENTER_Y), carrier.id)
  T.eq(target.id, mate.id, "mate is the intended target")
  sim.step(w, { input.mask({ "a" }) })
  local received, kicker_regrab = false, false
  for t = 1, 60 do
    sim.step(w, { 0 })
    if w.ball.owner == mate.id then received = true end
    if w.ball.owner == carrier.id and t > 4 then kicker_regrab = true end
  end
  T.ok(received, "the distinct intended teammate actually received the pass")
  T.ok(not kicker_regrab, "not merely re-acquisition by the original kicker")
end)

-- --- goal geometry / attribution --------------------------------------------
local function free_ball_at(w, x, y, z, vx, toucher)
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = fx.from_int(x), fx.from_int(y), fx.from_int(z)
  b.px, b.py, b.pz = b.x, b.y, b.z
  b.vx, b.vy, b.vz = fx.from_int(vx), 0, 0
  b.last_touch = toucher or 1
  b.out_side, b.line_side = 0, 0
  w.match.phase = PH.PLAY
end
case("goal: ball through the mouth under the bar scores", function()
  local w = live_match(1)
  free_ball_at(w, pitch.GOAL_R_X - 2, pitch.CENTER_Y, 0, 5, 1)
  sim.step(w, { 0 })
  T.eq(w.match.score[1], 1, "team1 attacks right -> scores")
  T.eq(w.match.phase, PH.GOAL)
end)
case("goal: ball outside the posts does NOT score", function()
  local w = live_match(1)
  free_ball_at(w, pitch.GOAL_R_X - 2, md.MOUTH_Y1 + 12, 0, 5, 1)
  sim.step(w, { 0 })
  T.eq(w.match.score[1], 0)
  T.eq(w.match.score[2], 0)
  T.eq(w.match.phase, PH.RESTART, "wide -> set piece, not a goal")
end)
case("goal: ball over the crossbar does NOT score", function()
  local w = live_match(1)
  free_ball_at(w, pitch.GOAL_R_X - 2, pitch.CENTER_Y, 24, 5, 1)
  sim.step(w, { 0 })
  T.eq(w.match.score[1], 0)
  T.eq(w.match.phase, PH.RESTART)
end)
case("goal: own goal credited to the opponent, flagged own", function()
  local w = live_match(1)
  -- left goal is team1's own; last touch by team1 -> own goal for team2
  free_ball_at(w, pitch.GOAL_L_X + 2, pitch.CENTER_Y, 0, -5, 1)
  sim.step(w, { 0 })
  T.eq(w.match.score[2], 1)
  T.ok(w.match.last_goal.own, "own goal flagged")
end)
case("goal: a goal is scored exactly once (no duplicate)", function()
  local w = live_match(1)
  free_ball_at(w, pitch.GOAL_R_X - 2, pitch.CENTER_Y, 0, 5, 1)
  sim.step(w, { 0 })
  T.eq(w.match.score[1], 1)
  for _ = 1, md.GOAL_TICKS + md.KICKOFF_TICKS + 5 do sim.step(w, { 0 }) end
  T.eq(w.match.score[1], 1, "celebration + kickoff must not re-score")
end)
case("goal: possessed ball at the goal line clamps, no goal / no out", function()
  local w = live_match(1)
  local p = w.players[1]
  p.x, p.y = fx.from_int(pitch.GOAL_R_X), fx.from_int(pitch.CENTER_Y)
  ballmod.give(w.ball, 1)
  for _ = 1, 10 do sim.step(w, { input.mask({ "right" }) }) end
  T.eq(w.match.score[1], 0)
  T.eq(w.ball.out_side, 0)
  T.ok(w.ball.x <= fx.from_int(pitch.GOAL_R_X))
end)

-- --- set pieces / restart ownership -----------------------------------------
case("setpiece: throw-in awarded against the last toucher, taker owns ball", function()
  local w = live_match(1)
  free_ball_at(w, pitch.CENTER_X, pitch.PLAY_Y1 - 2, 0, 0, 1)
  w.ball.vy = fx.from_int(5)
  sim.step(w, { 0 })
  T.eq(w.match.phase, PH.RESTART)
  T.eq(w.match.restart, md.RESTART.THROWIN)
  T.eq(w.match.restart_team, 2, "team1 touched last -> team2 throw-in")
  T.eq(w.ball.owner, w.match.restart_taker)
  T.eq(w.players[w.match.restart_taker].team, 2)
end)
case("setpiece: corner when a defender puts it over their own goal line", function()
  local w = live_match(1)
  -- over the RIGHT goal line (team2 defends), wide, last touch by team2 (defender)
  free_ball_at(w, pitch.GOAL_R_X - 2, md.MOUTH_Y1 + 12, 0, 5, 7)
  sim.step(w, { 0 })
  T.eq(w.match.restart, md.RESTART.CORNER)
  T.eq(w.match.restart_team, 1, "attacking team takes the corner")
end)
case("setpiece: goal kick when an attacker puts it over the goal line", function()
  local w = live_match(1)
  free_ball_at(w, pitch.GOAL_R_X - 2, md.MOUTH_Y1 + 12, 0, 5, 1)
  sim.step(w, { 0 })
  T.eq(w.match.restart, md.RESTART.GOALKICK)
  T.eq(w.match.restart_team, 2)
  T.ok(w.players[w.match.restart_taker].is_gk, "keeper takes the goal kick")
end)
case("setpiece: restart resolves to live play", function()
  local w = live_match(1)
  free_ball_at(w, pitch.CENTER_X, pitch.PLAY_Y1 - 2, 0, 0, 1)
  w.ball.vy = fx.from_int(5)
  sim.step(w, { 0 })
  T.eq(w.match.phase, PH.RESTART)
  for _ = 1, md.RESTART_TICKS + 2 do sim.step(w, { 0 }) end
  T.eq(w.match.phase, PH.PLAY)
end)

-- --- keeper ------------------------------------------------------------------
case("keeper: catches a reachable incoming ball (only keeper catches)", function()
  local w = live_match(1)
  local gk = w.players[12]
  local b = w.ball
  b.owner = 0
  b.x, b.y, b.z = gk.x, gk.y, 0
  b.px, b.py, b.pz = b.x, b.y, b.z
  b.vx, b.vy, b.vz = 0, 0, 0
  sim.step(w, { 0 })
  T.eq(b.owner, 12, "keeper caught the ball")
end)
case("keeper: stays near the goal (does not roam the pitch)", function()
  local w = live_match(1)
  for _ = 1, 300 do sim.step(w, { 0 }) end
  local gk = w.players[12]
  local gx = fx.from_int(matchmod.own_goal_x(w, 2))
  T.ok(math.abs(gk.x - gx) <= fx.from_int(md.GK_BOX_DEPTH + 4), "keeper stays in the box")
end)

-- --- combat / recovery -------------------------------------------------------
case("combat: slide steal transfers the ball and knocks the carrier down", function()
  local w = live_match(1)
  local carrier, tackler = w.players[7], w.players[1]
  carrier.x, carrier.y = fx.from_int(200), fx.from_int(112)
  carrier.px, carrier.py = carrier.x, carrier.y
  tackler.x, tackler.y = fx.from_int(206), fx.from_int(112)
  tackler.px, tackler.py = tackler.x, tackler.y
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  w.match.switch_tick = w.tick
  sim.step(w, { input.mask({ "a" }) })
  for _ = 1, require("src.data.ball").AB_WINDOW do sim.step(w, { 0 }) end
  T.eq(w.ball.owner, 1, "steal transferred the ball")
  T.ok(carrier.down_timer > 0, "carrier knocked down")
end)
case("combat: a downed player recovers through get-up to idle", function()
  local w = live_match(1)
  local p = w.players[7]
  p.down_timer = md.DOWN_TICKS
  local saw_getup = false
  for _ = 1, md.DOWN_TICKS + md.GETUP_TICKS + 4 do
    sim.step(w, { 0 })
    if p.getup_timer > 0 then saw_getup = true end
  end
  T.ok(saw_getup, "passed through get-up")
  T.eq(p.down_timer, 0)
  T.eq(p.getup_timer, 0)
end)

-- --- clock / stoppage / pause ------------------------------------------------
case("clock: runs during play and never stops for a restart", function()
  local w = live_match(1)
  local c0 = w.match.clock
  for _ = 1, 30 do sim.step(w, { 0 }) end
  T.eq(w.match.clock, c0 + 30)
  -- force a restart; clock must keep running through it
  free_ball_at(w, pitch.CENTER_X, pitch.PLAY_Y1 - 2, 0, 0, 1)
  w.ball.vy = fx.from_int(5)
  sim.step(w, { 0 })
  T.eq(w.match.phase, PH.RESTART)
  local c1 = w.match.clock
  for _ = 1, 10 do sim.step(w, { 0 }) end
  T.ok(w.match.clock > c1, "clock runs during the restart")
end)
case("clock: stoppage formula is provisional and monotonic", function()
  T.eq(md.stoppage_ticks(0), 0)
  T.eq(md.stoppage_ticks(1), md.STOP_PER_GOAL)
  T.eq(md.stoppage_ticks(99), md.STOP_MAX, "capped")
end)
case("pause: freezes the match clock and resumes cleanly", function()
  local w = live_match(1)
  for _ = 1, 10 do sim.step(w, { 0 }) end
  local c = w.match.clock
  sim.step(w, { input.mask({ "start" }) }) -- pause
  T.ok(w.paused)
  for _ = 1, 30 do sim.step(w, { 0 }) end
  T.eq(w.match.clock, c, "clock frozen while paused")
  sim.step(w, { input.mask({ "start" }) }) -- resume
  T.ok(not w.paused)
  sim.step(w, { 0 })
  T.ok(w.match.clock > c, "clock resumes")
end)

-- --- transitions / results ---------------------------------------------------
case("match: half-time then second half switches sides", function()
  local w = new_match(1)
  local atk1 = w.match.attack[1]
  -- run to half-time
  for _ = 1, 20000 do
    sim.step(w, { 0 })
    if w.match.phase == PH.HALFTIME then break end
  end
  T.eq(w.match.phase, PH.HALFTIME)
  T.eq(w.match.half, 1)
  for _ = 1, md.HALFTIME_TICKS + md.KICKOFF_TICKS + 2 do sim.step(w, { 0 }) end
  T.eq(w.match.half, 2)
  T.eq(w.match.attack[1], -atk1, "sides switch at half-time")
end)
-- F-05: second-half kickoff belongs to the opposite of the ORIGINAL first-half
-- kickoff team, regardless of how many goals were scored (zero / odd / even).
case("match: second-half kickoff ownership is independent of first-half goals (F-05)", function()
  local function force_team1_goal(w)
    free_ball_at(w, pitch.GOAL_R_X - 2, pitch.CENTER_Y, 0, 5, 1)
    sim.step(w, { 0 }) -- goal
    for _ = 1, md.GOAL_TICKS + md.KICKOFF_TICKS + 2 do sim.step(w, { 0 }) end
  end
  for _, goals in ipairs({ 0, 1, 2, 3 }) do
    local w = live_match(1)
    T.eq(w.match.first_kick_team, 1, "original first-half kickoff team is 1")
    for _ = 1, goals do force_team1_goal(w) end
    T.eq(w.match.first_kick_team, 1, "first_kick_team never overwritten by post-goal kickoffs")
    -- drive into half-time, then the second-half kickoff
    w.match.phase = PH.HALFTIME
    w.match.phase_timer = 1
    sim.step(w, { 0 })
    T.eq(w.match.half, 2)
    T.eq(w.match.kick_team, 2, "goals=" .. goals .. ": second half kicks off to team 2")
    T.eq(w.match.restart_taker, matchmod.captain_id(2), "team-2 captain takes the second-half kickoff")
    T.eq(w.ball.owner, matchmod.captain_id(2), "team-2 captain owns the kickoff ball")
  end
end)
case("match: full-time result codes (win/lose/draw) and PK hook", function()
  local w = new_match(1)
  for _ = 1, 20000 do
    sim.step(w, { 0 })
    if w.match.phase == PH.FULLTIME then break end
  end
  T.eq(w.match.phase, PH.FULLTIME)
  local s1, s2 = w.match.score[1], w.match.score[2]
  local expect = (s1 > s2) and 1 or (s2 > s1) and 2 or 3
  T.eq(w.match.result, expect)
  T.eq(w.match.pk_hook, expect == 3)
end)
case("match: rematch/reset is deterministic", function()
  local a = play(require("tests.replays.g5_human_goal"))
  local b = play(require("tests.replays.g5_human_goal"))
  T.eq(state.hash(a), state.hash(b))
end)

-- --- canonical completeness --------------------------------------------------
case("canonical: match fields are hashed", function()
  local w = new_match(1)
  local h0 = state.hash(w)
  w.match.score[1] = w.match.score[1] + 1
  T.neq(state.hash(w), h0, "score must be canonical")
  local w2 = new_match(1)
  local h1 = state.hash(w2)
  w2.match.phase = w2.match.phase + 1
  T.neq(state.hash(w2), h1, "phase must be canonical")
  local w3 = new_match(1)
  local h2 = state.hash(w3)
  w3.controlled = w3.controlled + 1
  T.neq(state.hash(w3), h2, "controlled must be canonical")
end)
case("canonical: AI/combat player fields are hashed", function()
  for _, f in ipairs({ "team", "ai_mask", "ai_tx", "down_timer", "getup_timer", "is_gk",
      "ai_tackle", "ai_gait", "ai_intent" }) do
    local w = new_match(1)
    local h0 = state.hash(w)
    local v = w.players[7][f]
    w.players[7][f] = (type(v) == "boolean") and not v or (v + 1)
    T.neq(state.hash(w), h0, "p7." .. f .. " must be canonical")
  end
end)

-- --- replay outcomes ---------------------------------------------------------
case("replay: g5-human-goal demonstrates a HUMAN goal under human control", function()
  local sc = require("tests.replays.g5_human_goal")
  local w = sim.from_scenario(sc)
  local tl = input.timeline(sc.ticks, sc.players, sc.events)
  local shooter = 0
  for t = 1, sc.ticks do
    sim.step(w, tl[t])
    local p = w.players[w.controlled]
    if shooter == 0 and p and p.team == 1 and p.action == balldata.ACTION.SHOOT then
      shooter = w.controlled -- decisive shot taken while under human control
    end
  end
  T.ok(w.match.score[1] >= 1, "human scored")
  T.ok(shooter ~= 0, "a SHOOT was taken by the human-controlled player")
  T.eq(w.match.last_goal.player, shooter, "the scoring player actually took the decisive shot")
  T.eq(w.match.last_goal.team, 1, "goal credited to the human team")
  T.ok(not w.match.last_goal.own, "not an own goal")
  T.eq(w.players[shooter].team, 1, "scorer is a human-team player")
end)
case("replay: g5-ai-goal demonstrates an AI goal vs idle human", function()
  local w = play(require("tests.replays.g5_ai_goal"))
  T.ok(w.match.score[2] >= 1, "AI scored")
  T.eq(w.match.last_goal.team, 2, "goal credited to the AI team")
  T.eq(w.players[w.match.last_goal.player].team, 2, "scorer is an AI (team-2) player")
end)
case("replay: g5-setpieces consumes a throw-in", function()
  local sc = require("tests.replays.g5_setpieces")
  local w = sim.from_scenario(sc)
  local tl = input.timeline(sc.ticks, sc.players, sc.events)
  local saw = false
  for t = 1, sc.ticks do
    sim.step(w, tl[t])
    if w.match.phase == PH.RESTART and w.match.restart == md.RESTART.THROWIN then saw = true end
  end
  T.ok(saw, "throw-in occurred")
end)
case("replay: g5-fullmatch terminates at full time", function()
  local w = play(require("tests.replays.g5_fullmatch"))
  T.eq(w.match.phase, PH.FULLTIME)
end)

-- --- multi-seed soak ---------------------------------------------------------
case("soak: full matches across seeds terminate, no softlock / repeated scoring", function()
  for _, seed in ipairs({ 1, 2, 3, 5, 8 }) do
    local w = new_match(seed)
    local goals = 0
    local goal_entries = 0
    local prev_phase = w.match.phase
    local finished = false
    for _ = 1, 20000 do
      sim.step(w, { 0 })
      local m = w.match
      if m.phase == PH.GOAL and prev_phase ~= PH.GOAL then goal_entries = goal_entries + 1 end
      prev_phase = m.phase
      local total = m.score[1] + m.score[2]
      T.ok(total >= goals, "score never decreases")
      goals = total
      -- bounds sanity (players + ball stay in the playable rectangle)
      for _, p in ipairs(w.players) do
        T.ok(p.x >= sim.X_MIN and p.x <= sim.X_MAX, "player x in bounds")
        T.ok(p.y >= sim.Y_MIN and p.y <= sim.Y_MAX, "player y in bounds")
      end
      if m.phase == PH.FULLTIME then finished = true break end
    end
    T.ok(finished, "seed " .. seed .. " reached full time (no softlock)")
    T.eq(goals, goal_entries, "seed " .. seed .. ": each goal scored exactly once")
    T.ok(w.match.result >= 1 and w.match.result <= 3, "valid result")
  end
end)

return cases

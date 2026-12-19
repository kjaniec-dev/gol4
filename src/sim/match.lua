-- GOL4 deterministic match lifecycle + rules (G5). Pure sim-side state machine:
-- kickoff / play / goal / restart / half-time / full-time, the never-stopping
-- count-up clock + provisional stoppage, goal detection through the actual goal
-- mouth (swept crossing + crossbar height), throw-ins / corners / goal kicks,
-- scoring (incl. own goals, exactly-once), and controlled-player switching.
--
-- No referee / no fouls (DOCUMENTED S7/S8). Rule details the sources leave
-- UNKNOWN are PROVISIONAL (ESTIMATED) and tagged in src/data/match.lua. Render
-- never feeds back; every field here is canonical (src.sim.state).

local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local roster = require("src.data.roster")
local ballmod = require("src.sim.ball")
local movement = require("src.data.movement")
local input = require("src.sim.input")
local profiles = require("src.data.profiles")

local match = {}

local PH = md.PHASE
local RS = md.RESTART

-- Attack direction for a team in the current half (+1 = attacks the right goal).
local function attack_dir(world, team)
  local first = (world.match.half == 1)
  if team == 1 then return first and 1 or -1 end
  return first and -1 or 1
end

local function own_goal_x(world, team)
  return attack_dir(world, team) > 0 and pitch.GOAL_L_X or pitch.GOAL_R_X
end

local function opp_goal_x(world, team)
  return attack_dir(world, team) > 0 and pitch.GOAL_R_X or pitch.GOAL_L_X
end

-- The team that scores when the ball crosses a given goal-line side.
local function scoring_team(world, side)
  -- RIGHT goal is attacked by the team with attack_dir +1.
  local want = (side == 2) and 1 or -1 -- balldata.OUT.RIGHT == 2, LEFT == 1
  return (attack_dir(world, 1) == want) and 1 or 2
end

local function captain_id(team)
  return (team - 1) * 6 + md.CAPTAIN_SLOT
end

local function gk_id(team)
  return (team - 1) * 6 + md.GK_SLOT
end

-- Build the 12 match entities + match state. Called by sim.new when opts.match.
function match.setup(world, opts)
  local t1 = roster.by_id(opts.team1 or "rockets")
  local t2 = roster.by_id(opts.team2 or "hawks")
  assert(t1 and t2, "unknown match team")
  assert(roster.validate(t1) and roster.validate(t2), "invalid match roster")
  world.controllers = opts.controllers or 1
  world.match = {
    phase = PH.KICKOFF, phase_timer = md.KICKOFF_TICKS,
    half = 1, clock = 0,
    score = { 0, 0 }, half_goals = { 0, 0 },
    restart = RS.KICKOFF, restart_team = 1,
    restart_x = fx.from_int(pitch.CENTER_X), restart_y = fx.from_int(pitch.CENTER_Y),
    restart_taker = captain_id(1),
    kick_team = 1,
    -- Original first-half kickoff team (review F-05). NEVER overwritten by
    -- post-goal kickoffs; the second half always kicks off to the opposite team
    -- regardless of goals scored. Canonical (future-affecting).
    first_kick_team = 1,
    last_goal = { team = 0, player = 0, own = false },
    result = 0, pk_hook = false,
    switch_tick = -1000,
    -- G5 rescue: the live pass (receiver id, kick tick, direction bits held at
    -- the kick). Canonical: drives reception runs, reach and control.
    pass_to = 0, pass_tick = -1000, pass_dir = 0,
    -- Slow-arcade spike: tempo profile, control mode, captain command (canonical).
    profile = profiles.CODE[opts.profile or "fast"],
    control_mode = assert(profiles.CONTROL[opts.control or "auto"],
      "unknown control mode: " .. tostring(opts.control)),
    cmd = md.CMD.NONE, cmd_tick = -1000,
    attack = { [1] = 1, [2] = -1 },
    teams = { t1, t2 },
  }
  world.players = {}
  for team, t in ipairs({ t1, t2 }) do
    for slot, def in ipairs(t.players) do
      local id = (team - 1) * 6 + slot
      local is_gk = (slot == md.GK_SLOT)
      world.players[id] = {
        id = id, team = team, slot = slot, role = def.role,
        name = def.name, number = def.number, is_gk = is_gk,
        kit = is_gk and t.gk_kit or t.kit,
        power = def.attributes.power,
        x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0,
        px = 0, py = 0, pz = 0,
        mask = 0, face = 2,
        gait = movement.GAIT_IDLE, state = movement.STATE.IDLE,
        tap_dir = -1, tap_tick = -1000, last_dir_tick = -1000,
        land_timer = 0,
        run_rank = def.attributes.run_type,
        pend_a = -1000, pend_b = -1000,
        action = 0, action_timer = 0,
        -- G5 match/AI/combat state (canonical).
        home_x = 0, home_y = 0, attack_dir = 0,
        ai_mask = 0, ai_tx = 0, ai_ty = 0, ai_decide = -1000,
        ai_rel = 0, ai_hold = 0, ai_action = 0,
        ai_tackle = -1000, ai_gait = movement.GAIT_IDLE, -- F-08 (canonical)
        ai_intent = 0, -- F-08 delta: committed AI action kind (canonical)
        ai_target = 0, -- G5 rescue: forced AI pass receiver (canonical)
        down_timer = 0, getup_timer = 0,
        slide_timer = 0, -- F-07 active human slide window (canonical)
        dive_timer = 0, -- review R1: keeper dive (canonical)
        burst = 0, -- slow-arcade spike: burst ticks spent (canonical)
      }
    end
  end
  world.controlled = captain_id(1)
  match.begin_kickoff(world, 1)
end

-- Place every player at its formation home (own half) and the ball at centre for
-- a kickoff. The kicking team's captain owns the ball. PROVISIONAL placement.
function match.begin_kickoff(world, kick_team)
  local m = world.match
  m.attack[1] = attack_dir(world, 1)
  m.attack[2] = attack_dir(world, 2)
  for _, p in ipairs(world.players) do
    local hx, hy = md.home_pos(m.teams[p.team].formation, p.slot, m.attack[p.team])
    p.home_x, p.home_y = fx.from_int(hx), fx.from_int(hy)
    p.attack_dir = m.attack[p.team]
    p.x, p.y = p.home_x, p.home_y
    p.px, p.py = p.x, p.y
    p.z, p.vz = 0, 0
    p.vx, p.vy = 0, 0
    p.gait = movement.GAIT_IDLE
    p.state = movement.STATE.IDLE
    p.tap_dir, p.tap_tick = -1, -1000
    p.pend_a, p.pend_b = -1000, -1000 -- no stale action intents across kickoff (F-02)
    p.land_timer, p.action_timer, p.action = 0, 0, 0
    p.down_timer, p.getup_timer, p.slide_timer, p.dive_timer = 0, 0, 0, 0
    p.ai_mask, p.ai_rel, p.ai_hold, p.ai_action = 0, 0, 0, 0
    p.ai_tackle, p.ai_gait, p.ai_intent = -1000, movement.GAIT_IDLE, 0 -- F-08: clean AI state
    p.ai_target = 0
    p.burst = 0
    p.face = (p.attack_dir > 0) and 0 or 4
    -- kicking captain starts at the centre with the ball
    if p.id == captain_id(kick_team) then
      p.x, p.y = fx.from_int(pitch.CENTER_X - p.attack_dir * 6), fx.from_int(pitch.CENTER_Y)
      p.px, p.py = p.x, p.y
    end
  end
  local b = world.ball
  b.owner = 0
  ballmod.reset_placement(b)
  b.x, b.y = fx.from_int(pitch.CENTER_X), fx.from_int(pitch.CENTER_Y)
  b.px, b.py = b.x, b.y
  ballmod.give(b, captain_id(kick_team))
  m.phase, m.phase_timer = PH.KICKOFF, md.KICKOFF_TICKS
  m.restart, m.restart_team = RS.KICKOFF, kick_team
  m.kick_team = kick_team
  m.restart_taker = captain_id(kick_team)
  m.pass_to, m.pass_tick, m.pass_dir = 0, -1000, 0
  m.cmd, m.cmd_tick = md.CMD.NONE, -1000
  world.controlled = captain_id(1)
end

-- Nearest eligible field player (review F-01): downed AND getting-up players are
-- incapacitated, so they are never preferred for switching / set-piece takers.
local function nearest_field(world, team, x, y, exclude)
  local best, best_d2 = nil, nil
  for _, p in ipairs(world.players) do
    if p.team == team and not p.is_gk and p.id ~= exclude
        and p.down_timer == 0 and p.getup_timer == 0 then
      local d2 = ballmod.dist2(p.x, p.y, x, y)
      if not best or d2 < best_d2 then best, best_d2 = p, d2 end
    end
  end
  return best, best_d2
end

-- Controlled-player switching (G5 rescue; tuning in src/data/feel.lua).
-- Priority order:
--   1. possession: a team-1 field player with the ball is controlled;
--   2. a live team-1 pass: control is on the receiver (handed over at the kick);
--   3. never mid-action (pending A/B, committed slide) or while your own shot flies;
--   4. a knocked-down controlled player hands over at once;
--   5. otherwise only to a CLEARLY closer teammate, never when you are already
--      close to the ball, and much more reluctantly while you are steering.
-- Captain control mode never switches: the captain stays under human control.
-- Profiles with STRICT_CONTROL never take a steering player away either: while a
-- direction is held only rules 1, 2 and 4 (and the A button) move control.
function match.switch(world)
  if match.is_captain(world) then return end
  local m = world.match
  local tune = world.tune
  local b = world.ball
  local cur = world.players[world.controlled]
  if b.owner ~= 0 then
    local o = world.players[b.owner]
    if o.team == 1 and not o.is_gk then
      if world.controlled ~= o.id then match.set_controlled(world, o.id) end
      return
    end
  end
  if cur and cur.team == 1 and b.owner == cur.id then return end
  if m.pass_to ~= 0 and b.owner == 0 then
    local r = world.players[m.pass_to]
    if r and r.team == 1 and not r.is_gk then
      if world.controlled ~= r.id then match.set_controlled(world, r.id) end
      return
    end
  end
  local down = cur and (cur.down_timer > 0 or cur.getup_timer > 0)
  if not down then
    if cur and (cur.pend_a >= 0 or cur.pend_b >= 0 or cur.slide_timer > 0) then return end
    if b.owner == 0 and b.state == balldata.STATE.FLY and b.last_touch == world.controlled then
      return
    end
    if (world.tick - m.switch_tick) < tune.SWITCH_COOLDOWN then return end
  end
  local dx, dy = movement.dir_from_mask(cur and cur.mask or 0, input)
  local driving = cur and movement.octant(dx, dy) >= 0
  if tune.STRICT_CONTROL and not down then
    -- cur.mask is last tick's input; also read the stick as it is right now
    local ndx, ndy = movement.dir_from_mask(world._ctrl_prev[1], input)
    if driving or movement.octant(ndx, ndy) >= 0 then return end
  end
  local best, best_d2 = nearest_field(world, 1, b.x, b.y, nil)
  if not best or best.id == world.controlled then return end
  if down then
    match.set_controlled(world, best.id)
    return
  end
  local cur_d2 = cur and ballmod.dist2(cur.x, cur.y, b.x, b.y) or math.huge
  if cur_d2 <= ballmod.radius2(tune.SWITCH_KEEP) then return end
  local ratio = driving and tune.SWITCH_DRIVE_RATIO or tune.SWITCH_RATIO
  if b.owner ~= 0 then
    -- Opponent on the ball: keep the defender you are using unless the
    -- carrier has got past them (toward our goal) or they are far out of the
    -- play, and hand over only to a teammate who is goal-side of the carrier.
    local carrier = world.players[b.owner]
    local dir = attack_dir(world, 1)
    local margin = fx.from_int(tune.SWITCH_BEATEN)
    local beaten = (cur.x - carrier.x) * dir > margin
    if not beaten and cur_d2 <= ballmod.radius2(tune.SWITCH_FAR_DEF) then return end
    if (best.x - carrier.x) * dir > fx.from_int(8) then return end
  end
  if best_d2 * ratio < cur_d2 then
    match.set_controlled(world, best.id)
  end
end

-- G5 rescue: manual switch (A on defence out of tackle reach, or A at a loose
-- ball out of kick reach). Moves control to the teammate nearest the ball when
-- that teammate is clearly closer; otherwise the press does nothing.
function match.manual_switch(world)
  local best = match.switch_target(world)
  if best then match.set_controlled(world, best.id) end
end

-- Who a manual switch would go to right now, or nil. Pure (the renderer marks
-- this player, so the switch is never a surprise).
function match.switch_target(world)
  local tune = world.tune
  local b = world.ball
  local cur = world.players[world.controlled]
  if not cur or cur.team ~= 1 then return nil end
  local best, best_d2 = nearest_field(world, 1, b.x, b.y, cur.id)
  if not best then return nil end
  local cur_d2 = ballmod.dist2(cur.x, cur.y, b.x, b.y)
  local gain = tune.MANUAL_SWITCH_GAIN * fx.SCALE
  -- best_d + gain < cur_d  <=>  (best_d + gain)^2 < cur_d^2 (all non-negative)
  local bd = math.floor(math.sqrt(best_d2))
  while bd * bd > best_d2 do bd = bd - 1 end
  while (bd + 1) * (bd + 1) <= best_d2 do bd = bd + 1 end
  if (bd + gain) * (bd + gain) < cur_d2 then return best end
  return nil
end

-- ---------------------------------------------------------------------------
-- Captain mode (slow-arcade spike): the human keeps the captain and talks to
-- the AI teammates with the same two buttons. The AI carries commands out
-- through its normal action path (src/sim/ai.lua), so it gets no extra powers.
function match.is_captain(world)
  return world.match ~= nil and world.match.control_mode == profiles.CONTROL.captain
end

function match.command(world, cmd)
  if not match.is_captain(world) then return end
  world.match.cmd, world.match.cmd_tick = cmd, world.tick
end

-- A pass from the human's team is rolling to somebody other than the human.
function match.own_pass_live(world)
  local to = world.match.pass_to
  return world.ball.owner == 0 and to ~= 0 and to ~= world.controlled
    and world.players[to].team == 1
end

-- The active command, or NONE.
function match.active_command(world)
  return world.match.cmd
end

-- Clear a command once it is carried out, pointless or too old.
function match.expire_command(world)
  local m, b = world.match, world.ball
  if m.cmd == md.CMD.NONE then return end
  local owner = b.owner ~= 0 and world.players[b.owner] or nil
  local done
  if m.cmd == md.CMD.PRESS then
    done = owner ~= nil and owner.team == 1
  else
    done = (owner ~= nil and (owner.team ~= 1 or owner.id == world.controlled))
      or (owner == nil and b.lock_tick > m.cmd_tick) -- a teammate has kicked it
  end
  if done or (world.tick - m.cmd_tick) >= md.CMD_TICKS then
    m.cmd, m.cmd_tick = md.CMD.NONE, -1000
  end
end

function match.set_controlled(world, id)
  -- F-07: human action intents belong to the controller, not the entity. Clear
  -- the outgoing player's pending A/B so a tackle attempt never ghost-fires
  -- from the player we switched away from (verified 1->2->1 control flap).
  local old = world.players[world.controlled]
  if old and old.id ~= id then
    old.pend_a, old.pend_b = -1000, -1000
  end
  world.controlled = id
  world.match.switch_tick = world.tick
  local p = world.players[id]
  -- fresh tap memory so a switch never inherits a stale dash (pause-resume rule)
  p.tap_dir, p.tap_tick = -1, -1000
  p.pend_a, p.pend_b = -1000, -1000
  -- F-08: a handoff never inherits a higher AI gait. The incoming human starts at
  -- walk (or idle) and earns dash/hustle through the G3 double-tap, so sprint
  -- activation is responsive and fair across control switches (no free dash leak
  -- from the AI's previous role). Clear the AI release-tick state too.
  if p.gait > movement.GAIT_WALK then p.gait = movement.GAIT_WALK end
  p.ai_rel = 0
  -- Responsive held movement across a handoff (review F-02): if a direction is
  -- held on the physical controller right now, seed walk so the newly controlled
  -- player moves immediately instead of sitting idle. Button edges read physical
  -- controller history (sim.step), so a held A/B never fabricates a pass/shot;
  -- fresh tap memory means no artificial dash/hustle either.
  local cm = world._ctrl_prev[1] or 0
  local dx, dy = movement.dir_from_mask(cm, input)
  if movement.octant(dx, dy) >= 0 and p.gait == movement.GAIT_IDLE then
    p.gait = movement.GAIT_WALK
  end
end

-- Award a goal exactly once. scoring_team computed from the crossed side; own
-- goal flagged when the last toucher is on the conceding side.
local function award_goal(world, side, toucher)
  local m = world.match
  local team = scoring_team(world, side)
  m.score[team] = m.score[team] + 1
  m.half_goals[1] = m.half_goals[1] + 1 -- half goal count (stoppage)
  local own = false
  if toucher and toucher ~= 0 then
    own = (world.players[toucher].team ~= team)
  end
  m.last_goal = { team = team, player = toucher or 0, own = own }
  m.phase, m.phase_timer = PH.GOAL, md.GOAL_TICKS
  m.restart_team = (team == 1) and 2 or 1 -- conceding team kicks off
  world.ball.owner = 0
end

-- Place a set piece (throw-in / corner / goal kick). PROVISIONAL placement.
local function place_restart(world, kind, team, x, y, taker)
  local m = world.match
  m.phase, m.phase_timer = PH.RESTART, md.RESTART_TICKS
  m.restart, m.restart_team = kind, team
  m.restart_x, m.restart_y = x, y
  m.restart_taker = taker
  local b = world.ball
  b.owner = 0
  ballmod.reset_placement(b)
  b.x, b.y = x, y
  b.px, b.py = x, y
  local tk = world.players[taker]
  tk.x, tk.y = x, y
  tk.px, tk.py = x, y
  tk.vx, tk.vy, tk.vz, tk.z = 0, 0, 0, 0
  tk.down_timer, tk.getup_timer = 0, 0
  -- Reset stale restart/action state on placement (review F-02/F-05): the taker
  -- starts clean, and no player carries a pending intent across the boundary.
  tk.gait, tk.state = movement.GAIT_IDLE, movement.STATE.IDLE
  tk.tap_dir, tk.tap_tick = -1, -1000
  tk.pend_a, tk.pend_b = -1000, -1000
  tk.action, tk.action_timer = 0, 0
  for _, p in ipairs(world.players) do
    p.pend_a, p.pend_b = -1000, -1000
    p.slide_timer = 0 -- F-07: no committed slide survives a set-piece placement
    p.dive_timer = 0
    p.ai_tackle, p.ai_gait, p.ai_intent = -1000, movement.GAIT_IDLE, 0 -- F-08: clean AI state
    p.ai_target = 0
  end
  m.pass_to, m.pass_tick, m.pass_dir = 0, -1000, 0
  m.cmd, m.cmd_tick = md.CMD.NONE, -1000
  ballmod.give(b, taker)
end

-- Consume the pending boundary event exactly once and resolve the restart.
local function resolve_out(world)
  local b = world.ball
  local ev = ballmod.consume_out(b)
  if not ev then return end
  local line = ballmod.consume_line(b)
  local toucher = ev.player
  local touch_team = (toucher ~= 0) and world.players[toucher].team or 0
  if ev.side == 3 or ev.side == 4 then -- FAR / NEAR touchline -> throw-in
    local team = (touch_team == 1) and 2 or 1
    if touch_team == 0 then team = 1 end
    local taker = nearest_field(world, team, ev.x, ev.y, nil)
    local tid = taker and taker.id or captain_id(team)
    local y = fx.clamp(ev.y, fx.from_int(pitch.PLAY_Y0), fx.from_int(pitch.PLAY_Y1))
    place_restart(world, RS.THROWIN, team, ev.x, y, tid)
    return
  end
  -- Goal-line side (LEFT/RIGHT). Use the swept crossing y/z for mouth/bar test.
  local ly = line and line.y or ev.y
  local lz = line and line.z or ev.z
  local in_mouth = ly >= fx.from_int(md.MOUTH_Y0) and ly <= fx.from_int(md.MOUTH_Y1)
  local under_bar = lz <= md.CROSSBAR_Z
  if in_mouth and under_bar then
    award_goal(world, ev.side, toucher)
    return
  end
  -- Outside the mouth / over the bar: corner (defender touched last) or goal kick.
  local side = ev.side
  local defending = scoring_team(world, side) -- team that would be scored on
  defending = (defending == 1) and 2 or 1     -- the defending side
  local attacking = (defending == 1) and 2 or 1
  if touch_team == defending then
    -- corner for the attacking team, at the nearer corner
    local corner_y = (ly < fx.from_int(pitch.CENTER_Y)) and pitch.PLAY_Y0 or pitch.PLAY_Y1
    local cx = (side == 2) and pitch.GOAL_R_X or pitch.GOAL_L_X
    local taker = nearest_field(world, attacking, fx.from_int(cx), fx.from_int(corner_y), nil)
    place_restart(world, RS.CORNER, attacking, fx.from_int(cx), fx.from_int(corner_y),
      taker and taker.id or captain_id(attacking))
  else
    -- goal kick for the defending team, taken by the keeper
    local gx = own_goal_x(world, defending)
    local taker = gk_id(defending)
    place_restart(world, RS.GOALKICK, defending,
      fx.from_int(gx + attack_dir(world, defending) * 20), fx.from_int(pitch.CENTER_Y), taker)
  end
end

-- End of a half / match.
local function end_half(world)
  local m = world.match
  if m.half == 1 then
    m.phase, m.phase_timer = PH.HALFTIME, md.HALFTIME_TICKS
  else
    m.phase = PH.FULLTIME
    m.phase_timer = md.FULLTIME_TICKS
    if m.score[1] > m.score[2] then m.result = 1
    elseif m.score[2] > m.score[1] then m.result = 2
    else m.result = 3 end
    m.pk_hook = (m.result == 3) -- league tie -> PK overtime hook (G16)
  end
end

-- Re-baseline held movement when a non-live phase becomes live (review F-02).
-- A direction held through kickoff / restart / half-time must walk on the first
-- live tick instead of being consumed as a stale edge while play was suspended.
-- Same rule as pause-resume: fresh tap memory, clear pending intents, seed walk.
function match.rebaseline_held(world)
  for _, p in ipairs(world.players) do
    p.tap_dir, p.tap_tick = -1, -1000
    p.pend_a, p.pend_b = -1000, -1000
    local dx, dy = movement.dir_from_mask(p.mask, input)
    if movement.octant(dx, dy) >= 0 and p.gait == movement.GAIT_IDLE then
      p.gait = movement.GAIT_WALK
    end
  end
end

-- Advance the match state machine one tick (called after ball physics/pickup).
function match.tick(world)
  local m = world.match
  -- Clock runs through every in-half phase (never stops; DOCUMENTED S7/S8).
  if m.phase ~= PH.HALFTIME and m.phase ~= PH.FULLTIME then
    m.clock = m.clock + 1
  end
  if m.phase_timer > 0 then m.phase_timer = m.phase_timer - 1 end

  if m.phase == PH.PLAY then
    resolve_out(world)
    -- half ends only on a live-play tick once time + stoppage has elapsed
    local limit = md.HALF_TICKS + md.stoppage_ticks(m.half_goals[1])
    if m.clock >= limit then end_half(world) end
  elseif m.phase == PH.KICKOFF or m.phase == PH.RESTART then
    if m.phase_timer == 0 then
      m.phase = PH.PLAY
      match.rebaseline_held(world) -- held direction works once play resumes (F-02)
      -- F-08: the kickoff / set-piece taker gets the acquisition grace when live
      -- play begins, so surrounding AI cannot instantly tackle the restart.
      world.ball.settle = world.tick
    end
  elseif m.phase == PH.GOAL then
    if m.phase_timer == 0 then match.begin_kickoff(world, m.restart_team) end
  elseif m.phase == PH.HALFTIME then
    if m.phase_timer == 0 then
      m.half = 2
      m.clock = 0
      m.half_goals = { 0, 0 }
      -- second half: the OTHER team kicks off (opposite the original first-half
      -- kickoff team, regardless of goals scored — review F-05), sides switch
      match.begin_kickoff(world, (m.first_kick_team == 1) and 2 or 1)
    end
  end
  -- FULLTIME holds until rematch (sim.reset / scene restart).
end

-- Exposed helpers for AI / tests.
match.attack_dir = attack_dir
match.opp_goal_x = opp_goal_x
match.own_goal_x = own_goal_x
match.captain_id = captain_id
match.gk_id = gk_id
match.nearest_field = nearest_field

return match

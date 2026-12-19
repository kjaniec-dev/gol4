#!/usr/bin/env luajit
-- G5 gameplay-rescue probe (headless, deterministic). Measurement tooling only:
-- the sim never requires tools/. Runs IDENTICALLY on the baseline (5060a37) and
-- the rescue candidate: it reads only fields both builds share and drives the
-- match purely through physical controller masks, like a person would.
--
-- The "intentional player" policy below is deliberately simple and readable. It
-- is NOT a claim about human enjoyment -- it measures whether the game turns a
-- clear player intention (pass to THAT teammate, shoot, dribble away after a
-- steal) into the matching on-pitch result.
--
-- Usage: luajit tools/rescue_probe.lua [seeds...]   (default seeds 1..8)
--        GOL4_ROOT=<path to a checkout> luajit tools/rescue_probe.lua
-- (GOL4_ROOT lets the same probe file measure a baseline worktree.)
local root = os.getenv("GOL4_ROOT")
if root then
  package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path
else
  package.path = "./?.lua;./?/init.lua;" .. package.path
end

local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local md = require("src.data.match")
local pitch = require("src.data.pitch")
local balldata = require("src.data.ball")
local P = require("tools.lib.pilot")
local pilot, new_pilot, dist, speed, px = P.pilot, P.new_pilot, P.dist, P.speed, P.px
local field, opp_goal_x, dir_names, A = P.field, P.opp_goal_x, P.dir_names, P.A
local S = fx.SCALE

local seeds = {}
for _, a in ipairs(arg or {}) do seeds[#seeds + 1] = tonumber(a) end
if #seeds == 0 then seeds = { 1, 2, 3, 4, 5, 6, 7, 8 } end

-- ---------------------------------------------------------------------------
local function new_stats()
  return {
    ticks = 0, live = 0,
    passes = 0, pass_intended = 0, pass_teammate = 0, pass_intercepted = 0,
    pass_out = 0, pass_aligned = 0, pass_recv_ticks = {},
    recv_then_shot = 0, recv_then_goal = 0,
    shots = { 0, 0 }, goals = { 0, 0 }, shot_goals = { 0, 0 }, saves = { 0, 0 },
    steals = 0, steal_sprint_ticks = {}, steal_keep120 = 0, steal_progress = {},
    losses = 0, regain_ticks = {}, counter_shots = 0,
    switches = 0, switch_while_driving = 0, switch_flap = 0,
    near_teammate = { 0, 0 }, near_n = { 0, 0 }, crowd = 0, crowd5 = 0,
    gk_holds = {}, mouth_jam = 0,
    tackles_human = 0, tackle_hits = 0, why = {},
    shot_b = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 } }, goal_b = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 } },
  }
end

local function run_match(seed, st, max_ticks)
  local w = sim.new({ match = true, seed = seed })
  local ap = new_pilot()
  local prev_owner, prev_ctrl2, ctrl_tick = w.ball.owner, 0, -1000
  local pass = nil       -- pending human pass { tick, target, kicker }
  local recv = nil       -- intended reception { tick } -> look for a shot
  local steal = nil      -- { tick, x0, sprint, gdir }
  local lost_tick = nil  -- team 1 lost the ball at
  local regain = nil     -- { tick } window for a counter shot
  local shot = nil       -- { team, tick }
  local gk_start = nil
  local last_score = { 0, 0 }
  for _ = 1, max_ticks do
    local mask, ev = pilot(ap, w)
    local held_dir = (mask % 16) ~= 0
    local ctrl_before = w.controlled
    sim.step(w, { mask })
    st.ticks = st.ticks + 1
    local b = w.ball
    local live = (w.match.phase == md.PHASE.PLAY)
    if live then st.live = st.live + 1 end

    if ev and ev.kind == "pass" then
      pass = { tick = w.tick, target = ev.target, kicker = ctrl_before, dx = ev.dx, dy = ev.dy, seen = false }
    elseif ev and ev.kind == "tackle" then
      st.tackles_human = st.tackles_human + 1
    end

    -- pass kick detection: the kicker released the ball within the combo window
    if pass and not pass.seen and b.owner == 0 and b.last_touch == pass.kicker then
      pass.seen = true
      st.passes = st.passes + 1
      -- direction alignment: ball velocity vs. the intended teammate vector
      local vx, vy = b.vx, b.vy
      local dot = vx * pass.dx + vy * pass.dy
      local n1 = math.sqrt(vx * vx + vy * vy) * math.sqrt(pass.dx * pass.dx + pass.dy * pass.dy)
      if n1 > 0 and dot / n1 >= math.cos(math.rad(20)) then st.pass_aligned = st.pass_aligned + 1 end
    elseif pass and not pass.seen and (w.tick - pass.tick) > 8 then
      pass = nil -- the press did not produce a kick
    end

    -- switching quality
    if w.controlled ~= ctrl_before then
      st.switches = st.switches + 1
      local why
      if b.owner == w.controlled then why = "possession"
      elseif w.match.pass_to and w.match.pass_to == w.controlled then why = "pass"
      elseif w.players[ctrl_before].down_timer > 0 then why = "down"
      elseif b.owner ~= 0 then why = "auto_opp"
      else why = "auto_loose" end
      st.why[why] = (st.why[why] or 0) + 1
      if held_dir and b.owner ~= w.controlled then st.switch_while_driving = st.switch_while_driving + 1 end
      if w.controlled == prev_ctrl2 and (w.tick - ctrl_tick) <= 45 then st.switch_flap = st.switch_flap + 1 end
      prev_ctrl2, ctrl_tick = ctrl_before, w.tick
    end

    -- possession transitions
    local owner = b.owner
    if owner ~= prev_owner then
      local nt = owner ~= 0 and w.players[owner].team or 0
      local pt = prev_owner ~= 0 and w.players[prev_owner].team or 0
      -- shot attribution (kick with a SHOOT pose)
      if prev_owner ~= 0 and owner == 0 and w.players[prev_owner].action == balldata.ACTION.SHOOT then
        local sh = w.players[prev_owner]
        local sgx = opp_goal_x(w, pt)
        local sd = dist(sh.x, sh.y, sgx * S, pitch.CENTER_Y * S)
        local bucket = sd < 60 and 1 or sd < 100 and 2 or sd < 150 and 3 or 4
        shot = { team = pt, tick = w.tick, bucket = bucket }
        st.shot_b[pt][bucket] = st.shot_b[pt][bucket] + 1
        st.shots[pt] = st.shots[pt] + 1
        if recv and pt == 1 and (w.tick - recv.tick) <= 180 then
          st.recv_then_shot = st.recv_then_shot + 1
          recv.shot_tick = w.tick
        end
        if regain and pt == 1 and (w.tick - regain.tick) <= 300 then
          st.counter_shots = st.counter_shots + 1
          regain = nil
        end
      end
      if owner ~= 0 then
        -- pass resolution
        if pass and pass.seen and (w.tick - pass.tick) <= 150 then
          if owner == pass.target then
            st.pass_intended = st.pass_intended + 1
            st.pass_teammate = st.pass_teammate + 1
            st.pass_recv_ticks[#st.pass_recv_ticks + 1] = w.tick - pass.tick
            recv = { tick = w.tick }
          elseif nt == 1 and owner ~= pass.kicker then
            st.pass_teammate = st.pass_teammate + 1
          elseif nt == 2 then
            st.pass_intercepted = st.pass_intercepted + 1
          end
          pass = nil
        end
        -- saves: keeper gains possession shortly after an opponent shot
        if shot and w.players[owner].is_gk and nt ~= shot.team and (w.tick - shot.tick) <= 90 then
          st.saves[shot.team] = st.saves[shot.team] + 1
          shot = nil
        end
        -- human steals -> attack
        if nt == 1 and pt == 2 then
          st.steals = st.steals + 1
          local _, gdir = opp_goal_x(w, 1)
          steal = { tick = w.tick, x0 = w.players[owner].x, gdir = gdir, sprint = nil, owner = owner }
        end
        if nt == 1 and lost_tick then
          st.regain_ticks[#st.regain_ticks + 1] = w.tick - lost_tick
          lost_tick = nil
          regain = { tick = w.tick }
        end
        if nt == 2 and pt == 1 then
          st.losses = st.losses + 1
          lost_tick = w.tick
          if steal and (w.tick - steal.tick) < 120 then
            st.steal_progress[#st.steal_progress + 1] =
              (w.players[prev_owner].x - steal.x0) / S * steal.gdir
            steal = nil
          end
        end
        if w.players[owner].is_gk then gk_start = w.tick end
      else
        if prev_owner ~= 0 and w.players[prev_owner].is_gk and gk_start then
          st.gk_holds[#st.gk_holds + 1] = w.tick - gk_start
          gk_start = nil
        end
      end
      prev_owner = owner
    end
    if pass and pass.seen and owner == 0 and (w.tick - pass.tick) > 150 then pass = nil end
    if pass and pass.seen and not live then st.pass_out = st.pass_out + 1; pass = nil end

    -- steal follow-up: sprint latency + keep-120
    if steal then
      local h = w.players[steal.owner]
      if not steal.sprint and speed(h) >= 1.3 then
        steal.sprint = w.tick - steal.tick
        st.steal_sprint_ticks[#st.steal_sprint_ticks + 1] = steal.sprint
      end
      if (w.tick - steal.tick) == 120 then
        local own_team = b.owner ~= 0 and w.players[b.owner].team == 1
        local kicked = b.owner == 0 and b.last_touch ~= 0 and w.players[b.last_touch].team == 1
        if own_team or kicked then st.steal_keep120 = st.steal_keep120 + 1 end
        local carrier = (b.owner ~= 0 and w.players[b.owner].team == 1) and w.players[b.owner] or h
        st.steal_progress[#st.steal_progress + 1] = (carrier.x - steal.x0) / S * steal.gdir
        steal = nil
      end
    end

    -- goals
    for t = 1, 2 do
      if w.match.score[t] > last_score[t] then
        st.goals[t] = st.goals[t] + 1
        if shot and shot.team == t then
          st.shot_goals[t] = st.shot_goals[t] + 1
          st.goal_b[t][shot.bucket] = st.goal_b[t][shot.bucket] + 1
        end
        if recv and recv.shot_tick and t == 1 then st.recv_then_goal = st.recv_then_goal + 1 end
        last_score[t] = w.match.score[t]
        shot, recv = nil, nil
      end
    end

    -- spacing / crowding (live, ball not held by a keeper)
    if live then
      for t = 1, 2 do
        local f = field(w, t)
        local sum = 0
        for _, q in ipairs(f) do
          local nd = 1e9
          for _, r in ipairs(f) do
            if r.id ~= q.id then nd = math.min(nd, dist(q.x, q.y, r.x, r.y)) end
          end
          sum = sum + nd
        end
        st.near_teammate[t] = st.near_teammate[t] + sum / #f
        st.near_n[t] = st.near_n[t] + 1
      end
      local crowd = 0
      for _, q in ipairs(w.players) do
        if not q.is_gk and dist(q.x, q.y, b.x, b.y) <= 40 then crowd = crowd + 1 end
      end
      st.crowd = st.crowd + crowd
      if crowd >= 5 then st.crowd5 = st.crowd5 + 1 end
      local bxp = px(b.x)
      local jam = false
      if b.owner == 0 and speed(b) < 1.0 and (bxp < pitch.GOAL_L_X + 50 or bxp > pitch.GOAL_R_X - 50) then
        local n = 0
        for _, q in ipairs(w.players) do
          if dist(q.x, q.y, b.x, b.y) <= 50 then n = n + 1 end
        end
        jam = n >= 5
      end
      if jam then
        st.jam_run = (st.jam_run or 0) + 1
      else
        if (st.jam_run or 0) >= 30 then
          st.mouth_jam = st.mouth_jam + st.jam_run
          st.jam_eps = (st.jam_eps or 0) + 1
        end
        st.jam_run = 0
      end
    end

    if w.match.phase == md.PHASE.FULLTIME then break end
  end
  return w
end

local function mean(t)
  if #t == 0 then return 0 end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  return s / #t
end
local function median(t)
  if #t == 0 then return 0 end
  local c = {}
  for i, v in ipairs(t) do c[i] = v end
  table.sort(c)
  return c[math.floor((#c + 1) / 2)]
end
local function pct(n, d) return d == 0 and "  n/a" or string.format("%5.1f%%", 100 * n / d) end


-- ---------------------------------------------------------------------------
-- Directional-intent test: from live situations where the human owns the ball,
-- fork the world and, for EACH field teammate, hold the direction toward that
-- teammate and press A. Did that teammate (any teammate / an opponent) get it?
local function deepcopy(o, seen)
  if type(o) ~= "table" then return o end
  seen = seen or {}
  if seen[o] then return seen[o] end
  local c = {}
  seen[o] = c
  for k, v in pairs(o) do c[deepcopy(k, seen)] = deepcopy(v, seen) end
  return c
end

local function intent_trial(w0, target_id)
  local w = deepcopy(w0)
  local p = w.players[w.controlled]
  local q = w.players[target_id]
  local names = dir_names(p, q.x, q.y)
  if #names == 0 then return "none" end
  local m = input.mask(names)
  local kicker = p.id
  sim.step(w, { m + A })
  for _ = 1, 4 do sim.step(w, { m }) end
  for _ = 1, 140 do
    sim.step(w, { 0 })
    local b = w.ball
    if b.owner ~= 0 and b.owner ~= kicker then
      if b.owner == target_id then return "intended" end
      return (w.players[b.owner].team == 1) and "other" or "opponent"
    end
    if w.match.phase ~= md.PHASE.PLAY then return "out" end
  end
  return "loose"
end

local function intent_test(seed_list)
  local r = { trials = 0, intended = 0, other = 0, opponent = 0, out = 0, loose = 0, none = 0 }
  for _, seed in ipairs(seed_list) do
    local w = sim.new({ match = true, seed = seed })
    local ap = new_pilot()
    local next_t = 300
    for _ = 1, 9000 do
      local mask = pilot(ap, w)
      sim.step(w, { mask })
      local b = w.ball
      if w.tick >= next_t and w.match.phase == md.PHASE.PLAY and b.owner == w.controlled
          and w.players[w.controlled].action_timer == 0 and w.players[w.controlled].pend_a < 0 then
        local p = w.players[w.controlled]
        for _, q in ipairs(field(w, 1)) do
          local d = dist(q.x, q.y, p.x, p.y)
          if q.id ~= p.id and d >= 30 and d <= 140 then
            local res = intent_trial(w, q.id)
            r.trials = r.trials + 1
            r[res] = r[res] + 1
          end
        end
        next_t = w.tick + 240
      end
      if w.match.phase == md.PHASE.FULLTIME then break end
    end
  end
  return r
end

local st = new_stats()
local per = {}
for _, seed in ipairs(seeds) do
  local w = run_match(seed, st, 20000)
  per[#per + 1] = string.format("seed %d: %d-%d (tick %d, phase %s)", seed,
    w.match.score[1], w.match.score[2], w.tick, md.PHASE_NAMES[w.match.phase])
end

print("=== GOL4 rescue probe (" .. (root or ".") .. ") seeds " .. table.concat(seeds, ",") .. " ===")
for _, l in ipairs(per) do print(l) end
local mins = st.live / 3600
print(string.format("\nlive minutes: %.1f", mins))
print("\n-- Passing (intentional player: direction held toward a chosen OPEN teammate) --")
print(string.format("passes kicked            %d (%.1f / live min)", st.passes, st.passes / mins))
print(string.format("ball left toward intended teammate (<=20 deg)   %s", pct(st.pass_aligned, st.passes)))
print(string.format("received by INTENDED teammate                   %s", pct(st.pass_intended, st.passes)))
print(string.format("received by any teammate                        %s", pct(st.pass_teammate, st.passes)))
print(string.format("intercepted by opponent                         %s", pct(st.pass_intercepted, st.passes)))
print(string.format("median ticks to intended reception              %d", median(st.pass_recv_ticks)))
print(string.format("intended reception -> shot within 3 s           %s", pct(st.recv_then_shot, st.pass_intended)))
print(string.format("  ... -> goal                                   %d", st.recv_then_goal))
print("\n-- Shooting / scoring --")
print(string.format("team1 shots %d, goals %d (from shots %d), saved by GK %d  -> conversion %s",
  st.shots[1], st.goals[1], st.shot_goals[1], st.saves[1], pct(st.shot_goals[1], st.shots[1])))
print(string.format("team2 shots %d, goals %d (from shots %d), saved by GK %d  -> conversion %s",
  st.shots[2], st.goals[2], st.shot_goals[2], st.saves[2], pct(st.shot_goals[2], st.shots[2])))
for t = 1, 2 do
  print(string.format("team%d shots by distance <60/60-100/100-150/150+: %d/%d/%d/%d  goals %d/%d/%d/%d", t,
    st.shot_b[t][1], st.shot_b[t][2], st.shot_b[t][3], st.shot_b[t][4],
    st.goal_b[t][1], st.goal_b[t][2], st.goal_b[t][3], st.goal_b[t][4]))
end
print("\n-- Steal -> acceleration -> dribble -> attack --")
print(string.format("human steals %d (tackle presses %d)", st.steals, st.tackles_human))
print(string.format("median ticks steal -> >=1.3 px/tick             %d", median(st.steal_sprint_ticks)))
print(string.format("team still has it / kicked it 2 s after steal   %s", pct(st.steal_keep120, st.steals)))
print(string.format("mean progress toward goal in 2 s (px)           %.1f", mean(st.steal_progress)))
print("\n-- Defensive recovery / counterattack --")
print(string.format("losses %d, median regain ticks %d, counter shots (<=5 s of regain) %d",
  st.losses, median(st.regain_ticks), st.counter_shots))
print("\n-- Switching --")
print(string.format("switches %.1f / live min; while driving (not to ball owner) %s; flaps (A->B->A <=45t) %s",
  st.switches / mins, pct(st.switch_while_driving, st.switches), pct(st.switch_flap, st.switches)))
print(string.format("switch reasons: possession %d, pass %d, down %d, auto(opponent ball) %d, auto(loose) %d",
  st.why.possession or 0, st.why.pass or 0, st.why.down or 0, st.why.auto_opp or 0, st.why.auto_loose or 0))
print("\n-- AI spacing / pressure --")
print(string.format("mean nearest-teammate distance: team1 %.1f px, team2 %.1f px",
  st.near_teammate[1] / math.max(1, st.near_n[1]), st.near_teammate[2] / math.max(1, st.near_n[2])))
print(string.format("mean field players within 40 px of ball %.2f; ticks with >=5 crowding %s",
  st.crowd / math.max(1, st.live), pct(st.crowd5, st.live)))
print("\n-- Goalkeeper / goal mouth --")
local hold_max = 0
for _, v in ipairs(st.gk_holds) do hold_max = math.max(hold_max, v) end
print(string.format("keeper holds %d, mean %.1f ticks, max %d", #st.gk_holds, mean(st.gk_holds), hold_max))
print(string.format("goal-mouth scrambles >=30 ticks (slow loose ball, >=5 within 50px): %d episodes, %d ticks",
  st.jam_eps or 0, st.mouth_jam))

local it = intent_test(seeds)
print("\n-- Directional intent: hold toward EACH teammate (30-140 px) + A, forked worlds --")
print(string.format("trials %d: intended %s | other teammate %s | opponent %s | out %s | loose %s",
  it.trials, pct(it.intended, it.trials), pct(it.other, it.trials), pct(it.opponent, it.trials),
  pct(it.out, it.trials), pct(it.loose + it.none, it.trials)))

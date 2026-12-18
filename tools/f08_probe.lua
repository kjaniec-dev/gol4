#!/usr/bin/env luajit
-- G5 F-08 / F-08B playability probe (headless, deterministic).
-- Reproducible input policies + identical seeds so baseline and candidate can be
-- compared exactly. Measurement tooling only -- the sim never requires tools.
--
-- Parts:
--   1. AI gait / pace census (idle human): per-team gait distribution, mean speed,
--      dash-or-faster fraction, sprint engagement. Measures "opponents sprint
--      constantly" and whether AI_CHASE_RADIUS is enforced.
--   2. Active-human playability (a deterministic "reasonable human" autopilot):
--      possession spells, immediate re-steals, A/B button press EDGES (not held
--      frames), tackle frequency, successful pass sequences, attack-building
--      opportunities, sprint activation latency across control handoffs.
--   3. F-08B goal-mouth: goalkeeper hold duration (real ticks), AI tackle attempts
--      against immune keepers, attacker knockdowns, loose-ball recovery latency,
--      and a per-tick diagnostic trace of one representative congestion episode.
--
-- Usage: luajit tools/f08_probe.lua [seeds...]   (default seeds 1..6)
package.path = "./?.lua;./?/init.lua;" .. package.path

local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local md = require("src.data.match")
local ballmod = require("src.sim.ball")
local movement = require("src.data.movement")
local matchmod = require("src.sim.match")
local pitch = require("src.data.pitch")

local A, B = input.BIT.a, input.BIT.b
local seeds = {}
for _, a in ipairs(arg or {}) do seeds[#seeds + 1] = tonumber(a) end
if #seeds == 0 then seeds = { 1, 2, 3, 4, 5, 6 } end

local function live_match(seed)
  local w = sim.new({ match = true, seed = seed })
  for _ = 1, md.KICKOFF_TICKS + 1 do sim.step(w, { 0 }) end
  return w
end

local function dist_px(ax, ay, bx, by)
  return math.sqrt(ballmod.dist2(ax, ay, bx, by)) / fx.SCALE
end

local function speed_px(p)
  return math.sqrt(p.vx * p.vx + p.vy * p.vy) / fx.SCALE
end

local function dir_mask_toward(p, tx, ty)
  local names = {}
  if tx > p.x + fx.from_int(2) then names[#names + 1] = "right"
  elseif tx < p.x - fx.from_int(2) then names[#names + 1] = "left" end
  if ty > p.y + fx.from_int(2) then names[#names + 1] = "down"
  elseif ty < p.y - fx.from_int(2) then names[#names + 1] = "up" end
  return input.mask(names)
end

-- ---------------------------------------------------------------------------
-- Part 1: AI gait census with an idle human (mask 0). Pure AI behavior.
local function gait_census(seed, ticks)
  local w = live_match(seed)
  local gait_ticks = { [1] = { 0, 0, 0, 0 }, [2] = { 0, 0, 0, 0 } } -- idle/walk/dash/hustle
  local speed_sum = { [1] = 0, [2] = 0 }
  local samples = { [1] = 0, [2] = 0 }
  local human_gait = { 0, 0, 0, 0 }
  local chase_far = 0 -- AI chaser ticks engaging from beyond AI_CHASE_RADIUS
  for _ = 1, ticks do
    sim.step(w, { 0 })
    if w.match.phase == md.PHASE.PLAY then
      local b = w.ball
      for _, p in ipairs(w.players) do
        if p.id ~= w.controlled and p.down_timer == 0 and p.getup_timer == 0 then
          local g = p.gait
          gait_ticks[p.team][g + 1] = gait_ticks[p.team][g + 1] + 1
          speed_sum[p.team] = speed_sum[p.team] + speed_px(p)
          samples[p.team] = samples[p.team] + 1
          -- is this AI the active chaser, and how far is it from the ball?
          if b.owner == 0 or (b.owner ~= 0 and w.players[b.owner].team ~= p.team) then
            local tx, ty = b.x, b.y
            if b.owner ~= 0 then tx, ty = w.players[b.owner].x, w.players[b.owner].y end
            local chaser = matchmod.nearest_field(w, p.team, tx, ty, nil)
            if chaser and chaser.id == p.id and g >= movement.GAIT_DASH then
              if dist_px(p.x, p.y, tx, ty) > md.AI_CHASE_RADIUS then chase_far = chase_far + 1 end
            end
          end
        end
      end
      local h = w.players[w.controlled]
      human_gait[h.gait + 1] = human_gait[h.gait + 1] + 1
    end
  end
  return {
    gait = gait_ticks, speed_sum = speed_sum, samples = samples,
    human_gait = human_gait, chase_far = chase_far,
  }
end

-- ---------------------------------------------------------------------------
-- Part 2: active-human autopilot. A deterministic, stateful "reasonable human":
-- chase/steal when the opponent has the ball, dribble/pass/shoot when it owns it.
-- Reads ONLY baseline fields so it runs identically on baseline and candidate.
local function new_autopilot()
  return { last_dir = -1, tap_phase = 0, press_cd = 0, want_gait = movement.GAIT_DASH }
end

local function autopilot_mask(ap, w)
  local p = w.players[w.controlled]
  local b = w.ball
  local m = 0
  if ap.press_cd > 0 then ap.press_cd = ap.press_cd - 1 end
  local opp_team = (p.team == 1) and 2 or 1
  local gx = fx.from_int(matchmod.opp_goal_x(w, p.team))
  local gy = fx.from_int(pitch.CENTER_Y)

  local tx, ty, mode
  if b.owner == p.id then
    mode = "attack"
    tx, ty = gx, gy
    ap.want_gait = movement.GAIT_DASH
    local opp, od2 = matchmod.nearest_field(w, opp_team, p.x, p.y, nil)
    local d2goal = ballmod.dist2(p.x, p.y, gx, gy)
    if d2goal <= ballmod.radius2(md.AI_SHOOT_RANGE) and ap.press_cd == 0 and p.action_timer == 0 then
      m = m + B; ap.press_cd = 20
    elseif opp and od2 <= ballmod.radius2(md.AI_PASS_PRESSURE) and ap.press_cd == 0 and p.action_timer == 0 then
      m = m + A; ap.press_cd = 16
    end
  elseif b.owner ~= 0 and w.players[b.owner].team == p.team then
    mode = "support"
    -- move into a support lane ahead of the carrier toward the opponent goal
    local carrier = w.players[b.owner]
    tx = carrier.x + p.attack_dir * fx.from_int(40)
    ty = carrier.y + ((p.home_y > carrier.y) and fx.from_int(28) or fx.from_int(-28))
    ap.want_gait = movement.GAIT_WALK
  else
    mode = "chase"
    if b.owner ~= 0 then tx, ty = w.players[b.owner].x, w.players[b.owner].y
    else tx, ty = b.x, b.y end
    ap.want_gait = movement.GAIT_HUSTLE
    if b.owner ~= 0 and w.players[b.owner].team == opp_team and ap.press_cd == 0 and p.action_timer == 0 then
      local d = dist_px(b.x, b.y, p.x, p.y)
      local dc = dist_px(w.players[b.owner].x, w.players[b.owner].y, p.x, p.y)
      if d <= md.SLIDE_TRIGGER or dc <= md.SLIDE_TRIGGER then
        m = m + A; ap.press_cd = 14
      end
    end
  end

  -- movement with double-tap escalation toward the desired gait
  local dir = dir_mask_toward(p, tx, ty)
  if dir ~= 0 then
    if dir ~= ap.last_dir then ap.tap_phase = 0 end
    ap.last_dir = dir
    local mv = dir
    if p.gait < ap.want_gait then
      if ap.tap_phase == 0 then mv = 0; ap.tap_phase = 1 else ap.tap_phase = 0 end
    end
    m = m + mv
  else
    ap.last_dir = -1
  end
  return m, mode
end

local function active_play(seed, ticks)
  local w = live_match(seed)
  local ap = new_autopilot()
  local prev_mask, prev_owner, prev_controlled = {}, w.ball.owner, w.controlled
  for _, p in ipairs(w.players) do prev_mask[p.id] = 0 end

  local r = {
    a_edges_ai = 0, b_edges_ai = 0, a_edges_human = 0, b_edges_human = 0,
    ai_tackle_attempts = 0, ai_steals = 0, human_steals = 0,
    poss = { [1] = {}, [2] = {} }, -- spell lengths
    resteal_fast = 0, resteal_fast_human = 0, -- lost within 30 ticks of a gain
    gains = { [1] = 0, [2] = 0 },
    pass_ok = 0, pass_seq2 = 0, shots = { [1] = 0, [2] = 0 }, goals = { 0, 0 },
    switches = 0, sprint_lat = {}, attack_spells = 0,
    direct_resteal_fast = 0, spell_end_steal = 0, spell_end_kick = 0,
    tackle_after_gain = {},
    gait_human = { 0, 0, 0, 0 }, gait_ai = { [1] = { 0, 0, 0, 0 }, [2] = { 0, 0, 0, 0 } },
  }
  local spell_start = { [1] = nil, [2] = nil }
  local last_gain_tick = { [1] = -1000, [2] = -1000 }
  local kick, consec_recv = nil, 0
  local handoff_tick, handoff_pending = -1000, false
  local human_gain_tick, tackle_seen = -1000, false

  for _ = 1, ticks do
    local m = autopilot_mask(ap, w)
    -- record button edges on the EFFECTIVE mask (per entity), pre-step
    sim.step(w, { m })
    local b = w.ball
    for _, p in ipairs(w.players) do
      local pm, cm = prev_mask[p.id], p.mask
      local a_edge = input.has(cm, "a") and not input.has(pm, "a")
      local b_edge = input.has(cm, "b") and not input.has(pm, "b")
      local is_human = (p.id == w.controlled)
      if p.team ~= 0 and not is_human then
        if a_edge then r.a_edges_ai = r.a_edges_ai + 1 end
        if b_edge then r.b_edges_ai = r.b_edges_ai + 1 end
        if a_edge and b.owner ~= 0 and w.players[b.owner].team ~= p.team then
          r.ai_tackle_attempts = r.ai_tackle_attempts + 1
          -- time from the human's acquisition to the first AI tackle attempt
          if w.players[b.owner].team == 1 and not tackle_seen then
            r.tackle_after_gain[#r.tackle_after_gain + 1] = w.tick - human_gain_tick
            tackle_seen = true
          end
        end
      else
        if a_edge then r.a_edges_human = r.a_edges_human + 1 end
        if b_edge then r.b_edges_human = r.b_edges_human + 1 end
      end
      prev_mask[p.id] = cm
      if not is_human and p.down_timer == 0 and p.getup_timer == 0 and w.match.phase == md.PHASE.PLAY then
        r.gait_ai[p.team][p.gait + 1] = r.gait_ai[p.team][p.gait + 1] + 1
      end
    end
    if w.match.phase == md.PHASE.PLAY then
      local h = w.players[w.controlled]
      r.gait_human[h.gait + 1] = r.gait_human[h.gait + 1] + 1
    end

    -- control handoff / sprint latency
    if w.controlled ~= prev_controlled then
      r.switches = r.switches + 1
      handoff_tick, handoff_pending = w.tick, true
      prev_controlled = w.controlled
    end
    if handoff_pending and w.players[w.controlled].gait >= movement.GAIT_DASH then
      r.sprint_lat[#r.sprint_lat + 1] = w.tick - handoff_tick
      handoff_pending = false
    end

    -- possession transitions
    local owner = b.owner
    if owner ~= prev_owner then
      -- a kick by the previous owner (pass / shot): owner -> free, last_touch == kicker
      if prev_owner ~= 0 and owner == 0 and b.last_touch == prev_owner then
        kick = { team = w.players[prev_owner].team, kicker = prev_owner, tick = w.tick }
      end
      -- close out the old team's spell
      if prev_owner ~= 0 then
        local ot = w.players[prev_owner].team
        if spell_start[ot] then
          local len = w.tick - spell_start[ot]
          r.poss[ot][#r.poss[ot] + 1] = len
          if len >= 60 then r.attack_spells = r.attack_spells + (ot == 1 and 1 or 0) end
          spell_start[ot] = nil
          -- classify how the human spell ended: direct steal vs own kick/loose
          if ot == 1 then
            if owner ~= 0 and w.players[owner].team ~= 1 then
              r.spell_end_steal = r.spell_end_steal + 1
            else
              r.spell_end_kick = r.spell_end_kick + 1
            end
          end
        end
      end
      if owner ~= 0 then
        local nt = w.players[owner].team
        spell_start[nt] = w.tick
        r.gains[nt] = r.gains[nt] + 1
        last_gain_tick[nt] = w.tick
        if nt == 1 then human_gain_tick, tackle_seen = w.tick, false end
        -- DIRECT fast re-steal: human -> AI in a single tick (a tackle, not an
        -- intercepted kick) within 30 ticks of the human's acquisition.
        if prev_owner ~= 0 and w.players[prev_owner].team == 1 and nt == 2
            and (w.tick - last_gain_tick[1]) <= 30 then
          r.direct_resteal_fast = r.direct_resteal_fast + 1
        end
        -- fast re-steal: previous owner lost it within 30 ticks of gaining
        if prev_owner ~= 0 then
          local pt = w.players[prev_owner].team
          if pt ~= nt and (w.tick - last_gain_tick[pt]) <= 30 then
            r.resteal_fast = r.resteal_fast + 1
            if pt == 1 then r.resteal_fast_human = r.resteal_fast_human + 1 end
          end
        end
        -- steal attribution
        if prev_owner ~= 0 and w.players[prev_owner].team ~= nt then
          if nt == 1 then r.human_steals = r.human_steals + 1 else r.ai_steals = r.ai_steals + 1 end
        end
        -- pass reception: a DISTINCT teammate received a recent same-team kick
        if prev_owner == 0 and kick and kick.team == nt and kick.kicker ~= owner
            and (w.tick - kick.tick) <= 90 then
          r.pass_ok = r.pass_ok + 1
          consec_recv = consec_recv + 1
          if consec_recv >= 2 then r.pass_seq2 = r.pass_seq2 + 1 end
          kick = nil
        else
          consec_recv = 0
        end
      else
        consec_recv = 0
      end
      prev_owner = owner
    end
    -- goals
    local total = w.match.score[1] + w.match.score[2]
    if total > r.goals[1] + r.goals[2] then
      if w.match.score[1] > r.goals[1] then r.goals[1] = w.match.score[1] end
      if w.match.score[2] > r.goals[2] then r.goals[2] = w.match.score[2] end
    end
    if w.match.phase == md.PHASE.FULLTIME then break end
  end
  return r
end

-- ---------------------------------------------------------------------------
-- Part 3: F-08B goal-mouth. Idle human; detect keeper possessions and measure
-- hold duration, AI tackles on the immune keeper, attacker knockdowns, and the
-- loose-ball recovery latency. Emits a per-tick trace of the longest episode.
local function gk_episode(seed, ticks)
  local w = live_match(seed)
  local episodes = {}
  local cur = nil
  local prev_owner = w.ball.owner
  local prev_mask = {}
  for _, p in ipairs(w.players) do prev_mask[p.id] = 0 end
  local best_trace = nil
  for _ = 1, ticks do
    sim.step(w, { 0 })
    local b = w.ball
    local owner = b.owner
    if owner ~= prev_owner then
      if cur then
        cur.len = w.tick - cur.start
        episodes[#episodes + 1] = cur
        if not best_trace or cur.len > (best_trace.len or 0) then best_trace = cur end
        cur = nil
      end
      if owner ~= 0 and w.players[owner].is_gk then
        cur = { gk = owner, team = w.players[owner].team, start = w.tick, len = 0,
                tackles = 0, knockdowns = 0, trace = {} }
      end
      prev_owner = owner
    end
    if cur then
      cur.trace[#cur.trace + 1] = string.format(
        "t=%d ball=(%d,%d,z%d) owner=%d state=%d gk_hold=%d",
        w.tick, fx.to_int(b.x), fx.to_int(b.y), fx.to_int(b.z), b.owner, b.state,
        w.players[cur.gk].ai_hold)
      -- count AI tackle attempts on the keeper + attacker knockdowns near goal
      for _, p in ipairs(w.players) do
        if p.team ~= cur.team and not p.is_gk then
          local a_edge = input.has(p.mask, "a") and not input.has(prev_mask[p.id], "a")
          if a_edge then cur.tackles = cur.tackles + 1 end
          if p.down_timer == md.DOWN_TICKS then cur.knockdowns = cur.knockdowns + 1 end
        end
        prev_mask[p.id] = p.mask
      end
    else
      for _, p in ipairs(w.players) do prev_mask[p.id] = p.mask end
    end
    if w.match.phase == md.PHASE.FULLTIME then break end
  end
  if cur then cur.len = w.tick - cur.start; episodes[#episodes + 1] = cur end
  return episodes, best_trace
end

-- ---------------------------------------------------------------------------
local function pct(n, d) if d == 0 then return "0.0" end return string.format("%.1f", 100 * n / d) end
local function mean(t)
  if #t == 0 then return 0 end
  local s = 0; for _, v in ipairs(t) do s = s + v end; return s / #t
end

print("=== F-08 probe (seeds: " .. table.concat(seeds, ",") .. ") ===")

print("\n-- Part 1: AI gait census (idle human, 3600 live ticks/seed) --")
local agg = { [1] = { 0, 0, 0, 0 }, [2] = { 0, 0, 0, 0 } }
local asp = { [1] = 0, [2] = 0 }; local ans = { [1] = 0, [2] = 0 }
local chase_far_total = 0
for _, seed in ipairs(seeds) do
  local c = gait_census(seed, 3600)
  for team = 1, 2 do
    for g = 1, 4 do agg[team][g] = agg[team][g] + c.gait[team][g] end
    asp[team] = asp[team] + c.speed_sum[team]; ans[team] = ans[team] + c.samples[team]
  end
  chase_far_total = chase_far_total + c.chase_far
end
for team = 1, 2 do
  local tot = agg[team][1] + agg[team][2] + agg[team][3] + agg[team][4]
  print(string.format(
    "team%d AI: idle=%s%% walk=%s%% dash=%s%% hustle=%s%% | mean_speed=%.3f px/tick | dash+%s%%",
    team, pct(agg[team][1], tot), pct(agg[team][2], tot), pct(agg[team][3], tot),
    pct(agg[team][4], tot), asp[team] / math.max(1, ans[team]),
    pct(agg[team][3] + agg[team][4], tot)))
end
print("AI chaser dash ticks from BEYOND AI_CHASE_RADIUS (" .. md.AI_CHASE_RADIUS .. "px): " .. chase_far_total)

print("\n-- Part 2: active-human playability (autopilot, up to full match) --")
local T = { a_edges_ai = 0, b_edges_ai = 0, a_edges_human = 0, b_edges_human = 0,
  ai_tackle_attempts = 0, ai_steals = 0, human_steals = 0, resteal_fast = 0,
  resteal_fast_human = 0, pass_ok = 0, pass_seq2 = 0, switches = 0, attack_spells = 0,
  direct_resteal_fast = 0, spell_end_steal = 0, spell_end_kick = 0 }
local poss1, poss2, sprint_lat, tackle_after_gain = {}, {}, {}, {}
local goals = { 0, 0 }
for _, seed in ipairs(seeds) do
  local r = active_play(seed, 20000)
  for k in pairs(T) do T[k] = T[k] + r[k] end
  for _, v in ipairs(r.poss[1]) do poss1[#poss1 + 1] = v end
  for _, v in ipairs(r.poss[2]) do poss2[#poss2 + 1] = v end
  for _, v in ipairs(r.sprint_lat) do sprint_lat[#sprint_lat + 1] = v end
  for _, v in ipairs(r.tackle_after_gain) do tackle_after_gain[#tackle_after_gain + 1] = v end
  goals[1] = goals[1] + r.goals[1]; goals[2] = goals[2] + r.goals[2]
  print(string.format(
    "seed=%d goals=%d-%d human_steals=%d ai_steals=%d direct_resteal<30t=%d pass_ok=%d switches=%d",
    seed, r.goals[1], r.goals[2], r.human_steals, r.ai_steals, r.direct_resteal_fast,
    r.pass_ok, r.switches))
end
print(string.format(
  "TOTAL A-edges AI=%d human=%d | B-edges AI=%d human=%d | AI tackle attempts=%d",
  T.a_edges_ai, T.a_edges_human, T.b_edges_ai, T.b_edges_human, T.ai_tackle_attempts))
print(string.format(
  "TOTAL steals human=%d ai=%d | fast re-steals(<=30t)=%d (human %d) | pass receptions=%d seq2=%d",
  T.human_steals, T.ai_steals, T.resteal_fast, T.resteal_fast_human, T.pass_ok, T.pass_seq2))
print(string.format(
  "human possession spells: n=%d mean=%.1f ticks median~%d | >=60t attack spells=%d",
  #poss1, mean(poss1), (function() local s = poss1; table.sort(s); return s[math.floor(#s / 2) + 1] or 0 end)(),
  T.attack_spells))
print(string.format("AI possession spells: n=%d mean=%.1f ticks", #poss2, mean(poss2)))
print(string.format("sprint activation latency after handoff: n=%d mean=%.1f ticks", #sprint_lat, mean(sprint_lat)))
print(string.format("goals human=%d ai=%d | control switches=%d", goals[1], goals[2], T.switches))
print(string.format(
  "human spell END cause: direct steal=%d | own kick/loose=%d (attack) | DIRECT re-steals<=30t=%d",
  T.spell_end_steal, T.spell_end_kick, T.direct_resteal_fast))
do
  local mn = 1e9; for _, v in ipairs(tackle_after_gain) do if v < mn then mn = v end end
  print(string.format(
    "ticks from human acquisition to FIRST AI tackle attempt: n=%d mean=%.1f min=%d (grace=%d)",
    #tackle_after_gain, mean(tackle_after_gain), mn == 1e9 and -1 or mn, md.AI_SETTLE_TICKS or 0))
end

print("\n-- Part 3: F-08B goal-mouth (idle human) --")
local holds, tackles_on_gk, kd_on_gk = {}, 0, 0
local longest = nil
for _, seed in ipairs(seeds) do
  local eps, best = gk_episode(seed, 20000)
  for _, e in ipairs(eps) do
    holds[#holds + 1] = e.len
    tackles_on_gk = tackles_on_gk + e.tackles
    kd_on_gk = kd_on_gk + e.knockdowns
  end
  if best and (not longest or best.len > longest.len) then longest = best end
  local mx = 0; for _, e in ipairs(eps) do if e.len > mx then mx = e.len end end
  print(string.format("seed=%d keeper episodes=%d max_hold=%d ticks (%.2fs)", seed, #eps, mx, mx / 60))
end
print(string.format("keeper hold: n=%d mean=%.1f ticks (%.2fs) max=%d ticks (%.2fs) [intended %d ticks = %.2fs]",
  #holds, mean(holds), mean(holds) / 60,
  (function() local m = 0; for _, v in ipairs(holds) do if v > m then m = v end end; return m end)(),
  (function() local m = 0; for _, v in ipairs(holds) do if v > m then m = v end end; return m end)() / 60,
  md.GK_HOLD_TICKS, md.GK_HOLD_TICKS / 60))
print(string.format("AI tackle attempts on immune keeper=%d | attacker knockdowns near keeper=%d",
  tackles_on_gk, kd_on_gk))
if longest and longest.trace then
  print("\n-- per-tick diagnostic trace (longest keeper episode, seed-agnostic) --")
  local n = math.min(#longest.trace, 80)
  for i = 1, n do print("  " .. longest.trace[i]) end
  if #longest.trace > n then print(string.format("  ... (%d more ticks)", #longest.trace - n)) end
end
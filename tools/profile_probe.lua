#!/usr/bin/env luajit
-- Gameplay-profile comparison (slow-arcade spike; headless, deterministic).
-- Identical seeds and input policies on every profile. Diagnostic numbers about
-- tempo and control -- NOT a measure of enjoyment.
--
-- Usage: luajit tools/profile_probe.lua <profile> <control> <policy> [seeds]
-- Policies (all drive the game through controller masks only):
--   team    tools/lib/pilot.lua: passes to open mates, dribbles, shoots, tackles
--   solo    never passes: bursts at goal and shoots (does running beat playing?)
-- A policy takes a reaction delay in ticks ("team:16" = the same intentions
-- 0.27 s late, direction changes at most every 10 ticks). "casual" = team:16,
-- "good" = team:9, "sharp" = team:0 (frame-perfect; no human plays like this).
package.path = "./?.lua;" .. package.path
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local md = require("src.data.match")
local pitch = require("src.data.pitch")
local balldata = require("src.data.ball")
local P = require("tools.lib.pilot")
local S = fx.SCALE
local A, B = P.A, P.B

local profile = arg[1] or "classic"
local control = arg[2] or "auto"
local policy = arg[3] or "casual"
local nseeds = tonumber(arg[4]) or 8
local label = policy
policy = ({ casual = "team:16", good = "team:9", sharp = "team:0" })[policy] or policy
local delay = tonumber(policy:match(":(%d+)$")) or 0
policy = policy:match("^%a+")

-- ---------------------------------------------------------------------------
local function captain_mask(st, w)
  -- a teammate has the ball: get ahead of it into space, call for it when open
  local p, b = w.players[w.controlled], w.ball
  local c = w.players[b.owner]
  local gx, gdir = P.opp_goal_x(w, 1)
  local ty = (c.y > pitch.CENTER_Y * S) and 70 * S or 154 * S
  local names = P.dir_names(p, math.min(math.max(c.x + gdir * 60 * S, 60 * S), 452 * S), ty)
  local m = input.mask(names)
  local _, od = P.nearest_opp(w, p)
  st.call = (st.call or 0) - 1
  if st.call <= 0 then
    if P.dist(c.x, c.y, gx * S, pitch.CENTER_Y * S) < 130 then st.call = 60; return m + B end
    if od and od > 26 then st.call = 60; return m + A end
  end
  return m
end

local function solo_mask(st, w)
  local p, b = w.players[w.controlled], w.ball
  if b.owner ~= p.id then return (P.pilot(st.ap, w)) end
  local gx = P.opp_goal_x(w, 1)
  local names = P.dir_names(p, gx * S, pitch.CENTER_Y * S)
  local m = input.mask(names)
  if P.dist(p.x, p.y, gx * S, pitch.CENTER_Y * S) <= 75 then
    st.cd = (st.cd or 0) - 1
    if st.cd <= 0 then st.cd = 20; return m + B end
  end
  if p.gait < 3 and w.tick % 4 == 0 then return 0 end -- tap up to a burst
  return m
end

local function policy_mask(st, w)
  local b = w.ball
  local m
  if policy == "solo" then
    m = solo_mask(st, w)
  elseif control == "captain" and b.owner ~= 0 and b.owner ~= w.controlled
      and w.players[b.owner].team == 1 then
    m = captain_mask(st, w)
  else
    m = P.pilot(st.ap, w)
  end
  if delay == 0 then return m end
  -- delay line + limited direction rate
  local q = st.q
  q[#q + 1] = m
  if #q <= delay then return 0 end
  local d = table.remove(q, 1)
  local dir, btn = d % 16, d - d % 16
  if dir ~= st.dir and (w.tick - st.dir_t) >= 10 then st.dir, st.dir_t = dir, w.tick end
  if dir == 0 then return btn end -- keep the double-tap release
  return st.dir + btn
end

-- ---------------------------------------------------------------------------
local n = {
  live = 0, spells = { 0, 0 }, spell_ticks = { 0, 0 }, passes = 0, recv = 0, intended = 0, cut = 0,
  shots = { 0, 0 }, goals = { 0, 0 }, sw = 0, sw_dir = 0, sw_auto_dir = 0, sw_auto = 0,
  build = 0, opps = { 0, 0 }, press = {}, chal = {}, quick_loss = 0, gained = 0, speed = 0, cam = 0, tk = 0,
  human = 0,
}
local scores = {}

for seed = 1, nseeds do
  local w = sim.new({ match = true, seed = seed, profile = profile, control = control })
  local st = { ap = P.new_pilot(), q = {}, dir = 0, dir_t = -100 }
  local team, t0, recvs, opp_done = 0, 0, 0, false -- current possession spell
  local prev_owner, pass, prev_press, last = w.ball.owner, nil, 0, { 0, 0 }
  local chal -- same stopwatch, stopped by the first AI tackle attempt / loss
  local clockp -- pressure stopwatch { t }
  for _ = 1, 20000 do
    local mask = policy_mask(st, w)
    local ctl, downed = w.controlled, w.players[w.controlled].down_timer > 0
    local passes_before = w.match.pass_tick
    local camx = w.cam.x
    sim.step(w, { mask })
    local b, m = w.ball, w.match
    local live = m.phase == md.PHASE.PLAY
    if live then
      n.live = n.live + 1
      n.speed = n.speed + P.speed(w.players[w.controlled])
      n.cam = n.cam + math.abs(w.cam.x - camx) / S
      if b.owner == w.controlled then n.human = n.human + 1 end
    end
    if mask % 32 >= 16 then prev_press = w.tick end

    if w.controlled ~= ctl and live then
      n.sw = n.sw + 1
      local own = m.pass_tick == w.tick and passes_before ~= m.pass_tick -- your pass
      local manual = (w.tick - prev_press) <= 5
      local auto = not own and not manual and not downed and b.owner ~= w.controlled
      if mask % 16 ~= 0 then
        n.sw_dir = n.sw_dir + 1
        if auto then n.sw_auto_dir = n.sw_auto_dir + 1 end
      end
      if auto then n.sw_auto = n.sw_auto + 1 end
    end

    if m.pass_tick == w.tick and b.last_touch ~= 0 and w.players[b.last_touch].team == 1 then
      n.passes = n.passes + 1
      pass = { from = b.last_touch, to = m.pass_to }
    end
    local owner = b.owner
    if owner ~= prev_owner then
      if prev_owner ~= 0 and owner == 0 and w.players[prev_owner].action == balldata.ACTION.SHOOT then
        local t = w.players[prev_owner].team
        n.shots[t] = n.shots[t] + 1
      end
      if owner ~= 0 then
        local t = w.players[owner].team
        if pass and owner ~= pass.from then
          if t == 1 then
            n.recv = n.recv + 1
            recvs = recvs + 1
            if owner == pass.to then n.intended = n.intended + 1 end
          else
            n.cut = n.cut + 1
          end
        end
        pass = nil
        if t ~= team then
          if team ~= 0 then
            n.spells[team] = n.spells[team] + 1
            n.spell_ticks[team] = n.spell_ticks[team] + (w.tick - t0)
            if team == 1 then
              if recvs >= 2 then n.build = n.build + 1 end
              if (w.tick - t0) < 90 then n.quick_loss = n.quick_loss + 1 end
            end
          end
          team, t0, recvs, opp_done = t, w.tick, 0, false
          if t == 1 and not w.players[owner].is_gk and live then
            n.gained = n.gained + 1
            clockp = { t = w.tick }
            chal = { t = w.tick }
          end
        end
      end
      prev_owner = owner
    end
    if not live then
      team, recvs, clockp, pass = (owner ~= 0 and w.players[owner].team or 0), 0, nil, nil
      chal = nil
      t0, opp_done = w.tick, false
    end
    if clockp and owner ~= 0 and w.players[owner].team == 1 then
      local _, od = P.nearest_opp(w, w.players[owner])
      if (od and od <= 24) or (w.tick - clockp.t) >= 300 then
        n.press[#n.press + 1] = w.tick - clockp.t
        clockp = nil
      end
    elseif clockp and owner ~= 0 then
      n.press[#n.press + 1] = w.tick - clockp.t
      clockp = nil
    end
    if chal then
      local hit = (owner ~= 0 and w.players[owner].team == 2) or (w.tick - chal.t) >= 600
      for id = 7, 11 do hit = hit or w.players[id].ai_tackle == w.tick end
      if hit then n.chal[#n.chal + 1] = w.tick - chal.t; chal = nil end
    end
    if live and owner ~= 0 and not opp_done and not w.players[owner].is_gk then
      local t = w.players[owner].team
      local gx = P.opp_goal_x(w, t)
      if P.dist(b.x, b.y, gx * S, pitch.CENTER_Y * S) <= 130 then
        n.opps[t] = n.opps[t] + 1
        opp_done = true
      end
    end
    for t = 1, 2 do
      if m.score[t] > last[t] then n.goals[t] = n.goals[t] + 1; last[t] = m.score[t] end
    end
    if m.phase == md.PHASE.FULLTIME then break end
  end
  scores[#scores + 1] = w.match.score[1] .. "-" .. w.match.score[2]
  assert(w.match.phase == md.PHASE.FULLTIME, "match did not finish")
end

table.sort(n.press)
table.sort(n.chal)
local min = n.live / 3600
local function pct(a, c) return c == 0 and 0 or 100 * a / c end
local function out(k, f, ...) print(string.format("%-42s " .. f, k, ...)) end
print(string.format("== %s / %s / %s, seeds 1-%d ==", profile, control, label, nseeds))
out("scores", "%s", table.concat(scores, " "))
out("avg possession s (you / AI)", "%.1f / %.1f", n.spell_ticks[1] / math.max(1, n.spells[1]) / 60,
  n.spell_ticks[2] / math.max(1, n.spells[2]) / 60)
out("possessions lost within 1.5 s", "%.0f%%", pct(n.quick_loss, n.spells[1]))
out("possessions with >=2 received passes", "%.0f%%", pct(n.build, n.spells[1]))
out("passes / received / intended / cut out", "%d / %.0f%% / %.0f%% / %.0f%%", n.passes,
  pct(n.recv, n.passes), pct(n.intended, n.passes), pct(n.cut, n.passes))
out("winning it -> opponent within 24 px, s", "%.2f", (n.press[math.floor((#n.press + 1) / 2)] or 0) / 60)
out("winning it -> first tackle attempt/loss, s", "%.2f", (n.chal[math.floor((#n.chal + 1) / 2)] or 0) / 60)
out("control switches / min", "%.1f", n.sw / min)
out("  while a direction is held / min", "%.1f", n.sw_dir / min)
out("  ... not caused by you or possession", "%.1f", n.sw_auto_dir / min)
out("attacking opportunities / match (you / AI)", "%.1f / %.1f", n.opps[1] / nseeds, n.opps[2] / nseeds)
out("shots / match (you / AI)", "%.1f / %.1f", n.shots[1] / nseeds, n.shots[2] / nseeds)
out("goals / match (you / AI)", "%.1f / %.1f", n.goals[1] / nseeds, n.goals[2] / nseeds)
out("shot conversion (you / AI)", "%.0f%% / %.0f%%", pct(n.goals[1], n.shots[1]), pct(n.goals[2], n.shots[2]))
out("your ball time share", "%.0f%%", pct(n.human, n.live))
out("mean controlled speed px/tick", "%.2f", n.speed / n.live)
out("camera travel px/s", "%.1f", n.cam / n.live * 60)

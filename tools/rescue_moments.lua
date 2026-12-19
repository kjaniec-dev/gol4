-- GOL4 G5 rescue: locate evidence moments (tools only; the sim never needs this).
--
--   luajit tools/rescue_moments.lua [seed] [ticks]
--
-- Runs the SAME scripted player as tools/capture (tools/lib/pilot.lua) headless,
-- one controller mask per tick, and prints the first tick window of each
-- validation scenario plus the final canonical hash at `ticks`. The native
-- capture (xvfb-run -a love tools/capture <dir> <seed> <windows> <ticks>) must
-- print the same hash: the windows then show exactly these moments in the real
-- interactive scene.
package.path = "./?.lua;" .. package.path

local sim = require("src.sim.sim")
local state = require("src.sim.state")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local P = require("tools.lib.pilot")

local seed = tonumber(arg[1] or "20261214")
local ticks = tonumber(arg[2] or "6000")

local w = sim.new({ match = true, seed = seed, controllers = 1 })
local ap = P.new_pilot()

local found = {}
local function mark(kind, t0, t1, note)
  if found[kind] then return end
  -- prefer distinct moments: skip a window that overlaps one already chosen
  for _, f in pairs(found) do
    if t0 <= f.t1 and t1 >= f.t0 then return end
  end
  found[kind] = { t0 = math.max(1, t0), t1 = t1, note = note }
end

local steal_t, loss_t, regain_t, pass_t, pass_to, recv_t, hold_gk, hold_t = nil, nil, nil, nil, nil, nil, nil, nil
local t2_run, t2_start = 0, 0
local prev_owner = w.ball.owner
local prev_ctrl = w.controlled

for _ = 1, ticks do
  local m = P.pilot(ap, w)
  local tick_before = w.tick
  local b = w.ball
  sim.step(w, { m })
  local t = w.tick
  local live = w.match.phase == md.PHASE.PLAY
  local owner = b.owner
  local op = owner ~= 0 and w.players[owner] or nil
  local pp = prev_owner ~= 0 and w.players[prev_owner] or nil
  -- a stoppage (goal / restart / half) ends any loss -> recovery sequence
  if not live then loss_t, regain_t, steal_t, recv_t, pass_t = nil, nil, nil, nil, nil end

  if live and op and pp and op.team == 1 and pp.team == 2 then
    steal_t = t
    if loss_t and t - loss_t <= 600 then regain_t = t end
  end
  if live and op and pp and op.team == 2 and pp.team == 1 then loss_t = t end
  -- human pass kicked
  if pp and pp.team == 1 and owner == 0 and w.match.pass_to ~= 0 then
    pass_t, pass_to = t, w.match.pass_to
  end
  if pass_t and owner ~= 0 and owner == pass_to and t - pass_t <= 90 then recv_t = t; pass_t = nil end
  -- team-1 shot
  if pp and pp.team == 1 and owner == 0 and pp.action == balldata.ACTION.SHOOT then
    if steal_t and t - steal_t <= 240 then
      mark("steal_attack", steal_t - 40, t + 50, "steal -> sprint -> dribble -> shot")
    end
    if recv_t and t - recv_t <= 180 then mark("pass_shot", recv_t - 60, t + 50, "pass -> reception -> shot") end
    if regain_t and t - regain_t <= 300 then
      mark("recover_counter", (loss_t or regain_t) - 20, t + 50, "loss -> defensive recovery -> counter shot")
    end
  end
  -- automatic switch while the opponent attacks (defensive handover)
  if w.controlled ~= prev_ctrl and op and op.team == 2 and live then
    mark("auto_switch", t - 60, t + 90, "automatic switch while defending")
  end
  -- AI attack: team 2 keeps the ball for >= 2 s of live play
  if live and op and op.team == 2 then
    if t2_run == 0 then t2_start = t end
    t2_run = t2_run + 1
    if t2_run == 120 then mark("ai_attack", t2_start - 30, t2_start + 210, "AI attack shape / support / pressure") end
  elseif owner ~= 0 then
    t2_run = 0
  end
  -- keeper holds, then releases
  if op and op.is_gk and live then
    if hold_gk ~= owner then hold_gk, hold_t = owner, t end
  elseif hold_gk and owner == 0 and prev_owner == hold_gk then
    mark("keeper_release", hold_t - 50, t + 90, "save / catch -> keeper release -> play on")
    hold_gk = nil
  else
    hold_gk = nil
  end
  prev_owner = owner
  prev_ctrl = w.controlled
  if w.match.phase == md.PHASE.FULLTIME or tick_before == w.tick then break end
end

for _, k in ipairs({ "steal_attack", "pass_shot", "recover_counter", "auto_switch", "ai_attack", "keeper_release" }) do
  local f = found[k]
  if f then
    print(string.format("%-16s %d-%d  %s", k, f.t0, f.t1, f.note))
  else
    print(string.format("%-16s (not found)", k))
  end
end
print(string.format("final tick %d score %d-%d hash %s", w.tick, w.match.score[1], w.match.score[2], state.hash(w)))

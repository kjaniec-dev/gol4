#!/usr/bin/env luajit
-- G5 F-07 tackling-playability probe (headless, deterministic).
-- Reproduces realistic human tackle attempts against a moving AI carrier and
-- measures: steal success, activation timing, reach, control stability and
-- attempt feedback. Measurement tooling only -- the sim never requires tools.
--
-- Part 1: isolated 1v1 mechanics sweep. The carrier dribbles at dash speed
--         (probe-only overrides disable its pass/shoot decisions so the reach /
--         timing mechanics are measured without AI decision interference).
-- Part 2: stationary carrier, four approach directions.
-- Part 3: full-AI realistic hunt (no overrides): a ball-chasing autopilot
--         hustles at the carrier and presses A when the ball looks reachable.
--
-- Usage: luajit tools/tackle_probe.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local sim = require("src.sim.sim")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local md = require("src.data.match")
local fast = require("src.data.profiles").TUNE.fast -- the live AI cadence (profiles)
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local movement = require("src.data.movement")

local A = input.mask({ "a" })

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

-- Isolate everyone except human (1) and carrier (7); carrier owns the ball.
local function setup_duel(w, carrier_x, human_x, human_y)
  for _, p in ipairs(w.players) do
    if p.id ~= 1 and p.id ~= 7 then place(p, 60, 200) end
  end
  local carrier, human = w.players[7], w.players[1]
  place(carrier, carrier_x, 112)
  carrier.face = 4 -- team 2 attacks left in half 1: dribbles away to the left
  place(human, human_x, human_y or 112)
  human.face = 4
  ballmod.give(w.ball, 7)
  w.ball.x, w.ball.y = carrier.x, carrier.y
  w.ball.px, w.ball.py = w.ball.x, w.ball.y
  w.controlled = 1
  -- pin control for the mechanics sweep (Part 3 measures real auto-switching)
  w.match.switch_tick = w.tick + 100000
  return carrier, human
end

-- Gait escalation driver: hold = walk, double-tap = dash, chained = hustle.
local function gait_mask(t, dir, gait)
  if gait == "walk" then return dir end
  if gait == "dash" then
    if t == 2 then return 0 end
    return dir
  end
  -- hustle: press/release/press/release/press then hold
  if t == 2 or t == 4 then return 0 end
  return dir
end

-- One attempt. Returns a result row.
local function attempt(opts)
  local w = live_match(opts.seed or 1)
  local carrier, human = setup_duel(w, opts.carrier_x or 240, opts.human_x, opts.human_y)
  if opts.stationary then
    -- freeze the carrier's AI at its own position (no re-decide, deadzone stop)
    carrier.ai_decide = w.tick
    carrier.ai_tx, carrier.ai_ty = carrier.x, carrier.y
  end
  local dir = opts.dir_mask
  local pressed, steal_tick, slide_seen, switches = false, nil, false, 0
  local prev_controlled = w.controlled
  local d_at_press = nil
  for t = 1, opts.horizon or 100 do
    local m = gait_mask(t, dir, opts.gait or "walk")
    local d = dist_px(w.ball.x, w.ball.y, human.x, human.y)
    if not pressed and d <= opts.press_dist then
      m = m + A
      pressed = true
      d_at_press = d
    end
    sim.step(w, { m })
    if human.action == balldata.ACTION.SLIDE then slide_seen = true end
    if w.controlled ~= prev_controlled then
      switches = switches + 1
      prev_controlled = w.controlled
    end
    if w.ball.owner == 1 and not steal_tick then steal_tick = t end
    if steal_tick then break end
  end
  return {
    ok = steal_tick ~= nil, tick = steal_tick, slide = slide_seen,
    switches = switches, d_press = d_at_press,
  }
end

local function fmt(r)
  return string.format("%s tick=%-4s slide=%-5s switches=%d d_press=%s",
    r.ok and "STEAL" or "miss ", tostring(r.tick or "-"),
    tostring(r.slide), r.switches,
    r.d_press and string.format("%.1f", r.d_press) or "-")
end

-- ---------------------------------------------------------------------------
print("== Part 1: moving carrier (dash dribble), chase from BEHIND ==")
print("   (carrier at x=240 dribbling left; human starts to its right)")
local save_pressure, save_shoot = md.AI_PASS_PRESSURE, md.AI_SHOOT_RANGE
md.AI_PASS_PRESSURE, md.AI_SHOOT_RANGE = 0, 0 -- probe-only: keep the carrier dribbling
local save_decide = fast.AI_DECIDE_TICKS
for _, gait in ipairs({ "walk", "dash", "hustle" }) do
  local gap = (gait == "hustle") and 48 or ((gait == "dash") and 16 or 12)
  for _, pd in ipairs({ 12, 14, 16, 18, 20, 24, 28 }) do
    local r = attempt({
      gait = gait, dir_mask = input.mask({ "left" }),
      human_x = 240 + gap, press_dist = pd, horizon = 120,
    })
    print(string.format("  gait=%-6s gap=%-2d press<=%-2d  %s", gait, gap, pd, fmt(r)))
  end
end

print("== Part 1b: moving carrier, head-on intercept (human in FRONT) ==")
for _, gait in ipairs({ "walk", "dash" }) do
  for _, pd in ipairs({ 12, 14, 16, 18, 20, 24, 28 }) do
    local r = attempt({
      gait = gait, dir_mask = input.mask({ "right" }),
      human_x = 240 - 30, press_dist = pd, horizon = 100,
    })
    print(string.format("  gait=%-6s press<=%-2d  %s", gait, pd, fmt(r)))
  end
end

print("== Part 1c: moving carrier, lateral intercept (human ABOVE, moving down) ==")
for _, pd in ipairs({ 12, 14, 16, 18, 20, 24 }) do
  local r = attempt({
    gait = "dash", dir_mask = input.mask({ "down" }),
    human_x = 228, human_y = 112 - 24, press_dist = pd, horizon = 100,
  })
  print(string.format("  press<=%-2d  %s", pd, fmt(r)))
end

print("== Part 2: stationary carrier, four approach directions ==")
fast.AI_DECIDE_TICKS = 1000000 -- probe-only: carrier never re-decides (stays put)
for _, d in ipairs({
  { name = "from right (behind)", dx = 1, dy = 0, mask = input.mask({ "left" }) },
  { name = "from left (front)", dx = -1, dy = 0, mask = input.mask({ "right" }) },
  { name = "from above", dx = 0, dy = -1, mask = input.mask({ "down" }) },
  { name = "from below", dx = 0, dy = 1, mask = input.mask({ "up" }) },
}) do
  for _, pd in ipairs({ 12, 14, 16, 18, 20 }) do
    local r = attempt({
      stationary = true, gait = "walk", dir_mask = d.mask,
      human_x = 240 + d.dx * 30, human_y = 112 + d.dy * 30,
      press_dist = pd, horizon = 80,
    })
    print(string.format("  %-22s press<=%-2d  %s", d.name, pd, fmt(r)))
  end
end
fast.AI_DECIDE_TICKS = save_decide
md.AI_PASS_PRESSURE, md.AI_SHOOT_RANGE = save_pressure, save_shoot

-- ---------------------------------------------------------------------------
print("== Part 3: full-AI realistic hunt (no overrides), seeds 1..8, 900 ticks ==")
print("   autopilot: hustle toward the carrier, press A when ball dist <= 16")
local total_presses, total_steals, total_switches = 0, 0, 0
for seed = 1, 8 do
  local w = live_match(seed)
  local presses, steals, switches = 0, 0, 0
  local prev_controlled, prev_owner = w.controlled, w.ball.owner
  local tap_state, last_dir = 0, -1
  for _ = 1, 900 do
    local p = w.players[w.controlled]
    local b = w.ball
    local tx, ty = b.x, b.y
    if b.owner ~= 0 then tx, ty = w.players[b.owner].x, w.players[b.owner].y end
    local dx = (tx > p.x + fx.from_int(2)) and 1 or ((tx < p.x - fx.from_int(2)) and -1 or 0)
    local dy = (ty > p.y + fx.from_int(2)) and 1 or ((ty < p.y - fx.from_int(2)) and -1 or 0)
    local names = {}
    if dx > 0 then names[#names + 1] = "right" elseif dx < 0 then names[#names + 1] = "left" end
    if dy > 0 then names[#names + 1] = "down" elseif dy < 0 then names[#names + 1] = "up" end
    local dir = input.mask(names)
    -- double-tap escalation toward the target: release/press to climb tiers
    local m = dir
    if dir ~= 0 then
      if dir ~= last_dir then tap_state = 0 end
      last_dir = dir
      if p.gait < movement.GAIT_HUSTLE then
        if tap_state == 0 then m = 0; tap_state = 1 else tap_state = 0 end
      end
    end
    local d = dist_px(b.x, b.y, p.x, p.y)
    if b.owner ~= 0 and w.players[b.owner].team == 2 and d <= 16 and p.action_timer == 0 then
      m = m + A
      presses = presses + 1
    end
    sim.step(w, { m })
    if w.controlled ~= prev_controlled then
      switches = switches + 1
      prev_controlled = w.controlled
    end
    if prev_owner ~= 0 and w.players[prev_owner] and w.players[prev_owner].team == 2
        and w.ball.owner ~= 0 and w.players[w.ball.owner].team == 1 then
      steals = steals + 1
    end
    prev_owner = w.ball.owner
  end
  total_presses = total_presses + presses
  total_steals = total_steals + steals
  total_switches = total_switches + switches
  print(string.format("  seed=%d presses=%-3d team2->team1 transfers=%-2d switches=%d",
    seed, presses, steals, switches))
end
print(string.format("  TOTAL presses=%d transfers=%d switches=%d",
  total_presses, total_steals, total_switches))

-- G5 slow-arcade spike regressions: gameplay profiles, control modes, captain
-- commands, fair pressing, reception, match completion for every combination, and
-- the proof that FAST + AUTO is still exactly the rescue gameplay (8d9cd07).
local T = require("tests.lib")
local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local fx = require("src.sim.fixed")
local md = require("src.data.match")
local balldata = require("src.data.ball")
local ballmod = require("src.sim.ball")
local matchmod = require("src.sim.match")
local movement = require("src.data.movement")
local play = require("src.sim.play")
local profiles = require("src.data.profiles")

local A, B = input.BIT.a, input.BIT.b
local L, R = input.BIT.left, input.BIT.right
local U, D = input.BIT.up, input.BIT.down

local cases = {}
local function case(name, fn) cases[#cases + 1] = { name = name, fn = fn } end

local function live(profile, control, seed)
  local w = sim.new({ match = true, seed = seed or 1, profile = profile, control = control })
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

-- Park and freeze everybody except `keep` (ids), far from the action.
local function park(w, keep)
  local k = {}
  for _, id in ipairs(keep) do k[id] = true end
  for _, p in ipairs(w.players) do
    if not k[p.id] and not p.is_gk then place(p, 40 + p.id * 4, 210); freeze(w, p) end
  end
end

local function own(w, id)
  local p, b = w.players[id], w.ball
  ballmod.give(b, id)
  b.x, b.y, b.z, b.vx, b.vy, b.vz = p.x, p.y, 0, 0, 0, 0
  b.px, b.py = b.x, b.y
  b.settle = w.tick
end

local function steps(w, mask, n)
  for _ = 1, n do sim.step(w, { mask }) end
end

-- Seeded pseudo-random controller (deterministic): new mask every `every` ticks.
local function random_input(seed, every, allowed)
  local r, mask, t = seed * 7919 + 17, 0, 0
  return function()
    t = t + 1
    if t % every == 0 then
      r = (r * 16807) % 2147483647
      mask = 0
      local bits = math.floor(r / 64)
      for _, bit in ipairs({ U, D, L, R, A, B }) do
        if bits % 2 == 1 and allowed[bit] then mask = mask + bit end
        bits = math.floor(bits / 2)
      end
    end
    return mask
  end
end
local ANY = { [U] = true, [D] = true, [L] = true, [R] = true, [A] = true, [B] = true }

-- --- FAST is the rescue baseline ---------------------------------------------------
-- v13 goldens of 8d9cd07. Stripping the v14 additions must reproduce every one.
local V13 = {
  ["g1-smoke"] = "73adcc21", ["g1-four-player"] = "d7983d58", ["g2-scroll"] = "af4ef85d",
  ["g3-movement"] = "46426e9e", ["g3-jump"] = "50752591", ["g4-ball-physics"] = "969121aa",
  ["g4-dribbling"] = "aaf7bfbb", ["g4-possession-transfer"] = "6b869941",
  ["g4-smoke"] = "e754679b", ["g5-kickoff"] = "6779a893", ["g5-human-goal"] = "8a576f02",
  ["g5-ai-goal"] = "955a4bdc", ["g5-setpieces"] = "4cdc3fcb", ["g5-fullmatch"] = "93ff0134",
  ["g5-smoke"] = "8a576f02", ["g5-tackling"] = "a1b318b2",
}
local SCENARIOS = {
  "src.smoke", "src.smoke_g4", "src.smoke_g5", "tests.replays.four_player", "tests.replays.scroll",
  "tests.replays.movement", "tests.replays.jump", "tests.replays.ball_physics",
  "tests.replays.dribbling", "tests.replays.possession_transfer", "tests.replays.g5_kickoff",
  "tests.replays.g5_human_goal", "tests.replays.g5_ai_goal", "tests.replays.g5_setpieces",
  "tests.replays.g5_fullmatch", "tests.replays.tackling",
}
local function as_v13(w)
  local out = {}
  for line in state.serialize(w):gmatch("[^\n]+") do
    if line == "gol4-state-v14" then
      out[#out + 1] = "gol4-state-v13"
    elseif not (line:match("^m%.profile=") or line:match("^m%.control=")
        or line:match("^m%.cmd=") or line:match("^m%.cmd_tick=") or line:match("^p%d+%.burst=")) then
      out[#out + 1] = line
    end
  end
  return table.concat(out, "\n") .. "\n"
end
case("profiles: all 16 replays reproduce their rescue (v13) hash without the v14 fields", function()
  local n = 0
  for _, mod in ipairs(SCENARIOS) do
    local sc = require(mod)
    local w = sim.from_scenario(sc)
    local tl = input.timeline(sc.ticks, sc.players, sc.events)
    for t = 1, sc.ticks do sim.step(w, tl[t]) end
    T.eq(state.hash_hex(as_v13(w)), V13[sc.name], sc.name)
    n = n + 1
  end
  T.eq(n, 16)
end)

case("profiles: a match without options is FAST + AUTO; training has no profile", function()
  local w = sim.new({ match = true, seed = 1 })
  T.eq(w.match.profile, profiles.CODE.fast)
  T.eq(w.match.control_mode, profiles.CONTROL.auto)
  T.eq(w.tune, profiles.TUNE.fast)
  T.eq(sim.new({ seed = 1, players = 2 }).tune, nil)
  T.throws(function() sim.new({ match = true, profile = "turbo" }) end)
  T.throws(function() sim.new({ match = true, control = "coach" }) end)
end)

case("profiles: FAST uses the rescue feel values and keeps every new behaviour off", function()
  local f = profiles.TUNE.fast
  for k, v in pairs(require("src.data.feel")) do T.eq(f[k], v, k) end
  for _, k in ipairs({ "AI_REACT", "CONTAIN_GAP", "GOAL_SIDE", "DANGER", "BURST_TICKS", "ACTION_BUFFER" }) do
    T.eq(f[k], 0, k)
  end
  T.ok(not f.TAP_SLOP and not f.STRICT_CONTROL and not f.CAM_BALL and not f.SMART_AIM)
end)

-- --- tempo ladder -------------------------------------------------------------------
case("profiles: CLASSIC is slower and gives more time than BALANCED than FAST", function()
  local c, b, f = profiles.TUNE.classic, profiles.TUNE.balanced, profiles.TUNE.fast
  for _, k in ipairs({ "JOG_SPEED", "SPRINT_SPEED", "BURST_SPEED", "AI_SPRINT" }) do
    T.ok(c[k] < b[k] and b[k] < f[k], k)
  end
  for _, k in ipairs({ "AI_REACT", "AI_SETTLE_TICKS", "AI_TACKLE_COOLDOWN", "TAP_WINDOW", "AI_DECIDE_TICKS" }) do
    T.ok(c[k] > b[k] and b[k] > f[k], k)
  end
  for name, t in pairs({ classic = c, balanced = b }) do
    T.ok(fx.mul(t.SPRINT_SPEED, t.CARRY_MULT) > fx.mul(t.AI_SPRINT, t.CARRY_MULT), name)
    T.ok(fx.mul(t.SPRINT_SPEED, t.CARRY_MULT) >= t.AI_SPRINT,
      name .. ": sprinting with the ball is not slower than a chasing defender")
  end
end)

case("profiles: matches are deterministic and profiles / modes never share a hash", function()
  local seen = {}
  for _, prof in ipairs(profiles.ORDER) do
    for _, ctl in ipairs(profiles.CONTROL_ORDER) do
      local function run()
        local w = sim.new({ match = true, seed = 5, profile = prof, control = ctl })
        local h0 = state.hash(w)
        local nxt = random_input(3, 9, ANY)
        for _ = 1, 1500 do sim.step(w, { nxt() }) end
        return h0, state.hash(w)
      end
      local a0, a = run()
      local b0, b = run()
      T.eq(a0, b0); T.eq(a, b)
      T.ok(not seen[a0], "distinct at tick 0"); seen[a0] = true
      T.ok(not seen[a], "distinct after play"); seen[a] = true
    end
  end
end)

case("profiles: the simulation never mutates a tuning table", function()
  local before = {}
  for k, v in pairs(profiles.TUNE.classic) do before[k] = v end
  local w = live("classic", "captain")
  local nxt = random_input(1, 8, ANY)
  for _ = 1, 1200 do sim.step(w, { nxt() }) end
  for k, v in pairs(profiles.TUNE.classic) do T.eq(v, before[k], k) end
end)

case("profiles: new canonical fields are hashed", function()
  for _, f in ipairs({ "profile", "control_mode", "cmd", "cmd_tick" }) do
    local w = sim.new({ match = true, seed = 1 })
    local h = state.hash(w)
    w.match[f] = w.match[f] + 1
    T.neq(state.hash(w), h, f)
  end
  local w = sim.new({ match = true, seed = 1 })
  local h = state.hash(w)
  w.players[1].burst = 1
  T.neq(state.hash(w), h, "burst")
end)

-- --- movement -----------------------------------------------------------------------
case("classic: a relaxed double-tap sprints, also one octant off; FAST does not", function()
  local function tap(profile, gap, second)
    local w = live(profile)
    park(w, { 1 })
    place(w.players[1], 200, 112)
    w.ball.owner = 0; place(w.ball, 60, 30)
    steps(w, 0, 40)
    steps(w, R, 3); steps(w, 0, gap); steps(w, second, 2)
    return w.players[w.controlled].gait
  end
  T.eq(tap("classic", 16, R), movement.GAIT_DASH, "19 ticks apart")
  T.ok(tap("fast", 16, R) < movement.GAIT_DASH)
  T.eq(tap("classic", 5, R + D), movement.GAIT_DASH, "right then down-right")
  T.ok(tap("classic", 5, L) < movement.GAIT_DASH, "the opposite direction is no double-tap")
end)

case("classic: a burst is short, then settles into a sprint and recovers", function()
  local w = live("classic")
  park(w, { 1 })
  local h = w.players[1]
  place(h, 100, 112); own(w, 1)
  h.gait = movement.GAIT_HUSTLE
  h.last_dir_tick = w.tick
  sim.step(w, { R }) -- established direction
  h.gait = movement.GAIT_HUSTLE
  local n = 0
  for _ = 1, 100 do
    sim.step(w, { R })
    if h.gait == movement.GAIT_HUSTLE then n = n + 1 end
  end
  T.ok(n > 30 and n <= w.tune.BURST_TICKS, "burst ticks " .. n)
  T.eq(h.gait, movement.GAIT_DASH, "still sprinting")
  for _ = 1, 2 * w.tune.BURST_TICKS do sim.step(w, { R }) end
  T.eq(h.burst, 0, "recovered")
end)

-- --- control ------------------------------------------------------------------------
case("auto: CLASSIC / BALANCED never take a steering player away", function()
  for _, prof in ipairs({ "classic", "balanced" }) do
    for seed = 1, 3 do
      local w = live(prof, "auto", seed)
      local nxt = random_input(seed, 12, { [U] = true, [D] = true, [L] = true, [R] = true })
      local moved = 0
      for _ = 1, 6000 do
        local mask = nxt()
        local before = w.players[w.controlled]
        local down = before.down_timer > 0 or before.getup_timer > 0
        local phase = w.match.phase
        sim.step(w, { mask })
        -- opposing directions cancel: only a net direction is steering
        local dx, dy = movement.dir_from_mask(mask, input)
        if w.controlled ~= before.id and (dx ~= 0 or dy ~= 0) and phase == md.PHASE.PLAY
            and w.match.phase == md.PHASE.PLAY then
          moved = moved + 1
          T.ok(down or w.ball.owner == w.controlled or w.match.pass_to == w.controlled
            or w.ball.last_touch == w.controlled,
            prof .. " unexpected switch at tick " .. w.tick)
        end
      end
      T.ok(moved > 0, "control still follows possession")
    end
  end
end)

case("auto: A far from the ball still switches while steering, to the marked player", function()
  local w = live("classic")
  park(w, { 1, 4, 7 })
  place(w.players[1], 300, 60); place(w.players[4], 190, 112); place(w.players[7], 160, 112)
  freeze(w, w.players[4]); freeze(w, w.players[7])
  own(w, 7)
  w.controlled = 1
  T.eq(matchmod.switch_target(w).id, 4)
  steps(w, U, 10)
  T.eq(w.controlled, 1, "steering alone never switches")
  steps(w, U + A, balldata.AB_WINDOW + 1)
  T.eq(w.controlled, 4)
end)

case("captain: control never leaves the captain, in any profile", function()
  for _, prof in ipairs(profiles.ORDER) do
    local w = live(prof, "captain", 2)
    local nxt = random_input(4, 10, ANY)
    local mate = 0
    for _ = 1, 7000 do
      sim.step(w, { nxt() })
      T.eq(w.controlled, matchmod.captain_id(1))
      local o = w.ball.owner
      if o ~= 0 and o ~= 1 and w.players[o].team == 1 then mate = mate + 1 end
    end
    T.ok(mate > 0, "teammates play too")
  end
end)

local function captain_setup()
  local w = live("classic", "captain")
  park(w, { 1, 2 })
  place(w.players[1], 250, 150); place(w.players[2], 260, 70)
  own(w, 2)
  return w
end

case("captain: A calls for the ball and the teammate passes to the captain", function()
  local w = captain_setup()
  steps(w, A, balldata.AB_WINDOW + 1)
  T.eq(w.match.cmd, md.CMD.PASS)
  local got
  for i = 1, 90 do
    sim.step(w, { 0 })
    if w.ball.owner == 1 then got = i break end
  end
  T.ok(got, "the captain receives")
  T.eq(w.match.cmd, md.CMD.NONE, "the command is done")
end)

case("captain: B tells a teammate to shoot; out of range he carries it closer first", function()
  for _, x in ipairs({ 360, 310 }) do
    local w = captain_setup()
    place(w.players[2], x, 100); own(w, 2)
    local x0 = w.players[2].x
    steps(w, B, balldata.AB_WINDOW + 1)
    T.eq(w.match.cmd, md.CMD.SHOOT)
    local shot
    for _ = 1, 119 do
      sim.step(w, { 0 })
      if w.players[2].action == balldata.ACTION.SHOOT then shot = true break end
    end
    T.ok(shot, "teammate shoots from x=" .. x)
    if x == 310 then T.ok(w.players[2].x > x0, "carried it forward first") end
  end
end)

case("captain: A far from an opposing carrier sends a teammate, A near still tackles", function()
  local w = live("classic", "captain")
  park(w, { 1, 4, 7 })
  place(w.players[1], 200, 60); place(w.players[4], 150, 160); place(w.players[7], 240, 112)
  freeze(w, w.players[7])
  own(w, 7)
  steps(w, A, balldata.AB_WINDOW + 1)
  T.eq(w.match.cmd, md.CMD.PRESS)
  T.eq(w.players[1].slide_timer, 0, "no slide from far away")
  local d0 = ballmod.dist2(w.players[4].x, w.players[4].y, w.players[7].x, w.players[7].y)
  steps(w, 0, 40)
  T.ok(ballmod.dist2(w.players[4].x, w.players[4].y, w.players[7].x, w.players[7].y) < d0 / 2,
    "the teammate closes down")
  local w2 = live("classic", "captain")
  park(w2, { 1, 7 })
  place(w2.players[1], 226, 112); place(w2.players[7], 240, 112)
  freeze(w2, w2.players[7]); own(w2, 7)
  steps(w2, R + A, balldata.AB_WINDOW + 1)
  T.eq(w2.ball.owner, 1, "near: a normal tackle")
end)

case("captain commands do nothing in AUTO mode", function()
  for _, prof in ipairs(profiles.ORDER) do
    local w = live(prof, "auto", 3)
    local nxt = random_input(6, 8, ANY)
    for _ = 1, 3000 do
      sim.step(w, { nxt() })
      T.eq(w.match.cmd, md.CMD.NONE)
    end
  end
end)

-- --- fair pressing ------------------------------------------------------------------
case("pressing: no AI steal inside the profile's acquisition grace", function()
  for _, prof in ipairs(profiles.ORDER) do
    for seed = 1, 3 do
      local w = live(prof, "auto", seed)
      local nxt = random_input(seed, 14, { [U] = true, [D] = true, [L] = true, [R] = true })
      local steals = 0
      for _ = 1, 8000 do
        local o, settle = w.ball.owner, w.ball.settle
        sim.step(w, { nxt() })
        local n = w.ball.owner
        if o ~= 0 and n ~= 0 and n ~= o and w.players[o].team == 1 and w.players[n].team == 2 then
          steals = steals + 1
          T.ok(w.tick - settle >= w.tune.AI_SETTLE_TICKS, prof .. " steal after " .. (w.tick - settle))
        end
      end
      T.ok(steals > 0, prof .. ": the AI does win the ball (no immunity)")
    end
  end
end)

case("pressing: a CLASSIC defender stands off during the grace, then steps in", function()
  local w = live("classic")
  park(w, { 1, 7 })
  place(w.players[1], 200, 112); own(w, 1)
  place(w.players[7], 290, 112)
  local closest = math.huge
  local function gap()
    return math.sqrt(ballmod.dist2(w.players[1].x, w.players[1].y, w.players[7].x, w.players[7].y)) / 256
  end
  w.ball.settle = w.tick + 60 -- extend the grace so he has time to arrive
  for _ = 1, 100 do sim.step(w, { 0 }); closest = math.min(closest, gap()) end
  T.ok(closest >= w.tune.CONTAIN_GAP - 8, "stood off at " .. closest)
  local lost
  for _ = 1, 200 do sim.step(w, { 0 }); if w.ball.owner == 7 then lost = true break end end
  T.ok(lost, "standing still forever is punished")
end)

case("pressing: near its own goal the defence engages at once", function()
  local w = live("classic")
  park(w, { 1, 10 })
  place(w.players[1], 400, 112); place(w.players[10], 450, 112); own(w, 1)
  local closest = math.huge
  for _ = 1, 50 do
    sim.step(w, { 0 })
    closest = math.min(closest,
      math.sqrt(ballmod.dist2(w.players[1].x, w.players[1].y, w.players[10].x, w.players[10].y)) / 256)
  end
  T.ok(closest < 16, "closed to " .. closest)
end)

-- --- passing / receiving ------------------------------------------------------------
case("receiving: an open CLASSIC pass reaches its man and control goes with it", function()
  for _, d in ipairs({ { R, 290, 112 }, { R + U, 270, 60 }, { D, 200, 190 }, { L, 110, 112 } }) do
    local w = live("classic")
    park(w, { 1, 3 })
    place(w.players[1], 200, 112); own(w, 1)
    place(w.players[3], d[2], d[3]); freeze(w, w.players[3])
    steps(w, d[1] + A, 1); steps(w, d[1], balldata.AB_WINDOW)
    T.eq(w.match.pass_to, 3)
    T.eq(w.controlled, 3)
    local got
    for _ = 1, 120 do sim.step(w, { d[1] }); if w.ball.owner == 3 then got = true break end end
    T.ok(got, "received")
  end
end)

case("receiving: an early B waits for the ball and shoots first time", function()
  local function run(profile)
    local w = live(profile)
    park(w, { 1, 3 })
    place(w.players[1], 330, 112); own(w, 1)
    place(w.players[3], 410, 112); freeze(w, w.players[3])
    steps(w, R + A, 1); steps(w, R, balldata.AB_WINDOW)
    T.eq(w.controlled, 3)
    steps(w, 0, 4)
    T.eq(w.ball.owner, 0, "still rolling")
    sim.step(w, { B })
    for _ = 1, 30 do
      sim.step(w, { 0 })
      if w.players[3].action == balldata.ACTION.SHOOT then return true end
    end
    return false
  end
  T.ok(run("classic"), "buffered")
  T.ok(not run("fast"), "FAST keeps dropping early presses (rescue behaviour)")
end)

case("receiving: a buffered press never turns into a tackle when the pass is cut out", function()
  local w = live("classic")
  park(w, { 1, 3, 9 })
  place(w.players[1], 200, 112); own(w, 1)
  place(w.players[3], 320, 112); freeze(w, w.players[3])
  steps(w, R + A, 1); steps(w, R, balldata.AB_WINDOW)
  sim.step(w, { A })
  steps(w, 0, 5)
  T.ok(w.players[3].pend_a >= 0, "waiting")
  place(w.players[9], 300, 112); freeze(w, w.players[9])
  own(w, 9) -- intercepted right next to the receiver
  steps(w, 0, 6)
  T.eq(w.players[3].pend_a, -1000)
  T.eq(w.players[3].slide_timer, 0)
  T.eq(w.ball.owner, 9)
end)

case("receiving: opponents must get closer to cut out a live CLASSIC pass", function()
  local b = ballmod.new()
  b.lock_tick, b.lock_player = 0, 1
  local w = live("classic")
  local opp = w.players[9]
  opp.x, opp.y = b.x + fx.from_int(8), b.y
  T.ok(not ballmod.eligible(b, opp, 50, 3, 1, profiles.TUNE.classic))
  T.ok(ballmod.eligible(b, opp, 50, 3, 1, profiles.TUNE.fast))
  opp.x = b.x + fx.from_int(6)
  T.ok(ballmod.eligible(b, opp, 50, 3, 1, profiles.TUNE.classic), "a real interception still counts")
end)

case("shooting: CLASSIC neutral aim picks the line furthest from the keeper", function()
  local w = live("classic")
  place(w.players[1], 400, 180); own(w, 1)
  place(w.players[12], 466, 120)
  local _, vy = play.plan_shot(w, w.players[1], 0, matchmod.opp_goal_x(w, 1), false)
  local near_line = { 480 - 400, (md.MOUTH_Y1 - w.tune.SHOT_POST_IN) - 180 }
  T.ok(vy < 0 and vy > -fx.from_int(2), "near post, not across the keeper: " .. vy .. " " .. near_line[2])
end)

-- --- completion ---------------------------------------------------------------------
case("every profile x control mode finishes a whole match with a valid result", function()
  for _, prof in ipairs(profiles.ORDER) do
    for _, ctl in ipairs(profiles.CONTROL_ORDER) do
      local w = sim.new({ match = true, seed = 9, profile = prof, control = ctl })
      local nxt = random_input(8, 11, ANY)
      for _ = 1, 20000 do
        sim.step(w, { nxt() })
        if w.match.phase == md.PHASE.FULLTIME then break end
      end
      T.eq(w.match.phase, md.PHASE.FULLTIME, prof .. "/" .. ctl)
      T.ok(w.match.result >= 1 and w.match.result <= 3)
      T.eq(w.match.half, 2)
      for _, p in ipairs(w.players) do
        T.ok(p.x >= sim.X_MIN and p.x <= sim.X_MAX and p.y >= sim.Y_MIN and p.y <= sim.Y_MAX)
      end
    end
  end
end)

case("camera: CLASSIC always keeps the controlled player on screen", function()
  local geom = require("src.sim.geom")
  for _, ctl in ipairs(profiles.CONTROL_ORDER) do
    local w = live("classic", ctl, 4)
    local nxt = random_input(5, 20, ANY)
    local off = 0
    for _ = 1, 8000 do
      sim.step(w, { nxt() })
      local p = w.players[w.controlled]
      local sx = geom.pixel((geom.project(p.x, p.y, w.cam)))
      if sx < 0 or sx > 256 then off = off + 1 else off = 0 end
      T.ok(off < 90, ctl .. ": off screen for " .. off .. " ticks")
    end
  end
end)

return cases

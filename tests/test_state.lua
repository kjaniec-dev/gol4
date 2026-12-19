-- Canonical state serialization and reproducible state hashes.
-- Hash goldens computed independently (Python, exact integer arithmetic).
local T = require("tests.lib")
local state = require("src.sim.state")
local sim = require("src.sim.sim")

return {
  { name = "state: u32 mul wraps exactly at 2^32", fn = function()
    T.eq(state.u32_mul(4294967295, 4294967295), 1)
    T.eq(state.u32_mul(123456789, 987654321), 4227814277)
    T.eq(state.u32_mul(0, 12345), 0)
    T.eq(state.u32_mul(65536, 65536), 0)
  end },
  { name = "state: hash goldens (independent computation)", fn = function()
    T.eq(state.hash_hex(""), "811c9dc5")
    T.eq(state.hash_hex("gol4"), "817bd601")
    T.eq(state.hash_hex("hello world"), "57e873db")
  end },
  { name = "state: hash is stable across repeated calls", fn = function()
    local s = "the quick brown fox jumps over the lazy dog"
    T.eq(state.hash_hex(s), state.hash_hex(s))
  end },
  { name = "state: canonical serialization of a known world", fn = function()
    local w = sim.new({ seed = 0, players = 1 })
    sim.step(w, { 0 })
    -- Slow-arcade spike: format v14 adds match-only fields (profile, control mode,
    -- captain command, burst); a training world changes only the header.
    -- G5 rescue review R1: format v13 adds the keeper dive state (p.dive, inert 0
    -- in training), separate from the human slide window.
    -- G5 rescue: format v12 adds the forced AI pass receiver (p.ai_target, inert 0
    -- in training) and the live-pass block (match only).
    -- G5 F-08 delta: format v11 adds the committed AI action kind (p.ai_intent,
    -- revalidated at resolution; inert 0 in training). v10 added the AI tackle
    -- cooldown (p.ai_tackle), role gait (p.ai_gait) and acquisition grace (ball.settle).
    -- v9 added the active slide window (p.slide, always 0 in training). v8 added the
    -- physical controller input history (ctrl1), formation identity + first-half
    -- kickoff team (match block only).
    local expected = "gol4-state-v14\n"
      .. "tick=1\npaused=0\nrng=0\ncontrollers=1\ncontrolled=0\nplayers=1\nctrl1=0\nmatch=0\n"
      .. "p1.x=65536\np1.y=28672\np1.z=0\np1.vx=0\np1.vy=0\np1.vz=0\n"
      .. "p1.face=2\np1.gait=0\np1.state=0\np1.tap_dir=-1\np1.tap_tick=-1000\np1.last_dir=-1000\n"
      .. "p1.land=0\np1.mask=0\np1.rank=2\n"
      .. "p1.pend_a=-1000\np1.pend_b=-1000\np1.action=0\np1.act_timer=0\n"
      .. "p1.team=0\np1.slot=0\np1.gk=0\np1.power=0\np1.home_x=65536\np1.home_y=28672\np1.atk=0\n"
      .. "p1.ai_mask=0\np1.ai_tx=65536\np1.ai_ty=28672\np1.ai_decide=-1000\n"
      .. "p1.ai_rel=0\np1.ai_hold=0\np1.ai_action=0\np1.ai_tackle=-1000\np1.ai_gait=0\np1.ai_intent=0\np1.ai_target=0\n"
      .. "p1.down=0\np1.getup=0\np1.slide=0\np1.dive=0\n"
      .. "ball.x=65536\nball.y=22528\nball.z=0\nball.vx=0\nball.vy=0\nball.vz=0\n"
      .. "ball.owner=0\nball.state=0\nball.touch=0\nball.lock_player=0\nball.lock_tick=-1000\n"
      .. "ball.wet=0\nball.electrified=0\nball.buried=0\nball.out_side=0\nball.out_tick=-1000\n"
      .. "ball.out_x=0\nball.out_y=0\nball.out_z=0\nball.out_player=0\nball.last_touch=0\nball.settle=-1000\n"
      .. "ball.line_side=0\nball.line_tick=-1000\nball.line_y=0\nball.line_z=0\n"
      .. "cam.x=65536\ncam.y=4608\n"
    T.eq(state.serialize(w), expected)
  end },
  { name = "state: canonical hash golden for known world", fn = function()
    local w = sim.new({ seed = 0, players = 1 })
    sim.step(w, { 0 })
    -- v14 (slow-arcade spike): training changes only the header line.
    -- v13 (G5 rescue review R1): v12 + dive (inert in training).
    -- Independently re-verified with exact-integer Python (FNV-1a-add).
    T.eq(state.hash(w), "c3cec99a")
  end },
  { name = "state: stripping v13 additions reproduces the v12 hash (G1-G4 unchanged)", fn = function()
    local w = sim.new({ seed = 0, players = 1 })
    sim.step(w, { 0 })
    local s = state.serialize(w)
    local out = {}
    for line in s:gmatch("[^\n]+") do
      if line == "gol4-state-v14" then
        out[#out + 1] = "gol4-state-v12"
      elseif not line:match("^p%d+%.dive=") then
        out[#out + 1] = line
      end
    end
    local v12 = table.concat(out, "\n") .. "\n"
    T.eq(state.hash_hex(v12), "99ab01ae", "v12 behavior must be byte-identical under v13")
  end },
  { name = "state: stripping v12 additions reproduces the v11 hash (G1-G4 unchanged)", fn = function()
    local w = sim.new({ seed = 0, players = 1 })
    sim.step(w, { 0 })
    local s = state.serialize(w)
    local out = {}
    for line in s:gmatch("[^\n]+") do
      if line == "gol4-state-v14" then
        out[#out + 1] = "gol4-state-v11"
      elseif not line:match("^p%d+%.ai_target=") and not line:match("^p%d+%.dive=") then
        out[#out + 1] = line
      end
    end
    local v11 = table.concat(out, "\n") .. "\n"
    T.eq(state.hash_hex(v11), "3a3450cd", "v11 behavior must be byte-identical under v12")
  end },
  { name = "state: serialization is integer-only and order-stable", fn = function()
    local w = sim.new({ seed = 7, players = 4 })
    sim.step(w, { 8, 4, 16, 32 })
    local s1 = state.serialize(w)
    local s2 = state.serialize(w)
    T.eq(s1, s2)
    for line in s1:gmatch("[^\n]+") do
      if line ~= "gol4-state-v14" then
        T.ok(line:match("=%-?%d+$"), "non-integer value in line: " .. line)
      end
    end
    -- players appear in ascending id order
    local i1 = s1:find("p1.x", 1, true)
    local i2 = s1:find("p2.x", 1, true)
    local i3 = s1:find("p3.x", 1, true)
    local i4 = s1:find("p4.x", 1, true)
    T.ok(i1 and i2 and i3 and i4 and i1 < i2 and i2 < i3 and i3 < i4)
  end },
  { name = "state: rng state is part of the hash", fn = function()
    local w = sim.new({ seed = 7, players = 1 })
    local h0 = state.hash(w)
    sim.roll(w, 6)
    T.neq(state.hash(w), h0)
  end },
  -- F-01: run_rank is future-affecting (drives speed) and must be canonical.
  { name = "state: different run ranks hash differently BEFORE movement (F-01)", fn = function()
    for _, pair in ipairs({ { "A", "B" }, { "A", "D" }, { "B", "C" }, { "C", "D" } }) do
      local a = sim.new({ seed = 1, players = 1, ranks = { pair[1] } })
      local b = sim.new({ seed = 1, players = 1, ranks = { pair[2] } })
      T.eq(a.tick, 0)
      T.eq(b.tick, 0)
      T.neq(state.hash(a), state.hash(b),
        "ranks " .. pair[1] .. " vs " .. pair[2] .. " must not collide at tick 0")
    end
  end },
  { name = "state: identical rank configuration is deterministic (F-01)", fn = function()
    local a = sim.new({ seed = 5, players = 4, ranks = { "A", "B", "C", "D" } })
    local b = sim.new({ seed = 5, players = 4, ranks = { "A", "B", "C", "D" } })
    T.eq(state.hash(a), state.hash(b))
    T.eq(state.serialize(a), state.serialize(b))
  end },
  { name = "state: different ranks diverge under identical inputs (F-01)", fn = function()
    local input = require("src.sim.input")
    local function play(rank)
      local w = sim.new({ seed = 1, players = 1, ranks = { rank } })
      local tl = input.timeline(40, 1, { { tick = 1, player = 1, mask = input.mask({ "right" }) } })
      for t = 1, 40 do sim.step(w, tl[t]) end
      return w
    end
    T.neq(state.hash(play("A")), state.hash(play("D")))
  end },
  { name = "state: run_rank serialized as a stable integer code (F-01)", fn = function()
    local w = sim.new({ seed = 0, players = 1, ranks = { "C" } })
    T.ok(state.serialize(w):find("p1.rank=3", 1, true), "rank C must serialize as code 3")
  end },
  { name = "state: invalid run rank rejected at world creation (F-01)", fn = function()
    T.throws(function() sim.new({ players = 1, ranks = { "Z" } }) end)
    T.throws(function() sim.new({ players = 1, ranks = { 1 } }) end)
    T.throws(function() sim.new({ players = 2, ranks = { "A", "E" } }) end)
  end },
  -- G4: every future-affecting ball field must be canonical (changing it changes
  -- the hash). Render-only previous positions (px,py,pz) are intentionally excluded.
  { name = "state: every future-affecting ball field is hashed (G4)", fn = function()
    local fields = { "x", "y", "z", "vx", "vy", "vz", "owner", "state",
      "touch_timer", "lock_player", "lock_tick", "wet", "electrified", "buried",
      "out_side", "out_tick", "out_x", "out_y", "out_z", "out_player", "last_touch", "settle" }
    for _, f in ipairs(fields) do
      local w = sim.new({ seed = 1, players = 1 })
      local h0 = state.hash(w)
      w.ball[f] = w.ball[f] + 1
      T.neq(state.hash(w), h0, "ball." .. f .. " must be canonical")
    end
  end },
  { name = "state: render-only ball previous positions are NOT hashed (G4)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local h0 = state.hash(w)
    w.ball.px, w.ball.py, w.ball.pz = w.ball.px + 999, w.ball.py + 999, 999
    T.eq(state.hash(w), h0, "px/py/pz are derived render state, excluded")
  end },
  { name = "state: player action-intent fields are hashed (G4)", fn = function()
    for _, f in ipairs({ "pend_a", "pend_b", "action", "action_timer" }) do
      local w = sim.new({ seed = 1, players = 1 })
      local h0 = state.hash(w)
      w.players[1][f] = w.players[1][f] + 1
      T.neq(state.hash(w), h0, "p1." .. f .. " must be canonical")
    end
  end },
  -- F-07: the active slide window drives committed movement + steal checks, so
  -- it is future-affecting and must be canonical.
  { name = "state: the active slide window is hashed (F-07)", fn = function()
    local w = sim.new({ seed = 1, match = true })
    local h0 = state.hash(w)
    w.players[1].slide_timer = w.players[1].slide_timer + 1
    T.neq(state.hash(w), h0, "p1.slide_timer must be canonical")
  end },
  -- F-08: the AI tackle-cooldown stamp, desired role gait and ball acquisition
  -- grace all gate future AI decisions / movement, so they must be canonical.
  { name = "state: AI fairness fields are hashed (F-08)", fn = function()
    for _, f in ipairs({ "ai_tackle", "ai_gait", "ai_intent" }) do
      local w = sim.new({ seed = 1, match = true })
      local h0 = state.hash(w)
      w.players[7][f] = w.players[7][f] + 1
      T.neq(state.hash(w), h0, "p7." .. f .. " must be canonical")
    end
    local w = sim.new({ seed = 1, match = true })
    local h0 = state.hash(w)
    w.ball.settle = w.ball.settle + 1
    T.neq(state.hash(w), h0, "ball.settle must be canonical")
  end },
  { name = "state: AI fairness fields are inert in training (F-08)", fn = function()
    local w = sim.new({ seed = 1, players = 2 })
    for _ = 1, 60 do sim.step(w, { 8, 8 }) end
    for _, p in ipairs(w.players) do
      T.eq(p.ai_tackle, -1000, "training never stamps an AI tackle")
      T.eq(p.ai_gait, 0, "training never sets an AI role gait")
      T.eq(p.ai_intent, 0, "training never commits an AI action intent")
    end
    T.eq(w.ball.settle, -1000, "training never stamps acquisition grace")
  end },
  -- G5 review F-04: physical controller history is future-affecting (START edges)
  -- and must be canonical; it must be a COPY, never the caller-owned mask array.
  { name = "state: controller input history is hashed (F-04)", fn = function()
    local w = sim.new({ seed = 1, match = true })
    local h0 = state.hash(w)
    w._ctrl_prev[1] = w._ctrl_prev[1] + 64 -- a held START changes future edges
    T.neq(state.hash(w), h0, "ctrl history must be canonical")
  end },
  { name = "state: controller history is a copy, not the caller array (F-04)", fn = function()
    local input = require("src.sim.input")
    local w = sim.new({ seed = 1, match = true })
    local masks = { 0 }
    sim.step(w, masks)
    masks[1] = input.mask({ "start" }) -- caller mutates its own array afterwards
    T.eq(w._ctrl_prev[1], 0, "world must not alias the caller-owned mask array")
  end },
  { name = "state: formation identity is hashed (F-04 audit)", fn = function()
    local w1 = sim.new({ seed = 1, match = true })
    local w2 = sim.new({ seed = 1, match = true })
    -- replace the team table (do not mutate the shared roster config)
    w2.match.teams[1] = { formation = "1-2-2" }
    T.neq(state.hash(w1), state.hash(w2), "formation identity must be canonical")
  end },
  { name = "state: first-half kickoff team is hashed (F-05)", fn = function()
    local w = sim.new({ seed = 1, match = true })
    local h0 = state.hash(w)
    w.match.first_kick_team = 2
    T.neq(state.hash(w), h0, "first_kick_team must be canonical")
  end },
  -- G5 review F-04: every numeric simulation field must be an integer during a
  -- representative full match (AI midpoints use explicit integer halving, so no
  -- fractional Q8.8 value can hide from integer serialization).
  { name = "state: all sim fields integer-only across a full match (F-04)", fn = function()
    local function check_integers(w, where)
      local seen = {}
      local function walk(t, path)
        if seen[t] then return end
        seen[t] = true
        for k, v in pairs(t) do
          if type(v) == "number" then
            T.ok(v == math.floor(v),
              "non-integer field " .. path .. "." .. tostring(k) .. "=" .. tostring(v) .. " at " .. where)
          elseif type(v) == "table" then
            walk(v, path .. "." .. tostring(k))
          end
        end
      end
      walk(w, "world")
    end
    local w = sim.new({ seed = 3, match = true })
    check_integers(w, "tick0")
    for t = 1, 20000 do
      sim.step(w, { 0 })
      if t % 250 == 0 then check_integers(w, "tick" .. t) end
      if w.match.phase == 5 then break end
    end
    check_integers(w, "fulltime")
    T.eq(w.match.phase, 5, "reached full time")
  end },
  { name = "state: AI target midpoints are exact integers (F-04)", fn = function()
    local w = sim.new({ seed = 2, match = true })
    for _ = 1, 3000 do
      sim.step(w, { 0 })
      for _, p in ipairs(w.players) do
        T.eq(p.ai_tx, math.floor(p.ai_tx), "ai_tx integer")
        T.eq(p.ai_ty, math.floor(p.ai_ty), "ai_ty integer")
      end
    end
  end },
}
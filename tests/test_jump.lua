-- G3 jump tests: A+B activation, fixed-point Z trajectory (gravity, apex, air
-- time), directional / dashing takeoff, ground independence from elevation,
-- landing crouch + recovery, camera following ground (not jump height), and
-- deterministic jump replays. Jump constants are PROVISIONAL (ESTIMATED); the
-- apex/air-time below are DERIVED from the discrete integration, not measured.
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local movement = require("src.data.movement")
local state = require("src.sim.state")

local function step(w, mask) sim.step(w, { mask }) end

-- Provisional derived trajectory (JUMP_VZ=3.0, GRAVITY=0.25, discrete integrate):
local DERIVED_APEX = 4224   -- 16.5 px
local DERIVED_AIRTIME = 22  -- ticks airborne

local function jump_world(ticks)
  local w = sim.new({ seed = 1, players = 1 })
  local apex, air = 0, 0
  for t = 1, ticks do
    step(w, (t == 1) and input.mask({ "a", "b" }) or 0)
    local p = w.players[1]
    if p.z > apex then apex = p.z end
    if p.z > 0 or p.vz ~= 0 then air = air + 1 end
  end
  return w, apex, air
end

return {
  { name = "jump: A+B leaves the ground with upward velocity", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, input.mask({ "a", "b" }))
    local p = w.players[1]
    T.ok(p.z > 0, "must be airborne")
    T.eq(p.state, movement.STATE.JUMP)
    T.ok(p.vz ~= 0)
  end },

  { name = "jump: A alone or B alone does not jump", fn = function()
    for _, m in ipairs({ input.mask({ "a" }), input.mask({ "b" }) }) do
      local w = sim.new({ seed = 1, players = 1 })
      step(w, m)
      T.eq(w.players[1].z, 0)
      T.eq(w.players[1].state, movement.STATE.IDLE)
    end
  end },

  { name = "jump: trajectory apex and air time (provisional derived)", fn = function()
    local _, apex, air = jump_world(60)
    T.eq(apex, DERIVED_APEX)
    T.eq(air, DERIVED_AIRTIME)
  end },

  { name = "jump: gravity decelerates ascent then accelerates descent", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, input.mask({ "a", "b" }))
    local vz_prev = w.players[1].vz
    local saw_apex = false
    for _ = 1, 30 do
      step(w, 0)
      local p = w.players[1]
      if p.z == 0 and p.vz == 0 then break end
      T.ok(p.vz < vz_prev, "vz must decrease by gravity each tick")
      if vz_prev > 0 and p.vz <= 0 then saw_apex = true end
      vz_prev = p.vz
    end
    T.ok(saw_apex, "must pass through an apex")
  end },

  { name = "jump: lands at z=0 and enters the landing crouch", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local landed = false
    for t = 1, 60 do
      step(w, (t == 1) and input.mask({ "a", "b" }) or 0)
      local p = w.players[1]
      if t > 1 and p.z == 0 and p.land_timer > 0 then
        landed = true
        T.eq(p.land_timer, movement.LAND_TICKS)
        T.eq(p.state, movement.STATE.LAND)
        T.eq(p.vz, 0)
        break
      end
    end
    T.ok(landed, "must land")
  end },

  { name = "jump: landing recovery returns to idle and allows jumping again", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    for t = 1, 60 do step(w, (t == 1) and input.mask({ "a", "b" }) or 0) end
    local p = w.players[1]
    T.eq(p.z, 0)
    T.eq(p.land_timer, 0)
    T.eq(p.state, movement.STATE.IDLE)
    -- can jump again after recovery
    step(w, input.mask({ "a", "b" }))
    T.ok(w.players[1].z > 0)
  end },

  { name = "jump: cannot re-jump during landing recovery", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    -- run until just after landing (land_timer active)
    for t = 1, 60 do
      step(w, (t == 1) and input.mask({ "a", "b" }) or 0)
      if t > 1 and w.players[1].land_timer > 0 then break end
    end
    T.ok(w.players[1].land_timer > 0)
    step(w, input.mask({ "a", "b" }))
    T.eq(w.players[1].z, 0, "must stay grounded during recovery")
  end },

  { name = "jump: no double jump in mid-air (MV-05 blocked/unconfirmed)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    step(w, input.mask({ "a", "b" }))
    for _ = 1, 4 do step(w, 0) end
    local vz_before = w.players[1].vz
    step(w, input.mask({ "a", "b" })) -- second A+B while airborne
    -- vz must keep falling by gravity, NOT reset to JUMP_VZ
    T.eq(w.players[1].vz, vz_before - movement.JUMP_GRAVITY)
    T.ok(w.players[1].vz < movement.JUMP_VZ)
  end },

  { name = "jump: directional jump carries horizontal movement", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local x0 = w.players[1].x
    for t = 1, 10 do
      step(w, (t == 1) and input.mask({ "right", "a", "b" }) or input.mask({ "right" }))
    end
    local p = w.players[1]
    T.ok(p.x > x0, "directional jump must move horizontally")
    T.ok(p.z > 0, "still airborne at tick 10")
  end },

  { name = "jump: dashing jump carries dash momentum", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    -- double-tap dash right
    step(w, input.mask({ "right" }))
    step(w, 0)
    step(w, input.mask({ "right" }))
    for _ = 1, 8 do step(w, input.mask({ "right" })) end
    local dash_vx = w.players[1].vx
    T.eq(dash_vx, movement.tier_speed(movement.GAIT_DASH, w.players[1].run_rank))
    step(w, input.mask({ "right", "a", "b" })) -- jump while dashing
    T.eq(w.players[1].vx, dash_vx, "dashing jump keeps dash speed")
    T.ok(w.players[1].z > 0)
  end },

  { name = "jump: ground position is independent of sprite elevation", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local x0, y0 = w.players[1].x, w.players[1].y
    for t = 1, 10 do step(w, (t == 1) and input.mask({ "a", "b" }) or 0) end
    local p = w.players[1]
    T.ok(p.z > 0, "airborne")
    T.eq(p.x, x0, "straight-up jump does not change ground x")
    T.eq(p.y, y0, "straight-up jump does not change ground y")
  end },

  { name = "jump: camera follows ground, not jump height (straight-up jump)", fn = function()
    local w = sim.new({ seed = 1, players = 1 })
    local cx, cy = w.cam.x, w.cam.y
    for t = 1, 40 do step(w, (t == 1) and input.mask({ "a", "b" }) or 0) end
    T.eq(w.cam.x, cx, "camera must not move for a straight-up jump")
    T.eq(w.cam.y, cy)
  end },

  { name = "jump: deterministic jump replay (same seed+inputs => same hash)", fn = function()
    local function play()
      local w = sim.new({ seed = 9, players = 1 })
      local tl = input.timeline(80, 1, {
        { tick = 1, player = 1, mask = input.mask({ "right" }) },
        { tick = 3, player = 1, mask = 0 },
        { tick = 5, player = 1, mask = input.mask({ "right" }) },
        { tick = 15, player = 1, mask = input.mask({ "right", "a", "b" }) },
        { tick = 16, player = 1, mask = input.mask({ "right" }) },
        { tick = 60, player = 1, mask = 0 },
      })
      for t = 1, 80 do sim.step(w, tl[t]) end
      return w
    end
    T.eq(state.hash(play()), state.hash(play()))
  end },
}

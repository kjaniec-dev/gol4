-- G3 animation tests: directional sprite set integrity, facing->view/flip,
-- state->animation, frame cadence, state transitions driven by the sim, and
-- render-side elevation / pause stability. Pure / headless (no LÖVE drawing).
local T = require("tests.lib")
local sim = require("src.sim.sim")
local input = require("src.sim.input")
local movement = require("src.data.movement")
local sprites = require("src.render.sprites")
local draw = require("src.render.draw")

local function step(w, mask) sim.step(w, { mask }) end

local cases = {}

cases[#cases + 1] = { name = "animation: directional set validates (5 views x idle/walk/run/jump/land)", fn = function()
  T.ok(sprites.validate())
  for _, view in ipairs({ "front", "back", "side", "frontdiag", "backdiag" }) do
    for _, anim in ipairs({ "idle", "walk", "run", "jump", "land" }) do
      T.ok(sprites.POSES[view][anim], "missing " .. view .. "/" .. anim)
      T.ok(#sprites.POSES[view][anim] >= 1)
    end
    T.eq(#sprites.POSES[view].walk, 2, "walk needs alternation frames")
    T.eq(#sprites.POSES[view].run, 2, "run needs alternation frames")
  end
end }

cases[#cases + 1] = { name = "animation: directional poses are distinct (not one rotated front sprite)", fn = function()
  local front = sprites.POSES.front.idle[1]
  local back = sprites.POSES.back.idle[1]
  local side = sprites.POSES.side.idle[1]
  T.neq(table.concat(front), table.concat(back))
  T.neq(table.concat(front), table.concat(side))
  -- back view shows no eye whites (back of head); front does
  local function has(map, ch)
    for _, row in ipairs(map) do if row:find(ch, 1, true) then return true end end
    return false
  end
  T.ok(has(front, "w"), "front must show eyes")
  T.ok(not has(back, "w"), "back must not show eyes")
end }

cases[#cases + 1] = { name = "animation: facing octant maps to view + flip for all 8 directions", fn = function()
  local expect = {
    [0] = { "side", false }, [1] = { "frontdiag", false }, [2] = { "front", false },
    [3] = { "frontdiag", true }, [4] = { "side", true }, [5] = { "backdiag", true },
    [6] = { "back", false }, [7] = { "backdiag", false },
  }
  for oct = 0, 7 do
    local view, flip = sprites.view_for_face(oct)
    T.eq(view, expect[oct][1], "view for octant " .. oct)
    T.eq(flip, expect[oct][2], "flip for octant " .. oct)
  end
end }

cases[#cases + 1] = { name = "animation: movement state maps to animation", fn = function()
  T.eq(sprites.anim_for_state(movement.STATE.IDLE), "idle")
  T.eq(sprites.anim_for_state(movement.STATE.WALK), "walk")
  T.eq(sprites.anim_for_state(movement.STATE.DASH), "run")
  T.eq(sprites.anim_for_state(movement.STATE.HUSTLE), "run")
  T.eq(sprites.anim_for_state(movement.STATE.JUMP), "jump")
  T.eq(sprites.anim_for_state(movement.STATE.LAND), "land")
end }

cases[#cases + 1] = { name = "animation: walk/run cadence alternates; hustle runs faster than dash", fn = function()
  T.eq(sprites.frame_index("walk", 0, 1), 0)
  T.eq(sprites.frame_index("walk", 6, 1), 1)
  T.eq(sprites.frame_index("walk", 12, 1), 0)
  T.eq(sprites.frame_index("run", 0, 2), 0)
  T.eq(sprites.frame_index("run", 4, 2), 1)   -- dash cadence 4
  T.eq(sprites.frame_index("run", 3, 3), 1)   -- hustle cadence 3 (faster)
  T.eq(sprites.frame_index("idle", 99, 0), 0)
  T.eq(sprites.frame_index("jump", 99, 0), 0)
end }

cases[#cases + 1] = { name = "animation: frame_for returns a valid map and flip", fn = function()
  local p = { face = 4, state = movement.STATE.WALK, gait = 1 }
  local map, flip = sprites.frame_for(p, 6)
  T.eq(#map, sprites.H)
  T.eq(flip, true, "left-facing flips")
end }

cases[#cases + 1] = { name = "animation: sim drives idle->walk->dash->hustle->jump->land->idle", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local p = w.players[1]
  T.eq(p.state, movement.STATE.IDLE)
  -- walk (hold briefly; the double-tap window is measured from the first press)
  for _ = 1, 4 do step(w, input.mask({ "right" })) end
  T.eq(p.state, movement.STATE.WALK)
  T.eq(sprites.anim_for_state(p.state), "walk")
  -- dash (release + press within the tap window)
  step(w, 0); step(w, input.mask({ "right" }))
  for _ = 1, 6 do step(w, input.mask({ "right" })) end
  T.eq(p.state, movement.STATE.DASH)
  -- hustle (double-tap again within the window)
  step(w, 0); step(w, input.mask({ "right" }))
  for _ = 1, 6 do step(w, input.mask({ "right" })) end
  T.eq(p.state, movement.STATE.HUSTLE)
  T.eq(sprites.anim_for_state(p.state), "run")
  -- jump
  step(w, input.mask({ "right", "a", "b" }))
  T.eq(p.state, movement.STATE.JUMP)
  T.eq(sprites.anim_for_state(p.state), "jump")
  -- fall until landing crouch
  local saw_land = false
  for _ = 1, 40 do
    step(w, input.mask({ "right" }))
    if p.state == movement.STATE.LAND then saw_land = true; break end
  end
  T.ok(saw_land, "must reach landing crouch")
  T.eq(sprites.anim_for_state(p.state), "land")
  -- recover to a grounded state
  for _ = 1, movement.LAND_TICKS + 2 do step(w, 0) end
  T.eq(p.z, 0)
  T.ok(p.state == movement.STATE.IDLE or p.state == movement.STATE.WALK)
end }

cases[#cases + 1] = { name = "animation: elevation lifts the sprite but not the ground shadow", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  for t = 1, 10 do step(w, (t == 1) and input.mask({ "a", "b" }) or 0) end
  local p = w.players[1]
  local cam = { x = w.cam.x, y = w.cam.y }
  local gx, gy = draw.player_screen_pos(p, cam, 1)
  local zpx = draw.player_elevation_px(p, 1)
  T.ok(zpx > 0, "airborne elevation must be positive")
  -- ground screen position is independent of z (shadow stays put)
  local grounded = { px = p.px, py = p.py, x = p.x, y = p.y, pz = 0, z = 0 }
  local gx0, gy0 = draw.player_screen_pos(grounded, cam, 1)
  T.eq(gx, gx0)
  T.eq(gy, gy0)
end }

cases[#cases + 1] = { name = "animation: pause freezes the animation frame (stable presentation)", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  for _ = 1, 20 do step(w, input.mask({ "right" })) end
  step(w, input.mask({ "start" })) -- pause mid-walk
  T.ok(w.paused)
  local tick0 = w.tick
  local f0 = sprites.frame_index(sprites.anim_for_state(w.players[1].state), tick0, w.players[1].gait)
  for _ = 1, 10 do step(w, input.mask({ "right" })) end -- paused ticks do not advance
  T.eq(w.tick, tick0)
  local f1 = sprites.frame_index(sprites.anim_for_state(w.players[1].state), w.tick, w.players[1].gait)
  T.eq(f0, f1, "animation frame must not advance while paused")
end }

return cases

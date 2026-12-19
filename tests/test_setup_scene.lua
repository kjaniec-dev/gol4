-- Match setup screen and the between-match flow (slow-arcade spike): choose a
-- profile / control mode, start, rematch, change settings without restarting.
local T = require("tests.lib")
local md = require("src.data.match")
local profiles = require("src.data.profiles")

local MODS = { "src.scenes.setup", "src.scenes.match" }

local function with_scenes(fn)
  local down = {}
  local stub = {
    keyboard = { isDown = function(k) return down[k] == true end },
    joystick = { getJoysticks = function() return {} end },
  }
  for _, m in ipairs(MODS) do package.loaded[m] = nil end
  _G.love = stub
  local setup, match = require("src.scenes.setup"), require("src.scenes.match")
  local function tap(scene, key) -- one physical press; returns the scene change, if any
    down[key] = true
    scene.keypressed(key)
    local a = scene.update(1 / 60)
    down[key] = nil
    local b = scene.update(1 / 60)
    return a or b
  end
  local ok, err = pcall(fn, setup, match, tap, down)
  _G.love = nil
  for _, m in ipairs(MODS) do package.loaded[m] = nil end
  if not ok then error(err, 0) end
end

return {
  { name = "setup: opens on CLASSIC + AUTO and START plays it", fn = function()
    with_scenes(function(setup, match, tap)
      setup.load()
      T.eq(setup.selection.profile, "classic")
      T.eq(setup.selection.control, "auto")
      T.eq(tap(setup, "return"), "match")
      match.load()
      T.eq(match.world().match.profile, profiles.CODE.classic)
      T.eq(match.world().match.control_mode, profiles.CONTROL.auto)
    end)
  end },
  { name = "setup: left/right cycle the profile and control mode, A walks to START", fn = function()
    with_scenes(function(setup, match, tap)
      setup.load()
      tap(setup, "right"); T.eq(setup.selection.profile, "balanced")
      tap(setup, "right"); T.eq(setup.selection.profile, "fast")
      tap(setup, "right"); T.eq(setup.selection.profile, "classic")
      tap(setup, "left"); T.eq(setup.selection.profile, "fast")
      T.eq(tap(setup, "z"), nil)
      T.eq(setup.row(), "control")
      tap(setup, "right"); T.eq(setup.selection.control, "captain")
      tap(setup, "z"); T.eq(setup.row(), "start")
      T.eq(tap(setup, "z"), "match")
      match.load()
      T.eq(match.world().match.profile, profiles.CODE.fast)
      T.eq(match.world().match.control_mode, profiles.CONTROL.captain)
    end)
  end },
  { name = "setup: a button held from the previous screen does nothing", fn = function()
    with_scenes(function(setup, match, _, down)
      down["return"] = true
      setup.load()
      T.eq(setup.update(1 / 60), nil)
      match.load()
      for _ = 1, 5 do match.update(1 / 60) end
      T.ok(not match.world().paused, "held START does not pause the new match")
      down["return"] = nil
      match.update(1 / 60)
      down["return"] = true
      match.keypressed("return")
      match.update(1 / 60)
      T.ok(match.world().paused, "a fresh START does")
    end)
  end },
  { name = "full time: A rematches with the same settings, B returns to setup", fn = function()
    with_scenes(function(setup, match, tap)
      setup.load()
      setup.selection.profile, setup.selection.control = "balanced", "captain"
      match.load()
      local first = match.world()
      first.match.phase = md.PHASE.FULLTIME
      T.eq(tap(match, "z"), nil)
      local second = match.world()
      T.ok(second ~= first, "new match")
      T.eq(second.match.profile, profiles.CODE.balanced)
      T.eq(second.match.control_mode, profiles.CONTROL.captain)
      T.eq(second.match.score[1] + second.match.score[2], 0)
      T.neq(second.rng.s, first.rng.s, "a rematch is not the same match again")
      second.match.phase = md.PHASE.FULLTIME
      T.eq(tap(match, "x"), "setup")
      setup.load()
      T.eq(setup.selection.profile, "balanced", "the selection is remembered")
      tap(setup, "right")
      T.eq(tap(setup, "return"), "match")
      match.load()
      T.eq(match.world().match.profile, profiles.CODE.fast)
      T.eq(match.update(1 / 60), nil, "stays in the match")
    end)
  end },
  { name = "pause: B leaves for setup; B during play never does", fn = function()
    with_scenes(function(_, match, tap)
      match.load()
      T.eq(tap(match, "x"), nil)
      tap(match, "return")
      T.ok(match.world().paused)
      T.eq(tap(match, "x"), "setup")
    end)
  end },
  { name = "readability: the A-button target is pure and matches the pass", fn = function()
    with_scenes(function()
      local draw = require("src.render.draw")
      local sim = require("src.sim.sim")
      local state = require("src.sim.state")
      local w = sim.new({ match = true, seed = 1, profile = "classic" })
      for _ = 1, 62 do sim.step(w, { 5 }) end -- up + left (a forward is there), live play
      local h = state.hash(w)
      local t = draw.action_target(w)
      T.eq(state.hash(w), h, "marker never touches the simulation")
      T.ok(t, "somebody is marked")
      sim.step(w, { 5 + 16 })
      for _ = 1, 3 do sim.step(w, { 5 }) end
      T.eq(w.match.pass_to, t.id, "the marked player gets the pass")
      T.eq(draw.mode_label(w.match), "CLASSIC / AUTO")
    end)
  end },
}

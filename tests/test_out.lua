-- G4 review remediation F-03: reliable out-of-play boundary-event contract
-- for G5. The FIRST boundary crossing is recorded deterministically (side,
-- clamped crossing position, elevation, tick, last-touch player); a pending
-- event is never overwritten or silently lost before explicit consumption;
-- corner crossings resolve deterministically (goal-line side wins); all
-- future-affecting fields are canonical. No set pieces / rules here (G5).
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local sim = require("src.sim.sim")
local ballmod = require("src.sim.ball")
local balldata = require("src.data.ball")
local state = require("src.sim.state")
local pitch = require("src.data.pitch")

local function free_ball(x, y, vx, vy, vz)
  local b = ballmod.new()
  b.x, b.y = fx.from_int(x), fx.from_int(y)
  b.z = 0
  b.vx, b.vy, b.vz = vx or 0, vy or 0, vz or 0
  return b
end

local cases = {}

cases[#cases + 1] = { name = "out F-03: first crossing records the full event contract", fn = function()
  local b = free_ball(pitch.PLAY_X1 - 2, 112, 0, 0, 0)
  ballmod.kick(b, 3, 1, 0, fx.from_int(3), 0, 1) -- kicker 3 is the last toucher
  ballmod.step_free(b, 7)
  T.eq(b.out_side, balldata.OUT.RIGHT)
  T.eq(b.out_tick, 7)
  T.eq(b.out_x, fx.from_int(pitch.PLAY_X1), "crossing x is the clamped boundary position")
  T.eq(b.out_y, fx.from_int(112))
  T.eq(b.out_z, 0)
  T.eq(b.out_player, 3, "last-touch player identity recorded")
end }

cases[#cases + 1] = { name = "out F-03: an airborne crossing records the ball elevation", fn = function()
  local b = free_ball(pitch.PLAY_X1 - 2, 112, fx.from_int(3), 0, balldata.FLOAT_VZ)
  b.z = fx.from_int(4)
  ballmod.step_free(b, 7)
  T.eq(b.out_side, balldata.OUT.RIGHT)
  T.ok(b.out_z > 0, "elevation at the crossing tick recorded")
  T.eq(b.out_z, b.z)
end }

cases[#cases + 1] = { name = "out F-03: a pending event is never overwritten", fn = function()
  local b = free_ball(pitch.PLAY_X1 - 2, 112, 0, 0, 0)
  ballmod.kick(b, 3, 1, 0, fx.from_int(3), 0, 1)
  ballmod.step_free(b, 7) -- first crossing: RIGHT @ 7 by player 3
  -- repeated boundary contacts (another kicker pushes it out again) must NOT
  -- overwrite the pending event
  ballmod.kick(b, 2, 1, 0, fx.from_int(3), 0, 8)
  ballmod.step_free(b, 9)
  ballmod.kick(b, 4, 1, 0, fx.from_int(3), 0, 10)
  ballmod.step_free(b, 11)
  T.eq(b.out_side, balldata.OUT.RIGHT, "first crossing side kept")
  T.eq(b.out_tick, 7, "first crossing tick kept")
  T.eq(b.out_player, 3, "first crossing last-touch kept")
  -- possession changes and kicks must not silently drop the pending event
  ballmod.give(b, 1)
  T.eq(b.out_side, balldata.OUT.RIGHT, "give does not clear the pending event")
  ballmod.kick(b, 1, -1, 0, fx.from_int(3), 0, 12)
  T.eq(b.out_side, balldata.OUT.RIGHT, "kick does not clear the pending event")
  T.eq(b.out_tick, 7)
end }

cases[#cases + 1] = { name = "out F-03: consume resets the hook and allows a fresh crossing", fn = function()
  local b = free_ball(pitch.PLAY_X1 - 2, 112, 0, 0, 0)
  ballmod.kick(b, 3, 1, 0, fx.from_int(3), 0, 1)
  ballmod.step_free(b, 7)
  local ev = ballmod.consume_out(b)
  T.ok(ev, "pending event consumable")
  T.eq(ev.side, balldata.OUT.RIGHT)
  T.eq(ev.tick, 7)
  T.eq(ev.x, fx.from_int(pitch.PLAY_X1))
  T.eq(ev.y, fx.from_int(112))
  T.eq(ev.z, 0)
  T.eq(ev.player, 3)
  T.eq(b.out_side, balldata.OUT.NONE, "hook reset after consumption")
  T.eq(b.out_tick, -1000)
  T.eq(b.out_player, 0)
  T.eq(b.out_x, 0)
  T.eq(b.out_y, 0)
  T.eq(b.out_z, 0)
  T.eq(ballmod.consume_out(b), nil, "second consume yields nothing")
  -- a later crossing records a fresh event
  ballmod.kick(b, 4, 1, 0, fx.from_int(3), 0, 12)
  ballmod.step_free(b, 13)
  T.eq(b.out_side, balldata.OUT.RIGHT)
  T.eq(b.out_tick, 13)
  T.eq(b.out_player, 4)
end }

cases[#cases + 1] = { name = "out F-03: consume with no pending event returns nil", fn = function()
  local b = ballmod.new()
  T.eq(ballmod.consume_out(b), nil)
end }

cases[#cases + 1] = { name = "out F-03: corner crossings resolve to the goal-line side", fn = function()
  -- PROVISIONAL resolution rule: the goal line (x axis) wins a simultaneous
  -- corner crossing; both axes are clamped. All four corners.
  local corners = {
    { x = pitch.PLAY_X0 - 2, y = pitch.PLAY_Y0 - 2, vx = -3, vy = -3,
      side = balldata.OUT.LEFT, cx = pitch.PLAY_X0, cy = pitch.PLAY_Y0 },
    { x = pitch.PLAY_X1 + 2, y = pitch.PLAY_Y0 - 2, vx = 3, vy = -3,
      side = balldata.OUT.RIGHT, cx = pitch.PLAY_X1, cy = pitch.PLAY_Y0 },
    { x = pitch.PLAY_X0 - 2, y = pitch.PLAY_Y1 + 2, vx = -3, vy = 3,
      side = balldata.OUT.LEFT, cx = pitch.PLAY_X0, cy = pitch.PLAY_Y1 },
    { x = pitch.PLAY_X1 + 2, y = pitch.PLAY_Y1 + 2, vx = 3, vy = 3,
      side = balldata.OUT.RIGHT, cx = pitch.PLAY_X1, cy = pitch.PLAY_Y1 },
  }
  for _, c in ipairs(corners) do
    local b = free_ball(c.x, c.y, fx.from_int(c.vx), fx.from_int(c.vy), 0)
    ballmod.step_free(b, 7)
    T.eq(b.out_side, c.side, "corner resolves to the goal-line side")
    T.eq(b.out_tick, 7)
    T.eq(b.out_x, fx.from_int(c.cx), "both axes clamped (x)")
    T.eq(b.out_y, fx.from_int(c.cy), "both axes clamped (y)")
    T.eq(b.x, fx.from_int(c.cx))
    T.eq(b.y, fx.from_int(c.cy))
  end
end }

cases[#cases + 1] = { name = "out F-03: last touch tracks kicks, pickup, transfers and dribble touches", fn = function()
  local b = ballmod.new()
  T.eq(b.last_touch, 0, "no toucher at kickoff")
  ballmod.kick(b, 2, 1, 0, fx.from_int(3), 0, 1)
  T.eq(b.last_touch, 2, "kick records the kicker")
  -- pickup records the receiver
  local w = sim.new({ seed = 1, players = 1 })
  w.ball.x, w.ball.y = w.players[1].x, w.players[1].y
  sim.step(w, { 0 })
  T.eq(w.ball.owner, 1)
  T.eq(w.ball.last_touch, 1, "pickup records the receiver")
  -- direct transfer (slide-tackle steal plumbing) records the new owner
  ballmod.give(w.ball, 2)
  T.eq(w.ball.last_touch, 2, "transfer records the new owner")
  -- a dribble touch records the owner even if the field was stale
  ballmod.give(b, 1)
  b.last_touch = 0
  local p = w.players[1]
  p.vx, p.vy = fx.from_int(1), 0
  p.face = 0
  b.x, b.y = p.x, p.y
  b.touch_timer = 0
  ballmod.step_held(b, p, 2)
  T.eq(b.last_touch, 1, "dribble touch records the owner")
end }

cases[#cases + 1] = { name = "out F-03: held-ball clamping records no event (G5 rules decision)", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local p, b = w.players[1], w.ball
  ballmod.give(b, 1)
  p.x = fx.from_int(pitch.PLAY_X1)
  b.x = fx.from_int(pitch.PLAY_X1 + 10) -- carried ball beyond the boundary
  b.y = p.y
  ballmod.step_held(b, p, 1)
  T.ok(b.x <= fx.from_int(pitch.PLAY_X1), "held ball clamped")
  T.eq(b.out_side, balldata.OUT.NONE, "no boundary event while possessed")
end }

cases[#cases + 1] = { name = "out F-03: every event field is canonical serialization", fn = function()
  local w = sim.new({ seed = 1, players = 1 })
  local s = state.serialize(w)
  for _, line in ipairs({ "ball.out_x=0", "ball.out_y=0", "ball.out_z=0",
    "ball.out_player=0", "ball.last_touch=0" }) do
    T.ok(s:find(line, 1, true), "missing canonical line: " .. line)
  end
  for _, f in ipairs({ "out_x", "out_y", "out_z", "out_player", "last_touch" }) do
    local h0 = state.hash(w)
    w.ball[f] = w.ball[f] + 1
    T.neq(state.hash(w), h0, "ball." .. f .. " must be future-affecting canonical state")
    w.ball[f] = w.ball[f] - 1
  end
end }

return cases

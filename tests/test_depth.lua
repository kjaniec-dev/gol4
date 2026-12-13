-- G2 depth-sorting / goal-occlusion ordering tests (pure, headless).
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local depth = require("src.render.depth")

local function world(players)
  return { players = players }
end

local function P(id, x, y)
  return { id = id, x = fx.from_int(x), y = fx.from_int(y) }
end

local function index_of(list, kind, id)
  for i, e in ipairs(list) do
    if e.kind == kind and (id == nil or e.id == id or e.side == id) then return i end
  end
  return nil
end

return {
  { name = "depth: field players sort far-to-near by world y", fn = function()
    local list = depth.build(world({ P(1, 256, 150), P(2, 256, 60), P(3, 256, 110) }))
    local i1 = index_of(list, "player", 1)
    local i2 = index_of(list, "player", 2)
    local i3 = index_of(list, "player", 3)
    T.ok(i2 < i3 and i3 < i1, "expected y-ascending order 2,3,1")
  end },
  { name = "depth: ties break deterministically by id", fn = function()
    local list = depth.build(world({ P(2, 256, 100), P(1, 256, 100) }))
    T.ok(index_of(list, "player", 1) < index_of(list, "player", 2))
  end },
  { name = "depth: net behind inside-goal player behind frame behind field player", fn = function()
    local inside = P(1, pitch.GOAL_L_X - 5, pitch.CENTER_Y)
    local field = P(2, pitch.GOAL_L_X + 20, pitch.CENTER_Y)
    local list = depth.build(world({ inside, field }))
    local net = index_of(list, "goal_net", "L")
    local pi = index_of(list, "player", 1)
    local frame = index_of(list, "goal_frame", "L")
    local pf = index_of(list, "player", 2)
    T.ok(net < pi, "net must be behind inside-goal player")
    T.ok(pi < frame, "inside-goal player must be behind the frame")
    T.ok(frame < pf, "frame must be behind field players")
  end },
  { name = "depth: player on the goal line is a field player (in front of frame)", fn = function()
    local list = depth.build(world({ P(1, pitch.GOAL_L_X, pitch.CENTER_Y) }))
    T.eq(depth.layer_of_player(list and { x = fx.from_int(pitch.GOAL_L_X), y = fx.from_int(pitch.CENTER_Y) }), 3)
    T.ok(index_of(list, "goal_frame", "L") < index_of(list, "player", 1))
  end },
  { name = "depth: outside the mouth vertically is not inside the goal", fn = function()
    local p = { x = fx.from_int(pitch.GOAL_L_X - 5), y = fx.from_int(pitch.PLAY_Y0) }
    T.eq(depth.layer_of_player(p), 3)
  end },
  { name = "depth: right goal occlusion mirrors the left", fn = function()
    local inside = P(1, pitch.GOAL_R_X + 5, pitch.CENTER_Y)
    local list = depth.build(world({ inside }))
    T.ok(index_of(list, "goal_net", "R") < index_of(list, "player", 1))
    T.ok(index_of(list, "player", 1) < index_of(list, "goal_frame", "R"))
  end },
}

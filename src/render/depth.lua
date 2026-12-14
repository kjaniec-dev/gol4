-- Pure depth-sorting / occlusion order for the match draw list (G2).
-- No love dependency: headless-testable. Render iterates the returned list.
--
-- Layers (back to front):
--   0 goal back net/grid        (always behind everything in the goal mouth)
--   1 players inside the goal   (behind the goal-line frame, in front of net)
--   2 goal-line frame / posts   (occludes players inside the goal)
--   3 players on the field      (in front of the frame)
-- Within a layer, entities sort by world y (far touchline first = painter's
-- algorithm for the pseudo-depth view). Ties break deterministically.

local pitch = require("src.data.pitch")

local depth = {}

local function in_goal_mouth(p, side)
  local y0 = pitch.CENTER_Y - pitch.GOAL_MOUTH / 2
  local y1 = pitch.CENTER_Y + pitch.GOAL_MOUTH / 2
  if p.y < y0 * 256 or p.y > y1 * 256 then return false end
  if side == "L" then return p.x < pitch.GOAL_L_X * 256 end
  return p.x > pitch.GOAL_R_X * 256
end

function depth.layer_of_player(p)
  if in_goal_mouth(p, "L") or in_goal_mouth(p, "R") then return 1 end
  return 3
end

function depth.build(world)
  local list = {
    { kind = "goal_net", side = "L", layer = 0, y = pitch.CENTER_Y * 256, order = 0 },
    { kind = "goal_net", side = "R", layer = 0, y = pitch.CENTER_Y * 256, order = 1 },
    { kind = "goal_frame", side = "L", layer = 2, y = pitch.CENTER_Y * 256, order = 0 },
    { kind = "goal_frame", side = "R", layer = 2, y = pitch.CENTER_Y * 256, order = 1 },
  }
  for _, p in ipairs(world.players) do
    list[#list + 1] = {
      kind = "player", id = p.id, layer = depth.layer_of_player(p), y = p.y, order = p.id,
    }
  end
  -- G4: the ball sorts by its GROUND y (elevation never changes depth order),
  -- in the same layers as players (goal-mouth occlusion applies). On an exact
  -- y tie the ball draws after (in front of) players: order 5 > any player id.
  if world.ball then
    local b = world.ball
    list[#list + 1] = {
      kind = "ball", layer = depth.layer_of_player(b), y = b.y, order = 5,
    }
  end
  table.sort(list, function(a, b)
    if a.layer ~= b.layer then return a.layer < b.layer end
    if a.y ~= b.y then return a.y < b.y end
    return a.order < b.order
  end)
  return list
end

return depth

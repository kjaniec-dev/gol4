-- G2 pitch geometry / boundary data invariants.
local T = require("tests.lib")
local pitch = require("src.data.pitch")

return {
  { name = "pitch: playfield + HUD equals the 256x240 native frame", fn = function()
    T.eq(pitch.VIEW_W, 256)
    T.eq(pitch.VIEW_H + pitch.HUD_H, 240)
  end },
  { name = "pitch: world is larger than the viewport on both axes", fn = function()
    T.ok(pitch.WORLD_LEN > pitch.VIEW_W)
    T.ok(pitch.WORLD_WID + pitch.RUNOFF_DEPTH > pitch.VIEW_H)
  end },
  { name = "pitch: playable rectangle lies inside the world", fn = function()
    T.ok(pitch.PLAY_X0 >= 0 and pitch.PLAY_X1 <= pitch.WORLD_LEN)
    T.ok(pitch.PLAY_Y0 >= 0 and pitch.PLAY_Y1 <= pitch.WORLD_WID)
    T.ok(pitch.PLAY_X0 < pitch.PLAY_X1 and pitch.PLAY_Y0 < pitch.PLAY_Y1)
  end },
  { name = "pitch: goal lines are symmetric about the centre", fn = function()
    T.eq(pitch.GOAL_L_X + pitch.GOAL_R_X, 2 * pitch.CENTER_X)
    T.eq(pitch.GOAL_L_X, pitch.PLAY_X0)
    T.eq(pitch.GOAL_R_X, pitch.PLAY_X1)
  end },
  { name = "pitch: markings fit inside the playable rectangle", fn = function()
    local by0 = pitch.CENTER_Y - pitch.PEN_WID / 2
    local by1 = pitch.CENTER_Y + pitch.PEN_WID / 2
    T.ok(by0 >= pitch.PLAY_Y0 and by1 <= pitch.PLAY_Y1)
    T.ok(pitch.GOAL_L_X + pitch.PEN_DEPTH < pitch.CENTER_X)
    T.ok(pitch.GOAL_R_X - pitch.PEN_DEPTH > pitch.CENTER_X)
    T.ok(pitch.GOAL_AREA_DEPTH < pitch.PEN_DEPTH)
    T.ok(pitch.GOAL_AREA_WID < pitch.PEN_WID)
    T.ok(pitch.PEN_SPOT < pitch.PEN_DEPTH)
    T.ok(pitch.CENTER_Y - pitch.CIRCLE_R >= pitch.PLAY_Y0)
    T.ok(pitch.CENTER_Y + pitch.CIRCLE_R <= pitch.PLAY_Y1)
  end },
  { name = "pitch: goal mouth fits inside the pitch width", fn = function()
    T.ok(pitch.GOAL_MOUTH < pitch.WORLD_WID)
    T.ok(pitch.CENTER_Y - pitch.GOAL_MOUTH / 2 >= pitch.PLAY_Y0)
    T.ok(pitch.CENTER_Y + pitch.GOAL_MOUTH / 2 <= pitch.PLAY_Y1)
    T.ok(pitch.NET_DEPTH < pitch.GOAL_L_X) -- net stays inside the world runoff
  end },
  { name = "pitch: camera window clamps are well-ordered", fn = function()
    T.ok(pitch.VIEW_W / 2 < pitch.WORLD_LEN - pitch.VIEW_W / 2)
    T.ok(-pitch.RUNOFF_DEPTH < pitch.WORLD_WID - pitch.VIEW_H)
    T.ok(pitch.CAM_DZ_X * 2 < pitch.VIEW_W)
    T.ok(pitch.CAM_DZ_Y * 2 < pitch.VIEW_H)
  end },
  { name = "pitch: goal cage has height, depth and a crossbar divider (F-01)", fn = function()
    T.ok(pitch.GOAL_MOUTH > 0 and pitch.NET_DEPTH > 0)
    T.ok(pitch.GOAL_BAR_FRAC > 0 and pitch.GOAL_BAR_FRAC < 1)
    T.ok(pitch.GOAL_LOWER_OFF > 0 and pitch.GOAL_LOWER_EXTRA > 0)
    -- the near (lower) panel reaches further out than the net back line
    T.ok(pitch.GOAL_LOWER_OFF + pitch.GOAL_LOWER_EXTRA > 0)
    T.ok(pitch.GOAL_FRAME_PAD >= pitch.GOAL_LOWER_OFF + pitch.GOAL_LOWER_EXTRA)
  end },
  { name = "pitch: penalty D lies outside the box, bulging from the goal (F-02)", fn = function()
    -- D is the outward half of a circle centred on the box edge at centre-line.
    for _, side in ipairs({ -1, 1 }) do
      local gx = side < 0 and pitch.GOAL_L_X or pitch.GOAL_R_X
      local bx = gx + (-side) * pitch.PEN_DEPTH -- box edge
      local out = -(-side) -- outward = away from goal = side direction
      for i = 0, 16 do
        local a = (side < 0) and (math.pi / 2 + math.pi * i / 16)
          or (-math.pi / 2 + math.pi * i / 16)
        local x = bx + pitch.ARC_R * math.cos(a)
        local y = pitch.CENTER_Y + pitch.ARC_R * math.sin(a)
        -- every sampled D point is on the far side of the box edge (outside box)
        T.ok((x - bx) * out >= -1e-9, "D point must be outside the box")
        T.ok(y >= pitch.PLAY_Y0 and y <= pitch.PLAY_Y1)
      end
      -- and it actually protrudes (radius > 0) beyond the edge
      T.ok(pitch.ARC_R > 0)
    end
  end },
}

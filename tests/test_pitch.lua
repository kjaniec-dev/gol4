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
    T.ok(pitch.WORLD_WID + pitch.STAND_DEPTH > pitch.VIEW_H)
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
    T.ok(-pitch.STAND_DEPTH < pitch.WORLD_WID - pitch.VIEW_H)
    T.ok(pitch.CAM_DZ_X * 2 < pitch.VIEW_W)
    T.ok(pitch.CAM_DZ_Y * 2 < pitch.VIEW_H)
  end },
}

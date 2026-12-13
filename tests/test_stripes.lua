-- F-04 regression: scrolling grass bands. A stripe whose start row is negative
-- but whose body is still partially visible at the top must be rendered, and
-- world-space stripe parity/continuity must be preserved through vertical
-- scrolling. Pure / headless (pr.visible_stripes has no LÖVE dependency).
local T = require("tests.lib")
local pitch = require("src.data.pitch")
local pr = require("src.render.pitch")

local H = pitch.STRIPE_H

local function has_wy(list, wy)
  for _, b in ipairs(list) do if b.wy == wy then return b end end
  return nil
end

return {
  { name = "stripes: partially visible top stripe is kept (negative start row)", fn = function()
    local camy = 13 -- not a multiple of 8: world band 8 starts at sy=-5
    local list = pr.visible_stripes(camy)
    local b = has_wy(list, 8)
    T.ok(b, "top partial stripe (wy=8) must be rendered")
    T.eq(b.sy, 8 - camy)
    T.ok(b.sy < 0 and b.sy + H > 0, "stripe straddles the top edge")
  end },
  { name = "stripes: every returned band overlaps the playfield", fn = function()
    for _, camy in ipairs({ 0, 5, 13, 31, 40, 97, 188 }) do
      for _, b in ipairs(pr.visible_stripes(camy)) do
        T.ok(b.sy < pitch.VIEW_H, "band below viewport")
        T.ok(b.sy + H > 0, "band fully above viewport")
        T.eq(b.sy, b.wy - camy)
        T.eq((b.wy / H) % 2, 1, "only alternate (odd) bands are dithered")
      end
    end
  end },
  { name = "stripes: aligned camera has no phantom partial band", fn = function()
    local list = pr.visible_stripes(16)
    T.ok(not has_wy(list, 8), "fully-off band above must not be drawn")
    T.ok(has_wy(list, 24), "first odd band below the top is drawn")
  end },
  { name = "stripes: world-space continuity across vertical scroll", fn = function()
    -- the same world band keeps its identity/parity as the camera scrolls
    local a = pr.visible_stripes(13)
    local b = pr.visible_stripes(21)
    T.ok(has_wy(a, 24) and has_wy(b, 24), "band 24 present in both frames")
    T.eq(has_wy(a, 24).wy, has_wy(b, 24).wy)
    T.ok(has_wy(a, 8) and not has_wy(b, 8), "band 8 scrolls off the top")
    T.eq(has_wy(a, 24).sy - has_wy(b, 24).sy, 8, "sy tracks the camera delta")
    -- parity is world-anchored: an even band is never dithered at any camy
    for _, camy in ipairs({ 0, 8, 13, 21, 40 }) do
      T.ok(not has_wy(pr.visible_stripes(camy), 16), "even band 16 must stay solid")
    end
  end },
}
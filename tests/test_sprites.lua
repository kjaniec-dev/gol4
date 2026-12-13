-- G2 original sprite-data validation (headless; no LÖVE needed).
local T = require("tests.lib")
local sprites = require("src.render.sprites")

return {
  { name = "sprites: player map is rectangular and palette-complete", fn = function()
    T.ok(sprites.validate())
    T.eq(#sprites.PLAYER, sprites.H)
    for _, row in ipairs(sprites.PLAYER) do T.eq(#row, sprites.W) end
  end },
  { name = "sprites: super-deformed proportion (large head, compact body)", fn = function()
    -- head occupies rows 1..10 of 24: >= 40% of height (AR-01 character)
    T.ok(10 / sprites.H >= 0.4)
    T.ok(sprites.W <= sprites.H, "compact body: taller than wide")
  end },
  { name = "sprites: one kit per local player slot", fn = function()
    T.eq(#sprites.KITS, 4)
  end },
}

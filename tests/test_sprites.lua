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
    -- head occupies rows 0..11 of 24 (~half the height, AR-01 character)
    T.ok(12 / sprites.H >= 0.45)
    T.ok(sprites.W <= sprites.H, "compact body: taller than wide")
  end },
  { name = "sprites: shading + eye palette keys present for readable art (F-05)", fn = function()
    for _, key in ipairs({ "S", "H", "J", "K", "w" }) do
      T.ok(sprites.PALETTE[key], "missing palette key " .. key)
    end
  end },
  { name = "sprites: one kit per local player slot + the two match kits", fn = function()
    T.eq(#sprites.KITS, 6)
    for i = 1, 6 do
      local k = sprites.KITS[i]
      T.ok(k.j and k.k and k.c, "kit " .. i .. " has shirt/shorts/socks")
    end
  end },
}

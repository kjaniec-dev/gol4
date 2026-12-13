-- Original clean-room pixel art for G2 (MASTER_PLAN amendment 1: art arrives
-- incrementally). Hand-authored sprite maps; NOTHING extracted from the
-- original game. Proportions follow the documented super-deformed style
-- (large head, compact body; REFERENCE_SPEC §16, AR-01): 16x24 px.
--
-- The maps are plain data so they can be validated headless; build() turns
-- them into LÖVE images at init (render-side only).

local sprites = {}

-- Palette keys: '.' transparent, 'o' outline, 's' skin, 'S' skin shade,
-- 'h' hair, 'H' hair highlight, 'j' shirt, 'J' shirt shade, 'k' shorts,
-- 'K' shorts shade, 'c' socks, 'b' boots, 'e' eye, 'w' eye white, 'm' mouth.
-- 'J'/'K' are derived per kit in build() (darkened kit colour) so shading stays
-- consistent with each team's colours.
sprites.PALETTE = {
  o = { 0.10, 0.08, 0.10 },
  s = { 0.98, 0.76, 0.55 },
  S = { 0.85, 0.60, 0.42 },
  h = { 0.20, 0.13, 0.10 },
  H = { 0.38, 0.26, 0.18 },
  j = { 0.95, 0.95, 0.95 },
  J = { 0.70, 0.70, 0.70 },
  k = { 0.80, 0.15, 0.15 },
  K = { 0.55, 0.10, 0.10 },
  c = { 0.95, 0.95, 0.95 },
  b = { 0.15, 0.12, 0.12 },
  e = { 0.10, 0.08, 0.10 },
  w = { 0.98, 0.98, 0.98 },
  m = { 0.80, 0.50, 0.35 },
}

-- Per-player kit overrides (shirt/shorts/socks), echoing the G1 placeholder
-- colour identities so local players stay distinguishable.
sprites.KITS = {
  { j = { 0.95, 0.95, 0.95 }, k = { 0.80, 0.15, 0.15 }, c = { 0.95, 0.95, 0.95 } },
  { j = { 0.85, 0.20, 0.20 }, k = { 0.95, 0.95, 0.95 }, c = { 0.85, 0.20, 0.20 } },
  { j = { 0.25, 0.50, 0.90 }, k = { 0.95, 0.95, 0.95 }, c = { 0.25, 0.50, 0.90 } },
  { j = { 0.95, 0.80, 0.25 }, k = { 0.20, 0.20, 0.25 }, c = { 0.95, 0.80, 0.25 } },
}

-- Idle pose, facing the camera. 16 wide x 24 tall. Large expressive head
-- (rows 0..11, ~half the height) with hair highlight, brow/eyes and mouth;
-- compact muscular torso with separated arms and shirt shading (rows 12..18);
-- distinct legs, socks and grounded boots (rows 19..23). Strong dark outline
-- throughout for a readable silhouette (AR-01 character, original art).
sprites.PLAYER = {
  "....oooooo......",
  "...ohhhhhho.....",
  "..ohhHhhHhho....",
  "..ohhhhhhhho....",
  "..osssssssso....",
  "..osssssssso....",
  "..oswwsswwso....",
  "..oseesseeso....",
  "..osssssssso....",
  "..osSmmmmSso....",
  "...osssssso.....",
  "....oooooo......",
  "..ojjjjjjjjo....",
  ".osjjjjjjjjso...",
  ".osjJjjjjJjso...",
  ".osjJjjjjJjso...",
  "..ojjjjjjjjo....",
  "..okkkkkkkko....",
  "..okKkkkkKko....",
  "...oss..sso.....",
  "...occ..cco.....",
  "...occ..cco.....",
  "..obbo..obbo....",
  "..oooo..oooo....",
}

sprites.W = 16
sprites.H = 24

function sprites.validate()
  local map = sprites.PLAYER
  assert(#map == sprites.H, "player map height mismatch")
  for y, row in ipairs(map) do
    assert(#row == sprites.W, "player map row " .. y .. " width mismatch")
    for x = 1, #row do
      local ch = row:sub(x, x)
      assert(ch == "." or sprites.PALETTE[ch], "unknown palette key " .. ch)
    end
  end
  for _, kit in ipairs(sprites.KITS) do
    for _, key in ipairs({ "j", "k", "c" }) do
      assert(kit[key] and #kit[key] == 3, "kit missing colour " .. key)
    end
  end
  return true
end

-- Render-side: build one image per kit. Called from draw.init (LÖVE present).
function sprites.build()
  sprites.validate()
  local images = {}
  for i, kit in ipairs(sprites.KITS) do
    -- per-kit shading: darken the kit shirt/shorts for 'J'/'K'
    local shade = {
      J = { kit.j[1] * 0.7, kit.j[2] * 0.7, kit.j[3] * 0.7 },
      K = { kit.k[1] * 0.7, kit.k[2] * 0.7, kit.k[3] * 0.7 },
    }
    local data = love.image.newImageData(sprites.W, sprites.H)
    for y, row in ipairs(sprites.PLAYER) do
      for x = 1, #row do
        local ch = row:sub(x, x)
        if ch ~= "." then
          local c = shade[ch] or kit[ch] or sprites.PALETTE[ch]
          data:setPixel(x - 1, y - 1, c[1], c[2], c[3], 1)
        end
      end
    end
    images[i] = love.graphics.newImage(data)
    images[i]:setFilter("nearest", "nearest")
  end
  return images
end

return sprites

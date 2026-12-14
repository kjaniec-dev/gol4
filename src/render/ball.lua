-- Original clean-room pixel-art football for G4. Hand-authored maps; NOTHING
-- extracted from the original game (AGENTS.md rule 4). An 8x8 white ball with
-- dark patches reads against the 16x24 super-deformed players; size/cadence
-- PROVISIONAL (ESTIMATED), pending measurement queue #3/#9.
--
-- Rolling animation = 4 frames with the patch pattern rotating; the frame is
-- a PURE function of sim state (ground x while rolling, tick while flying),
-- so presentation is pause-stable and render never feeds the sim.
--
-- Wet-ball tint (B-04, DOCUMENTED blue ball) is presentation-only: the sim
-- wet flag is a G11/G12 hook with no G4 mechanics.

local balldata = require("src.data.ball")

local ball = {}

ball.W = balldata.SIZE
ball.H = balldata.SIZE

-- Palette: '.' transparent, 'o' outline, 'w' white, 'h' highlight,
-- 'g' shade, 'd' dark patch.
ball.PALETTE = {
  o = { 0.10, 0.08, 0.10 },
  w = { 0.96, 0.96, 0.96 },
  h = { 1.00, 1.00, 1.00 },
  g = { 0.70, 0.70, 0.74 },
  d = { 0.24, 0.21, 0.27 },
}

-- Wet presentation tint (render-only swap of the white body toward blue).
ball.WET_PALETTE = {
  w = { 0.55, 0.70, 0.95 },
  h = { 0.75, 0.85, 1.00 },
  g = { 0.38, 0.50, 0.78 },
}

-- 4 rolling frames: patch centre -> right -> bottom -> left.
ball.FRAMES = {
  {
    "..oooo..",
    ".ohwwwo.",
    "ohwddwwo",
    "owddddwo",
    "owddddwo",
    "owwddwgo",
    ".oggggo.",
    "..oooo..",
  },
  {
    "..oooo..",
    ".ohwwwo.",
    "ohwwwddo",
    "owwwdddo",
    "owwwdddo",
    "owwwddgo",
    ".oggggo.",
    "..oooo..",
  },
  {
    "..oooo..",
    ".ohwwwo.",
    "ohwwwwwo",
    "owwwwwwo",
    "owwddwwo",
    "owwddwgo",
    ".oggggo.",
    "..oooo..",
  },
  {
    "..oooo..",
    ".ohwwwo.",
    "oddwwwwo",
    "odddwwwo",
    "odddwwwo",
    "oddwwwgo",
    ".oggggo.",
    "..oooo..",
  },
}

-- Pure rolling-frame selection. Held / resting ball shows frame 0; a rolling
-- ball rotates with horizontal travel (4 px per frame); a flying ball spins
-- slowly on the tick clock. No render state, no randomness.
function ball.frame(b, tick)
  if b.owner ~= 0 then return 0 end
  if b.z > 0 or b.vz ~= 0 then
    return math.floor(tick / 4) % 4
  end
  if b.vx == 0 and b.vy == 0 then return 0 end
  local step = (ball.W / 2) * 256 -- 4 world px per frame (Q8.8)
  return math.floor(math.abs(b.x) / step) % 4
end

function ball.validate()
  for f, map in ipairs(ball.FRAMES) do
    assert(#map == ball.H, "ball frame " .. f .. " height mismatch")
    for y, row in ipairs(map) do
      assert(#row == ball.W, "ball frame " .. f .. " row " .. y .. " width mismatch")
      for x = 1, #row do
        local ch = row:sub(x, x)
        assert(ch == "." or ball.PALETTE[ch], "unknown ball palette key " .. ch)
      end
    end
  end
  for _, c in pairs(ball.WET_PALETTE) do
    assert(#c == 3, "wet palette colour must be RGB")
  end
  return true
end

-- Render-side: build the 4 frame images (normal + wet variants). LÖVE present.
function ball.build()
  ball.validate()
  local function build_set(palette)
    local images = {}
    for f, map in ipairs(ball.FRAMES) do
      local data = love.image.newImageData(ball.W, ball.H)
      for y, row in ipairs(map) do
        for x = 1, #row do
          local ch = row:sub(x, x)
          if ch ~= "." then
            local c = palette[ch] or ball.PALETTE[ch]
            data:setPixel(x - 1, y - 1, c[1], c[2], c[3], 1)
          end
        end
      end
      local img = love.graphics.newImage(data)
      img:setFilter("nearest", "nearest")
      images[f] = img
    end
    return images
  end
  return { dry = build_set(ball.PALETTE), wet = build_set(ball.WET_PALETTE) }
end

return ball
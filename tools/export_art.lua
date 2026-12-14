#!/usr/bin/env luajit
-- Export original GOL4 sprite + ball art data to JSON for the evidence
-- assembler (tools/make_evidence_g4.py). Render-side data only; no love, no sim.
--   luajit tools/export_art.lua  ->  build/sprites.json, build/ball.json
package.path = "./?.lua;./?/init.lua;" .. package.path

local json = require("tools.lib.json")
local sprites = require("src.render.sprites")
local ball = require("src.render.ball")

local function write(path, value)
  local f = assert(io.open(path, "wb"))
  f:write(json.encode(value))
  f:close()
  print("wrote " .. path)
end

os.execute("mkdir -p build")
write("build/sprites.json", {
  W = sprites.W, H = sprites.H,
  PALETTE = sprites.PALETTE, KITS = sprites.KITS, POSES = sprites.POSES,
})
write("build/ball.json", {
  W = ball.W, H = ball.H,
  PALETTE = ball.PALETTE, WET_PALETTE = ball.WET_PALETTE, FRAMES = ball.FRAMES,
})
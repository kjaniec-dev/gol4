-- LÖVE 11.5 configuration. Internal render target is 256x240 (provisional
-- reference resolution, P-05 ESTIMATED); the window starts at 3x integer
-- scale and is freely resizable / fullscreen-capable.
function love.conf(t)
  t.identity = "gol4"
  t.version = "11.5"
  t.console = false

  t.window.title = "GOL4 — G2 pitch & camera"
  t.window.width = 768
  t.window.height = 720
  t.window.minwidth = 256
  t.window.minheight = 240
  t.window.resizable = true
  t.window.highdpi = true -- Retina/HiDPI: draw in pixel dimensions
  t.window.vsync = 1
end
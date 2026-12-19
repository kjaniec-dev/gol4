-- LÖVE config for the evidence-capture driver (tools only).
function love.conf(t)
  t.identity = "gol4-capture"
  t.window.title = "GOL4 capture"
  t.window.width = 512
  t.window.height = 480
  t.modules.audio = false
  t.modules.sound = false
end

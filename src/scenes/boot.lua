-- Boot scene: brief splash, then the placeholder match. Presentation timing
-- only (render clock); the simulation clock starts with the match scene.
local draw = require("src.render.draw")

local boot = {}

local elapsed = 0

function boot.load()
  elapsed = 0
end

function boot.update(dt)
  elapsed = elapsed + dt
  if elapsed >= 1.0 then
    return "match"
  end
  return nil
end

function boot.draw()
  draw.boot(elapsed)
end

return boot
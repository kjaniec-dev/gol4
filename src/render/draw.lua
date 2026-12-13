-- Placeholder drawing for the G1 boot/match scenes. All shapes are original
-- placeholder art (no extracted or copyrighted assets). Representative pixel
-- art starts arriving incrementally from G2/G3 (see MASTER_PLAN amendments).
-- Render-only: reads sim state, never writes it.

local draw = {}

local font

function draw.init()
  font = love.graphics.newFont(8)
end

local PLAYER_COLORS = {
  { 1.0, 1.0, 1.0 },
  { 1.0, 0.4, 0.4 },
  { 0.4, 0.7, 1.0 },
  { 1.0, 0.85, 0.3 },
}

function draw.boot(elapsed)
  love.graphics.setColor(0.05, 0.05, 0.1)
  love.graphics.rectangle("fill", 0, 0, 256, 240)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(font)
  love.graphics.printf("GOL4", 0, 100, 256, "center")
  love.graphics.printf("G1 foundation — booting placeholder match", 0, 120, 256, "center")
  local dots = math.floor(elapsed * 4) % 4
  love.graphics.printf(string.rep(".", dots), 0, 136, 256, "center")
end

function draw.match(world, alpha)
  love.graphics.setFont(font)
  -- Provisional flat pitch (real geometry is G2, measurement queue #1).
  love.graphics.setColor(0.10, 0.42, 0.16)
  love.graphics.rectangle("fill", 0, 0, 256, 240)
  love.graphics.setColor(1, 1, 1, 0.75)
  love.graphics.rectangle("line", 8, 20, 240, 212)
  love.graphics.line(128, 20, 128, 232)
  love.graphics.circle("line", 128, 126, 24)

  -- Placeholder entities: interpolated between sim ticks (render-only).
  for _, p in ipairs(world.players) do
    local x = (p.px + (p.x - p.px) * alpha) / 256
    local y = (p.py + (p.y - p.py) * alpha) / 256
    local c = PLAYER_COLORS[p.id] or PLAYER_COLORS[1]
    love.graphics.setColor(c[1], c[2], c[3])
    love.graphics.rectangle("fill", x - 4, y - 10, 8, 12)
  end

  -- HUD
  love.graphics.setColor(1, 1, 1)
  love.graphics.print(string.format("GOL4 G1 placeholder   tick %d   60 Hz", world.tick), 10, 4)
  if world.paused then
    love.graphics.printf("PAUSED (START to resume)", 0, 112, 256, "center")
  end
  local ev = {}
  for _, e in ipairs(world.last_events) do
    ev[#ev + 1] = string.format("P%d %s %s", e.player, e.button, e.edge)
  end
  if #ev > 0 then
    love.graphics.print(table.concat(ev, "  "), 10, 226)
  end
end

return draw
-- Logical input model: original controller layout (D-pad + A/B + START/SELECT),
-- up to 4 local players, tick-based ordered event streams.
--
-- A per-tick input snapshot is an integer bitmask per player (0..255).
-- Masks are built/queried with plain arithmetic (no bit library) so the model
-- is portable and deterministic. Event ordering is canonical: player id
-- ascending, then button order in BUTTONS. Device mapping (keyboard/gamepad)
-- lives in src/input/mapping.lua, outside the simulation.

local input = {}

input.MAX_PLAYERS = 4
input.BUTTONS = { "up", "down", "left", "right", "a", "b", "start", "select" }
input.BIT = { up = 1, down = 2, left = 4, right = 8, a = 16, b = 32, start = 64, select = 128 }

local function check_mask(m)
  assert(type(m) == "number" and m == math.floor(m) and m >= 0 and m <= 255,
    "invalid input mask: " .. tostring(m))
  return m
end

function input.mask(names)
  local m = 0
  for _, name in ipairs(names) do
    local bit = input.BIT[name]
    assert(bit, "unknown button: " .. tostring(name))
    if math.floor(m / bit) % 2 == 0 then
      m = m + bit
    end
  end
  return m
end

function input.has(mask, name)
  local bit = input.BIT[name]
  assert(bit, "unknown button: " .. tostring(name))
  return math.floor(mask / bit) % 2 == 1
end

function input.names(mask)
  local out = {}
  for _, name in ipairs(input.BUTTONS) do
    if input.has(mask, name) then
      out[#out + 1] = name
    end
  end
  return out
end

-- Single-player pressed/released edges between two masks, canonical order.
function input.edges(prev, cur)
  local out = {}
  for _, name in ipairs(input.BUTTONS) do
    local was, is = input.has(prev, name), input.has(cur, name)
    if is and not was then
      out[#out + 1] = { button = name, edge = "pressed" }
    elseif was and not is then
      out[#out + 1] = { button = name, edge = "released" }
    end
  end
  return out
end

function input.validate(masks)
  assert(type(masks) == "table" and #masks >= 1 and #masks <= input.MAX_PLAYERS,
    "expected 1..4 player masks")
  for _, m in ipairs(masks) do
    check_mask(m)
  end
  return masks
end

-- Multi-player edges for one tick: player-major, then canonical button order.
function input.frame(prev_masks, cur_masks)
  input.validate(prev_masks)
  input.validate(cur_masks)
  assert(#prev_masks == #cur_masks, "player count mismatch")
  local out = {}
  for i = 1, #cur_masks do
    for _, ev in ipairs(input.edges(prev_masks[i], cur_masks[i])) do
      out[#out + 1] = { player = i, button = ev.button, edge = ev.edge }
    end
  end
  return out
end

-- Expand sparse {tick, player, mask} events into dense per-tick mask arrays.
-- A mask holds from its tick until the next event for that player. Events are
-- applied in list order; a later event on the same tick/player wins.
function input.timeline(ticks, players, events)
  assert(ticks == math.floor(ticks) and ticks >= 0, "ticks must be a non-negative integer")
  assert(players == math.floor(players) and players >= 1 and players <= input.MAX_PLAYERS,
    "players must be 1..4")
  local tl = {}
  local cur = {}
  for i = 1, players do cur[i] = 0 end
  local by_tick = {}
  for _, ev in ipairs(events) do
    assert(ev.tick == math.floor(ev.tick) and ev.tick >= 1 and ev.tick <= ticks,
      "event tick out of range: " .. tostring(ev.tick))
    assert(ev.player == math.floor(ev.player) and ev.player >= 1 and ev.player <= players,
      "event player out of range: " .. tostring(ev.player))
    check_mask(ev.mask)
    by_tick[ev.tick] = by_tick[ev.tick] or {}
    table.insert(by_tick[ev.tick], ev)
  end
  for t = 1, ticks do
    if by_tick[t] then
      for _, ev in ipairs(by_tick[t]) do
        cur[ev.player] = ev.mask
      end
    end
    local snap = {}
    for i = 1, players do snap[i] = cur[i] end
    tl[t] = snap
  end
  return tl
end

return input
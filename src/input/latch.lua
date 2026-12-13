-- Physical input edge latch (G1-minimal, F-03).
--
-- Runtime polling alone loses presses shorter than a poll interval. LÖVE
-- key/gamepad press callbacks record edges here; the input adapter consumes
-- them once per simulation tick:
--
--   consumed_mask = current_physical_snapshot OR latched_presses
--
-- Guarantees:
--   * A physical press is visible for at least one sim tick even if it was
--     released before any poll (minimum 1-tick press); the release is then
--     seen via the snapshot on a later tick.
--   * Consumption clears the latch, so multiple sim ticks per rendered frame
--     never duplicate pressed/released edges.
--   * Simultaneous presses (e.g. A+B) latch independently.
--
-- Defined resolution of multiple physical events within one sim tick:
-- net state, plus the guaranteed-visible press. press+release -> one-tick
-- press; press+release+press or release+press of a held button -> net held,
-- no extra edge. G3 dash detection is tick-based in the SIM from the delivered
-- mask edges; a realistic double-tap (each press held >1 tick, so the release is
-- visible) is preserved by this latch. Two sub-tick presses (<16 ms apart) are
-- not humanly producible and resolve to net held.
--
-- This module is runtime-side only. Replays inject masks directly into
-- sim.step and never pass through the latch, so determinism and golden
-- hashes are unaffected.

local input = require("src.sim.input")

local latch = {}

function latch.new(players)
  assert(players == math.floor(players) and players >= 1 and players <= input.MAX_PLAYERS,
    "players must be 1..4")
  local pressed = {}
  for i = 1, players do pressed[i] = 0 end
  return { pressed = pressed }
end

function latch.press(l, player, button)
  assert(player == math.floor(player) and player >= 1 and player <= #l.pressed,
    "player out of range: " .. tostring(player))
  local bit = input.BIT[button]
  assert(bit, "unknown button: " .. tostring(button))
  if not input.has(l.pressed[player], button) then
    l.pressed[player] = l.pressed[player] + bit
  end
end

-- Merge latched presses into the physical snapshot and clear the latch.
function latch.consume(l, snapshot)
  assert(#snapshot == #l.pressed, "snapshot player count mismatch")
  local out = {}
  for i = 1, #snapshot do
    local m = snapshot[i]
    for _, name in ipairs(input.BUTTONS) do
      if input.has(l.pressed[i], name) and not input.has(m, name) then
        m = m + input.BIT[name]
      end
    end
    out[i] = m
    l.pressed[i] = 0
  end
  return out
end

return latch
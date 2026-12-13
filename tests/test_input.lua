-- Logical input model tests: D-pad + A/B + START/SELECT, bitmasks, edges,
-- canonical ordering, up to 4 players, tick-based timelines.
local T = require("tests.lib")
local input = require("src.sim.input")

return {
  { name = "input: canonical button order and bits", fn = function()
    T.table_eq(input.BUTTONS, { "up", "down", "left", "right", "a", "b", "start", "select" })
    T.eq(input.BIT.up, 1)
    T.eq(input.BIT.down, 2)
    T.eq(input.BIT.left, 4)
    T.eq(input.BIT.right, 8)
    T.eq(input.BIT.a, 16)
    T.eq(input.BIT.b, 32)
    T.eq(input.BIT.start, 64)
    T.eq(input.BIT.select, 128)
    T.eq(input.MAX_PLAYERS, 4)
  end },
  { name = "input: mask builds from names, order-independent", fn = function()
    T.eq(input.mask({}), 0)
    T.eq(input.mask({ "a", "b" }), 48)
    T.eq(input.mask({ "b", "a" }), 48)
    T.eq(input.mask({ "up", "down", "left", "right", "a", "b", "start", "select" }), 255)
    T.throws(function() input.mask({ "bogus" }) end)
  end },
  { name = "input: has tests individual bits", fn = function()
    local m = input.mask({ "left", "b", "select" })
    T.ok(input.has(m, "left"))
    T.ok(input.has(m, "b"))
    T.ok(input.has(m, "select"))
    T.ok(not input.has(m, "right"))
    T.ok(not input.has(m, "a"))
    T.ok(not input.has(0, "up"))
  end },
  { name = "input: names returns canonical order", fn = function()
    T.table_eq(input.names(48), { "a", "b" })
    T.table_eq(input.names(255), input.BUTTONS)
    T.table_eq(input.names(0), {})
  end },
  { name = "input: pressed and released edges", fn = function()
    local a = input.mask({ "a" })
    T.table_eq(input.edges(0, a), { { button = "a", edge = "pressed" } })
    T.table_eq(input.edges(a, 0), { { button = "a", edge = "released" } })
    T.table_eq(input.edges(a, a), {}) -- held: no events
    T.table_eq(input.edges(0, 0), {})
  end },
  { name = "input: simultaneous buttons emit in canonical order", fn = function()
    local cur = input.mask({ "b", "up", "a" })
    T.table_eq(input.edges(0, cur), {
      { button = "up", edge = "pressed" },
      { button = "a", edge = "pressed" },
      { button = "b", edge = "pressed" },
    })
  end },
  { name = "input: mixed press/release in one tick", fn = function()
    local prev = input.mask({ "a", "left" })
    local cur = input.mask({ "b", "left" })
    T.table_eq(input.edges(prev, cur), {
      { button = "a", edge = "released" },
      { button = "b", edge = "pressed" },
    })
  end },
  { name = "input: frame orders events player-major then button order", fn = function()
    local prev = { 0, 0 }
    local cur = { input.mask({ "b", "a" }), input.mask({ "up" }) }
    T.table_eq(input.frame(prev, cur), {
      { player = 1, button = "a", edge = "pressed" },
      { player = 1, button = "b", edge = "pressed" },
      { player = 2, button = "up", edge = "pressed" },
    })
  end },
  { name = "input: validate rejects bad player counts and masks", fn = function()
    input.validate({ 0 })
    input.validate({ 0, 0, 0, 0 })
    T.throws(function() input.validate({}) end)
    T.throws(function() input.validate({ 0, 0, 0, 0, 0 }) end)
    T.throws(function() input.validate({ 256 }) end)
    T.throws(function() input.validate({ -1 }) end)
    T.throws(function() input.validate({ 1.5 }) end)
  end },
  { name = "input: timeline expands events to dense per-tick masks", fn = function()
    local tl = input.timeline(5, 2, {
      { tick = 2, player = 1, mask = input.mask({ "right" }) },
      { tick = 4, player = 1, mask = 0 },
      { tick = 3, player = 2, mask = input.mask({ "a" }) },
    })
    T.eq(#tl, 5)
    T.table_eq(tl[1], { 0, 0 })
    T.table_eq(tl[2], { 8, 0 })
    T.table_eq(tl[3], { 8, 16 }) -- held until changed
    T.table_eq(tl[4], { 0, 16 })
    T.table_eq(tl[5], { 0, 16 })
  end },
  { name = "input: timeline with no events is all zeros", fn = function()
    local tl = input.timeline(3, 4, {})
    for t = 1, 3 do
      T.table_eq(tl[t], { 0, 0, 0, 0 })
    end
  end },
  { name = "input: timeline later event on same tick wins", fn = function()
    local tl = input.timeline(2, 1, {
      { tick = 1, player = 1, mask = 8 },
      { tick = 1, player = 1, mask = 4 },
    })
    T.table_eq(tl[1], { 4 })
    T.table_eq(tl[2], { 4 })
  end },
  { name = "input: timeline validates ranges", fn = function()
    T.throws(function() input.timeline(2, 5, {}) end)
    T.throws(function() input.timeline(2, 1, { { tick = 3, player = 1, mask = 0 } }) end)
    T.throws(function() input.timeline(2, 1, { { tick = 1, player = 2, mask = 0 } }) end)
    T.throws(function() input.timeline(2, 1, { { tick = 1, player = 1, mask = 256 } }) end)
  end },
}
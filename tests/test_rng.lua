-- Seeded RNG tests: explicit state, reproducibility, golden values computed
-- independently (Python integer arithmetic) as a cross-implementation check.
local T = require("tests.lib")
local rng = require("src.sim.rng")

return {
  { name = "rng: same seed produces identical sequence", fn = function()
    local a, b = rng.new(12345), rng.new(12345)
    for _ = 1, 1000 do
      T.eq(rng.next_u32(a), rng.next_u32(b))
    end
  end },
  { name = "rng: different seeds diverge", fn = function()
    local a, b = rng.new(1), rng.new(2)
    T.neq(rng.next_u32(a), rng.next_u32(b))
  end },
  { name = "rng: golden values for seed 1 (independent computation)", fn = function()
    local r = rng.new(1)
    local expected = { 1015568748, 1586005467, 2165703038, 3027450565, 217083232 }
    for _, v in ipairs(expected) do
      T.eq(rng.next_u32(r), v)
    end
  end },
  { name = "rng: golden first value for seed 0", fn = function()
    T.eq(rng.next_u32(rng.new(0)), 1013904223)
  end },
  { name = "rng: seed is normalized modulo 2^32", fn = function()
    local a, b = rng.new(5), rng.new(4294967296 + 5)
    T.eq(rng.next_u32(a), rng.next_u32(b))
  end },
  { name = "rng: state is explicit and cloneable", fn = function()
    local a = rng.new(777)
    for _ = 1, 10 do rng.next_u32(a) end
    local b = rng.clone(a)
    T.eq(a.s, b.s)
    for _ = 1, 100 do
      T.eq(rng.next_u32(a), rng.next_u32(b))
    end
  end },
  { name = "rng: restored state reproduces continuation", fn = function()
    local a = rng.new(42)
    local snap = a.s
    local seq = {}
    for i = 1, 50 do seq[i] = rng.next_u32(a) end
    local b = rng.new(0)
    b.s = snap
    for i = 1, 50 do T.eq(rng.next_u32(b), seq[i]) end
  end },
  { name = "rng: next_u32 stays in [0, 2^32)", fn = function()
    local r = rng.new(99)
    for _ = 1, 10000 do
      local v = rng.next_u32(r)
      T.ok(v >= 0 and v < 4294967296, "out of range: " .. v)
      T.eq(v, math.floor(v))
    end
  end },
  { name = "rng: int(n) stays in [0, n)", fn = function()
    local r = rng.new(31337)
    for _, n in ipairs({ 1, 2, 3, 6, 10, 100, 65536 }) do
      for _ = 1, 200 do
        local v = rng.int(r, n)
        T.ok(v >= 0 and v < n, "int(" .. n .. ") out of range: " .. v)
      end
    end
    T.throws(function() rng.int(r, 0) end)
  end },
  { name = "rng: range(lo, hi) is inclusive", fn = function()
    local r = rng.new(555)
    local seen_lo, seen_hi = false, false
    for _ = 1, 2000 do
      local v = rng.range(r, -3, 3)
      T.ok(v >= -3 and v <= 3)
      if v == -3 then seen_lo = true end
      if v == 3 then seen_hi = true end
    end
    T.ok(seen_lo and seen_hi, "range endpoints should be reachable")
  end },
}
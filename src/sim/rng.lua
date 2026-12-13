-- Seeded RNG with explicit, serializable state for the deterministic sim.
--
-- 32-bit LCG (Numerical Recipes constants): s' = (1664525*s + 1013904223) mod 2^32.
-- The intermediate product is < 2^53, so plain Lua-number arithmetic is exact
-- and identical on every platform. No math.random, no os.time, no bit library.
--
-- NOTE: this is GOL4's own RNG, not a claim about the original game's RNG.
-- Original RNG behavior is UNKNOWN until measured (see docs/PARITY_MATRIX.md).

local rng = {}

rng.A = 1664525
rng.C = 1013904223
rng.M = 4294967296 -- 2^32

function rng.new(seed)
  assert(seed == math.floor(seed), "seed must be an integer")
  return { s = seed % rng.M }
end

function rng.clone(r)
  return { s = r.s }
end

-- Advance and return the next raw 32-bit value in [0, 2^32).
function rng.next_u32(r)
  r.s = (rng.A * r.s + rng.C) % rng.M
  return r.s
end

-- Uniform-ish integer in [0, n). Modulo bias exists and is accepted for G1;
-- gameplay probabilities will be revisited when measured (parity, not crypto).
function rng.int(r, n)
  assert(n == math.floor(n) and n >= 1, "int(n) requires n >= 1")
  return rng.next_u32(r) % n
end

-- Inclusive integer range [lo, hi].
function rng.range(r, lo, hi)
  assert(hi >= lo, "range requires hi >= lo")
  return lo + rng.int(r, hi - lo + 1)
end

return rng
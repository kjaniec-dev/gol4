-- Fixed-point Q8.8 helpers for the deterministic simulation.
--
-- Values are Lua numbers holding exact integers scaled by 256. All operations
-- stay within the exact-integer range of IEEE-754 doubles (< 2^53), so results
-- are bit-identical across platforms (x86/ARM, LuaJIT on Linux/macOS/Windows).
-- Division uses truncation toward zero; to_int floors toward -inf.
-- No bit library is required, so the sim also runs on plain Lua 5.1+.
--
-- Render code may convert to floats via to_number; floats must never flow
-- back into simulation state.

local fixed = {}

fixed.SHIFT = 8
fixed.SCALE = 256 -- 2^8
-- Largest representable magnitude we allow operands to reach. mul forms
-- a*b (<= MAX_SAFE^2 < 2^46) and div forms a*256 (< 2^31); both exact.
fixed.MAX_SAFE = 4194304 -- 2^22 fixed units = 16384.0 world units

local function check(x)
  assert(math.abs(x) <= fixed.MAX_SAFE, "fixed-point overflow: " .. tostring(x))
  return x
end

local function trunc_div(p, q)
  assert(q ~= 0, "fixed-point divide by zero")
  local v = math.floor(math.abs(p) / math.abs(q))
  if (p < 0) ~= (q < 0) then
    return -v
  end
  return v
end

function fixed.from_int(n)
  assert(n == math.floor(n), "from_int expects an integer")
  return check(n * fixed.SCALE)
end

function fixed.from_ratio(num, den)
  assert(num == math.floor(num) and den == math.floor(den), "from_ratio expects integers")
  return check(trunc_div(num * fixed.SCALE, den))
end

function fixed.to_int(x)
  return math.floor(x / fixed.SCALE)
end

function fixed.to_number(x)
  return x / fixed.SCALE -- render-side only
end

function fixed.frac(x)
  return x % fixed.SCALE
end

function fixed.add(a, b)
  return check(a + b)
end

function fixed.sub(a, b)
  return check(a - b)
end

function fixed.mul(a, b)
  check(a)
  check(b)
  return check(trunc_div(a * b, fixed.SCALE))
end

function fixed.div(a, b)
  check(a)
  return check(trunc_div(a * fixed.SCALE, b))
end

function fixed.clamp(x, lo, hi)
  if x < lo then return lo end
  if x > hi then return hi end
  return x
end

return fixed
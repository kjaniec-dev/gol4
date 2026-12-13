-- Fixed-point (Q8.8) arithmetic tests. All sim math must be exact integer
-- arithmetic on Lua numbers; no platform-dependent float behavior.
local T = require("tests.lib")
local fx = require("src.sim.fixed")

local function F(n) return fx.from_int(n) end
local function R(num, den) return fx.from_ratio(num, den) end

return {
  { name = "fixed: scale is 256 (Q8.8)", fn = function()
    T.eq(fx.SCALE, 256)
    T.eq(fx.SHIFT, 8)
  end },
  { name = "fixed: from_int / to_int round-trip", fn = function()
    for _, n in ipairs({ 0, 1, -1, 7, -7, 1024, -1024 }) do
      T.eq(fx.to_int(F(n)), n)
    end
  end },
  { name = "fixed: to_int floors toward -inf", fn = function()
    T.eq(fx.to_int(R(29, 10)), 2)   -- 2.9 -> 2
    T.eq(fx.to_int(R(-1, 10)), -1)  -- -0.1 -> -1
    T.eq(fx.to_int(R(-3, 2)), -2)   -- -1.5 -> -2
  end },
  { name = "fixed: from_ratio truncates toward zero", fn = function()
    T.eq(R(1, 2), 128)
    T.eq(R(-1, 2), -128)
    T.eq(R(1, 3), 85)    -- 0.3333.. * 256 = 85.33 -> 85
    T.eq(R(-1, 3), -85)
    T.eq(R(10, 4), 640)  -- 2.5
  end },
  { name = "fixed: add / sub", fn = function()
    T.eq(fx.add(F(3), F(-5)), F(-2))
    T.eq(fx.sub(F(3), F(-5)), F(8))
    T.eq(fx.add(R(1, 2), R(1, 2)), F(1))
  end },
  { name = "fixed: mul truncates sub-scale remainder toward zero", fn = function()
    T.eq(fx.mul(F(3), F(4)), F(12))
    T.eq(fx.mul(R(3, 2), R(3, 2)), R(9, 4))  -- 2.25 exact in Q8.8
    T.eq(fx.mul(R(1, 3), R(1, 3)), 28)       -- 85*85/256 = 28.22 -> 28
    T.eq(fx.mul(R(-1, 3), R(1, 3)), -28)     -- symmetric truncation
    T.eq(fx.mul(F(-3), F(-4)), F(12))
    T.eq(fx.mul(F(0), F(12345)), 0)
  end },
  { name = "fixed: div truncates toward zero", fn = function()
    T.eq(fx.div(F(1), F(2)), R(1, 2))
    T.eq(fx.div(F(1), F(3)), R(1, 3))
    T.eq(fx.div(F(-1), F(3)), R(-1, 3))
    T.eq(fx.div(F(10), F(4)), R(5, 2))
    T.throws(function() fx.div(F(1), 0) end, "divide by zero must throw")
  end },
  { name = "fixed: frac returns sub-unit remainder", fn = function()
    T.eq(fx.frac(R(5, 2)), 128)
    T.eq(fx.frac(F(3)), 0)
  end },
  { name = "fixed: clamp", fn = function()
    T.eq(fx.clamp(F(5), F(0), F(10)), F(5))
    T.eq(fx.clamp(F(-1), F(0), F(10)), F(0))
    T.eq(fx.clamp(F(11), F(0), F(10)), F(10))
  end },
  { name = "fixed: to_number is render-side only", fn = function()
    T.eq(fx.to_number(R(3, 2)), 1.5)
  end },
  { name = "fixed: range guard rejects oversized mul operands", fn = function()
    T.throws(function() fx.mul(fx.MAX_SAFE + 1, F(2)) end)
    T.throws(function() fx.mul(F(2), fx.MAX_SAFE + 1) end)
  end },
  { name = "fixed: repeated computation is bit-identical", fn = function()
    local function compute()
      local x = R(1, 3)
      for _ = 1, 100 do
        x = fx.add(fx.mul(x, R(7, 10)), R(-1, 7))
      end
      return x
    end
    T.eq(compute(), compute())
  end },
}
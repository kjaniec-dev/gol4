-- Player attribute schema (G1). Values are populated for real in G13 with
-- RAM-verified numbers; until then every value in src/data is a clearly
-- tagged placeholder. Schema follows the documented stat model:
-- Power / Shoot / Defense + run type A-D (REFERENCE_SPEC §11, AT-01).
-- Numeric scale (0..255 here) is PROVISIONAL (ESTIMATED), pending measurement
-- queue #6 — do not treat as parity.

local attributes = {}

attributes.STAT_KEYS = { "power", "shoot", "defense" }
attributes.RUN_TYPES = { "A", "B", "C", "D" }
attributes.PERSONALITIES = { "obedient", "stubborn", "disobedient", "uncertain" }

local function contains(list, v)
  for _, x in ipairs(list) do
    if x == v then return true end
  end
  return false
end

function attributes.validate(a)
  if type(a) ~= "table" then return false, "attributes must be a table" end
  for _, key in ipairs(attributes.STAT_KEYS) do
    local v = a[key]
    if type(v) ~= "number" or v ~= math.floor(v) or v < 0 or v > 255 then
      return false, "bad stat " .. key .. ": " .. tostring(v)
    end
  end
  if not contains(attributes.RUN_TYPES, a.run_type) then
    return false, "bad run_type: " .. tostring(a.run_type)
  end
  return true
end

return attributes
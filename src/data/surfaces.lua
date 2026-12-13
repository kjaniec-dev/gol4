-- Surface schema + G1 placeholders. Documented: grass/dirt/sand, humidity
-- 0-4 (W-01..03). Numeric friction values are PROVISIONAL (ESTIMATED),
-- pending measurement queue #7 (G11). Effects on movement/ball are NOT
-- implemented in G1.

local fx = require("src.sim.fixed")

local surfaces = {}

surfaces.KINDS = { "grass", "dirt", "sand" }
surfaces.HUMIDITY_MIN = 0
surfaces.HUMIDITY_MAX = 4

surfaces.list = {
  -- PROVISIONAL (ESTIMATED): friction placeholders, measurement queue #7.
  { kind = "grass", friction = fx.from_ratio(1, 2), humidity = 0 },
  { kind = "dirt", friction = fx.from_ratio(3, 5), humidity = 0 },
  { kind = "sand", friction = fx.from_ratio(4, 5), humidity = 0 },
}

function surfaces.validate(s)
  if type(s) ~= "table" then return false, "surface must be a table" end
  local known = false
  for _, k in ipairs(surfaces.KINDS) do
    if k == s.kind then known = true end
  end
  if not known then return false, "bad kind: " .. tostring(s.kind) end
  if type(s.friction) ~= "number" or s.friction ~= math.floor(s.friction) or s.friction < 0 then
    return false, "friction must be a non-negative fixed-point integer"
  end
  if type(s.humidity) ~= "number" or s.humidity ~= math.floor(s.humidity)
    or s.humidity < surfaces.HUMIDITY_MIN or s.humidity > surfaces.HUMIDITY_MAX then
    return false, "humidity out of range: " .. tostring(s.humidity)
  end
  return true
end

function surfaces.by_kind(kind)
  for _, s in ipairs(surfaces.list) do
    if s.kind == kind then return s end
  end
  return nil
end

return surfaces
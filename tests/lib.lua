-- Minimal assertion helpers for the headless test suite (no external deps).
local lib = {}

local function fail(msg)
  error(msg or "assertion failed", 3)
end

function lib.ok(v, msg)
  if not v then
    fail(msg or ("expected truthy, got " .. tostring(v)))
  end
end

function lib.eq(a, b, msg)
  if a ~= b then
    fail((msg or "eq") .. ": expected " .. tostring(b) .. ", got " .. tostring(a))
  end
end

function lib.neq(a, b, msg)
  if a == b then
    fail((msg or "neq") .. ": values are equal: " .. tostring(a))
  end
end

function lib.near(a, b, tol, msg)
  if math.abs(a - b) > tol then
    fail((msg or "near") .. ": expected " .. tostring(b) .. " +/- " .. tol .. ", got " .. tostring(a))
  end
end

function lib.throws(fn, msg)
  local ok = pcall(fn)
  if ok then
    fail(msg or "expected function to throw")
  end
end

function lib.table_eq(a, b, msg)
  local function deep(x, y, path)
    if type(x) ~= type(y) then
      fail((msg or "table_eq") .. ": type mismatch at " .. path)
    end
    if type(x) ~= "table" then
      if x ~= y then
        fail((msg or "table_eq") .. ": mismatch at " .. path .. ": " .. tostring(x) .. " ~= " .. tostring(y))
      end
      return
    end
    for k, v in pairs(x) do
      deep(v, y[k], path .. "." .. tostring(k))
    end
    for k in pairs(y) do
      if x[k] == nil then
        fail((msg or "table_eq") .. ": extra key at " .. path .. "." .. tostring(k))
      end
    end
  end
  deep(a, b, "root")
end

return lib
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

-- Platform-aware file listing: LuaJIT's io.popen uses cmd.exe on Windows
-- (not the msys2 shell), so POSIX ls/find cannot be assumed.
function lib.list_lua(dir)
  local windows = package.config:sub(1, 1) == "\\"
  local cmd
  if windows then
    cmd = string.format('dir /b "%s\\*.lua" 2>nul', dir)
  else
    cmd = string.format("ls %s/*.lua 2>/dev/null", dir)
  end
  local p = io.popen(cmd)
  if not p then return {} end
  local out = {}
  for line in p:lines() do
    line = line:gsub("\r$", "")
    if line:match("%.lua$") then
      if not line:find("[/\\]") then
        line = dir .. "/" .. line -- dir /b prints bare names
      end
      out[#out + 1] = (line:gsub("\\", "/"))
    end
  end
  p:close()
  table.sort(out)
  return out
end

function lib.mkdir_p(path)
  if package.config:sub(1, 1) == "\\" then
    os.execute('mkdir "' .. path:gsub("/", "\\") .. '" 2>nul')
  else
    os.execute("mkdir -p '" .. path .. "'")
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
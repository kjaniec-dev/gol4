-- Headless test runner. Usage: luajit tests/run.lua [name-filter]
-- Discovers tests/test_*.lua in sorted order; each file returns an array of
-- { name = "...", fn = function() ... end }. Exits non-zero on any failure.
package.path = "./?.lua;./?/init.lua;" .. package.path

local lib = require("tests.lib")
local filter = arg and arg[1]

local function list_test_files()
  local files = {}
  for _, f in ipairs(lib.list_lua("tests")) do
    if f:match("^tests/test_.*%.lua$") then
      files[#files + 1] = f
    end
  end
  return files
end

local total, failed = 0, 0
local failures = {}

for _, file in ipairs(list_test_files()) do
  local chunk, err = loadfile(file)
  if not chunk then
    error("cannot load " .. file .. ": " .. tostring(err))
  end
  local cases = chunk()
  assert(type(cases) == "table", file .. " must return an array of test cases")
  for _, case in ipairs(cases) do
    if not filter or case.name:find(filter, 1, true) then
      total = total + 1
      local ok, cerr = pcall(case.fn)
      if ok then
        print("PASS " .. case.name)
      else
        failed = failed + 1
        failures[#failures + 1] = { name = case.name, err = tostring(cerr) }
        print("FAIL " .. case.name .. "\n     " .. tostring(cerr))
      end
    end
  end
end

print(string.format("\n%d tests, %d failures", total, failed))
if total == 0 and not filter then
  io.stderr:write("error: no test files discovered (refusing to report success)\n")
  os.exit(2)
end
if failed > 0 then
  for _, f in ipairs(failures) do
    print("  FAILED: " .. f.name)
  end
  os.exit(1)
end
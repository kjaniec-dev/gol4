-- Headless test runner. Usage: luajit tests/run.lua [name-filter]
-- Discovers tests/test_*.lua in sorted order; each file returns an array of
-- { name = "...", fn = function() ... end }. Exits non-zero on any failure.
package.path = "./?.lua;./?/init.lua;" .. package.path

local lfs_ok, lfs = pcall(require, "lfs")
local filter = arg and arg[1]

local function list_test_files()
  local files = {}
  if lfs_ok then
    for f in lfs.dir("tests") do
      if f:match("^test_.*%.lua$") then
        files[#files + 1] = "tests/" .. f
      end
    end
  else
    -- No luafilesystem: ask the shell (POSIX) or fall back to a fixed list.
    local p = io.popen('ls tests/test_*.lua 2>/dev/null || dir /b tests\\test_*.lua 2>nul')
    if p then
      for line in p:lines() do
        line = line:gsub("\r$", "")
        if line:match("^tests[/\\]") then
          files[#files + 1] = line:gsub("\\", "/")
        end
      end
      p:close()
    end
  end
  table.sort(files)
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
if failed > 0 then
  for _, f in ipairs(failures) do
    print("  FAILED: " .. f.name)
  end
  os.exit(1)
end
#!/usr/bin/env luajit
-- Syntax-check every Lua file in the repo (loadfile only; nothing executes).
-- Cross-platform: runs under LuaJIT on Linux/macOS/Windows (msys2).
package.path = "./?.lua;./?/init.lua;" .. package.path

local p = io.popen('find . -name "*.lua" -not -path "./.git/*" '
  .. '-not -path "./.worktrees/*" -not -path "./.serena/*" -not -path "./build/*"')
if not p then
  io.stderr:write("error: cannot list files (find unavailable)\n")
  os.exit(2)
end
local count, failed = 0, 0
for file in p:lines() do
  count = count + 1
  local chunk, err = loadfile(file)
  if not chunk then
    failed = failed + 1
    io.stderr:write("SYNTAX FAIL " .. file .. ": " .. tostring(err) .. "\n")
  end
end
p:close()
print(string.format("syntax: %d files checked, %d failures", count, failed))
os.exit(failed > 0 and 1 or 0)
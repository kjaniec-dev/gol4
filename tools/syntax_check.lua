#!/usr/bin/env luajit
-- Syntax-check every Lua file in the repo (loadfile only; nothing executes).
-- Cross-platform: LuaJIT's io.popen uses cmd.exe on Windows, so listing is
-- platform-aware (dir /s /b there, find on POSIX).
package.path = "./?.lua;./?/init.lua;" .. package.path

local windows = package.config:sub(1, 1) == "\\"
local cmd
if windows then
  cmd = "dir /s /b *.lua 2>nul"
else
  cmd = 'find . -name "*.lua" -not -path "./.git/*" '
    .. '-not -path "./.worktrees/*" -not -path "./.serena/*" -not -path "./build/*"'
end

local function excluded(file)
  return file:find("/.git/", 1, true) or file:find("/.worktrees/", 1, true)
    or file:find("/.serena/", 1, true) or file:find("/build/", 1, true)
    or file:find("^build/") or file:find("^%./build/")
end

local p = io.popen(cmd)
if not p then
  io.stderr:write("error: cannot list files\n")
  os.exit(2)
end
local count, failed = 0, 0
for file in p:lines() do
  file = file:gsub("\r$", ""):gsub("\\", "/")
  if file:match("%.lua$") and not excluded(file) then
    count = count + 1
    local chunk, err = loadfile(file)
    if not chunk then
      failed = failed + 1
      io.stderr:write("SYNTAX FAIL " .. file .. ": " .. tostring(err) .. "\n")
    end
  end
end
p:close()
if count == 0 then
  io.stderr:write("error: no Lua files discovered\n")
  os.exit(2)
end
print(string.format("syntax: %d files checked, %d failures", count, failed))
os.exit(failed > 0 and 1 or 0)
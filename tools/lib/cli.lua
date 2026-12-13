-- Tiny --key value argument parser for harness CLIs.
local cli = {}

function cli.parse(args)
  local out = {}
  local i = 1
  while i <= #args do
    local a = args[i]
    if a:sub(1, 2) == "--" then
      local key = a:sub(3)
      local v = args[i + 1]
      if v == nil or v:sub(1, 2) == "--" then
        out[key] = true
        i = i + 1
      else
        out[key] = v
        i = i + 2
      end
    else
      out[#out + 1] = a
      i = i + 1
    end
  end
  return out
end

function cli.die(msg)
  io.stderr:write("error: " .. msg .. "\n")
  os.exit(2)
end

function cli.read_file(path)
  local f = io.open(path, "r")
  if not f then cli.die("cannot read " .. tostring(path)) end
  local s = f:read("*a")
  f:close()
  return s
end

-- Binary write: artifacts must be byte-identical across platforms (Windows
-- text mode would translate \n to \r\n and break canonical comparisons).
function cli.write_file(path, s)
  local f = io.open(path, "wb")
  if not f then cli.die("cannot write " .. tostring(path)) end
  f:write(s)
  f:close()
end

return cli
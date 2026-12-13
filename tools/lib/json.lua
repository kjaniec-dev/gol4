-- Minimal JSON encoder/decoder for the measurement harness (offline tooling
-- only; the production simulation never depends on this module).
-- Encoding is canonical: object keys sorted, integers without decimals.
-- Empty tables encode as [] (arrays); object keys must be strings.

local json = {}

local function encode_string(s)
  local out = { '"' }
  for i = 1, #s do
    local c = s:byte(i)
    if c == 34 then
      out[#out + 1] = '\\"'
    elseif c == 92 then
      out[#out + 1] = "\\\\"
    elseif c == 8 then
      out[#out + 1] = "\\b"
    elseif c == 12 then
      out[#out + 1] = "\\f"
    elseif c == 10 then
      out[#out + 1] = "\\n"
    elseif c == 13 then
      out[#out + 1] = "\\r"
    elseif c == 9 then
      out[#out + 1] = "\\t"
    elseif c < 32 then
      out[#out + 1] = string.format("\\u%04x", c)
    else
      out[#out + 1] = string.char(c) -- raw UTF-8 bytes pass through
    end
  end
  out[#out + 1] = '"'
  return table.concat(out)
end

local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k ~= math.floor(k) or k < 1 then
      return false
    end
    n = n + 1
  end
  return n == #t
end

local function encode(v)
  local tv = type(v)
  if v == nil then
    return "null"
  elseif tv == "boolean" then
    return v and "true" or "false"
  elseif tv == "number" then
    if v == math.floor(v) and math.abs(v) < 2 ^ 53 then
      return string.format("%d", v)
    end
    return string.format("%.17g", v)
  elseif tv == "string" then
    return encode_string(v)
  elseif tv == "table" then
    if is_array(v) then
      local parts = {}
      for i = 1, #v do
        parts[i] = encode(v[i])
      end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do
      if type(k) ~= "string" then
        error("json: object keys must be strings")
      end
      keys[#keys + 1] = k
    end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
      parts[#parts + 1] = encode_string(k) .. ":" .. encode(v[k])
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  error("json: cannot encode " .. tv)
end

json.encode = encode

-- Decoder ----------------------------------------------------------------

local function utf8_encode(cp)
  if cp < 0x80 then
    return string.char(cp)
  elseif cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
  elseif cp < 0x10000 then
    return string.char(0xE0 + math.floor(cp / 4096),
      0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
  end
  return string.char(0xF0 + math.floor(cp / 262144),
    0x80 + math.floor(cp / 4096) % 64,
    0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local function decoder(s)
  local pos = 1

  local function err(msg)
    error(string.format("json: %s at position %d", msg, pos), 2)
  end

  local function skip_ws()
    while pos <= #s and s:sub(pos, pos):match("[ \t\r\n]") do
      pos = pos + 1
    end
  end

  local function peek()
    return s:sub(pos, pos)
  end

  local parse_value

  local function parse_string()
    if peek() ~= '"' then err("expected string") end
    pos = pos + 1
    local out = {}
    while true do
      if pos > #s then err("unterminated string") end
      local c = s:sub(pos, pos)
      if c == '"' then
        pos = pos + 1
        return table.concat(out)
      elseif c == "\\" then
        pos = pos + 1
        local e = s:sub(pos, pos)
        pos = pos + 1
        if e == '"' then out[#out + 1] = '"'
        elseif e == "\\" then out[#out + 1] = "\\"
        elseif e == "/" then out[#out + 1] = "/"
        elseif e == "b" then out[#out + 1] = "\b"
        elseif e == "f" then out[#out + 1] = "\f"
        elseif e == "n" then out[#out + 1] = "\n"
        elseif e == "r" then out[#out + 1] = "\r"
        elseif e == "t" then out[#out + 1] = "\t"
        elseif e == "u" then
          local hex = s:sub(pos, pos + 3)
          if not hex:match("^%x%x%x%x$") then err("bad \\u escape") end
          pos = pos + 4
          local cp = tonumber(hex, 16)
          if cp >= 0xD800 and cp <= 0xDBFF and s:sub(pos, pos + 1) == "\\u" then
            local hex2 = s:sub(pos + 2, pos + 5)
            if hex2:match("^%x%x%x%x$") then
              local lo = tonumber(hex2, 16)
              if lo >= 0xDC00 and lo <= 0xDFFF then
                cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
                pos = pos + 6
              end
            end
          end
          out[#out + 1] = utf8_encode(cp)
        else
          err("bad escape: " .. e)
        end
      else
        out[#out + 1] = c
        pos = pos + 1
      end
    end
  end

  local function parse_number()
    local start = pos
    if peek() == "-" then pos = pos + 1 end
    while pos <= #s and s:sub(pos, pos):match("[%d%.eE%+%-]") do
      pos = pos + 1
    end
    local text = s:sub(start, pos - 1)
    local v = tonumber(text)
    if not v then err("bad number: " .. text) end
    return v
  end

  local function parse_object()
    pos = pos + 1 -- {
    local obj = {}
    skip_ws()
    if peek() == "}" then
      pos = pos + 1
      return obj
    end
    while true do
      skip_ws()
      local key = parse_string()
      skip_ws()
      if peek() ~= ":" then err("expected ':'") end
      pos = pos + 1
      skip_ws()
      obj[key] = parse_value()
      skip_ws()
      local c = peek()
      if c == "}" then
        pos = pos + 1
        return obj
      elseif c ~= "," then
        err("expected ',' or '}'")
      end
      pos = pos + 1
    end
  end

  local function parse_array()
    pos = pos + 1 -- [
    local arr = {}
    skip_ws()
    if peek() == "]" then
      pos = pos + 1
      return arr
    end
    while true do
      skip_ws()
      arr[#arr + 1] = parse_value()
      skip_ws()
      local c = peek()
      if c == "]" then
        pos = pos + 1
        return arr
      elseif c ~= "," then
        err("expected ',' or ']'")
      end
      pos = pos + 1
    end
  end

  parse_value = function()
    skip_ws()
    local c = peek()
    if c == '"' then return parse_string() end
    if c == "{" then return parse_object() end
    if c == "[" then return parse_array() end
    if s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true end
    if s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false end
    if s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil end
    if c == "-" or c:match("%d") then return parse_number() end
    err("unexpected character: " .. c)
  end

  return function()
    local v = parse_value()
    skip_ws()
    if pos <= #s then err("trailing content") end
    return v
  end
end

function json.decode(s)
  if type(s) ~= "string" then error("json: decode expects a string") end
  return decoder(s)()
end

return json
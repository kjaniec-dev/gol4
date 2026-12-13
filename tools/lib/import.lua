-- Import of owner-provided emulator traces into the normalized GOL4
-- reference format. Supported inputs:
--   * FCEUX .fm2 movie (v3, input log only; commands other than 0 rejected)
--   * CSV RAM-watch export: header "frame,var1,var2,..." + numeric rows
--
-- All imported traces MUST carry evidence metadata (ROM revision, emulator,
-- rational fps, scenario, evidence class). Nothing here executes a ROM or
-- requires one; fixtures used in tests are synthetic.

local input = require("src.sim.input")

local imp = {}

-- Exact rationals from PPU clocks (NesDev): NTSC 5369317.5 Hz / 89342 dots,
-- PAL 5320342.5 Hz / 106392 dots. These are emulator timebases, not claims
-- about original gameplay timing.
imp.FPS_PRESETS = {
  ["nes-ntsc"] = { 10738635, 178684 },
  ["nes-pal"] = { 3546895, 70928 },
}

function imp.parse_fps(spec)
  local preset = imp.FPS_PRESETS[spec]
  if preset then return preset[1], preset[2] end
  local num, den = spec:match("^(%d+)/(%d+)$")
  if num then
    num, den = tonumber(num), tonumber(den)
    assert(num > 0 and den > 0, "fps ratio must be positive")
    return num, den
  end
  local int, frac = spec:match("^(%d+)%.(%d+)$")
  if int then
    den = 10 ^ #frac
    return tonumber(int) * den + tonumber(frac), den
  end
  if spec:match("^%d+$") then
    return tonumber(spec), 1
  end
  error("cannot parse fps spec: " .. tostring(spec))
end

-- FCEUX fm2 button order per port: right,left,down,up,start,select,B,A
local FM2_ORDER = { "right", "left", "down", "up", "start", "select", "b", "a" }

local function port_mask(s)
  if s == nil or s == "" then return 0 end
  assert(#s == 8, "fm2 port field must have 8 button chars: " .. s)
  local names = {}
  for i = 1, 8 do
    local c = s:sub(i, i)
    if c ~= "." then
      names[#names + 1] = FM2_ORDER[i]
    end
  end
  return input.mask(names)
end

function imp.parse_fm2(text)
  local frames = {}
  for line in text:gmatch("[^\r\n]+") do
    if line:sub(1, 1) == "|" then
      local fields = {}
      for field in line:gmatch("[^|]+") do
        fields[#fields + 1] = field
      end
      -- fields[1] = command, fields[2..] = ports
      assert(fields[1] == "0", "unsupported fm2 command: " .. tostring(fields[1]))
      frames[#frames + 1] = {
        frame = #frames,
        inputs = { port_mask(fields[2]), port_mask(fields[3]) },
      }
    end
  end
  assert(#frames > 0, "no fm2 input frames found")
  return frames
end

function imp.parse_csv(text)
  local lines = {}
  for line in text:gmatch("[^\r\n]+") do
    if line:match("%S") then
      lines[#lines + 1] = line
    end
  end
  assert(#lines >= 2, "csv needs a header and at least one row")
  local cols = {}
  for col in lines[1]:gmatch("[^,]+") do
    cols[#cols + 1] = col:match("^%s*(.-)%s*$")
  end
  assert(cols[1] == "frame", "first csv column must be 'frame'")
  local vars = {}
  for i = 2, #cols do vars[#vars + 1] = cols[i] end
  local rows = {}
  for i = 2, #lines do
    local fields = {}
    for field in lines[i]:gmatch("[^,]+") do
      fields[#fields + 1] = field:match("^%s*(.-)%s*$")
    end
    assert(#fields == #cols, "csv row " .. i .. " column count mismatch")
    local state = {}
    for j = 2, #cols do
      local v = tonumber(fields[j])
      assert(v, "csv value not numeric: " .. tostring(fields[j]))
      state[cols[j]] = v
    end
    rows[#rows + 1] = { frame = tonumber(fields[1]), state = state }
  end
  return vars, rows
end

function imp.build_reference_header(opts, vars, nframes, imported_from)
  assert(type(opts.rom_revision) == "string" and #opts.rom_revision > 0,
    "--rom-revision is required (identify the exact ROM revision measured)")
  assert(type(opts.emulator) == "string" and #opts.emulator > 0, "--emulator is required")
  assert(type(opts.scenario) == "string" and #opts.scenario > 0, "--scenario is required")
  local num, den = imp.parse_fps(assert(opts.fps, "--fps is required"))
  local class = opts.evidence_class or "DOCUMENTED"
  return {
    format = "gol4-trace",
    version = 1,
    kind = "reference",
    vars = vars,
    frames = nframes,
    source = {
      rom_revision = opts.rom_revision,
      emulator = opts.emulator,
      emulator_version = opts.emulator_version or "unknown",
      fps = { num = num, den = den },
      scenario = opts.scenario,
      region = opts.region or "unknown",
      evidence_class = class,
      imported_from = imported_from,
      import_tool = "gol4-import/1",
    },
  }
end

return imp
-- GOL4 trace capture/serialization for the measurement harness.
-- Offline tooling: may require the sim, but the sim never requires tools.
--
-- Format: JSON Lines. Line 1 = header object; each following line = one
-- per-tick record. See tools/trace_format.md for the full specification.

local sim = require("src.sim.sim")
local state = require("src.sim.state")
local input = require("src.sim.input")
local json = require("tools.lib.json")

local trace = {}

trace.FORMAT = "gol4-trace"
trace.VERSION = 1
trace.EVIDENCE_CLASSES = { VERIFIED = true, DOCUMENTED = true, ESTIMATED = true, UNKNOWN = true }

-- Flat, comparison-friendly view of world state (fixed-point integers).
function trace.flatten(world)
  local s = { tick = world.tick, paused = world.paused and 1 or 0, rng = world.rng.s }
  for _, p in ipairs(world.players) do
    s["p" .. p.id .. "_x"] = p.x
    s["p" .. p.id .. "_y"] = p.y
    s["p" .. p.id .. "_mask"] = p.mask
    -- G3: movement state for trajectory comparison (jump height, velocity, gait).
    s["p" .. p.id .. "_z"] = p.z
    s["p" .. p.id .. "_vx"] = p.vx
    s["p" .. p.id .. "_vy"] = p.vy
    s["p" .. p.id .. "_vz"] = p.vz
    s["p" .. p.id .. "_state"] = p.state
    s["p" .. p.id .. "_face"] = p.face
    s["p" .. p.id .. "_gait"] = p.gait
  end
  -- G2: camera offsets are part of the deterministic trace (scroll replays).
  s.cam_x = world.cam.x
  s.cam_y = world.cam.y
  -- G4: ball state for trajectory/possession comparison (measurement queue #3).
  local b = world.ball
  s.ball_x, s.ball_y, s.ball_z = b.x, b.y, b.z
  s.ball_vx, s.ball_vy, s.ball_vz = b.vx, b.vy, b.vz
  s.ball_owner, s.ball_state = b.owner, b.state
  -- G5: match lifecycle / scoring for full-match comparison.
  if world.match then
    local m = world.match
    s.m_phase, s.m_half, s.m_clock = m.phase, m.half, m.clock
    s.m_score1, s.m_score2 = m.score[1], m.score[2]
    s.m_result, s.controlled = m.result, world.controlled
  end
  return s
end

-- Run a scenario headlessly and capture the full GOL4 trace.
function trace.capture(scenario)
  assert(type(scenario.name) == "string", "scenario needs a name")
  local w = sim.from_scenario(scenario)
  local tl = input.timeline(scenario.ticks, scenario.players, scenario.events or {})
  local records = {}
  for t = 1, scenario.ticks do
    sim.step(w, tl[t])
    records[t] = { tick = t, inputs = tl[t], state = trace.flatten(w) }
  end
  local hash = state.hash(w)
  local header = {
    format = trace.FORMAT,
    version = trace.VERSION,
    kind = "gol4",
    engine = "gol4-dev",
    tick_hz = sim.TICK_HZ,
    scenario = scenario.name,
    seed = scenario.seed,
    players = scenario.players,
    ticks = scenario.ticks,
    final_hash = hash,
  }
  return header, records, hash
end

function trace.write_jsonl(path, header, records)
  -- Binary mode: canonical LF line endings on every platform.
  local f = assert(io.open(path, "wb"))
  f:write(json.encode(header), "\n")
  for _, r in ipairs(records) do
    f:write(json.encode(r), "\n")
  end
  f:close()
end

function trace.read_jsonl(path)
  local f = assert(io.open(path, "r"))
  local header, records = nil, {}
  for line in f:lines() do
    if line:match("%S") then
      local v = json.decode(line)
      if not header then
        header = v
      else
        records[#records + 1] = v
      end
    end
  end
  f:close()
  assert(header, "empty trace file: " .. path)
  return header, records
end

-- Reference traces must carry evidence metadata (AGENTS.md rule 3).
-- Timebase values must be finite: NaN/inf fps would corrupt alignment (F-02b).
local function is_finite(x)
  return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

function trace.validate_reference(header)
  if type(header) ~= "table" then return false, "header must be a table" end
  if header.format ~= trace.FORMAT then return false, "bad format" end
  if header.version ~= trace.VERSION then return false, "bad version" end
  if header.kind ~= "reference" then return false, "kind must be 'reference'" end
  local s = header.source
  if type(s) ~= "table" then return false, "missing source metadata" end
  if type(s.rom_revision) ~= "string" or #s.rom_revision == 0 then
    return false, "missing source.rom_revision"
  end
  if type(s.emulator) ~= "string" or #s.emulator == 0 then
    return false, "missing source.emulator"
  end
  if type(s.fps) ~= "table" or not is_finite(s.fps.num) or not is_finite(s.fps.den)
    or s.fps.num <= 0 or s.fps.den <= 0
    or s.fps.num ~= math.floor(s.fps.num) or s.fps.den ~= math.floor(s.fps.den) then
    return false, "missing/invalid source.fps {num,den}"
  end
  if type(s.scenario) ~= "string" or #s.scenario == 0 then
    return false, "missing source.scenario"
  end
  if not trace.EVIDENCE_CLASSES[s.evidence_class] then
    return false, "missing/invalid source.evidence_class"
  end
  return true
end

-- Map a reference frame (0-based) to a GOL4 tick (1-based) by nearest
-- rounding of elapsed time: tick = round(frame * tick_hz / fps) + 1.
-- The GOL4 sim clock (exactly 60 Hz) is NOT the emulator frame clock;
-- this explicit rational alignment is the only place they meet.
-- Integer arithmetic throughout; intermediates < 2^53 for realistic lengths.
function trace.align_tick(frame, fps_num, fps_den, tick_hz)
  local numer = frame * tick_hz * fps_den * 2 + fps_num
  local denom = 2 * fps_num
  return math.floor(numer / denom) + 1
end

return trace
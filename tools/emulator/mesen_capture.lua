-- Example Mesen (Mesen2) Lua capture script (SCAFFOLD — run inside Mesen by
-- the owner, offline, with a legally obtained ROM; never commit the ROM).
--
-- Mesen's scripting API is preferred for automated measurements: frame-end
-- callbacks give per-frame RAM values without manual frame counting.
-- API names below target Mesen2; verify against your Mesen version's Lua
-- documentation (Tools > Scripting). Addresses are UNKNOWN placeholders:
-- locate variables via RAM search / visual correlation first.

local ADDRS = {
  p1_x = 0x0000, -- PROVISIONAL placeholder address — replace after RAM search
  p1_y = 0x0000, -- PROVISIONAL placeholder address — replace after RAM search
  -- G2 measurement queue #1: camera scroll offsets. Locate via RAM search by
  -- correlating with visible scroll while frame-stepping a controlled run.
  cam_x = 0x0000, -- PROVISIONAL placeholder address — replace after RAM search
  cam_y = 0x0000, -- PROVISIONAL placeholder address — replace after RAM search
}

-- Refuse to capture with placeholder addresses: apparently valid measurement
-- evidence must never be produced from unconfigured RAM locations (F-02).
for name, addr in pairs(ADDRS) do
  if addr == 0x0000 then
    error("GOL4 capture: RAM address for '" .. name .. "' is unconfigured (0x0000). "
      .. "Locate it via RAM search and edit ADDRS before capturing.", 0)
  end
end

local out = assert(io.open("gol4_reference_capture.csv", "w"))
out:write("frame,p1_x,p1_y,cam_x,cam_y\n")
local frame = 0

local function onFrameEnd()
  local x = emu.read(ADDRS.p1_x, emu.memType.cpuDebug)
  local y = emu.read(ADDRS.p1_y, emu.memType.cpuDebug)
  local cx = emu.read(ADDRS.cam_x, emu.memType.cpuDebug)
  local cy = emu.read(ADDRS.cam_y, emu.memType.cpuDebug)
  out:write(string.format("%d,%d,%d,%d,%d\n", frame, x, y, cx, cy))
  out:flush()
  frame = frame + 1
end

emu.addEventCallback(onFrameEnd, emu.eventType.frameEnded)

-- Inputs: record a Mesen movie alongside the RAM capture, or poll
-- emu.getInput() per frame if your Mesen version exposes it; export to the
-- CSV/fm2 forms accepted by tools/import_trace.lua.
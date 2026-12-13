-- Example FCEUX Lua capture script (SCAFFOLD — run inside FCEUX by the owner,
-- offline, with a legally obtained ROM; never commit the ROM or rips).
--
-- Dumps per-frame RAM-watch values to CSV for tools/import_trace.lua.
-- The addresses below are UNKNOWN placeholders: locate the real variables
-- with FCEUX's RAM search / cheat search while performing a controlled
-- scenario (e.g. walk right on dry grass). A full RAM map is NOT required.
--
-- Usage in FCEUX: File > Lua > New Lua Script Window, load this file, run.
-- Record inputs separately with FCEUX's movie recording (.fm2), then import
-- both with tools/import_trace.lua.

local ADDRS = {
  p1_x = 0x0000, -- PROVISIONAL placeholder address — replace after RAM search
  p1_y = 0x0000, -- PROVISIONAL placeholder address — replace after RAM search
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
out:write("frame,p1_x,p1_y\n")

local frame = 0
while true do
  out:write(string.format("%d,%d,%d\n",
    frame,
    memory.readbyte(ADDRS.p1_x),
    memory.readbyte(ADDRS.p1_y)))
  out:flush()
  frame = frame + 1
  emu.frameadvance() -- script drives the emulator frame-by-frame (automated)
end
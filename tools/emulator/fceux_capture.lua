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
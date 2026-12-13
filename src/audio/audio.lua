-- Audio placeholder (G1). Strictly one-way: audio never feeds the sim.
-- Original/licensed audio assets arrive incrementally (final pass G19);
-- no extracted or copyrighted audio is ever committed.

local audio = {}

function audio.init()
  -- No sources yet; keep the module boundary explicit from day one.
end

function audio.play(_name)
  -- No-op placeholder until licensed/original SFX exist.
end

return audio
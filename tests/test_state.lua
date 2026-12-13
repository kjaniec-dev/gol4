-- Canonical state serialization and reproducible state hashes.
-- Hash goldens computed independently (Python, exact integer arithmetic).
local T = require("tests.lib")
local state = require("src.sim.state")
local sim = require("src.sim.sim")

return {
  { name = "state: u32 mul wraps exactly at 2^32", fn = function()
    T.eq(state.u32_mul(4294967295, 4294967295), 1)
    T.eq(state.u32_mul(123456789, 987654321), 4227814277)
    T.eq(state.u32_mul(0, 12345), 0)
    T.eq(state.u32_mul(65536, 65536), 0)
  end },
  { name = "state: hash goldens (independent computation)", fn = function()
    T.eq(state.hash_hex(""), "811c9dc5")
    T.eq(state.hash_hex("gol4"), "817bd601")
    T.eq(state.hash_hex("hello world"), "57e873db")
  end },
  { name = "state: hash is stable across repeated calls", fn = function()
    local s = "the quick brown fox jumps over the lazy dog"
    T.eq(state.hash_hex(s), state.hash_hex(s))
  end },
  { name = "state: canonical serialization of a known world", fn = function()
    local w = sim.new({ seed = 0, players = 1 })
    sim.step(w, { 0 })
    -- G3: movement fields are canonical (format v3); idle player at pitch centre.
    local expected = "gol4-state-v3\n"
      .. "tick=1\npaused=0\nrng=0\nplayers=1\n"
      .. "p1.x=65536\np1.y=28672\np1.z=0\np1.vx=0\np1.vy=0\np1.vz=0\n"
      .. "p1.face=2\np1.gait=0\np1.state=0\np1.tap_dir=-1\np1.tap_tick=-1000\np1.land=0\np1.mask=0\n"
      .. "cam.x=65536\ncam.y=4608\n"
    T.eq(state.serialize(w), expected)
  end },
  { name = "state: canonical hash golden for known world", fn = function()
    local w = sim.new({ seed = 0, players = 1 })
    sim.step(w, { 0 })
    T.eq(state.hash(w), "87032d57")
  end },
  { name = "state: serialization is integer-only and order-stable", fn = function()
    local w = sim.new({ seed = 7, players = 4 })
    sim.step(w, { 8, 4, 16, 32 })
    local s1 = state.serialize(w)
    local s2 = state.serialize(w)
    T.eq(s1, s2)
    for line in s1:gmatch("[^\n]+") do
      if line ~= "gol4-state-v3" then
        T.ok(line:match("=%-?%d+$"), "non-integer value in line: " .. line)
      end
    end
    -- players appear in ascending id order
    local i1 = s1:find("p1.x", 1, true)
    local i2 = s1:find("p2.x", 1, true)
    local i3 = s1:find("p3.x", 1, true)
    local i4 = s1:find("p4.x", 1, true)
    T.ok(i1 and i2 and i3 and i4 and i1 < i2 and i2 < i3 and i3 < i4)
  end },
  { name = "state: rng state is part of the hash", fn = function()
    local w = sim.new({ seed = 7, players = 1 })
    local h0 = state.hash(w)
    sim.roll(w, 6)
    T.neq(state.hash(w), h0)
  end },
}
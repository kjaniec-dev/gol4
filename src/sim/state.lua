-- Canonical state serialization and reproducible state hashes.
--
-- Serialization is an explicit, ordered, integer-only text format (no pairs()
-- over unordered tables, no float formatting). The hash is a 32-bit FNV-1a
-- style rolling hash with the xor step replaced by addition so it needs no
-- bit library and is exact on plain Lua numbers. It is a regression hash,
-- NOT a cryptographic hash.
--
-- Render-only fields (e.g. previous positions for interpolation) are derived
-- state and intentionally excluded from the canonical form.

local state = {}

local M32 = 4294967296

-- Exact 32-bit multiply via 16-bit splitting; all intermediates < 2^53.
function state.u32_mul(a, b)
  local al, ah = a % 65536, math.floor(a / 65536)
  local bl, bh = b % 65536, math.floor(b / 65536)
  local low = al * bl
  local mid = (ah * bl + al * bh) % 65536
  return (low + mid * 65536) % M32
end

function state.hash32(s)
  local h = 2166136261
  for i = 1, #s do
    h = (state.u32_mul(h, 16777619) + s:byte(i)) % M32
  end
  return h
end

function state.hash_hex(s)
  return string.format("%08x", state.hash32(s))
end

function state.serialize(world)
  local movement = require("src.data.movement")
  local lines = {
    "gol4-state-v6",
    string.format("tick=%d", world.tick),
    string.format("paused=%d", world.paused and 1 or 0),
    string.format("rng=%d", world.rng.s),
    string.format("players=%d", #world.players),
  }
  for _, p in ipairs(world.players) do -- id-ascending, deterministic
    lines[#lines + 1] = string.format("p%d.x=%d", p.id, p.x)
    lines[#lines + 1] = string.format("p%d.y=%d", p.id, p.y)
    -- G3: movement is canonical sim state (deterministic movement/jump replays).
    -- Ground position (x,y) is independent of elevation (z). Render-only previous
    -- positions (px,py,pz) are derived and intentionally excluded.
    lines[#lines + 1] = string.format("p%d.z=%d", p.id, p.z)
    lines[#lines + 1] = string.format("p%d.vx=%d", p.id, p.vx)
    lines[#lines + 1] = string.format("p%d.vy=%d", p.id, p.vy)
    lines[#lines + 1] = string.format("p%d.vz=%d", p.id, p.vz)
    lines[#lines + 1] = string.format("p%d.face=%d", p.id, p.face)
    lines[#lines + 1] = string.format("p%d.gait=%d", p.id, p.gait)
    lines[#lines + 1] = string.format("p%d.state=%d", p.id, p.state)
    lines[#lines + 1] = string.format("p%d.tap_dir=%d", p.id, p.tap_dir)
    lines[#lines + 1] = string.format("p%d.tap_tick=%d", p.id, p.tap_tick)
    -- F-03: idle-decay reference tick is future-affecting (gait reset) -> canonical.
    lines[#lines + 1] = string.format("p%d.last_dir=%d", p.id, p.last_dir_tick)
    lines[#lines + 1] = string.format("p%d.land=%d", p.id, p.land_timer)
    lines[#lines + 1] = string.format("p%d.mask=%d", p.id, p.mask)
    -- F-01: run_rank drives speed and is settable via sim.new(opts.ranks); it is
    -- future-affecting state and must be hashed (stable integer code A-D -> 1-4).
    lines[#lines + 1] = string.format("p%d.rank=%d", p.id, movement.RANK_CODE[p.run_rank])
    -- G4: action intent + pose timers are future-affecting (pending single
    -- A/B presses fire after AB_WINDOW; action_timer gates re-kick) -> canonical.
    lines[#lines + 1] = string.format("p%d.pend_a=%d", p.id, p.pend_a)
    lines[#lines + 1] = string.format("p%d.pend_b=%d", p.id, p.pend_b)
    lines[#lines + 1] = string.format("p%d.action=%d", p.id, p.action)
    lines[#lines + 1] = string.format("p%d.act_timer=%d", p.id, p.action_timer)
  end
  -- G4: every future-affecting ball field is canonical. Render-only previous
  -- positions (px,py,pz) are derived and intentionally excluded. The wet /
  -- electrified / buried flags are G11/G12 hooks (no G4 mechanics) but are
  -- hashed so future systems cannot silently diverge replays.
  local b = world.ball
  lines[#lines + 1] = string.format("ball.x=%d", b.x)
  lines[#lines + 1] = string.format("ball.y=%d", b.y)
  lines[#lines + 1] = string.format("ball.z=%d", b.z)
  lines[#lines + 1] = string.format("ball.vx=%d", b.vx)
  lines[#lines + 1] = string.format("ball.vy=%d", b.vy)
  lines[#lines + 1] = string.format("ball.vz=%d", b.vz)
  lines[#lines + 1] = string.format("ball.owner=%d", b.owner)
  lines[#lines + 1] = string.format("ball.state=%d", b.state)
  lines[#lines + 1] = string.format("ball.touch=%d", b.touch_timer)
  lines[#lines + 1] = string.format("ball.lock_player=%d", b.lock_player)
  lines[#lines + 1] = string.format("ball.lock_tick=%d", b.lock_tick)
  lines[#lines + 1] = string.format("ball.wet=%d", b.wet)
  lines[#lines + 1] = string.format("ball.electrified=%d", b.electrified)
  lines[#lines + 1] = string.format("ball.buried=%d", b.buried)
  lines[#lines + 1] = string.format("ball.out_side=%d", b.out_side)
  lines[#lines + 1] = string.format("ball.out_tick=%d", b.out_tick)
  -- F-03: the full boundary-event record + last-touch identity are
  -- future-affecting (G5 set pieces consume them) -> canonical.
  lines[#lines + 1] = string.format("ball.out_x=%d", b.out_x)
  lines[#lines + 1] = string.format("ball.out_y=%d", b.out_y)
  lines[#lines + 1] = string.format("ball.out_z=%d", b.out_z)
  lines[#lines + 1] = string.format("ball.out_player=%d", b.out_player)
  lines[#lines + 1] = string.format("ball.last_touch=%d", b.last_touch)
  -- G2: the scrolling camera is sim state (deterministic scrolling replays).
  lines[#lines + 1] = string.format("cam.x=%d", world.cam.x)
  lines[#lines + 1] = string.format("cam.y=%d", world.cam.y)
  return table.concat(lines, "\n") .. "\n"
end

function state.hash(world)
  return state.hash_hex(state.serialize(world))
end

return state
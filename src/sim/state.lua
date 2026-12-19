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
  local md = require("src.data.match")
  local lines = {
    "gol4-state-v14",
    string.format("tick=%d", world.tick),
    string.format("paused=%d", world.paused and 1 or 0),
    string.format("rng=%d", world.rng.s),
    -- G5: controller slots are separate from entity ids; the controlled entity
    -- and the match state machine are future-affecting -> canonical.
    string.format("controllers=%d", world.controllers),
    string.format("controlled=%d", world.controlled),
    string.format("players=%d", #world.players),
  }
  -- Physical controller input history (review F-04): drives future START edge
  -- detection, so it is future-affecting and must be hashed. Stored as a copy of
  -- the per-controller masks (never the caller-owned array).
  for i = 1, world.controllers do
    lines[#lines + 1] = string.format("ctrl%d=%d", i, world._ctrl_prev[i])
  end
  if world.match then
    local m = world.match
    lines[#lines + 1] = "match=1"
    lines[#lines + 1] = string.format("m.phase=%d", m.phase)
    lines[#lines + 1] = string.format("m.timer=%d", m.phase_timer)
    lines[#lines + 1] = string.format("m.half=%d", m.half)
    lines[#lines + 1] = string.format("m.clock=%d", m.clock)
    lines[#lines + 1] = string.format("m.score1=%d", m.score[1])
    lines[#lines + 1] = string.format("m.score2=%d", m.score[2])
    lines[#lines + 1] = string.format("m.hg1=%d", m.half_goals[1])
    lines[#lines + 1] = string.format("m.hg2=%d", m.half_goals[2])
    lines[#lines + 1] = string.format("m.restart=%d", m.restart)
    lines[#lines + 1] = string.format("m.rteam=%d", m.restart_team)
    lines[#lines + 1] = string.format("m.rx=%d", m.restart_x)
    lines[#lines + 1] = string.format("m.ry=%d", m.restart_y)
    lines[#lines + 1] = string.format("m.rtaker=%d", m.restart_taker)
    lines[#lines + 1] = string.format("m.kick=%d", m.kick_team)
    lines[#lines + 1] = string.format("m.lg_team=%d", m.last_goal.team)
    lines[#lines + 1] = string.format("m.lg_player=%d", m.last_goal.player)
    lines[#lines + 1] = string.format("m.lg_own=%d", m.last_goal.own and 1 or 0)
    lines[#lines + 1] = string.format("m.result=%d", m.result)
    lines[#lines + 1] = string.format("m.pk=%d", m.pk_hook and 1 or 0)
    lines[#lines + 1] = string.format("m.switch=%d", m.switch_tick)
    lines[#lines + 1] = string.format("m.atk1=%d", m.attack[1])
    lines[#lines + 1] = string.format("m.atk2=%d", m.attack[2])
    -- Formation identity drives home_pos at every kickoff (review F-04 audit);
    -- the original first-half kickoff team fixes second-half ownership (F-05).
    lines[#lines + 1] = string.format("m.form1=%d", md.FORMATION_CODE[m.teams[1].formation] or 0)
    lines[#lines + 1] = string.format("m.form2=%d", md.FORMATION_CODE[m.teams[2].formation] or 0)
    lines[#lines + 1] = string.format("m.firstkick=%d", m.first_kick_team)
    -- G5 rescue: the live pass (receiver, kick tick, direction held at the kick)
    -- drives reception runs, the receiver's reach and control -> canonical (v12).
    lines[#lines + 1] = string.format("m.pass_to=%d", m.pass_to)
    lines[#lines + 1] = string.format("m.pass_tick=%d", m.pass_tick)
    lines[#lines + 1] = string.format("m.pass_dir=%d", m.pass_dir)
    -- Slow-arcade spike (v14, match only): the tempo profile and control mode
    -- select the rules of motion; the captain command drives AI teammates.
    lines[#lines + 1] = string.format("m.profile=%d", m.profile)
    lines[#lines + 1] = string.format("m.control=%d", m.control_mode)
    lines[#lines + 1] = string.format("m.cmd=%d", m.cmd)
    lines[#lines + 1] = string.format("m.cmd_tick=%d", m.cmd_tick)
  else
    lines[#lines + 1] = "match=0"
  end
  for _, p in ipairs(world.players) do -- id-ascending, deterministic
    lines[#lines + 1] = string.format("p%d.x=%d", p.id, p.x)
    lines[#lines + 1] = string.format("p%d.y=%d", p.id, p.y)
    lines[#lines + 1] = string.format("p%d.z=%d", p.id, p.z)
    lines[#lines + 1] = string.format("p%d.vx=%d", p.id, p.vx)
    lines[#lines + 1] = string.format("p%d.vy=%d", p.id, p.vy)
    lines[#lines + 1] = string.format("p%d.vz=%d", p.id, p.vz)
    lines[#lines + 1] = string.format("p%d.face=%d", p.id, p.face)
    lines[#lines + 1] = string.format("p%d.gait=%d", p.id, p.gait)
    lines[#lines + 1] = string.format("p%d.state=%d", p.id, p.state)
    lines[#lines + 1] = string.format("p%d.tap_dir=%d", p.id, p.tap_dir)
    lines[#lines + 1] = string.format("p%d.tap_tick=%d", p.id, p.tap_tick)
    lines[#lines + 1] = string.format("p%d.last_dir=%d", p.id, p.last_dir_tick)
    lines[#lines + 1] = string.format("p%d.land=%d", p.id, p.land_timer)
    lines[#lines + 1] = string.format("p%d.mask=%d", p.id, p.mask)
    lines[#lines + 1] = string.format("p%d.rank=%d", p.id, movement.RANK_CODE[p.run_rank])
    lines[#lines + 1] = string.format("p%d.pend_a=%d", p.id, p.pend_a)
    lines[#lines + 1] = string.format("p%d.pend_b=%d", p.id, p.pend_b)
    lines[#lines + 1] = string.format("p%d.action=%d", p.id, p.action)
    lines[#lines + 1] = string.format("p%d.act_timer=%d", p.id, p.action_timer)
    -- G5: team ownership / role / keeper flag, formation anchor, AI state and
    -- combat timers are all future-affecting -> canonical. Render-only previous
    -- positions (px,py,pz) and identity strings (name/number/kit) are excluded.
    lines[#lines + 1] = string.format("p%d.team=%d", p.id, p.team)
    lines[#lines + 1] = string.format("p%d.slot=%d", p.id, p.slot)
    lines[#lines + 1] = string.format("p%d.gk=%d", p.id, p.is_gk and 1 or 0)
    lines[#lines + 1] = string.format("p%d.power=%d", p.id, p.power)
    lines[#lines + 1] = string.format("p%d.home_x=%d", p.id, p.home_x)
    lines[#lines + 1] = string.format("p%d.home_y=%d", p.id, p.home_y)
    lines[#lines + 1] = string.format("p%d.atk=%d", p.id, p.attack_dir)
    lines[#lines + 1] = string.format("p%d.ai_mask=%d", p.id, p.ai_mask)
    lines[#lines + 1] = string.format("p%d.ai_tx=%d", p.id, p.ai_tx)
    lines[#lines + 1] = string.format("p%d.ai_ty=%d", p.id, p.ai_ty)
    lines[#lines + 1] = string.format("p%d.ai_decide=%d", p.id, p.ai_decide)
    lines[#lines + 1] = string.format("p%d.ai_rel=%d", p.id, p.ai_rel)
    lines[#lines + 1] = string.format("p%d.ai_hold=%d", p.id, p.ai_hold)
    lines[#lines + 1] = string.format("p%d.ai_action=%d", p.id, p.ai_action)
    -- F-08: AI tackle cooldown stamp + desired role gait are future-affecting
    -- (they gate tackle decisions and movement) -> canonical (v10). Inert in
    -- training (ai_tackle=-1000, ai_gait=0; no AI runs there).
    lines[#lines + 1] = string.format("p%d.ai_tackle=%d", p.id, p.ai_tackle)
    lines[#lines + 1] = string.format("p%d.ai_gait=%d", p.id, p.ai_gait)
    -- F-08 delta: the committed AI action kind is revalidated at resolution, so it
    -- is future-affecting -> canonical (v11). Inert 0 in training.
    lines[#lines + 1] = string.format("p%d.ai_intent=%d", p.id, p.ai_intent)
    -- G5 rescue: forced AI / keeper pass receiver (resolved AB_WINDOW ticks after
    -- the decision) -> canonical (v12). Inert 0 in training.
    lines[#lines + 1] = string.format("p%d.ai_target=%d", p.id, p.ai_target)
    lines[#lines + 1] = string.format("p%d.down=%d", p.id, p.down_timer)
    lines[#lines + 1] = string.format("p%d.getup=%d", p.id, p.getup_timer)
    -- F-07: the active slide window drives committed movement + per-tick steal
    -- checks, so it is future-affecting -> canonical (v9). Always 0 in training.
    lines[#lines + 1] = string.format("p%d.slide=%d", p.id, p.slide_timer)
    -- Review R1: the keeper dive is its own committed movement state (v13).
    -- Always 0 in training.
    lines[#lines + 1] = string.format("p%d.dive=%d", p.id, p.dive_timer)
    if world.match then -- v14: spent burst ticks (BURST_TICKS profiles)
      lines[#lines + 1] = string.format("p%d.burst=%d", p.id, p.burst)
    end
  end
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
  lines[#lines + 1] = string.format("ball.out_x=%d", b.out_x)
  lines[#lines + 1] = string.format("ball.out_y=%d", b.out_y)
  lines[#lines + 1] = string.format("ball.out_z=%d", b.out_z)
  lines[#lines + 1] = string.format("ball.out_player=%d", b.out_player)
  lines[#lines + 1] = string.format("ball.last_touch=%d", b.last_touch)
  -- F-08: acquisition grace stamp gates future AI tackle decisions -> canonical
  -- (v10). Inert -1000 in training (match-only AI tackle grace).
  lines[#lines + 1] = string.format("ball.settle=%d", b.settle)
  -- G5: swept goal-line crossing record (goal-mouth / crossbar test) is
  -- future-affecting (the match rules consume it) -> canonical.
  lines[#lines + 1] = string.format("ball.line_side=%d", b.line_side)
  lines[#lines + 1] = string.format("ball.line_tick=%d", b.line_tick)
  lines[#lines + 1] = string.format("ball.line_y=%d", b.line_y)
  lines[#lines + 1] = string.format("ball.line_z=%d", b.line_z)
  lines[#lines + 1] = string.format("cam.x=%d", world.cam.x)
  lines[#lines + 1] = string.format("cam.y=%d", world.cam.y)
  return table.concat(lines, "\n") .. "\n"
end

function state.hash(world)
  return state.hash_hex(state.serialize(world))
end

return state
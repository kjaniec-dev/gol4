-- Data-layer schema tests (G1: schemas + minimal placeholder data only).
local T = require("tests.lib")
local attributes = require("src.data.attributes")
local teams = require("src.data.teams")
local players = require("src.data.players")
local moves = require("src.data.moves")
local surfaces = require("src.data.surfaces")

return {
  { name = "data: attribute schema keys match reference stat model", fn = function()
    T.table_eq(attributes.STAT_KEYS, { "power", "shoot", "defense" })
    T.table_eq(attributes.RUN_TYPES, { "A", "B", "C", "D" })
    T.table_eq(attributes.PERSONALITIES, { "obedient", "stubborn", "disobedient", "uncertain" })
  end },
  { name = "data: attributes.validate accepts placeholder stats", fn = function()
    local ok, err = attributes.validate({ power = 7, shoot = 7, defense = 6, run_type = "B" })
    T.ok(ok, err)
  end },
  { name = "data: attributes.validate rejects bad values", fn = function()
    T.ok(not attributes.validate({ power = 7, shoot = 7, defense = 6, run_type = "E" }))
    T.ok(not attributes.validate({ power = -1, shoot = 7, defense = 6, run_type = "A" }))
    T.ok(not attributes.validate({ power = 1.5, shoot = 7, defense = 6, run_type = "A" }))
    T.ok(not attributes.validate({ power = 7, shoot = 7, defense = 6 }))
  end },
  { name = "data: placeholder (original) team exists", fn = function()
    local t = teams.by_id("rockets")
    T.ok(t)
    T.eq(t.name, "Riverside Rockets")
    T.ok(teams.validate(t))
    T.ok(not teams.validate({ id = "x" }))
  end },
  { name = "data: placeholder roster validates and references real teams", fn = function()
    T.ok(#players.list >= 1 and #players.list <= 6, "G1 roster must stay minimal")
    for _, p in ipairs(players.list) do
      local ok, err = players.validate(p)
      T.ok(ok, tostring(err) .. " for " .. tostring(p.id))
      T.ok(teams.by_id(p.team), "unknown team: " .. tostring(p.team))
    end
    T.ok(players.by_id("mika"), "placeholder roster should include the captain")
  end },
  { name = "data: players.validate rejects broken entries", fn = function()
    T.ok(not players.validate({ id = "x", name = "X", team = "rockets",
      attributes = { power = 1, shoot = 1, defense = 1, run_type = "A" }, personality = "bogus" }))
    T.ok(not players.validate({ id = "x", name = "X", team = "no_such_team",
      attributes = { power = 1, shoot = 1, defense = 1, run_type = "A" }, personality = "obedient" }))
  end },
  { name = "data: moves schema exists; G1 table is intentionally empty", fn = function()
    T.eq(#moves.list, 0)
    local ok, err = moves.validate({ id = 0, name = "placeholder", owners = "universal", input = "none" })
    T.ok(ok, err)
    T.ok(not moves.validate({ id = 256, name = "bad", owners = "universal", input = "none" }))
    T.ok(not moves.validate({ id = 1, name = "bad", owners = {}, input = "none" }))
  end },
  { name = "data: surfaces schema (grass/dirt/sand, humidity 0..4)", fn = function()
    T.table_eq(surfaces.KINDS, { "grass", "dirt", "sand" })
    T.eq(surfaces.HUMIDITY_MIN, 0)
    T.eq(surfaces.HUMIDITY_MAX, 4)
    for _, kind in ipairs(surfaces.KINDS) do
      local s = surfaces.by_kind(kind)
      T.ok(s, kind)
      T.ok(surfaces.validate(s))
      T.eq(s.friction, math.floor(s.friction), "friction must be fixed-point integer")
    end
    T.ok(not surfaces.validate({ kind = "grass", friction = 128, humidity = 5 }))
    T.ok(not surfaces.validate({ kind = "lava", friction = 128, humidity = 0 }))
  end },
}
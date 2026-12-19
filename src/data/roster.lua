-- GOL4 deterministic match rosters (G5). Two ORIGINAL teams for the first
-- playable match: the Riverside Rockets (human) vs the Harbor Hawks (computer).
--
-- G5 gameplay rescue: GOL4 is its own retro arcade football game. Team names,
-- player names, numbers, kits and attribute values here are ORIGINAL GOL4
-- inventions (evidence class: DESIGN), not transcriptions of any existing game's
-- teams or characters. Six players per side (5 field + 1 GK) in a 2-1-2 shape.
-- Run ranks feed the movement model; power feeds the minimal shoulder compare.
-- The full team database is G13.
--
-- Roster order matches src.data.match slots: [MF captain, FW, FW, DF, DF, GK].

local attributes = require("src.data.attributes")

local roster = {}

roster.TEAMS = {
  {
    id = "rockets", name = "Riverside Rockets", short = "RKT",
    formation = "2-1-2", kit = 5, gk_kit = 3,
    players = {
      { name = "Mika", number = 8, role = "MF",
        attributes = { power = 50, shoot = 24, defense = 22, run_type = "B" } },
      { name = "Jojo", number = 9, role = "FW",
        attributes = { power = 52, shoot = 27, defense = 14, run_type = "B" } },
      { name = "Tavi", number = 11, role = "FW",
        attributes = { power = 58, shoot = 23, defense = 16, run_type = "B" } },
      { name = "Bram", number = 4, role = "DF",
        attributes = { power = 48, shoot = 18, defense = 24, run_type = "B" } },
      { name = "Lino", number = 5, role = "DF",
        attributes = { power = 56, shoot = 17, defense = 23, run_type = "D" } },
      { name = "Otto", number = 1, role = "GK",
        attributes = { power = 62, shoot = 15, defense = 26, run_type = "D" } },
    },
  },
  {
    id = "hawks", name = "Harbor Hawks", short = "HWK",
    formation = "2-1-2", kit = 6, gk_kit = 3,
    players = {
      { name = "Sven", number = 6, role = "MF",
        attributes = { power = 44, shoot = 20, defense = 26, run_type = "C" } },
      { name = "Pax", number = 7, role = "FW",
        attributes = { power = 38, shoot = 18, defense = 18, run_type = "C" } },
      { name = "Remy", number = 10, role = "FW",
        attributes = { power = 42, shoot = 21, defense = 17, run_type = "C" } },
      { name = "Duke", number = 3, role = "DF",
        attributes = { power = 30, shoot = 13, defense = 21, run_type = "C" } },
      { name = "Nils", number = 2, role = "DF",
        attributes = { power = 49, shoot = 14, defense = 22, run_type = "C" } },
      { name = "Ivo", number = 1, role = "GK",
        attributes = { power = 43, shoot = 12, defense = 21, run_type = "C" } },
    },
  },
}

function roster.by_id(id)
  for _, t in ipairs(roster.TEAMS) do
    if t.id == id then return t end
  end
  return nil
end

-- Validate a match roster: exactly 6 players, slot roles match, stats valid.
function roster.validate(t)
  if type(t) ~= "table" then return false, "team must be a table" end
  if #t.players ~= 6 then return false, "match roster must have 6 players" end
  local roles = require("src.data.match").ROLES
  for i, p in ipairs(t.players) do
    if p.role ~= roles[i] then return false, "slot " .. i .. " role mismatch" end
    local ok, err = attributes.validate(p.attributes)
    if not ok then return false, err end
    if type(p.number) ~= "number" then return false, "bad number" end
  end
  return true
end

return roster

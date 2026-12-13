-- Player schema + minimal placeholder Nekketsu roster (G1).
-- Names follow the documented roster (AT-02); ALL attribute values below are
-- PROVISIONAL (ESTIMATED) placeholders, pending RAM verification in G13
-- (measurement queue #6, conflict #5). Do not claim parity from these.

local attributes = require("src.data.attributes")
local teams = require("src.data.teams")

local players = {}

players.list = {
  {
    id = "kunio", name = "Kunio", team = "nekketsu",
    attributes = { power = 7, shoot = 7, defense = 6, run_type = "B" },
    personality = "uncertain",
  },
  {
    id = "riki", name = "Riki", team = "nekketsu",
    attributes = { power = 8, shoot = 6, defense = 7, run_type = "B" },
    personality = "stubborn",
  },
  {
    id = "hiromi", name = "Hiromi", team = "nekketsu",
    attributes = { power = 5, shoot = 6, defense = 5, run_type = "C" },
    personality = "obedient",
  },
}

function players.validate(p)
  if type(p) ~= "table" then return false, "player must be a table" end
  if type(p.id) ~= "string" or #p.id == 0 then return false, "bad id" end
  if type(p.name) ~= "string" or #p.name == 0 then return false, "bad name" end
  if not teams.by_id(p.team) then return false, "unknown team: " .. tostring(p.team) end
  local ok, err = attributes.validate(p.attributes)
  if not ok then return false, err end
  local found = false
  for _, x in ipairs(attributes.PERSONALITIES) do
    if x == p.personality then found = true end
  end
  if not found then return false, "bad personality: " .. tostring(p.personality) end
  return true
end

function players.by_id(id)
  for _, p in ipairs(players.list) do
    if p.id == id then return p end
  end
  return nil
end

return players
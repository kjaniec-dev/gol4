-- Player schema + minimal placeholder roster (G1 data layer).
-- G5 rescue: ORIGINAL GOL4 placeholder players (no existing game's characters);
-- attribute values are placeholders. The full roster database is G13.

local attributes = require("src.data.attributes")
local teams = require("src.data.teams")

local players = {}

players.list = {
  {
    id = "mika", name = "Mika", team = "rockets",
    attributes = { power = 7, shoot = 7, defense = 6, run_type = "B" },
    personality = "uncertain",
  },
  {
    id = "jojo", name = "Jojo", team = "rockets",
    attributes = { power = 8, shoot = 6, defense = 7, run_type = "B" },
    personality = "stubborn",
  },
  {
    id = "tavi", name = "Tavi", team = "rockets",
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
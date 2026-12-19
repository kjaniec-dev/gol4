-- Team schema + G1 placeholder team. Full team data lands in G13.
-- G5 rescue: the placeholder is an ORIGINAL GOL4 team (no existing game's teams).

local teams = {}

teams.SCHEMA = { "id", "name", "color" }

teams.list = {
  { id = "rockets", name = "Riverside Rockets", color = { 90, 165, 240 } },
}

function teams.validate(t)
  if type(t) ~= "table" then return false, "team must be a table" end
  if type(t.id) ~= "string" or #t.id == 0 then return false, "bad id" end
  if type(t.name) ~= "string" or #t.name == 0 then return false, "bad name" end
  if type(t.color) ~= "table" or #t.color ~= 3 then return false, "bad color" end
  return true
end

function teams.by_id(id)
  for _, t in ipairs(teams.list) do
    if t.id == id then return t end
  end
  return nil
end

return teams
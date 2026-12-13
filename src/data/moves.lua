-- Move schema (G1). The full move ID table (00-12, FF) and ownership rules
-- are documented (SM-06) but per-move frames/hitboxes are UNKNOWN; the table
-- is populated in G9/G13 from measurements. G1 ships the schema only.

local moves = {}

-- Entry: { id = 0..255, name = string, owners = "universal" | {player ids},
--          input = string (description; exact sequences measured in G9),
--          frames = nil (UNKNOWN until measured) }
function moves.validate(m)
  if type(m) ~= "table" then return false, "move must be a table" end
  if type(m.id) ~= "number" or m.id ~= math.floor(m.id) or m.id < 0 or m.id > 255 then
    return false, "bad move id: " .. tostring(m.id)
  end
  if type(m.name) ~= "string" or #m.name == 0 then return false, "bad name" end
  if m.owners ~= "universal" then
    if type(m.owners) ~= "table" or #m.owners == 0 then
      return false, "owners must be 'universal' or a non-empty id list"
    end
  end
  if type(m.input) ~= "string" then return false, "bad input description" end
  return true
end

moves.list = {} -- intentionally empty in G1

return moves
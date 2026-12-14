-- GOL4 deterministic match rosters (G5). Two representative original teams for
-- the first playable match: Nekketsu (human) vs Korea (computer). The full
-- 13-team national database is G13; this is intentionally minimal.
--
-- Evidence classes (docs/REFERENCE_SOURCES.md):
--   * Names / numbers / positions / formations are DOCUMENTED-as-transcribed
--     (S2 guide, S4; conflict #5 — in-game RAM is authoritative, verify in G13).
--     Nekketsu default tactic 2-1-2 (S2); Korea tactic 2-1-2 (S2). Six players
--     per side (5 field + 1 GK) is DOCUMENTED (S1/S2).
--   * Attribute VALUES: Nekketsu power/shoot/defense/run are the S2 transcription
--     (DOCUMENTED-as-transcribed, not RAM-verified). Korea's S2 table lists
--     power/defense/run but NOT shoot, so Korea shoot values are PROVISIONAL
--     (ESTIMATED) placeholders. Run ranks feed the G3 speed model; power feeds the
--     minimal G5 shoulder compare. No stat->behavior formula is claimed (G13).
--   * Kit colours are ORIGINAL placeholders (not extracted): Nekketsu white/red,
--     Korea red/white, keepers a distinct green. Distinguishable, G13 may refine.
--
-- Roster order matches src.data.match slots: [MF captain, FW, FW, DF, DF, GK].

local attributes = require("src.data.attributes")

local roster = {}

roster.TEAMS = {
  {
    id = "nekketsu", name = "Nekketsu", short = "NEK",
    formation = "2-1-2", kit = 1, gk_kit = 3,
    players = {
      { name = "Kunio", number = 9, role = "MF",
        attributes = { power = 55, shoot = 21, defense = 25, run_type = "B" } },
      { name = "Saji", number = 10, role = "FW",
        attributes = { power = 55, shoot = 27, defense = 15, run_type = "B" } },
      { name = "Tsunewo", number = 11, role = "FW",
        attributes = { power = 65, shoot = 21, defense = 20, run_type = "B" } },
      { name = "Iwakabe", number = 3, role = "DF",
        attributes = { power = 45, shoot = 24, defense = 20, run_type = "B" } },
      { name = "Horibata", number = 2, role = "DF",
        attributes = { power = 60, shoot = 24, defense = 20, run_type = "D" } },
      { name = "Carlos", number = 12, role = "GK",
        attributes = { power = 65, shoot = 24, defense = 25, run_type = "D" } },
    },
  },
  {
    id = "korea", name = "Korea", short = "KOR",
    formation = "2-1-2", kit = 2, gk_kit = 3,
    players = {
      { name = "Chon-Il", number = 1, role = "MF",
        attributes = { power = 40, shoot = 18, defense = 30, run_type = "C" } },
      { name = "Yong-Dok", number = 2, role = "FW",
        attributes = { power = 35, shoot = 15, defense = 20, run_type = "C" } },
      { name = "Man-Su", number = 3, role = "FW",
        attributes = { power = 40, shoot = 18, defense = 20, run_type = "C" } },
      { name = "Ming-Ho", number = 4, role = "DF",
        attributes = { power = 20, shoot = 12, defense = 20, run_type = "C" } },
      { name = "Yong-Su", number = 5, role = "DF",
        attributes = { power = 50, shoot = 15, defense = 20, run_type = "C" } },
      { name = "Sun-Chol", number = 1, role = "GK",
        attributes = { power = 40, shoot = 12, defense = 20, run_type = "C" } },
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

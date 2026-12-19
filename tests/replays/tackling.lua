-- G5 tackling replay (re-authored for the G5 gameplay rescue): the human captain
-- shoots to hand team 2 the ball; control then passes to the nearest defender
-- (player 3) under the rescue switching rules, who chases the AI carrier (player
-- 7) at a sprint. An A press at ball distance ~20-27 px (OUTSIDE the immediate
-- 18 px reach) commits a slide at tick 198; the active window re-checks contact
-- every tick and the lunge connects at tick 199 (carrier knocked down, ball at
-- the tackler's feet, control stable on the tackler).
-- Same demonstration as the F-07/F-08 versions (forgiving human reach + active
-- slide window against a MOVING AI carrier under full AI). Re-generated because
-- the rescue AI / switching / movement changed every trajectory; the earlier
-- version pinned the tackler to the captain, which the rescue no longer controls
-- after the giveaway. Semantic assertions in tests/test_tackle.lua; golden hash
-- in expected.lua.
local input = require("src.sim.input")
return {
  name = "g5-tackling",
  match = true,
  seed = 1,
  players = 1,
  ticks = 207,
  events = {
    { tick = 1, player = 1, mask = 0 },
    { tick = 61, player = 1, mask = input.mask({ "b" }) }, -- shoot: team 2 intercepts
    { tick = 62, player = 1, mask = 0 },
    { tick = 93, player = 1, mask = input.mask({ "right", "down" }) }, -- chase the carrier (double-tap = sprint)
    { tick = 94, player = 1, mask = 0 },
    { tick = 95, player = 1, mask = input.mask({ "right", "down" }) },
    { tick = 96, player = 1, mask = 0 },
    { tick = 97, player = 1, mask = input.mask({ "right", "down" }) },
    { tick = 105, player = 1, mask = 0 },
    { tick = 122, player = 1, mask = input.mask({ "right", "up" }) },
    { tick = 123, player = 1, mask = 0 },
    { tick = 124, player = 1, mask = input.mask({ "right", "up" }) },
    { tick = 125, player = 1, mask = 0 },
    { tick = 126, player = 1, mask = input.mask({ "right", "up" }) },
    { tick = 130, player = 1, mask = input.mask({ "right" }) },
    { tick = 131, player = 1, mask = 0 },
    { tick = 132, player = 1, mask = input.mask({ "right" }) },
    { tick = 133, player = 1, mask = 0 },
    { tick = 134, player = 1, mask = input.mask({ "right", "up" }) },
    { tick = 135, player = 1, mask = 0 },
    { tick = 147, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 148, player = 1, mask = 0 },
    { tick = 149, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 150, player = 1, mask = 0 },
    { tick = 151, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 165, player = 1, mask = 0 },
    { tick = 182, player = 1, mask = input.mask({ "right" }) },
    { tick = 183, player = 1, mask = 0 },
    { tick = 184, player = 1, mask = input.mask({ "right" }) },
    { tick = 185, player = 1, mask = 0 },
    { tick = 186, player = 1, mask = input.mask({ "right" }) },
    { tick = 195, player = 1, mask = input.mask({ "right", "a" }) }, -- early press at ball distance ~20-27 px
    { tick = 196, player = 1, mask = input.mask({ "right", "up" }) },
    { tick = 197, player = 1, mask = 0 },
    { tick = 198, player = 1, mask = input.mask({ "right", "up" }) },
    { tick = 199, player = 1, mask = 0 },
  },
}

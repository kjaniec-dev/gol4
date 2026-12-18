-- G5 F-07 tackling GIF, segment A (UNSUCCESSFUL attempt): the human chase is
-- slightly early and faces the wrong way at the press -- the committed slide
-- lunges past the moving carrier, the carrier escapes with a pass, and the
-- slide pose + recovery make the miss VISIBLE (reviewed HEAD: a miss showed
-- nothing at all). Captured by `love . --tacklegif`; render-side evidence only.
local input = require("src.sim.input")
return {
  name = "tackle-whiff",
  match = true,
  seed = 7,
  players = 1,
  ticks = 240,
  stride = 1,
  capture_from = 175,
  capture_to = 240,
  events = {
    { tick = 1, player = 1, mask = 0 },
    { tick = 61, player = 1, mask = input.mask({ "b" }) },
    { tick = 62, player = 1, mask = 0 },
    { tick = 63, player = 1, mask = input.mask({ "right" }) },
    { tick = 64, player = 1, mask = 0 },
    { tick = 65, player = 1, mask = input.mask({ "right" }) },
    { tick = 66, player = 1, mask = 0 },
    { tick = 67, player = 1, mask = input.mask({ "right" }) },
    { tick = 118, player = 1, mask = 0 },
    { tick = 119, player = 1, mask = input.mask({ "right" }) },
    { tick = 120, player = 1, mask = 0 },
    { tick = 121, player = 1, mask = input.mask({ "right" }) },
    { tick = 122, player = 1, mask = 0 },
    { tick = 123, player = 1, mask = input.mask({ "right" }) },
    { tick = 148, player = 1, mask = 0 },
    { tick = 149, player = 1, mask = input.mask({ "right" }) },
    { tick = 150, player = 1, mask = 0 },
    { tick = 151, player = 1, mask = input.mask({ "right" }) },
    { tick = 152, player = 1, mask = 0 },
    { tick = 153, player = 1, mask = input.mask({ "right" }) },
    { tick = 191, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 195, player = 1, mask = input.mask({ "right", "a" }) },
    { tick = 196, player = 1, mask = input.mask({ "right" }) },
    { tick = 199, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 201, player = 1, mask = input.mask({ "left" }) },
    { tick = 205, player = 1, mask = input.mask({ "left", "up" }) },
    { tick = 210, player = 1, mask = input.mask({ "left" }) },
    { tick = 212, player = 1, mask = 0 },
  },
}

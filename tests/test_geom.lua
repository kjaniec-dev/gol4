-- G2 world<->screen projection tests (pure, headless).
local T = require("tests.lib")
local fx = require("src.sim.fixed")
local pitch = require("src.data.pitch")
local geom = require("src.sim.geom")

local cam = { x = fx.from_int(pitch.CENTER_X), y = fx.from_int(18) }

return {
  { name = "geom: scale is 1 at the top and grows to 1+PERSP at the bottom", fn = function()
    T.eq(geom.scale_at(0), fx.from_int(1))
    T.eq(geom.scale_at(fx.from_int(pitch.VIEW_H)), fx.from_int(1) + pitch.PERSP)
  end },
  { name = "geom: screen centre maps to the camera world position", fn = function()
    local wx, wy = geom.unproject(geom.half_w(), geom.half_h(), cam)
    T.eq(wx, cam.x)
    T.eq(wy, fx.add(cam.y, geom.half_h()))
  end },
  { name = "geom: project/unproject round-trip within one fixed-point unit", fn = function()
    for _, wx in ipairs({ 40, 128, 256, 380, 470 }) do
      for _, wy in ipairs({ 0, 60, 112, 180, 224 }) do
        local sx, sy = geom.project(fx.from_int(wx), fx.from_int(wy), cam)
        local rx, ry = geom.unproject(sx, sy, cam)
        T.ok(math.abs(rx - fx.from_int(wx)) <= 1, "x round-trip " .. wx .. "," .. wy)
        T.eq(ry, fx.from_int(wy))
      end
    end
  end },
  { name = "geom: world-vertical lines lean away from screen centre", fn = function()
    local lx0, ly0 = geom.project(fx.from_int(70), fx.from_int(0), cam)
    local lx1, ly1 = geom.project(fx.from_int(70), fx.from_int(180), cam)
    T.ok(lx1 < lx0, "left line must lean down-left")
    T.ok(ly1 > ly0)
    local rx0, _ = geom.project(fx.from_int(440), fx.from_int(0), cam)
    local rx1, _ = geom.project(fx.from_int(440), fx.from_int(180), cam)
    T.ok(rx1 > rx0, "right line must lean down-right")
  end },
  { name = "geom: world-horizontal lines stay horizontal", fn = function()
    local _, sy0 = geom.project(fx.from_int(60), fx.from_int(90), cam)
    local _, sy1 = geom.project(fx.from_int(400), fx.from_int(90), cam)
    T.eq(sy0, sy1)
  end },
  { name = "geom: depth ordering is monotonic in world y", fn = function()
    local _, a = geom.project(fx.from_int(256), fx.from_int(40), cam)
    local _, b = geom.project(fx.from_int(256), fx.from_int(140), cam)
    T.ok(b > a)
  end },
  { name = "geom: pixel rounding is nearest-integer", fn = function()
    T.eq(geom.pixel(fx.from_ratio(1, 2)), 1)
    T.eq(geom.pixel(fx.from_ratio(1, 4)), 0)
    T.eq(geom.pixel(fx.from_int(7)), 7)
  end },
}

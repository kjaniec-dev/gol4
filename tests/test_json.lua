-- Minimal JSON encode/decode for the measurement harness (tools only).
-- Production sim never uses JSON; this is offline tooling.
local T = require("tests.lib")
local json = require("tools.lib.json")

return {
  { name = "json: encode scalars", fn = function()
    T.eq(json.encode(0), "0")
    T.eq(json.encode(-42), "-42")
    T.eq(json.encode(true), "true")
    T.eq(json.encode(false), "false")
    T.eq(json.encode("hi"), '"hi"')
    T.eq(json.encode(1.5), "1.5")
  end },
  { name = "json: object keys are sorted (canonical output)", fn = function()
    T.eq(json.encode({ b = 1, a = 2 }), '{"a":2,"b":1}')
    T.eq(json.encode({ z = { y = 1, x = 2 } }), '{"z":{"x":2,"y":1}}')
  end },
  { name = "json: arrays preserve order", fn = function()
    T.eq(json.encode({ 3, 1, 2 }), "[3,1,2]")
    T.eq(json.encode({}), "[]")
    T.eq(json.encode({ { 1 }, { 2 } }), "[[1],[2]]")
  end },
  { name = "json: string escapes", fn = function()
    local s = 'a"b\\c\nd\te'
    local enc = json.encode(s)
    T.eq(json.decode(enc), s)
    T.ok(enc:find('\\"', 1, true))
    T.ok(enc:find("\\n", 1, true))
  end },
  { name = "json: round-trip nested structure", fn = function()
    local v = {
      format = "gol4-trace", version = 1,
      source = { fps = { num = 10738635, den = 178684 }, tags = { "a", "b" } },
      records = { { frame = 0, state = { p1_x = 16384, ok = true } } },
    }
    T.table_eq(json.decode(json.encode(v)), v)
  end },
  { name = "json: decode numbers and literals", fn = function()
    T.eq(json.decode('{"a":1,"b":-2.5,"c":1e3,"d":null,"e":true}').a, 1)
    T.eq(json.decode('{"b":-2.5}').b, -2.5)
    T.eq(json.decode('{"c":1e3}').c, 1000)
    T.eq(json.decode('{"d":null}').d, nil)
    T.eq(json.decode('[true,false]')[2], false)
  end },
  { name = "json: decode unicode escapes", fn = function()
    T.eq(json.decode('"\\u00e9"'), "\xc3\xa9") -- é in UTF-8
    T.eq(json.decode('"\\u2603"'), "\xe2\x98\x83") -- snowman
  end },
  { name = "json: decode rejects malformed input", fn = function()
    T.throws(function() json.decode("{") end)
    T.throws(function() json.decode("[1,]") end)
    T.throws(function() json.decode("nope") end)
    T.throws(function() json.decode('{"a":1} trailing') end)
    T.throws(function() json.decode('"unterminated') end)
  end },
}
#!/usr/bin/env luajit
-- Headless GOL4 trace capture. Runs the deterministic sim without LÖVE.
--
-- Usage:
--   luajit tools/replay.lua --scenario src/smoke.lua \
--       [--out build/gol4_trace.jsonl] [--hash build/hash.txt]
--
-- Prints STATE_HASH=<hex> (the canonical final state hash).
package.path = "./?.lua;./?/init.lua;" .. package.path

local cli = require("tools.lib.cli")
local trace = require("tools.lib.trace")

local a = cli.parse(arg)
if not a.scenario then
  cli.die("--scenario <file.lua> is required")
end
local ok, sc = pcall(dofile, a.scenario)
if not ok then
  cli.die("cannot load scenario: " .. tostring(sc))
end

local header, records, hash = trace.capture(sc)
if a.out then
  trace.write_jsonl(a.out, header, records)
end
if a.hash then
  cli.write_file(a.hash, hash .. "\n")
end
print("STATE_HASH=" .. hash)
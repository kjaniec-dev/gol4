#!/usr/bin/env luajit
-- Import an owner-provided emulator trace into the normalized GOL4 reference
-- format (JSONL). Evidence metadata is mandatory.
--
-- Usage (CSV RAM watch):
--   luajit tools/import_trace.lua --format csv --in capture.csv \
--     --rom-revision "<exact ROM revision>" --emulator mesen --fps nes-ntsc \
--     --scenario "walk-right dry grass" --evidence-class DOCUMENTED \
--     --out build/reference.jsonl
--
-- Usage (FCEUX movie, inputs only):
--   luajit tools/import_trace.lua --format fm2 --in movie.fm2.txt ...
--
-- No ROM is read or required by this tool.
package.path = "./?.lua;./?/init.lua;" .. package.path

local cli = require("tools.lib.cli")
local imp = require("tools.lib.import")
local trace = require("tools.lib.trace")
local json = require("tools.lib.json")

local a = cli.parse(arg)
if not a["in"] then cli.die("--in <file> is required") end
local format = a.format or cli.die("--format fm2|csv is required")
local text = cli.read_file(a["in"])

local records, vars
if format == "fm2" then
  records = imp.parse_fm2(text)
  vars = {}
elseif format == "csv" then
  vars, records = imp.parse_csv(text)
else
  cli.die("unknown --format: " .. tostring(format))
end

local opts = {
  rom_revision = a["rom-revision"],
  emulator = a.emulator,
  emulator_version = a["emulator-version"],
  fps = a.fps,
  scenario = a.scenario,
  region = a.region,
  evidence_class = a["evidence-class"],
}
local ok, header = pcall(imp.build_reference_header, opts, vars, #records, a["in"])
if not ok then cli.die(tostring(header)) end
local vok, verr = trace.validate_reference(header)
if not vok then cli.die(verr) end

if a.out then
  trace.write_jsonl(a.out, header, records)
else
  io.write(json.encode(header), "\n")
  for _, r in ipairs(records) do
    io.write(json.encode(r), "\n")
  end
end
io.stderr:write(string.format("imported %d frames (%s) from %s\n", #records, format, a["in"]))
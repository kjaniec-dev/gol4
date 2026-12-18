# GOL4 measurement harness (G1 scaffold)

Offline tooling for automated reference measurements. **Isolated from the
production runtime**: `src/` never requires `tools/`; tools may require `src/`.
Nothing here needs LÖVE, a ROM, or a complete RAM map to run.

## Commands (all headless, LuaJIT only)

```sh
# Capture a GOL4 trace + canonical state hash from a scenario
luajit tools/replay.lua --scenario src/smoke.lua \
    --out build/gol4_trace.jsonl --hash build/hash.txt

# Import an owner-provided emulator trace (evidence metadata required)
luajit tools/import_trace.lua --format csv --in capture.csv \
    --rom-revision "<exact ROM revision>" --emulator mesen --fps nes-ntsc \
    --scenario "walk right, dry grass" --evidence-class DOCUMENTED \
    --out build/reference.jsonl
# (--format fm2 imports FCEUX movie input logs)

# Compare reference vs GOL4 with explicit timebase alignment.
# A PASS requires COMPLETE coverage of the declared interval (by default the
# union of the reference span and the full GOL4 capture span). Mismatched
# scenario names need an explicit documented mapping.
luajit tools/compare.lua --ref build/reference.jsonl \
    --gol4 build/gol4_trace.jsonl --vars p1_x,p1_y --tolerance 0 \
    --scenario-mapping "<documented correspondence, if names differ>" \
    --report build/report.json
# --allow-partial explicitly permits incomplete coverage; it is reported as
# PARTIAL and can never be a parity PASS.
```

Format specification: `tools/trace_format.md`.

### G2 additions

```sh
# Automated reference-screenshot geometry probes (stdlib Python, no deps).
# Reads owner-supplied original frames (never committed); prints robust scalars
# (native size, HUD band, mowing-band runs) and reproducible evidence views:
python3 tools/measure_pitch.py frame.png                 # scalars (JSON)
python3 tools/measure_pitch.py frame.png --white 0 0 256 190   # ASCII white mask
python3 tools/measure_pitch.py frame.png --zoom 20 15 130 115 4 crop.png
# Evidence class: DOCUMENTED (screenshot-measured), NOT VERIFIED.

# Render-side visual evidence: run scripted scenarios and write PNGs.
GOL4_SHOTS_OUT=build/shots love . --shots
```

`tools/emulator/mesen_capture.lua` now also captures `cam_x/cam_y` (camera scroll
offsets) for measurement queue #1, once addresses are configured.

### G5 F-07 additions (tackling playability)

```sh
# Headless deterministic tackle probe: realistic human attempts vs a moving AI
# carrier (reach / timing / direction / gait sweeps + full-AI hunts). Used to
# diagnose the owner N4 finding and to verify the remediation envelope.
luajit tools/tackle_probe.lua

# Render-side tackling evidence (native LÖVE engine): a whiffed slide then a
# successful chase steal against moving AI carriers, from committed timelines.
make evidence-tackle   # love . --tacklegif + tools/make_evidence_tackle.py
```

`tools/gif_tackle_whiff.lua` / `tools/gif_tackle.lua` are the two capture segments
(the steal segment mirrors `tests/replays/tackling.lua`). The focused native N4
retest driver is agent tooling (not committed), following the G5 acceptance
precedent; its report + captures live in `docs/evidence/g5/f07-native/`.

### G5 F-08 / F-08B additions (AI fairness, pace & goal-mouth recovery)

```sh
# Headless deterministic playability probe: identical seeds + reproducible input
# policies measure AI gait distribution / chase-radius enforcement, button press
# EDGES, tackle frequency, acquisition grace, possession spells / re-steals, pass
# receptions, and keeper hold / goal-mouth congestion. Run on baseline and candidate
# to compare (the probe is nil-safe so it also runs on pre-F-08 code).
luajit tools/f08_probe.lua 1 2 3 4 5 6
```

The F-08 native acceptance driver is agent tooling (not committed), following the
F-07 precedent; its report + captures + probe before/after live in
`docs/evidence/g5/f08-native/`.

The capture scaffolds in `tools/emulator/` **refuse to run** while any RAM
address is still the unconfigured placeholder (0x0000) — apparently valid
measurement evidence must never come from placeholder addresses.

## Measurement workflow (owner)

1. Run the original in **Mesen or FCEUX** with a legally obtained ROM
   (offline; never committed). Prefer the automated Lua capture scaffolds in
   `tools/emulator/` over manual frame counting.
2. Locate variables by **RAM search / visual correlation** — a complete RAM
   map (DataCrystal S19) helps but is **not a blocker**.
3. Perform a controlled scenario (e.g. walk right, dry grass, no weather);
   capture per-frame RAM values (CSV) and inputs (movie). Repeat ≥5 trials.
4. Import with `tools/import_trace.lua`, filling in ROM revision, emulator,
   rational fps, scenario and evidence class.
5. Capture the matching GOL4 scenario with `tools/replay.lua`, compare with
   `tools/compare.lua`, and record results + evidence links in
   `docs/PARITY_MATRIX.md` (UNKNOWN → DOCUMENTED(measured) → VERIFIED).

## Rules

- Never commit commercial ROMs, extracted sprites/tiles, copyrighted music,
  screenshots of the original, or unauthorized reference dumps
  (`.gitignore` excludes them; `tools/fixtures/` contains only synthetic
  data generated by GOL4 itself).
- The GOL4 sim clock is exactly 60 Hz; emulator frame rates are rational and
  different (NTSC ≈ 60.0985 Hz). Alignment is explicit in `compare.lua`.
- No parity claims without recorded evidence (AGENTS.md rule 3).

## CI coverage

`tests/test_json.lua` and `tests/test_harness.lua` exercise capture, JSONL
round-trips, fm2/CSV import, timebase alignment, tolerance comparison and
evidence-metadata enforcement using the synthetic fixtures.
`tests/test_compare.lua` and `tests/test_compare_cli.lua` are the comparator
integrity regressions (F-02/F-02b): sparse or truncated evidence, inflated
declared record counts, non-finite parameters/timebases/samples and invalid
CLI tolerance/scale arguments must never produce a parity PASS.
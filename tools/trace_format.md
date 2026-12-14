# GOL4 trace format (v1)

Machine-readable capture format for the measurement harness. **JSON Lines**:
line 1 is a header object; every following line is one frame/tick record.
UTF-8, no trailing commas, one JSON value per line.

The harness is offline tooling (`tools/`). The production simulation never
reads traces at runtime; replays are injected as ordered input masks.

## Header

```json
{"format":"gol4-trace","version":1,"kind":"gol4","engine":"gol4-dev","tick_hz":60,"scenario":"g1-smoke","seed":20261213,"players":2,"ticks":300,"final_hash":"4cdd790a"}
```

Reference traces (`"kind":"reference"`) MUST carry evidence metadata:

```json
{"format":"gol4-trace","version":1,"kind":"reference","vars":["p1_x","p1_y"],"frames":20,
 "source":{"rom_revision":"<exact ROM revision identifier>",
           "emulator":"mesen","emulator_version":"2.x",
           "fps":{"num":10738635,"den":178684},
           "scenario":"walk right, dry grass, no weather",
           "region":"ntsc","evidence_class":"DOCUMENTED",
           "imported_from":"capture.csv","import_tool":"gol4-import/1"}}
```

- `rom_revision`: identify the exact ROM revision measured (e.g. header CRC /
  verified GoodNES revision name). Never commit the ROM itself.
- `fps`: **rational** emulator frame rate. Presets: `nes-ntsc` =
  10738635/178684 (≈60.0985 Hz, PPU 5369317.5 Hz / 89342 dots), `nes-pal` =
  3546895/70928 (≈50.0070 Hz). Exact `60` is only valid for a GOL4 trace or a
  timebase-corrected capture.
- `evidence_class`: VERIFIED / DOCUMENTED / ESTIMATED / UNKNOWN per
  `docs/REFERENCE_SOURCES.md`. Comparison refuses reference traces without it.

## Records

GOL4 record (one per sim tick, 1-based):

```json
{"tick":1,"inputs":[8,0],"state":{"tick":1,"paused":0,"rng":0,"p1_x":16640,"p1_y":30720,"p1_mask":8,"p2_x":24576,"p2_y":30720,"p2_mask":0}}
```

- `inputs`: per-player logical button bitmasks, player order 1..4.
  Bits: up=1, down=2, left=4, right=8, a=16, b=32, start=64, select=128.
- `state`: flat map. Positions are **Q8.8 fixed point** (256 units = 1 px).
  `p<i>_x`, `p<i>_y`, `p<i>_mask`, plus `tick`, `paused` (0/1), `rng` (state).
  G3 adds `p<i>_z/vx/vy/vz/state/face/gait`; G2 adds `cam_x/cam_y`; G4 adds
  `ball_x/y/z/vx/vy/vz/owner/state` (measurement queue #3).

Reference record (one per emulator frame, 0-based):

```json
{"frame":0,"inputs":[8,0],"state":{"p1_x":65,"p1_y":120}}
```

- `inputs` present for movie imports (fm2); `state` present for RAM-watch
  imports (csv). Values are in reference units (usually pixels).

## Timebase alignment (important)

The GOL4 simulation clock is **exactly 60 Hz by definition**. It is *not* the
original emulator frame clock, and one emulator frame is **not** assumed to
equal one GOL4 tick. `tools/compare.lua` maps reference frame `f` to GOL4 tick
`round(f * 60 / fps) + 1` using the reference's rational fps (nearest
rounding, exact integer arithmetic). Drift between the two clocks is therefore
explicit and auditable, never silently absorbed.

## Comparison

`tools/compare.lua --ref R.jsonl --gol4 G.jsonl --vars p1_x,p1_y
[--tolerance 0] [--scale 256] [--report report.json]
[--scenario-mapping "<text>"] [--allow-partial]`

- GOL4 fixed-point values are divided by `scale` (default 256) to reference
  units before comparison.
- **Evidence contract:** a parity PASS requires complete coverage of the
  declared comparison interval — by default the union of the reference frame
  span and the span implied by the full GOL4 tick capture (an explicit
  `opts.interval` may narrow it deliberately). Every frame in the interval
  must exist in the reference, align to an existing GOL4 tick, and carry
  values for every requested variable on both sides.
- Duplicate, out-of-order, invalid or gapped frame/tick indices are rejected;
  missing frames/values are reported per variable (`compared/expected`,
  `coverage`, `missing_values_ref`, `missing_values_gol4`, `missing_frames`).
- Declared header record counts (`frames` for reference, `ticks` for GOL4)
  are validated against the actual records when present; a trace declaring
  more records than it contains is rejected as truncated evidence.
- Non-finite numbers (NaN/±infinity) are rejected in comparison parameters
  (`tolerance`, `scale`), timebases (`fps`, `tick_hz`), frame/tick indices,
  explicit intervals and state samples — a NaN difference never exceeds
  tolerance and must never count as agreement.
- Invalid explicit `--tolerance`/`--scale` arguments (unparseable, non-finite
  or out of range) are rejected with an error; they never silently fall back
  to the defaults.
- Mismatched `scenario` metadata requires an explicit documented
  `--scenario-mapping`; otherwise the comparison is refused.
- `--allow-partial` explicitly permits incomplete coverage; the report is
  marked `partial` and can **never** be a parity PASS.
- Report: per-variable stats, first divergence frame, pass/fail; exit code 0
  only on a complete, within-tolerance comparison.

## Import sources

- `--format fm2`: FCEUX movie v3 input log (command 0 frames only). Buttons per
  port in fm2 order: right,left,down,up,start,select,B,A.
- `--format csv`: RAM-watch export, header `frame,var1,var2,...`, numeric rows.

Prefer **automated emulator scripting** (see `tools/emulator/` examples and
`tools/README.md`) over manual frame counting. A complete RAM map is not
required: locate variables by RAM search / visual correlation and record what
was measured and how in `source.scenario` + the parity matrix.
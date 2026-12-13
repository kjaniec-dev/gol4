# G2 visual evidence (regenerated after review remediation)

These PNGs are **GOL4 renders** (LÖVE 11.5, `love . --shots`, exact final implementation of
PR #3), NOT original-game frames. They are render-side evidence only; they feed nothing back
into the simulation.

Original-game reference frames (S21 gallery) were studied offline and are **not committed**
(AGENTS.md rule 4). Reference findings are classified in `docs/REFERENCE_SPEC.md` /
`docs/PARITY_MATRIX.md`:

- **DOCUMENTED (screenshot-measured character):** 256×240 frame + HUD band, 8-row dither mowing
  bands, perspective lean, tall grid-net goal cages with crossbar / double frame / dark outline,
  penalty D on the outer box edge, grass runoff above the far touchline, ≈16×24 SD sprites.
- **ESTIMATED / PROVISIONAL (quantitative):** every pitch/camera/goal constant in
  `src/data/pitch.lua` (world size, dead zone, scroll speed, goal mouth / net depth, D radius,
  framing pad, near-side runoff `RUNOFF_NEAR` added for F-06). Pending measurement queue #1.
- **VERIFIED:** none. No emulator frame-stepping / RAM watch was performed.

## Files

| File | View |
|---|---|
| `left_goal.png` | left goal-end framing (camera left limit) |
| `right_goal.png` | right goal-end framing (camera right limit) |
| `midfield.png` | centre circle / halfway |
| `far_touchline.png` | vertical scroll up → grass runoff (default, faithful) |
| `near_touchline.png` | vertical scroll down → near boundary; full player + shadow + touchline visible above the HUD with grass runoff below (F-06) |
| `scroll_a/b/c.png` | horizontal scrolling continuity |
| `pause_scroll.png` | pause during active scrolling (F-03) |
| `window_2x/letterbox/wide.png` | integer-scale / letterbox presentation |
| `contact_sheet_before_after.png` | before (left) vs after (right) comparison |

## Contact sheet layout

Two columns: **BEFORE** (reviewed HEAD `da91f0c`) left, **AFTER** (final narrow remediation:
F-02b corrected D direction + F-06 near-boundary framing) right.
Rows: 1 left goal, 2 right goal, 3 midfield, 4 scroll, 5 runoff (before = invented stands band,
after = faithful grass runoff). The before column shows the clipped flat goals, the inside-box
penalty arc and the stands band; the after column shows the corrected goal cages, outside-box D
(left D bulges right, right D bulges left), improved sprites and grass runoff.
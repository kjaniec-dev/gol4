# G3 visual evidence

These are **GOL4 renders** (LÖVE 11.5) and **original GOL4 sprite art**, NOT original-game frames.
Render-side evidence only; nothing here feeds back into the simulation. Original-game reference
stills (S21 gallery) were studied offline for pose character and are **not committed** (AGENTS.md
rule 4). All movement/animation tuning is PROVISIONAL (ESTIMATED); no parity is claimed.

Reproduce:
- Screenshots: `make shots` (`love . --shots`, scenarios in `tools/shots.lua`).
- Gameplay GIF frames: `love . --gif` (scenario `tools/gif.lua`, synchronous canvas readback).
- Contact sheets + GIF assembly: `python3 tools/make_evidence.py`
  (reads `build/sprites.json` exported from `src/render/sprites.lua`, plus the captured frames).

## Files

| File | Shows |
|---|---|
| `directional_poses.png` | 5 directional views (front/back/side/front-3/4/back-3/4) × idle/walk/run/jump/land — original art, kit 1 |
| `movement_animation.png` | walk A/B and run A/B alternation frames per view (animation rhythm) |
| `gameplay.gif` | 150-frame gameplay loop: dash → dashing jump → landing → turn → straight-up jump (60 Hz) |
| `walk_right.png` | walking (side view, stride) |
| `sprint_right.png` | dashing (double-tap; HUD reads `P1 dash`) |
| `hustle_right.png` | hustle (chained double-tap; HUD reads `P1 hustle`) |
| `walk_diagonal.png` | diagonal movement (down-right) |
| `walk_up.png` | facing away (back view) |
| `jump_apex.png` | directional jump at apex (sprite lifted, ground shadow on pitch) |
| `jump_up_apex.png` | straight-up jump at apex (HUD `z17`; shadow stays at ground, camera fixed) |
| `jump_landing.png` | landing crouch (HUD `P1 land`) |
| `left_goal.png` / `right_goal.png` | G2 endpoint framing preserved (dash traversal) |
| `midfield.png` | centre circle / halfway |
| `far_touchline.png` / `near_touchline.png` | G2 vertical-scroll framing preserved |
| `pause_scroll.png` | pause during active dashing scroll (F-03 stability) |
| `window_2x/letterbox/wide.png` | integer-scale / letterbox presentation (G2 Retina fixes preserved) |

## Notes

- Directional mirrors (left / down-left / up-left) are horizontal flips at draw time, not rotation
  of a front-facing sprite. Front/back/side are genuinely distinct authored views.
- The ground shadow stays on the pitch while the sprite lifts with Z; depth ordering and the camera
  use the ground position, so a jump never changes draw order or scrolls the camera.
- Sprite canvas is the G2-approved 16×24 (reference stills measure ≈19×29–30; exact dimensions stay
  on the measurement queue). Frame counts/cadence are ESTIMATED.
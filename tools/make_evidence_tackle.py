#!/usr/bin/env python3
"""G5 F-07 tackling GIF assembly (render-side only; feeds nothing into the sim).

Concatenates the two `love . --tacklegif` segments into one short gameplay GIF:
  A) an UNSUCCESSFUL human tackle against a moving AI carrier (early, wrong-
     direction press: the committed slide is visible, the carrier escapes),
  B) a SUCCESSFUL chase steal (early press -> forward slide -> active window
     connects, carrier knocked down, control stable).

Inputs: build/gif_tackle/frame_*.png (produced by `love . --tacklegif`).
Segment A = frames 1..66 (ticks 175..240), segment B = the rest (ticks 175..245
of the steal timeline). A short hold is appended to each segment.
"""
import os, glob
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build", "gif_tackle")
OUT = os.path.join(ROOT, "docs", "evidence", "g5")
SEG_A_FRAMES = 66  # capture window 175..240 inclusive
HOLD = 15          # ~0.5 s pause at the end of each segment


def main():
    frames = sorted(glob.glob(os.path.join(BUILD, "frame_*.png")))
    if not frames:
        raise SystemExit("no gif frames; run `love . --tacklegif` first")
    imgs = [Image.open(f).convert("RGB") for f in frames]
    a, b = imgs[:SEG_A_FRAMES], imgs[SEG_A_FRAMES:]
    if not b:
        raise SystemExit("segment B missing; expected two capture segments")
    seq = a + [a[-1]] * HOLD + b + [b[-1]] * HOLD
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "tackling.gif")
    pal = [im.convert("P", palette=Image.ADAPTIVE, colors=64) for im in seq]
    pal[0].save(path, save_all=True, append_images=pal[1:],
                duration=33, loop=0, optimize=False)
    print("wrote", os.path.relpath(path, ROOT),
          f"({len(seq)} frames: miss {len(a)}, steal {len(b)}, holds {2 * HOLD})")


if __name__ == "__main__":
    main()

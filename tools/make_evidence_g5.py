#!/usr/bin/env python3
"""G5 visual-evidence assembly (render-side only; feeds nothing into the sim).

Builds, from committed GOL4 renders:
  * an animated match gameplay GIF from `love . --g5gif` frames,
  * copies the key `love . --g5shots` match screenshots into docs/evidence/g5/.

Inputs (produced beforehand):
  build/gif_g5/frame_*.png   (love . --g5gif)
  build/shots/g5_*.png       (love . --g5shots)

Original-game reference frames are NEVER read or committed here (AGENTS.md rule 4).
"""
import os, glob, shutil
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build")
OUT = os.path.join(ROOT, "docs", "evidence", "g5")
os.makedirs(OUT, exist_ok=True)


def make_gif(path):
    frames = sorted(glob.glob(os.path.join(BUILD, "gif_g5", "frame_*.png")))
    if not frames:
        print("no gif frames; skipping"); return
    imgs = [Image.open(f).convert("RGB") for f in frames]
    pal = [im.convert("P", palette=Image.ADAPTIVE, colors=64) for im in imgs]
    pal[0].save(path, save_all=True, append_images=pal[1:],
                duration=33, loop=0, optimize=False)
    print("wrote", os.path.relpath(path, ROOT), f"({len(imgs)} frames)")


def copy_shots():
    keep = ["g5_kickoff", "g5_play", "g5_pass", "g5_shot", "g5_save",
            "g5_goal", "g5_score", "g5_halftime", "g5_fulltime"]
    n = 0
    for name in keep:
        src = os.path.join(BUILD, "shots", name + ".png")
        if os.path.exists(src):
            shutil.copy(src, os.path.join(OUT, name + ".png")); n += 1
    print("copied", n, "G5 screenshots")


def main():
    make_gif(os.path.join(OUT, "gameplay.gif"))
    copy_shots()


if __name__ == "__main__":
    main()

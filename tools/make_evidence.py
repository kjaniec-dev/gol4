#!/usr/bin/env python3
"""G3 visual-evidence assembly (render-side only; feeds nothing into the sim).

Builds, from committed GOL4 data/renders:
  * a directional sprite contact sheet (5 views x poses),
  * a movement animation contact sheet (walk/run alternation frames),
  * an animated gameplay GIF from `love . --gif` frames,
and copies the key `love . --shots` screenshots into docs/evidence/g3/.

Inputs (produced beforehand):
  build/sprites.json   (luajit export of src/render/sprites.lua data)
  build/gif/frame_*.png (love . --gif)
  build/shots/*.png     (love . --shots)

Original-game reference frames are NEVER read or committed here (AGENTS.md rule 4).
"""
import json, os, glob, shutil
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build")
OUT = os.path.join(ROOT, "docs", "evidence", "g3")
os.makedirs(OUT, exist_ok=True)

SCALE = 5
PAD = 10
LABEL_H = 18
BG = (40, 44, 52)
FG = (235, 235, 235)


def load_sprites():
    with open(os.path.join(BUILD, "sprites.json")) as f:
        return json.load(f)


def kit_color(data, kit, ch):
    if ch == ".":
        return None
    pal = data["PALETTE"]
    if ch == "J":
        j = kit["j"]; return (int(j[0]*255*0.7), int(j[1]*255*0.7), int(j[2]*255*0.7), 255)
    if ch == "K":
        k = kit["k"]; return (int(k[0]*255*0.7), int(k[1]*255*0.7), int(k[2]*255*0.7), 255)
    if ch in ("j", "k", "c"):
        c = kit[ch]; return (int(c[0]*255), int(c[1]*255), int(c[2]*255), 255)
    c = pal[ch]; return (int(c[0]*255), int(c[1]*255), int(c[2]*255), 255)


def render_sprite(data, map_rows, kit, flip=False):
    W, H = data["W"], data["H"]
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for y, row in enumerate(map_rows):
        for x, ch in enumerate(row):
            c = kit_color(data, kit, ch)
            if c:
                img.putpixel((x, y), c)
    if flip:
        img = img.transpose(Image.FLIP_LEFT_RIGHT)
    return img.resize((W*SCALE, H*SCALE), Image.NEAREST)


def contact_sheet(data, views, cols, title, path, frame_pick):
    kit = data["KITS"][0]
    W, H = data["W"]*SCALE, data["H"]*SCALE
    cell_w = W + PAD
    cell_h = H + PAD + LABEL_H
    # left gutter for view labels
    gutter = 90
    width = gutter + len(cols)*cell_w + PAD
    height = LABEL_H + len(views)*cell_h + PAD + 20
    sheet = Image.new("RGB", (width, height), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 4), title, fill=FG)
    for j, col in enumerate(cols):
        d.text((gutter + j*cell_w + PAD, LABEL_H), col, fill=FG)
    for i, view in enumerate(views):
        y0 = LABEL_H + 14 + i*cell_h
        d.text((PAD, y0 + H//2), view, fill=FG)
        for j, col in enumerate(cols):
            frames = data["POSES"][view][col]
            idx = frame_pick(col, frames)
            spr = render_sprite(data, frames[idx], kit)
            sheet.paste(spr, (gutter + j*cell_w + PAD, y0), spr)
    sheet.save(path)
    print("wrote", os.path.relpath(path, ROOT))


def make_gif(path):
    frames = sorted(glob.glob(os.path.join(BUILD, "gif", "frame_*.png")))
    if not frames:
        print("no gif frames; skipping"); return
    imgs = [Image.open(f).convert("RGB") for f in frames]
    # 60 Hz sim; GIF duration granularity is 10 ms, so use 20 ms/frame (~3 s loop).
    pal = [im.convert("P", palette=Image.ADAPTIVE, colors=64) for im in imgs]
    pal[0].save(path, save_all=True, append_images=pal[1:],
                duration=20, loop=0, optimize=False)
    print("wrote", os.path.relpath(path, ROOT), f"({len(imgs)} frames)")


def copy_shots():
    keep = ["walk_right", "sprint_right", "hustle_right", "walk_diagonal", "walk_up",
            "jump_apex", "jump_landing", "jump_up_apex", "left_goal", "right_goal",
            "midfield", "near_touchline", "far_touchline", "pause_scroll",
            "window_2x", "window_letterbox", "window_wide"]
    for name in keep:
        src = os.path.join(BUILD, "shots", name + ".png")
        if os.path.exists(src):
            shutil.copy(src, os.path.join(OUT, name + ".png"))
    print("copied", len(keep), "screenshots")


def main():
    data = load_sprites()
    views = ["front", "back", "side", "frontdiag", "backdiag"]
    # Directional poses: one representative frame per pose.
    contact_sheet(data, views, ["idle", "walk", "run", "jump", "land"],
                  "GOL4 G3 - directional sprite poses (original art, kit 1)",
                  os.path.join(OUT, "directional_poses.png"),
                  lambda col, fr: 0)
    # Movement animation: the walk/run alternation frames that convey rhythm.
    animation_sheet(data, os.path.join(OUT, "movement_animation.png"))
    make_gif(os.path.join(OUT, "gameplay.gif"))
    copy_shots()


def animation_sheet(data, path):
    kit = data["KITS"][0]
    W, H = data["W"]*SCALE, data["H"]*SCALE
    cols = [("walk", 0, "walk A"), ("walk", 1, "walk B"),
            ("run", 0, "run A"), ("run", 1, "run B")]
    views = ["front", "side", "back", "frontdiag", "backdiag"]
    gutter = 90
    cell_w = W + PAD
    cell_h = H + PAD + LABEL_H
    width = gutter + len(cols)*cell_w + PAD
    height = LABEL_H + 14 + len(views)*cell_h + PAD
    sheet = Image.new("RGB", (width, height), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 4), "GOL4 G3 - movement animation (walk/run alternation, original art)", fill=FG)
    for j, (_, _, lab) in enumerate(cols):
        d.text((gutter + j*cell_w + PAD, LABEL_H), lab, fill=FG)
    for i, view in enumerate(views):
        y0 = LABEL_H + 14 + i*cell_h
        d.text((PAD, y0 + H//2), view, fill=FG)
        for j, (anim, idx, _) in enumerate(cols):
            spr = render_sprite(data, data["POSES"][view][anim][idx], kit)
            sheet.paste(spr, (gutter + j*cell_w + PAD, y0), spr)
    sheet.save(path)
    print("wrote", os.path.relpath(path, ROOT))


if __name__ == "__main__":
    main()

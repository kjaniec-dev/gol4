#!/usr/bin/env python3
"""G4 visual-evidence assembly (render-side only; feeds nothing into the sim).

Builds, from committed GOL4 data/renders:
  * a ball sprite contact sheet (4 rolling frames, dry + wet tint),
  * a G4 action-pose contact sheet (5 views x kick/shoot/slide),
  * an animated gameplay GIF from `love . --gif` frames,
and copies the key `love . --shots` G4 screenshots into docs/evidence/g4/.

Inputs (produced beforehand):
  build/sprites.json, build/ball.json  (luajit tools/export_art.lua)
  build/gif/frame_*.png                (love . --gif)
  build/shots/*.png                    (love . --shots)

Original-game reference frames are NEVER read or committed here (AGENTS.md rule 4).
"""
import json, os, glob, shutil
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build")
OUT = os.path.join(ROOT, "docs", "evidence", "g4")
os.makedirs(OUT, exist_ok=True)

SCALE = 6
PAD = 12
LABEL_H = 20
BG = (40, 44, 52)
FG = (235, 235, 235)


def load(name):
    with open(os.path.join(BUILD, name)) as f:
        return json.load(f)


def color(pal, ch):
    if ch == ".":
        return None
    c = pal[ch]
    return (int(c[0] * 255), int(c[1] * 255), int(c[2] * 255), 255)


def render_map(map_rows, pal, w, h, flip=False):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y, row in enumerate(map_rows):
        for x, ch in enumerate(row):
            c = color(pal, ch)
            if c:
                img.putpixel((x, y), c)
    if flip:
        img = img.transpose(Image.FLIP_LEFT_RIGHT)
    return img.resize((w * SCALE, h * SCALE), Image.NEAREST)


def kit_color(data, kit, ch):
    if ch == ".":
        return None
    if ch == "J":
        j = kit["j"]; return (int(j[0]*255*0.7), int(j[1]*255*0.7), int(j[2]*255*0.7), 255)
    if ch == "K":
        k = kit["k"]; return (int(k[0]*255*0.7), int(k[1]*255*0.7), int(k[2]*255*0.7), 255)
    if ch in ("j", "k", "c"):
        c = kit[ch]; return (int(c[0]*255), int(c[1]*255), int(c[2]*255), 255)
    c = data["PALETTE"][ch]; return (int(c[0]*255), int(c[1]*255), int(c[2]*255), 255)


def render_sprite(data, map_rows, kit, flip=False):
    w, h = data["W"], data["H"]
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y, row in enumerate(map_rows):
        for x, ch in enumerate(row):
            c = kit_color(data, kit, ch)
            if c:
                img.putpixel((x, y), c)
    if flip:
        img = img.transpose(Image.FLIP_LEFT_RIGHT)
    return img.resize((w * SCALE, h * SCALE), Image.NEAREST)


def ball_sheet(ball, path):
    w, h = ball["W"] * SCALE, ball["H"] * SCALE
    cols = ["roll 0", "roll 1", "roll 2", "roll 3"]
    rows = [("dry", ball["PALETTE"]), ("wet (B-04 tint)", {**ball["PALETTE"], **ball["WET_PALETTE"]})]
    gutter = 150
    cell_w, cell_h = w + PAD, h + PAD + LABEL_H
    width = gutter + len(cols) * cell_w + PAD
    height = LABEL_H + 16 + len(rows) * cell_h + PAD
    sheet = Image.new("RGB", (width, height), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 4), "GOL4 G4 - ball rolling frames (original 8x8 art)", fill=FG)
    for j, lab in enumerate(cols):
        d.text((gutter + j * cell_w + PAD, LABEL_H), lab, fill=FG)
    for i, (lab, pal) in enumerate(rows):
        y0 = LABEL_H + 16 + i * cell_h
        d.text((PAD, y0 + h // 2), lab, fill=FG)
        for j in range(len(cols)):
            spr = render_map(ball["FRAMES"][j], pal, ball["W"], ball["H"])
            sheet.paste(spr, (gutter + j * cell_w + PAD, y0), spr)
    sheet.save(path)
    print("wrote", os.path.relpath(path, ROOT))


def action_sheet(data, path):
    kit = data["KITS"][0]
    w, h = data["W"] * SCALE, data["H"] * SCALE
    views = ["front", "back", "side", "frontdiag", "backdiag"]
    cols = ["kick (pass)", "shoot", "slide (tackle)"]
    anims = ["kick", "shoot", "slide"]
    gutter = 100
    cell_w, cell_h = w + PAD, h + PAD + LABEL_H
    width = gutter + len(cols) * cell_w + PAD
    height = LABEL_H + 16 + len(views) * cell_h + PAD
    sheet = Image.new("RGB", (width, height), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 4), "GOL4 G4 - action poses (legs only; G3 heads/torsos reused)", fill=FG)
    for j, lab in enumerate(cols):
        d.text((gutter + j * cell_w + PAD, LABEL_H), lab, fill=FG)
    for i, view in enumerate(views):
        y0 = LABEL_H + 16 + i * cell_h
        d.text((PAD, y0 + h // 2), view, fill=FG)
        for j, anim in enumerate(anims):
            spr = render_sprite(data, data["POSES"][view][anim][0], kit)
            sheet.paste(spr, (gutter + j * cell_w + PAD, y0), spr)
    sheet.save(path)
    print("wrote", os.path.relpath(path, ROOT))


def make_gif(path):
    frames = sorted(glob.glob(os.path.join(BUILD, "gif", "frame_*.png")))
    if not frames:
        print("no gif frames; skipping"); return
    imgs = [Image.open(f).convert("RGB") for f in frames]
    pal = [im.convert("P", palette=Image.ADAPTIVE, colors=64) for im in imgs]
    pal[0].save(path, save_all=True, append_images=pal[1:],
                duration=20, loop=0, optimize=False)
    print("wrote", os.path.relpath(path, ROOT), f"({len(imgs)} frames)")


def copy_shots():
    keep = ["ball_rest", "dribble_walk", "dribble_dash", "dribble_hustle",
            "dribble_diagonal", "pass", "shot_flight", "ball_bounce", "float_apex",
            "heel_lift", "jump_ball_apex", "transfer_p2", "tackle_slide"]
    n = 0
    for name in keep:
        src = os.path.join(BUILD, "shots", name + ".png")
        if os.path.exists(src):
            shutil.copy(src, os.path.join(OUT, name + ".png")); n += 1
    print("copied", n, "G4 screenshots")


def main():
    sprites, ball = load("sprites.json"), load("ball.json")
    ball_sheet(ball, os.path.join(OUT, "ball_frames.png"))
    action_sheet(sprites, os.path.join(OUT, "action_poses.png"))
    make_gif(os.path.join(OUT, "gameplay.gif"))
    copy_shots()


if __name__ == "__main__":
    main()
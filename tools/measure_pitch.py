#!/usr/bin/env python3
"""Automated reference-screenshot geometry probes for GOL4 (G2).

Dependency-free (stdlib only). Reads original-game PNG frames supplied by the
owner (never committed; see AGENTS.md / .gitignore) and reports pixel geometry
used to inform the provisional pitch model in src/data/pitch.lua.

Evidence class of everything this prints: DOCUMENTED (screenshot-measured).
NOT VERIFIED: no emulator frame-stepping / RAM watch was performed here.
Dynamic quantities (pitch length, camera dead zone / scroll speed, vertical
scroll range) cannot be derived from still frames and remain UNKNOWN/ESTIMATED.

Usage:
    python3 tools/measure_pitch.py frame.png [...]          # robust scalars
    python3 tools/measure_pitch.py frame.png --white X0 Y0 X1 Y1   # ASCII mask
    python3 tools/measure_pitch.py frame.png --zoom X0 Y0 X1 Y1 F OUT.png

The --white ASCII mask ('#' = pure white) is the reproducible primary evidence:
line slants, goal-net panels, box edges and the centre circle are read off it.
--zoom writes a nearest-neighbour magnified crop for visual inspection.
"""
import sys, zlib, struct, json


def read_png(path):
    d = open(path, 'rb').read()
    assert d[:8] == b'\x89PNG\r\n\x1a\n', 'not a PNG'
    pos, idat, plte = 8, b'', None
    w = h = ct = None
    while pos < len(d):
        ln = struct.unpack('>I', d[pos:pos + 4])[0]
        typ = d[pos + 4:pos + 8]
        data = d[pos + 8:pos + 8 + ln]
        if typ == b'IHDR':
            w, h, bd, ct, _, _, inter = struct.unpack('>IIBBBBB', data)
            assert bd == 8 and inter == 0, 'unsupported PNG (need 8-bit, non-interlaced)'
        elif typ == b'PLTE':
            plte = data
        elif typ == b'IDAT':
            idat += data
        pos += 12 + ln
    raw = zlib.decompress(idat)
    ch = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ct]
    stride = w * ch
    out = bytearray(h * stride)
    prev = bytearray(stride)
    p = 0
    for y in range(h):
        f = raw[p]; p += 1
        line = bytearray(raw[p:p + stride]); p += stride
        if f == 1:
            for i in range(ch, stride):
                line[i] = (line[i] + line[i - ch]) & 255
        elif f == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                b = prev[i]
                c = prev[i - ch] if i >= ch else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        out[y * stride:(y + 1) * stride] = line
        prev = line
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            i = y * stride + x * ch
            if ct == 3:
                j = out[i] * 3
                row.append((plte[j], plte[j + 1], plte[j + 2]))
            else:
                row.append((out[i], out[i + 1], out[i + 2]))
        px.append(row)
    return w, h, px


def write_png(path, w, h, rows):
    def chunk(typ, data):
        c = struct.pack('>I', len(data)) + typ + data
        return c + struct.pack('>I', zlib.crc32(typ + data) & 0xffffffff)
    raw = b''.join(b'\x00' + bytes(v for p in row for v in p) for row in rows)
    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(raw))
    png += chunk(b'IEND', b'')
    open(path, 'wb').write(png)


def is_white(c):
    return c[0] > 200 and c[1] > 200 and c[2] > 200


def is_green(c):
    return c[1] > c[0] and c[1] > c[2]


def measure(path):
    w, h, px = read_png(path)
    r = {'file': path, 'width': w, 'height': h}
    # HUD top: first row (scanning down) of the bottom block that is not grass.
    green = [sum(1 for c in px[y] if is_green(c)) / w for y in range(h)]
    hud = None
    for y in range(h - 1, h // 2, -1):
        if green[y] > 0.5:
            hud = y + 1
            break
    r['hud_top'] = hud
    r['playfield_h'] = hud
    # Mowing band height: run-lengths of "dithered" rows (mixed green shades).
    def dither(y):
        f = green[y]
        return 0.15 < f < 0.85
    runs, cur = [], 0
    for y in range(hud or h):
        if dither(y):
            cur += 1
        elif cur:
            runs.append(cur); cur = 0
    if cur:
        runs.append(cur)
    r['dither_band_runs'] = runs[:12]
    return r


def main():
    a = sys.argv[1:]
    path = a[0]
    w, h, px = read_png(path)
    if '--white' in a:
        i = a.index('--white')
        x0, y0, x1, y1 = map(int, a[i + 1:i + 5])
        for y in range(y0, y1):
            print('%3d ' % y + ''.join('#' if is_white(px[y][x]) else '.' for x in range(x0, x1)))
        return
    if '--zoom' in a:
        i = a.index('--zoom')
        x0, y0, x1, y1, f = map(int, a[i + 1:i + 6])
        out = a[i + 6]
        rows = []
        for y in range(y0, y1):
            row = []
            for x in range(x0, x1):
                row.extend([px[y][x]] * f)
            for _ in range(f):
                rows.append(row)
        write_png(out, (x1 - x0) * f, (y1 - y0) * f, rows)
        return
    results = [measure(p) for p in a if not p.startswith('--')]
    print(json.dumps(results, indent=2))


if __name__ == '__main__':
    main()

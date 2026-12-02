"""Paints the foliage and bark textures for scripts/flora.gd.

    python3 tools/flora/make_textures.py      (writes assets/flora/*.png)

Everything is drawn from random strokes (needles, leaves, twigs), at twice the size and then
scaled down so the edges are soft. The foliage atlas is 4 x 4 cells of 512 px:

    0 spruce frond      1 pine tufts        2 birch leaves      3 broadleaf leaves
    4 spruce (whole)    5 pine (whole)      6 birch (whole)     7 broadleaf (whole)
    8 snowy frond       9 snowy spruce     10 bare birch twigs 11 juniper
   12 bush leaves      13 grass tuft       14 meadow tuft      15 reeds / tall grass

Fronds and leaf clusters go on the branch cards up close; the 'whole' trees go on the crossed
cards at the core of each tree and make up the distant trees. The bark atlas is four 128 px
columns: spruce, pine, birch, oak.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

CELL = 512
SS = 2                      # supersampling
C = CELL * SS
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "flora")
rnd = random.Random(7)


def jit(c, k=14):
    return tuple(max(0, min(255, v + rnd.randint(-k, k))) for v in c)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def new():
    im = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


# ---------- spruce ----------
SP_DARK = (22, 40, 22)
SP_MID = (36, 62, 30)
SP_TIP = (78, 108, 46)


def frond(d, x0, y0, x1, y1, width, snow=False, scale=1.0, light=0.0):
    """A spruce branch from (x0,y0) to (x1,y1): a twig with branchlets both sides, needles on all."""
    L = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / L, (y1 - y0) / L
    nx, ny = -uy, ux
    tw = max(1, int(3 * scale))
    d.line([(x0, y0), (x1, y1)], fill=(60, 45, 32, 255), width=tw)
    n = int(L / (14 * scale)) + 2
    for i in range(n):
        t = (i + rnd.random() * 0.5) / n
        # widest a little past the middle, a point at the tip
        prof = math.sin(min(1.0, t * 1.15) * math.pi) ** 0.7
        bl = width * (0.25 + 0.75 * prof) * (0.75 + 0.5 * rnd.random())
        px, py = x0 + ux * L * t, y0 + uy * L * t
        for side in (1, -1):
            ang = 0.7 + rnd.random() * 0.25
            bx = ux * math.cos(ang) + nx * side * math.sin(ang)
            by = uy * math.cos(ang) + ny * side * math.sin(ang)
            ex, ey = px + bx * bl, py + by * bl
            d.line([(px, py), (ex, ey)], fill=(55, 42, 30, 255), width=max(1, tw - 1))
            # needles along the branchlet, pointing forward and out
            m = int(bl / (3.2 * scale)) + 2
            for j in range(m):
                s = j / m
                qx, qy = px + bx * bl * s, py + by * bl * s
                for k in range(3):
                    a = rnd.uniform(-1.2, 1.2)
                    nl = (6 + rnd.random() * 6) * scale * (1.0 - 0.4 * s)
                    vx = bx * math.cos(a) - by * math.sin(a)
                    vy = bx * math.sin(a) + by * math.cos(a)
                    tip = t > 0.82 or s > 0.8
                    c = mix(SP_DARK, SP_MID, rnd.random()) if not tip else mix(SP_MID, SP_TIP, rnd.random())
                    c = mix(c, (110, 140, 70), light * rnd.random())
                    d.line([(qx, qy), (qx + vx * nl, qy + vy * nl)], fill=jit(c, 8) + (255,), width=max(1, int(2 * scale)))
    if snow:
        # snow lies along the top of the branch in soft lumps
        for i in range(int(L / (9 * scale))):
            t = rnd.random() * 0.92
            px, py = x0 + ux * L * t, y0 + uy * L * t
            off = (rnd.random() - 0.5) * width * 0.9 * math.sin(min(1, t * 1.15) * math.pi)
            cx, cy = px + nx * off, py + ny * off
            r = (5 + rnd.random() * 10) * scale
            c = jit((236, 241, 246), 6)
            d.ellipse([cx - r, cy - r * 0.8, cx + r, cy + r * 0.8], fill=c + (255,))


def cell_frond(snow=False):
    im, d = new()
    # three fronds overlapping, the card reads as one branch from the trunk (left) to the tip (right)
    frond(d, 10, C * 0.5, C * 0.98, C * 0.5 + rnd.uniform(-30, 30), C * 0.2, snow, 1.6)
    frond(d, C * 0.15, C * 0.47, C * 0.8, C * 0.25, C * 0.12, snow, 1.3, 0.2)
    frond(d, C * 0.18, C * 0.53, C * 0.82, C * 0.76, C * 0.12, snow, 1.3, 0.2)
    return im


def cell_spruce(snow=False):
    """A whole Norway spruce, front on: drooping tiers, narrow spire, dark."""
    im, d = new()
    cx = C / 2
    top, bot = C * 0.02, C * 0.97
    d.line([(cx, top + 20), (cx, bot)], fill=(70, 55, 40, 255), width=10)
    tiers = 30
    for i in range(tiers):
        t = i / (tiers - 1)                 # 0 at the top
        y = top + (bot - top) * (0.03 + 0.92 * t) + rnd.uniform(-8, 8)
        w = C * (0.03 + 0.36 * t ** 0.9) * (0.6 + 0.6 * rnd.random())
        for side in (1, -1):
            if t > 0.15 and rnd.random() < 0.18: continue      # a gap in the tier
            droop = w * (0.35 + 0.2 * rnd.random())
            ex = cx + side * w
            ey = y + droop
            frond(d, cx, y, ex, ey - droop * 0.25, C * 0.025 + w * 0.12, snow, 0.8 + 0.4 * t, 0.15 * (1 - t))
    return im


# ---------- pine ----------
PN_DARK = (40, 62, 36)
PN_MID = (62, 88, 50)
PN_TIP = (98, 120, 66)


def tuft(d, x, y, r, scale=1.0, snow=False):
    for k in range(int(70 * scale + 30)):
        a = rnd.random() * math.tau
        l = r * (0.4 + 0.6 * rnd.random())
        c = mix(PN_DARK, PN_MID, rnd.random()) if rnd.random() < 0.7 else mix(PN_MID, PN_TIP, rnd.random())
        d.line([(x, y), (x + math.cos(a) * l, y + math.sin(a) * l * 0.8)], fill=jit(c, 8) + (255,), width=max(1, int(2 * scale)))


def cell_pine_tufts():
    im, d = new()
    # a few twigs, each ending in tufts
    for k in range(7):
        x0, y0 = C * 0.5 + rnd.uniform(-60, 60), C * 0.95
        x1, y1 = C * rnd.uniform(0.15, 0.85), C * rnd.uniform(0.15, 0.6)
        d.line([(x0, y0), (x1, y1)], fill=(90, 62, 44, 255), width=6)
        for j in range(4):
            t = 0.45 + j * 0.18
            tuft(d, x0 + (x1 - x0) * t + rnd.uniform(-30, 30), y0 + (y1 - y0) * t + rnd.uniform(-30, 30), C * rnd.uniform(0.09, 0.15), 1.6)
    return im


def cell_pine():
    """A whole Scots pine: tall bare trunk, orange near the top, a flat irregular crown."""
    im, d = new()
    cx = C * 0.5 + rnd.uniform(-20, 20)
    d.line([(cx, C * 0.98), (cx + 15, C * 0.25)], fill=(110, 80, 60, 255), width=22)
    d.line([(cx + 8, C * 0.6), (cx + 15, C * 0.2)], fill=(186, 110, 62, 255), width=16)
    for k in range(9):
        a = rnd.uniform(-2.4, -0.7)
        y = C * rnd.uniform(0.18, 0.5)
        l = C * rnd.uniform(0.12, 0.3)
        d.line([(cx + 12, y), (cx + 12 + math.cos(a) * l * (1 if k % 2 else -1) * -1, y + math.sin(a) * l * 0.4)], fill=(120, 80, 52, 255), width=7)
    for k in range(26):
        x = cx + rnd.gauss(0, C * 0.17)
        y = C * 0.3 + rnd.gauss(0, C * 0.08) - max(0, 0.2 - abs(x - cx) / C) * C * 0.4
        tuft(d, x, y, C * rnd.uniform(0.05, 0.09), 1.5)
    return im


# ---------- broadleaf ----------
def leaf(d, x, y, size, ang, col):
    l, w = size, size * 0.62
    ca, sa = math.cos(ang), math.sin(ang)
    pts = []
    for k in range(10):
        t = k / 9 * math.pi
        px, py = math.cos(t) * l * 0.5, math.sin(t) * w * 0.5 * (1.0 - 0.3 * math.cos(t))
        pts.append((px, py))
    pts += [(px, -py) for px, py in reversed(pts)]
    pts = [(x + px * ca - py * sa, y + px * sa + py * ca) for px, py in pts]
    d.polygon(pts, fill=col + (255,))


def cell_leaves(base, light, dark, size, count, twig=(80, 66, 54), droop=0.0):
    im, d = new()
    # twigs first, leaves along them
    for k in range(11):
        x0 = C * 0.5 + rnd.uniform(-C * 0.1, C * 0.1)
        y0 = C * 0.55 + rnd.uniform(-C * 0.1, C * 0.1)
        a = rnd.random() * math.tau
        l = C * rnd.uniform(0.25, 0.45)
        pts = [(x0, y0)]
        for j in range(1, 6):
            t = j / 5
            pts.append((x0 + math.cos(a) * l * t, y0 + math.sin(a) * l * t + droop * l * t * t))
        d.line(pts, fill=twig + (255,), width=4)
        for j in range(int(count / 11)):
            t = 0.2 + 0.8 * rnd.random()
            px = x0 + math.cos(a) * l * t + rnd.gauss(0, C * 0.04)
            py = y0 + math.sin(a) * l * t + droop * l * t * t + rnd.gauss(0, C * 0.04)
            r = math.hypot(px - C / 2, py - C / 2) / (C / 2)
            if r > 0.97: continue
            sh = rnd.random()
            c = mix(dark, base, sh) if sh < 0.6 else mix(base, light, (sh - 0.6) / 0.4)
            leaf(d, px, py, size * (0.75 + 0.5 * rnd.random()), rnd.random() * math.tau, jit(c, 10))
    return im


def crown(d, cx, cy, rx, ry, base, light, dark, size, n):
    for k in range(n):
        a = rnd.random() * math.tau
        r = math.sqrt(rnd.random())
        x, y = cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r
        # lit from above: lighter on top, darker underneath
        up = (cy - y) / ry
        sh = max(0.0, min(1.0, 0.45 + 0.35 * up + rnd.uniform(-0.35, 0.35)))
        c = mix(dark, base, sh / 0.6) if sh < 0.6 else mix(base, light, (sh - 0.6) / 0.4)
        leaf(d, x, y, size * (0.7 + 0.6 * rnd.random()), rnd.random() * math.tau, jit(c, 8))


def cell_birch():
    im, d = new()
    cx = C * 0.5
    d.line([(cx, C * 0.99), (cx + 10, C * 0.12)], fill=(232, 230, 222, 255), width=18)
    for k in range(22):
        y = C * rnd.uniform(0.55, 0.98)
        d.line([(cx - 9, y), (cx + 11, y + rnd.uniform(-4, 4))], fill=(40, 36, 34, 255), width=rnd.randint(3, 8))
    for k in range(14):
        y = C * rnd.uniform(0.15, 0.55)
        a = rnd.uniform(0.3, 1.2) * (1 if k % 2 else -1)
        d.line([(cx + 5, y), (cx + 5 + math.sin(a) * C * 0.25, y - math.cos(a) * C * 0.12)], fill=(90, 74, 66, 255), width=5)
    # an airy oval of small leaves, with holes; hanging lobes at the edge
    for lobe in range(9):
        lx = cx + rnd.gauss(0, C * 0.12)
        ly = C * 0.35 + rnd.gauss(0, C * 0.12)
        crown(d, lx, ly, C * 0.13, C * 0.15, (104, 140, 50), (160, 180, 80), (48, 76, 30), 22, 260)
    return im


def cell_broadleaf():
    im, d = new()
    cx = C * 0.5
    d.polygon([(cx - 22, C), (cx + 22, C), (cx + 12, C * 0.5), (cx - 12, C * 0.5)], fill=(70, 58, 46, 255))
    for k in range(6):
        a = rnd.uniform(-1.0, 1.0)
        d.line([(cx, C * 0.6), (cx + math.sin(a) * C * 0.3, C * 0.6 - math.cos(a) * C * 0.25)], fill=(72, 60, 48, 255), width=12)
    for lobe in range(11):
        lx = cx + rnd.gauss(0, C * 0.16)
        ly = C * 0.36 + rnd.gauss(0, C * 0.1)
        crown(d, lx, ly, C * 0.17, C * 0.15, (66, 98, 38), (120, 150, 66), (30, 52, 24), 28, 340)
    return im


def cell_bare_birch():
    im, d = new()

    def branch(x, y, a, l, w, depth):
        if depth == 0 or l < 6: return
        ex, ey = x + math.sin(a) * l, y - math.cos(a) * l
        c = (232, 230, 222) if depth > 5 else mix((88, 76, 70), (122, 106, 96), rnd.random())
        d.line([(x, y), (ex, ey)], fill=c + (255,), width=max(1, int(w)))
        for k in range(2 if depth < 6 else 3):
            branch(ex, ey, a + rnd.uniform(-0.6, 0.6) + (0.25 if k else -0.25), l * rnd.uniform(0.62, 0.8), w * 0.68, depth - 1)
        # birch twigs hang: a few fine drooping ones
        if depth < 4:
            for k in range(3):
                dx = rnd.uniform(-1, 1) * l * 0.4
                d.line([(ex, ey), (ex + dx, ey + l * rnd.uniform(0.3, 0.8))], fill=(100, 86, 80, 200), width=1)
    branch(C * 0.5, C * 0.99, 0.0, C * 0.3, 18, 8)
    return im


def cell_juniper():
    im, d = new()
    cx = C * 0.5
    for k in range(7000):
        t = rnd.random()
        y = C * (0.04 + 0.94 * t)
        w = C * (0.04 + 0.2 * math.sin(min(1, t * 1.3) * math.pi * 0.5)) * (0.8 + 0.4 * rnd.random())
        x = cx + rnd.uniform(-w, w)
        a = rnd.uniform(-2.0, -1.1)
        l = rnd.uniform(10, 24)
        c = mix((34, 52, 40), (86, 106, 82), rnd.random() ** 1.5)
        d.line([(x, y), (x + math.cos(a) * l * rnd.choice((1, -1)), y + math.sin(a) * l)], fill=jit(c, 8) + (255,), width=3)
    return im


def cell_grass(flowers=False, reed=False):
    im, d = new()
    n = 260 if not reed else 120
    for k in range(n):
        x0 = C * 0.5 + rnd.gauss(0, C * 0.16)
        x0 = max(10, min(C - 10, x0))
        h = C * (rnd.uniform(0.35, 0.95) if not reed else rnd.uniform(0.6, 0.98))
        lean = rnd.uniform(-0.35, 0.35) * h
        pts = [(x0, C)]
        for j in range(1, 6):
            t = j / 5
            pts.append((x0 + lean * t * t, C - h * t))
        if reed:
            c = mix((120, 128, 70), (176, 166, 104), rnd.random())
        else:
            c = mix((58, 84, 30), (128, 148, 62), rnd.random() ** 0.8)
            if rnd.random() < 0.18: c = mix(c, (176, 162, 96), 0.6)     # dry stems
        d.line(pts, fill=jit(c, 8) + (255,), width=rnd.randint(3, 6))
    if flowers:
        for k in range(26):
            x = C * 0.5 + rnd.gauss(0, C * 0.16)
            y = C * rnd.uniform(0.15, 0.6)
            d.line([(x, y), (x + rnd.uniform(-8, 8), C)], fill=(70, 96, 40, 255), width=3)
            col = rnd.choice([(245, 242, 232), (240, 205, 40), (150, 90, 200), (230, 70, 90), (90, 120, 220), (245, 242, 232)])
            r = rnd.uniform(8, 14)
            d.ellipse([x - r, y - r, x + r, y + r], fill=jit(col, 6) + (255,))
            d.ellipse([x - r * 0.35, y - r * 0.35, x + r * 0.35, y + r * 0.35], fill=(230, 190, 40, 255))
    return im


def bleed(im):
    """Fill transparent pixels with nearby colour so mipmaps don't fringe dark."""
    a = np.asarray(im).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3:] / 255.0
    acc = rgb * al
    w = al.copy()
    out = rgb.copy()
    for r in (2, 4, 8, 16, 32, 64):
        acc_b = np.asarray(Image.fromarray(np.clip(acc, 0, 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(r))).astype(np.float32)
        w_b = np.asarray(Image.fromarray((w[..., 0] * 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(r))).astype(np.float32)[..., None] / 255.0
        fill = acc_b / np.maximum(w_b, 1e-3)
        m = (w[..., 0] < 0.01) & (w_b[..., 0] > 0.002)
        out[m] = fill[m]
        w = np.maximum(w, (w_b > 0.002).astype(np.float32))
        acc = out * w
    res = np.concatenate([out, a[..., 3:]], axis=-1)
    return Image.fromarray(np.clip(res, 0, 255).astype(np.uint8), "RGBA")


def bark():
    W, H = 128, 512
    cols = []
    rr = np.random.default_rng(3)
    # spruce: grey-brown, fine scales
    for kind in range(4):
        im = Image.new("RGB", (W * SS, H * SS))
        d = ImageDraw.Draw(im)
        base = [(92, 78, 66), (120, 84, 60), (226, 224, 216), (84, 72, 60)][kind]
        d.rectangle([0, 0, W * SS, H * SS], fill=base)
        if kind == 0:
            for k in range(3000):
                x, y = rnd.uniform(0, W * SS), rnd.uniform(0, H * SS)
                r = rnd.uniform(2, 6)
                d.ellipse([x - r, y - r * 0.6, x + r, y + r * 0.6], fill=jit((80, 66, 56), 18))
        elif kind == 1:
            # pine: grey-brown plates low down, thin orange flakes higher up (top of the texture)
            for k in range(1400):
                x, y = rnd.uniform(0, W * SS), rnd.uniform(0, H * SS)
                t = y / (H * SS)          # 0 at the top
                c = mix((196, 118, 66), (96, 76, 62), min(1, t * 1.6))
                w, h = rnd.uniform(6, 20), rnd.uniform(10, 40) * (0.4 + t)
                d.rectangle([x, y, x + w, y + h], fill=jit(c, 14))
                d.line([(x, y + h), (x + w, y + h)], fill=(50, 40, 34), width=2)
        elif kind == 2:
            # birch: white, black horizontal lenticels, dark diamonds and rough black base
            for k in range(240):
                x, y = rnd.uniform(0, W * SS), rnd.uniform(0, H * SS)
                w = rnd.uniform(8, 40)
                d.line([(x, y), (x + w, y + rnd.uniform(-1, 1))], fill=jit((48, 44, 42), 10), width=rnd.randint(2, 5))
            for k in range(30):
                x, y = rnd.uniform(0, W * SS), rnd.uniform(0, H * SS)
                s = rnd.uniform(6, 16)
                d.polygon([(x, y - s), (x + s * 0.8, y), (x, y + s), (x - s * 0.8, y)], fill=(40, 36, 34))
            for k in range(500):
                x, y = rnd.uniform(0, W * SS), H * SS * rnd.uniform(0.86, 1.0) ** 0.5
                d.rectangle([x, y, x + rnd.uniform(4, 14), y + rnd.uniform(10, 30)], fill=jit((52, 46, 42), 10))
        else:
            for k in range(300):
                x = rnd.uniform(0, W * SS)
                d.line([(x, 0), (x + rnd.uniform(-20, 20), H * SS)], fill=jit((54, 46, 38), 10), width=rnd.randint(2, 6))
        n = rr.normal(0, 7, (H * SS, W * SS, 1))
        a = np.clip(np.asarray(im).astype(np.float32) + n, 0, 255).astype(np.uint8)
        cols.append(Image.fromarray(a).resize((W, H), Image.LANCZOS))
    out = Image.new("RGB", (W * 4, H))
    for k, c in enumerate(cols): out.paste(c, (k * W, 0))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    painters = [
        lambda: cell_frond(), cell_pine_tufts,
        lambda: cell_leaves((96, 132, 46), (158, 178, 78), (46, 74, 30), 26, 520, droop=0.5),
        lambda: cell_leaves((64, 96, 38), (116, 146, 64), (30, 52, 24), 40, 380),
        lambda: cell_spruce(), cell_pine, cell_birch, cell_broadleaf,
        lambda: cell_frond(True), lambda: cell_spruce(True), cell_bare_birch, cell_juniper,
        lambda: cell_leaves((52, 76, 40), (96, 116, 70), (26, 40, 24), 22, 600),
        lambda: cell_grass(), lambda: cell_grass(True), lambda: cell_grass(reed=True),
    ]
    atlas = Image.new("RGBA", (CELL * 4, CELL * 4), (0, 0, 0, 0))
    for i, p in enumerate(painters):
        im = p().resize((CELL, CELL), Image.LANCZOS)
        im = bleed(im)
        atlas.paste(im, ((i % 4) * CELL, (i // 4) * CELL))
        print("cell", i)
    atlas = bleed(atlas)
    atlas.save(os.path.join(OUT, "foliage.png"), optimize=True)
    bark().save(os.path.join(OUT, "bark.png"), optimize=True)
    print("written", OUT)


if __name__ == "__main__":
    main()

"""Paints the wild-flower atlas (assets/flora/flowers.png) for scripts/meadow.gd: three cards side
by side, each 256 x 512, drawn as alpha-cutout sprites (the way most games do small plants:
crossed quads with a cut-out texture rather than modelled petals).

  0  lupin      a clump of three tapering spikes of florets over palmate leaves
  1  cow parsley  tall stems with flat lacy umbels
  2  buttercup  a low clump of leaves and cup-shaped yellow flowers

Blooms are painted in near-white so the shader can tint them per clump (lupins come in
purple, pink and white); leaves and stems are green and keep their colour.
Run:  python3 tools/flowers/make_flowers.py
"""
import math, random
from PIL import Image, ImageDraw, ImageFilter

W, H = 256, 512
img = Image.new("RGBA", (W * 3, H), (0, 0, 0, 0))
rnd = random.Random(7)

def green(d=0):
    g = rnd.randint(-12, 12) + d
    return (58 + g, 92 + g, 40 + g // 2, 255)

def stem(dr, x0, y0, x1, y1, w, col):
    n = 12
    pts = []
    for k in range(n + 1):
        t = k / n
        bend = math.sin(t * math.pi) * (x1 - x0) * 0.15
        pts.append((x0 + (x1 - x0) * t + bend, y0 + (y1 - y0) * t))
    for a, b in zip(pts, pts[1:]):
        dr.line([a, b], fill=col, width=w)

def leaflet(dr, cx, cy, ang, ln, wd, col):
    # a narrow pointed leaflet
    ca, sa = math.cos(ang), math.sin(ang)
    pts = []
    for k in range(9):
        t = k / 8
        w = math.sin(t * math.pi) * wd
        pts.append((cx + ca * ln * t - sa * w, cy + sa * ln * t + ca * w))
    for k in range(8, -1, -1):
        t = k / 8
        w = math.sin(t * math.pi) * wd
        pts.append((cx + ca * ln * t + sa * w, cy + sa * ln * t - ca * w))
    dr.polygon(pts, fill=col)

# ---- 0: lupins
cell = Image.new("RGBA", (W, H), (0, 0, 0, 0))
dr = ImageDraw.Draw(cell)
for (bx, top, lean) in [(128, 40, 0), (78, 110, -10), (182, 95, 12)]:
    base = H - 6
    stem(dr, bx, base, bx + lean, top + 30, 5, green(-10))
    # palmate leaves low down: a fan of leaflets
    for lvl in range(2):
        ly = base - 90 - lvl * 55 - rnd.randint(0, 20)
        lx = bx + lean * (base - ly) / (base - top) * 0.5
        for j in range(8):
            a = math.pi + j / 7.0 * math.pi + rnd.uniform(-0.1, 0.1)
            leaflet(dr, lx, ly, a, rnd.randint(34, 46), 6, green(lvl * 8))
    # the spike: whorls of florets, larger at the bottom, buds (green-tipped) at the top
    spike_h = 200 if top < 60 else 170
    y = top + spike_h
    while y > top:
        t = (top + spike_h - y) / spike_h            # 0 at the bottom .. 1 at the tip
        r = 18 * (1.0 - t) + 5
        x = bx + lean * (base - y) / (base - top)
        for j in range(5):
            fx = x + (j - 2) * r * 0.42 + rnd.uniform(-2, 2)
            fy = y + rnd.uniform(-3, 3)
            shade = rnd.randint(200, 255)
            if t > 0.85:
                col = (110, 140, 90, 255)
            else:
                col = (shade, shade, shade, 255)
            # a little pea flower: a banner above, keel below (darker)
            dr.ellipse([fx - r * 0.32, fy - r * 0.35, fx + r * 0.32, fy + r * 0.2], fill=col)
            d = int(shade * 0.72)
            dr.ellipse([fx - r * 0.2, fy, fx + r * 0.2, fy + r * 0.3], fill=(d, d, d, 255) if t <= 0.85 else col)
        y -= 7
cell = cell.filter(ImageFilter.SMOOTH)
img.paste(cell, (0, 0))

# ---- 1: cow parsley
cell = Image.new("RGBA", (W, H), (0, 0, 0, 0))
dr = ImageDraw.Draw(cell)
for (bx, top, lean) in [(120, 50, 10), (60, 130, -14), (195, 100, 8)]:
    base = H - 6
    stem(dr, bx, base, bx + lean, top + 12, 4, green(-4))
    # ferny leaves along the lower stem
    for lvl in range(3):
        ly = base - 60 - lvl * 70
        lx = bx + lean * (base - ly) / (base - top)
        side = 1 if lvl % 2 else -1
        for j in range(6):
            leaflet(dr, lx + side * j * 8, ly - j * 6, math.pi * (0.0 if side > 0 else 1.0) + side * -0.4, 26 - j * 2, 5, green(6))
    # the umbel: rays out to little clusters of tiny white flowers, slightly domed
    ux, uy = bx + lean, top + 12
    for j in range(13):
        a = math.pi + j / 12.0 * math.pi
        rx = ux + math.cos(a) * 46
        ry = uy + math.sin(a) * 14 + 10
        dr.line([(ux, uy + 16), (rx, ry)], fill=green(10), width=2)
        for q in range(14):
            fx = rx + rnd.uniform(-9, 9)
            fy = ry + rnd.uniform(-6, 3)
            s = rnd.randint(225, 255)
            dr.ellipse([fx - 2.6, fy - 2.6, fx + 2.6, fy + 2.6], fill=(s, s, s - 6, 255))
cell = cell.filter(ImageFilter.SMOOTH)
img.paste(cell, (W, 0))

# ---- 2: buttercups (only the lower half of the card is used: a short clump)
cell = Image.new("RGBA", (W, H), (0, 0, 0, 0))
dr = ImageDraw.Draw(cell)
for j in range(9):
    bx = 30 + j * 24 + rnd.randint(-6, 6)
    top = H - 200 - rnd.randint(0, 90)
    stem(dr, bx, H - 4, bx + rnd.randint(-14, 14), top, 3, green(-6))
    fx, fy = bx + rnd.randint(-14, 14), top
    for p in range(5):
        a = p / 5 * math.tau + rnd.uniform(-0.2, 0.2)
        px, py = fx + math.cos(a) * 9, fy + math.sin(a) * 6
        dr.ellipse([px - 7, py - 6, px + 7, py + 6], fill=(250, 250, 245, 255))
    dr.ellipse([fx - 4, fy - 4, fx + 4, fy + 4], fill=(200, 190, 140, 255))
for j in range(12):
    lx = rnd.randint(20, 236)
    ly = H - rnd.randint(10, 70)
    for k in range(3):
        leaflet(dr, lx, ly, -math.pi / 2 + (k - 1) * 0.7, 30, 9, green(4))
cell = cell.filter(ImageFilter.SMOOTH)
img.paste(cell, (2 * W, 0))

# hard alpha (cut-out) and bleed colour into the transparent pixels so mipmaps don't fringe black
px = img.load()
solid = img.copy()
for y in range(H):
    for x in range(W * 3):
        r, g, b, a = px[x, y]
        px[x, y] = (r, g, b, 255 if a > 100 else 0)
bleed = img.filter(ImageFilter.MaxFilter(9))
out = Image.new("RGBA", img.size)
op = out.load(); bp = bleed.load()
for y in range(H):
    for x in range(W * 3):
        r, g, b, a = px[x, y]
        if a == 0:
            br, bg, bb, _ = bp[x, y]
            op[x, y] = (br, bg, bb, 0) if (br or bg or bb) else (60, 90, 40, 0)
        else:
            op[x, y] = (r, g, b, a)
out.save("assets/flora/flowers.png")
print("wrote assets/flora/flowers.png", out.size)

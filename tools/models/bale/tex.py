"""Textures for the round bales: hay (twine-tied) and plastic-wrapped. 2048 drawn, 1024 saved.
Layout: top half (v 0..0.5) the side strip, fibres running round the bale (u = angle); bottom
half two discs, the ends, with the rolled-up spiral."""
import math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
S = 2048
r = random.Random(4)

def hay_colour(k=None):
    rr = r.random() if k is None else k
    base = [(176, 146, 66), (156, 132, 58), (192, 162, 84), (128, 120, 52), (166, 142, 76), (112, 104, 46), (204, 176, 104)]
    c = base[int(rr * len(base)) % len(base)]
    j = r.uniform(-14, 14)
    return tuple(int(max(0, min(255, v + j))) for v in c)

def hay():
    img = Image.new('RGB', (S, S), (150, 132, 72))
    hgt = Image.new('L', (S, S), 110)
    d = ImageDraw.Draw(img); dh = ImageDraw.Draw(hgt)
    # --- the side: long stalks running round, packed in layers
    for k in range(26000):
        x = r.uniform(-200, S); y = r.uniform(0, S / 2)
        L = r.uniform(60, 260); a = r.gauss(0, 0.12)
        w = r.choice([2, 2, 3, 3, 4])
        x2, y2 = x + math.cos(a) * L, y + math.sin(a) * L
        for dx in (0, S):     # wrap round the seam
            d.line((x - dx, y, x2 - dx, y2), fill=hay_colour(), width=w)
            dh.line((x - dx, y, x2 - dx, y2), fill=r.randint(120, 255), width=w)
    # twine: three bands round the bale (orange polypropylene), dipping into the hay
    for v in (0.13, 0.25, 0.37):
        y0 = v * S
        for x in range(0, S, 3):
            yy = y0 + math.sin(x / S * math.tau * 3 + v * 10) * 4
            d.ellipse((x - 4, yy - 4, x + 4, yy + 4), fill=(222, 120, 40))
            dh.ellipse((x - 5, yy - 5, x + 5, yy + 5), fill=255)
    # --- the ends: the spiral the baler rolls it into
    for cx in (S * 0.25, S * 0.75):
        cy = S * 0.75; R = S * 0.24
        d.ellipse((cx - R - 6, cy - R - 6, cx + R + 6, cy + R + 6), fill=(140, 124, 66))
        for k in range(30000):
            t = r.uniform(0, 1) ** 0.8
            rad = t * R
            # the spiral: layers 2.2% of the radius apart, rising with the angle
            th = r.uniform(0, math.tau)
            layer = round((rad / R - th / math.tau * 0.022) / 0.022)
            rad = (layer + th / math.tau) * 0.022 * R + r.gauss(0, 0.004 * R)
            if rad < 6 or rad > R: continue
            seg = r.uniform(10, 40) / max(rad, 30)
            p0 = (cx + math.cos(th) * rad, cy + math.sin(th) * rad)
            p1 = (cx + math.cos(th + seg) * rad, cy + math.sin(th + seg) * rad)
            w = r.choice([2, 3, 3, 4])
            d.line((p0, p1), fill=hay_colour(), width=w)
            dh.line((p0, p1), fill=r.randint(130, 255), width=w)
        # the gaps between the layers, darker
        for k in range(0, 40000):
            th = k / 40000 * math.tau * 46
            rad = th / math.tau * 0.022 * R
            if rad > R: break
            p = (cx + math.cos(th) * rad, cy + math.sin(th) * rad)
            d.point(p, fill=(104, 92, 50))
            dh.ellipse((p[0] - 1.5, p[1] - 1.5, p[0] + 1.5, p[1] + 1.5), fill=50)
        d.ellipse((cx - 22, cy - 22, cx + 22, cy + 22), fill=(92, 80, 42))
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    return img, hgt.filter(ImageFilter.GaussianBlur(1.2))

def wrapped():
    """Plastic film: white, wound on in overlapping diagonal bands, a little creased."""
    a = np.zeros((S, S), np.float32)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    # the side: overlapping bands at an angle (the wrapper winds it on as the bale turns)
    band = ((xx * 0.55 + yy) % 170.0) / 170.0
    edge = np.clip(1.0 - np.abs(band - 0.97) * 40, 0, 1)
    rng = np.random.default_rng(3)
    noise = np.array(Image.fromarray((rng.random((S // 16, S // 16)) * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC), np.float32) / 255
    crease = np.array(Image.fromarray((rng.random((S // 64, S // 4)) * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC), np.float32) / 255
    side = yy < S / 2
    h = np.where(side, 0.5 + edge * 0.35 + (crease - 0.5) * 0.25 + (noise - 0.5) * 0.1, 0.5 + (noise - 0.5) * 0.15)
    # the ends: the film gathered in towards the middle, folds radiating out
    for cx in (S * 0.25, S * 0.75):
        cy = S * 0.75
        ang = np.arctan2(yy - cy, xx - cx); rad = np.hypot(xx - cx, yy - cy)
        m = (rad < S * 0.25) & ~side
        folds = (np.sin(ang * 23 + rad * 0.01) * 0.5 + 0.5) ** 3 * np.clip(rad / (S * 0.25), 0, 1)
        h = np.where(m, 0.45 + folds * 0.3 + (noise - 0.5) * 0.12, h)
    col = np.stack([238 - (1 - h) * 40, 240 - (1 - h) * 38, 236 - (1 - h) * 36], -1)
    col += (noise[..., None] - 0.5) * 10
    img = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8))
    return img, Image.fromarray(np.clip(h * 255, 0, 255).astype(np.uint8))

def normal_map(hgt, strength):
    h = np.array(hgt, np.float32) / 255.0
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-gx, gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8))

for name, fn, st in [('hay', hay, 6.0), ('wrapped', wrapped, 3.0)]:
    img, hgt = fn()
    img.resize((1024, 1024), Image.LANCZOS).save(f'bale_{name}_albedo.png')
    normal_map(hgt, st).resize((1024, 1024), Image.LANCZOS).save(f'bale_{name}_normal.png')
    print(name, 'done')

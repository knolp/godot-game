import math, random, glob, os
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
random.seed(7)
K = 8.0                                   # metres per pixel
WX0, WZ0 = -3440.0, -2740.0               # the game map's corner
CX0, CZ0, CX1, CZ1 = -8300.0, -2740.0, 2840.0, 6100.0
W, H = int((CX1 - CX0) / K), int((CZ1 - CZ0) / K)
src = sorted(glob.glob('/root/.local/share/godot/app_userdata/Midtown on Foot/worldmap_*.png'), key=os.path.getmtime)[-1]
game = Image.open(src).convert('RGB').resize((785, 760), Image.LANCZOS)
sea = game.getpixel((5, 5))
deep = tuple(int(c * 0.92) for c in sea)
img = Image.new('RGB', (W, H), deep)
def P(x, z): return ((x - CX0) / K, (z - CZ0) / K)
# the existing world, its edges faded into the sea so it doesn't read as a box
gx, gy = P(WX0, WZ0)
mask = Image.new('L', game.size, 255)
md = ImageDraw.Draw(mask)
for k in range(24):
    md.rectangle((k, k, game.size[0] - 1 - k, game.size[1] - 1 - k), outline=int(255 * k / 24))
img.paste(game, (int(gx), int(gy)), mask)

def fractal(pts, seed=1, depth=5, rough=0.2):
    """A closed coast through control points, each segment broken up by midpoint displacement."""
    r = random.Random(seed)
    out = []
    m = len(pts)
    def sub(a, b, dpt):
        if dpt == 0: return [a]
        mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        L = math.dist(a, b)
        nx, nz = -(b[1] - a[1]) / max(L, 1e-6), (b[0] - a[0]) / max(L, 1e-6)
        off = r.uniform(-1, 1) * L * rough
        mid = (mx + nx * off, mz + nz * off)
        return sub(a, mid, dpt - 1) + sub(mid, b, dpt - 1)
    for i in range(m):
        out += sub(pts[i], pts[(i + 1) % m], depth)
    return out

def blob(pts, jit=0.06, n=6, seed=1):
    """A closed, wiggly coast through control points (Catmull-Rom, with noise)."""
    r = random.Random(seed)
    out = []
    m = len(pts)
    for i in range(m):
        p0, p1, p2, p3 = pts[(i - 1) % m], pts[i], pts[(i + 1) % m], pts[(i + 2) % m]
        seg = math.dist(p1, p2)
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            x = 0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            z = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            a = r.uniform(0, 2 * math.pi)
            j = seg * jit * r.uniform(0, 1)
            out.append((x + math.cos(a) * j, z + math.sin(a) * j))
    return out

# ---- the land (x east, z south, metres) ----
land = {}
land['Jylland'] = [(-5500, 250), (-5750, 600), (-5650, 900), (-5560, 1150), (-5700, 1350), (-5500, 1600), (-5350, 1780), (-5050, 1850),
                   (-5100, 2050), (-5350, 2100), (-5450, 2300), (-5400, 2500), (-5520, 2700), (-5480, 2900), (-5560, 3100), (-5500, 3400),
                   (-5560, 3800), (-5480, 4300), (-5560, 4800), (-5500, 5300), (-5550, 6100), (-6300, 6100), (-7150, 6100), (-7100, 5400),
                   (-7180, 4800), (-7120, 4200), (-7230, 3600), (-7100, 3000), (-7150, 2400), (-7080, 1800), (-7020, 1300), (-6850, 900),
                   (-6500, 750), (-6100, 560), (-5750, 380)]
land['Fyn'] = [(-5260, 2560), (-4800, 2440), (-4330, 2620), (-4280, 3000), (-4400, 3420), (-4800, 3560), (-5220, 3400), (-5320, 2980)]
land['Langeland'] = [(-4230, 3480), (-4120, 3520), (-4060, 4050), (-4160, 4100)]
land['Ærø'] = [(-4900, 3780), (-4550, 3720), (-4520, 3830), (-4870, 3900)]
land['Sjælland'] = [(-4150, 1780), (-3950, 1830), (-3650, 1900), (-3200, 1720), (-2650, 1780), (-2250, 1700), (-1960, 1880), (-1930, 2300),
                    (-2000, 2700), (-1950, 3050), (-2050, 3250), (-1980, 3400), (-2350, 3500), (-2900, 3600), (-3350, 3550), (-3700, 3250),
                    (-3780, 2800), (-3640, 2350), (-3500, 2200), (-3800, 2050)]
land['Møn'] = [(-2500, 3720), (-2150, 3660), (-1980, 3740), (-2050, 3900), (-2450, 3880)]
land['Falster'] = [(-2780, 3820), (-2580, 3800), (-2520, 4150), (-2650, 4400), (-2780, 4250)]
land['Lolland'] = [(-3950, 3950), (-3400, 3850), (-2870, 3900), (-2850, 4250), (-3250, 4450), (-3800, 4380), (-4000, 4200)]
land['Amager'] = [(-1960, 2900), (-1810, 2890), (-1790, 3080), (-1960, 3100)]
land['Bornholm'] = [(500, 4100), (900, 3960), (1200, 4150), (1180, 4550), (900, 4750), (520, 4600), (420, 4350)]
land['Anholt'] = [(-4000, 1150), (-3800, 1120), (-3820, 1200), (-3980, 1230)]
land['Rømø'] = [(-7350, 4550), (-7230, 4520), (-7230, 4950), (-7340, 4980)]
land['Fanø'] = [(-7330, 3800), (-7220, 3780), (-7230, 4150), (-7340, 4170)]
fills = {}
landmask = Image.new('L', (W, H), 0)
lm = ImageDraw.Draw(landmask)
for i, (name, pts) in enumerate(land.items()):
    pp = [P(x, z) for x, z in fractal(pts, i + 3, 5 if len(pts) > 8 else 4, 0.16)]
    fills[name] = pp
    lm.polygon(pp, fill=255)
# fjords cut in: Limfjorden across north Jutland, Isefjord/Roskilde fjord into Zealand, Vejle fjord
cut = ImageDraw.Draw(landmask)
def channel(pts, w):
    pp = [P(x, z) for x, z in pts]
    cut.line(pp, fill=0, width=int(w / K), joint='curve')
channel([(-7150, 1350), (-6700, 1250), (-6350, 1400), (-6000, 1250), (-5700, 1300), (-5420, 1180)], 90)
channel([(-6500, 1420), (-6300, 1600), (-6150, 1500)], 150)
channel([(-2900, 1760), (-2850, 2050), (-2950, 2300), (-2900, 2450)], 110)
channel([(-2700, 1780), (-2680, 2000), (-2600, 2250)], 70)
channel([(-5450, 3000), (-5800, 3050), (-6000, 3000)], 70)
channel([(-5480, 2550), (-5750, 2500)], 60)

# farmland patchwork, everywhere on the new land
fields = Image.new('RGB', (W, H), (0, 0, 0))
fd = ImageDraw.Draw(fields)
pal = [(150, 178, 90), (170, 190, 100), (196, 186, 96), (120, 160, 80), (182, 200, 120), (210, 196, 110), (134, 170, 96), (100, 140, 70)]
for gz in range(0, H, 9):
    for gxx in range(0, W, 11):
        if landmask.getpixel((min(gxx + 5, W - 1), min(gz + 4, H - 1))) == 0: continue
        r = random.Random(gxx * 7919 + gz)
        a = r.uniform(-0.4, 0.4)
        cx, cy = gxx + 5.5, gz + 4.5
        hw, hh = r.uniform(4.5, 7), r.uniform(3.5, 6)
        pts = [(cx + math.cos(a) * dx - math.sin(a) * dy, cy + math.sin(a) * dx + math.cos(a) * dy) for dx, dy in [(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)]]
        fd.polygon(pts, fill=r.choice(pal))
# beech woods here and there (Rold Skov, Silkeborg's lakes country, north Zealand)
for wx, wz, rr in [(-6100, 1900, 260), (-5900, 2550, 330), (-3000, 2200, 260), (-2350, 2050, 220), (-4700, 2800, 160), (-6600, 3300, 200), (900, 4350, 200)]:
    for k in range(60):
        r = random.Random(k + int(wx))
        a = r.uniform(0, 6.28); d = rr * math.sqrt(r.random())
        x, y = P(wx + math.cos(a) * d, wz + math.sin(a) * d)
        fd.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(70, 112, 58))
landc = Image.composite(fields, img, landmask)
img = landc
d = ImageDraw.Draw(img)

# shallow water round every coast, then the ink coastline
glow = landmask.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(6))
shallow = Image.new('RGB', (W, H), (64, 120, 150))
img = Image.composite(img, Image.composite(shallow, img, glow.point(lambda v: int(v * 0.55))), landmask)
edge = landmask.filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v > 40 else 0)
img.paste((28, 30, 34), mask=edge)
d = ImageDraw.Draw(img)

# the sandy coasts: the whole North Sea side of Jutland, Skagen's spit, north Zealand's beaches,
# Rømø and Fanø, Bornholm's Dueodde, Møn's white cliffs
def sand(pts, w, col=(236, 220, 160)):
    d.line([P(x, z) for x, z in pts], fill=col, width=w, joint='curve')
# the North Sea coast of Jutland: the land's westernmost edge, row by row, gone to sand and dunes
for yy in range(int(P(0, 300)[1]), int(P(0, 5500)[1])):
    lo, hi = int(P(-7500, 0)[0]), int(P(-6000, 0)[0])
    for xx in range(lo, hi):
        if landmask.getpixel((xx, yy)) == 255:
            d.line([(xx, yy), (xx + 4, yy)], fill=(236, 220, 160))
            break
# and Zealand's north coast, column by column
for xx in range(int(P(-3700, 0)[0]), int(P(-2000, 0)[0])):
    for yy in range(int(P(0, 1500)[1]), int(P(0, 2100)[1])):
        if landmask.getpixel((xx, yy)) == 255:
            d.line([(xx, yy), (xx, yy + 3)], fill=(236, 220, 160))
            break
sand([(-5750, 380), (-5560, 230), (-5470, 150)], 9)
sand([(-7340, 4560), (-7340, 4970)], 6)
sand([(-7330, 3810), (-7330, 4160)], 6)
sand([(950, 4740), (1150, 4560)], 6)
sand([(-1990, 3700), (-1970, 3780), (-2000, 3880)], 6, (250, 250, 245))
# dunes: stippled, behind the west coast and at Råbjerg Mile
for k in range(900):
    r = random.Random(k)
    z = r.uniform(600, 5200); x = -7100 + (z - 600) * 0.0 + r.uniform(0, 220) - 40 * math.sin(z / 400)
    if z < 1300: x = -6900 + (1300 - z) * 1.1 + r.uniform(-60, 120)
    px, py = P(x, z)
    if landmask.getpixel((int(px), int(py))) == 0: continue
    d.point((px, py), fill=(222, 205, 140))
for k in range(250):
    r = random.Random(k + 999)
    x, z = -5800 + r.uniform(-140, 140), 560 + r.uniform(-80, 80)
    d.point(P(x, z), fill=(230, 214, 150))
# the Wadden Sea's mudflats off the south-west, grey-brown at low tide
for k in range(1600):
    r = random.Random(k + 31)
    x, z = -7250 + r.uniform(-250, 130), r.uniform(3700, 6000)
    px, py = P(x, z)
    if landmask.getpixel((int(px), int(py))) == 255: continue
    d.point((px, py), fill=(120, 130, 120))

# the towns
font = ImageFont.load_default()
try:
    font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 13)
    small = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 11)
    big = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf', 30)
    mid = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSerif-Italic.ttf', 15)
except Exception:
    small = big = mid = font
def town(x, z, r, name, dx=8, dy=-6, f=None):
    cx, cy = P(x, z)
    rr = r / K
    d.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=(168, 160, 158), outline=(60, 50, 50), width=2)
    for k in range(int(rr * rr * 0.6)):
        rk = random.Random(k + int(x))
        a = rk.uniform(0, 6.28); dd = rr * 0.85 * math.sqrt(rk.random())
        qx, qy = cx + math.cos(a) * dd, cy + math.sin(a) * dd
        d.rectangle((qx - 1, qy - 1, qx + 1, qy + 1), fill=rk.choice([(196, 90, 70), (150, 80, 70), (120, 120, 125)]))
    label(cx + rr + dx, cy + dy, name, f or font)
def label(x, y, t, f, col=(25, 22, 20)):
    for ox, oy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        d.text((x + ox, y + oy), t, font=f, fill=(250, 246, 235))
    d.text((x, y), t, font=f, fill=col)

# roads first (the motorways: E20 across the islands, E45 up Jutland, E47 to Lolland)
def road(pts, col=(200, 70, 50), w=3):
    d.line([P(x, z) for x, z in pts], fill=col, width=w, joint='curve')
road([(-1810, 3000), (-2300, 2900), (-3000, 2950), (-3720, 2920)])
road([(-4300, 2940), (-4800, 3000), (-5260, 2950)])
road([(-5530, 2900), (-6000, 2950), (-6900, 3700)])
road([(-5800, 5500), (-5900, 4400), (-5800, 3300), (-5750, 2300), (-5900, 1350), (-5700, 700)])
road([(-2300, 2900), (-2500, 3500), (-2650, 3900), (-2900, 4300), (-3250, 4440)])
# the bridges: Öresund (bridge, Peberholm, tunnel), the Great Belt (with Sprogø), the Little Belt
def bridge(a, b, label_t=None, off=(0, 0)):
    pa, pb = P(*a), P(*b)
    d.line([pa, pb], fill=(30, 30, 34), width=7)
    d.line([pa, pb], fill=(236, 236, 240), width=3)
    if label_t: label((pa[0] + pb[0]) / 2 + off[0], (pa[1] + pb[1]) / 2 + off[1], label_t, small)
bridge((-1420, 3010), (-1700, 3030), 'Öresundsbron', (-30, -26))
pebx, pebz = P(-1720, 3035)
d.ellipse((pebx - 4, pebz - 2, pebx + 4, pebz + 2), fill=(214, 200, 150), outline=(30, 30, 34))
d.line([P(-1725, 3035), P(-1800, 3020)], fill=(30, 30, 34), width=2)
bridge((-3700, 2920), (-4310, 2940), 'Storebæltsbroen', (-55, 12))
sx, sz = P(-4010, 2930)
d.ellipse((sx - 5, sz - 4, sx + 5, sz + 4), fill=(150, 178, 90), outline=(30, 30, 34))
bridge((-5265, 2950), (-5540, 2900), 'Lillebælt', (-40, 10))
# ferries (dashed): Helsingør–Helsingborg, Ystad–Rønne
def ferry(a, b, t=None):
    pa, pb = P(*a), P(*b)
    n = int(math.dist(pa, pb) / 8)
    for k in range(n):
        if k % 2: continue
        d.line([(pa[0] + (pb[0] - pa[0]) * k / n, pa[1] + (pb[1] - pa[1]) * k / n), (pa[0] + (pb[0] - pa[0]) * (k + 1) / n, pa[1] + (pb[1] - pa[1]) * (k + 1) / n)], fill=(250, 250, 250), width=2)
    if t: label((pa[0] + pb[0]) / 2 + 6, (pa[1] + pb[1]) / 2 - 16, t, small)
ferry((-1950, 1960), (-1490, 1960), 'färja · færge')
ferry((700, 4120), (300, 3000), 'færge till Bornholm')

town(-2020, 2950, 120, 'København', -150, -6)
town(-2000, 1960, 55, 'Helsingør · Kronborg', -150, -22)
town(-2800, 2450, 60, 'Roskilde', 8, -6)
town(-4800, 3000, 90, 'Odense')
town(-5560, 2200, 100, 'Aarhus', 10, -8)
town(-6000, 1300, 80, 'Aalborg', 8, 6)
town(-6950, 3700, 70, 'Esbjerg', 10, -6)
town(-6700, 4300, 40, 'Ribe', 8, -8)
town(-5640, 520, 40, 'Skagen', 10, -14)
town(700, 4180, 45, 'Rønne', 8, -8)

# the notes
def note(x, z, t, f=None, col=(40, 34, 30)):
    px, py = P(x, z)
    label(px, py, t, f or small, col)
note(-5440, 80, 'Grenen: where two seas meet')
note(-6000, 720, 'Råbjerg Mile · a migrating dune')
note(-8250, 2250, 'Vesterhavet:\nlong sandy beaches,\ndunes, lighthouses,\nsurf', small)
note(-6650, 1080, 'Limfjorden')
note(-8250, 4500, 'Rømø: a beach\nyou can drive on', small)
note(-8250, 5250, 'Vadehavet · mudflats', small)
note(-1940, 3830, 'Møns Klint ·\nwhite chalk cliffs', small)
note(-4100, 4150, 'Langeland', small)
note(-3680, 4550, 'Lolland · Falster', small)
note(-3500, 1500, 'Kattegat', mid, (230, 238, 245))
note(-1720, 2100, 'Øresund', mid, (230, 238, 245))
note(-4180, 2400, 'Storebælt', mid, (230, 238, 245))
note(-3200, 2650, 'SJÆLLAND', font)
note(-5000, 2750, 'FYN', font)
note(-6550, 2650, 'JYLLAND', font)
note(450, 4790, 'BORNHOLM · rocky,\nround churches, Hammershus', small)
note(-4100, 1260, 'Anholt', small)
note(-1450, 3150, 'Malmö side', small, (40, 34, 30))
# the way on to the continent, left open
for (a, b) in [((-6300, 5560), (-6300, 6080)), ((-3250, 4470), (-3250, 6080))]:
    pa, pb = P(*a), P(*b)
    for k in range(0, int(pb[1] - pa[1]), 10):
        d.line([(pa[0], pa[1] + k), (pa[0], pa[1] + k + 5)], fill=(250, 220, 90), width=3)
    d.polygon([(pb[0] - 8, pb[1] - 12), (pb[0] + 8, pb[1] - 12), (pb[0], pb[1] - 1)], fill=(250, 220, 90))
note(-7000, 5600, 'land border:\nto Germany & Europe (later)', small, (120, 60, 0))
note(-3200, 4700, 'Femern tunnel:\nto Germany (later)', small, (120, 60, 0))
d.line([P(-7400, 5550), P(-5450, 5550)], fill=(250, 220, 90), width=2)
# the title and a key
tx, ty = P(-1200, 5250)
label(tx, ty, 'DANMARK  ·  a sketch', big)
label(tx + 2, ty + 42, 'South-west of Skåne, over the Öresund bridge.', small)
label(tx + 2, ty + 58, 'Flat, farmed, sandy, islands everywhere.', small)
label(tx + 2, ty + 80, 'Red: motorways · white on black: bridges', small)
label(tx + 2, ty + 96, 'Dashed white: ferries · yellow: on to Europe, later', small)
img.save('/home/claude/work/dk/denmark_sketch_full.png')
img.resize((W * 3 // 4, H * 3 // 4), Image.LANCZOS).save('/home/claude/work/denmark_sketch.png')
# a closer crop of Denmark alone
x0, y0 = P(-8300, 0); x1, y1 = P(1500, 6100)
img.crop((int(x0), int(y0), int(x1), int(y1))).save('/home/claude/work/denmark_sketch_close.png')
print(W, H)

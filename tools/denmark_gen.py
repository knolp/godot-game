"""Denmark's land, made once here and baked into data/denmark.bin + data/denmark.json.

The game (scripts/denmark.gd) reads the grids straight in: the height of every 10 m grid point,
its ground colour, what kind of ground it is, and which part of Denmark it belongs to; and from the
JSON the hedgerows, the lakes and the named places. Run: python3 tools/denmark_gen.py

Coordinates are the game's: x east, z south, metres. Denmark lies south-west of Skåne, across the
Öresund (the Öresund bridge comes over from the end of Väg 9 at Västerhamn, (-1370, 2630)).
"""
import json, math, os, random, struct, sys
# set iteration order feeds the random draws: the same hash seed every run, the same Denmark
if os.environ.get('PYTHONHASHSEED') != '0':
    os.environ['PYTHONHASHSEED'] = '0'
    os.execv(sys.executable, [sys.executable] + sys.argv)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import numpy as np
from scipy import ndimage
from skimage.draw import polygon as fill_poly

X0, Z0, CS = -7700.0, 0.0, 10.0
NXC, NZC = 910, 630
W, H = NXC + 1, NZC + 1
xs = X0 + np.arange(W) * CS
zs = Z0 + np.arange(H) * CS
XX, ZZ = np.meshgrid(xs, zs)
SEA = -1.6

# ------------------------------------------------------------------ the shapes
def fractal(pts, seed, depth=5, rough=0.17):
    r = random.Random(seed)
    out = []
    def sub(a, b, d):
        if d == 0: return [a]
        mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        L = math.dist(a, b)
        nx, nz = -(b[1] - a[1]) / max(L, 1e-6), (b[0] - a[0]) / max(L, 1e-6)
        off = r.uniform(-1, 1) * L * rough
        m = (mx + nx * off, mz + nz * off)
        return sub(a, m, d - 1) + sub(m, b, d - 1)
    for i in range(len(pts)):
        out += sub(pts[i], pts[(i + 1) % len(pts)], depth)
    return out

# region ids: 1 Jylland, 2 Fyn, 3 Sjælland, 4 Lolland-Falster, 5 Møn, 6 Bornholm, 7 Amager,
# 8 small islands (Sydfynske Øhav, Anholt, Fanø, Rømø, Sprogø, Peberholm)
LAND = [
    (1, 'Jylland', [(-5500, 250), (-5750, 600), (-5650, 900), (-5560, 1150), (-5700, 1350), (-5500, 1600), (-5350, 1780), (-5050, 1850),
                    (-5100, 2050), (-5350, 2100), (-5450, 2300), (-5400, 2500), (-5520, 2700), (-5480, 2900), (-5560, 3100), (-5500, 3400),
                    (-5560, 3800), (-5480, 4300), (-5560, 4800), (-5500, 5300), (-5560, 6400), (-6300, 6400), (-7150, 6400), (-7100, 5400),
                    (-7180, 4800), (-7120, 4200), (-7230, 3600), (-7100, 3000), (-7150, 2400), (-7080, 1800), (-7020, 1300), (-6850, 900),
                    (-6500, 750), (-6100, 560), (-5750, 380)], 5),
    (2, 'Fyn', [(-5260, 2560), (-4800, 2440), (-4330, 2620), (-4280, 3000), (-4400, 3420), (-4800, 3560), (-5220, 3400), (-5320, 2980)], 4),
    (3, 'Sjælland', [(-4150, 1760), (-3950, 1830), (-3700, 1880), (-3400, 1750), (-3150, 1720), (-2800, 1700), (-2500, 1690), (-2250, 1690),
                     (-2190, 1780), (-2200, 2000), (-2185, 2200), (-2165, 2380), (-2165, 2600), (-2165, 2800), (-2200, 2950), (-2450, 3050),
                     (-2400, 3200), (-2260, 3290), (-2350, 3430), (-2700, 3480), (-3100, 3500), (-3500, 3450), (-3800, 3250), (-3820, 2900),
                     (-3700, 2600), (-3780, 2300), (-3600, 2150), (-3750, 2050), (-3950, 1950)], 5),
    (4, 'Lolland', [(-3950, 3950), (-3400, 3850), (-2950, 3900), (-2900, 4250), (-3250, 4450), (-3800, 4380), (-4000, 4200)], 4),
    (4, 'Falster', [(-2830, 3800), (-2600, 3780), (-2540, 4150), (-2660, 4400), (-2820, 4250)], 4),
    (5, 'Møn', [(-2520, 3680), (-2160, 3620), (-1990, 3700), (-2010, 3880), (-2450, 3880)], 4),
    (6, 'Bornholm', [(500, 4100), (900, 3960), (1200, 4150), (1180, 4550), (900, 4750), (520, 4600), (420, 4350)], 4),
    (7, 'Amager', [(-2110, 2470), (-1990, 2480), (-1900, 2580), (-1880, 2760), (-1920, 2930), (-2060, 2950), (-2115, 2870), (-2112, 2600)], 3),
    (8, 'Langeland', [(-4230, 3480), (-4120, 3520), (-4060, 4050), (-4160, 4100)], 3),
    (8, 'Ærø', [(-4900, 3780), (-4550, 3720), (-4520, 3830), (-4870, 3900)], 3),
    (8, 'Tåsinge', [(-4620, 3580), (-4470, 3570), (-4460, 3680), (-4600, 3700)], 3),
    (8, 'Anholt', [(-4000, 1150), (-3800, 1120), (-3820, 1200), (-3980, 1230)], 3),
    (8, 'Rømø', [(-7380, 4550), (-7260, 4520), (-7260, 4950), (-7370, 4980)], 3),
    (8, 'Fanø', [(-7360, 3800), (-7250, 3780), (-7260, 4150), (-7370, 4170)], 3),
    (8, 'Sprogø', [(-4120, 2880), (-4040, 2875), (-4035, 2925), (-4115, 2930)], 2),
    (8, 'Peberholm', [(-1800, 2628), (-1690, 2632), (-1690, 2652), (-1800, 2656)], 1),
]
for k, (cx, cz, r) in enumerate([(-4400, 3720, 45), (-4350, 3640, 30), (-4700, 3870, 35), (-4250, 3780, 25), (-4950, 3650, 30),
                                 (-4500, 3950, 40), (-5000, 3950, 25), (-4800, 4050, 30)]):
    LAND.append((8, 'holm%d' % k, [(cx + r * math.cos(a), cz + r * 0.7 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 7)[:-1]], 2))

land = np.zeros((H, W), bool)
region = np.zeros((H, W), np.uint8)
coasts = {}
for k, (rid, name, pts, depth) in enumerate(LAND):
    fp = fractal(pts, k + 3, depth, 0.16 if depth > 2 else 0.1)
    if name == 'Peberholm': fp = pts
    coasts[name] = fp
    rr, cc = fill_poly([(p[1] - Z0) / CS for p in fp], [(p[0] - X0) / CS for p in fp], (H, W))
    land[rr, cc] = True
    region[rr, cc] = rid
# keep Norway and Sweden's ground out (their own regions), whatever the shapes say
norway_rect = (XX > -3404) & (ZZ < 1400)
sweden_rect = (XX > -1665) & (ZZ < 3300)
land &= ~(norway_rect | sweden_rect) | (region == 8)
region[~land] = 0

# ------------------------------------------------------------------ water cut into the land
def polyline_dist(pts):
    """Distance (m) from every grid point to a polyline."""
    d = np.full((H, W), 1e9)
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        abx, abz = bx - ax, bz - az
        L2 = abx * abx + abz * abz
        t = np.clip(((XX - ax) * abx + (ZZ - az) * abz) / L2, 0, 1)
        dx = XX - (ax + abx * t); dz = ZZ - (az + abz * t)
        d = np.minimum(d, np.sqrt(dx * dx + dz * dz))
    return d

channels = [
    ('Limfjorden', [(-7150, 1350), (-6700, 1250), (-6350, 1400), (-6000, 1250), (-5700, 1300), (-5420, 1180)], 45),
    ('Limfjorden', [(-6500, 1420), (-6300, 1600), (-6150, 1500)], 75),
    ('Isefjord', [(-3300, 1690), (-3240, 1850), (-3330, 2000), (-3260, 2150), (-3320, 2280), (-3280, 2400)], 55),
    ('Roskilde Fjord', [(-2950, 1690), (-2920, 1850), (-2990, 2000), (-2930, 2150), (-2990, 2280), (-2965, 2335)], 34),
    ('Ringkøbing Fjord', [(-6960, 2880), (-6945, 3000), (-6950, 3150), (-6975, 3280)], 52),
    ('Hvide Sande', [(-7250, 3100), (-6960, 3100)], 9),
    ('Vejle Fjord', [(-5450, 2580), (-5750, 2560), (-5900, 2580)], 35),
    ('Horsens Fjord', [(-5450, 2420), (-5700, 2400)], 30),
    ('Mariager Fjord', [(-5420, 1620), (-5700, 1700), (-5850, 1690)], 25),
]
water_cut = np.zeros((H, W), bool)
for name, pts, w in channels:
    water_cut |= polyline_dist(pts) < w
land &= ~water_cut

# ------------------------------------------------------------------ Copenhagen, drawn exactly
# Inside the city's box the land and water are drawn by rule (straight quays, the harbour, the
# canals, the Lakes, Kastellet's moat) instead of the fractal coast.
CB = (-2720.0, 2260.0, -1860.0, 2980.0)
in_cb = (XX >= CB[0]) & (XX <= CB[2]) & (ZZ >= CB[1]) & (ZZ <= CB[3])
def cph_water_mask():
    w = np.zeros((H, W), bool)
    w |= (ZZ < 2470) & (XX > -2150 - np.maximum(0, 2330 - ZZ) * 0.4)  # the Sound north of Amager
    w &= ~((XX > -2150) & (XX < -2040) & (ZZ > 2290) & (ZZ < 2395))   # Nordhavn's pier
    w |= (XX > -2160) & (XX < -2112) & (ZZ >= 2440)                   # the inner harbour
    w |= (XX > -2160 - (ZZ - 2900) * 1.2) & (ZZ > 2900) & (XX < -2112)  # Sydhavn opening to Køge Bugt
    w |= (ZZ > 2958 + 12 * np.sin(XX / 45.0)) & (XX > -2112)          # Amager's south shore
    w |= (XX > -1885 + 6 * np.sin(ZZ / 70.0)) & (ZZ >= 2440)          # off Amager Strand
    w |= (np.abs(ZZ - 2560) <= 11) & (XX > -2262) & (XX < -2150)      # Nyhavn
    w |= (np.abs(XX + 2040) <= 10) & (ZZ > 2585) & (ZZ < 2755)        # Christianshavns Kanal
    w |= (np.abs(ZZ - 2750) <= 6) & (XX > -2112) & (XX < -2030)       # its mouth in the harbour
    # Slotsholmen's canals (one grid line wide) and Frederiksholms Kanal to the harbour
    w |= (np.abs(XX + 2350) <= 4) & (ZZ >= 2610) & (ZZ <= 2680)
    w |= (np.abs(XX + 2270) <= 4) & (ZZ >= 2610) & (ZZ <= 2680)
    w |= (np.abs(ZZ - 2610) <= 4) & (XX >= -2350) & (XX <= -2270)
    w |= (np.abs(ZZ - 2680) <= 4) & (XX >= -2350) & (XX <= -2150)
    # the Lakes, three long basins west of the old town
    for z0, z1 in [(2400, 2470), (2490, 2570), (2590, 2660)]:
        w |= (np.abs(XX + 2470) <= 20) & (ZZ >= z0) & (ZZ <= z1)
    # Kastellet's moat: a ring round a five-pointed star
    a = np.arctan2(ZZ - 2385, XX + 2225)
    rr = np.sqrt((XX + 2225) ** 2 + (ZZ - 2385) ** 2)
    star = 46 + 12 * np.cos(5 * a)
    w |= (rr > star) & (rr < star + 22)
    # Tivoli's lake
    w |= ((XX + 2455) ** 2 / 400 + (ZZ - 2765) ** 2 / 150) < 1
    return w
cw = cph_water_mask()
land = np.where(in_cb, ~cw, land)
region = np.where(in_cb & land, np.where(XX > -2140, 7, 3), region).astype(np.uint8)
region[~land] = 0

# Peberholm's road and the harbour: keep (they're land already)
inland = ndimage.distance_transform_edt(land) * CS      # m to the nearest sea, on land
offshore = ndimage.distance_transform_edt(~land) * CS   # m to the nearest land, at sea

# ------------------------------------------------------------------ noise
rng = np.random.default_rng(1234)
def vnoise(freq, seed):
    """Smooth value noise sampled on the grid (bilinear over a random lattice)."""
    r = np.random.default_rng(seed)
    gx = int((W * CS) * freq) + 3
    gz = int((H * CS) * freq) + 3
    lat = r.random((gz, gx))
    fx = (XX - X0) * freq; fz = (ZZ - Z0) * freq
    i = np.floor(fx).astype(int); j = np.floor(fz).astype(int)
    u = fx - i; v = fz - j
    u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v)
    a = lat[j, i]; b = lat[j, i + 1]; c = lat[j + 1, i]; d = lat[j + 1, i + 1]
    return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v
def fbm(freq, seed, oct=4):
    s = 0; amp = 1; tot = 0
    for o in range(oct):
        s = s + vnoise(freq * 2 ** o, seed + o) * amp
        tot += amp; amp *= 0.5
    return s / tot

n1 = fbm(0.0016, 10)
n2 = fbm(0.006, 20)
n3 = fbm(0.02, 30, 2)
nf = fbm(0.004, 40)
nh = fbm(0.0025, 50)

# where the open North Sea washes the land: sea cells west of Jutland and round Skagen's tip
north_sea = (~land) & ((XX < -7060) | ((ZZ < 640) & (XX < -5600)))
dist_ns = ndimage.distance_transform_edt(~north_sea) * CS
dune_w = 120 + 140 * n2
west_coast = land & (dist_ns < dune_w) & (region == 1)
skagen = land & (region == 1) & (ZZ < 900) & (XX > -6200)

# ------------------------------------------------------------------ heights
h = np.full((H, W), -10.0)
# the sea floor: shelving out from the shore, sand bars off the west coast
sea_d = np.clip(offshore, 0, 400)
h_sea = SEA - 0.4 - sea_d * 0.035 - np.clip(sea_d - 60, 0, None) * 0.012
bars = (np.sin(dist_ns / 38.0) * 0.5 + 0.5) * np.clip(1 - dist_ns / 220, 0, 1) * 1.4
h_sea = np.where(dist_ns < 220, h_sea + bars, h_sea)
h = np.where(land, h, np.maximum(h_sea, -10.5))
# the land: low near the sea, rolling inland (moraine hills), the lake district in mid-Jutland
base = 1.2 + np.clip(inland, 0, 600) * 0.022
roll = (n1 - 0.5) * 14 + (n2 - 0.5) * 6
hills = np.zeros_like(h)
for cx, cz, r, a in [(-6150, 2550, 450, 30), (-5900, 1900, 350, 14), (-4900, 3250, 260, 16), (-3000, 2600, 420, 12), (-2700, 2000, 300, 10),
                     (-6400, 3300, 500, 12), (-6000, 4400, 500, 8), (-3300, 2300, 300, 9)]:
    hills += a * np.exp(-((XX - cx) ** 2 + (ZZ - cz) ** 2) / (r * r))
hl = base + np.clip(roll, -3, None) * np.clip(inland / 120, 0, 1) + hills * np.clip(inland / 200, 0, 1)
# beaches: a gentle sandy slope from the waterline, wider on the open coasts
beach_w = np.where(west_coast | skagen, 45.0, np.where((region == 8) | (region == 2), 7.0, 12.0 + 10.0 * n3))
hl = np.where(inland < beach_w, 0.2 + inland / beach_w * 1.3, hl)
# dunes behind the west coast's beaches: ridges along the coast, higher near the sea
dune_zone = (west_coast | (skagen & (dist_ns < dune_w + 60))) & (inland >= beach_w) & (inland < dune_w + 40)
ridge = (np.abs(np.sin((inland + (n3 - 0.5) * 60) / 23.0)) ** 0.7) * (5 + 9 * n2) * np.clip(1 - (inland - 45) / 230, 0, 1)
hl = np.where(dune_zone, 2.0 + ridge + (n3 - 0.5) * 3, hl)
# Råbjerg Mile: one huge bare dune, wandering inland near Skagen
rm = np.exp(-((XX + 5850) ** 2 / (140 ** 2) + (ZZ - 640) ** 2 / (90 ** 2)))
hl = np.maximum(hl, 2.0 + 24 * rm)
# Rubjerg Knude: a sand cliff on the north-west coast with the lighthouse on top
rk = np.exp(-((XX + 6720) ** 2 / (160 ** 2) + (ZZ - 860) ** 2 / (120 ** 2))) * np.clip((inland - 8) / 30, 0, 1)
hl = np.maximum(hl, 3.0 + 22 * rk)
# chalk cliffs: Møns Klint (east coast of Møn) and Stevns Klint
cliff = np.zeros((H, W), bool)
mk = (region == 5) & (XX > -2160)
# Møns Klint: a strip of shingle at the foot, then the chalk face, broken by gullies, with the
# beech wood on top
gully = np.abs(np.sin(ZZ / 23.0 + n3 * 4.0))
top_mk = 26 + (n2 - 0.5) * 14 + gully * 6
face = np.clip((inland - 6.0) / 9.0, 0, 1) ** 0.7
hl = np.where(mk, np.maximum(hl, np.where(inland < 6, 0.3 + inland * 0.1, 0.9 + face * top_mk)), hl)
cliff |= mk & (inland >= 5) & (inland < 17)
sk = (region == 3) & (XX > -2420) & (ZZ > 3180) & (ZZ < 3330)
hl = np.where(sk, np.maximum(hl, np.where(inland < 8, inland * 2.0, 15)), hl)
cliff |= sk & (inland < 12)
# Bornholm: a granite block, cliffs along the north (Hammeren), rolling heath in the middle
bh = region == 6
hb = 6 + np.clip(inland, 0, 400) * 0.08 + (n1 - 0.5) * 12
northcl = bh & (ZZ < 4150)
hb = np.where(northcl & (inland < 12), inland * 2.4, np.where(northcl, np.maximum(hb, 26), hb))
hl = np.where(bh, np.where(inland < 10, np.minimum(hb, inland * 1.5 + 0.3), hb), hl)
granite = bh & ((inland < 18) | (n3 > 0.72))
# Copenhagen and the towns: low, level ground
import denmark_plan
from denmark_plan import TOWNS
towns = [(t[0], t[1], t[2], t[3], t[4]) for t in TOWNS]
townmask = np.zeros((H, W))
for name, cx, cz, r, _ in towns:
    t = np.clip(1 - np.sqrt((XX - cx) ** 2 + (ZZ - cz) ** 2) / r, 0, 1)
    townmask = np.maximum(townmask, t)
cph = in_cb.copy()
# each town on a level terrace at its own ground's height (a hill town stays up on its hill, a
# harbour town down by the water), eased out into the country over a wide ring so the streets and
# roads leaving it never climb a wall
hl0 = hl.copy()
for name, cx, cz, r, _ in towns:
    d = np.sqrt((XX - cx) ** 2 + (ZZ - cz) ** 2)
    inside = (d < r) & land
    if not inside.any(): continue
    level = max(float(np.percentile(hl0[inside], 40)), 2.6 + float(np.clip(inland[inside], 0, 60).mean()) * 0.01)
    u = np.clip((d - 0.7 * r) / (0.9 * r), 0, 1)
    wgt = 1 - u * u * (3 - 2 * u)
    hl = np.where(land & (wgt > 0), hl * (1 - wgt) + level * wgt, hl)
CPH_Y = denmark_plan.CPH_Y
hl = np.where(cph & land, CPH_Y, hl)
# the city's ground blends out into the country round it over 200 m
dcb = np.maximum(np.maximum(CB[0] - XX, XX - CB[2]), np.maximum(CB[1] - ZZ, ZZ - CB[3]))
blend = np.clip(1 - dcb / 200.0, 0, 1) * (dcb > 0)
hl = np.where(land & (blend > 0), hl * (1 - blend) + np.minimum(CPH_Y, hl) * blend * 0 + CPH_Y * blend, hl)
# the quays: Copenhagen's water stops at a wall, so the land right to the edge is street level
h = np.where(land, np.maximum(hl, 0.15), h)
# Copenhagen's waters: deep enough for boats, edges straight down
cph_water = (~land) & in_cb
h = np.where(cph_water, np.minimum(h, -5.0), h)
# the Lakes and Tivoli's lake are fresh water at the sea's level (it's a game), shallower
lakes_cph = cw & in_cb & (XX < -2400)
h = np.where(lakes_cph, -3.0, h)
# the coast was drawn on the 10 m grid: smooth the heights near it so the shore isn't a staircase
coast = (np.abs(np.where(land, inland, -offshore)) < 45) & ~in_cb & ~(cliff)
h_s = ndimage.gaussian_filter(h, 1.15)
h = np.where(coast, h_s, h)
h = h.astype(np.float32)

# ------------------------------------------------------------------ the ground's kind and colour
# kinds: 0 sea, 1 field, 2 pasture, 3 beech wood, 4 heath, 5 dune, 6 beach, 7 town, 8 chalk cliff,
#        9 park, 10 granite, 11 salt marsh, 12 conifer plantation
kind = np.zeros((H, W), np.uint8)
kind[land] = 1
past = land & (n2 > 0.62)
kind[past] = 2
wood = land & (nf > 0.64)
heath_zone = (region == 1) & (XX < -6300 + (n1 - 0.5) * 700) & (ZZ > 1400) & (ZZ < 5000)
kind[land & heath_zone & (nh > 0.55)] = 4
kind[land & heath_zone & (nf > 0.58)] = 12
kind[wood & ~heath_zone] = 3
kind[land & (region == 5) & (XX > -2250) & (inland > 10)] = 3     # Klinteskoven, the beech wood above the cliffs
kind[land & (region == 6) & (nf > 0.55)] = 3                       # Almindingen
kind[dune_zone] = 5
kind[land & (rm > 0.25)] = 5
kind[land & (inland < beach_w)] = 6
kind[land & skagen & (inland < 70)] = 6
kind[townmask > 0.35] = 7
kind[cph & land] = 13     # the city (its own colours, from the plan)
kind[cliff] = 8
kind[granite & land & (kind != 7)] = 10
wadden = land & (region == 1) & (XX < -6850) & (ZZ > 4300)
kind[wadden & (inland < 120)] = 11
kind[~land] = 0

# fields: rectangular parcels in strips, turned with the land; each its own crop
# each 600-900 m patch of farmland has its own field direction (no warping inside a patch)
bj = np.floor((ZZ + (n1 - 0.5) * 500) / 760.0); bi = np.floor((XX + (n2 - 0.5) * 500) / 840.0)
ang = ((np.sin(bi * 12.9898 + bj * 78.233) * 43758.5453) % 1.0 - 0.5) * 1.3
u = XX * np.cos(ang) + ZZ * np.sin(ang)
v = -XX * np.sin(ang) + ZZ * np.cos(ang)
row = np.floor(v / 95.0)
row_off = (np.sin(row * 12.9898) * 43758.5453) % 1.0
col_w = 70 + ((np.sin(row * 78.233) * 12345.678) % 1.0) * 130
coln = np.floor((u + row_off * 300) / col_w)
pid = (np.sin(row * 127.1 + coln * 311.7) * 43758.5453) % 1.0
crops = np.array([
    [212, 178, 92],    # ripe wheat
    [222, 196, 120],   # barley, paler
    [200, 160, 80],    # wheat, deeper gold
    [112, 152, 64],    # young green crop
    [96, 140, 60],     # grass ley
    [236, 214, 72],    # late rapeseed / mustard
    [150, 120, 84],    # stubble, ploughed
    [84, 126, 56],     # potatoes / beet, dark rows
    [206, 186, 106],   # oats
    [126, 160, 74],    # clover
], np.float32)
weights = np.array([0.2, 0.12, 0.12, 0.1, 0.12, 0.04, 0.06, 0.1, 0.08, 0.06])
cum = np.cumsum(weights) / weights.sum()
ci = np.searchsorted(cum, pid)
col = crops[np.clip(ci, 0, len(crops) - 1)].copy()
# tractor lines and wear: a slight banding within each field, a shade per field
col *= (0.93 + 0.1 * ((np.sin(row * 3.7 + coln * 1.3) * 999) % 1.0))[..., None]
col *= (0.96 + 0.06 * n3)[..., None]
# the field edges: a darker green verge
eu = np.abs(((u + row_off * 300) / col_w) % 1.0 - 0.5) * 2
ev = np.abs((v / 95.0) % 1.0 - 0.5) * 2
edge = (eu > 0.94) | (ev > 0.9)
col[edge] = [92, 120, 62]
pal = {
    2: ([96, 142, 58], [120, 160, 70]),
    3: ([46, 76, 38], [62, 92, 46]),
    4: ([112, 88, 92], [128, 110, 78]),
    5: ([188, 170, 118], [140, 148, 96]),
    6: ([200, 180, 132], [184, 164, 120]),
    7: ([118, 140, 88], [140, 146, 112]),
    8: ([236, 236, 228], [214, 214, 204]),
    9: ([86, 140, 60], [100, 150, 66]),
    10: ([128, 118, 110], [150, 140, 126]),
    11: ([110, 128, 84], [134, 140, 96]),
    12: ([40, 62, 40], [52, 74, 46]),
}
for k, (a, b) in pal.items():
    m = kind == k
    t = n3[m][:, None]
    col[m] = np.array(a, np.float32) * (1 - t) + np.array(b, np.float32) * t
# wet sand at the waterline, the dunes' marram grass greener inland
m6 = kind == 6
col[m6] = col[m6] * np.clip(0.8 + inland[m6] / 80, 0.8, 1.0)[:, None]
m5 = kind == 5
gr = np.clip((inland[m5] - 60) / 140, 0, 1)[:, None] * (0.5 + 0.5 * n3[m5][:, None])
col[m5] = col[m5] * (1 - gr) + np.array([132, 140, 92], np.float32) * gr
# the sea floor (seen through the water)
sea_col = np.array([112, 106, 86], np.float32)
col[~land] = sea_col
col = np.clip(col, 0, 255).astype(np.uint8)

# ------------------------------------------------------------------ the plan
import gzip
import denmark_plan
from PIL import Image, ImageDraw
sdf = np.where(land, inland, -offshore).astype(np.float32)

def edge_fn(x, z):
    """A point on the nearest field-row edge and the row's direction there (for hedgerows)."""
    i = int(round((x - X0) / CS)); j = int(round((z - Z0) / CS))
    a = float(ang[j, i])
    vv = -x * math.sin(a) + z * math.cos(a)
    dv = round(vv / 95.0) * 95.0 - vv
    return (x - math.sin(a) * dv, z + math.cos(a) * dv, math.cos(a), math.sin(a))

class EdgeAdapter:
    pass
P = denmark_plan.Plan(X0, Z0, CS, h, kind, sdf, land, region)
_orig_hedges = denmark_plan.hedgerows
def _hedges(P, fn):
    def d(x, z):
        e = edge_fn(x, z)
        return (e[2], e[3])
    return _orig_hedges(P, d)
denmark_plan.hedgerows = _hedges
denmark_plan.build(P, None, edge_fn)

# the plan drawn at 4 m: 1 building, 2 road, 3 park, 4 square, 5 courtyard, 6 beach
W4, H4 = int(NXC * CS / 4), int(NZC * CS / 4)
plan_img = Image.new('L', (W4, H4), 0)
dr = ImageDraw.Draw(plan_img)
def p4(x, z): return ((x - X0) / 4.0, (z - Z0) / 4.0)
PK = {'park': 3, 'square': 4, 'court': 5, 'beach': 6, 'quay': 4}
for k, nm, pts in P.parks:
    if len(pts) >= 3: dr.polygon([p4(*q) for q in pts], fill=PK.get(k, 3))
# the railway through Copenhagen runs through a paved yard
rp = [p4(q[0], q[1]) for q in P.rail['pts'] if CB[0] - 40 <= q[0] <= CB[2] and CB[1] <= q[1] <= CB[3]]
if len(rp) > 1: dr.line(rp, fill=4, width=int(36 / 4.0))
for r in P.roads:
    pts = [p4(q[0], q[1]) for q in r['p']]
    if r['k'] == 'track': continue
    dr.line(pts, fill=2, width=max(1, int(round(r['w'] * 2 / 4.0))))
for b in P.blds:
    k, cx, cz, ux, uz, L, D = b[:7]
    nx, nz = -uz, ux
    corners = [(cx + ux * L / 2 * sa + nx * D / 2 * sb, cz + uz * L / 2 * sa + nz * D / 2 * sb) for sa, sb in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
    dr.polygon([p4(*q) for q in corners], fill=1)
plan4 = np.array(plan_img, dtype=np.uint8)
# the city's ground colours from the plan (pavement, parks, squares, courtyards, the beach)
CITY_COL = {0: (168, 164, 156), 1: (150, 140, 128), 2: (120, 118, 116), 3: (96, 146, 64), 4: (186, 176, 160), 5: (104, 140, 72), 6: (226, 212, 168)}
mcity = kind == 13
jj, ii = np.nonzero(mcity)
pv = plan4[np.clip(((ZZ[jj, ii] - Z0) / 4).astype(int), 0, H4 - 1), np.clip(((XX[jj, ii] - X0) / 4).astype(int), 0, W4 - 1)]
lut = np.array([CITY_COL.get(k, CITY_COL[0]) for k in range(8)], np.uint8)
col[jj, ii] = lut[np.clip(pv, 0, 7)]
# towns: their squares and courtyards
mt = kind == 7
jj, ii = np.nonzero(mt)
pv = plan4[np.clip(((ZZ[jj, ii] - Z0) / 4).astype(int), 0, H4 - 1), np.clip(((XX[jj, ii] - X0) / 4).astype(int), 0, W4 - 1)]
sel = pv == 4
col[jj[sel], ii[sel]] = (176, 168, 152)

# ------------------------------------------------------------------ out
sdf_q = np.clip(np.round(sdf * 4), -32000, 32000).astype('<i2')
os.makedirs('data', exist_ok=True)
raw = h.astype('<f4').tobytes() + col.tobytes() + kind.tobytes() + region.tobytes() + sdf_q.tobytes()
with open('data/denmark.bin', 'wb') as f:
    f.write(gzip.compress(raw, 9))
with open('data/denmark_plan.bin', 'wb') as f:
    f.write(gzip.compress(plan4.tobytes(), 9))
meta = {
    'x0': X0, 'z0': Z0, 'cs': CS, 'nxc': NXC, 'nzc': NZC, 'raw': len(raw), 'plan_w': W4, 'plan_h': H4, 'cph_y': denmark_plan.CPH_Y,
    'regions': ['', 'Jylland', 'Fyn', 'Sjælland', 'Lolland-Falster', 'Møn', 'Bornholm', 'Amager', 'Småøerne'],
    'towns': [[t[0], t[1], t[2], t[3], t[4], t[5]] for t in denmark_plan.TOWNS],
    'roads': P.roads, 'buildings': P.blds, 'parks': P.parks, 'labels': P.labels, 'features': P.feats,
    'trees': P.trees, 'quays': P.quays, 'boats': P.boats, 'walks': P.walks, 'rail': P.rail,
}
with open('data/denmark.json', 'w') as f:
    json.dump(meta, f, ensure_ascii=False)
print('heights', h.min(), h.max(), 'land cells', int(land.sum()), 'bin', len(raw), 'json', os.path.getsize('data/denmark.json'))
img = col.copy()
sea = ~land
shade = np.clip((h - SEA) / 12 + 0.5, 0, 1)
img[sea] = (np.array([30, 70, 110]) * (0.6 + 0.4 * shade[sea][:, None])).astype(np.uint8)
PREVIEW = Image.fromarray(img).resize((W * 2, H * 2), Image.NEAREST)
def to_px(x, z): return ((x - X0) / CS * 2, (z - Z0) / CS * 2)
d = ImageDraw.Draw(PREVIEW)
for r in P.roads:
    pts = [to_px(q[0], q[1]) for q in r['p']]
    cc = {'main': (240, 240, 240), 'road': (200, 200, 200), 'street': (60, 60, 60), 'walk': (230, 200, 120), 'cycle': (220, 60, 60), 'track': (150, 120, 90)}[r['k']]
    d.line(pts, fill=cc, width=2 if r['k'] == 'main' else 1)
for b in P.blds:
    k, cx, cz, ux, uz, L, D = b[:7]
    px, pz = to_px(cx, cz)
    d.point((px, pz), fill=(200, 60, 40))
for f in P.feats:
    px, pz = to_px(f['x'], f['z'])
    cc = {'farm': (255, 255, 255), 'church': (255, 0, 255), 'turbine': (0, 255, 255), 'lighthouse': (255, 255, 0), 'windmill': (255, 128, 0)}.get(f['k'], (255, 0, 0))
    d.rectangle([px - 1, pz - 1, px + 1, pz + 1], fill=cc)
if os.environ.get('GRID'):
    for gx in range(-7500, 1500, 500):
        d.line([to_px(gx, 0), to_px(gx, 6300)], fill=(255, 255, 255) if gx % 1000 == 0 else (160, 160, 160), width=1)
        d.text(to_px(gx + 5, 5), str(gx), fill=(255, 255, 0))
    for gz in range(0, 6300, 500):
        d.line([to_px(-7700, gz), to_px(1400, gz)], fill=(255, 255, 255) if gz % 1000 == 0 else (160, 160, 160), width=1)
        d.text(to_px(-7695, gz + 3), str(gz), fill=(255, 255, 0))
    pass
PREVIEW.save('/tmp/dk_grid.png')

def detail_preview(rect, path, k=1.0):
    """A close plan of part of the land (k metres a pixel): water, parks, streets, buildings."""
    x0, z0, x1, z1 = rect
    w, hh = int((x1 - x0) / k), int((z1 - z0) / k)
    im = Image.new('RGB', (w, hh), (168, 164, 156))
    dd = ImageDraw.Draw(im)
    q = lambda x, z: ((x - x0) / k, (z - z0) / k)
    sub_i0 = int((x0 - X0) / CS); sub_j0 = int((z0 - Z0) / CS)
    for j in range(int((z1 - z0) / CS) + 1):
        for i in range(int((x1 - x0) / CS) + 1):
            jj, ii = sub_j0 + j, sub_i0 + i
            if 0 <= jj < H and 0 <= ii < W:
                c = tuple(int(v) for v in col[jj, ii]) if land[jj, ii] else (40, 80, 120)
                X = X0 + ii * CS; Z = Z0 + jj * CS
                dd.rectangle([q(X - 5, Z - 5), q(X + 5, Z + 5)], fill=c)
    for kk, nm, pts in P.parks:
        if len(pts) >= 3: dd.polygon([q(*p) for p in pts], fill={'park': (90, 150, 60), 'square': (200, 190, 170), 'court': (110, 150, 80), 'beach': (230, 215, 170)}.get(kk, (90, 150, 60)))
    for r in P.roads:
        cc = {'main': (90, 90, 95), 'street': (70, 70, 75), 'walk': (220, 200, 150), 'cycle': (180, 80, 70), 'track': (150, 120, 90)}[r['k']]
        dd.line([q(p[0], p[1]) for p in r['p']], fill=cc, width=max(1, int(r['w'] * 2 / k)))
    for qy in P.quays:
        dd.line([q(*p) for p in qy], fill=(30, 30, 30), width=1)
    for b in P.blds:
        kd_, cx, cz, ux, uz, L, D = b[:7]
        nx, nz = -uz, ux
        corners = [(cx + ux * L / 2 * sa + nx * D / 2 * sb, cz + uz * L / 2 * sa + nz * D / 2 * sb) for sa, sb in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
        wc = b[8]
        dd.polygon([q(*p) for p in corners], fill=((wc >> 16) & 255, (wc >> 8) & 255, wc & 255), outline=(40, 30, 30))
    for f in P.feats:
        px_, pz_ = q(f['x'], f['z'])
        dd.ellipse([px_ - 4, pz_ - 4, px_ + 4, pz_ + 4], fill=(255, 0, 255))
        dd.text((px_ + 5, pz_ - 5), f['k'], fill=(0, 0, 0))
    im.save(path)

if os.environ.get('DETAIL'):
    x0, z0, x1, z1, k = [float(v) for v in os.environ['DETAIL'].split(',')]
    detail_preview((x0, z0, x1, z1), '/tmp/dk_detail.png', k)

"""Iceland's land, made once here and baked into data/iceland.bin + data/iceland.json.

The game (scripts/iceland.gd) reads the grids straight in, as Denmark's: the height of every 10 m
grid point, its ground colour, its kind of ground, which part of Iceland it is in, and the distance
to the sea; and from the JSON the roads, rivers, towns, farms and sights (tools/iceland_plan.py).
Run: python3 tools/iceland_gen.py   (PREVIEW=1 writes /tmp/is_preview.png)

Iceland lies north-west of Norway and Skagen, across open sea. It's laid out from real longitudes
and latitudes (G(lon, lat) below), squeezed to about 5 x 3.2 km.
"""
import json, math, os, random, sys
if os.environ.get('PYTHONHASHSEED') != '0':
    os.environ['PYTHONHASHSEED'] = '0'
    os.execv(sys.executable, [sys.executable] + sys.argv)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import numpy as np
from scipy import ndimage
from skimage.draw import polygon as fill_poly

X0, Z0, CS = -8900.0, -5150.0, 10.0
NXC, NZC = 520, 340
W, H = NXC + 1, NZC + 1
xs = X0 + np.arange(W) * CS
zs = Z0 + np.arange(H) * CS
XX, ZZ = np.meshgrid(xs, zs)
SEA = -1.6

# real longitude/latitude to the game's x, z
LON0, LON1, GX0, GX1 = -24.6, -13.4, -8800.0, -3800.0
LAT0, LAT1, GZ0, GZ1 = 66.6, 63.3, -5050.0, -1850.0
def G(lon, lat):
    return (GX0 + (lon - LON0) / (LON1 - LON0) * (GX1 - GX0), GZ0 + (lat - LAT0) / (LAT1 - LAT0) * (GZ1 - GZ0))
MX = (GX1 - GX0) / (LON1 - LON0)          # metres a degree of longitude (~446)
MZ = (GZ1 - GZ0) / (LAT1 - LAT0)          # metres a degree of latitude (~970)
LON = LON0 + (XX - GX0) / MX
LAT = LAT0 + (ZZ - GZ0) / MZ

def fractal(pts, seed, depth=4, rough=0.15):
    r = random.Random(seed)
    out = []
    def sub(a, b, d):
        if d == 0: return [a]
        L = math.dist(a, b)
        nx, nz = -(b[1] - a[1]) / max(L, 1e-6), (b[0] - a[0]) / max(L, 1e-6)
        off = r.uniform(-1, 1) * L * rough
        m = ((a[0] + b[0]) / 2 + nx * off, (a[1] + b[1]) / 2 + nz * off)
        return sub(a, m, d - 1) + sub(m, b, d - 1)
    for i in range(len(pts)):
        out += sub(pts[i], pts[(i + 1) % len(pts)], depth)
    return out

def polyline_dist(pts):
    d = np.full((H, W), 1e9)
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        abx, abz = bx - ax, bz - az
        L2 = abx * abx + abz * abz
        t = np.clip(((XX - ax) * abx + (ZZ - az) * abz) / max(L2, 1e-6), 0, 1)
        dx = XX - (ax + abx * t); dz = ZZ - (az + abz * t)
        d = np.minimum(d, np.sqrt(dx * dx + dz * dz))
    return d

def ell(lon, lat, rx_deg, ry_deg):
    """0 at the edge of an ellipse given in degrees, 1 at its middle (negative outside)."""
    return 1.0 - np.sqrt(((LON - lon) / rx_deg) ** 2 + ((LAT - lat) / ry_deg) ** 2)

# ------------------------------------------------------------------ the island
COAST = [(-22.7, 63.8), (-22.68, 63.95), (-22.4, 64.02), (-22.05, 64.05), (-21.95, 64.15), (-22.1, 64.3), (-21.8, 64.45), (-22.0, 64.6),
         (-22.6, 64.7), (-23.0, 64.75), (-23.6, 64.75), (-24.05, 64.85), (-23.6, 64.95), (-23.2, 64.97), (-22.8, 65.05), (-22.3, 65.1),
         (-22.1, 65.25), (-22.6, 65.45), (-23.5, 65.45), (-24.5, 65.5), (-24.3, 65.65), (-24.1, 65.8), (-23.6, 65.95), (-23.3, 66.05),
         (-23.1, 66.12), (-22.9, 66.3), (-22.4, 66.45), (-21.9, 66.25), (-21.5, 66.0), (-21.2, 65.75), (-20.9, 65.6), (-20.6, 65.75),
         (-20.35, 66.1), (-19.95, 65.95), (-19.6, 65.75), (-19.4, 66.05), (-18.9, 66.18), (-18.6, 66.05), (-18.35, 66.12), (-18.0, 66.1),
         (-17.7, 66.05), (-17.4, 66.1), (-17.1, 66.22), (-16.4, 66.55), (-15.6, 66.45), (-14.55, 66.38), (-15.0, 66.1), (-14.8, 65.75),
         (-14.4, 65.6), (-13.6, 65.45), (-13.55, 65.25), (-13.5, 65.1), (-13.6, 64.85), (-14.2, 64.7), (-14.5, 64.48), (-15.0, 64.32),
         (-15.2, 64.25), (-15.9, 64.1), (-16.2, 64.03), (-17.0, 63.85), (-17.7, 63.72), (-18.4, 63.55), (-19.0, 63.4), (-19.4, 63.48),
         (-20.2, 63.55), (-20.9, 63.8), (-21.4, 63.84), (-22.0, 63.83), (-22.4, 63.84)]
land = np.zeros((H, W), bool)
coast_pts = fractal([G(*c) for c in COAST], 11, 4, 0.13)
rr, cc = fill_poly([(p[1] - Z0) / CS for p in coast_pts], [(p[0] - X0) / CS for p in coast_pts], (H, W))
land[rr, cc] = True
islands = {'Heimaey': ((-20.27, 63.435), 0.12, 0.05), 'Grímsey': ((-18.0, 66.55), 0.05, 0.02), 'Viðey': ((-21.85, 64.17), 0.03, 0.01),
           'Flatey': ((-22.9, 65.37), 0.05, 0.012), 'Hrísey': ((-18.38, 66.0), 0.025, 0.02)}
for k, (nm, ((lo, la), rx, ry)) in enumerate(islands.items()):
    pts = [G(lo + math.cos(a) * rx, la + math.sin(a) * ry) for a in np.linspace(0, 2 * math.pi, 9)[:-1]]
    fp = fractal(pts, 40 + k, 3, 0.12)
    rr, cc = fill_poly([(p[1] - Z0) / CS for p in fp], [(p[0] - X0) / CS for p in fp], (H, W))
    land[rr, cc] = True

_rng0 = np.random.default_rng(5)
_lat0 = _rng0.random((H // 6 + 3, W // 6 + 3))
vnoise_pre = ndimage.zoom(_lat0, 6.0, order=1)[:H, :W]
# fjords and bays cut into it: (name, [(lon, lat)...], half width m)
FJORDS = [
    ('Hvalfjörður', [(-22.05, 64.37), (-21.75, 64.4), (-21.45, 64.39)], 22),
    ('Borgarfjörður', [(-22.1, 64.48), (-21.9, 64.53), (-21.75, 64.6)], 18),
    ('Hvammsfjörður', [(-22.4, 65.08), (-22.0, 65.1), (-21.8, 65.13)], 20),
    ('Arnarfjörður', [(-24.0, 65.75), (-23.6, 65.72), (-23.3, 65.68)], 22),
    ('Dýrafjörður', [(-23.85, 65.93), (-23.55, 65.88), (-23.4, 65.85)], 16),
    ('Önundarfjörður', [(-23.65, 66.05), (-23.45, 66.01)], 14),
    ('Ísafjarðardjúp', [(-23.25, 66.2), (-22.95, 66.08), (-22.7, 65.98), (-22.45, 65.9)], 34),
    ('Skutulsfjörður', [(-23.12, 66.13), (-23.15, 66.05)], 10),
    ('Hrútafjörður', [(-21.1, 65.75), (-21.12, 65.5), (-21.15, 65.25)], 16),
    ('Skagafjörður', [(-19.7, 66.12), (-19.6, 65.95), (-19.55, 65.8)], 34),
    ('Siglufjörður', [(-18.9, 66.2), (-18.92, 66.13)], 10),
    ('Eyjafjörður', [(-18.35, 66.15), (-18.25, 65.95), (-18.12, 65.8), (-18.08, 65.7)], 26),
    ('Skjálfandi', [(-17.5, 66.2), (-17.45, 66.08)], 40),
    ('Seyðisfjörður', [(-13.6, 65.28), (-13.85, 65.27), (-14.0, 65.26)], 12),
    ('Reyðarfjörður', [(-13.55, 65.03), (-13.85, 65.04), (-14.12, 65.04)], 16),
    ('Fáskrúðsfjörður', [(-13.6, 64.92), (-13.85, 64.93), (-14.0, 64.93)], 11),
    ('Berufjörður', [(-14.1, 64.72), (-14.3, 64.77), (-14.45, 64.82)], 14),
    ('Jökulsárlón', [(-16.18, 64.03), (-16.2, 64.06), (-16.28, 64.08)], 22),
]
def polyline_dist_t(pts):
    """Distance to a polyline and how far along it (0..1) the nearest point is."""
    d = np.full((H, W), 1e9); tt = np.zeros((H, W))
    Ls = [math.dist(a, b) for a, b in zip(pts, pts[1:])]
    tot = sum(Ls) or 1.0; acc = 0.0
    for (ax, az), (bx, bz), L in zip(pts, pts[1:], Ls):
        abx, abz = bx - ax, bz - az
        t = np.clip(((XX - ax) * abx + (ZZ - az) * abz) / max(L * L, 1e-6), 0, 1)
        dx = XX - (ax + abx * t); dz = ZZ - (az + abz * t)
        dd = np.sqrt(dx * dx + dz * dz)
        m = dd < d
        d = np.where(m, dd, d); tt = np.where(m, (acc + t * L) / tot, tt)
        acc += L
    return d, tt
def wavy(pts, seed, amp):
    """Densify a line every ~20 m and bend it sideways, the ends kept."""
    r = random.Random(seed); out = []
    for a, b in zip(pts, pts[1:]):
        n = max(1, int(math.dist(a, b) / 20))
        for k in range(n): out.append((a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n))
    out.append(pts[-1])
    res = []; o = 0.0; v = 0.0
    for k, (x, z) in enumerate(out):
        if 0 < k < len(out) - 1:
            dx, dz = out[k + 1][0] - out[k - 1][0], out[k + 1][1] - out[k - 1][1]
            L = math.hypot(dx, dz) or 1
            v = v * 0.8 + r.uniform(-1, 1) * amp * 0.35
            o = o * 0.9 + v
            res.append((x - dz / L * o, z + dx / L * o))
        else: res.append((x, z))
    return res
water_cut = np.zeros((H, W), bool)
for k, (nm, pts, w) in enumerate(FJORDS):
    line = wavy([G(*q) for q in pts], 70 + k, max(w * 0.5, 10.0))
    d, t = polyline_dist_t(line)
    ww = w * (1.15 - 0.75 * t ** 1.5) * (0.85 + 0.3 * vnoise_pre[:, :])
    water_cut |= d < ww
# Jökulsárlón: a wider lagoon behind the narrow mouth
water_cut |= ell(-16.24, 64.075, 0.06, 0.02) > 0
land &= ~water_cut

inland = ndimage.distance_transform_edt(land) * CS
offshore = ndimage.distance_transform_edt(~land) * CS

# ------------------------------------------------------------------ noise
def vnoise(freq, seed):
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
n1 = fbm(0.0018, 10)       # broad
n2 = fbm(0.006, 20)        # hills
n3 = fbm(0.025, 30, 2)     # fine
n4 = fbm(0.012, 40, 3)     # patches
ridge = 1.0 - np.abs(fbm(0.004, 50, 4) * 2 - 1)      # ridged: mountain crests

# ------------------------------------------------------------------ regions
# 1 Höfuðborgarsvæðið, 2 Suðurnes, 3 Vesturland, 4 Vestfirðir, 5 Norðurland vestra, 6 Norðurland
# eystra, 7 Austurland, 8 Suðurland, 9 Hálendið (the highlands), 10 the islands
region = np.zeros((H, W), np.uint8)
region[land] = 8
region[land & (LON < -21.2) & (LAT < 64.3)] = 2
region[land & (LON < -21.3) & (LAT >= 64.0) & (LAT < 64.3) & (LON > -22.05)] = 1
region[land & (LON < -21.0) & (LAT >= 64.3) & (LAT < 65.4)] = 3
region[land & (LAT >= 65.4) & (LON < -21.6) | land & (LAT >= 65.35) & (LON < -22.2)] = 4
region[land & (LAT >= 65.3) & (LON >= -21.6) & (LON < -18.7)] = 5
region[land & (LAT >= 65.3) & (LON >= -18.7) & (LON < -15.4)] = 6
region[land & (LON >= -15.4) & (LAT >= 64.5)] = 7
region[land & (LON >= -15.6) & (LAT < 64.5)] = 7
far_inland = land & (inland > 320) & (region != 4) & (region != 1) & (region != 2)
region[far_inland & (LAT > 64.2) & (LAT < 65.45)] = 9
for nm, ((lo, la), rx, ry) in islands.items():
    region[land & (ell(lo, la, rx * 1.4, ry * 1.4) > 0)] = 10
REGIONS = ['', 'Höfuðborgarsvæðið', 'Suðurnes', 'Vesturland', 'Vestfirðir', 'Norðurland vestra', 'Norðurland eystra', 'Austurland', 'Suðurland', 'Hálendið', 'Eyjarnar']

# ------------------------------------------------------------------ heights
h = np.full((H, W), -10.0)
sea_d = np.clip(offshore, 0, 500)
h_sea = SEA - 0.6 - sea_d * 0.04 - np.clip(sea_d - 80, 0, None) * 0.015
h = np.where(land, h, np.maximum(h_sea, -12.0))
# the land rises from the shore to the interior plateau; the coastal lowlands stay low
rise = np.clip((inland - 50.0) / 380.0, 0, 1) ** 1.5
plateau = 34 + (n1 - 0.5) * 30 + (n2 - 0.5) * 12
hl = 1.0 + np.minimum(inland, 300) * 0.025 + rise * plateau
# mountains: ridged crests over most of the island, strongest in the fjord regions
mtn_amp = 26.0 + 16.0 * np.clip(ndimage.gaussian_filter(((region >= 4) & (region <= 7)).astype(np.float64), 14), 0, 1)
hl += np.clip(ridge - 0.45, 0, None) * mtn_amp * np.clip((inland - 60) / 220.0, 0, 1) * (0.6 + 0.8 * n2)
# the fjord lands: flat-topped mountains standing straight up out of the fjords (a steep rise in
# the first 60-120 m inland, then the plateau's top)
fj_hard = ((region == 4) | (region == 7) | ((region == 6) & (LON < -17.9)) | ((region == 5) & (LON > -19.0))).astype(np.float64)
fjw = np.clip(ndimage.gaussian_filter(fj_hard, 14) * 1.6 - 0.3, 0, 1)      # soft, so no straight walls on the region lines
fj = fjw > 0
cliff_w = 70 + 50 * n2
fj_top = 48 + (n1 - 0.5) * 28 + np.clip(ridge - 0.5, 0, None) * 30
hl_fj = np.where(inland < cliff_w, 1.0 + (inland / cliff_w) ** 1.6 * fj_top, fj_top + (n2 - 0.5) * 10)
hl = np.where(land, hl * (1 - fjw) + hl_fj * fjw, hl)
# the lowlands: the south's farmland, the capital's coast, Borgarfjörður, the northern valleys,
# the black-sand coast, Fljótsdalur
low = np.zeros((H, W))
for lon, lat, rx, ry, top in [(-20.5, 63.95, 1.0, 0.2, 6), (-21.85, 64.12, 0.35, 0.12, 5), (-21.65, 64.58, 0.4, 0.14, 7),
                              (-19.5, 65.65, 0.3, 0.2, 7), (-18.1, 65.62, 0.15, 0.18, 6), (-14.65, 65.18, 0.25, 0.2, 9),
                              (-17.5, 63.85, 0.9, 0.11, 2.5), (-22.3, 63.95, 0.45, 0.1, 6), (-17.3, 66.0, 0.35, 0.1, 6),
                              (-20.8, 65.45, 0.3, 0.12, 7), (-15.3, 64.28, 0.35, 0.07, 3), (-22.7, 65.08, 0.35, 0.04, 5)]:
    t = np.clip(ell(lon, lat, rx, ry) * 2.0, 0, 1)
    flat = top + (n2 - 0.5) * 4 + inland * 0.004
    hl = hl * (1 - t) + np.minimum(hl, flat) * t
    low = np.maximum(low, t)
# the old sea cliff along the south coast (the waterfalls come over it): the land steps up
sc_line = [G(-20.15, 63.66), G(-19.95, 63.62), G(-19.6, 63.56), G(-19.35, 63.54), G(-19.1, 63.47)]
dsc = polyline_dist(sc_line)
north_of = ZZ < np.interp(XX, [p[0] for p in sc_line], [p[1] for p in sc_line], left=1e9, right=1e9)
hl = np.where(land & north_of & (dsc < 260), np.maximum(hl, 4 + 22 * np.clip(dsc / 18.0, 0, 1) * np.clip(1 - (dsc - 120) / 140, 0, 1) + 18 * np.clip((dsc - 18) / 200, 0, 1)), hl)
# volcanoes, ice caps and peaks: (lon, lat, rx, ry, height, shape)
def dome(lon, lat, rx, ry, top, power=0.5):
    e = np.clip(ell(lon, lat, rx, ry), 0, 1)
    s_ = np.clip(e / 0.45, 0, 1)
    return top * s_ * s_ * (3 - 2 * s_) * (0.55 + 0.45 * e)
ICE = [('Vatnajökull', -16.8, 64.42, 0.95, 0.24, 70), ('Langjökull', -20.1, 64.65, 0.33, 0.12, 52), ('Hofsjökull', -18.8, 64.8, 0.24, 0.1, 50),
       ('Mýrdalsjökull', -19.1, 63.66, 0.25, 0.08, 48), ('Eyjafjallajökull', -19.62, 63.63, 0.1, 0.035, 46), ('Snæfellsjökull', -23.78, 64.8, 0.07, 0.03, 58),
       ('Drangajökull', -22.25, 66.15, 0.2, 0.06, 30), ('Tungnafellsjökull', -18.6, 65.15, 0.12, 0.05, 22)]
icecap = np.zeros((H, W), bool)
for nm, lon, lat, rx, ry, top in ICE:
    e = ell(lon, lat, rx, ry)
    hl = hl + dome(lon, lat, rx * 1.15, ry * 1.15, top, 0.45)      # the ice lies on the land, a dome
    icecap |= (e + (n3 - 0.5) * 0.16 + (n2 - 0.5) * 0.3 > 0) & land
# glacier tongues down from Vatnajökull to the south coast (Breiðamerkurjökull to Jökulsárlón,
# Skaftafellsjökull, Fjallsjökull)
tongues = [[(-16.3, 64.2), (-16.25, 64.1), (-16.24, 64.085)], [(-16.85, 64.2), (-16.9, 64.07), (-16.92, 64.02)], [(-15.7, 64.3), (-15.6, 64.2)]]
for t in tongues:
    d = polyline_dist([G(*q) for q in t])
    icecap |= land & (d < 30 + 18 * n3)
# peaks and cones: Hekla (ridge), Herðubreið (table), Kirkjufell, Vestrahorn, Snæfell, Keilir, Eldfell,
# Askja's caldera rim, Fagradalsfjall's new crater
def cone(lon, lat, r_m, top, sharp=1.0):
    x, z = G(lon, lat)
    d = np.sqrt((XX - x) ** 2 + (ZZ - z) ** 2)
    return top * np.clip(1 - d / r_m, 0, 1) ** sharp
hl = np.maximum(hl, hl + cone(-19.67, 63.99, 60, 26, 1.2) + cone(-19.62, 64.0, 60, 22, 1.2) + cone(-19.72, 63.98, 55, 18, 1.2))
hx, hz = G(-16.35, 65.18)
dh_ = np.sqrt((XX - hx) ** 2 + (ZZ - hz) ** 2)
hl = np.where(dh_ < 75, np.maximum(hl, hl + 52 * np.clip((75 - dh_) / 22, 0, 1)), hl)          # Herðubreið: a table, sheer sides
hl = np.maximum(hl, cone(-23.31, 64.935, 48, 38, 1.4) + 1.0)                                       # Kirkjufell
for k, lo in enumerate([-15.02, -14.98, -14.94, -14.9]):
    hl = np.maximum(hl, cone(lo, 64.265, 38, 44 - k * 6, 1.6) + 2.0)                              # Vestrahorn's spikes
hl = np.maximum(hl, hl + cone(-15.2, 64.8, 80, 30, 1.0))                                           # Snæfell
hl = np.maximum(hl, cone(-22.0, 63.94, 40, 24, 1.3) + 3.0)                                         # Keilir
hl = np.maximum(hl, cone(-20.24, 63.435, 22, 14, 1.0) + 1.0)                                       # Eldfell
ax_, az_ = G(-16.75, 65.05)
da = np.sqrt((XX - ax_) ** 2 + (ZZ - az_) ** 2)
hl = np.where(da < 120, hl + 16 * np.exp(-((da - 85) / 22) ** 2) - 10 * np.clip(1 - da / 70, 0, 1), hl)   # Askja
fx_, fz_ = G(-22.25, 63.9)
dfg = np.sqrt((XX - fx_) ** 2 + (ZZ - fz_) ** 2)
hl = np.where(dfg < 40, hl + 9 * np.exp(-((dfg - 12) / 7) ** 2) - 3 * np.clip(1 - dfg / 9, 0, 1), hl)       # Fagradalsfjall's crater
# Látrabjarg and the west's sea cliffs: straight up from the sea
lx, lz = G(-24.45, 65.5)
dl = np.sqrt((XX - lx) ** 2 + (ZZ - lz) ** 2)
hl = np.where(land & (dl < 220), np.maximum(hl, np.where(inland < 6, inland * 4.5, 30 + (n2 - 0.5) * 6)), hl)
# Þingvellir: the rift, a sunken strip between two walls, running north-east from the lake
tv = [G(-21.18, 64.2), G(-21.1, 64.27), G(-21.0, 64.34)]
dtv = polyline_dist(tv)
hl = np.where(land & (dtv < 70), hl - 6.0 * np.clip((70 - dtv) / 6.0, 0, 1), hl)
# the beaches: dark sand or pebbles from the waterline
beach_w = np.where(low > 0.3, 14.0 + 10 * n3, 5.0)
hl = np.where(inland < beach_w, 0.25 + inland / beach_w * 1.4, hl)
h = np.where(land, np.maximum(hl, 0.2), h)

# ------------------------------------------------------------------ towns: level ground
import iceland_plan as plan
towns = plan.TOWNS
# a town stands on land: moved to the nearest point far enough in from the shore
plan.TOWN_XZ = {}
for t in towns:
    x, z = G(t[1], t[2])
    need = min(t[3] * 0.45, 45.0)
    best = None
    for dd in range(0, 300, 8):
        for a in np.linspace(0, math.tau, max(1, int(dd / 6)) + 1)[:-1] if dd else [0.0]:
            px, pz = x + math.cos(a) * dd, z + math.sin(a) * dd
            i = int(round((px - X0) / CS)); j = int(round((pz - Z0) / CS))
            if 0 <= i < W and 0 <= j < H and inland[j, i] >= need:
                best = (px, pz); break
        if best: break
    plan.TOWN_XZ[t[0]] = best or (x, z)
townmask = np.zeros((H, W))
for t in towns:
    x, z = plan.TOWN_XZ[t[0]]
    tt = np.clip(1.4 - np.sqrt((XX - x) ** 2 + (ZZ - z) ** 2) / t[3], 0, 1)
    townmask = np.maximum(townmask, tt)
# each town on its terrace: the land within its radius brought to one gently sloping level (the
# flat strip by the shore an Icelandic town stands on), easing back into the hills over 50 m; a
# town's streets are then drivable everywhere, and the hillside rises behind it
for t in towns:
    x, z = plan.TOWN_XZ[t[0]]
    r = t[3] * 1.05 + 10.0
    d = np.sqrt((XX - x) ** 2 + (ZZ - z) ** 2)
    near = land & (d < r + 50.0)
    if not near.any(): continue
    # its level: the lower ground of the town (a terrace cut into the slope, not built up on it)
    inside = land & (d < r)
    lvl = float(np.percentile(h[inside], 35)) if inside.any() else float(h[near].min())
    lvl = max(lvl, 2.2)
    # (a gentle fall towards the sea across it, so it isn't a table: 1 in 40)
    tilt = np.clip(inland, 0, r * 2) * 0.025
    target = lvl - min(lvl - 2.2, 1.5) + tilt - np.clip(inland, 0, r * 2).mean() * 0.0
    target = np.maximum(target, 1.6)
    wgt = np.clip(1.0 - (d - r) / 50.0, 0, 1)
    wgt = wgt * wgt * (3 - 2 * wgt)
    h = np.where(near, h * (1 - wgt) + np.minimum(target, h + 0.0 * wgt + (target - h) * 1.0) * wgt, h)

# ------------------------------------------------------------------ rivers: channels carved
RIVERS = plan.RIVERS
river_out = []
river_mask = np.zeros((H, W), bool)
def sample(x, z, arr):
    fx = (x - X0) / CS; fz = (z - Z0) / CS
    i = min(max(int(fx), 0), W - 2); j = min(max(int(fz), 0), H - 2)
    u, v = fx - i, fz - j
    return float((arr[j, i] * (1 - u) + arr[j, i + 1] * u) * (1 - v) + (arr[j + 1, i] * (1 - u) + arr[j + 1, i + 1] * u) * v)
for nm, pts, w0, w1, falls in RIVERS:
    gp = [G(*q) for q in pts]
    # resample every 8 m, gently wavy
    line = []
    for a, b in zip(gp, gp[1:]):
        n = max(1, int(math.dist(a, b) / 8.0))
        for k in range(n):
            t = k / n
            line.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    line.append(gp[-1])
    rng = random.Random(len(nm))
    wob = 0.0
    wl = []
    for k, (x, z) in enumerate(line):
        if 0 < k < len(line) - 1:
            dx, dz = line[k + 1][0] - line[k - 1][0], line[k + 1][1] - line[k - 1][1]
            L = math.hypot(dx, dz) or 1
            wob = wob * 0.9 + rng.uniform(-1, 1) * 1.6
            x, z = x - dz / L * wob, z + dx / L * wob
        wl.append((x, z))
    line = wl
    # on to the sea: the last stretch carried on until it is out past the shore
    (ax, az), (bx, bz) = line[-2], line[-1]
    L = math.hypot(bx - ax, bz - az) or 1.0
    ux, uz = (bx - ax) / L, (bz - az) / L
    for k in range(200):
        if sample(line[-1][0], line[-1][1], np.where(land, 1.0, 0.0)) < 0.2 and k > 0:
            line.append((line[-1][0] + ux * 8, line[-1][1] + uz * 8)); break
        line.append((line[-1][0] + ux * 8, line[-1][1] + uz * 8))
    nL = len(line)
    ws = [w0 + (w1 - w0) * k / max(nL - 1, 1) for k in range(nL)]
    ter = [sample(x, z, h) for x, z in line]
    # water level: following the land down, never rising; at the falls a drop
    fall_at = {}
    for (flon, flat, drop) in falls:
        fxp, fzp = G(flon, flat)
        kk = min(range(nL), key=lambda k: (line[k][0] - fxp) ** 2 + (line[k][1] - fzp) ** 2)
        fall_at[kk] = drop
    lvl = [0.0] * nL
    smooth_t = ndimage.uniform_filter1d(np.array(ter), 9, mode='nearest')
    lvl[0] = smooth_t[0] - 1.0
    for k in range(1, nL):
        target = smooth_t[k] - 1.2
        if k in fall_at:
            lvl[k] = lvl[k - 1] - fall_at[k]
        else:
            lvl[k] = min(lvl[k - 1] - 0.02, target)       # down as fast as the land falls: rapids
    # into the sea at the mouth
    end = SEA + 0.15
    for k in range(nL):
        lvl[k] = max(lvl[k], end + (nL - 1 - k) * 0.0)
    lvl = [max(v, end) for v in lvl]
    for k in range(nL - 2, -1, -1):
        if (k + 1) not in fall_at: lvl[k] = max(lvl[k], lvl[k + 1] + 0.01)
    # carve: the bed 1.1 m under the water, banks easing back to the land
    pts_arr = np.array(line)
    lv = np.array(lvl); wv = np.array(ws)
    # nearest river point for every grid cell near it (by a k-d tree)
    from scipy.spatial import cKDTree
    tree = cKDTree(pts_arr)
    near = np.zeros((H, W), bool)
    bb = (XX > pts_arr[:, 0].min() - 80) & (XX < pts_arr[:, 0].max() + 80) & (ZZ > pts_arr[:, 1].min() - 80) & (ZZ < pts_arr[:, 1].max() + 80)
    jj, ii = np.nonzero(bb)
    dq, iq = tree.query(np.stack([XX[jj, ii], ZZ[jj, ii]], -1))
    wq = wv[iq]; lq = lv[iq]
    bed = lq - 1.1
    # the bed is flat at least a grid cell and a half across (the land is drawn from 10 m points),
    # the banks climb to above the water over the next 12 m, then ease back into the land
    wb = wq + 8.0
    t_in = dq < wb
    hh = h[jj, ii].copy()
    hh = np.where(t_in, np.minimum(hh, bed), hh)
    tb1 = np.clip((dq - wb) / 12.0, 0, 1)
    bank_y = bed + tb1 * 1.9                    # up to lq + 0.8
    near_b = (dq >= wb) & (dq < wb + 12.0)
    hh = np.where(near_b, np.minimum(hh, np.maximum(bank_y, np.minimum(hh, bank_y))), hh)
    far_b = (dq >= wb + 12.0) & (dq < wb + 12.0 + wq * 2 + 24)
    tb = np.clip((dq - wb - 12.0) / (wq * 2 + 24), 0, 1)
    hh = np.where(far_b & (hh > lq + 0.8), np.minimum(hh, lq + 0.8 + (hh - lq - 0.8) * tb ** 0.8), hh)
    # upstream of a fall the land is held up to the water (the lip), downstream it's the gorge
    h[jj, ii] = hh
    river_mask[jj[t_in], ii[t_in]] = True
    # (the width given out is the water's: to the middle of the banks' climb)
    river_out.append({'n': nm, 'p': [[round(x, 1), round(z, 1), round(float(l), 2), round(float(w) + 16.0, 1)] for (x, z), l, w in zip(line, lvl, ws)],
                      'falls': [[k, round(float(d), 1)] for k, d in fall_at.items()]})

# ------------------------------------------------------------------ smooth the coast
coast = (np.abs(np.where(land, inland, -offshore)) < 35)
h_s = ndimage.gaussian_filter(h, 1.0)
h = np.where(coast & ~(dl < 220), h_s, h)
h = h.astype(np.float32)

# ------------------------------------------------------------------ kinds and colours
# 0 sea, 1 hay field, 2 pasture, 3 moss on lava, 4 highland desert, 5 black sand, 6 beach,
# 7 town, 8 ice, 9 rhyolite, 10 fresh lava, 11 geothermal, 12 birch wood, 13 city, 14 lupines,
# 15 heath, 16 sandur (glacial outwash gravel)
K_SEA, K_HAY, K_PAST, K_MOSS, K_DESERT, K_BLACK, K_BEACH, K_TOWN, K_ICE, K_RHYO, K_LAVA, K_GEO, K_BIRCH, K_CITY, K_LUPINE, K_HEATH, K_SANDUR = range(17)
kind = np.zeros((H, W), np.uint8)
kind[land] = K_HEATH
# the green belt: low ground near the coast and in the valleys is pasture, with hay fields
green = land & (((h < 18 + (n2 - 0.5) * 12) & (inland < 340 + 240 * n1)) | (low > 0.3))
kind[green] = K_PAST
kind[green & (n4 > 0.56) & (low > 0.2)] = K_HAY
kind[green & (n4 > 0.6) & (low <= 0.2) & (h < 10)] = K_HAY
kind[land & (h > 30 + (n2 - 0.5) * 16) & ~green] = K_DESERT
kind[far_inland & (low < 0.3) & (h > 22)] = K_DESERT
kind[land & (kind == K_HEATH) & (n3 > 0.62) & (LAT < 64.6) & (LON > -21.5)] = K_LUPINE
kind[land & (kind == K_PAST) & (n3 > 0.7) & (n4 < 0.45)] = K_LUPINE
# moss on lava: Reykjanes, Eldhraun, Hellisheiði, round Mývatn, Snæfellsnes's tip (set after the
# black sand below, so the moss wins where they meet)
moss = (((LON < -21.55) & (LAT < 64.08) & (LAT > 63.8)) | (ell(-18.0, 63.8, 0.8, 0.14) > 0) | (ell(-21.3, 64.05, 0.45, 0.1) > 0) |
        (ell(-16.9, 65.55, 0.55, 0.22) > 0) | (ell(-23.55, 64.82, 0.45, 0.09) > 0) | (ell(-20.0, 64.15, 0.45, 0.09) > 0) |
        (ell(-16.3, 65.75, 0.3, 0.12) > 0)) & (n4 + (n3 - 0.5) * 0.4 > 0.3)
# fresh black lava: the new flows from Fagradalsfjall, Holuhraun north of Vatnajökull
kind[land & ((dfg < 170 + 60 * n3) & (dfg > 9)) & (ZZ > fz_ - 40)] = K_LAVA
kind[land & (ell(-16.75, 64.88, 0.2, 0.05) > 0)] = K_LAVA
# black sand: the south coast's sandur and beaches
black = land & (((LAT < 63.95) & (LON > -19.4) & (LON < -16.0) & ((inland < 120 + 80 * n2) | (low > 0.4))) |
                ((LAT < 63.62) & (LON > -20.5) & (LON < -18.7) & (inland < 60)))
kind[black] = K_BLACK
kind[land & (inland < beach_w)] = K_BEACH
kind[land & black & (inland < beach_w + 20)] = K_BLACK
kind[land & moss & (h < 55) & (inland > beach_w + 4) & (kind != K_HAY) & (kind != K_LAVA)] = K_MOSS
# glacial outwash: grey gravel spread before the ice
for nm, lon, lat, rx, ry, top in ICE:
    e = ell(lon, lat, rx * 1.35, ry * 1.5) * (LAT < lat - ry * 0.4)
    kind[land & (e > 0) & ~icecap & (kind != K_BLACK) & (kind != K_HAY) & (kind != K_PAST)] = K_SANDUR
kind[land & (ell(-19.05, 63.98, 0.15, 0.05) > 0)] = K_RHYO                  # Landmannalaugar
kind[land & ((ell(-20.3, 64.31, 0.03, 0.012) > 0) | (ell(-16.8, 65.64, 0.04, 0.015) > 0) | (ell(-21.15, 64.02, 0.04, 0.012) > 0) |
             (ell(-21.4, 64.05, 0.04, 0.015) > 0))] = K_GEO                   # Geysir, Hverir, Hveragerði, Hellisheiði
kind[land & ((ell(-14.75, 65.12, 0.08, 0.05) > 0) | (ell(-19.5, 63.68, 0.06, 0.03) > 0))] = K_BIRCH     # Hallormsstaður, Þórsmörk
kind[land & icecap] = K_ICE
kind[townmask > 0.45] = K_TOWN
rx_, rz_ = plan.TOWN_XZ['Reykjavík']
kind[land & (np.sqrt((XX - rx_) ** 2 + (ZZ - rz_) ** 2) < plan.RVK_R)] = K_CITY
kind[~land] = K_SEA

# hay fields: neat strips turned with each farm, bright green, some cut pale
bj = np.floor((ZZ + (n1 - 0.5) * 300) / 300.0); bi = np.floor((XX + (n2 - 0.5) * 300) / 320.0)
ang = ((np.sin(bi * 12.9898 + bj * 78.233) * 43758.5453) % 1.0 - 0.5) * 1.6
u = XX * np.cos(ang) + ZZ * np.sin(ang); v = -XX * np.sin(ang) + ZZ * np.cos(ang)
row = np.floor(v / 42.0)
coln = np.floor((u + ((np.sin(row * 12.9898) * 43758.5453) % 1.0) * 200) / (50 + ((np.sin(row * 78.233) * 1234.5) % 1.0) * 60))
pid = (np.sin(row * 127.1 + coln * 311.7) * 43758.5453) % 1.0
hay_cols = np.array([[104, 158, 62], [118, 170, 70], [150, 170, 90], [182, 178, 112], [96, 148, 58]], np.float32)
col = hay_cols[np.clip((pid * 5).astype(int), 0, 4)].copy()
edge = (np.abs((v / 42.0) % 1.0 - 0.5) * 2 > 0.9)
col[edge] = [86, 120, 60]
pal = {
    K_PAST: ([92, 132, 58], [116, 150, 70]),
    K_MOSS: ([106, 124, 76], [132, 146, 92]),
    K_DESERT: ([72, 70, 68], [102, 96, 88]),
    K_BLACK: ([40, 40, 42], [56, 54, 54]),
    K_BEACH: ([62, 60, 58], [92, 88, 82]),
    K_TOWN: ([110, 126, 84], [136, 140, 110]),
    K_ICE: ([222, 230, 238], [244, 248, 252]),
    K_RHYO: ([196, 132, 84], [164, 160, 120]),
    K_LAVA: ([34, 30, 30], [56, 46, 42]),
    K_GEO: ([206, 186, 120], [228, 220, 196]),
    K_BIRCH: ([62, 92, 44], [80, 108, 52]),
    K_CITY: ([150, 148, 142], [168, 166, 160]),
    K_LUPINE: ([104, 96, 150], [92, 128, 70]),
    K_HEATH: ([104, 108, 70], [126, 116, 84]),
    K_SANDUR: ([110, 108, 104], [138, 134, 126]),
}
for k, (a, b) in pal.items():
    msk = kind == k
    t = (n3[msk] * 0.7 + n4[msk] * 0.3)[:, None]
    col[msk] = np.array(a, np.float32) * (1 - t) + np.array(b, np.float32) * t
# the moss is brighter on the tops, the desert has darker lava streaks, the ice blue in its cracks
mm = kind == K_MOSS
col[mm] *= (0.85 + 0.3 * n3[mm])[:, None]
md = kind == K_DESERT
streak = (np.abs(n4[md] - 0.5) < 0.04) | (n3[md] > 0.72)
col[md] = np.where(streak[:, None], col[md] * 0.7, col[md])
mi = kind == K_ICE
col[mi] = np.where((n3[mi] > 0.68)[:, None], np.array([196, 214, 232], np.float32), col[mi])
ms = kind == K_SANDUR
braid = np.abs(np.sin((XX[ms] * 0.3 + ZZ[ms]) / 14.0 + n3[ms] * 9)) < 0.12
col[ms] = np.where(braid[:, None], np.array([140, 150, 156], np.float32), col[ms])
# the sea floor
col[~land] = [70, 68, 64]
col = np.clip(col, 0, 255).astype(np.uint8)
sdf = np.where(land, inland, -offshore).astype(np.float32)

# ------------------------------------------------------------------ the plan
import gzip
from PIL import Image, ImageDraw
P = plan.make(X0, Z0, CS, h, kind, sdf, land, region, G, river_out, river_mask)
W4, H4 = int(NXC * CS / 4), int(NZC * CS / 4)
plan_img = Image.new('L', (W4, H4), 0)
dr = ImageDraw.Draw(plan_img)
def p4(x, z): return ((x - X0) / 4.0, (z - Z0) / 4.0)
for k, nm, pts in P.parks:
    if len(pts) >= 3: dr.polygon([p4(*q) for q in pts], fill={'park': 3, 'square': 4, 'court': 5, 'beach': 6}.get(k, 3))
for r in P.roads:
    if r['k'] == 'track': continue
    dr.line([p4(q[0], q[1]) for q in r['p']], fill=2, width=max(1, int(round(r['w'] * 2 / 4.0))))
for b in P.blds:
    k, cx, cz, ux, uz, L, D = b[:7]
    nx, nz = -uz, ux
    dr.polygon([p4(cx + ux * L / 2 * sa + nx * D / 2 * sb, cz + uz * L / 2 * sa + nz * D / 2 * sb) for sa, sb in [(-1, -1), (1, -1), (1, 1), (-1, 1)]], fill=1)
for f in P.feats:
    if f['k'] == 'house':
        dr.ellipse([p4(f['x'] - 4.5, f['z'] - 4.5), p4(f['x'] + 4.5, f['z'] + 4.5)], fill=1)
plan4 = np.array(plan_img, dtype=np.uint8)
# the capital's and the towns' ground from the plan: pavement round the houses, gardens, squares
CITY_COL = {0: (118, 140, 84), 1: (132, 140, 104), 2: (118, 140, 84), 3: (100, 146, 66), 4: (176, 170, 160), 5: (104, 140, 72), 6: (70, 66, 62)}
for kk in (K_CITY, K_TOWN):
    jj, ii = np.nonzero(kind == kk)
    pv = plan4[np.clip(((ZZ[jj, ii] - Z0) / 4).astype(int), 0, H4 - 1), np.clip(((XX[jj, ii] - X0) / 4).astype(int), 0, W4 - 1)]
    sel = pv > 0
    lut = np.array([CITY_COL.get(k, CITY_COL[0]) for k in range(8)], np.uint8)
    col[jj[sel], ii[sel]] = lut[np.clip(pv[sel], 0, 7)]

# ------------------------------------------------------------------ out
sdf_q = np.clip(np.round(sdf * 4), -32000, 32000).astype('<i2')
raw = h.astype('<f4').tobytes() + col.tobytes() + kind.tobytes() + region.tobytes() + sdf_q.tobytes()
with open('data/iceland.bin', 'wb') as f: f.write(gzip.compress(raw, 9))
with open('data/iceland_plan.bin', 'wb') as f: f.write(gzip.compress(plan4.tobytes(), 9))
meta = {
    'x0': X0, 'z0': Z0, 'cs': CS, 'nxc': NXC, 'nzc': NZC, 'raw': len(raw), 'plan_w': W4, 'plan_h': H4, 'cph_y': 2.5,
    'regions': REGIONS, 'towns': [[t[0], round(plan.TOWN_XZ[t[0]][0], 1), round(plan.TOWN_XZ[t[0]][1], 1), t[3], t[4]] for t in towns],
    'roads': P.roads, 'buildings': P.blds, 'parks': P.parks, 'labels': P.labels, 'features': P.feats,
    'trees': P.trees, 'quays': P.quays, 'boats': P.boats, 'walks': P.walks, 'rivers': river_out,
    'lakes': P.lakes, 'ice': [[nm, *G(lo, la), rx * MX, ry * MZ] for nm, lo, la, rx, ry, top in ICE],
}
with open('data/iceland.json', 'w') as f: json.dump(meta, f, ensure_ascii=False)
print('iceland: heights %.1f..%.1f, land cells %d, %d roads, %d features, %d buildings, %d rivers, bin %d, json %d' % (
    h.min(), h.max(), int(land.sum()), len(P.roads), len(P.feats), len(P.blds), len(river_out), len(raw), os.path.getsize('data/iceland.json')))
if os.environ.get('PREVIEW'):
    img = col.copy()
    sea = ~land
    img[sea] = (np.array([30, 70, 110]) * (0.6 + 0.4 * np.clip((h[sea] - SEA) / 12 + 0.5, 0, 1)[:, None])).astype(np.uint8)
    shade = np.clip(1.0 + (np.roll(h, 1, 1) - h) * 0.06, 0.6, 1.3)
    img = np.clip(img * shade[..., None], 0, 255).astype(np.uint8)
    im = Image.fromarray(img).resize((W * 2, H * 2), Image.NEAREST)
    d = ImageDraw.Draw(im)
    tp = lambda x, z: ((x - X0) / CS * 2, (z - Z0) / CS * 2)
    for r in river_out: d.line([tp(q[0], q[1]) for q in r['p']], fill=(80, 150, 220), width=2)
    for r in P.roads:
        d.line([tp(q[0], q[1]) for q in r['p']], fill={'main': (250, 250, 250), 'street': (60, 60, 60), 'track': (230, 150, 60)}.get(r['k'], (200, 200, 120)), width=2 if r['k'] == 'main' else 1)
    for f in P.feats:
        x, z = tp(f['x'], f['z'])
        c = {'house': (220, 60, 50), 'farm': (255, 255, 255), 'church': (255, 0, 255)}.get(f['k'], (255, 220, 0))
        d.rectangle([x - 1, z - 1, x + 1, z + 1], fill=c)
    for t in towns:
        x, z = tp(*plan.TOWN_XZ[t[0]])
        d.text((x + 4, z - 6), t[0], fill=(255, 255, 255))
    im.save('/tmp/is_preview.png')
    gy, gx = np.gradient(h.astype(np.float64), CS)
    hs = np.clip(0.55 + (-gx * 0.7 - gy * 0.7) * 1.2, 0, 1)
    rel = (np.stack([hs, hs, hs], -1) * 255).astype(np.uint8)
    rel[~land] = [30, 60, 100]
    Image.fromarray(rel).resize((W * 2, H * 2), Image.BILINEAR).save('/tmp/is_relief.png')

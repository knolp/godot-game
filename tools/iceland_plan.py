"""Iceland's plan: the roads (Route 1 round the island, the main roads, the F-roads over the
highlands), the rivers, the towns and their streets of corrugated-iron houses, Reykjavík, the
farms, and where the sights stand. Used by tools/iceland_gen.py (which made the land first)."""
import math, random
import numpy as np
from shapely.geometry import LineString, Point, Polygon
from denmark_plan import Plan

# name, lon, lat, radius (m), kind
TOWN_XZ = {}
TOWNS = [
    ('Reykjavík', -21.9, 64.135, 160, 'city'), ('Keflavík', -22.55, 64.0, 82, 'town'), ('Grindavík', -22.43, 63.85, 55, 'village'),
    ('Hveragerði', -21.19, 64.0, 70, 'town'), ('Selfoss', -21.0, 63.94, 82, 'town'), ('Hella', -20.4, 63.84, 48, 'village'),
    ('Hvolsvöllur', -20.22, 63.755, 48, 'village'), ('Vík', -19.0, 63.425, 49, 'village'), ('Kirkjubæjarklaustur', -18.06, 63.79, 48, 'village'),
    ('Höfn', -15.2, 64.255, 70, 'town'), ('Djúpivogur', -14.28, 64.66, 48, 'village'), ('Egilsstaðir', -14.42, 65.265, 70, 'town'),
    ('Seyðisfjörður', -14.03, 65.258, 48, 'village'), ('Reykjahlíð', -16.92, 65.64, 48, 'village'), ('Húsavík', -17.35, 66.045, 70, 'town'),
    ('Akureyri', -18.1, 65.68, 142, 'town'), ('Dalvík', -18.53, 65.97, 48, 'village'), ('Siglufjörður', -18.91, 66.145, 48, 'village'),
    ('Sauðárkrókur', -19.65, 65.75, 52, 'village'), ('Blönduós', -20.29, 65.66, 48, 'village'), ('Borgarnes', -21.92, 64.54, 70, 'town'),
    ('Stykkishólmur', -22.73, 65.07, 48, 'village'), ('Grundarfjörður', -23.25, 64.925, 48, 'village'), ('Ólafsvík', -23.7, 64.89, 48, 'village'),
    ('Ísafjörður', -23.13, 66.065, 70, 'town'), ('Patreksfjörður', -23.98, 65.6, 48, 'village'), ('Heimaey', -20.27, 63.44, 32, 'village'),
]
RVK_R = 160.0

# rivers: name, points from the source to the mouth, width at the source and the mouth (half, m),
# falls (lon, lat, drop m)
RIVERS = [
    ('Hvítá', [(-20.0, 64.52), (-20.05, 64.42), (-20.12, 64.326), (-20.3, 64.2), (-20.6, 64.05), (-21.0, 63.94), (-21.15, 63.86)], 3.0, 8.0, [(-20.12, 64.326, 7.0)]),
    ('Þjórsá', [(-18.9, 64.7), (-19.2, 64.45), (-19.45, 64.25), (-19.9, 64.02), (-20.4, 63.86), (-20.75, 63.79)], 3.5, 9.0, []),
    ('Jökulsá á Fjöllum', [(-16.6, 64.68), (-16.5, 65.0), (-16.5, 65.3), (-16.42, 65.6), (-16.385, 65.814), (-16.45, 66.0), (-16.55, 66.18), (-16.6, 66.4)], 3.5, 8.0, [(-16.385, 65.814, 9.0)]),
    ('Skjálfandafljót', [(-17.9, 64.95), (-17.75, 65.3), (-17.6, 65.55), (-17.55, 65.683), (-17.5, 65.9), (-17.45, 66.06)], 3.0, 6.0, [(-17.55, 65.683, 5.0)]),
    ('Markarfljót', [(-19.3, 63.82), (-19.6, 63.72), (-19.85, 63.64), (-20.05, 63.56)], 3.0, 7.0, []),
    ('Blanda', [(-19.6, 65.1), (-19.95, 65.35), (-20.2, 65.55), (-20.3, 65.67)], 2.5, 5.5, []),
    ('Lagarfljót', [(-14.62, 65.31), (-14.5, 65.45), (-14.36, 65.58)], 3.0, 6.0, []),
    ('Hvítá (Borgarfjörður)', [(-21.0, 64.72), (-21.3, 64.68), (-21.55, 64.63), (-21.74, 64.6)], 2.5, 6.0, []),
    ('Seljalandsá', [(-19.99, 63.67), (-19.99, 63.625), (-20.0, 63.605), (-20.02, 63.56)], 1.2, 2.0, [(-19.99, 63.62, 14.0)]),
    ('Skógá', [(-19.51, 63.58), (-19.51, 63.535), (-19.5, 63.515), (-19.49, 63.48)], 1.5, 2.2, [(-19.51, 63.532, 14.0)]),
]

def make(X0, Z0, CS, h, kind, sdf, land, region, G, rivers, river_mask):
    P = Plan(X0, Z0, CS, h, kind, sdf, land, region)
    P.G = G
    P.lakes = []
    P.rivers = rivers
    P.river_mask = river_mask
    roads(P)
    for t in TOWNS:
        if t[0] == 'Reykjavík': reykjavik(P)
        else: town(P, t)
    lakes(P)
    sights(P)
    farms(P)
    return P

def gp(P, pts, y=None):
    return [(*P.G(lo, la), y) for lo, la in pts]

# ====================================================================== roads
def roads(P):
    R = P.road
    ring = [(-21.8, 64.12), (-21.55, 64.07), (-21.19, 64.0), (-21.0, 63.945), (-20.7, 63.88), (-20.4, 63.845), (-20.22, 63.76),
            (-20.05, 63.64), (-19.8, 63.58), (-19.51, 63.535), (-19.25, 63.47), (-19.0, 63.43), (-18.75, 63.52), (-18.4, 63.66),
            (-18.06, 63.79), (-17.7, 63.86), (-17.3, 63.93), (-16.95, 63.99), (-16.55, 64.01), (-16.2, 64.045), (-15.9, 64.12),
            (-15.6, 64.2), (-15.27, 64.29), (-15.0, 64.36), (-14.7, 64.5), (-14.32, 64.64), (-14.45, 64.82), (-14.6, 65.0),
            (-14.55, 65.15), (-14.42, 65.255), (-14.9, 65.38), (-15.4, 65.45), (-15.9, 65.42), (-16.4, 65.52), (-16.7, 65.6),
            (-16.92, 65.63), (-17.3, 65.69), (-17.55, 65.685), (-17.85, 65.7), (-18.08, 65.68), (-18.35, 65.62), (-18.7, 65.56),
            (-19.1, 65.53), (-19.45, 65.55), (-19.9, 65.6), (-20.28, 65.65), (-20.65, 65.5), (-20.95, 65.3), (-21.15, 65.2),
            (-21.45, 65.0), (-21.7, 64.8), (-21.88, 64.6), (-21.92, 64.54), (-21.95, 64.47), (-21.93, 64.38), (-21.82, 64.25),
            (-21.72, 64.17), (-21.8, 64.12)]
    R('Þjóðvegur 1', 'main', 3.2, gp(P, ring))
    R('Reykjanesbraut', 'main', 3.2, gp(P, [(-21.88, 64.115), (-22.05, 64.06), (-22.3, 64.0), (-22.55, 64.0), (-22.62, 63.985)]))
    R('Grindavíkurvegur', 'main', 2.8, gp(P, [(-22.3, 64.0), (-22.4, 63.92), (-22.45, 63.88), (-22.43, 63.85)]))
    R('Þingvallavegur', 'main', 2.8, gp(P, [(-21.72, 64.17), (-21.45, 64.22), (-21.15, 64.26), (-20.9, 64.25), (-20.6, 64.24), (-20.3, 64.31), (-20.12, 64.322)]))
    R('Biskupstungnabraut', 'main', 2.8, gp(P, [(-20.3, 64.31), (-20.45, 64.17), (-20.7, 64.04), (-21.0, 63.945)]))
    R('Snæfellsnesvegur', 'main', 2.8, gp(P, [(-21.92, 64.54), (-22.25, 64.68), (-22.6, 64.8), (-22.95, 64.86), (-23.25, 64.925), (-23.45, 64.91), (-23.7, 64.89)]))
    R('Stykkishólmsvegur', 'main', 2.6, gp(P, [(-22.95, 64.86), (-22.85, 64.98), (-22.73, 65.065)]))
    R('Vestfjarðavegur', 'main', 2.6, gp(P, [(-21.7, 64.8), (-21.8, 65.05), (-22.15, 65.3), (-22.6, 65.5), (-23.0, 65.62), (-23.3, 65.78), (-23.4, 65.92), (-23.25, 66.02), (-23.13, 66.06)]))
    R('Patreksfjarðarvegur', 'main', 2.4, gp(P, [(-23.0, 65.62), (-23.5, 65.6), (-23.98, 65.6)]))
    R('Ólafsfjarðarvegur', 'main', 2.6, gp(P, [(-18.08, 65.68), (-18.25, 65.82), (-18.53, 65.97), (-18.75, 66.08), (-18.91, 66.145)]))
    R('Norðausturvegur', 'main', 2.6, gp(P, [(-17.3, 65.69), (-17.35, 65.85), (-17.35, 66.045), (-17.0, 66.1), (-16.5, 66.02)]))
    R('Dettifossvegur', 'main', 2.4, gp(P, [(-16.4, 65.52), (-16.4, 65.7), (-16.39, 65.81)]))
    R('Seyðisfjarðarvegur', 'main', 2.6, gp(P, [(-14.42, 65.255), (-14.22, 65.265), (-14.03, 65.258)]))
    R('Hafnarvegur', 'main', 2.6, gp(P, [(-15.27, 64.29), (-15.22, 64.265), (-15.2, 64.255)]))
    R('Sauðárkróksbraut', 'main', 2.4, gp(P, [(-19.45, 65.55), (-19.6, 65.65), (-19.65, 65.75)]))
    R('Reynisfjöruvegur', 'main', 2.4, gp(P, [(-19.07, 63.43), (-19.08, 63.408)]))
    R('Landvegur', 'main', 2.6, gp(P, [(-20.4, 63.845), (-20.1, 63.95), (-19.8, 64.05), (-19.5, 64.18)]))
    # the F-roads over the highlands: gravel, through the rivers
    R('Kjölur (F35)', 'track', 2.2, gp(P, [(-20.12, 64.33), (-19.95, 64.55), (-19.7, 64.8), (-19.6, 65.05), (-19.75, 65.3), (-19.95, 65.45), (-20.1, 65.6)]))
    R('Sprengisandur (F26)', 'track', 2.2, gp(P, [(-19.5, 64.18), (-19.0, 64.55), (-18.45, 64.95), (-18.0, 65.3), (-17.7, 65.55), (-17.6, 65.66)]))
    R('Landmannaleið (F208)', 'track', 2.0, gp(P, [(-19.8, 64.05), (-19.45, 64.03), (-19.2, 63.99), (-19.06, 63.99)]))
    R('Öskjuleið (F88)', 'track', 2.0, gp(P, [(-16.4, 65.52), (-16.38, 65.35), (-16.3, 65.2), (-16.5, 65.1), (-16.72, 65.07)]))

# ====================================================================== towns
HOUSE_COLS = 4

def _road_dir(P, x, z):
    """Direction of the nearest main road (for a town's main street)."""
    best = None; bd = 1e9
    for r in P.roads:
        if r['k'] != 'main': continue
        pts = r['p']
        for a, b in zip(pts, pts[1:]):
            ax, az, bx, bz = a[0], a[1], b[0], b[1]
            abx, abz = bx - ax, bz - az
            L2 = abx * abx + abz * abz or 1
            t = max(0, min(1, ((x - ax) * abx + (z - az) * abz) / L2))
            d = math.hypot(x - ax - abx * t, z - az - abz * t)
            if d < bd: bd, best = d, (abx, abz)
    if best is None: return (1.0, 0.0), 1e9
    L = math.hypot(*best) or 1
    return (best[0] / L, best[1] / L), bd

def _ok_house(P, x, z, rad=5.0):
    if P.sd(x, z) < 6.0: return False
    if not P.flat(x, z, rad, 2.5 + rad * 0.12): return False
    if P.near_road(x, z, 0.5): return False
    if not P.free(x, z, rad): return False
    i = int(round((x - P.X0) / P.CS)); j = int(round((z - P.Z0) / P.CS))
    if 0 <= j < P.river_mask.shape[0] and 0 <= i < P.river_mask.shape[1] and P.river_mask[max(0, j - 2):j + 3, max(0, i - 2):i + 3].any(): return False
    if P.kind[min(max(j, 0), P.H - 1), min(max(i, 0), P.W - 1)] == 8: return False
    return True

def _streets(P, name, cx, cz, r, spacing, u):
    """A loose grid of streets, turned to the main road; returns the street lines kept."""
    n = (-u[1], u[0])
    lines = []
    k = int(r / spacing)
    for a in range(-k - 1, k + 1):
        for along, (dx, dz), (ox, oz) in [(True, u, n), (False, n, u)]:
            off = (a + 0.5) * spacing if along else a * spacing
            if not along and a == -k - 1: continue
            cxl, czl = cx + ox * off, cz + oz * off
            half = math.sqrt(max((r * 1.1) ** 2 - off * off, 0))
            if half < spacing * 0.8: continue
            pts = []
            for t in np.linspace(-half, half, max(2, int(half / 12))):
                x, z = cxl + dx * t, czl + dz * t
                if P.sd(x, z) < 8 or P.hgt(x, z) > P.hgt(cx, cz) + 18:
                    if len(pts) >= 2: lines.append(pts)
                    pts = []
                    continue
                pts.append((x, z))
            if len(pts) >= 2: lines.append(pts)
    kept = []
    for i, pts in enumerate(lines):
        if math.dist(pts[0], pts[-1]) < spacing * 0.9: continue
        P.road('%s %d' % (name, i), 'street', 2.8 if r > 100 else 2.5, [(x, z, None) for x, z in pts])
        kept.append(pts)
    return kept

def _houses_along(P, streets, setback, step, rng, style):
    n = 0
    for pts in streets:
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            L = math.dist((ax, az), (bx, bz))
            if L < 1: continue
            ux, uz = (bx - ax) / L, (bz - az) / L
            t = rng.uniform(2, step)
            while t < L:
                for side in (-1, 1):
                    x = ax + ux * t - uz * setback * side
                    z = az + uz * t + ux * setback * side
                    if rng.random() < 0.12: continue
                    if not _ok_house(P, x, z): continue
                    yaw = math.atan2(-ux * side, uz * side) if False else math.atan2(uz * side, -ux * side)
                    if style == 'concrete' and rng.random() < 0.55:
                        L2, D2 = rng.uniform(16, 26), rng.uniform(10, 13)
                        if not P.free(x, z, max(L2, D2) * 0.6): continue
                        nx, nz = -uz * side, ux * side
                        cx, cz = x + nx * (D2 / 2 - 4), z + nz * (D2 / 2 - 4)
                        P.bld('apartment', (cx, cz), (ux, uz), L2, D2, rng.choice([2, 3, 3, 4]), rng.choice([0xe8e4dc, 0xd8d8d4, 0xc8d4dc, 0xe4dcc8, 0xb8c0c4]), 0x4a4e52, 8)
                        P.take(cx, cz, max(L2, D2) * 0.55)
                    else:
                        P.feat('house', x, z, yaw, v=rng.randrange(HOUSE_COLS))
                        P.take(x, z, 5.5)
                    n += 1
                t += step + rng.uniform(-1.5, 2.5)
    return n

def town(P, t):
    name, lon, lat, r, kd = t
    cx, cz = TOWN_XZ.get(name) or P.G(lon, lat)
    rng = random.Random(name)
    u, d = _road_dir(P, cx, cz)
    spacing = 34 if kd == 'town' else 30
    st = _streets(P, name, cx, cz, r, spacing, u)
    # the church first (a good spot near the middle), then the houses
    for k in range(80):
        a = rng.uniform(0, math.tau); dd = rng.uniform(12, r * 0.8)
        x, z = cx + math.cos(a) * dd, cz + math.sin(a) * dd
        if _ok_house(P, x, z, 8.0):
            P.feat('church', x, z, math.atan2(u[1], u[0]) + math.pi / 2)
            P.take(x, z, 9.0)
            break
    n = _houses_along(P, st, 8.0, 11.5, rng, 'concrete' if kd == 'town' and r > 50 else 'iron')
    harbour(P, name, cx, cz, r, rng)
    P.label(name, cx, cz, r + 40, 'Ísland')
    return n

def harbour(P, name, cx, cz, r, rng):
    """The nearest sheltered shore: a concrete pier out into the water, boats tied up along it,
    fish racks on the slope behind."""
    best = None
    for k in range(48):
        a = math.tau * k / 48
        for dd in range(10, int(r * 1.8), 6):
            x, z = cx + math.cos(a) * dd, cz + math.sin(a) * dd
            if P.sd(x, z) < 0:
                if best is None or dd < best[0]: best = (dd, a, x, z)
                break
    if best is None: return
    dd, a, x, z = best
    # step back onto the shore
    sx, sz = x - math.cos(a) * 6, z - math.sin(a) * 6
    L = 26 + rng.uniform(0, 14)
    ex, ez = sx + math.cos(a) * L, sz + math.sin(a) * L
    if P.sd(ex, ez) > -8: return
    P.feat('pier', sx, sz, a, len=round(L, 1))
    nx, nz = -math.sin(a), math.cos(a)
    for k in range(rng.randint(2, 4)):
        t = 10 + k * 7.5
        side = 1 if k % 2 == 0 else -1
        bx, bz = sx + math.cos(a) * t + nx * 4.2 * side, sz + math.sin(a) * t + nz * 4.2 * side
        if P.sd(bx, bz) < -3: P.feat('boat', bx, bz, a + (math.pi if rng.random() < 0.5 else 0), v=rng.randrange(2))
    # fish racks up behind the harbour
    for k in range(rng.randint(1, 3)):
        for tries in range(20):
            ang = a + math.pi + rng.uniform(-1.2, 1.2)
            dr = r + rng.uniform(10, 50)
            fx, fz = cx + math.cos(ang) * dr * 0.7, cz + math.sin(ang) * dr * 0.7
            if _ok_house(P, fx, fz, 6.0):
                P.feat('fishrack', fx, fz, rng.uniform(0, math.pi))
                P.take(fx, fz, 6.0)
                break
    P.label('%s höfn' % name, sx, sz, 30, name)

def reykjavik(P):
    """The capital: the old town of corrugated-iron houses by the harbour and the pond, its
    shopping street, Hallgrímskirkja on the hill, Harpa on the waterfront, the Sun Voyager along
    the shore road, Perlan on its hill to the south, concrete blocks further out."""
    cx, cz = TOWN_XZ.get('Reykjavík') or P.G(-21.9, 64.135)
    rng = random.Random('Reykjavík')
    # the harbour: the shore north of the middle
    hz = cz
    while P.sd(cx, hz) > 0 and hz > cz - 600: hz -= 4
    hx = cx
    P.rvk = (cx, cz, hx, hz)
    # the landmarks' sites first, so no house is put up on them
    LM = {'hallgrimskirkja': (cx + 70, hz + 125, 42), 'harpa': (cx + 30, hz + 14, 32), 'sunvoyager': (cx + 105, hz + 9, 8),
          'perlan': (cx - 40, hz + 235, 30), 'tjornin': (cx - 30, hz + 80, 30)}
    def shore(x, z, lo, hi):
        for dd in range(0, 300, 4):
            for a in range(max(1, dd // 4)):
                ang = math.tau * a / max(1, dd // 4)
                px, pz = x + math.cos(ang) * dd, z + math.sin(ang) * dd
                if lo <= P.sd(px, pz) <= hi: return (px, pz)
        return (x, z)
    for k, lo, hi in [('harpa', 20, 30), ('sunvoyager', 4, 8)]:
        LM[k] = (*shore(LM[k][0], LM[k][1], lo, hi), LM[k][2])
    for k, (x, z, r) in LM.items(): P.take(x, z, r)
    old = _streets(P, 'Miðborg', cx, hz + 90, 85, 26, (1.0, 0.0))
    n = _houses_along(P, old, 7.0, 10.0, rng, 'iron')
    rest = _streets(P, 'Reykjavík', cx, cz + 30, RVK_R, 38, (0.96, 0.28))
    n += _houses_along(P, rest, 8.0, 11.0, rng, 'concrete')
    # Laugavegur: the shopping street running east from the old town, shops along it
    lw = [(cx - 60 + k * 12, hz + 58 + k * 1.2, None) for k in range(16)]
    P.road('Laugavegur', 'street', 3.0, lw)
    for k in range(0, 15, 2):
        for side in (-1, 1):
            x, z = cx - 54 + k * 12, hz + 58 + k * 1.2 + side * 9
            if P.free(x, z, 5) and P.sd(x, z) > 8:
                P.bld('shop', (x, z + side * 2), (1.0, 0.1), 11, 9, 2, rng.choice([0xe8c040, 0xc83a30, 0x3a6aa0, 0xf0eee6, 0x6aa06a, 0xe08850]), 0xb02a22, 1)
                P.take(x, z, 6)
    P.feat('hallgrimskirkja', LM['hallgrimskirkja'][0], LM['hallgrimskirkja'][1], -math.pi / 2)
    P.feat('harpa', LM['harpa'][0], LM['harpa'][1], 0.0)
    P.feat('sunvoyager', LM['sunvoyager'][0], LM['sunvoyager'][1], 0.3)
    P.feat('perlan', LM['perlan'][0], LM['perlan'][1], 0.0)
    P.feat('tjornin', LM['tjornin'][0], LM['tjornin'][1], 0.0)
    P.feat('pier', cx - 60, hz + 6, -math.pi / 2, len=40.0)
    for k in range(4):
        P.feat('boat', cx - 64 + (k % 2) * 8, hz - 12 - k * 7, -math.pi / 2, v=k % 2)
    P.label('Reykjavík', cx, cz, RVK_R + 60, 'Ísland')
    for k, nm, r in [('hallgrimskirkja', 'Hallgrímskirkja', 50), ('harpa', 'Harpa', 40), ('sunvoyager', 'Sólfar', 20), ('perlan', 'Perlan', 40), ('tjornin', 'Tjörnin', 30)]:
        P.label(nm, LM[k][0], LM[k][1], r, 'Reykjavík')
    print('  reykjavík: %d houses and blocks' % n)

# ====================================================================== the land's features
def lakes(P):
    for nm, lon, lat, rx, rz in [('Þingvallavatn', -21.15, 64.17, 60, 45), ('Mývatn', -16.98, 65.595, 45, 36), ('Lögurinn', -14.72, 65.16, 16, 70),
                                 ('Öskjuvatn', -16.76, 65.05, 26, 22), ('Kleifarvatn', -22.02, 63.93, 18, 30), ('Hvítárvatn', -19.85, 64.6, 30, 18),
                                 ('Bláa lónið', -22.45, 63.88, 16, 11)]:
        x, z = P.G(lon, lat)
        P.lakes.append([nm, round(x, 1), round(z, 1), rx, rz])
        P.take(x, z, max(rx, rz))
        P.label(nm, x, z, max(rx, rz) + 20, 'Ísland')

def sights(P):
    F = P.feat
    def at(lon, lat): return P.G(lon, lat)
    s = [('geysir', -20.3, 64.312, 0.0, 'Geysir', 60), ('gullfoss', -20.12, 64.326, 0.0, 'Gullfoss', 50), ('thingvellir', -21.12, 64.255, 0.6, 'Þingvellir', 80),
         ('eruption', -22.25, 63.9, 0.0, 'Fagradalsfjall', 120), ('dc3', -19.37, 63.46, 0.4, 'Flugvélarflakið', 40),
         ('reynisfjara', -19.07, 63.405, 0.0, 'Reynisfjara', 60), ('jokulsarlon', -16.24, 64.075, 0.0, 'Jökulsárlón', 100),
         ('hverir', -16.8, 65.64, 0.0, 'Hverir', 50), ('greenhouses', -21.17, 64.012, 0.3, 'Hveragerði', 40),
         ('powerplant', -21.4, 64.04, 0.2, 'Hellisheiðarvirkjun', 60), ('hvitserkur', -20.63, 65.6, 0.0, 'Hvítserkur', 40),
         ('glaumbaer', -19.5, 65.61, 0.4, 'Glaumbær', 40), ('latrabjarg', -24.45, 65.5, 0.0, 'Látrabjarg', 120),
         ('lighthouse', -22.7, 63.81, 0.0, 'Reykjanesviti', 30), ('lighthouse', -14.55, 66.38, 0.0, 'Langanesviti', 30),
         ('lighthouse', -24.48, 65.51, 0.0, 'Bjargtangaviti', 30), ('lighthouse', -19.1, 63.4, 0.0, 'Dyrhólaeyjarviti', 30),
         ('kirkjufell', -23.31, 64.935, 0.0, 'Kirkjufell', 60), ('herdubreid', -16.35, 65.18, 0.0, 'Herðubreið', 90),
         ('landmannalaugar', -19.06, 63.99, 0.0, 'Landmannalaugar', 70), ('hekla', -19.67, 63.99, 0.0, 'Hekla', 90),
         ('vestrahorn', -14.96, 64.265, 0.0, 'Vestrahorn', 60), ('skaftafell', -16.95, 64.02, 0.0, 'Skaftafell', 60),
         ('airport', -20.62, 63.9, 0.0, 'Helluflugvöllur', 160)]
    # each stands where it can: inland enough for what it is, or on the shore for the coast's sights
    NEED = {'airport': (75, 1e9), 'geysir': (40, 1e9), 'gullfoss': (20, 1e9), 'thingvellir': (40, 1e9), 'greenhouses': (40, 1e9),
            'powerplant': (60, 1e9), 'glaumbaer': (30, 1e9), 'dc3': (12, 60), 'eruption': (90, 1e9), 'landmannalaugar': (30, 1e9),
            'hverir': (40, 1e9), 'skaftafell': (20, 1e9), 'reynisfjara': (6, 30), 'latrabjarg': (3, 25), 'lighthouse': (6, 30),
            'hvitserkur': (2, 40)}
    def snap(k, x, z):
        if k not in NEED: return x, z
        lo, hi = NEED[k]
        for dd in range(0, 700, 6):
            n = max(1, int(dd / 5))
            for a in range(n):
                ang = math.tau * a / n
                px, pz = x + math.cos(ang) * dd, z + math.sin(ang) * dd
                if lo <= P.sd(px, pz) <= hi: return px, pz
        return x, z
    for k, lon, lat, yaw, nm, r in s:
        x, z = snap(k, *at(lon, lat))
        F(k, x, z, yaw, name=nm)
        P.take(x, z, r * 0.4)
        P.label(nm, x, z, r, 'Ísland')
    for r in P.rivers:
        for k, d in r['falls']:
            q = r['p'][k]
            nm = {'Hvítá': 'Gullfoss', 'Jökulsá á Fjöllum': 'Dettifoss', 'Skjálfandafljót': 'Goðafoss', 'Seljalandsá': 'Seljalandsfoss', 'Skógá': 'Skógafoss'}.get(r['n'], r['n'])
            P.label(nm, q[0], q[1], 50, 'Foss')
    # highland huts (orange, for anyone caught out) and cairns along the F-roads
    rng = random.Random(7)
    for r in P.roads:
        if r['k'] != 'track': continue
        pts = r['p']
        acc = 0.0
        for a, b in zip(pts, pts[1:]):
            L = math.dist(a[:2], b[:2])
            t = 0.0
            while t < L:
                x = a[0] + (b[0] - a[0]) * t / L; z = a[1] + (b[1] - a[1]) * t / L
                ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
                side = 1 if rng.random() < 0.5 else -1
                F('cairn', x - uz * 6 * side, z + ux * 6 * side, rng.uniform(0, 6.28))
                t += rng.uniform(45, 70)
            acc += L
        mid = pts[len(pts) // 2]
        F('hut', mid[0] + 14, mid[1] + 10, rng.uniform(0, 6.28), name=r['n'].split(' (')[0])

def farms(P):
    """Farms along the roads in the green country: a white house with a red roof, a big barn,
    white-wrapped bales; a horse paddock; sheep up the slopes."""
    F = P.feat
    rng = random.Random(11)
    n = 0
    for r in P.roads:
        if r['k'] != 'main': continue
        pts = r['p']
        for a, b in zip(pts, pts[1:]):
            L = math.dist(a[:2], b[:2])
            t = rng.uniform(20, 140)
            while t < L:
                x = a[0] + (b[0] - a[0]) * t / L; z = a[1] + (b[1] - a[1]) * t / L
                ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
                side = 1 if rng.random() < 0.5 else -1
                off = rng.uniform(40, 80)
                fx, fz = x - uz * off * side, z + ux * off * side
                t += rng.uniform(120, 260)
                kd = P.kd(fx, fz)
                if kd not in (1, 2): continue
                if not _ok_house(P, fx, fz, 14.0): continue
                if any(math.dist((fx, fz), TOWN_XZ.get(tt[0]) or P.G(tt[1], tt[2])) < tt[3] + 60 for tt in TOWNS): continue
                F('farm', fx, fz, math.atan2(uz, ux) + rng.uniform(-0.3, 0.3), v=rng.randrange(HOUSE_COLS))
                P.take(fx, fz, 26.0)
                # a farm track to the road
                P.road('Heimreið %d' % n, 'track', 1.8, [(fx + ux * 8, fz + uz * 8, None), (x, z, None)])
                n += 1
    print('  farms: %d' % n)

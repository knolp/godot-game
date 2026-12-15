"""Iceland's plan: the roads (Route 1 round the island, the main roads, the F-roads over the
highlands), the rivers, the towns and their streets of corrugated-iron houses, Reykjavík, the
farms, and where the sights stand. Used by tools/iceland_gen.py (which made the land first)."""
import math, random
import numpy as np
from shapely.geometry import LineString, Point, Polygon
from denmark_plan import Plan
import road_net
from road_net import clear_of_roads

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
    ('Hvítá', [(-20.0, 64.52), (-20.05, 64.42), (-20.12, 64.326), (-20.3, 64.2), (-20.6, 64.05), (-20.95, 63.97), (-21.12, 63.915), (-21.2, 63.86)], 3.0, 8.0, [(-20.12, 64.326, 7.0)]),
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
    P.sites = []                 # (x, z, r): ground no street may cross (landmarks, sights, lakes)
    roads(P)
    road_net.Net(P).densify()
    road_net.Net(P).rebuild_geom()
    lakes(P)
    sights(P)
    # the streets first, every town's; then the network signed off; then what stands along them
    grids = {}
    for t in TOWNS:
        grids[t[0]] = reykjavik_streets(P) if t[0] == 'Reykjavík' else town_streets(P, t)
    # (the F-roads cross the highlands as they must: the street rules aren't for them)
    road_net.clean(P, bad=lambda x, z, r: _street_bad(P, x, z), frozen=lambda r: r.get('island', False) or r['k'] == 'track')
    # a main road that ends in a town without meeting a street there ends in its middle on
    # purpose (a turning place)
    from shapely.geometry import Point as _Pt, LineString as _LS
    lines = [(_LS([(q[0], q[1]) for q in rd['p']]), rd) for rd in P.roads if len(rd['p']) >= 2]
    for rd in P.roads:
        if rd['k'] != 'main': continue
        for end, tag in ((0, 'start'), (-1, 'end')):
            q = rd['p'][end]
            pt = _Pt(q[0], q[1])
            if any(o is not rd and ls.distance(pt) < 1.0 for ls, o in lines): continue
            if any(math.dist((q[0], q[1]), TOWN_XZ.get(tt[0]) or P.G(tt[1], tt[2])) < tt[3] + 30 for tt in TOWNS):
                rd['terminus'] = tag if rd.get('terminus') in (None, tag) else 'both'
    for t in TOWNS:
        if t[0] == 'Reykjavík': reykjavik(P, grids[t[0]])
        else: town(P, t, grids[t[0]])
    farms(P)
    highland(P)
    road_net.clear_buildings(P, FEAT_R)
    return P

# how much room each kind of feature needs clear of a carriageway (m); others are sites, which
# the streets keep off and the main roads were kept off when they were placed
FEAT_R = {'house': 4.4, 'church': 8.0, 'farm': 16.0, 'fishrack': 4.0, 'hut': 3.0, 'cairn': 1.0, 'lighthouse': 3.0}

def _street_bad(P, x, z):
    if P.sd(x, z) < 7.0: return True
    for nm, lx, lz, rx, rz in P.lakes:
        if ((x - lx) / (rx + 6.0)) ** 2 + ((z - lz) / (rz + 6.0)) ** 2 < 1.0: return True
    i = int(round((x - P.X0) / P.CS)); j = int(round((z - P.Z0) / P.CS))
    if 0 <= j < P.river_mask.shape[0] and 0 <= i < P.river_mask.shape[1] and P.river_mask[max(0, j - 1):j + 2, max(0, i - 1):i + 2].any(): return True
    for sx, sz, sr in P.sites:
        if (x - sx) ** 2 + (z - sz) ** 2 < sr * sr: return True
    # too steep for a street (more than 30% across 8 m: a mountainside)
    if abs(P.hgt(x + 4, z) - P.hgt(x - 4, z)) > 2.4 or abs(P.hgt(x, z + 4) - P.hgt(x, z - 4)) > 2.4: return True
    return False

def gp(P, pts, y=None):
    return [(*P.G(lo, la), y) for lo, la in pts]

# ====================================================================== roads
def rvk_frame(P):
    """Reykjavík's layout: its middle, the harbour shore north of it, the boulevard's ends."""
    cx, cz = TOWN_XZ.get('Reykjavík') or P.G(-21.9, 64.135)
    hz = cz
    while P.sd(cx, hz) > 0 and hz > cz - 600: hz -= 4
    bz = hz + 140.0
    # the boulevard's west end: as far west as the land goes (well back from the shore)
    wx = cx
    while P.sd(wx - 4.0, bz) > 25.0 and wx > cx - 260.0: wx -= 4.0
    return cx, cz, hz, bz, (cx + 200.0, bz), (wx, bz)

def roads(P):
    R = P.road
    cx, cz, hz, bz, east, west = rvk_frame(P)
    E = (east[0], east[1], None)
    ring = [(-21.55, 64.07), (-21.19, 64.0), (-21.0, 63.945), (-20.7, 63.88), (-20.4, 63.845), (-20.22, 63.76),
            (-20.05, 63.64), (-19.8, 63.58), (-19.51, 63.535), (-19.25, 63.47), (-19.0, 63.43), (-18.75, 63.52), (-18.4, 63.66),
            (-18.06, 63.79), (-17.7, 63.86), (-17.3, 63.93), (-16.95, 63.99), (-16.55, 64.01), (-16.2, 64.045), (-15.9, 64.12),
            (-15.6, 64.2), (-15.27, 64.29), (-15.0, 64.36), (-14.7, 64.5), (-14.32, 64.64), (-14.45, 64.82), (-14.6, 65.0),
            (-14.55, 65.15), (-14.42, 65.255), (-14.9, 65.38), (-15.4, 65.45), (-15.9, 65.42), (-16.4, 65.52), (-16.7, 65.6),
            (-16.92, 65.63), (-17.3, 65.69), (-17.55, 65.685), (-17.85, 65.7), (-18.08, 65.68), (-18.35, 65.62), (-18.7, 65.56),
            (-19.1, 65.53), (-19.45, 65.55), (-19.9, 65.6), (-20.28, 65.65), (-20.65, 65.5), (-20.95, 65.3), (-21.15, 65.2),
            (-21.45, 65.0), (-21.7, 64.8), (-21.88, 64.6), (-21.92, 64.54), (-21.95, 64.47)]
    # Route 1 leaves Reykjavík from the boulevard's east end and comes back to it round the island:
    # down the coast from the north, then round the old town's east side into the boulevard
    north = [(cx + 50.0, hz - 40.0, None), (cx + 130.0, hz + 40.0, None)]
    R('Þjóðvegur 1', 'main', 3.2, [E] + gp(P, ring) + north + [E])
    # Reykjanesbraut from the boulevard's west end out to Keflavík
    R('Reykjanesbraut', 'main', 3.2, [(west[0], west[1], None)] + gp(P, [(-22.05, 64.06), (-22.3, 64.0), (-22.55, 64.0), (-22.62, 63.985)]))
    R('Grindavíkurvegur', 'main', 2.8, gp(P, [(-22.3, 64.0), (-22.4, 63.92), (-22.45, 63.88), (-22.43, 63.85)]))
    # (to the car park on Gullfoss's east bank, not onto the falls)
    R('Þingvallavegur', 'main', 2.8, [E] + gp(P, [(-21.15, 64.26), (-20.9, 64.25), (-20.6, 64.24), (-20.3, 64.31), (-20.15, 64.335), (-20.09, 64.32)]), terminus='end')
    # (from Þingvallavegur once it is down off the plateau's edge, south to the Ring Road: the
    # plateau's 55 m escarpment is too short a drop for a road to come straight down it)
    R('Biskupstungnabraut', 'main', 2.8, gp(P, [(-21.016, 64.2591), (-20.9757, 64.1766), (-20.99, 64.1044), (-20.93, 63.99), (-20.8816, 63.9167)]))
    R('Snæfellsnesvegur', 'main', 2.8, gp(P, [(-21.92, 64.54), (-22.25, 64.68), (-22.6, 64.8), (-22.95, 64.86), (-23.25, 64.925), (-23.45, 64.91), (-23.7, 64.89)]))
    R('Stykkishólmsvegur', 'main', 2.6, gp(P, [(-22.95, 64.86), (-22.85, 64.98), (-22.73, 65.065)]))
    R('Vestfjarðavegur', 'main', 2.6, gp(P, [(-21.7, 64.8), (-21.8, 65.05), (-22.15, 65.3), (-22.6, 65.5), (-23.0, 65.62), (-23.3, 65.78), (-23.4, 65.92), (-23.25, 66.02), (-23.13, 66.06)]))
    R('Patreksfjarðarvegur', 'main', 2.4, gp(P, [(-23.0, 65.62), (-23.5, 65.6), (-23.98, 65.6)]))
    R('Ólafsfjarðarvegur', 'main', 2.6, gp(P, [(-18.08, 65.68), (-18.25, 65.82), (-18.53, 65.97), (-18.75, 66.08), (-18.91, 66.145)]))
    # (round by Ásbyrgi and back down to Dettifoss: a loop, not a road to nowhere)
    R('Norðausturvegur', 'main', 2.6, gp(P, [(-17.3, 65.69), (-17.35, 65.85), (-17.35, 66.045), (-17.0, 66.1), (-16.58, 66.02), (-16.53, 65.92), (-16.46, 65.8)]))
    # (up the west bank of Jökulsá á Fjöllum, not down its bed)
    # (leaving Route 1 square on the river's west side, then up the west bank)
    R('Dettifossvegur', 'main', 2.4, gp(P, [(-16.52, 65.553), (-16.52, 65.6), (-16.5, 65.68), (-16.46, 65.8)]))
    R('Seyðisfjarðarvegur', 'main', 2.6, gp(P, [(-14.42, 65.255), (-14.22, 65.265), (-14.03, 65.258)]))
    R('Hafnarvegur', 'main', 2.6, gp(P, [(-15.27, 64.29), (-15.22, 64.265), (-15.2, 64.255)]))
    R('Sauðárkróksbraut', 'main', 2.4, gp(P, [(-19.45, 65.55), (-19.6, 65.65), (-19.65, 65.75)]))
    R('Reynisfjöruvegur', 'main', 2.4, gp(P, [(-19.0, 63.43), (-19.02, 63.412), (-19.08, 63.405)]), terminus='end')
    # (across Þjórsá at Hella, then up its north-west side, not along its bed)
    R('Landvegur', 'main', 2.6, gp(P, [(-20.4, 63.845), (-20.41, 63.88), (-20.39, 63.925), (-20.3, 63.99), (-20.0, 64.09), (-19.75, 64.15)]))
    # the F-roads over the highlands: gravel, through the rivers
    R('Kjölur (F35)', 'track', 2.2, gp(P, [(-20.09, 64.32), (-19.95, 64.55), (-19.7, 64.8), (-19.6, 65.05), (-19.75, 65.3), (-19.85, 65.45), (-19.9, 65.6)]))
    R('Sprengisandur (F26)', 'track', 2.2, gp(P, [(-19.75, 64.15), (-19.4, 64.3), (-19.0, 64.55), (-18.45, 64.95), (-18.0, 65.3), (-17.7, 65.55), (-17.55, 65.685)]))
    R('Landmannaleið (F208)', 'track', 2.0, gp(P, [(-19.75, 64.15), (-19.5, 64.06), (-19.2, 63.99), (-19.06, 63.99)]), terminus='end')
    R('Öskjuleið (F88)', 'track', 2.0, gp(P, [(-16.4, 65.52), (-16.38, 65.35), (-16.3, 65.2), (-16.5, 65.1), (-16.72, 65.07)]), terminus='end')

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

def _ok_house(P, x, z, rad=4.6):
    if P.sd(x, z) < 6.0: return False
    if not P.flat(x, z, rad, 2.5 + rad * 0.12): return False
    if not clear_of_roads(P, x, z, rad, 0.6): return False
    if not P.free(x, z, rad): return False
    i = int(round((x - P.X0) / P.CS)); j = int(round((z - P.Z0) / P.CS))
    if 0 <= j < P.river_mask.shape[0] and 0 <= i < P.river_mask.shape[1] and P.river_mask[max(0, j - 2):j + 3, max(0, i - 2):i + 3].any(): return False
    if P.kind[min(max(j, 0), P.H - 1), min(max(i, 0), P.W - 1)] == 8: return False
    return True

def _grid(P, name, c, u, su, sv, u_rng, v_rng, w, skip_v0=False, rename=None):
    """A town's grid: streets along u at v = j*sv (j in v_rng), and across at u = i*su (i in
    u_rng), each running exactly from the first cross street to the last (no stubs). The
    clean-up then cuts them where they'd meet water, a site or a slope, and ties up the ends."""
    n = (-u[1], u[0])
    i0, i1 = u_rng
    j0, j1 = v_rng
    k = 0
    for j in range(j0, j1 + 1):
        if skip_v0 and j == 0: continue
        a = (c[0] + u[0] * i0 * su + n[0] * j * sv, c[1] + u[1] * i0 * su + n[1] * j * sv)
        b = (c[0] + u[0] * i1 * su + n[0] * j * sv, c[1] + u[1] * i1 * su + n[1] * j * sv)
        nm = (rename or {}).get(('u', j)) or '%s %d' % (name, k)
        P.road(nm, 'street', w, [(a[0], a[1], None), (b[0], b[1], None)]); k += 1
    for i in range(i0, i1 + 1):
        a = (c[0] + u[0] * i * su + n[0] * j0 * sv, c[1] + u[1] * i * su + n[1] * j0 * sv)
        b = (c[0] + u[0] * i * su + n[0] * j1 * sv, c[1] + u[1] * i * su + n[1] * j1 * sv)
        nm = (rename or {}).get(('v', i)) or '%s %d' % (name, k)
        P.road(nm, 'street', w, [(a[0], a[1], None), (b[0], b[1], None)]); k += 1

def town_streets(P, t):
    """A town's streets, before the clean-up, laid out the way Icelandic towns grew: along the
    main road (the spine), side streets square off it every block on both sides, as far as the
    land allows, and a back street joining their ends (a second row in the bigger towns). A town
    no main road reaches (Heimaey, on its island) gets a short spine street of its own."""
    from shapely.geometry import Point as _Pt, LineString as _LS
    from shapely.ops import substring as _sub
    name, lon, lat, r, kd = t
    cx, cz = TOWN_XZ.get(name) or P.G(lon, lat)
    w = 2.8 if r > 100 else 2.5
    # the spine: the main road with the most of its length in the town (Route 1 through Vík, not
    # the beach road that leaves from it)
    best = None
    disc = _Pt(cx, cz).buffer(r)
    for ls, ww, k in P.road_lines:
        if k != 'main': continue
        d = ls.distance(_Pt(cx, cz))
        if d > r: continue
        inside = ls.intersection(disc).length
        if best is None or inside > best[3]: best = (d, ls, ww, inside)
    island = best is None
    base_h = lambda q: P.hgt(q.x, q.y)
    if not island:
        # (the spine's height as the game will lay it: a town street can only climb so far off it)
        sp_rd = next(rd for rd in P.roads if rd['k'] == 'main' and _LS([(q[0], q[1]) for q in rd['p']]).equals(best[1]))
        if id(sp_rd) not in PROFILES: PROFILES[id(sp_rd)] = road_net.profile(P, sp_rd, river_level=lambda x, z, m: river_level(P, x, z, m))
        prof = PROFILES[id(sp_rd)]
        base_h = lambda q: road_net.height_on(prof, best[1], q.x, q.y)
    if island:
        u, _ = (1.0, 0.0), 0
        spine = _LS([(cx - r, cz), (cx + r, cz)])
        P.road('%s Aðalgata' % name, 'street', w, [(cx - r, cz, None), (cx + r, cz, None)])
        P.roads[-1]['island'] = True
        P.roads[-1]['terminus'] = 'both'
        sw = w
    else:
        d, ls, sw, _ = best
        s0 = ls.project(_Pt(cx, cz))
        a_, b_ = max(0.0, s0 - r), min(ls.length, s0 + r)
        spine = _sub(ls, a_, b_)
        # a road that ends in the town carries on through it as its main street
        for at_start in (True, False):
            short = (r - s0) if at_start else (s0 + r - ls.length)
            if short < 15.0: continue
            e = ls.coords[0] if at_start else ls.coords[-1]
            f = ls.interpolate(6.0) if at_start else ls.interpolate(ls.length - 6.0)
            dx, dz = e[0] - f.x, e[1] - f.y
            dl = math.hypot(dx, dz) or 1.0
            ext = [(e[0], e[1])]
            k = 4.0
            while k <= short:
                x, z = e[0] + dx / dl * k, e[1] + dz / dl * k
                if _street_bad(P, x, z): break
                ext.append((x, z)); k += 4.0
            if len(ext) < 4: continue
            P.road('%s Aðalgata' % name, 'street', w + 0.3, [(x, z, None) for x, z in ext], terminus='end')
            coords = list(spine.coords)
            spine = _LS(ext[::-1] + coords[1:]) if at_start else _LS(coords + ext[1:])
    su = 34.0 if kd == 'town' else 30.0
    rows = 2 if r >= 100 else 1
    depth = 32.0
    L = spine.length
    made = 0
    for side in (1, -1):
        reach = []
        s = (L % su) / 2.0 + su / 2.0
        while s < L - 8.0:
            q = spine.interpolate(s)
            q2 = spine.interpolate(min(L, s + 2.0)); q1 = spine.interpolate(max(0.0, s - 2.0))
            tx, tz = q2.x - q1.x, q2.y - q1.y
            tl = math.hypot(tx, tz) or 1.0
            nx, nz = -tz / tl * side, tx / tl * side
            k = sw + 2.0
            ok_to = 0.0
            y0 = base_h(q)
            while k <= depth * rows + 1.0:
                x, z = q.x + nx * k, q.y + nz * k
                if _street_bad(P, x, z) or not clear_of_roads(P, x, z, 0.0, 2.0 + w) and k > sw + 6.0: break
                # (a street that would have to climb out of the road's cutting, or down off its
                # embankment, steeper than 1 in 11)
                if abs(P.hgt(x, z) - y0) > 1.5 + 0.09 * (k - sw): break
                ok_to = k
                k += 3.0
            reach.append((s, q, (nx, nz), ok_to))
            s += su
        # the rows each side street reaches: whole blocks only
        for (s, q, (nx, nz), ok_to) in reach:
            n_rows = min(rows, int((ok_to + 1.0) // depth))
            if n_rows < 1: continue
            e = n_rows * depth
            # (a cul-de-sac with a turning head, unless a back street comes to meet it)
            P.road('%s %d' % (name, made), 'street', w, [(q.x, q.y, None), (q.x + nx * e, q.y + nz * e, None)], terminus='end')
            made += 1
        # back streets: along the spine at each row's depth, between the side streets that reach it
        for row in range(1, rows + 1):
            run = [x for x in reach if x[3] + 1.0 >= row * depth]
            if len(run) < 2: continue
            # (consecutive side streets only: a gap breaks the back street)
            groups = [[run[0]]]
            for x in run[1:]:
                if abs(x[0] - groups[-1][-1][0] - su) < 1.0: groups[-1].append(x)
                else: groups.append([x])
            for g in groups:
                if len(g) < 2: continue
                part = _sub(spine, g[0][0], g[-1][0])
                off = part.offset_curve(row * depth * side)
                if off.is_empty or off.geom_type != 'LineString': continue
                pts = list(off.coords)
                # (the offset curve keeps the spine's direction for a left offset only)
                if math.dist(pts[0], (g[0][1].x + g[0][2][0] * row * depth, g[0][1].y + g[0][2][1] * row * depth)) > math.dist(pts[-1], (g[0][1].x + g[0][2][0] * row * depth, g[0][1].y + g[0][2][1] * row * depth)):
                    pts = pts[::-1]
                P.road('%s %d' % (name, made), 'street', w, [(x, z, None) for x, z in pts])
                made += 1
    u = (spine.coords[-1][0] - spine.coords[0][0], spine.coords[-1][1] - spine.coords[0][1])
    ul = math.hypot(*u) or 1.0
    return {'c': (cx, cz), 'u': (u[0] / ul, u[1] / ul), 'r': r, 'kd': kd}

PROFILES = {}

def river_level(P, x, z, margin=0.0):
    """The water level of the river at (x, z) (within its width and a margin), or None: as
    iceland.gd river_at."""
    if not hasattr(P, '_rivers'):
        from shapely.geometry import LineString as _LS
        P._rivers = []
        for rv in P.rivers:
            pts = rv['p']
            P._rivers.append((_LS([(q[0], q[1]) for q in pts]), pts))
    from shapely.geometry import Point as _Pt
    best = None
    p = _Pt(x, z)
    for ls, pts in P._rivers:
        if ls.distance(p) > 60.0: continue
        for a, b in zip(pts, pts[1:]):
            abx, abz = b[0] - a[0], b[1] - a[1]
            L2 = abx * abx + abz * abz or 1e-6
            t = max(0.0, min(1.0, ((x - a[0]) * abx + (z - a[1]) * abz) / L2))
            d = math.hypot(x - a[0] - abx * t, z - a[1] - abz * t)
            w = a[3] + (b[3] - a[3]) * t + margin
            if d < w and (best is None or d < best[0]):
                best = (d, a[2] + (b[2] - a[2]) * t)
    return None if best is None else best[1]

def _houses_along(P, names, setback, step, rng, style):
    """Houses along the finished streets (those whose names start with one of `names`), facing
    them, each clear of every carriageway."""
    n = 0
    for rd in P.roads:
        if rd['k'] != 'street' or not any(rd['n'].startswith(nm) for nm in names): continue
        pts = [(q[0], q[1]) for q in rd['p']]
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
                    yaw = math.atan2(uz * side, -ux * side)
                    if style == 'concrete' and rng.random() < 0.55:
                        L2, D2 = rng.uniform(16, 24), rng.uniform(10, 12)
                        nx, nz = -uz * side, ux * side
                        cx, cz = x + nx * (D2 / 2 - 4), z + nz * (D2 / 2 - 4)
                        if not P.free(cx, cz, max(L2, D2) * 0.55) or not road_net.rect_clear(P, (cx, cz), (ux, uz), L2, D2, 0.8): continue
                        P.bld('apartment', (cx, cz), (ux, uz), L2, D2, rng.choice([2, 3, 3, 4]), rng.choice([0xe8e4dc, 0xd8d8d4, 0xc8d4dc, 0xe4dcc8, 0xb8c0c4]), 0x4a4e52, 8)
                        P.take(cx, cz, max(L2, D2) * 0.55)
                    else:
                        P.feat('house', x, z, yaw, v=rng.randrange(HOUSE_COLS))
                        P.take(x, z, 5.5)
                    n += 1
                t += step + rng.uniform(-1.5, 2.5)
    return n

def town(P, t, g):
    name, lon, lat, r, kd = t
    cx, cz = g['c']
    u = g['u']
    rng = random.Random(name)
    # the church first: in a block near the middle, clear of the streets
    for k in range(120):
        a = rng.uniform(0, math.tau); dd = rng.uniform(10, r * 0.8)
        x, z = cx + math.cos(a) * dd, cz + math.sin(a) * dd
        if _ok_house(P, x, z, 8.0):
            P.feat('church', x, z, math.atan2(u[1], u[0]) + math.pi / 2)
            P.take(x, z, 9.0)
            break
    n = _houses_along(P, [name + ' '], 9.0, 11.5, rng, 'concrete' if kd == 'town' and r > 50 else 'iron')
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

RVK_LM = {}

def reykjavik_streets(P):
    """The capital's streets: the old town's tight grid by the harbour (Laugavegur its middle
    street), Hringbraut along its south side (where Route 1 and Reykjanesbraut come in), the newer
    district's wider grid beyond, every street ending on another."""
    cx, cz, hz, bz, east, west = rvk_frame(P)
    P.rvk = (cx, cz, cx, hz)
    # the landmarks' ground first: no street through them
    LM = {'hallgrimskirkja': (cx + 120, hz + 100, 42, 30), 'harpa': (cx + 30, hz + 14, 32, 26), 'sunvoyager': (cx + 105, hz + 9, 8, 6),
          'perlan': (cx - 40, hz + 245, 30, 24), 'tjornin': (cx - 115, hz + 95, 30, 30)}
    def shore(x, z, lo, hi):
        for dd in range(0, 300, 4):
            for a in range(max(1, dd // 4)):
                ang = math.tau * a / max(1, dd // 4)
                px, pz = x + math.cos(ang) * dd, z + math.sin(ang) * dd
                if lo <= P.sd(px, pz) <= hi: return (px, pz)
        return (x, z)
    for k, lo, hi in [('harpa', 20, 30), ('sunvoyager', 4, 8)]:
        LM[k] = (*shore(LM[k][0], LM[k][1], lo, hi), LM[k][2], LM[k][3])
    for k, (x, z, r, sr) in LM.items():
        P.take(x, z, r)
        P.sites.append((x, z, sr))
    RVK_LM.update(LM)
    # Hringbraut, the boulevard
    P.road('Hringbraut', 'street', 3.4, [(west[0], west[1], None), (cx, bz, None), (east[0], east[1], None)])
    # the old town: along streets at bz-90, bz-62, bz-34 (Laugavegur the middle one), cross streets
    # every 30 m from the shore street down to Hringbraut
    c_old = (cx, bz - 62.0)
    _grid(P, 'Miðborg', c_old, (1.0, 0.0), 30.0, 28.0, (-3, 3), (-1, 1), 2.8, rename={('u', 0): 'Laugavegur'})
    for i in range(-3, 4):
        x = cx + i * 30.0
        P.road('Miðborg þvergata %d' % (i + 3), 'street', 2.8, [(x, bz - 62.0 + 28.0, None), (x, bz, None)])
    # the newer district south of Hringbraut: a 40 m grid, its cross streets starting on Hringbraut
    c_new = (cx, bz + 120.0)
    _grid(P, 'Reykjavík', c_new, (1.0, 0.0), 40.0, 40.0, (-4, 4), (-2, 2), 2.8)
    for i in range(-4, 5):
        x = cx + i * 40.0
        P.road('Reykjavík þvergata %d' % (i + 4), 'street', 2.8, [(x, bz, None), (x, bz + 40.0, None)])
    return {'c': (cx, cz), 'hz': hz, 'bz': bz}

def reykjavik(P, g):
    cx, cz = g['c']
    hz = g['hz']
    rng = random.Random('Reykjavík')
    LM = RVK_LM
    n = _houses_along(P, ['Miðborg', 'Laugavegur'], 8.5, 10.0, rng, 'iron')
    n += _houses_along(P, ['Reykjavík', 'Hringbraut'], 9.5, 11.0, rng, 'concrete')
    P.feat('hallgrimskirkja', LM['hallgrimskirkja'][0], LM['hallgrimskirkja'][1], -math.pi / 2)
    P.feat('harpa', LM['harpa'][0], LM['harpa'][1], 0.0)
    P.feat('sunvoyager', LM['sunvoyager'][0], LM['sunvoyager'][1], 0.3)
    P.feat('perlan', LM['perlan'][0], LM['perlan'][1], 0.0)
    P.feat('tjornin', LM['tjornin'][0], LM['tjornin'][1], 0.0)
    harbour(P, 'Reykjavík', cx, cz, 160, rng)
    P.label('Reykjavík', cx, cz, RVK_R + 60, 'Ísland')
    for k, nm, r in [('hallgrimskirkja', 'Hallgrímskirkja', 50), ('harpa', 'Harpa', 40), ('sunvoyager', 'Sólfar', 20), ('perlan', 'Perlan', 40), ('tjornin', 'Tjörnin', 30)]:
        P.label(nm, LM[k][0], LM[k][1], r, 'Reykjavík')
    print('  reykjavík: %d houses and blocks' % n)

# ====================================================================== the land's features
def lakes(P):
    for nm, lon, lat, rx, rz in [('Þingvallavatn', -21.15, 64.17, 60, 45), ('Mývatn', -17.0, 65.56, 45, 36), ('Lögurinn', -14.72, 65.16, 16, 70),
                                 ('Öskjuvatn', -16.76, 65.05, 26, 22), ('Kleifarvatn', -22.02, 63.93, 18, 30), ('Hvítárvatn', -20.0, 64.65, 30, 18),
                                 ('Bláa lónið', -22.5, 63.885, 16, 11)]:
        x, z = P.G(lon, lat)
        P.lakes.append([nm, round(x, 1), round(z, 1), rx, rz])
        P.take(x, z, max(rx, rz))
        if nm == 'Tjörnin': P.sites.append((x, z, max(rx, rz) + 4))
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
    # (and clear of the main roads by the size of what's built there)
    BUILT = {'geysir': 22, 'thingvellir': 30, 'greenhouses': 32, 'powerplant': 45, 'glaumbaer': 20, 'dc3': 10, 'lighthouse': 5,
             'hverir': 18, 'landmannalaugar': 22, 'reynisfjara': 14, 'eruption': 30}
    def snap(k, x, z):
        lo, hi = NEED.get(k, (-1e9, 1e9))
        rad = BUILT.get(k, 0)
        for dd in range(0, 700, 6):
            n = max(1, int(dd / 5))
            for a in range(n):
                ang = math.tau * a / n
                px, pz = x + math.cos(ang) * dd, z + math.sin(ang) * dd
                if not (lo <= P.sd(px, pz) <= hi) or (rad and not clear_of_roads(P, px, pz, rad, 2.0)): continue
                # (and out of the towns)
                if rad and any(math.dist((px, pz), TOWN_XZ.get(tt[0]) or P.G(tt[1], tt[2])) < tt[3] + rad + 10 for tt in TOWNS): continue
                return px, pz
        return x, z
    for k, lon, lat, yaw, nm, r in s:
        if k == 'airport':
            # (Hella's flats first, then the other wide flat places of the south)
            ap = None
            for slon, slat in [(lon, lat), (-20.75, 63.93), (-20.1, 63.68), (-18.6, 63.62), (-17.6, 63.86)]:
                ap = airfield_site(P, *at(slon, slat))
                if ap is not None: break
            if ap is None:
                print('  (no room for the airstrip)'); continue
            x, z, yaw = ap
            F(k, x, z, yaw, name=nm, fixed=True)
            u = (math.cos(yaw), math.sin(yaw))
            for t in range(-300, 301, 60): P.sites.append((x + u[0] * t, z + u[1] * t, 70.0))
            P.label(nm, x, z, r, 'Ísland')
            continue
        x, z = snap(k, *at(lon, lat))
        F(k, x, z, yaw, name=nm)
        P.take(x, z, r * 0.4)
        if k in BUILT: P.sites.append((x, z, BUILT[k] + 4))
        P.label(nm, x, z, r, 'Ísland')
    for r in P.rivers:
        for k, d in r['falls']:
            q = r['p'][k]
            nm = {'Hvítá': 'Gullfoss', 'Jökulsá á Fjöllum': 'Dettifoss', 'Skjálfandafljót': 'Goðafoss', 'Seljalandsá': 'Seljalandsfoss', 'Skógá': 'Skógafoss'}.get(r['n'], r['n'])
            P.label(nm, q[0], q[1], 50, 'Foss')

def airfield_site(P, x0, z0):
    """The airstrip's place: within a few hundred metres of where it's asked for, the flattest
    stretch of dry land 520 m long, its apron and terminal on one side, that crosses no road and
    isn't in a town. As iceland.gd _airfield builds it (strip 2 x 260 m, terminal 106 m off)."""
    hl = 260.0
    best = None
    for dyaw in range(-4, 5):
        yaw = dyaw * 0.12
        ux, uz = math.cos(yaw), math.sin(yaw)
        nx, nz = -uz, ux
        for ox in range(-20, 21):
            for oz in range(-12, 13):
                cx, cz = x0 + ox * 25.0, z0 + oz * 25.0
                hs = []
                ok = True
                for k in range(-5, 6):
                    for e in (-110.0, -70.0, -35.0, 0.0, 40.0, 80.0, 106.0, 130.0):
                        x = cx + ux * hl * k / 4.0 + nx * e
                        z = cz + uz * hl * k / 4.0 + nz * e
                        if P.sd(x, z) < 15.0 or not clear_of_roads(P, x, z, 0.0, 6.0):
                            ok = False; break
                        if abs(e) <= 80 and abs(k) <= 4: hs.append(P.hgt(x, z))
                    if not ok: break
                if not ok: continue
                if any(math.dist((cx, cz), TOWN_XZ.get(tt[0]) or P.G(tt[1], tt[2])) < tt[3] + 290 for tt in TOWNS): continue
                m = sum(hs) / len(hs)
                score = -math.sqrt(sum((v - m) ** 2 for v in hs) / len(hs)) - math.hypot(cx - x0, cz - z0) * 0.004
                if best is None or score > best[0]: best = (score, cx, cz, yaw)
    return None if best is None else best[1:]

def highland(P):
    """Cairns along the F-roads, and an orange hut half way along each, clear of the track."""
    F = P.feat
    rng = random.Random(7)
    for r in P.roads:
        if r['k'] != 'track' or not r['n'].startswith(('Kjölur', 'Sprengisandur', 'Landmannaleið', 'Öskjuleið')): continue
        pts = r['p']
        for a, b in zip(pts, pts[1:]):
            L = math.dist(a[:2], b[:2])
            if L < 0.5: continue
            t = rng.uniform(0, 30)
            while t < L:
                x = a[0] + (b[0] - a[0]) * t / L; z = a[1] + (b[1] - a[1]) * t / L
                ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
                side = 1 if rng.random() < 0.5 else -1
                cxz = (x - uz * 6 * side, z + ux * 6 * side)
                if clear_of_roads(P, cxz[0], cxz[1], 1.0, 0.8): F('cairn', cxz[0], cxz[1], rng.uniform(0, 6.28))
                t += rng.uniform(45, 70)
        mid = pts[len(pts) // 2]
        if clear_of_roads(P, mid[0] + 14, mid[1] + 10, 3.0, 1.0):
            F('hut', mid[0] + 14, mid[1] + 10, rng.uniform(0, 6.28), name=r['n'].split(' (')[0])

def farms(P):
    """Farms along the roads in the green country: a white house with a red roof, a big barn,
    white-wrapped bales; a horse paddock; sheep up the slopes."""
    F = P.feat
    rng = random.Random(11)
    n = 0
    for r in list(P.roads):
        if r['k'] != 'main': continue
        ls_r = LineString([(q[0], q[1]) for q in r['p']])
        t = rng.uniform(20, 140)
        while t < ls_r.length - 10:
            if True:
                q0 = ls_r.interpolate(t); q1 = ls_r.interpolate(t + 4.0)
                x, z = q0.x, q0.y
                L = math.hypot(q1.x - x, q1.y - z) or 1.0
                ux, uz = (q1.x - x) / L, (q1.y - z) / L
                side = 1 if rng.random() < 0.5 else -1
                off = rng.uniform(40, 80)
                fx, fz = x - uz * off * side, z + ux * off * side
                t += rng.uniform(120, 260)
                kd = P.kd(fx, fz)
                if kd not in (1, 2): continue
                if not _ok_house(P, fx, fz, 16.0): continue
                if any(math.dist((fx, fz), TOWN_XZ.get(tt[0]) or P.G(tt[1], tt[2])) < tt[3] + 60 for tt in TOWNS): continue
                # the track: from the yard's edge to the nearest point of the road, square on
                from shapely.geometry import Point as _Pt
                best = None
                for ls, w, k in P.road_lines:
                    if k not in ('main', 'street'): continue
                    dd = ls.distance(_Pt(fx, fz))
                    if best is None or dd < best[0]: best = (dd, ls)
                if best is None or best[0] > 120: continue
                j = best[1].interpolate(best[1].project(_Pt(fx, fz)))
                dx, dz = j.x - fx, j.y - fz
                dl = math.hypot(dx, dz) or 1.0
                start = (fx + dx / dl * 14.0, fz + dz / dl * 14.0)
                F('farm', fx, fz, math.atan2(dz, dx) - math.pi / 2 + rng.uniform(-0.2, 0.2), v=rng.randrange(HOUSE_COLS))
                P.take(fx, fz, 26.0)
                P.road('Heimreið %d' % n, 'track', 1.8, [(start[0], start[1], None), (j.x, j.y, None)], terminus='start')
                n += 1
    print('  farms: %d' % n)
    road_net.Net(P).rebuild_geom()

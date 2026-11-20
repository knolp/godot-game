"""Fyrisstad: a town grown era by era, the way Uppsala grew.

Every era adds to what is already there and has to fit around it: houses face the roads they
were built along, lanes wander off the old roads until they meet water, a house or another road,
the 1643 grid is laid over the medieval knot, the railway and the motorway knock down what is in
their way, the stone city replaces the wooden one block by block.

World coordinates of the game: x east, z south (north is -z). Output: growth.json.
"""
import json, math, random
import numpy as np
from matplotlib.path import Path

R = random.Random(1286)          # the year Uppsala got its town privileges, roughly
X0, X1, Z0, Z1 = -900.0, 260.0, 1150.0, 2260.0
RES = 2.0
W, H = int((X1 - X0) / RES), int((Z1 - Z0) / RES)

# ------------------------------------------------------------------ geometry
def v(a, b): return (b[0] - a[0], b[1] - a[1])
def L(a): return math.hypot(a[0], a[1])
def unit(a):
    l = L(a) or 1.0
    return (a[0] / l, a[1] / l)
def rot(a, t): return (a[0] * math.cos(t) - a[1] * math.sin(t), a[0] * math.sin(t) + a[1] * math.cos(t))

def resample(pts, step):
    out = [pts[0]]
    carry = 0.0
    for a, b in zip(pts, pts[1:]):
        d = L(v(a, b))
        if d == 0: continue
        t = step - carry
        while t <= d:
            out.append((a[0] + (b[0] - a[0]) * t / d, a[1] + (b[1] - a[1]) * t / d))
            t += step
        carry = d - (t - step)
    if L(v(out[-1], pts[-1])) > 0.5: out.append(pts[-1])
    return out

def chaikin(pts, n=2):
    for _ in range(n):
        q = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            q.append((0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]))
            q.append((0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1]))
        q.append(pts[-1])
        pts = q
    return pts

def wander(pts, amp, seed):
    """an old road: the anchor points, nudged sideways by smooth noise, smoothed"""
    rr = random.Random(seed)
    ph = [rr.random() * 6.28 for _ in range(3)]
    p = resample(pts, 12.0)
    out = []
    s = 0.0
    for i, q in enumerate(p):
        if 0 < i < len(p) - 1:
            t = unit(v(p[i - 1], p[i + 1]))
            n = (-t[1], t[0])
            k = amp * (math.sin(s / 61 + ph[0]) * 0.6 + math.sin(s / 23 + ph[1]) * 0.3 + math.sin(s / 11 + ph[2]) * 0.1)
            q = (q[0] + n[0] * k, q[1] + n[1] * k)
        out.append(q)
        s += 12.0
    return chaikin(out, 2)

def rect(c, u, w, d):
    n = (-u[1], u[0])
    hw, hd = w / 2, d / 2
    return [(c[0] + u[0] * sx * hw + n[0] * sy * hd, c[1] + u[1] * sx * hw + n[1] * sy * hd) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]

def centroid(pts): return (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))

def inside(poly, p): return Path(poly).contains_point(p)

# ------------------------------------------------------------------ the land
LAKE_C, LRX, LRZ = (-575.0, 1995.0), 245.0, 112.0
def shore(a, k=1.0):
    wob = 1 + 0.06 * math.sin(3 * a + 0.7) + 0.04 * math.sin(5 * a + 2.0)
    return (LAKE_C[0] + math.cos(a) * LRX * wob * k, LAKE_C[1] + math.sin(a) * LRZ * wob * k)
def lake_q(p):
    d = v(LAKE_C, p)
    a = math.atan2(d[1] / LRZ, d[0] / LRX)
    wob = 1 + 0.06 * math.sin(3 * a + 0.7) + 0.04 * math.sin(5 * a + 2.0)
    return math.hypot(d[0] / LRX, d[1] / LRZ) / wob

LAKE = [shore(2 * math.pi * i / 160) for i in range(160)]
ASNEN = [(-150 + math.cos(a) * 110, 1150 + math.sin(a) * 68) for a in np.linspace(0, 2 * math.pi, 60)]
FYRIS = wander([(-565, 1140), (-548, 1240), (-530, 1330), (-516, 1420), (-507, 1510), (-503, 1590), (-507, 1670), (-518, 1760), (-528, 1840), (-532, 1895)], 7.0, 3)
RIVER_W = 13.0
ESKER = [(-900, 1690), (-770, 1700), (-668, 1708), (-632, 1662), (-614, 1600), (-603, 1532)]

# existing game infrastructure (fixed geometry)
RAIL = [(-328, 1100), (-318, 1250), (-290, 1400), (-245, 1540), (-208, 1650), (-172, 1780), (-133, 1920), (-97, 2070), (-62, 2220), (-24, 2380)]
E4 = [(70, 1000), (60, 1150), (20, 1350), (40, 1560), (100, 1780), (120, 2000), (160, 2250), (200, 2500)]
RV23 = [(40, 1560), (-200, 1625), (-480, 1690), (-690, 1720), (-760, 1745), (-900, 1760)]
V9 = [(120, 2000), (-300, 2150), (-700, 2250), (-900, 2330)]
def railx(z):
    for a, b in zip(RAIL, RAIL[1:]):
        if a[1] <= z <= b[1]: return a[0] + (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1])
    return RAIL[-1][0]

# ------------------------------------------------------------------ state
roads = []       # dict(pts, w, kind, era, gone)
blds = []        # dict(pts, era, kind, gone)
parks = []       # dict(pts, kind, era, name)
labels = []      # dict(p, text, era, kind)
events = {}      # era -> [title, text]

water = np.zeros((H, W), bool)
road_m = np.zeros((H, W), bool)
bld_m = np.full((H, W), -1, np.int32)
res_m = np.zeros((H, W), bool)
touched = np.full((H, W), 9999, np.int32)   # the first era anything was built on each cell (trees go then)

def cells(poly, pad=0.0):
    xs = [p[0] for p in poly]; zs = [p[1] for p in poly]
    i0 = max(0, int((min(xs) - pad - X0) / RES)); i1 = min(W, int((max(xs) + pad - X0) / RES) + 2)
    j0 = max(0, int((min(zs) - pad - Z0) / RES)); j1 = min(H, int((max(zs) + pad - Z0) / RES) + 2)
    if i0 >= i1 or j0 >= j1: return np.zeros(0, int), np.zeros(0, int)
    ii, jj = np.meshgrid(np.arange(i0, i1), np.arange(j0, j1))
    cx = X0 + (ii + 0.5) * RES; cz = Z0 + (jj + 0.5) * RES
    m = Path(poly).contains_points(np.c_[cx.ravel(), cz.ravel()])
    return jj.ravel()[m], ii.ravel()[m]

def line_cells(pts, r):
    p = np.array(resample(pts, 1.0))
    out_j, out_i = [], []
    k = int(math.ceil(r / RES)) + 1
    for dj in range(-k, k + 1):
        for di in range(-k, k + 1):
            if math.hypot(di * RES, dj * RES) > r: continue
            i = ((p[:, 0] - X0) / RES).astype(int) + di
            j = ((p[:, 1] - Z0) / RES).astype(int) + dj
            ok = (i >= 0) & (i < W) & (j >= 0) & (j < H)
            out_i.append(i[ok]); out_j.append(j[ok])
    return np.concatenate(out_j), np.concatenate(out_i)

def at(p):
    i, j = int((p[0] - X0) / RES), int((p[1] - Z0) / RES)
    if not (0 <= i < W and 0 <= j < H): return None
    return j, i

# water
water[cells(LAKE)] = True
water[cells(ASNEN)] = True
water[line_cells(FYRIS, RIVER_W / 2)] = True

def free(poly, pad=1.0, allow_res=False, ignore_bld=False):
    big = poly
    if pad:
        c = centroid(poly)
        big = [(c[0] + (p[0] - c[0]) * 1.0 + unit(v(c, p))[0] * pad, c[1] + (p[1] - c[1]) + unit(v(c, p))[1] * pad) for p in poly]
    j, i = cells(big)
    if len(j) == 0: return False
    xs = [p[0] for p in poly]; zs = [p[1] for p in poly]
    if min(xs) < X0 + 4 or max(xs) > X1 - 4 or min(zs) < Z0 + 4 or max(zs) > Z1 - 4: return False
    if water[j, i].any() or road_m[j, i].any(): return False
    if not ignore_bld and (bld_m[j, i] >= 0).any(): return False
    if not allow_res and res_m[j, i].any(): return False
    return True

def add_bld(poly, era, kind, pad=1.0, allow_res=False, force=False, ignore_bld=False):
    if not force and not free(poly, pad, allow_res, ignore_bld): return False
    blds.append(dict(pts=[(round(x, 2), round(z, 2)) for x, z in poly], era=era, kind=kind, gone=None))
    c = cells(poly)
    bld_m[c] = len(blds) - 1
    touched[c] = np.minimum(touched[c], era)
    return True

def add_road(pts, w, kind, era, demolish=True):
    j, i = line_cells(pts, w / 2 + 1.0)
    if demolish:
        for b in set(bld_m[j, i].tolist()) - {-1}:
            if blds[b]["kind"] in ("cathedral", "castle"): continue
            remove_bld(b, era)
    roads.append(dict(pts=[(round(x, 2), round(z, 2)) for x, z in pts], w=w, kind=kind, era=era, gone=None))
    road_m[line_cells(pts, w / 2)] = True
    if kind != "path":
        c = line_cells(pts, w / 2 + 2.0)
        touched[c] = np.minimum(touched[c], era)
    return roads[-1]

def remove_bld(b, era):
    if blds[b]["gone"] is not None: return
    blds[b]["gone"] = era
    j, i = cells(blds[b]["pts"])
    m = bld_m[j, i] == b
    bld_m[j[m], i[m]] = -1

def demolish_in(poly, era, before=None, keep=("cathedral", "castle")):
    pth = Path(poly)
    for k, b in enumerate(blds):
        if b["gone"] is not None or b["kind"] in keep: continue
        if before is not None and b["era"] >= before: continue
        if pth.contains_point(centroid(b["pts"])): remove_bld(k, era)

def cut_roads_in(poly, era, kinds=None):
    """take the roads out of an area (the old lanes under the new grid); outside pieces stay"""
    pth = Path(poly)
    for r in list(roads):
        if r["gone"] is not None or (kinds and r["kind"] not in kinds): continue
        p = resample(r["pts"], 3.0)
        ins = pth.contains_points(np.array(p))
        if not ins.any(): continue
        r["gone"] = era
        cur = []
        for q, inn in zip(p, ins):
            if not inn: cur.append(q)
            elif len(cur) > 1:
                roads.append(dict(pts=cur, w=r["w"], kind=r["kind"], era=r["era"], gone=None)); cur = []
            else: cur = []
        if len(cur) > 1: roads.append(dict(pts=cur, w=r["w"], kind=r["kind"], era=r["era"], gone=None))
    rerast_roads()

def rerast_roads():
    road_m[:] = False
    for r in roads:
        if r["gone"] is None: road_m[line_cells(r["pts"], r["w"] / 2)] = True

def reserve(poly, kind, era, name=None):
    parks.append(dict(pts=poly, kind=kind, era=era, name=name))
    res_m[cells(poly)] = True

def point_on(pts, s):
    acc = 0.0
    for a, b in zip(pts, pts[1:]):
        d = L(v(a, b))
        if acc + d >= s and d > 0:
            t = (s - acc) / d
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), unit(v(a, b))
        acc += d
    return pts[-1], unit(v(pts[-2], pts[-1]))

def length(pts): return sum(L(v(a, b)) for a, b in zip(pts, pts[1:]))

# ------------------------------------------------------------------ builders
def frontage(r, era, kind, w=(7, 11), d=(7, 10), gap=(1, 4), setback=(1.5, 3.5), prob=0.85, sides=(-1, 1),
             region=None, s0=0.0, s1=None, jitter=0.06, pad=1.0, near=None):
    """houses along a road, facing it, each one a little different"""
    pts = r["pts"]
    tot = length(pts)
    s1 = tot if s1 is None else min(s1, tot)
    pth = Path(region) if region else None
    n_ok = 0
    for side in sides:
        s = s0 + R.uniform(0, 4)
        while s < s1:
            ww, dd = R.uniform(*w), R.uniform(*d)
            p, u = point_on(pts, s + ww / 2)
            n = (-u[1] * side, u[0] * side)
            off = r["w"] / 2 + R.uniform(*setback) + dd / 2
            c = (p[0] + n[0] * off, p[1] + n[1] * off)
            ok = R.random() < prob
            if ok and pth is not None and not pth.contains_point(c): ok = False
            if ok and near is not None and L(v(c, near[0])) > near[1]: ok = False
            placed = False
            if ok:
                uu = rot(u, R.gauss(0, jitter))
                placed = add_bld(rect(c, uu, ww, dd), era, kind, pad)
                if placed: n_ok += 1
            s += (ww + R.uniform(*gap)) if (placed or not ok) else 3.0
    return n_ok

def grow_lane(start, heading, era, maxlen=140, turn=0.12, step=5.0, region=None, w=4.0, kind="lane", minlen=30, clear=0.0, bulldoze=False):
    """a lane wandering off a road until it meets something; joins a road if it hits one"""
    pts = [start]
    h = heading
    pth = Path(region) if region else None
    joined = False
    entered = pth is None or pth.contains_point(start)
    for k in range(int(maxlen / step)):
        h += R.gauss(0, turn)
        q = (pts[-1][0] + math.cos(h) * step, pts[-1][1] + math.sin(h) * step)
        c = at(q)
        if c is None: break
        if pth is not None:
            if pth.contains_point(q): entered = True
            elif entered or k > 8: break
        dozing = bulldoze
        if water[c] or res_m[c] or (bld_m[c] >= 0 and not dozing): break
        # look a bit ahead for the side of a house
        ahead = at((q[0] + math.cos(h) * 4, q[1] + math.sin(h) * 4))
        if ahead and bld_m[ahead] >= 0 and not dozing: break
        if k > 3 and road_m[c]:
            if bulldoze:
                pts.append(q); continue       # a new street may cross a road near its start
            pts.append(q); joined = True; break
        if clear and k > 8 and not bulldoze:
            crowd = False
            for sd in (-1, 1):
                side = at((q[0] - math.sin(h) * clear * sd, q[1] + math.cos(h) * clear * sd))
                if side and road_m[side]: crowd = True
            if crowd: break
        pts.append(q)
    if length(pts) < minlen and not joined: return None
    if len(pts) < 3: return None
    return add_road(chaikin(pts, 1), w, kind, era, demolish=bulldoze)

def sprout(src_roads, n, era, region=None, near=None, maxlen=140, turn=0.12, kind="lane", lw=4.0, bkind="wood", **fr):
    made = []
    tries = 0
    if not src_roads: return made
    while len(made) < n and tries < n * 25:
        tries += 1
        r = R.choice(src_roads)
        tot = length(r["pts"])
        if tot < 30: continue
        p, u = point_on(r["pts"], R.uniform(10, tot - 10))
        if near and L(v(p, near[0])) > near[1]: continue
        if region and not inside(region, p) and L(v(p, centroid(region))) > 260: continue
        side = R.choice((-1, 1))
        h = math.atan2(u[1], u[0]) + side * (math.pi / 2 + R.gauss(0, 0.35))
        st = (p[0] + math.cos(h) * (r["w"] / 2 + 1.5), p[1] + math.sin(h) * (r["w"] / 2 + 1.5))
        c = at(st)
        if c is None or bld_m[c] >= 0 or water[c] or res_m[c]: continue
        lane = grow_lane(p, h, era, maxlen, turn, region=region, kind=kind, w=lw)
        if lane:
            made.append(lane)
            frontage(lane, era, bkind, region=fr.pop("fregion", None), **fr) if False else frontage(lane, era, bkind, **fr)
    return made

def suburb(region, era, bkind, entries, spacing=66.0, turn=0.045, cw=7.0, sw=5.5, lot=None, max_streets=60, both=True):
    """a residential area grown street by street: a collector road wanders in from an existing
    road, side streets leave it every `spacing` metres and gently curve, their own side streets
    leave them in turn; a street that runs into another one joins it, one that runs alongside
    another too closely stops (a cul-de-sac). Then houses along every street."""
    lot = lot or dict(w=(10, 12), d=(9, 11), gap=(3, 6), setback=(5, 7), prob=0.95, jitter=0.08)
    made = []
    pth = Path(region)
    for p, h in entries:
        c = grow_lane(p, h, era, maxlen=900, turn=turn * 0.7, region=region, kind="street", w=cw, minlen=40, clear=spacing * 0.42, bulldoze=True)
        if c: made.append(c)
    queue = list(made)
    while queue and len(made) < max_streets:
        st = queue.pop(0)
        tot = length(st["pts"])
        k = 0
        for d in np.arange(spacing * (0.9 + R.random() * 0.3), tot - 18, spacing * (0.95 + R.random() * 0.15)):
            p, u = point_on(st["pts"], d)
            for side in ((-1, 1) if both else (R.choice((-1, 1)),)):
                if len(made) >= max_streets: break
                h = math.atan2(u[1], u[0]) + side * math.pi / 2 + R.gauss(0, 0.1)
                probe = at((p[0] + math.cos(h) * 14, p[1] + math.sin(h) * 14))
                if probe is None or road_m[probe] or water[probe] or res_m[probe] or bld_m[probe] >= 0: continue
                if not pth.contains_point((p[0] + math.cos(h) * 14, p[1] + math.sin(h) * 14)): continue
                l = grow_lane(p, h, era, maxlen=320, turn=turn, region=region, kind="street", w=sw, minlen=34, clear=spacing * 0.42)
                if l:
                    made.append(l); queue.append(l)
    n = 0
    for st in made:
        n += frontage(st, era, bkind, region=region, **lot)
    print("  suburb", era, bkind, "streets", len(made), "houses", n, "collectors", sum(1 for m in made[:len(entries)]))
    return made, n

def farm(c, era, yaw=None):
    yaw = R.uniform(0, math.pi) if yaw is None else yaw
    u = (math.cos(yaw), math.sin(yaw)); n = (-u[1], u[0])
    for (a, b, w, d) in [(0, -9, 12, 6), (-9, 2, 6, 10), (8, 3, 7, 9), (0, 12, 14, 7)]:
        if R.random() < 0.85:
            add_bld(rect((c[0] + u[0] * a + n[0] * b, c[1] + u[1] * a + n[1] * b), rot(u, R.gauss(0, 0.08)), w, d), era, "farm", 0.5)

def grid(origin, ang, bw, bh, region, era, street_w=7.0, cut=True, skip=lambda i, j: False, kind="street"):
    """a regulated grid laid over the land, clipped to the region and stopping at water"""
    u = (math.cos(ang), math.sin(ang)); n = (-u[1], u[0])
    xs = [p[0] for p in region]; zs = [p[1] for p in region]
    R_ = math.hypot(max(xs) - min(xs), max(zs) - min(zs))
    pth = Path(region)
    if cut: cut_roads_in(region, era, kinds=("old", "lane"))
    lines = []
    for axis, (du, dn, span) in enumerate([(u, n, bh), (n, u, bw)]):
        for k in range(-int(R_ / span) - 1, int(R_ / span) + 2):
            base = (origin[0] + dn[0] * k * span, origin[1] + dn[1] * k * span)
            p = [(base[0] + du[0] * t, base[1] + du[1] * t) for t in np.arange(-R_, R_, 2.0)]
            ok = pth.contains_points(np.array(p))
            seg = []
            for q, o in zip(p, ok):
                c = at(q)
                if o and c is not None and not water[c]: seg.append(q)
                else:
                    if len(seg) > 8: lines.append(seg)
                    seg = []
            if len(seg) > 8: lines.append(seg)
    for l in lines: add_road([l[0], l[-1]], street_w, kind, era, demolish=True)
    blocks = []
    for i in range(-int(R_ / bw) - 1, int(R_ / bw) + 2):
        for j in range(-int(R_ / bh) - 1, int(R_ / bh) + 2):
            c = (origin[0] + u[0] * (i + 0.5) * bw + n[0] * (j + 0.5) * bh, origin[1] + u[1] * (i + 0.5) * bw + n[1] * (j + 0.5) * bh)
            corners = rect(c, u, bw - street_w - 4, bh - street_w - 4)
            if all(pth.contains_point(q) for q in corners) and not skip(i, j):
                cc = [at(q) for q in corners]
                if all(x is not None and not water[x] for x in cc):
                    blocks.append(dict(c=c, u=u, w=bw - street_w - 4, h=bh - street_w - 4, ij=(i, j)))
    return blocks

def block_houses(b, era, kind, depth=(8, 11), style="wood"):
    """wooden town: separate houses round the block edge; stone town: closed courtyard block"""
    c, u, w, h = b["c"], b["u"], b["w"], b["h"]
    n = (-u[1], u[0])
    for e, (eu, en, el, eo) in enumerate([(u, n, w, -h / 2), (u, n, w, h / 2), (n, u, h, -w / 2), (n, u, h, w / 2)]):
        dd = R.uniform(*depth)
        inn = 1 if eo < 0 else -1
        base = (c[0] + en[0] * (eo + inn * dd / 2), c[1] + en[1] * (eo + inn * dd / 2))
        if style == "stone":
            # one long building per side (the corners overlap: one closed block), sometimes a gap
            ln = el if e < 2 else el - 2 * dd
            if ln > 6:
                if R.random() < 0.15:
                    a = R.uniform(0.3, 0.6) * ln
                    for (s0, s1) in [(-ln / 2, -ln / 2 + a - 3), (-ln / 2 + a + 3, ln / 2)]:
                        if s1 - s0 > 6:
                            m = (s0 + s1) / 2
                            add_bld(rect((base[0] + eu[0] * m, base[1] + eu[1] * m), eu, s1 - s0, dd), era, kind, 0.0, ignore_bld=True)
                else:
                    add_bld(rect(base, eu, ln, dd), era, kind, 0.0, ignore_bld=True)
        else:
            s = -el / 2 + R.uniform(0, 3)
            while s < el / 2 - 5:
                ww = R.uniform(7, 13)
                ww = min(ww, el / 2 - s)
                if ww > 5 and R.random() < 0.8:
                    m = s + ww / 2
                    add_bld(rect((base[0] + eu[0] * m, base[1] + eu[1] * m), rot(eu, R.gauss(0, 0.03)), ww, dd * 0.85), era, kind, 0.0)
                s += ww + R.uniform(2, 6)

def big(c, ang, w, d, era, kind, pad=1.0, force=False):
    return add_bld(rect(c, (math.cos(ang), math.sin(ang)), w, d), era, kind, pad, force=force)

def tangent_ang(pts, p):
    best, ba = 1e9, 0.0
    for a, b in zip(pts, pts[1:]):
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        dd = L(v(m, p))
        if dd < best: best, ba = dd, math.atan2(b[1] - a[1], b[0] - a[0])
    return ba

def nearest_on(pts, p):
    best, bq = 1e9, pts[0]
    for q in resample(pts, 2.0):
        d = L(v(q, p))
        if d < best: best, bq = d, q
    return bq, best

def ev(era, title, text): events[era] = [title, text]
def lab(p, text, era, kind="place", gone=None): labels.append(dict(p=p, text=text, era=era, kind=kind, gone=gone))

# ================================================================== history
FORD_E, FORD_W = (-494.0, 1522.0), (-518.0, 1524.0)
old = {}

# ---- 1000: a farm hamlet by the ford over Fyrisån
ERA = 1000
ev(ERA, "Byn vid vadet", "Gårdar vid ett vad över Fyrisån. Fem gamla vägar möts här: norrut,\növer åsen västerut, mot Vaksala i öster och längs ån mot sjön.")
reserve([(-488, 1748), (-222, 1716), (-196, 1790), (-214, 1846), (-470, 1858), (-505, 1800)], "forest", 0, "Stadsskogen")
old["norr"] = add_road(wander([FORD_E, (-478, 1450), (-485, 1370), (-498, 1290), (-515, 1210), (-530, 1150)], 6, 11), 4.0, "old", ERA)
old["vaksala"] = add_road(wander([FORD_E, (-430, 1508), (-345, 1488), (-255, 1466), (-180, 1436), (-120, 1392), (-62, 1336), (0, 1296), (64, 1272)], 9, 12), 4.0, "old", ERA)
old["söder"] = add_road(wander([FORD_E, (-470, 1600), (-458, 1690), (-430, 1770), (-380, 1838), (-312, 1898), (-252, 1985), (-222, 2060), (-206, 2128)], 8, 13), 4.0, "old", ERA)
old["väster"] = add_road(wander([FORD_W, (-566, 1548), (-628, 1604), (-690, 1664), (-772, 1704), (-900, 1726)], 6, 14), 4.0, "old", ERA)
old["nordväst"] = add_road(wander([FORD_W, (-560, 1480), (-618, 1420), (-686, 1352), (-760, 1270), (-830, 1180)], 7, 15), 4.0, "old", ERA)
add_road([FORD_E, FORD_W], 4.0, "ford", ERA, demolish=False)
for c in [(-455, 1478), (-440, 1565), (-545, 1470), (-560, 1575), (-400, 1520), (-470, 1405), (-610, 1450), (-330, 1500)]:
    farm(c, ERA)
big((-560, 1508), 0.0, 14, 7, ERA, "church")
lab(FORD_E, "vadet", ERA, gone=1270)

# ---- 1270: cathedral, market, the medieval town
ERA = 1270
ev(ERA, "Domkyrkan och torget", "Domkyrkan byggs på västra stranden, en bro ersätter vadet.\nKöpstaden växer kring torget öster om ån: smala tomter,\ngränder som slingrar sig mellan gårdarna.")
for k, b in list(enumerate(blds)):
    if b["kind"] == "church": remove_bld(k, ERA)
cdx, cdz = -575.0, 1512.0
cath = [(cdx - 40, cdz - 8), (cdx + 30, cdz - 8), (cdx + 30, cdz - 4), (cdx + 39, cdz), (cdx + 30, cdz + 4), (cdx + 30, cdz + 8), (cdx + 7, cdz + 8), (cdx + 7, cdz + 21),
        (cdx - 7, cdz + 21), (cdx - 7, cdz + 8), (cdx - 40, cdz + 8)]
cath = [(x, z) for x, z in cath]
demolish_in([(cdx - 60, cdz - 30), (cdx + 50, cdz - 30), (cdx + 50, cdz + 35), (cdx - 60, cdz + 35)], ERA)
add_bld(cath + [(cdx - 7, cdz - 8), (cdx - 7, cdz - 21), (cdx + 7, cdz - 21), (cdx + 7, cdz - 8)][:0], ERA, "cathedral", force=True)
add_bld([(cdx - 7, cdz - 21), (cdx + 7, cdz - 21), (cdx + 7, cdz - 8), (cdx - 7, cdz - 8)], ERA, "cathedral", force=True)
for tz in (-9, 9): add_bld(rect((cdx - 46, cdz + tz), (1, 0), 11, 10), ERA, "cathedral", force=True)
lab((cdx, cdz - 30), "Domkyrkan", ERA, "landmark")
for r in roads:
    if r["kind"] == "ford": r["kind"] = "bridge"; r["w"] = 6.0
TORG = [(-478, 1500), (-430, 1494), (-418, 1538), (-470, 1548)]
reserve(TORG, "square", ERA, "Torget")
core = (FORD_E, 230.0)
for nm in ("norr", "vaksala", "söder"):
    frontage(old[nm], ERA, "wood", w=(6, 9), d=(8, 12), gap=(0.5, 2.5), prob=0.9, near=core)
frontage(old["väster"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 6), prob=0.7, near=(FORD_W, 120))
frontage(old["nordväst"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 6), prob=0.7, near=(FORD_W, 130))
lanes = sprout([old["norr"], old["vaksala"], old["söder"]], 16, ERA, near=(FORD_E, 210), maxlen=110, turn=0.16,
               bkind="wood", w=(6, 9), d=(7, 10), gap=(1, 3), prob=0.85)
sprout(lanes, 8, ERA, near=(FORD_E, 230), maxlen=70, turn=0.18, bkind="wood", w=(6, 9), d=(7, 10), gap=(1, 3), prob=0.8)
# the clergy round the cathedral and the river mill
west_lane = add_road(wander([FORD_W, (-545, 1490), (-590, 1482), (-630, 1500), (-640, 1540), (-612, 1560), (-566, 1548)], 2, 21), 4.0, "lane", ERA, demolish=False)
frontage(west_lane, ERA, "wood", w=(8, 12), d=(8, 11), gap=(3, 7), prob=0.75)
big((-528, 1395), tangent_ang(FYRIS, (-528, 1395)), 12, 8, ERA, "mill")
lab((-445, 1520), "Torget", ERA, gone=1643)

# ---- 1550: the castle on the ridge, the town spreads along the roads
ERA = 1550
ev(ERA, "Slottet på åsen", "Slottet byggs på rullstensåsen ovanför domkyrkan.\nStaden växer längs landsvägarna: Svartbäcken norrut,\nhantverkare utanför tullarna.")
castle = [(-652, 1592), (-596, 1592), (-596, 1606), (-608, 1606), (-608, 1624), (-652, 1624)]
demolish_in([(-670, 1580), (-580, 1580), (-580, 1640), (-670, 1640)], ERA)
add_bld(castle, ERA, "castle", force=True)
add_bld(rect((-600, 1600), (1, 0), 12, 12), ERA, "castle", force=True)
slottsb = add_road(wander([(-566, 1548), (-590, 1570), (-606, 1588)], 1, 31), 4.0, "lane", ERA, demolish=False)
lab((-625, 1640), "Slottet", ERA, "landmark")
frontage(old["norr"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(1, 4), prob=0.85, s0=0, s1=260)
frontage(old["vaksala"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 5), prob=0.75, s0=0, s1=200)
frontage(old["söder"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 5), prob=0.7, s0=0, s1=150)
frontage(old["nordväst"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 6), prob=0.7, s0=0, s1=180)
sprout([old["norr"]], 6, ERA, near=((-490, 1380), 120), maxlen=80, turn=0.15, bkind="wood", w=(6, 9), d=(7, 9), gap=(1, 3))
sprout([old["vaksala"], old["söder"]], 6, ERA, near=(FORD_E, 280), maxlen=90, turn=0.15, bkind="wood", w=(6, 9), d=(7, 9), gap=(1, 3))
lab((-470, 1350), "Svartbäcken", ERA)

# ---- 1643: the grid plan over the east bank
ERA = 1643
ev(ERA, "Stadsplanen", "Den nya stadsplanen lägger ett rutnät över östra stranden. Gränderna\nförsvinner, tomterna mäts upp på nytt och torget blir fyrkantigt.\nVästra stranden kring domkyrkan behåller sina krokiga gator.")
GRID_REG = [(-497, 1442), (-405, 1436), (-305, 1432), (-302, 1560), (-310, 1655), (-405, 1676), (-494, 1690), (-496, 1600)]
GANG = math.radians(-4)
GORG = (-494.0, 1444.0)
demolish_in(GRID_REG, ERA)
res_m[cells(TORG)] = False
parks[:] = [p for p in parks if p["kind"] != "square"]
blocks_1643 = grid(GORG, GANG, 52, 47, GRID_REG, ERA, street_w=8.0)
u = (math.cos(GANG), math.sin(GANG)); n = (-u[1], u[0])
TI, TJ = 1, 1
torg_b = None
for b in blocks_1643:
    if b["ij"] == (TI, TJ):
        torg_b = b
        reserve(rect(b["c"], u, b["w"], b["h"]), "square", ERA, "Stora torget")
        lab(b["c"], "Stora\ntorget", ERA)
for b in blocks_1643:
    if b is torg_b: continue
    block_houses(b, ERA, "wood", depth=(8, 11), style="wood")
# old roads meet the grid: connectors from their cut ends to the nearest grid street
def reconnect(era, region, max_d=40):
    ends = []
    for r in roads:
        if r["gone"] is None and r["kind"] in ("old", "lane"):
            for e in (r["pts"][0], r["pts"][-1]):
                if L(v(e, centroid(region))) < 260: ends.append(e)
    streets = [r for r in roads if r["gone"] is None and r["kind"] == "street" and r["era"] == era]
    for e in ends:
        best, bq = 1e9, None
        for s in streets:
            q, d = nearest_on(s["pts"], e)
            if d < best: best, bq = d, q
        if bq and 2 < best < max_d: add_road([e, bq], 4.0, "lane", era, demolish=True)
reconnect(ERA, GRID_REG)
reserve([(-602, 1632), (-548, 1632), (-546, 1690), (-600, 1694)], "garden", ERA, "Botaniska trädgården")
frontage(old["väster"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 5), prob=0.7, s0=0, s1=260)

# ---- 1702: the great fire — the wooden centre burns and is rebuilt on the same grid
ERA = 1702
ev(ERA, "Stora branden", "Stora branden 1702: tre fjärdedelar av trästaden brinner.\nDen byggs upp igen på rutnätet, glesare, med fler gårdar av sten.")
burn = [(-500, 1440), (-330, 1430), (-320, 1600), (-500, 1620)]
burnt = [k for k, b in enumerate(blds) if b["gone"] is None and b["kind"] in ("wood",) and inside(burn, centroid(b["pts"]))]
for k in burnt: remove_bld(k, ERA)
for b in blocks_1643:
    if b is torg_b: continue
    if inside(burn, b["c"]):
        block_houses(b, ERA, "wood", depth=(9, 12), style="wood")

# ---- 1866: the railway
ERA = 1866
ev(ERA, "Järnvägen", "Stambanan når staden. Stationen hamnar i stadens östra kant,\nrutnätet förlängs fram till spåret och industrierna\n(kvarn, bryggeri, verkstäder) lägger sig söder om stationen.")
rail_r = add_road(RAIL, 10.0, "rail", ERA)
st_z = 1505.0; st = (railx(st_z) - 24, st_z)
big(st, math.radians(-73), 46, 12, ERA, "station", force=True)
lab((st[0] - 30, st[1] - 25), "Stationen", ERA, "landmark", gone=2010)
EXT = [(-305, 1432), (railx(1432) - 18, 1432), (railx(1640) - 18, 1640), (-308, 1650), (-302, 1560)]
blocks_ext = grid(GORG, GANG, 52, 47, EXT, ERA, street_w=8.0, cut=True)
for b in blocks_ext: block_houses(b, ERA, "wood", depth=(9, 12), style="wood")
reconnect(ERA, EXT, 50)
for k, (c, w_, d_) in enumerate([((-395, 1712), 48, 22), ((-330, 1700), 30, 26), ((-270, 1694), 40, 18), ((-455, 1722), 36, 16), ((-250, 1660), 26, 16)]):
    big(c, GANG + R.gauss(0, 0.05), w_, d_, ERA, "industry")
lab((-330, 1725), "Kungsängen", ERA)
frontage(old["söder"], ERA, "wood", w=(8, 11), d=(7, 9), gap=(2, 5), prob=0.7, s0=120, s1=320)
# a road under the tracks
frontage(old["vaksala"], ERA, "wood", w=(8, 11), d=(7, 9), gap=(3, 7), prob=0.6, s0=150, s1=380)

# ---- 1900: the stone city, Luthagen, Kåbo garden city
ERA = 1900
ev(ERA, "Stenstaden", "Trähusen i centrum ersätts av stenhus i 4–5 våningar runt gårdar.\nLuthagen planeras på ny ledd längs vägen mot nordväst,\nvillastaden Kåbo slingrar sig längs åsen mot sjön.")
for b in blocks_1643 + blocks_ext:
    if b is torg_b: continue
    if R.random() < 0.92:
        demolish_in(rect(b["c"], b["u"], b["w"] + 2, b["h"] + 2), ERA)
        block_houses(b, ERA, "stone", depth=(10, 13), style="stone")
LUT_REG = [(-560, 1462), (-532, 1405), (-524, 1330), (-600, 1300), (-700, 1300), (-720, 1380), (-690, 1455), (-640, 1470)]
lang = tangent_ang(old["nordväst"]["pts"], (-640, 1400))
lut_blocks = grid((-560.0, 1452.0), lang, 48, 44, LUT_REG, ERA, street_w=8.0, cut=True)
for b in lut_blocks:
    if L(v(b["c"], (-560, 1440))) < 110: block_houses(b, ERA, "stone", depth=(10, 12), style="stone")
    else: block_houses(b, ERA, "villa_old", depth=(9, 11), style="wood")
reconnect(ERA, LUT_REG, 45)
lab((-640, 1330), "Luthagen", ERA)
# Svartbäcken: denser along the north road, a few stone houses
frontage(old["norr"], ERA, "stone", w=(14, 24), d=(10, 12), gap=(1, 3), prob=0.6, s0=60, s1=260, setback=(0.5, 1.5))
# Kåbo: garden-city curves between the ridge and the lake
KABO = [(-790, 1722), (-640, 1714), (-560, 1700), (-540, 1800), (-560, 1858), (-700, 1880), (-800, 1812)]
ents = []
for sd in (150, 260):
    p, uu = point_on(old["väster"]["pts"], sd)
    ents.append((p, math.pi / 2 + 0.25))
suburb(KABO, ERA, "villa_old", ents, spacing=66, turn=0.07, lot=dict(w=(10, 13), d=(9, 12), gap=(4, 8), setback=(6, 8), prob=0.95, jitter=0.12))
# egnahem north of Svartbäcken, between the river and the railway
EGN = [(-505, 1165), (-345, 1165), (-318, 1250), (-310, 1318), (-470, 1322), (-500, 1300)]
p, _ = nearest_on(old["norr"]["pts"], (-500, 1205))
suburb(EGN, ERA, "villa_old", [(p, 0.35), (nearest_on(old["norr"]["pts"], (-500, 1290))[0], -0.1)], spacing=66, turn=0.06, lot=dict(w=(9, 12), d=(9, 11), gap=(3, 6), setback=(5, 7), prob=0.95, jitter=0.08))
lab((-410, 1220), "Tuna egnahem", ERA)
lab((-670, 1790), "Kåbo", ERA)

# ---- 1950: folkhemmet: Norby and Eriksberg in the west
ERA = 1950
ev(ERA, "Folkhemmet", "Bostadsbristen byggs bort: trevåningshus i park i Norby längs\nvägen mot nordväst, egnahem och villor i Eriksberg på åsens sluttning.")
NORBY = [(-900, 1175), (-760, 1175), (-700, 1290), (-712, 1380), (-745, 1470), (-900, 1480)]
p, uu = point_on(old["nordväst"]["pts"], 230)
suburb(NORBY, ERA, "flats_low", [(p, math.pi * 0.95)], spacing=74, turn=0.05, cw=7.0,
       lot=dict(w=(24, 32), d=(10, 11), gap=(10, 16), setback=(8, 11), prob=0.9, jitter=0.05))
lab((-820, 1330), "Norby", ERA)
ERIK = [(-900, 1492), (-745, 1482), (-700, 1540), (-676, 1610), (-720, 1676), (-900, 1700)]
p, uu = point_on(old["väster"]["pts"], 215)
suburb(ERIK, ERA, "villa", [(p, -math.pi * 0.62)], spacing=66, turn=0.07,
       lot=dict(w=(10, 13), d=(9, 11), gap=(3, 6), setback=(5, 7), prob=0.95, jitter=0.1))
lab((-800, 1590), "Eriksberg", ERA)

# ---- 1930: summer cottages on Ekoln
ERA = 1930
ev(ERA, "Sommarnöjen", "Stadsborna bygger sommarstugor längs Ekolns stränder.\nStigar går ner till vattnet där Sunnersta senare växer fram.")
for a in np.linspace(-1.15, 0.55, 26):
    if R.random() < 0.65:
        c = shore(a + R.gauss(0, 0.02), 1.09 + R.random() * 0.05)
        t = (-math.sin(a) * LRX, math.cos(a) * LRZ)
        add_bld(rect(c, rot(unit(t), R.gauss(0, 0.25)), R.uniform(6, 8), R.uniform(5, 6)), ERA, "cottage", 1.0)
lab(shore(-0.3, 1.25), "sommarstugor", ERA, gone=1985)

# ---- 1965: E4, Riksväg 23, Gränby (ABC), Boländerna, city renewal
ERA = 1965
ev(ERA, "Miljonprogrammet", "E4 och Riksväg 23 dras förbi staden. Gränby byggs som ABC-stad\npå åkrarna vid Vaksalavägen: centrum, punkthus, lamellhus, radhus,\nbilfritt innanför ringleden. Boländerna blir arbetsplatsområde.\nCityomvandlingen river några kvarter vid torget.")
add_road(E4, 18.0, "motorway", ERA)
add_road(RV23, 10.0, "main", ERA)
add_road(V9, 10.0, "main", ERA)
# Gränby: centrum on the old Vaksala road, a ring road bent round the land, slabs in combs
GC, _ = nearest_on(old["vaksala"]["pts"], (-118, 1380))
gang = tangent_ang(old["vaksala"]["pts"], GC)
ring = []
for a in np.linspace(0, 2 * math.pi, 90, endpoint=False):
    rr = 1 + 0.08 * math.sin(2 * a + 0.6) + 0.05 * math.sin(3 * a + 1.9)
    q = rot((math.cos(a) * 112 * rr, math.sin(a) * 86 * rr), gang)
    ring.append((GC[0] + q[0], GC[1] + q[1]))
ring.append(ring[0])
GR_REG = ring[:-1]
demolish_in(GR_REG, ERA)
cut_roads_in(GR_REG, ERA, kinds=("lane", "old"))
add_road(ring, 9.0, "ring", ERA)
big(GC, gang, 58, 34, ERA, "centrum", pad=0.5, force=True)
sq = rot((0, 30), gang)
reserve(rect((GC[0] + sq[0], GC[1] + sq[1]), (math.cos(gang), math.sin(gang)), 36, 16), "square", ERA, "Gränby torg")
lab((GC[0], GC[1] - 4), "Gränby\ncentrum", ERA, "landmark")
for k in range(7):
    a = k / 7 * 2 * math.pi + 0.3
    q = rot((math.cos(a) * 52, math.sin(a) * 42), gang)
    big((GC[0] + q[0], GC[1] + q[1]), gang + a, 13, 13, ERA, "punkthus", pad=2.0)
for ring_k, rad in enumerate((0.58, 0.74, 0.88)):
    nk = (12, 16, 20)[ring_k]
    for k in range(nk):
        a = k / nk * 2 * math.pi + ring_k * 0.13
        q = rot((math.cos(a) * 112 * rad, math.sin(a) * 86 * rad), gang)
        tang = gang + a + math.pi / 2 + (0.0 if (k + ring_k) % 4 else math.pi / 2)
        big((GC[0] + q[0], GC[1] + q[1]), tang, R.uniform(24, 34), 10, ERA, "lamell", pad=2.0)
# cul-de-sacs with parking from the ring, paths from centrum
for a in (0.7, 2.0, 3.6, 5.0):
    p0 = rot((math.cos(a) * 112, math.sin(a) * 86), gang)
    p1 = rot((math.cos(a) * 80, math.sin(a) * 62), gang)
    add_road([(GC[0] + p0[0], GC[1] + p0[1]), (GC[0] + p1[0], GC[1] + p1[1])], 6.0, "street", ERA, demolish=True)
for a in (0.0, 1.57, 3.14, 4.71):
    p0 = rot((math.cos(a) * 34, math.sin(a) * 22), gang)
    p1 = rot((math.cos(a) * 150, math.sin(a) * 120), gang)
    roads.append(dict(pts=[(GC[0] + p0[0], GC[1] + p0[1]), (GC[0] + p1[0], GC[1] + p1[1])], w=3.0, kind="path", era=ERA, gone=None))
# radhus outside the ring: short curving streets, rows of houses
reserve([(GC[0] - 140, 1218), (GC[0] + 120, 1218), (GC[0] + 130, 1262), (GC[0] - 152, 1268)], "park", ERA, "Gränbyparken")
ring_r = [r for r in roads if r["kind"] == "ring" and r["era"] == ERA][0]
GR_OUT = [(railx(1270) + 22, 1270), (-28, 1270), (-30, 1462), (railx(1462) + 22, 1462)]
frontage(ring_r, ERA, "radhus", w=(24, 32), d=(8, 9), gap=(3, 6), setback=(5, 7), prob=0.95, jitter=0.03, region=GR_OUT)
for a_ in (0.35, 1.2, 2.6, 3.5, 4.4, 5.7):
    p0 = rot((math.cos(a_) * 112, math.sin(a_) * 86), gang)
    p = (GC[0] + p0[0], GC[1] + p0[1])
    l = grow_lane(p, gang + a_, ERA, maxlen=80, turn=0.05, region=GR_OUT, kind="street", w=5.0, minlen=25)
    if l: frontage(l, ERA, "radhus", w=(24, 32), d=(8, 9), gap=(3, 6), setback=(4, 6), prob=0.95, jitter=0.03, region=GR_OUT)
# Boländerna: work between the railway and the E4
bol_st = add_road(wander([(railx(1560) + 30, 1560), (-120, 1548), (-40, 1530), (28, 1515)], 4, 41), 9.0, "street", ERA)
bol_st2 = add_road(wander([(-150, 1548), (-140, 1500), (-90, 1470)], 3, 42), 7.0, "street", ERA)
for r in (bol_st, bol_st2):
    frontage(r, ERA, "industry", w=(30, 60), d=(22, 36), gap=(8, 16), setback=(8, 12), prob=0.95, jitter=0.02)
lab((-80, 1585), "Boländerna", ERA)
# city renewal: big modern blocks near the square replace stone ones
ren = [b for b in blocks_1643 if b is not torg_b and L(v(b["c"], torg_b["c"])) < 75][:3]
for b in ren:
    demolish_in(rect(b["c"], b["u"], b["w"] + 2, b["h"] + 2), ERA)
    big(b["c"], GANG, b["w"] - 4, b["h"] - 6, ERA, "modern", pad=0.0)

# ---- 1975: Sävja: radhus and villas between the railway and the E4
ERA = 1975
ev(ERA, "Radhusåren", "Småhus för barnfamiljer: radhus och kedjehus i Sävja söder om\nRiksväg 23, mellan banan och E4, med gångvägar till skolan.")
SAV = [(railx(1660) + 26, 1650), (-60, 1612), (30, 1592), (70, 1700), (92, 1800), (100, 1900), (railx(1900) + 26, 1900), (railx(1780) + 26, 1780)]
ents = [(nearest_on(RV23, (-90, 1610))[0], math.pi / 2), (nearest_on(RV23, (10, 1585))[0], math.pi / 2 + 0.2)]
suburb(SAV, ERA, "radhus", ents, spacing=66, turn=0.06, cw=7.0, sw=5.0,
       lot=dict(w=(22, 34), d=(8, 9), gap=(3, 5), setback=(4, 6), prob=0.95, jitter=0.04), max_streets=40)
big((-40, 1760), 0.3, 40, 22, ERA, "school", pad=2.0)
lab((10, 1760), "Sävja", ERA)

# ---- 1985: Sunnersta's villas
ERA = 1985
ev(ERA, "Villastaden Sunnersta", "Sommarstugorna blir villor och nya villagator följer stranden\ni bågar. Första raden har sjötomt och egen brygga, badet blir\nkommunalt. Stadsskogen sparas som grön kil mellan stad och sjö.")
SUN_REG = [shore(a, 1.02) for a in np.linspace(-1.3, 0.62, 30)] + [(railx(2112) - 24, 2112), (railx(1866) - 24, 1866), (-470, 1862)]
SUN_REG_ARC = [shore(a, 0.9) for a in np.linspace(-1.3, 0.62, 30)] + [(railx(2100) - 24, 2100), (railx(1866) - 24, 1866), (-470, 1858)]
sun_roads = []
def shore_off(a0, a1, d, n=60):
    """a line at a constant distance from the shore, outwards"""
    out = []
    for a in np.linspace(a0, a1, n):
        p = shore(a); q0 = shore(a - 0.01); q1 = shore(a + 0.01)
        t = unit(v(q0, q1)); nn = (t[1], -t[0])
        if (p[0] + nn[0] - LAKE_C[0]) ** 2 / LRX ** 2 + (p[1] + nn[1] - LAKE_C[1]) ** 2 / LRZ ** 2 < (p[0] - LAKE_C[0]) ** 2 / LRX ** 2 + (p[1] - LAKE_C[1]) ** 2 / LRZ ** 2:
            nn = (-nn[0], -nn[1])
        out.append((p[0] + nn[0] * d, p[1] + nn[1] * d))
    return chaikin(out, 2)
for k, dd in enumerate((32, 76, 120, 164)):
    a0, a1 = -1.18 + k * 0.05, 0.52 - k * 0.03
    pts = wander(shore_off(a0, a1, dd), 2.5, 50 + k)
    # only the part inside Sunnersta (the outer arcs would run into the forest and past Väg 9)
    keep = Path(SUN_REG_ARC).contains_points(np.array(pts))
    runs, cur = [], []
    for q, kk_ in zip(pts, keep):
        if kk_: cur.append(q)
        else:
            if cur: runs.append(cur); cur = []
    if cur: runs.append(cur)
    pts = max(runs, key=len)
    sun_roads.append(add_road(pts, 6.0, "street", ERA, demolish=True))
for a in (-0.9, -0.35, 0.2):
    sp = [shore_off(a, a + 0.001, 32, 2)[0], shore_off(a, a + 0.001, 164, 2)[0]]
    add_road(wander(sp, 2, int(a * 100) + 70), 6.0, "street", ERA, demolish=True)
for r in sun_roads:
    frontage(r, ERA, "villa", w=(10, 12), d=(9, 11), gap=(3, 6), setback=(5, 7), prob=0.95, jitter=0.12, region=SUN_REG)
frontage(old["söder"], ERA, "villa", w=(10, 12), d=(9, 11), gap=(5, 9), setback=(5, 7), prob=0.85, jitter=0.15, region=SUN_REG)

jetties = []
for a in np.linspace(-1.05, 0.45, 15):
    jetties.append([shore(a, 1.0), shore(a, 0.955)])
reserve([shore(a, k) for a, k in [(-0.95, 1.0), (-0.55, 1.0), (-0.55, 1.12), (-0.95, 1.12)]], "beach", ERA, "Sunnerstabadet")
cen_s = nearest_on(old["söder"]["pts"], (-215, 1975))[0]
big((cen_s[0] + 22, cen_s[1]), 1.2, 24, 16, ERA, "centrum", pad=1.0)
big((cen_s[0] + 22, cen_s[1] + 34), 1.2, 30, 16, ERA, "school", pad=1.0)
lab((-210, 2085), "Sunnersta", ERA)

# ---- 2010: the town densifies
ERA = 2010
ev(ERA, "Förtätning", "Resecentrum byggs vid stationen. Kungsängens industrier blir\nbostadskvarter, Gränby centrum byggs ut, och nya hus fyller\nluckorna längs de gamla vägarna.")
for k, b in list(enumerate(blds)):
    if b["gone"] is None and b["kind"] == "station": remove_bld(k, ERA)
big(st, math.radians(-73), 70, 16, ERA, "station", force=True)
lab((st[0] - 30, st[1] - 25), "Resecentrum", ERA, "landmark")
for k, b in list(enumerate(blds)):
    if b["gone"] is None and b["kind"] == "industry" and b["era"] == 1866 and centroid(b["pts"])[1] > 1680:
        c = centroid(b["pts"]); remove_bld(k, ERA)
        big(c, GANG, 34, 12, ERA, "flats", pad=0.5)
        big((c[0], c[1] + 18), GANG, 34, 12, ERA, "flats", pad=0.5)
for k, b in list(enumerate(blds)):
    if b["gone"] is None and b["kind"] == "centrum" and L(v(centroid(b["pts"]), GC)) < 5:
        remove_bld(k, ERA)
        big(GC, gang, 78, 40, ERA, "centrum", force=True)
frontage(old["vaksala"], ERA, "flats", w=(22, 30), d=(11, 13), gap=(6, 12), prob=0.6, s0=60, s1=220)
frontage(old["norr"], ERA, "flats", w=(20, 28), d=(11, 13), gap=(6, 12), prob=0.4, s0=150, s1=330)

# ------------------------------------------------------------------ trees
# forest everywhere the land is not farmed: farmland round the old town and on the fertile plain
# to the south; trees go when something is built where they stand. Gardens get their own trees.
TR = random.Random(7)
def farmland(p):
    d = v((-500, 1520), p); ang = math.atan2(d[1], d[0])
    edge = 300 + 70 * math.sin(3 * ang + 0.8) + 40 * math.sin(5 * ang + 2.1) + 25 * math.sin(p[0] / 37) * math.sin(p[1] / 29)
    if L(d) < edge: return True
    if L(v(p, (-500, 1520))) < edge + 90 and math.sin(p[0] / 53 + 0.7) * math.sin(p[1] / 47 + 1.3) > 0.35: return True
    if p[1] > 2120: return True
    n = math.sin(p[0] / 97 + 1.3) * math.sin(p[1] / 83 + 0.4) + 0.5 * math.sin(p[0] / 41 + p[1] / 57)
    return n > 0.55
trees = []
for k in range(26000):
    p = (TR.uniform(X0, X1), TR.uniform(Z0, Z1))
    c = at(p)
    if c is None or water[c]: continue
    in_res = res_m[c]
    forest = any(pk["kind"] == "forest" and inside(pk["pts"], p) for pk in parks) if in_res else False
    if not forest and farmland(p): continue
    if in_res and not forest: continue
    if road_m[c] and touched[c] < 9999 and False: continue
    trees.append([round(p[0], 1), round(p[1], 1), int(touched[c]) if touched[c] < 9999 else None, round(TR.uniform(2.6, 4.2), 1)])
for b in blds:
    if b["kind"] not in ("villa", "villa_old", "radhus", "flats_low", "lamell", "cottage"): continue
    c = centroid(b["pts"])
    for _ in range(2 if b["kind"] in ("villa", "villa_old", "cottage") else 3):
        a = TR.uniform(0, 2 * math.pi); d = TR.uniform(9, 16)
        p = (c[0] + math.cos(a) * d, c[1] + math.sin(a) * d)
        cc = at(p)
        if cc is None or water[cc] or road_m[cc] or bld_m[cc] >= 0: continue
        trees.append([round(p[0], 1), round(p[1], 1), None, round(TR.uniform(2.2, 3.4), 1), b["era"], b["gone"]])

# ------------------------------------------------------------------ export
ERAS = sorted(events)
FM = [[1 if farmland((X0 + (i + 0.5) * 8, Z0 + (j + 0.5) * 8)) else 0 for i in range(int((X1 - X0) / 8))] for j in range(int((Z1 - Z0) / 8))]
data = dict(farm=FM, trees=trees, eras=ERAS, events=events, roads=roads, buildings=blds, parks=parks, labels=labels,
            river=FYRIS, river_w=RIVER_W, lake=LAKE, asnen=ASNEN, esker=ESKER, jetties=jetties,
            bounds=[X0, X1, Z0, Z1])
json.dump(data, open("./growth.json", "w"))
alive = [b for b in blds if b["gone"] is None]
print("roads", len([r for r in roads if r["gone"] is None]), "buildings", len(alive), "ever", len(blds))
for e in ERAS:
    print(e, sum(1 for b in blds if b["era"] <= e and (b["gone"] is None or b["gone"] > e)))

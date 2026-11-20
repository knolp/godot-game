"""towngrow: the engine for growing a town era by era (shared by the Fyrisstad and Åbo plans).

A history script calls setup(bounds, seed), marks water with mark_water(), then adds roads,
lanes, plots, grids and suburbs era by era; export() writes the plan as JSON.
Coordinates are the game's: x east, z south (north is -z).
"""
import json, math, random
import numpy as np
from matplotlib.path import Path

R = random.Random(1)
X0 = X1 = Z0 = Z1 = 0.0
RES = 2.0
W = H = 0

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

# ------------------------------------------------------------------ state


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

def setup(bounds, seed):
    global R, X0, X1, Z0, Z1, W, H, roads, blds, parks, labels, events, water, road_m, bld_m, res_m, touched
    R = random.Random(seed)
    X0, X1, Z0, Z1 = map(float, bounds)
    W, H = int((X1 - X0) / RES), int((Z1 - Z0) / RES)
    roads, blds, parks, labels, events = [], [], [], [], {}
    water = np.zeros((H, W), bool)
    road_m = np.zeros((H, W), bool)
    bld_m = np.full((H, W), -1, np.int32)
    res_m = np.zeros((H, W), bool)
    touched = np.full((H, W), 9999, np.int32)

def mark_water(poly=None, line=None, width=0.0, mask=None):
    """water: a polygon, a river line of a width, or a ready boolean raster of the plan's size"""
    if poly is not None: water[cells(poly)] = True
    if line is not None: water[line_cells(line, width / 2)] = True
    if mask is not None: water[:] |= mask

def unmark_water(poly):
    water[cells(poly)] = False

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

def alive(o, t): return o["era"] <= t and (o["gone"] is None or o["gone"] > t)

def export(path, extra):
    data = dict(eras=sorted(events), events=events, roads=roads, buildings=blds, parks=parks, labels=labels,
                bounds=[X0, X1, Z0, Z1], **extra)
    json.dump(data, open(path, "w"))

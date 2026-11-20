"""growth.json (the plan) -> the game's data/fyrisstad.json: everything standing in 2010.

Also checks the plan against the game's real curves: the plan drew the E4, Riksväg 23, Väg 9
and the railway as straight lines between their control points; the game runs Catmull-Rom
splines through the same points. Street ends near those roads are snapped onto the real curve,
and any building that would stand on the real carriageway or track bed is reported.
"""
import json, math
import numpy as np
from matplotlib.path import Path

D = "./"
G = json.load(open(D + "growth.json"))
T = 2010
X0, X1, Z0, Z1 = G["bounds"]

def alive(o): return o["era"] <= T and (o["gone"] is None or o["gone"] > T)

def catmull(ctrl, step=1.0):
    out = []
    for k in range(len(ctrl) - 1):
        p0 = np.array(ctrl[max(k - 1, 0)], float); p1 = np.array(ctrl[k], float)
        p2 = np.array(ctrl[k + 1], float); p3 = np.array(ctrl[min(k + 2, len(ctrl) - 1)], float)
        n = max(1, int(math.ceil(np.linalg.norm(p2 - p1) / step)))
        for s in range(n):
            t = s / n
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(np.array(ctrl[-1], float))
    return np.array(out)

# the game's own lines (control points from south.gd / railway.gd)
E4 = catmull([(70, 1000), (60, 1150), (20, 1350), (40, 1560), (100, 1780), (120, 2000), (160, 2250), (200, 2500)])
RV23 = catmull([(40, 1560), (-200, 1625), (-480, 1690), (-690, 1720), (-760, 1745), (-900, 1760)])
V9 = catmull([(120, 2000), (-300, 2150), (-700, 2250), (-1100, 2420)])
RAIL = catmull([(-318, 1250), (-290, 1400), (-245, 1540), (-208, 1650), (-172, 1780), (-133, 1920), (-97, 2070), (-62, 2220), (-24, 2380)])
GAME = [("E4", E4, 3.6), ("Riksväg 23", RV23, 3.0), ("Väg 9", V9, 3.4), ("rail", RAIL, 4.0)]

def nearest(line, p):
    d = np.hypot(line[:, 0] - p[0], line[:, 1] - p[1])
    k = int(np.argmin(d))
    return line[k], float(d[k])

out = {"bounds": [X0, X1, Z0, Z1]}
# ---- roads
roads = []
snapped = 0
for r in G["roads"]:
    if not alive(r) or r["kind"] in ("motorway", "main", "rail"): continue
    pts = [list(map(float, p)) for p in r["pts"]]
    for end in (0, -1):
        p = pts[end]
        for nm, line, hw in GAME[:3]:
            q, d = nearest(line, p)
            if 1.0 < d < 16.0:
                if end == 0: pts.insert(0, [float(q[0]), float(q[1])])
                else: pts.append([float(q[0]), float(q[1])])
                snapped += 1
                break
    roads.append({"k": r["kind"], "w": r["w"], "p": [[round(x, 2), round(z, 2)] for x, z in pts]})
out["roads"] = roads

# ---- buildings, checked against the real carriageways and the track bed
blds = []
blds_raw = []
clash = []
for b in G["buildings"]:
    if not alive(b): continue
    pts = np.array(b["pts"])
    c = pts.mean(axis=0)
    rad = np.max(np.hypot(pts[:, 0] - c[0], pts[:, 1] - c[1]))
    bad = None
    for nm, line, hw in GAME:
        q, d = nearest(line, c)
        if d < rad + hw + 2:
            # exact: any spline point inside the footprint grown by the half width?
            pth = Path(pts)
            near = line[np.hypot(line[:, 0] - c[0], line[:, 1] - c[1]) < rad + hw + 3]
            if len(near) and (pth.contains_points(near, radius=hw * 2).any() or pth.contains_points(near, radius=-hw * 2).any()):
                bad = nm
    if bad and b["kind"] == "station":
        # the plan drew Resecentrum with its angle mirrored, across the track: turn it parallel to
        # the railway about the same centre, same size
        q, _ = nearest(RAIL, c)
        k = int(np.argmin(np.hypot(RAIL[:, 0] - q[0], RAIL[:, 1] - q[1])))
        t = RAIL[min(k + 3, len(RAIL) - 1)] - RAIL[max(k - 3, 0)]; t /= np.linalg.norm(t)
        n = np.array([-t[1], t[0]])
        L = np.linalg.norm(pts[1] - pts[0]); Wd = np.linalg.norm(pts[2] - pts[1])
        pts = np.array([c + t * sx * L / 2 + n * sy * Wd / 2 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        b = dict(b, pts=pts.tolist())
        bad = "rail (turned parallel)"
    if bad: clash.append((b["kind"], b["era"], [round(c[0]), round(c[1])], bad))
    blds.append({"k": b["kind"], "e": b["era"], "p": [[round(x, 2), round(z, 2)] for x, z in b["pts"]]})
    blds_raw.append(b)
# ---- where the plan let a street and a building share ground, settle it the way a town would:
#  - footpaths (Gränby's) go round the buildings: they are cut where a building stands
#  - streets end at the big buildings put up over them (Resecentrum, Gränby centrum)
#  - the old west road goes round the castle instead of through it
#  - any ordinary house standing in a street was pulled down for the street
from matplotlib.path import Path as MPath
def grown(poly, m):
    c = np.mean(poly, axis=0)
    return np.array([p + (p - c) / max(1e-6, np.linalg.norm(p - c)) * m * 1.4142 for p in poly])
def resample(pts, step=1.0):
    out = [np.array(pts[0], float)]
    for a, b in zip(pts, pts[1:]):
        a = np.array(a, float); b = np.array(b, float)
        n = max(1, int(np.linalg.norm(b - a) / step))
        for k in range(1, n + 1): out.append(a + (b - a) * k / n)
    return out
def split_outside(pts, polys, minlen=6):
    res, cur = [], []
    for q in resample(pts):
        if any(pp.contains_point(q) for pp in polys):
            if len(cur) > 1: res.append(cur)
            cur = []
        else: cur.append(q)
    if len(cur) > 1: res.append(cur)
    keep = []
    for c in res:
        L = sum(np.linalg.norm(np.array(b) - np.array(a)) for a, b in zip(c, c[1:]))
        if L >= minlen: keep.append([[round(float(x), 2), round(float(z), 2)] for x, z in c[::2] + [c[-1]]])
    return keep
CASTLE = np.array([(-652, 1592), (-596, 1592), (-596, 1624), (-652, 1624)], float)
big_kinds = ("station", "centrum", "cathedral")
big_polys = [MPath(grown(np.array(b["pts"]), 2.0)) for b in blds_raw if b["kind"] in big_kinds]
all_polys = [(i, MPath(np.array(b["pts"]))) for i, b in enumerate(blds_raw)]
new_roads = []
cut = detour = 0
for r in roads:
    pts = r["p"]
    if r["k"] == "path":
        polys = [MPath(grown(np.array(b["pts"]), 1.5)) for b in blds_raw]
        new_roads += [{"k": "path", "w": r["w"], "p": q} for q in split_outside(pts, polys, 4)]
        continue
    # round the castle: points inside it (with room) are replaced by its south-east and south-west corners
    cpath = MPath(grown(CASTLE, 7.0))
    inside = [cpath.contains_point(q) for q in pts]
    if any(inside):
        i0 = inside.index(True); i1 = len(inside) - 1 - inside[::-1].index(True)
        if i0 > 0 and i1 < len(pts) - 1:
            pts = pts[:i0] + [[-579.0, 1580.0], [-579.0, 1637.0], [-664.0, 1637.0]] + pts[i1 + 1:]
            detour += 1
        else:
            # a lane up to the castle stops at its door
            pts = pts[:i0] if i0 > 1 else pts[i1 + 1:]
    # a street that only runs up to the railway stops short of the track bed (crossings stay)
    side = [np.sign((np.array(q) - nearest(RAIL, q)[0]) @ np.array([1.0, -0.3])) for q in pts]
    if len(set(side)) == 1:
        keep = [q for q in pts if nearest(RAIL, q)[1] > 10.0]
        if len(keep) < len(pts): cut += 1
        pts = keep if len(keep) > 1 else []
    if len(pts) < 2: continue
    # short connector lanes that the plan let run across Fyrisån (beside the real bridge) are left out
    if r["k"] == "lane" and len(pts) < 40:
        rv = np.array(G["river"])
        L_ = sum(np.hypot(b_[0] - a_[0], b_[1] - a_[1]) for a_, b_ in zip(pts, pts[1:]))
        dmin = min(np.min(np.hypot(rv[:, 0] - q[0], rv[:, 1] - q[1])) for q in resample(pts, 2.0))
        if L_ < 80 and dmin < 4.0:
            cut += 1
            print("  lane across the river left out:", [round(v) for v in pts[0]], "->", [round(v) for v in pts[-1]])
            continue
    # nothing crosses the tracks along Fyrisstad C's platform (z 1478..1592): such a link stops short
    if len(set(side)) > 1 and any(1478 < q[1] < 1592 and nearest(RAIL, q)[1] < 12 for q in pts):
        cut += 1
        continue
    pieces = split_outside(pts, big_polys, 6)
    if len(pieces) != 1 or len(pieces[0]) < len(pts) * 0.5: cut += 1
    for q in pieces: new_roads.append({"k": r["k"], "w": r["w"], "p": q})
roads = new_roads
def dedup(p):
    o = [p[0]]
    for q in p[1:]:
        if np.hypot(q[0] - o[-1][0], q[1] - o[-1][1]) > 1.0: o.append(q)
    if np.hypot(p[-1][0] - o[-1][0], p[-1][1] - o[-1][1]) > 0.01: o[-1] = p[-1]
    return o
for r in roads: r["p"] = dedup(r["p"])
roads = [r for r in roads if len(r["p"]) > 1]
out["roads"] = roads
# houses in the street
gone = set()
for i, b in enumerate(blds_raw):
    if b["kind"] in ("cathedral", "castle", "station", "centrum", "punkthus", "lamell"): continue
    pth = MPath(grown(np.array(b["pts"]), 1.2))
    for r in roads:
        if r["k"] == "path": continue
        if any(pth.contains_point(q) for q in resample(r["p"], 1.0)):
            gone.add(i); break
blds = [b for i, b in enumerate(blds) if i not in gone]
print("paths and streets cut at big buildings:", cut, "| castle detours:", detour, "| houses that stood in a street:", len(gone))
out["buildings"] = blds
out["parks"] = [{"k": p["kind"], "n": p["name"], "p": [[round(x, 2), round(z, 2)] for x, z in p["pts"]]} for p in G["parks"] if p["era"] <= T]
out["labels"] = [{"t": l["text"].replace("\n", " "), "p": l["p"], "k": l["kind"]} for l in G["labels"]
                 if l["era"] <= T and (l.get("gone") is None or l["gone"] > T)]
# ---- trees standing in 2010: forest trees nothing was ever built on, and garden trees
trees = []
for t in G["trees"]:
    if len(t) == 4:
        if t[2] is not None: continue
        trees.append([t[0], t[1], t[3], 0])
    else:
        if t[4] > T or (t[5] is not None and t[5] <= T): continue
        trees.append([t[0], t[1], t[3], 1])
out["trees"] = trees
out["river"] = [[round(x, 2), round(z, 2)] for x, z in G["river"]]
out["river_w"] = G["river_w"]
out["lake"] = {"name": "Ekoln", "c": [-575.0, 1995.0], "rx": 245.0, "rz": 112.0, "k3": 0.06, "p3": 0.7, "k5": 0.04, "p5": 2.0}
out["esker"] = G["esker"]
out["jetties"] = G["jetties"]
out["farm"] = G["farm"]
# developed ground (lawns instead of fields), 4 m cells: within 14 m of anything standing in 2010
W, H = int((X1 - X0) / 4), int((Z1 - Z0) / 4)
dev = np.zeros((H, W), bool)
xs = X0 + (np.arange(W) + 0.5) * 4; zs = Z0 + (np.arange(H) + 0.5) * 4
XX, ZZ = np.meshgrid(xs, zs)
for b in blds:
    pts = np.array(b["p"]); c = pts.mean(axis=0)
    r = np.max(np.hypot(pts[:, 0] - c[0], pts[:, 1] - c[1])) + 12
    dev |= (XX - c[0]) ** 2 + (ZZ - c[1]) ** 2 < r * r
out["dev"] = ["".join("1" if v else "0" for v in row) for row in dev]
json.dump(out, open("../../data/fyrisstad.json", "w"), separators=(",", ":"))
print("roads", len(roads), "snapped ends", snapped, "buildings", len(blds), "trees", len(trees), "parks", len(out["parks"]), "labels", len(out["labels"]))
print("buildings on the real roads/track:", len(clash))
for c in clash: print("  ", c)

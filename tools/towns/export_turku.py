"""turku.json (the Åbo plan) -> the game's data/abo.json: everything standing in 2010.

As for Fyrisstad, a few clashes are settled the way a town would: footpaths go round buildings,
houses standing in a street are left out. The railway never reaches Åbo, so the plan's track
becomes a street to the bus station (the plan's "station"). The coast and the two islands are
handed over as a signed distance to the shore (metres, + on land), on 4 m cells.
"""
import json, math
import numpy as np
from matplotlib.path import Path as MPath
from scipy.ndimage import distance_transform_edt

D = "./"
G = json.load(open(D + "turku.json"))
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
# the region's own roads that reach into the plan
AIRRD = catmull([(66, -1100), (150, -1170), (300, -1280), (430, -1330), (505, -1348)])
def resample(pts, step=1.0):
    out = [np.array(pts[0], float)]
    for a, b in zip(pts, pts[1:]):
        a = np.array(a, float); b = np.array(b, float)
        n = max(1, int(np.linalg.norm(b - a) / step))
        for k in range(1, n + 1): out.append(a + (b - a) * k / n)
    return out
def grown(poly, m):
    c = np.mean(poly, axis=0)
    return np.array([p + (p - c) / max(1e-6, np.linalg.norm(p - c)) * m * 1.4142 for p in poly])
def split_outside(pts, polys, minlen=4):
    res, cur = [], []
    for q in resample(pts):
        if any(pp.contains_point(q) for pp in polys):
            if len(cur) > 1: res.append(cur)
            cur = []
        else: cur.append(q)
    if len(cur) > 1: res.append(cur)
    out = []
    for c in res:
        L = sum(np.linalg.norm(np.array(b) - np.array(a)) for a, b in zip(c, c[1:]))
        if L >= minlen: out.append([[round(float(x), 2), round(float(z), 2)] for x, z in c[::2] + [c[-1]]])
    return out

blds_raw = [b for b in G["buildings"] if alive(b)]
# ---- buildings on the airfield road are left out (the plan never knew it)
keep = []
for b in blds_raw:
    pts = np.array(b["pts"]); c = pts.mean(axis=0)
    rad = np.max(np.hypot(pts[:, 0] - c[0], pts[:, 1] - c[1]))
    d = np.min(np.hypot(AIRRD[:, 0] - c[0], AIRRD[:, 1] - c[1]))
    if d < rad + 6: print("  on the airfield road, left out:", b["kind"], [round(v) for v in c]); continue
    keep.append(b)
blds_raw = keep

roads = []
for r in G["roads"]:
    if not alive(r): continue
    kind = r["kind"]
    w = r["w"]
    if kind == "rail": kind, w = "street", 9.0          # to the bus station
    roads.append({"k": kind, "w": w, "p": [[round(x, 2), round(z, 2)] for x, z in r["pts"]]})
# the old ford's north end lies in the river (the Aura wandered when it was drawn): the bridge is
# carried on to the north bank, and roads that began in the water begin there instead
RVA = np.array(G["river"])
def river_d(p):
    best = 1e9
    for a, b in zip(RVA, RVA[1:]):
        ab = b - a; t = np.clip(((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / (ab @ ab), 0, 1)
        best = min(best, math.hypot(p[0] - a[0] - ab[0] * t, p[1] - a[1] - ab[1] * t))
    return best
RH = G["river_w"] * 0.5
ford = [r for r in roads if r["k"] == "bridge" and len(r["p"]) == 2][0]
a_, b_ = np.array(ford["p"][0]), np.array(ford["p"][1])
wet_end = 1 if river_d(b_) < river_d(a_) else 0
p0, p1 = (a_, b_) if wet_end == 1 else (b_, a_)
d = (p1 - p0) / np.linalg.norm(p1 - p0)
q = p1.copy()
while river_d(q) < RH + 5.0: q = q + d * 1.0
north_end = [round(float(q[0]), 2), round(float(q[1]), 2)]
ford["p"] = [list(map(float, p0)), north_end]
print("  ford carried on to the north bank:", [round(v) for v in p1], "->", north_end)
for r in roads:
    if r is ford: continue
    for end in (0, -1):
        p = r["p"][end]
        if river_d(p) < RH + 2.0:
            near_ford = math.hypot(p[0] - p1[0], p[1] - p1[1]) < 10.0
            pts = r["p"] if end == 0 else r["p"][::-1]
            while len(pts) > 1 and river_d(pts[0]) < RH + 4.0: pts = pts[1:]
            if near_ford: pts = [north_end] + pts
            r["p"] = pts if end == 0 else pts[::-1]
# the same road laid down twice (a connector the history re-added era after era) only once
seen = set(); uniq = []
for r in roads:
    key = tuple(tuple(q) for q in r["p"])
    if key in seen: continue
    seen.add(key); uniq.append(r)
print("duplicate roads left out:", len(roads) - len(uniq))
roads = uniq
# lanes across the Aura: the one beside the old bridge goes; the others become bridges
def crosses(p, line):
    def o(a, b, c): return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    for a, b in zip(p, p[1:]):
        for c, d in zip(line, line[1:]):
            if o(a, b, c) * o(a, b, d) < 0 and o(c, d, a) * o(c, d, b) < 0: return a
    return None
FORD = [b["pts"] for b in G["roads"] if b["kind"] == "bridge" and alive(b)][0][0]
kept = []
for r in roads:
    x = crosses(r["p"], G["river"]) if r["k"] == "lane" else None
    if x is not None:
        if math.hypot(x[0] - FORD[0], x[1] - FORD[1]) < 60:
            print("  lane beside the old bridge left out at", [round(v) for v in x]); continue
        r["k"], r["w"] = "bridge", 7.0
        print("  lane across the Aura made a bridge at", [round(v) for v in x])
    kept.append(r)
roads = kept
# streets that only reach the water stop on the bank: none ends within 18 m of the Aura's middle
# or 6 m of the sea (a quay along the bank keeps its course)
wmask = np.array([[c == "1" for c in row] for row in G["water4"]])
def sea_near(p, r):
    i = int((p[0] - X0) / 4); j = int((p[1] - Z0) / 4); k = int(math.ceil(r / 4))
    return wmask[max(0, j - k):j + k + 1, max(0, i - k):i + k + 1].any() and river_d(p) > RH + 6
trimmed = 0
bridge_ends = [q for r in roads if r["k"] == "bridge" for q in (r["p"][0], r["p"][-1])]
for r in roads:
    if r["k"] in ("bridge", "path"): continue
    for end in (0, -1):
        pts = r["p"] if end == 0 else r["p"][::-1]
        if any(math.hypot(pts[0][0] - b[0], pts[0][1] - b[1]) < 8.0 for b in bridge_ends): continue   # it meets a bridge
        n0 = len(pts)
        while len(pts) > 2 and (river_d(pts[0]) < RH + 8.0 or sea_near(pts[0], 6.0)): pts = pts[1:]
        trimmed += n0 - len(pts)
        r["p"] = pts if end == 0 else pts[::-1]
mid = sum(1 for r in roads if r["k"] not in ("bridge", "path") for q in r["p"][1:-1] if river_d(q) < RH + 8.0)
print("street end points pulled back from the water:", trimmed, "| points still within 18 m of the river:", mid)
# footpaths round the buildings; streets stop at the big ones
big = [MPath(grown(np.array(b["pts"]), 2.0)) for b in blds_raw if b["kind"] in ("centrum", "cathedral", "castle", "terminal")]
allp = [MPath(grown(np.array(b["pts"]), 1.5)) for b in blds_raw]
nr = []
for r in roads:
    if r["k"] == "path":
        nr += [{"k": "path", "w": r["w"], "p": q} for q in split_outside(r["p"], allp, 4)]
    else:
        nr += [{"k": r["k"], "w": r["w"], "p": q} for q in split_outside(r["p"], big, 6)]
roads = nr
def dedup(p):
    o = [p[0]]
    for q in p[1:]:
        if math.hypot(q[0] - o[-1][0], q[1] - o[-1][1]) > 1.0: o.append(q)
    if math.hypot(p[-1][0] - o[-1][0], p[-1][1] - o[-1][1]) > 0.01: o[-1] = p[-1]
    return o
for r in roads: r["p"] = dedup(r["p"])
roads = [r for r in roads if len(r["p"]) > 1]
# houses standing in a street (or within a metre of its centre) were pulled down for it
gone = set()
for i, b in enumerate(blds_raw):
    if b["kind"] in ("cathedral", "castle", "centrum", "punkthus", "lamell", "terminal"): continue
    pth = MPath(grown(np.array(b["pts"]), 1.2))
    for r in roads:
        if r["k"] == "path": continue
        if any(pth.contains_point(q) for q in resample(r["p"], 1.0)):
            gone.add(i); break
blds_raw = [b for i, b in enumerate(blds_raw) if i not in gone]
print("houses that stood in a street:", len(gone))
blds = [{"k": b["kind"], "e": b["era"], "p": [[round(x, 2), round(z, 2)] for x, z in b["pts"]]} for b in blds_raw]

# ---- water and the shore: 4 m cells, the river kept apart from the sea
wm = np.array([[c == "1" for c in row] for row in G["water4"]])
H4, W4 = wm.shape
xs = X0 + (np.arange(W4) + 0.5) * 4; zs = Z0 + (np.arange(H4) + 0.5) * 4
XX, ZZ = np.meshgrid(xs, zs)
rv = np.array(G["river"])
rd = np.full(wm.shape, 1e9)
for a, b in zip(rv, rv[1:]):
    ab = b - a; t = np.clip(((XX - a[0]) * ab[0] + (ZZ - a[1]) * ab[1]) / (ab @ ab), 0, 1)
    rd = np.minimum(rd, np.hypot(XX - (a[0] + ab[0] * t), ZZ - (a[1] + ab[1] * t)))
sea = wm & (rd > G["river_w"] * 0.5 + 6)
# the sea reaches the river's mouth: the river's last 40 m count as sea
mouth = np.array(G["river"][-1])
sea |= wm & (np.hypot(XX - mouth[0], ZZ - mouth[1]) < 40)
land_d = distance_transform_edt(~sea) * 4.0
sea_d = distance_transform_edt(sea) * 4.0
sd = np.where(sea, -sea_d, land_d)
sd = np.clip(np.round(sd), -120, 120).astype(int)
out = {
    "bounds": [X0, X1, Z0, Z1], "eras": G["eras"], "roads": roads, "buildings": blds,
    "parks": [{"k": p["kind"], "n": p["name"], "p": [[round(x, 2), round(z, 2)] for x, z in p["pts"]]} for p in G["parks"] if p["era"] <= T],
    "labels": [{"t": l["text"].replace("\n", " ").replace("Turku C", "Linja-autoasema"), "p": l["p"], "k": l["kind"]} for l in G["labels"]
               if l["era"] <= T and (l.get("gone") is None or l["gone"] > T)],
    "river": [[round(x, 2), round(z, 2)] for x, z in G["river"]], "river_w": G["river_w"],
    "farm": G["farm"], "islands": G["islands"], "hills": G["hills"],
    "shore": [",".join(str(v) for v in row) for row in sd], "shore_w": W4,
}
trees = []
for t in G["trees"]:
    if len(t) == 6:
        if t[4] > T or (t[5] is not None and t[5] <= T): continue
        trees.append([t[0], t[1], t[3], 1])
    else:
        if t[2] is not None: continue
        trees.append([t[0], t[1], t[3], 2 if len(t) == 5 else 0])      # 2: Ruissalo's oaks
out["trees"] = trees
# developed ground (yards instead of forest floor), 4 m cells
dev = np.zeros((H4, W4), bool)
for b in blds:
    pts = np.array(b["p"]); c = pts.mean(axis=0)
    r = np.max(np.hypot(pts[:, 0] - c[0], pts[:, 1] - c[1])) + 12
    dev |= (XX - c[0]) ** 2 + (ZZ - c[1]) ** 2 < r * r
out["dev"] = ["".join("1" if v else "0" for v in row) for row in dev]
json.dump(out, open("../../data/abo.json", "w"), separators=(",", ":"))
print("roads", len(roads), "buildings", len(blds), "trees", len(trees), "parks", len(out["parks"]), "labels", len(out["labels"]))

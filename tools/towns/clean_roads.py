"""Tidies the street network of a grown town (data/fyrisstad.json, data/abo.json) so that it reads
like a real one from the air. The growth sim (towngrow.py) lays streets one by one, and that
leaves the usual procedural-road artefacts, the same ones city-generator authors fix with a
"snap / trim / merge" pass after growth (Parish & Müller's local constraints; Martin Evans'
"Procedural City Generation" road clean-up; CityEngine's street cleanup):

  * stubs that run on past the street they meet (up to 32 m, with no house along them)
                                                              -> trimmed back to the junction
  * ends that stop just short of another street               -> extended to meet it
  * streets lying on top of each other / crossing at a glancing angle
                                                              -> the lesser one gives way:
                                                                 the shared stretch is cut out of it
  * a street that loops over itself                           -> the loop is cut out
  * scraps left over (shorter than 8 m)                       -> dropped
  * buildings standing on a street                            -> removed
  * a bridge crossing the river on a slant (Åbo had one at 40 deg, from the cathedral's corner
    across the quays)                                         -> rebuilt square to the river, from
                                                                 street to street

Usage:  python3 tools/towns/clean_roads.py data/fyrisstad.json [data/abo.json ...]
It rewrites the files in place and prints what it changed.
"""
import json, math, sys

RANK = {"bridge": 5, "ring": 4, "old": 3, "street": 2, "lane": 1, "path": 0}

def dist(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])
def lerp(a, b, t): return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]

def seg_int(a, b, c, d):
    r = (b[0]-a[0], b[1]-a[1]); s = (d[0]-c[0], d[1]-c[1])
    den = r[0]*s[1] - r[1]*s[0]
    if abs(den) < 1e-9: return None
    t = ((c[0]-a[0])*s[1] - (c[1]-a[1])*s[0]) / den
    u = ((c[0]-a[0])*r[1] - (c[1]-a[1])*r[0]) / den
    if -1e-9 <= t <= 1 + 1e-9 and -1e-9 <= u <= 1 + 1e-9: return t, u
    return None

def pt_seg(p, a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    L = dx*dx + dy*dy
    t = 0 if L == 0 else max(0, min(1, ((p[0]-a[0])*dx + (p[1]-a[1])*dy) / L))
    q = [a[0]+dx*t, a[1]+dy*t]
    return dist(p, q), q, t

def length(p): return sum(dist(p[k], p[k+1]) for k in range(len(p)-1))

def ang(a, b): return math.atan2(b[1]-a[1], b[0]-a[0])
def angle_between(a, b, c, d):
    return math.degrees(abs((ang(a, b) - ang(c, d) + math.pi/2) % math.pi - math.pi/2))

def better(r, o):
    """Does road r outrank road o (so o gives way)?"""
    return (RANK.get(r["k"], 1), r["w"], length(r["p"])) > (RANK.get(o["k"], 1), o["w"], length(o["p"]))

def nearest_on(roads, i, p, exclude_self=True):
    best = (1e9, None, None, None)
    for j, o in enumerate(roads):
        if exclude_self and j == i: continue
        q = o["p"]
        for m in range(len(q) - 1):
            d, pt, t = pt_seg(p, q[m], q[m+1])
            if d < best[0]: best = (d, j, m, pt)
    return best

class Grid:
    """Road segments bucketed in 16 m cells, for nearby lookups."""
    C = 16.0
    def __init__(self): self.g = {}
    def add(self, ri, p):
        for m in range(len(p) - 1):
            a, b = p[m], p[m+1]
            for gx in range(int(min(a[0], b[0]) // self.C) - 1, int(max(a[0], b[0]) // self.C) + 2):
                for gz in range(int(min(a[1], b[1]) // self.C) - 1, int(max(a[1], b[1]) // self.C) + 2):
                    self.g.setdefault((gx, gz), []).append((ri, m))
    def near(self, q, rad=8.0):
        out = set()
        for gx in range(int((q[0] - rad) // self.C), int((q[0] + rad) // self.C) + 1):
            for gz in range(int((q[1] - rad) // self.C), int((q[1] + rad) // self.C) + 1):
                out.update(self.g.get((gx, gz), ()))
        return out

def build_grid(roads):
    g = Grid()
    for i, r in enumerate(roads): g.add(i, r["p"])
    return g

def resample(p, step=2.5):
    """Points every ~step m, so cutting out a stretch is precise."""
    out = [p[0]]
    for k in range(len(p) - 1):
        a, b = p[k], p[k+1]
        n = max(1, int(dist(a, b) / step))
        for j in range(1, n + 1): out.append(lerp(a, b, j / n))
    return out

def square_bridges(D, roads, log):
    """Bridges cross the river at right angles (within 15 deg), landing on a street each side."""
    riv = D.get("river") or []
    if len(riv) < 2: return roads
    rw = D["river_w"] if not isinstance(D.get("river_w"), list) else max(D["river_w"])
    out = []
    for r in roads:
        if r["k"] != "bridge":
            out.append(r); continue
        p = r["p"]; hit = None
        for k in range(len(p) - 1):
            for m in range(len(riv) - 1):
                h = seg_int(p[k], p[k+1], riv[m], riv[m+1])
                if h: hit = (k, m, lerp(p[k], p[k+1], h[0])); break
            if hit: break
        if not hit:
            out.append(r); continue
        k, m, c = hit
        if angle_between(p[k], p[k+1], riv[m], riv[m+1]) >= 75:
            out.append(r); continue
        a, b = riv[max(0, m - 2)], riv[min(len(riv) - 1, m + 3)]
        t = (b[0] - a[0], b[1] - a[1]); tl = math.hypot(*t); t = (t[0] / tl, t[1] / tl)
        n = (-t[1], t[0])
        # keep the original's sense (which bank it starts on)
        if (p[-1][0] - p[0][0]) * n[0] + (p[-1][1] - p[0][1]) * n[1] < 0: n = (-n[0], -n[1])
        ends = []
        for sgn in (-1, 1):
            best = None
            for o in roads:
                if o is r or o["k"] == "bridge": continue
                q = o["p"]
                for j in range(len(q) - 1):
                    far = [c[0] + n[0] * sgn * 90, c[1] + n[1] * sgn * 90]
                    h = seg_int(c, far, q[j], q[j+1])
                    if h and h[0] * 90 > rw * 0.5 + 4 and (best is None or h[0] < best):
                        best = h[0]
            reach = best * 90 if best is not None else rw * 0.5 + 16
            ends.append([c[0] + n[0] * sgn * reach, c[1] + n[1] * sgn * reach])
        nb = dict(r, p=resample([ends[0], ends[1]], 2.5))
        out.append(nb)
        log["squared bridges"] = log.get("squared bridges", 0) + 1
        print("   bridge at (%.0f, %.0f) squared to the river, %.0f m from street to street" % (c[0], c[1], dist(ends[0], ends[1])))
    return out

def clean(path):
    D = json.load(open(path))
    roads = [r for r in D["roads"] if len(r["p"]) >= 2]
    roads = square_bridges(D, roads, {})
    log = {"trimmed stubs": 0, "extended ends": 0, "cut overlaps": 0, "cut loops": 0, "dropped scraps": 0, "removed buildings": 0}
    for r in roads: r["p"] = resample(r["p"])
    # 1. loops: a road that crosses itself loses the loop
    for r in roads:
        p = r["p"]
        closed = dist(p[0], p[-1]) < 1.0       # a ring road: its two ends meet, that's no loop
        changed = True
        while changed:
            changed = False
            for k in range(len(p) - 1):
                for m in range(k + 2, len(p) - 1):
                    if closed and k == 0 and m == len(p) - 2: continue
                    h = seg_int(p[k], p[k+1], p[m], p[m+1])
                    if h:
                        x = lerp(p[k], p[k+1], h[0])
                        p = p[:k+1] + [x] + p[m+1:]
                        log["cut loops"] += 1; changed = True; break
                if changed: break
        r["p"] = p
    # 2. overlaps and glancing crossings: where a lesser road runs within reach of a better one at
    #    a shallow angle (< 25 deg), the lesser road's points there are cut out (splitting it)
    out = []
    order = sorted(range(len(roads)), key=lambda i: (RANK.get(roads[i]["k"], 1), roads[i]["w"], length(roads[i]["p"])), reverse=True)
    kept = []
    kg = Grid()
    for i in order:
        r = roads[i]
        p = r["p"]
        bad = [False] * len(p)
        for k in range(len(p)):
            for (j, m) in kg.near(p[k], 8.0):
                o = kept[j]; q = o["p"]
                reach = (r["w"] + o["w"]) * 0.5 + 0.8
                d, pt, t = pt_seg(p[k], q[m], q[m+1])
                if d < reach:
                    a = p[max(0, k-1)]; b = p[min(len(p)-1, k+1)]
                    if angle_between(a, b, q[m], q[m+1]) < 25:
                        bad[k] = True
                        break
        # only long shared stretches count (>= 12 m): a brief brush where a street meets another
        # at a junction is a junction, not an overlap
        k = 0
        while k < len(p):
            if bad[k]:
                j = k
                while j < len(p) and bad[j]: j += 1
                if (j - k) * 2.5 < 12.0:
                    for q in range(k, j): bad[q] = False
                k = j
            else:
                k += 1
        if any(bad): log["cut overlaps"] += 1
        # split into the runs of good points; where a run was cut short of the shared stretch,
        # its end is laid onto the better street so the two still meet
        def land(run, at_end):
            e = run[-1] if at_end else run[0]
            best = (1e9, None)
            for (j, m) in kg.near(e, 10.0):
                q = kept[j]["p"]
                d, pt, t = pt_seg(e, q[m], q[m+1])
                if d < best[0]: best = (d, pt)
            if best[1] is not None and best[0] < 10.0:
                if at_end: run.append(best[1])
                else: run.insert(0, best[1])
        run = []
        cut_before = False
        for k in range(len(p)):
            if not bad[k]:
                run.append(p[k])
            else:
                if len(run) >= 2:
                    if cut_before: land(run, False)
                    land(run, True)
                    kept.append(dict(r, p=run)); kg.add(len(kept) - 1, run)
                run = []
                cut_before = True
        if len(run) >= 2:
            if cut_before: land(run, False)
            kept.append(dict(r, p=run)); kg.add(len(kept) - 1, run)
    roads = kept
    centres = [[sum(q[0] for q in b["p"]) / len(b["p"]), sum(q[1] for q in b["p"]) / len(b["p"])] for b in D["buildings"]]
    # 3. ends: snap to the nearest street (extend short ends; trim stubs that poke past)
    for it in range(3):
        G = build_grid(roads)
        for i, r in enumerate(roads):
            for end in (0, -1):
                p = r["p"]
                if len(p) < 2 or dist(p[0], p[-1]) < 1.0: continue     # (a ring has no ends)
                if r["k"] == "bridge": continue                         # (a bridge lands where it lands)
                e = p[end]
                # stub: does the road cross another street within 20 m of this end?
                walk = 0.0
                idx = range(len(p) - 1) if end == 0 else range(len(p) - 2, -1, -1)
                cut = None
                for k in idx:
                    a, b = (p[k], p[k+1])
                    if end == 0: walk = dist(p[0], a)
                    else: walk = dist(p[-1], b)
                    if walk > 32: break
                    for (j, m) in G.near(lerp(a, b, 0.5), 4.0):
                        if j == i: continue
                        q = roads[j]["p"]
                        if m >= len(q) - 1: continue
                        h = seg_int(a, b, q[m], q[m+1])
                        if h:
                            cut = (k, lerp(a, b, h[0]))
                            break
                    if cut: break
                if cut:
                    k, x = cut
                    # a longer dead end may serve houses: keep it if any stand along the stub
                    stub = (p[k+1:] if end == -1 else p[:k+1])
                    served = dist(x, e) > 14 and any(min(dist(c, q) for q in stub) < r["w"] * 0.5 + 9 for c in centres)
                    if dist(x, e) > 2.5 and not served:
                        r["p"] = (p[:k+1] + [x]) if end == -1 else ([x] + p[k+1:])
                        log["trimmed stubs"] += 1
                    continue
                # short end: nearest street within 7 m ahead -> extend to it
                d, j, m, pt = 1e9, None, None, None
                for (jj, mm) in G.near(e, 8.0):
                    if jj == i: continue
                    q = roads[jj]["p"]
                    if mm >= len(q) - 1: continue
                    dd, pp, tt = pt_seg(e, q[mm], q[mm+1])
                    if dd < d: d, j, m, pt = dd, jj, mm, pp
                if j is not None and 0.5 < d < 7.0:
                    ahead = p[1] if end == 0 else p[-2]
                    # only if the street lies roughly ahead, not beside
                    v1 = (e[0] - ahead[0], e[1] - ahead[1]); v2 = (pt[0] - e[0], pt[1] - e[1])
                    if v1[0]*v2[0] + v1[1]*v2[1] > 0:
                        if end == 0: r["p"] = [pt] + p
                        else: r["p"] = p + [pt]
                        log["extended ends"] += 1
    # 4. scraps
    n0 = len(roads)
    roads = [r for r in roads if length(r["p"]) >= 8.0]
    log["dropped scraps"] = n0 - len(roads)
    # simplify the resampled points back down (keep corners)
    for r in roads:
        p = r["p"]; s = [p[0]]
        for k in range(1, len(p) - 1):
            if angle_between(s[-1], p[k], p[k], p[k+1]) > 2.0 or dist(s[-1], p[k]) > 12: s.append(p[k])
        # no stubby little segments (a landing point right by a corner): they make kinks
        if len(s) > 1 and dist(s[-1], p[-1]) < 1.5: s[-1] = p[-1]
        else: s.append(p[-1])
        s2 = [s[0]]
        for q in s[1:-1]:
            if dist(s2[-1], q) >= 1.5: s2.append(q)
        if len(s) > 1: s2.append(s[-1])
        r["p"] = [[round(q[0], 2), round(q[1], 2)] for q in s2]
    # 5. buildings standing on a street
    keep = []
    G = build_grid(roads)
    for b in D["buildings"]:
        poly = b["p"]
        cx = sum(q[0] for q in poly) / len(poly); cz = sum(q[1] for q in poly) / len(poly)
        hit = False
        rad = max(dist([cx, cz], q) for q in poly) + 6
        for (j, m) in G.near([cx, cz], rad):
            r = roads[j]
            if r["k"] == "path": continue
            q = r["p"]
            if m >= len(q) - 1: continue
            # the street's centre line crossing the footprint, or the centre within the street
            if pt_seg([cx, cz], q[m], q[m+1])[0] < r["w"] * 0.5: hit = True; break
            for k in range(len(poly)):
                if seg_int(q[m], q[m+1], poly[k], poly[(k+1) % len(poly)]): hit = True; break
            if hit: break
        if hit: log["removed buildings"] += 1
        else: keep.append(b)
    D["buildings"] = keep
    D["roads"] = roads
    json.dump(D, open(path, "w"), separators=(",", ":"))
    print(path, len(roads), "roads,", log)

if __name__ == "__main__":
    for p in sys.argv[1:]: clean(p)

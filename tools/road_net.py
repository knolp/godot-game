"""Road networks that make sense: shared by tools/denmark_plan.py and tools/iceland_plan.py.

A plan first draws its roads as it likes (main roads through control points, towns as grids of
streets). Then `clean(P)` turns that into a network, the way a planner would sign it off:

  - every road is laid out on the same curve the game draws (Catmull-Rom through its points), so
    what the plan checks against is where the asphalt will actually be;
  - no street runs on top of another road or squeezed in alongside it: the lesser road's stretch
    is cut out;
  - no street runs into the sea, a lake, a river or a reserved site (a landmark's ground);
  - no stubs poking a few metres past the last crossing;
  - ends that stop just short of a road are joined to it (a proper T junction); ends that still
    meet nothing are cut back to the last junction (a street that then meets nothing at all goes);
  - every town's streets reach the main road: a piece of network that doesn't is linked to it, or
    dropped if it's too far.

`clear_buildings(P)` then takes away anything put up on a carriageway, and `clear_of_roads` lets
a plan check a spot before it builds there.
"""
import math
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree
from shapely.ops import substring

RANK = {'main': 3, 'road': 2, 'street': 1, 'track': 0, 'walk': -1, 'cycle': -1}


def catmull(pts, step):
    """The game's own curve (norway.gd _spline3): uniform Catmull-Rom through the points, the end
    points doubled. Heights: interpolated where both ends of a span have one, else None."""
    out = []
    n = len(pts)
    if n < 2: return [list(p) for p in pts]
    for k in range(n - 1):
        p0 = pts[max(k - 1, 0)]; p1 = pts[k]; p2 = pts[k + 1]; p3 = pts[min(k + 2, n - 1)]
        L = math.hypot(p2[0] - p1[0], p2[1] - p1[1])
        m = max(1, math.ceil(L / step))
        for s in range(m):
            t = s / m; t2 = t * t; t3 = t2 * t
            q = []
            for i in (0, 1):
                a0, a1, a2, a3 = p0[i], p1[i], p2[i], p3[i]
                q.append(0.5 * ((2 * a1) + (-a0 + a2) * t + (2 * a0 - 5 * a1 + 4 * a2 - a3) * t2 + (-a0 + 3 * a1 - 3 * a2 + a3) * t3))
            ya = p1[2] if len(p1) > 2 else None
            yb = p2[2] if len(p2) > 2 else None
            y = None
            if ya is not None and yb is not None: y = ya + (yb - ya) * t
            elif ya is not None and s == 0: y = ya
            out.append([q[0], q[1], y])
    last = pts[-1]
    out.append([last[0], last[1], last[2] if len(last) > 2 else None])
    return out


def _line(r):
    return LineString([(q[0], q[1]) for q in r['p']])


def _set_line(r, ls, keep_y=False):
    coords = list(ls.coords)
    r['p'] = [[round(x, 2), round(z, 2), None] for x, z in coords]


class Net:
    def __init__(self, P, frozen=lambda r: False):
        self.P = P
        self.frozen = frozen

    # ------------------------------------------------------------------ helpers
    def _index(self):
        rs = [r for r in self.P.roads if len(r['p']) >= 2 and RANK.get(r['k'], 0) >= 0]
        lines = [_line(r) for r in rs]
        return rs, lines, STRtree(lines)

    def _others_near(self, rs, lines, tree, geom, me, d):
        for i in tree.query(geom.buffer(d)):
            if rs[i] is me: continue
            yield rs[i], lines[i]

    @staticmethod
    def _junction_s(r, ls, rs, lines, tree):
        """Distances along r where another road crosses it or ends on it."""
        out = []
        for i in tree.query(ls.buffer(1.0)):
            o = rs[i]
            if o is r: continue
            ol = lines[i]
            # an end of the other road resting on this one, or an end of this one resting on the
            # other (a trimmed end lies on the road it was trimmed to, give or take a rounding)
            for e in (Point(ol.coords[0]), Point(ol.coords[-1])):
                if ls.distance(e) < 0.8: out.append(ls.project(e))
            for s_, e in ((0.0, Point(ls.coords[0])), (ls.length, Point(ls.coords[-1]))):
                if ol.distance(e) < 0.8: out.append(s_)
            x = ls.intersection(ol)
            if x.is_empty: continue
            geoms = getattr(x, 'geoms', [x])
            for g in geoms:
                if g.geom_type == 'Point': out.append(ls.project(g))
                elif g.geom_type in ('LineString', 'MultiLineString'):
                    out.append(ls.project(Point(g.coords[0])))
        return sorted(out)

    # ------------------------------------------------------------------ steps
    def densify(self, step_main=8.0, step_street=6.0):
        for r in self.P.roads:
            if self.frozen(r) or len(r['p']) < 2: continue
            st = step_main if r['k'] in ('main', 'road') else step_street
            r['p'] = [[round(q[0], 2), round(q[1], 2), (None if q[2] is None else round(q[2], 2))] for q in catmull(r['p'], st)]

    def cut(self, bad, what):
        """Cut out of every non-main road the stretches where bad(x, z, r) holds."""
        n = 0
        out = []
        for r in self.P.roads:
            if self.frozen(r) or r['k'] in ('main', 'road') or RANK.get(r['k'], 0) < 0 or len(r['p']) < 2:
                out.append(r); continue
            ls = _line(r)
            L = ls.length
            flags = []
            s = 0.0
            while s <= L:
                q = ls.interpolate(s)
                flags.append((s, bad(q.x, q.y, r)))
                s += 3.0
            if not any(f for _, f in flags):
                out.append(r); continue
            n += 1
            runs = []
            a = None
            for s, f in flags + [(L, True)]:
                if not f and a is None: a = s
                if f and a is not None:
                    runs.append((a, min(s, L))); a = None
            for k, (a, b) in enumerate(runs):
                if b - a < 12.0: continue
                piece = dict(r)
                _set_line(piece, substring(ls, a, b))
                piece['n'] = r['n'] if k == 0 else '%s/%d' % (r['n'], k)
                out.append(piece)
        self.P.roads = out
        if n: print('    net: %s: %d roads cut' % (what, n))

    def overlaps(self, gap=3.0):
        """The lesser road gives way where two run along together (closer than their half widths
        plus a gap, and within 30 degrees of parallel)."""
        rs, lines, tree = self._index()
        rank_of = {id(r): (RANK.get(r['k'], 0), -lines[i].length) for i, r in enumerate(rs)}
        bad_sets = {}
        for i, r in enumerate(rs):
            if self.frozen(r) or r['k'] in ('main', 'road'): continue
            ls = lines[i]
            L = ls.length
            s = 0.0
            while s <= L:
                q = ls.interpolate(s)
                q2 = ls.interpolate(min(L, s + 2.0)); q1 = ls.interpolate(max(0.0, s - 2.0))
                dx, dz = q2.x - q1.x, q2.y - q1.y
                dl = math.hypot(dx, dz) or 1.0
                for o, ol in self._others_near(rs, lines, tree, q, r, r['w'] + 6.0 + gap):
                    if rank_of[id(o)] < rank_of[id(r)]: continue
                    d = ol.distance(q)
                    if d > r['w'] + o['w'] + gap: continue
                    t = ol.project(q)
                    a = ol.interpolate(max(0.0, t - 2.0)); b = ol.interpolate(min(ol.length, t + 2.0))
                    ex, ez = b.x - a.x, b.y - a.y
                    el = math.hypot(ex, ez) or 1.0
                    # (closer to parallel than 45 degrees: a planner crosses roads near square)
                    if abs(dx * ex + dz * ez) / (dl * el) > 0.7:
                        bad_sets.setdefault(id(r), []).append(s)
                        break
                s += 3.0
        if not bad_sets: return
        def bad(x, z, r):
            if id(r) not in bad_sets: return False
            s = _line(r).project(Point(x, z))
            return any(abs(s - b) <= 3.0 for b in bad_sets[id(r)])
        self.cut(bad, 'overlaps')

    def stubs(self, max_stub=26.0):
        """Trim ends that poke a little way past the last road they cross."""
        rs, lines, tree = self._index()
        n = 0
        for i, r in enumerate(rs):
            if self.frozen(r) or r['k'] in ('main', 'road'): continue
            ls = lines[i]
            L = ls.length
            js = self._junction_s(r, ls, rs, lines, tree)
            if not js: continue
            a, b = 0.0, L
            if 0.5 < js[0] < max_stub: a = js[0]
            if 0.5 < L - js[-1] < max_stub: b = js[-1]
            if (a, b) != (0.0, L) and b - a > 8.0:
                _set_line(r, substring(ls, a, b)); n += 1
        if n: print('    net: %d stubs trimmed' % n)

    def snap(self, reach=14.0, reach_main=30.0):
        """Ends that stop short of a road are carried on to it."""
        rs, lines, tree = self._index()
        n = 0
        for i, r in enumerate(rs):
            if self.frozen(r): continue
            for end in (0, -1):
                q = r['p'][end]
                if q[2] is not None: continue          # a pinned end (a region's border): leave it
                p = Point(q[0], q[1])
                touching = False
                best = None
                rr = reach_main if r['k'] in ('main', 'road') else reach
                for o, ol in self._others_near(rs, lines, tree, p, r, rr + 6.0):
                    d = ol.distance(p)
                    if d < 0.6: touching = True; break
                    if d < rr + o['w'] and (best is None or d < best[0]): best = (d, ol)
                if touching: continue
                if r['k'] in ('main', 'road'):
                    # (a main road that stops a few metres short of a town street's end runs on into it)
                    ends = [(math.hypot(e[0] - q[0], e[1] - q[1]), e) for o, ol in self._others_near(rs, lines, tree, p, r, 20.0)
                            for e in (o['p'][0], o['p'][-1])]
                    other_end = r['p'][1 if end == 0 else -2]
                    dx, dz = q[0] - other_end[0], q[1] - other_end[1]
                    # (straight on into it, within 50 degrees, never doubling back)
                    ends = [t for t in ends if 0.5 < t[0] < 18.0
                            and dx * (t[1][0] - q[0]) + dz * (t[1][1] - q[1]) > 0.64 * math.hypot(dx, dz) * t[0]]
                    if ends:
                        e = min(ends, key=lambda t: t[0])[1]
                        if end == 0: r['p'].insert(0, [e[0], e[1], None])
                        else: r['p'].append([e[0], e[1], None])
                        n += 1
                        continue
                if best is None: continue
                j = best[1].interpolate(best[1].project(p))
                # (only straight on, not doubling back across itself)
                other_end = r['p'][1 if end == 0 else -2]
                dx, dz = q[0] - other_end[0], q[1] - other_end[1]
                ex, ez = j.x - q[0], j.y - q[1]
                # (only carried on ahead, within 50 degrees: never a sideways dogleg)
                if dx * ex + dz * ez < 0.64 * math.hypot(dx, dz) * math.hypot(ex, ez): continue
                if end == 0: r['p'].insert(0, [round(j.x, 2), round(j.y, 2), None])
                else: r['p'].append([round(j.x, 2), round(j.y, 2), None])
                n += 1
        if n: print('    net: %d ends joined to the road beside them' % n)

    def dangles(self):
        """Ends that meet nothing are cut back to the last junction; a street that meets nothing
        goes. Run until nothing changes (taking one street away can leave another hanging)."""
        total_cut = total_gone = 0
        for it in range(8):
            rs, lines, tree = self._index()
            keep = []
            cut = gone = 0
            for i, r in enumerate(rs):
                if self.frozen(r) or r['k'] in ('main', 'road'):
                    keep.append(r); continue
                ls = lines[i]
                L = ls.length
                js = self._junction_s(r, ls, rs, lines, tree)
                term = r.get('terminus')
                a = 0.0 if (js and js[0] < 0.8) or term == 'start' else (js[0] if js else None)
                b = L if (js and L - js[-1] < 0.8) or term == 'end' else (js[-1] if js else None)
                if a is not None and b is not None and b - a < 10.0 and r['k'] == 'street' and js and not term:
                    # (one way in: a cul-de-sac, if there's a street's worth of it on one side of the
                    # junction; it gets a turning head at its far end)
                    j = js[0]
                    if L - j >= 40.0 and L - j >= j: a, b = j, L; r['terminus'] = 'end'
                    elif j >= 40.0: a, b = 0.0, j; r['terminus'] = 'start'
                if a is None or b is None or b - a < 10.0:
                    gone += 1; continue
                if (a, b) != (0.0, L):
                    _set_line(r, substring(ls, a, b)); cut += 1
                keep.append(r)
            keep += [r for r in self.P.roads if len(r['p']) < 2 or RANK.get(r['k'], 0) < 0]
            self.P.roads = keep
            total_cut += cut; total_gone += gone
            if cut == 0 and gone == 0: break
        if total_cut or total_gone: print('    net: %d dangling ends cut back, %d streets that met nothing taken away' % (total_cut, total_gone))

    def connect(self, max_link=160.0):
        """Every piece of network must reach a main road: link a piece that doesn't, by the
        shortest street to the nearest road outside it, or drop it."""
        rs, lines, tree = self._index()
        idx = {id(r): i for i, r in enumerate(rs)}
        parent = list(range(len(rs)))
        def find(a):
            while parent[a] != a:
                parent[a] = parent[parent[a]]; a = parent[a]
            return a
        for i, ls in enumerate(lines):
            for j in tree.query(ls.buffer(0.8)):
                if j != i and ls.distance(lines[j]) < 0.8:
                    parent[find(i)] = find(j)
        comps = {}
        for i in range(len(rs)): comps.setdefault(find(i), []).append(i)
        linked = dropped = 0
        drop = set()
        for c, members in comps.items():
            if any(rs[i]['k'] in ('main', 'road') or self.frozen(rs[i]) for i in members): continue
            geom = [lines[i] for i in members]
            best = None
            for i in members:
                for j in tree.query(lines[i].buffer(max_link)):
                    if find(j) == c: continue
                    d = lines[i].distance(lines[j])
                    if d < max_link and (best is None or d < best[0]): best = (d, i, j)
            if best is None:
                drop.update(id(rs[i]) for i in members); dropped += 1; continue
            d, i, j = best
            a = lines[i].interpolate(lines[i].project(lines[j].interpolate(lines[j].project(lines[i].centroid))))
            # the nearest pair of points between the two lines
            pa, pb = _nearest_pair(lines[i], lines[j])
            self.P.roads.append({'n': rs[i]['n'] + ' tenging', 'k': 'street', 'w': rs[i]['w'], 'p': [[pa.x, pa.y, None], [pb.x, pb.y, None]]})
            linked += 1
            parent[c] = find(j)
        if drop: self.P.roads = [r for r in self.P.roads if id(r) not in drop]
        if linked or dropped: print('    net: %d pieces of street linked to the roads, %d too far off dropped' % (linked, dropped))

    def tidy(self, min_len=16.0):
        self.P.roads = [r for r in self.P.roads if len(r['p']) >= 2 and (self.frozen(r) or r['k'] in ('main', 'road') or _line(r).length >= min_len)]
        for k, r in enumerate(self.P.roads):
            r['p'] = [[round(q[0], 1), round(q[1], 1), q[2]] for q in r['p']]

    def rebuild_geom(self):
        P = self.P
        P.road_geom = []
        P.main_geom = []
        P.road_lines = []
        for r in P.roads:
            if len(r['p']) < 2: continue
            ls = _line(r)
            P.road_geom.append(ls.buffer(r['w'] + 3.0))
            P.road_lines.append((ls, r['w'], r['k']))
            if r['k'] == 'main': P.main_geom.append(ls.buffer(r['w'] + 8.0))
        P.road_tree = STRtree([l for l, _, _ in P.road_lines]) if P.road_lines else None


def _resample(r, step):
    """A road's points evenly every step metres (a curve through points spaced very unevenly
    loops back on itself); a pinned height carries over where both points either side have one."""
    pts = r['p']
    cum = [0.0]
    for a, b in zip(pts, pts[1:]): cum.append(cum[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    L = cum[-1]
    if L < step * 2: return
    n = max(2, int(round(L / step)))
    out = []
    k = 0
    for i in range(n + 1):
        s = L * i / n
        while k < len(pts) - 2 and cum[k + 1] < s: k += 1
        seg = max(cum[k + 1] - cum[k], 1e-6)
        t = min(max((s - cum[k]) / seg, 0.0), 1.0)
        a, b = pts[k], pts[k + 1]
        y = None if a[2] is None or b[2] is None else round(a[2] + (b[2] - a[2]) * t, 2)
        out.append([round(a[0] + (b[0] - a[0]) * t, 2), round(a[1] + (b[1] - a[1]) * t, 2), y])
    r['p'] = out


def join_paths(P, reach=40.0):
    """Footpaths and cycle paths: an end that runs on past a road is cut back to where it crosses
    it; an end that stops short of one is carried straight on to it (never back on itself); one
    that can't be is marked as meant to stop there (a beach, a viewpoint)."""
    roads = [(ls, w, k) for ls, w, k in P.road_lines if RANK.get(k, 0) >= 0]
    tree = STRtree([l for l, _, _ in roads])
    joined = trimmed = ended = 0
    for r in P.roads:
        if RANK.get(r['k'], 0) >= 0 or len(r['p']) < 2: continue
        _resample(r, 6.0)
        term = set()
        for end in (0, -1):
            pts = r['p']
            ls = LineString([(q[0], q[1]) for q in pts])
            L = ls.length
            # 1. a road crossing the path's last 40 m: the path stops on it
            s_end = 0.0 if end == 0 else L
            cut = None
            for i in tree.query(ls.buffer(1.0)):
                x = ls.intersection(roads[i][0])
                for g in getattr(x, 'geoms', [x]):
                    if g.is_empty or g.geom_type != 'Point': continue
                    sp = ls.project(g)
                    if abs(sp - s_end) < 40.0 and (cut is None or abs(sp - s_end) < abs(cut - s_end)): cut = sp
            if cut is not None:
                if abs(cut - s_end) > 1.0:
                    keep = [q for q, c in zip(pts, _cums(pts)) if (c > cut if end == 0 else c < cut)]
                    g = ls.interpolate(cut)
                    y = pts[0][2] if all(q[2] is not None for q in pts) else None
                    nq = [round(g.x, 2), round(g.y, 2), y]
                    r['p'] = [nq] + keep if end == 0 else keep + [nq]
                    trimmed += 1
                continue
            # 2. stopping short: on to the nearest road ahead within reach
            q = pts[end]
            prev = pts[1] if end == 0 else pts[-2]
            p = Point(q[0], q[1])
            best = None
            for i in tree.query(p.buffer(reach)):
                rl, w, k = roads[i]
                d = rl.distance(p)
                if best is None or d < best[0]: best = (d, rl, w)
            if best and best[0] < best[2] + r['w'] + 1.5: continue      # already on it
            if best and best[0] < reach:
                j = best[1].interpolate(best[1].project(p))
                dx, dz = q[0] - prev[0], q[1] - prev[1]
                ex, ez = j.x - q[0], j.y - q[1]
                if dx * ex + dz * ez > 0.5 * math.hypot(dx, dz) * math.hypot(ex, ez):
                    nq = [round(j.x, 2), round(j.y, 2), q[2]]
                    if end == 0: r['p'].insert(0, nq)
                    else: r['p'].append(nq)
                    joined += 1
                    continue
            term.add('start' if end == 0 else 'end'); ended += 1
        if term: r['terminus'] = 'both' if len(term) == 2 else term.pop()
        _resample(r, 6.0)
    print('    net: paths: %d ends cut back to the road they cross, %d carried on to one, %d meant to stop' % (trimmed, joined, ended))


def _cums(pts):
    c = [0.0]
    for a, b in zip(pts, pts[1:]): c.append(c[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    return c


def profile(P, r, g=0.075, floor=1.4, river_level=None):
    """The height the game will give a road (denmark.gd _carve_roads and _shape_profile, without
    its junctions): the land under it, smoothed, held to a maximum grade both ways. Returns
    (cumulative distances, heights) at the road's points."""
    pts = r['p']
    n = len(pts)
    cum = [0.0]
    for k in range(1, n): cum.append(cum[-1] + math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]))
    h = [max(P.hgt(q[0], q[1]), floor) for q in pts]
    fixed = [q[2] is not None for q in pts]
    for k in range(n):
        if fixed[k]: h[k] = pts[k][2]
    # bridges, as the game makes them (denmark.gd/iceland.gd _ford_y): a short crossing of a
    # river at the road's level is held level from bank top to bank top
    if river_level is not None:
        wet = []
        for q in pts:
            lv = river_level(q[0], q[1], 3.0)
            wet.append(lv is not None and lv <= P.hgt(q[0], q[1]) + 6.0)
        k0 = 0
        while k0 < n:
            if not wet[k0]:
                k0 += 1; continue
            k1 = k0
            while k1 + 1 < n and wet[k1 + 1]: k1 += 1
            if math.hypot(pts[k1][0] - pts[k0][0], pts[k1][1] - pts[k0][1]) <= 70.0:
                top = max(max(P.hgt(pts[q][0], pts[q][1]), river_level(pts[q][0], pts[q][1], 3.0) + 1.8) for q in range(k0, k1 + 1))
                for q in (k0, k1):
                    # (the bank tops, 12 m out)
                    step = -1 if q == k0 else 1
                    j = q
                    while 0 < j < n - 1 and abs(cum[j] - cum[q]) < 12.0: j += step
                    top = max(top, P.hgt(pts[j][0], pts[j][1]))
                for q in range(k0, k1 + 1):
                    h[q] = top; fixed[q] = True
            k0 = k1 + 1
    def smooth(win, passes):
        for _ in range(passes):
            hs = h[:]
            for a in range(n):
                if fixed[a]: continue
                lo, hi = max(0, a - win), min(n, a + win + 1)
                h[a] = sum(hs[lo:hi]) / (hi - lo)
    def limit():
        for _ in range(40):
            moved = False
            for a in range(1, n):
                if fixed[a]: continue
                d = cum[a] - cum[a - 1]
                c = min(max(h[a], h[a - 1] - g * d), h[a - 1] + g * d)
                if abs(c - h[a]) > 0.001: h[a] = c; moved = True
            for a in range(n - 2, -1, -1):
                if fixed[a]: continue
                d = cum[a + 1] - cum[a]
                c = min(max(h[a], h[a + 1] - g * d), h[a + 1] + g * d)
                if abs(c - h[a]) > 0.001: h[a] = c; moved = True
            if not moved: break
    # (the game samples the road every 4 m where the plan has 8: half the smoothing window)
    smooth(4, 4); limit(); smooth(2, 3); limit()
    return cum, h


def height_on(prof, line, x, z):
    """A road's height (from profile()) at the point of it nearest (x, z)."""
    import bisect
    cum, h = prof
    s = line.project(Point(x, z))
    i = min(max(bisect.bisect_right(cum, s) - 1, 0), len(cum) - 2)
    t = (s - cum[i]) / max(cum[i + 1] - cum[i], 1e-6)
    return h[i] + (h[i + 1] - h[i]) * min(max(t, 0.0), 1.0)


def _nearest_pair(a, b):
    from shapely.ops import nearest_points
    return nearest_points(a, b)


def clean(P, bad=None, frozen=lambda r: False, connect=True):
    """The whole sign-off, in order. `bad(x, z, r)`: where a street mustn't go (water, sites)."""
    net = Net(P, frozen)
    net.densify()
    for it in range(2):
        if bad is not None: net.cut(bad, 'water and reserved ground')
        net.overlaps()
        net.stubs()
        net.snap()
        net.dangles()
    if connect: net.connect()
    net.snap()
    net.tidy()
    net.dangles()
    net.tidy()
    net.rebuild_geom()
    return net


def clear_of_roads(P, x, z, rad, margin=1.0):
    """Is a disc of radius rad at (x, z) clear of every carriageway (and a margin)?"""
    if not getattr(P, 'road_tree', None): return True
    p = Point(x, z)
    for i in P.road_tree.query(p.buffer(rad + margin + 8.0)):
        ls, w, k = P.road_lines[i]
        if ls.distance(p) < w + rad + margin: return False
    return True


def rect_clear(P, c, u, L, D, margin=0.8):
    """Is a building's footprint (centre c, long side along u) clear of every carriageway?"""
    from shapely.geometry import Polygon
    if not getattr(P, 'road_tree', None): return True
    cx, cz = c; ux, uz = u; nx, nz = -uz, ux
    poly = Polygon([(cx + ux * L / 2 * sa + nx * D / 2 * sb, cz + uz * L / 2 * sa + nz * D / 2 * sb) for sa, sb in [(-1, -1), (1, -1), (1, 1), (-1, 1)]])
    for i in P.road_tree.query(poly.buffer(10.0)):
        ls, w, k = P.road_lines[i]
        if RANK.get(k, 0) >= 0 and ls.distance(poly) < w + margin: return False
    return True


def clear_buildings(P, feat_r, margin=0.8):
    """Take away buildings, features and trees standing on a carriageway (the road won)."""
    from shapely.geometry import Polygon
    nb = nf = nt = 0
    keep = []
    for b in P.blds:
        k, cx, cz, ux, uz, L, D = b[:7]
        nx, nz = -uz, ux
        poly = Polygon([(cx + ux * L / 2 * sa + nx * D / 2 * sb, cz + uz * L / 2 * sa + nz * D / 2 * sb) for sa, sb in [(-1, -1), (1, -1), (1, 1), (-1, 1)]])
        hit = False
        for i in P.road_tree.query(poly.buffer(10.0)):
            ls, w, kk = P.road_lines[i]
            if RANK.get(kk, 0) < 0: continue
            if ls.distance(poly) < w + margin: hit = True; break
        if hit: nb += 1
        else: keep.append(b)
    P.blds = keep
    keep = []
    moved = 0
    for f in P.feats:
        r = feat_r.get(f['k'])
        if r is None or f.get('fixed') or clear_of_roads(P, f['x'], f['z'], r, margin):
            keep.append(f); continue
        # (nudged back off the road, up to 12 m, if that clears it: a church keeps its village)
        p = Point(f['x'], f['z'])
        ok = False
        for i in P.road_tree.query(p.buffer(r + 12.0)):
            ls, w, kk = P.road_lines[i]
            if RANK.get(kk, 0) < 0 or ls.distance(p) > r + w + margin: continue
            j = ls.interpolate(ls.project(p))
            dx, dz = f['x'] - j.x, f['z'] - j.y
            dl = math.hypot(dx, dz)
            if dl < 0.01: break
            need = r + w + margin + 1.0 - dl
            if need > 12.0: break
            x, z = f['x'] + dx / dl * need, f['z'] + dz / dl * need
            if clear_of_roads(P, x, z, r, margin) and P.sd(x, z) > r * 0.5:
                f['x'], f['z'] = round(x, 1), round(z, 1); ok = True
            break
        if ok: keep.append(f); moved += 1
        else: nf += 1
    P.feats = keep
    if moved: print('    net: %d features moved back off the road' % moved)
    keep = []
    for t in P.trees:
        if clear_of_roads(P, t[0], t[1], 1.2, 0.5): keep.append(t)
        else: nt += 1
    P.trees = keep
    print('    net: off the roads: %d buildings, %d features, %d trees' % (nb, nf, nt))

"""The XF-41 Nightjar: a fictional American prototype stealth fighter, for Hrafnsnes in Iceland.

A long chined nose, a blended body with the wings flowing out of it, twin fins canted outward, caret
intakes under the chines, two flat (2D vectoring) nozzles, a big one-piece bubble canopy. About
19.5 m long and 13.6 m across. Origin on the ground between the main wheels (gear down), +Z
forward, +Y up, +X to port (the game's coordinates; B() turns them into Blender's).

What moves is exported on its own, in place, for the game to turn about its hinge (scripts/xf41.gd
has the same pivots and axes): the all-moving tailplanes, the flaperons, the rudders, the canopy.
The gear and its doors, the lights, the markings and the glow are made in the game.

    python3 xf41.py     -> assets/models/xf41/xf41_*.glb
"""
import os, sys, math, random
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'iceland'))
import bpy, bmesh
from mathutils import Vector
import iceland
from iceland import mat, new_obj, select, shade, join, export, ones, paint_faces

iceland.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'assets', 'models', 'xf41')
os.makedirs(iceland.OUT, exist_ok=True)

def B(p): return Vector((p[0], -p[2], p[1]))

GRAPH = 0x2c2f34      # matte graphite
TITAN = 0x3b3e44      # dark titanium
RAM = 0x1d1f23        # the edges' absorbent coating
HEAT = 0x5c5046       # round the nozzles

YC = 2.05             # the chine line's height

def obj_from(name, verts, faces, m, flip=False):
    bm = bmesh.new()
    vs = [bm.verts.new(B(v)) for v in verts]
    for f in faces:
        try: bm.faces.new([vs[i] for i in f])
        except ValueError: pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if flip: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    o = new_obj(name, bm)
    o.data.materials.append(m)
    ones(o)
    return o

# ------------------------------------------------------------------ the fuselage
# (z, half width at the chine, spine above it, belly below it)
STATIONS = [
    (10.25, 0.02, 0.02, 0.02), (9.8, 0.2, 0.14, 0.16), (9.2, 0.38, 0.28, 0.32), (8.4, 0.56, 0.44, 0.5),
    (7.5, 0.74, 0.6, 0.64), (6.6, 0.9, 0.72, 0.76), (5.7, 1.04, 0.8, 0.86), (4.8, 1.26, 0.84, 0.94),
    (3.9, 1.55, 0.86, 1.0), (3.0, 1.8, 0.86, 1.04), (2.0, 1.96, 0.85, 1.06), (0.8, 2.04, 0.83, 1.05),
    (-0.6, 2.05, 0.79, 1.0), (-2.0, 1.98, 0.73, 0.94), (-3.5, 1.88, 0.65, 0.86), (-5.0, 1.76, 0.57, 0.76),
    (-6.4, 1.62, 0.49, 0.64), (-7.6, 1.5, 0.41, 0.53), (-8.6, 1.42, 0.35, 0.44), (-9.0, 1.4, 0.32, 0.41),
]
# the ring round a station: a rounded box above the sharp chine, a fuller one below it
NQ = 9
def ring_pts(w, top, bot):
    pts = []
    for k in range(NQ, -NQ - 1, -1):             # from the spine (k = NQ) down to the chine (0) and the keel (-NQ)
        a = abs(k) / NQ * math.pi / 2
        if k >= 0:
            x = w * math.cos(a) ** (2 / 2.6); y = YC + top * math.sin(a) ** (2 / 2.2)
        else:
            x = w * math.cos(a) ** (2 / 2.2); y = YC - bot * math.sin(a) ** (2 / 2.0)
        pts.append((x, y))
    # (+x side spine to keel, then the -x side back up)
    return pts + [(-x, y) for x, y in reversed(pts[1:-1])]

def _interp(sts, per=3):
    """Catmull-Rom through the stations' numbers, per steps between each pair."""
    out = []
    for i in range(len(sts) - 1):
        p0 = sts[max(0, i - 1)]; p1 = sts[i]; p2 = sts[i + 1]; p3 = sts[min(len(sts) - 1, i + 2)]
        for k in range(per):
            t = k / per
            out.append(tuple(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3)
                             for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(sts[-1])
    return out

def fuselage(name, z0, z1, cut=None):
    """The loft between z0 and z1 (z0 > z1); cut(z, x, y) leaves out a face (the cockpit's opening)."""
    sts = [s for s in _interp(STATIONS) if z1 - 1e-6 <= s[0] <= z0 + 1e-6]
    rings = [ring_pts(max(w, 0.01), max(t, 0.01), max(b2, 0.01)) for _, w, t, b2 in sts]
    n = len(rings[0])
    verts, faces = [], []
    for (z, *_), r in zip(sts, rings):
        for x, y in r: verts.append((x, y, z))
    for i in range(len(sts) - 1):
        for j in range(n):
            a, b2 = i * n + j, i * n + (j + 1) % n
            if cut:
                cx = (verts[a][0] + verts[b2][0]) / 2; cy = (verts[a][1] + verts[b2][1]) / 2
                if cut((sts[i][0] + sts[i + 1][0]) / 2, cx, cy): continue
            faces.append([a, b2, b2 + n, a + n])
    if sts[0][0] > 10: faces.append(list(range(n))[::-1])
    if sts[-1][0] < -8.9: faces.append([(len(sts) - 1) * n + j for j in range(n)])
    return obj_from(name, verts, faces, mat('graph', GRAPH))

def pit_cut(z, x, y):
    # the skin over the cockpit, across the spine
    return 3.55 < z < 6.95 and abs(x) < 0.5 and y > YC + 0.2

# ------------------------------------------------------------------ wings, fins, tails
def slab(name, poly, y_of, t_of, m, edge_m=None):
    """A flat surface: the outline poly [(x, z)] at height y_of(x, z), t_of(x, z) thick."""
    verts = []
    for x, z in poly: verts.append((x, y_of(x, z) + t_of(x, z) / 2, z))
    for x, z in poly: verts.append((x, y_of(x, z) - t_of(x, z) / 2, z))
    k = len(poly)
    faces = [list(range(k)), list(range(k, 2 * k))[::-1]]
    for i in range(k):
        j = (i + 1) % k
        faces.append([i, j, j + k, i + k])
    o = obj_from(name, verts, faces, m)
    return o

def wing(sx):
    poly = [(1.5, 3.9), (6.8, -2.75), (6.8, -3.35), (4.0, -4.35), (4.0, -4.95), (1.5, -6.7)]
    if sx < 0: poly = [(-x, z) for x, z in reversed(poly)]
    y = lambda x, z: 1.93 - (abs(x) - 1.5) * 0.035
    t = lambda x, z: max(0.07, 0.34 - (abs(x) - 1.5) * 0.05)
    return slab('wing', poly, y, t, mat('graph', GRAPH))

FLAP = [(4.0, -4.35), (6.75, -3.37), (6.75, -3.87), (4.0, -4.95)]        # (right side; hinge = the first edge)
def flap():
    y = lambda x, z: 1.93 - (abs(x) - 1.5) * 0.035
    t = lambda x, z: max(0.05, 0.16 - (abs(x) - 4.0) * 0.03)
    return slab('flap', FLAP, y, t, mat('titan', TITAN))

STAB = [(1.35, -6.3), (4.3, -8.3), (4.3, -9.0), (2.4, -9.2), (1.35, -9.0)]
STAB_PIVOT = (2.3, 1.78, -8.0)
def stab():
    y = lambda x, z: 1.78 - (abs(x) - 1.35) * 0.03
    t = lambda x, z: max(0.06, 0.2 - (abs(x) - 1.35) * 0.04)
    return slab('stab', STAB, y, t, mat('graph', GRAPH))

CANT = math.radians(26)
FIN_ROOT = (1.25, 2.42)                    # where the fin's root line meets the body (x, y)
def fin_pt(h, z):
    """A point h up the canted fin (outward to +x), at z."""
    return (FIN_ROOT[0] + h * math.sin(CANT), FIN_ROOT[1] + h * math.cos(CANT), z)

FIN = [(0.0, -3.9), (3.0, -6.55), (3.0, -7.75), (2.45, -7.7), (0.35, -7.62), (0.0, -8.5)]
RUD = [(0.35, -7.62), (2.45, -7.7), (2.45, -8.35), (0.35, -8.45)]       # (h, z); hinge = the first edge
def fin_like(name, poly, m, thick):
    verts, faces = [], []
    k = len(poly)
    nx, ny = math.cos(CANT), -math.sin(CANT)          # the fin's sideways normal
    for side in (1, -1):
        for h, z in poly:
            x, y, zz = fin_pt(h, z)
            tt = thick * max(0.25, 1.0 - h / 3.4) / 2
            verts.append((x + nx * tt * side, y + ny * tt * side, zz))
    faces = [list(range(k)), list(range(k, 2 * k))[::-1]]
    for i in range(k):
        j = (i + 1) % k
        faces.append([i, j, j + k, i + k])
    return obj_from(name, verts, faces, m)

def intake(sx):
    # a caret intake under the chine: its lip raked back, the duct running into the body
    x0, x1 = 1.0 * sx, 1.72 * sx
    yt, yb = 1.98, 1.1
    zf_t, zf_b = 5.0, 4.55                 # the lip, raked
    zr = 1.0
    verts = [(x0, yt, zf_t), (x1, yt, zf_t - 0.25), (x1, yb, zf_b - 0.25), (x0, yb, zf_b),
             (x0 * 0.9, yt, zr), (x1 * 0.98, yt + 0.05, zr), (x1 * 0.98, yb + 0.1, zr), (x0 * 0.9, yb + 0.05, zr)]
    faces = [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]
    o = obj_from('intake', verts, faces, mat('graph', GRAPH))
    # the mouth: dark, set back a little
    d = 0.18
    mouth = obj_from('mouth', [(x0, yt - 0.04, zf_t - d), (x1, yt - 0.04, zf_t - 0.25 - d), (x1, yb + 0.04, zf_b - 0.25 - d), (x0, yb + 0.04, zf_b - d),
                               (x0, yt - 0.04, zf_t - d - 0.05), (x1, yt - 0.04, zf_t - 0.3 - d), (x1, yb + 0.04, zf_b - 0.3 - d), (x0, yb + 0.04, zf_b - d - 0.05)],
                     [[0, 1, 2, 3], [4, 5, 6, 7][::-1], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], mat('ram', 0x0a0b0c))
    return [o, mouth]

def nozzle(sx):
    # a flat two-dimensional nozzle, titanium, heat-tinted at the lips
    x = 0.78 * sx
    w, h = 0.56, 0.36
    z0, z1 = -8.7, -9.75
    verts = []
    for z, s in ((z0, 1.0), (z1, 0.86)):
        for dx, dy in ((-w, h), (w, h), (w, -h), (-w, -h)):
            verts.append((x + dx * s, 1.95 + dy * s, z))
    faces = [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
    o = obj_from('nozzle', verts, faces, mat('heat', HEAT))
    inner = obj_from('nozzle_in', [(x - w * 0.8, 1.95 + h * 0.75, z1 + 0.35), (x + w * 0.8, 1.95 + h * 0.75, z1 + 0.35),
                                   (x + w * 0.8, 1.95 - h * 0.75, z1 + 0.35), (x - w * 0.8, 1.95 - h * 0.75, z1 + 0.35)],
                     [[0, 1, 2, 3]], mat('ram', 0x0a0b0c))
    return [o, inner]

# ------------------------------------------------------------------ the canopy and the pit
CANOPY_PIVOT = (0.0, 2.86, 3.45)
def canopy():
    # a bubble from the windscreen's foot to behind the seat
    sts = [(7.1, 0.06, 0.02), (6.7, 0.36, 0.2), (6.1, 0.52, 0.42), (5.3, 0.58, 0.56), (4.5, 0.57, 0.58), (3.8, 0.5, 0.5), (3.45, 0.4, 0.36)]
    verts, faces = [], []
    n = 11
    for z, w, h in sts:
        base = YC + 0.8
        for k in range(n):
            a = math.pi * k / (n - 1)
            verts.append((math.cos(a) * w, base + math.sin(a) * h, z))
    for i in range(len(sts) - 1):
        for k in range(n - 1):
            a = i * n + k
            faces.append([a, a + 1, a + 1 + n, a + n])
    o = obj_from('canopy', verts, faces, mat('glass', 0x6a5a30))
    return o

def pit_lo():
    # from outside: a dark tub with the seat's back and the panel's hump in it
    o1 = obj_from('tub', [(x, y, z) for x in (-0.48, 0.48) for y in (2.0, 2.9) for z in (3.5, 6.95)],
                  [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]], mat('pit', 0x16181b), flip=True)
    seat = obj_from('seat', [(x, y, z) for x in (-0.28, 0.28) for y in (2.3, 3.3) for z in (4.0, 4.25)],
                    [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]], mat('pit', 0x16181b))
    hump = obj_from('hump', [(x, y, z) for x in (-0.44, 0.44) for y in (2.4, 2.92) for z in (6.2, 6.9)],
                    [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]], mat('pit', 0x1c1f23))
    return [o1, seat, hump]

# ------------------------------------------------------------------ paint
def panels(o, seed):
    """Panel lines' worth of variation: blocks of the skin a shade lighter or darker, the edges darker."""
    rnd = random.Random(seed)
    tones = {}
    def tone(p, n):
        key = (int(p.x // 1.4), int(p.y // 2.2))      # (blender coords: y is along the aircraft)
        if key not in tones: tones[key] = 0.9 + rnd.random() * 0.16
        t = tones[key]
        return (t, t, t * 1.01)
    shade(o, tone)

def finish(parts, name, seed=1):
    for p in parts:
        if not p.data.color_attributes: ones(p)
    o = join(parts, name)
    try:
        select(o); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
    except Exception:
        pass
    panels(o, seed)
    return o

def edges_dark(o):
    # leading edges and the chine in the absorbent coating
    paint_faces(o, mat('ram', RAM), lambda p, n: abs(n.z) < 0.35 and n.y < -0.55)

if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    iceland._mats.clear()
    print('XF-41 Nightjar:')
    body = [fuselage('aft', 3.0, -9.0)]
    for sx in (1, -1):
        body.append(wing(sx))
        body += intake(sx)
        body += nozzle(sx)
    for sx in (1, -1):
        f = fin_like('fin', FIN, mat('graph', GRAPH), 0.16)
        if sx < 0: f.scale = (-1, 1, 1); select(f); bpy.ops.object.transform_apply(scale=True); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
        body.append(f)
    b = finish(body, 'xf41_body', 1)
    edges_dark(b)
    export(b, 'xf41_body')
    n = finish([fuselage('nose', 10.25, 3.0, pit_cut)], 'xf41_nose', 2)
    edges_dark(n)
    export(n, 'xf41_nose')
    export(finish(pit_lo(), 'xf41_pit', 3), 'xf41_pit')
    export(finish([canopy()], 'xf41_canopy', 4), 'xf41_canopy')
    export(finish([stab()], 'xf41_stab', 5), 'xf41_stab')
    export(finish([flap()], 'xf41_flap', 6), 'xf41_flap')
    export(finish([fin_like('rudder', RUD, mat('titan', TITAN), 0.1)], 'xf41_rudder', 7), 'xf41_rudder')
    # far away: the whole aircraft in one, much simplified
    far = [fuselage('aft2', 3.0, -9.0), fuselage('nose2', 10.25, 3.0), canopy()]
    for sx in (1, -1):
        far.append(wing(sx)); far += intake(sx)[:1]
        sb = stab()
        fl = flap()
        if sx < 0:
            for o in (sb, fl): o.scale = (-1, 1, 1); select(o); bpy.ops.object.transform_apply(scale=True)
        far += [sb, fl]
    for sx in (1, -1):
        f = fin_like('fin2', FIN + [], mat('graph', GRAPH), 0.16)
        if sx < 0: f.scale = (-1, 1, 1); select(f); bpy.ops.object.transform_apply(scale=True)
        far.append(f)
    fo = finish(far, 'xf41_far', 8)
    dm = fo.modifiers.new('dec', 'DECIMATE'); dm.ratio = 0.35
    export(fo, 'xf41_far')
    print('  pivots: stab %s, canopy %s; flap hinge %s-%s; rudder hinge %s-%s' % (STAB_PIVOT, CANOPY_PIVOT, FLAP[0], FLAP[1], fin_pt(*RUD[0]), fin_pt(*RUD[1])))

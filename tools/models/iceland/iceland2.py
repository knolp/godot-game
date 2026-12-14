"""Iceland's asset set, part two: Reykjavík and the coast. Same pipeline as iceland.py (whose
helpers it uses): flat colours per part, a painted per-vertex shade, glTF to assets/models/iceland/.
    python3 iceland2.py
"""
import math, random, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from mathutils import Vector, Matrix
from iceland import (mat, new_obj, select, apply_mods, displace, skin, shade, smooth, join, ground,
                     export, ones, nz, paint_faces, OUT)

def tube(name, pts, r, m, radii=None, res=1, caps=True):
    """A tube along points (a bevelled curve made mesh), radius per point if given."""
    cu = bpy.data.curves.new(name, 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = r
    cu.bevel_resolution = res
    cu.use_fill_caps = caps
    sp = cu.splines.new('POLY')
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p[0], p[1], p[2], 1.0)
        if radii: sp.points[i].radius = radii[i]
    ob = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(ob)
    select(ob)
    bpy.ops.object.convert(target='MESH')
    ob = bpy.context.view_layer.objects.active
    ob.data.materials.append(m)
    smooth(ob)
    return ob

def cube(name, size, loc, m, rot=(0, 0, 0), bevel=0.0):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    o = new_obj(name, bm)
    o.scale = size; o.location = loc; o.rotation_euler = rot
    select(o); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 1
        apply_mods(o)
    o.data.materials.append(m)
    ones(o)
    return o

def loft(name, stations, m, closed_ends=True):
    """A hull through cross-sections: stations = [(y, [(x, z), ...]), ...], each ring the same count."""
    bm = bmesh.new()
    rings = [[bm.verts.new((x, y, z)) for x, z in ring] for y, ring in stations]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n):
            bm.faces.new([rings[i][j], rings[i][(j + 1) % n], rings[i + 1][(j + 1) % n], rings[i + 1][j]])
    if closed_ends:
        bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    o = new_obj(name, bm)
    select(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
    o.data.materials.append(m)
    return o

# ------------------------------------------------------------------ animals
def puffin(name):
    black, white, orange = mat('plumage', 0x1c1c1e), mat('breast', 0xf2f0ea), mat('beak', 0xe8662a)
    V = [(0, 0.04, 0.1), (0, 0.0, 0.17), (0, -0.02, 0.25), (0, -0.04, 0.3), (0, 0.1, 0.08)]
    b = skin(name, V, [(0, 1), (1, 2), (2, 3), (0, 4)], [(0.075, 0.08), 0.085, 0.05, 0.055, 0.03])
    smooth(b); b.data.materials.append(black)
    paint_faces(b, white, lambda p, n: (n.y < -0.25 and p.z < 0.22) or (p.z > 0.24 and abs(n.x) > 0.55 and n.y < 0.3))
    shade(b, lambda p, n: (1, 1, 1))
    # the big striped beak
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.032, radius2=0.004, depth=0.07)
    k = new_obj('beak', bm)
    k.scale = (0.45, 1.0, 1.0); k.location = (0, -0.11, 0.285); k.rotation_euler = (math.radians(-80), 0, 0)
    select(k); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    k.data.materials.append(orange); ones(k)
    feet = [cube('foot', (0.03, 0.05, 0.01), (sx * 0.03, -0.02, 0.005), orange) for sx in (-1, 1)]
    legs = [cube('leg', (0.012, 0.012, 0.06), (sx * 0.03, 0.0, 0.04), orange) for sx in (-1, 1)]
    ob = join([b, k] + feet + legs, name)
    ground(ob)
    return ob

def whale(name):
    """A humpback, 13 m, its back arched as it dives; long white flippers, the flukes."""
    top, belly = mat('whale', 0x2c3036), mat('whale_belly', 0xd8dcdc)
    V = [(0, -6.5, 0.0), (0, -4.5, 0.55), (0, -2.0, 0.95), (0, 0.5, 1.05), (0, 3.0, 0.75), (0, 5.0, 0.25), (0, 6.3, -0.1)]
    R = [0.5, (1.05, 0.9), (1.3, 1.15), (1.2, 1.1), (0.8, 0.75), (0.4, 0.38), 0.15]
    b = skin(name, V, [(i, i + 1) for i in range(len(V) - 1)], R)
    smooth(b); b.data.materials.append(top)
    paint_faces(b, belly, lambda p, n: n.z < -0.45 and p.y < 2.0)
    displace(b, 0.08, 0.6, 3)
    shade(b, lambda p, n: (0.8 + 0.2 * abs(nz(p, 1.5, 2)),) * 3 if p.y < -4.8 and n.z > 0.2 else (1, 1, 1))
    parts = [b]
    # flippers: long, white, knobbly along the front edge
    for sx in (-1, 1):
        f = tube('flip', [(sx * 1.0, -3.0, 0.3), (sx * 2.4, -2.4, -0.35), (sx * 3.8, -1.6, -0.75), (sx * 4.6, -1.1, -0.9)], 0.3, belly, [1.0, 0.9, 0.65, 0.3])
        f.scale = (1.0, 1.0, 0.35); select(f); bpy.ops.object.transform_apply(scale=True)
        ones(f); parts.append(f)
    # the flukes
    bm = bmesh.new()
    pts = [(0, 6.0), (1.6, 6.9), (2.6, 7.6), (2.2, 7.8), (1.0, 7.3), (0, 7.1), (-1.0, 7.3), (-2.2, 7.8), (-2.6, 7.6), (-1.6, 6.9)]
    bm.faces.new([bm.verts.new((x, y, -0.12)) for x, y in pts])
    fl = new_obj('flukes', bm)
    so = fl.modifiers.new('s', 'SOLIDIFY'); so.thickness = 0.18
    apply_mods(fl); fl.data.materials.append(top); ones(fl)
    parts.append(fl)
    ob = join(parts, name)
    ground(ob)
    return ob

# ------------------------------------------------------------------ the coast
def sun_voyager(name):
    """Sólfar: the steel skeleton of a dream boat on its granite circle by the sea in Reykjavík."""
    steel, granite = mat('steel', 0xb8bec4), mat('granite', 0x4a4c50)
    parts = []
    # the keel: a long sweep, both ends curling up into tall points
    keel = [(0, -4.6, 3.4), (0, -4.3, 2.2), (0, -3.6, 1.1), (0, -2.4, 0.55), (0, 0, 0.45), (0, 2.4, 0.55), (0, 3.6, 1.0), (0, 4.4, 2.0), (0, 4.8, 3.0)]
    parts.append(tube('keel', keel, 0.09, steel, [0.35, 0.6, 0.9, 1, 1, 1, 0.9, 0.6, 0.3]))
    # the ribs: pairs of thin spines rising from the keel and leaning out
    for k in range(-5, 6):
        y = k * 0.62
        h = 1.1 + 0.25 * (1 - abs(k) / 5)
        for sx in (-1, 1):
            rib = [(0, y, 0.5), (sx * 0.5, y + 0.05, 0.75), (sx * 0.8, y + 0.15, 0.5 + h), (sx * 0.95, y + 0.3, 0.6 + h * 1.35)]
            parts.append(tube('rib', rib, 0.05, steel, [1, 0.9, 0.6, 0.15]))
    # three tall masts of points at the front, one at the back (the oars and the bowsprit, in spirit)
    for y, h in [(-3.9, 3.2), (-3.3, 2.6), (4.2, 2.7)]:
        parts.append(tube('spike', [(0, y, 1.0), (0, y - 0.15, 1.0 + h)], 0.06, steel, [1, 0.1]))
    for o in parts: ones(o)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=3.2, radius2=3.1, depth=0.35)
    base = new_obj('base', bm); base.location = (0, 0, 0.17)
    select(base); bpy.ops.object.transform_apply(location=True)
    base.data.materials.append(granite); ones(base)
    parts.append(base)
    ob = join(parts, name)
    ground(ob)
    return ob

def fishing_boat(name, hull_hex=0xf0eee8, stripe_hex=0x2a5aa8):
    """A trilla: a small inshore boat, 8 m, flared bow, a wheelhouse aft, a mast, red below the
    waterline. The origin is at the waterline."""
    hull, stripe, bottom = mat('hull', hull_hex), mat('stripe%x' % stripe_hex, stripe_hex), mat('antifoul', 0x9a2a22)
    def section(half, depth, sheer, flare):
        # (x, z) round the hull: deck edge, flared side, chine, the keel at the middle
        return [(-half, sheer), (-half * (1 - flare), 0.3), (-half * 0.55, -depth * 0.75), (0, -depth),
                (half * 0.55, -depth * 0.75), (half * (1 - flare), 0.3), (half, sheer), (0, sheer - 0.05)]
    st = [(-4.2, section(0.05, 0.7, 1.55, 0.0)), (-3.6, section(0.75, 0.85, 1.35, 0.15)), (-2.6, section(1.25, 0.95, 1.2, 0.12)),
          (-1.0, section(1.45, 1.0, 1.1, 0.1)), (1.0, section(1.45, 0.95, 1.1, 0.1)), (2.8, section(1.35, 0.8, 1.15, 0.08)),
          (3.8, section(1.2, 0.6, 1.2, 0.05))]
    h = loft(name, st, hull)
    sub = h.modifiers.new('s', 'SUBSURF'); sub.levels = 1
    apply_mods(h)
    paint_faces(h, bottom, lambda p, n: p.z < 0.05 and n.z < 0.95)
    paint_faces(h, stripe, lambda p, n: 0.7 < p.z < 0.88 and abs(n.z) < 0.7)
    smooth(h)
    shade(h, lambda p, n: (0.85, 0.85, 0.85) if n.z > 0.9 else (1, 1, 1))
    parts = [h]
    wood, glass, white = mat('deck_wood', 0x8a6a48), mat('glass', 0x23282e), mat('house', 0xf2f2ee)
    parts.append(cube('deck', (2.6, 7.2, 0.06), (0, -0.2, 1.08), wood))
    parts.append(cube('wheelhouse', (1.8, 2.0, 1.5), (0, 1.6, 1.85), white, bevel=0.06))
    parts.append(cube('roof', (2.0, 2.25, 0.1), (0, 1.6, 2.65), mat('roof', 0x2a3a4a)))
    for sx in (-1, 1):
        parts.append(cube('win', (0.03, 1.4, 0.5), (sx * 0.91, 1.6, 2.15), glass))
    parts.append(cube('winf', (1.4, 0.03, 0.5), (0, 0.59, 2.15), glass))
    parts.append(tube('mast', [(0, 0.0, 1.1), (0, 0.0, 5.2)], 0.06, white))
    parts.append(tube('boom', [(0, 0.0, 3.0), (0, -2.6, 2.2)], 0.04, white))
    for sx in (-1, 1):
        parts.append(tube('rail', [(sx * 1.2, -3.0, 1.45), (sx * 1.38, -1.0, 1.35), (sx * 1.38, 1.0, 1.35), (sx * 1.25, 2.8, 1.4)], 0.025, white))
    parts.append(cube('winch', (0.4, 0.5, 0.4), (0.6, -0.8, 1.3), mat('red', 0xb02a22)))
    for o in parts[1:]:
        if not o.data.color_attributes: ones(o)
    ob = join(parts, name)
    # forward is -Y: the bow is at -Y already; origin on the waterline (z = 0) in the middle
    ob.data.transform(Matrix.Translation((0, 0, 0)))
    return ob

def dc3(name):
    """The wrecked DC-3 on Sólheimasandur: the fuselage alone, bare aluminium gone grey and dented,
    the wings and the tail gone, the back torn open, lying on the black sand."""
    al = mat('aluminium', 0x8c8e8a)
    stations = []
    for y, r, zc in [(-9.0, 0.15, 1.35), (-8.4, 0.85, 1.4), (-7.4, 1.25, 1.45), (-5.5, 1.38, 1.45), (0.0, 1.38, 1.45), (4.0, 1.25, 1.5), (6.5, 0.95, 1.6)]:
        ring = []
        for j in range(16):
            a = math.tau * j / 16
            ring.append((math.cos(a) * r, zc + math.sin(a) * r * 1.05))
        stations.append((y, ring))
    f = loft(name, stations, al, closed_ends=False)
    sol = f.modifiers.new('s', 'SOLIDIFY'); sol.thickness = 0.05
    sub = f.modifiers.new('sub', 'SUBSURF'); sub.levels = 1
    apply_mods(f)
    displace(f, 0.2, 0.7, 7)
    smooth(f)
    paint_faces(f, mat('dark_glass', 0x1c1e20), lambda p, n: (-8.6 < p.y < -7.6 and p.z > 1.9 and n.y < 0.2) or
                (abs(n.x) > 0.8 and 1.6 < p.z < 2.0 and -6.0 < p.y < 4.0 and int((p.y + 6.0) / 0.9) % 2 == 0))
    shade(f, lambda p, n: (0.62 + 0.15 * nz(p, 0.6, 3), 0.6 + 0.12 * nz(p, 0.6, 3), 0.55) if p.z < 0.6 else (0.85 + 0.15 * nz(p, 1.2, 4),) * 3)
    # stubs where the wings were torn off
    parts = [f]
    for sx in (-1, 1):
        parts.append(cube('stub', (1.0, 2.6, 0.35), (sx * 1.6, -2.5, 0.75), al, rot=(0, sx * 0.08, 0), bevel=0.08))
    ob = join(parts, name)
    ob.rotation_euler = (0.0, math.radians(6), math.radians(4))
    select(ob); bpy.ops.object.transform_apply(rotation=True)
    ground(ob)
    ob.data.transform(Matrix.Translation((0, 0, -0.25)))     # settled into the sand
    return ob

# ------------------------------------------------------------------ Reykjavík
def iron_house(name, wall_hex, roof_hex, seed=1):
    """A Reykjavík house clad in corrugated iron: two storeys and an attic on a concrete base,
    white-framed windows, a gabled roof of corrugated sheets."""
    rng = random.Random(seed)
    Wd, Dp, Hw, Rh = 7.0, 8.0, 5.6, 2.6
    wall, roof = mat('iron%x' % wall_hex, wall_hex), mat('ironroof%x' % roof_hex, roof_hex)
    white, glass, conc = mat('trim', 0xf2f0ea), mat('glass', 0x23282e), mat('concrete', 0x8a8a86)
    parts = []
    def corrugated(name, corners, m, along, period=0.32, amp=0.035, cols=None):
        """A flat panel (4 corners) with ripples running along `along` (0: u, 1: v)."""
        a, b, c, d = [Vector(x) for x in corners]
        nu = cols or max(2, int((b - a).length / period * 4))
        nv = 2 if along == 0 else max(2, int((d - a).length / period * 4))
        if along == 1: nu = 2
        bm = bmesh.new()
        grid = []
        nrm = (b - a).cross(d - a).normalized()
        for j in range(nv + 1):
            row = []
            for i in range(nu + 1):
                u, v = i / nu, j / nv
                p = a.lerp(b, u).lerp(d.lerp(c, u), v)
                ph = (u * (b - a).length if along == 0 else v * (d - a).length) / period * math.tau
                row.append(bm.verts.new(p + nrm * amp * math.sin(ph)))
            grid.append(row)
        for j in range(nv):
            for i in range(nu):
                bm.faces.new([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]])
        o = new_obj(name, bm)
        o.data.materials.append(m)
        smooth(o)
        ones(o)
        return o
    x0, x1, y0, y1 = -Wd / 2, Wd / 2, -Dp / 2, Dp / 2
    zb = 0.7
    # the walls: long sides plain to the eaves, gable ends up to the ridge (as two panels)
    parts.append(corrugated('wf', [(x0, y0, zb), (x1, y0, zb), (x1, y0, Hw), (x0, y0, Hw)], wall, 0))
    parts.append(corrugated('wb', [(x1, y1, zb), (x0, y1, zb), (x0, y1, Hw), (x1, y1, Hw)], wall, 0))
    parts.append(corrugated('wl', [(x0, y1, zb), (x0, y0, zb), (x0, y0, Hw), (x0, y1, Hw)], wall, 0))
    parts.append(corrugated('wr', [(x1, y0, zb), (x1, y1, zb), (x1, y1, Hw), (x1, y0, Hw)], wall, 0))
    for x, flip in ((x0, 1), (x1, -1)):
        bm = bmesh.new()
        tri = [bm.verts.new((x, y0, Hw)), bm.verts.new((x, y1, Hw)), bm.verts.new((x, 0, Hw + Rh))]
        bm.faces.new(tri if flip < 0 else tri[::-1])
        g = new_obj('gable', bm); g.data.materials.append(wall); ones(g); parts.append(g)
    # the roof: two corrugated slopes, ripples running down them, a little overhang
    o = 0.35
    parts.append(corrugated('r1', [(x0 - o, y0 - o, Hw - 0.15), (x1 + o, y0 - o, Hw - 0.15), (x1 + o, 0, Hw + Rh + 0.05), (x0 - o, 0, Hw + Rh + 0.05)], roof, 0, 0.3, 0.04))
    parts.append(corrugated('r2', [(x1 + o, y1 + o, Hw - 0.15), (x0 - o, y1 + o, Hw - 0.15), (x0 - o, 0, Hw + Rh + 0.05), (x1 + o, 0, Hw + Rh + 0.05)], roof, 0, 0.3, 0.04))
    # the base, the windows (white frames, dark glass), the door, a chimney
    parts.append(cube('base', (Wd + 0.1, Dp + 0.1, zb), (0, 0, zb / 2), conc))
    for z in (1.9, 4.2):
        for k in range(3):
            x = -2.2 + k * 2.2
            if z < 3 and k == 1: continue
            parts.append(cube('fr', (0.95, 0.1, 1.35), (x, y0 - 0.06, z), white))
            parts.append(cube('gl', (0.75, 0.1, 1.15), (x, y0 - 0.09, z), glass))
            parts.append(cube('bar', (0.05, 0.12, 1.15), (x, y0 - 0.1, z), white))
        for k in range(3):
            y = -2.6 + k * 2.6
            parts.append(cube('fr', (0.1, 0.95, 1.35), (x1 + 0.06, y, z), white))
            parts.append(cube('gl', (0.1, 0.75, 1.15), (x1 + 0.09, y, z), glass))
    parts.append(cube('attic', (0.1, 0.8, 0.9), (x1 + 0.06, 0, Hw + 0.9), white))
    parts.append(cube('door', (1.0, 0.12, 2.1), (0, y0 - 0.07, zb + 1.05), mat('door%x' % roof_hex, roof_hex)))
    parts.append(cube('step', (1.6, 0.8, zb), (0, y0 - 0.45, zb / 2), conc))
    parts.append(cube('chimney', (0.6, 0.6, 1.4), (1.2, 1.0, Hw + Rh - 0.2), conc))
    ob = join(parts, name)
    ground(ob)
    return ob

def hallgrimskirkja(name):
    """Hallgrímskirkja: the tall concrete tower, its shoulders stepping down either side in
    columns like basalt, the nave behind with its steep roof, the cross on top."""
    conc, roofm, glass = mat('church_concrete', 0xc8c6c0), mat('church_roof', 0x5a6068), mat('church_glass', 0x2a3038)
    parts = []
    # the tower: a tall shaft narrowing in steps, a belfry with louvres, the spire, the cross
    parts.append(cube('shaft', (6.0, 5.0, 52.0), (0, 0, 26.0), conc, bevel=0.15))
    parts.append(cube('shaft2', (4.4, 4.0, 12.0), (0, 0, 58.0), conc, bevel=0.1))
    for sx in (-1, 1):
        parts.append(cube('lv', (0.2, 2.8, 5.0), (sx * 2.25, 0, 57.0), glass))
    parts.append(cube('lvf', (3.0, 0.2, 5.0), (0, -2.05, 57.0), glass))
    parts.append(cube('clock', (1.8, 0.2, 1.8), (0, -2.55, 46.0), mat('clockface', 0xe8e4d8)))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=2.9, radius2=0.2, depth=9.0)
    sp = new_obj('spire', bm); sp.location = (0, 0, 68.5); sp.rotation_euler = (0, 0, math.pi / 4)
    select(sp); bpy.ops.object.transform_apply(location=True, rotation=True)
    sp.data.materials.append(conc); ones(sp); parts.append(sp)
    parts.append(cube('cross', (0.2, 0.2, 2.6), (0, 0, 74.2), conc))
    parts.append(cube('crossb', (1.4, 0.2, 0.2), (0, 0, 74.6), conc))
    # the shoulders: columns either side, stepping down, each a slim pier with a gap
    for sx in (-1, 1):
        for k in range(9):
            x = sx * (3.6 + k * 1.35)
            h = 40.0 * (1.0 - k / 9.0) ** 1.6 + 6.0
            parts.append(cube('col', (1.15, 4.0, h), (x, 0.5, h / 2), conc, bevel=0.12))
    # the front: tall narrow windows up the tower, the doors
    for z in range(4, 46, 7):
        parts.append(cube('slot', (0.5, 0.2, 4.5), (0, -2.55, z + 2.5), glass))
    parts.append(cube('door', (2.6, 0.3, 4.2), (0, -2.6, 2.1), mat('church_door', 0x3a2a20)))
    # the nave behind: long, a steep pitched roof, and the apse at the far end
    parts.append(cube('nave', (16.0, 38.0, 12.0), (0, 21.0, 6.0), conc, bevel=0.1))
    bm = bmesh.new()
    pts = [(-8.6, 12.0), (8.6, 12.0), (0, 24.0)]
    for y in (2.0, 40.0):
        pass
    v = [bm.verts.new((x, y, z)) for y in (2.0, 40.0) for x, z in pts]
    bm.faces.new([v[0], v[1], v[4], v[3]]); bm.faces.new([v[1], v[2], v[5], v[4]]); bm.faces.new([v[2], v[0], v[3], v[5]])
    bm.faces.new([v[0], v[2], v[1]]); bm.faces.new([v[3], v[4], v[5]])
    rf = new_obj('roof', bm); rf.data.materials.append(roofm); ones(rf); parts.append(rf)
    for k in range(6):
        parts.append(cube('navewin', (0.25, 1.6, 7.0), (8.05, 6.0 + k * 6.0, 5.5), glass))
        parts.append(cube('navewin', (0.25, 1.6, 7.0), (-8.05, 6.0 + k * 6.0, 5.5), glass))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=7.0, radius2=7.0, depth=10.0)
    ap = new_obj('apse', bm); ap.location = (0, 40.0, 5.0)
    select(ap); bpy.ops.object.transform_apply(location=True)
    ap.data.materials.append(conc); ones(ap); parts.append(ap)
    ob = join(parts, name)
    shade(ob, lambda p, n: (0.82,) * 3 if n.z < 0.5 and (n.x > 0.5 or n.y > 0.5) else (1.0,) * 3)
    ground(ob)
    return ob

# ------------------------------------------------------------------ plants
def lupines(name, seed):
    """A clump of Nootka lupines: purple spires over a ring of hand-shaped leaves."""
    rng = random.Random(seed)
    leaf, purple = mat('lupine_leaf', 0x4a6a32), mat('lupine', 0x6a4aa8)
    parts = []
    for k in range(9):
        a = rng.uniform(0, math.tau); d = rng.uniform(0, 0.35)
        x, y = math.cos(a) * d, math.sin(a) * d
        h = rng.uniform(0.55, 0.85)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=0.05, radius2=0.012, depth=h * 0.45)
        sp = new_obj('spire', bm); sp.location = (x, y, h * 0.775)
        select(sp); bpy.ops.object.transform_apply(location=True)
        sp.data.materials.append(purple)
        shade(sp, lambda p, n, h=h: (min(1.0, 0.75 + (p.z - h * 0.55) / (h * 0.45) * 0.45),) * 3)
        parts.append(sp)
        parts.append(tube('stem', [(x, y, 0), (x * 0.9, y * 0.9, h * 0.55)], 0.01, leaf, caps=False))
        ones(parts[-1])
    for k in range(10):
        a = math.tau * k / 10 + rng.uniform(-0.2, 0.2)
        bm = bmesh.new()
        c = bm.verts.new((0, 0, 0))
        ring = [bm.verts.new((math.cos(t) * 0.16, math.sin(t) * 0.16, 0.02 * math.sin(t * 4))) for t in [math.tau * i / 8 for i in range(8)]]
        for i in range(8): bm.faces.new([c, ring[i], ring[(i + 1) % 8]])
        lf = new_obj('leaf', bm)
        lf.location = (math.cos(a) * 0.32, math.sin(a) * 0.32, rng.uniform(0.12, 0.3)); lf.rotation_euler = (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0)
        select(lf); bpy.ops.object.transform_apply(location=True, rotation=True)
        lf.data.materials.append(leaf); ones(lf); parts.append(lf)
    ob = join(parts, name)
    ground(ob)
    return ob

if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    print('Iceland assets, part two:')
    made = []
    def put(ob, x, y): made.append([ob.name, x, y])
    put(export(puffin('puffin'), 'puffin'), 0, -2)
    put(export(whale('humpback'), 'humpback'), -14, 18)
    put(export(sun_voyager('sun_voyager'), 'sun_voyager'), -6, 4)
    put(export(fishing_boat('fishing_boat'), 'fishing_boat'), 4, 6)
    put(export(fishing_boat('fishing_boat_red', 0xf0eee8, 0xb02a22), 'fishing_boat_red'), 8, 6)
    put(export(dc3('dc3_wreck'), 'dc3_wreck'), 18, 14)
    for i, (w, r) in enumerate([(0xe8c040, 0xb02a22), (0x3a6aa0, 0xe8e4dc), (0xc83a30, 0x3a4048), (0xf0eee6, 0xb02a22)]):
        put(export(iron_house('iron_house_%d' % i, w, r, i), 'iron_house_%d' % i), -12 + i * 8.5, -8)
    put(export(lupines('lupines', 3), 'lupines'), 2, -3)
    put(export(hallgrimskirkja('hallgrimskirkja'), 'hallgrimskirkja'), 30, 60)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'iceland2.blend'))
    import json
    json.dump(made, open('/tmp/iceland2_layout.json', 'w'))

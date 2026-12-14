"""Iceland's asset set, built in Blender (bpy, headless) and exported as glTF to assets/models/iceland/.
Only the things that are hard to make from boxes in code: animals, organic rock and ice, turf,
hanging fish. Flat colours per part (materials) times a per-vertex shade (COLOR_0), no textures:
the game bakes them into its vertex-colour material (ModelLib.asset). Forward is -Y here (+Z in
the game), the origin on the ground in the middle.
    python3 iceland.py            build and export everything
"""
import math, random, os
import bpy, bmesh
from mathutils import Vector, noise, Matrix
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'assets', 'models', 'iceland')
os.makedirs(OUT, exist_ok=True)

def srgb(h):
    c = [((h >> 16) & 255) / 255, ((h >> 8) & 255) / 255, (h & 255) / 255]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]

_mats = {}
def mat(name, hexc):
    key = (name, hexc)
    if key in _mats: return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = srgb(hexc)
    m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.85
    _mats[key] = m
    return m

def new_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob

def select(ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob

def apply_mods(ob):
    select(ob)
    for m in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)

def displace(ob, strength, size, seed=0):
    tex = bpy.data.textures.new('n%d' % seed, 'CLOUDS')
    tex.noise_scale = size
    tex.noise_depth = 2
    m = ob.modifiers.new('d', 'DISPLACE')
    m.texture = tex; m.strength = strength; m.mid_level = 0.5
    m.texture_coords = 'OBJECT'
    e = bpy.data.objects.new('e%d' % seed, None)
    e.location = (seed * 13.1, seed * 7.7, seed * 3.3)
    bpy.context.collection.objects.link(e)
    m.texture_coords_object = e
    apply_mods(ob)

def skin(name, verts, edges, radii, subdiv=1):
    """An organic body from a stick figure: Blender's Skin modifier, smoothed."""
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, edges, [])
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.modifiers.new('skin', 'SKIN')
    for i, r in enumerate(radii):
        ob.data.skin_vertices[0].data[i].radius = r if isinstance(r, tuple) else (r, r)
    ob.data.skin_vertices[0].data[0].use_root = True
    s = ob.modifiers.new('sub', 'SUBSURF'); s.levels = subdiv; s.render_levels = subdiv
    apply_mods(ob)
    return ob

def shade(ob, fn):
    """Per-vertex shade: fn(world position, normal) -> (r, g, b) multiplier."""
    me = ob.data
    if not me.color_attributes: me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER')
    ca = me.color_attributes[0]
    me.color_attributes.active_color = ca
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index]
            p = ob.matrix_world @ v.co
            c = fn(p, (ob.matrix_world.to_3x3() @ v.normal).normalized())
            ca.data[li].color = (c[0], c[1], c[2], 1.0)

def smooth(ob, on=True):
    for p in ob.data.polygons: p.use_smooth = on

def join(objs, name):
    select(objs[0])
    for o in objs[1:]: o.select_set(True)
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    # every part needs a shade layer for the join to keep them
    return ob

def ground(ob):
    """Origin on the ground under the middle."""
    bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    minz = min(v.z for v in bb)
    cx = (min(v.x for v in bb) + max(v.x for v in bb)) / 2
    cy = (min(v.y for v in bb) + max(v.y for v in bb)) / 2
    ob.data.transform(Matrix.Translation((-cx, -cy, -minz)))
    ob.location = (0, 0, 0)

def export(ob, fname):
    select(ob)
    kw = dict(filepath=os.path.join(OUT, fname + '.glb'), export_format='GLB', use_selection=True, export_apply=True)
    try: bpy.ops.export_scene.gltf(**kw, export_vertex_color='ACTIVE')
    except TypeError: bpy.ops.export_scene.gltf(**kw, export_colors=True)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print('  %-22s %6d triangles' % (fname, tris))
    return ob

def ones(ob): shade(ob, lambda p, n: (1, 1, 1))

def paint_faces(ob, m, pick):
    """Faces where pick(centre, normal) get material m (vertex shades can't go above 1)."""
    ob.data.materials.append(m)
    k = len(ob.data.materials) - 1
    mw = ob.matrix_world
    for poly in ob.data.polygons:
        if pick(mw @ poly.center, (mw.to_3x3() @ poly.normal).normalized()): poly.material_index = k

def nz(p, s=1.0, seed=0.0):
    return noise.noise(Vector((p.x * s + seed, p.y * s - seed, p.z * s)))

# ============================================================== animals
def horse(name, coat, mane, seed=1):
    # a stocky Icelandic horse, ~1.35 m at the withers; forward is -Y
    V = [(0, 0.55, 1.08), (0, 0.15, 1.12), (0, -0.3, 1.18), (0, -0.55, 1.25),        # 0-3 rump .. withers
         (0, -0.78, 1.55), (0, -0.95, 1.72), (0, -1.12, 1.62), (0, -1.3, 1.42),       # 4-7 neck, poll, face, muzzle
         (0.17, -0.45, 0.95), (0.18, -0.48, 0.5), (0.17, -0.5, 0.08),                 # 8-10 front legs
         (-0.17, -0.45, 0.95), (-0.18, -0.48, 0.5), (-0.17, -0.5, 0.08),
         (0.17, 0.45, 0.95), (0.2, 0.55, 0.5), (0.17, 0.5, 0.08),                     # 14-16 hind legs
         (-0.17, 0.45, 0.95), (-0.2, 0.55, 0.5), (-0.17, 0.5, 0.08),
         (0, 0.68, 1.05), (0, 0.8, 0.6), (0.09, -1.02, 1.85), (-0.09, -1.02, 1.85)]   # 20-21 tail, 22-23 ears
    E = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (2, 8), (8, 9), (9, 10), (2, 11), (11, 12), (12, 13),
         (0, 14), (14, 15), (15, 16), (0, 17), (17, 18), (18, 19), (0, 20), (20, 21), (5, 22), (5, 23)]
    R = [(0.32, 0.36), (0.35, 0.39), (0.34, 0.38), (0.28, 0.34), 0.2, 0.14, 0.12, 0.1,
         0.13, 0.08, 0.075, 0.13, 0.08, 0.075, 0.15, 0.095, 0.075, 0.15, 0.095, 0.075, 0.07, 0.11, 0.035, 0.035]
    body = skin(name, V, E, R)
    smooth(body)
    body.data.materials.append(mat('coat', coat))
    shade(body, lambda p, n: (0.25, 0.22, 0.2) if p.z < 0.14 else (1.0 - 0.12 * max(0, -n.z), ) * 3)
    # the thick mane and forelock, the long tail: a flat chain of blobs along the neck
    mv = [(0, -0.6, 1.42), (0, -0.75, 1.66), (0, -0.92, 1.84), (0, -1.06, 1.82)]
    mn = skin(name + 'm', mv, [(0, 1), (1, 2), (2, 3)], [(0.09, 0.16), (0.09, 0.17), (0.08, 0.14), (0.07, 0.1)], 1)
    displace(mn, 0.05, 0.08, seed)
    tv = [(0, 0.7, 1.08), (0, 0.85, 0.75), (0, 0.9, 0.35)]
    tl = skin(name + 't', tv, [(0, 1), (1, 2)], [0.11, 0.14, 0.09], 1)
    displace(tl, 0.05, 0.08, seed + 1)
    for o in (mn, tl):
        smooth(o); o.data.materials.append(mat('mane', mane)); ones(o)
    ob = join([body, mn, tl], name)
    ground(ob)
    return ob

def sheep(name, wool, face, seed=2):
    V = [(0, 0.38, 0.62), (0, 0.0, 0.66), (0, -0.36, 0.66), (0, -0.55, 0.74), (0, -0.7, 0.74),
         (0.13, -0.28, 0.45), (0.13, -0.3, 0.02), (-0.13, -0.28, 0.45), (-0.13, -0.3, 0.02),
         (0.13, 0.3, 0.45), (0.13, 0.32, 0.02), (-0.13, 0.3, 0.45), (-0.13, 0.32, 0.02), (0.1, -0.56, 0.8), (-0.1, -0.56, 0.8)]
    E = [(0, 1), (1, 2), (2, 3), (3, 4), (2, 5), (5, 6), (2, 7), (7, 8), (0, 9), (9, 10), (0, 11), (11, 12), (3, 13), (3, 14)]
    R = [0.3, 0.34, 0.3, 0.1, 0.07, 0.07, 0.035, 0.07, 0.035, 0.07, 0.035, 0.07, 0.035, 0.035, 0.035]
    ob = skin(name, V, E, R)
    # the fleece: lumpy, only on the body
    me = ob.data
    for v in me.vertices:
        p = v.co
        if p.z > 0.38 and -0.45 < p.y < 0.45:
            v.co += v.normal * (0.03 + 0.04 * nz(p, 9.0, seed))
    smooth(ob)
    ob.data.materials.append(mat('wool', wool))
    fr, fg, fb = srgb(face)[:3]; wr, wg, wb = srgb(wool)[:3]
    k = (fr / max(wr, 0.01), fg / max(wg, 0.01), fb / max(wb, 0.01))
    shade(ob, lambda p, n: k if (p.z < 0.38 or p.y < -0.48) else (1, 1, 1))
    ground(ob)
    return ob

# ============================================================== rock, ice, steam
def boulder(name, size, seed, moss=True, flat=1.0):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=size)
    ob = new_obj(name, bm)
    ob.scale = (1.0 + 0.3 * random.Random(seed).random(), 1.0, 0.65 * flat)
    select(ob); bpy.ops.object.transform_apply(scale=True)
    displace(ob, size * 0.55, size * 0.45, seed)
    displace(ob, size * 0.12, size * 0.1, seed + 50)
    smooth(ob, False)
    ob.data.materials.append(mat('basalt', 0x4c4c4e))
    if moss: paint_faces(ob, mat('moss', 0x7a8a4a), lambda p, n: n.z + 0.35 * nz(p, 2.5, seed) > 0.45)
    shade(ob, lambda p, n: (0.8 + 0.2 * nz(p, 4.0, seed),) * 3)
    ground(ob)
    ob.data.transform(Matrix.Translation((0, 0, -size * 0.12)))   # sunk in a little
    return ob

def iceberg(name, size, seed):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=size)
    ob = new_obj(name, bm)
    ob.scale = (1.3, 1.0, 0.75)
    select(ob); bpy.ops.object.transform_apply(scale=True)
    displace(ob, size * 0.7, size * 0.6, seed)
    smooth(ob, False)
    ob.data.materials.append(mat('ice', 0xd4eaf6))
    def f(p, n):
        band = math.sin(p.z * 6.0 / size + nz(p, 1.5, seed) * 3.0)
        if band > 0.5: return (0.62, 0.84, 1.0)    # blue bands of old ice
        if p.z < 0.1 * size: return (0.75, 0.9, 1.0)
        return (1.0,) * 3
    shade(ob, f)
    ground(ob)
    # a third of it stays under the water: the origin at the waterline
    ob.data.transform(Matrix.Translation((0, 0, -size * 0.45)))
    return ob

def basalt(name, seed, n=34, tall=3.0):
    """Hexagonal basalt columns in a cluster, stepped like Reynisfjara's."""
    rng = random.Random(seed)
    parts = []
    r = 0.36
    k = 0
    for q in range(-4, 5):
        for s in range(-3, 4):
            x = r * 1.732 * (q + s * 0.5); y = r * 1.5 * s
            d = math.hypot(x, y * 1.4)
            if d > 2.6 + rng.uniform(-0.4, 0.4): continue
            h = max(0.3, tall * (1.0 - d / 3.2) + rng.uniform(-0.5, 0.5))
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=r * 0.97, radius2=r * 0.97, depth=h)
            o = new_obj('col%d' % k, bm)
            o.location = (x, y, h / 2)
            o.rotation_euler = (rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0)
            bev = o.modifiers.new('b', 'BEVEL'); bev.width = 0.04; bev.segments = 1
            apply_mods(o)
            select(o); bpy.ops.object.transform_apply(location=True, rotation=True)
            o.data.materials.append(mat('basalt', 0x4c4c4e))
            sh = rng.uniform(0.75, 1.1)
            shade(o, lambda p, nn, sh=sh: (min(1.0, sh * (1.2 if nn.z > 0.8 else 0.9)),) * 3)
            parts.append(o); k += 1
    ob = join(parts, name)
    ground(ob)
    return ob

def geyser_rim(name, seed):
    """The sinter mound round a geyser's pool: grey-white silica, orange bacterial mats down the
    runoff, the funnel in the middle (the game puts the water and the eruption in it)."""
    prof = [(0.0, -1.6), (0.35, -1.2), (0.7, -0.4), (1.0, 0.15), (1.3, 0.42), (1.8, 0.5), (2.6, 0.42), (3.6, 0.25), (5.0, 0.08), (6.5, -0.15)]
    bm = bmesh.new()
    N = 48
    rings = []
    for (rad, z) in prof:
        ring = []
        for j in range(N):
            a = math.tau * j / N
            rr = rad * (1.0 + 0.08 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, rad))))
            ring.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z + 0.06 * noise.noise(Vector((a, rad, 1.0))))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for j in range(N):
            bm.faces.new([rings[i][j], rings[i][(j + 1) % N], rings[i + 1][(j + 1) % N], rings[i + 1][j]])
    ob = new_obj(name, bm)
    bpy.ops.object.select_all(action='DESELECT')
    smooth(ob)
    select(ob); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.materials.append(mat('sinter', 0xb8b6ae))
    paint_faces(ob, mat('ochre', 0xc0642a), lambda p, n: 1.0 < math.hypot(p.x, p.y) < 5.5 and math.cos(math.atan2(p.y, p.x) - 0.6) > 0.82 + 0.1 * nz(p, 1.0, seed))
    paint_faces(ob, mat('wet', 0x5a7484), lambda p, n: math.hypot(p.x, p.y) < 1.0)
    shade(ob, lambda p, n: (0.62 + 0.1 * nz(p, 1.5, seed), 0.6, 0.55) if math.hypot(p.x, p.y) > 4.2 else (1.0 - 0.08 * abs(nz(p, 3.0, seed)),) * 3)
    return ob

# ============================================================== people's things
def cairn(name, seed):
    rng = random.Random(seed)
    parts = []
    z = 0.0
    layers = 9
    for L in range(layers):
        rad = 0.55 * (1.0 - L / layers) + 0.12
        cnt = max(1, int(7 * (1.0 - L / layers)) + 1)
        th = rng.uniform(0.12, 0.2)
        for k in range(cnt):
            a = math.tau * k / cnt + rng.uniform(-0.3, 0.3)
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            o = new_obj('st', bm)
            o.scale = (rng.uniform(0.22, 0.38), rng.uniform(0.18, 0.3), th)
            o.location = (math.cos(a) * rad * 0.7, math.sin(a) * rad * 0.7, z + th / 2)
            o.rotation_euler = (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), rng.uniform(0, 3.14))
            select(o); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            bev = o.modifiers.new('b', 'BEVEL'); bev.width = 0.03; bev.segments = 1
            apply_mods(o)
            o.data.materials.append(mat('stone', 0x55524e))
            g = rng.uniform(0.75, 1.15)
            lich = rng.random() < 0.3
            shade(o, lambda p, n, g=g, lich=lich: (min(1, g * 1.1), min(1, g * 1.08), g * 0.8) if lich and n.z > 0.5 else (min(1, g),) * 3)
            parts.append(o)
        z += th * 0.9
    ob = join(parts, name)
    ground(ob)
    return ob

def fish_rack(name, seed):
    """A stockfish rack (hjallur): a row of A-frames of driftwood poles, three rails, cod hung
    in pairs by the tail over them, drying grey-brown in the wind."""
    rng = random.Random(seed)
    parts = []
    L = 7.0
    wood = mat('wood', 0x7a6a58)
    def pole(a, b, r):
        a, b = Vector(a), Vector(b)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=False, segments=6, radius1=r, radius2=r * 0.85, depth=(b - a).length)
        o = new_obj('p', bm)
        o.location = (a + b) / 2
        o.rotation_euler = (b - a).to_track_quat('Z', 'Y').to_euler()
        select(o); bpy.ops.object.transform_apply(location=True, rotation=True)
        o.data.materials.append(wood)
        sh = rng.uniform(0.8, 1.1)
        shade(o, lambda p, n, sh=sh: (sh,) * 3)
        parts.append(o)
    for x in [-L / 2, 0.0, L / 2]:
        for sy in (-1, 1):
            pole((x + rng.uniform(-0.05, 0.05), sy * 0.9, 0), (x, sy * 0.08, 2.55), 0.07)
    for y, z in [(0.0, 2.45), (-0.35, 1.75), (0.35, 1.75)]:
        pole((-L / 2 - 0.3, y, z), (L / 2 + 0.3, y, z), 0.05)
    # the fish: a lofted body, flattened, a tail fin; pairs hang either side of a rail
    fishm = mat('stockfish', 0xb8ab94)
    for (y, z) in [(0.0, 2.45), (-0.35, 1.75), (0.35, 1.75)]:
        x = -L / 2 + 0.25
        while x < L / 2 - 0.2:
            for side in (-1, 1):
                ln = rng.uniform(0.55, 0.75)
                bm = bmesh.new()
                rings = []
                for i in range(7):
                    t = i / 6
                    w = math.sin(min(1.0, t * 1.3) * math.pi) * 0.06 + 0.01
                    ring = []
                    for j in range(6):
                        a = math.tau * j / 6
                        ring.append(bm.verts.new((math.cos(a) * w * 1.6, math.sin(a) * w * 0.45, -t * ln)))
                    rings.append(ring)
                for i in range(6):
                    for j in range(6):
                        bm.faces.new([rings[i][j], rings[i][(j + 1) % 6], rings[i + 1][(j + 1) % 6], rings[i + 1][j]])
                # the tail fin at the top, where the string is
                t0 = bm.verts.new((-0.09, 0, 0.1)); t1 = bm.verts.new((0.09, 0, 0.1)); t2 = bm.verts.new((0, 0, -0.02))
                bm.faces.new([t0, t1, t2])
                o = new_obj('f', bm)
                o.location = (x, y + side * 0.07, z - 0.04)
                o.rotation_euler = (side * rng.uniform(0.05, 0.18), 0, rng.uniform(-0.3, 0.3))
                select(o); bpy.ops.object.transform_apply(location=True, rotation=True)
                smooth(o)
                o.data.materials.append(fishm)
                sh = rng.uniform(0.8, 1.0)
                shade(o, lambda p, n, sh=sh, z=z: (sh * (0.8 if p.z < z - 0.5 else 1.0),) * 3)
                parts.append(o)
            x += rng.uniform(0.2, 0.28)
    ob = join(parts, name)
    ground(ob)
    return ob

def turf_house(name, seed, gables=3):
    """A row of turf-house gables (like Glaumbær): timber gable fronts, white boards with dark
    bargeboards, a door in the middle one, a window each; between and behind them the thick turf:
    heavy grassy roofs coming down nearly to the ground, walls of turf on stone courses."""
    rng = random.Random(seed)
    parts = []
    W, D, H, RH = 3.6, 7.0, 1.5, 2.0
    turf = mat('turf', 0x5f7a3a)
    span = gables * (W + 0.6)
    # one turf mass for the whole row: each bay a ridge, joined in valleys, eaves near the ground
    bm = bmesh.new()
    xs = []
    for g in range(gables):
        x = (g - (gables - 1) / 2) * (W + 0.6)
        xs.append(x)
    prof = []
    prof.append((xs[0] - W / 2 - 1.0, 0.0))
    for g, x in enumerate(xs):
        prof += [(x - W / 2 - 0.3, H + 0.15 if g else 0.55), (x - 0.7, H + RH - 0.25), (x, H + RH), (x + 0.7, H + RH - 0.25)]
        if g < gables - 1: prof.append((x + W / 2 + 0.3, H + 0.15))
    prof += [(xs[-1] + W / 2 + 0.3, 0.55), (xs[-1] + W / 2 + 1.0, 0.0)]
    rows = []
    for yi in range(8):
        t = yi / 7
        y = -D / 2 + 0.1 + (D + 0.6) * t
        drop = max(0.0, (t - 0.8) / 0.2)       # the back sinks into the hillside
        rows.append([bm.verts.new((px, y, pz * (1.0 - 0.85 * drop))) for px, pz in prof])
    for i in range(7):
        for j in range(len(prof) - 1):
            bm.faces.new([rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]])
    o = new_obj('roof', bm)
    sol = o.modifiers.new('t', 'SOLIDIFY'); sol.thickness = 0.4; sol.offset = -1.0
    sub = o.modifiers.new('s', 'SUBSURF'); sub.levels = 1
    apply_mods(o)
    displace(o, 0.16, 0.45, seed)
    smooth(o)
    o.data.materials.append(turf)
    shade(o, lambda p, n: (0.85, 0.75, 0.6) if p.z < 0.35 else (0.85 + 0.15 * nz(p, 2.0, seed), 0.88 + 0.12 * nz(p, 2.0, seed), 0.75))
    parts.append(o)
    # the gable fronts
    boards = mat('boards', 0xece8dc)
    dark = mat('tar', 0x2a2420)
    for g, x in enumerate(xs):
        fy = -D / 2
        bm = bmesh.new()
        pts = [(-W / 2 + 0.2, 0), (W / 2 - 0.2, 0), (W / 2 - 0.2, H + 0.1), (0, H + RH - 0.1), (-W / 2 + 0.2, H + 0.1)]
        bm.faces.new([bm.verts.new((x + px, fy, pz)) for px, pz in pts])
        o = new_obj('gable', bm)
        sol = o.modifiers.new('s', 'SOLIDIFY'); sol.thickness = 0.1
        apply_mods(o)
        o.data.materials.append(boards); ones(o)
        parts.append(o)
        def box(cx, cy, cz, sx, sy, sz, m, rot=0.0):
            bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
            b = new_obj('b', bm)
            b.scale = (sx, sy, sz); b.location = (cx, cy, cz); b.rotation_euler = (0, rot, 0)
            select(b); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            b.data.materials.append(m); ones(b); parts.append(b)
        # battens, the bargeboards up the gable edges, the tarred sill
        for k in range(1, 6):
            bx = -W / 2 + 0.2 + (W - 0.4) * k / 6
            top = H + 0.1 + (RH - 0.2) * (1.0 - abs(bx) / (W / 2 - 0.2))
            box(x + bx, fy - 0.06, top / 2, 0.06, 0.04, top, mat('batten', 0xd6d2c6))
        ang = math.atan2(RH - 0.2, W / 2 - 0.2)
        ln = math.hypot(RH - 0.2, W / 2 - 0.2) + 0.25
        for sx in (-1, 1):
            box(x + sx * (W / 4 - 0.1), fy - 0.09, H + 0.1 + (RH - 0.2) / 2, ln, 0.06, 0.18, dark, sx * ang)
        box(x, fy - 0.05, 0.12, W - 0.3, 0.1, 0.24, dark)
        if g == gables // 2:
            box(x, fy - 0.07, 0.85, 0.85, 0.06, 1.5, mat('door', 0x8a2a20))
        else:
            box(x, fy - 0.07, 0.95, 0.6, 0.06, 0.6, mat('glass', 0x23282e))
        box(x, fy - 0.07, H + 0.75, 0.42, 0.06, 0.42, mat('glass', 0x23282e))
    ob = join(parts, name)
    ground(ob)
    return ob

# ============================================================== build it all
if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = []
    def place(ob, x, y):
        made.append((ob, x, y))
    print('Iceland assets:')
    place(export(horse('horse_chestnut', 0x8a4a24, 0xe0c48a, 1), 'horse_chestnut'), 0, 0)
    place(export(horse('horse_black', 0x26221f, 0x1c1a18, 3), 'horse_black'), 2.0, 0)
    place(export(horse('horse_grey', 0xc8c4bc, 0xe8e4dc, 5), 'horse_grey'), 4.0, 0)
    place(export(sheep('sheep_white', 0xe8e2d4, 0x3a3430, 2), 'sheep_white'), 6.0, 0.5)
    place(export(sheep('sheep_black', 0x3a3430, 0x24201c, 4), 'sheep_black'), 7.2, 0.5)
    for i, (s, f) in enumerate([(0.8, 1.0), (1.4, 0.8), (2.4, 0.6)]):
        place(export(boulder('lava_moss_%d' % i, s, 20 + i, True, f), 'lava_moss_%d' % i), -3 - i * 3.5, 4)
    place(export(boulder('lava_bare', 1.1, 40, False), 'lava_bare'), -13, 4)
    for i, s in enumerate([1.5, 3.5]):
        place(export(iceberg('iceberg_%d' % i, s, 60 + i), 'iceberg_%d' % i), 8 + i * 6, 6)
    place(export(basalt('basalt_columns', 7), 'basalt_columns'), -6, 11)
    place(export(geyser_rim('geyser_rim', 9), 'geyser_rim'), 4, 14)
    place(export(cairn('cairn', 11), 'cairn'), 9.5, 1.5)
    place(export(fish_rack('fish_rack', 13), 'fish_rack'), -4, -4)
    place(export(turf_house('turf_house', 15), 'turf_house'), 12, -6)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'iceland.blend'))
    import json
    json.dump([[o.name, x, y] for o, x, y in made], open('/tmp/iceland_layout.json', 'w'))

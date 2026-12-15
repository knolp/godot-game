"""The riding horse: an Icelandic horse, saddled and bridled, rigged and animated in its gaits, for
the game to ride (scripts/horse.gd). Built like the standing horses in iceland.py (Blender's Skin
modifier over a stick figure), then given a skeleton along the same sticks and weighted by distance
to them (the skin hugs the sticks, so that's all a weight needs), and one looping action per gait,
each exactly one stride long over one second (the game sets the playback rate from the speed):

    stand    still, the head turning a little, the tail swishing
    walk     four-beat, the feet in the order left hind, left fore, right hind, right fore
    tolt     the tölt: the same four beats, fast, the back dead level, the forelegs lifted high
    trot     two-beat diagonal pairs, the body bouncing
    canter   three-beat with a moment of suspension, the body rocking
    pace     the flying pace (skeið): two-beat lateral pairs, stretched out low, very fast

Forward is -Y here (+Z in the game), the origin on the ground under the middle.
    python3 riding_horse.py        builds riding_horse_chestnut.glb and riding_horse_grey.glb
"""
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector, Quaternion, Matrix
import iceland
from iceland import mat, skin, smooth, shade, displace, ones, join, select, OUT, srgb

SHIFT = Vector((0, 0.2, 0))          # the middle of the horse to the origin (it's longer in front)

# the stick figure (as iceland.horse), shifted to the origin
V = [(0, 0.55, 1.08), (0, 0.15, 1.12), (0, -0.3, 1.18), (0, -0.55, 1.25),
     (0, -0.78, 1.55), (0, -0.95, 1.72), (0, -1.12, 1.62), (0, -1.3, 1.42),
     (0.17, -0.45, 0.95), (0.18, -0.48, 0.5), (0.17, -0.5, 0.08),
     (-0.17, -0.45, 0.95), (-0.18, -0.48, 0.5), (-0.17, -0.5, 0.08),
     (0.17, 0.45, 0.95), (0.2, 0.55, 0.5), (0.17, 0.5, 0.08),
     (-0.17, 0.45, 0.95), (-0.2, 0.55, 0.5), (-0.17, 0.5, 0.08),
     (0, 0.68, 1.05), (0, 0.8, 0.6), (0.09, -1.02, 1.85), (-0.09, -1.02, 1.85)]
V = [tuple(Vector(v) + SHIFT) for v in V]
E = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (2, 8), (8, 9), (9, 10), (2, 11), (11, 12), (12, 13),
     (0, 14), (14, 15), (15, 16), (0, 17), (17, 18), (18, 19), (0, 20), (20, 21), (5, 22), (5, 23)]
R = [(0.32, 0.36), (0.35, 0.39), (0.34, 0.38), (0.28, 0.34), 0.2, 0.14, 0.12, 0.1,
     0.13, 0.08, 0.075, 0.13, 0.08, 0.075, 0.15, 0.095, 0.075, 0.15, 0.095, 0.075, 0.07, 0.11, 0.035, 0.035]

def P(i): return Vector(V[i])

# bones: name, head, tail, parent; and the segments of the stick figure each one owns (for weights)
LEGS = {'FL': (8, 9, 10), 'FR': (11, 12, 13), 'HL': (14, 15, 16), 'HR': (17, 18, 19)}
BONES = [('root', Vector((0, 0, 0)), Vector((0, 0, 0.4)), None, []),
         ('body', P(1), P(3), 'root', [(0, 1), (1, 2), (2, 3)]),
         ('neck', P(3), P(5), 'body', [(3, 4), (4, 5)]),
         ('head', P(5), P(7), 'neck', [(5, 6), (6, 7), (5, 22), (5, 23)]),
         ('tail', P(20), P(21), 'body', [(0, 20), (20, 21)])]
for k, (a, b, c) in LEGS.items():
    top = P(a) + Vector((0, 0, 0.1))
    BONES.append(('leg_%s_u' % k, top, P(b), 'body', [(a, b)]))
    BONES.append(('leg_%s_l' % k, P(b), P(c), 'leg_%s_u' % k, [(b, c)]))

def body_mesh(name, coat, mane, seed):
    body = skin(name, V, E, R)
    smooth(body)
    body.data.materials.append(mat('coat', coat))
    shade(body, lambda p, n: (0.25, 0.22, 0.2) if p.z < 0.14 else (1.0 - 0.12 * max(0, -n.z),) * 3)
    mv = [tuple(Vector(v) + SHIFT) for v in [(0, -0.6, 1.42), (0, -0.75, 1.66), (0, -0.92, 1.84), (0, -1.06, 1.82)]]
    mn = skin(name + 'm', mv, [(0, 1), (1, 2), (2, 3)], [(0.09, 0.16), (0.09, 0.17), (0.08, 0.14), (0.07, 0.1)], 1)
    displace(mn, 0.05, 0.08, seed)
    tv = [tuple(Vector(v) + SHIFT) for v in [(0, 0.7, 1.08), (0, 0.85, 0.75), (0, 0.9, 0.35)]]
    tl = skin(name + 't', tv, [(0, 1), (1, 2)], [0.11, 0.14, 0.09], 1)
    displace(tl, 0.05, 0.08, seed + 1)
    for o in (mn, tl):
        smooth(o); o.data.materials.append(mat('mane', mane)); ones(o)
    return [body, mn, tl]

def cube(name, size, loc, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    ob.data.materials.append(m)
    ones(ob)
    return ob

def shell(name, y0, y1, a0, a1, off, thick, m, cy=1.18, rx=0.355, rz=0.40, ny=5, na=12):
    """A piece draped round the body: the body's section an ellipse (centre height cy, half-width
    rx, half-height rz) from y0 to y1, round from angle a0 to a1 (0 = the top of the back,
    + towards the horse's left), standing off the hide by off, thick."""
    import bmesh
    bm = bmesh.new()
    rows = []
    for side in (0, 1):
        grid = []
        for iy in range(ny + 1):
            y = y0 + (y1 - y0) * iy / ny + SHIFT.y
            row = []
            for ia in range(na + 1):
                a = a0 + (a1 - a0) * ia / na
                o = off + (thick if side else 0.0)
                row.append(bm.verts.new((math.sin(a) * (rx + o), y, cy + math.cos(a) * (rz + o))))
            grid.append(row)
        rows.append(grid)
    inner, outer = rows
    for iy in range(ny):
        for ia in range(na):
            bm.faces.new([outer[iy][ia], outer[iy][ia + 1], outer[iy + 1][ia + 1], outer[iy + 1][ia]])
            bm.faces.new([inner[iy][ia], inner[iy + 1][ia], inner[iy + 1][ia + 1], inner[iy][ia + 1]])
    for iy in range(ny):
        for ia in (0, na):
            bm.faces.new([inner[iy][ia], outer[iy][ia], outer[iy + 1][ia], inner[iy + 1][ia]])
    for ia in range(na):
        for iy in (0, ny):
            bm.faces.new([inner[iy][ia], inner[iy][ia + 1], outer[iy][ia + 1], outer[iy][ia]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(m)
    ones(ob)
    return ob

def rod(name, a, b, r, m):
    d = b - a
    mid = (a + b) / 2
    ob = cube(name, (r, d.length, r), mid, m)
    # (the cube's mesh sits round its own origin, at mid: turn it there)
    q = Vector((0, 1, 0)).rotation_difference(d.normalized())
    ob.data.transform(q.to_matrix().to_4x4())
    return ob

def tack():
    """The saddle on its blanket, girthed round the belly, stirrups on their leathers, the bridle,
    and the reins up over the neck to the pommel."""
    leather, blanket, steel = mat('leather', 0x3a2418), mat('blanket', 0x8a1f24), mat('steel', 0x9aa0a6)
    s = SHIFT
    parts = []
    # (the body's section under the saddle, as the skin made it: half-width 0.35, half-height 0.39)
    parts.append(shell('blanket', -0.42, 0.2, -1.25, 1.25, 0.012, 0.02, blanket))
    parts.append(shell('seat', -0.36, 0.12, -1.0, 1.0, 0.035, 0.05, leather))
    parts.append(shell('pommel', -0.38, -0.3, -0.45, 0.45, 0.085, 0.07, leather))
    parts.append(shell('cantle', 0.06, 0.14, -0.55, 0.55, 0.085, 0.09, leather))
    # the girth: a band right round the belly behind the elbows
    parts.append(shell('girth', -0.32, -0.24, -3.0, 3.0, 0.008, 0.012, leather, na=24))
    for sx in (-1, 1):
        parts.append(rod('stirrup_leather', Vector((sx * 0.37, -0.14, 1.5)) + s, Vector((sx * 0.4, -0.16, 0.98)) + s, 0.035, leather))
        parts.append(cube('stirrup', (0.12, 0.09, 0.025), Vector((sx * 0.41, -0.16, 0.95)) + s, steel))
        parts.append(cube('stirrup_side', (0.02, 0.02, 0.1), Vector((sx * 0.41 + 0.05, -0.16, 0.99)) + s, steel))
        parts.append(cube('stirrup_side', (0.02, 0.02, 0.1), Vector((sx * 0.41 - 0.05, -0.16, 0.99)) + s, steel))
        # the bridle's cheek pieces, the bit rings
        parts.append(rod('cheek', Vector((sx * 0.095, -0.98, 1.82)) + s, Vector((sx * 0.095, -1.24, 1.47)) + s, 0.03, leather))
        parts.append(cube('bit', (0.03, 0.06, 0.06), Vector((sx * 0.1, -1.26, 1.45)) + s, steel))
        # the reins: from the bit up over the neck's crest, down to the pommel
        crest = Vector((sx * 0.13, -0.62, 1.66)) + s
        parts.append(rod('rein', Vector((sx * 0.1, -1.26, 1.45)) + s, crest, 0.018, leather))
        parts.append(rod('rein', crest, Vector((sx * 0.06, -0.4, 1.66)) + s, 0.018, leather))
    parts.append(cube('noseband', (0.2, 0.04, 0.035), Vector((0, -1.2, 1.53)) + s, leather, (0.6, 0, 0)))
    parts.append(cube('browband', (0.2, 0.03, 0.03), Vector((0, -0.99, 1.8)) + s, leather))
    return parts

def segdist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length

def weights(ob):
    """Each vertex to the two nearest bones by distance to their sticks. The tack goes with the
    body, except the bridle and reins, which go with the head (the reins ride with the head too)."""
    groups = {}
    for name, h, t, par, segs in BONES:
        if segs: groups[name] = ob.vertex_groups.new(name=name)
    tack_mats = {'leather', 'blanket', 'steel'}
    mats = [m.name.split('.')[0] for m in ob.data.materials]
    vmat = {}
    for poly in ob.data.polygons:
        for vi in poly.vertices: vmat[vi] = mats[poly.material_index]
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        if vmat.get(v.index) in tack_mats:
            on_head = p.y < -0.75 + SHIFT.y and p.z > 1.3
            groups['head' if on_head else 'body'].add([v.index], 1.0, 'REPLACE')
            continue
        ds = []
        for name, h, t, par, segs in BONES:
            if not segs: continue
            d = min(segdist(p, P(a), P(b)) for a, b in segs)
            # (the legs own only what's below the body: no flank pulled about by a swinging leg)
            if name.startswith('leg') and name.endswith('_u') and p.z > 1.02: d += 1.0
            ds.append((d, name))
        ds.sort()
        (d0, n0), (d1, n1) = ds[0], ds[1]
        w0 = 1.0 / max(d0, 0.01) ** 4
        w1 = 1.0 / max(d1, 0.01) ** 4
        if d1 - d0 > 0.12: w1 = 0.0
        s = w0 + w1
        groups[n0].add([v.index], w0 / s, 'REPLACE')
        if w1 > 0: groups[n1].add([v.index], w1 / s, 'REPLACE')

def armature():
    arm_data = bpy.data.armatures.new('rig')
    arm = bpy.data.objects.new('rig', arm_data)
    bpy.context.collection.objects.link(arm)
    select(arm)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = {}
    for name, h, t, par, segs in BONES:
        b = arm_data.edit_bones.new(name)
        b.head = h; b.tail = t
        b.roll = 0.0
        if par: b.parent = eb[par]
        eb[name] = b
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm

# ------------------------------------------------------------------ the gaits
# per gait: one stride's footfall phases, the stance fraction (duty), the leg swing (rad),
# the knee lift (rad, fore and hind), the body's bounce (m) and how many per stride, its rocking
# pitch (rad), the head and neck carriage (rad, + is up) and their nod, the tail's swing
GAITS = {
    'walk':   dict(ph={'HL': 0.0, 'FL': 0.25, 'HR': 0.5, 'FR': 0.75}, duty=0.62, swing=0.3, lift=(0.75, 0.6), bob=0.02, nb=2, rock=0.0, neck=0.0, nod=0.07, tail=0.06),
    'tolt':   dict(ph={'HL': 0.0, 'FL': 0.22, 'HR': 0.5, 'FR': 0.72}, duty=0.44, swing=0.36, lift=(1.35, 0.8), bob=0.006, nb=4, rock=0.0, neck=0.18, nod=0.015, tail=0.04),
    'trot':   dict(ph={'HL': 0.0, 'FR': 0.0, 'HR': 0.5, 'FL': 0.5}, duty=0.42, swing=0.42, lift=(0.95, 0.85), bob=0.065, nb=2, rock=0.0, neck=0.06, nod=0.03, tail=0.08),
    'canter': dict(ph={'HL': 0.0, 'HR': 0.18, 'FL': 0.18, 'FR': 0.36}, duty=0.34, swing=0.55, lift=(1.05, 0.95), bob=0.09, nb=1, rock=0.09, neck=0.0, nod=0.14, tail=0.12),
    'pace':   dict(ph={'HL': 0.0, 'FL': 0.02, 'HR': 0.5, 'FR': 0.52}, duty=0.36, swing=0.6, lift=(0.9, 0.85), bob=0.02, nb=2, rock=0.0, neck=-0.12, nod=0.02, tail=0.15),
}
FRAMES = 24

def rot_x(pb, rest3, angle):
    """Rotate a pose bone by angle about the armature's X axis (+ swings the far end forward, to
    -Y), whatever the bone's own axes are."""
    q = Quaternion((1, 0, 0), -angle)
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = (rest3.inverted() @ q.to_matrix() @ rest3).to_quaternion()

def rot_z(pb, rest3, angle):
    q = Quaternion((0, 0, 1), angle)
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = (rest3.inverted() @ q.to_matrix() @ rest3).to_quaternion()

def leg_pose(phase, g, fore):
    """(upper swing, lower flex) for a leg at this point of its stride: back through the stance,
    then lifted and carried forward through the swing."""
    duty = g['duty']
    A = g['swing']
    if phase < duty:
        s = phase / duty
        return A * (1 - 2 * s), 0.05
    s = (phase - duty) / (1 - duty)
    up = A * (-1 + 2 * (0.5 - 0.5 * math.cos(s * math.pi)))
    lift = g['lift'][0 if fore else 1] * math.sin(s * math.pi) ** 1.3
    # a foreleg's knee folds the hoof back and up; the hind's hock the same way, less
    return up + (0.18 * lift if fore else 0.05 * lift), lift

def make_action(arm, name, fn):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    rests = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
    for f in range(FRAMES + 1):
        t = (f % FRAMES) / FRAMES
        bpy.context.scene.frame_set(f)
        fn(arm.pose.bones, rests, t)
        for pb in arm.pose.bones:
            pb.keyframe_insert('rotation_quaternion', frame=f)
            pb.keyframe_insert('location', frame=f)
    return act

def gait_fn(g):
    def fn(pbs, rests, t):
        for k in LEGS:
            ph = (t - g['ph'][k]) % 1.0
            up, flex = leg_pose(ph, g, k[0] == 'F')
            rot_x(pbs['leg_%s_u' % k], rests['leg_%s_u' % k], up)
            rot_x(pbs['leg_%s_l' % k], rests['leg_%s_l' % k], -flex if k[0] == 'F' else flex * 0.9)
        pbs['root'].location = (0, 0, 0)
        bob = g['bob'] * (0.5 + 0.5 * math.cos(t * math.tau * g['nb']))
        # (the root bone's local axes: its Y is up the world's Z)
        pbs['root'].location = (0, bob - g['bob'] * 0.5, 0)
        rot_x(pbs['body'], rests['body'], g['rock'] * math.sin(t * math.tau))
        rot_x(pbs['neck'], rests['neck'], g['neck'] + g['nod'] * math.sin(t * math.tau * (2 if g['nb'] >= 2 else 1)))
        rot_x(pbs['head'], rests['head'], -g['neck'] * 0.6)
        rot_z(pbs['tail'], rests['tail'], g['tail'] * math.sin(t * math.tau))
    return fn

def stand_fn(pbs, rests, t):
    for k in LEGS:
        rot_x(pbs['leg_%s_u' % k], rests['leg_%s_u' % k], 0.0)
        rot_x(pbs['leg_%s_l' % k], rests['leg_%s_l' % k], 0.0)
    pbs['root'].location = (0, 0, 0)
    rot_x(pbs['body'], rests['body'], 0.0)
    rot_x(pbs['neck'], rests['neck'], -0.05 + 0.05 * math.sin(t * math.tau))
    rot_z(pbs['head'], rests['head'], 0.12 * math.sin(t * math.tau + 1.0))
    rot_z(pbs['tail'], rests['tail'], 0.35 * math.sin(t * math.tau * 2) ** 3)

def build(name, coat, mane, seed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    iceland._mats.clear()          # (its material cache: the reset just removed them all)
    bpy.context.scene.render.fps = FRAMES
    parts = body_mesh(name, coat, mane, seed) + tack()
    ob = join(parts, name)
    arm = armature()
    weights(ob)
    mod = ob.modifiers.new('rig', 'ARMATURE')
    mod.object = arm
    ob.parent = arm
    acts = [make_action(arm, 'stand', stand_fn)]
    for gname, g in GAITS.items():
        acts.append(make_action(arm, gname, gait_fn(g)))
    arm.animation_data.action = acts[0]
    # every action as its own animation in the file
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True); arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    kw = dict(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', use_selection=True, export_animations=True,
              export_animation_mode='ACTIONS', export_skins=True, export_force_sampling=True, export_frame_range=False)
    try: bpy.ops.export_scene.gltf(**kw, export_vertex_color='ACTIVE')
    except TypeError: bpy.ops.export_scene.gltf(**kw, export_colors=True)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print('  %-26s %6d triangles, %d bones, %d actions' % (name, tris, len(arm.data.bones), len(acts)))

if __name__ == '__main__':
    print('Riding horses:')
    build('riding_horse_chestnut', 0x8a4a24, 0xe0c48a, 1)
    build('riding_horse_grey', 0xc8c4bc, 0xe8e4dc, 5)

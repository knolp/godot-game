"""A round hay bale for Midtown on Foot, modelled in Blender (bpy) and exported as glTF.
Two looks on one mesh: loose hay tied with orange twine, and wrapped in white plastic.
1.2 m across, 1.2 m wide, sagging a little where it sits; ~1.3k triangles."""
import math, random, sys, os
import bpy, bmesh
from mathutils import Vector, noise
OUT = os.path.dirname(os.path.abspath(__file__))
R, W, B = 0.62, 1.2, 0.12          # radius, width, the rounded shoulder
N = 40                              # segments round

def profile():
    """(axial x, radius, region, s) from the left cap's centre round to the right's.
    region 0 cap, 1 side (shoulders included); s = arc length along the side part."""
    pts = []
    for k in range(4):
        pts.append((-W / 2, (R - B) * k / 4, 0))
    for k in range(6):
        a = math.pi / 2 * k / 5
        pts.append((-W / 2 + B - math.cos(a) * B, R - B + math.sin(a) * B, 1))
    for k in range(1, 6):
        x = -W / 2 + B + (W - 2 * B) * k / 6
        bul = 1.0 + 0.035 * math.sin(math.pi * (x + W / 2 - B) / (W - 2 * B))
        pts.append((x, R * bul, 1))
    for k in range(6):
        a = math.pi / 2 * (5 - k) / 5
        pts.append((W / 2 - B + math.cos(a) * B, R - B + math.sin(a) * B, 1))
    for k in range(3, -1, -1):
        pts.append((W / 2, (R - B) * k / 4, 0))
    return pts

def build(name, tex):
    bm = bmesh.new()
    prof = profile()
    # arc length along the side part, for its texture
    side = [i for i, p in enumerate(prof) if p[2] == 1]
    s_at = {}
    acc = 0.0
    for j, i in enumerate(side):
        if j: acc += math.dist(prof[i][:2], prof[side[j - 1]][:2])
        s_at[i] = acc
    s_tot = acc
    rng = random.Random(7)
    grid = []
    for i, (x, r, reg) in enumerate(prof):
        row = []
        for j in range(N):
            a = math.tau * j / N
            if r < 1e-6 and row:
                row.append(row[0]); continue
            # lumps: low-frequency noise on the radius, more on the side than the ends
            lump = noise.noise(Vector((math.cos(a) * 2.1, math.sin(a) * 2.1, x * 2.3))) * (0.018 if reg else 0.006)
            rr = r * (1.0 + lump)
            y, z = math.cos(a) * rr, math.sin(a) * rr
            # it settles: flattened along the bottom, a touch wider there
            if y < -R + 0.07:
                y = -R + 0.07 + (y + R - 0.07) * 0.25
                z *= 1.02
            row.append(bm.verts.new((x, z, y + R - 0.07 * 0.75)))
        grid.append(row)
    uv = bm.loops.layers.uv.new('UVMap')
    for i in range(len(prof) - 1):
        for j in range(N):
            j2 = (j + 1) % N
            vs = [grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j]]
            uniq = []
            for v in vs:
                if v not in uniq: uniq.append(v)
            if len(uniq) < 3: continue
            f = bm.faces.new(uniq)
            # which part of the texture: a cap disc, or the side strip
            reg = 1 if prof[i][2] == 1 and prof[i + 1][2] == 1 else 0
            corners = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            for loop in f.loops:
                ii, jj = next(c for c in corners if grid[c[0]][c[1] % N] is loop.vert)
                x, r, _ = prof[ii]
                if reg == 1:
                    loop[uv].uv = (jj / N, 1.0 - 0.5 * (s_at[ii] / s_tot))
                else:
                    cx = 0.25 if x < 0 else 0.75
                    a = math.tau * jj / N
                    rr = 0.235 * min(1.0, r / (R - B))
                    loop[uv].uv = (cx + math.cos(a) * rr * (1 if x < 0 else -1), 0.25 + math.sin(a) * rr)
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    # recalculate outward normals
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.select_set(False)
    ob.data.materials.append(material(name, tex))
    return ob

def material(name, tex):
    m = bpy.data.materials.new(name + '_mat')
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    a = nt.nodes.new('ShaderNodeTexImage')
    a.image = bpy.data.images.load(os.path.join(OUT, 'bale_%s_albedo.png' % tex))
    n = nt.nodes.new('ShaderNodeTexImage')
    n.image = bpy.data.images.load(os.path.join(OUT, 'bale_%s_normal.png' % tex))
    n.image.colorspace_settings.name = 'Non-Color'
    nm = nt.nodes.new('ShaderNodeNormalMap')
    nm.inputs['Strength'].default_value = 1.0
    nt.links.new(a.outputs['Color'], bsdf.inputs['Base Color'])
    nt.links.new(n.outputs['Color'], nm.inputs['Color'])
    nt.links.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
    bsdf.inputs['Roughness'].default_value = 0.92 if tex == 'hay' else 0.38
    if tex == 'wrapped':
        bsdf.inputs['Coat Weight'].default_value = 0.3
    return m

bpy.ops.wm.read_factory_settings(use_empty=True)
hay = build('HayBale', 'hay')
wrp = build('HayBaleWrapped', 'wrapped')
tris = sum(len(p.vertices) - 2 for p in hay.data.polygons)
print('triangles per bale:', tris)
for ob in (hay, wrp):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, ob.name.lower() + '.glb'), export_format='GLB', use_selection=True, export_apply=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'bales.blend'))
print('exported')

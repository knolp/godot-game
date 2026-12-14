"""Preview of the Iceland set: everything laid out on a patch of moss, rendered with Cycles."""
import bpy, math, os, json, sys
from mathutils import Vector
HERE = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, 'iceland2.blend'))
sc = bpy.context.scene
for o, x, y in json.load(open('/tmp/iceland2_layout.json')):
    ob = bpy.data.objects[o]
    ob.location = (x, y, 0)
    ob.rotation_euler = (0, 0, 0.0)
# the shade layer into the colour, as the game does
for m in bpy.data.materials:
    if not m.use_nodes: continue
    nt = m.node_tree; b = nt.nodes.get('Principled BSDF')
    if b is None: continue
    base = tuple(b.inputs['Base Color'].default_value)
    at = nt.nodes.new('ShaderNodeVertexColor'); at.layer_name = 'Col'
    mix = nt.nodes.new('ShaderNodeMix'); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'
    mix.inputs['Factor'].default_value = 1.0
    mix.inputs[6].default_value = base
    nt.links.new(at.outputs['Color'], mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs['Base Color'])
bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, 0))
g = bpy.context.object
gm = bpy.data.materials.new('g'); gm.use_nodes = True
gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.09, 0.1, 0.06, 1)
g.data.materials.append(gm)
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
sky = w.node_tree.nodes.new('ShaderNodeTexSky')
sky.sun_elevation = math.radians(30); sky.sun_rotation = math.radians(210)
w.node_tree.links.new(sky.outputs['Color'], w.node_tree.nodes['Background'].inputs['Color'])
w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.22
bpy.ops.object.light_add(type='SUN', rotation=(math.radians(58), 0, math.radians(30)))
bpy.context.object.data.energy = 2.4
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 24
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 24; sc.cycles.use_denoising = True
sc.view_settings.exposure = -0.3
for nm, p, t, res in [('preview2_town', (-1.0, -24.0, 6.5), (-1.0, -6.0, 3.0), (1300, 760)), ('preview2_church', (30.0, 10.0, 14.0), (30.0, 70.0, 30.0), (900, 760)),
                      ('preview2_coast', (6.0, -6.5, 3.2), (2.0, 6.0, 0.8), (1300, 760)), ('preview2_wreck', (10.0, 4.0, 4.0), (16.0, 14.0, 1.2), (1000, 620))]:
    cam.location = p
    cam.rotation_euler = (Vector(t) - Vector(p)).to_track_quat('-Z', 'Y').to_euler()
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = os.path.join(HERE, nm + '.png')
    bpy.ops.render.render(write_still=True)
print('rendered')

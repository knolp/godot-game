import bpy, math, os, sys
from mathutils import Vector, Euler
OUT = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, 'bales.blend'))
sc = bpy.context.scene
hay = bpy.data.objects['HayBale']; wrp = bpy.data.objects['HayBaleWrapped']
def dup(ob, loc, rz):
    o = ob.copy(); o.data = ob.data; sc.collection.objects.link(o)
    o.location = loc; o.rotation_euler = Euler((0, 0, rz)); return o
hay.location = (0, 0, 0); hay.rotation_euler = Euler((0, 0, -0.35))
wrp.location = (1.9, 1.4, 0); wrp.rotation_euler = Euler((0, 0, -0.2))
dup(wrp, (0.5, 2.6, 0), 1.2)
dup(hay, (-1.8, 1.9, 0), -0.4)
# ground: a field of stubble
bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
g = bpy.context.object
gm = bpy.data.materials.new('ground'); gm.use_nodes = True
nt = gm.node_tree; bs = nt.nodes['Principled BSDF']
nz = nt.nodes.new('ShaderNodeTexNoise'); nz.inputs['Scale'].default_value = 60
ramp = nt.nodes.new('ShaderNodeValToRGB')
ramp.color_ramp.elements[0].color = (0.035, 0.06, 0.015, 1); ramp.color_ramp.elements[1].color = (0.12, 0.1, 0.035, 1)
nt.links.new(nz.outputs['Fac'], ramp.inputs['Fac']); nt.links.new(ramp.outputs['Color'], bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value = 1.0
g.data.materials.append(gm)
# sky and sun
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
sky = w.node_tree.nodes.new('ShaderNodeTexSky')
try: sky.sky_type = 'NISHITA'
except Exception: pass
sky.sun_elevation = math.radians(28); sky.sun_rotation = math.radians(220)
w.node_tree.links.new(sky.outputs['Color'], w.node_tree.nodes['Background'].inputs['Color'])
w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.22
bpy.ops.object.light_add(type='SUN', rotation=(math.radians(62), 0, math.radians(220 - 180)))
bpy.context.object.data.energy = 2.4; bpy.context.object.data.angle = math.radians(2)
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 40
def look(p, t):
    cam.location = p
    d = Vector(t) - Vector(p)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = int(sys.argv[-1]) if sys.argv[-1].isdigit() else 48
try: sc.cycles.use_denoising = True
except Exception: pass
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
sc.view_settings.view_transform = 'AgX' if 'AgX' in [i.identifier for i in sc.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Filmic'
sc.view_settings.exposure = -0.35
for nm, p, t in [('field', (3.2, -4.4, 1.55), (0.2, 0.9, 0.6)), ('close', (1.75, -0.95, 0.85), (0.2, 0.0, 0.5))]:
    look(p, t)
    sc.render.filepath = os.path.join(OUT, 'render_%s.png' % nm)
    bpy.ops.render.render(write_still=True)
    print('rendered', nm)

"""Original 4.65 m Scandinavian electric fastback. Build with Blender 4:
blender -b --python tools/models/ev/fjell_e4.py -- [--preview /tmp/fjell.png]
Game axes +Z forward, +Y up, wheel axes +X. Body and rotating wheel separate.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector
from math import sin, cos, pi, sqrt
OUT=os.path.abspath(os.path.join(os.path.dirname(__file__),'../../../assets/models/ev'))
os.makedirs(OUT,exist_ok=True)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
def B(p): return (p[0],-p[2],p[1])
def linear(h):
    return tuple(((v/255+0.055)/1.055)**2.4 if v/255>0.04045 else v/255/12.92 for v in ((h>>16)&255,(h>>8)&255,h&255))+(1,)
def mat(name,h,rough=.4,metal=0.,coat=0.,emit=0.):
    m=bpy.data.materials.new(name);m.use_nodes=True
    p=m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value=linear(h);p.inputs['Roughness'].default_value=rough
    p.inputs['Metallic'].default_value=metal;p.inputs['Coat Weight'].default_value=coat
    p.inputs['Emission Color'].default_value=linear(h);p.inputs['Emission Strength'].default_value=emit
    return m
PAINT=mat('Fjell_Paint',0x477781,.29,.45,.32)
GLASS=mat('Fjell_Glass',0x202c34,.19,.25,.35)
BLACK=mat('Piano_black',0x11161a,.31,.16,.2)
RUBBER=mat('Rubber',0x171a1c,.83)
TRIM=mat('Graphite_trim',0x303b40,.46,.38)
ALLOY=mat('Machined_alloy',0x9da9b2,.26,.7)
WHITE=mat('Fjell_Head',0xdce9fb,.22,.07,0.,1.4)
RED=mat('Fjell_Tail',0xde3043,.27,.12,0.,.9)
LENS=mat('Smoked_lens',0x26373d,.24,.25,.2)
PLATE=mat('Plate',0xe8e8df,.63)
def mesh(name,verts,faces,materials,indices=None,smooth=True):
    me=bpy.data.meshes.new(name);me.from_pydata([B(v) for v in verts],[],faces);me.update()
    ob=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(ob)
    for m in materials:me.materials.append(m)
    if indices:
        for i,p in enumerate(me.polygons):p.material_index=indices[i]
    bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free()
    for p in me.polygons:p.use_smooth=smooth
    return ob
def select(o):
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def bevel(o,amount=.025,segments=3):
    select(o);m=o.modifiers.new('Edge radii','BEVEL');m.width=amount;m.segments=segments
    bpy.ops.object.modifier_apply(modifier=m.name)
    m=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL');m.keep_sharp=True
    bpy.ops.object.modifier_apply(modifier=m.name)
    return o
def cube(name,center,size,m,r=.02):
    bpy.ops.mesh.primitive_cube_add(size=1,location=B(center));o=bpy.context.object;o.name=name
    o.dimensions=(size[0],size[2],size[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(m)
    return bevel(o,r,3) if r else o
def tube(name,points,r,m,closed=False,res=2):
    # Polyline bevels, converted into a mesh for glTF.
    cu=bpy.data.curves.new(name,'CURVE');cu.dimensions='3D';cu.resolution_u=1;cu.bevel_depth=r;cu.bevel_resolution=res
    sp=cu.splines.new('POLY');sp.points.add(len(points)-1)
    for p,v in zip(sp.points,points):p.co=(*B(v),1)
    sp.use_cyclic_u=closed;ob=bpy.data.objects.new(name,cu);bpy.context.collection.objects.link(ob);cu.materials.append(m)
    select(ob);bpy.ops.object.convert(target='MESH');return bpy.context.object
def interp(sts,z):
    for i in range(len(sts)-1):
        a,b=sts[i],sts[i+1]
        if a[0]<=z<=b[0]+1e-8:
            t=max(0,min(1,(z-a[0])/(b[0]-a[0])))
            # shape-preserving smooth interpolation, no overshoot at body noses.
            p=sts[max(0,i-1)];n=sts[min(len(sts)-1,i+2)]
            out=[]
            for j in range(1,len(a)):
                m0=(b[j]-p[j])/(b[0]-p[0]);m1=(n[j]-a[j])/(n[0]-a[0]);d=b[0]-a[0]
                out.append((2*t**3-3*t*t+1)*a[j]+(t**3-2*t*t+t)*d*m0+(-2*t**3+3*t*t)*b[j]+(t**3-t*t)*d*m1)
            return out
    return sts[0 if z<sts[0][0] else -1][1:]
def seq(a,b,step=.045):
    n=math.ceil((b-a)/step);return [a+(b-a)*i/n for i in range(n+1)]
# Side shoulder, bonnet and boot: 4.64 m long, 1.94 m wide. Separate full-width roof.
ST=[(-2.32,.68,.73,.60),(-2.25,.84,.83,.69),(-2.05,.94,.87,.80),(-1.60,.965,.89,.83),(-.95,.965,.88,.84),(0,.935,.84,.84),(.85,.96,.80,.79),(1.50,.97,.74,.77),(1.92,.94,.68,.70),(2.20,.85,.59,.63),(2.32,.71,.50,.54)]
# x across side, y height, longitudinal z. Body side rises over an actual wheel opening.
def wheelcut(z):
    d=min(abs(z-1.42),abs(z+1.42));r=.415
    return .355+sqrt(max(0,r*r-d*d)) if d<r else .165
def lower_ring(z):
    w,shoulder,top=interp(ST,z);h=wheelcut(z)
    # At the opening an arch cut stops below the shoulder; the crown stays solid.
    sh=max(shoulder,h+.055)
    h=min(h,sh-.045)
    side=[(0,.15),(.61,.15),(.80,max(.165,h-.055)),(w*.965,h),(w,max(h+.025,sh-.14)),(w*.985,sh-.035),(w*.91,sh+.018),(w*.68,top+.018),(w*.34,top+.028),(0,top+.03)]
    return [(-x,y,z) for x,y in side]+[(x,y,z) for x,y in reversed(side[1:-1])]
zs=sorted(set(seq(-2.32,2.32)+[s[0] for s in ST]+[c+offset for c in [-1.42,1.42] for offset in seq(-.414,.414,.025)]))
def loft(name,rings,materials,face_index=None,cap=True):
    n=len(rings[0]);vs=[v for r in rings for v in r];fs=[];mi=[]
    for i in range(len(rings)-1):
        for j in range(n):
            k=(j+1)%n;fs.append((i*n+j,i*n+k,(i+1)*n+k,(i+1)*n+j))
            mi.append(face_index(i,j) if face_index else 0)
    if cap:fs.extend([list(range(n))[::-1],list(range(len(vs)-n,len(vs)))]);mi.extend([0,0])
    return mesh(name,vs,fs,materials,mi)
loft('Sculpted body',[lower_ring(z) for z in zs],[PAINT])
# Roof section is defined as glazing seated on the actual beltline, with a paint frame & dark B/C pillars.
CAB=[(-1.98,.70,.84,.84),(-1.75,.78,.87,1.00),(-1.30,.81,.87,1.23),(-.88,.82,.86,1.40),(-.40,.81,.86,1.46),(.15,.80,.85,1.45),(.45,.79,.84,1.36),(.77,.78,.82,1.14),(1.12,.73,.81,.84)]
def cab_point(z,t,side):
    w,base,roof=interp(CAB,z)
    # inward-curving side windows, softly rounded roof edge.
    return (side*w*(1-.18*t-.05*t*t),base+(roof-base)*sin(t*pi/2)*.98,z)
cz=sorted(set(seq(-1.98,1.12,.04)+[s[0] for s in CAB]+[-1.77,-1.69,-1.17,-1.09,-.25,-.17,.73,.81]))
ts=[0,.07,.15,.25,.38,.52,.65,.76,.87,.96,1]
vs=[];faces=[];mi=[]
# side surface, separated side windows and narrow body-coloured surrounds
for side in [-1,1]:
    off=len(vs);vs.extend(cab_point(z,t,side) for z in cz for t in ts)
    for i in range(len(cz)-1):
        z=(cz[i]+cz[i+1])/2
        for j in range(len(ts)-1):
            t=(ts[j]+ts[j+1])/2
            q=off+i*len(ts)+j;faces.append((q,q+1,q+1+len(ts),q+len(ts)))
            if t<.07:idx=2
            elif t>.87:idx=0
            elif z<-1.77 or z>.81:idx=0
            elif -.25<z<-.17 or -1.17<z<-1.09:idx=2
            else:idx=1
            mi.append(idx)
# roof incl. curved front and rear glazing; roof perimeter is narrow painted rails
xs=seq(-1,1,.12)
off=len(vs)
for z in cz:
    w,base,roof=interp(CAB,z);half=w*.77
    for t in xs:vs.append((half*t,base+(roof-base)*(.98+.048*(1-t*t)),z))
for i in range(len(cz)-1):
    z=(cz[i]+cz[i+1])/2
    for j in range(len(xs)-1):
        t=(xs[j]+xs[j+1])/2;q=off+i*len(xs)+j
        faces.append((q,q+1,q+1+len(xs),q+len(xs)))
        mi.append(0 if abs(t)>.84 or .43<z<.51 or -1.08<z<-.99 else 1)
mesh('Panoramic roof and individual glazing',vs,faces,[PAINT,GLASS,BLACK],mi)
# Small repeating trim pieces, sculpted signature lamps, and inset body joints.
for s in [-1,1]:
    # wheel-arch borders: a thin dark lining follows the actual opening rather than painting tyres on the body.
    for z in [-1.42,1.42]:
        pts=[]
        for i in range(33):
            a=pi*i/32;zz=z+.415*cos(a);ww,_,_=interp(ST,zz)
            pts.append((s*ww*.971,.355+.415*sin(a),zz))
        tube('Arch liner',pts,.017,TRIM)
    # Door shut lines and beltline reveal, inset in the paint.
    for z in [-1.05,-.10,.80]:
        w,h,_=interp(ST,z)
        tube('Door shut',[(s*w*.982,h-.025,z),(s*w*1.004,h-.12,z+.018),(s*w*.991,.42,z+.04),(s*w*.969,.24,z+.02)],.005,BLACK)
    tube('Sill insert',[(s*.91,.224,-.94),(s*.93,.22,-.63),(s*.93,.22,.62),(s*.93,.24,.94)],.024,TRIM)
    for z in [-.82,.35]:
        w,h,_=interp(ST,z)
        cube('Flush door handle',(s*w*.994,h-.095,z),(.018,.035,.175),TRIM,.008)
    # Mirror pod on a short black stalk, with a reflecting rear-facing insert.
    tube('Mirror stalk',[(s*.80,.96,.65),(s*.95,.94,.68),(s*1.04,.98,.70)],.032,BLACK)
    cube('Mirror housing',(s*1.055,.99,.69),(.19,.10,.245),PAINT,.045)
    cube('Mirror glass',(s*1.055,.99,.558),(.155,.069,.014),ALLOY,.012)
    # Headlamps curve around the corner; two actual luminous elements.
    outer=[(s*.16,.60,2.305),(s*.42,.605,2.30),(s*.66,.63,2.276),(s*.81,.67,2.20),(s*.91,.70,2.035)]
    tube('Headlamp recess',outer,.035,LENS)
    tube('Daylight blade',[(x,y+.008,z+.016) for x,y,z in outer],.013,WHITE)
    tube('Lower projector',[(s*.58,.573,2.29),(s*.72,.592,2.262),(s*.82,.617,2.20)],.016,WHITE)
    rear=[(s*.06,.805,-2.27),(s*.39,.807,-2.28),(s*.70,.81,-2.235),(s*.87,.825,-2.13),(s*.94,.84,-1.99)]
    tube('Tail housing',rear,.041,LENS)
    tube('Tail blade',[(x,y+.011,z-.017) for x,y,z in rear],.017,RED)
    tube('Rear reflector',[(s*.64,.38,-2.27),(s*.83,.40,-2.20)],.013,RED)
# Closed nose, lower intake and black rear diffuser; small body-specific identity without brand mimicry.
cube('Lower intake',(0,.30,2.283),(1.29,.12,.068),BLACK,.035)
for x in [-.45,-.22,0,.22,.45]:cube('Intake vane',(x,.30,2.32),(.023,.081,.014),TRIM,.004)
cube('Front plate',(0,.429,2.328),(.45,.093,.017),PLATE,.008)
cube('Rear plate',(0,.53,-2.328),(.45,.10,.017),PLATE,.008)
cube('Rear diffuser',(0,.245,-2.27),(1.50,.135,.12),TRIM,.04)
tube('Boot cut', [(-.68,.78,-2.24),(-.52,.865,-2.19),(.52,.865,-2.19),(.68,.78,-2.24)],.005,BLACK)
# Small rear camera and charge flap.
cube('Rear camera',(0,.692,-2.31),(.045,.033,.027),BLACK,.008)
tube('Charge flap',[(-.957,.72,-1.78),(-.964,.76,-1.61),(-.964,.63,-1.60),(-.954,.62,-1.78)],.004,BLACK,True)
def export(name,objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.join();o=bpy.context.object;o.name=name
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT,name+'.glb'),export_format='GLB',use_selection=True,export_apply=True)
    print(name,sum(len(p.vertices)-2 for p in o.data.polygons),'triangles')
    return o
body=export('e4_body',list(bpy.context.scene.objects))
# Tyre toroidal cross section with flat tread and rounded sidewall.
def lathe(name,profile,m,seg=48):
    vs=[];fs=[]
    for x,r in profile:
        for i in range(seg):
            a=2*pi*i/seg;vs.append((x,r*cos(a),r*sin(a)))
    for i in range(len(profile)):
        for j in range(seg):
            k=(j+1)%seg;l=(i+1)%len(profile);fs.append((i*seg+j,i*seg+k,l*seg+k,l*seg+j))
    return mesh(name,vs,fs,[m])
lathe('Tyre',[(-.115,.245),(-.13,.295),(-.11,.345),(-.075,.36),(.075,.36),(.11,.345),(.13,.295),(.115,.245)],RUBBER)
# Grooves around the tread and deep machined rim.
for x in [-.052,0,.052]:lathe('Tread channel',[(x-.006,.359),(x+.006,.359),(x+.006,.361),(x-.006,.361)],BLACK,48)
lathe('Rim barrel',[(-.102,.239),(-.095,.256),(.105,.256),(.13,.248),(.13,.22),(.095,.22)],ALLOY)
lathe('Brake rotor',[(-.036,.01),(-.036,.198),(-.015,.198),(-.015,.01)],TRIM)
# Ten directional aero spokes: split, chamfered and recessed black pockets.
for i in range(10):
    a=2*pi*i/10
    def p(x,r,da):return (x,r*cos(a+da),r*sin(a+da))
    vs=[p(.112,.055,-.20),p(.112,.235,-.075),p(.126,.237,.10),p(.13,.083,.30),p(.087,.055,-.20),p(.087,.235,-.075),p(.103,.237,.10),p(.105,.083,.30)]
    bevel(mesh('Aero spoke',vs,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],[ALLOY],smooth=False),.004,2)
lathe('Hub cover',[(.10,.001),(.10,.065),(.14,.065),(.145,.055),(.145,.001)],TRIM,32)
for i in range(5):
    a=i*2*pi/5;cube('Lug nut',(.142,.044*cos(a),.044*sin(a)),(.012,.012,.012),ALLOY,.003)
wheel=export('e4_wheel',[o for o in bpy.context.scene.objects if o!=body])
if '--preview' in sys.argv:
    path=sys.argv[sys.argv.index('--preview')+1]
    for z in [-1.42,1.42]:
        for s in [-1,1]:
            o=wheel.copy();o.data=wheel.data;bpy.context.collection.objects.link(o);o.location=B((s*.85,.36,z));o.scale.x=s
    bpy.data.objects.remove(wheel,do_unlink=True)
    cube('Studio',(0,-.045,0),(200,.08,200),mat('Studio',0x55595d,.8),0)
    def area(name,loc,energy,size):
        bpy.ops.object.light_add(type='AREA',location=B(loc));o=bpy.context.object;o.name=name;o.data.energy=energy;o.data.shape='DISK';o.data.size=size;o.rotation_euler=(Vector((0,0,.65))-o.location).to_track_quat('-Z','Y').to_euler()
    area('Key',(3,5,4),1250,5);area('Softbox',(-4,3,1),1450,5);area('Rim',(1,4,-5),1700,4)
    bpy.ops.object.camera_add(location=B((6.2,3.0,7.2)));cam=bpy.context.object;cam.rotation_euler=(Vector(B((0,.63,0)))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=55;bpy.context.scene.camera=cam
    sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=36;sc.cycles.use_denoising=False;sc.render.resolution_x=1024;sc.render.resolution_y=720;sc.render.resolution_percentage=100;sc.world.color=(.22,.22,.22);sc.render.filepath=path;bpy.ops.render.render(write_still=True)

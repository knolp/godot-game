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
# The horizontal section runs around both ends. Each bumper, its lenses
# and the hood share the same stations so the highlights meet at the corners.
def surface(name, rows, material, axis, index=None, smooth=True):
    n=len(rows[0])
    faces=[]; ids=[]
    for i in range(len(rows)-1):
        for j in range(n-1):
            k=i*n+j
            faces.append((k,k+1,k+n+1,k+n))
            ids.append(index(i,j) if index else 0)
    ob=mesh(name,[v for row in rows for v in row],faces,material,ids,smooth)
    me=ob.data
    if sum(f.normal.dot(Vector(B(axis)))*f.area for f in me.polygons)<0:
        me.flip_normals()
    return ob

def belt(z):
    return interp([(-1.96,1.005),(-1.5,.996),(-.3,.922),(.83,.895),(1.44,.891),(1.96,.79)],z)[0]
def width(z):
    return interp([(-1.96,.958),(-1.45,.998),(-.32,.944),(.52,.948),(1.42,.992),(1.96,.945)],z)[0]
def arch(z):
    d=abs(abs(z)-1.42)
    if d<=.395:return .36+sqrt(max(0,.395**2-d*d))
    return max(.155,.36-(d-.395)*9)
def sidepoint(s,z,y):
    h=belt(z)
    # A scallop below the shoulder fades into the wheel blisters.
    relief=max(0,1-(abs(abs(z)-1.42)/.76)**2)
    dx=interp([(.155,-.062),(.21,-.032),(.245,-.03),(.29,-.016),
               (.43,-.018),(.59,-.009),(h-.115,0),(h-.08,-.003),
               (h-.063,-.015),(h-.035,-.026),(h-.012,-.06),(h,-.108)],y)[0]
    return (s*(width(z)+dx+.021*relief*max(0,1-((y-.46)/.34)**2)),y,z)
def levels(z):
    h=belt(z)
    return [.155,.18,.21,.245,.29,.43,.59,h-.115,h-.08,h-.063,h-.035,h-.012,h]
def end(e,u,y,offset=0):
    z=e*1.96
    x=sidepoint(1,z,y)[0]
    h=belt(z)
    rake=interp([(.155,-.055),(.21,-.025),(.31,-.033),(.43,0),(.52,.003),
                 (h-.125,-.018),(h-.065,-.016),(h-.029,-.021),(h,-.056 if e>0 else .004)],y)[0]
    return (u*x,y,e*(1.96+(.36+rake)*(max(0,1-abs(u)**3)**.5)+offset))
us=[0,.11,.21,.3,.38,.48,.58,.68,.76,.82,.87,.91,.94,.965,.98,.99,.997,1]
stations=sorted(set(round(z,6) for z in seq(-1.96,1.96,.064)+[c+.395*cos(i*pi/32) for i in range(33) for c in (-1.42,1.42)]+[c+s*d for c in (-1.42,1.42) for s in (-1,1) for d in (.418,.425)]))
def deck(z,u):
    h=belt(z)
    crown=.024-.105*math.exp(-((z-1.42)/.59)**2)
    return (u*(width(z)-.108),h+crown*(1-u*u),z)
for s in (-1,1):
    rows=[]
    for z in stations:
        low=arch(z)
        row=[sidepoint(s,z,max(low,y)) for y in levels(z)]
        rows.append([(s*.64,low,z),(row[0][0]-s*.025,low,z)]+row)
    surface('Flank',rows,[PAINT,BLACK,TRIM],(s,0,0),lambda i,j:1 if j<2 else 2 if j<4 else 0)
    for c in (-1.42,1.42):
        zz=[z for z in stations if abs(z-c)<.42]
        lip=[]
        for z in zz:
            a=math.acos(max(-1,min(1,(z-c)/.395)))
            x,y,_=sidepoint(s,z,arch(z))
            lip.append([(x+s*dx,y+d*sin(a),z+d*cos(a)) for dx,d in [(-.02,0),(.003,0),(.005,.009),(.001,.019),(-.012,.025)]])
        surface('Rolled wheel opening',lip,[BLACK,PAINT],(s,0,0),lambda i,j:int(j>=2))
        surface('Wheel well',[[(s*.64,arch(z),z),(s*.64,.15,z)] for z in zz],[BLACK],(s,0,0))
    for points in [[(.88,.249),(.905,.54),(.87,.86)], [(-.135,.249),(-.16,.52),(-.16,.91)],
                   [(-.135,.249),(-.956,.249),(-1.01,.42),(-1.13,.695),(-1.32,.82),(-1.36,.96)], [(-.135,.249),(.88,.249)]]:
        path=[]
        for (z,y),(zz,yy) in zip(points,points[1:]):
            for f in seq(0,1,.1):
                x,v,w=sidepoint(s,z+(zz-z)*f,y+(yy-y)*f)
                path.append((x+s*.001,v,w))
        tube('Panel gap',path,.0032,BLACK,res=0)
    for z in (-.99,.045):
        x,y,_=sidepoint(s,z,belt(z)-.128)
        o=cube('Inset pull',(x,y,z),(.018,.027,.165),BLACK,.009)
        o.rotation_euler.z=s*(width(z+.08)-width(z-.08))/.16
    tube('Mirror base',[(s*.834,.926,.74),(s*.978,.975,.71),(s*1.04,.989,.70)],.026,BLACK)
    cube('Mirror',(s*1.034,1.008,.71),(.218,.091,.143),BLACK,.043)
    cube('Shell',(s*1.034,1.029,.725),(.222,.064,.125),PAINT,.031)
    cube('Mirror silver',(s*1.034,1.01,.638),(.163,.054,.009),ALLOY,.004)
surface('Bonnet and deck',[[deck(z,u) for u in seq(-1,1,.125)] for z in stations],[PAINT],(0,1,0))
cube('Floor',(0,.158,0),(1.32,.032,3.98),BLACK,.015)
for e in (-1,1):
    z=e*1.96; h=belt(z)
    uu=[-u for u in us[:0:-1]]+us
    surface('Bumper',[[end(e,u,y) for u in uu] for y in levels(z)],[PAINT,TRIM,BLACK],(0,0,e),lambda i,j:2 if i<2 else 1 if i<3 else 0)
    surface('Deck return',[[deck(z,u),end(e,u,h)] for u in uu],[PAINT],(0,1,0))
    def ribbon(name,keys,m,offset):
        rows=[]
        for a,b in zip(keys,keys[1:]):
            for u in sorted(set(seq(a[0],b[0],.025)+[v for v in us if a[0]<v<b[0]]))[:-1] + ([b[0]] if b==keys[-1] else []):
                t=(u-a[0])/(b[0]-a[0])
                lo,hi=[a[k]+(b[k]-a[k])*t for k in (1,2)]
                rows.append([end(e,s*u,y,offset) for y in (lo,(lo+hi)/2,hi)])
        surface(name,rows,[m],(0,0,e))
    for s in (-1,1):
        if e==1:
            ribbon('Air dam',[(0,.208,.389),(.54,.208,.373),(.69,.212,.231)],BLACK,.006)
            for y in (.244,.28,.316):
                ribbon('Louvre',[(0,y,y+.009),(.56-(y-.244),y,y+.009)],TRIM,.012)
            ribbon('Air curtain',[(.704,.28,.32),(.806,.264,.532),(.868,.291,.55),(.884,.41,.54)],BLACK,.012)
            ribbon('Lamp bezel',[(.266,.648,.682),(.42,.587,.688),(.8,.598,.712),(.95,.65,.725),(.989,.708,.723)],BLACK,.009)
            ribbon('Light signature',[(.29,.657,.671),(.78,.674,.699),(.951,.697,.714),(.984,.714,.719)],WHITE,.017)
            for u in (.53,.645,.76):
                ribbon('LED',[(u,.619,.646),(u+.071,.625,.651)],WHITE,.016)
            ribbon('Kick',[(.834,.621,.633),(.925,.665,.71),(.954,.695,.709)],WHITE,.018)
        else:
            ribbon('Tail panel',[(0,.754,.89),(.76,.756,.899),(.95,.785,.91),(.999,.878,.902)],BLACK,.012)
            ribbon('Running lamp',[(0,.852,.866),(.57,.852,.869),(.95,.87,.894),(.996,.888,.895)],RED,.023)
            ribbon('Stop',[(.52,.782,.787),(.84,.788,.818),(.967,.843,.885),(.981,.879,.891)],RED,.024)
            ribbon('Valance',[(0,.205,.317),(.65,.208,.335),(.935,.207,.406),(.991,.201,.232)],TRIM,.007)
            ribbon('Reflector',[(.666,.354,.367),(.89,.396,.424)],RED,.014)
    y=.47 if e>0 else .549
    cube('Registration surround',(0,y,e*2.327),(.54,.126,.041),BLACK,.014)
    cube('Registration',(0,y,e*2.349),(.515,.108,.008),PLATE,.004)
    cube('SE',(-e*.237,y,e*2.354),(.037,.105,.003),mat('Blue',0x11438a),0)
    bpy.ops.object.text_add(location=B((0,y,e*2.355)),rotation=(pi/2,0,0 if e>0 else pi))
    ob=bpy.context.object;ob.data.body='FJE  42E';ob.data.align_x='CENTER';ob.data.align_y='CENTER';ob.data.size=.103;ob.data.materials.append(BLACK)
    bpy.ops.object.convert(target='MESH')
    y=.712 if e>0 else .698
    tube('Peak emblem',[(x,y+v,e*(2.322 if e<0 else 2.306)) for x,v in [(-.056,0),(-.017,.029),(0,.014),(.017,.029),(.056,0)]],.006,ALLOY)
# Horizontal slices of the greenhouse. Sweep the A and C pillars into
# the glass and retain a painted cant rail around the roof.
def frame(t):
    return interp([(0,-1.89,1.10,.851),(.12,-1.72,.995,.837),(.62,-1.13,.572,.756),(.88,-.808,.339,.699),(1,-.60,.159,.626)],t)
def pane(t,u):
    back,front,w=frame(t)
    z=back+(front-back)*u
    y=(belt(z)-.024)*(1-t)+(1.414-.042*(2*u-1)**2)*t+.019*sin(pi*t)
    return (w+.017*sin(pi*u),y,z)
ts=[0,.045,.064,.09,.13,.19,.28,.4,.52,.65,.76,.82,.87,.90,.93,.97,1]
for s in (-1,1):
    rows=[]
    for t in ts:
        a,b,w=frame(t)
        pillar=(-.095-.11*t-a)/(b-a)
        uside=[0,.053,.085,.133,.16,.18,.22,.27,.325,.345,.39,.45,pillar-.022,pillar+.022]
        uside+= [pillar+(.93-pillar)*k/6 for k in range(1,7)]+[.958,1]
        rows.append([(s*x,y,z) for x,y,z in [pane(t,u) for u in uside]])
    def window(i,j):
        if i==0 or i>=13 or j<3 or j==20:return 0
        if i==1 or i==12 or j in (3,8,12,19) or (i>9 and j<6) or (i<4 and j<5):return 2
        return 1
    surface('Side glass',rows,[PAINT,GLASS,BLACK],(s,0,0),window)
    tube('Window surround',rows[2],.006,ALLOY,res=1)
xs=[-1,-.947,-.917,-.8,-.6,-.4,-.2,0,.2,.4,.6,.8,.917,.947,1]
def screen(t,e,v):
    x,y,z=pane(t,int(e>0))
    return (x*v,y+(.052*t-.088*(1-t))*(1-v*v),z+e*(.136-.074*t)*(1-v*v))
for e in (-1,1):
    surface('Screen',[[screen(t,e,v) for v in xs] for t in ts],[PAINT,BLACK,GLASS],(0,1,e),
        lambda i,j:0 if j in (0,13) or i>=14 else 1 if j in (1,12) or i in (0,1,13) else 2)
def roof(u,v):
    x,y,z=pane(1,u)
    return (v*x,y+.052*(1-v*v),z+.062*(2*u-1)*(1-v*v))
surface('Crown',[[roof(u,v) for v in xs] for u in seq(0,1,.08)],[PAINT,BLACK],(0,1,0),
    lambda i,j:int(1<j<12 and 0<i<12))
# Thin kick-up on the trailing edge of the liftback.
surface('Liftback lip', [[(v*.827,1.005+.032*(1-v*v)+dy,-2.279+.176*v**4+dz)
    for dz,dy in [(.115,-.04),(.036,.012),(-.019,.021),(-.024,.008),(.021,-.039)]]
    for v in seq(-1,1,.05)],[PAINT],(0,1,-1))
for s in (-1,1):
    tube('Hood shut', [tuple([x,y+.001,z]) for x,y,z in
        [deck(z,s*(.79+.1*(1.96-z))) for z in seq(1.09,1.96,.04)]],.003,TRIM,res=1)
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
lathe('Rim barrel',[(-.102,.239),(-.095,.256),(.105,.256),(.13,.248),(.13,.22),(.095,.22)],BLACK)
lathe('Brake rotor',[(-.036,.01),(-.036,.198),(-.015,.198),(-.015,.01)],TRIM)
lathe('Diamond cut edge',[(.128,.237),(.133,.24),(.133,.248),(.127,.249)],ALLOY,64)
lathe('Inset',[(.065,.047),(.083,.047),(.106,.218),(.092,.235)],BLACK,48)
# Ten directional aero spokes: split, chamfered and recessed black pockets.
for i in range(10):
    a=2*pi*(i//2)/5 + (i%2)*.34
    def p(x,r,da):return (x,r*cos(a+da),r*sin(a+da))
    vs=[p(.112,.055,-.20),p(.112,.235,-.107),p(.126,.237,.10),p(.13,.083,.23),p(.087,.055,-.20),p(.087,.235,-.107),p(.103,.237,.10),p(.105,.083,.23)]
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
    bpy.ops.object.camera_add(location=B((5.9,2.38,6.6)));cam=bpy.context.object;cam.rotation_euler=(Vector(B((0,.63,0)))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=55;bpy.context.scene.camera=cam
    sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=32;sc.cycles.use_denoising=False;sc.render.resolution_x=1024;sc.render.resolution_y=720;sc.render.resolution_percentage=100;sc.world.color=(.22,.22,.22);sc.render.filepath=path;bpy.ops.render.render(write_still=True)
    cam.location=B((5.5,2.7,-7.2))
    cam.rotation_euler=(Vector(B((0,.63,0)))-cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=path.replace('.png','-rear.png')
    bpy.ops.render.render(write_still=True)

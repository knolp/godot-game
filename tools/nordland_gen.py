"""Rebuild the western patch of the Bothnia survey with numpy, scipy and Pillow."""
import base64
import gzip
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt as edt, gaussian_filter, label, map_coordinates
from scipy.spatial import cKDTree

data = Path(__file__).resolve().parents[1] / 'data'
east = json.loads((data / 'finland.json').read_text())
original = np.frombuffer(gzip.decompress(base64.b64decode(east['heights'])), '<f4').reshape(711, 931)
rng = np.random.default_rng(1806)
# The eastern end overlaps the existing surveyed terrain. Keep its towns and roads intact.
shape = (441, 541)
z, x = np.indices(shape) * 10
x -= 3400
z -= 7100
old = np.full(shape, -8.)
old[:, 240:] = original[:441, :301]


def noise(scale):
    return gaussian_filter(rng.normal(size=shape), scale)*scale*3.54


def ease(t):
    t = np.clip(t, 0, 1)
    return t*t*(3-2*t)


def raster(points):
    return [((a+3400)/10, (b+7100)/10) for a,b in points]


# Alternate long glacial inlets with short headlands and outlying skerries.
coast = [(-2810,-2700),(-2900,-2920),(-2440,-3060),(-2180,-3010),(-2460,-3140),
         (-2710,-3150),(-2450,-3370),(-2280,-3380),(-2420,-3530),(-2210,-3760),
         (-1780,-3730),(-1550,-3870),(-1910,-3810),(-2140,-3860),(-2280,-4040),
         (-1820,-4300),(-1790,-4110),(-1480,-4190),(-1670,-4370),(-1490,-4610),
         (-1180,-4640),(-990,-4530),(-830,-4540),(-1130,-4750),(-1440,-4780),
         (-1650,-4990),(-1310,-5010),(-1040,-5190),(-1370,-5260),(-1090,-5510),
         (-840,-5560),(-620,-5420),(-790,-5670),(-1000,-5790),(-910,-6010),
         (-760,-5830),(-660,-6140),(-820,-6260),(-510,-6540),(-350,-6500),
         (-280,-6760),(10,-6860),(-85,-6680),(205,-6660),(340,-6910),
         (460,-6730),(595,-6990),(765,-6800),(1020,-6970),(1280,-6870),
         (1550,-6630),(100,-6200),(-80,-5300),(-350,-4400),(-420,-3000),(-420,-2700)]
land = Image.new('L', shape[::-1])
pen = ImageDraw.Draw(land)
pen.polygon(raster(coast), fill=1)
for a,b in zip(coast[:36],coast[1:37]):
    for _ in range(5):
        cx,cz = np.array(a) + rng.random()*(np.array(b)-a)
        cx -= rng.uniform(80,400)
        cz -= rng.uniform(10,110)
        rx,rz = rng.uniform(15,60),rng.uniform(20,105)
        pen.polygon(raster([(cx+rx*np.cos(t)+.55*rz*np.sin(t),cz+rz*np.sin(t))
                            for t in np.arange(0,6.28,.45)]), fill=1)
mask = np.array(land)>0
distance = (edt(mask)-edt(~mask))*10 + 16*noise(2.8) + 7*noise(.85)
distance = np.minimum(distance, -z*0+z+7060)
ridge = 1-np.minimum(1,abs(noise(10)+.26*noise(3)))
peaks = 30+ridge**2*155+noise(6)*24+noise(1.7)*6
mountain = ease((-x+460+(z+5600)*.21)/480)
raw = np.maximum(3,peaks)*ease((distance-5)/180)*mountain
h = np.maximum(old, np.clip(distance*.32,-8,3)+raw)
# Preserve the old inland lakes and ease the mountain feet onto Swedish terrain.
edge = np.interp(z,[-7100,-6600,-5900,-5000,-4300,-3500,-2700],
                 [1850,1150,80,-220,-385,-450,-410])
h = old+(h-old)*ease((edge-x)/140)
h = np.maximum(old,h)

roads,places,houses = [],[],[]
def road(name,pts,width=8,kind='rural',rise=0):
    p = np.array(pts,float)
    for _ in range(2):
        p = np.vstack([p[0],np.stack([p[:-1]*.75+p[1:]*.25,p[:-1]*.25+p[1:]*.75],axis=1).reshape(-1,2),p[-1]])
    s = np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    # A gentle climb in the centre of each pass. Flat approaches at town junctions.
    elev = 2.6+rise*np.sin(np.pi*ease((s/s[-1]-.14)/.72))**2
    roads.append([p.round(2).tolist(),width,kind,name,elev.round(3).tolist()])


bodo,narvik,tromso = (-2170,-3500),(-970,-4890),(-445,-6290)
road('E6 Reinvik – Bodø',[(-2180,-2700),(-2210,-2810),(-2090,-2950),(-2050,-3150),(-2160,-3330),bodo],9,rise=10)
road('E6 Bodø – Narvik',[bodo,(-1970,-3590),(-1690,-3570),(-1480,-3730),(-1320,-3950),
                       (-1360,-4150),(-1160,-4330),(-870,-4370),(-660,-4580),(-755,-4780),narvik],9,rise=23)
road('E6 Narvik – Tromsø',[narvik,(-900,-5070),(-720,-5210),(-500,-5230),(-400,-5490),
                         (-560,-5670),(-455,-5850),(-540,-6100),tromso],9,rise=19)
kiruna = next(p for p,w,k,n in east['roads'] if n=='Road 51 – Kiruna' and len(p)>10)
road('E10 Narvik – Kiruna',[narvik,(-720,-4880),(-475,-5010),(-280,-4980),(-155,-5110),kiruna[208]],9,rise=14)
road('E12 Bodø – Umeå',[bodo,(-1930,-3420),(-1670,-3280),(-1440,-3350),(-1180,-3340),
                      (-870,-3500),(-680,-3490),(-490,-3630),kiruna[64]],8,rise=23)
# Shore streets run with the headland. Older lanes climb back to the main road.
for name,c,angle in [('Bodø',bodo,.23),('Narvik',narvik,-.31),('Tromsø',tromso,.54)]:
    places.append([name,*c,185,'Norge'])
    def world(u,v):
        return (c[0]+u*np.cos(angle)-v*np.sin(angle),c[1]+u*np.sin(angle)+v*np.cos(angle))
    for line in [[(0,0),(-46,7),(-94,0),(-128,-29)],
                 [(-128,-29),(-112,-73),(-81,-110),(-23,-132),(36,-100),(35,-49),(0,0)],
                 [(-128,-29),(-136,26),(-119,83),(-64,128),(6,113),(0,0)],
                 [(-81,-110),(-54,-48),(-46,7),(-66,68),(-64,128)],
                 [(-116,83),(-51,64),(8,73)], [(-112,-73),(-47,-51),(35,-49)]]:
        road(name,[world(*q) for q in line],6.5,'street')


def sample(line):
    pts,w,k,n,*heights = line
    y = heights[0] if heights else [2.6]*len(pts)
    p = np.column_stack((pts,y))
    return np.vstack([np.linspace(u,v,max(1,int(np.ceil(np.linalg.norm(u-v)))),endpoint=False)
                      for u,v in zip(p,p[1:])]+[p[-1:]])


samples = np.vstack([sample(line) for line in roads+east['roads'] if min(line[0])[0]<2000])
tree = cKDTree(samples[:,:2])
occupied = []
for pts,w,k,name,profile in roads:
    if k!='street': continue
    for a,b in zip(np.array(pts),np.array(pts)[1:]):
        if np.linalg.norm(b-a)<8: continue
        along = (b-a)/np.linalg.norm(b-a)
        normal = np.array([-along[1],along[0]])
        for side in (-1,1):
            c = (a+b)/2+normal*side*rng.uniform(14,19)
            if tree.query(c)[0]<13 or any(np.linalg.norm(c-q)<18 for q in occupied): continue
            if distance[round((c[1]+7100)/10),round((c[0]+3400)/10)]<12: continue
            occupied.append(c)
            p = [c+along*u+normal*v for u,v in [(-6,-4),(6,-4),(6,4),(-6,4)]]
            houses.append(dict(p=np.round(p,2).tolist(),k=rng.choice(['wood','villa','cottage']),e=1910))

grid = np.stack((x,z),axis=-1)
d,idx = tree.query(grid)
bed = samples[idx,2]
# Place roads above their cut, blending the verges back into the ridge.
h = np.minimum(h,bed+np.maximum(0,d-22)*1.1)
h = np.where(d<22,bed-.28,h)
h = np.where(d<22, np.maximum(h,2.6),h)
h = np.where(cKDTree(occupied).query(grid)[0]<24,2.6,h)
# The exact south edge is also sampled by the legacy 8 and 10 m terrain meshes.
shore = 2.6-10.6*np.clip((-2720-x)/100,0,1)
h += (shore-h)*ease((z+2820)/120)*np.clip((-x-380)/140,0,1)
# Continue the pass cuts through the old Swedish hillside to each junction.
pass_distance = cKDTree(np.vstack([sample(r) for r in roads[3:5]])[:,:2]).query(grid)[0]
h = np.where((x>=edge) & (pass_distance>65),old,h)
# Check the continuous mainland and both verges, including the old survey overlap.
components, _ = label(h > 0)
mainland = components[-1,122]  # E6 at the southern seam
assert mainland and np.allclose(h[-1,120:125],2.6)
for line in roads[:5]:
    path = sample(line)
    coords = path[:,:2]
    tangent = np.gradient(coords,axis=0)
    normal = tangent[:,::-1]*[1,-1]/np.linalg.norm(tangent,axis=1)[:,None]
    for side in (-.5,0,.5):
        points = ((coords+normal*line[1]*side+[3400,7100])/10).T[::-1]
        ground = map_coordinates(h,points,order=1,mode='nearest')
        assert np.all(map_coordinates(components,points,order=0,mode='nearest')==mainland), line[3]
        assert np.max(abs(ground-path[:,2])) < .5 and np.max(ground-path[:,2]) < .08, line[3]
print(len(houses),'houses, added area',np.sum((h>0)&(old<=0))/1e4)
payload = dict(roads=roads,places=places,buildings=houses,
               heights=base64.b64encode(gzip.compress(h.astype('<f4').tobytes(),mtime=0)).decode())
(data/'nordland.json').write_text(json.dumps(payload,separators=(',',':')))

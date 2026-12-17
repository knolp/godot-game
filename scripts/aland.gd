extends NorwayLand
## Åland. The 2026 street and parcel survey retains the six growth stages
## of Mariehamn. Coordinates in the survey are already in world metres.
var town: Fyrisstad
var network := preload("res://scripts/road_network.gd").new()
const QUAY := Vector2(3700, -418)
const ABO := Vector2(1200, -856)
const LEVEL := 2.6

func _grid() -> void:
	X0 = 2900
	Z0 = -2000
	X1 = 5000
	Z1 = 700
	NXC = 210
	NZC = 270
	MNX = 1050
	MNZ = 1350

func _features() -> void:
	moose = false
	power_lines = false
	places = [["Mariehamn",4200,-666,630,"Åland"],["Västerhamn",QUAY.x,QUAY.y,180,"Mariehamn"],
		["Godby",3997,-1645,230,"Åland"],["Eckerö",3190,-1523,180,"Åland"],
		["Lemland",4680,-1208,190,"Åland"],["Järsö",4030,451,180,"Åland"]]

func contains(x: float,z: float) -> bool:
	return x > X0 and x < X1 and z > Z0 and z < Z1

func winter_at(_x: float,_z: float) -> float: return 0.0
func _snowline(_z: float) -> float: return 160.0
func centre_paint() -> Color: return City.col(0xf0eee3)

func ground(x: float,z: float) -> float:
	return terrain(x,z) + (0.11 if mask_at(x,z) & M_ROAD else 0.0)

func grip(x: float,z: float) -> float:
	return 0.94 if mask_at(x,z) & M_ROAD else 0.63

func place_name(x: float,z: float) -> Array:
	var result := ["Åland","Skärgården"]
	var best := INF
	for p in places:
		var d := Vector2(x,z).distance_to(Vector2(p[1],p[2]))
		if d < p[3] and d < best:
			best = d
			result = [p[0],p[4]]
	return result

func _terrain_color(x: float,z: float,h: float,sl: float) -> Color:
	var green := City.col(0x779249).lerp(City.col(0xb2b365),smoothstep(-0.5,0.6,n_c.get_noise_2d(x,z)))
	return green.lerp(City.col(0xad8575),maxf(1.0-smoothstep(0.1,2.4,h),smoothstep(0.18,0.48,sl)))

func map_color(x: float,z: float) -> Variant:
	var h := terrain(x,z)
	if h < City.WATER_Y: return null
	if mask_at(x,z) & M_ROAD: return Color("625957")
	if town.built_at(x,z): return Color("995f49")
	if h < 1.5: return Color("ceb197")
	return Color("acbc74").lerp(Color("407653"),forest_cover(x,z,h,0))

func _streets(lines: Array) -> void:
	for line in lines:
		var ctrl := Fyrisstad._poly(line[0])
		var pts := PackedVector2Array()
		for i in range(1,ctrl.size()):
			var n := ceili(ctrl[i-1].distance_to(ctrl[i])/2.5)
			for j in n:
				pts.append(ctrl[i-1].lerp(ctrl[i],float(j)/n))
		pts.append(ctrl[-1])
		var rh := PackedFloat32Array()
		rh.resize(pts.size())
		rh.fill(LEVEL)
		var kind: String = {"path":"walk","rural":"main"}.get(line[2],"street")
		roads.append({"name":"Åland %d" % roads.size(),"kind":kind,"pts":pts,"h":rh,
			"w":line[1]*0.5,"open_junctions":true,"zoff":line[1]*0.002-0.02})
	_index_roads()
	network.build(roads,places)

func _blocks(buildings: Array) -> void:
	town = Fyrisstad.new(self,"")
	town.area = "Mariehamn"
	town.box = Rect2(X0,Z0,X1-X0,Z1-Z0)
	town.D = {"buildings":buildings}
	town.era_col = {1800:1,1861:2,1910:3,1950:4,1975:5,2026:6}
	town._raster_buildings()
	var blocks := {}
	for i in buildings.size():
		var poly := Fyrisstad._poly(buildings[i].p)
		var center := (poly[0]+poly[2])*0.5
		_stamp(center.x,center.y,center.distance_to(poly[0])+4,M_CLEAR)
		var key := (center/250.0).floor()
		if not blocks.has(key): blocks[key] = []
		blocks[key].append(i)
	for key in blocks:
		A._begin("Åland %s" % key,Rect2(key*250,Vector2(250,250)).grow(40))
		for i in blocks[key]:
			var b: Dictionary = buildings[i]
			town._house(A,A.WALL,col,b.k,int(b.e),Fyrisstad._poly(b.p),i)
		A._end()

func _esplanade() -> void:
	A._begin("Esplanaden",Rect2(3750,-800,650,300))
	_clear_rect(3780,-690,4330,-592)
	_clear_rect(4200,-726,4273,-672)
	A.P.box(4200,2.5,-726,4273,2.66,-672,City.finish(City.col(0xb3a99a),"slabs"))
	for x in range(3798,4320,12):
		for side in [-5,5]:
			var z: float = -617.0-(x-3787)*34.0/540.0+side
			if mask_at(x,z) & M_ROAD or town.built_at(x,z) or col.hits(x,z,3.6,2): continue
			A.trees.append(["birch",Vector3(x,LEVEL,z),0.92])
			col.add_circle(x,z,0.33,LEVEL,12)
	A._end()

func build() -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/aland.json"))
	# Little-endian float32 terrain, 10 m samples. Graded beneath roads and lots.
	H = Marshalls.base64_to_raw(plan.heights).decompress(H.size()*4,FileAccess.COMPRESSION_GZIP).to_float32_array()
	_streets(plan.roads)
	_blocks(plan.buildings)
	_esplanade()
	_harbours()
	_details()
	_terrain_mesh()
	_road_meshes()
	_forests()
	print("  Åland: ",roads.size()," roads and paths, ",plan.buildings.size()," buildings")

func _harbours() -> void:
	A._begin("Västerhamn",Rect2(3580,-490,180,160))
	_clear_rect(3620,-432,3720,-383)
	A.P.box(3636,2.4,-416,3680,2.68,-393,City.col(0x83817b))
	A.P.box(3670,2.4,-405,3690,6.5,-396,City.col(0xb84830))
	A.P.box(3669,6.5,-406,3691,6.9,-395,City.col(0x303d48))
	A.WIN.box(3671,3.55,-405.05,3689,5.25,-405,Color("cbe4ef"))
	col.add_box(3670,-405,3690,-396,2.4,6.9)
	A._label("VÄSTERHAMN   •   ÅBO",Vector3(3680,5.88,-405.1),0.72,Color.WHITE,PI)
	_sign(Vector2(3698,-410),"ÅBO   [Y]",Color("195392"),PI/2)
	A._end()
	A._begin("Österhamn",Rect2(4320,-795,140,220))
	for z in [-738,-687,-636]:
		for x in range(4350,4420,9):
			if terrain(x,z) > -2.0: continue
			A._rowboat(Vector2(x,z),false)
			if x % 2:
				A.P.box(x-0.045,-1.55,z-0.06,x+0.045,3.4,z+0.06,City.col(0xdcd6c8))
				A.P.box(x-0.03,2.95,z,x+0.03,3.37,z+0.9,City.col(0xc5392c))
	A._end()

func _details() -> void:
	A._begin("Åland streets",Rect2(X0,Z0,X1-X0,Z1-Z0))
	_furnish(A.P,A.WIN)
	for r in roads:
		if r.kind == "street" and r.w >= 4:
			_street_lamps(r.name,15,2000,38)
	_town_sign(roads[71].name,160,"Godby")
	_town_sign(roads[72].name,330,"Eckerö")
	_town_sign(roads[74].name,220,"Järsö")
	_town_sign(roads[73].name,roads[73].pts.size()*2.5-220,"Lemland")
	A._end()

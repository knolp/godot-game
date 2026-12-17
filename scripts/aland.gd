extends "res://scripts/baltic_land.gd"
## Åland. The 2026 street and parcel survey retains the six growth stages
## of Mariehamn. Coordinates in the survey are already in world metres.
const QUAY := Vector2(3700, -418)
const ABO := Vector2(1200, -856)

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
	# Leave the eastern channel and Hanko's quay to the mainland.
	return x < 4900 and super.contains(x,z)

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
	_survey("res://data/aland.json")
	_esplanade()
	_harbours()
	_details()
	_terrain_mesh()
	_road_meshes()
	_forests()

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

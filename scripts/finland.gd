extends "res://scripts/baltic_land.gd"
## Shared Bothnia grid. The Torne river separates the Swedish and Finnish banks.
const HANKO := Vector2(4986,-960)

func _grid() -> void:
	X0 = -3400
	Z0 = -7100
	X1 = 8300
	Z1 = 0
	NXC = 1170
	NZC = 710
	MNX = 5850
	MNZ = 3550

func _load_grid(plan: Dictionary) -> void:
	# Both surveys use 10 m samples from the same northern edge.
	var west: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/nordland.json"))
	H.fill(-8.0)
	for tile in [[plan,931,711,240],[west,541,441,0]]:
		var width: int = tile[1]
		var rows: int = tile[2]
		var src := Marshalls.base64_to_raw(tile[0].heights).decompress(width*rows*4,FileAccess.COMPRESSION_GZIP).to_float32_array()
		for j in rows:
			var start: int = j*(NXC+1)+tile[3]
			for i in width:
				H[start+i] = src[j*width+i]
	for key in ["roads","places","buildings"]:
		plan[key].append_array(west[key])

func _features() -> void:
	region_name = "Suomi"
	shop_region = "finland"
	countryside = ["Suomi","Finland"]
	forest_spacing = 13.5
	power_lines = false

func contains(x: float,z: float) -> bool:
	return (z <= NorthLand.TZ0 or x >= 4900 or (x >= 2100 and z <= -2000)) and super.contains(x,z)

const BORDER_Z := -5537.14

func _keep_ground(x: float,z: float) -> bool:
	return x >= 2405 and x <= 2495 and absf(z-BORDER_Z) < 12

func on_deck(x: float,z: float,margin := 0.0) -> bool:
	return x >= 2435 and x <= 2490 and absf(z-BORDER_Z) <= 4.65-margin

func ground(x: float,z: float) -> float:
	if NorthLand.on_ice(x,z): return maxf(NorthLand.ICE_Y,terrain(x,z))
	if x < 20 and z <= NorthLand.TZ0 and mask_at(x,z) & M_ROAD:
		var y := road_y(x,z)
		if not is_nan(y): return y+0.12
	return LEVEL+0.12 if on_deck(x,z) else super.ground(x,z)

func map_color(x: float,z: float) -> Variant:
	if NorthLand.on_ice(x,z): return Color("b0cddc")
	if on_deck(x,z) or mask_at(x,z) & M_ROAD:
		return Color("625957").lerp(Color("90999f"),winter_at(x,z))
	var color: Variant = super.map_color(x,z)
	if color == null or mask_at(x,z) & M_ROAD or town.built_at(x,z): return color
	return _mountain_color(color.lerp(Color("446549"),0.26*smoothstep(-1600,-4300,z)),x,z,terrain(x,z))

func _mountain_color(color: Color,x: float,z: float,h: float) -> Color:
	var snow := World.northern_winter(x,z,h)
	var heath := World.tundra(x,z)
	color = color.lerp(Color("8e8a65"),heath*0.5)
	if x < 1600 and h > 18:
		color = color.lerp(Color("827f79"),smoothstep(18,76,h))
	if snow > 0.0:
		snow = clampf(snow+n_f.get_noise_2d(x,z)*snow*(1.0-snow),0,1)
		snow *= 0.94+0.06*n_c.get_noise_2d(x,z)
	return color.lerp(Color("e5ebef"),snow)

func place_name(x: float,z: float) -> Array:
	if NorthLand.on_ice(x,z): return ["Isjön","Sverige"]
	var result := super.place_name(x,z)
	if result == countryside and x < -350+maxf(0,-z-4800)*0.27+maxf(0,-z-6280)*1.5:
		return ["Troms" if z < -5400 else "Nordland","Norge"]
	if result == countryside and x < 2450: return ["Norrland","Sverige"]
	return result

func _border() -> void:
	A._begin("Torne älv",Rect2(2370,BORDER_Z-40,160,80))
	var steel := City.col(0x456479)
	var concrete := City.col(0xa6a59d)
	A.P.box(2435,2.1,BORDER_Z-5,2490,2.69,BORDER_Z+5,concrete)
	for side in [-1,1]:
		var z: float = BORDER_Z+side*4.85
		A.P.box(2435,1.3,z-0.16,2490,2.3,z+0.16,steel)
		col.add_box(2435,z-0.12,2490,z+0.12,2.6,3.55)
		for x in [2452,2478]:
			Props.cyl(A.P,Vector3(x,-8,z-side*1.6),0.9,10.2,concrete)
	_sign(Vector2(2494,BORDER_Z+7),"SUOMI   •   FINLAND",Color("184987"),-PI/2)
	_sign(Vector2(2428,BORDER_Z-7),"SVERIGE",Color("146344"),PI/2)
	_sign(Vector2(10,-2805),"E4   SUNDSVALL   →",Color("146344"),0)
	_sign(Vector2(-12,-2786),"←   KIRUNA",Color("185795"),0)
	A._end()

func _build_network() -> void:
	# Use copies for navigation so each region still renders its own roads.
	var lines := roads.duplicate()
	var destinations := places.duplicate()
	if City.north and City.norway:
		for i in [0,4]:
			var r: Dictionary = City.north.roads[i].duplicate()
			r.name = "Road 51" if i == 0 else "E8"
			r.kind = "main"
			lines.append(r)
		var west: Dictionary = lines[-1]
		for road in City.norway.roads:
			if road.name not in ["E6","E8","Kystvegen","Trollvegen","E16","Fjordvegen"]: continue
			if road.name == "E8":
				# Same crossing, but the Norwegian end sampled the carved ground.
				var heights: PackedFloat32Array = west.h.duplicate()
				heights[-1] = road.h[-1]
				west.h = heights
			lines.append(road)
		destinations.append_array([["Midtown north",52,-334,15],["Kuusijärvi",60,-1000,30],
			["Reinvik",-2200,-1270,100],["Fjordbu",-1460,335,60]])
	network.build(lines,destinations)

func winter_at(x: float,z: float) -> float:
	if z > -2900: return 0.0
	return World.northern_winter(x,z,terrain(x,z))

func _snowline(z: float) -> float:
	return lerpf(165,104,smoothstep(-3500,-6600,z))

func grip(x: float,z: float) -> float:
	if NorthLand.on_ice(x,z): return 0.22
	var road := (mask_at(x,z) & M_ROAD) != 0
	return lerpf(super.grip(x,z),0.62 if road else 0.42,winter_at(x,z))

# Set the lake bed just below the ice and feather the shore into the survey.
func _winter_lake() -> void:
	var hotel: Vector2 = Landmarks.SITES[5][1]
	_stamp(hotel.x,hotel.y,49,M_CLEAR)
	var c := NorthLand.ICE_LAKE
	for j in range(int((c.y-Z0)/CS)-31,int((c.y-Z0)/CS)+28):
		for i in range(int((c.x-X0)/CS)-40,int((c.x-X0)/CS)+41):
			var x := X0+i*CS
			var z := Z0+j*CS
			var q := NorthLand.lake_radius(x-c.x,z-c.y)
			var idx := j*(NXC+1)+i
			var distance := Vector2(x,z).distance_to(hotel)
			if distance < 66:
				H[idx] = lerpf(3.0,H[idx],smoothstep(38,66,distance))
				continue
			if q >= 1.4: continue
			var bank := lerpf(NorthLand.ICE_Y-0.18,3.0,smoothstep(1.0,1.15,q))
			H[idx] = lerpf(bank,H[idx],smoothstep(1.15,1.4,q))
			if q < 1.13: _stamp(x,z,9,M_CLEAR)

func _terrain_color(x: float,z: float,h: float,sl: float) -> Color:
	var boreal := smoothstep(-1600,-4300,z)
	var meadow := City.col(0xa6ad63).lerp(City.col(0x788352),boreal)
	var green := City.col(0x668746).lerp(meadow,smoothstep(-0.4,0.6,n_c.get_noise_2d(x,z)))
	var ground_color := green.lerp(City.col(0x928979),maxf(1.0-smoothstep(0.0,2.4,h),smoothstep(0.2,0.5,sl)))
	return _mountain_color(ground_color.linear_to_srgb(),x,z,h).srgb_to_linear()

func _ports() -> void:
	A._begin("Hangon satama",Rect2(4940,-1020,150,130))
	_clear_rect(4960,-984,5050,-935)
	A.P.box(4975,1.9,-971,5020,2.68,-948,City.col(0x858585))
	A.P.box(4994,1.8,-952,5018,6.6,-942,City.col(0xe4c89e))
	A.P.box(4993,6.6,-953,5019,7.1,-941,City.col(0x435768))
	A.WIN.box(4996,3.5,-952.1,5016,5.2,-952,Color("d8e5ea"))
	col.add_box(4994,-952,5018,-942,1.8,7.1)
	A._label("HANKO   •   HANGÖ",Vector3(5006,5.9,-952.2),0.85,Color("143754"),PI)
	_sign(Vector2(4998,-967),"MAARIANHAMINA   [Y]",Color("195392"),PI/2)
	A._end()
	_sign(Vector2(3707,-411),"HANKO   [U]",Color("195392"),PI/2)

func _settlements() -> void:
	for place in places:
		var c := Vector2(place[1],place[2])
		var radius := float(place[3])
		A._begin(place[0],Rect2(c-Vector2.ONE*radius,Vector2.ONE*radius*2))
		for r in roads:
			if r.kind == "street" and r.w >= 3.5 and r.name.begins_with(place[0]+" "):
				_street_lamps(r.name,19,1200,46)
		A._end()
	for r in roads:
		if r.kind != "main": continue
		var names: PackedStringArray = r.name.rsplit(" ",true,1)[0].split(" – ")
		for end in [0,-1]:
			var p: Vector2 = r.pts[end]
			var length := 0.0
			for i in range(1,r.pts.size()):
				var q: Vector2 = r.pts[i if end == 0 else -1-i]
				length += p.distance_to(q)
				var dir := (q-p).normalized()
				p = q
				if length < 35: continue
				var verge := q + dir.orthogonal()*6.5
				if _keep_ground(verge.x,verge.y) or mask_at(verge.x,verge.y) & M_ROAD or col.hits(verge.x,verge.y,3.5,1.5): continue
				_sign(verge,names[end].to_upper(),Color("165a96"),atan2(dir.x,dir.y))
				break
	A._begin("Suomi streets",Rect2(X0,Z0,X1-X0,Z1-Z0))
	_furnish(A.P,A.WIN)
	A._end()

func build() -> void:
	_survey("res://data/finland.json")
	_winter_lake()
	_border()
	_ports()
	_landmarks()
	_settlements()
	_terrain_mesh()
	_road_meshes()
	_forests()

# Keep each landmark in a separate streaming cell. The hardstanding and
# collision footprints use the same local origin as the surrounding lots.
func _square(title: String,x: int,z: int,r: int) -> void:
	A._begin(title,Rect2(x-40,z-40,80,80))
	_stamp(x,z,r+6,M_CLEAR)
	A.P.box(x-r,2.4,z-r,x+r,2.66,z+r,City.finish(City.col(0xb9b097),"slabs"))

func _landmarks() -> void:
	var stone := City.col(0xb2937c)
	var copper := City.col(0x54897e)
	var pale := City.col(0xeee9d9)
	var brick := City.finish(City.col(0xa34b38),"brick")
	var iron := City.col(0x343b40)
	var glass := Color("bdcfdb")
	# Helsinki's granite station frontage and its copper clock tower.
	_square("Rautatieasema",6225,-729,12)
	A.WALL.box(6212,2, -736,6238,14,-722,stone)
	A.P.box(6211,14,-737,6239,14.7,-721,copper)
	col.add_box(6212,-736,6238,-722,2,14.7)
	for i in range(-4,5):
		var x := 6225+i*2.6
		A.WIN.box(x-1,4,-736.1,x+1,11-absf(i)*0.45,-736,glass)
		A.P.box(x-1,4,-736.2,x+1,4.2,-736,iron)
	A._label("HELSINKI  •  HELSINGFORS",Vector3(6225,12.5,-736.15),0.78,iron,PI)
	A.WALL.box(6230,13,-734,6237,34,-727,stone)
	for i in 4:
		var angle := i*PI/2
		var clock := Vector3(6233.5,30,-730.5)+Vector3(sin(angle),0,cos(angle))*3.54
		A._label("XII\nIX    III\nVI",clock,0.65,iron,angle,0)
	A.WALL.pyramid(6233.5,-730.5,3.8,34,6,copper)
	A._end()
	# The white portico and five domes above the harbour district.
	_square("Tuomiokirkko",6357,-625,15)
	A.WALL.box(6346,2.5,-635,6368,19,-615,pale)
	col.add_box(6346,-635,6368,-615,2,19)
	A.P.box(6345,18,-636,6369,20,-611,pale)
	for i in 6:
		Props.cyl(A.P,Vector3(6347+i*4,2.6,-612),0.74,16,pale)
		col.add_circle(6347+i*4,-612,0.74,2,19)
	for delta in [Vector2.ZERO,Vector2(-8,-7),Vector2(-8,7),Vector2(8,-7),Vector2(8,7)]:
		var radius := 5.3 if delta == Vector2.ZERO else 2.0
		var base := Vector3(6357+delta.x,20,-625+delta.y)
		Props.cyl(A.P,base,radius,1.4*radius,pale,18)
		for j in 10:
			var width := radius*sqrt(1.0-pow(j/10.0,2))
			Props.cyl(A.P,base+Vector3.UP*radius*(1.4+j*0.1),width,radius*0.105,copper,18)
		Props.cyl(A.P,base+Vector3.UP*radius*2.4,0.12,radius*0.6,City.col(0xe4c273))
	A._end()
	_square("Tampereen tehdas",6158,-2091,12)
	A.WALL.box(6145,2,-2099,6171,16,-2084,brick)
	A.P.box(6144,16,-2100,6172,16.7,-2083,iron)
	col.add_box(6145,-2099,6171,-2084,2,17)
	for floor_i in 3:
		for i in 8:
			var x := 6147.0+i*3.1
			var y := 4+floor_i*4
			A.WIN.box(x-0.8,y,-2084,x+0.8,y+2.6,-2083.9,glass)
			A.P.box(x-0.06,y,-2084,x+0.06,y+2.6,-2083.8,iron)
	for x in [6150,6166]:
		Props.cyl(A.P,Vector3(x,16,-2095),1.85,29,brick,14)
		Props.cyl(A.P,Vector3(x,44,-2095),2.15,1.3,iron,14)
	A._end()
	_square("Savonlinna",7418,-2016,15)
	var granite := City.finish(City.col(0x86817b),"stone")
	A.WALL.box(7408,2,-2024,7428,13,-2008,granite)
	col.add_box(7408,-2024,7428,-2008,2,13)
	for q in [Vector2(7409,-2023),Vector2(7427,-2023),Vector2(7418,-2008)]:
		Props.cyl(A.P,Vector3(q.x,2,q.y),5,18,granite,16)
		Fyrisstad._spire(A.P,q,20,5.6,9,iron)
		col.add_circle(q.x,q.y,5,2,20)
	A._end()

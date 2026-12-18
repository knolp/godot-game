extends NorwayLand
## Shared rendering and navigation for the fitted Baltic town surveys.
var town: Fyrisstad
var network := preload("res://scripts/road_network.gd").new()
const LEVEL := 2.6
var region_name := "Åland"
var countryside := ["Åland","Skärgården"]
var shop_region := "sweden"

func _survey(path: String) -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	# Little-endian float32 terrain, 10 m samples. Graded beneath roads and lots.
	_load_grid(plan)
	if plan.has("places"): places = plan.places
	_streets(plan.roads)
	_blocks(plan.buildings)
	print("  ",region_name,": ",roads.size()," roads and paths, ",plan.buildings.size()," buildings")

func _load_grid(plan: Dictionary) -> void:
	H = Marshalls.base64_to_raw(plan.heights).decompress(H.size()*4,FileAccess.COMPRESSION_GZIP).to_float32_array()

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
	var result := countryside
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
		var rh := PackedFloat32Array()
		for i in range(1,ctrl.size()):
			var n := ceili(ctrl[i-1].distance_to(ctrl[i])/2.5)
			for j in n:
				rh.append(lerpf(line[4][i-1],line[4][i],float(j)/n) if line.size()>4 else LEVEL)
				pts.append(ctrl[i-1].lerp(ctrl[i],float(j)/n))
		pts.append(ctrl[-1])
		rh.append(line[4][-1] if line.size()>4 else LEVEL)
		var kind: String = {"path":"walk","rural":"main"}.get(line[2],"street")
		roads.append({"name":"%s %d" % [line[3] if line.size()>3 else region_name, roads.size()],"kind":kind,"pts":pts,"h":rh,
			"w":line[1]*0.5,"open_junctions":true,"zoff":line[1]*0.002-0.02})
	_index_roads()
	_build_network()

func _build_network() -> void:
	network.build(roads,places)

func _blocks(buildings: Array) -> void:
	town = Fyrisstad.new(self,"")
	town.area = region_name
	town.sign_set = shop_region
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
		A._begin("%s %s" % [region_name,key],Rect2(key*250,Vector2(250,250)).grow(40))
		for i in blocks[key]:
			var b: Dictionary = buildings[i]
			var poly := Fyrisstad._poly(b.p)
			town.snow_roofs = winter_at(poly[0].x,poly[0].y) > 0.5
			town._house(A,A.WALL,col,b.k,int(b.e),poly,i)
		A._end()

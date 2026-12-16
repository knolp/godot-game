class_name IsBuild
extends DkBuild
## Puts up what stands in Iceland (iceland.gd's plan, from data/iceland.json). Most of it is our
## own Blender models (assets/models/iceland/, tools/models/iceland/), drawn as MultiMeshes per
## area: the corrugated-iron houses of the towns, Hallgrímskirkja, the Sun Voyager, turf houses,
## fish racks, fishing boats, the DC-3 on the sand, icebergs, moss-grown lava, lupines, horses,
## sheep, puffins and whales. Simple shapes are built here: churches, barns, piers, Harpa, Perlan,
## greenhouses, the power plant, the airport. And what moves: Strokkur going off, steam over the hot
## springs, the rivers and their falls, Fagradalsfjall's lava fountain, the northern lights.

const M := "res://assets/models/iceland/%s.glb"
const WRAPPED := "res://assets/models/haybalewrapped.glb"
# how far each model is drawn (m), and the size of the areas it's grouped in
const VIS := {"iron_house": 420.0, "turf_house": 900.0, "fish_rack": 380.0, "fishing_boat": 900.0, "hallgrimskirkja": 6000.0,
	"sun_voyager": 900.0, "dc3_wreck": 900.0, "iceberg": 1400.0, "lava": 300.0, "lupines": 200.0, "horse": 420.0, "sheep": 380.0,
	"puffin": 160.0, "cairn": 450.0, "geyser_rim": 700.0, "basalt_columns": 900.0, "wrapped": 500.0, "humpback": 1500.0}
const HOUSE_COLS := [[0xe8c040, 0xb02a22], [0x3a6aa0, 0xe8e4dc], [0xc83a30, 0x3a4048], [0xf0eee6, 0xb02a22]]

var inst := {}                  # "path|cell x|cell z|range" -> [Transform3D]
var yards := {}
var far_houses := {}            # Vector2i(300 m cell) -> GeoBuilder: plain boxes drawn past the models' range
var geysers: Array = []         # [column MeshInstance3D, period, phase, height]
var lava_mat: StandardMaterial3D
var lava_light: OmniLight3D
var fountain: CPUParticles3D
var aurora_mat: ShaderMaterial
var whales: Array = []          # [node, centre, radius, phase]
var green_lights: Array = []
var counts := {}

func _inst_key(name: String) -> String:
	for k in VIS:
		if name.begins_with(k): return k
	return ""

## A model at p (its base), turned by yaw (its front, +z, faces (sin yaw, cos yaw)), scaled s.
func _put(name: String, p: Vector3, yaw: float, s := 1.0) -> void:
	var vk := _inst_key(name)
	var rng: float = VIS.get(vk, 800.0)
	var cell := clampf(rng * 0.5, 80.0, 600.0)
	var key := "%s|%d|%d|%d" % [name, floori(p.x / cell), floori(p.z / cell), int(rng)]
	if not inst.has(key): inst[key] = []
	inst[key].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), p))
	counts[name] = counts.get(name, 0) + 1

func _flush() -> void:
	var n := 0
	for key in inst:
		var parts: PackedStringArray = key.split("|")
		var path: String = WRAPPED if parts[0] == "wrapped" else M % parts[0]
		var mesh := ModelLib.asset(path)
		if mesh == null: continue
		var list: Array = inst[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size(): mm.set_instance_transform(i, list[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = ModelLib.asset_mat()
		mi.name = "is_%s" % parts[0]
		mi.set_meta("model", parts[0])      # (names repeat, and repeats get renamed)
		var small := parts[0].begins_with("lupines") or parts[0].begins_with("puffin") or parts[0].begins_with("lava")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if small else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		L.root.add_child(mi)
		City.vis(mi, float(parts[3]))
		n += 1
	for key in far_houses:
		var B: GeoBuilder = far_houses[key]
		var mi := MeshInstance3D.new()
		mi.mesh = B.to_mesh()
		mi.material_override = _vcol()
		mi.name = "is_far_houses"
		L.root.add_child(mi)
		City.vis_begin(mi, VIS.iron_house - 30.0)
		City.vis(mi, 3200.0)
	print("  iceland models: %d multimeshes, %s" % [n, counts])

func _solid_box(c: Vector2, yaw: float, wx: float, dz: float, y0: float, y1: float) -> void:
	Fyrisstad._solid(col, [c, Vector2(cos(yaw), -sin(yaw)), Vector2(sin(yaw), cos(yaw)), wx, dz], y0, y1)

func _h(p: Vector2) -> float: return L.terrain(p.x, p.y)

## Hash-random 0..1 from a spot and a salt (nothing here draws on the shared streams).
func _r(x: float, z: float, salt := 0) -> float:
	return float(absi(hash(Vector3i(int(x * 7.0), int(z * 7.0), salt))) % 100000) / 100000.0

func build_all() -> void:
	var t0 := Time.get_ticks_msec()
	_materials()
	lava_mat = StandardMaterial3D.new()
	lava_mat.albedo_color = Color(0.25, 0.05, 0.0)
	lava_mat.emission_enabled = true
	lava_mat.emission = Color(1.0, 0.36, 0.06)
	lava_mat.emission_energy_multiplier = 2.2
	_buildings()
	_features()
	_village_life()
	var t1 := Time.get_ticks_msec()
	_field_stops()
	IcelandLand.Roadside.new().build(self)
	_rivers()
	_scatter()
	_bridges()
	_aurora()
	_flush()
	print("  iceland: buildings+features %d ms, rivers+scatter+bridges %d ms" % [t1 - t0, Time.get_ticks_msec() - t1])

# Each stop shares the island's materials and has its own distance-culled chunk.
func _field_stops() -> void:
	for i in IcelandLand.STOPS.size():
		var p: Vector2 = IcelandLand.STOPS[i][1]
		A._begin("Island_log_%d" % i,Rect2(p-Vector2(16,16),Vector2(32,32)))
		match i:
			0: _wool_bath(p)
			1: _listening_post(p)
			2: _boat_frames(p)
			3: _spiral(p)
		for j in 18:
			var q := p+Vector2.from_angle(0.35*j)*(11.0+2.0*_r(p.x,p.y,j))
			if absf(q.x-p.x)<3.0: continue
			var asset: String = ["lupines","lava_bare","lava_moss_1","lava_moss_0"][i]
			_put(asset,_v(q,_h(q)-0.07),j*2.7,0.6+_r(q.x,q.y))
		var b: Vector3 = L.logbook(i)
		var red := _c(0xd63825)
		A.P.box(b.x-0.09,b.y-0.25,b.z-0.09,b.x+0.09,b.y+1.3,b.z+0.09,_c(0x51382a))
		A.P.box(b.x-0.38,b.y+0.98,b.z-0.22,b.x+0.38,b.y+1.5,b.z+0.22,red)
		A.P.box(b.x-0.42,b.y+1.5,b.z-0.26,b.x+0.42,b.y+1.58,b.z+0.26,_c(0x272c32))
		A.DEC.box(b.x-0.25,b.y+1.26,b.z-0.23,b.x+0.25,b.y+1.33,b.z+0.23,_c(0xffedcc))
		col.add_circle(b.x,b.z,0.38,b.y-0.3,b.y+1.58)
		for k in 3:
			var q := p+Vector2(-3.2,8+k*2)
			_put("cairn",_v(q,_h(q)-0.07),k*1.7,0.7+k*0.16)
		A._end()
		_vis_chunk(A.cur,750.0)

func _shed_door(p: Vector2, y: float) -> void:
	var x := p.x
	var z := p.y
	A.P.box(x-0.6,y-0.3,z,x+0.6,y+2.03,z+0.09,_c(0xf7edd7))
	A.P.box(x-0.49,y-0.3,z+0.09,x+0.49,y+1.93,z+0.13,_c(0x263e48))
	A.DEC.box(x-0.34,y+1.2,z+0.13,x+0.34,y+1.75,z+0.14,_c(0x8db7bc))
	A.DEC.box(x+0.26,y+0.84,z+0.13,x+0.43,y+0.9,z+0.22,_c(0xebbc50))

func _wool_bath(p: Vector2) -> void:
	var shed := p+Vector2(-7,-3)
	var y := _shed(shed,0,5,4,2.4,_c(0x2b7069),_c(0xa63625))
	_shed_door(shed+Vector2(1.35,2),y)
	_windows_on(shed+Vector2(-2.2,2),shed+Vector2(0.55,2),Vector2.DOWN,y+1.1,2,0.89,0.82,_c(0xffedd4))
	for k in 3:
		var q: Vector2 = p + [Vector2(1,0),Vector2(5,-3),Vector2(-2,3)][k]
		var r := 3.1 if k==0 else 1.65
		_pool(q,r,_c(0x68c8c0))
		_steam(_v(q,_h(q)+0.1),7,1.4,2.6,150)
		for j in 17:
			var t := q+Vector2.from_angle(j*TAU/17)*r
			_cyl(_v(t,_h(t)-0.13),r*0.205,0.32+0.1*sin(j*4.0),_c(0x414844),6,A.P)
	var a := p+Vector2(-9,4)
	var b := p+Vector2(-4,4)
	for q in [a,b]:
		_cyl(_v(q,_h(q)-0.2),0.065,2.2,_c(0x735139),6)
	Props.bar(A.P,_v(a,y+1.72),_v(b,y+1.72),0.022,_c(0x202225))
	for k in 5:
		var x := a.x+0.38+k*0.94
		A.DEC.box(x,y+0.68,a.y,x+0.68,y+1.74,a.y+0.04,_c(0xe4ddbb if k%2 else 0xc54330))

func _listening_post(p: Vector2) -> void:
	var hut := p+Vector2(-7,1)
	var y := _shed(hut,0,4.2,3.2,2.3,_c(0xe8762a),_c(0xb02a22),0.5)
	_shed_door(hut+Vector2(0.88,1.6),y)
	_windows_on(hut+Vector2(-1.9,1.6),hut+Vector2(-0.15,1.6),Vector2.DOWN,y+1.05,1,1.05,0.8,_c(0xffedd4))
	var base := _v(p,_h(p))
	var metal := _c(0xe3e0cd)
	var orange := _c(0xe75523)
	_cyl(base-Vector3.UP*0.55,1.45,1.0,_c(0x4d565b))
	_cyl(base,0.52,6,orange)
	col.add_circle(p.x,p.y,1.45,base.y-1,base.y+6)
	var axis := Vector3(0,0.74,0.67).normalized()
	var hub := base+Vector3.UP*6
	var rim := hub+axis*1.7
	var focus := hub+axis*3.4
	for i in 20:
		var a := rim+Vector3.RIGHT.rotated(axis,i*TAU/20)*5.5
		var b := rim+Vector3.RIGHT.rotated(axis,(i+1)*TAU/20)*5.5
		A.P.face([hub,a,b],axis,metal if i%2 else _c(0xb7c5c6))
		A.P.face([hub,b,a],-axis,_c(0x62747d))
		Props.bar(A.P,a,b,0.11,orange)
		if i%5==0: Props.bar(A.P,a,focus,0.09,_c(0x263645))
	_cyl(focus,0.32,0.55,orange,8)

func _boat_frames(p: Vector2) -> void:
	# A walk-through memorial made out of the curved ribs of a fishing boat.
	for i in 9:
		var z := p.y-8+i*2
		var breadth := 1.1+2.6*sin(i*PI/8)
		for side in [-1,1]:
			var x: float = p.x+side*breadth
			var y := _h(Vector2(x,z))
			var foot := Vector3(x,y-0.2,z)
			var elbow := Vector3(x+side*0.45,y+2.7,z)
			var tip := Vector3(p.x+side*0.25,y+3.1+breadth*0.63,z)
			Props.bar(A.P,foot,elbow,0.28,_c(0x925332))
			Props.bar(A.P,elbow,tip,0.27,_c(0xb48050))
			col.add_circle(x,z,0.24,y-1,y+2.7)
	for i in 3:
		var q := p+Vector2(7,-4+i*4)
		_put("fish_rack",_v(q,_h(q)),0.0)

func _spiral(p: Vector2) -> void:
	# The outer entrance faces the red box. Leave a two-metre path between turns.
	for i in 108:
		var angle := i*TAU/36+PI/2+0.45
		var radius := 1.4+7.0*i/108
		var q := p+Vector2.from_angle(angle)*radius
		var h := 0.48+0.22*cos(angle*3)+1.4*pow(float(i)/108,6)
		_cyl(_v(q,_h(q)-0.18),0.32+0.27*i/108,h+0.18,_c(0x39383f if i%3 else 0x535553),6,A.P)
		if h>0.6: col.add_circle(q.x,q.y,0.32+0.27*i/108,_h(q)-0.2,_h(q)+h)
	_put("cairn",_v(p,_h(p)),0,1.6)

func details() -> void:
	# Yellow guideposts on exposed stretches of Route 1. Group them by area
	# and leave driveways, junctions and the one-lane bridges open.
	var groups := {}
	for road in L.roads:
		if road.name != "Þjóðvegur 1": continue
		var pts: PackedVector2Array = road.pts
		var distance := 0.0
		for i in range(1,pts.size()-1):
			distance += pts[i-1].distance_to(pts[i])
			if distance<43.0: continue
			distance = 0
			var p := pts[i]
			if L._at_junction(p,road) or L.kind_at(p.x,p.y) in [IcelandLand.I_TOWN,IcelandLand.I_CITY]: continue
			var side := (pts[i+1]-pts[i-1]).normalized().orthogonal()
			for signum: float in [-1,1]:
				var q: Vector2 = p+side*signum*(road.w+1.2)
				var h := _h(q)
				if absf(h-road.h[i])>0.85 or h<0.2 or not is_nan(L.river_at(q.x,q.y,2)): continue
				if col.hits(q.x,q.y,h+0.5,0.6): continue
				var clear := true
				for site in IcelandLand.Roadside.SITES:
					if q.distance_squared_to(site[1]) < 32*32: clear = false
				if not clear: continue
				var cell := Vector2i(floori(q.x/500),floori(q.y/500))
				if not groups.has(cell): groups[cell] = []
				groups[cell].append(_v(q,h))
	for cell in groups:
		A._begin("Island_posts_%d_%d" % [cell.x,cell.y],Rect2(Vector2(cell)*500,Vector2(500,500)))
		for q: Vector3 in groups[cell]:
			Props.bar(A.DEC,q-Vector3.UP*0.16,q+Vector3.UP*0.94,0.065,_c(0xf6ad1b))
			Props.bar(A.DEC,q+Vector3.UP*0.69,q+Vector3.UP*0.91,0.07,_c(0x262525))
			Props.bar(A.WIN,q+Vector3.UP*0.74,q+Vector3.UP*0.85,0.073,Color(_c(0xffe6a2),0.5))
		A._end()
		for child in A.cur.get_children():
			if child is MeshInstance3D: City.vis(child,225)


# ======================================================================= the features
func _features() -> void:
	var groups := {}
	for f in L.D.features:
		var key := Vector2i(floori(float(f.x) / 600.0), floori(float(f.z) / 600.0))
		if not groups.has(key): groups[key] = []
		groups[key].append(f)
	var cnt := {}
	for key in groups:
		A._begin("Island_%d_%d" % [key.x, key.y], Rect2(key.x * 600.0, key.y * 600.0, 600.0, 600.0))
		for f in groups[key]:
			cnt[f.k] = cnt.get(f.k, 0) + 1
			_feature(f)
		A._end()
		_vis_chunk(A.cur, 4000.0)
	print("  iceland features: ", cnt)

func _feature(f: Dictionary) -> void:
	var p := Vector2(f.x, f.z)
	var yaw: float = f.yaw
	match f.k:
		"house": _house_is(p, yaw, int(f.get("v", 0)))
		"farm": _farm_is(p, yaw, int(f.get("v", 3)))
		"church": _church_is(p, yaw)
		"boat": _boat(p, yaw, int(f.get("v", 0)))
		"pier": _pier(p, yaw, float(f.get("len", 30.0)))
		"fishrack": _put("fish_rack", Vector3(p.x, _h(p) - 0.05, p.y), yaw); _solid_box(p, yaw, 7.4, 1.6, _h(p) - 1, _h(p) + 2.4)
		"lighthouse": _lighthouse_is(p, String(f.get("name", "")))
		"hut": _hut(p, yaw)
		"cairn": _put("cairn", Vector3(p.x, _h(p) - 0.1, p.y), yaw, 0.9 + _r(p.x, p.y) * 0.5)
		"hallgrimskirkja": _hallgrims(p)
		"harpa": _harpa(p)
		"sunvoyager": _sunvoyager(p)
		"perlan": _perlan(p)
		"geysir": _geysir(p)
		"gullfoss": _gullfoss(p)
		"thingvellir": _thingvellir(p, yaw)
		"eruption": _eruption(p)
		"dc3": _put("dc3_wreck", Vector3(p.x, _h(p) - 0.15, p.y), yaw); _solid_box(p, yaw, 4.2, 15.0, _h(p) - 1, _h(p) + 2.4)
		"reynisfjara": _reynisfjara(p)
		"jokulsarlon": _jokulsarlon(p)
		"hverir": _hverir(p)
		"greenhouses": _greenhouses(p, yaw)
		"powerplant": _powerplant(p, yaw)
		"hvitserkur": _hvitserkur(p)
		"glaumbaer": _glaumbaer(p, yaw)
		"latrabjarg": _puffins(p, 160.0, 90)
		"landmannalaugar": _landmannalaugar(p)
		"airport": _airport(p, yaw)

# ---------------------------------------------------------------- houses, farms, churches
## A corrugated-iron house (the model) on a concrete foundation; past the model's range, a
## plain box in its colours.
func _house_is(p: Vector2, yaw: float, v: int) -> void:
	var u := Vector2(cos(yaw), -sin(yaw))
	var n := Vector2(sin(yaw), cos(yaw))
	var lo := INF
	var hi := -INF
	for e in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var q: Vector2 = p + u * 3.9 * e.x + n * 4.6 * e.y
		var hq := _h(q)
		lo = minf(lo, hq); hi = maxf(hi, hq)
	var y := hi + 0.05
	if hi - lo > 0.15:
		var poly := PackedVector2Array([p - u * 3.6 - n * 4.1, p + u * 3.6 - n * 4.1, p + u * 3.6 + n * 4.1, p - u * 3.6 + n * 4.1])
		Fyrisstad._walls(A.WALL, poly, lo - 0.4, y + 0.1, City.finish(_c(0x8a8a86), "stone"))
	_put("iron_house_%d" % (v % 4), Vector3(p.x, y, p.y), yaw)
	_solid_box(p, yaw, 7.2, 8.2, y - 1.0, y + 8.0)
	var cell := Vector2i(floori(p.x/240.0),floori(p.y/240.0))
	if not yards.has(cell): yards[cell] = []
	yards[cell].append([p,y,yaw])
	var key := Vector2i(floori(p.x / 300.0), floori(p.y / 300.0))
	if not far_houses.has(key): far_houses[key] = GeoBuilder.new()
	var B: GeoBuilder = far_houses[key]
	var cc: Array = HOUSE_COLS[v % 4]
	var wall := _c(cc[0])
	var roof := _c(cc[1])
	var poly2 := PackedVector2Array([p - u * 3.5 - n * 4.0, p + u * 3.5 - n * 4.0, p + u * 3.5 + n * 4.0, p - u * 3.5 + n * 4.0])
	Fyrisstad._walls(B, poly2, lo - 0.3, y + 5.8, wall)
	Fyrisstad._roof(B, [p, n, u, 8.0, 7.0], y + 5.8, 2.5, 0.25, 0.0, roof, wall)

# Keep the lit panes and the small things by the doors in short-range batches.
# Window positions follow the iron_house GLBs (the step offsets the origin).
func _village_life() -> void:
	for cell in yards:
		A._begin("Island_yards_%d_%d" % [cell.x,cell.y],Rect2(Vector2(cell)*240,Vector2(240,240)))
		for house in yards[cell]:
			var p: Vector2 = house[0]
			var y: float = house[1]
			var yaw: float = house[2]
			var u := Vector2(cos(yaw),-sin(yaw))
			var n := Vector2(-u.y,u.x)
			var r := Props.R.new(hash(p))
			for floor_y: float in [1.9,4.2]:
				for k in range(-1,2):
					if (floor_y>3 or k!=0) and r.f()<0.45:
						_pane(p+u*k*2.2+n*3.91,u,n,y+floor_y)
					if r.f()<0.32:
						_pane(p+u*3.65+n*(2.6*k-0.239),n,u,y+floor_y)
			var q := p+n*5.2+u*(2.25 if r.f()<0.5 else -2.25)
			var h := _h(q)
			if absf(y-h)>0.26 or L.mask_at(q.x,q.y)&NorwayLand.M_ROAD or col.hits(q.x,q.y,h+0.5,0.98): continue
			match r.i(6):
				0: Props.bike(A.DEC,_v(q,h),yaw+PI*0.5,r)
				1: Props.wheelie_bins(A.DEC,_v(q,h),yaw)
				2: Props.bench(A.DEC,_v(q,h),yaw)
				3: Props.wheelbarrow(A.DEC,_v(q,h),yaw)
		A._end()
		for child in A.cur.get_children():
			if child is MeshInstance3D: City.vis(child,320.0 if child.material_override is ShaderMaterial and child.material_override.shader == Archipelago.LIT_SHADER else 125.0)
	yards.clear()

func _pane(p: Vector2, axis: Vector2, out: Vector2, y: float) -> void:
	var s := axis*0.365
	A.WIN.face([_v(p-s,y-0.56),_v(p+s,y-0.56),_v(p+s,y+0.56),_v(p-s,y+0.56)],_v(out,0),Color(_c(0x23282e),0.84))

## A farm: the white house with its red roof, a big barn and a cowshed, white-wrapped bales in a
## row, horses in a paddock, sheep on the slope behind.
func _farm_is(p: Vector2, yaw: float, v: int) -> void:
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	var hs := absi(hash(Vector2i(int(p.x), int(p.y))))
	var hp := p - u * 9.0
	_house_is(hp, atan2(-n.x, -n.y), 3 if hs % 3 != 0 else 0)
	var bp := p + u * 12.0 + n * 4.0
	var barn_roof := _c(0xb02a22) if hs % 2 == 0 else _c(0x3a6a4a)
	_shed(bp, yaw, 22.0, 12.0, 4.6, _c(0xe6e4dc), barn_roof, 0.32)
	_shed(bp + n * 11.0, yaw, 16.0, 7.0, 3.0, _c(0xd8d6ce), barn_roof, 0.3)
	# a silo, sometimes
	if hs % 4 == 0:
		var sq := bp - u * 13.0 - n * 3.0
		var sy := _h(sq)
		_cyl(Vector3(sq.x, sy - 0.3, sq.y), 2.2, 10.0, _c(0xd8dcdc), 12)
		_cone(Vector3(sq.x, sy + 9.7, sq.y), 2.3, 1.4, _c(0x9a9ea2), 12)
		col.add_circle(sq.x, sq.y, 2.2, sy - 1, sy + 11)
	# the bales: a long white row along the yard
	var b0 := p - n * 16.0 - u * 6.0
	for k in 6 + hs % 7:
		var q := b0 + u * k * 1.6
		_put("wrapped", Vector3(q.x, _h(q), q.y), yaw + PI * 0.5 + (_r(q.x, q.y) - 0.5) * 0.2)
	Fyrisstad._solid(col, [b0 + u * 4.8 * (6 + hs % 7) / 6.0, u, n, 1.6 * (6 + hs % 7), 1.6], _h(b0) - 1.0, _h(b0) + 1.3)
	# horses in a paddock beyond the house, a fence of posts round it
	var pc := p - u * 34.0 + n * 6.0
	var post := _c(0x6a5a48)
	for k in 24:
		var a := TAU * k / 24.0
		var q := pc + Vector2(cos(a) * 16.0, sin(a) * 11.0).rotated(yaw)
		var qy := _h(q)
		A.P.box(q.x - 0.06, qy - 0.2, q.y - 0.06, q.x + 0.06, qy + 1.2, q.y + 0.06, post)
	var colors := ["horse_chestnut", "horse_black", "horse_grey", "horse_chestnut"]
	for k in 3 + hs % 5:
		var q := pc + Vector2((_r(p.x, p.y, k) - 0.5) * 22.0, (_r(p.x, p.y, k + 20) - 0.5) * 14.0).rotated(yaw)
		_put(colors[(hs + k) % 4], Vector3(q.x, _h(q), q.y), _r(q.x, q.y, 3) * TAU)
	# sheep out on the slope behind
	for k in 5 + hs % 8:
		var q := p + n * (40.0 + _r(p.x, p.y, k + 40) * 50.0) + u * (_r(p.x, p.y, k + 60) - 0.5) * 70.0
		if L.sd(q.x, q.y) < 3.0 or L.mask_at(q.x, q.y) & NorwayLand.M_ROAD: continue
		_put("sheep_black" if (hs + k) % 7 == 0 else "sheep_white", Vector3(q.x, _h(q), q.y), _r(q.x, q.y, 5) * TAU)

## A small white church: the nave under a red roof, a short tower at the west end with a spire.
func _church_is(p: Vector2, yaw: float) -> void:
	var u := Vector2(cos(yaw), sin(yaw))
	var white := _c(0xf4f2ec)
	var red := _c(0xb02a22)
	var y := _shed(p, yaw, 13.0, 7.5, 4.2, white, red, 0.55)
	var tp := p - u * 7.6
	A.WALL.box(tp.x - 2.0, y - 1.0, tp.y - 2.0, tp.x + 2.0, y + 8.5, tp.y + 2.0, white)
	_cone(Vector3(tp.x, y + 8.5, tp.y), 2.6, 7.0, red, 4)
	A.P.box(tp.x - 0.05, y + 15.3, tp.y - 0.05, tp.x + 0.05, y + 16.6, tp.y + 0.05, _c(0xd8b030))
	A.P.box(tp.x - 0.45, y + 16.0, tp.y - 0.05, tp.x + 0.45, y + 16.12, tp.y + 0.05, _c(0xd8b030))
	_windows_on(p - u * 5.0 + Vector2(-u.y, u.x) * 3.8, p + u * 5.0 + Vector2(-u.y, u.x) * 3.8, Vector2(-u.y, u.x), y + 1.4, 3, 0.9, 1.8, white, 0.6)
	_windows_on(p - u * 5.0 - Vector2(-u.y, u.x) * 3.8, p + u * 5.0 - Vector2(-u.y, u.x) * 3.8, -Vector2(-u.y, u.x), y + 1.4, 3, 0.9, 1.8, white, 0.6)
	col.add_box(tp.x - 2.0, tp.y - 2.0, tp.x + 2.0, tp.y + 2.0, y - 1, y + 10)

# ---------------------------------------------------------------- harbours
func _boat(p: Vector2, yaw: float, v: int) -> void:
	var d := Vector2(cos(yaw), sin(yaw))
	_put("fishing_boat_red" if v % 2 == 1 else "fishing_boat", Vector3(p.x, City.WATER_Y - 0.15, p.y), atan2(d.x, d.y))

## A concrete pier straight out from the shore, tyres along its sides, bollards; you can walk it.
func _pier(p: Vector2, a: float, ln: float) -> void:
	var u := Vector2(cos(a), sin(a))
	var n := Vector2(-u.y, u.x)
	var y := maxf(_h(p), 1.2) + 0.1
	var con := City.finish(_c(0xa8a6a0), "stone")
	var hw := 3.0
	var e := p + u * ln
	_waterfront(p,u,n,ln,y)
	var poly := PackedVector2Array([p - n * hw, e - n * hw, e + n * hw, p + n * hw])
	Fyrisstad._walls(A.WALL, poly, City.WATER_Y - 4.0, y, con)
	Fyrisstad._flat(A.WALL, poly, y, con.darkened(0.05), con)
	var s := 2.0
	while s < ln:
		var q := p + u * s
		for side: float in [-1.0, 1.0]:
			var b := q + n * (hw - 0.3) * side
			A.P.box(b.x - 0.18, y, b.y - 0.18, b.x + 0.18, y + 0.5, b.y + 0.18, _c(0x2a2c2e))
			var t := q + n * (hw + 0.12) * side
			A.P.box(t.x - 0.4, y - 1.2, t.y - 0.4, t.x + 0.4, y - 0.4, t.y + 0.4, _c(0x1a1a1a))
		# walkable: small squares along it
		L.decks.append([q.x - 2.2, q.y - 2.2, q.x + 2.2, q.y + 2.2, y])
		s += 4.0
	Fyrisstad._solid(col, [p + u * ln * 0.5, u, n, ln, hw * 2.0], City.WATER_Y - 4.0, y - 0.05)

# The working side of the quay. Keep the centre free for boarding and walking.
var fishing: Array = []
var flocks: Array = []
var gull_mesh: ArrayMesh
var call_player: AudioStreamPlayer3D
var next_call := 0.0

func _waterfront(p: Vector2, u: Vector2, n: Vector2, ln: float, y: float) -> void:
	var r := Props.R.new(hash(p))
	var forward := _v(u,0)
	var across := _v(n,0)
	var end := p+u*ln
	for k in 4:
		var q := _v(p+u*(ln*0.4+1.12*k)+n*1.95,y)
		var count := 1+r.i(3)
		var paint := _c(r.pick([0x187687,0xed9e35,0x3569ac,0xe2dfcf]))
		for j in count:
			var c := q+Vector3.UP*(0.2+j*0.42)
			Props._obox(A.DEC,c,forward*0.48,across*0.36,0.2,paint)
			Props._obox(A.DEC,c+Vector3.UP*0.16,forward*0.51,across*0.39,0.035,paint.lightened(0.25))
		col.add_circle(q.x,q.z,0.46,y,y+0.42*count)
	Props.seat(_v(end-u*3.2-n*1.7,y),atan2(-n.x,-n.y),1)
	for side: float in [-1,1]:
		var tip := _v(end-u*0.6+n*side*2.7,y)
		Props.cyl(A.P,tip,0.1,2.4,_c(0x3f454a),6)
		Props.cyl(A.WIN,tip+Vector3.UP*2.4,0.17,0.35,Color(_c(0xffc478),0.5),6)
	Props._pool(_v(end-u*2,y),3.6,0.06)
	if not gull_mesh:
		var birds := GeoBuilder.new()
		for j in 5:
			var v := Vector3(9+j*1.7,1.5*sin(j*4.0),j*3-6)
			for s: float in [-1,1]:
				var elbow := v+Vector3(s*0.55,0.24,0)
				Props.bar(birds,v,elbow,0.066,_c(0xfffdf1))
				Props.bar(birds,elbow,v+Vector3(s,0.14,0.26),0.047,_c(0xabb7c4))
			Props.bar(birds,v+Vector3.FORWARD*0.27,v+Vector3.BACK*0.34,0.088,_c(0xffffff))
		gull_mesh = birds.to_mesh()
	var flock := MeshInstance3D.new()
	flock.mesh = gull_mesh
	flock.material_override = _vcol()
	flock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flock.position = _v(end+u*8,y+13+r.f()*6)
	L.root.add_child(flock)
	City.vis(flock,260)
	flocks.append(flock)
	# Reject a whole circuit if either side of the hull could run aground.
	var radius := 85.0+r.f()*38.0
	var centre := end+u*(radius+25)
	for k in 72:
		var a := TAU*k/72
		var point := centre+radius*(u*cos(a)+n*0.55*sin(a))
		for edge in [Vector2.ZERO, u*8, -u*8, n*8, -n*8]:
			if _h(point+edge)>City.WATER_Y-0.8: return
	var boat := MeshInstance3D.new()
	boat.mesh = ModelLib.asset(M % ("fishing_boat_red" if r.i(2) else "fishing_boat"))
	boat.material_override = ModelLib.asset_mat()
	L.root.add_child(boat)
	City.vis(boat,850)
	fishing.append([boat,centre,u,n,radius,r.f()*TAU])

# One short, softly falling two-note cry, reused at the closest visible flock.
func _gull_voice() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 16000
	var pcm := PackedByteArray()
	pcm.resize(32000)
	var phase := 0.0
	for i in 16000:
		var t := float(i)/16000
		var f := t/0.53 if t<0.55 else (t-0.55)/0.31
		phase += TAU*(670+340*sin(f*PI*0.93)+40*sin(22*t)-130*f)/16000
		var env := smoothstep(0,0.12,f)*(1.0-smoothstep(0.38,1.0,f))
		var note := sin(phase)+0.4*sin(2*phase)+0.15*sin(3*phase)
		pcm.encode_s16(2*i,int(10500*env*note))
	wav.data = pcm
	return wav

func _harbour_motion(t: float) -> void:
	var cam: Camera3D = L.root.get_viewport().get_camera_3d()
	if not cam: return
	var eye: Vector3 = L.root.to_local(cam.global_position)
	var nearest: MeshInstance3D
	var best := 104.0*104.0
	for flock: MeshInstance3D in flocks:
		var d := eye.distance_squared_to(flock.position)
		if d>500*500: continue
		flock.rotation.y = t*0.42+flock.position.x
		flock.rotation.z = 0.13*sin(t*0.65+flock.position.z)
		if d<best:
			best = d
			nearest = flock
	if nearest and t>next_call and night<0.8:
		if not call_player:
			call_player = AudioStreamPlayer3D.new()
			call_player.stream = _gull_voice()
			call_player.max_distance = 115
			call_player.unit_size = 24
			call_player.volume_db = -13
			L.root.add_child(call_player)
		call_player.position = nearest.position
		call_player.pitch_scale = 1.0+0.13*sin(t)
		call_player.play()
		next_call = t+14.0+6.0*sin(t*1.34)
	for route in fishing:
		var boat: MeshInstance3D = route[0]
		var centre: Vector2 = route[1]
		var u: Vector2 = route[2]
		var n: Vector2 = route[3]
		var radius: float = route[4]
		var a: float = route[5]+t*4.6/radius
		var q := centre+radius*(u*cos(a)+n*0.55*sin(a))
		var dir := n*0.55*cos(a)-u*sin(a)
		boat.position = _v(q,City.WATER_Y-0.15+0.1*sin(t*1.3+a))
		boat.rotation = Vector3(0.02*sin(t+a),atan2(dir.x,dir.y),0.038*sin(t*1.4+a))

func _lighthouse_is(p: Vector2, name: String) -> void:
	if name == "Bjargtangaviti" or name == "Langanesviti":
		# a square concrete tower, orange
		var y := _h(p)
		A.WALL.box(p.x - 2.2, y - 0.5, p.y - 2.2, p.x + 2.2, y + 9.0, p.y + 2.2, _c(0xe8862a))
		_cyl(Vector3(p.x, y + 9.0, p.y), 2.8, 0.3, _c(0x3a3d40), 12)
		A.WIN.box(p.x - 1.2, y + 9.3, p.y - 1.2, p.x + 1.2, y + 11.2, p.y + 1.2, Color(_c(0xfff0c0), 1.0))
		_dome(Vector3(p.x, y + 11.2, p.y), 1.6, _c(0xc8302a), 3, 12)
		col.add_box(p.x - 2.2, p.y - 2.2, p.x + 2.2, p.y + 2.2, y - 1, y + 12)
	else:
		_lighthouse(p, "white")

## The orange emergency huts of the highlands.
func _hut(p: Vector2, yaw: float) -> void:
	_shed(p, yaw, 4.2, 3.2, 2.3, _c(0xe8762a), _c(0xb02a22), 0.5)

# ---------------------------------------------------------------- Reykjavík
func _hallgrims(p: Vector2) -> void:
	# the front looks down Skólavörðustígur to the old town (the harbour's way)
	var rv: Array = L.D.towns[0]
	var to := Vector2(rv[1], rv[2]) - p
	var harbour_dir := Vector2(0, -1)
	var yaw := atan2(harbour_dir.x, harbour_dir.y)
	var y := _h(p) - 0.1
	_put("hallgrimskirkja", Vector3(p.x, y, p.y), yaw)
	_solid_box(p, yaw, 29.0, 49.0, y - 1, y + 30)
	col.add_circle(p.x + harbour_dir.x * 20.0, p.y + harbour_dir.y * 20.0, 6.0, y - 1, y + 76)
	# the square in front, Leifur Eiríksson on his plinth
	var sq := p + harbour_dir * 38.0
	var sy := _h(sq)
	A.P.box(sq.x - 12, sy - 0.5, sq.y - 9, sq.x + 12, sy + 0.08, sq.y + 9, City.finish(_c(0xb8b4ac), "stone"))
	A.WALL.box(sq.x - 1.4, sy, sq.y - 1.4, sq.x + 1.4, sy + 3.6, sq.y + 1.4, _c(0x8a8680))
	A.P.box(sq.x - 0.4, sy + 3.6, sq.y - 0.4, sq.x + 0.4, sy + 6.0, sq.y + 0.4, _c(0x3a4a44))
	col.add_box(sq.x - 1.4, sq.y - 1.4, sq.x + 1.4, sq.y + 1.4, sy - 1, sy + 6)
	var _unused := to

## Harpa: the concert hall on the harbour, a slanting block of glass cells that light up in
## colours at night.
func _harpa(p: Vector2) -> void:
	var y := maxf(_h(p), 1.4)
	var w := 46.0
	var d := 34.0
	var dark := _c(0x1e2a34)
	var frame := _c(0x9aa4aa)
	A.P.box(p.x - w * 0.5 - 6, y - 1.5, p.y - d * 0.5 - 6, p.x + w * 0.5 + 6, y + 0.1, p.y + d * 0.5 + 6, City.finish(_c(0x5a5a58), "stone"))
	# the faces: a grid of glass cells; the roof slopes down to the west
	var top0 := y + 30.0
	var top1 := y + 18.0
	var hues := [_c(0x2a7ab8), _c(0x3ab87a), _c(0xd8b83a), _c(0xd84a6a), _c(0x8a5ad8)]
	var cell := 3.0
	for side in 4:
		var a: Vector2
		var b: Vector2
		var out: Vector2
		match side:
			0: a = p + Vector2(-w, -d) * 0.5; b = p + Vector2(w, -d) * 0.5; out = Vector2(0, -1)
			1: a = p + Vector2(w, -d) * 0.5; b = p + Vector2(w, d) * 0.5; out = Vector2(1, 0)
			2: a = p + Vector2(w, d) * 0.5; b = p + Vector2(-w, d) * 0.5; out = Vector2(0, 1)
			_: a = p + Vector2(-w, d) * 0.5; b = p + Vector2(-w, -d) * 0.5; out = Vector2(-1, 0)
		var ln := a.distance_to(b)
		var nc := int(ln / cell)
		for i in nc:
			var q0 := a.lerp(b, float(i) / nc)
			var q1 := a.lerp(b, float(i + 1) / nc)
			var t0 := lerpf(top1, top0, (q0.x - (p.x - w * 0.5)) / w)
			var t1 := lerpf(top1, top0, (q1.x - (p.x - w * 0.5)) / w)
			var nr := int((minf(t0, t1) - y) / cell)
			for j in nr:
				var ya := y + j * cell
				var yb := ya + cell
				var hs := absi(hash(Vector3i(side, i, j)))
				var lit := 0.5 if hs % 3 != 0 else 0.0     # (0.5: a coloured bulb, lit_window.gdshader)
				var hue: Color = hues[(i / 3 + j / 2 + side) % hues.size()]
				var glass := Color(dark.lerp(hue, 0.12), 0.0)
				A.WIN.face([_v(q0 + out * 0.05, ya), _v(q1 + out * 0.05, ya), _v(q1 + out * 0.05, yb - 0.15), _v(q0 + out * 0.05, yb - 0.15)], Vector3(out.x, 0, out.y), Color(dark.lerp(hue, 0.14), lit) if lit > 0.0 else glass)
			A.WALL.face([_v(q0, y), _v(q1, y), _v(q1, t1), _v(q0, t0)], Vector3(out.x, 0, out.y), dark)
			A.P.box(q0.x - 0.12, y, q0.y - 0.12, q0.x + 0.12, t0, q0.y + 0.12, frame)
	A.WALL.face([_v(p + Vector2(-w, -d) * 0.5, top1), _v(p + Vector2(w, -d) * 0.5, top0), _v(p + Vector2(w, d) * 0.5, top0), _v(p + Vector2(-w, d) * 0.5, top1)], Vector3(-0.3, 1, 0), dark.lightened(0.15))
	col.add_box(p.x - w * 0.5, p.y - d * 0.5, p.x + w * 0.5, p.y + d * 0.5, y - 1, top0)

func _sunvoyager(p: Vector2) -> void:
	var y := maxf(_h(p), 1.2)
	A.P.box(p.x - 5.0, y - 1.0, p.y - 6.0, p.x + 5.0, y + 0.3, p.y + 6.0, City.finish(_c(0x9a968e), "stone"))
	_put("sun_voyager", Vector3(p.x, y + 0.3, p.y), 0.6)
	col.add_box(p.x - 3.2, p.y - 4.5, p.x + 3.2, p.y + 4.5, y - 1, y + 4)

## Perlan: the glass dome on the six hot-water tanks, on its hill.
func _perlan(p: Vector2) -> void:
	var y := _h(p)
	var tank := _c(0xb8bcbe)
	for k in 6:
		var a := TAU * k / 6.0
		var q := p + Vector2(cos(a), sin(a)) * 12.0
		_cyl(Vector3(q.x, y - 0.5, q.y), 5.2, 12.0, tank, 16)
		col.add_circle(q.x, q.y, 5.2, y - 1, y + 12)
	_cyl(Vector3(p.x, y + 11.5, p.y), 15.0, 1.0, _c(0x6a6e70), 24)
	_dome(Vector3(p.x, y + 12.5, p.y), 13.0, _c(0x5a7a8a), 6, 24, A.WIN)
	for k in 12:
		var a := TAU * k / 12.0
		Props.bar(A.P, Vector3(p.x + cos(a) * 13.0, y + 12.5, p.y + sin(a) * 13.0), Vector3(p.x, y + 25.5, p.y), 0.15, _c(0xd8dcdc))

# ---------------------------------------------------------------- the hot springs
static var _puff: GradientTexture2D
static func puff() -> GradientTexture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		_puff = GradientTexture2D.new()
		_puff.gradient = g
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.width = 64
		_puff.height = 64
	return _puff

func _steam(pos: Vector3, amount: int, size: float, rise: float, vis := 900.0) -> void:
	var s := CPUParticles3D.new()
	s.position = pos
	s.amount = amount
	s.lifetime = 4.0
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	s.emission_sphere_radius = size * 0.5
	s.direction = Vector3(0, 1, 0)
	s.spread = 15.0
	s.initial_velocity_min = rise * 0.18
	s.initial_velocity_max = rise * 0.3
	s.gravity = Vector3(0.4, 0.05, 0.2)
	s.scale_amount_min = size
	s.scale_amount_max = size * 2.5
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4)); curve.add_point(Vector2(1, 1.6))
	s.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.35))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	s.color_ramp = grad
	var qm := QuadMesh.new()
	var mm := StandardMaterial3D.new()
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	mm.albedo_color = Color(0.95, 0.96, 0.98, 1.0)
	mm.albedo_texture = puff()
	qm.material = mm
	s.mesh = qm
	City.vis(s, vis)
	L.root.add_child(s)

func _pool(c: Vector2, r: float, colr: Color) -> void:
	var y := _h(c) + 0.06
	var B := A.DEC
	for k in 12:
		var a0 := TAU * k / 12.0
		var a1 := TAU * (k + 1) / 12.0
		B.face([Vector3(c.x, y, c.y), Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r), Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r)], Vector3.UP, colr)

## Geysir's field: the great Geysir's pool (asleep, steaming), Strokkur going off every few
## minutes (here every 20 s or so), smaller pools of blue water, steam everywhere.
func _geysir(p: Vector2) -> void:
	var y := _h(p)
	_put("geyser_rim", Vector3(p.x, y + 0.05, p.y), 0.0)
	_pool(p, 3.4, _c(0x3ab0c8))
	_steam(Vector3(p.x, y + 0.5, p.y), 10, 3.0, 8.0)
	var sp := p + Vector2(38.0, 22.0)
	var sy := _h(sp)
	_put("geyser_rim", Vector3(sp.x, sy + 0.05, sp.y), 1.3, 0.7)
	_pool(sp, 2.2, _c(0x2a98c0))
	_steam(Vector3(sp.x, sy + 0.5, sp.y), 8, 2.0, 6.0)
	# Strokkur's column: a tapering cylinder of white water, its height animated
	var cm := CylinderMesh.new()
	cm.top_radius = 2.2
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 14
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.95, 0.97, 1.0, 0.72)
	mat.roughness = 0.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = Vector3(sp.x, sy, sp.y)
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	L.root.add_child(mi)
	City.vis(mi, 2500.0)
	geysers.append([mi, 22.0, 3.0, 24.0, sy])
	# the smaller pools and vents round about
	for k in 8:
		var q := p + Vector2(cos(k * 2.4) * (18.0 + k * 6.0), sin(k * 2.4) * (14.0 + k * 5.0))
		_pool(q, 0.8 + _r(q.x, q.y) * 1.4, _c(0x5ac0c8) if k % 3 else _c(0xc8a86a))
		if k % 2 == 0: _steam(Vector3(q.x, _h(q) + 0.3, q.y), 5, 1.4, 4.0)
	# the path round it: little posts and a rope
	for k in 30:
		var a := TAU * k / 30.0
		var q := p + Vector2(cos(a) * 60.0, sin(a) * 44.0)
		var qy := _h(q)
		A.P.box(q.x - 0.05, qy, q.y - 0.05, q.x + 0.05, qy + 0.7, q.y + 0.05, _c(0x6a5a48))

func _hverir(p: Vector2) -> void:
	# mud pots, steaming vents, sulphur-yellow mounds
	for k in 10:
		var q := p + Vector2(cos(k * 1.9) * (6.0 + k * 4.0), sin(k * 1.9) * (5.0 + k * 3.5))
		var qy := _h(q)
		if k % 3 == 0:
			_cone(Vector3(q.x, qy - 0.2, q.y), 1.6, 1.5, _c(0xc8a050), 10)
			_steam(Vector3(q.x, qy + 1.3, q.y), 12, 1.6, 10.0)
		else:
			_pool(q, 1.2 + _r(q.x, q.y) * 1.2, _c(0x6a6260))
			if k % 2 == 0: _steam(Vector3(q.x, qy + 0.3, q.y), 5, 1.2, 4.0)

func _landmannalaugar(p: Vector2) -> void:
	_shed(p + Vector2(20, 12), 0.3, 16.0, 7.0, 3.0, _c(0xe8e4d8), _c(0x3a5a3a), 0.5)
	_pool(p + Vector2(-10, 6), 6.0, _c(0x5aa8b0))
	_steam(Vector3(p.x - 10, _h(p + Vector2(-10, 6)) + 0.3, p.y + 6), 8, 2.5, 4.0)

func _greenhouses(p: Vector2, yaw: float) -> void:
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	for k in 6:
		var c := p + n * (k - 2.5) * 9.0
		var y := _h(c)
		var hl := 14.0
		var a := c - u * hl
		var b := c + u * hl
		var glass := Color(_c(0xd8e8d8), 0.0)
		var lit := Color(_c(0xffb860), 0.9)
		# walls and a pitched glass roof; lit orange all night (the grow lamps)
		for e: float in [-1.0, 1.0]:
			var ea := a + n * 3.6 * e
			var eb := b + n * 3.6 * e
			A.WIN.face([_v(ea, y), _v(eb, y), _v(eb, y + 2.6), _v(ea, y + 2.6)], Vector3(n.x * e, 0, n.y * e), lit if k % 2 == 0 else glass)
			A.WIN.face([_v(ea, y + 2.6), _v(eb, y + 2.6), _v(b, y + 4.2), _v(a, y + 4.2)], Vector3(n.x * e, 1, n.y * e), lit if k % 2 == 0 else glass)
		for e: float in [-1.0, 1.0]:
			var g := c + u * hl * e
			A.WIN.face([_v(g - n * 3.6, y), _v(g + n * 3.6, y), _v(g + n * 3.6, y + 2.6), _v(g - n * 3.6, y + 2.6)], Vector3(u.x * e, 0, u.y * e), glass)
		var f := [c, u, n, hl * 2.0, 7.2]
		Fyrisstad._solid(col, f, y - 1, y + 4.2)
		var s := -hl
		while s <= hl:
			var q := c + u * s
			Props.bar(A.P, _v(q - n * 3.6, y), _v(q - n * 3.6, y + 2.6), 0.05, _c(0xe8e8e8))
			Props.bar(A.P, _v(q + n * 3.6, y), _v(q + n * 3.6, y + 2.6), 0.05, _c(0xe8e8e8))
			s += 3.5
	var gl := OmniLight3D.new()
	gl.position = Vector3(p.x, _h(p) + 8.0, p.y)
	gl.light_color = Color(1.0, 0.7, 0.4)
	gl.omni_range = 60.0
	gl.light_energy = 0.0
	gl.shadow_enabled = false
	L.root.add_child(gl)
	green_lights.append(gl)

func _powerplant(p: Vector2, yaw: float) -> void:
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	var y := _shed(p, yaw, 40.0, 18.0, 9.0, _c(0xd8dcdc), _c(0x6a7a8a), 0.0)
	_shed(p + n * 20.0, yaw, 24.0, 12.0, 7.0, _c(0xc8cccc), _c(0x6a7a8a), 0.0)
	# cooling towers' plumes and the pipes running off over the lava
	for k in 4:
		var q := p - n * 16.0 + u * (k - 1.5) * 9.0
		_cyl(Vector3(q.x, y - 0.3, q.y), 3.0, 6.0, _c(0xb8bcbc), 12)
		col.add_circle(q.x, q.y, 3.0, y - 1, y + 6)
		_steam(Vector3(q.x, y + 6.0, q.y), 14, 4.0, 18.0, 3000.0)
	for side: float in [-1.0, 1.0]:
		var a := p + u * 22.0 * side
		var prev := a
		for k in 1 + 10:
			var q := a + u * side * k * 18.0 + n * sin(k * 0.8) * 6.0
			var qy := _h(q) + 1.0
			if k > 0: Props.bar(A.P, _v(prev, _h(prev) + 1.0), _v(q, qy), 0.45, _c(0xa8acac))
			A.P.box(q.x - 0.15, _h(q) - 0.2, q.y - 0.15, q.x + 0.15, qy - 0.4, q.y + 0.15, _c(0x6a6a68))
			prev = q

## Glaumbær: the turf farmhouse's row of gables (the model, three times), a small church beside.
func _glaumbaer(p: Vector2, yaw: float) -> void:
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	for k in 3:
		var q := p + u * (k - 1) * 8.0
		var qy := _h(q) - 0.1
		_put("turf_house", Vector3(q.x, qy, q.y), atan2(n.x, n.y) + PI * 0.5)
		_solid_box(q, atan2(n.x, n.y) + PI * 0.5, 13.0, 7.0, qy - 1, qy + 3.6)
	_church_is(p + n * 18.0, yaw)

func _thingvellir(p: Vector2, yaw: float) -> void:
	# Þingvallabær's five white gables, the little church, the flag on the Law Rock
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	for k in 5:
		var q := p + u * (k - 2) * 5.2
		_shed(q, yaw + PI * 0.5, 9.0, 4.8, 3.0, _c(0xf2f0ea), _c(0x3a4048), 0.9)
	_church_is(p - n * 22.0, yaw)
	var fp := p + n * 30.0
	var fy := _h(fp)
	A.P.box(fp.x - 0.07, fy - 0.3, fp.y - 0.07, fp.x + 0.07, fy + 9.0, fp.y + 0.07, _c(0xf2f2ee))
	var blue := _c(0x02529c)
	var red := _c(0xdc1e35)
	var white := _c(0xf4f4f0)
	var fx := fp.x + 0.08
	A.P.box(fx, fy + 7.8, fp.y - 0.012, fx + 1.75, fy + 8.95, fp.y + 0.012, blue)
	A.P.box(fx + 0.47, fy + 7.8, fp.y - 0.02, fx + 0.82, fy + 8.95, fp.y + 0.02, white)
	A.P.box(fx, fy + 8.2, fp.y - 0.02, fx + 1.75, fy + 8.55, fp.y + 0.02, white)
	A.P.box(fx + 0.55, fy + 7.8, fp.y - 0.025, fx + 0.74, fy + 8.95, fp.y + 0.025, red)
	A.P.box(fx, fy + 8.29, fp.y - 0.025, fx + 1.75, fy + 8.46, fp.y + 0.025, red)
	col.add_circle(fp.x, fp.y, 0.12, fy - 1, fy + 9)

# ---------------------------------------------------------------- the coast
func _reynisfjara(p: Vector2) -> void:
	# basalt columns stacked along the foot of Reynisfjall, the stacks out in the surf
	for k in 9:
		var q := p + Vector2(-30.0 + k * 5.0, -8.0 - absf(k - 4.0) * 1.5)
		var qy := _h(q)
		_put("basalt_columns", Vector3(q.x, qy - 0.3, q.y), PI + (k % 3) * 0.2, 1.2 + (k % 3) * 0.3)
		col.add_circle(q.x, q.y, 2.6, qy - 1, qy + 3)
	var rock := _c(0x2a2a2c)
	for k in 3:
		var q := p + Vector2(10.0 + k * 14.0, 48.0 + k * 8.0)
		var h := 26.0 - k * 6.0
		var r := 3.5 - k * 0.6
		var by := City.WATER_Y - 3.0
		for s in 4:
			var rr := r * (1.0 - s * 0.18)
			_cyl(Vector3(q.x + s * 0.3, by + h * s / 4.0, q.y), rr, h / 4.0 + 0.2, rock, 6)
		_cone(Vector3(q.x + 1.2, by + h, q.y), r * 0.5, 4.0, rock, 6)
		col.add_circle(q.x, q.y, r, by, by + h)
	_puffins(p + Vector2(-60, -20), 70.0, 40)

func _hvitserkur(p: Vector2) -> void:
	var rock := _c(0x3a3634)
	var y := City.WATER_Y - 2.0
	var q := p + Vector2(0, -30)
	while L.sd(q.x, q.y) > -6.0 and q.y > p.y - 160.0: q.y -= 4.0
	_obox(A.WALL, Vector3(q.x, y, q.y), 0.3, 6.0, 2.0, 9.0, rock)
	_obox(A.WALL, Vector3(q.x + 4.5, y, q.y - 1.0), 0.5, 2.0, 1.6, 13.5, rock)
	_obox(A.WALL, Vector3(q.x - 5.5, y, q.y + 0.6), 0.2, 1.4, 1.4, 7.0, rock)
	A.WALL.box(q.x - 1.0, y + 9.0, q.y - 1.9, q.x + 1.0, y + 11.0, q.y + 1.9, _c(0xe8e4dc))
	col.add_circle(q.x, q.y, 6.0, y, y + 13)

const ICEBERG_R := [1.7, 4.0]     # (the two iceberg models' half-widths, about)
func _jokulsarlon(p: Vector2) -> void:
	# icebergs adrift in the lagoon, smaller pieces stranded on the black beach
	var n := 0
	for k in 160:
		var q := p + Vector2((_r(p.x, p.y, k) - 0.5) * 180.0, (_r(p.x, p.y, k + 300) - 0.5) * 70.0)
		var lk: Dictionary = L.lake_at(q.x, q.y)
		var wet: bool = L.sd(q.x, q.y) < -3.0 and L.terrain(q.x, q.y) < City.WATER_Y - 1.0
		if not wet and lk.is_empty(): continue
		# (none jammed under the Ring Road's bridge over the outlet)
		var by_road := false
		for e in 8:
			var w := q + Vector2.from_angle(TAU * e / 8.0) * 16.0
			if L.bridge_y(w.x, w.y) > -90.0 or L.mask_at(w.x, w.y) & NorwayLand.M_ROAD: by_road = true
		if by_road: continue
		var big := _r(q.x, q.y, 7) < 0.35
		var sc := 0.5 + _r(q.x, q.y, 11) * 0.8
		_put("iceberg_1" if big else "iceberg_0", Vector3(q.x, City.WATER_Y - 0.4, q.y), _r(q.x, q.y, 9) * TAU, sc)
		# (solid: the amphibious boat bumps into them rather than through)
		col.add_circle(q.x, q.y, (ICEBERG_R[1] if big else ICEBERG_R[0]) * sc * 0.8, City.WATER_Y - 4.0, City.WATER_Y + 2.5)
		n += 1
		if n > 24: break      # (room to steer the amphibious boat between them)
	for k in 60:
		var a := _r(p.x, p.y, k + 600) * TAU
		var q := p + Vector2(cos(a), sin(a)) * (60.0 + _r(p.x, p.y, k + 700) * 140.0)
		var s: float = L.sd(q.x, q.y)
		if s < 0.5 or s > 12.0 or L.kind_at(q.x, q.y) != IcelandLand.I_BLACK: continue
		_put("iceberg_0", Vector3(q.x, _h(q) - 0.3, q.y), _r(q.x, q.y, 13) * TAU, 0.25 + _r(q.x, q.y, 14) * 0.3)

## Puffins: on the grassy tops of the sea cliffs within r of p, as near the edge as they dare.
func _puffins(p: Vector2, r: float, count: int) -> void:
	var n := 0
	for k in count * 6:
		var a := _r(p.x, p.y, k) * TAU
		var q := p + Vector2(cos(a), sin(a)) * r * sqrt(_r(p.x, p.y, k + 999))
		var s: float = L.sd(q.x, q.y)
		if s < 1.0 or s > 14.0: continue
		var y := _h(q)
		if y < 3.0: continue
		_put("puffin", Vector3(q.x, y, q.y), _r(q.x, q.y, 2) * TAU, 1.6)
		n += 1
		if n >= count: break

# ---------------------------------------------------------------- the eruption
## Fagradalsfjall: the crater's lava pool, a fountain of molten rock, rivers of lava running off
## through the new black field, a plume of gas, an orange glow at night.
func _eruption(p: Vector2) -> void:
	var y := _h(p)
	var B := GeoBuilder.new()
	# the lava pool in the crater
	var cy := y + 0.6
	for k in 16:
		var a0 := TAU * k / 16.0
		var a1 := TAU * (k + 1) / 16.0
		B.face([Vector3(p.x, cy, p.y), Vector3(p.x + cos(a1) * 6.5, cy, p.y + sin(a1) * 6.5), Vector3(p.x + cos(a0) * 6.5, cy, p.y + sin(a0) * 6.5)], Vector3.UP, Color.WHITE)
	# the lava rivers: downhill from the rim, step by step to the lowest ground near
	for dirk in 4:
		var a := TAU * dirk / 4.0 + 0.5
		var q := p + Vector2(cos(a), sin(a)) * 10.0
		var prev := q
		var w := 2.2
		for step in 60:
			var best := q
			var bh := _h(q)
			for t in 7:
				var aa := a + (t - 3) * 0.35
				var c := q + Vector2(cos(aa), sin(aa)) * 4.0
				var ch := _h(c)
				if ch < bh:
					bh = ch; best = c
			if best == q: break
			a = (best - q).angle()
			var d := (best - q).normalized()
			var nn := Vector2(-d.y, d.x)
			var ww := w * (0.8 + 0.4 * sin(step * 0.7))
			B.face([_v(q - nn * ww, _h(q) + 0.12), _v(best - nn * ww, bh + 0.12), _v(best + nn * ww, bh + 0.12), _v(q + nn * ww, _h(q) + 0.12)], Vector3.UP, Color.WHITE)
			prev = q
			q = best
			w = maxf(0.8, w * 0.985)
			if L.sd(q.x, q.y) < 2.0: break
		var _unused := prev
	var mi := MeshInstance3D.new()
	mi.mesh = B.to_mesh()
	mi.material_override = lava_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	L.root.add_child(mi)
	City.vis(mi, 6000.0)
	# the fountain: glowing drops thrown up and falling back
	fountain = CPUParticles3D.new()
	fountain.position = Vector3(p.x, cy, p.y)
	fountain.amount = 140
	fountain.lifetime = 2.2
	fountain.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fountain.emission_sphere_radius = 2.0
	fountain.direction = Vector3(0, 1, 0)
	fountain.spread = 16.0
	fountain.initial_velocity_min = 14.0
	fountain.initial_velocity_max = 26.0
	fountain.gravity = Vector3(0, -9.8, 0)
	fountain.scale_amount_min = 1.4
	fountain.scale_amount_max = 3.2
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.9, 0.4, 1.0))
	grad.set_color(1, Color(0.6, 0.1, 0.0, 0.6))
	fountain.color_ramp = grad
	var qm := QuadMesh.new()
	var fm := StandardMaterial3D.new()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = puff()
	qm.material = fm
	fountain.mesh = qm
	City.vis(fountain, 4000.0)
	L.root.add_child(fountain)
	# the plume: grey-blue gas drifting off with the wind
	var pl := CPUParticles3D.new()
	pl.position = Vector3(p.x, cy + 6.0, p.y)
	pl.amount = 40
	pl.lifetime = 14.0
	pl.direction = Vector3(0.3, 1, 0.1)
	pl.spread = 12.0
	pl.initial_velocity_min = 3.0
	pl.initial_velocity_max = 5.0
	pl.gravity = Vector3(1.2, 0.3, 0.4)
	pl.scale_amount_min = 8.0
	pl.scale_amount_max = 16.0
	var g2 := Gradient.new()
	g2.set_color(0, Color(0.55, 0.52, 0.5, 0.55))
	g2.set_color(1, Color(0.7, 0.72, 0.76, 0.0))
	pl.color_ramp = g2
	var qm2 := QuadMesh.new()
	var pm := StandardMaterial3D.new()
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = puff()
	qm2.material = pm
	pl.mesh = qm2
	City.vis(pl, 6000.0)
	L.root.add_child(pl)
	lava_light = OmniLight3D.new()
	lava_light.position = Vector3(p.x, cy + 8.0, p.y)
	lava_light.light_color = Color(1.0, 0.45, 0.15)
	lava_light.omni_range = 140.0
	lava_light.light_energy = 1.5
	lava_light.shadow_enabled = false
	L.root.add_child(lava_light)

# ---------------------------------------------------------------- Gullfoss and the rivers
func _gullfoss(p: Vector2) -> void:
	# a viewing path along the gorge's edge, a rail of posts
	for k in 20:
		var q := p + Vector2(-26.0 + k * 1.2, 18.0 + sin(k * 0.3) * 2.0)
		var qy := _h(q)
		A.P.box(q.x - 0.05, qy, q.y - 0.05, q.x + 0.05, qy + 1.0, q.y + 0.05, _c(0x6a5a48))

## The rivers: a ribbon of water along each from its source to the sea, broken where it falls;
## at the falls a sheet of white water down the drop and spray at the foot.
func _rivers() -> void:
	L.fall_mat = ShaderMaterial.new()
	L.fall_mat.shader = load("res://shaders/waterfall.gdshader")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fs := SurfaceTool.new()
	fs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nf := 0
	for r in L.rivers:
		var pts: PackedVector2Array = r.pts
		var lv: PackedFloat32Array = r.lvl
		var ww: PackedFloat32Array = r.w
		var falls := {}
		for f in r.falls: falls[int(f[0])] = float(f[1])
		var nrm := []
		for k in pts.size():
			var d := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
			nrm.append(Vector2(-d.y, d.x))
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var na: Vector2 = nrm[k]
			var nb: Vector2 = nrm[k + 1]
			var wa := ww[k]
			var wb := ww[k + 1]
			if falls.has(k + 1):
				# the fall: from this point's level down to the next's, at b
				var top := lv[k] - 0.2
				var bot := lv[k + 1] - 0.2
				var n := 8
				for s in n:
					var y0 := lerpf(top, bot, float(s) / n)
					var y1 := lerpf(top, bot, float(s + 1) / n)
					var o0 := (b - a).normalized() * (0.6 + s * 0.15)
					var o1 := (b - a).normalized() * (0.6 + (s + 1) * 0.15)
					var l0 := _v(a - na * wa + o0, y0)
					var r0 := _v(a + na * wa + o0, y0)
					var l1 := _v(a - na * wa + o1, y1)
					var r1 := _v(a + na * wa + o1, y1)
					fs.set_uv(Vector2(0, float(s) / n)); fs.add_vertex(l0)
					fs.set_uv(Vector2(1, float(s) / n)); fs.add_vertex(r0)
					fs.set_uv(Vector2(1, float(s + 1) / n)); fs.add_vertex(r1)
					fs.set_uv(Vector2(0, float(s) / n)); fs.add_vertex(l0)
					fs.set_uv(Vector2(1, float(s + 1) / n)); fs.add_vertex(r1)
					fs.set_uv(Vector2(0, float(s + 1) / n)); fs.add_vertex(l1)
				_steam(Vector3(b.x, bot + 1.0, b.y), 30, wa * 0.9, 6.0, 1500.0)
				# the pool at the foot, from the fall to the next point
				var y := bot
				st.set_normal(Vector3.UP)
				st.add_vertex(_v(a - na * wa, y)); st.add_vertex(_v(b - nb * wb, y)); st.add_vertex(_v(b + nb * wb, y))
				st.add_vertex(_v(a - na * wa, y)); st.add_vertex(_v(b + nb * wb, y)); st.add_vertex(_v(a + na * wa, y))
				nf += 1
				continue
			var ya := lv[k] - 0.2
			var yb := lv[k + 1] - 0.2
			st.set_normal(Vector3.UP)
			st.add_vertex(_v(a - na * wa, ya)); st.add_vertex(_v(b - nb * wb, yb)); st.add_vertex(_v(b + nb * wb, yb))
			st.add_vertex(_v(a - na * wa, ya)); st.add_vertex(_v(b + nb * wb, yb)); st.add_vertex(_v(a + na * wa, ya))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = L.water_mat
	mi.name = "is_rivers"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	L.root.add_child(mi)
	var fm := MeshInstance3D.new()
	fm.mesh = fs.commit()
	fm.material_override = L.fall_mat
	fm.name = "is_falls"
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	L.root.add_child(fm)
	print("  iceland: %d rivers, %d falls" % [L.rivers.size(), nf])

# ---------------------------------------------------------------- the airport
func _airport(p: Vector2, yaw: float) -> void:
	if L.runway.is_empty(): return
	var c: Vector2 = L.runway[0]
	var u: Vector2 = L.runway[1]
	var hl: float = L.runway[2]
	var hw: float = L.runway[3]
	var y: float = L.runway[4] + 0.06
	var n := Vector2(-u.y, u.x)
	var asphalt := _c(0x4a4a4c)
	A.P.face([_v(c - u * hl - n * hw, y), _v(c + u * hl - n * hw, y), _v(c + u * hl + n * hw, y), _v(c - u * hl + n * hw, y)], Vector3.UP, asphalt)
	# the centre line, the threshold bars, the numbers' blocks
	var s := -hl + 40.0
	while s < hl - 40.0:
		var q := c + u * s
		A.P.face([_v(q - n * 0.4, y + 0.02), _v(q + u * 12.0 - n * 0.4, y + 0.02), _v(q + u * 12.0 + n * 0.4, y + 0.02), _v(q + n * 0.4, y + 0.02)], Vector3.UP, _c(0xf0f0ec))
		s += 24.0
	for e: float in [-1.0, 1.0]:
		var q := c + u * (hl - 12.0) * e
		for k in 8:
			var o := n * (-hw + 3.0 + k * (2.0 * hw - 6.0) / 7.0)
			A.P.face([_v(q + o - n * 0.8 - u * 8.0, y + 0.02), _v(q + o - n * 0.8 + u * 8.0, y + 0.02), _v(q + o + n * 0.8 + u * 8.0, y + 0.02), _v(q + o + n * 0.8 - u * 8.0, y + 0.02)], Vector3.UP, _c(0xf0f0ec))
	# the apron and the terminal: a long low glass building, the control tower
	var tp := c + n * 80.0
	A.P.face([_v(tp - u * 120.0 - n * 30.0, y), _v(tp + u * 120.0 - n * 30.0, y), _v(tp + u * 120.0 + n * 6.0, y), _v(tp - u * 120.0 + n * 6.0, y)], Vector3.UP, _c(0x6a6a6a))
	var ty := _shed(tp + n * 26.0, atan2(u.y, u.x), 110.0, 36.0, 12.0, _c(0xd8dcdc), _c(0x8a9096), 0.0)
	_windows_on(tp + n * 7.9 - u * 52.0, tp + n * 7.9 + u * 52.0, -n, ty + 2.0, 26, 3.2, 7.0, _c(0xb8bcbc), 0.7)
	var ct := tp + u * 80.0 + n * 20.0
	_cyl(Vector3(ct.x, ty - 0.5, ct.y), 3.0, 26.0, _c(0xe0e0dc), 12)
	_cyl(Vector3(ct.x, ty + 25.5, ct.y), 6.0, 5.0, _c(0x2a3a48), 12, A.WIN)
	_cyl(Vector3(ct.x, ty + 30.5, ct.y), 6.3, 0.6, _c(0xe0e0dc), 12)
	col.add_circle(ct.x, ct.y, 3.0, ty - 1, ty + 31)
	# the beacon and windsock
	var ws := c + u * (hl - 60.0) + n * (hw + 20.0)
	var wy := _h(ws)
	A.P.box(ws.x - 0.08, wy, ws.y - 0.08, ws.x + 0.08, wy + 6.0, ws.y + 0.08, _c(0xe8e8e8))
	_obox(A.P, Vector3(ws.x + 1.2, wy + 5.4, ws.y), 0.0, 1.2, 0.3, 0.6, _c(0xe8762a))
	var _unused := yaw

# ======================================================================= the scatter
## Things strewn over the land: moss-grown lava boulders on the old flows, bare ones on the new
## and in the desert, lupines in their purple patches, sheep up on the heaths, horses about the
## farms, the whales in Skjálfandi bay, puffins on Heimaey.
func _dry_patch(p: Vector2) -> bool:
	if L.mask_at(p.x,p.y) & (NorwayLand.M_ROAD | NorwayLand.M_CLEAR): return false
	return L.sd(p.x,p.y)>2 and _h(p)>0.2 and L.lake_at(p.x,p.y).is_empty() and is_nan(L.river_at(p.x,p.y,2))

func _scatter() -> void:
	var step := 12.0
	var z: float = L.Z0 + 6.0
	while z < L.Z1:
		var x: float = L.X0 + 6.0
		while x < L.X1:
			var r := _r(x, z, 1)
			x += step
			var px := x - step + (_r(x, z, 2) - 0.5) * step
			var pz := z + (_r(x, z, 3) - 0.5) * step
			var k: int = L.kind_at(px, pz)
			if k == IcelandLand.I_SEA or k == IcelandLand.I_CITY or k == IcelandLand.I_TOWN or k == IcelandLand.I_ICE: continue
			if L.mask_at(px, pz) & (NorwayLand.M_ROAD | NorwayLand.M_CLEAR): continue
			if L.sd(px, pz) < 2.0 or not L.lake_at(px, pz).is_empty() or not is_nan(L.river_at(px, pz, 3.0)): continue
			var y: float = L.terrain(px, pz)
			if y < 0.2: continue
			# Small satellite rocks on the sheltered side of scattered desert outcrops.
			if k in [IcelandLand.I_DESERT,IcelandLand.I_SANDUR] and r < 0.004:
				for j in 2:
					var q := Vector2(px,pz)+Vector2(2.4+j*1.6,4*_r(px,pz,21+j)-2)
					if _dry_patch(q): _put("lava_bare",_v(q,_h(q)-0.1),j+px,0.36+0.26*j)
			match k:
				IcelandLand.I_MOSS:
					if r < 0.55:
						var v := int(_r(px, pz, 4) * 3.0)
						_put("lava_moss_%d" % v, Vector3(px, y - 0.15, pz), _r(px, pz, 5) * TAU, 0.7 + _r(px, pz, 6) * 0.9)
				IcelandLand.I_LAVA:
					if r < 0.5: _put("lava_bare", Vector3(px, y - 0.15, pz), _r(px, pz, 5) * TAU, 0.8 + _r(px, pz, 6) * 1.2)
				IcelandLand.I_DESERT, IcelandLand.I_SANDUR:
					if r < 0.035: _put("lava_bare", Vector3(px, y - 0.2, pz), _r(px, pz, 5) * TAU, 0.6 + _r(px, pz, 6) * 1.4)
				IcelandLand.I_HEATH, IcelandLand.I_PAST:
					# sheep in little groups
					if r < 0.006:
						for s in 3 + int(_r(px, pz, 7) * 6.0):
							var q := Vector2(px + (_r(px, pz, 10 + s) - 0.5) * 18.0, pz + (_r(px, pz, 30 + s) - 0.5) * 18.0)
							if not _dry_patch(q): continue
							_put("sheep_black" if s == 4 else "sheep_white", Vector3(q.x, L.terrain(q.x, q.y), q.y), _r(q.x, q.y, 8) * TAU)
			# lupines: their own finer grid within the patch
			if k == IcelandLand.I_LUPINE:
				for s in 5:
					var q := Vector2(px + (_r(px, pz, 50 + s) - 0.5) * step, pz + (_r(px, pz, 70 + s) - 0.5) * step)
					if L.kind_at(q.x, q.y) != IcelandLand.I_LUPINE or not _dry_patch(q): continue
					_put("lupines", Vector3(q.x, L.terrain(q.x, q.y) - 0.05, q.y), _r(q.x, q.y, 9) * TAU, 0.8 + _r(q.x, q.y, 12) * 0.6)
		z += step
	# (the whales in Skjálfandi are IcelandRides', is_rides.gd: they surface, blow and dive)
	for t in L.D.towns:
		if t[0] != "Húsavík": continue
		_puffins(Vector2(t[1], t[2]) + Vector2(80, -60), 120.0, 20)
	for t in L.D.towns:
		if t[0] == "Heimaey": _puffins(Vector2(t[1], t[2]), 110.0, 60)

# ======================================================================= the northern lights
func _aurora() -> void:
	aurora_mat = ShaderMaterial.new()
	aurora_mat.shader = load("res://shaders/aurora.gdshader")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# three curtains across the north of the island, wavy, 300..560 m up
	for c in 3:
		var z0: float = L.Z0 + 300.0 + c * 520.0
		var n := 64
		var prev_lo := Vector3.ZERO
		var prev_hi := Vector3.ZERO
		for k in n + 1:
			var t := float(k) / n
			var x: float = lerpf(L.X0 - 400.0, L.X1 + 400.0, t)
			var zz := z0 + sin(t * 9.0 + c * 1.7) * 180.0 + sin(t * 23.0 + c) * 50.0
			var lo := Vector3(x, 300.0 + c * 30.0, zz)
			var hi := Vector3(x + 30.0, 560.0 + c * 40.0, zz - 60.0)
			if k > 0:
				var u0 := float(k - 1) / n
				st.set_uv(Vector2(u0, 0)); st.add_vertex(prev_lo)
				st.set_uv(Vector2(t, 0)); st.add_vertex(lo)
				st.set_uv(Vector2(t, 1)); st.add_vertex(hi)
				st.set_uv(Vector2(u0, 0)); st.add_vertex(prev_lo)
				st.set_uv(Vector2(t, 1)); st.add_vertex(hi)
				st.set_uv(Vector2(u0, 1)); st.add_vertex(prev_hi)
			prev_lo = lo
			prev_hi = hi
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = aurora_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "is_aurora"
	mi.extra_cull_margin = 2000.0
	L.root.add_child(mi)

# ======================================================================= night, motion
func set_night(emis: float) -> void:
	super(emis)
	if aurora_mat: aurora_mat.set_shader_parameter("night", smoothstep(0.35, 0.9, emis))
	if L.fall_mat: L.fall_mat.set_shader_parameter("light", 1.0 - emis * 0.7)
	if lava_light: lava_light.light_energy = 1.0 + emis * 5.0
	for g in green_lights: g.light_energy = emis * 2.0

func animate(dt: float, t: float) -> void:
	super(dt, t)
	_harbour_motion(t)
	if aurora_mat: aurora_mat.set_shader_parameter("t", t)
	if L.fall_mat: L.fall_mat.set_shader_parameter("t", t)
	if lava_mat: lava_mat.emission_energy_multiplier = 2.0 + 0.5 * sin(t * 1.3) + 0.3 * sin(t * 3.1)
	for g in geysers:
		var mi: MeshInstance3D = g[0]
		var ph := fposmod(t + float(g[2]), float(g[1]))
		var hmax: float = g[3]
		var h := 0.0
		if ph < 0.8: h = hmax * smoothstep(0.0, 0.8, ph)
		elif ph < 2.2: h = hmax * (1.0 - 0.15 * (ph - 0.8))
		elif ph < 4.5: h = hmax * 0.8 * (1.0 - smoothstep(2.2, 4.5, ph))
		mi.visible = h > 0.3
		if mi.visible:
			mi.scale = Vector3(1.0 + h * 0.02, h, 1.0 + h * 0.02)
			mi.position.y = float(g[4]) + h * 0.5
	for w in whales:
		var mi: MeshInstance3D = w[0]
		var c: Vector2 = w[1]
		var a := t * 0.05 + float(w[3])
		var p := c + Vector2(cos(a), sin(a)) * float(w[2])
		var s := sin(t * 0.4 + float(w[3]))
		mi.position = Vector3(p.x, City.WATER_Y - 2.6 + maxf(s, 0.0) * 2.3, p.y)
		mi.rotation = Vector3(-s * 0.18, a + PI, 0.0)

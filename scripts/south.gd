class_name SouthLand
extends NorwayLand
## Southern Sweden, south of the city, and Gotland out in the sea to the south-east.
##  - Småland: a neck of land straight out of the city's south edge (the E4 leaves 7th Ave), then
##    rolling forest with lakes, red cottages by the water, stone walls, the village of Ekeby with
##    its church, shop, fuel station and glassworks.
##  - Skåne: flat open farmland in a patchwork of yellow rapeseed, wheat and pasture; white
##    half-timbered farms with thatched roofs, willow rows along the roads, windmills, wind turbines,
##    a brick castle, the coastal town of Österby with a harbour, beach huts and dunes.
##  - Gotland: a limestone island. Visby on its west cliff inside the ring wall, the cathedral with its
##    black towers, a church ruin, sheep, stone walls, windmills, a grass airstrip, and raukar (sea
##    stacks) on Fårö off the northern tip.
## Built with Norway's terrain, road and building code (this class only changes the shape of the land
## and what stands on it).

const GOT_C := Vector2(2250, 2150)
const GOT_AX := Vector2(0.35, -0.937)     # Gotland's long axis, towards the north-north-east
const GOT_L := 650.0
const GOT_W := 255.0

var n_field := FastNoiseLite.new()
var spinners: Array = []       # [node, axis, speed]: windmill sails and turbine rotors
var red_lights: Array = []
var ekeby := Vector2(70, 1000)
var visby := Vector2(2060, 2080)
var osterby := Vector2(330, 2990)
var town: Fyrisstad              # Fyrisstad, built from its plan (fyrisstad.gd)
var racetrack_place := []
var airport_place := []            # Småland Airport's place entry (airport.gd)
var rod_spot := Vector3.INF      # where the fishing rod waits, on Österby's pier        # Skåneringen's place entry (racetrack.gd), added after the signs

func _grid() -> void:
	X0 = -1660.0
	X1 = 2800.0
	Z0 = 330.0
	Z1 = 3300.0
	NXC = 446
	NZC = 297
	MNX = 2230
	MNZ = 1485

func _features() -> void:
	town = Fyrisstad.new(self)
	n_field.seed = 606; n_field.frequency = 0.01
	_lake("Åsnen", Vector2(-150, 1150), 110, 68, false)
	_lake("Möckeln", Vector2(420, 1620), 115, 70, false)
	_lake("Bolmen", Vector2(-960, 1800), 170, 95, false)
	_lake("Rusken", Vector2(-480, 1960), 80, 48, false)
	_lake("Vombsjön", Vector2(-320, 2520), 135, 58, false)
	# Rusken becomes Fyrisstad's Ekoln, with the plan's shore
	town.add_lake(lakes)

# ---------- queries ----------
func contains(x: float, z: float) -> bool:
	if x <= X0 or x >= X1 or z <= City.ZMAX or z >= Z1: return false
	if x < City.XMIN and z < 1400.0 and not (x > Fyrisstad.CUT.x and z > Fyrisstad.CUT.y): return false        # Norway
	if City.arch and City.arch.contains(x, z): return false
	return true

func winter_at(_x: float, _z: float) -> float: return 0.0
func _snowline(_z: float) -> float: return 9999.0

func grip(x: float, z: float) -> float:
	var m := mask_at(x, z)
	if m & M_ROAD: return 0.9
	return 0.52 if m & Racetrack.M_GRAVEL else 0.62

## Skåneringen's site is levelled before the roads are carved (so the road to it meets it flat).
func _carve_roads() -> void:
	Racetrack.level(self)
	Airport.level(self)
	Jaktbod.level(self)
	Stuga.level(self)
	super()

func on_gotland(x: float, z: float) -> bool:
	return x > 1750.0

func _got_q(x: float, z: float) -> float:
	var d := Vector2(x, z) - GOT_C
	var u := d.dot(GOT_AX)
	var v := d.dot(GOT_AX.orthogonal())
	var ang := atan2(v / GOT_W, u / GOT_L)
	var wob := 1.0 + 0.07 * sin(3.0 * ang + 0.8) + 0.05 * sin(7.0 * ang + 2.1) + 0.06 * n_c.get_noise_2d(x * 1.5, z * 1.5)
	return sqrt(pow(u / GOT_L, 2) + pow(v / GOT_W, 2)) / wob

## How far inland from the sea: the shared mainland, plus Gotland and Fårö.
func _inland(x: float, z: float) -> float:
	var g := (1.0 - _got_q(x, z)) * GOT_W
	var faro_c := GOT_C + GOT_AX * 730.0
	var faro := 150.0 + n_c.get_noise_2d(x, z) * 21.0 - Vector2(x, z).distance_to(faro_c)
	return maxf(World.land(x, z), maxf(g, faro))

## The esker's line; from (-668, 1708) on it is Fyrisstad's Uppsalaåsen, lower, ending under the castle.
const ESKER := [Vector2(-1260, 1470), Vector2(-1130, 1555), Vector2(-1030, 1650), Vector2(-900, 1690), Vector2(-770, 1700),
	Vector2(-668, 1708), Vector2(-632, 1662), Vector2(-614, 1600), Vector2(-603, 1532)]

## Lagaåsen: a long sinuous gravel ridge left by the ice, a dozen metres high through the forest.
func _esker(x: float, z: float) -> float:
	if x < -1320 or x > -580 or z < 1410 or z > 1800: return 0.0
	var p := Vector2(x, z)
	var h := 0.0
	for k in ESKER.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, ESKER[k], ESKER[k + 1])
		var town_part := k >= 5
		var amp := 7.5 if town_part else 13.0
		var wid := 28.0 if town_part else 20.0
		# the old ridge runs down to the town's height where they meet
		if k == 4: amp = lerpf(13.0, 7.5, clampf((ESKER[4].x - q.x) / (ESKER[4].x - ESKER[5].x), 0.0, 1.0))
		h = maxf(h, amp * exp(-pow(p.distance_to(q) / wid, 2.0)))
	return h

func _natural(x: float, z: float) -> float:
	if not on_gotland(x, z):
		var h := World.height(x, z)
		if town: h = town.ground(x, z, h)
		h += _esker(x, z)
		if town: h = town.level(x, z, h, _esker)
		return h
	# a flat limestone table, cut off in a cliff on the west side (where Visby sits)
	var inl := _inland(x, z)
	var hills := n_d.get_noise_2d(x, z) * 0.5 + 0.5
	var h := 9.0 + 13.0 * hills + 1.5 * n_t.get_noise_2d(x * 3.0, z * 3.0)
	var v := (Vector2(x, z) - GOT_C).dot(GOT_AX.orthogonal())   # positive = west
	var sea_w := lerpf(70.0, 9.0, smoothstep(-60.0, 200.0, v))
	return lerpf(-14.0, h, smoothstep(-18.0, sea_w, inl))

func _road_ground(x: float, z: float) -> float:
	return town.road_ground(x, z, terrain(x, z)) if town else terrain(x, z)

## How far inside the airport's fence (negative outside).
func _air_d(x: float, z: float) -> float:
	var l := Airport.local(x, z)
	return minf(minf(Airport.HL + 30.0 - absf(l.x), l.y + 45.0), 300.0 - l.y)

func _keep_ground(x: float, z: float) -> bool:
	return town != null and town.keep_ground(x, z)

func _lake_area() -> String: return "Sverige"

func _corners_ok(p: Vector2, hx: float, hz: float, max_rise: float, hmin: float, hmax: float) -> bool:
	# Fyrisstad is built from its plan: nothing else goes up inside it
	if town and town.inside(p.x, p.y, maxf(hx, hz) + 12.0): return false
	return super(p, hx, hz, max_rise, hmin, hmax)

func _terrain_color(x: float, z: float, h: float, sl: float) -> Color:
	var m := mask_at(x, z)
	var c: Color
	if on_gotland(x, z):
		# thin turf over limestone, alvar heath, pale rock where it's bare
		var nn := n_d.get_noise_2d(x * 3.0, z * 3.0)
		c = City.col(0x8a9a5a).lerp(City.col(0x9a9a7a), 0.5 + 0.5 * nn)
		c = c.lerp(City.col(0xc8c4b4), smoothstep(0.3, 0.8, sl) + smoothstep(0.35, 0.6, n_field.get_noise_2d(x * 0.5, z * 0.5)) * 0.4)
		c = c.lerp(City.col(0x7a7670), smoothstep(0.6, 1.1, sl))
		if h < 1.4: c = c.lerp(City.col(0xb8b4a8).lerp(City.col(0x8a8270), clampf(-h / 3.0, 0, 1)), smoothstep(1.4, 0.1, h))
	elif Airport.ready and Airport.inside(x, z, 40.0):
		# the airfield's mown grass
		var ag := City.col(0x6f9a44).lerp(City.col(0x7da64c), 0.5 + 0.5 * n_d.get_noise_2d(x * 2.0, z * 2.0))
		return ag.lerp(World.color(x, z, h, sl), smoothstep(0.0, 40.0, -_air_d(x, z)))
	elif Racetrack.ready and Racetrack.inside(x, z, 40.0):
		# mown grass round the circuit, in broad stripes; the gravel a pale sandy brown
		if m & Racetrack.M_GRAVEL: return City.col(0xb49c78)
		var stripe := 0.06 if int(floor((x - Racetrack.C.x) / 12.0)) % 2 == 0 else 0.0
		c = City.col(0x5f8f3a).lightened(stripe)
		return c.lerp(World.color(x, z, h, sl), smoothstep(0.0, 40.0, maxf(absf(x - Racetrack.C.x) - 345.0, absf(z - Racetrack.C.y) - 200.0)))
	else:
		c = World.color(x, z, h, sl)
		if town:
			var tc = town.ground_color(x, z, h)
			if tc != null: return tc
	if m & M_CLEAR and not (m & M_ROAD) and h > 1.4 and sl < 0.4: c = c.lerp(City.col(0x6a9a3e), 0.3)
	return c

## The farmland of Skåne gets its silage bales: rows of white-wrapped "tractor eggs" at the edges of
## the fields, from a hash of the spot (nothing else moves).
func _details() -> void:
	var F := GeoBuilder.new()
	var G := GeoBuilder.new()
	_furnish(F, G)
	Props.commit(F, root, G)
	_direction_signs()
	if not racetrack_place.is_empty(): places.append(racetrack_place)
	if not airport_place.is_empty(): places.append(airport_place)
	var B := GeoBuilder.new()
	_countryside(B)
	_midsummer(B)
	print("  %s: %d clumps of wild flowers on the verges" % [root.name, Meadow.verges(self)])
	var n := 1
	var z := 1800.0
	while z < Z0 + NZC * CS - 20.0:
		var x := X0 + 20.0
		while x < X0 + NXC * CS - 20.0:
			var hs := absi(hash(Vector2i(int(x), int(z))))
			var q := Vector2(x + float(hs % 60) - 30.0, z + float((hs / 60) % 60) - 30.0)
			if hs % 5 < 2 and contains(q.x, q.y) and World.farm(q.x, q.y) > 0.8 and not (town and town.inside(q.x, q.y)):
				var a := q
				var b := q + Vector2.from_angle(float(hs % 4) * PI / 2) * 10.0
				var clear := true
				for t in 5:
					var p := a.lerp(b, t / 4.0)
					if mask_at(p.x, p.y) & (M_ROAD | M_CLEAR) or terrain(p.x, p.y) < 1.0 or not lake_at(p.x, p.y).is_empty(): clear = false
				if clear:
					Props.bales(B, a, b, Callable(self, "terrain"), hs)
					n += 1
			x += 140.0
		z += 140.0
	if n == 0: return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/city.gdshader")
	mat.set_shader_parameter("grime_mode", 2)
	var mi := MeshInstance3D.new()
	mi.mesh = B.to_mesh()
	mi.material_override = mat
	root.add_child(mi)

## Is the ground at q open, dry, fairly flat and free (no road, lake, town or anything built)?
func _open_at(q: Vector2, rad: float, max_rise := 1.2) -> bool:
	if not contains(q.x, q.y) or (town and town.inside(q.x, q.y, rad + 10.0)): return false
	var gy := terrain(q.x, q.y)
	if gy < 1.5: return false
	for k in 9:
		var o := q if k == 0 else q + Vector2.from_angle(TAU * k / 8.0) * rad
		if mask_at(o.x, o.y) & (M_ROAD | M_CLEAR) or not lake_at(o.x, o.y).is_empty(): return false
		if absf(terrain(o.x, o.y) - gy) > max_rise: return false
	if rad <= 4.0: return not col.hits(q.x, q.y, gy + 1.0, rad + 1.0)
	# a big space: look all over it (the collision grid only looks a cell around)
	var st := 3.0
	var i := -rad
	while i <= rad:
		var j := -rad
		while j <= rad:
			if i * i + j * j <= rad * rad and col.hits(q.x + i, q.y + j, terrain(q.x + i, q.y + j) + 1.0, st * 0.75): return false
			j += st
		i += st
	return true

## The farmland of Småland and Skåne: lone red barns out in the fields, hay drying on hässjor in
## Småland, and big glacial boulders (flyttblock) left lying in the pastures and at the forest edge.
func _countryside(B: GeoBuilder) -> void:
	var nb := 0
	var nh := 0
	var nk := 0
	var z := 380.0
	while z < Z0 + NZC * CS - 30.0:
		var x := X0 + 30.0
		while x < X0 + NXC * CS - 30.0:
			var hs := absi(hash(Vector3i(int(x), int(z), 515)))
			var q := Vector2(x + float(hs % 70) - 35.0, z + float((hs / 70) % 70) - 35.0)
			var farm := World.farm(q.x, q.y)
			var smaland := q.y < 2000.0
			if on_gotland(q.x, q.y):
				pass
			elif hs % 9 == 0 and farm > 0.7 and _open_at(q, 9.0, 1.4):
				var yaw := float((hs / 9) % 4) * PI / 2 + float((hs / 37) % 20 - 10) * 0.01
				var gy := terrain(q.x, q.y)
				var fp := Props.barn(B, Vector3(q.x, gy, q.y), yaw, hs)
				col.add_box(fp.position.x, fp.position.y, fp.end.x, fp.end.y, gy - 1.0, gy + 6.0)
				nb += 1
			elif smaland and hs % 9 == 4 and World.forest(q.x, q.y) < 0.5:
				var d := Vector2.from_angle(float((hs / 9) % 628) / 100.0)
				if _open_at(q, 3.0, 1.0) and _open_at(q + d * 7.0, 3.0, 1.0) and _open_at(q - d * 7.0, 3.0, 1.0):
					var a := q - d * 8.0
					var b := q + d * 8.0
					Props.hassja(B, Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Callable(self, "terrain"))
					col.add_box(minf(a.x, b.x) - 0.6, minf(a.y, b.y) - 0.6, maxf(a.x, b.x) + 0.6, maxf(a.y, b.y) + 0.6, terrain(q.x, q.y) - 1.0, terrain(q.x, q.y) + 1.9)
					nh += 1
			# boulders: a few to a cell, in Småland especially
			for j in (2 if smaland else 1):
				var hb := absi(hash(Vector3i(int(x), int(z), 900 + j)))
				if hb % 3 != 0: continue
				var bq := Vector2(x + float(hb % 120) - 60.0, z + float((hb / 120) % 120) - 60.0)
				var br := 0.7 + float((hb / 14400) % 100) / 100.0 * (1.8 if smaland else 1.0)
				if not _open_at(bq, br + 0.5, 1.5): continue
				var by := terrain(bq.x, bq.y) - br * 0.25
				Props.boulder(B, Vector3(bq.x, by, bq.y), br, hb)
				col.add_circle(bq.x, bq.y, br * 1.1, by, by + br * 1.3)
				nk += 1
			x += 120.0
		z += 120.0
	print("  south: %d barns, %d hässjor, %d boulders" % [nb, nh, nk])

## Midsummer in Ekeby: a midsommarstång on a meadow beside the village with a ring of people
## dancing round it, the long table laid for the midsummer lunch, and the meadow full of flowers.
var midsummer_c := Vector2.INF

## Find the midsummer meadow before the forest is planted, and keep the trees off it.
func _find_midsummer() -> void:
	for ring in range(1, 14):
		for k in 12:
			var q := ekeby + Vector2.from_angle(TAU * k / 12.0 + ring * 0.4) * (40.0 + ring * 12.0)
			if _open_at(q, 16.0, 1.6):
				midsummer_c = q
				_stamp(q.x, q.y, 26.0, M_CLEAR)
				return
	print("  no meadow for midsummer near Ekeby")

func _midsummer(B: GeoBuilder) -> void:
	if midsummer_c == Vector2.INF: return
	var c := midsummer_c
	var gy := terrain(c.x, c.y)
	Props.maypole(B, Vector3(c.x, gy - 0.2, c.y), 0.3)
	col.add_circle(c.x, c.y, 0.4, gy, gy + 8.0)
	Props.RINGS.append([Vector3(c.x, gy, c.y), 4.5])
	var dir := Vector3(cos(0.3), 0, -sin(0.3))
	var tp := Vector3(c.x, 0, c.y) + Vector3(sin(0.3), 0, cos(0.3)) * 11.0
	tp.y = terrain(tp.x, tp.z)
	Props.long_table(B, tp, dir, 8.4)
	for e in 9:
		var q := tp + dir * (e - 4) * 0.95
		col.add_circle(q.x, q.z, 1.1, tp.y, tp.y + 0.8)
	Meadow.meadow(self, c, 22.0, 7.0)
	places.append(["Midsommarängen", c.x, c.y, 25.0, "Ekeby"])
	print("  midsummer pole at (%d, %d)" % [c.x, c.y])

func forest_cover(x: float, z: float, h: float, sl: float) -> float:
	if h < 1.8 or (town and town.inside(x, z)): return 0.0
	if mask_at(x, z) & (M_CLEAR | M_ROAD): return 0.0
	if not lake_at(x, z).is_empty(): return 0.0
	if on_gotland(x, z): return 0.15 * smoothstep(-0.5, 0.2, n_f.get_noise_2d(x, z))
	if 1.0 - World.farm(x, z) > 0.5:
		return clampf((0.12 + 0.88 * World.forest(x, z)) * (1.0 - World.alpine(x, z) * 0.3) * 1.15, 0.0, 1.0)
	return 0.7 * smoothstep(0.35, 0.55, n_f.get_noise_2d(x, z))

func map_color(x: float, z: float) -> Variant:
	if not contains(x, z): return null
	var h := terrain(x, z)
	if not lake_at(x, z).is_empty(): return Color("2f6688")
	if h < -0.4: return null
	if town:
		var tc = town.map_color(x, z)
		if tc != null: return tc
	if mask_at(x, z) & M_ROAD: return Color("4a4d52")
	if mask_at(x, z) & Racetrack.M_GRAVEL: return Color("c2ab84")
	if Racetrack.ready and Racetrack.inside(x, z): return Color("6a9a40")
	if Airport.ready and Airport.inside(x, z): return Color("7aa04c")
	if on_gotland(x, z):
		if h < 1.4: return Color("c8c4b4")
		return Color("9aa070").lerp(Color("b8b49a"), smoothstep(0.35, 0.6, n_field.get_noise_2d(x * 0.5, z * 0.5)) * 0.6)
	return World.map_color(x, z, h)

func place_name(x: float, z: float) -> Array:
	var best := []
	var bd := INF
	for p in places:
		var d := Vector2(x - p[1], z - p[2]).length()
		if d < p[3] and d < bd:
			bd = d
			best = [p[0], p[4]]
	if not best.is_empty(): return best
	if on_gotland(x, z): return ["Gotland", "Sverige"]
	if town and town.inside(x, z, -150.0): return ["Fyrisstad", "Småland"]
	if z < 1900: return ["Småland", "Sverige"]
	return ["Skåne", "Sverige"]

func _flag_here(x: float, z: float, y: float) -> void:
	A._flag(x, z, y)

func _welcome() -> void:
	_sign(Vector2(City.ave_x(City.SOUTH_AVE) + 9.0, City.ZMAX + 30.0), "E4  SMÅLAND · SKÅNE", Color("1d6a3a"), 0.0)

# ---------- roads ----------
func _layout_roads() -> void:
	var ax := City.ave_x(City.SOUTH_AVE)
	_road("E4", [Vector3(ax, City.CURB - 0.12, City.ZMAX + 0.5), Vector3(ax, NAN, 380), Vector3(60, NAN, 560), Vector3(20, NAN, 760), Vector3(40, NAN, 920),
		Vector3(70, NAN, 1000), Vector3(60, NAN, 1150), Vector3(20, NAN, 1350), Vector3(40, NAN, 1560), Vector3(100, NAN, 1780), Vector3(120, NAN, 2000),
		Vector3(160, NAN, 2250), Vector3(200, NAN, 2500), Vector3(260, NAN, 2750), Vector3(320, NAN, 2950), Vector3(330, NAN, 2985)], 3.6, "main")
	_road("Riksväg 23", [Vector3(40, NAN, 1560), Vector3(-200, NAN, 1625), Vector3(-480, NAN, 1690), Vector3(-690, NAN, 1720), Vector3(-760, NAN, 1745), Vector3(-900, NAN, 1760)], 3.0, "main")
	_road("Väg 9", [Vector3(120, NAN, 2000), Vector3(-300, NAN, 2150), Vector3(-700, NAN, 2250), Vector3(-1100, NAN, 2420), Vector3(-1340, NAN, 2610), Vector3(-1370, NAN, 2630)], 3.4, "main")
	_road("Österlenvägen", [Vector3(330, NAN, 2985), Vector3(600, NAN, 2975), Vector3(850, NAN, 2930), Vector3(1100, NAN, 2830), Vector3(1220, NAN, 2790), Vector3(1250, NAN, 2785)], 3.2, "main")
	# Ekeby's streets: Kyrkvägen and Skolgatan off the E4
	_road("Kyrkvägen", [Vector3(52, NAN, 962), Vector3(300, NAN, 962)], 2.8, "street")
	_road("Skolgatan", [Vector3(64, NAN, 1048), Vector3(300, NAN, 1048)], 2.8, "street")
	# Österby: Storgatan west from the square where the E4 ends
	# Carry the square's west road all the way to the E4/Österlen junction.
	_road("Storgatan", [Vector3(330, NAN, 2985), Vector3(317, NAN, 2992), Vector3(205, NAN, 2992)], 3.0, "street")
	var vg := visby + Vector2(30, 10)
	_road("Väg 148", [Vector3(vg.x, NAN, vg.y), Vector3(2150, NAN, 2050), Vector3(2250, NAN, 1950), Vector3(2340, NAN, 1810), Vector3(2410, NAN, 1650), Vector3(2440, NAN, 1560)], 3.0, "main")
	_road("Flygfältsvägen", [Vector3(2150, NAN, 2050), Vector3(2185, NAN, 2250), Vector3(2195, NAN, 2380)], 2.8, "track")
	if town: town.add_roads()
	# Flygplatsvägen: east off the E4 to the airport's terminal
	_road("Flygplatsvägen", Airport.road_ctrl(), 3.2, "main")
	# the gravel road out to Skåneringen, east off the E4
	_road("Ringvägen", [Vector3(164, NAN, 2270), Vector3(300, NAN, 2250), Vector3(450, NAN, 2200), Vector3(580, NAN, 2152), Vector3(688, NAN, 2136)], 3.0, "track")

# ---------- places ----------
func _settlement_pads() -> void:
	# Ekeby
	# the church on the corner of Kyrkvägen and the E4, the shop on the corner of Skolgatan,
	# the glassworks at the end of the village; then houses on even plots along the streets
	_try("church", Vector2(118, 932), 18, 22, 10, true, 6)
	_try("shop", Vector2(96, 1074), 14, 16, 9, true, 3)
	_try("glass", Vector2(345, 1005), 25, 14, 26, false, 4)
	for st in ["Kyrkvägen", "Skolgatan"]:
		_plots(st, 30.0, 236.0, 24.0, 9.0, 0, "villa", Vector2(8.0, 11.0))
	_plots("E4", 0.0, 1e9, 26.0, 9.5, 0, "villa", Vector2(8.0, 11.0), {}, Rect2(-40, 880, 160, 280))
	# cottages by the lakes
	for l in [lakes[0], lakes[2]]:
		for k in 5:
			var a := R.next() * TAU
			var q: Vector2 = l.c + Vector2(cos(a) * l.rx, sin(a) * l.rz) * 1.28
			_try("lakecottage", q, 25, 7.0, 5.5, absf(cos(a)) < 0.6, 3.0, {"lake": l.name})
	# Skåne farms along the roads
	for fc in [Vector2(-100, 2140), Vector2(-560, 2280), Vector2(-950, 2330), Vector2(230, 2380), Vector2(110, 2620), Vector2(700, 2720), Vector2(-200, 2700)]:
		if _try("skanelanga", fc, 90, 26, 22, R.next() < 0.5, 4) and R.next() < 0.6:
			_try("prop", spots[-1][1], 45, 5, 5, true, 1, {"model": "farm/Silo.fbx", "h": 10.0})
	_try("castle", Vector2(760, 2830), 50, 40, 30, true, 8)
	for wp in [Vector2(-420, 2400), Vector2(520, 2560)]:
		_try("windmill", wp, 40, 6, 6, true, 4)
	for k in 6:
		_try("turbine", Vector2(-750 + k * 140, 2880 + (k % 2) * 60), 30, 6, 6, true, 12)
	# Österby
	# Österby: terraced houses shoulder to shoulder along Storgatan and Österlenvägen
	_plots("Storgatan", 10.0, 120.0, 12.5, 9.0, 0, "townhouse", Vector2(10.0, 11.5))
	_plots("Österlenvägen", 14.0, 250.0, 12.5, 9.0, 0, "townhouse", Vector2(10.0, 11.5))
	_plots("E4", 0.0, 1e9, 14.0, 9.0, 0, "townhouse", Vector2(10.0, 11.5), {}, Rect2(250, 2830, 120, 140))
	_try("church_sk", osterby + Vector2(-80, -70), 40, 24, 10, true, 5)
	# Gotland
	_try("cathedral", visby + Vector2(60, 10), 30, 36, 14, false, 4, {}, 4.0, 400.0)
	_try("ruin", visby + Vector2(90, 70), 30, 22, 10, true, 3, {}, 4.0, 400.0)
	for k in 22:
		_try("visbyhouse", visby + Vector2(70, 20), 110, 8.0 + R.next() * 3.0, 6.0, R.next() < 0.5, 1.5, {}, 4.0, 400.0)
	for wp in [Vector2(2300, 2350), Vector2(2380, 1900)]:
		_try("windmill", wp, 60, 6, 6, true, 4, {"post": true})
	if _try("airstrip", Vector2(2195, 2560), 40, 360, 30, false, 6, {}, 1.5, 400.0, 30.0):
		var ap: Vector2 = spots[-1][1]
		var ay := terrain(ap.x, ap.y)
		for k in range(-180, 181, 15):
			_level(ap + Vector2(0, k), 22.0, ay)

func _places() -> void:
	A.height_fn = Callable(self, "terrain")
	_build_smaland()
	Jaktbod.build(self)
	Stuga.build(self)
	Jakttorn.towers.clear()
	Jakttorn.build(self, Rect2(-1300, 420, 1550, 1150), 7, 7311, "Småland")
	_build_skane()
	Racetrack.build(self)
	Airport.build(self)
	Jakttorn.build(self, Rect2(-1350, 2080, 2550, 800), 5, 7312, "Skåne")
	_build_gotland()
	A.height_fn = Callable()

func _spots_in(r: Rect2) -> Array:
	var out := []
	for s in spots:
		if r.has_point(s[1]): out.append(s)
	return out

func _cottage_colors() -> Array:
	var walls := [0x8b2a1f, 0x8b2a1f, 0x8b2a1f, 0xe8c860, 0xf2f0ea, 0x6a8aa0]
	var roofs := [0x2b2d30, 0x8e3a28, 0x8e3a28]
	return [City.col(walls[int(R.next() * walls.size())]), City.col(roofs[int(R.next() * roofs.size())])]

## A fuel station by the road: canopy, two pump islands (G refuels), a small shop.
func _fuel_station(fp: Vector2, name: String, accent: int) -> void:
	var fy := terrain(fp.x, fp.y)
	var white := City.col(0xf2f2f0)
	var red := City.col(accent)
	A.P.box(fp.x - 9, fy - 0.3, fp.y - 4, fp.x + 9, fy + 0.08, fp.y + 4, City.col(0x5a5d61))
	for px in [-4.0, 4.0]:
		A.P.box(fp.x + px - 0.5, fy, fp.y - 0.3, fp.x + px + 0.5, fy + 1.7, fp.y + 0.3, white)
		A.P.box(fp.x + px - 0.52, fy + 1.2, fp.y - 0.32, fp.x + px + 0.52, fy + 1.5, fp.y + 0.32, red)
		col.add_box(fp.x + px - 0.5, fp.y - 0.3, fp.x + px + 0.5, fp.y + 0.3, fy - 1, fy + 1.8)
		pumps.append(Vector2(fp.x + px, fp.y - 1.6))
		pumps.append(Vector2(fp.x + px, fp.y + 1.6))
	for cx in [-7.5, 7.5]:
		A.P.box(fp.x + cx - 0.2, fy, fp.y - 0.2, fp.x + cx + 0.2, fy + 4.6, fp.y + 0.2, white)
		col.add_circle(fp.x + cx, fp.y, 0.3, fy - 1, fy + 5)
	A.P.box(fp.x - 9, fy + 4.6, fp.y - 4.5, fp.x + 9, fy + 5.3, fp.y + 4.5, white)
	A.P.box(fp.x - 9.05, fy + 4.75, fp.y - 4.55, fp.x + 9.05, fy + 5.15, fp.y + 4.55, red)
	var shop := fp + Vector2(0, 11)
	var sy := terrain(shop.x, shop.y)
	A.WALL.box(shop.x - 8, sy - 1, shop.y - 4, shop.x + 8, sy + 3.6, shop.y + 4, white)
	A.WALL.box(shop.x - 8.1, sy + 3.6, shop.y - 4.1, shop.x + 8.1, sy + 4.0, shop.y + 4.1, red)
	A.WIN.box(shop.x - 6, sy + 0.4, shop.y - 4.06, shop.x + 3, sy + 2.8, shop.y - 4.0, Color(City.col(0xffe8b0), 1.0))
	col.add_box(shop.x - 8, shop.y - 4, shop.x + 8, shop.y + 4, sy - 1, sy + 4)
	Props.shop_front(A.P, Vector3(shop.x, sy, shop.y - 4.0), Vector3(-1, 0, 0), Vector3(0, 0, -1), hash(shop), "sweden", Callable(self, "terrain"))
	var lb := A._label(name, Vector3(shop.x, sy + 4.6, shop.y - 4.2), 0.9, Color.WHITE, PI, 6)
	lb.outline_modulate = Color(red, 1.0)
	_clear_rect(fp.x - 10, fp.y - 5, fp.x + 10, shop.y + 5)
	places.append([name, fp.x, fp.y, 20.0, "Bensin"])

func _road_side(name: String, x: float, off: float) -> Vector2:
	return Vector2(x, _road_z_at(name, x) + off)

func _road_x_at(name: String, z: float) -> float:
	for r in roads:
		if r.name != name: continue
		var pts: PackedVector2Array = r.pts
		var best := INF
		var bx := 0.0
		for p in pts:
			if absf(p.y - z) < best: best = absf(p.y - z); bx = p.x
		return bx
	return 0.0

## A yellow warning triangle (ÄLG: moose) on a post.
func _moose_sign(p: Vector2, yaw: float) -> void:
	var y := ground(p.x, p.y)
	A.P.box(p.x - 0.05, y, p.y - 0.05, p.x + 0.05, y + 2.0, p.y + 0.05, City.col(0x8a8f94))
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var r := Vector3(cos(yaw), 0, -sin(yaw))
	var c := Vector3(p.x, y + 2.4, p.y)
	for sd in [1.0, -1.0]:
		var o: Vector3 = f * 0.03 * sd
		A.P.face([c + o + Vector3(0, 0.62, 0), c + o + r * 0.7 - Vector3(0, 0.45, 0), c + o - r * 0.7 - Vector3(0, 0.45, 0)], f * sd, City.col(0xc8202a))
		var o2: Vector3 = f * 0.05 * sd
		A.P.face([c + o2 + Vector3(0, 0.44, 0), c + o2 + r * 0.52 - Vector3(0, 0.35, 0), c + o2 - r * 0.52 - Vector3(0, 0.35, 0)], f * sd, City.col(0xf2c818))
	var l := A._label("ÄLG", c + f * 0.07 - Vector3(0, 0.12, 0), 0.2, Color("1a1a1a"), yaw, 0)
	l.double_sided = true
	col.add_circle(p.x, p.y, 0.12, y - 1, y + 2.5)

## A cottage by a lake: red with white corners, a jetty out into the lake, a rowboat.
func _lake_cottage(s: Array) -> void:
	var p: Vector2 = s[1]
	var cols := _cottage_colors()
	A._cabin(p.x, p.y, s[2], s[3], s[4], City.col(0x8b2a1f), cols[1], 0.6)
	var l: Dictionary = {}
	for lk in lakes:
		if lk.name == s[6].get("lake", ""): l = lk
	if l.is_empty(): return
	var dir: Vector2 = (l.c - p).normalized()
	var q := p
	var k := 0
	while k < 80 and _lake_q(l, q.x, q.y) > 1.0:
		q += dir * 1.0
		k += 1
	var y: float = l.level + 0.6
	var end := q + dir * 9.0
	var a := q - dir * 1.0
	var hw := 0.9
	var x0 := minf(a.x, end.x) - (hw if absf(dir.y) > absf(dir.x) else 0.0)
	var x1 := maxf(a.x, end.x) + (hw if absf(dir.y) > absf(dir.x) else 0.0)
	var z0 := minf(a.y, end.y) - (hw if absf(dir.x) >= absf(dir.y) else 0.0)
	var z1 := maxf(a.y, end.y) + (hw if absf(dir.x) >= absf(dir.y) else 0.0)
	A.P.box(x0, y - 0.15, z0, x1, y, z1, City.col(0x8a6a4a))
	decks.append([x0, z0, x1, z1, y])
	var t := 0.0
	while t <= 9.0:
		var pp := q + dir * t
		A.P.box(pp.x - 0.08, l.level - 2.0, pp.y - 0.08, pp.x + 0.08, y, pp.y + 0.08, City.col(0x5a4a3a))
		t += 3.0
	var hull := Boat.hull_mesh(3.6, 1.3, 0.55, City.hexc(0x9a6a40), City.hexc(0x6a4a2c), City.hexc(0x8a6a4a))
	var mi := MeshInstance3D.new()
	mi.mesh = hull
	var bp := end - dir * 2.0 + dir.orthogonal() * 1.8
	mi.position = Vector3(bp.x, l.level + 0.05, bp.y)
	mi.rotation.y = atan2(dir.x, dir.y)
	A.cur.add_child(mi)
	A._flag(p.x + 4.0, p.y + 4.0, terrain(p.x + 4.0, p.y + 4.0))

## Glasbruket: a long brick hall with a tall chimney and the glow of the furnace in its doors.
func _glassworks(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.3
	var brick := City.finish(City.col(0x9a4a32), "brick")
	A.WALL.box(p.x - 13, y - 1.5, p.y - 7, p.x + 13, y + 7, p.y + 7, brick)
	A.WALL.gable(p.x - 13, p.y - 7, p.x + 13, p.y + 7, y + 7, 4.0, 0.4, City.col(0x3a3b3d), brick, true)
	A.WALL.box(p.x + 8, y, p.y - 2, p.x + 11, y + 22, p.y + 1, brick)
	A.WIN.box(p.x - 4, y, p.y + 7.0, p.x + 2, y + 4.2, p.y + 7.08, Color(City.col(0xff8a28), 1.0))
	for k in 5:
		A._window(Vector3(p.x - 11 + k * 5.0, y + 4.2, p.y - 7), Vector3(0, 0, -1), 1.4, 2.0, 1.0, City.col(0xe8dcc0))
	col.add_box(p.x - 13, p.y - 7, p.x + 13, p.y + 7, y - 1, y + 11)
	col.add_box(p.x + 8, p.y - 2, p.x + 11, p.y + 1, y, y + 22)
	A._label("GLASBRUKET", Vector3(p.x - 1, y + 5.6, p.y + 7.1), 1.1, Color("f2e8d0"), 0.0, 4)
	places.append(["Glasbruket", p.x, p.y, 30.0, "Ekeby"])

func _shop(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.3
	var wall := City.col(0xe8d8a8)
	A.WALL.box(p.x - 8, y - 1.5, p.y - 4.5, p.x + 8, y + 3.6, p.y + 4.5, wall)
	A.WALL.gable(p.x - 8, p.y - 4.5, p.x + 8, p.y + 4.5, y + 3.6, 2.6, 0.4, City.col(0x8e3a28), wall, true)
	A.WIN.box(p.x - 6, y + 0.5, p.y + 4.5, p.x + 2, y + 2.8, p.y + 4.56, Color(City.col(0xffe8b0), 1.0))
	A.P.box(p.x + 3, y, p.y + 4.52, p.x + 4.4, y + 2.2, p.y + 4.6, City.col(0x2a5a3a))
	A._label("LANTHANDEL", Vector3(p.x - 2, y + 3.0, p.y + 4.65), 0.8, Color("1a5a32"), 0.0, 5).outline_modulate = Color("f4f0e0")
	col.add_box(p.x - 8, p.y - 4.5, p.x + 8, p.y + 4.5, y - 1, y + 6)
	Props.shop_front(A.P, Vector3(p.x, y, p.y + 4.5), Vector3(1, 0, 0), Vector3(0, 0, 1), hash(p), "sweden", Callable(self, "terrain"))
	# the village recycling station round the side of the shop
	var rc := Vector3(p.x + 15.0, 0, p.y + 1.0)
	rc.y = terrain(rc.x, rc.z)
	if not col.hits(rc.x, rc.z, rc.y + 1.0, 2.0) and not mask_at(rc.x, rc.z) & M_ROAD:
		Props.recycling(A.P, rc, 0.0)
		col.add_box(rc.x - 5.8, rc.z - 1.0, rc.x + 5.8, rc.z + 1.0, rc.y, rc.y + 2.0)
	places.append(["Lanthandeln", p.x, p.y, 20.0, "Ekeby"])

## A low dry-stone wall (stenmur) between a and b.
## Can a walled enclosure with these corners stand here without crossing a road or the railway?
func _wall_clear(cs: Array) -> bool:
	for e in cs.size():
		var a: Vector2 = cs[e]
		var b: Vector2 = cs[(e + 1) % cs.size()]
		var n := maxi(1, int(a.distance_to(b) / 3.0))
		for k in n + 1:
			var q := a.lerp(b, float(k) / n)
			if mask_at(q.x, q.y) & (M_CLEAR | M_ROAD) or not contains(q.x, q.y): return false
	return true

func _stone_wall(a: Vector2, b: Vector2) -> void:
	var L := a.distance_to(b)
	var n := maxi(1, int(L / 1.6))
	var stone := City.col(0x8a8680)
	for k in n:
		var q := a.lerp(b, (k + 0.5) / n)
		var y := terrain(q.x, q.y)
		var r := 0.45 + R.next() * 0.25
		A.P.box(q.x - r, y - 0.2, q.y - r, q.x + r, y + 0.55 + R.next() * 0.3, q.y + r, stone.darkened(R.next() * 0.25))
	col.add_box(minf(a.x, b.x) - 0.5, minf(a.y, b.y) - 0.5, maxf(a.x, b.x) + 0.5, maxf(a.y, b.y) + 0.5, terrain(a.x, a.y) - 1, terrain(a.x, a.y) + 0.9)

func _build_smaland() -> void:
	if town:
		town.build(A, col)
		places.append_array(town.places)
	A._begin("Småland", Rect2(-1600, 340, 2100, 1700))
	for s in _spots_in(Rect2(-1600, 340, 2100, 1700)):
		var p: Vector2 = s[1]
		match s[0]:
			"cottage":
				var cols := _cottage_colors()
				A._cabin(p.x, p.y, s[2], s[3], s[4], cols[0], cols[1], 0.6)
				A._garden(p.x, p.y, s[2], s[3], s[4], "gards" if R.next() < 0.6 else "picket", s[5].x - (s[3] / 2 if s[4] else s[2] / 2) - 0.6, false)
				if R.next() < 0.5: A._flag(p.x + s[5].x - 1, p.y + s[5].y - 1, terrain(p.x + s[5].x - 1, p.y + s[5].y - 1))
			"villa":
				var vc := _cottage_colors()
				_plot_house(s, vc[0], vc[1], "gards" if R.next() < 0.55 else "picket")
			"church": _church_no(p, s[4])
			"shop": _shop(p)
			"glass": _glassworks(p)
			"lakecottage": _lake_cottage(s)
	var fz := 1200.0
	if town and town.inside(_road_x_at("E4", fz) + 14.0, fz, 30.0):
		# Fyrisstad's plan has forest here: the station moves down the E4 into Skåne, where there's room
		fz = 2300.0
		while fz < 2700.0:
			var fp := Vector2(_road_x_at("E4", fz) + 14.0, fz)
			var clear := true
			for sp in spots:
				if (sp[1] as Vector2).distance_to(fp) < 60.0: clear = false
			if clear and not (town and town.inside(fp.x, fp.y, 30.0)): break
			fz += 20.0
	_fuel_station(Vector2(_road_x_at("E4", fz) + 14.0, fz), "BENSIN · KAFFE", 0xd8202a)
	for st in ["Kyrkvägen", "Skolgatan"]: _street_lamps(st, 15.0, 240.0, 30.0, 1.0)
	_street_lamps("E4", _s_near("E4", Vector2(50, 880)), _s_near("E4", Vector2(55, 1160)), 34.0, 1.0)
	_town_sign("E4", _s_near("E4", Vector2(50, 860)), "Ekeby", 1.0)
	_town_sign("E4", _s_near("E4", Vector2(50, 1175)), "Ekeby", -1.0)
	# stone walls round a few pastures, moose signs on the E4
	for k in 10:
		var c := Vector2(-300 + R.next() * 650, 600 + R.next() * 1100)
		if absf(c.x - _road_x_at("E4", c.y)) < 25.0 or terrain(c.x, c.y) < 3.0 or not lake_at(c.x, c.y).is_empty(): continue
		if mask_at(c.x, c.y) & M_CLEAR: continue
		if town and town.inside(c.x, c.y, 60.0): continue
		var w := 30.0 + R.next() * 30.0
		var d := 20.0 + R.next() * 20.0
		var cs := [c + Vector2(-w, -d) / 2, c + Vector2(w, -d) / 2, c + Vector2(w, d) / 2, c + Vector2(-w, d) / 2]
		if not _wall_clear(cs): continue
		for e in 4:
			if e != 1 or R.next() < 0.5: _stone_wall(cs[e], cs[(e + 1) % 4])
	for z in [520.0, 1260.0, 1700.0]:
		_moose_sign(Vector2(_road_x_at("E4", z) + 6.5, z), 0.0)
	places.append(["Ekeby", ekeby.x, ekeby.y, 160.0, "Småland"])
	A._end()

# ---------- Skåne ----------
## Skånelänga: a white half-timbered farm in three wings round a yard, under thick straw thatch.
func _skanelanga(p: Vector2, turn: bool) -> void:
	var y := terrain(p.x, p.y) + 0.3
	var white := City.col(0xf2eee4)
	var timber := City.col(0x4a3a2c)
	var thatch := City.col(0x8a7a58)
	var wings := [[Vector2(0, -8), 26.0, 7.0, true], [Vector2(-10, 3), 7.0, 15.0, false], [Vector2(10, 3), 7.0, 15.0, false]]
	for wg in wings:
		var o: Vector2 = wg[0]
		if turn: o = Vector2(o.y, o.x)
		var c := p + o
		var along: bool = wg[3] != turn
		var hx: float = (wg[1] if wg[3] else wg[2]) / 2.0
		var hz: float = (wg[2] if wg[3] else wg[1]) / 2.0
		if turn:
			var t := hx
			hx = hz
			hz = t
		A.WALL.box(c.x - hx, y - 1.2, c.y - hz, c.x + hx, y + 3.0, c.y + hz, white)
		A.WALL.gable(c.x - hx, c.y - hz, c.x + hx, c.y + hz, y + 3.0, 3.6, 0.6, thatch, white, along)
		# the timber frame: posts every metre and a half, a rail at window height
		var L := (2 * hx) if along else (2 * hz)
		var n := int(L / 1.5)
		for side in [-1.0, 1.0]:
			for k in n + 1:
				var t := -L / 2 + k * L / n
				var px: float = c.x + (t if along else side * (hx + 0.02))
				var pz: float = c.y + (side * (hz + 0.02) if along else t)
				A.P.box(px - 0.07, y, pz - 0.07, px + 0.07, y + 3.0, pz + 0.07, timber)
			var r0 := Vector3(c.x - (hx if along else -side * hx), y + 1.5, c.y + (side * hz if along else -hz))
			var r1 := Vector3(c.x + (hx if along else side * hx), y + 1.5, c.y + (side * hz if along else hz))
			A._slat(A.P, r0, r1, 0.06, timber)
		col.add_box(c.x - hx, c.y - hz, c.x + hx, c.y + hz, y - 1, y + 7)
	# a well in the yard, a hen house by the open side
	_model_at("farm/Well.fbx", p + (Vector2(5, 2) if turn else Vector2(2, 5)), R.next() * TAU)
	_model_at("farm/ChickenCoop.fbx", p + (Vector2(9, -4) if turn else Vector2(-4, 9)), (PI / 2 if turn else 0.0))
	A._flag(p.x + (14 if not turn else 6), p.y + (6 if not turn else 14), terrain(p.x + (14 if not turn else 6), p.y + (6 if not turn else 14)))
	places.append(["Skånegård", p.x, p.y, 25.0, "Skåne"])

## A white Dutch-type windmill (or a wooden post mill on Gotland) with turning sails.
func _windmill(p: Vector2, post: bool) -> void:
	var y := terrain(p.x, p.y)
	var hub := Node3D.new()
	if post:
		var wood := City.col(0x7a6650)
		A.P.box(p.x - 0.4, y, p.y - 0.4, p.x + 0.4, y + 3.0, p.y + 0.4, wood)
		A.WALL.box(p.x - 2.0, y + 3.0, p.y - 2.5, p.x + 2.0, y + 8.5, p.y + 2.5, wood.darkened(0.15))
		A.WALL.gable(p.x - 2.0, p.y - 2.5, p.x + 2.0, p.y + 2.5, y + 8.5, 2.2, 0.2, wood.darkened(0.3), wood.darkened(0.15), false)
		hub.position = Vector3(p.x, y + 7.5, p.y + 2.7)
	else:
		var white := City.col(0xf2f0ea)
		for k in 6:
			var r := 3.4 - k * 0.32
			A.WALL.box(p.x - r, y + k * 2.2 - (1.0 if k == 0 else 0.0), p.y - r, p.x + r, y + (k + 1) * 2.2, p.y + r, white)
		A.WALL.pyramid(p.x, p.y, 1.9, y + 13.2, 2.6, City.col(0x3a3b3d))
		hub.position = Vector3(p.x, y + 12.5, p.y + 2.2)
		A._window(Vector3(p.x, y + 1.2, p.y + 3.4), Vector3(0, 0, 1), 1.0, 2.0, 0.0, City.col(0xf2f0ea))
	A.cur.add_child(hub)
	var sail := StandardMaterial3D.new()
	sail.albedo_color = City.hexc(0xe8e2d4)
	sail.roughness = 0.9
	for k in 4:
		var arm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.18, 6.5, 0.12)
		arm.mesh = bm
		arm.material_override = sail
		arm.rotation.z = k * PI / 2
		arm.position = Vector3(cos(k * PI / 2 + PI / 2), sin(k * PI / 2 + PI / 2), 0) * 3.3
		hub.add_child(arm)
		var lat := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(1.2, 5.2, 0.05)
		lat.mesh = lm
		lat.material_override = sail
		lat.rotation.z = k * PI / 2
		lat.position = Vector3(cos(k * PI / 2 + PI / 2), sin(k * PI / 2 + PI / 2), 0) * 3.6 + Vector3(cos(k * PI / 2), sin(k * PI / 2), 0) * 0.65
		hub.add_child(lat)
	spinners.append([hub, Vector3(0, 0, 1), 0.5])
	col.add_circle(p.x, p.y, 3.4, y - 1, y + 14)
	places.append(["Väderkvarn", p.x, p.y, 20.0, "Gotland" if post else "Skåne"])

## A modern wind turbine, 70 m to the hub, three blades, a red light on top at night.
func _turbine(p: Vector2) -> void:
	var y := terrain(p.x, p.y)
	var white := City.col(0xeceeee)
	var segs := 6
	for k in segs:
		var r0 := 1.9 - k * 0.22
		var r1 := 1.9 - (k + 1) * 0.22
		A.P.box(p.x - r0 * 0.7, y + k * 12.0 - 1.0, p.y - r0 * 0.7, p.x + r0 * 0.7, y + (k + 1) * 12.0, p.y + r0 * 0.7, white)
	A.P.box(p.x - 1.6, y + 72, p.y - 4.5, p.x + 1.6, y + 75, p.y + 2.0, white)
	var hub := Node3D.new()
	hub.position = Vector3(p.x, y + 73.5, p.y + 2.3)
	A.cur.add_child(hub)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = City.hexc(0xf2f4f4)
	bm.roughness = 0.5
	for k in 3:
		var blade := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.6, 34.0, 0.3)
		blade.mesh = b
		blade.material_override = bm
		var a := k * TAU / 3.0
		blade.rotation.z = a
		blade.position = Vector3(-sin(a), cos(a), 0) * 17.0
		hub.add_child(blade)
	spinners.append([hub, Vector3(0, 0, 1), 0.9 + R.next() * 0.3])
	var light := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.4; lm.height = 0.8
	light.mesh = lm
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(1.0, 0.1, 0.05)
	light.material_override = red
	light.position = Vector3(p.x, y + 75.6, p.y)
	light.visible = false
	A.cur.add_child(light)
	red_lights.append(light)
	col.add_circle(p.x, p.y, 2.0, y - 1, y + 76)

## A red-brick castle with four corner towers under copper caps and a stepped-gable hall.
func _castle(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.3
	var brick := City.finish(City.col(0x9a3a28), "brick")
	var copper := City.col(0x5f9a84)
	A.WALL.box(p.x - 18, y - 2, p.y - 12, p.x + 18, y + 16, p.y + 12, brick)
	A.WALL.gable(p.x - 18, p.y - 12, p.x + 18, p.y + 12, y + 16, 8.0, 0.3, City.col(0x3a3b3d), brick, true)
	# stepped gables
	for sx in [-1.0, 1.0]:
		for k in 5:
			var w := 12.0 - k * 2.4
			A.WALL.box(p.x + sx * 18.0 - 0.6, y + 16 + k * 1.6, p.y - w, p.x + sx * 18.0 + 0.6, y + 17.6 + k * 1.6, p.y + w, brick)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var t := p + Vector2(cx * 18.0, cz * 12.0)
			A.WALL.box(t.x - 4, y - 2, t.y - 4, t.x + 4, y + 22, t.y + 4, brick)
			A.WALL.pyramid(t.x, t.y, 4.6, y + 22, 7.0, copper)
			A.WALL.box(t.x - 0.5, y + 29, t.y - 0.5, t.x + 0.5, y + 32, t.y + 0.5, copper)
			col.add_box(t.x - 4, t.y - 4, t.x + 4, t.y + 4, y - 1, y + 29)
	for k in 6:
		for lv in [5.0, 11.0]:
			A._window(Vector3(p.x - 12.5 + k * 5.0, y + lv, p.y + 12), Vector3(0, 0, 1), 1.2, 2.2, 0.7, City.col(0xe8dcc0))
	col.add_box(p.x - 18, p.y - 12, p.x + 18, p.y + 12, y - 1, y + 24)
	places.append(["Borgholms slott", p.x, p.y, 60.0, "Skåne"])

## A half-timbered town house, gable to the street, in a cheerful colour, red tiles.
func _townhouse(s: Array) -> void:
	var p: Vector2 = s[1]
	var walls := [0xf0c8c8, 0xf2d880, 0xf2eee4, 0xd8a868, 0xc8d8c0, 0xe8b8a0]
	var wall := City.col(walls[int(R.next() * walls.size())])
	A._cabin(p.x, p.y, s[2], s[3], s[4], wall, City.col(0xa84a30), 0.6, s[6].get("flip", false))
	var hx: float = s[2] / 2 if s[4] else s[3] / 2
	var hz: float = s[3] / 2 if s[4] else s[2] / 2
	var timber := City.col(0x4a3a2c)
	var y := terrain(p.x, p.y) + 0.4
	for sd in [-1.0, 1.0]:
		var k := -hx
		while k <= hx:
			A.P.box(p.x + k - 0.06, y, p.y + sd * (hz + 0.02) - 0.06, p.x + k + 0.06, y + 2.6, p.y + sd * (hz + 0.02) + 0.06, timber)
			k += 1.4

## A white Skåne church: the west tower ends in a stepped gable instead of a spire.
func _church_sk(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.3
	var white := City.col(0xf4f2ec)
	A.WALL.box(p.x - 11, y - 1.5, p.y - 5, p.x + 11, y + 8, p.y + 5, white)
	A.WALL.gable(p.x - 11, p.y - 5, p.x + 11, p.y + 5, y + 8, 5.0, 0.4, City.col(0xa84a30), white, true)
	var t := p + Vector2(-14, 0)
	A.WALL.box(t.x - 3.5, y - 1.5, t.y - 4, t.x + 3.5, y + 18, t.y + 4, white)
	for k in 5:
		var w := 4.0 - k * 0.8
		A.WALL.box(t.x - 3.5, y + 18 + k * 1.4, t.y - w, t.x + 3.5, y + 19.4 + k * 1.4, t.y + w, white)
	for k in 4:
		A._window(Vector3(p.x - 7 + k * 4.5, y + 3.5, p.y + 5), Vector3(0, 0, 1), 1.0, 2.6, 1.0, white)
	col.add_box(p.x - 11, p.y - 5, p.x + 11, p.y + 5, y - 1, y + 13)
	col.add_box(t.x - 3.5, t.y - 4, t.x + 3.5, t.y + 4, y - 1, y + 25)
	places.append(["Österby kyrka", p.x, p.y, 30.0, "Österby"])

func _build_skane() -> void:
	var r := Rect2(-1600, 2040, 3100, 1300)
	A._begin("Skåne", r)
	for s in _spots_in(r):
		var p: Vector2 = s[1]
		match s[0]:
			"skanelanga": _skanelanga(p, s[4])
			"prop": _prop(s)
			"castle": _castle(p)
			"windmill": _windmill(p, false)
			"turbine": _turbine(p)
			"townhouse": _townhouse(s)
			"church_sk": _church_sk(p)
	# the farms and fields in the north of Skåne count as Skåne too
	for s in _spots_in(Rect2(-1600, 1900, 3100, 140)):
		if s[0] == "skanelanga": _skanelanga(s[1], s[4])
	_fuel_station(Vector2(_road_x_at("E4", 2400) + 14.0, 2400), "BENSIN", 0x1a6ab8)
	# Österby harbour: a stone pier with fishing boats; beach huts along the sand to the east
	var q := _shore_from(osterby + Vector2(-20, 20), Vector2(0, 1))
	A.P.box(q.x - 4, -4.0, q.y - 2, q.x + 4, 1.1, q.y + 40, City.col(0x8a8680))
	decks.append([q.x - 4, q.y - 2, q.x + 4, q.y + 40, 1.1])
	rod_spot = Vector3(q.x - 2.6, 1.1, q.y + 30.0)
	for bz in [12.0, 26.0]:
		var hull := Boat.hull_mesh(9.0, 3.0, 1.4, City.hexc(0x2a5a8a), City.hexc(0xf2f2ee), City.hexc(0x9a8a70))
		var mi := MeshInstance3D.new()
		mi.mesh = hull
		mi.position = Vector3(q.x + 8.5, City.WATER_Y + 0.1, q.y + bz)
		A.cur.add_child(mi)
	var hut_cols := [0xd8402a, 0x2a7ad8, 0xe8c02a, 0x2aa85a, 0xf2f0ea, 0xd84aa8, 0x40b8c8]
	for k in 9:
		var b := _shore_from(osterby + Vector2(80 + k * 9.0, -10), Vector2(0, 1)) - Vector2(0, 14)
		var by := terrain(b.x, b.y)
		if by < 0.3: continue
		var c := City.col(hut_cols[k % hut_cols.size()])
		A.WALL.box(b.x - 1.4, by - 0.5, b.y - 1.2, b.x + 1.4, by + 2.3, b.y + 1.2, c)
		A.WALL.gable(b.x - 1.4, b.y - 1.2, b.x + 1.4, b.y + 1.2, by + 2.3, 1.0, 0.15, City.col(0xf2f0ea), c, false)
		A.P.box(b.x - 0.5, by, b.y + 1.21, b.x + 0.5, by + 1.9, b.y + 1.25, City.col(0xf2f0ea))
		col.add_box(b.x - 1.4, b.y - 1.2, b.x + 1.4, b.y + 1.2, by - 1, by + 3)
	# willow rows along the roads across the plain
	for rn in ["E4", "Väg 9"]:
		for rr in roads:
			if rr.name != rn: continue
			var pts: PackedVector2Array = rr.pts
			for k in range(0, pts.size() - 1, 4):
				var pp := pts[k]
				if pp.y < 2000.0 or pp.y > 2900.0: continue
				var dir := (pts[k + 1] - pp).normalized()
				for sd in [-1.0, 1.0]:
					var wq: Vector2 = pp + dir.orthogonal() * sd * 7.5
					if terrain(wq.x, wq.y) > 1.0:
						# (the draw is made either way, so nothing after it moves)
						var ws := 0.75 + R.next() * 0.25
						if not (mask_at(wq.x, wq.y) & M_ROAD and Vector2(wq.x, wq.y).distance_to(Vector2(170, 2268)) < 12.0): A._tree("willow", wq.x, wq.y, ws)
	places.append(["Österby", osterby.x, osterby.y, 150.0, "Skåne"])
	_street_lamps("Storgatan", 5.0, 120.0, 24.0, 1.0)
	_street_lamps("Österlenvägen", 5.0, 260.0, 28.0, -1.0)
	_town_sign("E4", _s_near("E4", Vector2(250, 2790)), "Österby", 1.0)
	places.append(["Österby hamn", q.x, q.y + 20, 40.0, "Österby"])
	_sign(Vector2(-1360, 2645), "ÖRESUNDSBRON → DANMARK", Color("1d4f9c"), 0.6)
	places.append(["Västerhamn", -1380, 2640, 90.0, "Skåne"])
	A._end()

# ---------- Gotland ----------
func _limestone_house(s: Array) -> void:
	var p: Vector2 = s[1]
	var walls := [0xf2eee0, 0xe8d8b0, 0xf0e4c8, 0xd8c8a0, 0xf2eee0]
	A._cabin(p.x, p.y, s[2], s[3], s[4], City.col(walls[int(R.next() * walls.size())]), City.col(0xa84a30), 0.6)

## Visby domkyrka: a white church with a tall black-capped west tower and two slimmer east towers.
func _cathedral(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.3
	var white := City.col(0xf2eee4)
	var black := City.col(0x1e1e22)
	A.WALL.box(p.x - 7, y - 2, p.y - 17, p.x + 7, y + 13, p.y + 17, white)
	A.WALL.gable(p.x - 7, p.y - 17, p.x + 7, p.y + 17, y + 13, 7.0, 0.4, City.col(0x3a3b3d), white, false)
	var w := p + Vector2(0, 21)
	A.WALL.box(w.x - 5, y - 2, w.y - 5, w.x + 5, y + 30, w.y + 5, white)
	A.WALL.box(w.x - 4.4, y + 30, w.y - 4.4, w.x + 4.4, y + 34, w.y + 4.4, black)
	A.WALL.pyramid(w.x, w.y, 3.6, y + 34, 5.0, black)
	A.WALL.box(w.x - 1.0, y + 38, w.y - 1.0, w.x + 1.0, y + 41, w.y + 1.0, black)
	A.WALL.pyramid(w.x, w.y, 1.2, y + 41, 6.0, black)
	for sx in [-1.0, 1.0]:
		var e := p + Vector2(sx * 5.0, -17)
		A.WALL.box(e.x - 2.2, y - 2, e.y - 2.2, e.x + 2.2, y + 24, e.y + 2.2, white)
		A.WALL.pyramid(e.x, e.y, 2.6, y + 24, 7.0, black)
		col.add_box(e.x - 2.2, e.y - 2.2, e.x + 2.2, e.y + 2.2, y - 1, y + 30)
	for k in 5:
		A._window(Vector3(p.x + 7, y + 5, p.y - 12 + k * 6), Vector3(1, 0, 0), 1.2, 4.0, 1.0, white)
		A._window(Vector3(p.x - 7, y + 5, p.y - 12 + k * 6), Vector3(-1, 0, 0), 1.2, 4.0, 1.0, white)
	col.add_box(p.x - 7, p.y - 17, p.x + 7, p.y + 17, y - 1, y + 20)
	col.add_box(w.x - 5, w.y - 5, w.x + 5, w.y + 5, y - 1, y + 45)
	places.append(["Visby domkyrka", p.x, p.y, 40.0, "Visby"])

## A roofless medieval church ruin: walls with empty arched windows, open to the sky.
func _ruin(p: Vector2) -> void:
	var y := terrain(p.x, p.y)
	var stone := City.col(0xc8c0b0)
	for seg in [[Vector2(-11, -5), Vector2(11, -5)], [Vector2(-11, 5), Vector2(11, 5)], [Vector2(-11, -5), Vector2(-11, 5)], [Vector2(11, -5), Vector2(11, 5)]]:
		var a: Vector2 = p + seg[0]
		var b: Vector2 = p + seg[1]
		var L := a.distance_to(b)
		var n := int(L / 3.0)
		for k in n:
			var q0 := a.lerp(b, float(k) / n)
			var q1 := a.lerp(b, float(k + 1) / n)
			var hh := 9.0 - absf(k - n / 2.0) * 0.6 + R.next() * 1.5
			var gap := k % 2 == 1
			A.WALL.box(minf(q0.x, q1.x) - 0.6, y - 1, minf(q0.y, q1.y) - 0.6, maxf(q0.x, q1.x) + 0.6, y + (2.0 if gap else hh), maxf(q0.y, q1.y) + 0.6, stone.darkened(R.next() * 0.1))
			if gap: A.WALL.box(minf(q0.x, q1.x) - 0.6, y + 5.5, minf(q0.y, q1.y) - 0.6, maxf(q0.x, q1.x) + 0.6, y + hh, maxf(q0.y, q1.y) + 0.6, stone)
		col.add_box(minf(a.x, b.x) - 0.6, minf(a.y, b.y) - 0.6, maxf(a.x, b.x) + 0.6, maxf(a.y, b.y) + 0.6, y - 1, y + 9)
	places.append(["S:ta Karin", p.x, p.y, 25.0, "Visby"])

## Ringmuren: Visby's town wall in an arc on the landward side, with towers along it.
func _ring_wall() -> void:
	var stone := City.col(0xd8d0c0)
	var roof := City.col(0x8e3a28)
	var c := visby + Vector2(-20, 0)
	var r := 190.0
	var segs := 34
	var prev := Vector2.INF
	for k in segs + 1:
		var a := lerpf(-1.25, 1.25, float(k) / segs)
		var q := c + Vector2(cos(a), sin(a)) * r
		var mid := (prev + q) / 2.0 if prev != Vector2.INF else q
		var gate := false
		for gk in 5:
			var gp := prev.lerp(q, gk / 4.0) if prev != Vector2.INF else q
			if mask_at(gp.x, gp.y) & M_CLEAR: gate = true
		if gate:   # a gate where a road goes through
			prev = q
			continue
		if prev != Vector2.INF:
			var y0 := terrain(prev.x, prev.y)
			var y1 := terrain(q.x, q.y)
			A._slat(A.WALL, Vector3(prev.x, minf(y0, y1) + 2.5, prev.y), Vector3(q.x, minf(y0, y1) + 2.5, q.y), 1.0, stone)
			A._slat(A.WALL, Vector3(prev.x, minf(y0, y1) + 5.5, prev.y), Vector3(q.x, minf(y0, y1) + 5.5, q.y), 1.0, stone)
			col.add_box(minf(prev.x, q.x) - 1.0, minf(prev.y, q.y) - 1.0, maxf(prev.x, q.x) + 1.0, maxf(prev.y, q.y) + 1.0, minf(y0, y1) - 1, minf(y0, y1) + 6.5)
		if k % 3 == 0 and mid != Vector2.INF:
			var ty := terrain(q.x, q.y)
			A.WALL.box(q.x - 3, ty - 1, q.y - 3, q.x + 3, ty + 13, q.y + 3, stone)
			A.WALL.pyramid(q.x, q.y, 3.6, ty + 13, 6.0, roof)
			col.add_box(q.x - 3, q.y - 3, q.x + 3, q.y + 3, ty - 1, ty + 18)
		prev = q
	# the gate where the road comes in: a gap in the wall
	places.append(["Ringmuren", c.x + r, c.y, 60.0, "Visby"])

## Raukar: limestone sea stacks, weathered into pillars and toadstools, standing in the shallows.
func _raukar() -> void:
	var stone := City.col(0xb8b0a0)
	var faro := GOT_C + GOT_AX * 730.0
	for k in 26:
		var a := R.next() * TAU
		var q := _shore_from(faro, Vector2(cos(a), sin(a))) + Vector2(cos(a), sin(a)) * (2.0 + R.next() * 10.0)
		var by := terrain(q.x, q.y)
		var hh := 3.5 + R.next() * 6.5
		var r := 0.9 + R.next() * 1.0
		var lv := 0
		var y := by
		while y < City.WATER_Y + hh:
			var rr := r * (0.75 + 0.5 * sin(lv * 1.7 + k)) * (1.4 if y > City.WATER_Y + hh - 1.8 else 1.0)
			A.WALL.box(q.x - rr, y, q.y - rr * 0.8, q.x + rr, y + 1.2, q.y + rr * 0.8, stone.darkened(R.next() * 0.15))
			y += 1.2
			lv += 1
		col.add_circle(q.x, q.y, r, by - 2, City.WATER_Y + hh)
	places.append(["Raukar på Fårö", faro.x, faro.y, 200.0, "Gotland"])

func _build_gotland() -> void:
	var r := Rect2(1750, 1300, 1100, 1800)
	A._begin("Gotland", r)
	for s in _spots_in(r):
		var p: Vector2 = s[1]
		match s[0]:
			"cathedral": _cathedral(p)
			"ruin": _ruin(p)
			"visbyhouse": _limestone_house(s)
			"windmill": _windmill(p, true)
			"airstrip": _airstrip(p)
	_ring_wall()
	_raukar()
	# sheep behind stone walls on the alvar
	for k in 6:
		var c := GOT_C + GOT_AX * (R.next() * 800.0 - 400.0) + GOT_AX.orthogonal() * (R.next() * 260.0 - 110.0)
		if terrain(c.x, c.y) < 3.0 or mask_at(c.x, c.y) & M_CLEAR: continue
		var cs := [c + Vector2(-25, -18), c + Vector2(25, -18), c + Vector2(25, 18), c + Vector2(-25, 18)]
		if not _wall_clear(cs): continue
		for e in 4: _stone_wall(cs[e], cs[(e + 1) % 4])
		for n in 8:
			_sheep(c + Vector2(R.next() * 44 - 22, R.next() * 30 - 15))
	places.append(["Visby", visby.x, visby.y, 200.0, "Gotland"])
	A._end()

func _sheep(p: Vector2) -> void:
	var y := terrain(p.x, p.y)
	var wool := City.col(0x7a7670).lerp(City.col(0xa8a49c), R.next())
	var dark := City.col(0x2a2826)
	var dir := Vector2.from_angle(R.next() * TAU)
	var hw := Vector2(absf(dir.x), absf(dir.y)) * 0.55 + Vector2(0.28, 0.28)
	A.P.box(p.x - hw.x, y + 0.35, p.y - hw.y, p.x + hw.x, y + 0.95, p.y + hw.y, wool)
	var hd := p + dir * 0.85
	A.P.box(hd.x - 0.15, y + 0.7, hd.y - 0.15, hd.x + 0.15, y + 1.05, hd.y + 0.15, dark)
	for lo in [Vector2(0.3, 0.15), Vector2(-0.3, 0.15), Vector2(0.3, -0.15), Vector2(-0.3, -0.15)]:
		var lp: Vector2 = p + dir * lo.x + dir.orthogonal() * lo.y
		A.P.box(lp.x - 0.05, y, lp.y - 0.05, lp.x + 0.05, y + 0.4, lp.y + 0.05, dark)

## A grass airstrip with edge markers, a windsock and a little hut: the Cessna can land here.
func _airstrip(p: Vector2) -> void:
	var len := 340.0
	var hw := 13.0
	var a := p - Vector2(0, len / 2)
	var b := p + Vector2(0, len / 2)
	var light := City.col(0x9ab868)
	var zz := a.y
	while zz < b.y:
		var q := [Vector2(p.x - hw, zz), Vector2(p.x + hw, zz), Vector2(p.x + hw, zz + 10), Vector2(p.x - hw, zz + 10)]
		var pts := []
		for v in q: pts.append(Vector3(v.x, terrain(v.x, v.y) + 0.12, v.y))
		A.DEC.face(pts, Vector3.UP, light)
		for sx in [-1.0, 1.0]:
			var m := Vector2(p.x + sx * (hw + 0.5), zz)
			var my := terrain(m.x, m.y)
			A.P.box(m.x - 0.3, my, m.y - 0.15, m.x + 0.3, my + 0.35, m.y + 0.15, City.col(0xf2f2f0))
		zz += 10.0
	var ws := p + Vector2(hw + 12, -60)
	var wy := terrain(ws.x, ws.y)
	A.P.box(ws.x - 0.06, wy, ws.y - 0.06, ws.x + 0.06, wy + 6, ws.y + 0.06, City.col(0xd8d8d8))
	A._slat(A.P, Vector3(ws.x, wy + 5.8, ws.y), Vector3(ws.x + 2.2, wy + 5.4, ws.y + 0.6), 0.25, City.col(0xff6a10))
	var h := p + Vector2(hw + 14, 30)
	var hy := terrain(h.x, h.y)
	A.WALL.box(h.x - 4, hy - 1, h.y - 3, h.x + 4, hy + 3, h.y + 3, City.col(0x8b2a1f))
	A.WALL.gable(h.x - 4, h.y - 3, h.x + 4, h.y + 3, hy + 3, 1.6, 0.3, City.col(0x2b2d30), City.col(0x8b2a1f), true)
	col.add_box(h.x - 4, h.y - 3, h.x + 4, h.y + 3, hy - 1, hy + 4.6)
	A._label("VISBY FLYGFÄLT", Vector3(h.x - 4.05, hy + 2.3, h.y), 0.5, Color("f2f2f0"), -PI / 2, 4)
	places.append(["Visby flygfält", p.x, p.y, 200.0, "Gotland"])

# ---------- vegetation ----------
func _forests() -> void:
	_find_midsummer()
	var step := 9.5
	var summer := {}
	var z := Z0 + 12.0
	var count := 0
	while z < Z1 - 10.0:
		var x := X0 + 12.0
		while x < X1 - 10.0:
			var px := x + (R.next() - 0.5) * step * 0.9
			var pz := z + (R.next() - 0.5) * step * 0.9
			x += step
			if not contains(px, pz): continue
			if town and town.inside(px, pz): continue
			var h := terrain(px, pz)
			if h < 1.8: continue
			if mask_at(px, pz) & (M_CLEAR | M_ROAD): continue
			if not lake_at(px, pz).is_empty(): continue
			var key := int(floor((px - X0) / FTILE)) * 100 + int(floor((pz - Z0) / FTILE))
			var small := 1.0 - World.farm(px, pz)
			var got := on_gotland(px, pz)
			var nf := n_f.get_noise_2d(px, pz)
			var roll := R.next()
			var kind := ""
			if got:
				# alvar: juniper everywhere, the odd wind-bent pine
				if roll < 0.22 * smoothstep(-0.5, 0.2, nf): kind = "juniper" if R.next() < 0.75 else "pine"
			elif small > 0.5:
				# Småland: deep mixed forest
				if roll < 0.88 * (0.12 + 0.88 * World.forest(px, pz)) * (1.0 - World.alpine(px, pz) * 0.3):
					var k := R.next()
					kind = "spruce" if k < 0.45 else ("pine" if k < 0.7 else ("birch" if k < 0.93 else "oak"))
			else:
				# Skåne: open fields; beech and oak groves and copses only where the noise says so
				var hedge := World.field(px, pz).y < -0.975
				if roll < 0.7 * smoothstep(0.35, 0.55, nf) or (hedge and roll < 0.5):
					var k := R.next()
					kind = "oak" if k < 0.6 else ("birch" if k < 0.85 else "willow")
			var gc := R.next()
			if not summer.has(key): summer[key] = []
			if kind != "":
				summer[key].append([kind, Vector3(px, h, pz), 0.75 + R.next() * 0.55])
				if kind != "juniper": col.add_circle(px, pz, 0.35, h - 1, h + 9)
				count += 1
				var fd := World.forest(px, pz)
				if small > 0.5 and not got and fd > 0.4 and kind != "juniper" and not (town and town.inside(px, pz)):
					count += _thicket(summer[key], px, pz, kind, fd)
				if small > 0.5 and gc < 0.35: summer[key].append(["shrub", Vector3(px + 2, terrain(px + 2, pz - 1), pz - 1), 0.7 + R.next() * 0.6])
			elif gc < 0.04:
				summer[key].append(["boulder", Vector3(px, h, pz), 0.5 + R.next() * (1.6 if small > 0.5 else 0.8)])
			elif gc < 0.1 and not got:
				for fi in 3 + int(R.next() * 4):
					var fq := Vector2(px + R.next() * 3 - 1.5, pz + R.next() * 3 - 1.5)
					summer[key].append(["flower", Vector3(fq.x, terrain(fq.x, fq.y), fq.y), 0.8 + R.next() * 0.5])
		z += step
	if town: count += town.plant(summer, func(x: float, z: float) -> int: return int(floor((x - X0) / FTILE)) * 100 + int(floor((z - Z0) / FTILE)), col)
	for l in lakes:
		for k in 60:
			var a := R.next() * TAU
			# Ekoln: reeds only on the wild west shore; Sunnersta has its beaches and jetties
			if l.name == "Ekoln" and cos(a) > -0.3: continue
			var rr := _lake_r(l, a)
			var q: Vector2 = l.c + Vector2(cos(a) * l.rx, sin(a) * l.rz) * rr * (0.93 + R.next() * 0.08)
			if mask_at(q.x, q.y) & M_ROAD: continue
			var key := int(floor((q.x - X0) / FTILE)) * 100 + int(floor((q.y - Z0) / FTILE))
			if not summer.has(key): summer[key] = []
			summer[key].append(["reed_lake", Vector3(q.x, l.level - 1.2, q.y), 0.8 + R.next() * 0.4])
	for key in summer:
		var node := Node3D.new()
		node.name = "forest_%d" % key
		root.add_child(node)
		A.cur = node
		A.trees = summer[key]
		A._plant()
	A.trees = []
	print("  south forest: %d trees" % count)

# ---------- night and motion ----------
func set_night(emis: float) -> void:
	for l in red_lights: l.visible = emis > 0.4

func animate(dt: float, _t: float) -> void:
	Racetrack.animate(dt)
	for sp in spinners:
		(sp[0] as Node3D).rotate_object_local(sp[1], dt * sp[2])

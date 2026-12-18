class_name NorthLand
extends RefCounted
## Rural Finland in winter, north across the water from Midtown: snowy rolling hills with spruce and
## birch forest, a frozen lake with an ice-fishing hut and a lakeside sauna, the village of Kuusijärvi
## (wooden houses, a church, the village shop), a roadside gas station, and an airfield with a runway,
## hangar, tower and helipad. The land runs right up to the city: Road 51 carries on from the north
## end of 7th Ave, and to the west it meets Norway.
##
## The land is a heightfield on an 8 m grid. Flat pads are pressed in for the village, airfield,
## gas station; the lake is dug out under a sheet of ice; roads are smoothed
## along their length and carved into the terrain. A 2 m mask remembers what is road, pad or ice.

const LIT_SHADER := preload("res://shaders/lit_window.gdshader")
const CITY_SHADER := preload("res://shaders/city.gdshader")

const TX0 := -1000.0
const TX1 := 1504.0
const TZ0 := -2700.0
const TZ1 := -332.0
const CS := 8.0
const NXC := 313
const NZC := 296
const MRES := 2.0
const MNX := 1252
const MNZ := 1184
const ICE_Y := 2.2
const BRIDGE_X := 52.0
const BRIDGE_Z1 := -436.0
const BRIDGE_END_Y := 3.0
const BRIDGE_HW := 8.0
const LAKE := Vector2(-380, -1150)
const LA := 230.0
const LB := 150.0
const TOWN := Vector2(60, -1000)
const GAS := Vector2(100, -640)
const AIR := Vector2(500, -1420)
const RUNWAY_Z := -1450.0

const M_ROAD := 1
const M_PAD := 2
const M_ICE := 4
const M_CLEAR := 8

var H := PackedFloat32Array()
var mask := PackedByteArray()
var n1 := FastNoiseLite.new()
var n2 := FastNoiseLite.new()
var n3 := FastNoiseLite.new()
var R := Rng.new(4471)
var col: CityCollision
var root: Node3D

var pads: Array = []      # [cx, cz, hx, hz, blend, height or NAN]
var roads: Array = []     # {pts: PackedVector2Array, h: PackedFloat32Array, w: float}
var pumps: Array = []     # Vector2 positions of fuel pumps
var parked: Array = []    # car spots [x, z, yaw] for CarFleet
var heli_spawn := Transform3D()
var cessna_spot := Transform3D()
var jet_spawn := Transform3D()
var alien_spawn := Transform3D()
var kiruna := {}         # Kiruna rymdbas's levelled site (SpaceCenter.pick)
var rocket_spawn := Transform3D()
var a51 := {}            # Area FemtioEtt's levelled site (AreaFemtioEtt.pick)
var places: Array = []    # [name, x, z, radius]
var ski_loop := PackedVector2Array()   # the ski track (latu) round the lake ice, for the skiers
var sled_loop := PackedVector2Array()  # where the husky teams run, further in on the ice

var P := GeoBuilder.new()      # plain surfaces (city shader, wear pattern)
var WALL := GeoBuilder.new()   # house walls (no wear)
var WIN := GeoBuilder.new()    # windows and small lamps (lit at night)
var ROAD := GeoBuilder.new()
var window_mat: ShaderMaterial
var lamp_lights: Array = []

func _init(parent: Node3D, collision: CityCollision) -> void:
	root = parent
	col = collision
	H.resize((NXC + 1) * (NZC + 1))
	mask.resize(MNX * MNZ)
	n1.seed = 11; n1.frequency = 0.0032; n1.fractal_octaves = 4
	n2.seed = 23; n2.frequency = 0.006; n2.fractal_octaves = 3
	n3.seed = 37; n3.frequency = 0.02; n3.fractal_octaves = 2
	World.init()
	town = Abo.new(self)
	if not town.ok: town = null

# ---------- queries ----------
func contains(x: float, z: float) -> bool:
	return x > TX0 and x < TX1 and z > TZ0 and z < City.ZMIN

func terrain(x: float, z: float) -> float:
	var fx := clampf((x - TX0) / CS, 0, NXC - 0.001)
	var fz := clampf((z - TZ0) / CS, 0, NZC - 0.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var w := fz - j
	var n := j * (NXC + 1) + i
	var h: float = (H[n] * (1 - u) + H[n + 1] * u) * (1 - w) + (H[n + NXC + 1] * (1 - u) + H[n + NXC + 2] * u) * w
	if x > TX1 - 160.0 and h < City.WATER_Y:
		# the open sea off the east coast: down to the sea's own depth by the edge (no ridge there)
		h = lerpf(h, -8.0, smoothstep(TX1 - 160.0, TX1, x))
	return h

func _mi(x: float, z: float) -> int:
	var i := int((x - TX0) / MRES)
	var j := int((z - TZ0) / MRES)
	if i < 0 or j < 0 or i >= MNX or j >= MNZ: return -1
	return j * MNX + i

func mask_at(x: float, z: float) -> int:
	var m := _mi(x, z)
	return 0 if m < 0 else mask[m]

func lake_q(x: float, z: float) -> float:
	var a := (x - LAKE.x) / LA
	var b := (z - LAKE.y) / LB
	var ang := atan2(b, a)
	return sqrt(a * a + b * b) / (1.0 + 0.1 * sin(3 * ang + 0.4) + 0.06 * sin(5 * ang + 1.7))

## Ground height including the ice sheet and road surfaces.
func ground(x: float, z: float) -> float:
	var h := terrain(x, z)
	if lake_q(x, z) < 1.15: h = maxf(h, ICE_Y)
	var m := mask_at(x, z)
	if town:
		if m & M_ROAD:
			var dy := town.deck_y(x, z)
			if dy > h: return dy
		var qy := town.quay_y(x, z)
		if qy > h: return qy + (0.12 if m & M_ROAD else 0.0)
	if m & M_ROAD: h += 0.12
	elif m & M_PAD: h += 0.05
	return h

func grip(x: float, z: float) -> float:
	var m := mask_at(x, z)
	if m & M_ICE or (lake_q(x, z) < 1.0): return 0.22
	if m & (M_ROAD | M_PAD): return 0.85
	return 0.55

## Deck height of the bridge at (x, z), or -99 if not on it.
func bridge_y(x: float, z: float, m := 0.0) -> float:
	return -99.0   # Pohjola Bridge is gone: the land now reaches the city
	if absf(x - BRIDGE_X) > BRIDGE_HW - m or z > City.ZMIN + 3 or z < BRIDGE_Z1 - 4: return -99.0
	var t := clampf((City.ZMIN - z) / (City.ZMIN - BRIDGE_Z1), 0, 1)
	return lerpf(City.CURB, BRIDGE_END_Y, t) + 3.5 * sin(PI * t)

func place_name(x: float, z: float) -> Array:
	var best := ["Pohjola", "Countryside"]
	var bd := INF
	for p in places:
		var d := Vector2(x - p[1], z - p[2]).length()
		if d < p[3] and d < bd:
			bd = d
			best = [p[0], p[4]]
	if bridge_y(x, z) > -90: best = ["Pohjola Bridge", "Road 51"]
	elif bd == INF and mask_at(x, z) & M_ROAD: best = ["Road 51", "Pohjola"]
	return best

func pump_near(x: float, z: float, r := 4.5) -> bool:
	for p in pumps:
		if Vector2(x, z).distance_to(p) < r: return true
	return false

# ---------- build ----------
func build() -> void:
	var t0 := Time.get_ticks_msec()
	_base()
	_lake()
	_layout_pads()
	_apply_pads()
	_layout_roads()
	_carve_roads()
	if City.rail: H = City.rail.carve(H, TX0, TZ0, CS, NXC, NZC)
	_fill_mask()
	if City.rail:
		City.rail.clear(Callable(self, "_stamp"), M_CLEAR, TX0, TZ0, TX1, TZ1)
		for st in City.rail.stations:
			var c: Vector2 = st.a + st.u * st.len * 0.5
			if contains(c.x, c.y): places.append([Railway.PLACE_NAMES.get(st.name, st.name), c.x, c.y, 110.0, "Rautatieasema"])
	a51 = AreaFemtioEtt.pick(self)
	kiruna = SpaceCenter.pick(self, a51.c if not a51.is_empty() else Vector2(1e6, 1e6))
	print("  north terrain %d ms" % (Time.get_ticks_msec() - t0))
	_terrain_mesh()
	_road_meshes()
	_lake_props()
	_town()
	_gas_station()
	_airfield()
	if town:
		cur = root
		town.build(self, col)
		for p in town.places: places.append(p)
	_lapland()
	alien_spawn = AreaFemtioEtt.build(self, a51)
	rocket_spawn = SpaceCenter.build(self, kiruna)
	_forest()
	_furnish()
	window_mat = ShaderMaterial.new()
	window_mat.shader = LIT_SHADER
	_add(P.to_mesh(), _city_mat(0), true)
	_add(WALL.to_mesh(), _city_mat(2), true)
	_add(ROAD.to_mesh(), _city_mat(0), false)
	_add(WIN.to_mesh(), window_mat, false)
	print("  north built %d ms" % (Time.get_ticks_msec() - t0))

func _city_mat(grime: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CITY_SHADER
	m.set_shader_parameter("grime_mode", grime)
	return m

func _add(mesh: Mesh, mat: Material, shadows: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

func _c(hex: int) -> Color: return City.col(hex)

## The shared mainland: lowland forest country, fells in the far north, Norway's foothills along
## the west edge, street level by the city and the sea round the east and north coasts.
func _base() -> void:
	for j in NZC + 1:
		for i in NXC + 1:
			var x := TX0 + i * CS
			var z := TZ0 + j * CS
			var h := World.height(x, z)
			# Retain the old hills and blend the former coast into the E4.
			# The north edge matches the 10 m Bothnia grid at z = -2700.
			if z < -2200 and x > -960 and x < 1480:
				var along := z-TZ0
				var rough := World.n_f.get_noise_2d(x,z)*75.0+World.n_b.get_noise_2d(x,z)*85.0
				var west := -560.0+smoothstep(0,130,along)*(rough-0.38*along)
				var east := 1040.0+smoothstep(0,140,along)*(rough+0.12*along)
				var outside := clampf(maxf((west-x)/80.0,(x-east)/120.0),0,1)
				var shore := lerpf(2.6,-8.0,outside)
				# Keep the original headlands, filling only the low gap between them.
				var union := maxf(h,shore)
				h = lerpf(h,lerpf(union,shore,smoothstep(-2410,-2660,z)),smoothstep(-2200,-2380,z))
			h = World.nordland_join(x,z,h)
			if town: h = town.ground(x, z, h)
			H[j * (NXC + 1) + i] = h

func _lake() -> void:
	for j in NZC + 1:
		for i in NXC + 1:
			var x := TX0 + i * CS
			var z := TZ0 + j * CS
			var q := lake_q(x, z)
			if q < 1.45:
				var n := j * (NXC + 1) + i
				H[n] = lerpf(1.0, maxf(H[n], ICE_Y + 0.8), smoothstep(0.92, 1.4, q))

func _layout_pads() -> void:
	pads = [
		[TOWN.x + 60, TOWN.y, 175.0, 130.0, 60.0, NAN],
		[GAS.x - 5, GAS.y, 40.0, 26.0, 30.0, NAN],
		[AIR.x, AIR.y, 380.0, 78.0, 50.0, NAN],
	]
	places = [
		["Kuusijärvi", TOWN.x + 60, TOWN.y, 240.0, "Village"],
		["Kuusijärvi lake", LAKE.x, LAKE.y, 270.0, "Frozen lake"],
		["Huoltoasema", GAS.x, GAS.y, 70.0, "Gas station"],
		["Kuusijärvi airfield", AIR.x, AIR.y, 420.0, "Airfield"],
	]

func _apply_pads() -> void:
	for p in pads:
		var cx: float = p[0]
		var cz: float = p[1]
		var hx: float = p[2]
		var hz: float = p[3]
		var bl: float = p[4]
		var h0: float = p[5]
		if is_nan(h0):
			h0 = maxf(terrain(cx, cz), ICE_Y + 1.5)
			p[5] = h0
		for j in NZC + 1:
			var z := TZ0 + j * CS
			if absf(z - cz) > hz + bl: continue
			for i in NXC + 1:
				var x := TX0 + i * CS
				if absf(x - cx) > hx + bl: continue
				var d := Vector2(maxf(absf(x - cx) - hx, 0), maxf(absf(z - cz) - hz, 0)).length()
				var n := j * (NXC + 1) + i
				H[n] = lerpf(h0, H[n], smoothstep(0, bl, d))

static func _spline(ctrl: Array, step := 4.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in ctrl.size() - 1:
		var p0: Vector2 = ctrl[maxi(k - 1, 0)]
		var p1: Vector2 = ctrl[k]
		var p2: Vector2 = ctrl[k + 1]
		var p3: Vector2 = ctrl[mini(k + 2, ctrl.size() - 1)]
		var n := maxi(1, ceili(p1.distance_to(p2) / step))
		for s in n:
			var t := float(s) / n
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[ctrl.size() - 1])
	return out

func _layout_roads() -> void:
	var main := [Vector2(BRIDGE_X, -334), Vector2(BRIDGE_X, -400), Vector2(54, -500), Vector2(58, -600), Vector2(60, -700), Vector2(48, -820), Vector2(55, -920),
		Vector2(60, -1000), Vector2(66, -1100), Vector2(88, -1250), Vector2(72, -1380), Vector2(35, -1600), Vector2(12, -1850), Vector2(0, -2040), Vector2(6,-2190), Vector2(55,-2360), Vector2(30,-2510), Vector2(0,-2640), Vector2(0,TZ0)]
	var air := [Vector2(66, -1100), Vector2(150, -1170), Vector2(300, -1280), Vector2(430, -1330), Vector2(505, -1348)]
	var cross := [Vector2(235, -1000), Vector2(140, -1000), Vector2(60, -1000), Vector2(-40, -1000), Vector2(-110, -1006), Vector2(-160, -1018), Vector2(-195, -1032), Vector2(-212, -1042)]
	var loop := [Vector2(140, -1000), Vector2(150, -940), Vector2(110, -905), Vector2(60, -900)]
	# E8 west to the Norwegian border
	var west := [Vector2(35, -1600), Vector2(-100, -1640), Vector2(-350, -1668), Vector2(-600, -1700), Vector2(-800, -1720), Vector2(TX0 + 1.0, -1730)]
	for c in [[main, 4.0, true], [air, 3.6, false], [cross, 3.6, false], [loop, 3.2, false], [west, 3.6, true]]:
		roads.append({"pts": _spline(c[0]), "w": c[1], "main": c[2]})
	if town: town.add_roads()

func _carve_roads() -> void:
	# heights: sample, then smooth along the road so it climbs gently
	for r in roads:
		var pts: PackedVector2Array = r.pts
		var h := PackedFloat32Array()
		for p in pts: h.append(town.road_ground(p.x, p.y, terrain(p.x, p.y)) if town else terrain(p.x, p.y))
		if r.get("street", false):
			# the town's streets lie on its designed ground (where two meet they are at one height),
			# lifted to decks where they cross the water
			r["h"] = town.street_profile(pts)
			continue
		for pass_i in 3:
			var hs := h.duplicate()
			for a in pts.size():
				var s := 0.0
				var cnt := 0
				for b in range(maxi(0, a - 6), mini(pts.size(), a + 7)):
					s += hs[b]; cnt += 1
				h[a] = s / cnt
		# no steeper than a real road (cut and fill both ways)
		for pass_i in 3:
			for a in range(1, pts.size()):
				var d := pts[a].distance_to(pts[a - 1])
				h[a] = clampf(h[a], h[a - 1] - 0.09 * d, h[a - 1] + 0.09 * d)
			for a in range(pts.size() - 2, -1, -1):
				var d := pts[a].distance_to(pts[a + 1])
				h[a] = clampf(h[a], h[a + 1] - 0.09 * d, h[a + 1] + 0.09 * d)
		for a in pts.size(): h[a] = maxf(h[a], ICE_Y + 0.6) if lake_q(pts[a].x, pts[a].y) > 1.2 else h[a]
		r["h"] = h
	# the main road starts at the city's edge at street level; side roads ease into the road they leave from
	var mh: PackedFloat32Array = roads[0].h
	for k in mini(20, mh.size()):
		mh[k] = lerpf(City.CURB - 0.12, mh[k], smoothstep(0, 20, k))
	# Ease the last 100 m onto the flat junction without a lip.
	for k in range(mh.size()-1, -1, -1):
		var dist: float = roads[0].pts[k].y - TZ0
		if dist > 100: break
		mh[k] = lerpf(2.6,mh[k],smoothstep(20,100,dist))
	roads[0].h = mh
	for ri in range(1, roads.size()):
		var r: Dictionary = roads[ri]
		if r.get("street", false): continue
		var rh: PackedFloat32Array = r.h
		var rp: PackedVector2Array = r.pts
		for e in [0, rp.size() - 1]:
			var bh := NAN
			var bd := 64.0
			for oi in roads.size():
				if oi == ri: continue
				var o: Dictionary = roads[oi]
				var op: PackedVector2Array = o.pts
				for k in op.size():
					var d := op[k].distance_squared_to(rp[e])
					if d < bd:
						bd = d; bh = o.h[k]
			if is_nan(bh): continue
			for k in mini(14, rp.size()):
				var idx: int = k if e == 0 else rp.size() - 1 - k
				rh[idx] = lerpf(bh, rh[idx], smoothstep(0, 14, k))
		if ri == 2:  # the lake road ends on the ice: a ramp down to it
			for k in 10:
				var idx := rp.size() - 1 - k
				rh[idx] = lerpf(ICE_Y - 0.2, rh[idx], smoothstep(0, 10, k))
		r.h = rh
	# carve: every grid vertex near a road takes the road's height
	var bestd := PackedFloat32Array()
	bestd.resize(H.size())
	bestd.fill(1e9)
	var besth := PackedFloat32Array()
	besth.resize(H.size())
	for r in roads:
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		for k in pts.size():
			var p := pts[k]
			var ci := int((p.x - TX0) / CS)
			var cj := int((p.y - TZ0) / CS)
			for j in range(maxi(0, cj - 3), mini(NZC, cj + 3) + 1):
				for i in range(maxi(0, ci - 3), mini(NXC, ci + 3) + 1):
					var d := Vector2(TX0 + i * CS - p.x, TZ0 + j * CS - p.y).length()
					var n := j * (NXC + 1) + i
					if d < bestd[n]:
						bestd[n] = d; besth[n] = rh[k]
	for n in H.size():
		if bestd[n] < 21.0:
			if town and town.keep_ground(TX0 + (n % (NXC + 1)) * CS, TZ0 + (n / (NXC + 1)) * CS): continue
			var cut := 0.2 * smoothstep(0,40,floori(float(n)/(NXC+1))*CS)
			H[n] = lerpf(besth[n] - cut, H[n], smoothstep(8.5, 21.0, bestd[n]))

func _stamp(x: float, z: float, r: float, bit: int) -> void:
	var i0 := int((x - r - TX0) / MRES)
	var i1 := int((x + r - TX0) / MRES)
	var j0 := int((z - r - TZ0) / MRES)
	var j1 := int((z + r - TZ0) / MRES)
	for j in range(maxi(0, j0), mini(MNZ - 1, j1) + 1):
		for i in range(maxi(0, i0), mini(MNX - 1, i1) + 1):
			var px := TX0 + (i + 0.5) * MRES - x
			var pz := TZ0 + (j + 0.5) * MRES - z
			if px * px + pz * pz <= r * r:
				mask[j * MNX + i] |= bit

func _rect(cx: float, cz: float, hx: float, hz: float, bit: int) -> void:
	for j in range(maxi(0, int((cz - hz - TZ0) / MRES)), mini(MNZ - 1, int((cz + hz - TZ0) / MRES)) + 1):
		for i in range(maxi(0, int((cx - hx - TX0) / MRES)), mini(MNX - 1, int((cx + hx - TX0) / MRES)) + 1):
			mask[j * MNX + i] |= bit

func _fill_mask() -> void:
	for r in roads:
		var w: float = r.w
		var pts: PackedVector2Array = r.pts
		for k in pts.size():
			_stamp(pts[k].x, pts[k].y, w + 0.5, M_ROAD)
			if k % 2 == 0: _stamp(pts[k].x, pts[k].y, w + 6.0, M_CLEAR)
	for p in pads:
		_rect(p[0], p[1], p[2], p[3], M_CLEAR)
	for j in range(int((LAKE.y - LB * 1.3 - TZ0) / MRES), int((LAKE.y + LB * 1.3 - TZ0) / MRES)):
		for i in range(int((LAKE.x - LA * 1.3 - TX0) / MRES), int((LAKE.x + LA * 1.3 - TX0) / MRES)):
			var x := TX0 + (i + 0.5) * MRES
			var z := TZ0 + (j + 0.5) * MRES
			var q := lake_q(x, z)
			if q < 1.2: mask[j * MNX + i] |= M_CLEAR
			if q < 1.15 and terrain(x, z) < ICE_Y: mask[j * MNX + i] |= M_ICE

# ---------- terrain and roads ----------
const NEAR_RANGE := 950.0
const TILE_C := 60          # 480 m tiles

func _terrain_color(x: float, z: float, h: float, sl: float) -> Color:
	if town:
		var tc = town.ground_color(x, z, h)
		if tc != null: return tc
	var c := World.color(x, z, h, sl)
	var m := mask_at(x, z)
	if m & M_CLEAR and not (m & M_ICE):
		c = c.lerp(_c(0xc6cbcf), 0.25) if World.winter(x, z) > 0.5 else c.lerp(_c(0x6a9a3e), 0.2)
	if lake_q(x, z) < 1.3 and h < ICE_Y + 1.0: c = c.lerp(_c(0x9aa7ad), 0.6)
	return c

## In 480 m tiles, each at two levels of detail like Norway's: every point near, every 2nd far.
func _terrain_mesh() -> void:
	var mat := Flora.terrain_mat()
	for tj in range(0, NZC, TILE_C):
		for ti in range(0, NXC, TILE_C):
			var i1 := mini(NXC, ti + TILE_C)
			var j1 := mini(NZC, tj + TILE_C)
			var near := _tile_mesh(ti, tj, i1, j1, 1)
			if near == null: continue
			var mi := MeshInstance3D.new()
			mi.mesh = near
			mi.material_override = mat
			root.add_child(mi)
			var far := _tile_mesh(ti, tj, i1, j1, 2)
			if far != null:
				City.vis(mi, NEAR_RANGE)
				var fm := MeshInstance3D.new()
				fm.mesh = far
				fm.material_override = mat
				fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(fm)
				City.vis_begin(fm, NEAR_RANGE)

func _tile_mesh(ti: int, tj: int, i1: int, j1: int, step: int) -> ArrayMesh:
	var s := NXC + 1
	var xs := []
	var zs := []
	var i := ti
	while i < i1:
		xs.append(i); i += step
	xs.append(i1)
	var j := tj
	while j < j1:
		zs.append(j); j += step
	zs.append(j1)
	var w := xs.size()
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for jj in zs:
		for ii in xs:
			var x: float = TX0 + ii * CS
			var z: float = TZ0 + jj * CS
			var h := H[jj * s + ii]
			var hx := H[jj * s + mini(NXC, ii + 1)] - H[jj * s + maxi(0, ii - 1)]
			var hz := H[mini(NZC, jj + 1) * s + ii] - H[maxi(0, jj - 1) * s + ii]
			var sl := maxf(absf(hx), absf(hz)) / (2 * CS)
			pos.append(Vector3(x, h, z))
			nrm.append(Vector3(-hx, 2 * CS, -hz).normalized())
			var tc := _terrain_color(x, z, h, sl)
			tc.a = 1.0 - (0.0 if (h < 2.6 or sl > 0.9 or mask_at(x, z) & M_CLEAR or (town and town.inside(x, z))) else World.forest(x, z) * (1.0 - 0.75 * World.tundra(x, z)))
			cols.append(tc)
	for r in zs.size() - 1:
		for c in w - 1:
			var a := r * w + c
			var b := a + 1
			var cc := a + w
			var d := cc + 1
			if pos[a].y < -8 and pos[b].y < -8 and pos[cc].y < -8 and pos[d].y < -8: continue
			if pos[cc].z > City.ZMIN + 0.5 and pos[a].z >= City.ZMIN - 0.5: continue
			idx.append_array([a, b, cc, b, d, cc])
	if idx.is_empty(): return null
	if step > 1:
		var edges := []
		for c in w - 1: edges.append([c, c + 1])
		for c in w - 1: edges.append([(zs.size() - 1) * w + c + 1, (zs.size() - 1) * w + c])
		for r in zs.size() - 1: edges.append([(r + 1) * w, r * w])
		for r in zs.size() - 1: edges.append([r * w + w - 1, (r + 1) * w + w - 1])
		for e in edges:
			var p0: Vector3 = pos[e[0]]
			var p1: Vector3 = pos[e[1]]
			if p0.y < -8 and p1.y < -8: continue
			var base := pos.size()
			pos.append_array([p0, p1, p1 - Vector3(0, 6, 0), p0 - Vector3(0, 6, 0)])
			nrm.append_array([nrm[e[0]], nrm[e[1]], nrm[e[1]], nrm[e[0]]])
			cols.append_array([cols[e[0]], cols[e[1]], cols[e[1]], cols[e[0]]])
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3, base, base + 2, base + 1, base, base + 3, base + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func _road_meshes() -> void:
	var asphalt := _c(0x646668)
	var bank := _c(0xdfe6ea)
	var yellow := _c(0xd8a92a)
	var white := _c(0xd8dcdc)
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var w: float = r.w
		var street: bool = r.get("street", false)
		var lift := 0.0 if not street else 0.004 * (ri % 6) - 0.01
		var surf := asphalt if not street else (_c(0x6e7175) if not r.get("path", false) else _c(0x8a8478))
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var dir := (b - a).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			var pa := (pts[maxi(0, k - 1)] - pts[mini(pts.size() - 1, k + 1)]).normalized()
			var na := Vector2(pa.y, -pa.x)
			var pb := (pts[k] - pts[mini(pts.size() - 1, k + 2)]).normalized()
			var nb := Vector2(pb.y, -pb.x)
			var ya := rh[k] + 0.12 + lift
			var yb := rh[k + 1] + 0.12 + lift
			var A0 := a + na * w; var A1 := a - na * w
			var B0 := b + nb * w; var B1 := b - nb * w
			ROAD.face([Vector3(A0.x, ya, A0.y), Vector3(B0.x, yb, B0.y), Vector3(B1.x, yb, B1.y), Vector3(A1.x, ya, A1.y)], Vector3.UP, surf)
			# snowbanks on both shoulders, sloping down into the terrain
			for sd in [1.0, -1.0]:
				var ea: Vector2 = a + na * w * sd
				var eb: Vector2 = b + nb * w * sd
				var oa: Vector2 = a + na * (w + (1.5 if street else 3.0)) * sd
				var ob: Vector2 = b + nb * (w + (1.5 if street else 3.0)) * sd
				if town and (town.keep_ground(oa.x, oa.y) or town.keep_ground(ea.x, ea.y)): continue
				ROAD.face([Vector3(ea.x, ya, ea.y), Vector3(eb.x, yb, eb.y), Vector3(ob.x, terrain(ob.x, ob.y) - 0.05, ob.y), Vector3(oa.x, terrain(oa.x, oa.y) - 0.05, oa.y)], Vector3.UP, bank)
			# Finnish lines: yellow dashes down the middle, white edge lines
			if street: continue
			if r.main and k % 3 == 0:
				var c0 := a + dir * 0.0
				var c1 := a + dir * 3.0
				_strip(c0, c1, nrm, 0.0, 0.08, ya + 0.02, yellow)
			_strip(a, b, nrm, w - 0.35, 0.08, ya + 0.02, white)
			_strip(a, b, nrm, -(w - 0.35), 0.08, ya + 0.02, white)
	# road signs
	_sign(Vector2(10, -2650), "KIRUNA  ←    E4  SUNDSVALL  →", Color("146344"), 0.0)
	_sign(Vector2(70, -560), "KUUSIJÄRVI  5", Color("1d4f9c"), 0.0)
	_sign(Vector2(46, -880), "KUUSIJÄRVI", Color("1d4f9c"), 0.0)
	_sign(Vector2(82, -1125), "LENTOKENTTÄ  →", Color("1d4f9c"), 0.0)
	_sign(Vector2(-60, -1012), "← JÄRVI", Color("1d4f9c"), PI / 2)
	_sign(Vector2(28, -1622), "← E8  NORJA / NORGE", Color("1d4f9c"), PI / 2)
	_sign(Vector2(-985, -1738), "NORGE", Color("1d4f9c"), PI / 2)

func _strip(a: Vector2, b: Vector2, n: Vector2, off: float, hw: float, y: float, colr: Color) -> void:
	var p0 := a + n * (off - hw); var p1 := a + n * (off + hw)
	var p2 := b + n * (off + hw); var p3 := b + n * (off - hw)
	ROAD.face([Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), Vector3(p3.x, y, p3.y)], Vector3.UP, colr)

## A road sign on a post with a Label3D face (both sides).
func _sign(p: Vector2, text: String, bg: Color, yaw: float) -> void:
	var y := ground(p.x, p.y)
	P.box(p.x - 0.06, y, p.y - 0.06, p.x + 0.06, y + 2.2, p.y + 0.06, _c(0x8a8f94))
	col.add_circle(p.x, p.y, 0.15, y - 1, y + 3)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.25 * text.length() + 0.5, 0.7, 0.06)
	board.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = bg
	board.material_override = m
	board.position = Vector3(p.x, y + 2.5, p.y)
	board.rotation.y = yaw
	root.add_child(board)
	for side in [0.0, PI]:
		var l := Label3D.new()
		l.text = text
		l.font_size = 64
		l.pixel_size = 0.0065
		l.outline_size = 0
		l.modulate = Color.WHITE
		l.position = Vector3(0, 0, 0.035).rotated(Vector3.UP, side)
		l.rotation.y = side
		board.add_child(l)

# ---------- bridge ----------
func _bridge() -> void:
	var deck := _c(0x55585c)
	var rail := _c(0x9a9d9f)
	var conc := _c(0x7d7a74)
	var z := City.ZMIN + 3.0
	while z > BRIDGE_Z1 - 4:
		var z2 := maxf(z - 2.5, BRIDGE_Z1 - 4)
		var y1 := bridge_y(BRIDGE_X, z)
		var y2 := bridge_y(BRIDGE_X, z2)
		var x0 := BRIDGE_X - BRIDGE_HW
		var x1 := BRIDGE_X + BRIDGE_HW
		P.face([Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y2, z2), Vector3(x0, y2, z2)], Vector3.UP, deck)
		P.face([Vector3(x0, y1 - 1.2, z), Vector3(x1, y1 - 1.2, z), Vector3(x1, y2 - 1.2, z2), Vector3(x0, y2 - 1.2, z2)], Vector3.DOWN, conc)
		for sx in [-1.0, 1.0]:
			var xe: float = BRIDGE_X + sx * BRIDGE_HW
			P.face([Vector3(xe, y1 - 1.2, z), Vector3(xe, y1, z), Vector3(xe, y2, z2), Vector3(xe, y2 - 1.2, z2)], Vector3(sx, 0, 0), conc)
			var xr: float = xe - sx * 0.3
			P.box(xr - 0.08, y1, z2, xr + 0.08, y1 + 1.1, z, rail)
			P.box(xr - 0.12, y1 + 1.0, z2, xr + 0.12, y1 + 1.15, z, rail)
			col.add_box(xr - 0.3, z2, xr + 0.3, z, -3.0, maxf(y1, y2) + 1.15)
		# centre line and piers
		P.box(BRIDGE_X - 0.08, y1 + 0.01, z2, BRIDGE_X + 0.08, y1 + 0.02, z - 2.5, _c(0xd8a92a))
		if int(absf(z)) % 25 < 3 and z < City.ZMIN - 10 and z > BRIDGE_Z1 + 10:
			P.box(BRIDGE_X - 3, -6, z - 2, BRIDGE_X + 3, y1 - 1.2, z, conc)
		z = z2

# ---------- the frozen lake ----------
func _lake_props() -> void:
	# ice: a fan over the wobbly ellipse, a little bigger than the shoreline so the banks clip it
	var ice := GeoBuilder.new()
	var segs := 96
	var cI := _c(0xe4ebf0)     # snow lying on the ice
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var r0 := 1.17 * (1.0 + 0.1 * sin(3 * a0 + 0.4) + 0.06 * sin(5 * a0 + 1.7))
		var r1 := 1.17 * (1.0 + 0.1 * sin(3 * a1 + 0.4) + 0.06 * sin(5 * a1 + 1.7))
		var p0 := Vector3(LAKE.x + cos(a0) * LA * r0, ICE_Y, LAKE.y + sin(a0) * LB * r0)
		var p1 := Vector3(LAKE.x + cos(a1) * LA * r1, ICE_Y, LAKE.y + sin(a1) * LB * r1)
		ice.face([Vector3(LAKE.x, ICE_Y, LAKE.y), p0, p1], Vector3.UP, cI)
	_add(ice.to_mesh(), Flora.terrain_mat(), false)
	# snow drifts and a ploughed ice road loop
	var drift := _c(0xe9f0f4)
	for k in 26:
		var a := R.next() * TAU
		var rr := sqrt(R.next()) * 0.85
		var cx := LAKE.x + cos(a) * LA * rr
		var cz := LAKE.y + sin(a) * LB * rr
		var sx := 8 + R.next() * 26
		var sz := 5 + R.next() * 14
		P.face([Vector3(cx - sx, ICE_Y + 0.03, cz - sz), Vector3(cx + sx, ICE_Y + 0.03, cz - sz * 0.6), Vector3(cx + sx * 0.8, ICE_Y + 0.03, cz + sz), Vector3(cx - sx * 0.7, ICE_Y + 0.03, cz + sz * 0.8)], Vector3.UP, drift)
	var dark := _c(0x8eb3c8)
	for k in 72:
		var a0 := TAU * k / 72
		var a1 := TAU * (k + 1) / 72
		var ra := 0.6
		var p0 := Vector2(LAKE.x + cos(a0) * LA * ra, LAKE.y + sin(a0) * LB * ra)
		var p1 := Vector2(LAKE.x + cos(a1) * LA * ra, LAKE.y + sin(a1) * LB * ra)
		var nn := (p1 - p0).normalized()
		_strip_to(P, p0, p1, Vector2(-nn.y, nn.x), 4.0, ICE_Y + 0.02, dark)
	# a ski track (latu) further out: two pairs of grooves pressed into the snow, and a skating lane
	var groove := _c(0xb4c4d0)
	var lane := _c(0xd4dee6)
	for k in 120:
		var a0 := TAU * k / 120
		var a1 := TAU * (k + 1) / 120
		var ra := 0.8 + 0.04 * sin(a0 * 4.0)
		var rb := 0.8 + 0.04 * sin(a1 * 4.0)
		var p0 := Vector2(LAKE.x + cos(a0) * LA * ra, LAKE.y + sin(a0) * LB * ra)
		var p1 := Vector2(LAKE.x + cos(a1) * LA * rb, LAKE.y + sin(a1) * LB * rb)
		ski_loop.append(p0)
		var nn := (p1 - p0).normalized()
		var side := Vector2(-nn.y, nn.x)
		_strip_to(P, p0 + side * 2.6, p1 + side * 2.6, side, 1.1, ICE_Y + 0.04, lane)
		for e: float in [-1.6, -1.2, -0.2, 0.2]:
			_strip_to(P, p0 + side * e, p1 + side * e, side, 0.05, ICE_Y + 0.05, groove)
	ski_loop.append(ski_loop[0])
	# ice-fishing hut with holes around it
	var hx := LAKE.x - 30
	var hz := LAKE.y - 20
	_cabin(hx, hz, 2.4, 2.0, 2.1, _c(0x8b2b22), ICE_Y, true)
	for k in 5:
		var a := R.next() * TAU
		var dd := 4 + R.next() * 6
		_hole(hx + cos(a) * dd, hz + sin(a) * dd, 0.35)
	# the sauna on the shore, a jetty out onto the ice and a swimming hole (avanto)
	var ang := atan2((-1035.0 - LAKE.y) / LB, (-150.0 - LAKE.x) / LA) + 0.35
	var f := 1.0 + 0.1 * sin(3 * ang + 0.4) + 0.06 * sin(5 * ang + 1.7)
	var sp := Vector2(LAKE.x + cos(ang) * LA * f * 1.3, LAKE.y + sin(ang) * LB * f * 1.3)
	var sy := terrain(sp.x, sp.y)
	_cabin(sp.x, sp.y, 4.0, 3.2, 2.6, _c(0x4a3324), sy, true)
	P.box(sp.x + 1.0, sy + 2.6, sp.y - 0.5, sp.x + 1.5, sy + 4.4, sp.y, _c(0x2b2b2b))  # stove chimney
	_smoke(Vector3(sp.x + 1.25, sy + 4.5, sp.y - 0.25))
	var into := (LAKE - sp).normalized()
	var j0 := sp + into * 5.0
	var j1 := sp + into * 26.0
	_strip_to(P, j0, j1, Vector2(-into.y, into.x), 0.9, maxf(sy, ICE_Y) - 0.2 + 0.4, _c(0x7a5c40))
	var av := sp + into * 29.0
	_hole(av.x, av.y, 1.6)
	P.box(av.x - 0.5, ICE_Y, av.y - 1.6, av.x - 0.45, ICE_Y + 1.0, av.y - 1.5, _c(0xc0c4c8))
	P.box(av.x + 0.45, ICE_Y, av.y - 1.6, av.x + 0.5, ICE_Y + 1.0, av.y - 1.5, _c(0xc0c4c8))
	places.append(["Sauna", sp.x, sp.y, 40.0, "Kuusijärvi lake"])

func _strip_to(B: GeoBuilder, a: Vector2, b: Vector2, n: Vector2, hw: float, y: float, colr: Color) -> void:
	var p0 := a + n * hw; var p1 := a - n * hw; var p2 := b - n * hw; var p3 := b + n * hw
	B.face([Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), Vector3(p3.x, y, p3.y)], Vector3.UP, colr)

func _hole(x: float, z: float, r: float) -> void:
	var c := _c(0x10202c)
	for k in 12:
		var a0 := TAU * k / 12
		var a1 := TAU * (k + 1) / 12
		P.face([Vector3(x, ICE_Y + 0.04, z), Vector3(x + cos(a0) * r, ICE_Y + 0.04, z + sin(a0) * r), Vector3(x + cos(a1) * r, ICE_Y + 0.04, z + sin(a1) * r)], Vector3.UP, c)

## A small log cabin with a snowy pitched roof, a door and one lit window.
func _cabin(x: float, z: float, hw: float, hd: float, wh: float, wall: Color, y: float, lit: bool) -> void:
	WALL.box(x - hw, y - 0.5, z - hd, x + hw, y + wh, z + hd, wall)
	WALL.gable(x - hw, z - hd, x + hw, z + hd, y + wh, hw * 0.55, 0.35, _c(0xe8eef2), wall, false)
	WIN.box(x - 0.45, y + 0.0, z + hd, x + 0.45, y + 1.9, z + hd + 0.05, Color(_c(0x3a2a1c), 0.0))
	WIN.box(x + hw * 0.45, y + 1.0, z + hd, x + hw * 0.45 + 0.7, y + 1.7, z + hd + 0.06, Color(_c(0x2c3a48), 1.0 if lit else 0.0))
	col.add_box(x - hw, z - hd, x + hw, z + hd, y - 1, y + wh + hw * 0.55)

# ---------- the village ----------
func _house(x: float, z: float, w: float, d: float, storeys: float, wall: Color, face_x: bool) -> void:
	# w runs along the street; the long side faces the street
	var hx := w / 2 if not face_x else d / 2
	var hz := d / 2 if not face_x else w / 2
	var y := ground(x, z) - 0.3
	var wh := 3.0 * storeys
	var trim := _c(0xf2efe8)
	wall = City.finish(wall, "boards")
	WALL.box(x - hx, y, z - hz, x + hx, y + 0.6, z + hz, City.finish(_c(0x6f6f6c), "stone"))           # plinth
	WALL.box(x - hx + 0.05, y + 0.6, z - hz + 0.05, x + hx - 0.05, y + wh, z + hz - 0.05, wall)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var px: float = x + cx * hx
			var pz: float = z + cz * hz
			WALL.box(px - 0.12, y + 0.6, pz - 0.12, px + 0.12, y + wh, pz + 0.12, trim)
	var roof := _c(0xe9eff3) if R.next() < 0.75 else _c(0x3b3d40)
	WALL.gable(x - hx, z - hz, x + hx, z + hz, y + wh, minf(hx, hz) * 0.75, 0.5, roof, wall, hx > hz)
	# fascia boards under the snow
	WALL.box(x - hx - 0.5, y + wh - 0.4, z - hz - 0.5, x + hx + 0.5, y + wh - 0.25, z + hz + 0.5, _c(0x2c2e30))
	var chx: float = x + hx * 0.4 * (1 if R.next() < 0.5 else -1)
	WALL.box(chx - 0.35, y + wh, z - 0.35, chx + 0.35, y + wh + minf(hx, hz) * 0.75 + 0.9, z + 0.35, _c(0x8a4a3a))
	# windows on every wall, white frames, some lit
	for side in 4:
		var along: float = 2.0 * (hx if side < 2 else hz)
		var cnt := maxi(1, int(along / 3.2))
		for k in cnt:
			var t := (k + 0.5) / cnt - 0.5
			for fl in int(ceil(storeys)):
				var wy := y + 1.4 + fl * 3.0
				if wy + 1.3 > y + wh: continue
				var lit := 1.0 if R.next() < 0.55 else 0.0
				var gc := Color(_c(0x34414d), lit)
				match side:
					0: _window(Vector3(x + t * along, wy, z + hz), Vector3(0, 0, 1), gc, trim)
					1: _window(Vector3(x + t * along, wy, z - hz), Vector3(0, 0, -1), gc, trim)
					2: _window(Vector3(x + hx, wy, z + t * along), Vector3(1, 0, 0), gc, trim)
					3: _window(Vector3(x - hx, wy, z + t * along), Vector3(-1, 0, 0), gc, trim)
	col.add_box(x - hx - 0.2, z - hz - 0.2, x + hx + 0.2, z + hz + 0.2, y - 1, y + wh + minf(hx, hz) * 0.75)
	_house_front(x, z, hx, hz, y, wh, trim, chx, face_x)

## The lived-in bits of a Finnish village house in winter: the door with its steps and lamp, a
## kicksled (potkukelkka) and a snow shovel by the door, logs under the eaves, a flag pole, a
## ploughed path to the street, smoke from the chimney. From a hash of the spot (the shared
## random stream is left alone, so nothing else moves).
func _house_front(x: float, z: float, hx: float, hz: float, y: float, wh: float, trim: Color, chx: float, face_x: bool) -> void:
	var hs := absi(hash(Vector2i(int(x * 10.0), int(z * 10.0))))
	# the street is to the east or west of the village houses (TOWN.x is the main road)
	var out := Vector3(1, 0, 0) if x < TOWN.x else Vector3(-1, 0, 0)
	var along := Vector3(0, 0, 1)
	var half := hx
	var side_half := hz
	if not face_x:
		out = Vector3(0, 0, 1) if z < TOWN.y else Vector3(0, 0, -1)
		along = Vector3(1, 0, 0)
		half = hz
		side_half = hx
	var dc := Vector3(x, y + 0.6, z) + out * half + along * (side_half * 0.4 * (1.0 if hs % 2 else -1.0))
	var doorc: Color = [_c(0x6a4a30), _c(0x2f4a3a), _c(0x24456e), trim][hs % 4]
	var d0 := dc - along * 0.5 + out * 0.02
	var d1 := dc + along * 0.5 + out * 0.1
	WALL.box(minf(d0.x, d1.x), dc.y, minf(d0.z, d1.z), maxf(d0.x, d1.x), dc.y + 2.05, maxf(d0.z, d1.z), doorc)
	var f0 := dc - along * 0.62 + out * 0.01
	var f1 := dc + along * 0.62 + out * 0.08
	WALL.box(minf(f0.x, f1.x), dc.y + 2.05, minf(f0.z, f1.z), maxf(f0.x, f1.x), dc.y + 2.2, maxf(f0.z, f1.z), trim)
	# steps with a little roof (lippa) over them
	for k in 3:
		var s0 := dc - along * 0.75 + out * (0.0)
		var s1 := dc + along * 0.75 + out * (1.2 - k * 0.35)
		WALL.box(minf(s0.x, s1.x), y + k * 0.2, minf(s0.z, s1.z), maxf(s0.x, s1.x), y + (k + 1) * 0.2, maxf(s0.z, s1.z), _c(0x8a8580))
	var r0 := dc - along * 0.9 + Vector3(0, 2.4, 0)
	var r1 := dc + along * 0.9 + out * 1.1 + Vector3(0, 2.5, 0)
	WALL.box(minf(r0.x, r1.x), r0.y, minf(r0.z, r1.z), maxf(r0.x, r1.x), r1.y, maxf(r0.z, r1.z), _c(0xe9eff3))
	var lp := dc + along * 0.85 + out * 0.12
	P.box(lp.x - 0.09, dc.y + 1.75, lp.z - 0.09, lp.x + 0.09, dc.y + 2.05, lp.z + 0.09, _c(0x2b2b2b))
	WIN.box(lp.x - 0.06, dc.y + 1.79, lp.z - 0.06, lp.x + 0.06, dc.y + 1.98, lp.z + 0.06, Color(_c(0xffe2a8), 1.0))
	# a kicksled parked by the steps
	var ks := dc + out * 1.9 - along * 1.4
	var gy := ground(ks.x, ks.z)
	var sl := Vector3(ks.x, gy, ks.z)
	for e in [-0.22, 0.22]:
		Props.bar(P, sl + along * e - out * 0.7 + Vector3(0, 0.03, 0), sl + along * e + out * 0.5 + Vector3(0, 0.03, 0), 0.012, Props.STEEL)
		Props.bar(P, sl + along * e + out * 0.15, sl + along * e + out * 0.25 + Vector3(0, 1.0, 0), 0.015, _c(0x2a2a2a))
	Props.bar(P, sl - along * 0.25 + out * 0.25 + Vector3(0, 1.0, 0), sl + along * 0.25 + out * 0.25 + Vector3(0, 1.0, 0), 0.015, _c(0x2a2a2a))
	P.box(sl.x - 0.2 + out.x * -0.1, gy + 0.45, sl.z - 0.2, sl.x + 0.2 + out.x * -0.1, gy + 0.5, sl.z + 0.2, _c(0x8a3a2a))
	# the snow shovel leaning on the wall, logs stacked under the eaves on the gable
	var sh := dc + along * 1.3 + out * 0.15
	Props.bar(P, Vector3(sh.x, y, sh.z) + out * 0.3, Vector3(sh.x, y + 1.3, sh.z), 0.015, _c(0x6a4a30))
	P.box(sh.x - 0.2 + out.x * 0.25, y, sh.z - 0.2, sh.x + 0.2 + out.x * 0.35, y + 0.35, sh.z + 0.2, _c(0x2a5aa8) if hs % 3 else _c(0xd8302a))
	# (along the gable: a long stack half the house's depth)
	var lg := Vector3(x, y, z) + along * (side_half + 0.5)
	var lh := out * half * 0.6 + along * 0.4
	var la := lg - lh
	var lb := lg + lh
	P.box(minf(la.x, lb.x), y, minf(la.z, lb.z), maxf(la.x, lb.x), y + 1.1, maxf(la.z, lb.z), _c(0x9a7650))
	var le := lg + along * 0.41
	var lq := out * half * 0.6
	P.box(minf(le.x - lq.x, le.x + lq.x) - 0.01, y + 0.05, minf(le.z - lq.z, le.z + lq.z) - 0.01, maxf(le.x - lq.x, le.x + lq.x) + 0.01, y + 1.05, maxf(le.z - lq.z, le.z + lq.z) + 0.01, _c(0xc8a878))
	P.box(minf(la.x, lb.x) - 0.05, y + 1.1, minf(la.z, lb.z) - 0.05, maxf(la.x, lb.x) + 0.05, y + 1.25, maxf(la.z, lb.z) + 0.05, _c(0xeef2f4))
	# a ploughed path from the steps to the street
	var pa := Vector2(dc.x, dc.z) + Vector2(out.x, out.z) * 1.4
	var pb := pa + Vector2(out.x, out.z) * 9.0
	for k in 5:
		var q0 := pa.lerp(pb, k / 5.0)
		var q1 := pa.lerp(pb, (k + 1) / 5.0)
		var qy := ground(q0.x, q0.y) + 0.03
		DEC_ROAD(q0, q1, 0.6, qy)
	# the flag pole in the yard, the Finnish flag up on a third of the houses
	if hs % 3 == 0:
		var fp := Vector3(x, y, z) + out * (half + 4.5) - along * (side_half + 1.5)
		var fy := ground(fp.x, fp.z)
		Props.cyl(P, Vector3(fp.x, fy, fp.z), 0.05, 8.0, _c(0xf2f2ee), 6)
		var fl := Vector3(fp.x, fy + 7.9, fp.z)
		P.face([fl, fl + along * 1.6, fl + along * 1.6 - Vector3(0, 1.0, 0), fl - Vector3(0, 1.0, 0)], out, _c(0xf4f4f4))
		P.face([fl + along * 0.45 + out * 0.005, fl + along * 0.75 + out * 0.005, fl + along * 0.75 - Vector3(0, 1.0, 0) + out * 0.005, fl + along * 0.45 - Vector3(0, 1.0, 0) + out * 0.005], out, _c(0x1d3f8a))
		P.face([fl - Vector3(0, 0.38, 0) + out * 0.006, fl + along * 1.6 - Vector3(0, 0.38, 0) + out * 0.006, fl + along * 1.6 - Vector3(0, 0.62, 0) + out * 0.006, fl - Vector3(0, 0.62, 0) + out * 0.006], out, _c(0x1d3f8a))
	# a snowman in the front yard of every fourth house, a sled left beside him
	if hs % 4 == 1:
		var sm := Vector3(x, 0, z) + out * (half + 4.0) + along * (side_half * 0.5)
		sm.y = ground(sm.x, sm.z)
		Props.snowman(P, sm, atan2(out.x, out.z))
		P.box(sm.x + 0.8, sm.y, sm.z - 0.3, sm.x + 1.6, sm.y + 0.12, sm.z + 0.3, _c(0xd8302a))
	# wood smoke from one chimney in three
	if hs % 3 != 1: _smoke(Vector3(chx, y + wh + minf(hx, hz) * 0.75 + 1.0, z))

## Bins, benches, electricity cabinets, bollards, snow heaps and snowmen along the streets of Åbo
## and through Kuusijärvi, and a bus stop and a recycling station in the village.
func _furnish() -> void:
	var blocked := func(q: Vector2) -> bool:
		if not contains(q.x, q.y) or mask_at(q.x, q.y) & (M_ROAD | M_PAD): return true
		if town and (town.built_at(q.x, q.y) or town.keep_ground(q.x, q.y)): return true
		var gy := ground(q.x, q.y)
		if gy < 1.0 or absf(ground(q.x + 1.0, q.y) - gy) > 0.6: return true
		return col.hits(q.x, q.y, gy + 0.6, 0.5)
	var take := func(r) -> bool:
		if r.get("street", false): return not r.get("path", false)
		var pts: PackedVector2Array = r.pts
		for k in range(0, pts.size(), 6):
			if pts[k].distance_to(TOWN) < 140.0: return true
		return false
	var spots := Props.kerb_parking(roads, func(r): return r.get("street", false) and not r.get("path", false), blocked)
	parked.append_array(spots)
	var blocked0 := blocked
	blocked = func(q: Vector2) -> bool:
		for c in spots:
			if Vector2(c[0], c[1]).distance_to(q) < 3.2: return true
		return blocked0.call(q)
	var n := Props.street_furniture(P, col, roads, func(r): return r.get("street", false) and not r.get("path", false), Callable(self, "ground"), blocked, true, WIN)
	n += Props.street_furniture(P, col, roads, func(r): return take.call(r) and not r.get("street", false), Callable(self, "ground"), blocked, true)
	print("  north: %d bits of street furniture" % n)
	# the village bus stop on the main road, the recycling containers by the shop corner
	var bs := Vector3(TOWN.x + 9.0, 0, TOWN.y - 60.0)
	bs.y = ground(bs.x, bs.z)
	if not blocked.call(Vector2(bs.x, bs.z)):
		Props.bus_stop(P, WIN, bs, -PI / 2)
		col.add_box(bs.x - 0.8, bs.z - 1.5, bs.x + 0.8, bs.z + 1.5, bs.y, bs.y + 2.4)
	var rc := Vector3(TOWN.x - 14.0, 0, TOWN.y + 40.0)
	rc.y = ground(rc.x, rc.z)
	if not blocked.call(Vector2(rc.x, rc.z)):
		Props.recycling(P, rc, PI / 2)
		col.add_box(rc.x - 1.0, rc.z - 5.8, rc.x + 1.0, rc.z + 5.8, rc.y, rc.y + 2.0)

## A strip of ploughed snow (darker, packed) from a to b at height y.
func DEC_ROAD(a: Vector2, b: Vector2, hw: float, y: float) -> void:
	var n := (b - a).normalized().orthogonal() * hw
	ROAD.face([Vector3(a.x + n.x, y, a.y + n.y), Vector3(b.x + n.x, y, b.y + n.y), Vector3(b.x - n.x, y, b.y - n.y), Vector3(a.x - n.x, y, a.y - n.y)], Vector3.UP, _c(0xc8ccd0))

func _window(c: Vector3, n: Vector3, glass: Color, trim: Color) -> void:
	var t := Vector3(n.z, 0, -n.x) if absf(n.x) > 0.5 else Vector3(1, 0, 0)
	if absf(n.x) > 0.5: t = Vector3(0, 0, 1)
	var hw := 0.55
	var hh := 0.65
	var a := c - t * (hw + 0.12) + n * 0.02
	var b := c + t * (hw + 0.12) + n * 0.1
	WALL.box(minf(a.x, b.x), c.y - hh - 0.12, minf(a.z, b.z), maxf(a.x, b.x), c.y + hh + 0.12, maxf(a.z, b.z), trim)
	var g0 := c - t * hw + n * 0.1
	var g1 := c + t * hw + n * 0.13
	WIN.box(minf(g0.x, g1.x), c.y - hh, minf(g0.z, g1.z), maxf(g0.x, g1.x), c.y + hh, maxf(g0.z, g1.z), glass)
	# cross bar
	var m0 := c - t * hw + n * 0.13
	var m1 := c + t * hw + n * 0.15
	WALL.box(minf(m0.x, m1.x), c.y - 0.04, minf(m0.z, m1.z), maxf(m0.x, m1.x), c.y + 0.04, maxf(m0.z, m1.z), trim)
	# December in Finland: a candle bridge (kynttelikkö) on the sill or a paper star hanging in
	# the window, glowing at night; and snow lying on the sill
	var hs := absi(hash(Vector3i(int(c.x * 10.0), int(c.y * 10.0), int(c.z * 10.0))))
	var lit := Color(_c(0xffd890), 1.0)
	if hs % 3 == 0:
		for k in 7:
			var u := (k - 3) / 3.0
			var lp := c + t * u * 0.4 + n * 0.17 + Vector3(0, -hh + 0.12 + (1.0 - u * u) * 0.22, 0)
			WIN.box(lp.x - 0.025, lp.y, lp.z - 0.025, lp.x + 0.025, lp.y + 0.07, lp.z + 0.025, lit)
		var b0 := c - t * 0.45 + n * 0.16
		var b1 := c + t * 0.45 + n * 0.19
		P.box(minf(b0.x, b1.x), c.y - hh + 0.02, minf(b0.z, b1.z), maxf(b0.x, b1.x), c.y - hh + 0.1, maxf(b0.z, b1.z), _c(0x2a2a2a))
	elif hs % 3 == 1:
		var sq := c + n * 0.18 + Vector3(0, 0.15, 0)
		WIN.box(sq.x - 0.16, sq.y - 0.16, sq.z - 0.16, sq.x + 0.16, sq.y + 0.16, sq.z + 0.16, lit)
	var s0 := c - t * (hw + 0.14) + n * 0.02
	var s1 := c + t * (hw + 0.14) + n * 0.3
	P.box(minf(s0.x, s1.x), c.y - hh - 0.16, minf(s0.z, s1.z), maxf(s0.x, s1.x), c.y - hh - 0.08, maxf(s0.z, s1.z), _c(0xeef3f6))

func _town() -> void:
	var palette := [0x8b2b22, 0x8b2b22, 0x9a3324, 0xd6b25c, 0xe6e1d4, 0x9db7c8, 0x7f8f74]
	# houses along the main road through the village and along the cross street
	var spots := []
	for zz in [-1110.0, -1085.0, -1060.0, -1035.0, -965.0, -940.0, -915.0, -890.0]:
		spots.append([TOWN.x - 22 + R.next() * 3, zz, true])
		spots.append([TOWN.x + 24 + R.next() * 3, zz, true])
	for xx in [-80.0, -50.0, -20.0, 105.0, 175.0, 205.0]:
		spots.append([xx, TOWN.y - 22, false])
	for xx in [-80.0, -45.0, 200.0]:
		spots.append([xx, TOWN.y + 22, false])
	for s in spots:
		var w := 9.0 + R.next() * 4
		var d := 6.5 + R.next() * 2
		var st := 1.0 if R.next() < 0.6 else 1.5
		_house(s[0], s[1], w, d, st, _c(R.pick(palette)), s[2])
		if R.next() < 0.6:  # a parked car in the yard, between the house and the street
			if s[2]:
				# At the south bend a front driveway can land on Road 51.
				# Use the back yard instead when the car would occupy the road.
				var offset := 9.5 if s[0] < TOWN.x else -9.5
				var z: float = s[1] + 1.0
				for dz in [-2,0,2]:
					if mask_at(s[0]+offset,z+dz) & M_ROAD:
						offset = -offset
						break
				parked.append([s[0]+offset, z, 0.0 if R.next() < 0.5 else PI])
			else:
				parked.append([s[0] + 1.0, s[1] + (9.5 if s[1] < TOWN.y else -9.5), PI / 2])
	# the white wooden church with its steeple
	var cx := 150.0
	var cz := TOWN.y + 40.0
	var cy := ground(cx, cz) - 0.3
	var white := _c(0xf0ede6)
	var black := _c(0x2a2b2e)
	WALL.box(cx - 8, cy, cz - 13, cx + 8, cy + 8, cz + 13, white)
	WALL.gable(cx - 8, cz - 13, cx + 8, cz + 13, cy + 8, 7.0, 0.6, black, white, false)
	WALL.box(cx - 3.5, cy, cz - 21, cx + 3.5, cy + 17, cz - 13, white)
	WALL.pyramid(cx, cz - 17, 3.9, cy + 17, 11.0, black)
	WALL.box(cx - 0.12, cy + 28, cz - 17.12, cx + 0.12, cy + 30.5, cz - 16.88, _c(0xc9a24a))
	WALL.box(cx - 0.7, cy + 29.3, cz - 17.06, cx + 0.7, cy + 29.5, cz - 16.94, _c(0xc9a24a))
	for k in 4:
		_window(Vector3(cx - 8, cy + 3.5, cz - 8 + k * 5.3), Vector3(-1, 0, 0), Color(_c(0x3d4d63), 1.0), white)
		_window(Vector3(cx + 8, cy + 3.5, cz - 8 + k * 5.3), Vector3(1, 0, 0), Color(_c(0x3d4d63), 1.0), white)
	WIN.box(cx - 1.0, cy, cz - 21.12, cx + 1.0, cy + 3.0, cz - 21.0, Color(_c(0x5a3a22), 0.0))
	col.add_box(cx - 8, cz - 13, cx + 8, cz + 13, cy - 1, cy + 15)
	col.add_box(cx - 3.5, cz - 21, cx + 3.5, cz - 13, cy - 1, cy + 28)
	places.append(["Kuusijärvi church", cx, cz, 35.0, "Kuusijärvi"])
	# the village shop
	var sx := 10.0
	var sz := TOWN.y - 30.0
	var sy := ground(sx, sz) - 0.3
	WALL.box(sx - 14, sy, sz - 9, sx + 14, sy + 5, sz + 9, _c(0xd9cfa8))
	WALL.box(sx - 14.5, sy + 5, sz - 9.5, sx + 14.5, sy + 5.6, sz + 9.5, _c(0x3a3c40))
	WIN.box(sx - 12, sy + 0.4, sz + 9, sx + 12, sy + 3.2, sz + 9.08, Color(_c(0x3a4b5a), 1.0))
	var sign := Label3D.new()
	sign.text = "KYLÄKAUPPA"
	sign.font_size = 96
	sign.pixel_size = 0.012
	sign.modulate = Color("e8352a")
	sign.outline_size = 8
	sign.outline_modulate = Color.WHITE
	sign.position = Vector3(sx, sy + 4.1, sz + 9.12)
	root.add_child(sign)
	col.add_box(sx - 14, sz - 9, sx + 14, sz + 9, sy - 1, sy + 5.6)
	for k in 4: parked.append([sx - 9 + k * 6, sz + 15, 0.0 if k % 2 else PI])
	places.append(["Kyläkauppa", sx, sz, 30.0, "Kuusijärvi"])
	# street lamps through the village
	var q := -1130.0
	while q < -870.0:
		_lamp(Vector2(TOWN.x + 6.5, q))
		q += 32.0
	for xx in [-90.0, -30.0, 100.0, 160.0, 220.0]:
		_lamp(Vector2(xx, TOWN.y - 6))

func _lamp(p: Vector2) -> void:
	var y := ground(p.x, p.y)
	P.box(p.x - 0.07, y, p.y - 0.07, p.x + 0.07, y + 6.5, p.y + 0.07, _c(0x5a5e62))
	WIN.box(p.x - 0.25, y + 6.3, p.y - 0.25, p.x + 0.25, y + 6.55, p.y + 0.25, Color(_c(0x9a9a90), 1.0))
	col.add_circle(p.x, p.y, 0.15, y - 1, y + 7)
	lamp_lights.append(Vector3(p.x, y + 6.0, p.y))

# ---------- gas station ----------
func _gas_station() -> void:
	var gx := GAS.x
	var gz := GAS.y
	var gy := ground(gx, gz)
	var white := _c(0xeeeeea)
	var green := _c(0x1f7a46)
	# canopy on four pillars
	for px in [-10.0, 10.0]:
		for pz in [-7.0, 7.0]:
			P.box(gx + px - 0.3, gy, gz + pz - 0.3, gx + px + 0.3, gy + 5.2, gz + pz + 0.3, white)
			col.add_box(gx + px - 0.35, gz + pz - 0.35, gx + px + 0.35, gz + pz + 0.35, gy - 1, gy + 5.2)
	P.box(gx - 13, gy + 5.2, gz - 9, gx + 13, gy + 6.4, gz + 9, white)
	P.box(gx - 13.05, gy + 5.4, gz - 9.05, gx + 13.05, gy + 6.0, gz + 9.05, green)
	WIN.box(gx - 12, gy + 5.15, gz - 8, gx + 12, gy + 5.2, gz + 8, Color(_c(0xdedcd0), 1.0))  # lights under the canopy
	# two pump islands
	for ix in [-4.5, 4.5]:
		var px: float = gx + ix
		P.box(px - 0.8, gy, gz - 5, px + 0.8, gy + 0.2, gz + 5, _c(0xb8b8b4))
		col.add_box(px - 0.8, gz - 5, px + 0.8, gz + 5, gy - 1, gy + 0.2)
		for pz in [-2.5, 2.5]:
			var pzz: float = gz + pz
			P.box(px - 0.4, gy + 0.2, pzz - 0.6, px + 0.4, gy + 2.0, pzz + 0.6, green)
			WIN.box(px - 0.42, gy + 1.3, pzz - 0.4, px + 0.42, gy + 1.7, pzz + 0.4, Color(_c(0x203040), 1.0))
			col.add_box(px - 0.45, pzz - 0.65, px + 0.45, pzz + 0.65, gy - 1, gy + 2.0)
			pumps.append(Vector2(px, pzz))
	# shop
	var sx := gx + 22
	WALL.box(sx - 5, gy, gz - 9, sx + 5, gy + 4, gz + 9, white)
	WALL.box(sx - 5.3, gy + 4, gz - 9.3, sx + 5.3, gy + 4.5, gz + 9.3, green)
	WIN.box(sx - 5.08, gy + 0.5, gz - 7, sx - 5.0, gy + 3.0, gz + 7, Color(_c(0x3a4b5a), 1.0))
	col.add_box(sx - 5, gz - 9, sx + 5, gz + 9, gy - 1, gy + 4.5)
	for t in [["HUOLTO", Vector3(gx, gy + 5.7, gz + 9.1), 0.0], ["HUOLTO", Vector3(gx, gy + 5.7, gz - 9.1), PI], ["HUOLTO", Vector3(gx - 13.1, gy + 5.7, gz), -PI / 2]]:
		var l := Label3D.new()
		l.text = t[0]
		l.font_size = 96
		l.pixel_size = 0.009
		l.modulate = Color.WHITE
		l.position = t[1]
		l.rotation.y = t[2]
		root.add_child(l)
	# price sign by the road
	var ps := Vector2(gx - 30, gz + 18)
	var py := ground(ps.x, ps.y)
	P.box(ps.x - 0.15, py, ps.y - 0.15, ps.x + 0.15, py + 6, ps.y + 0.15, _c(0x8a8f94))
	P.box(ps.x - 0.25, py + 4, ps.y - 1.6, ps.x + 0.25, py + 7.6, ps.y + 1.6, green)
	col.add_circle(ps.x, ps.y, 0.3, py - 1, py + 8)
	for side in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "HUOLTO\n95E10  1,899\n98E5   1,999\nDIESEL 1,789"
		l.font_size = 64
		l.pixel_size = 0.0075
		l.modulate = Color.WHITE
		l.position = Vector3(ps.x + side * 0.27, py + 5.8, ps.y)
		l.rotation.y = side * PI / 2
		root.add_child(l)
	parked.append([gx - 4.5 + 2.2, gz + 2.5, 0.0])
	parked.append([sx - 9, gz + 6, PI / 2])

# ---------- airfield ----------
func _airfield() -> void:
	var ay: float = pads[2][5]
	var asphalt := _c(0x34373b)
	var white := _c(0xe8e8e4)
	var y := ay + 0.06
	var rx0 := AIR.x - 350.0
	var rx1 := AIR.x + 350.0
	# runway with threshold stripes, centreline and numbers
	P.top(rx0, RUNWAY_Z - 15, rx1, RUNWAY_Z + 15, y, asphalt)
	var x := rx0 + 40.0
	while x < rx1 - 50:
		P.top(x, RUNWAY_Z - 0.3, x + 18, RUNWAY_Z + 0.3, y + 0.01, white)
		x += 32.0
	for k in 6:
		var zz := RUNWAY_Z - 12 + k * 4.4
		P.top(rx0 + 4, zz, rx0 + 30, zz + 2.0, y + 0.01, white)
		P.top(rx1 - 30, zz, rx1 - 4, zz + 2.0, y + 0.01, white)
	P.top(rx0, RUNWAY_Z - 14.6, rx1, RUNWAY_Z - 14.2, y + 0.01, white)
	P.top(rx0, RUNWAY_Z + 14.2, rx1, RUNWAY_Z + 14.6, y + 0.01, white)
	for nm in [["09", rx0 + 42, -PI / 2], ["27", rx1 - 42, PI / 2]]:
		var l := Label3D.new()
		l.text = nm[0]
		l.font_size = 128
		l.pixel_size = 0.09
		l.modulate = Color(0.92, 0.92, 0.9)
		l.position = Vector3(nm[1], y + 0.03, RUNWAY_Z)
		l.rotation = Vector3(-PI / 2, nm[2], 0)
		root.add_child(l)
	# edge lights
	x = rx0
	while x <= rx1:
		for zz in [RUNWAY_Z - 16.5, RUNWAY_Z + 16.5]:
			WIN.box(x - 0.15, ay, zz - 0.15, x + 0.15, ay + 0.45, zz + 0.15, Color(_c(0xd8d0a0), 1.0))
		x += 50.0
	# taxiway and apron
	P.top(AIR.x - 6, RUNWAY_Z + 15, AIR.x + 6, AIR.y + 5, y, asphalt)
	P.top(AIR.x - 90, AIR.y + 5, AIR.x + 110, AIR.y + 55, y, asphalt)
	P.top(AIR.x - 0.2, RUNWAY_Z + 15, AIR.x + 0.2, AIR.y + 5, y + 0.01, _c(0xd8a92a))
	# hangar: three walls and a roof, open toward the apron
	var hx0 := AIR.x - 80
	var hx1 := AIR.x - 36
	var hz0 := AIR.y + 55
	var hz1 := AIR.y + 85
	var hcol := _c(0x6e7478)
	var hh := 10.0
	WALL.box(hx0, ay, hz1 - 0.5, hx1, ay + hh, hz1, hcol)
	WALL.box(hx0, ay, hz0, hx0 + 0.5, ay + hh, hz1, hcol)
	WALL.box(hx1 - 0.5, ay, hz0, hx1, ay + hh, hz1, hcol)
	WALL.box(hx0 - 0.4, ay + hh, hz0 - 0.4, hx1 + 0.4, ay + hh + 0.5, hz1 + 0.4, _c(0xdfe6ea))
	P.top(hx0, hz0, hx1, hz1, y + 0.01, _c(0x8a8c8e))
	col.add_box(hx0, hz1 - 0.5, hx1, hz1, ay - 1, ay + hh)
	col.add_box(hx0, hz0, hx0 + 0.5, hz1, ay - 1, ay + hh)
	col.add_box(hx1 - 0.5, hz0, hx1, hz1, ay - 1, ay + hh)
	var hl := Label3D.new()
	hl.text = "KUUSIJÄRVI"
	hl.font_size = 96
	hl.pixel_size = 0.03
	hl.modulate = Color(0.95, 0.95, 0.95)
	hl.position = Vector3((hx0 + hx1) / 2, ay + hh - 1.2, hz0 - 0.05)
	hl.rotation.y = PI
	root.add_child(hl)
	# control tower
	var tx := AIR.x + 70
	var tz := AIR.y + 75
	WALL.box(tx - 3, ay, tz - 3, tx + 3, ay + 9, tz + 3, _c(0xe6e1d4))
	WIN.box(tx - 3.6, ay + 9, tz - 3.6, tx + 3.6, ay + 11.5, tz + 3.6, Color(_c(0x2a3a48), 1.0))
	WALL.box(tx - 4, ay + 11.5, tz - 4, tx + 4, ay + 12.1, tz + 4, _c(0x3a3c40))
	P.box(tx - 0.05, ay + 12.1, tz - 0.05, tx + 0.05, ay + 15, tz + 0.05, _c(0x8a8f94))
	col.add_box(tx - 4, tz - 4, tx + 4, tz + 4, ay - 1, ay + 12.1)
	# windsock
	var wx := AIR.x + 200
	var wz := RUNWAY_Z + 35
	P.box(wx - 0.08, ay, wz - 0.08, wx + 0.08, ay + 6, wz + 0.08, _c(0xd0d0d0))
	var sock := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.2; sm.bottom_radius = 0.45; sm.height = 3.0; sm.radial_segments = 10; sm.rings = 4
	sock.mesh = sm
	var socm := StandardMaterial3D.new()
	socm.albedo_color = Color("ff6a1a")
	sock.material_override = socm
	sock.position = Vector3(wx + 1.5, ay + 5.6, wz)
	sock.rotation = Vector3(0, 0, PI / 2 - 0.15)
	root.add_child(sock)
	col.add_circle(wx, wz, 0.2, ay - 1, ay + 6)
	# helipad on the apron, and the parking spot kept for the Cessna
	var hp := Vector2(AIR.x + 50, AIR.y + 28)
	_ring(hp, 9.5, 0.5, y + 0.015, _c(0xd8a92a))
	P.top(hp.x - 2.2, hp.y - 3, hp.x - 1.4, hp.y + 3, y + 0.02, white)
	P.top(hp.x + 1.4, hp.y - 3, hp.x + 2.2, hp.y + 3, y + 0.02, white)
	P.top(hp.x - 1.4, hp.y - 0.4, hp.x + 1.4, hp.y + 0.4, y + 0.02, white)
	heli_spawn = Transform3D(Basis(Vector3.UP, PI), Vector3(hp.x, y, hp.y))
	var cs := Vector2(AIR.x - 55, AIR.y + 28)
	P.top(cs.x - 0.3, cs.y - 6, cs.x + 0.3, cs.y + 4, y + 0.015, _c(0xd8a92a))
	P.top(cs.x - 5.5, cs.y - 0.3, cs.x + 5.5, cs.y + 0.3, y + 0.015, _c(0xd8a92a))
	var rl := Label3D.new()
	rl.text = "CESSNA"
	rl.font_size = 96
	rl.pixel_size = 0.02
	rl.modulate = Color("d8a92a")
	rl.position = Vector3(cs.x, y + 0.03, cs.y + 7)
	rl.rotation = Vector3(-PI / 2, PI, 0)
	root.add_child(rl)
	cessna_spot = Transform3D(Basis(Vector3.UP, PI), Vector3(cs.x, y, cs.y))
	# the VTOL pad: a heat-proof square with a ring
	var vp := Vector2(AIR.x + 140, AIR.y + 30)
	P.top(vp.x - 14, vp.y - 14, vp.x + 14, vp.y + 14, y + 0.012, _c(0x55595e))
	_ring(vp, 11.0, 0.5, y + 0.02, white)
	var vl := Label3D.new()
	vl.text = "VTOL"
	vl.font_size = 96
	vl.pixel_size = 0.03
	vl.modulate = Color("e8e8e4")
	vl.position = Vector3(vp.x, y + 0.03, vp.y + 9)
	vl.rotation = Vector3(-PI / 2, PI, 0)
	root.add_child(vl)
	jet_spawn = Transform3D(Basis(Vector3.UP, PI), Vector3(vp.x, y, vp.y))
	# car park behind the hangar and tower
	for k in 4: parked.append([AIR.x + 10 + k * 5.5, AIR.y + 72, 0.0])

func _ring(c: Vector2, r: float, w: float, y: float, colr: Color) -> void:
	for k in 40:
		var a0 := TAU * k / 40
		var a1 := TAU * (k + 1) / 40
		P.face([Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r), Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r),
			Vector3(c.x + cos(a1) * (r - w), y, c.y + sin(a1) * (r - w)), Vector3(c.x + cos(a0) * (r - w), y, c.y + sin(a0) * (r - w))], Vector3.UP, colr)

# ---------- forest ----------
static func _cone(st: SurfaceTool, r: float, h: float, y: float, segs: int, colr: Color, cap: Color, xf := Transform3D.IDENTITY) -> void:
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var p0 := xf * Vector3(cos(a0) * r, y, sin(a0) * r)
		var p1 := xf * Vector3(cos(a1) * r, y, sin(a1) * r)
		var t := xf * Vector3(0, y + h, 0)
		var m0 := p0.lerp(t, 0.55)
		var m1 := p1.lerp(t, 0.55)
		st.set_color(colr)
		st.add_vertex(p0); st.add_vertex(m1); st.add_vertex(p1)
		st.add_vertex(p0); st.add_vertex(m0); st.add_vertex(m1)
		st.set_color(cap)   # snow on the upper part of each tier
		st.add_vertex(m0); st.add_vertex(t); st.add_vertex(m1)

static func _cyl(st: SurfaceTool, r0: float, r1: float, h: float, segs: int, colr: Color) -> void:
	st.set_color(colr)
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var b0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, h, sin(a1) * r1)
		st.add_vertex(b0); st.add_vertex(t1); st.add_vertex(b1)
		st.add_vertex(b0); st.add_vertex(t0); st.add_vertex(t1)

func _spruce_mesh() -> ArrayMesh:
	if Archipelago.FLORA_ON: return Flora.mesh("snow_spruce", 0)
	var qm := ModelLib.scaled("nature/PineTree_Snow_2.fbx", 11.4)
	if qm: return qm
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cyl(st, 0.22, 0.12, 2.0, 6, _c(0x4a3a2c))
	var green := _c(0x1d3a29)
	var snow := _c(0xe6eef2)
	_cone(st, 2.4, 4.6, 1.2, 8, green, green.lerp(snow, 0.55))
	_cone(st, 1.9, 4.2, 3.6, 8, green, green.lerp(snow, 0.65))
	_cone(st, 1.4, 3.8, 6.0, 8, green, green.lerp(snow, 0.75))
	_cone(st, 0.8, 3.0, 8.4, 7, green, snow)
	st.generate_normals()
	return st.commit()

func _birch_mesh() -> ArrayMesh:
	if Archipelago.FLORA_ON: return Flora.mesh("bare_birch", 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cyl(st, 0.16, 0.06, 8.0, 6, _c(0xe8e4dc))
	# bare winter crown: a purple-brown haze of fine twigs, drawn as a few upright sprays
	var twig := _c(0x6e5a5c)
	var tip := _c(0x8a7476)
	_cone(st, 1.3, 5.5, 3.6, 7, twig, tip)
	for k in 4:
		var a := k * TAU / 4 + 0.4
		var xf := Transform3D(Basis(Vector3(cos(a), 0, sin(a)), 0.25), Vector3(cos(a + PI / 2) * 0.7, 3.2 + k * 0.5, sin(a + PI / 2) * 0.7))
		_cone(st, 0.75, 3.4, 0.0, 6, twig, tip, xf)
	st.generate_normals()
	return st.commit()

# ---------- Lapland ----------
## Is the ground round q (radius rad) free, snowy, dry land and fairly level?
func _free_at(q: Vector2, rad: float, max_rise := 1.5) -> bool:
	if not contains(q.x, q.y) or World.winter(q.x, q.y) < 0.6: return false
	if town and town.inside(q.x, q.y, rad + 10.0): return false
	var gy := terrain(q.x, q.y)
	if gy < 2.8: return false
	for k in 13:
		var o := q if k == 0 else q + Vector2.from_angle(TAU * k / 12.0) * rad * (1.0 if k % 2 else 0.55)
		if mask_at(o.x, o.y) & (M_ROAD | M_PAD | M_ICE | M_CLEAR) or lake_q(o.x, o.y) < 1.25: return false
		if absf(terrain(o.x, o.y) - gy) > max_rise: return false
		if col.hits(o.x, o.y, terrain(o.x, o.y) + 0.5, 2.0): return false
	return true

## The Lapland postcards: a camp on the far shore of Kuusijärvi with a kota, a laavu round a fire
## and reindeer; a village of glass igloos on a hillside for watching the northern lights; and
## a loop out on the ice where the husky teams run. Placed before the forest, which keeps off them.
func _lapland() -> void:
	var G := WIN
	# --- the camp, round the lake from the sauna
	var ang0 := atan2((-1035.0 - LAKE.y) / LB, (-150.0 - LAKE.x) / LA) + 0.35 + PI
	var camp := Vector2.INF
	for k in 40:
		var ang := ang0 + (k / 2) * 0.07 * (1 if k % 2 else -1)
		for ra: float in [1.42, 1.55, 1.7]:
			var q := Vector2(LAKE.x + cos(ang) * LA * ra, LAKE.y + sin(ang) * LB * ra)
			if _free_at(q, 18.0, 2.0):
				camp = q
				break
		if camp != Vector2.INF: break
	if camp != Vector2.INF:
		_stamp(camp.x, camp.y, 30.0, M_CLEAR)
		var to_lake := (LAKE - camp).normalized()
		var side := Vector2(-to_lake.y, to_lake.x)
		var yaw := atan2(to_lake.x, to_lake.y)
		# the laavu faces the lake, its fire in front
		var lp := camp + to_lake * 3.0
		var ly := terrain(lp.x, lp.y)
		var fire := Props.laavu(P, G, Vector3(lp.x, ly, lp.y), yaw)
		_smoke(fire + Vector3(0, 0.4, 0))
		col.add_box(lp.x - 2.6, lp.y - 2.6, lp.x + 2.6, lp.y + 2.6, ly - 1.0, ly + 2.4)
		# the kota to one side
		var kp := camp + side * 9.0 - to_lake * 2.0
		var ky := terrain(kp.x, kp.y) - 0.1
		var top := Props.kota(P, Vector3(kp.x, ky, kp.y), yaw + 0.6, 2.6)
		_smoke(top)
		col.add_circle(kp.x, kp.y, 2.6, ky - 1.0, ky + 4.0)
		# a reindeer pen (a ring of poles and rails) on the other side, the herd inside and out
		var rp := camp - side * 13.0 - to_lake * 4.0
		var ry := terrain(rp.x, rp.y)
		for k in 24:
			var a0 := TAU * k / 24
			var a1 := TAU * (k + 1) / 24
			var q0 := rp + Vector2.from_angle(a0) * 8.0
			var q1 := rp + Vector2.from_angle(a1) * 8.0
			var y0 := terrain(q0.x, q0.y)
			var y1 := terrain(q1.x, q1.y)
			Props.bar(P, Vector3(q0.x, y0 - 0.2, q0.y), Vector3(q0.x, y0 + 1.4, q0.y), 0.05, _c(0x6a5a48))
			if k % 6 != 0:
				for h: float in [0.6, 1.2]:
					Props.bar(P, Vector3(q0.x, y0 + h, q0.y), Vector3(q1.x, y1 + h, q1.y), 0.035, _c(0x7a6a58))
			col.add_circle(q0.x, q0.y, 0.4, y0 - 1.0, y0 + 1.5)
		for k in 9:
			var hs := absi(hash(Vector3i(int(camp.x), int(camp.y), k)))
			var a := float(hs % 628) / 100.0
			var d := (2.0 + float((hs / 628) % 50) / 10.0) if k < 7 else 11.0 + float((hs / 628) % 60) / 10.0
			var q := rp + Vector2.from_angle(a) * d
			Props.reindeer(P, Vector3(q.x, terrain(q.x, q.y), q.y), float((hs / 7) % 628) / 100.0, hs, hs % 3 == 0)
			col.add_circle(q.x, q.y, 0.7, terrain(q.x, q.y), terrain(q.x, q.y) + 1.6)
		places.append(["Laavu", camp.x, camp.y, 35.0, "Kuusijärvi lake"])
		print("  lapland camp at (%d, %d)" % [camp.x, camp.y])
	# --- glass igloos on a slope in sight of the open sky, a short way out of the village
	var best := Vector2.INF
	var best_h := -1.0
	for k in 72:
		var q := TOWN + Vector2.from_angle(TAU * k / 72.0) * (260.0 + (k % 4) * 60.0)
		if not _free_at(q, 30.0, 5.0): continue
		var h := terrain(q.x, q.y)
		if h > best_h:
			best_h = h
			best = q
	if best != Vector2.INF:
		_stamp(best.x, best.y, 40.0, M_CLEAR)
		# the igloos face downhill, in two staggered rows
		var gx := terrain(best.x + 4.0, best.y) - terrain(best.x - 4.0, best.y)
		var gz := terrain(best.x, best.y + 4.0) - terrain(best.x, best.y - 4.0)
		var down := -Vector2(gx, gz).normalized() if Vector2(gx, gz).length() > 0.05 else (TOWN - best).normalized()
		var along := Vector2(-down.y, down.x)
		var yaw := atan2(down.x, down.y)
		var n := 0
		for row in 2:
			for i in 4:
				var q := best + along * ((i - 1.5) * 10.0 + row * 5.0) + down * (row * 11.0 - 5.0)
				var gy := terrain(q.x, q.y)
				Props.glass_igloo(P, G, Vector3(q.x, gy - 0.1, q.y), yaw, 2.4)
				col.add_circle(q.x, q.y, 2.6, gy - 1.0, gy + 2.8)
				n += 1
		# a path of lanterns down to them and a reception cabin
		var cp := best - down * 22.0
		var cy := terrain(cp.x, cp.y)
		if _free_at(cp, 6.0, 3.0):
			_stamp(cp.x, cp.y, 9.0, M_CLEAR)
			_cabin(cp.x, cp.y, 4.0, 3.0, 2.8, _c(0x6a4a34), cy, true)
		places.append(["Lasi-iglut", best.x, best.y, 35.0, "Kuusijärvi"])
		print("  %d glass igloos at (%d, %d)" % [n, best.x, best.y])
	# --- the husky track on the ice
	for k in 61:
		var a := TAU * k / 60.0
		var ra := 0.4 + 0.05 * sin(a * 3.0 + 1.0)
		sled_loop.append(Vector2(LAKE.x + cos(a) * LA * ra, LAKE.y + sin(a) * LB * ra))
	for k in 60:
		var a := sled_loop[k]
		var b := sled_loop[k + 1]
		var nn := (b - a).normalized()
		_strip_to(P, a, b, Vector2(-nn.y, nn.x), 1.3, ICE_Y + 0.035, _c(0xd0dae2))

## A spruce buried in crown snow (tykky): a leaning column of lumpy white heaps, the odd dark
## green branch tip showing, a bent white top. Drawn up close and far (it is cheap).
func _tykky_mesh(seed: int) -> ArrayMesh:
	# One continuous lumpy surface turned round a bending spine (like a lathe), not a stack of
	# balls: real tykky is a single white figure, fat and bulging low down where the loaded
	# branches sag, tapering to a hood that bows over to one side.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var snow := _c(0xeef3f6)
	var shade := _c(0xb4c2ce)
	var green := _c(0x2e4a36)
	var rr := Rng.new(77 + seed * 131)
	var lean := Vector3(rr.next() - 0.5, 0, rr.next() - 0.5).normalized() * (0.4 + rr.next() * 0.5)
	var tall := 7.0 + rr.next() * 2.2
	var ns := 14
	var nr := 26
	# lumps: a handful of bulges, each at a height and an angle, with a size
	var lumps := []
	for k in 26:
		lumps.append([rr.next() * 0.9, rr.next() * TAU, 0.18 + rr.next() * 0.5, 0.035 + rr.next() * 0.07])
	var rings := []
	var bulge := []
	for j in nr + 1:
		var t := float(j) / nr
		var y := t * tall
		var spine := lean * t * t * 2.4
		# the profile: wide and round at the foot, a slow taper, rounding over at the top
		var base := lerpf(1.7, 0.35, pow(t, 1.15)) * (1.0 - 0.75 * pow(maxf(0.0, (t - 0.9) / 0.1), 2.0))
		if j == 0: base *= 0.8
		var row := []
		for i in ns:
			var a := TAU * i / ns
			var r := base
			# layered sagging tiers, a little offset round the tree, and the lumps
			r *= 1.0 + 0.12 * sin(t * tall * 1.9 + a * 1.0 + seed)
			for l in lumps:
				var dt: float = (t - l[0]) / l[3]
				var da := wrapf(a - l[1], -PI, PI) / 0.9
				r += float(l[2]) * base * exp(-(dt * dt + da * da))
			var q := Vector3(cos(a) * r, y, sin(a) * r) + spine
			row.append(q)
			bulge.append(r / maxf(base, 0.01))
		rings.append(row)
	var top := Vector3(0, tall + 0.25, 0) + lean * 2.4
	# shade the creases between the heaps (where the surface sits in from the profile) a little
	# blue-grey, the heaps themselves bright: baked occlusion, the cheap way
	var shade_at := func(j: int, i: int) -> Color:
		var k: float = bulge[j * ns + i]
		var crease := clampf((1.12 - k) * 2.2, 0.0, 1.0)
		return snow.lerp(shade, 0.08 + 0.5 * crease + 0.2 * (1.0 - float(j) / nr))
	for j in nr:
		for i in ns:
			var c0: Color = shade_at.call(j, i)
			var c1: Color = shade_at.call(j + 1, i)
			var a: Vector3 = rings[j][i]
			var b: Vector3 = rings[j][(i + 1) % ns]
			var cc: Vector3 = rings[j + 1][(i + 1) % ns]
			var d: Vector3 = rings[j + 1][i]
			# (wound so the faces look outward: Godot's front faces are clockwise)
			var cb: Color = shade_at.call(j, (i + 1) % ns)
			var ccc: Color = shade_at.call(j + 1, (i + 1) % ns)
			for v in [[d, c1], [b, cb], [cc, ccc], [d, c1], [a, c0], [b, cb]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	for i in ns:
		var a: Vector3 = rings[nr][i]
		var b: Vector3 = rings[nr][(i + 1) % ns]
		for v in [top, a, b]:
			st.set_color(snow)
			st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()

## A lumpy ellipsoid: 8 round, 4 up, its top lit, its underside in shade.
func _blob(st: SurfaceTool, c: Vector3, rad: Vector3, top: Color, under: Color, rr: Rng) -> void:
	var ns := 8
	var nr := 4
	var pts := []
	for j in nr + 1:
		var row := []
		for i in ns:
			var th := PI * float(j) / nr
			var ph := TAU * float(i) / ns
			var w := 1.0 + (rr.next() - 0.5) * 0.25 if j > 0 and j < nr else 1.0
			row.append(c + Vector3(cos(ph) * sin(th) * rad.x * w, cos(th) * rad.y * w, sin(ph) * sin(th) * rad.z * w))
		pts.append(row)
	for j in nr:
		for i in ns:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][(i + 1) % ns]
			var cc: Vector3 = pts[j + 1][(i + 1) % ns]
			var d: Vector3 = pts[j + 1][i]
			# colour by row, so neighbouring faces share their vertices (smooth when indexed)
			var c0: Color = top.lerp(under, float(j) / nr)
			var c1: Color = top.lerp(under, float(j + 1) / nr)
			for v in [[a, c0], [cc, c1], [b, c0], [a, c0], [d, c1], [cc, c1]]:
				st.set_color(v[1])
				st.add_vertex(v[0])

## Low versions for the distance: one cone each.
func spruce_far() -> ArrayMesh:
	if Archipelago.FLORA_ON: return Flora.far("snow_spruce")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := _c(0x1d3a29)
	_cone(st, 2.3, 9.6, 0.6, 6, green, green.lerp(_c(0xe6eef2), 0.6))
	st.generate_normals()
	return st.commit()

func birch_far() -> ArrayMesh:
	if Archipelago.FLORA_ON: return Flora.far("bare_birch")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 1.3, 7.5, 1.5, 5, _c(0x6e5a5c), _c(0x8a7476))
	st.generate_normals()
	return st.commit()

var town: Abo                 # Åbo, built from its plan (abo.gd)
var water_mat: Material
var cur: Node3D               # (for the town builder: where its meshes go)
var summer_trees := {}     # 250 m chunk -> [kind, pos, scale] for the archipelago planter (thawed ground)

func _forest() -> void:
	var spruce := _spruce_mesh()
	var birch := _birch_mesh()
	var spruce_lo := spruce_far()
	var birch_lo := birch_far()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	var CH := 250.0
	var cnx := int(ceil((TX1 - TX0) / CH))
	var cnz := int(ceil((TZ1 - TZ0) / CH))
	var chunks := []
	for i in cnx * cnz: chunks.append([[], [], [], [], []])
	var tykkys := [_tykky_mesh(0), _tykky_mesh(1), _tykky_mesh(2)]
	var tmat := StandardMaterial3D.new()
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 0.9
	var step := 9.0
	var count := 0
	var z := TZ0 + 20
	while z < TZ1 - 10:
		var x := TX0 + 20
		while x < TX1 - 20:
			var px := x + (R.next() - 0.5) * step * 0.9
			var pz := z + (R.next() - 0.5) * step * 0.9
			x += step
			if town and town.inside(px, pz): continue
			var h := terrain(px, pz)
			if h < 2.6 or mask_at(px, pz) & M_CLEAR: continue
			var sl := maxf(absf(terrain(px + 3, pz) - terrain(px - 3, pz)), absf(terrain(px, pz + 3) - terrain(px, pz - 3))) / 6.0
			if sl > 0.9 or h > World.snowline(pz) - 50.0: continue
			var dens := World.forest(px, pz) * (1.0 - 0.75 * World.tundra(px, pz))
			var ci := clampi(int((px - TX0) / CH), 0, cnx - 1)
			var cj := clampi(int((pz - TZ0) / CH), 0, cnz - 1)
			if World.winter(px, pz) < 0.5:
				# thawed: the same summer woods as Norway and the south
				var key := cj * 1000 + ci
				if not summer_trees.has(key): summer_trees[key] = []
				var roll := R.next()
				if roll < dens * 0.85:
					var k := R.next()
					var kind := "spruce" if k < 0.45 else ("pine" if k < 0.7 else "birch")
					var s := 0.7 + R.next() * 0.65
					summer_trees[key].append([kind, Vector3(px, h, pz), s])
					col.add_circle(px, pz, 0.3 * s, h - 1, h + 10 * s)
					count += 1
				elif roll > 0.96:
					summer_trees[key].append(["boulder" if R.next() < 0.5 else "shrub", Vector3(px, h, pz), 0.5 + R.next() * 1.1])
				continue
			if R.next() < dens * 0.85:
				var is_birch := R.next() < 0.22 + 0.3 * (1 - dens) + 0.3 * World.tundra(px, pz)
				var s := 0.7 + R.next() * 0.75
				var xf := Transform3D(Basis(Vector3.UP, R.next() * TAU).scaled(Vector3(s, s * (0.85 + R.next() * 0.4), s)), Vector3(px, h - 0.3, pz))
				# up on the hilltops (vaarat) and towards the fells the spruces are buried in crown
				# snow (tykky): white, lumpy, leaning figures
				var kind := 1 if is_birch else 0
				if not is_birch and (h > 27.0 or World.tundra(px, pz) > 0.1):
					var hh := absi(hash(Vector2i(int(px * 10.0), int(pz * 10.0))))
					if hh % 5 < 3 + int(h > 33.0): kind = 2 + (hh / 5) % 3

				chunks[cj * cnx + ci][kind].append(xf)
				col.add_circle(px, pz, 0.35 * s, h - 1, h + 9 * s)
				count += 1
		z += step
	if town:
		for t in town.tree_list():
			var px: float = t[0]
			var pz: float = t[1]
			var s: float = t[2]
			var kind: int = t[3]
			var h := terrain(px, pz)
			var ci := clampi(int((px - TX0) / CH), 0, cnx - 1)
			var cj := clampi(int((pz - TZ0) / CH), 0, cnz - 1)
			var hh := absi(hash(Vector2i(int(px * 10.0), int(pz * 10.0))))
			if World.winter(px, pz) < 0.5:
				var key := cj * 1000 + ci
				if not summer_trees.has(key): summer_trees[key] = []
				var sk: String = "oak" if kind == 2 else (["birch", "apple", "oak", "lilac"][hh % 4] if kind == 1 else ["spruce", "pine", "birch", "spruce"][hh % 4])
				summer_trees[key].append([sk, Vector3(px, h, pz), s])
			else:
				var bare := kind == 2 or (kind == 1 and hh % 3 != 0) or (kind == 0 and hh % 4 == 0)
				var xf := Transform3D(Basis(Vector3.UP, (hh % 628) / 100.0).scaled(Vector3(s, s * (0.9 + (hh % 30) / 100.0), s)), Vector3(px, h - 0.3, pz))
				chunks[cj * cnx + ci][1 if bare else 0].append(xf)
			col.add_circle(px, pz, 0.35 * s, h - 1, h + 9 * s)
			count += 1
	var nt := 0
	for c in chunks:
		nt += c[2].size() + c[3].size() + c[4].size()
		for kind in 5:
			var list: Array = c[kind]
			if list.is_empty(): continue
			for lod in 2:
				if kind >= 2 and lod == 1: continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = tykkys[kind - 2] if kind >= 2 else ((birch if kind == 1 else spruce) if lod == 0 else (birch_lo if kind == 1 else spruce_lo))
				mm.instance_count = list.size()
				for i in list.size(): mm.set_instance_transform(i, list[i])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				if kind >= 2:
					mi.material_override = tmat
					City.vis(mi, 1500.0)
					root.add_child(mi)
					continue
				if not Archipelago.FLORA_ON: mi.material_override = mat
				if lod == 0:
					City.vis(mi, Flora.LOD_DIST + 200.0)
				else:
					City.vis(mi, 1500.0)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)
	print("  north forest: %d trees, %d of them under tykky snow" % [count, nt])

## The summer trees go in once the archipelago (whose planter draws them) exists.
func plant_summer(arch: Archipelago) -> void:
	for key in summer_trees:
		if summer_trees[key].is_empty(): continue
		var node := Node3D.new()
		node.name = "fin_forest_%d" % key
		root.add_child(node)
		arch.cur = node
		arch.trees = summer_trees[key]
		arch._plant()
	arch.trees = []
	summer_trees.clear()

## Wood smoke curling up from a chimney: soft grey puffs drifting off with the wind.
func _smoke(at: Vector3) -> void:
	var pm := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for j in 64:
		for i in 64:
			var d := Vector2(i - 31.5, j - 31.5).length() / 32.0
			img.set_pixel(i, j, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 2.0))
	m.albedo_texture = ImageTexture.create_from_image(img)
	q.material = m
	pm.mesh = q
	pm.amount = 40
	pm.lifetime = 9.0
	pm.preprocess = 9.0
	pm.direction = Vector3(0.35, 1, 0.1)
	pm.spread = 8.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0.18, 0.05, 0.05)
	pm.scale_amount_min = 0.6
	pm.scale_amount_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.4)); sc.add_point(Vector2(1, 3.5))
	pm.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 0.86, 0.88, 0.0))
	g.set_color(1, Color(0.9, 0.91, 0.93, 0.0))
	g.add_point(0.12, Color(0.8, 0.81, 0.83, 0.55))
	g.add_point(0.6, Color(0.88, 0.89, 0.9, 0.25))
	pm.color_ramp = g
	pm.position = at
	pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	City.vis(pm, 900.0)
	root.add_child(pm)

# ---------- lighting and map ----------
func set_night(emis: float) -> void:
	if window_mat: window_mat.set_shader_parameter("night", emis)

## A top-down picture of the whole world (island included) for the minimap, 4 m per pixel.
func map_image(k := 4.0) -> Image:
	var w := int((City.WORLD_X1 - City.WORLD_X0) / k)
	var h := int((City.WORLD_Z1 - City.WORLD_Z0) / k)
	var data := PackedByteArray()
	data.resize(w * h * 3)
	var sea := Color("16324a")
	var o := 0
	for j in h:
		var z := City.WORLD_Z0 + (j + 0.5) * k
		for i in w:
			var x := City.WORLD_X0 + (i + 0.5) * k
			var c := sea
			if x >= City.XMIN and x <= City.XMAX and z >= City.ZMIN and z <= City.ZMAX:
				c = Color("3a3d44")
				if not (City.ave_band(x) or City.st_band(z)) and x > City.X0 and x < City.X1 and z > City.Z0 and z < City.Z1:
					var bi := int((x - City.X0) / City.PX)
					var bj := int((z - City.Z0) / City.PZ)
					c = Color("4f8a3c") if City.is_park(bi, bj) else Color("8b8f99")
			elif bridge_y(x, z) > -90:
				c = Color("6a6d70")
			elif z > City.ZMAX and City.south and City.south.contains(x, z):
				var sc: Variant = City.south.map_color(x, z)
				if sc != null: c = sc
			elif x < -420.0 and City.norway and City.norway.contains(x, z):
				var nc: Variant = City.norway.map_color(x, z)
				if nc != null: c = nc
			elif City.arch and City.arch.contains(x, z):
				var mc: Variant = City.arch.map_color(x, z)
				if mc != null: c = mc
			elif contains(x, z) and town and town.map_color(x, z) != null:
				c = town.map_color(x, z)
			elif contains(x, z):
				var gh := terrain(x, z)
				var m := mask_at(x, z)
				if lake_q(x, z) < 1.12 and gh < ICE_Y + 0.3: c = Color("a9cbe0")
				elif gh < -0.5: c = sea
				elif m & M_ROAD: c = Color("4a4d52")
				else:
					var f := smoothstep(-0.15, 0.3, n2.get_noise_2d(x, z))
					c = Color("e4eaee").lerp(Color("5f7a66"), f * 0.75).darkened(clampf((gh - 6.0) / 60.0, 0.0, 0.25))
					if m & M_PAD: c = Color("c4c8cc")
			data[o] = int(c.r8); data[o + 1] = int(c.g8); data[o + 2] = int(c.b8)
			o += 3
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data)
	# runway on top
	for i in range(int((AIR.x - 350 - City.WORLD_X0) / k), int((AIR.x + 350 - City.WORLD_X0) / k)):
		for j in range(int((RUNWAY_Z - 15 - City.WORLD_Z0) / k), int((RUNWAY_Z + 15 - City.WORLD_Z0) / k) + 1):
			img.set_pixel(i, j, Color("2c2f33"))
	return img


# Åbo shares the southern town bridge builder. Build its road lookup lazily,
# after the road profiles are complete.
var barrier_cells := {}
func barrier_spans(a: Vector3,b: Vector3,r: Dictionary,clearance := 0.45) -> Array:
	if barrier_cells.is_empty():
		for ri in roads.size():
			var pts: PackedVector2Array = roads[ri].pts
			for k in range(pts.size()-1):
				var bounds := Rect2(pts[k],Vector2.ZERO).expand(pts[k+1]).grow(float(roads[ri].w)+2.0)
				for x in range(floori(bounds.position.x/20.0),floori(bounds.end.x/20.0)+1):
					for z in range(floori(bounds.position.y/20.0),floori(bounds.end.y/20.0)+1):
						var key := x*100000+z
						if not barrier_cells.has(key): barrier_cells[key]=[]
						barrier_cells[key].append([ri,k])
	return NorwayLand.barrier_spans_indexed(a,b,r,roads,barrier_cells,clearance)

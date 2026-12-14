class_name CityBuilder
extends RefCounted
## Generates the Midtown island: streets, sidewalks, buildings, the park, street furniture,
## road paint, traffic signals and the tunnel portals that close off every road end.
## Static geometry is merged into a handful of meshes; repeated props use MultiMesh.

const CITY_SHADER := preload("res://shaders/city.gdshader")

var R := Rng.new(20261110)
var col: CityCollision
var root: Node3D

var BF: Array = [GeoBuilder.new(), GeoBuilder.new(), GeoBuilder.new()]  # facades, one per style
var BS := GeoBuilder.new()   # shopfronts
var P := GeoBuilder.new()    # plain: ground, roofs, concrete
var DEC := GeoBuilder.new()  # decals: paint, lawns
var POOL := GeoBuilder.new() # lamp light pools

var trees: Array = []    # [x, z, scale, Color]
var lamps: Array = []    # [x, z, dx, dz]
var towers: Array = []   # [x, y, z]
var parked: Array = []   # [x, z, yaw]
var fountains: Array = []
var sig_a: Array = []    # signal heads facing the avenues
var sig_s: Array = []

# materials the time-of-day system drives
var facade_mats: Array = []
var shop_mat: ShaderMaterial
var lamp_mat: StandardMaterial3D
var pool_mat: StandardMaterial3D
var water_mat: ShaderMaterial
var sig_mats_ave: Array = []
var sig_mats_st: Array = []

var TINT := [
	[0xd8cdb8, 0xbfb3a3, 0xa89f97, 0xe6dccb, 0x9c8f86, 0xc9b79c],
	[0xb0654a, 0x9a4f3c, 0x8a5a44, 0xc08a66, 0x7a4a3a, 0xa97a5e],
	[0xcfe3f2, 0xbcd6d6, 0xa8c0d8, 0xd9d2c0, 0x9fb7c9]]
var SHOPT := [0xffffff, 0xe8e0d8, 0xd8d8e0]
var ROOFS := [0x3a3b3f, 0x4a4744, 0x33363b, 0x55504a]
var FALL := [0x4f7d3a, 0x5c8a3e, 0x6f8f35, 0xc98a2b, 0xb5562a, 0xd9a834, 0x3f6b35]

var cAsphalt := City.col(0x7c7c7e)
var cWalk := City.col(0x8d8a84)
var cProm := City.col(0x9a8f80)
var cConc := City.col(0x77746e)
var cBlack := City.col(0x030304)
var cDark := City.col(0x24262a)
var cWhite := City.col(0xd9d9d2)
var cYellow := City.col(0xd9a520)
var cLawn := City.col(0x4c7a3a)
var cLawn2 := City.col(0x578642)
var cPath := City.col(0xb7a88a)
var cWood := City.col(0x6b4a30)
var cStone := City.col(0xa7a39b)

func _init(parent: Node3D, collision: CityCollision) -> void:
	root = parent
	col = collision

func _c(hex: int) -> Color: return City.col(hex)
func _pick_c(a: Array) -> Color: return City.col(R.pick(a))

func build() -> void:
	var fr_state := [7331]
	var fac := [CityTextures.facade(0, R, fr_state), CityTextures.facade(1, R, fr_state), CityTextures.facade(2, R, fr_state)]
	var shop := CityTextures.shops(R)
	_ground()
	_blocks()
	_promenade()
	_portals()
	_paint()
	_clutter()
	# merged meshes
	for s in 3:
		var m := _shader_mat(fac[s]["map"], fac[s]["emis"], 1)
		facade_mats.append(m)
		_add_mesh(BF[s].to_mesh(), m, true)
	shop_mat = _shader_mat(shop["map"], shop["emis"], 1)
	_add_mesh(BS.to_mesh(), shop_mat, true)
	_add_mesh(P.to_mesh(), _shader_mat(null, null, 0), true)
	var dm := _shader_mat(null, null, 0)
	dm.render_priority = 1
	_add_mesh(DEC.to_mesh(), dm, false)
	_props()
	_water()

func _shader_mat(tex: Texture2D, emis: Texture2D, grime: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CITY_SHADER
	if tex: m.set_shader_parameter("albedo_tex", tex)
	if emis: m.set_shader_parameter("emis_tex", emis)
	m.set_shader_parameter("grime_mode", grime)
	return m

func _add_mesh(mesh: Mesh, mat: Material, shadows: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

# ---------- island slab and sea wall ----------
func _ground() -> void:
	for i in City.NX + 1:
		P.top(City.ave_x(i) - City.AW / 2, City.ZMIN, City.ave_x(i) + City.AW / 2, City.ZMAX, 0, cAsphalt)
	for j in City.NZ + 1:
		var z0 := City.st_z(j) - City.SW / 2
		var z1 := City.st_z(j) + City.SW / 2
		P.top(City.XMIN, z0, City.X0, z1, 0, cAsphalt)
		P.top(City.X1, z0, City.XMAX, z1, 0, cAsphalt)
		for i in City.NX:
			P.top(City.block_x(i), z0, City.block_x(i) + City.W, z1, 0, cAsphalt)
	P.sides(City.XMIN, -3, City.ZMIN, City.XMAX, 0, City.ZMAX, cConc)

# ---------- buildings ----------
func _add_building(x0: float, z0: float, x1: float, z1: float, tall: bool) -> void:
	var cx := (x0 + x1) / 2
	var cz := (z0 + z1) / 2
	var dd := Vector2(cx - 20, cz + 90).length()
	var f := exp(-(dd / 230) * (dd / 230))
	var h: float = (70 + R.next() * 60 + f * R.next() * 150) if tall else (14 + R.next() * R.next() * 46 + f * R.next() * 90)
	var floors := maxi(3, roundi(h / 3.5))
	h = floors * 3.5
	var r := R.next()
	var style: int = (2 if r < 0.6 else 0) if h > 70 else (0 if r < 0.45 else (1 if r < 0.85 else 2))
	var tint := _pick_c(TINT[style])
	var B: GeoBuilder = BF[style]
	var y0 := City.CURB + 4.5
	BS.sides(x0, City.CURB, z0, x1, y0, z1, _pick_c(SHOPT), 32, 4.5, int(R.next() * 8) / 8.0, 0)
	_shop_signs(x0, z0, x1, z1)
	var tiers := [[0, floors]]
	if h > 55 and (style != 2 or R.next() < 0.4) and x1 - x0 >= 20 and z1 - z0 >= 20:
		var f1 := roundi(floors * 0.55)
		var f2 := roundi(floors * 0.82)
		tiers = [[0, f1], [4, f2]]
		if x1 - x0 >= 28 and z1 - z0 >= 28: tiers.append([8, floors])
		else: tiers[1][1] = floors
	var yb := y0
	var top_y := y0
	var ins := 0.0
	for t in tiers.size():
		ins = tiers[t][0]
		var yt: float = y0 + tiers[t][1] * 3.5
		B.sides(x0 + ins, yb, z0 + ins, x1 - ins, yt, z1 - ins, tint, 32, 28, int(R.next() * 8) / 8.0, int(R.next() * 8) / 8.0)
		P.top(x0 + ins, z0 + ins, x1 - ins, z1 - ins, yt, _pick_c(ROOFS))
		col.add_box(x0 + ins, z0 + ins, x1 - ins, z1 - ins, yb if t > 0 else 0.0, yt)
		yb = yt
		top_y = yt
	var ax0 := x0 + ins
	var ax1 := x1 - ins
	var az0 := z0 + ins
	var az1 := z1 - ins
	var w := ax1 - ax0
	var d := az1 - az0
	var mx := (ax0 + ax1) / 2
	var mz := (az0 + az1) / 2
	P.box(mx - w * 0.2, top_y, mz - d * 0.2, mx + w * 0.2, top_y + 3, mz + d * 0.2, _pick_c(ROOFS))
	# roof clutter: air-conditioning units, vents, a railing round the roof edge
	var hs := absi(hash(Vector2i(int(x0), int(z0))))
	for k in 3 + hs % 5:
		var hk := absi(hash(Vector3i(int(x0), int(z0), k)))
		var ux := lerpf(ax0 + 1.5, ax1 - 1.5, float(hk % 100) / 100.0)
		var uz := lerpf(az0 + 1.5, az1 - 1.5, float((hk / 100) % 100) / 100.0)
		if absf(ux - mx) < w * 0.22 + 1.0 and absf(uz - mz) < d * 0.22 + 1.0: continue
		if hk % 3 == 0:
			Props.cyl(P, Vector3(ux, top_y, uz), 0.35, 1.4, City.col(0x9a9da0), 8)
		else:
			P.box(ux - 0.9, top_y, uz - 0.6, ux + 0.9, top_y + 1.1, uz + 0.6, City.col(0xb8bab8))
			P.box(ux - 0.5, top_y + 1.1, uz - 0.5, ux + 0.5, top_y + 1.18, uz + 0.5, City.col(0x3a3d40))
	if hs % 3 == 0:
		for e in [[Vector3(ax0, 0, az0), Vector3(ax1, 0, az0)], [Vector3(ax1, 0, az0), Vector3(ax1, 0, az1)], [Vector3(ax1, 0, az1), Vector3(ax0, 0, az1)], [Vector3(ax0, 0, az1), Vector3(ax0, 0, az0)]]:
			Props.bar(P, e[0] + Vector3(0, top_y + 1.05, 0), e[1] + Vector3(0, top_y + 1.05, 0), 0.03, City.col(0x5a5e62))
	col.add_box(mx - w * 0.2, mz - d * 0.2, mx + w * 0.2, mz + d * 0.2, top_y, top_y + 3)
	if tall and R.next() < 0.4:
		var sh := 16 + R.next() * 18
		P.box(mx - 0.7, top_y + 3, mz - 0.7, mx + 0.7, top_y + 3 + sh, mz + 0.7, cStone)
	if h < 70 and style != 2 and R.next() < 0.42 and w >= 12 and d >= 12:
		var tx := ax0 + 3 + R.next() * 2
		var tz := az0 + 3 + R.next() * 2
		towers.append([tx, top_y, tz])
		P.box(tx - 1.2, top_y, tz - 1.2, tx + 1.2, top_y + 2.2, tz + 1.2, cDark)
		col.add_box(tx - 1.4, tz - 1.4, tx + 1.4, tz + 1.4, top_y, top_y + 5.6)

## Signs over the shop windows round a building's ground floor, now and then an awning or a blade
## sign sticking out over the pavement. From a hash of the spot (the shared random stream is
## left alone, so the city keeps its layout).
func _shop_signs(x0: float, z0: float, x1: float, z1: float) -> void:
	var y := City.CURB
	var sides := [
		[Vector3(x0, 0, z0), Vector3(1, 0, 0), Vector3(0, 0, -1), x1 - x0],
		[Vector3(x1, 0, z1), Vector3(-1, 0, 0), Vector3(0, 0, 1), x1 - x0],
		[Vector3(x0, 0, z1), Vector3(0, 0, -1), Vector3(-1, 0, 0), z1 - z0],
		[Vector3(x1, 0, z0), Vector3(0, 0, 1), Vector3(1, 0, 0), z1 - z0]]
	for sd in sides:
		var start: Vector3 = sd[0]
		var right: Vector3 = sd[1]
		var out: Vector3 = sd[2]
		var L: float = sd[3]
		var n := maxi(1, int(L / 9.0))
		for k in n:
			var hs := absi(hash(Vector3i(int(start.x * 3.0), int(start.z * 3.0), k)))
			if hs % 7 == 0:
				# an empty unit: a door to the flats upstairs (or, now and then, a bar), one you can open
				var dt := (k + 0.5) * L / n
				var base := start + right * dt + Vector3(0, y, 0)
				var bar := (hs / 7) % 14 == 0
				var dc: Color = [Color(0.12, 0.2, 0.15), Color(0.08, 0.08, 0.09), Color(0.45, 0.1, 0.08), Color(0.3, 0.2, 0.12)][(hs / 5) % 4]
				Interiors.door_mesh(P, base, out, Color(0.4, 0.06, 0.06) if bar else dc)
				Interiors.add_door(base, out, "bar" if bar else ("flat0" if (hs / 3) % 2 == 0 else "flat1"),
					"The Ninth Circle, a bar" if bar else "the flats upstairs", "BAR" if bar else "")
				continue
			var t := (k + 0.5) * L / n
			var c := start + right * t + Vector3(0, y + 3.75, 0) + out * 0.04
			var w := 3.2 + float(hs % 17) / 10.0
			var idx := Signs.pick("midtown", hs / 7)
			Signs.add(c, right, out, w, w / 4.0, idx, 0.4 + float((hs / 3) % 7) / 10.0)
			if (hs / 11) % 3 == 0:
				# an awning over the window: a sloping canvas and a short valance
				var cloth: Color = City.col([0x2a4a3a, 0x7a2a26, 0x22344e, 0x3a3a3c, 0xc8a050, 0x6a2a4a][(hs / 13) % 6])
				var a0 := start + right * (t - w * 0.55) + Vector3(0, y + 3.05, 0)
				var a1 := start + right * (t + w * 0.55) + Vector3(0, y + 3.05, 0)
				var dn := out * 1.3 - Vector3(0, 0.7, 0)
				P.face([a0, a1, a1 + dn, a0 + dn], out + Vector3(0, 1.8, 0), cloth)
				P.face([a0 + dn, a1 + dn, a1 + dn - Vector3(0, 0.25, 0), a0 + dn - Vector3(0, 0.25, 0)], out, cloth.darkened(0.15))
				if (hs / 23) % 2 == 0:
					# a café: little tables out on the pavement under the awning
					for e: float in [-1.0, 1.0]:
						var tp := start + right * (t + e * w * 0.3) + out * 1.0 + Vector3(0, y, 0)
						Props.bistro(P, tp, right, City.col([0x1e1f20, 0x2a4a3a, 0xd8d4cc][(hs / 29) % 3]))
						col.add_circle(tp.x, tp.z, 0.8, 0, 1.0)
			elif (hs / 11) % 3 == 1 and (hs / 17) % 2 == 0:
				Signs.blade(start + right * (t + w * 0.5 + 0.4) + Vector3(0, y + 2.9, 0), right, out, Signs.pick("midtown", hs / 19), P, 0.6)

## Street clutter by the lamp posts along the kerbs: fire hydrants, litter bins, newspaper boxes,
## bike racks with bikes, parking meters, post boxes. From a hash of each spot.
func _clutter() -> void:
	var y := City.CURB
	for l in lamps:
		var hs := absi(hash(Vector2i(int(l[0] * 4.0), int(l[1] * 4.0))))
		var out := Vector3(l[2], 0, l[3])            # toward the road
		var along := Vector3(-out.z, 0, out.x)
		var p := Vector3(l[0], y, l[1])
		match hs % 6:
			0:
				var q := p + along * 2.2 - out * 0.1
				Props.cyl(P, q, 0.14, 0.55, City.col(0xb8281e), 8)
				Props.cyl(P, q + Vector3(0, 0.55, 0), 0.17, 0.08, City.col(0xb8281e), 8)
				Props.cyl(P, q + Vector3(0, 0.63, 0), 0.08, 0.1, City.col(0xb8281e), 6)
				Props.bar(P, q + Vector3(0, 0.38, 0) - along * 0.22, q + Vector3(0, 0.38, 0) + along * 0.22, 0.05, City.col(0xb8281e))
				col.add_circle(q.x, q.z, 0.2, 0, 0.9)
			1:
				var q := p + along * 1.6 - out * 0.3
				Props.cyl(P, q, 0.3, 0.95, City.col(0x2a3a30), 10)
				Props.cyl(P, q + Vector3(0, 0.95, 0), 0.32, 0.06, City.col(0x1e2420), 10)
				col.add_circle(q.x, q.z, 0.32, 0, 1.1)
			2:
				for k in 3:
					var q := p - along * (1.4 + k * 0.62) - out * 0.4
					var c: Color = City.col([0x2a5aa8, 0xc8302a, 0xe8c030, 0x3a8a4a][(hs / 7 + k) % 4])
					P.box(q.x - 0.24, y, q.z - 0.24, q.x + 0.24, y + 1.15, q.z + 0.24, c)
					P.box(q.x - 0.2, y + 0.75, q.z - 0.2, q.x + 0.2, y + 1.05, q.z + 0.2, City.col(0x2a3038))
			3:
				var yaw := atan2(out.x, out.z)
				for k in 4:
					var q := p + along * (1.5 + k * 0.7) - out * 0.6
					Props.ring(P, q + Vector3(0, 0.38, 0), out, Vector3.UP, 0.35, 0.02, Props.STEEL, 8)
				var rr := Props.R.new(hs)
				for k in 1 + hs % 3:
					Props.bike(P, p + along * (1.5 + k * 1.4) - out * 0.45, yaw, rr)
			4:
				for k in 2:
					var q := p + along * (3.0 + k * 6.0) - out * 0.2
					Props.cyl(P, q, 0.04, 1.15, City.col(0x5a5e62), 6)
					P.box(q.x - 0.12, y + 1.15, q.z - 0.08, q.x + 0.12, y + 1.45, q.z + 0.08, City.col(0x3a3e42))
			5:
				var q := p - along * 1.8 - out * 0.35
				P.box(q.x - 0.3, y, q.z - 0.3, q.x + 0.3, y + 1.2, q.z + 0.3, City.col(0x24456e))
				col.add_circle(q.x, q.z, 0.35, 0, 1.4)
				Props.cyl(P, q + Vector3(0, 1.2, 0) - along * 0.0, 0.3, 0.12, City.col(0x24456e), 8)

func _bench(x: float, z: float, back: float) -> void:
	var y := City.CURB
	P.box(x - 0.9, y + 0.4, z - 0.25, x + 0.9, y + 0.5, z + 0.25, cWood)
	P.box(x - 0.9, y + 0.5, z + back * 0.25 - 0.04, x + 0.9, y + 1.0, z + back * 0.25 + 0.04, cWood)
	P.box(x - 0.85, y, z - 0.2, x - 0.75, y + 0.4, z + 0.2, cDark)
	P.box(x + 0.75, y, z - 0.2, x + 0.85, y + 0.4, z + 0.2, cDark)
	col.add_box(x - 0.9, z - 0.3, x + 0.9, z + 0.3, 0, 1.15)
	for e: float in [-0.42, 0.42]: Props.seat(Vector3(x + e, y, z - back * 0.03), 0.0 if back < 0 else PI)

func _tree(x: float, z: float, s: float) -> void:
	trees.append([x, z, s, City.hexc(R.pick(FALL))])
	col.add_circle(x, z, 0.35 * s)

func _blocks() -> void:
	var W := City.W
	var D := City.D
	var HX := City.block_x(3) + 21
	var HZ := City.block_z(6) + 13
	for bi in City.NX:
		for bj in City.NZ:
			var bx := City.block_x(bi)
			var bz := City.block_z(bj)
			P.sides(bx, 0, bz, bx + W, City.CURB, bz + D, cWalk)
			P.top(bx, bz, bx + W, bz + D, City.CURB, City.finish(cWalk, "slabs"))
			for k in 3:
				var q := bx + W * (k + 0.5) / 3
				lamps.append([q, bz + 0.7, 0, -1]); lamps.append([q, bz + D - 0.7, 0, 1])
			for k in 2:
				var q := bz + D * (k + 0.5) / 2
				lamps.append([bx + 0.7, q, -1, 0]); lamps.append([bx + W - 0.7, q, 1, 0])
			var q := bz + 9
			while q < bz + D - 8:
				if R.next() < 0.65: parked.append([bx - 1.4, q, PI])
				if R.next() < 0.65: parked.append([bx + W + 1.4, q, 0.0])
				q += 6.2
			if City.is_park(bi, bj):
				_park(bi, bj, bx, bz, HX, HZ)
			else:
				var x := bx + 4
				var xe := bx + W - 4
				var za := bz + 4
				var zb := bz + D - 4
				while x < xe - 0.01:
					var rem := xe - x
					var w := 4.0 * (3 + int(R.next() * 5))
					if rem - w < 12: w = rem
					var dd0 := Vector2(x + w / 2 - 20, bz + D / 2 + 90).length()
					var ff := exp(-(dd0 / 230) * (dd0 / 230))
					if w >= 20 and R.next() < 0.1 + 0.5 * ff:
						_add_building(x, za, x + w, zb, true)
					else:
						_add_building(x, za, x + w, za + 20, false)
						_add_building(x, za + 20, x + w, zb, false)
					x += w
				if R.next() < 0.7:
					for tx in [bx + 8, bx + W / 3, bx + 2 * W / 3, bx + W - 8]:
						_tree(tx, bz + 1.4, 0.6 + R.next() * 0.25)
						_tree(tx, bz + D - 1.4, 0.6 + R.next() * 0.25)

func _park(bi: int, bj: int, bx: float, bz: float, HX: float, HZ: float) -> void:
	var W := City.W
	var D := City.D
	var lx0 := bx + 4
	var lz0 := bz + 4
	var lx1 := bx + W - 4
	var lz1 := bz + D - 4
	var mx := bx + W / 2
	var mz := bz + D / 2
	var yy := City.CURB + 0.02
	var lc := cLawn if (bi + bj) % 2 else cLawn2
	DEC.top(lx0, lz0, mx - 1.5, mz - 1.5, yy, lc); DEC.top(mx + 1.5, lz0, lx1, mz - 1.5, yy, lc)
	DEC.top(lx0, mz + 1.5, mx - 1.5, lz1, yy, lc); DEC.top(mx + 1.5, mz + 1.5, lx1, lz1, yy, lc)
	DEC.top(lx0, mz - 1.5, lx1, mz + 1.5, yy, cPath)
	DEC.top(mx - 1.5, lz0, mx + 1.5, mz - 1.5, yy, cPath)
	DEC.top(mx - 1.5, mz + 1.5, mx + 1.5, lz1, yy, cPath)
	if bi == 3 and bj == 6:  # helipad
		P.box(HX - 5, City.CURB, HZ - 5, HX + 5, City.CURB + 0.06, HZ + 5, cConc)
		DEC.top(HX - 2, HZ - 2.4, HX - 1.3, HZ + 2.4, City.CURB + 0.08, cYellow)
		DEC.top(HX + 1.3, HZ - 2.4, HX + 2, HZ + 2.4, City.CURB + 0.08, cYellow)
		DEC.top(HX - 1.3, HZ - 0.35, HX + 1.3, HZ + 0.35, City.CURB + 0.08, cYellow)
	if (bi + bj) % 2 == 1:
		fountains.append([mx, mz])
		col.add_circle(mx, mz, 5.2)
	else:  # a statue on a plinth
		P.box(mx - 1.2, City.CURB, mz - 1.2, mx + 1.2, City.CURB + 1.6, mz + 1.2, cStone)
		P.box(mx - 0.5, City.CURB + 1.6, mz - 0.5, mx + 0.5, City.CURB + 4.2, mz + 0.5, cDark)
		col.add_box(mx - 1.2, mz - 1.2, mx + 1.2, mz + 1.2, 0, 4.35)
	for k in 34:
		var tx := lx0 + 2 + R.next() * (W - 12)
		var tz := lz0 + 2 + R.next() * (D - 12)
		if absf(tx - mx) < 3.5 or absf(tz - mz) < 3.5 or Vector2(tx - mx, tz - mz).length() < 9: continue
		var hd := Vector2(tx - HX, tz - HZ).length()
		if hd < 9:
			tx = HX + (tx - HX) / maxf(hd, 0.001) * 9.5
			tz = HZ + (tz - HZ) / maxf(hd, 0.001) * 9.5
		_tree(tx, tz, 0.9 + R.next() * 0.8)
	var q := lx0 + 6
	while q < lx1 - 4:
		if absf(q - mx) >= 9:
			_bench(q, mz - 2.2, -1); _bench(q, mz + 2.2, 1)
		q += 10

func _promenade() -> void:
	for bi in City.NX:
		var bx := City.block_x(bi)
		P.box(bx, 0, City.ZMIN, bx + City.W, City.CURB, City.Z0, cProm)
		P.box(bx, 0, City.Z1, bx + City.W, City.CURB, City.ZMAX, cProm)
		for k in 4:
			_tree(bx + 10 + k * 20, City.ZMIN + 8, 0.8 + R.next() * 0.3)
			_tree(bx + 10 + k * 20, City.ZMAX - 8, 0.8 + R.next() * 0.3)
	for bj in City.NZ:
		var bz := City.block_z(bj)
		P.box(City.XMIN, 0, bz, City.X0, City.CURB, bz + City.D, cProm)
		P.box(City.X1, 0, bz, City.XMAX, City.CURB, bz + City.D, cProm)
		for k in 2:
			_tree(City.XMIN + 8, bz + 12 + k * 24, 0.8 + R.next() * 0.3)
			_tree(City.XMAX - 8, bz + 12 + k * 24, 0.8 + R.next() * 0.3)
	P.box(City.XMIN, 0, City.ZMIN, City.X0, City.CURB, City.Z0, cProm)
	P.box(City.X1, 0, City.ZMIN, City.XMAX, City.CURB, City.Z0, cProm)
	P.box(City.XMIN, 0, City.Z1, City.X0, City.CURB, City.ZMAX, cProm)
	P.box(City.X1, 0, City.Z1, City.XMAX, City.CURB, City.ZMAX, cProm)

# ---------- tunnel portals at every road end ----------
func _pbox(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, c: Color) -> void:
	P.box(x0, y0, z0, x1, y1, z1, c)
	col.add_box(x0, z0, x1, z1, y0, y1)

func _portals() -> void:
	for ai in City.NX + 1:
		var ax := City.ave_x(ai)
		for r in [[City.ZMIN, City.ZMIN + 12, City.ZMIN, City.ZMIN + 1], [City.ZMAX - 12, City.ZMAX, City.ZMAX - 1, City.ZMAX]]:
			if ai == City.BRIDGE_AVE and r[0] == City.ZMIN: continue   # this road leaves the city as Road 51
			if ai == City.SOUTH_AVE and r[0] == City.ZMAX - 12: continue   # and south as the E4
			_pbox(ax - 12, 0, r[0], ax - 11, 5.5, r[1], cConc)
			_pbox(ax + 11, 0, r[0], ax + 12, 5.5, r[1], cConc)
			_pbox(ax - 12, 5.5, r[0], ax + 12, 7, r[1], cConc)
			P.bottom(ax - 11, r[0], ax + 11, r[1], 5.5, cBlack)
			_pbox(ax - 11, 0, r[2], ax + 11, 5.5, r[3], cBlack)
	for sj in City.NZ + 1:
		var sz := City.st_z(sj)
		for r in [[City.XMIN, City.XMIN + 12, City.XMIN, City.XMIN + 1], [City.XMAX - 12, City.XMAX, City.XMAX - 1, City.XMAX]]:
			if sj == City.BRIDGE_ST and r[0] == City.XMAX - 12: continue   # the bridge to Stadsholmen
			if sj == City.BRIDGE_WST and r[0] == City.XMIN: continue       # the E16 to Norway
			_pbox(r[0], 0, sz - 7, r[1], 5.5, sz - 6, cConc)
			_pbox(r[0], 0, sz + 6, r[1], 5.5, sz + 7, cConc)
			_pbox(r[0], 5.5, sz - 7, r[1], 7, sz + 7, cConc)
			P.bottom(r[0], sz - 6, r[1], sz + 6, 5.5, cBlack)
			_pbox(r[2], 0, sz - 6, r[3], 5.5, sz + 6, cBlack)

# ---------- road paint, crosswalks and signal poles ----------
func _paint() -> void:
	var my := 0.03
	var AW := City.AW
	var SW := City.SW
	for ai in City.NX + 1:
		var ax := City.ave_x(ai)
		for bj in City.NZ:
			var bz := City.block_z(bj)
			DEC.top(ax - 0.35, bz + 5, ax - 0.2, bz + City.D - 5, my, cYellow)
			DEC.top(ax + 0.2, bz + 5, ax + 0.35, bz + City.D - 5, my, cYellow)
			var q := bz + 6
			while q < bz + City.D - 8:
				DEC.top(ax - 5.08, q, ax - 4.92, q + 3, my, cWhite)
				DEC.top(ax + 4.92, q, ax + 5.08, q + 3, my, cWhite)
				q += 9
		for sj in City.NZ + 1:
			var sz := City.st_z(sj)
			var q := ax - AW / 2 + 1
			while q < ax + AW / 2 - 1.2:
				DEC.top(q, sz - SW / 2 - 3.5, q + 0.6, sz - SW / 2 - 0.5, my, cWhite)
				DEC.top(q, sz + SW / 2 + 0.5, q + 0.6, sz + SW / 2 + 3.5, my, cWhite)
				q += 1.2
			q = sz - SW / 2 + 1
			while q < sz + SW / 2 - 1.2:
				DEC.top(ax - AW / 2 - 3.5, q, ax - AW / 2 - 0.5, q + 0.6, my, cWhite)
				DEC.top(ax + AW / 2 + 0.5, q, ax + AW / 2 + 3.5, q + 0.6, my, cWhite)
				q += 1.2
			DEC.top(ax + 0.5, sz + SW / 2 + 4.4, ax + 9.8, sz + SW / 2 + 4.8, my, cWhite)
			DEC.top(ax - 9.8, sz - SW / 2 - 4.8, ax - 0.5, sz - SW / 2 - 4.4, my, cWhite)
			DEC.top(ax - AW / 2 - 4.8, sz + 0.4, ax - AW / 2 - 4.4, sz + 6.4, my, cWhite)
			DEC.top(ax + AW / 2 + 4.4, sz - 6.4, ax + AW / 2 + 4.8, sz - 0.4, my, cWhite)
			for s in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var px: float = ax + s[0] * (AW / 2 + 0.8)
				var pz: float = sz + s[1] * (SW / 2 + 0.8)
				P.box(px - 0.08, City.CURB, pz - 0.08, px + 0.08, City.CURB + 4.4, pz + 0.08, cDark)
				P.box(px - 0.22, City.CURB + 4.4, pz - 0.22, px + 0.22, City.CURB + 5.9, pz + 0.22, cDark)
				col.add_circle(px, pz, 0.2)
				sig_a.append([px, pz]); sig_s.append([px, pz])
	for sj in City.NZ + 1:
		var sz := City.st_z(sj)
		for bi in City.NX:
			var bx := City.block_x(bi)
			DEC.top(bx + 5, sz - 0.08, bx + City.W - 5, sz + 0.08, my, cYellow)

# ---------- instanced props ----------
func _multi(mesh: Mesh, mat: Material, count: int, colors := false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	City.vis(mi, 900.0)      # water tanks, signals: street detail, not skyline
	root.add_child(mi)
	return mm

func _lambert(c: Color, vertex_colors := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.vertex_color_use_as_albedo = vertex_colors
	return m

func _trs(x: float, y: float, z: float, yaw: float, s: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(s), Vector3(x, y, z))

## Lumpy crown: several displaced spheres merged into one mesh, darker underneath and inside.
static func foliage_mesh(nb: int, sd: int, segs := 12, rings := 7) -> ArrayMesh:
	var st := [sd]
	var rr := func() -> float:
		st[0] = (st[0] * 16807) % 2147483647
		return float(st[0] - 1) / 2147483646.0
	var sph := SphereMesh.new()
	sph.radius = 1.0; sph.height = 2.0; sph.radial_segments = segs; sph.rings = rings
	var base: Array = sph.get_mesh_arrays()
	var bv: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var bi: PackedInt32Array = base[Mesh.ARRAY_INDEX]
	var pos := PackedVector3Array()
	var cols := PackedColorArray()
	var ind := PackedInt32Array()
	for k in nb:
		var a: float = k * 2.4 + rr.call() * 0.6
		var d: float = (0.42 + rr.call() * 0.18) if k else 0.0
		var cx := cos(a) * d
		var cz := sin(a) * d
		var cy: float = ((rr.call() - 0.35) * 0.45) if k else 0.12
		var r: float = (0.5 + rr.call() * 0.2) if k else 0.72
		var off := pos.size()
		for v in bv:
			var nn := 1 + 0.16 * sin(v.x * 5.1 + k * 1.7) * sin(v.y * 4.3 + v.z * 3.7 + k) + 0.08 * sin(v.z * 9.7 + v.x * 6.1)
			var p := Vector3(cx + v.x * r * nn, cy + v.y * r * nn * 0.9, cz + v.z * r * nn)
			pos.append(p)
			var sh := 0.55 + 0.5 * clampf((p.y + 0.75) / 1.4, 0, 1) + 0.12 * (Vector2(p.x, p.z).length() - 0.4)
			var val := minf(1.15, sh) * (0.92 + 0.16 * sin(p.x * 7 + p.z * 5))
			cols.append(Color(val, val * 1.02, val * 0.96))
		for i in bi: ind.append(i + off)
	var stt := SurfaceTool.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = ind
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	stt.create_from(tmp, 0)
	stt.generate_normals()
	return stt.commit()

func _props() -> void:
	# trees
	# street trees: the card trees (Flora), three variants of a broad street tree, each tinted with
	# its autumn colour (the same two draws per tree as the old blob crowns, so the city is unchanged)
	var lists := [[], [], []]
	for i in trees.size():
		var t: Array = trees[i]
		var s: float = t[2]
		var yaw := R.next() * 6
		var k := 0.62 * s * (0.9 + R.next() * 0.3)
		var tint: Color = (t[3] as Color).lerp(Color.WHITE, 0.35)
		lists[i % 3].append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(k, k, k)), Vector3(t[0], City.CURB, t[1])), tint])
	lists.append(lists[0] + lists[1] + lists[2])     # every tree again, as the few-card far version
	for v in 4:
		if lists[v].is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Flora.mesh("oak", v) if v < 3 else Flora.far("oak")
		mm.instance_count = lists[v].size()
		for q in lists[v].size():
			mm.set_instance_transform(q, lists[v][q][0])
			mm.set_instance_color(q, lists[v][q][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if v == 3: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

	# street lamps
	var dark := _lambert(City.hexc(0x26282c))
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07; pole.bottom_radius = 0.11; pole.height = 7; pole.radial_segments = 6; pole.rings = 1
	var arm := BoxMesh.new(); arm.size = Vector3(0.08, 0.08, 2.3)
	var head := BoxMesh.new(); head.size = Vector3(0.34, 0.12, 0.8)
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.albedo_color = City.hexc(0x777777)
	var mp := _multi(pole, dark, lamps.size())
	var ma := _multi(arm, dark, lamps.size())
	var mh := _multi(head, lamp_mat, lamps.size())
	for i in lamps.size():
		var l: Array = lamps[i]
		var yaw := atan2(l[2], l[3])
		var b := Basis(Vector3.UP, yaw)
		var o := Vector3(l[0], City.CURB, l[1])
		mp.set_instance_transform(i, Transform3D(b, o + Vector3(0, 3.5, 0)))
		ma.set_instance_transform(i, Transform3D(b, o + b * Vector3(0, 6.95, 1.1)))
		mh.set_instance_transform(i, Transform3D(b, o + b * Vector3(0, 6.88, 2.2)))
		var c := o + b * Vector3(0, 0, 2.2)
		var hs := 4.2
		var py := City.ground_y(c.x, c.z) + 0.05
		POOL.top(c.x - hs, c.z - hs, c.x + hs, c.z + hs, py, Color.WHITE)
	pool_mat = StandardMaterial3D.new()
	pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.no_depth_test = false
	pool_mat.disable_fog = true
	pool_mat.albedo_texture = CityTextures.pool()
	pool_mat.albedo_color = Color(1, 1, 1, 0)
	pool_mat.render_priority = 2
	# pools use 0..1 UVs per quad
	var pm := POOL.to_mesh()
	_add_mesh(pm, pool_mat, false)

	# rooftop water towers
	var tank := CylinderMesh.new(); tank.top_radius = 1.5; tank.bottom_radius = 1.5; tank.height = 3; tank.radial_segments = 10
	var cap := CylinderMesh.new(); cap.top_radius = 0.0; cap.bottom_radius = 1.7; cap.height = 1.2; cap.radial_segments = 10
	var mt := _multi(tank, _lambert(City.hexc(0x6e5440)), towers.size())
	var mc := _multi(cap, _lambert(City.hexc(0x3b3330)), towers.size())
	for i in towers.size():
		var t: Array = towers[i]
		mt.set_instance_transform(i, Transform3D(Basis(), Vector3(t[0], t[1] + 3.7, t[2])))
		mc.set_instance_transform(i, Transform3D(Basis(), Vector3(t[0], t[1] + 5.8, t[2])))

	# fountains
	water_mat = ShaderMaterial.new()
	water_mat.shader = preload("res://shaders/water.gdshader")
	for f in fountains:
		for part in [[5.0, 5.0, 0.7, 0.35, _lambert(City.hexc(0xa7a39b))], [4.5, 4.5, 0.72, 0.36, water_mat], [0.5, 0.8, 2.6, 1.3, _lambert(City.hexc(0x8d8a84))]]:
			var cy := CylinderMesh.new()
			cy.top_radius = part[0]; cy.bottom_radius = part[1]; cy.height = part[2]; cy.radial_segments = 28
			var mi := MeshInstance3D.new()
			mi.mesh = cy
			mi.material_override = part[4]
			mi.position = Vector3(f[0], City.CURB + part[3], f[1])
			root.add_child(mi)

	# traffic signals: three lamps per head, one material per lamp colour per direction
	var unit := BoxMesh.new()
	sig_mats_ave = _sig_set(unit, sig_a, Vector3(0.26, 0.26, 0.56))
	sig_mats_st = _sig_set(unit, sig_s, Vector3(0.56, 0.26, 0.26))

func _sig_set(unit: Mesh, list: Array, sc: Vector3) -> Array:
	var out := []
	for k in 3:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var mm := _multi(unit, m, list.size())
		for i in list.size():
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(sc), Vector3(list[i][0], City.CURB + 5.6 - k * 0.42, list[i][1])))
		out.append(m)
	return out

func _water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(Planet.D0 * 2.0 + 400.0, Planet.D0 * 2.0 + 400.0)   # the map's flat circle (planet.gd), and a little over
	plane.subdivide_width = 0
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = water_mat
	water_mat.set_shader_parameter("cap", Vector3(Planet.C.x, Planet.C.y, Planet.D0))
	mi.position = Vector3(Planet.C.x, City.WATER_Y, Planet.C.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

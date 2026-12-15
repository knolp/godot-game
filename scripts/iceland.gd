class_name IcelandLand
extends DenmarkLand
## Iceland, far out in the north-west across open sea: the Ring Road round the island, Reykjavík's
## corrugated-iron old town under Hallgrímskirkja, the fishing villages in their fjords, turf
## farms and hay fields in the green lowlands, black-sand beaches and moss-grown lava, the brown
## highland desert crossed by the F-roads, the ice caps, the rivers with Gullfoss, Dettifoss and
## Goðafoss, Geysir's hot spring field, the Blue Lagoon, and Fagradalsfjall erupting.
##
## Made offline as Denmark is (tools/iceland_gen.py and tools/iceland_plan.py, read from
## data/iceland.bin and data/iceland.json), laid out with Norway's terrain and road code; this
## class says what the land is, is_build.gd puts up what stands on it, mostly from the Blender
## models in assets/models/iceland/.

const IS_DATA := "res://data/iceland.json"
const IS_BIN := "res://data/iceland.bin"
const IS_PLAN := "res://data/iceland_plan.bin"

# kinds of ground (the generator's)
const I_SEA := 0
const I_HAY := 1
const I_PAST := 2
const I_MOSS := 3
const I_DESERT := 4
const I_BLACK := 5
const I_BEACH := 6
const I_TOWN := 7
const I_ICE := 8
const I_RHYO := 9
const I_LAVA := 10
const I_GEO := 11
const I_BIRCH := 12
const I_CITY := 13
const I_LUPINE := 14
const I_HEATH := 15
const I_SANDUR := 16

var rivers: Array = []            # [{n, pts: PackedVector2Array, lvl: PackedFloat32Array, w: PackedFloat32Array, falls}]
var river_cells := {}             # Vector2i(20 m cell) -> [[river index, k]]
var lagoon_mat: StandardMaterial3D

func _grid() -> void:
	X0 = -8900.0
	X1 = -3700.0
	Z0 = -5150.0
	Z1 = -1750.0
	NXC = 520
	NZC = 340
	MNX = 2600
	MNZ = 1700

func _features() -> void:
	moose = false
	power_lines = false
	n_field.seed = 909; n_field.frequency = 0.01
	if not FileAccess.file_exists(IS_DATA): return
	D = JSON.parse_string(FileAccess.get_file_as_string(IS_DATA))
	CPH_Y = 2.5
	var n := (NXC + 1) * (NZC + 1)
	var raw := FileAccess.get_file_as_bytes(IS_BIN).decompress(int(D.raw), FileAccess.COMPRESSION_GZIP)
	if raw.size() < n * 11:
		push_error("iceland.bin is short: %d" % raw.size())
		return
	DH = raw.slice(0, n * 4).to_float32_array()
	DC = raw.slice(n * 4, n * 7)
	DK = raw.slice(n * 7, n * 8)
	DR = raw.slice(n * 8, n * 9)
	SDB = raw.slice(n * 9, n * 11)
	PW = int(D.plan_w); PH = int(D.plan_h)
	PL = FileAccess.get_file_as_bytes(IS_PLAN).decompress(PW * PH, FileAccess.COMPRESSION_GZIP)
	for l in D.lakes:
		_lake(l[0], Vector2(l[1], l[2]), float(l[3]), float(l[4]), false)
	for f in D.features:
		if f.k == "tjornin": _lake("Tjörnin", Vector2(f.x, f.z), 26.0, 17.0, false)
	for l in lakes:
		if l.name == "Bláa lónið": l.k3 = 0.18; l.k5 = 0.12
	# the rivers: their lines, water levels and widths, and a lookup by 20 m cell
	for ri in D.rivers.size():
		var r: Dictionary = D.rivers[ri]
		var pts := PackedVector2Array()
		var lv := PackedFloat32Array()
		var ww := PackedFloat32Array()
		for q in r.p:
			pts.append(Vector2(q[0], q[1])); lv.append(q[2]); ww.append(q[3])
		rivers.append({"n": r.n, "pts": pts, "lvl": lv, "w": ww, "falls": r.falls})
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var hw := maxf(ww[k], ww[k + 1]) + 2.0
			for cx in range(floori((minf(a.x, b.x) - hw) / 20.0), floori((maxf(a.x, b.x) + hw) / 20.0) + 1):
				for cz in range(floori((minf(a.y, b.y) - hw) / 20.0), floori((maxf(a.y, b.y) + hw) / 20.0) + 1):
					var c := Vector2i(cx, cz)
					if not river_cells.has(c): river_cells[c] = []
					river_cells[c].append([ri, k])
	ok = true

# ---------- queries ----------
func contains(x: float, z: float) -> bool:
	return x > X0 and x < X1 and z > Z0 and z < Z1

func in_cph(_x: float, _z: float) -> bool: return false

## The river's water surface at (x, z) (with margin m out from its banks), or NAN.
func river_at(x: float, z: float, m := 0.0) -> float:
	var key := Vector2i(floori(x / 20.0), floori(z / 20.0))
	if not river_cells.has(key): return NAN
	var p := Vector2(x, z)
	var best := NAN
	var bd := INF
	for e in river_cells[key]:
		var r: Dictionary = rivers[e[0]]
		var k: int = e[1]
		var a: Vector2 = r.pts[k]
		var b: Vector2 = r.pts[k + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		var w: float = lerpf(r.w[k], r.w[k + 1], t) + m
		if d < w and d < bd:
			bd = d
			best = lerpf(r.lvl[k], r.lvl[k + 1], t) if t < 0.5 or not _falls_at(r, k) else float(r.lvl[k + 1])
	return best

func _falls_at(r: Dictionary, k: int) -> bool:
	for f in r.falls:
		if int(f[0]) == k + 1: return true
	return false

func grip(x: float, z: float) -> float:
	var m := mask_at(x, z)
	if m & M_ROAD: return 0.9
	match kind_at(x, z):
		I_ICE: return 0.3
		I_BLACK, I_BEACH, I_SANDUR: return 0.52
		I_DESERT, I_LAVA: return 0.58
	return 0.62

func place_name(x: float, z: float) -> Array:
	var best := []
	var bd := INF
	for p in places:
		var d := Vector2(x - p[1], z - p[2]).length()
		if d < p[3] and d < bd:
			bd = d
			best = [p[0], p[4]]
	if not best.is_empty(): return best
	if kind_at(x, z) == I_ICE:
		for ic in D.ice:
			if Vector2((x - ic[1]) / ic[3], (z - ic[2]) / ic[4]).length() < 1.25: return [ic[0], "Jökull"]
	var r := region_at(x, z)
	if r > 0 and r < D.regions.size(): return [D.regions[r], "Ísland"]
	return ["Ísland", "Ísland"]

# ---------- the land ----------
func _lake_area() -> String: return "Ísland"

## Roads are laid on the land; over a river they rise onto a one-lane bridge, and the F-roads
## go through it (a ford); over the sea (a fjord's mouth) they rise as Denmark's do.
func _road_ground(x: float, z: float) -> float:
	var s := sd(x, z)
	if s < 1.0: return maxf(terrain(x, z), 2.8 + clampf(-s, 0.0, 70.0) * 0.12)
	var rv := river_at(x, z, 3.0)
	if not is_nan(rv): return maxf(terrain(x, z), rv + 1.6)
	return terrain(x, z)

func _keep_ground(x: float, z: float) -> bool:
	# (the sea's edge is left as it is, but not a cliff standing at it: a road below one cuts in)
	return (sd(x, z) < 2.0 and terrain(x, z) < 1.5) or not is_nan(river_at(x, z, 1.5))

func _layout_roads() -> void:
	if not ok: return
	for r in D.roads:
		var ctrl := []
		for q in r.p:
			var y: float = NAN if q[2] == null else float(q[2])
			ctrl.append(Vector3(q[0], y, q[1]))
		_road(r.n, ctrl, float(r.w), r.k)
		if r.has("terminus"): roads[roads.size() - 1]["terminus"] = r.terminus

## Over a river a road's height is held: the F-roads ford it, down on its bed; every other road
## crosses on a one-lane bridge, its deck kept up over the water (smoothing mustn't sag it in).
func _ford_y(r: Dictionary, p: Vector2) -> float:
	if r.kind == "track":
		var rv := river_at(p.x, p.y, 2.0)
		if is_nan(rv) or rv > terrain(p.x, p.y) + 6.0: return NAN
		# (a real glacier-river ford: two thirds of a metre over the gravel, deeper than an
		# ordinary car's air intake, nothing to a Super Jeep or a horse)
		return rv - 0.72
	var rb := river_at(p.x, p.y, 3.0)
	# (only a river down at the road's level is one it crosses: one up a hillside beside a road
	# in a cutting isn't)
	if is_nan(rb) or rb > terrain(p.x, p.y) + 6.0: return NAN
	return maxf(terrain(p.x, p.y), rb + 1.8)

func _over_water(p: Vector2, y: float) -> bool:
	if not contains(p.x, p.y): return true
	if sd(p.x, p.y) < 0.5 and y > terrain(p.x, p.y) + 1.0: return true
	var rv := river_at(p.x, p.y, 1.0)
	return not is_nan(rv) and y > rv + 0.6

func centre_paint() -> Color: return City.col(0xe8d050)

# ---------- places ----------
func _settlement_pads() -> void:
	if not ok: return
	for b in D.buildings:
		var r := maxf(float(b[5]), float(b[6])) * 0.62 + 2.0
		_stamp(b[1], b[2], r, M_CLEAR)
	for f in D.features:
		var r: float = {"farm": 30.0, "church": 12.0, "house": 6.0, "fishrack": 6.0, "hallgrimskirkja": 40.0, "harpa": 36.0, "perlan": 26.0,
			"tjornin": 30.0, "geysir": 50.0, "greenhouses": 30.0, "powerplant": 50.0, "glaumbaer": 22.0, "airport": 0.0, "hut": 6.0,
			"lighthouse": 8.0, "thingvellir": 24.0, "sunvoyager": 6.0, "dc3": 12.0, "pier": 4.0}.get(f.k, 0.0)
		if r > 0.0: _stamp(f.x, f.z, r, M_CLEAR)
		if f.k in ["farm", "church", "hallgrimskirkja", "harpa", "perlan", "greenhouses", "powerplant", "glaumbaer", "hut", "thingvellir"]:
			var c := Vector2(f.x, f.z)
			var lr: float = {"farm": 24.0, "hallgrimskirkja": 34.0, "harpa": 32.0, "perlan": 22.0, "greenhouses": 26.0, "powerplant": 40.0, "glaumbaer": 18.0, "hut": 5.0, "thingvellir": 18.0}.get(f.k, 10.0)
			_level(c, lr, terrain(c.x, c.y))
		if f.k == "airport": _airfield(Vector2(f.x, f.z), float(f.yaw), f.get("fixed", false))
		if f.k == "pier": _dredge(Vector2(f.x, f.z), float(f.yaw), float(f.len))
		if f.k == "jokulsarlon": _deepen(Vector2(f.x, f.z), 170.0, 95.0, 9.0)

## A lagoon's bed lowered (Jökulsárlón is Iceland's deepest lake, not a puddle): deeper the further
## from its shore, down to `depth` under the sea's level, within an ellipse round c.
func _deepen(c: Vector2, rx: float, rz: float, depth: float) -> void:
	for j in range(maxi(0, int((c.y - rz - Z0) / CS)), mini(NZC, int((c.y + rz - Z0) / CS) + 1) + 1):
		for i in range(maxi(0, int((c.x - rx - X0) / CS)), mini(NXC, int((c.x + rx - X0) / CS) + 1) + 1):
			var nn := j * (NXC + 1) + i
			if H[nn] > City.WATER_Y + 0.2: continue
			var x := X0 + i * CS
			var z := Z0 + j * CS
			var e := Vector2((x - c.x) / rx, (z - c.y) / rz).length()
			if e > 1.0: continue
			var t := clampf((-sd(x, z) - 2.0) / 14.0, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, e))
			H[nn] = minf(H[nn], lerpf(H[nn], City.WATER_Y - depth, t))

## The harbour alongside a pier dredged to 5 m, so a boat lies afloat at it (the sea off Iceland's
## villages shoals to a metre or two): along both sides and round the end, easing back to the
## natural bottom 14 m out; only the sea bed is touched, never the shore.
func _dredge(p: Vector2, a: float, ln: float) -> void:
	var u := Vector2(cos(a), sin(a))
	var n := Vector2(-u.y, u.x)
	var c := p + u * (ln * 0.5 + 4.0)
	var reach := ln * 0.5 + 26.0
	for j in range(maxi(0, int((c.y - reach - Z0) / CS)), mini(NZC, int((c.y + reach - Z0) / CS) + 1) + 1):
		for i in range(maxi(0, int((c.x - reach - X0) / CS)), mini(NXC, int((c.x + reach - X0) / CS) + 1) + 1):
			var nn := j * (NXC + 1) + i
			if H[nn] > City.WATER_Y + 0.5: continue
			var q := Vector2(X0 + i * CS, Z0 + j * CS) - c
			var along := absf(q.dot(u)) - (ln * 0.5 + 6.0)
			var across := absf(q.dot(n)) - 12.0
			var out := maxf(along, across)
			var t := 1.0 - smoothstep(0.0, 14.0, out)
			if t > 0.0: H[nn] = minf(H[nn], lerpf(H[nn], City.WATER_Y - 3.4, t))

var runway := []        # [centre, along, half length, half width, y]
## Keflavík: a level strip for the runway (the terminal stands beside it).
func _airfield(c0: Vector2, yaw0: float, chosen := false) -> void:
	var hl := 260.0
	if chosen:
		# (the plan chose its place already, knowing every road and town: build it there)
		_airfield_at(c0, yaw0, hl)
		return
	# the flattest spot nearby, on land and clear of the towns
	var best := -INF
	var c := c0
	var yaw := yaw0
	for dy in range(-4, 5):
		var yw := yaw0 + dy * 0.12
		var uu := Vector2(cos(yw), sin(yw))
		var nn := Vector2(-uu.y, uu.x)
		for ox in range(-15, 16):
			for oz in range(-8, 9):
				var cc := c0 + Vector2(ox * 20.0, oz * 20.0)
				var hs := PackedFloat32Array()
				var dry := INF
				for k in range(-4, 5):
					for e: float in [-25.0, 0.0, 25.0, 70.0]:
						var q := cc + uu * hl * k / 4.0 + nn * e
						hs.append(terrain(q.x, q.y))
						dry = minf(dry, sd(q.x, q.y))
				if dry < 15.0: continue
				var mean := 0.0
				for v in hs: mean += v
				mean /= hs.size()
				var vr := 0.0
				for v in hs: vr += (v - mean) * (v - mean)
				var score := -sqrt(vr / hs.size()) - cc.distance_to(c0) * 0.004
				# (across no road: a runway doesn't cut a highway)
				for k in range(-5, 6):
					for e: float in [-110.0, -70.0, -35.0, 0.0, 40.0, 80.0, 106.0, 130.0]:
						var rq := cc + uu * hl * k / 4.0 + nn * e
						if not is_nan(road_y(rq.x, rq.y)): score = -INF
				for t in D.towns:
					var tc := Vector2(t[1], t[2])
					for k in range(-4, 5):
						if (cc + uu * hl * k / 4.0).distance_to(tc) < float(t[3]) + 70.0: score = -INF
				if score > best:
					best = score; c = cc; yaw = yw
	_airfield_at(c, yaw, hl)
	print("  iceland: the runway searched for, score %.0f" % best)

func _airfield_at(c: Vector2, yaw: float, hl: float) -> void:
	var u := Vector2(cos(yaw), sin(yaw))
	var y := 0.0
	var cnt := 0
	for k in range(-10, 11):
		var q := c + u * hl * k / 10.0
		y += terrain(q.x, q.y); cnt += 1
	y = maxf(y / cnt, 3.0)
	runway = [c, u, hl, 22.0, y]
	print("  iceland: the runway at %s, yaw %.2f, %.1f m up" % [c, yaw, y])
	var nrm := Vector2(-u.y, u.x)
	for j in NZC + 1:
		var z := Z0 + j * CS
		for i in NXC + 1:
			var x := X0 + i * CS
			var d := Vector2(x, z) - c
			var a := absf(d.dot(u))
			var b := absf(d.dot(nrm))
			if a > hl + 60.0 or b > 120.0: continue
			var t := 1.0 - smoothstep(0.0, 60.0, maxf(a - hl, b - 70.0))
			if t > 0.0 and not is_nan(road_y(x, z)): continue
			var n := j * (NXC + 1) + i
			H[n] = lerpf(H[n], y - 0.1, t)
	var s := -hl
	while s <= hl:
		var q := c + u * s
		_stamp(q.x, q.y, 70.0, M_CLEAR)
		s += 30.0

func _places() -> void:
	if not ok: return
	A.height_fn = Callable(self, "terrain")
	builder = IsBuild.new(self)
	builder.build_all()
	for l in D.labels:
		places.append([l[0], l[1], l[2], l[3], l[4]])
	A.height_fn = Callable()

func _welcome() -> void:
	if not ok or runway.is_empty(): return
	var c: Vector2 = runway[0] + Vector2(-runway[1].y, runway[1].x) * 95.0
	_sign(c + runway[1] * 30.0, "VELKOMIN TIL ÍSLANDS", Color("02529c"), atan2(runway[1].y, runway[1].x))

func _details() -> void:
	if not ok: return
	var F := GeoBuilder.new()
	var G := GeoBuilder.new()
	_furnish(F, G)
	Props.commit(F, root, G)
	_direction_signs()
	builder.details()

## The lakes: the Blue Lagoon is milky blue; the rest are Norway's (their meshes are the root's
## only children drawn with the water, in the lakes' order).
func _lake_meshes() -> void:
	lagoon_mat = StandardMaterial3D.new()
	lagoon_mat.albedo_color = Color("7ec8d0")
	lagoon_mat.roughness = 0.12
	lagoon_mat.metallic_specular = 0.7
	super()
	var idx := 0
	for ch in root.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).material_override == water_mat:
			if idx < lakes.size() and lakes[idx].name == "Bláa lónið": (ch as MeshInstance3D).material_override = lagoon_mat
			idx += 1

# ---------- colours ----------
func _terrain_color(x: float, z: float, h: float, sl: float) -> Color:
	if not ok: return City.col(0x3a6a8a)
	var n := _gi(x, z)
	var c := Color8(DC[n * 3], DC[n * 3 + 1], DC[n * 3 + 2]).srgb_to_linear()
	var k := DK[n]
	var m := mask_at(x, z)
	if k == I_SEA and h > 0.2: c = City.col(0x6a7050)
	if m & M_CLEAR and not (m & M_ROAD) and (k == I_HAY or k == I_PAST) and sl < 0.4: c = c.lerp(City.col(0x6a9a3e), 0.3)
	# bare basalt shows on the steep faces (not on the ice), banded with scree
	if k != I_ICE and sl > 0.7:
		var rock := City.col(0x3e3c3a) if (int(h / 4.0) % 3) != 0 else City.col(0x55504a)
		c = c.lerp(rock, smoothstep(0.7, 1.5, sl))
	# the river channels: wet gravel
	if not is_nan(river_at(x, z, 4.0)) and k != I_ICE: c = c.lerp(City.col(0x5a5a58), 0.5)
	return c

func forest_cover(x: float, z: float, h: float, sl: float) -> float:
	if not ok or h < 1.2: return 0.0
	if mask_at(x, z) & (M_CLEAR | M_ROAD): return 0.0
	if kind_at(x, z) == I_BIRCH: return 0.6
	return 0.0

func map_color(x: float, z: float) -> Variant:
	if not contains(x, z): return null
	var by := bridge_y(x, z)
	if by > -90: return Color("8a8e92")
	var l := lake_at(x, z)
	if not l.is_empty(): return Color("7ec8d0") if l.name == "Bláa lónið" else Color("2f6688")
	if not is_nan(river_at(x, z)): return Color("3f78a0")
	var h := terrain(x, z)
	if h < -0.4: return null
	var pl := plan_at(x, z)
	if pl == 1: return Color("c06a58")
	if mask_at(x, z) & M_ROAD: return Color("4a4d52")
	match pl:
		2: return Color("5a5d62")
		3, 5: return Color("7aae58")
		4: return Color("cfc8b8")
	var n := _gi(x, z)
	var c := Color8(DC[n * 3], DC[n * 3 + 1], DC[n * 3 + 2])
	return c.lightened(0.06)

# ---------- trees ----------
## Few trees: birch woods at Hallormsstaður and Þórsmörk, a shelter belt round some farms, willow
## scrub along the rivers, the odd rowan in the towns' gardens.
func _forests() -> void:
	if not ok: return
	var step := 8.5
	var summer := {}
	var count := 0
	var key_of := func(x: float, z: float) -> int: return int(floor((x - X0) / FTILE)) * 100 + int(floor((z - Z0) / FTILE))
	var z := Z0 + 12.0
	while z < Z1 - 10.0:
		var x := X0 + 12.0
		while x < X1 - 10.0:
			var px := x + (R.next() - 0.5) * step * 0.9
			var pz := z + (R.next() - 0.5) * step * 0.9
			x += step
			var k := kind_at(px, pz)
			if not (k == I_BIRCH or k == I_PAST or k == I_HEATH or k == I_TOWN): continue
			var h := terrain(px, pz)
			if h < 1.2: continue
			if mask_at(px, pz) & (M_CLEAR | M_ROAD): continue
			if not lake_at(px, pz).is_empty() or not is_nan(river_at(px, pz, 2.0)): continue
			var roll := R.next()
			var kind := ""
			var s := 0.55 + R.next() * 0.45
			match k:
				I_BIRCH:
					if roll < 0.7: kind = "birch" if R.next() < 0.85 else "spruce"
				I_HEATH:
					if roll < 0.012: kind = "shrub"; s = 0.5 + R.next() * 0.3
				I_PAST:
					if roll < 0.004: kind = "birch"
				I_TOWN:
					if roll < 0.05: kind = "birch" if R.next() < 0.6 else "shrub"
			if kind == "": continue
			var key: int = key_of.call(px, pz)
			if not summer.has(key): summer[key] = []
			summer[key].append([kind, Vector3(px, h, pz), s])
			if kind in ["birch", "spruce"]: col.add_circle(px, pz, 0.25 * s, h - 1, h + 7 * s)
			count += 1
		z += step
	for l in lakes:
		if l.name == "Bláa lónið" or l.name == "Öskjuvatn": continue
		for k in 40:
			var a := R.next() * TAU
			var q: Vector2 = l.c + Vector2(cos(a) * l.rx, sin(a) * l.rz) * _lake_r(l, a) * (0.93 + R.next() * 0.08)
			if mask_at(q.x, q.y) & M_ROAD: continue
			var key: int = key_of.call(q.x, q.y)
			if not summer.has(key): summer[key] = []
			summer[key].append(["reed_lake", Vector3(q.x, l.level - 1.2, q.y), 0.7 + R.next() * 0.4])
	for key in summer:
		var node := Node3D.new()
		node.name = "forest_%d" % key
		root.add_child(node)
		A.cur = node
		A.trees = summer[key]
		A._plant()
	A.trees = []
	print("  iceland trees: %d" % count)

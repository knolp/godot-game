class_name Fyrisstad
extends RefCounted
## Fyrisstad: a town in Småland modelled on Uppsala, built exactly from its plan (data/fyrisstad.json,
## made by the planning tools: a thousand years of growth simulated era by era, this is how it stood
## in 2010). The Småland builder (south.gd) asks it for the ground, the lake, the river, the streets,
## then has it put up the buildings, the squares and the trees, and colour the map.
##
## Coordinates are the game's (x east, z south). Nothing here is random: a house's colours come from
## its index, so the town looks the same every time.

const DATA := "res://data/fyrisstad.json"
const FEATHER := 90.0            # the town's levelled ground blends into the land around over this
const LAKE_LEVEL := 9.6          # Ekoln
const RIVER_TOP := 18.6          # Fyrisån's water where it enters from the north
const CDX := -575.0              # Domkyrkan's crossing (the plan's numbers)
const CDZ := 1512.0

## Where Småland takes over from Norway (Dalsland) so the whole town is in one region.
const CUT := Vector2(-912.0, 1138.0)
static var shared: Fyrisstad

var S                            # the region that owns us (SouthLand; NorthLand for Åbo)
var area := "Fyrisstad"          # the place name and the prefix of the town's road names
var river_top := RIVER_TOP
var river_end := LAKE_LEVEL - 0.05
var snow_roofs := false
var sign_set := "sweden"       # which shop signs (Signs): Swedish here, Finnish/Swedish in Åbo
var span_margin := 4.0           # a bridge reaches this far past the water's edge
var bridge_spans: Array = []     # [distance along the river, headroom under the deck in m]
var era_col: Dictionary = ERA_COL
var ok := false
var D: Dictionary
var box: Rect2
var river := PackedVector2Array()
var river_s := PackedFloat32Array()
var river_len := 0.0
var river_box: Rect2
var RW := 13.0
var lake := {}
var farm_g := PackedByteArray()  # 8 m cells: farmland
var farm_w := 0
var dev_g := PackedByteArray()   # 4 m cells: built-up ground (lawns, not fields)
var dev_w := 0
var bld_g := PackedByteArray()   # 2 m cells: building, by era (for the map)
var bld_w := 0
var pads := []                   # [centre, radius]: level ground for the cathedral and the castle
var pad_y := {}
var parks := []                  # [kind, name, PackedVector2Array, Rect2]
var places := []

const ERA_COL := {1000: "4a2a1c", 1270: "6e3322", 1550: "8e3f26", 1643: "ad4c2a", 1702: "c45f30", 1866: "d9803a",
	1900: "d8a640", 1930: "e9d27a", 1950: "86b0a0", 1965: "5b82b0", 1975: "7b6fb8", 1985: "e88a68", 2010: "b45f9a"}

func _init(south, path := DATA) -> void:
	S = south
	if not FileAccess.file_exists(path): return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY: return
	D = parsed
	var b: Array = D.bounds
	box = Rect2(b[0], b[2], b[1] - b[0], b[3] - b[2])
	for q in D.river: river.append(Vector2(q[0], q[1]))
	RW = D.river_w
	river_s.append(0.0)
	for k in range(1, river.size()):
		river_s.append(river_s[k - 1] + river[k].distance_to(river[k - 1]))
	river_len = river_s[river_s.size() - 1]
	river_box = Rect2(river[0], Vector2.ZERO)
	for q in river: river_box = river_box.expand(q)
	river_box = river_box.grow(40.0)
	lake = D.get("lake", {})
	if D.has("eras"):
		# a plan with its own eras: the plan renderer's colour sequence spread over them
		var seq := ["4a2a1c", "6e3322", "8e3f26", "ad4c2a", "c45f30", "d9803a", "d8a640", "e9d27a", "86b0a0", "5b82b0", "7b6fb8", "e88a68", "b45f9a"]
		era_col = {}
		var eras: Array = D.eras
		for k in eras.size():
			era_col[int(eras[k])] = seq[mini(seq.size() - 1, roundi(k * (seq.size() - 1.0) / maxf(1.0, eras.size() - 1.0)))]
	farm_w = int((b[1] - b[0]) / 8)
	for row in D.farm:
		for v in row: farm_g.append(v)
	dev_w = int((b[1] - b[0]) / 4)
	for row in D.dev:
		for ch in row: dev_g.append(1 if ch == "1" else 0)
	for p in D.parks:
		var pv := PackedVector2Array()
		for q in p.p: pv.append(Vector2(q[0], q[1]))
		var r := Rect2(pv[0], Vector2.ZERO)
		for q in pv: r = r.expand(q)
		parks.append([p.k, p.n, pv, r])
	if path == DATA: pads = [[Vector2(-624, 1608), 34.0], [Vector2(CDX - 6, CDZ), 50.0]]
	_raster_buildings()
	ok = true
	if path == DATA: shared = self

func inside(x: float, z: float, pad := 0.0) -> bool:
	return ok and box.grow(pad).has_point(Vector2(x, z))

# ---------------------------------------------------------------- the ground
## How much the town's levelled ground takes over at (x, z): 1 inside the plan, 0 FEATHER outside.
func _blend(x: float, z: float) -> float:
	var dx := maxf(maxf(box.position.x - x, x - box.end.x), 0.0)
	var dz := maxf(maxf(box.position.y - z, z - box.end.y), 0.0)
	return 1.0 - smoothstep(0.0, FEATHER, Vector2(dx, dz).length())

## The town's ground before the river: falling gently from the north to the lake, softly rolling.
func _base(x: float, z: float) -> float:
	var h := lerpf(20.5, 11.4, smoothstep(1150.0, 1880.0, z))
	h = lerpf(h, 9.9, smoothstep(2110.0, 2300.0, z))
	return h + 1.1 * sin(x / 173.0 + 0.4) * sin(z / 211.0 + 1.1) + 0.5 * sin(x / 67.0 + z / 91.0)

## Fyrisån's water surface s metres from its northern end.
func water_y(s: float) -> float:
	return lerpf(river_top, river_end, clampf(s / river_len, 0.0, 1.0))

## Distance to the river's centre line and how far along it: Vector2(d, s); d is INF away from it.
func river_q(x: float, z: float) -> Vector2:
	if not ok or not river_box.has_point(Vector2(x, z)): return Vector2(INF, 0.0)
	var q: Vector2 = NorwayLand._poly_q(Vector2(x, z), river)
	var k := mini(int(q.y), river_s.size() - 2)
	return Vector2(q.x, lerpf(river_s[k], river_s[k + 1], q.y - k))

func on_river(x: float, z: float) -> bool:
	return river_q(x, z).x < RW * 0.5

## The ground with the town on it (called before the esker is added): levelled, the river valley.
func ground(x: float, z: float, nat: float) -> float:
	if not ok: return nat
	var w := _blend(x, z)
	if w <= 0.0: return nat
	var h := lerpf(nat, _base(x, z), w)
	var q := river_q(x, z)
	if q.x < 70.0:
		var wy := water_y(q.y)
		# a shallow valley, then a channel well under the water (the terrain grid is 10 m: every
		# grid point within 11 m of the centre is under water so the ribbon of water always shows)
		h = minf(h, wy + 1.3 + maxf(0.0, q.x - 14.0) * 0.07)
		if q.x < 22.0:
			h = lerpf(wy - 1.6, h, smoothstep(10.5, 22.0, q.x))
	return h

## Level ground under the castle and the cathedral (after the esker).
func level(x: float, z: float, h: float, esker: Callable) -> float:
	if not ok: return h
	for p in pads:
		var c: Vector2 = p[0]
		var r: float = p[1]
		var d := Vector2(x, z).distance_to(c)
		if d < r * 1.7:
			if not pad_y.has(c): pad_y[c] = _base(c.x, c.y) + float(esker.call(c.x, c.y))
			# never into the river valley
			var keep := 1.0 - smoothstep(16.0, 34.0, river_q(x, z).x)
			h = lerpf(lerpf(pad_y[c], h, smoothstep(r, r * 1.7, d)), h, keep)
	return h

## Roads cross the river on bridges: their ground over the channel is the bank.
func road_ground(x: float, z: float, h: float) -> float:
	var q := river_q(x, z)
	if q.x < 24.0: return maxf(h, water_y(q.y) + 2.2)
	return h

func keep_ground(x: float, z: float) -> bool:
	return river_q(x, z).x < 12.0

## Ekoln, with the plan's own shoreline and a fixed level.
func add_lake(lakes: Array) -> void:
	for k in lakes.size():
		if lakes[k].name == "Rusken":
			var l: Dictionary = lakes[k]
			l.name = "Ekoln"
			l.c = Vector2(lake.c[0], lake.c[1])
			l.rx = lake.rx; l.rz = lake.rz
			l.k3 = lake.k3; l.p3 = lake.p3; l.k5 = lake.k5; l.p5 = lake.p5
			l.fixed = LAKE_LEVEL
			l.edge0 = 0.97; l.edge1 = 1.06
			l.segs = 160

# ---------------------------------------------------------------- streets
## Every street of the plan, as one of the region's roads (half widths, as the region wants them).
func add_roads() -> void:
	var n := 0
	for r in D.roads:
		var ctrl := []
		for q in r.p: ctrl.append(Vector3(q[0], NAN, q[1]))
		if ctrl.size() < 2: continue
		# The central bridge in Fyrisstad used to stop at the edge of the
		# riverfront street. Continue its existing alignment into that street's
		# centre, so the asphalt and its driving graph both meet at the junction.
		if area == "Fyrisstad" and n == 0 and r.k == "bridge":
			ctrl.push_front(Vector3(-487.0, NAN, 1521.42))
		var hw: float = maxf(1.3, float(r.w) * 0.5)
		S._road("%s %d" % [area, n], ctrl, hw, "street")
		n += 1

# ---------------------------------------------------------------- buildings
func _raster_buildings() -> void:
	bld_w = int(box.size.x / 2.0)
	var bh := int(box.size.y / 2.0)
	bld_g.resize(bld_w * bh)
	var eras := era_col.keys()
	for b in D.buildings:
		var poly := _poly(b.p)
		var r := Rect2(poly[0], Vector2.ZERO)
		for q in poly: r = r.expand(q)
		var ei: int = eras.find(int(b.e)) + 1
		for j in range(maxi(0, int((r.position.y - box.position.y) / 2.0)), mini(bh, int((r.end.y - box.position.y) / 2.0) + 1)):
			for i in range(maxi(0, int((r.position.x - box.position.x) / 2.0)), mini(bld_w, int((r.end.x - box.position.x) / 2.0) + 1)):
				var c := box.position + Vector2(i + 0.5, j + 0.5) * 2.0
				if Geometry2D.is_point_in_polygon(c, poly): bld_g[j * bld_w + i] = ei

## Is there a building on the 2 m cell at (x, z)?
func built_at(x: float, z: float) -> bool:
	var i := int((x - box.position.x) / 2.0)
	var j := int((z - box.position.y) / 2.0)
	if i < 0 or j < 0 or i >= bld_w or j * bld_w + i >= bld_g.size(): return false
	return bld_g[j * bld_w + i] != 0

static func _poly(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in a: out.append(Vector2(q[0], q[1]))
	return out

## A pleasant pick from a palette, the same for the same building every time.
static func _pick(pal: Array, k: int, salt := 0) -> Color:
	return City.col(pal[absi(hash(k * 31 + salt)) % pal.size()])

const PAL := {
	"wood": [[0x8b2a1f, 0x8b2a1f, 0xc9a24a, 0xe8e2d0, 0x9a5a3a], [0x4a4e52, 0x9a4a32, 0x8e3a28]],
	"farm": [[0x8b2a1f], [0x4a4e52, 0x9a4a32]],
	"mill": [[0x8b2a1f], [0x4a4e52]],
	"cottage": [[0x8b2a1f, 0x8b2a1f, 0xe8d27a], [0x4a4e52, 0x9a4a32]],
	"stone": [[0xe3c98f, 0xe8d6b0, 0xd9a68a, 0xcfc8b8, 0xe6d27a, 0xc98a6a, 0xd8cdb8], [0x5e6469, 0x7a5444, 0x6a7276, 0x8a5a44]],
	"villa_old": [[0xe8d27a, 0xf0ede4, 0xa8c4a0, 0x8b2a1f, 0xc9b8a0, 0xd8b890], [0x4a4e52, 0x9a4a32, 0xa85a3a, 0x5a5050]],
	"villa": [[0xf0ede4, 0xd8d4c8, 0xe8d8a8, 0x8b2a1f, 0x7a8a9a, 0xb0a090, 0xc8b8a0], [0x4a4e52, 0x6a4a3a, 0x5a5e62, 0x9a4a32, 0x7a5a48]],
	"radhus": [[0x9a5a42, 0xd8c8a0, 0x6f5a48, 0xe0dcd0, 0xa87a5a], [0x4a4e52, 0x8a4a32, 0x5a5e62]],
	"flats_low": [[0xe0c070, 0xd8a870, 0xc9a07a, 0xe8d8b0], [0xa85a3a, 0x9a4a32]],
	"lamell": [[0xb8b4aa, 0xd0c8b4, 0x9a6a52, 0xc8c0a8, 0xa8a49a], [0x7a7e82]],
	"punkthus": [[0xd8d4cc, 0xc0bcb2, 0xe0d8c8], [0x7a7e82]],
	"centrum": [[0xd8d6d0], [0x8a8e92]],
	"school": [[0xd8b86a, 0xc9a85a], [0x7a7e82]],
	"industry": [[0x8a8a86, 0x7a8a7a, 0xb8b4aa, 0x9aa0a4], [0x8a8e92]],
	"modern": [[0xb8bcc0, 0xa8acb0], [0x7a7e82]],
	"flats": [[0xf0f0ec, 0x4a4a4a, 0xa87a50, 0xd8d0c0, 0x7a8a8a], [0x6a6e72]],
	"station": [[0xe8ecef], [0x8a9096]],
	# Åbo: Finnish wooden town houses (ochre, oxide red, pale green, grey-blue, cream)
	"wood_old": [[0xd8a84a, 0x9a3a2a, 0xa8c0a0, 0x8a9aaa, 0xe8dcc0, 0xc98a5a], [0x4a4e52, 0x8a3a2a, 0x5a6a5a]],
	"rintama": [[0xe8d8a0, 0xc8d8c8, 0xd8b8a0, 0xb8c8d8, 0xf0ead8], [0x4a4e52, 0x8a3a2a]],
	"academy": [[0xe8dcc4], [0x5a6a64]],
	"observatory": [[0xf0ece0], [0x5a6a64]],
	"terminal": [[0xd8dee4], [0x8a9096]],
}

func build(A, col: CityCollision) -> void:
	if not ok: return
	if A.has_method("_begin"): A._begin(area, box)
	var B: GeoBuilder = A.WALL
	var n := 0
	for b in D.buildings:
		var k: String = b.k
		var poly := _poly(b.p)
		if k == "cathedral" or k == "castle": continue
		_house(A, B, col, k, int(b.e), poly, n)
		n += 1
	_landmarks(A, B, col)
	_squares(A)
	_bridges(A, col)
	_jetties(A, col)
	_river_mesh(A)
	_moored_boats(A)
	if A.has_method("_end"): A._end()
	for l in D.labels:
		var t: String = l.t
		if t in ["Kungsängen", "Stationen", "sommarstugor", "vadet", "Torget"]: continue
		places.append([t, l.p[0], l.p[1], 130.0 if l.k == "place" else 70.0, area])

## The town's own landmarks (the plan marks their footprints as "cathedral" and "castle").
func _landmarks(A, B: GeoBuilder, col: CityCollision) -> void:
	_domkyrkan(A, B, col)
	_slottet(A, B, col)

## Corners in order with the long side first: [c, u (along), n, length, depth].
static func _frame(poly: PackedVector2Array) -> Array:
	var c := Vector2.ZERO
	for q in poly: c += q
	c /= poly.size()
	var e0 := poly[1] - poly[0]
	var e1 := poly[2] - poly[1]
	if e0.length() >= e1.length():
		return [c, e0.normalized(), e1.normalized(), e0.length(), e1.length()]
	return [c, e1.normalized(), -e0.normalized(), e1.length(), e0.length()]

func _ground_lo(poly: PackedVector2Array) -> Vector2:
	var lo := INF
	var hi := -INF
	for q in poly:
		var h: float = S.terrain(q.x, q.y)
		lo = minf(lo, h); hi = maxf(hi, h)
	var f := _frame(poly)
	var hc: float = S.terrain(f[0].x, f[0].y)
	return Vector2(minf(lo, hc), maxf(hi, hc))

static func _v(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)

## Walls round a polygon from y0 to y1 (outward faces).
static func _walls(B: GeoBuilder, poly: PackedVector2Array, y0: float, y1: float, colr: Color) -> void:
	var c := Vector2.ZERO
	for q in poly: c += q
	c /= poly.size()
	var ccw := 0.0
	for e in poly.size(): ccw += poly[e].cross(poly[(e + 1) % poly.size()])
	for e in poly.size():
		var a := poly[e]
		var b := poly[(e + 1) % poly.size()]
		var d := (b - a).normalized()
		var out := Vector2(d.y, -d.x) if ccw > 0 else Vector2(-d.y, d.x)
		B.face([_v(a, y0), _v(b, y0), _v(b, y1), _v(a, y1)], Vector3(out.x, 0, out.y), colr)

## A pitched roof over a rectangle: gable (hip = 0) or hipped (hip > 0, how far the ridge is pulled in).
static func _roof(B: GeoBuilder, f: Array, y: float, rh: float, ov: float, hip: float, roof: Color, wall: Color) -> void:
	var c: Vector2 = f[0]; var u: Vector2 = f[1]; var n: Vector2 = f[2]
	var L: float = f[3] * 0.5; var W: float = f[4] * 0.5
	var A := _v(c - u * (L + ov) - n * (W + ov), y - ov * 0.4)
	var Bq := _v(c + u * (L + ov) - n * (W + ov), y - ov * 0.4)
	var C := _v(c + u * (L + ov) + n * (W + ov), y - ov * 0.4)
	var Dq := _v(c - u * (L + ov) + n * (W + ov), y - ov * 0.4)
	var rl := maxf(0.0, L + ov - hip)
	var R0 := _v(c - u * rl, y + rh)
	var R1 := _v(c + u * rl, y + rh)
	var up := Vector3.UP
	B.face([A, Bq, R1, R0], Vector3(-n.x, 1, -n.y), roof)
	B.face([Dq, C, R1, R0], Vector3(n.x, 1, n.y), roof)
	B._under([A, Bq, R1, R0], roof)
	B._under([Dq, C, R1, R0], roof)
	if hip > 0.0:
		B.face([A, Dq, R0], Vector3(-u.x, 1, -u.y), roof)
		B.face([Bq, C, R1], Vector3(u.x, 1, u.y), roof)
	else:
		for e: float in [-1.0, 1.0]:
			var g: Vector2 = c + u * L * e
			B.face([_v(g - n * W, y), _v(g + n * W, y), _v(c + u * (L + ov) * e, y + rh)], Vector3(u.x * e, 0, u.y * e), wall)

## A flat roof with a low parapet.
static func _flat(B: GeoBuilder, poly: PackedVector2Array, y: float, roof: Color, rim: Color) -> void:
	B.face([_v(poly[0], y), _v(poly[1], y), _v(poly[2], y), _v(poly[3], y)], Vector3.UP, roof)
	var c := (poly[0] + poly[2]) * 0.5
	var inner := PackedVector2Array()
	for q in poly: inner.append(q + (c - q).normalized() * 0.35)
	for e in 4:
		var a := poly[e]; var b := poly[(e + 1) % 4]
		var ia := inner[e]; var ib := inner[(e + 1) % 4]
		B.face([_v(a, y + 0.7), _v(b, y + 0.7), _v(ib, y + 0.7), _v(ia, y + 0.7)], Vector3.UP, rim)
		B.face([_v(ia, y), _v(ib, y), _v(ib, y + 0.7), _v(ia, y + 0.7)], Vector3(c.x - ia.x, 0, c.y - ia.y), rim)

## Rows of windows on a wall from a to b (outward normal out), floors from y0 up.
static func _windows(A, a: Vector2, b: Vector2, out: Vector2, y0: float, floors: int, fh: float, spacing: float,
		ww: float, wh: float, lit: float, seed: int, shop := false, winter := false) -> void:
	var L := a.distance_to(b)
	var d := (b - a) / maxf(L, 0.01)
	var cols := int((L - 1.2) / spacing)
	if cols < 1: return
	var glass := City.col(0x2e3a46)
	var o := out * 0.07
	for f in floors:
		var big := shop and f == 0
		var w2 := (minf(spacing * 0.8, 2.6) if big else ww) * 0.5
		var h2 := (2.3 if big else wh) * 0.5
		var cy := y0 + fh * f + (1.4 if big else fh * 0.55)
		for k in cols:
			var t := (L - cols * spacing) * 0.5 + (k + 0.5) * spacing
			var m := a + d * t + o
			var hw_ := absi(hash(seed * 977 + f * 131 + k))
			var on := 1.0 if hw_ % 100 < int(lit * 100) else 0.0
			A.WIN.face([_v(m - d * w2, cy - h2), _v(m + d * w2, cy - h2), _v(m + d * w2, cy + h2), _v(m - d * w2, cy + h2)],
				Vector3(out.x, 0, out.y), Color(glass, on))
			if big: continue
			# a sill (top and front), curtains drawn to the sides in most windows, and in winter a
			# candle bridge glowing in some of the lit ones
			var N := Vector3(out.x, 0, out.y)
			var s0 := m - d * (w2 + 0.07)
			var s1 := m + d * (w2 + 0.07)
			var sy := cy - h2 - 0.04
			A.P.face([_v(s0, sy), _v(s1, sy), _v(s1 + out * 0.16, sy), _v(s0 + out * 0.16, sy)], Vector3.UP, City.col(0xd8d4cc))
			A.P.face([_v(s0 + out * 0.16, sy - 0.07), _v(s1 + out * 0.16, sy - 0.07), _v(s1 + out * 0.16, sy), _v(s0 + out * 0.16, sy)], N, City.col(0xc8c4bc))
			if hw_ % 10 < 7:
				var cur := City.col([0xf2efe6, 0xf2efe6, 0xe8dcc0, 0xc8d8e8, 0xd8b8a8, 0x8a2a2a, 0x3a5a3a][(hw_ / 10) % 7])
				for e: float in [-1.0, 1.0]:
					var c0 := m + d * e * w2 + out * 0.005
					var c1 := m + d * e * w2 * 0.62 + out * 0.005
					A.P.face([_v(c0, cy - h2), _v(c1, cy - h2), _v(c1, cy + h2), _v(c0, cy + h2)] if e < 0 else [_v(c1, cy - h2), _v(c0, cy - h2), _v(c0, cy + h2), _v(c1, cy + h2)], N, cur)
			if winter and on > 0.5 and hw_ % 3 == 0:
				for j in 7:
					var u := (j - 3) / 3.0
					var lp := m + d * u * w2 * 0.7 + out * 0.01
					var ly := cy - h2 + 0.06 + (1.0 - u * u) * 0.2
					A.WIN.face([_v(lp - d * 0.025, ly), _v(lp + d * 0.025, ly), _v(lp + d * 0.025, ly + 0.07), _v(lp - d * 0.025, ly + 0.07)], N, Color(City.col(0xffd890), 1.0))

## Windows on every side of a rectangle.
static func _all_windows(A, poly: PackedVector2Array, y0: float, floors: int, fh: float, spacing: float, ww: float,
		wh: float, lit: float, seed: int, shop := false, min_side := 5.0, winter := false) -> void:
	var c := (poly[0] + poly[2]) * 0.5
	for e in 4:
		var a := poly[e]; var b := poly[(e + 1) % 4]
		if a.distance_to(b) < min_side: continue
		var m := (a + b) * 0.5
		var d := (b - a).normalized()
		var out := Vector2(d.y, -d.x)
		if out.dot(m - c) < 0: out = -out
		_windows(A, a, b, out, y0, floors, fh, spacing, ww, wh, lit, seed + e * 7, shop, winter)

func _house(A, B: GeoBuilder, col: CityCollision, k: String, era: int, poly: PackedVector2Array, idx: int) -> void:
	var f := _frame(poly)
	var g: Vector2 = _ground_lo(poly)
	var y0 := g.x - 0.6
	var floor_y := g.y + 0.25
	var pal: Array = PAL.get(k, PAL["villa"])
	var wall := _pick(pal[0], idx)
	var roof := _pick(pal[1], idx, 7)
	if snow_roofs and k not in ["lamell", "punkthus", "centrum", "school", "industry", "modern", "flats", "station", "terminal"]:
		roof = roof.lerp(City.col(0xeef2f4), 0.72)
	var plinth := City.finish(City.col(0x6f6c68), "stone")
	# the surface the city shader draws on the walls: timber panel, render or brick
	var fin := "render"
	match k:
		"wood", "farm", "mill", "cottage", "wood_old", "villa_old", "rintama": fin = "boards" if absi(hash(idx)) % 4 else "clapboard"
		"villa": fin = "brick" if era >= 1960 and era < 1985 and absi(hash(idx * 3)) % 3 == 0 else ("boards" if absi(hash(idx)) % 3 else "clapboard")
		"radhus", "lamell", "flats": fin = "brick" if absi(hash(idx * 7)) % 5 < 2 else "render"
		"industry", "modern", "terminal": fin = ""
	if fin != "": wall = City.finish(wall, fin)
	if roof.a > 0.97: roof = City.finish(roof, "roof")
	var W: float = f[4] * 0.5
	var top := floor_y
	match k:
		"wood", "farm", "mill", "cottage":
			var wh: float = {"wood": 5.2, "farm": 4.2, "mill": 6.0, "cottage": 2.6}[k]
			_walls(B, poly, y0, floor_y, plinth)
			_walls(B, poly, floor_y, floor_y + wh, wall)
			_roof(B, f, floor_y + wh, W * (0.95 if k != "cottage" else 0.8), 0.35, 0.0, roof, wall)
			_all_windows(A, poly, floor_y, 2 if wh > 5 else 1, 2.6, 3.0, 0.8, 1.0, 0.45, idx, false, 5.0, snow_roofs)
			top = floor_y + wh + W
		"villa_old", "villa", "radhus", "wood_old", "rintama":
			var wh: float = {"villa_old": 5.8, "villa": (3.0 if era >= 1985 else 4.6), "radhus": 5.6, "wood_old": 4.4, "rintama": 3.4}[k]
			var pitch: float = {"villa_old": 0.95, "villa": 0.5, "radhus": 0.45, "wood_old": 0.75, "rintama": 1.15}[k]
			_walls(B, poly, y0, floor_y, plinth)
			_walls(B, poly, floor_y, floor_y + wh, wall)
			_roof(B, f, floor_y + wh, W * pitch, 0.45, 0.0, roof, wall)
			var floors := 1 if wh < 4.0 else 2
			_all_windows(A, poly, floor_y, floors, 2.7, 3.2 if k != "radhus" else 2.9, 1.0, 1.15, 0.5, idx, false, 5.0, snow_roofs)
			if k == "radhus":
				# the terrace's party walls show as thin light strips up the facade
				var units := maxi(2, int(f[3] / 6.5))
				for e: float in [-1.0, 1.0]:
					for uu in range(1, units):
						var p: Vector2 = f[0] + f[1] * (-f[3] * 0.5 + f[3] * uu / units) + f[2] * (W + 0.05) * e
						B.face([_v(p - f[1] * 0.12, floor_y), _v(p + f[1] * 0.12, floor_y), _v(p + f[1] * 0.12, floor_y + wh), _v(p - f[1] * 0.12, floor_y + wh)],
							Vector3(f[2].x * e, 0, f[2].y * e), wall.darkened(0.25))
			top = floor_y + wh + W * pitch
		"stone", "academy", "observatory":
			var floors := 4 + absi(hash(idx)) % 2
			if k != "stone": floors = 3
			var wh := floors * 3.2 + 0.8
			_walls(B, poly, y0, floor_y, plinth.darkened(0.1))
			_walls(B, poly, floor_y, floor_y + wh, wall)
			# a cornice, then a low hipped tin roof
			_roof(B, f, floor_y + wh, minf(W * 0.7, 4.0), 0.3, W * 0.7, roof, wall)
			_all_windows(A, poly, floor_y, floors, 3.2, 3.0, 1.15, 1.6, 0.4, idx, true, 6.0, snow_roofs)
			top = floor_y + wh + 4.0
		"flats_low":
			var wh := 9.6
			_walls(B, poly, y0, floor_y, plinth)
			_walls(B, poly, floor_y, floor_y + wh, wall)
			_roof(B, f, floor_y + wh, 2.6, 0.5, 0.0, roof, wall)
			_all_windows(A, poly, floor_y, 3, 3.0, 3.2, 1.2, 1.4, 0.4, idx, false, 5.0, snow_roofs)
			top = floor_y + wh + 2.6
		_:
			# the flat-roofed modern kinds
			var spec: Array = {"lamell": [4, 2.9, 2.8], "punkthus": [9, 2.9, 2.6], "centrum": [2, 4.2, 4.0], "school": [2, 3.6, 3.4],
				"industry": [1, 8.5, 6.0], "modern": [5, 3.2, 3.0], "flats": [6, 3.0, 2.8], "station": [2, 4.5, 3.5], "terminal": [2, 5.0, 4.0]}.get(k, [3, 3.0, 3.0])
			var floors: int = spec[0]
			var fh: float = spec[1]
			if k == "lamell" and absi(hash(idx)) % 3 == 0: floors = 3
			var wh := floors * fh + 0.6
			_walls(B, poly, y0, floor_y, plinth)
			_walls(B, poly, floor_y, floor_y + wh, wall)
			_flat(B, poly, floor_y + wh, roof, wall.darkened(0.1))
			match k:
				"industry":
					if era < 1900:
						_walls(B, poly, floor_y, floor_y + wh, City.col(0x8a4a3a))
						_roof(B, f, floor_y + wh, W * 0.5, 0.3, 0.0, City.col(0x3a3d40), City.col(0x8a4a3a))
					_windows(A, poly[0], poly[1], (poly[0] - poly[3]).normalized(), floor_y, 1, 6.0, 6.0, 3.0, 1.2, 0.2, idx)
				"centrum", "station", "terminal":
					# glass all round the ground floor, a band of glass above
					_all_windows(A, poly, floor_y, floors, fh, spec[2], spec[2] * 0.85, fh * 0.6, 0.7, idx, true)
				_:
					_all_windows(A, poly, floor_y, floors, fh, spec[2], 1.3, 1.45, 0.4, idx, k in ["modern", "flats"], 5.0, snow_roofs)
			top = floor_y + wh + 0.7
			if k == "lamell" or k == "punkthus":
				# balconies: light slabs stacked up one long side
				var side: Vector2 = f[2]
				for fl in range(1, floors):
					var by: float = floor_y + fl * fh - 0.1
					for t in range(-1, 2, 2):
						var bc: Vector2 = f[0] + f[1] * f[3] * 0.22 * t + side * (W + 0.7)
						var bq := PackedVector2Array([bc - f[1] * 2.0 - side * 0.7, bc + f[1] * 2.0 - side * 0.7, bc + f[1] * 2.0 + side * 0.7, bc - f[1] * 2.0 + side * 0.7])
						_walls(B, bq, by, by + 1.0, wall.lightened(0.15))
						B.face([_v(bq[0], by + 1.0), _v(bq[1], by + 1.0), _v(bq[2], by + 1.0), _v(bq[3], by + 1.0)], Vector3.UP, wall.lightened(0.15))
						_balcony_life(A, bc, f[1], side, by + 1.0, absi(hash(Vector3i(idx, fl, t))))
	_shopfronts(A, k, f, W, floor_y, idx)
	_door(A, k, f, W, floor_y, g.x, idx)
	_solid(col, f, y0, top)
	# the gardens round the villas and cottages: grill, patio set, trampoline, bikes...
	if k in ["villa", "villa_old", "cottage", "wood_old", "rintama", "radhus"] and not snow_roofs:
		var bb := Rect2(poly[0], Vector2.ZERO)
		for q in poly: bb = bb.expand(q)
		var yard := bb.grow(7.0)
		var keep := func(q: Vector2, rad: float) -> bool:
			return not (S.mask_at(q.x, q.y) & S.M_ROAD) and S.mask_at(q.x + rad + 1.5, q.y) & S.M_ROAD == 0 and S.mask_at(q.x - rad - 1.5, q.y) & S.M_ROAD == 0 \
				and S.mask_at(q.x, q.y + rad + 1.5) & S.M_ROAD == 0 and S.mask_at(q.x, q.y - rad - 1.5) & S.M_ROAD == 0 and not keep_ground(q.x, q.y) \
				and not built_at(q.x + rad + 1.0, q.y) and not built_at(q.x - rad - 1.0, q.y) and not built_at(q.x, q.y + rad + 1.0) and not built_at(q.x, q.y - rad - 1.0) and not built_at(q.x, q.y)
		Props.yard(A.P, yard.position.x, yard.position.y, yard.end.x, yard.end.y, bb.grow(1.0), f[2], absi(hash(idx * 13 + 5)), Callable(S, "terrain"), col, keep)

## What people keep on their balconies, showing over the parapet (top at y): washing on a
## drying rack, a parasol, flower boxes on the rail, a satellite dish, a bike, the Christmas star
## in the window in winter. along runs along the building, out away from it.
func _balcony_life(A, c: Vector2, along: Vector2, out: Vector2, y: float, hs: int) -> void:
	var P: GeoBuilder = A.P
	var o := Vector3(out.x, 0, out.y)
	var u := Vector3(along.x, 0, along.y)
	var C := Vector3(c.x, y, c.y)
	var rr := Props.R.new(hs)
	match hs % 7:
		0, 1:
			if snow_roofs: return
			# a drying rack with washing hung over it
			for k in 5:
				var x := -1.2 + k * 0.6
				var col: Color = rr.pick([City.col(0xf2f2ee), City.col(0xf2f2ee), City.col(0x6a9ad0), City.col(0xd84a4a), City.col(0xe8d070), City.col(0x404858)])
				var q := C + u * x - o * 0.1
				P.face([q - u * 0.22 + Vector3(0, 0.35, 0), q + u * 0.22 + Vector3(0, 0.35, 0), q + u * 0.22 - Vector3(0, 0.25, 0), q - u * 0.22 - Vector3(0, 0.25, 0)], o, col)
				P.face([q - u * 0.22 + Vector3(0, 0.35, 0), q - u * 0.22 - Vector3(0, 0.25, 0), q + u * 0.22 - Vector3(0, 0.25, 0), q + u * 0.22 + Vector3(0, 0.35, 0)], -o, col)
			Props.bar(P, C - u * 1.5 - o * 0.1 + Vector3(0, 0.36, 0), C + u * 1.5 - o * 0.1 + Vector3(0, 0.36, 0), 0.01, Props.STEEL)
		2:
			# flower boxes hung on the rail
			for k in 3:
				var q := C + u * (k - 1) * 1.2 + o * 0.72
				P.box(q.x - 0.45, y - 0.25, q.z - 0.12, q.x + 0.45, y - 0.02, q.z + 0.12, City.col(0x5a4030) if not snow_roofs else City.col(0x3a3d40))
				if not snow_roofs:
					for j in 4:
						var fq := q + u * (j - 1.5) * 0.22
						P.box(fq.x - 0.08, y - 0.04, fq.z - 0.08, fq.x + 0.08, y + 0.14, fq.z + 0.08, rr.pick([City.col(0xd84a5a), City.col(0xe8c040), City.col(0xf2f0ea), City.col(0xc85ab8)]))
		3:
			if snow_roofs: return
			# a parasol up over the balcony
			var pc := C - o * 0.2
			Props.bar(P, pc - Vector3(0, 0.9, 0), pc + Vector3(0, 1.1, 0), 0.02, City.col(0xd8d4cc))
			var cloth: Color = rr.pick([City.col(0xe8e2d0), City.col(0x2f5a8a), City.col(0xb83a2e), City.col(0x4a7a4a)])
			for k in 6:
				var a0 := TAU * k / 6.0
				var a1 := TAU * (k + 1) / 6.0
				var top := pc + Vector3(0, 1.15, 0)
				P.face([top, pc + Vector3(cos(a1) * 0.9, 0.8, sin(a1) * 0.9), pc + Vector3(cos(a0) * 0.9, 0.8, sin(a0) * 0.9)], Vector3.UP, cloth)
		4:
			# a satellite dish clamped to the rail
			var dq := C + u * 1.3 + o * 0.7 + Vector3(0, 0.25, 0)
			Props.bar(P, dq - Vector3(0, 0.3, 0), dq, 0.02, Props.STEEL)
			P.face([dq - u * 0.25 - Vector3(0, 0.2, 0), dq + u * 0.25 - Vector3(0, 0.2, 0), dq + u * 0.25 + Vector3(0, 0.3, 0) + o * 0.1, dq - u * 0.25 + Vector3(0, 0.3, 0) + o * 0.1], o + Vector3(0, 0.4, 0), City.col(0xe4e4e0))
		5:
			if snow_roofs:
				# the Christmas star (julstjärna / joulutähti) glowing in the balcony door
				var sq := C - o * 0.75 + Vector3(0, 0.9, 0)
				A.WIN.box(sq.x - 0.22, sq.y - 0.22, sq.z - 0.22, sq.x + 0.22, sq.y + 0.22, sq.z + 0.22, Color(City.col(0xffd890), 1.0))
			else:
				Props.bike(P, C - o * 0.3 - Vector3(0, 1.0, 0), atan2(along.x, along.y), rr)

## Shop signs over the ground floor of town buildings that would have shops: the stone blocks
## of the old centre, the 1960s centrum, some of the tall wooden town houses. Now and then a blade
## sign sticks out over the pavement.
func _shopfronts(A, k: String, f: Array, W: float, floor_y: float, idx: int) -> void:
	var hs := absi(hash(idx * 31 + 7))
	var at := 0.0
	match k:
		"stone": at = 2.9
		"centrum": at = 3.7
		"wood": at = 2.7 if hs % 3 == 0 else 0.0
		"flats_low", "lamell": at = 2.6 if hs % 5 == 0 else 0.0
	if at == 0.0: return
	for e: float in [-1.0, 1.0]:
		var out2: Vector2 = f[2] * e
		var out := Vector3(out2.x, 0, out2.y)
		var right := Vector3(-out.z, 0, out.x)
		var L: float = f[3]
		var n := maxi(1, int(L / 9.0))
		for u in n:
			var h2 := absi(hash(Vector3i(idx, u, int(e))))
			if h2 % 3 == 0: continue
			var t := -L * 0.5 + (u + 0.5) * L / n
			var p: Vector2 = f[0] + f[1] * t + out2 * (W + 0.06)
			var w := 2.6 + float(h2 % 15) / 10.0
			Signs.add(Vector3(p.x, floor_y + at, p.y), right, out, w, w / 4.0, Signs.pick(sign_set, h2 / 3), 0.6)
			if (h2 / 5) % 4 == 0:
				Signs.blade(Vector3(p.x, floor_y + at - 0.6, p.y) + right * (w * 0.5 + 0.5), right, out, Signs.pick(sign_set, h2 / 11), A.P)

## A front door you can open (interiors.gd) on some of the houses and blocks of flats: on the
## long side toward the street, with a step or two down to the ground. In Åbo, every flat has
## its own sauna.
func _door(A, k: String, f: Array, W: float, floor_y: float, ground: float, idx: int) -> void:
	var houses := ["villa", "villa_old", "wood_old", "radhus", "rintama", "wood", "cottage", "farm"]
	var flats := ["stone", "flats_low", "lamell", "punkthus", "flats"]
	if k not in houses and k not in flats: return
	var hs := absi(hash(idx * 17 + 3))
	if hs % (3 if k in houses else 2) != 0: return
	var n: Vector2 = f[2]
	var side := 1.0
	var q1: Vector2 = f[0] + n * (W + 7.0)
	var q2: Vector2 = f[0] - n * (W + 7.0)
	if S.mask_at(q2.x, q2.y) & S.M_ROAD and not (S.mask_at(q1.x, q1.y) & S.M_ROAD): side = -1.0
	var out2: Vector2 = n * side
	var along: Vector2 = f[1]
	var dp: Vector2 = f[0] + out2 * (W + 0.02) + along * (float(f[3]) * 0.25 * (1.0 if hs % 2 else -1.0) if k in flats else 0.0)
	var out := Vector3(out2.x, 0, out2.y)
	var cols := [Color(0.15, 0.3, 0.22), Color(0.2, 0.3, 0.5), Color(0.5, 0.12, 0.1), Color(0.55, 0.42, 0.28), Color(0.9, 0.9, 0.88)]
	Interiors.door_mesh(A.P, Vector3(dp.x, floor_y, dp.y), out, cols[(hs / 7) % cols.size()], ground)
	var kind := "sauna" if area == "Åbo" else ("villa0" if k in houses else "villa1")
	var nm := "a flat, with a sauna" if area == "Åbo" else ("a house" if k in houses else "the flats")
	Interiors.add_door(Vector3(dp.x, floor_y, dp.y), out, kind, nm)

## Collision for a building: a box when it is square to the axes, otherwise circles along it.
static func _solid(col: CityCollision, f: Array, y0: float, y1: float) -> void:
	var u: Vector2 = f[1]
	var c: Vector2 = f[0]
	var L: float = f[3] * 0.5
	var W: float = f[4] * 0.5
	var ang := fposmod(atan2(u.y, u.x), PI / 2)
	if ang < 0.05 or ang > PI / 2 - 0.05:
		var ex := absf(u.x) * L + absf(u.y) * W
		var ez := absf(u.y) * L + absf(u.x) * W
		col.add_box(c.x - ex, c.y - ez, c.x + ex, c.y + ez, y0, y1)
		return
	var n: Vector2 = f[2]
	var r := minf(W, L)
	var rows := maxi(1, int(round(W / r)))
	var t := -L + r
	while true:
		for row in rows:
			var o := -W + r + (2.0 * W - 2.0 * r) * (row / maxf(1.0, rows - 1.0) if rows > 1 else 0.5)
			var p := c + u * minf(t, L - r) + n * o
			col.add_circle(p.x, p.y, r, y0, y1)
		if t >= L - r: break
		t += r

# ---------------------------------------------------------------- the landmarks
## Domkyrkan: red brick gothic, a long nave and a transept under steep copper roofs, an apse to the
## east, two west towers with tall green spires: the town's mark on the skyline.
func _domkyrkan(A, B: GeoBuilder, col: CityCollision) -> void:
	var brick := City.finish(City.col(0x9a3b2b), "brick")
	var trim := City.col(0xd8cdb8)
	var copper := City.col(0x4f7a68)
	var dark := City.col(0x3a3236)
	var y := float(S.terrain(CDX, CDZ)) - 0.4
	var y0 := y - 2.0
	var wall := 24.0
	# nave and chancel
	var nave := PackedVector2Array([Vector2(CDX - 40, CDZ - 8), Vector2(CDX + 30, CDZ - 8), Vector2(CDX + 30, CDZ + 8), Vector2(CDX - 40, CDZ + 8)])
	_walls(B, nave, y0, y + wall, brick)
	_roof(B, _frame(nave), y + wall, 13.0, 0.6, 0.0, copper.darkened(0.25), brick)
	# apse: a half-octagon to the east
	var ap := PackedVector2Array()
	for k in 5:
		var a := -PI / 2 + PI * k / 4.0
		ap.append(Vector2(CDX + 30 + cos(a) * 9.0, CDZ + sin(a) * 8.0))
	for k in 4:
		var a2: Vector2 = ap[k]; var b2: Vector2 = ap[k + 1]
		var out := ((a2 + b2) * 0.5 - Vector2(CDX + 30, CDZ)).normalized()
		B.face([_v(a2, y0), _v(b2, y0), _v(b2, y + wall), _v(a2, y + wall)], Vector3(out.x, 0, out.y), brick)
		B.face([_v(a2, y + wall), _v(b2, y + wall), Vector3(CDX + 30, y + wall + 11.0, CDZ)], Vector3(out.x, 1, out.y), copper.darkened(0.25))
	# transept
	var tr := PackedVector2Array([Vector2(CDX - 7, CDZ - 21), Vector2(CDX + 7, CDZ - 21), Vector2(CDX + 7, CDZ + 21), Vector2(CDX - 7, CDZ + 21)])
	_walls(B, tr, y0, y + wall, brick)
	_roof(B, _frame(tr), y + wall, 13.0, 0.6, 0.0, copper.darkened(0.25), brick)
	# a slender spire over the crossing
	_spire(B, Vector2(CDX, CDZ), y + wall + 13.0, 2.6, 18.0, copper)
	# west towers: square brick to 48 m, then an eight-sided green spire to 72 m
	for e: float in [-9.0, 9.0]:
		var tc := Vector2(CDX - 46, CDZ + e)
		var tw := PackedVector2Array([tc + Vector2(-5.5, -5), tc + Vector2(5.5, -5), tc + Vector2(5.5, 5), tc + Vector2(-5.5, 5)])
		_walls(B, tw, y0, y + 48.0, brick)
		B.face([_v(tw[0], y + 48.0), _v(tw[1], y + 48.0), _v(tw[2], y + 48.0), _v(tw[3], y + 48.0)], Vector3.UP, dark)
		_walls(B, PackedVector2Array([tc + Vector2(-5.8, -5.3), tc + Vector2(5.8, -5.3), tc + Vector2(5.8, 5.3), tc + Vector2(-5.8, 5.3)]), y + 44.0, y + 45.2, trim)
		# a clock on the faces
		for d: Vector2 in [Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)]:
			var cc: Vector2 = tc + d * Vector2(5.56, 5.06)
			var t := Vector2(-d.y, d.x)
			B.face([_v(cc - t * 1.6, y + 38.4), _v(cc + t * 1.6, y + 38.4), _v(cc + t * 1.6, y + 41.6), _v(cc - t * 1.6, y + 41.6)], Vector3(d.x, 0, d.y), trim)
		_spire(B, tc, y + 48.0, 5.2, 24.0, copper)
		col.add_box(tc.x - 5.5, tc.y - 5, tc.x + 5.5, tc.y + 5, y0, y + 48.0)
	# tall pointed windows down the nave and the transept ends, a rose window in each gable
	for k in 8:
		var x := CDX - 34 + k * 8.0
		if absf(x - CDX) < 9.0: continue
		for e: float in [-1.0, 1.0]:
			_lancet(A, Vector2(x, CDZ + 8.07 * e), Vector2(0, e), y + 6.0, 13.0, 1.6)
	for e: float in [-1.0, 1.0]:
		_lancet(A, Vector2(CDX, CDZ + 21.07 * e), Vector2(0, e), y + 5.0, 12.0, 2.4)
		_rose(A, Vector2(CDX, CDZ + 21.08 * e), Vector2(0, e), y + 21.0, 3.2)
	col.add_box(CDX - 40, CDZ - 8, CDX + 39, CDZ + 8, y0, y + wall + 13)
	col.add_box(CDX - 7, CDZ - 21, CDX + 7, CDZ + 21, y0, y + wall + 13)
	_floodlight(A, Vector2(CDX - 46, CDZ - 22), y)

## An eight-sided spire from radius r at y up to a point h above.
static func _spire(B: GeoBuilder, c: Vector2, y: float, r: float, h: float, colr: Color) -> void:
	for k in 8:
		var a0 := TAU * k / 8.0 + PI / 8.0
		var a1 := TAU * (k + 1) / 8.0 + PI / 8.0
		var p0 := c + Vector2(cos(a0), sin(a0)) * r
		var p1 := c + Vector2(cos(a1), sin(a1)) * r
		var m := Vector2(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5))
		B.face([_v(p0, y), _v(p1, y), _v(c, y + h)], Vector3(m.x, 0.3, m.y), colr)
	# a small gilded ball and cross at the top
	B.box(c.x - 0.25, y + h, c.y - 0.25, c.x + 0.25, y + h + 2.2, c.y + 0.25, City.col(0xd8b040))

## A tall gothic window: a lit-at-night glass strip with a pointed top.
static func _lancet(A, c: Vector2, out: Vector2, y: float, h: float, w: float) -> void:
	var t := Vector2(-out.y, out.x)
	var glass := Color(City.col(0x2a3040), 1.0)
	A.WIN.face([_v(c - t * w * 0.5, y), _v(c + t * w * 0.5, y), _v(c + t * w * 0.5, y + h), _v(c - t * w * 0.5, y + h)], Vector3(out.x, 0, out.y), glass)
	A.WIN.face([_v(c - t * w * 0.5, y + h), _v(c + t * w * 0.5, y + h), _v(c, y + h + w * 0.9)], Vector3(out.x, 0, out.y), glass)

static func _rose(A, c: Vector2, out: Vector2, y: float, r: float) -> void:
	var t := Vector2(-out.y, out.x)
	for k in 12:
		var a0 := TAU * k / 12.0
		var a1 := TAU * (k + 1) / 12.0
		A.WIN.face([_v(c, y), Vector3(c.x + t.x * cos(a0) * r, y + sin(a0) * r, c.y + t.y * cos(a0) * r),
			Vector3(c.x + t.x * cos(a1) * r, y + sin(a1) * r, c.y + t.y * cos(a1) * r)], Vector3(out.x, 0, out.y), Color(City.col(0x34304a), 1.0))

## Uppsala slott: the long pink castle on the ridge, a round tower with a black dome at its corner.
func _slottet(A, B: GeoBuilder, col: CityCollision) -> void:
	var pink := City.col(0xd9a08e)
	var roof := City.col(0x3a3d40)
	var poly := PackedVector2Array([Vector2(-652, 1592), Vector2(-596, 1592), Vector2(-596, 1606), Vector2(-608, 1606), Vector2(-608, 1624), Vector2(-652, 1624)])
	var y := float(S.terrain(-624, 1608)) - 0.3
	var y0 := y - 3.0
	# as two wings: along the front, and the west wing
	var wing1 := PackedVector2Array([Vector2(-652, 1592), Vector2(-596, 1592), Vector2(-596, 1606), Vector2(-652, 1606)])
	var wing2 := PackedVector2Array([Vector2(-652, 1606), Vector2(-608, 1606), Vector2(-608, 1624), Vector2(-652, 1624)])
	for w: PackedVector2Array in [wing1, wing2]:
		_walls(B, w, y0, y + 15.0, pink)
		_roof(B, _frame(w), y + 15.0, 5.5, 0.4, 5.0, roof, pink)
		_all_windows(A, w, y + 0.5, 4, 3.4, 3.2, 1.2, 1.8, 0.3, 4242, false, 8.0)
		var f := _frame(w)
		_solid(col, f, y0, y + 20.0)
	# the round tower
	var tc := Vector2(-600, 1600)
	for k in 16:
		var a0 := TAU * k / 16.0
		var a1 := TAU * (k + 1) / 16.0
		var p0 := tc + Vector2(cos(a0), sin(a0)) * 7.5
		var p1 := tc + Vector2(cos(a1), sin(a1)) * 7.5
		var m := Vector2(cos((a0 + a1) / 2), sin((a0 + a1) / 2))
		B.face([_v(p0, y0), _v(p1, y0), _v(p1, y + 21.0), _v(p0, y + 21.0)], Vector3(m.x, 0, m.y), pink)
		# the dome: two rings up to a lantern
		var q0 := tc + Vector2(cos(a0), sin(a0)) * 5.6
		var q1 := tc + Vector2(cos(a1), sin(a1)) * 5.6
		B.face([_v(p0, y + 21.0), _v(p1, y + 21.0), _v(q1, y + 25.5), _v(q0, y + 25.5)], Vector3(m.x, 0.7, m.y), roof)
		B.face([_v(q0, y + 25.5), _v(q1, y + 25.5), _v(tc, y + 28.0)], Vector3(m.x, 1.2, m.y), roof)
	B.box(tc.x - 0.9, y + 27.0, tc.y - 0.9, tc.x + 0.9, y + 31.0, tc.y + 0.9, roof)
	col.add_circle(tc.x, tc.y, 7.5, y0, y + 28.0)

func _floodlight(A, p: Vector2, y: float) -> void:
	A.WIN.box(p.x - 0.4, y, p.y - 0.4, p.x + 0.4, y + 0.6, p.y + 0.4, Color(City.col(0xf0e0b0), 1.0))

# ---------------------------------------------------------------- squares, bridges, jetties, the river
func _squares(A) -> void:
	var P: GeoBuilder = A.P
	for pk in parks:
		var kind: String = pk[0]
		var poly: PackedVector2Array = pk[2]
		match kind:
			"square":
				# cobbles laid over the ground in tiles along the square's own sides, so its edges are straight
				var r: Rect2 = pk[3]
				var f := _frame(poly) if poly.size() == 4 else [(r.position + r.end) * 0.5, Vector2.RIGHT, Vector2.DOWN, r.size.x, r.size.y]
				var fc: Vector2 = f[0]
				var fu: Vector2 = f[1]
				var fn: Vector2 = f[2]
				var nu := maxi(1, int(round(f[3] / 3.0)))
				var nn := maxi(1, int(round(f[4] / 3.0)))
				var su: float = f[3] / nu
				var sn: float = f[4] / nn
				for iu in nu:
					for jn in nn:
						var o: Vector2 = fc + fu * (-f[3] * 0.5 + iu * su) + fn * (-f[4] * 0.5 + jn * sn)
						var cs := [o, o + fu * su, o + fu * su + fn * sn, o + fn * sn]
						if poly.size() != 4:
							var all_in := true
							for q in cs:
								if not Geometry2D.is_point_in_polygon(q, poly): all_in = false
							if not all_in: continue
						var tone := City.col(0xa89c88).darkened(0.06 * (absi(hash(iu * 7919 + jn)) % 3))
						var nrm := Vector3.UP
						P.face([_v(cs[0], S.terrain(cs[0].x, cs[0].y) + 0.08), _v(cs[1], S.terrain(cs[1].x, cs[1].y) + 0.08),
							_v(cs[2], S.terrain(cs[2].x, cs[2].y) + 0.08), _v(cs[3], S.terrain(cs[3].x, cs[3].y) + 0.08)], nrm, tone)
				# market day: stalls in rows, benches and lamps round the edge (Kauppatori's canvas is orange)
				# in the snow it is Christmas: lights strung over the stalls and a tree in the middle
				var xmas: GeoBuilder = GeoBuilder.new() if snow_roofs else null
				Props.market(P, fc, fu, fn, f[3], f[4], absi(hash(pk[1])), Callable(S, "terrain"), 0xe8782a if area == "Åbo" else -1, xmas)
				# a statue on a plinth in the middle of Stora torget, a fountain in Gränby torg
				var c := (r.position + r.end) * 0.5
				var gy: float = S.terrain(c.x, c.y)
				if pk[1] == "Stora torget":
					P.box(c.x - 1.6, gy, c.y - 1.6, c.x + 1.6, gy + 2.4, c.y + 1.6, City.col(0x8a8680))
					P.box(c.x - 0.5, gy + 2.4, c.y - 0.5, c.x + 0.5, gy + 4.8, c.y + 0.5, City.col(0x3f5a4e))
				elif xmas:
					Props.christmas_tree(P, xmas, Vector3(c.x, gy, c.y), 11.0)
				else:
					P.box(c.x - 3, gy, c.y - 3, c.x + 3, gy + 0.6, c.y + 3, City.col(0x8a8680))
					P.box(c.x - 2.6, gy + 0.3, c.y - 2.6, c.x + 2.6, gy + 0.62, c.y + 2.6, City.col(0x5a8aa8))
				if xmas: Props.commit(GeoBuilder.new(), A.cur, xmas)
			"park":
				# a town park: benches and bins along its paths, picnic tables, a playground
				var r: Rect2 = pk[3]
				var rr := Props.R.new(absi(hash(pk[1])) + 3)
				var ok_spot := func(q: Vector2) -> bool:
					return Geometry2D.is_point_in_polygon(q, poly) and not (S.mask_at(q.x, q.y) & S.M_ROAD) and not built_at(q.x, q.y) and not keep_ground(q.x, q.y)
				var placed := 0
				for t in 60:
					if placed > 18: break
					var q := Vector2(lerpf(r.position.x, r.end.x, rr.f()), lerpf(r.position.y, r.end.y, rr.f()))
					if not ok_spot.call(q): continue
					var gy: float = S.terrain(q.x, q.y)
					var yaw := rr.f() * TAU
					var what := rr.f()
					if what < 0.45:
						Props.bench(P, Vector3(q.x, gy, q.y), yaw)
						Props.bin(P, Vector3(q.x, gy, q.y) + Vector3(cos(yaw), 0, -sin(yaw)) * 1.3, yaw, rr)
					elif what < 0.75 and not snow_roofs:
						Props.picnic_table(P, Vector3(q.x, gy, q.y), yaw)
					else:
						Props.bin(P, Vector3(q.x, gy, q.y), yaw, rr)
					placed += 1
				var pc := (r.position + r.end) * 0.5
				for t in 20:
					var q := pc + Vector2(rr.f() - 0.5, rr.f() - 0.5) * r.size * 0.6
					if ok_spot.call(q) and ok_spot.call(q + Vector2(5, 5)) and ok_spot.call(q - Vector2(5, 5)):
						Props.playground(P, Vector3(q.x, S.terrain(q.x, q.y), q.y), rr.f() * TAU, rr)
						break
			"beach":
				# Sunnersta in summer: umbrellas and towels on the sand, lifebuoys, a bin or two
				var r: Rect2 = pk[3]
				var rr := Props.R.new(absi(hash(pk[1])) + 9)
				var n := 0
				for t in 80:
					if n > 14: break
					var q := Vector2(lerpf(r.position.x, r.end.x, rr.f()), lerpf(r.position.y, r.end.y, rr.f()))
					if not Geometry2D.is_point_in_polygon(q, poly): continue
					var gy: float = S.terrain(q.x, q.y)
					if gy < LAKE_LEVEL + 0.25: continue
					var p3 := Vector3(q.x, gy, q.y)
					if n % 6 == 5: Props.lifebuoy(P, p3, rr.f() * TAU)
					elif n % 7 == 6: Props.bin(P, p3, rr.f() * TAU, rr)
					else: Props.beach_spot(P, p3, rr)
					n += 1
			"garden":
				# Botaniska trädgården: beds in rows, gravel walks between, a glasshouse
				var r: Rect2 = pk[3]
				for i in range(int(r.position.x) + 4, int(r.end.x) - 4, 7):
					for j in range(int(r.position.y) + 4, int(r.end.y) - 4, 6):
						var q := Vector2(i, j)
						if not Geometry2D.is_point_in_polygon(q, poly): continue
						var gy: float = S.terrain(q.x, q.y)
						var bloom: int = [0xd85a6a, 0xe8c040, 0x9a6ac8, 0xf0f0e8, 0xe87a3a][absi(hash(i * 3 + j)) % 5]
						P.box(q.x - 2.4, gy - 0.2, q.y - 1.6, q.x + 2.4, gy + 0.35, q.y + 1.6, City.col(0x5a7a3a))
						P.box(q.x - 2.0, gy + 0.35, q.y - 1.2, q.x + 2.0, gy + 0.6, q.y + 1.2, City.col(bloom))
				var gc := r.position + Vector2(r.size.x * 0.5, 8.0)
				var gy2: float = S.terrain(gc.x, gc.y)
				A.WIN.box(gc.x - 9, gy2, gc.y - 4, gc.x + 9, gy2 + 5.5, gc.y + 4, Color(City.col(0xb8d0d8), 0.3))

## Where a street crosses Fyrisån: one bridge from bank to bank, a stone deck and side under the
## asphalt, a continuous parapet each side. Streets that only end near the river get none.
func _bridges(A, col: CityCollision) -> void:
	var stone := City.col(0x8a8680)
	var n_br := 0
	for r in S.roads:
		var rn := String(r.get("name", ""))
		if not rn.begins_with(area) and rn != "Riksväg 23": continue
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var w: float = r.w
		var k := 0
		while k < pts.size() - 1:
			var crosses := false
			var at_s := 0.0
			for j in river.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(pts[k], pts[k + 1], river[j], river[j + 1])
				if hit != null:
					crosses = true
					at_s = river_s[j] + river[j].distance_to(hit)
					break
			if not crosses:
				k += 1
				continue
			# the span: out to where the road is back over dry bank
			var i0 := k
			while i0 > 0 and river_q(pts[i0].x, pts[i0].y).x < RW * 0.5 + span_margin: i0 -= 1
			var i1 := k + 1
			while i1 < pts.size() - 1 and river_q(pts[i1].x, pts[i1].y).x < RW * 0.5 + span_margin: i1 += 1
			_bridge_span(A, col, r, pts, rh, w, i0, i1, stone)
			var low := 1e9
			for i in range(i0, i1 + 1): low = minf(low, rh[i])
			bridge_spans.append([at_s, low + 0.12 - 1.4 - water_y(at_s)])
			n_br += 1
			k = i1
	print("  %s: %d bridges over the river" % [area, n_br])

func _bridge_span(A, col: CityCollision, r: Dictionary, pts: PackedVector2Array, rh: PackedFloat32Array, w: float, i0: int, i1: int, stone: Color) -> void:
	for k in range(i0, i1):
		var a := pts[k]; var b := pts[k + 1]
		var na := _normal_at(pts, k)
		var nb := _normal_at(pts, k + 1)
		var ya: float = rh[k] + 0.12
		var yb: float = rh[k + 1] + 0.12
		for e: float in [-1.0, 1.0]:
			# the parapet: outer face, inner face, top; mitred at the joints so it runs unbroken
			var oa: Vector2 = a + na * (w + 0.45) * e
			var ob: Vector2 = b + nb * (w + 0.45) * e
			var ia: Vector2 = a + na * w * e
			var ib: Vector2 = b + nb * w * e
			var out := Vector3(na.x * e, 0, na.y * e)
			A.P.face([_v(oa,ya-1.4),_v(ob,yb-1.4),_v(ob,yb),_v(oa,ya)],out,stone)
			for span: Vector2 in S.barrier_spans(_v(oa,ya),_v(ob,yb),r,0.75):
				var u := oa.lerp(ob,span.x); var v := oa.lerp(ob,span.y)
				var ui := ia.lerp(ib,span.x); var vi := ia.lerp(ib,span.y)
				var h0 := lerpf(ya,yb,span.x); var h1 := lerpf(ya,yb,span.y)
				A.P.face([_v(u,h0),_v(v,h1),_v(v,h1+0.9),_v(u,h0+0.9)],out,stone)
				A.P.face([_v(ui,h0),_v(vi,h1),_v(vi,h1+0.9),_v(ui,h0+0.9)],-out,stone)
				A.P.face([_v(u,h0+0.9),_v(v,h1+0.9),_v(vi,h1+0.9),_v(ui,h0+0.9)],Vector3.UP,stone.lightened(0.12))
				var pm := (u+v)*0.5-na*0.2*e
				if river_q(pm.x,pm.y).x<RW*0.5: col.add_circle(pm.x,pm.y,0.3,h0-1.0,h0+0.9)
		# the deck's underside
		A.P.face([_v(a + na * (w + 0.45), ya - 1.4), _v(b + nb * (w + 0.45), yb - 1.4), _v(b - nb * (w + 0.45), yb - 1.4), _v(a - na * (w + 0.45), ya - 1.4)], Vector3.DOWN, stone.darkened(0.25))
	# abutments: the parapets turn out a little onto the bank at both ends
	for end in [[i0, -1.0], [i1, 1.0]]:
		var i: int = end[0]
		var p := pts[i]
		var n := _normal_at(pts, i)
		var d := Vector2(n.y, -n.x) * float(end[1])
		var y: float = rh[i] + 0.12
		for e: float in [-1.0, 1.0]:
			var a2: Vector2 = p + n * (w + 0.45) * e
			var b2: Vector2 = a2 + d * 2.5 + n * 1.2 * e
			# The flared abutment is omitted entirely if it would block a side street.
			if S.barrier_spans(_v(a2,y),_v(b2,y),r,0.85) == [Vector2(0,1)]:
				A.P.box(minf(a2.x,b2.x)-0.2,y-0.6,minf(a2.y,b2.y)-0.2,maxf(a2.x,b2.x)+0.2,y+1.0,maxf(a2.y,b2.y)+0.2,stone)

static func _normal_at(pts: PackedVector2Array, k: int) -> Vector2:
	var t := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
	return Vector2(-t.y, t.x)

func _jetties(A, col: CityCollision) -> void:
	var wood := City.col(0x8a6a4a)
	var y := LAKE_LEVEL + 0.55
	for j in D.get("jetties", []):
		var a := Vector2(j[0][0], j[0][1])
		var b := Vector2(j[1][0], j[1][1])
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x)
		a -= d * 4.0         # it starts up on the bank
		var L := a.distance_to(b)
		A.P.face([_v(a - n * 0.9, y), _v(b - n * 0.9, y), _v(b + n * 0.9, y), _v(a + n * 0.9, y)], Vector3.UP, wood)
		var t := 0.0
		while t <= L:
			var p := a + d * t
			for e: float in [-0.75, 0.75]:
				var q: Vector2 = p + n * e
				A.P.box(q.x - 0.1, LAKE_LEVEL - 1.5, q.y - 0.1, q.x + 0.1, y, q.y + 0.1, wood.darkened(0.3))
			t += 3.0
		S.decks.append([minf(a.x, b.x) - 0.9, minf(a.y, b.y) - 0.9, maxf(a.x, b.x) + 0.9, maxf(a.y, b.y) + 0.9, y])

## The river's water: a ribbon along the centre line at the water level, a little wider than the plan
## so the coarse banks never show a gap.
## Boats tied up along the river banks in town: rowing boats, little motorboats, cabin boats; in
## Åbo the big restaurant boats along the Aura too. Spaced from a hash of each spot.
func _moored_boats(A) -> void:
	var acc := 0.0
	var next := 10.0
	var big := 0
	for k in range(1, river.size() - 1):
		acc += river[k].distance_to(river[k - 1])
		if acc < next: continue
		next = acc + 11.0
		var hs := absi(hash(Vector2i(int(river[k].x * 3.0), int(river[k].y * 3.0))))
		var nrm := _normal_at(river, k)
		var dir := (river[k + 1] - river[k - 1]).normalized()
		for e: float in [-1.0, 1.0]:
			var hk := absi(hash(Vector3i(hs, int(e), 3)))
			var rr := Props.R.new(hk)
			var make_big := area == "Åbo" and big < 4 and hk % 9 == 0 and RW > 18.0
			if not make_big and hk % 10 > 3: continue
			var off := RW * 0.5 - (3.2 if make_big else 1.6)
			var q: Vector2 = river[k] + nrm * off * e
			if not box.has_point(q): continue
			var wy := water_y(river_s[k])
			Props.boat(A.P, Vector3(q.x, wy, q.y), Vector3(dir.x, 0, dir.y) * (1.0 if hk % 2 else -1.0), rr, make_big)
			if make_big:
				big += 1
				var sgn := Vector3(nrm.x, 0, nrm.y) * -e
				Signs.add(Vector3(q.x, wy + 3.6, q.y) + Vector3(dir.x, 0, dir.y) * -0.5 + sgn * 1.4, Vector3.ZERO, sgn, 3.2, 0.8, Signs.pick(sign_set, hk), 0.8)

func _river_mesh(A) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := RW * 0.5 + 0.4
	for k in river.size() - 1:
		var a := river[k]; var b := river[k + 1]
		var na := (river[mini(k + 1, river.size() - 1)] - river[maxi(k - 1, 0)]).normalized()
		var nb := (river[mini(k + 2, river.size() - 1)] - river[k]).normalized()
		na = Vector2(-na.y, na.x); nb = Vector2(-nb.y, nb.x)
		var ya := water_y(river_s[k]) - 0.25
		var yb := water_y(river_s[k + 1]) - 0.25
		var q := [_v(a + na * hw, ya), _v(b + nb * hw, yb), _v(b - nb * hw, yb), _v(a - na * hw, ya)]
		st.set_normal(Vector3.UP)
		for i in [0, 2, 1, 0, 3, 2]: st.add_vertex(q[i])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = S.water_mat
	A.cur.add_child(mi)

# ---------------------------------------------------------------- trees
## The plan's trees standing in 2010, as entries for the region's planter (keyed by forest chunk).
func plant(summer: Dictionary, key_fn: Callable, col: CityCollision) -> int:
	var n := 0
	for t in D.trees:
		var x: float = t[0]
		var z: float = t[1]
		var garden: bool = int(t[3]) == 1
		if S.mask_at(x, z) & NorwayLand.M_ROAD: continue
		if Airport.ready and Airport.inside(x, z, 15.0): continue      # the plan's woods east of the E4 are the airfield now
		if (S.has_method("lake_at") and not S.lake_at(x, z).is_empty()) or on_river(x, z): continue
		var hh := absi(hash(int(x * 10.0) * 7919 + int(z * 10.0)))
		var kind := ""
		if garden:
			kind = ["birch", "apple", "apple", "oak", "lilac", "birch"][hh % 6]
		else:
			var r := hh % 100
			kind = "spruce" if r < 42 else ("pine" if r < 66 else ("birch" if r < 90 else "oak"))
		var s: float = clampf(0.55 + (float(t[2]) - 2.2) * 0.25, 0.55, 1.15)
		var y: float = S.terrain(x, z)
		var key: int = key_fn.call(x, z)
		if not summer.has(key): summer[key] = []
		summer[key].append([kind, Vector3(x, y, z), s])
		if kind != "lilac": col.add_circle(x, z, 0.35, y - 1, y + 8)
		n += 1
	return n

# ---------------------------------------------------------------- colours: the ground and the map
func _farm(x: float, z: float) -> bool:
	var i := int((x - box.position.x) / 8.0)
	var j := int((z - box.position.y) / 8.0)
	if i < 0 or j < 0 or i >= farm_w or j * farm_w + i >= farm_g.size(): return false
	return farm_g[j * farm_w + i] == 1

func _dev(x: float, z: float) -> bool:
	var i := int((x - box.position.x) / 4.0)
	var j := int((z - box.position.y) / 4.0)
	if i < 0 or j < 0 or i >= dev_w or j * dev_w + i >= dev_g.size(): return false
	return dev_g[j * dev_w + i] == 1

func _park_at(x: float, z: float) -> String:
	var p := Vector2(x, z)
	for pk in parks:
		if pk[3].has_point(p) and Geometry2D.is_point_in_polygon(p, pk[2]): return pk[0]
	return ""

## Field tones: one crop per field (fields are skewed patches, like the plan's).
static func _field_col(x: float, z: float) -> Color:
	var tones := [0xc8c48a, 0xb4bc78, 0xd2c890, 0xa8b46c, 0xc0b07c]
	var k := absi(hash(Vector2i(int(floor((x + z * 0.35 + 3000.0) / 70.0)), int(floor((z - x * 0.25 + 3000.0) / 55.0)))))
	return City.col(tones[k % tones.size()])

## The ground's colour in the town, or null to keep the region's own.
func ground_color(x: float, z: float, h: float) -> Variant:
	if not inside(x, z): return null
	match _park_at(x, z):
		"beach": return City.col(0xd8c89a)
		"square": return City.col(0x9a9080)
		"garden", "park": return City.col(0x6a9a42)
	var q := river_q(x, z)
	if q.x < RW * 0.5 + 6.0: return City.col(0x6a7a4a).lerp(City.col(0x7a7058), smoothstep(RW * 0.5 + 6.0, RW * 0.5, q.x))
	if _dev(x, z): return City.col(0x6f9c46)
	if _farm(x, z): return _field_col(x, z)
	return null

## The map's colour in the town: buildings by the era they were built (as in the plan), the river,
## the squares and parks, fields; null for the region's own (roads, forest).
func map_color(x: float, z: float) -> Variant:
	if not inside(x, z): return null
	var i := int((x - box.position.x) / 2.0)
	var j := int((z - box.position.y) / 2.0)
	if i >= 0 and j >= 0 and i < bld_w and j * bld_w + i < bld_g.size():
		var e := bld_g[j * bld_w + i]
		if e > 0: return Color(era_col.values()[e - 1])
	if on_river(x, z): return Color("2f6688")
	if S.mask_at(x, z) & NorwayLand.M_ROAD: return null
	match _park_at(x, z):
		"beach": return Color("e6d6a0")
		"square": return Color("cfc4a8")
		"garden", "park": return Color("8cc070")
	if _dev(x, z): return Color("a4c486")
	if _farm(x, z): return _field_col(x, z).lightened(0.15)
	return null

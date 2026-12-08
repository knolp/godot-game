class_name Meadow
## Wild flowers: the drifts of lupins along the summer road verges (purple, pink, now and then
## white), frothy cow parsley (hundkäx) between them and buttercups low in the grass; and the
## flower meadows round a midsummer pole. Each plant is a clump of a few stems, drawn as
## MultiMeshes in 200 m cells that stop drawing past a couple of hundred metres; the stems sway in
## the wind (shaders/flowers.gdshader). Everything is placed from hashes and noise of its own spot.

const CELL := 200.0
const VIS := 240.0
enum { LUPIN, PARSLEY, BUTTERCUP }

const LUPIN_COLS := [0x6a48a8, 0x6a48a8, 0x7a58b8, 0x5a4aa0, 0xc06a9e, 0xd690bc, 0xe8e4ec, 0x8a5aa8]

static var _meshes: Array = []
static var _mat: ShaderMaterial

## Flowers along the verges of every road of a region (NorwayLand or SouthLand), where it isn't
## winter, built under its root. Returns how many clumps went in.
static func verges(L) -> int:
	var segs := []
	for r in L.roads:
		if r.kind == "street": continue
		var pts: PackedVector2Array = r.pts
		for k in range(1, pts.size()): segs.append([pts[k - 1], pts[k], r.w])
	var town_ref = L.get("town")
	var ok := func(q: Vector2) -> bool: return L.winter_at(q.x, q.y) <= 0.2 and _ground_ok(L, q, town_ref)
	return along(segs, ok, Callable(L, "terrain"), L.root)

## Flowers along road segments [a, b, half width]: lupin drifts where the noise says, cow parsley
## and buttercups between. ok(q) says whether a flower may stand at q.
static func along(segs: Array, ok: Callable, ground: Callable, root: Node) -> int:
	var cells := {}
	var noise := FastNoiseLite.new()
	noise.seed = 4711
	noise.frequency = 0.012
	var n := 0
	var carry := 0.0
	var last := Vector2.INF
	for sg in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var w: float = sg[2]
		if a != last: carry = 0.0
		last = b
		var seg := a.distance_to(b)
		if seg < 0.01: continue
		var d := (b - a) / seg
		var side := Vector2(-d.y, d.x)
		var t := carry
		while t < seg:
			var c := a + d * t
			for e: float in [-1.0, 1.0, -2.0, 2.0]:
				var hs := absi(hash(Vector3i(int(c.x * 4.0), int(c.y * 4.0), int(e))))
				var band := 1.6 if absf(e) < 1.5 else 4.4
				var q := c + side * signf(e) * (w + band + float(hs % 100) / 100.0 * 2.6) + d * (float((hs / 100) % 100) / 100.0 - 0.5)
				var nl := noise.get_noise_2d(q.x, q.y)
				var kind := -1
				var roll := float((hs / 10000) % 1000) / 1000.0
				if absf(e) > 1.5: roll = roll * 1.6 + 0.05
				if nl > 0.05:
					if roll < 0.95: kind = LUPIN
				elif nl > -0.25:
					if roll < 0.4: kind = PARSLEY
					elif roll < 0.55: kind = BUTTERCUP
				elif roll < 0.12: kind = PARSLEY
				if kind < 0 or not ok.call(q): continue
				_put(cells, ground, q, kind, hs)
				n += 1
			t += 0.9
		carry = t - seg
	_build(cells, root)
	return n

## A flower meadow in a disc round c (radius r), leaving the middle (r0) clear: for midsummer.
static func meadow(L, c: Vector2, r: float, r0: float) -> void:
	var cells := {}
	var town_ref = L.get("town")
	for k in int(r * r * 1.6):
		var hs := absi(hash(Vector3i(int(c.x), int(c.y), k)))
		var a := float(hs % 6283) / 1000.0
		var rr := sqrt(float((hs / 6283) % 1000) / 1000.0) * r
		if rr < r0: continue
		var q := c + Vector2.from_angle(a) * rr
		if not _ground_ok(L, q, town_ref): continue
		var roll := (hs / 7) % 10
		_put(cells, Callable(L, "terrain"), q, LUPIN if roll < 3 else (PARSLEY if roll < 6 else BUTTERCUP), hs)
	_build(cells, L.root)

static func _ground_ok(L, q: Vector2, town_ref) -> bool:
	if not L.contains(q.x, q.y): return false
	if L.mask_at(q.x, q.y) & L.M_ROAD: return false
	if not L.lake_at(q.x, q.y).is_empty(): return false
	if town_ref and (town_ref.built_at(q.x, q.y) or town_ref.keep_ground(q.x, q.y)): return false
	var gy: float = L.terrain(q.x, q.y)
	if gy < 1.2: return false
	return not L.col.hits(q.x, q.y, gy + 0.5, 0.4)

static func _put(cells: Dictionary, ground: Callable, q: Vector2, kind: int, hs: int) -> void:
	var cell := Vector2i(floori(q.x / CELL), floori(q.y / CELL))
	if not cells.has(cell): cells[cell] = [[], [], []]
	var y: float = ground.call(q.x, q.y) - 0.05
	var s := 0.75 + float((hs / 37) % 50) / 100.0
	var xf := Transform3D(Basis(Vector3.UP, float(hs % 628) / 100.0).scaled(Vector3(s, s, s)), Vector3(q.x, y, q.y))
	var col: Color
	match kind:
		LUPIN:
			# a patch keeps to a couple of colours: pick by a coarse cell, with odd ones mixed in
			var patch := absi(hash(Vector2i(floori(q.x / 9.0), floori(q.y / 9.0))))
			var hx: int = LUPIN_COLS[patch % LUPIN_COLS.size()] if (hs / 3) % 4 else LUPIN_COLS[(hs / 11) % LUPIN_COLS.size()]
			col = City.col(hx)
		PARSLEY: col = City.col(0xf2f0e6)
		_: col = City.col(0xf2c81e)
	cells[cell][kind].append([xf, col])

static func _build(cells: Dictionary, root: Node) -> void:
	_init_meshes()
	for cell in cells:
		for kind in 3:
			var items: Array = cells[cell][kind]
			if items.is_empty(): continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = _meshes[kind]
			mm.instance_count = items.size()
			for i in items.size():
				mm.set_instance_transform(i, items[i][0])
				mm.set_instance_custom_data(i, items[i][1])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = _mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = VIS * (0.6 if kind == BUTTERCUP else 1.0)
			mi.visibility_range_end_margin = 20.0
			root.add_child(mi)

# ---------- the plants ----------
## Vertex colour: rgb is the leaf/stem green, or white with alpha 0 where the bloom takes the
## instance colour.
static func _init_meshes() -> void:
	if not _meshes.is_empty(): return
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/flowers.gdshader")
	_meshes = [_lupin(), _parsley(), _buttercup()]

static func _stem(B: GeoBuilder, x: float, z: float, h: float, r: float, c: Color) -> void:
	B.box(x - r, 0.0, z - r, x + r, h, z + r, c)

static func _leaf(B: GeoBuilder, p: Vector3, dir: Vector2, len: float, wid: float, c: Color) -> void:
	var d := Vector3(dir.x, 0.25, dir.y).normalized()
	var s := Vector3(-dir.y, 0, dir.x) * wid
	var tip := p + d * len
	B.face([p - s, p + s, tip + s * 0.3, tip - s * 0.3], Vector3.UP, c)
	B.face([p + s, p - s, tip - s * 0.3, tip + s * 0.3], Vector3.DOWN, c)

static func _lupin() -> ArrayMesh:
	var B := GeoBuilder.new()
	var green := City.col(0x3c5a26)
	var bloom := Color(1, 1, 1, 0)
	var spots := [Vector3(0, 0, 0), Vector3(0.18, 0, 0.1), Vector3(-0.15, 0, 0.14), Vector3(0.05, 0, -0.18), Vector3(-0.2, 0, -0.08)]
	for k in spots.size():
		var p: Vector3 = spots[k]
		var h := 0.75 + 0.07 * ((k * 5) % 4)
		_stem(B, p.x, p.z, h - 0.3, 0.012, green)
		# palmate leaves low on the stem
		for j in 5:
			_leaf(B, p + Vector3(0, 0.3 + 0.04 * (j % 2), 0), Vector2.from_angle(TAU * j / 5 + k), 0.14, 0.025, green.lightened(0.05 * (j % 2)))
		# the spike: stacked tapering tiers of flowers, the top still in bud (darker green tip)
		for j in 7:
			var y0 := h - 0.36 + j * 0.05
			var rr := 0.038 * (1.0 - j / 8.0) + 0.01
			B.box(p.x - rr, y0, p.z - rr, p.x + rr, y0 + 0.045, p.z + rr, bloom)
		B.box(p.x - 0.012, h - 0.01, p.z - 0.012, p.x + 0.012, h + 0.06, p.z + 0.012, green.darkened(0.2))
	return B.to_mesh()

static func _parsley() -> ArrayMesh:
	var B := GeoBuilder.new()
	var green := City.col(0x4a6a2c)
	var bloom := Color(1, 1, 1, 0)
	for k in 3:
		var p := Vector3([0.0, 0.22, -0.18][k], 0, [0.0, 0.12, 0.15][k])
		var h := 1.0 + 0.12 * k
		_stem(B, p.x, p.z, h, 0.01, green)
		for j in 3:
			_leaf(B, p + Vector3(0, 0.2 + j * 0.15, 0), Vector2.from_angle(j * 2.4 + k), 0.22 - j * 0.05, 0.06, green.lightened(0.04 * j))
		# the umbel: a flat white lacy head, with a couple of smaller ones beside it
		for u in 3:
			var off := Vector3(0, 0, 0) if u == 0 else Vector3(cos(u * 2.5 + k) * 0.12, -0.12 * u, sin(u * 2.5 + k) * 0.12)
			var c := p + off + Vector3(0, h, 0)
			var rad := 0.09 if u == 0 else 0.055
			var top := c + Vector3(0, rad * 0.35, 0)
			for j in 8:
				var a0 := TAU * j / 8
				var a1 := TAU * (j + 1) / 8
				var e0 := c + Vector3(cos(a0), 0, sin(a0)) * rad
				var e1 := c + Vector3(cos(a1), 0, sin(a1)) * rad
				B.face([top, e1, e0], Vector3.UP, bloom)
				B.face([c - Vector3(0, 0.02, 0), e0, e1], Vector3.DOWN, green.lightened(0.1))
	return B.to_mesh()

static func _buttercup() -> ArrayMesh:
	var B := GeoBuilder.new()
	var green := City.col(0x4a7030)
	var bloom := Color(1, 1, 1, 0)
	for k in 7:
		var a := k * 2.4
		var p := Vector3(cos(a), 0, sin(a)) * (0.05 + 0.03 * k)
		var h := 0.28 + 0.04 * (k % 3)
		_stem(B, p.x, p.z, h, 0.006, green)
		_leaf(B, p + Vector3(0, 0.05, 0), Vector2.from_angle(a + 1.0), 0.1, 0.03, green)
		B.box(p.x - 0.022, h, p.z - 0.022, p.x + 0.022, h + 0.02, p.z + 0.022, bloom)
	return B.to_mesh()

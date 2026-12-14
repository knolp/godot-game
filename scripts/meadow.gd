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
## Denmark's verges: red poppies and blue cornflowers along the field edges instead of lupins.
static var poppies := false

## Flowers along the verges of every road of a region (NorwayLand or SouthLand), where it isn't
## winter, built under its root. Returns how many clumps went in.
static func verges(L) -> int:
	var segs := []
	for r in L.roads:
		if r.kind == "street" or r.kind == "walk": continue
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
				if poppies and kind == LUPIN: kind = BUTTERCUP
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
		_:
			col = City.col(0xf2c81e)
			if poppies:
				var pr := (hs / 53) % 10
				col = City.col(0xd8241a) if pr < 7 else (City.col(0x3a62d8) if pr < 9 else col)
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
## Each plant is a few crossed alpha-cutout cards with a painted sprite (assets/flora/flowers.png,
## made by tools/flowers/make_flowers.py), the way most games draw small plants: cheaper and far
## more natural than modelled petals. The normals point mostly up so both faces light evenly.
static func _init_meshes() -> void:
	if not _meshes.is_empty(): return
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/flowers.gdshader")
	_mat.set_shader_parameter("atlas", preload("res://assets/flora/flowers.png"))
	_meshes = [_cards(0, 0.62, 1.24, 3), _cards(1, 0.78, 1.56, 2), _cards(2, 0.4, 0.8, 2)]

## `n` cards crossing at the middle, w x h metres, showing atlas cell `cell` (of 3).
static func _cards(cell: int, w: float, h: float, n: int) -> ArrayMesh:
	var B := GeoBuilder.new()
	var u0 := cell / 3.0 + 0.002
	var u1 := (cell + 1) / 3.0 - 0.002
	for k in n:
		var a := PI * k / n + 0.3
		var d := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var nrm := (Vector3(-d.z, 0, d.x).normalized() * 0.35 + Vector3.UP).normalized()
		B.quad(-d, d, d + Vector3(0, h, 0), -d + Vector3(0, h, 0), nrm, u0, -1.0, u1, 0.0, Color.WHITE)
	return B.to_mesh()

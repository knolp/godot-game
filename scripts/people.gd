class_name People
extends Node3D
## People out and about: pedestrians on the pavements of Midtown, Fyrisstad, Åbo and the
## villages, on the island paths, and cyclists along the town streets. Each walks a route (a
## pavement line beside a street, a path, a loop round a city block) back and forth at their
## own pace. Only the people near the camera exist: every second the nearest routes are filled
## with up to MAX walkers, and each frame they move on. One MultiMesh, animated in the shader
## (shaders/people.gdshader). They are ghosts: they have no collision and nobody minds the player.

const MAX := 240
const RANGE := 150.0

var routes: Array = []          # [{pts: PackedVector3Array, len: float, cum: PackedFloat32Array, bike: bool, winter: bool}]
var grid := {}                  # Vector2i(64 m cell) -> [route indices]
var walkers: Array = []         # [{r, s, v, off, look: Color}]
var mm: MultiMesh
var mi: MultiMeshInstance3D
var mat: ShaderMaterial
var mat_w: ShaderMaterial
var mi_w: MultiMeshInstance3D
var mm_w: MultiMesh
var bike_mm: MultiMesh
var refresh := 0.0
var cam_pos := Vector3.INF

func setup() -> void:
	_collect()
	var mesh := _person_mesh()
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/people.gdshader")
	mat_w = mat.duplicate()
	mat_w.set_shader_parameter("winter", 1.0)
	mm = _mm(mesh)
	mm_w = _mm(mesh)
	mi = MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat; add_child(mi)
	mi_w = MultiMeshInstance3D.new(); mi_w.multimesh = mm_w; mi_w.material_override = mat_w; add_child(mi_w)
	# the bikes under the cyclists
	var bb := GeoBuilder.new()
	var rr := Props.R.new(5)
	Props.bike(bb, Vector3.ZERO, 0.0, rr)
	bike_mm = MultiMesh.new()
	bike_mm.transform_format = MultiMesh.TRANSFORM_3D
	bike_mm.mesh = bb.to_mesh()
	bike_mm.instance_count = MAX
	bike_mm.visible_instance_count = 0
	var bmat := ShaderMaterial.new()
	bmat.shader = preload("res://shaders/city.gdshader")
	bmat.set_shader_parameter("grime_mode", 2)
	var bmi := MultiMeshInstance3D.new(); bmi.multimesh = bike_mm; bmi.material_override = bmat; add_child(bmi)
	print("people: %d routes" % routes.size())

func _mm(mesh: Mesh) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = MAX
	m.visible_instance_count = 0
	return m

# ---------- routes ----------
func _add_route(pts2: PackedVector2Array, ground: Callable, bike := false, winter := false, dense := 22.0) -> void:
	if pts2.size() < 2: return
	var pts := PackedVector3Array()
	var cum := PackedFloat32Array()
	var acc := 0.0
	for k in pts2.size():
		if k > 0: acc += pts2[k].distance_to(pts2[k - 1])
		pts.append(Vector3(pts2[k].x, ground.call(pts2[k].x, pts2[k].y), pts2[k].y))
		cum.append(acc)
	if acc < 12.0: return
	var idx := routes.size()
	routes.append({"pts": pts, "len": acc, "cum": cum, "bike": bike, "winter": winter, "every": dense})
	# resample long straight runs so the grid cells along them all know the route
	var dense_pts := PackedVector2Array()
	for k in pts2.size() - 1:
		var n := maxi(1, int(pts2[k].distance_to(pts2[k + 1]) / 20.0))
		for j in n: dense_pts.append(pts2[k].lerp(pts2[k + 1], float(j) / n))
	dense_pts.append(pts2[pts2.size() - 1])
	pts2 = dense_pts
	var seen := {}
	for k in range(0, pts2.size(), 1):
		var c := Vector2i(floori(pts2[k].x / 64.0), floori(pts2[k].y / 64.0))
		if seen.has(c): continue
		seen[c] = true
		if not grid.has(c): grid[c] = []
		grid[c].append(idx)

## The pavement beside a street polyline, `off` metres out on one side (resampled every ~4 m).
static func offset_line(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in pts.size():
		var a := pts[maxi(k - 1, 0)]
		var b := pts[mini(k + 1, pts.size() - 1)]
		var d := (b - a).normalized()
		out.append(pts[k] + Vector2(-d.y, d.x) * off)
	return out

func _collect() -> void:
	var gy := func(x: float, z: float) -> float: return City.ground_y(x, z)
	# Midtown: a loop round every block, on the pavement
	for i in City.NX:
		for j in City.NZ:
			if City.is_park(i, j): continue
			var x0 := City.block_x(i) + 1.6
			var z0 := City.block_z(j) + 1.6
			var x1 := City.block_x(i) + City.W - 1.6
			var z1 := City.block_z(j) + City.D - 1.6
			_add_route(PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1), Vector2(x0, z0)]), gy, false, false, 9.0)
	# the streets of the towns and villages: both pavements, and a cycle line on the carriageway
	for reg in [City.norway, City.south]:
		if reg == null: continue
		for r in reg.roads:
			if r.kind != "street": continue
			var w: float = r.w
			_add_route(offset_line(r.pts, w + 1.3), gy)
			_add_route(offset_line(r.pts, -(w + 1.3)), gy)
			_add_route(offset_line(r.pts, w * 0.6), gy, true)
	if City.north:
		for r in City.north.roads:
			if not r.get("street", false): continue
			var w: float = r.w
			if r.get("path", false):
				_add_route(r.pts, gy, false, true)
				continue
			_add_route(offset_line(r.pts, w + 1.3), gy, false, true)
			_add_route(offset_line(r.pts, -(w + 1.3)), gy, false, true)
	# squares, parks and the beach in the towns: strolls across and round them
	for tw in [City.south.town if City.south else null, City.north.town if City.north else null]:
		if tw == null: continue
		var wint: bool = tw.snow_roofs
		for pk in tw.parks:
			if not pk[0] in ["square", "park", "beach"]: continue
			var r: Rect2 = pk[3]
			var g := r.grow(-3.0)
			if g.size.x < 6.0 or g.size.y < 6.0: continue
			var c := g.get_center()
			var poly: PackedVector2Array = pk[2]
			for t in 4:
				var hs := absi(hash(Vector3i(int(c.x), int(c.y), t)))
				var a := Vector2(lerpf(g.position.x, g.end.x, float(hs % 100) / 100.0), g.position.y if t % 2 == 0 else g.end.y)
				var b := Vector2(lerpf(g.position.x, g.end.x, float((hs / 100) % 100) / 100.0), g.end.y if t % 2 == 0 else g.position.y)
				if t >= 2:
					a = Vector2(g.position.x if t == 2 else g.end.x, lerpf(g.position.y, g.end.y, float(hs % 100) / 100.0))
					b = Vector2(g.end.x if t == 2 else g.position.x, lerpf(g.position.y, g.end.y, float((hs / 100) % 100) / 100.0))
				if Geometry2D.is_point_in_polygon(a, poly) and Geometry2D.is_point_in_polygon(b, poly):
					_add_route(PackedVector2Array([a, (a + b) * 0.5 + Vector2(float(hs % 7) - 3.0, float(hs % 5) - 2.0), b]), gy, false, wint, 6.0)
	# the islands' paths and old-town lanes
	if City.arch:
		for rd in City.arch._paths + City.arch._roads:
			var a: Vector2 = rd[0]
			var b: Vector2 = rd[1]
			if a.distance_to(b) < 12.0: continue
			var n := maxi(2, int(a.distance_to(b) / 4.0))
			var line := PackedVector2Array()
			for k in n + 1: line.append(a.lerp(b, float(k) / n))
			_add_route(line, gy)

# ---------- moving ----------
func update(dt: float, cp: Vector3) -> void:
	if routes.is_empty(): return
	refresh -= dt
	if refresh <= 0.0 or cp.distance_to(cam_pos) > 60.0:
		refresh = 1.0
		cam_pos = cp
		_respawn(cp)
	var n := 0
	var nw := 0
	var nb := 0
	for w in walkers:
		var r: Dictionary = routes[w.r]
		w.s += w.v * dt
		if w.s > r.len - 1.0 or w.s < 1.0:
			w.v = -w.v
			w.s = clampf(w.s, 1.0, r.len - 1.0)
		var at := _at(r, w.s)
		var pos: Vector3 = at[0]
		var dir: Vector3 = at[1] * signf(w.v)
		var side := Vector3(-dir.z, 0, dir.x)
		pos += side * w.off
		if pos.distance_to(cp) > RANGE: continue
		var xf := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), pos)
		if r.bike:
			var bxf := xf
			bike_mm.set_instance_transform(nb, bxf)
			nb += 1
			xf = xf.translated_local(Vector3(0, 0.1, -0.18))
		if r.winter:
			mm_w.set_instance_transform(nw, xf)
			mm_w.set_instance_custom_data(nw, w.look)
			nw += 1
		else:
			mm.set_instance_transform(n, xf)
			mm.set_instance_custom_data(n, w.look)
			n += 1
	mm.visible_instance_count = n
	mm_w.visible_instance_count = nw
	bike_mm.visible_instance_count = nb

func _at(r: Dictionary, s: float) -> Array:
	var cum: PackedFloat32Array = r.cum
	var pts: PackedVector3Array = r.pts
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= s: lo = mid
		else: hi = mid
	var seg := maxf(cum[hi] - cum[lo], 0.001)
	var t := clampf((s - cum[lo]) / seg, 0.0, 1.0)
	var d := (pts[hi] - pts[lo])
	d.y = 0.0
	return [pts[lo].lerp(pts[hi], t), d.normalized() if d.length() > 0.001 else Vector3.FORWARD]

func _respawn(cp: Vector3) -> void:
	# routes near the camera, nearest cells first; keep walkers already on them
	var c0 := Vector2i(floori(cp.x / 64.0), floori(cp.z / 64.0))
	var near := {}
	for j in range(-2, 3):
		for i in range(-2, 3):
			for idx in grid.get(c0 + Vector2i(i, j), []): near[idx] = true
	var keep: Array = []
	var per_route := {}
	for w in walkers:
		if near.has(w.r):
			keep.append(w)
			per_route[w.r] = per_route.get(w.r, 0) + 1
	walkers = keep
	# fill the routes right round the camera first, then the ring beyond
	var inner := {}
	for j in range(-1, 2):
		for i in range(-1, 2):
			for idx in grid.get(c0 + Vector2i(i, j), []): inner[idx] = true
	for pass_ids in [inner.keys(), near.keys()]:
		var ids: Array = pass_ids
		ids.sort()
		var tries := 0
		var limit := MAX if pass_ids == near.keys() else int(MAX * 0.75)
		while walkers.size() < limit and tries < 500 and not ids.is_empty():
			tries += 1
			var h := absi(hash(Vector3i(c0.x, c0.y, tries + ids.size() * 1000)))
			var ri: int = ids[h % ids.size()]
			var r: Dictionary = routes[ri]
			var cap := 1 + int(r.len / r.every)
			if r.bike: cap = 1 + int(r.len / 120.0)
			if per_route.get(ri, 0) >= cap: continue
			per_route[ri] = per_route.get(ri, 0) + 1
			var hs := absi(hash(Vector3i(ri, per_route[ri], 17)))
			var speed := (4.2 + float(hs % 30) / 10.0) if r.bike else (1.0 + float(hs % 70) / 100.0)
			var look := Color(float(hs % 100) / 100.0, float((hs / 100) % 128) / 256.0 + 0.001, float((hs / 12800) % 48) / 64.0 + 0.001,
				9.0 if r.bike else speed * 4.4)
			walkers.append({"r": ri, "s": 1.0 + float((hs / 7) % 1000) / 1000.0 * (r.len - 2.0), "v": speed * (1.0 if hs % 2 else -1.0),
				"off": (float((hs / 3) % 100) / 100.0 - 0.5) * 0.9, "look": look})

# ---------- the person ----------
func _person_mesh() -> ArrayMesh:
	var B := GeoBuilder.new()
	var p := func(k: int) -> Color: return Color(k / 16.0, 0, 0)
	for e in [-1.0, 1.0]:
		var leg := 3 if e < 0 else 4
		var shoe := 7 if e < 0 else 8
		var arm := 5 if e < 0 else 6
		var hand := 9 if e < 0 else 10
		B.box(e * 0.1 - 0.065, 0.08, -0.07, e * 0.1 + 0.065, 0.92, 0.07, p.call(leg))
		B.box(e * 0.1 - 0.06, 0.0, -0.07, e * 0.1 + 0.06, 0.09, 0.16, p.call(shoe))
		B.box(e * 0.25 - 0.05, 0.86, -0.055, e * 0.25 + 0.05, 1.44, 0.055, p.call(arm))
		B.box(e * 0.25 - 0.04, 0.76, -0.045, e * 0.25 + 0.04, 0.87, 0.045, p.call(hand))
	B.box(-0.2, 0.88, -0.11, 0.2, 1.46, 0.11, p.call(0))
	B.box(-0.05, 1.45, -0.05, 0.05, 1.51, 0.05, p.call(1))
	B.box(-0.1, 1.5, -0.1, 0.1, 1.74, 0.11, p.call(1))
	B.box(-0.11, 1.68, -0.12, 0.11, 1.79, 0.11, p.call(2))
	B.box(-0.11, 1.56, -0.12, 0.11, 1.7, -0.06, p.call(2))
	return B.to_mesh()

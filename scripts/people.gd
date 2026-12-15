class_name People
extends Node3D
## People out and about: pedestrians on the pavements of Midtown, Fyrisstad, Åbo and the
## villages, on the island paths, and cyclists along the town streets. Each walks a route (a
## pavement line beside a street, a path, a loop round a city block) back and forth at their
## own pace. Only the people near the camera exist: every second the nearest routes are filled
## with up to MAX walkers, and each frame they move on. One MultiMesh, animated in the shader
## (shaders/people.gdshader). They are ghosts: they have no collision and nobody minds the player.
## Some jog, some walk a dog on a lead. Others sit: on the benches, at café tables and garden
## tables, or stand about at bus stops and behind market stalls (Props.SEATS), a share of the seats
## near the camera taken by a hash of each seat, so the same people are there when you come back.

const MAX := 240
const SIT_MAX := 90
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
var seat_grid := {}             # Vector2i(64 m cell) -> [indices into Props.SEATS]
var sit_n := 0                  # instances at the start of mm / mm_w that are sitters
var sit_nw := 0
var dog_mm: MultiMesh
var ski_mm: MultiMesh
var sleds: Array = []           # husky teams on Kuusijärvi's ice: {node, r, s, v}
var boats: Array = []           # [{node, r (route), s, v, off}] small boats going up and down Fyrisån
var refresh := 0.0
var cam_pos := Vector3.INF

func setup() -> void:
	_collect()
	var mesh := _person_mesh()
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/people.gdshader")
	mat_w = mat.duplicate()
	mat_w.set_shader_parameter("winter", 1.0)
	mm = _mm(mesh, MAX + SIT_MAX)
	mm_w = _mm(mesh, MAX + SIT_MAX)
	for k in Props.SEATS.size():
		var q: Vector3 = Props.SEATS[k][0]
		var c := Vector2i(floori(q.x / 64.0), floori(q.z / 64.0))
		if not seat_grid.has(c): seat_grid[c] = []
		seat_grid[c].append(k)
	# the dogs
	dog_mm = _mm(_dog_mesh(), MAX)
	var dmat := ShaderMaterial.new()
	dmat.shader = preload("res://shaders/dog.gdshader")
	var dmi := MultiMeshInstance3D.new(); dmi.multimesh = dog_mm; dmi.material_override = dmat; add_child(dmi)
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
	# skis and poles for the skiers
	var sb := GeoBuilder.new()
	for e: float in [-0.1, 0.1]:
		sb.box(e - 0.04, 0.0, -0.9, e + 0.04, 0.03, 1.0, Color(0.75, 0.12, 0.1))
		sb.box(e - 0.04, 0.03, 0.95, e + 0.04, 0.07, 1.05, Color(0.75, 0.12, 0.1))
	# the poles, from the hands (held still on the grips: arms at -0.35 rad, body leaning 0.15)
	# back to the baskets in the snow
	for e: float in [-0.25, 0.25]:
		Props.bar(sb, Vector3(e * 1.3, 0.02, -0.45), Vector3(e, 0.85, 0.33), 0.012, Color(0.1, 0.1, 0.11))
		sb.box(e * 1.3 - 0.05, 0.06, -0.5, e * 1.3 + 0.05, 0.08, -0.4, Color(0.1, 0.1, 0.11))
	ski_mm = MultiMesh.new()
	ski_mm.transform_format = MultiMesh.TRANSFORM_3D
	ski_mm.mesh = sb.to_mesh()
	ski_mm.instance_count = 48
	ski_mm.visible_instance_count = 0
	var smi := MultiMeshInstance3D.new(); smi.multimesh = ski_mm; smi.material_override = bmat; add_child(smi)
	_river_boats(bmat)
	_husky_teams(bmat)
	print("people: %d routes, %d seats, %d boats" % [routes.size(), Props.SEATS.size(), boats.size()])

func _mm(mesh: Mesh, count := MAX) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = count
	m.visible_instance_count = 0
	return m

## Husky teams running round the track on Kuusijärvi's ice.
func _husky_teams(m: Material) -> void:
	if City.north == null or City.north.sled_loop.size() < 3: return
	var pts := PackedVector3Array()
	var cum := PackedFloat32Array()
	var acc := 0.0
	var loop: PackedVector2Array = City.north.sled_loop
	for k in loop.size():
		if k > 0: acc += loop[k].distance_to(loop[k - 1])
		pts.append(Vector3(loop[k].x, 2.27, loop[k].y))
		cum.append(acc)
	var r := {"pts": pts, "cum": cum, "len": acc}
	var B := GeoBuilder.new()
	var wood := City.col(0x8a6a48)
	var red := City.col(0xa82a22)
	# the sled: runners curving up at the front, a slatted bed with a red sled bag, the handlebar
	for e: float in [-0.3, 0.3]:
		B.box(e - 0.03, 0.0, -1.75, e + 0.03, 0.05, 0.5, City.col(0x2a2a2c))
		B.box(e - 0.06, 0.05, -1.75, e + 0.06, 0.07, -1.3, City.col(0x1a1a1a))       # foot pads
		Props.bar(B, Vector3(e, 0.03, 0.5), Vector3(e, 0.35, 0.75), 0.025, City.col(0x2a2a2c))
		Props.bar(B, Vector3(e, 0.05, -0.9), Vector3(e, 1.12, -1.05), 0.025, wood)
	B.box(-0.32, 0.3, -0.8, 0.32, 0.36, 0.6, wood)
	B.box(-0.28, 0.36, -0.6, 0.28, 0.75, 0.5, red)
	Props.bar(B, Vector3(-0.32, 1.12, -1.05), Vector3(0.32, 1.12, -1.05), 0.025, wood)
	# the gangline out to the lead dogs
	Props.bar(B, Vector3(0, 0.35, 0.75), Vector3(0, 0.4, 3.0 + 2.5 + 0.4), 0.012, City.col(0x1a5aa8))
	for k in 3:
		for e: float in [-1.0, 1.0]:
			Props.bar(B, Vector3(0, 0.4, 3.0 + k * 1.25 - 0.1), Vector3(e * 0.32, 0.42, 3.0 + k * 1.25 - 0.3), 0.01, City.col(0x1a5aa8))
	var mesh := B.to_mesh()
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		add_child(mi)
		sleds.append({"node": mi, "r": r, "s": acc * k * 0.5, "v": 4.2 + k * 0.6, "id": k})

## A few small boats out on Fyrisån in summer, going up and down, keeping to the right.
func _river_boats(m: Material) -> void:
	if City.south == null or City.south.town == null: return
	var tw: Fyrisstad = City.south.town
	if tw.snow_roofs or tw.river.size() < 3: return
	var pts := PackedVector3Array()
	for k in tw.river.size(): pts.append(Vector3(tw.river[k].x, tw.water_y(tw.river_s[k]), tw.river[k].y))
	var r := {"pts": pts, "cum": tw.river_s, "len": tw.river_len}
	if tw.river_len < 200.0: return
	# the bridges with too little headroom for a boat (about 2 m with its people) split the river
	# into stretches; each boat keeps to one stretch, turning short of the bridges at its ends
	var cuts := [0.0]
	for bs in tw.bridge_spans:
		if float(bs[1]) < 2.3: cuts.append(float(bs[0]))
	cuts.append(tw.river_len)
	cuts.sort()
	var stretches := []
	for i in range(1, cuts.size()):
		var a: float = cuts[i - 1] + (14.0 if i > 1 else 25.0)
		var b: float = cuts[i] - (14.0 if i < cuts.size() - 1 else 25.0)
		if b - a > 90.0: stretches.append([a, b])
	if stretches.is_empty(): return
	stretches.sort_custom(func(x, y): return x[1] - x[0] > y[1] - y[0])
	for k in 6:
		var B := GeoBuilder.new()
		# motor boats and little cabin cruisers (a rowing boat would need someone rowing)
		var want := 1 + k % 2
		var seed := 9000 + k * 977
		while Props.R.new(seed).i(3) != want: seed += 1
		var kind := want
		Props.boat(B, Vector3.ZERO, Vector3(0, 0, 1), Props.R.new(seed))
		var mi := MeshInstance3D.new()
		mi.mesh = B.to_mesh()
		mi.material_override = m
		add_child(mi)
		var hs := absi(hash(k * 7919 + 11))
		var v := (1.6 + float(hs % 20) / 10.0) * (1.0 if k % 2 else -1.0)
		var st: Array = stretches[k % stretches.size()]
		var s0: float = st[0] + (st[1] - st[0]) * float((hs / 20) % 100) / 100.0
		boats.append({"node": mi, "r": r, "s": s0, "v": v, "off": tw.RW * 0.17, "lo": st[0], "hi": st[1], "kind": kind, "id": k})
	print("  river boats: %d stretches between low bridges, %s" % [stretches.size(), str(stretches)])

func _move_boats(dt: float, cp: Vector3) -> void:
	for b in boats:
		var r: Dictionary = b.r
		b.s += b.v * dt
		if b.s > b.hi or b.s < b.lo:
			b.v = -b.v
			b.s = clampf(b.s, b.lo, b.hi)
		var at := _at(r, b.s)
		var dir: Vector3 = at[1] * signf(b.v)
		var pos: Vector3 = at[0] + Vector3(-dir.z, 0, dir.x) * b.off
		var node: MeshInstance3D = b.node
		node.visible = pos.distance_to(cp) < 500.0
		if node.visible:
			# a gentle bob on the water
			var t: float = Time.get_ticks_msec() / 1000.0 + b.s
			node.transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)).rotated(dir.cross(Vector3.UP).normalized(), 0.02 * sin(t * 1.7)),
				pos + Vector3(0, 0.03 * sin(t * 2.3), 0))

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
	for reg in [City.norway, City.south, City.denmark, City.iceland]:
		if reg == null: continue
		var dk: bool = reg == City.denmark
		for r in reg.roads:
			if r.kind == "walk":
				# pedestrian streets and quays: busy, both ways
				_add_route(offset_line(r.pts, r.w * 0.45), gy, false, false, 9.0)
				_add_route(offset_line(r.pts, -r.w * 0.45), gy, false, false, 9.0)
				continue
			if r.kind == "cycle":
				_add_route(offset_line(r.pts, r.w * 0.4), gy, true)
				_add_route(offset_line(r.pts, -r.w * 0.4), gy, true)
				continue
			if r.kind != "street": continue
			var w: float = r.w
			if dk and City.denmark.in_cph(r.pts[0].x, r.pts[0].y):
				# Copenhagen: pavements to the building line, a cycle track each side, bikes everywhere
				_add_route(offset_line(r.pts, w + (5.0 if w >= 3.4 else 3.0)), gy, false, false, 12.0)
				_add_route(offset_line(r.pts, -(w + (5.0 if w >= 3.4 else 3.0))), gy, false, false, 12.0)
				_add_route(offset_line(r.pts, w + 0.9 if w >= 3.4 else w * 0.6), gy, true, false, 14.0)
				_add_route(offset_line(r.pts, -(w + 0.9) if w >= 3.4 else -w * 0.6), gy, true, false, 14.0)
				continue
			_add_route(offset_line(r.pts, w + 1.3), gy)
			_add_route(offset_line(r.pts, -(w + 1.3)), gy)
			_add_route(offset_line(r.pts, w * 0.6), gy, true)
	if City.denmark:
		for line in City.denmark.walk_routes:
			_add_route(line, gy, false, false, 10.0)
	# hikers on the mountain trails
	for tr in Props.TRAILS:
		_add_route(tr[0], tr[1], false, false, 22.0)
	# rings of people dancing round a midsummer pole
	for rg in Props.RINGS:
		var c: Vector3 = rg[0]
		var circ := PackedVector2Array()
		for k in 33: circ.append(Vector2(c.x, c.z) + Vector2.from_angle(TAU * k / 32.0) * float(rg[1]))
		_add_route(circ, gy, false, false, 1.4)
		routes[routes.size() - 1]["ring"] = true
	if City.north:
		# skiers round the track on the lake ice
		var ice_y := func(_x: float, _z: float) -> float: return 2.27
		for side: float in [-1.4, 0.0]:
			_add_route(offset_line(City.north.ski_loop, side), ice_y, false, true, 40.0)
			routes[routes.size() - 1]["ski"] = true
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
	_move_boats(dt, cp)
	if routes.is_empty(): return
	refresh -= dt
	if refresh <= 0.0 or cp.distance_to(cam_pos) > 60.0:
		refresh = 1.0
		cam_pos = cp
		_respawn(cp)
	var n := sit_n
	var nw := sit_nw
	var nb := 0
	var nd := 0
	var ns := 0
	for w in walkers:
		var r: Dictionary = routes[w.r]
		w.s += w.v * dt
		if r.get("ring", false):
			w.s = fposmod(w.s, r.len)
		elif w.s > r.len - 1.0 or w.s < 1.0:
			w.v = -w.v
			w.s = clampf(w.s, 1.0, r.len - 1.0)
		var at := _at(r, w.s)
		var pos: Vector3 = at[0]
		var dir: Vector3 = at[1] * signf(w.v)
		var side := Vector3(-dir.z, 0, dir.x)
		pos += side * w.off
		if pos.distance_to(cp) > RANGE: continue
		var xf := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), pos)
		if w.dog >= 0:
			dog_mm.set_instance_transform(nd, xf.translated_local(Vector3(0.45, 0, 1.1)))
			dog_mm.set_instance_custom_data(nd, Color(w.look.r, float(w.dog) / 8.0 + 0.01, 0, absf(w.v)))
			nd += 1
		if r.get("ski", false) and ns < 48:
			ski_mm.set_instance_transform(ns, xf)
			ns += 1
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
	# someone in each boat: rowing (facing the stern), at the outboard's tiller, or standing at
	# the wheel behind the little cabin
	for b in boats:
		var node: MeshInstance3D = b.node
		if not node.visible or n >= MAX + SIT_MAX: continue
		var bk: int = b.kind
		var seat_at: Vector3 = [Vector3(0, -0.24, 0.05), Vector3(0, -0.02, -0.95), Vector3(0, 0.33, -1.45)][bk]
		var pxf := node.transform.translated_local(seat_at)
		if bk == 0: pxf = pxf.rotated_local(Vector3.UP, PI)
		mm.set_instance_transform(n, pxf)
		mm.set_instance_custom_data(n, Color(0.2 + b.id * 0.13, float((b.id * 37) % 128) / 256.0 + 0.001, float((b.id * 11) % 48) / 64.0 + 0.001, -3.0 if bk == 2 else -2.0))
		n += 1
	# the husky teams: six dogs in pairs on the gangline, the sled, the musher on the runners
	for sl in sleds:
		var r: Dictionary = sl.r
		sl.s = fposmod(sl.s + sl.v * dt, r.len)
		var at := _at(r, sl.s)
		var sp: Vector3 = at[0]
		var node: MeshInstance3D = sl.node
		node.visible = sp.distance_to(cp) < 600.0
		if not node.visible: continue
		var dir: Vector3 = at[1]
		var xf := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), sp)
		node.transform = xf
		for k in 6:
			var da := _at(r, fposmod(sl.s + 3.0 + float(k / 2) * 1.25, r.len))
			var dd: Vector3 = da[1]
			var dxf := Transform3D(Basis(Vector3.UP, atan2(dd.x, dd.z)), da[0]).translated_local(Vector3(0.32 if k % 2 else -0.32, 0, 0))
			if nd < MAX:
				dog_mm.set_instance_transform(nd, dxf)
				dog_mm.set_instance_custom_data(nd, Color(float(k) * 0.17 + sl.s * 0.01, [4, 5, 7, 4, 0, 2][(k + sl.id) % 6] / 8.0 + 0.01, 1.0, 2.2))
				nd += 1
		if nw < MAX + SIT_MAX:
			# hands on the handlebar: arms at -0.9 rad put them 0.47 m ahead of and 1.05 m above
			# the feet (0.59 m with the 0.12 lean), so the musher stands at -1.62
			mm_w.set_instance_transform(nw, xf.translated_local(Vector3(0, 0.07, -1.62)))
			mm_w.set_instance_custom_data(nw, Color(0.3 + sl.id * 0.2, (3 + 16 * 1) / 256.0 + 0.001, (2 + 8 * (sl.id + 1)) / 64.0 + 0.001, -6.0))
			nw += 1
	mm.visible_instance_count = n
	mm_w.visible_instance_count = nw
	bike_mm.visible_instance_count = nb
	dog_mm.visible_instance_count = nd
	ski_mm.visible_instance_count = ns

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
	# a dancing ring nearby is filled all the way round first
	var ring_ids := []
	for ri in inner.keys():
		if routes[ri].get("ring", false): ring_ids.append(ri)
	for pass_ids in [ring_ids, inner.keys(), near.keys()]:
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
			# one in twelve out for a run (not in the snow), one in nine with a dog
			var hx := absi(hash(Vector3i(ri, per_route[ri], 41)))
			var dog := -1
			var ski: bool = r.get("ski", false)
			var ring: bool = r.get("ring", false)
			if ski: speed = 2.4 + float(hx % 13) / 10.0
			elif ring: speed = 0.8
			elif not r.bike:
				if not r.winter and hx % 12 == 0: speed = 2.6 + float((hx / 12) % 8) / 10.0
				elif hx % 9 == 1:
					dog = (hx / 9) % 8
					speed = minf(speed, 1.25)
			var look := Color(float(hs % 100) / 100.0, float((hs / 100) % 128) / 256.0 + 0.001 + (0.5 if dog >= 0 else 0.0), float((hs / 12800) % 48) / 64.0 + 0.001,
				-1.0 if r.bike else (-5.0 if ski else speed * 4.4))
			if ring:
				# hand in hand round the pole, evenly spaced, all one way
				walkers.append({"r": ri, "s": (per_route[ri] - 1) * r.every, "v": speed, "off": 0.0, "look": look, "dog": -1})
				continue
			walkers.append({"r": ri, "s": 1.0 + float((hs / 7) % 1000) / 1000.0 * (r.len - 2.0), "v": speed * (1.0 if hs % 2 else -1.0),
				"off": (float((hs / 3) % 100) / 100.0 - 0.5) * 0.9, "look": look, "dog": dog})
	_seat_people(c0)

## Fill the seats round the camera: each seat is taken or not by its own hash (fewer in the cold).
func _seat_people(c0: Vector2i) -> void:
	sit_n = 0
	sit_nw = 0
	var north = City.north
	for ring in 3:
		for j in range(-ring, ring + 1):
			for i in range(-ring, ring + 1):
				if maxi(absi(i), absi(j)) != ring: continue
				for k in seat_grid.get(c0 + Vector2i(i, j), []):
					if sit_n + sit_nw >= SIT_MAX: return
					var st: Array = Props.SEATS[k]
					var q: Vector3 = st[0]
					var kind: int = st[2]
					var hs := absi(hash(Vector3i(int(q.x * 10.0), int(q.z * 10.0), 77)))
					var cold: bool = north != null and north.contains(q.x, q.z)
					var share: int = [35, 55, 45][kind]
					if cold: share = 55 if kind == 1 else 8
					if hs % 100 >= share: continue
					var look := Color(float(hs % 97) / 97.0, float((hs / 100) % 128) / 256.0 + 0.001, float((hs / 12800) % 48) / 64.0 + 0.001,
						[-2.0, -3.0, -4.0][kind])
					var xf := Transform3D(Basis(Vector3.UP, st[1]), q)
					if cold:
						mm_w.set_instance_transform(sit_nw, xf); mm_w.set_instance_custom_data(sit_nw, look); sit_nw += 1
					else:
						mm.set_instance_transform(sit_n, xf); mm.set_instance_custom_data(sit_n, look); sit_n += 1

# ---------- the person ----------
func _person_mesh() -> ArrayMesh:
	var B := GeoBuilder.new()
	var p := func(k: int) -> Color: return Color(k / 16.0, 0, 0)
	for e in [-1.0, 1.0]:
		var leg := 3 if e < 0 else 4
		var shoe := 7 if e < 0 else 8
		var arm := 5 if e < 0 else 6
		var hand := 9 if e < 0 else 10
		B.box(e * 0.1 - 0.065, 0.48, -0.07, e * 0.1 + 0.065, 0.92, 0.07, p.call(leg))
		B.box(e * 0.1 - 0.06, 0.08, -0.065, e * 0.1 + 0.06, 0.5, 0.065, p.call(11 if e < 0 else 12))
		B.box(e * 0.1 - 0.06, 0.0, -0.07, e * 0.1 + 0.06, 0.09, 0.16, p.call(shoe))
		B.box(e * 0.25 - 0.05, 0.86, -0.055, e * 0.25 + 0.05, 1.44, 0.055, p.call(arm))
		B.box(e * 0.25 - 0.04, 0.76, -0.045, e * 0.25 + 0.04, 0.87, 0.045, p.call(hand))
	B.box(-0.2, 0.88, -0.11, 0.2, 1.46, 0.11, p.call(0))
	B.box(-0.05, 1.45, -0.05, 0.05, 1.51, 0.05, p.call(1))
	B.box(-0.1, 1.5, -0.1, 0.1, 1.74, 0.11, p.call(1))
	B.box(-0.11, 1.68, -0.12, 0.11, 1.79, 0.11, p.call(2))
	B.box(-0.11, 1.56, -0.12, 0.11, 1.7, -0.06, p.call(2))
	return B.to_mesh()

## A dog on a lead, part numbers in COLOR.r / 16 as for the people: 0 body, 1-4 legs, 5 tail,
## 6 the lead up to the owner's hand, 7 head, 8 ears and nose.
func _dog_mesh() -> ArrayMesh:
	var B := GeoBuilder.new()
	var p := func(k: int) -> Color: return Color(k / 16.0, 0, 0)
	B.box(-0.1, 0.24, -0.3, 0.1, 0.44, 0.26, p.call(0))
	var k := 1
	for z: float in [0.18, -0.22]:
		for x: float in [-0.065, 0.065]:
			B.box(x - 0.035, 0.0, z - 0.035, x + 0.035, 0.28, z + 0.035, p.call(k))
			k += 1
	B.box(-0.075, 0.38, 0.22, 0.075, 0.54, 0.4, p.call(7))
	B.box(-0.045, 0.39, 0.38, 0.045, 0.47, 0.5, p.call(8))
	B.box(-0.075, 0.52, 0.24, -0.035, 0.6, 0.3, p.call(8))
	B.box(0.035, 0.52, 0.24, 0.075, 0.6, 0.3, p.call(8))
	B.box(-0.025, 0.4, -0.42, 0.025, 0.45, -0.28, p.call(5))
	# the lead: from the collar back up to the hand (owner 0.45 m to the left, 1.1 m behind)
	# (the owner's right hand, held still a little forward: see people.gdshader)
	Props.bar(B, Vector3(0, 0.42, 0.24), Vector3(-0.2, 0.85, -0.89), 0.008, p.call(6))
	return B.to_mesh()

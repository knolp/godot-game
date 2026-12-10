class_name Jaktbod
## Jakt & Fiske i Ekeby: the hunting and fishing shop on the edge of Ekeby in Småland, and its
## rifle range.
##
## The shop: a red board-clad building with a green door, an elk's head over the porch, a
## noticeboard by the door where the jobs are pinned up, and a counter inside (F) where you buy
## your licence, the rifle, cartridges, a rangefinder, a wind meter or a rod, and sell your
## catch, your meat and whatever you've dragged up off the bottom.
##
## The range (Skjutbanan) runs north from the back of the shop up a long cleared, levelled lane:
## a covered firing line with a bench and a wind flag, and steel plates on posts at 100, 200, 300,
## 400 and 500 m (each bigger than the last, painted white, ringing when hit and swinging), and
## a life-size moose silhouette at 150 m with its heart-and-lung zone marked. Distance boards
## stand by each. The perfect place to learn the drop.

const F := Vector2(235.0, 905.0)         # the firing line
const LANE := 515.0                       # how far north the lane runs
const HW := 14.0                          # the lane's half width
const SHOP := Vector2(232.0, 930.0)       # the shop's middle
const PLATES := [[100.0, 0.25], [200.0, 0.32], [300.0, 0.4], [400.0, 0.48], [500.0, 0.56]]   # distance, plate half-size

static var y_line := 0.0
static var plates: Array = []            # {d, c (centre), r, node, swing, vel}
static var moose_target := {}            # {c, node}
static var counter := Vector3.INF
static var board := Vector3.INF
static var flag: Node3D

## Level the lane: a straight, gentle grade from the firing line to the last plate, so every
## plate can be seen and shot from the bench. (Before the terrain mesh is made.)
static func level(S) -> void:
	var a: float = S.terrain(F.x, F.y)
	var b: float = S.terrain(F.x, F.y - LANE)
	var H: PackedFloat32Array = S.H
	for j in S.NZC + 1:
		var z: float = S.Z0 + j * S.CS
		if z > F.y + 40.0 or z < F.y - LANE - 30.0: continue
		for i in S.NXC + 1:
			var x: float = S.X0 + i * S.CS
			var dx := absf(x - F.x) - HW
			if dx > 26.0: continue
			var t := clampf((F.y - z) / LANE, 0.0, 1.0)
			var want := lerpf(a, b, t)
			var n: int = j * (S.NXC + 1) + i
			# lower anything that would stand up into the line of sight; raise little hollows
			H[n] = lerpf(want, H[n], smoothstep(0.0, 26.0, dx))
	S.H = H

static func build(S) -> void:
	var A = S.A
	var col: CityCollision = S.col
	S._clear_rect(F.x - HW - 4.0, F.y - LANE - 10.0, F.x + HW + 4.0, F.y + 10.0)
	S._clear_rect(SHOP.x - 18.0, SHOP.y - 14.0, SHOP.x + 18.0, SHOP.y + 14.0)
	A._begin("Jakt & Fiske", Rect2(F.x - 40, F.y - LANE - 20, 80, LANE + 60))
	_shop(S, A, col)
	_range(S, A, col)
	A._end()
	S.places.append(["Jakt & Fiske", SHOP.x, SHOP.y, 30.0, "Ekeby"])
	S.places.append(["Skjutbanan", F.x, F.y - 60.0, 40.0, "Ekeby"])

static func _shop(S, A, col: CityCollision) -> void:
	var p := SHOP
	var y: float = S.terrain(p.x, p.y) + 0.3
	var red := City.finish(City.col(0x8e2a1e), "boards")
	var white := City.col(0xf0ece2)
	# the building: 14 × 9 m, red boards, white corners, a dark roof; the door faces south, onto
	# Kyrkvägen
	A.WALL.box(p.x - 7, y - 1.5, p.y - 4.5, p.x + 7, y + 3.4, p.y + 4.5, red)
	A.WALL.gable(p.x - 7, p.y - 4.5, p.x + 7, p.y + 4.5, y + 3.4, 2.6, 0.4, City.col(0x2e3134), red, true)
	for cx in [-7.02, 6.92]:
		for cz in [-4.52, 4.42]:
			A.P.box(p.x + cx, y - 0.2, p.y + cz, p.x + cx + 0.1, y + 3.4, p.y + cz + 0.1, white)
	A.WIN.box(p.x - 5.5, y + 0.8, p.y + 4.5, p.x - 1.5, y + 2.6, p.y + 4.56, Color(City.col(0xffe8b0), 1.0))
	A.WIN.box(p.x + 3.0, y + 0.8, p.y + 4.5, p.x + 5.5, y + 2.6, p.y + 4.56, Color(City.col(0xffe8b0), 1.0))
	A.P.box(p.x + 0.0, y, p.y + 4.52, p.x + 1.4, y + 2.2, p.y + 4.6, City.col(0x2a5a3a))
	A.P.box(p.x - 0.6, y + 2.3, p.y + 4.5, p.x + 2.0, y + 2.4, p.y + 5.6, white)          # porch roof
	A._label("JAKT & FISKE", Vector3(p.x - 0.5, y + 3.0, p.y + 4.65), 0.9, Color("f4f0e0"), 0.0, 6).outline_modulate = Color("1a2a1a")
	# an elk's head over the porch: just the antlers, bleached, on a board
	var plank := Vector3(p.x + 0.7, y + 3.9, p.y + 4.56)
	A.P.box(plank.x - 0.5, plank.y - 0.3, plank.z, plank.x + 0.5, plank.y + 0.3, plank.z + 0.06, City.col(0x5a3a22))
	var ant := MeshInstance3D.new()
	ant.mesh = Wildlife.antler_mesh("moose", 10)
	var am := StandardMaterial3D.new()
	am.vertex_color_use_as_albedo = true
	ant.material_override = am
	ant.position = plank + Vector3(0, -2.2, -1.3) * 0.7 + Vector3(0, 0, 0.12)
	ant.scale = Vector3.ONE * 0.7
	A.cur.add_child(ant)
	col.add_box(p.x - 7, p.y - 4.5, p.x + 7, p.y + 4.5, y - 1, y + 6)
	# where you deal with the shop: at its door (the counter's just inside)
	counter = Vector3(p.x + 0.7, y, p.y + 5.6)
	# the noticeboard by the door
	var nb := Vector3(p.x + 4.0, y, p.y + 6.2)
	for sx in [-0.9, 0.9]:
		A.P.box(nb.x + sx - 0.05, y - 0.3, nb.z - 0.05, nb.x + sx + 0.05, y + 2.1, nb.z + 0.05, City.col(0x5a3a22))
	A.P.box(nb.x - 1.0, y + 0.9, nb.z - 0.04, nb.x + 1.0, y + 2.0, nb.z + 0.04, City.col(0x7a5434))
	for k in 5:
		var ox := -0.75 + k * 0.36
		A.P.box(nb.x + ox - 0.12, y + 1.15 + (k % 2) * 0.35, nb.z + 0.045, nb.x + ox + 0.12, y + 1.45 + (k % 2) * 0.35, nb.z + 0.05, City.col(0xf2efe6))
	A.P.box(nb.x - 1.1, y + 2.0, nb.z - 0.3, nb.x + 1.1, y + 2.1, nb.z + 0.3, City.col(0x2e3134))
	A._label("ANSLAGSTAVLA · JOBS", Vector3(nb.x, y + 2.25, nb.z + 0.32), 0.22, Color("f4f0e0"), 0.0, 4)
	col.add_box(nb.x - 1.0, nb.z - 0.1, nb.x + 1.0, nb.z + 0.1, y - 1, y + 2.1)
	board = Vector3(nb.x, y, nb.z + 1.0)
	# a gravel yard to the road, a bench, a rack of antlers on the wall
	A.DEC.face([Vector3(p.x - 7, y - 0.27, p.y + 4.6), Vector3(p.x + 7, y - 0.27, p.y + 4.6), Vector3(p.x + 7, y - 0.27, p.y + 12), Vector3(p.x - 7, y - 0.27, p.y + 12)], Vector3.UP, City.col(0xb4a488))

static func _range(S, A, col: CityCollision) -> void:
	var y: float = S.terrain(F.x, F.y)
	y_line = y
	# the firing line: a covered shed, open to the north, a bench and a rest
	var shed := City.finish(City.col(0x8e2a1e), "boards")
	A.WALL.box(F.x - 6, y - 0.5, F.y + 1.5, F.x + 6, y + 2.6, F.y + 2.0, shed)
	A.WALL.box(F.x - 6.2, y + 2.6, F.y - 1.5, F.x + 6.2, y + 2.8, F.y + 2.2, City.col(0x2e3134))
	for sx in [-5.9, 5.9]:
		A.P.box(F.x + sx - 0.1, y - 0.2, F.y - 1.4, F.x + sx + 0.1, y + 2.6, F.y - 1.2, City.col(0x5a3a22))
	A.P.box(F.x - 1.2, y + 0.75, F.y - 0.8, F.x + 1.2, y + 0.85, F.y + 0.2, City.col(0x7a5434))
	for sx in [-1.1, 1.1]:
		A.P.box(F.x + sx - 0.05, y - 0.2, F.y - 0.7, F.x + sx + 0.05, y + 0.75, F.y + 0.1, City.col(0x5a3a22))
	col.add_box(F.x - 6, F.y + 1.5, F.x + 6, F.y + 2.0, y - 1, y + 2.6)
	col.add_box(F.x - 1.2, F.y - 0.8, F.x + 1.2, F.y + 0.2, y - 1, y + 0.85)
	A._label("SKJUTBANAN · 100–500 m", Vector3(F.x, y + 2.95, F.y - 1.55), 0.35, Color("f4f0e0"), PI, 6)
	# the wind flag on a pole halfway down the lane, and a sock at the line
	flag = Node3D.new()
	var fp := Vector2(F.x + HW - 2.0, F.y - 250.0)
	var fy: float = S.terrain(fp.x, fp.y)
	Props.bar(A.P, Vector3(fp.x, fy, fp.y), Vector3(fp.x, fy + 6.0, fp.y), 0.06, City.col(0xd8d8d8))
	flag.position = Vector3(fp.x, fy + 5.6, fp.y)
	var fm := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.4, 0.7)
	fm.mesh = qm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.35, 0.05)
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.material_override = fmat
	fm.position = Vector3(0.7, 0, 0)
	flag.add_child(fm)
	A.cur.add_child(flag)
	# the plates: white steel on a chain from a frame, a berm of earth behind, a distance board
	plates = []
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.95, 0.95, 0.92)
	steel.roughness = 0.5
	for pl in PLATES:
		var d: float = pl[0]
		var r: float = pl[1]
		var q := Vector2(F.x - 10.0 + (int(d / 100.0) - 1) * 5.0, F.y - d)     # staggered, so none hides another
		var gy: float = S.terrain(q.x, q.y)
		var top := gy + 1.6 + r
		for sx in [-r - 0.4, r + 0.4]:
			Props.bar(A.P, Vector3(q.x + sx, gy, q.y), Vector3(q.x + sx, top + 0.3, q.y), 0.06, City.col(0x5a5e62))
		Props.bar(A.P, Vector3(q.x - r - 0.4, top + 0.3, q.y), Vector3(q.x + r + 0.4, top + 0.3, q.y), 0.06, City.col(0x5a5e62))
		var pivot := Node3D.new()
		pivot.position = Vector3(q.x, top + 0.3, q.y)
		A.cur.add_child(pivot)
		var pm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(r * 2.0, r * 2.0, 0.02)
		pm.mesh = bm
		pm.material_override = steel
		pm.position = Vector3(0, -0.3 - r, 0)
		pivot.add_child(pm)
		# the berm behind
		# a low earth bank under it (low enough to shoot over at the plates beyond)
		A.P.box(q.x - 1.8, gy - 1, q.y - 3, q.x + 1.8, gy + 0.8, q.y - 1.5, City.col(0x6a5a40))
		var bd := Vector3(q.x + r + 1.6, gy, q.y + 0.5)
		A.P.box(bd.x - 0.04, gy, bd.z - 0.04, bd.x + 0.04, gy + 1.6, bd.z + 0.04, City.col(0x5a3a22))
		A.P.box(bd.x - 0.5, gy + 1.2, bd.z, bd.x + 0.5, gy + 1.7, bd.z + 0.04, City.col(0xf2efe6))
		A._label("%d" % int(d), Vector3(bd.x, gy + 1.45, bd.z + 0.06), 0.35, Color(0.1, 0.1, 0.1), 0.0, 0)
		plates.append({"d": d, "c": pivot.position + Vector3(0, -0.3 - r, 0), "r": r, "node": pivot, "swing": 0.0, "vel": 0.0})
	# the backstop (kulfång): a high bank of earth across the lane's end, behind the 500 m plate
	var bq := Vector2(F.x, F.y - LANE)
	var by: float = S.terrain(bq.x, bq.y)
	for k in 6:
		var w := 30.0 - k * 3.5
		A.P.box(bq.x - w, by - 1.0, bq.y - 8.0 + k * 0.6, bq.x + w, by + 2.0 + k * 1.6, bq.y - 2.0 - k * 0.6, City.col(0x5e5a3c).lightened(k * 0.02))
	col.add_box(bq.x - 30, bq.y - 8, bq.x + 30, bq.y - 2, by - 1, by + 11.6)
	# the moose silhouette at 150 m, broadside, its vitals ringed
	var mq := Vector2(F.x + 10.0, F.y - 150.0)
	var my: float = S.terrain(mq.x, mq.y)
	var mt := Node3D.new()
	mt.position = Vector3(mq.x, my, mq.y)
	A.cur.add_child(mt)
	var sil := MeshInstance3D.new()
	sil.mesh = Wildlife._mesh_moose()
	var silm := StandardMaterial3D.new()
	silm.albedo_color = Color(0.25, 0.2, 0.15)
	sil.material_override = silm
	sil.rotation.y = PI / 2
	mt.add_child(sil)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.26; tm.outer_radius = 0.3; tm.rings = 24; tm.ring_segments = 4
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1, 1, 1)
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rm
	ring.rotation.x = PI / 2
	ring.position = Vector3(0.55, 1.32, 0.46)
	mt.add_child(ring)
	moose_target = {"c": mt.position, "node": mt}


## A bullet's path a..b against the plates and the moose silhouette.
static func hit(a: Vector3, b: Vector3) -> Dictionary:
	if plates.is_empty(): return {}
	if a.distance_to(Vector3(F.x, y_line, F.y - 250.0)) > 400.0 and b.distance_to(Vector3(F.x, y_line, F.y - 250.0)) > 400.0: return {}
	var best := {}
	for pl in plates:
		var c: Vector3 = pl.c
		# the plate faces south (+z): where does the path cross its plane?
		if (a.z - c.z) * (b.z - c.z) > 0.0: continue
		var t := (c.z - a.z) / (b.z - a.z)
		var q := a.lerp(b, t)
		if absf(q.x - c.x) < pl.r and absf(q.y - c.y) < pl.r and (best.is_empty() or t < best.t):
			best = {"t": t, "kind": "plate", "plate": pl, "off": Vector2(q.x - c.x, q.y - c.y)}
	if not moose_target.is_empty():
		var c: Vector3 = moose_target.c
		if (a.z - c.z) * (b.z - c.z) <= 0.0:
			var t := (c.z - a.z) / (b.z - a.z)
			var q := a.lerp(b, t)
			var l := q - c
			# broadside, facing east: body from x -1.15..0.9, y 1.0..1.8; the ring's the vitals
			if l.x > -1.2 and l.x < 2.0 and l.y > 0.95 and l.y < 2.1 and (best.is_empty() or t < best.t):
				var vit := Vector2(l.x - 0.55, l.y - 1.32).length() < 0.3
				best = {"t": t, "kind": "target", "vitals": vit}
	return best

## Swing the plates that were hit, and stream the flag with the wind.
static func animate(dt: float) -> void:
	for pl in plates:
		pl.vel += (-pl.swing * 30.0 - pl.vel * 1.2) * dt
		pl.swing += pl.vel * dt
		(pl.node as Node3D).rotation.x = pl.swing
	if flag:
		var w := Wind.at(flag.global_position.x, flag.global_position.z)
		var target := atan2(w.x, w.z) - PI / 2
		flag.rotation.y = lerp_angle(flag.rotation.y, target + sin(Time.get_ticks_msec() * 0.004) * 0.15, minf(1.0, dt * 3.0))
		flag.rotation.z = lerpf(flag.rotation.z, -PI / 2 * (1.0 - clampf(w.length() / 6.0, 0.0, 1.0)), minf(1.0, dt * 2.0))

static func ring(pl: Dictionary, v: float) -> void:
	pl.vel += -minf(v, 700.0) / 120.0

class_name Stuga
## Stugan vid Åsnen: a little red cabin on the north shore of Åsnen, in the forest north of
## Fyrisstad, for sale (60 000 kr; the sign by the path takes your money: F). Falu red boards, white
## corners and window frames, a black tin roof with the stove's chimney, a porch, a jetty out
## into the lake with a rowing boat tied to it (and the fishing's good off the end).
##
## Inside: plank floor and a rag rug, a wood stove ticking in the corner, a table and two chairs
## under a lamp, a bed under a patchwork quilt (F to sleep till morning), a gun cabinet, and the
## north wall, which is yours: the trophy wall. It fills itself as you go: your best moose
## antlers on a shield in the middle, the best roe buck's and your biggest boar's either side, your
## heaviest fish mounted on a board, and on the shelf the odd souvenir only you could have:
## a rock from the Moon, a cup from Skåneringen, the 500 m plate, a blurred photograph of
## something over the hangar at Area FemtioEtt.

const C := Vector2(-150.0, 1046.0)
const W := 9.0        # along x
const D := 6.5        # along z
const PRICE := 60000

static var y := 0.0
static var wall: Node3D
static var bed := Vector3.INF
static var sign_p := Vector3.INF
static var door := Vector3.INF
static var lamp: OmniLight3D
static var path_z := Vector2.ZERO       # the stone path down to the jetty: from z, to z (at x C.x + 2.5)

static func level(S) -> void:
	var l: Dictionary = S.lake_at(C.x, C.y + 40.0)
	var h0: float = S.terrain(C.x, C.y)
	if not l.is_empty(): h0 = maxf(h0, l.level + 1.6)
	var H: PackedFloat32Array = S.H
	for j in S.NZC + 1:
		var z: float = S.Z0 + j * S.CS
		if absf(z - C.y) > 40.0: continue
		for i in S.NXC + 1:
			var x: float = S.X0 + i * S.CS
			var d := Vector2(maxf(absf(x - C.x) - 9.0, 0.0), maxf(absf(z - C.y) - 7.0, 0.0)).length()
			if d > 22.0: continue
			var n: int = j * (S.NXC + 1) + i
			H[n] = lerpf(h0, H[n], smoothstep(0.0, 22.0, d))
	S.H = H

## On the stone path from the porch down to the jetty (the grass is trodden flat there).
static func on_path(x: float, z: float) -> bool:
	return absf(x - C.x - 2.5) < 1.0 and z > path_z.x and z < path_z.y

static func inside(x: float, z: float, m := 0.0) -> bool:
	return absf(x - C.x) < W * 0.5 + m and absf(z - C.y) < D * 0.5 + m

static func build(S) -> void:
	var A = S.A
	var col: CityCollision = S.col
	S._clear_rect(C.x - 16.0, C.y - 12.0, C.x + 16.0, C.y + 30.0)
	A._begin("Stugan", Rect2(C.x - 20, C.y - 15, 40, 50))
	y = S.terrain(C.x, C.y) + 0.35
	var red := City.finish(City.col(0x8e2a1e), "boards")
	var white := City.col(0xf2eee4)
	var x0 := C.x - W * 0.5
	var x1 := C.x + W * 0.5
	var z0 := C.y - D * 0.5
	var z1 := C.y + D * 0.5
	var t := 0.15
	var Hh := 2.6
	# the floor, on a low stone plinth
	A.P.box(x0 - 0.2, y - 0.6, z0 - 0.2, x1 + 0.2, y - 0.05, z1 + 0.2, City.col(0x7a7670))
	A.DEC.face([Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)], Vector3.UP, City.col(0xa8865c))
	for k in 18:
		var xx := x0 + k * 0.5
		A.DEC.face([Vector3(xx, y + 0.002, z0), Vector3(xx + 0.02, y + 0.002, z0), Vector3(xx + 0.02, y + 0.002, z1), Vector3(xx, y + 0.002, z1)], Vector3.UP, City.col(0x8a6a44))
	# walls: north (the trophy wall) solid; east and west with a window each; south with the door
	# and two windows. Boards outside, pale pine inside.
	var pine := City.col(0xd8b888)
	_wall(A, col, Vector3(x0, y, z0), Vector3(x1, y, z0), t, Hh, red, pine, [])
	_wall(A, col, Vector3(x1, y, z0), Vector3(x1, y, z1), t, Hh, red, pine, [[0.5, 1.2, 0.9, 1.0]])
	_wall(A, col, Vector3(x1, y, z1), Vector3(x0, y, z1), t, Hh, red, pine, [[0.2, 1.3, 0.9, 1.0], [0.47, 1.0, 0.0, 2.05], [0.78, 1.3, 0.9, 1.0]])
	_wall(A, col, Vector3(x0, y, z1), Vector3(x0, y, z0), t, Hh, red, pine, [[0.5, 1.2, 0.9, 1.0]])
	door = Vector3(x0 + W * 0.53, y, z1 + 1.2)
	# white corners
	for cx in [x0 - 0.05, x1 - 0.1]:
		for cz in [z0 - 0.05, z1 - 0.1]:
			A.P.box(cx, y - 0.1, cz, cx + 0.15, y + Hh, cz + 0.15, white)
	# the roof: black tin over a white barge board; a ceiling inside
	A.WALL.gable(x0 - 0.3, z0 - 0.4, x1 + 0.3, z1 + 0.4, y + Hh, 2.2, 0.4, City.col(0x26282b), red, true)
	A.P.face([Vector3(x0, y + Hh - 0.01, z1), Vector3(x1, y + Hh - 0.01, z1), Vector3(x1, y + Hh - 0.01, z0), Vector3(x0, y + Hh - 0.01, z0)], Vector3.DOWN, City.col(0xe8d8b8))
	# the porch and its steps
	A.P.box(x0 + 3.2, y - 0.3, z1, x0 + 6.4, y - 0.02, z1 + 1.8, City.col(0x8a6a44))
	A.P.box(x0 + 3.2, y + 2.3, z1, x0 + 6.4, y + 2.4, z1 + 1.9, white)
	for px in [x0 + 3.3, x0 + 6.3]:
		A.P.box(px - 0.06, y, z1 + 1.7, px + 0.06, y + 2.3, z1 + 1.82, white)
	S.decks.append([x0 + 3.2, z1, x0 + 6.4, z1 + 1.8, y - 0.02])
	# the stove in the north-west corner with its black pipe up through the roof, glowing
	var st := Vector3(x0 + 0.8, y, z0 + 0.8)
	A.P.box(st.x - 0.35, y, st.z - 0.35, st.x + 0.35, y + 0.9, st.z + 0.35, City.col(0x1e1f21))
	A.P.box(st.x - 0.08, y + 0.9, st.z - 0.08, st.x + 0.08, y + Hh + 1.6, st.z + 0.08, City.col(0x1e1f21))
	A.WIN.box(st.x - 0.2, y + 0.3, st.z + 0.35, st.x + 0.2, y + 0.6, st.z + 0.37, Color(City.col(0xff7a28), 1.0))
	col.add_box(st.x - 0.4, st.z - 0.4, st.x + 0.4, st.z + 0.4, y, y + 1.0)
	# the table and chairs, the rag rug
	var tb := Vector3(C.x - 1.2, y, C.y + 0.6)
	A.P.box(tb.x - 0.7, y + 0.72, tb.z - 0.45, tb.x + 0.7, y + 0.78, tb.z + 0.45, City.col(0x9a7448))
	for lx in [-0.62, 0.62]:
		for lz in [-0.38, 0.38]:
			A.P.box(tb.x + lx - 0.04, y, tb.z + lz - 0.04, tb.x + lx + 0.04, y + 0.72, tb.z + lz + 0.04, City.col(0x7a5434))
	for cx in [-1.05, 1.05]:
		A.P.box(tb.x + cx - 0.22, y + 0.42, tb.z - 0.22, tb.x + cx + 0.22, y + 0.46, tb.z + 0.22, City.col(0x2a5a8a))
		A.P.box(tb.x + cx + signf(cx) * 0.2 - 0.03, y + 0.46, tb.z - 0.22, tb.x + cx + signf(cx) * 0.2 + 0.03, y + 1.0, tb.z + 0.22, City.col(0x2a5a8a))
	col.add_box(tb.x - 0.7, tb.z - 0.45, tb.x + 0.7, tb.z + 0.45, y, y + 0.8)
	for k in 8:
		var c := City.col(0x3a6ea8) if k % 2 == 0 else City.col(0xeee8dc)
		A.DEC.face([Vector3(tb.x - 1.5, y + 0.01, tb.z - 1.1 + k * 0.28), Vector3(tb.x + 1.5, y + 0.01, tb.z - 1.1 + k * 0.28), Vector3(tb.x + 1.5, y + 0.01, tb.z - 0.82 + k * 0.28), Vector3(tb.x - 1.5, y + 0.01, tb.z - 0.82 + k * 0.28)], Vector3.UP, c)
	# the bed in the north-east corner: a quilt in squares, a white pillow
	var bd := Vector3(x1 - 0.65, y, z0 + 1.3)
	A.P.box(bd.x - 0.5, y, bd.z - 1.05, bd.x + 0.5, y + 0.45, bd.z + 1.05, City.col(0x7a5434))
	A.P.box(bd.x - 0.5, y + 0.45, bd.z - 1.05, bd.x + 0.5, y + 0.9, bd.z - 0.95, City.col(0x7a5434))
	for k in 4:
		for m in 2:
			var qc: Color = [City.col(0xb83a2a), City.col(0xe8c860), City.col(0x3a6a8a), City.col(0xeee8dc)][(k + m) % 4]
			A.P.box(bd.x - 0.48 + m * 0.48, y + 0.45, bd.z - 0.6 + k * 0.4, bd.x + m * 0.48, y + 0.55, bd.z - 0.2 + k * 0.4, qc)
	A.P.box(bd.x - 0.4, y + 0.45, bd.z - 0.95, bd.x + 0.4, y + 0.6, bd.z - 0.65, City.col(0xf6f4ee))
	col.add_box(bd.x - 0.5, bd.z - 1.05, bd.x + 0.5, bd.z + 1.05, y, y + 0.55)
	bed = Vector3(bd.x - 1.0, y, bd.z)
	# the gun cabinet by the door
	A.P.box(x0 + 0.15, y, z1 - 1.6, x0 + 0.55, y + 1.8, z1 - 0.9, City.col(0x5a3a22))
	col.add_box(x0 + 0.15, z1 - 1.6, x0 + 0.55, z1 - 0.9, y, y + 1.8)
	# the lamp over the table
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.78, 0.5)
	lamp.light_energy = 1.4
	lamp.omni_range = 7.0
	lamp.position = Vector3(tb.x, y + 2.1, tb.z)
	A.cur.add_child(lamp)
	var shade := MeshInstance3D.new()
	var cmesh := CylinderMesh.new()
	cmesh.top_radius = 0.08; cmesh.bottom_radius = 0.22; cmesh.height = 0.2
	shade.mesh = cmesh
	var shm := StandardMaterial3D.new()
	shm.albedo_color = Color(0.95, 0.85, 0.6)
	shm.emission_enabled = true
	shm.emission = Color(1.0, 0.8, 0.5) * 0.6
	shade.material_override = shm
	shade.position = lamp.position + Vector3(0, 0.15, 0)
	A.cur.add_child(shade)
	# the trophy wall: a pine-panelled board along the north wall, filled at run time
	wall = Node3D.new()
	wall.position = Vector3(C.x, y, z0 + t + 0.02)
	A.cur.add_child(wall)
	A.P.box(C.x - 3.6, y + 0.95, z0 + t, C.x + 3.6, y + 0.99, z0 + t + 0.25, City.col(0x7a5434))   # the shelf
	# the jetty out into the lake, with a rowing boat
	var l: Dictionary = S.lake_at(C.x, C.y + 40.0)
	if not l.is_empty():
		# the cabin sits up on the rise; a path of flat stones goes down the slope to where the
		# ground meets the water, and the jetty runs out from there
		var jy: float = l.level + 0.45
		var px := C.x + 2.5
		var pz := z1 + 2.6
		while S.terrain(px, pz) > jy + 0.1 and pz < z1 + 60.0: pz += 0.5
		path_z = Vector2(z1 + 2.4, pz)
		var stone := City.col(0x8a8680)
		var zz := z1 + 2.8
		var k := 0
		while zz < pz - 0.4:
			var gy: float = S.terrain(px, zz)
			var wob := 0.18 * sin(k * 2.3)
			A.P.box(px - 0.55 + wob, gy - 0.25, zz - 0.35, px + 0.55 + wob, gy + 0.07, zz + 0.35, stone.lerp(City.col(0x6e6a64), 0.5 + 0.5 * sin(k * 1.7)))
			zz += 0.95
			k += 1
		var jl := 4.0
		while S.lake_at(px, pz + jl).is_empty() and jl < 40.0: jl += 1.0
		jl += 9.0
		A.P.box(px - 0.8, jy - 0.12, pz, px + 0.8, jy, pz + jl, City.col(0x8a6a44))
		for kk in int(jl / 2.5) + 1:
			for sx in [-0.75, 0.75]:
				A.P.box(px + sx - 0.06, l.level - 1.5, pz + kk * 2.5 - 0.06, px + sx + 0.06, jy, pz + kk * 2.5 + 0.06, City.col(0x5a4a34))
		# a bench at the end, for watching the float
		A.P.box(px - 0.7, jy, pz + jl - 1.2, px + 0.7, jy + 0.45, pz + jl - 0.8, City.col(0x7a5a3a))
		S.decks.append([px - 0.8, pz, px + 0.8, pz + jl, jy])
		var hull := Boat.hull_mesh(3.6, 1.3, 0.55, City.hexc(0x3a6a8a), City.hexc(0x2a4a6a), City.hexc(0x8a6a4a))
		var bm := MeshInstance3D.new()
		bm.mesh = hull
		bm.position = Vector3(px + 2.0, l.level + 0.05, pz + jl - 3.5)
		bm.rotation.y = 0.08
		A.cur.add_child(bm)
	# the sign by the path: for sale (main hides it once it's yours)
	sign_p = Vector3(C.x + 6.5, S.terrain(C.x + 6.5, z1 + 3.0), z1 + 3.0)
	A._end()
	S.places.append(["Stugan vid Åsnen", C.x, C.y, 25.0, "Åsnen"])

## A wall from a to b (y at a.y), thickness t, height h, boards outside, pine inside, with openings
## [[along 0..1, width, sill, height]] (sill 0: a door).
static func _wall(A, col: CityCollision, a: Vector3, b: Vector3, t: float, h: float, outc: Color, inc: Color, holes: Array) -> void:
	var L := a.distance_to(b)
	var d := (b - a) / L
	var n := Vector3(d.z, 0, -d.x)          # outward for a clockwise run
	var cuts := [0.0]
	for o in holes:
		cuts.append(o[0] * L - o[1] * 0.5)
		cuts.append(o[0] * L + o[1] * 0.5)
	cuts.append(L)
	# solid pieces between the openings
	for k in range(0, cuts.size(), 2):
		_slab(A, col, a + d * cuts[k], a + d * cuts[k + 1], n, t, 0.0, h, outc, inc)
	# under and over each opening
	for o in holes:
		var s0: float = o[0] * L - o[1] * 0.5
		var s1: float = o[0] * L + o[1] * 0.5
		if o[2] > 0.0: _slab(A, col, a + d * s0, a + d * s1, n, t, 0.0, o[2], outc, inc)
		_slab(A, col, a + d * s0, a + d * s1, n, t, o[2] + o[3], h, outc, inc)
		if o[2] > 0.0:
			# a window: glass and a white frame
			var p0 := a + d * s0 + Vector3(0, o[2], 0)
			var p1 := a + d * s1 + Vector3(0, o[2] + o[3], 0)
			A.WIN.face([p0 + n * 0.01, Vector3(p1.x, p0.y, p1.z) + n * 0.01, p1 + n * 0.01, Vector3(p0.x, p1.y, p0.z) + n * 0.01], n, Color(0.55, 0.62, 0.66, 1.0))
			A.WIN.face([Vector3(p0.x, p1.y, p0.z) - n * (t + 0.01), p1 - n * (t + 0.01), Vector3(p1.x, p0.y, p1.z) - n * (t + 0.01), p0 - n * (t + 0.01)], -n, Color(0.55, 0.62, 0.66, 0.0))
			A.P.box(minf(p0.x, p1.x) - 0.06 + n.x * 0.02, p0.y - 0.08, minf(p0.z, p1.z) - 0.06 + n.z * 0.02, maxf(p0.x, p1.x) + 0.06 + n.x * 0.04, p0.y, maxf(p0.z, p1.z) + 0.06 + n.z * 0.04, City.col(0xf2eee4))

static func _slab(A, col: CityCollision, a: Vector3, b: Vector3, n: Vector3, t: float, y0: float, y1: float, outc: Color, inc: Color) -> void:
	if a.distance_to(b) < 0.01: return
	var o := n * t * 0.5
	A.WALL.face([a + o + Vector3(0, y0, 0), b + o + Vector3(0, y0, 0), b + o + Vector3(0, y1, 0), a + o + Vector3(0, y1, 0)], n, outc)
	A.P.face([b - o + Vector3(0, y0, 0), a - o + Vector3(0, y0, 0), a - o + Vector3(0, y1, 0), b - o + Vector3(0, y1, 0)], -n, inc)
	if y0 < 0.5:
		col.add_box(minf(a.x, b.x) - t * 0.5, minf(a.z, b.z) - t * 0.5, maxf(a.x, b.x) + t * 0.5, maxf(a.z, b.z) + t * 0.5, a.y - 1.0, a.y + y1)

## Fill the trophy wall from what you've taken and done.
static func refresh(inv: Inventory) -> void:
	if wall == null: return
	for c in wall.get_children(): c.queue_free()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.2, 0.12)
	var bone := StandardMaterial3D.new()
	bone.vertex_color_use_as_albedo = true
	var empty := true
	var skull := StandardMaterial3D.new()
	skull.albedo_color = Color(0.86, 0.8, 0.68)
	# the moose: its antlers on a shield in the middle, high, tipped forward so the palms face
	# the room
	var mt := inv.best_trophy("moose")
	if not mt.is_empty():
		empty = false
		var mp := Vector3(0, 2.02, 0)
		_shield(wall, mp, Vector2(0.34, 0.24), wood)
		_box(wall, Vector3(0.24, 0.16, 0.12), mp + Vector3(0, -0.02, 0.1), skull)
		var a := MeshInstance3D.new()
		a.mesh = Wildlife.antler_mesh("moose", int(mt.score))
		a.material_override = bone
		a.transform = Transform3D(Basis(Vector3.RIGHT, 1.15).scaled(Vector3.ONE * 0.95), mp + Vector3(0, 0.02, 0.12)) * Transform3D(Basis(), -Vector3(0, 2.1, 1.3))
		wall.add_child(a)
		_tag(wall, mp + Vector3(0, -0.34, 0.06), "Älg · %s · %s" % [mt.label, mt.get("where", "")])
	var rt := inv.best_trophy("roe")
	if not rt.is_empty():
		empty = false
		var rp := Vector3(-2.4, 1.85, 0)
		_shield(wall, rp, Vector2(0.2, 0.26), wood)
		_box(wall, Vector3(0.1, 0.08, 0.08), rp + Vector3(0, 0.02, 0.07), skull)
		var a2 := MeshInstance3D.new()
		a2.mesh = Wildlife.antler_mesh("roe", int(rt.score))
		a2.material_override = bone
		a2.transform = Transform3D(Basis(Vector3.RIGHT, 0.35).scaled(Vector3.ONE * 1.5), rp + Vector3(0, 0.05, 0.08)) * Transform3D(Basis(), -Vector3(0, 1.08, 0.58))
		wall.add_child(a2)
		_tag(wall, rp + Vector3(0, -0.36, 0.06), "Rådjur · %s · %s" % [rt.label, rt.get("where", "")])
	var bt := inv.best_trophy("boar")
	if not bt.is_empty():
		empty = false
		_shield(wall, Vector3(2.4, 1.85, 0), Vector2(0.28, 0.3), wood)
		# the head: a bristly wedge with its tusks
		var head := Node3D.new()
		head.position = Vector3(2.4, 1.85, 0.08)
		wall.add_child(head)
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.18, 0.15, 0.13)
		_box(head, Vector3(0.36, 0.34, 0.3), Vector3(0, 0, 0.12), hm)
		_box(head, Vector3(0.18, 0.18, 0.3), Vector3(0, -0.06, 0.38), hm)
		var snout := StandardMaterial3D.new()
		snout.albedo_color = Color(0.42, 0.32, 0.3)
		_box(head, Vector3(0.16, 0.13, 0.02), Vector3(0, -0.07, 0.535), snout)
		for ex in [-1.0, 1.0]:
			_box(head, Vector3(0.08, 0.12, 0.04), Vector3(ex * 0.16, 0.2, 0.06), hm, Vector3(0, 0, ex * -0.4))
		var tm := StandardMaterial3D.new()
		tm.albedo_color = Color(0.95, 0.92, 0.82)
		var tl: float = float(bt.score) / 100.0
		for sx in [-1.0, 1.0]:
			_box(head, Vector3(0.025, tl * 0.6, 0.025), Vector3(sx * 0.1, 0.0, 0.48), tm, Vector3(0.6, 0, sx * 0.4))
		_tag(wall, Vector3(2.4, 1.49, 0.06), "Vildsvin · %s · %s" % [bt.label, bt.get("where", "")])
	# the heaviest fish on its board
	var hf := inv.heaviest_fish()
	if not hf.is_empty() and Fishing.FISH.has("lake"):
		empty = false
		var spec := {}
		for kind in Fishing.FISH:
			for e in Fishing.FISH[kind]:
				if e[0] == hf.sp: spec = {"sp": e[0], "kg": float(hf.kg), "back": e[5], "belly": e[6], "bars": e[7]}
		if not spec.is_empty():
			_box(wall, Vector3(1.4, 0.34, 0.04), Vector3(0, 1.42, 0.02), wood)
			var fm := MeshInstance3D.new()
			fm.mesh = Fishing.fish_mesh(spec)
			var fmat := StandardMaterial3D.new()
			fmat.vertex_color_use_as_albedo = true
			fmat.roughness = 0.3
			fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			fm.material_override = fmat
			var L: float = 0.18 + 0.32 * pow(float(hf.kg), 1.0 / 3.0)
			fm.scale = Vector3.ONE * minf(1.0, 1.25 / L)
			fm.position = Vector3(0, 1.42, 0.1)
			wall.add_child(fm)
			_tag(wall, Vector3(0, 1.2, 0.06), "%s · %.2f kg · %s" % [hf.name, hf.kg, hf.get("where", "")])
	# the shelf: souvenirs, either side of the fish
	var spots := [-3.25, -2.4, -1.5, 1.5, 2.4, 3.25]
	var si := 0
	var sx: float = spots[0]
	if inv.marks.has("moon"):
		var rock := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09; sm.height = 0.14; sm.radial_segments = 7; sm.rings = 4
		rock.mesh = sm
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.5, 0.5, 0.5)
		rmat.roughness = 1.0
		rock.material_override = rmat
		rock.position = Vector3(sx, 1.06, 0.12)
		wall.add_child(rock)
		_tag(wall, Vector3(sx, 0.9, 0.24), "Månsten · Månbas Ett")
		si += 1
		sx = spots[mini(si, spots.size() - 1)]
	if inv.marks.has("lap"):
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color(0.95, 0.75, 0.25)
		gold.metallic = 1.0
		gold.roughness = 0.25
		_box(wall, Vector3(0.1, 0.04, 0.1), Vector3(sx, 1.01, 0.12), gold)
		var cup := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.08; cm.bottom_radius = 0.03; cm.height = 0.18
		cup.mesh = cm
		cup.material_override = gold
		cup.position = Vector3(sx, 1.13, 0.12)
		wall.add_child(cup)
		_tag(wall, Vector3(sx, 0.9, 0.24), "Skåneringen · %s" % str(inv.marks.lap))
		si += 1
		sx = spots[mini(si, spots.size() - 1)]
	if inv.marks.has("plate500"):
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.92, 0.92, 0.9)
		_box(wall, Vector3(0.22, 0.22, 0.015), Vector3(sx, 1.13, 0.05), steel, Vector3(-0.1, 0, 0))
		for k in 3:
			var dent := MeshInstance3D.new()
			var dm := SphereMesh.new()
			dm.radius = 0.012; dm.height = 0.012
			dent.mesh = dm
			var dmat := StandardMaterial3D.new()
			dmat.albedo_color = Color(0.3, 0.3, 0.32)
			dent.material_override = dmat
			dent.position = Vector3(sx - 0.05 + k * 0.045, 1.13 + (k % 2) * 0.04 - 0.02, 0.065)
			wall.add_child(dent)
		_tag(wall, Vector3(sx, 0.9, 0.24), "500 m-plåten")
		si += 1
		sx = spots[mini(si, spots.size() - 1)]
	if inv.delivered.size() > 0:
		# a framed photo: night sky, a dark hangar, a glowing disc over it, blurred
		_box(wall, Vector3(0.42, 0.32, 0.03), Vector3(sx, 1.18, 0.03), wood, Vector3(-0.08, 0, 0))
		var ph := StandardMaterial3D.new()
		ph.albedo_color = Color(0.05, 0.07, 0.12)
		_box(wall, Vector3(0.36, 0.26, 0.01), Vector3(sx, 1.18, 0.05), ph, Vector3(-0.08, 0, 0))
		var gl := StandardMaterial3D.new()
		gl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gl.albedo_color = Color(0.55, 1.0, 0.85)
		_box(wall, Vector3(0.12, 0.025, 0.005), Vector3(sx + 0.04, 1.24, 0.058), gl, Vector3(-0.08, 0, 0.15))
		_box(wall, Vector3(0.22, 0.06, 0.005), Vector3(sx - 0.03, 1.1, 0.058), ph.duplicate(), Vector3(-0.08, 0, 0))
		_tag(wall, Vector3(sx, 0.9, 0.24), "?")
		si += 1
		sx = spots[mini(si, spots.size() - 1)]
	if inv.marks.has("radio_sonde"):
		# the RS41 from the bog, its little wire aerial still on
		var poly := StandardMaterial3D.new()
		poly.albedo_color = Color(0.95, 0.95, 0.92)
		_box(wall, Vector3(0.09, 0.2, 0.06), Vector3(sx, 1.09, 0.12), poly, Vector3(0, 0.3, 0))
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.7, 0.7, 0.7)
		wm.metallic = 0.8
		_box(wall, Vector3(0.004, 0.004, 0.22), Vector3(sx + 0.05, 1.0, 0.2), wm)
		_tag(wall, Vector3(sx, 0.9, 0.24), "RS41 · 403,500")
		si += 1
		sx = spots[mini(si, spots.size() - 1)]
	if inv.marks.has("radio_moon"):
		# the sliver of the ring, under a glass dome
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.55, 0.85, 0.95, 0.7)
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.emission_enabled = true
		gm.emission = Color(0.3, 0.8, 1.0)
		gm.emission_energy_multiplier = 0.35
		gm.metallic = 0.6
		gm.roughness = 0.05
		_box(wall, Vector3(0.03, 0.14, 0.02), Vector3(sx, 1.08, 0.12), gm, Vector3(0, 0.4, 0.35))
		var dome := MeshInstance3D.new()
		var dsm := SphereMesh.new()
		dsm.radius = 0.1; dsm.height = 0.2
		dome.mesh = dsm
		var dmm := StandardMaterial3D.new()
		dmm.albedo_color = Color(1, 1, 1, 0.12)
		dmm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmm.roughness = 0.0
		dome.material_override = dmm
		dome.position = Vector3(sx, 1.1, 0.12)
		wall.add_child(dome)
		_tag(wall, Vector3(sx, 0.9, 0.24), "2287,5")
		si += 1
		sx = spots[mini(si, spots.size() - 1)]
	if empty:
		_tag(wall, Vector3(0, 1.6, 0.06), "Plenty of room for trophies here.")

static func _shield(parent: Node3D, p: Vector3, half: Vector2, m: Material) -> void:
	_box(parent, Vector3(half.x * 2.0, half.y * 2.0, 0.05), p + Vector3(0, 0, 0.025), m)

static func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func _tag(parent: Node3D, p: Vector3, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 44
	l.pixel_size = 0.0017
	l.modulate = Color(0.95, 0.9, 0.75)
	l.outline_size = 6
	l.outline_modulate = Color(0.15, 0.1, 0.06)
	l.position = p
	parent.add_child(l)

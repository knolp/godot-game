class_name AreaFemtioEtt
## Area FemtioEtt: a secret base hidden up in the fells of the far north, as far from any road as
## the land allows, with no track to it and nothing on the map. A fence with warning signs in
## Swedish and Finnish round a compound: a guard hut at a locked gate, a radar dome on a lattice
## tower, two dishes, a mast with a red light, floodlights, a barracks; and the hangar, a
## half-buried concrete arch with its doors open a crack, lit inside, where the alien craft sits
## on a striped containment pad among crates and a scaffold. (NorthLand calls build() before the
## forest is planted, so the trees keep off it.)

## Find the remotest flat spot in the fells and press the ground there dead level (NorthLand calls
## this in build(), before the terrain mesh is made, so the compound sits on true flat ground).
## Returns {c, f, score}, or {} if nowhere fits.
static func pick(N) -> Dictionary:
	var best := Vector2.INF
	var best_score := -1.0
	for rise: float in [2.5, 4.0, 6.0]:
		var z := -2560.0
		while z < -1700.0:
			var x := -860.0
			while x < 1380.0:
				var q := Vector2(x, z)
				if N._free_at(q, 60.0, rise):
					var score := _road_distance(N, q)
					if score > best_score:
						best_score = score
						best = q
				x += 60.0
			z += 60.0
		if best != Vector2.INF: break
	if best == Vector2.INF:
		print("  area femtioett: nowhere quiet enough")
		return {}
	# the hangar's doors face downhill
	var gx: float = N.terrain(best.x + 10.0, best.y) - N.terrain(best.x - 10.0, best.y)
	var gz: float = N.terrain(best.x, best.y + 10.0) - N.terrain(best.x, best.y - 10.0)
	var f := -Vector2(gx, gz).normalized() if Vector2(gx, gz).length() > 0.1 else Vector2(0, 1)
	# level it: flat out to 66 m, easing back into the fell over 40 m more
	var h0: float = N.terrain(best.x, best.y)
	var H: PackedFloat32Array = N.H
	for j in N.NZC + 1:
		var zz: float = N.TZ0 + j * N.CS
		if absf(zz - best.y) > 110.0: continue
		for i in N.NXC + 1:
			var xx: float = N.TX0 + i * N.CS
			var d := Vector2(xx, zz).distance_to(best)
			if d > 106.0: continue
			var n: int = j * (N.NXC + 1) + i
			H[n] = lerpf(h0, H[n], smoothstep(66.0, 106.0, d))
	N.H = H
	N._stamp(best.x, best.y, 78.0, N.M_CLEAR)
	return {"c": best, "f": f, "score": best_score}

## Build the base on the spot pick() levelled. Returns the craft's spawn (on the pad in the
## hangar, facing the doors), or an identity transform if there was no spot.
static func build(N, site: Dictionary) -> Transform3D:
	if site.is_empty(): return Transform3D()
	var spawn := _base(N, site.c, site.f)
	print("  area femtioett at (%d, %d), %d m from the nearest road" % [site.c.x, site.c.y, site.score])
	return spawn

static func _road_distance(N, q: Vector2) -> float:
	for r in range(25, 700, 25):
		for k in 16:
			var o := q + Vector2.from_angle(TAU * k / 16.0) * r
			if not N.contains(o.x, o.y): continue
			if N.mask_at(o.x, o.y) & N.M_ROAD: return float(r)
	return 700.0

static func _base(N, c: Vector2, f2: Vector2) -> Transform3D:
	var P: GeoBuilder = N.P
	var G: GeoBuilder = N.WIN
	var col: CityCollision = N.col
	var y: float = N.terrain(c.x, c.y)
	var f := Vector3(f2.x, 0, f2.y)
	var s := Vector3(-f.z, 0, f.x)
	var C := Vector3(c.x, y, c.y)
	var v3 := func(a: float, b: float) -> Vector3:
		var q := C + s * a + f * b
		q.y = N.terrain(q.x, q.z)
		return q
	var concrete := City.col(0x8e8e88)
	var dark := City.col(0x3a3c3e)
	# --- the compound's apron: a pale concrete slab with a worn grid of joints
	for i in range(-5, 6):
		for j in range(-4, 5):
			var q: Vector3 = v3.call(i * 9.0, j * 9.0 - 6.0)
			var a := q + s * 4.45 + f * 4.45 + Vector3(0, 0.06, 0)
			var b := q - s * 4.45 + f * 4.45 + Vector3(0, 0.06, 0)
			var cc := q - s * 4.45 - f * 4.45 + Vector3(0, 0.06, 0)
			var d := q + s * 4.45 - f * 4.45 + Vector3(0, 0.06, 0)
			P.face([a, b, cc, d], Vector3.UP, concrete.darkened(0.04 * ((i + j) & 1)))
	# --- the hangar: a half-buried concrete arch, 34 m span, 46 m deep, doors facing f, on a
	# level concrete floor raised over the highest ground under it (skirted down to the lowest), a
	# ramp down from the doors
	var R := 17.0
	var L := 46.0
	var hmax := -1e9
	var hmin := 1e9
	for i in range(-9, 10):
		for j in range(-12, 13):
			var q := C + s * i * 2.0 + f * (j * 2.0 - 1.0)
			var h: float = N.terrain(q.x, q.z)
			hmax = maxf(hmax, h)
			hmin = minf(hmin, h)
	var hy := hmax + 0.15
	var back := Vector3(C.x, hy, C.z) - f * 24.0
	var front := back + f * L
	var fl := City.col(0x9a9a94)
	P.face([back - s * R, back + s * R, front + s * R, front - s * R], Vector3.UP, City.finish(fl, "render"))
	for e: float in [-1.0, 1.0]:
		P.face([back + s * e * R, front + s * e * R, front + s * e * R - Vector3(0, hy - hmin + 1.0, 0), back + s * e * R - Vector3(0, hy - hmin + 1.0, 0)], s * e, City.col(0x7a7c78))
	P.face([front - s * R, front + s * R, front + s * R - Vector3(0, hy - hmin + 1.0, 0), front - s * R - Vector3(0, hy - hmin + 1.0, 0)], f, City.col(0x7a7c78))
	for i in range(-8, 9):
		for j in range(0, 23):
			var q := back + s * i * 2.0 + f * (j * 2.0 + 1.0)
			col.add_box(q.x - 1.2, q.z - 1.2, q.x + 1.2, q.z + 1.2, hmin - 2.0, hy)
	# the ramp down from the doorway to the apron
	var rl := 14.0
	var rf := front + f * rl
	var ry: float = N.terrain(rf.x, rf.z)
	P.face([front - s * 12.0, front + s * 12.0, rf + s * 12.0 + Vector3(0, ry - hy + 0.05, 0), rf - s * 12.0 + Vector3(0, ry - hy + 0.05, 0)], Vector3.UP, City.finish(fl.darkened(0.05), "render"))
	for k in 14:
		var t := (k + 0.5) / 14.0
		var q := front + f * rl * t
		var yy := lerpf(hy, ry + 0.05, t)
		for i in range(-5, 6):
			var qq := q + s * i * 2.2
			col.add_box(qq.x - 1.2, qq.z - 1.2, qq.x + 1.2, qq.z + 1.2, hmin - 2.0, yy)
	var n := 18
	for k in n:
		var a0 := PI * k / n
		var a1 := PI * (k + 1) / n
		var p0 := Vector3(0, sin(a0) * R * 0.75, 0) + s * cos(a0) * R
		var p1 := Vector3(0, sin(a1) * R * 0.75, 0) + s * cos(a1) * R
		var out := (p0 + p1).normalized()
		var col_k := City.finish(City.col(0x7a7c78).darkened(0.03 * (k % 3)), "render")
		P.face([back + p0, back + p1, front + p1, front + p0], out, col_k)
		P.face([back + p1, back + p0, front + p0, front + p1], -out, City.col(0x4a4c4e))
		# earth heaped over the shoulders: it's half buried
		if k < 4 or k >= n - 4:
			P.face([back + p0 * 1.08 - Vector3(0, 0.5, 0), back + p1 * 1.08 - Vector3(0, 0.5, 0), front + p1 * 1.08 - Vector3(0, 0.5, 0) - f * 3.0, front + p0 * 1.08 - Vector3(0, 0.5, 0) - f * 3.0], out, City.col(0xdfe6ea))
	# the back wall (down to the low ground too), and the front with its two great sliding doors
	# pulled most of the way open
	P.face([back - s * R - Vector3(0, hy - hmin + 1.0, 0), back + s * R - Vector3(0, hy - hmin + 1.0, 0), back + s * R, back - s * R], -f, City.col(0x6a6c68))
	var arch_pts := []
	for k in n + 1:
		var a := PI * k / n
		arch_pts.append(Vector3(0, sin(a) * R * 0.75, 0) + s * cos(a) * R)
	for k in n:
		# a fan of triangles from the floor centre
		P.face([back, back + arch_pts[k], back + arch_pts[k + 1]], f, City.col(0x6a6c68))
	for e: float in [-1.0, 1.0]:
		# each door leaf: a corrugated steel slab, slid out to the side
		var dc := front + f * 0.6 + s * e * 13.5
		for j in 8:
			var x0 := -4.5 + j * 1.125
			var c0 := dc + s * x0
			var c1 := dc + s * (x0 + 1.125)
			var hgt := 10.5
			var tone := City.col(0x5a6066).lightened(0.05 * (j % 2))
			P.face([c0, c1, c1 + Vector3(0, hgt, 0), c0 + Vector3(0, hgt, 0)], f, tone)
			P.face([c1, c0, c0 + Vector3(0, hgt, 0), c1 + Vector3(0, hgt, 0)], -f, tone.darkened(0.3))
		var wc := dc
		col.add_box(minf(wc.x - s.x * 4.5, wc.x + s.x * 4.5) - 0.4, minf(wc.z - s.z * 4.5, wc.z + s.z * 4.5) - 0.4,
			maxf(wc.x - s.x * 4.5, wc.x + s.x * 4.5) + 0.4, maxf(wc.z - s.z * 4.5, wc.z + s.z * 4.5) + 0.4, hy - 1.0, hy + 10.5)
	# a concrete lintel over the doorway, with the base's number stencilled on it
	var lin := front + Vector3(0, 10.6, 0)
	P.face([lin - s * 12.5, lin + s * 12.5, lin + s * 12.5 + Vector3(0, 1.6, 0), lin - s * 12.5 + Vector3(0, 1.6, 0)], f, City.col(0x6a6c68))
	_label(N, "51", lin + Vector3(0, 0.8, 0) + f * 0.05, f, 2.6, Color(0.92, 0.9, 0.82))
	# collision: the arch's two shoulders and its back (the roof is out of reach of anything)
	for e: float in [-1.0, 1.0]:
		var w0 := back + s * e * (R - 1.0)
		var w1 := front + s * e * (R - 1.0)
		_wall_col(col, w0, w1, 1.6, hy - 1.0, hy + 6.0)
		var u0 := back + s * e * (R - 4.0)
		var u1 := front + s * e * (R - 4.0)
		_wall_col(col, u0, u1, 1.6, hy + 6.0, hy + 11.0)
	_wall_col(col, back - s * R, back + s * R, 1.2, hy - 1.0, hy + 13.0)
	col.add_box(minf(back.x, front.x) - 8.0, minf(back.z, front.z) - 8.0, maxf(back.x, front.x) + 8.0, maxf(back.z, front.z) + 8.0, hy + 12.0, hy + 14.0)
	# inside: the floor, the containment pad (yellow and black chevrons round a pale disc),
	# lights in the vault, crates, a scaffold, a workbench
	var pad := back + f * 22.0
	for k in 32:
		var a0 := TAU * k / 32
		var a1 := TAU * (k + 1) / 32
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		P.face([pad + o0 * 10.5 + Vector3(0, 0.1, 0), pad + o1 * 10.5 + Vector3(0, 0.1, 0), pad + o1 * 12.0 + Vector3(0, 0.1, 0), pad + o0 * 12.0 + Vector3(0, 0.1, 0)], Vector3.UP,
			City.col(0xe8c020) if k % 2 else City.col(0x1a1a1a))
		P.face([pad + Vector3(0, 0.09, 0), pad + o0 * 10.5 + Vector3(0, 0.09, 0), pad + o1 * 10.5 + Vector3(0, 0.09, 0)], Vector3.UP, City.col(0xb8bcc0))
	for k in 6:
		var lp := back + f * (5.0 + k * 7.5) + Vector3(0, R * 0.75 - 0.6, 0)
		G.box(lp.x - s.x * 3.0 - 0.3, lp.y, lp.z - s.z * 3.0 - 0.3, lp.x + s.x * 3.0 + 0.3, lp.y + 0.15, lp.z + s.z * 3.0 + 0.3, Color(City.col(0xf0f4ff), 1.0))
	for k in 2:
		var ol := OmniLight3D.new()
		ol.light_color = Color(0.85, 0.9, 1.0)
		ol.omni_range = 24.0
		ol.light_energy = 2.2
		ol.position = back + f * (14.0 + k * 16.0) + Vector3(0, 9.0, 0)
		N.root.add_child(ol)
	for k in 9:
		var hs := absi(hash(Vector2i(k, 51)))
		var e := 1.0 if k % 2 else -1.0
		var q := back + f * (4.0 + (k / 2) * 9.0) + s * e * (13.0 - float(hs % 3))
		var sz := 0.8 + float(hs % 5) * 0.2
		var crate := City.col([0x5a6a44, 0x6a5a3a, 0x4a5a5a][hs % 3])
		P.box(q.x - sz, q.y, q.z - sz, q.x + sz, q.y + sz * 1.6, q.z + sz, crate)
		col.add_circle(q.x, q.z, sz * 1.3, q.y, q.y + sz * 1.6)
	var sc := back + f * 8.0 - s * 7.0
	for i in 3:
		for j in 3:
			var p0 := sc + s * i * 2.0 + Vector3(0, j * 2.2, 0)
			Props.bar(P, p0, p0 + Vector3(0, 2.2, 0), 0.04, City.col(0x8a8e92))
			Props.bar(P, p0, p0 + s * 2.0, 0.04, City.col(0x8a8e92))
			Props.bar(P, p0 + f * 2.0, p0 + f * 2.0 + Vector3(0, 2.2, 0), 0.04, City.col(0x8a8e92))
	col.add_box(minf(sc.x, sc.x + s.x * 6 + f.x * 2) - 0.3, minf(sc.z, sc.z + s.z * 6 + f.z * 2) - 0.3, maxf(sc.x, sc.x + s.x * 6 + f.x * 2) + 0.3, maxf(sc.z, sc.z + s.z * 6 + f.z * 2) + 0.3, hy, hy + 6.6)
	# --- outside: the radar dome on its tower, the dishes, the mast with its red light
	var rd: Vector3 = v3.call(-34.0, -22.0)
	for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		Props.bar(P, rd + s * e.x * 2.2 + f * e.y * 2.2, rd + s * e.x * 1.2 + f * e.y * 1.2 + Vector3(0, 9.0, 0), 0.12, City.col(0x9a9ea2))
	for k in 4:
		var hy2 := rd.y + 2.0 + k * 2.2
		P.box(rd.x - 2.0, hy2, rd.z - 2.0, rd.x + 2.0, hy2 + 0.12, rd.z + 2.0, City.col(0x9a9ea2))
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 4.2; sm.height = 7.6; sm.radial_segments = 24; sm.rings = 12
	dome.mesh = sm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.93, 0.94, 0.95)
	dm.roughness = 0.6
	dome.material_override = dm
	dome.position = rd + Vector3(0, 12.2, 0)
	N.root.add_child(dome)
	col.add_circle(rd.x, rd.z, 3.0, rd.y, rd.y + 16.0)
	for k in 2:
		var dp: Vector3 = v3.call(-20.0 + k * 9.0, -30.0)
		_dish(N, P, dp, f.rotated(Vector3.UP, 0.6 - k * 1.1), 3.2 + k)
		col.add_circle(dp.x, dp.z, 1.2, dp.y, dp.y + 4.0)
	var mp: Vector3 = v3.call(36.0, -26.0)
	Props.bar(P, mp, mp + Vector3(0, 28.0, 0), 0.25, City.col(0xc8c8c4))
	for k in 6:
		Props.bar(P, mp + Vector3(0, 4.0 + k * 4.0, 0) - s * 1.2, mp + Vector3(0, 4.0 + k * 4.0, 0) + s * 1.2, 0.05, City.col(0xc8c8c4))
	G.box(mp.x - 0.25, mp.y + 28.0, mp.z - 0.25, mp.x + 0.25, mp.y + 28.5, mp.z + 0.25, Color(City.col(0xff2010), 0.5))
	col.add_circle(mp.x, mp.z, 0.6, mp.y, mp.y + 28.0)
	# --- the barracks: a long low hut with a row of lit windows
	var bk: Vector3 = v3.call(32.0, 6.0)
	var bh := 3.2
	P.box(bk.x - 4.5, bk.y - 0.5, bk.z - 9.0, bk.x + 4.5, bk.y + bh, bk.z + 9.0, City.finish(City.col(0x6a7064), "boards"))
	P.box(bk.x - 4.8, bk.y + bh, bk.z - 9.3, bk.x + 4.8, bk.y + bh + 0.35, bk.z + 9.3, City.col(0xdfe6ea))
	for k in 6:
		var wz := bk.z - 7.5 + k * 3.0
		G.box(bk.x - 4.53, bk.y + 1.2, wz - 0.5, bk.x - 4.5, bk.y + 2.2, wz + 0.5, Color(City.col(0x2a3440), 1.0))
		G.box(bk.x + 4.5, bk.y + 1.2, wz - 0.5, bk.x + 4.53, bk.y + 2.2, wz + 0.5, Color(City.col(0x2a3440), 1.0))
	col.add_box(bk.x - 4.6, bk.z - 9.1, bk.x + 4.6, bk.z + 9.1, bk.y - 1.0, bk.y + bh + 0.4)
	# --- floodlight masts at the corners
	for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var fp: Vector3 = v3.call(e.x * 44.0, e.y * 34.0 - 6.0)
		Props.bar(P, fp, fp + Vector3(0, 12.0, 0), 0.15, City.col(0x8a8e92))
		G.box(fp.x - 0.6, fp.y + 12.0, fp.z - 0.6, fp.x + 0.6, fp.y + 12.5, fp.z + 0.6, Color(City.col(0xfff4e0), 1.0))
		Props._pool(fp - Vector3(e.x, 0, e.y) * 6.0, 14.0)
		col.add_circle(fp.x, fp.z, 0.4, fp.y, fp.y + 12.0)
	# --- the fence: posts, wire, barbed strands on outward arms; a locked gate and a guard hut
	var hx := 52.0
	var hz := 42.0
	var corners := [Vector2(-hx, -hz - 6.0), Vector2(hx, -hz - 6.0), Vector2(hx, hz - 6.0), Vector2(-hx, hz - 6.0)]
	var gate_at := Vector2(0, hz - 6.0)
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		var L2 := a.distance_to(b)
		var nseg := int(L2 / 3.0)
		var outward := Vector2(-(b - a).y, (b - a).x).normalized()
		if (a + b).dot(outward) < 0: outward = -outward
		var prev: Vector3
		for i in nseg + 1:
			var u := a.lerp(b, float(i) / nseg)
			if k == 2 and absf(u.x - gate_at.x) < 3.0: continue     # (the gate)
			var p: Vector3 = v3.call(u.x, u.y)
			Props.bar(P, p - Vector3(0, 0.3, 0), p + Vector3(0, 2.6, 0), 0.05, City.col(0x8a8e92))
			var arm: Vector3 = p + Vector3(0, 2.6, 0) + (s * outward.x + f * outward.y) * 0.45 + Vector3(0, 0.35, 0)
			Props.bar(P, p + Vector3(0, 2.6, 0), arm, 0.03, City.col(0x8a8e92))
			if i > 0 and prev != Vector3.ZERO:
				for h: float in [0.4, 1.0, 1.6, 2.2]:
					Props.bar(P, prev + Vector3(0, h, 0), p + Vector3(0, h, 0), 0.008, City.col(0x9a9ea2))
				# the mesh itself: a dark see-through grey panel (a lattice, from afar)
				for g in 4:
					var t0 := float(g) / 4.0
					var t1 := float(g + 1) / 4.0
					Props.bar(P, prev.lerp(p, t0) + Vector3(0, 0.1, 0), prev.lerp(p, t1) + Vector3(0, 2.5, 0), 0.006, City.col(0x7a7e82))
					Props.bar(P, prev.lerp(p, t1) + Vector3(0, 0.1, 0), prev.lerp(p, t0) + Vector3(0, 2.5, 0), 0.006, City.col(0x7a7e82))
				col.add_box(minf(prev.x, p.x) - 0.2, minf(prev.z, p.z) - 0.2, maxf(prev.x, p.x) + 0.2, maxf(prev.z, p.z) + 0.2, p.y - 1.0, p.y + 2.8)
			prev = p
			if i % 10 == 5:
				# a warning sign on the wire every 30 m
				var sp := p + Vector3(0, 1.4, 0) + (s * outward.x + f * outward.y) * 0.08
				var sf := (s * outward.x + f * outward.y)
				_sign(N, sp, sf, ["FÖRBJUDET OMRÅDE", "KIELLETTY ALUE"][i % 2], ["Obehöriga äga ej tillträde", "Pääsy kielletty"][i % 2])
	# the gate: two leaves chained shut, the guard hut beside it, and the big sign
	var gp: Vector3 = v3.call(gate_at.x, gate_at.y)
	for e: float in [-1.0, 1.0]:
		var g0 := gp + s * e * 0.1
		var g1 := gp + s * e * 3.0
		Props.bar(P, g1, g1 + Vector3(0, 2.6, 0), 0.08, City.col(0x5a5e62))
		for h: float in [0.3, 1.3, 2.3]:
			Props.bar(P, g0 + Vector3(0, h, 0), g1 + Vector3(0, h, 0), 0.04, City.col(0x5a5e62))
		Props.bar(P, g0 + Vector3(0, 0.3, 0), g1 + Vector3(0, 2.3, 0), 0.03, City.col(0x5a5e62))
	col.add_circle(gp.x, gp.z, 3.0, gp.y - 1.0, gp.y + 2.8)
	var hut: Vector3 = gp + s * 6.0 - f * 3.0
	P.box(hut.x - 1.4, hut.y - 0.3, hut.z - 1.4, hut.x + 1.4, hut.y + 2.6, hut.z + 1.4, City.col(0x5a6450))
	P.box(hut.x - 1.6, hut.y + 2.6, hut.z - 1.6, hut.x + 1.6, hut.y + 2.9, hut.z + 1.6, City.col(0xdfe6ea))
	var wq := hut + f * 1.41 + Vector3(0, 1.6, 0)
	G.box(wq.x - 0.7, wq.y - 0.4, wq.z - 0.02, wq.x + 0.7, wq.y + 0.4, wq.z + 0.02, Color(City.col(0x2a3440), 1.0))
	col.add_circle(hut.x, hut.z, 1.6, hut.y - 1.0, hut.y + 2.9)
	var big := gp + f * 4.0 - s * 5.0
	Props.bar(P, big - s * 1.4, big - s * 1.4 + Vector3(0, 3.2, 0), 0.06, City.col(0x5a5e62))
	Props.bar(P, big + s * 1.4, big + s * 1.4 + Vector3(0, 3.2, 0), 0.06, City.col(0x5a5e62))
	_sign(N, big + Vector3(0, 2.4, 0), f, "AREA FEMTIOETT", "Fotografering förbjuden · Valokuvaus kielletty", 3.0)
	# where the craft sits: on the pad, facing out through the doors
	return Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), Vector3(pad.x, hy + 0.1, pad.z))

## A wall of collision boxes along a line (the arch's shoulders, the back wall), axis-aligned pieces.
static func _wall_col(col: CityCollision, a: Vector3, b: Vector3, t: float, y0: float, y1: float) -> void:
	var n := maxi(1, int(a.distance_to(b) / 2.0))
	for k in n:
		var p := a.lerp(b, (k + 0.5) / n)
		col.add_box(p.x - t, p.z - t, p.x + t, p.z + t, y0, y1)

static func _dish(N, P: GeoBuilder, p: Vector3, aim: Vector3, r: float) -> void:
	Props.bar(P, p, p + Vector3(0, 2.4, 0), 0.15, City.col(0x9a9ea2))
	var c := p + Vector3(0, 2.4 + r * 0.5, 0)
	var dirv := (aim.normalized() + Vector3(0, 0.9, 0)).normalized()
	var u := dirv.cross(Vector3.UP).normalized()
	var v := u.cross(dirv).normalized()
	for k in 16:
		var a0 := TAU * k / 16
		var a1 := TAU * (k + 1) / 16
		var e0 := c + (u * cos(a0) + v * sin(a0)) * r
		var e1 := c + (u * cos(a1) + v * sin(a1)) * r
		var deep := c - dirv * r * 0.35
		P.face([deep, e0, e1], dirv, City.col(0xe8eaec))
		P.face([deep, e1, e0], -dirv, City.col(0xa8aaac))
	Props.bar(P, c - dirv * r * 0.3, c + dirv * r * 0.6, 0.05, City.col(0x8a8e92))

static func _sign(N, p: Vector3, out: Vector3, title: String, sub: String, w := 1.4) -> void:
	var P: GeoBuilder = N.P
	var s := Vector3(-out.z, 0, out.x)
	var h := w * 0.55
	P.face([p - s * w * 0.5 - Vector3(0, h * 0.5, 0), p + s * w * 0.5 - Vector3(0, h * 0.5, 0), p + s * w * 0.5 + Vector3(0, h * 0.5, 0), p - s * w * 0.5 + Vector3(0, h * 0.5, 0)], out, City.col(0xe8e4d8))
	P.face([p - s * w * 0.46 + Vector3(0, h * 0.28, 0), p + s * w * 0.46 + Vector3(0, h * 0.28, 0), p + s * w * 0.46 + Vector3(0, h * 0.46, 0), p - s * w * 0.46 + Vector3(0, h * 0.46, 0)], out, City.col(0xc81e14))
	_label(N, title, p + out * 0.02 + Vector3(0, h * 0.06, 0), out, w * 0.13, Color(0.75, 0.08, 0.06))
	_label(N, sub, p + out * 0.02 - Vector3(0, h * 0.24, 0), out, w * 0.06, Color(0.1, 0.1, 0.1))

static func _label(N, text: String, p: Vector3, out: Vector3, h: float, colr: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = h / 64.0
	l.modulate = colr
	l.outline_size = 0
	l.position = p
	l.rotation.y = atan2(out.x, out.z)
	l.double_sided = false
	l.visibility_range_end = 120.0
	N.root.add_child(l)

class_name SpaceCenter
## Kiruna rymdbas: a launch site out on the Lapland fells after Esrange, the real range east of
## Kiruna. A levelled patch of snowy fell with the launch pad (a raised concrete deck with a flame
## trench, a lattice service tower with its swing arms, two lightning masts, floodlights, and the
## rocket standing on it), the assembly hall it was built in, the blockhouse with its slit windows
## a safe way off, a row of white radomes and two tracking dishes, fuel tanks, the Swedish flag.
## (NorthLand calls pick() in build(), before the terrain mesh, and build() with the others.)

const R := 120.0          # the levelled patch: flat to here, easing out over 50 m more

## Find a flat, clear spot in the north-west fells, well away from Area FemtioEtt; level it.
static func pick(N, avoid: Vector2) -> Dictionary:
	var want := Vector2(-560, -2050)
	var best := Vector2.INF
	var best_d := INF
	for rise: float in [3.0, 5.0, 8.0]:
		var z := -2500.0
		while z < -1600.0:
			var x := -900.0
			while x < 200.0:
				var q := Vector2(x, z)
				if q.distance_to(avoid) > 900.0 and N._free_at(q, 90.0, rise):
					var d := q.distance_to(want)
					if d < best_d:
						best_d = d
						best = q
				x += 50.0
			z += 50.0
		if best != Vector2.INF: break
	if best == Vector2.INF:
		print("  kiruna rymdbas: no room")
		return {}
	var h0: float = N.terrain(best.x, best.y)
	var H: PackedFloat32Array = N.H
	for j in N.NZC + 1:
		var zz: float = N.TZ0 + j * N.CS
		if absf(zz - best.y) > R + 60.0: continue
		for i in N.NXC + 1:
			var xx: float = N.TX0 + i * N.CS
			var d := Vector2(xx, zz).distance_to(best)
			if d > R + 50.0: continue
			var n: int = j * (N.NXC + 1) + i
			H[n] = lerpf(h0, H[n], smoothstep(R, R + 50.0, d))
	N.H = H
	N._stamp(best.x, best.y, R + 10.0, N.M_CLEAR)
	return {"c": best, "y": h0}

## Build it. Returns where the rocket stands (on the pad, at the deck's top).
static func build(N, site: Dictionary) -> Transform3D:
	if site.is_empty(): return Transform3D()
	var P: GeoBuilder = N.P
	var G: GeoBuilder = N.WIN
	var col: CityCollision = N.col
	var c: Vector2 = site.c
	var y: float = N.terrain(c.x, c.y)
	var C := Vector3(c.x, y, c.y)
	var concrete := City.finish(City.col(0xb8b6b0), "render")
	var dark := City.col(0x2a2c2e)
	var white := City.finish(City.col(0xeeeeea), "render")
	var steel := City.col(0x8a8e92)
	var red := City.col(0xc81e14)
	# --- the pad: a raised concrete deck 32 m square, 2 m up, ramps on two sides, the flame
	# trench across it
	var pc := C + Vector3(0, 0, -45)
	var top := y + 2.0
	P.box(pc.x - 16, y - 2.0, pc.z - 16, pc.x + 16, top, pc.z + 16, concrete)
	P.box(pc.x - 3.2, top - 0.02, pc.z - 16.02, pc.x + 3.2, top + 0.01, pc.z + 16.02, dark)    # the trench, painted dark
	for sd: float in [-1.0, 1.0]:
		P.face([Vector3(pc.x - 6, top, pc.z + sd * 16), Vector3(pc.x + 6, top, pc.z + sd * 16), Vector3(pc.x + 6, y + 0.02, pc.z + sd * 28), Vector3(pc.x - 6, y + 0.02, pc.z + sd * 28)], Vector3.UP, concrete.darkened(0.05))
		for k in 12:
			var t := (k + 0.5) / 12.0
			var zz := pc.z + sd * (16.0 + 12.0 * t)
			col.add_box(pc.x - 6, minf(zz, zz + sd * 1.0), pc.x + 6, maxf(zz, zz + sd * 1.0), y - 2.0, lerpf(top, y, t))
	col.add_box(pc.x - 16, pc.z - 16, pc.x + 16, pc.z + 16, y - 2.0, top)
	# yellow-and-black edge stripes
	for k in 16:
		var x0 := pc.x - 16 + k * 2.0
		for zz: float in [pc.z - 16.01, pc.z + 16.01]:
			P.face([Vector3(x0, top - 0.5, zz), Vector3(x0 + 1, top - 0.5, zz), Vector3(x0 + 1, top, zz), Vector3(x0, top, zz)], Vector3(0, 0, signf(zz - pc.z)), City.col(0xf2c21a))
	# --- the service tower: a 4 m lattice column, 34 m tall, east of the rocket, with three
	# swing arms reaching to it, a red-and-white crown and a crane jib
	var tw := pc + Vector3(9.0, 0, 0)
	var TH := 34.0
	for sx: float in [-2.0, 2.0]:
		for sz: float in [-2.0, 2.0]:
			Props.bar(P, Vector3(tw.x + sx, top, tw.z + sz), Vector3(tw.x + sx, top + TH, tw.z + sz), 0.18, steel)
	var lv := 0.0
	while lv < TH:
		for e in [[Vector3(-2, 0, -2), Vector3(2, 0, -2)], [Vector3(2, 0, -2), Vector3(2, 0, 2)], [Vector3(2, 0, 2), Vector3(-2, 0, 2)], [Vector3(-2, 0, 2), Vector3(-2, 0, -2)]]:
			var a: Vector3 = tw + e[0] + Vector3(0, top + lv, 0)
			var b: Vector3 = tw + e[1] + Vector3(0, top + lv, 0)
			Props.bar(P, a, b, 0.08, steel)
			Props.bar(P, a, b + Vector3(0, 3.4, 0), 0.06, steel)
		lv += 3.4
	P.box(tw.x - 2.6, top + TH, tw.z - 2.6, tw.x + 2.6, top + TH + 1.6, tw.z + 2.6, red)
	P.box(tw.x - 2.6, top + TH + 1.6, tw.z - 2.6, tw.x + 2.6, top + TH + 2.6, tw.z + 2.6, white)
	Props.bar(P, Vector3(tw.x, top + TH + 2.6, tw.z), Vector3(tw.x - 10, top + TH + 3.4, tw.z), 0.2, City.col(0xf2c21a))
	for arm in [8.0, 16.0, 21.0]:
		P.box(tw.x - 7.2, top + arm, tw.z - 0.8, tw.x - 2.0, top + arm + 1.2, tw.z + 0.8, steel)
		P.box(tw.x - 7.2, top + arm + 1.2, tw.z - 0.8, tw.x - 2.0, top + arm + 1.3, tw.z + 0.8, red)
	col.add_box(tw.x - 2.2, tw.z - 2.2, tw.x + 2.2, tw.z + 2.2, top, top + TH + 3.0)
	# lightning masts
	for lm in [pc + Vector3(-22, 0, -22), pc + Vector3(22, 0, 22)]:
		Props.bar(P, Vector3(lm.x, y, lm.z), Vector3(lm.x, y + 48.0, lm.z), 0.25, steel)
		col.add_circle(lm.x, lm.z, 0.4, y - 1.0, y + 48.0)
	# floodlights on poles round the pad
	for k in 4:
		var a := PI / 4 + k * PI / 2
		var fp := pc + Vector3(cos(a), 0, sin(a)) * 30.0
		Props.bar(P, Vector3(fp.x, y, fp.z), Vector3(fp.x, y + 14.0, fp.z), 0.15, steel)
		P.box(fp.x - 0.8, y + 14.0, fp.z - 0.3, fp.x + 0.8, y + 14.8, fp.z + 0.3, dark)
		Props._pool(fp + Vector3(-cos(a), 0, -sin(a)) * 8.0, 16.0)
		col.add_circle(fp.x, fp.z, 0.25, y - 1.0, y + 14.0)
	# --- the assembly hall: a tall white box with a full-height door facing the pad
	var ah := C + Vector3(-62, 0, -18)
	N.WALL.box(ah.x - 14, y - 1, ah.z - 12, ah.x + 14, y + 26, ah.z + 12, white)
	P.box(ah.x - 14.5, y + 26, ah.z - 12.5, ah.x + 14.5, y + 26.6, ah.z + 12.5, City.col(0x5a5e62))
	P.box(ah.x + 14.02, y, ah.z - 5, ah.x + 14.1, y + 24, ah.z + 5, City.col(0x7a8088))
	for k in 12:
		P.box(ah.x + 14.1, y + 1.0 + k * 2.0, ah.z - 5, ah.x + 14.15, y + 1.08 + k * 2.0, ah.z + 5, City.col(0x5a6068))
	P.box(ah.x - 14.05, y + 18, ah.z - 9, ah.x - 14.0, y + 22, ah.z + 9, City.col(0x1d4f9c))
	col.add_box(ah.x - 14, ah.z - 12, ah.x + 14, ah.z + 12, y - 1, y + 26.6)
	# --- the blockhouse: low and thick, earth banked up its pad side, slit windows
	var bh := C + Vector3(10, 0, 62)
	N.WALL.box(bh.x - 16, y - 1, bh.z - 8, bh.x + 16, y + 5.5, bh.z + 8, concrete)
	P.face([Vector3(bh.x - 16, y + 5.5, bh.z - 8), Vector3(bh.x + 16, y + 5.5, bh.z - 8), Vector3(bh.x + 16, y, bh.z - 14), Vector3(bh.x - 16, y, bh.z - 14)], Vector3(0, 0.7, -0.7), City.col(0xe2e8ec))
	for k in 6:
		var wx := bh.x - 12 + k * 4.8
		G.face([Vector3(wx - 1.4, y + 3.4, bh.z + 8.02), Vector3(wx + 1.4, y + 3.4, bh.z + 8.02), Vector3(wx + 1.4, y + 4.4, bh.z + 8.02), Vector3(wx - 1.4, y + 4.4, bh.z + 8.02)], Vector3.BACK, Color(0.45, 0.5, 0.55, 1.0))
	P.box(bh.x - 6, y + 5.5, bh.z - 2, bh.x - 2, y + 7.5, bh.z + 2, concrete.darkened(0.05))
	col.add_box(bh.x - 16, bh.z - 14, bh.x + 16, bh.z + 8, y - 1, y + 7.5)
	_label(N, "KIRUNA RYMDBAS · ESRANGE", Vector3(bh.x, y + 6.2, bh.z + 8.05), Vector3.BACK, 1.3, Color(0.12, 0.2, 0.45))
	# the flag
	var fl := bh + Vector3(22, 0, 4)
	Props.bar(P, Vector3(fl.x, y, fl.z), Vector3(fl.x, y + 10, fl.z), 0.08, City.col(0xe8e8e8))
	P.box(fl.x + 0.1, y + 8.2, fl.z - 0.02, fl.x + 2.7, y + 9.9, fl.z + 0.02, City.col(0x005293))
	P.box(fl.x + 0.1, y + 8.85, fl.z - 0.04, fl.x + 2.7, y + 9.2, fl.z + 0.04, City.col(0xfecb00))
	P.box(fl.x + 0.85, y + 8.2, fl.z - 0.04, fl.x + 1.2, y + 9.9, fl.z + 0.04, City.col(0xfecb00))
	# --- radomes in a row, and two tracking dishes
	for k in 3:
		var rp := C + Vector3(-30 + k * 22, 0, 22)
		N.WALL.box(rp.x - 3, y - 1, rp.z - 3, rp.x + 3, y + 4, rp.z + 3, concrete)
		var dm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 5.0; sm.height = 9.0; sm.radial_segments = 24; sm.rings = 12
		dm.mesh = sm
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.94, 0.94, 0.92)
		wm.roughness = 0.6
		dm.material_override = wm
		dm.position = Vector3(rp.x, y + 7.2, rp.z)
		N.root.add_child(dm)
		col.add_circle(rp.x, rp.z, 4.6, y - 1, y + 11)
	for k in 2:
		var dp := C + Vector3(55 + k * 22, 0, 10 + k * 30)
		AreaFemtioEtt._dish(N, P, dp, Vector3(-0.3, 0, -1), 5.0 + k)
		col.add_circle(dp.x, dp.z, 1.2, y - 1, y + 4)
	# --- the fuel farm: two long white tanks on saddles
	for k in 2:
		var tp := pc + Vector3(-34, 0, -6 + k * 9)
		var tm := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 2.6; cm.height = 16.0; cm.radial_segments = 20; cm.rings = 6
		tm.mesh = cm
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.92, 0.92, 0.9) if k == 0 else Color(0.85, 0.88, 0.92)
		tm.material_override = wm
		tm.position = Vector3(tp.x, y + 3.4, tp.z)
		tm.rotation.z = PI / 2
		N.root.add_child(tm)
		for sx: float in [-5.0, 5.0]:
			P.box(tp.x + sx - 0.5, y, tp.z - 1.8, tp.x + sx + 0.5, y + 1.6, tp.z + 1.8, concrete)
		col.add_box(tp.x - 8, tp.z - 2.6, tp.x + 8, tp.z + 2.6, y - 1, y + 6)
	N.places.append(["Kiruna rymdbas", C.x, C.z, 160.0, "Esrange"])
	print("  kiruna rymdbas at (%d, %d)" % [c.x, c.y])
	return Transform3D(Basis.IDENTITY, Vector3(pc.x, top, pc.z))

static func _label(N, text: String, p: Vector3, out: Vector3, h: float, colr: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = h / 64.0
	l.modulate = colr
	l.position = p
	l.rotation.y = atan2(out.x, out.z)
	l.double_sided = false
	l.visibility_range_end = 220.0
	N.root.add_child(l)

class_name AusTraffic
extends RefCounted
## Life on Australia's roads, waters and skies, and a bit of its humour (continent.gd runs it):
## cars, utes, 4WDs towing caravans and campervans on the highways (keeping left); cars and buses
## round the cities' streets; Sydney's green-and-gold ferries and sailing boats on the harbour, a
## ferry on the Swan, the reef cat out of Cairns, fishing boats off Darwin; surfers at Bondi and
## the Gold Coast; galahs wheeling over the towns and wedge-tailed eagles over the outback; the
## Royal Flying Doctor between Alice Springs and a cattle station, a scenic flight round Uluru, a
## seaplane over the Whitsundays. By the roads: kangaroo and road-train warnings, fatigue signs,
## distances, welcomes; the Big Banana, the Big Prawn and the Big Merino; and a cattle station.

var ct: Continent
var rng := Rng.new(717)
var _meshes := {}
var _mat: StandardMaterial3D
var hw_cars: Array = []       # {node, road, s, dir, v}
var city_cars: Array = []     # {node, city, a, b, t, v}
var boats: Array = []         # {node, pts (continent), cum, s, v, kind}
var surfers: Array = []       # {node, beach, out, along, phase}
var flocks: Array = []        # {mmi, centre, n, r, h, kind}
var planes: Array = []        # {node, pts, cum, s, v, alt}
var cattle: Array = []

func _init(c: Continent) -> void:
	ct = c
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 0.6

func _c(h: int) -> Color: return City.col(h)
func L(lon: float, lat: float) -> Vector2: return Continent.ll(lon, lat)

func _node(kind: String, parent: Node, vis := 1500.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(kind, int(rng.next() * 5.0))
	mi.material_override = _mat
	mi.visibility_range_end = vis
	parent.add_child(mi)
	return mi

func build() -> void:
	var t0 := Time.get_ticks_msec()
	_highway_traffic()
	_city_traffic()
	_harbours()
	_surf()
	_skies()
	_signs()
	_big_things()
	_station()
	print("  australia traffic: %d on the highways, %d in the cities, %d boats, %d surfers, %d planes, %d ms" % [hw_cars.size(), city_cars.size(), boats.size(), surfers.size(), planes.size(), Time.get_ticks_msec() - t0])

# ---------- the highways ----------
func _highway_traffic() -> void:
	var kinds := ["sedan", "ute", "4wd_van", "campervan", "sedan", "ute", "4wd"]
	for ri in ct.roads.size():
		var cum: PackedFloat32Array = ct.road_len[ri]
		var Lr := cum[cum.size() - 1]
		var n := clampi(int(Lr / 3500.0), 2, 9)
		for k in n:
			var kind: String = kinds[int(rng.next() * kinds.size())]
			var v := 27.0 + rng.next() * 6.0
			if kind in ["4wd_van", "campervan"]: v = 24.0 + rng.next() * 3.0
			hw_cars.append({"node": _node(kind, ct, 2500.0), "road": ri, "s": rng.next() * Lr, "dir": 1.0 if k % 2 == 0 else -1.0, "v": v})

# ---------- the cities ----------
func _city_traffic() -> void:
	var kinds := ["sedan", "sedan", "ute", "4wd", "sedan", "taxi", "bus"]
	for name in ct.cities:
		var C: AusCities = ct.cities[name]
		if C.segs.is_empty(): continue
		var n := clampi(C.segs.size() / 22, 6, 55)
		for k in n:
			var sg: Array = C.segs[int(rng.next() * C.segs.size())]
			var kind: String = kinds[int(rng.next() * kinds.size())]
			if name == "Sydney" and kind == "taxi": kind = "taxi"
			city_cars.append({"node": _node(kind, C.n, 900.0), "city": C, "a": sg[0], "b": sg[1], "t": rng.next(), "v": 11.0 + rng.next() * 5.0 if kind != "bus" else 9.0})

# ---------- the waters ----------
## A boat going round and round: points in the continent's frame.
func _boat(kind: String, pts: Array, v: float, loop := true) -> void:
	var P := PackedVector2Array(pts)
	if loop: P.append(pts[0])
	else:
		for i in range(pts.size() - 2, -1, -1): P.append(pts[i])
	var cum := PackedFloat32Array([0.0])
	for i in range(1, P.size()): cum.append(cum[i - 1] + P[i - 1].distance_to(P[i]))
	boats.append({"node": _node(kind, ct, 3000.0), "pts": P, "cum": cum, "s": rng.next() * cum[cum.size() - 1], "v": v, "kind": kind})

func _harbours() -> void:
	var syd: Vector2 = ct.towns[0][1]
	var S := func(x: float, z: float) -> Vector2: return syd + Vector2(x, z)
	# Sydney: ferries from Circular Quay up and down the harbour, sailing boats tacking about
	_boat("ferry", [S.call(60.0, -30.0), S.call(250.0, -80.0), S.call(390.0, -130.0)], 7.0, false)
	_boat("ferry", [S.call(40.0, -40.0), S.call(-120.0, -80.0), S.call(-200.0, -60.0)], 6.5, false)
	_boat("ferry", [S.call(80.0, -25.0), S.call(200.0, -140.0), S.call(330.0, -40.0)], 7.0, false)
	for k in 6:
		var c := S.call(100.0 + k * 50.0, -90.0 - (k % 3) * 25.0) as Vector2
		_boat("sail", [c, c + Vector2(80.0, 30.0), c + Vector2(140.0, -20.0), c + Vector2(60.0, -50.0)], 3.5 + rng.next())
	# Perth: a ferry across the Swan
	var per: Vector2 = ct.towns[1][1]
	_boat("ferry", [per + Vector2(-150.0, 196.0), per + Vector2(20.0, 162.0)], 5.0, false)
	_boat("sail", [per + Vector2(-120.0, 200.0), per + Vector2(-40.0, 180.0), per + Vector2(-90.0, 175.0)], 3.0)
	# Cairns: the reef cat out to the reef and back; yachts off the Esplanade
	var cai: Vector2 = ct.towns[3][1]
	_boat("cat", [cai + Vector2(240.0, 220.0), cai + Vector2(700.0, 300.0), L(146.55, 16.6), L(146.9, 16.9)], 12.0, false)
	for k in 3:
		var c := cai + Vector2(300.0 + k * 90.0, -100.0 + k * 60.0)
		_boat("sail", [c, c + Vector2(120.0, 40.0), c + Vector2(60.0, 120.0)], 3.0)
	# Darwin: fishing boats out and back
	var dar: Vector2 = ct.towns[2][1]
	for k in 3:
		var c := dar + Vector2(-100.0 + k * 150.0, -420.0)
		_boat("fishing", [dar + Vector2(150.0, -240.0), c, c + Vector2(300.0, -600.0), c + Vector2(-200.0, -500.0)], 5.0)
	# the Whitsundays: sailing boats among the islands
	var wi: Vector2 = AusLand.ISLES[2][0]
	for k in 4:
		var c := wi + Vector2(-500.0 + k * 220.0, -380.0 + (k % 2) * 700.0)
		_boat("sail", [c, c + Vector2(200.0, 80.0), c + Vector2(260.0, -120.0)], 4.0)

func _surf() -> void:
	var bondi: Vector2 = ct.towns[0][1] + Vector2(395.0, 240.0)
	var gold := ct.sights.coast(L(153.1, 28.0), Vector2(1, 0), 3000.0)
	for b in [[bondi, Vector2(1, 0)], [gold, Vector2(1, 0)]]:
		for k in 5:
			surfers.append({"node": _node("surfer", ct, 600.0), "beach": b[0] + Vector2(0, (k - 2) * 25.0), "out": b[1], "phase": rng.next() * 30.0, "i": k})

func _skies() -> void:
	# galahs over the towns, eagles over the outback
	for at in [ct.towns[4][1], ct.towns[5][1], ct.towns[10][1], ct.towns[6][1], L(131.0, 25.5), ct.towns[1][1] + Vector2(-110.0, 120.0)]:
		_flock("galah", at, 16, 60.0, 35.0)
	for at in [L(132.0, 22.5), L(134.8, 26.5), L(128.0, 27.5), L(138.5, 31.0)]:
		_flock("eagle", at, 2, 220.0, 160.0)
	# the flying doctor: Alice Springs to the station and back; the scenic flight; the seaplane
	var alice_strip := L(133.93, 24.45)
	var station := L(135.5, 21.2)
	planes.append(_plane("rfds", [alice_strip, alice_strip + Vector2(400.0, -1500.0), station + Vector2(-600.0, 400.0), station, station + Vector2(700.0, -300.0), alice_strip + Vector2(1500.0, -400.0)], 55.0, 380.0))
	var ul := L(131.04, 25.34)
	var ring := []
	for k in 12: ring.append(ul + Vector2(cos(k * TAU / 12.0), sin(k * TAU / 12.0)) * 1700.0)
	planes.append(_plane("scenic", ring, 45.0, 520.0))
	var wi: Vector2 = AusLand.ISLES[2][0]
	var ring2 := []
	for k in 10: ring2.append(wi + Vector2(cos(k * TAU / 10.0) * 1100.0, sin(k * TAU / 10.0) * 800.0))
	planes.append(_plane("seaplane", ring2, 40.0, 300.0))

func _flock(kind: String, c: Vector2, n: int, r: float, h: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh(kind, 0)
	mm.instance_count = n
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ct.add_child(mmi)
	flocks.append({"mmi": mmi, "c": c, "n": n, "r": r, "h": h, "kind": kind, "seed": rng.next() * 100.0})

func _plane(kind: String, pts: Array, v: float, alt: float) -> Dictionary:
	var P := PackedVector2Array(pts)
	P.append(pts[0])
	var cum := PackedFloat32Array([0.0])
	for i in range(1, P.size()): cum.append(cum[i - 1] + P[i - 1].distance_to(P[i]))
	return {"node": _node(kind, ct, 9000.0), "pts": P, "cum": cum, "s": rng.next() * cum[cum.size() - 1], "v": v, "alt": alt}

# ---------- the roadside ----------
func _sign(q: Vector2, dir: Vector2, lines: String, colr: Color, txt: Color, diamond := false) -> void:
	var side := Vector2(dir.y, -dir.x)     # the left of the way you're driving
	var p := q + side * 9.0
	var s := ct.sights.site("Sign", p)
	var g: GeoBuilder = s[1]
	var y: float = (s[2] as Callable).call(0.0, 0.0)
	var f := Vector3(-dir.x, 0, -dir.y)     # the sign faces the oncoming driver
	var r := Vector3(f.z, 0, -f.x)
	g.box(-0.08, y, -0.08, 0.08, y + 2.4, 0.08, _c(0x8a8a8a))
	var w := 1.6 if diamond else 2.6
	var hgt := 1.6 if diamond else 1.4
	var c0 := Vector3(0, y + 2.4 + hgt * 0.5, 0) + f * 0.1
	if diamond:
		g.face([c0 + Vector3(0, hgt * 0.5, 0), c0 + r * w * 0.5, c0 - Vector3(0, hgt * 0.5, 0), c0 - r * w * 0.5], f, colr)
		g.face([c0 + Vector3(0, hgt * 0.5, 0) - f * 0.02, c0 - r * w * 0.5 - f * 0.02, c0 - Vector3(0, hgt * 0.5, 0) - f * 0.02, c0 + r * w * 0.5 - f * 0.02], -f, _c(0x9a9a9a))
	else:
		g.face([c0 + Vector3(0, hgt * 0.5, 0) - r * w * 0.5, c0 + Vector3(0, hgt * 0.5, 0) + r * w * 0.5, c0 - Vector3(0, hgt * 0.5, 0) + r * w * 0.5, c0 - Vector3(0, hgt * 0.5, 0) - r * w * 0.5], f, colr)
	ct.sights.done(s, 600.0)
	var l := Label3D.new()
	l.text = lines
	l.font_size = 40
	l.pixel_size = 0.0075 if diamond else 0.009
	l.modulate = txt
	l.outline_size = 0
	l.position = c0 + f * 0.03
	l.basis = Basis.looking_at(-f, Vector3.UP)
	l.visibility_range_end = 220.0
	(s[0] as Node3D).add_child(l)

func _signs() -> void:
	var yellow := _c(0xf2c418)
	var green := _c(0x1d6b3a)
	var white := _c(0xf0f0ea)
	var funny := ["KANGAROOS\nNEXT 20 km", "ROAD TRAINS\n53.5 m LONG", "FATIGUE\nKILLS\nTAKE A BREAK", "CATTLE\nWANDER\nON ROAD", "EMUS\nNEXT 15 km", "WOMBATS\nAT NIGHT", "SURVIVE\nTHE DRIVE", "NO FUEL\nFOR 400 km\n(well, 4)", "FLOODWAY\nDO NOT ENTER\nWHEN FLOODED", "CAMELS\n'ERE"]
	var fi := 0
	for ri in ct.roads.size():
		var cum: PackedFloat32Array = ct.road_len[ri]
		var Lr := cum[cum.size() - 1]
		var s := 700.0
		while s < Lr - 300.0:
			var at := ct._along(ri, s)
			var q: Vector2 = at[0]
			var d: Vector2 = at[1]
			var near_town := false
			for t in ct.towns:
				if (t[1] as Vector2).distance_to(q) < (t[2] as float) * 1.4: near_town = true
			if not near_town:
				var dd: Vector2 = d if fi % 2 == 0 else -d
				if fi % 3 == 2:
					# a green distance sign: the next towns this way
					var txt := _distances(ri, s, 1.0 if fi % 2 == 0 else -1.0)
					if txt != "": _sign(q, dd, txt, green, white)
				else:
					_sign(q, dd, funny[fi % funny.size()], yellow, _c(0x111111), true)
				fi += 1
			s += 2600.0 + rng.next() * 1200.0
	# welcomes at the towns' edges, on the roads in
	for t in ct.towns:
		if not t[3] in ["city", "town", "outback", "opal"]: continue
		var tp: Vector2 = t[1]
		for ri in ct.roads.size():
			var pts: PackedVector2Array = ct.roads[ri][1]
			for i in pts.size():
				if pts[i].distance_to(tp) < 60.0:
					for nb in [i - 1, i + 1]:
						if nb < 0 or nb >= pts.size(): continue
						var dir := (pts[nb] - pts[i]).normalized()
						var r: float = t[2]
						var q := pts[i] + dir * (r * 1.25 if t[3] != "city" else r * 1.6)
						_sign(q, -dir, "WELCOME TO\n" + str(t[0]).to_upper(), _c(0x2a4a7a), white)

## "TENNANT CREEK 4\nKATHERINE 9": the next two towns along road ri from s, going dir.
func _distances(ri: int, s: float, dir: float) -> String:
	var pts: PackedVector2Array = ct.roads[ri][1]
	var cum: PackedFloat32Array = ct.road_len[ri]
	var out := []
	var idx := range(pts.size()) if dir > 0 else range(pts.size() - 1, -1, -1)
	for i in idx:
		if (cum[i] - s) * dir <= 200.0: continue
		for t in ct.towns:
			if (t[1] as Vector2).distance_to(pts[i]) < 80.0:
				var km := absf(cum[i] - s) / 1000.0
				var line := "%s %d" % [str(t[0]).to_upper(), maxi(1, roundi(km))]
				if not line in out: out.append(line)
		if out.size() >= 2: break
	return "\n".join(out)

## The Big Things: a giant banana, a giant prawn, a giant ram, by the highway.
func _big_things() -> void:
	var specs := [["The Big Banana", L(153.1, 30.3), "banana"], ["The Big Prawn", L(153.4, 28.9), "prawn"], ["The Big Merino", L(149.72, 34.75), "merino"]]
	for sp in specs:
		# beside the nearest highway
		var q: Vector2 = sp[1]
		var best := q
		var bd := INF
		var bdir := Vector2.RIGHT
		for ri in ct.roads.size():
			var cum: PackedFloat32Array = ct.road_len[ri]
			var s := 0.0
			while s < cum[cum.size() - 1]:
				var at := ct._along(ri, s)
				var d := (at[0] as Vector2).distance_to(q)
				if d < bd: bd = d; best = at[0]; bdir = at[1]
				s += 100.0
		var p := best + Vector2(bdir.y, -bdir.x) * 45.0
		var S := ct.sights.site(sp[0], p)
		var g: GeoBuilder = S[1]
		var y: float = (S[2] as Callable).call(0.0, 0.0)
		g.box(-14.0, y - 0.5, -10.0, 14.0, y + 0.3, 10.0, _c(0x8a8a86))       # its car park
		match sp[2]:
			"banana":
				for k in 10:
					var a0 := -0.9 + k * 0.18
					var r := 6.0 - absf(k - 4.5) * 0.45
					var cx := sin(a0) * 9.0
					var cy := y + 3.0 + (1.0 - cos(a0)) * 9.0
					g.box(cx - 1.6, cy - r * 0.5, -r * 0.5, cx + 1.6, cy + r * 0.5, r * 0.5, _c(0xf0d020) if k > 0 and k < 9 else _c(0x5a3a1a))
				g.box(-4.0, y + 0.3, -2.0, 4.0, y + 3.0, 2.0, _c(0xe8dcc0))
			"prawn":
				g.box(-6.0, y + 0.3, -4.0, 6.0, y + 4.0, 4.0, _c(0xe8dcc0))
				for k in 8:
					var r := 3.5 - k * 0.25
					g.box(-3.0 + k * 2.6 - 1.3, y + 4.0 + sin(k * 0.4) * 2.0, -r, -3.0 + k * 2.6 + 1.3, y + 4.0 + sin(k * 0.4) * 2.0 + r * 1.6, r, _c(0xe8642a).lerp(_c(0xf08a4a), float(k % 2)))
				for k in 2:
					g.box(-6.0, y + 9.0, -1.5 + k * 3.0, -18.0, y + 9.3, -1.2 + k * 3.0, _c(0xe8642a))    # feelers
			"merino":
				var wool := _c(0xe8e2d0)
				g.box(-7.0, y + 4.0, -4.0, 7.0, y + 11.0, 4.0, wool)
				g.box(6.0, y + 7.0, -2.5, 10.0, y + 12.0, 2.5, wool)
				g.box(9.5, y + 7.5, -1.6, 11.5, y + 10.5, 1.6, _c(0xd8d0c0))
				for sz in [-3.0, 3.0]:
					g.box(8.0, y + 10.0, sz - 0.6, 10.0, y + 12.5, sz + 0.6, _c(0xb8a070))           # horns
				for lx in [-5.0, 5.0]:
					for lz in [-3.0, 3.0]: g.box(lx - 0.7, y, lz - 0.7, lx + 0.7, y + 4.2, lz + 0.7, _c(0xd8d0c0))
		ct.sights.done(S, 6000.0)
		ct.add_solid(p, Vector2(10.0, 6.0), 12.0)
		ct.sights.name_it(S, sp[0], Vector3(0.0, y + 30.0, 0.0), 120.0)

## A cattle station on the Barkly Tableland: the homestead, sheds, a windmill and tank, the yards,
## the airstrip the Flying Doctor uses, and its cattle.
func _station() -> void:
	var q := L(135.5, 21.2)
	var S := ct.sights.site("Cattle station", q)
	var g: GeoBuilder = S[1]
	var gr: Callable = S[2]
	var y: float = gr.call(0.0, 0.0)
	g.box(-12.0, y - 1.0, -8.0, 12.0, y + 3.4, 8.0, _c(0xe8dcc0))
	g.box(-15.0, y + 3.4, -11.0, 15.0, y + 3.7, 11.0, _c(0x9aa0a4))
	g.gable(-12.0, -8.0, 12.0, 8.0, y + 3.7, 1.8, 0.3, _c(0x9aa0a4), _c(0xe8dcc0), true)
	for k in 2:
		g.box(30.0 + k * 26.0, y - 1.0, -10.0, 50.0 + k * 26.0, y + 6.0, 10.0, _c(0x8a9096))
	# the yards: rails round a square
	for k in 4:
		var a := k * PI * 0.5
		var c := Vector2(-60.0, 40.0)
		var d := Vector2(cos(a), sin(a))
		var p0 := c + d * 30.0 + Vector2(-d.y, d.x) * 30.0
		var p1 := c + d * 30.0 - Vector2(-d.y, d.x) * 30.0
		for h in [0.6, 1.2, 1.8]:
			g.box(minf(p0.x, p1.x) - 0.08, y + h, minf(p0.y, p1.y) - 0.08, maxf(p0.x, p1.x) + 0.08, y + h + 0.1, maxf(p0.y, p1.y) + 0.08, _c(0x8a6a48))
	# windmill and tank
	g.box(-40.0, y, -40.0, -39.6, y + 12.0, -39.6, _c(0x9a9a9a))
	for k in 8:
		var a := k * TAU / 8.0
		g.box(-39.8 + cos(a) * 1.8 - 0.15, y + 12.0 + sin(a) * 1.8 - 0.15, -40.3, -39.8 + cos(a) * 1.8 + 0.15, y + 12.0 + sin(a) * 1.8 + 0.15, -40.2, _c(0xbcbcbc))
	g.box(-46.0, y, -46.0, -36.0, y + 2.5, -36.0, _c(0x7a7a7a))
	# the airstrip, red dirt, and its windsock
	g.box(-20.0, y + 0.05, 100.0, 20.0, y + 0.12, 700.0, _c(0xa8603a))
	g.box(25.0, y, 110.0, 25.2, y + 6.0, 110.2, _c(0xdddddd))
	g.box(25.2, y + 5.4, 109.8, 28.0, y + 6.0, 110.4, _c(0xff7a1a))
	ct.sights.done(S, 9000.0)
	ct.add_solid(q, Vector2(12.0, 8.0), 6.0)
	ct.sights.name_it(S, "Barkly Downs Station", Vector3(0.0, y + 40.0, 0.0), 500.0)
	ct.sights._spawn("cattle", q + Vector2(-150.0, 200.0), 14, 120.0)

# ---------- each frame ----------
func animate(dt: float, me: Vector2, alt: float) -> void:
	for c in hw_cars:
		var cum: PackedFloat32Array = ct.road_len[c.road]
		var Lr := cum[cum.size() - 1]
		c.s += c.v * dt * c.dir
		if c.s > Lr: c.s = Lr; c.dir = -1.0
		elif c.s < 0.0: c.s = 0.0; c.dir = 1.0
		var at := ct._along(c.road, c.s)
		var p: Vector2 = at[0]
		var n: Node3D = c.node
		var near := p.distance_to(me) < 2500.0
		n.visible = near
		if not near: continue
		var d: Vector2 = (at[1] as Vector2) * c.dir
		ct._stand(n, p + Vector2(d.y, -d.x) * 1.8, d, 0.25)
	var city_near := {}
	for nm in ct.cities:
		var C0: AusCities = ct.cities[nm]
		city_near[C0] = (C0.o2 as Vector2).distance_to(me) < C0.R + 1800.0
	for c in city_cars:
		var C: AusCities = c.city
		if not city_near[C]:
			(c.node as Node3D).visible = false
			continue
		(c.node as Node3D).visible = true
		var a: Vector2 = c.a
		var b: Vector2 = c.b
		var len := a.distance_to(b)
		c.t += c.v * dt / maxf(len, 1.0)
		if c.t >= 1.0:
			c.t = 0.0
			var nb: Array = C.adj.get(Vector2i(roundi(b.x / C.spacing), roundi(b.y / C.spacing)), [])
			var choices := []
			for x in nb:
				if (x as Vector2).distance_to(a) > 1.0: choices.append(x)
			c.a = b
			c.b = choices[int(rng.next() * choices.size())] if not choices.is_empty() else a
			a = c.a; b = c.b
		var dir := (b - a).normalized()
		var p := a.lerp(b, c.t) + Vector2(dir.y, -dir.x) * 1.8
		(c.node as Node3D).transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(p.x, C.hq(p.x, p.y) + 0.25, p.y))
	for bt in boats:
		var P: PackedVector2Array = bt.pts
		var cum: PackedFloat32Array = bt.cum
		bt.s = fmod(bt.s + bt.v * dt, cum[cum.size() - 1])
		var i := 0
		while i < cum.size() - 2 and cum[i + 1] < bt.s: i += 1
		var t = (bt.s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.1)
		var p := P[i].lerp(P[i + 1], t)
		var n: Node3D = bt.node
		var near := p.distance_to(me) < 3000.0
		n.visible = near
		if near: ct.sights._place_sea(n, p, (P[i + 1] - P[i]).normalized(), 0.1 + sin(bt.s * 0.3) * 0.1, 0.0)
	for sf in surfers:
		var b: Vector2 = sf.beach
		var n: Node3D = sf.node
		var near := b.distance_to(me) < 1200.0
		n.visible = near
		if not near: continue
		sf.phase += dt
		var cyc := fmod(sf.phase, 30.0)
		var o: Vector2 = sf.out
		var p: Vector2
		var dir: Vector2
		if cyc < 18.0:
			p = b + o * (40.0 + 80.0 * cyc / 18.0); dir = o          # paddling out
		elif cyc < 22.0:
			p = b + o * 120.0; dir = -o                              # waiting for a set
		else:
			p = b + o * (120.0 - 80.0 * (cyc - 22.0) / 8.0) + Vector2(-o.y, o.x) * sin(cyc * 2.0) * 6.0; dir = -o   # riding one in
		ct.sights._place_sea(n, p, dir, 0.05, 0.0)
	var tt := Time.get_ticks_msec() / 1000.0
	for fl in flocks:
		var mmi: MultiMeshInstance3D = fl.mmi
		var c: Vector2 = fl.c
		var near := c.distance_to(me) < 2500.0
		mmi.visible = near
		if not near: continue
		var mm := mmi.multimesh
		var base := ct._lay(c.x, c.y, maxf(ct.height(c.x, c.y), 0.0) + fl.h)
		var upv := ct._up(c.x, c.y)
		var ev := Vector3(1, 0, 0)
		ev = (ev - upv * ev.dot(upv)).normalized()
		var B := Basis(ev, upv, ev.cross(upv))
		for k in fl.n:
			var ph: float = tt * (0.35 if fl.kind == "galah" else 0.08) + k * 0.39 + fl.seed
			var rr: float = fl.r * (0.7 + 0.3 * sin(k * 1.7 + tt * 0.2))
			var off := B * Vector3(cos(ph) * rr, sin(ph * 2.3 + k) * 6.0, sin(ph) * rr * 0.8)
			var f := B * Vector3(-sin(ph), 0, cos(ph) * 0.8).normalized()
			var flap := 1.0 + 0.4 * sin(tt * 14.0 + k) if fl.kind == "galah" else 1.0
			mm.set_instance_transform(k, Transform3D(Basis.looking_at(f, upv).scaled(Vector3(flap, 1, 1)), base + off))
	for pl in planes:
		var P: PackedVector2Array = pl.pts
		var cum: PackedFloat32Array = pl.cum
		pl.s = fmod(pl.s + pl.v * dt, cum[cum.size() - 1])
		var i := 0
		while i < cum.size() - 2 and cum[i + 1] < pl.s: i += 1
		var t = (pl.s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.1)
		var p := P[i].lerp(P[i + 1], t)
		var n: Node3D = pl.node
		var near := p.distance_to(me) < 9000.0
		n.visible = near
		if not near: continue
		var d := (P[i + 1] - P[i]).normalized()
		var up := ct._up(p.x, p.y)
		var f := Vector3(d.x, 0, d.y)
		f = (f - up * f.dot(up)).normalized()
		var gh := maxf(ct.height(p.x, p.y), 0.0)
		n.transform = Transform3D(Basis(up.cross(f), up, f).orthonormalized(), ct._lay(p.x, p.y, gh + pl.alt))

# ---------- the models ----------
func _mesh(kind: String, variant := 0) -> Mesh:
	var key := "%s/%d" % [kind, variant]
	if _meshes.has(key): return _meshes[key]
	var g := GeoBuilder.new()
	var paint: Color = [_c(0xc0392b), _c(0xf0f0ea), _c(0x2e5e8a), _c(0x3a3a3c), _c(0x8a9aa0), _c(0x2a6a3a), _c(0xd8a020)][variant % 7]
	var tyre := _c(0x161616)
	var glass := _c(0x22303a)
	match kind:
		"sedan", "taxi":
			var p := paint if kind == "sedan" else _c(0xf2c418)
			g.box(-0.9, 0.35, -2.3, 0.9, 1.0, 2.3, p)
			g.box(-0.8, 1.0, -1.2, 0.8, 1.45, 0.9, glass)
			g.box(-0.82, 1.42, -1.1, 0.82, 1.5, 0.8, p)
		"ute":
			g.box(-0.95, 0.4, -2.6, 0.95, 1.1, 2.5, paint)
			g.box(-0.9, 1.1, 0.0, 0.9, 1.75, 1.3, glass)
			g.box(-0.92, 1.72, 0.1, 0.92, 1.82, 1.2, paint)
			g.box(-0.95, 1.1, -2.6, 0.95, 1.5, -2.45, paint)
			g.box(-1.0, 0.9, 2.5, 1.0, 1.4, 2.7, _c(0x2a2a2a))       # roo bar
		"4wd", "4wd_van":
			g.box(-1.0, 0.45, -2.4, 1.0, 1.3, 2.4, paint)
			g.box(-0.95, 1.3, -2.2, 0.95, 1.95, 1.2, glass)
			g.box(-0.98, 1.92, -2.3, 0.98, 2.05, 1.3, paint)
			g.box(-0.9, 2.05, -1.8, 0.9, 2.25, 0.8, _c(0x2a2a2a))      # roof rack, swag on it
			if kind == "4wd_van":
				g.box(-1.1, 0.5, -9.5, 1.1, 2.7, -3.4, _c(0xf0f0ea))
				g.box(-1.12, 1.6, -8.5, 1.12, 2.1, -4.5, glass)
				g.box(-1.12, 0.6, -9.5, 1.12, 0.9, -3.4, _c(0x2e5e8a))
				g.box(-0.1, 0.55, -3.4, 0.1, 0.7, -2.4, _c(0x3a3a3a))
		"campervan":
			g.box(-1.1, 0.5, -3.2, 1.1, 2.8, 3.0, _c(0xf0f0ea))
			g.box(-1.12, 1.4, 2.0, 1.12, 2.2, 3.02, glass)
			g.box(-1.12, 0.6, -3.2, 1.12, 1.2, 3.0, [_c(0x5aa040), _c(0xe85a9a), _c(0x3a8ac0)][variant % 3])
		"bus":
			g.box(-1.25, 0.4, -6.0, 1.25, 3.2, 6.0, _c(0xf0f0ea))
			g.box(-1.27, 1.6, -5.5, 1.27, 2.6, 5.8, glass)
			g.box(-1.27, 0.5, -6.0, 1.27, 1.1, 6.0, _c(0x2e5e8a))
		"ferry":
			g.box(-3.5, -0.8, -12.0, 3.5, 1.2, 12.0, _c(0x2a6a3a))
			g.box(-3.6, 1.2, -11.0, 3.6, 1.6, 11.0, _c(0xe8c020))
			g.box(-3.2, 1.6, -9.0, 3.2, 4.0, 9.0, _c(0xf0ead8))
			g.box(-3.25, 2.4, -8.5, 3.25, 3.4, 8.5, glass)
			g.box(-2.0, 4.0, -3.0, 2.0, 5.6, 3.0, _c(0x2a6a3a))
		"cat":
			for sx in [-3.5, 3.5]: g.box(sx - 1.2, -0.8, -14.0, sx + 1.2, 1.0, 13.0, _c(0xf4f4f2))
			g.box(-4.5, 1.0, -12.0, 4.5, 3.5, 10.0, _c(0xf4f4f2))
			g.box(-4.55, 1.8, -11.0, 4.55, 2.8, 9.0, glass)
			g.box(-3.5, 3.5, -6.0, 3.5, 5.4, 4.0, _c(0x2a8ac0))
		"fishing":
			g.box(-2.5, -0.8, -8.0, 2.5, 1.5, 7.0, _c(0xf0f0ea))
			g.box(-1.8, 1.5, 1.0, 1.8, 4.0, 5.0, _c(0xf0f0ea))
			g.box(-0.1, 1.5, -6.0, 0.1, 9.0, -5.8, _c(0x8a8a8a))
			g.box(-0.1, 1.5, -6.0, 0.1, 1.7, -14.0, _c(0x8a8a8a))
		"sail":
			g.box(-1.3, -0.5, -4.0, 1.3, 0.7, 3.5, _c(0xf4f4f2))
			g.box(-0.06, 0.7, -0.5, 0.06, 11.0, -0.3, _c(0xc8ccd0))
			g.face([Vector3(0, 1.2, -0.4), Vector3(0, 10.5, -0.4), Vector3(0, 1.2, -3.8)], Vector3.RIGHT, _c(0xfafafa))
			g.face([Vector3(0, 1.2, 0.0), Vector3(0, 9.0, 0.0), Vector3(0, 1.2, 3.6)], Vector3.RIGHT, [_c(0xe85a2a), _c(0x3a8ac0), _c(0xf0f0f0)][variant % 3])
		"surfer":
			g.box(-0.3, -0.05, -1.0, 0.3, 0.06, 1.0, _c(0xf4e04a))
			g.box(-0.2, 0.06, -0.2, 0.2, 1.0, 0.15, _c(0x1a1a1a))            # wetsuit
			g.box(-0.13, 1.0, -0.12, 0.13, 1.3, 0.12, _c(0xc8946a))
		"galah":
			g.box(-0.35, -0.03, -0.1, 0.35, 0.03, 0.1, _c(0xa8aab0))
			g.box(-0.07, -0.07, -0.18, 0.07, 0.07, 0.2, _c(0xe88aa0))
		"eagle":
			g.box(-1.1, -0.04, -0.2, 1.1, 0.04, 0.25, _c(0x3a2e24))
			g.box(-0.15, -0.12, -0.5, 0.15, 0.12, 0.5, _c(0x3a2e24))
		"rfds", "scenic", "seaplane":
			var body := _c(0xf4f4f2)
			g.box(-0.7, -0.7, -5.5, 0.7, 0.8, 5.0, body)
			g.box(-6.5, 0.2, -0.5, 6.5, 0.4, 1.5, body)
			g.box(-2.2, 0.0, -5.5, 2.2, 0.15, -4.5, body)
			g.box(-0.1, 0.0, -5.5, 0.1, 2.2, -4.3, _c(0xc0392b) if kind == "rfds" else body)
			g.box(-0.72, -0.1, -5.5, 0.72, 0.15, 5.0, _c(0x2e4a8a) if kind == "rfds" else _c(0xd8a020))
			g.box(-0.5, 0.3, 2.5, 0.5, 0.9, 4.2, glass)
			if kind == "rfds":
				for sx in [-2.6, 2.6]: g.box(sx - 0.5, -0.3, -0.5, sx + 0.5, 0.5, 2.6, body)
			if kind == "seaplane":
				for sx in [-1.4, 1.4]: g.box(sx - 0.3, -2.2, -2.5, sx + 0.3, -1.8, 3.5, _c(0xd8d8d8))
	if kind in ["sedan", "taxi", "ute", "4wd", "4wd_van", "campervan", "bus"]:
		var wl := 1.8 if kind != "bus" else 4.5
		for wz in [wl, -wl]:
			for sx in [-0.95, 0.95]:
				g.box(sx - 0.15, 0.0, wz - 0.35, sx + 0.15, 0.7, wz + 0.35, tyre)
	_meshes[key] = g.to_mesh()
	return _meshes[key]

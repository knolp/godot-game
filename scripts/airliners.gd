class_name Airliners
extends Node3D
## 747s on the airways (planet.gd keeps this node): long-haul jumbos between Småland and Australia's
## cities, across the outback between Sydney and Perth, up the east coast, and one crossing high over
## the home map on its way round the world. They cruise at 10-11 km leaving contrails and come down
## low over the cities at the ends of their routes. Each is laid on the planet's true curved surface
## like the ships.
##
## Seen from the ground a cruising jet is far beyond the camera's far plane, so one that's past it but
## still above your horizon is drawn nearer and smaller by the same factor, along the same line of
## sight: it looks exactly as big as it should, a white speck with its contrail.
##
## Also the shared model (model()), used by the jumbos landing at Småland Airport (airport_traffic.gd).

const SHOW := 90000.0
const CRUISE_V := 235.0

## Made-up airlines.
const LIVERIES := [
	{"name": "SMÅLANDSFLYG", "fin": 0x1f4f8f, "band": 0x1f4f8f, "band2": 0xf0c020, "reg": "SE-LNB"},
	{"name": "KOOKABURRA", "fin": 0xc8102e, "band": 0xc8102e, "band2": 0xf4f4f0, "reg": "VH-KKB"},
	{"name": "SOUTHERN CROSS", "fin": 0x14213d, "band": 0x14213d, "band2": 0xfca311, "reg": "VH-SXA"},
	{"name": "CORAL SEA", "fin": 0x0f8b8d, "band": 0x0f8b8d, "band2": 0xff7f50, "reg": "VH-CSE"},
	{"name": "NORDLYS", "fin": 0x5b2a86, "band": 0x5b2a86, "band2": 0x2ec4b6, "reg": "SE-NLY"},
	{"name": "OUTBACK FREIGHT", "fin": 0xcc5500, "band": 0x6a3a1a, "band2": 0xcc5500, "reg": "VH-OBF", "cargo": true},
	{"name": "ÍSFLUG", "fin": 0x1c2c5c, "band": 0x1c2c5c, "band2": 0xe0b030, "reg": "TF-ISA"},
]

var planes: Array = []        # {node, pos: PackedVector3Array (true), up, cum, s, v, phase, alt}
var _t := 0.0

# ---------- routes ----------
## A waypoint's (rho, phi): w is {"home": Vector2(x, z)} on the map, {"ll": Vector2(lon, lat)} in
## Australia, or {"rp": Vector2(rho, phi)}; "alt" is its height over the sea.
static func _rp_of(w: Dictionary, ct: Continent) -> Vector2:
	if w.has("home"):
		var h: Vector2 = w.home - Planet.C
		return Vector2(h.length(), atan2(h.y, h.x))
	if w.has("ll"):
		var q := Continent.ll(w.ll.x, w.ll.y)
		var s := Planet.surface(ct.pose * ct._lay(q.x, q.y, 0.0))
		return Vector2(s[2], s[3])
	return w.rp

## A closed route, densified (straight across the map's flat circle, along rho and phi round the
## planet), heights eased between the waypoints: [true points, ups, cumulative distance].
static func route(wps: Array, ct: Continent) -> Array:
	var rp: Array = []
	var alts: Array[float] = []
	for w in wps:
		rp.append(_rp_of(w, ct))
		alts.append(float(w.alt))
	rp.append(rp[0])
	alts.append(alts[0])
	var dense: Array = []          # Vector3(rho, phi, alt)
	for i in rp.size() - 1:
		var a: Vector2 = rp[i]
		var b: Vector2 = rp[i + 1]
		var dphi := wrapf(b.y - a.y, -PI, PI)
		var flat := a.x < Planet.D0 + 3000.0 or b.x < Planet.D0 + 3000.0
		var ca := Vector2(cos(a.y), sin(a.y)) * a.x
		var cb := Vector2(cos(b.y), sin(b.y)) * b.x
		var L: float = (Planet.at(a.x, a.y)[0] as Vector3).distance_to(Planet.at(b.x, b.y)[0])
		var n := maxi(2, int(L / 500.0))
		for k in n:
			var t := float(k) / n
			var e := smoothstep(0.0, 1.0, t)
			var al := lerpf(alts[i], alts[i + 1], e)
			if flat:
				var c := ca.lerp(cb, t)
				dense.append(Vector3(c.length(), atan2(c.y, c.x), al))
			else:
				dense.append(Vector3(lerpf(a.x, b.x, t), a.y + dphi * t, al))
	var pos := PackedVector3Array()
	var ups := PackedVector3Array()
	for d in dense:
		var s := Planet.at(d.x, d.y)
		var up: Vector3 = s[1]
		pos.append((s[0] as Vector3) + up * d.z)
		ups.append(up)
	# smooth the corners a little (a few passes of neighbour averaging)
	for _k in 6:
		var p2 := pos.duplicate()
		var n := pos.size()
		for i in n:
			p2[i] = (pos[(i - 1 + n) % n] + pos[i] * 2.0 + pos[(i + 1) % n]) * 0.25
		pos = p2
	pos.append(pos[0])
	ups.append(ups[0])
	var cum := PackedFloat32Array([0.0])
	for i in range(1, pos.size()):
		cum.append(cum[i - 1] + pos[i - 1].distance_to(pos[i]))
	return [pos, ups, cum]

func setup(ct: Continent) -> void:
	process_priority = 1000          # after main has put the camera where it goes this frame
	var D0 := Planet.D0
	var H := func(x: float, z: float, a: float) -> Dictionary: return {"home": Vector2(x, z), "alt": a}
	var L := func(lon: float, lat: float, a: float) -> Dictionary: return {"ll": Vector2(lon, lat), "alt": a}
	var P := func(rho: float, phi: float, a: float) -> Dictionary: return {"rp": Vector2(rho, phi), "alt": a}
	var routes := [
		# Småland - Sydney, over Torres Strait and down the coast, back a little further out
		[[H.call(1200, 1600, 3200), P.call(D0 + 9000.0, 1.0, 9500.0), P.call(D0 + 60000.0, 1.0, 11000.0), L.call(142.2, 9.8, 10800.0),
			L.call(147.0, 17.0, 9500.0), L.call(151.3, 33.4, 2600.0), L.call(153.2, 31.0, 6500.0), L.call(152.0, 24.0, 10500.0),
			L.call(144.0, 9.2, 11500.0), P.call(D0 + 60000.0, 1.08, 11500.0), P.call(D0 + 9000.0, 1.12, 8000.0), H.call(2600, 2200, 3600)], 2, [0, 1]],
		# Småland - Perth, round North West Cape
		[[H.call(-800, 2400, 3500), P.call(D0 + 12000.0, 0.5, 10000.0), P.call(D0 + 50000.0, 0.45, 11300.0), L.call(112.8, 21.0, 10800.0),
			L.call(115.6, 31.4, 2400.0), L.call(116.6, 29.0, 7000.0), L.call(114.5, 20.0, 11000.0), P.call(D0 + 50000.0, 0.5, 10600.0),
			P.call(D0 + 12000.0, 0.58, 8000.0)], 1, [4]],
		# Småland - Darwin
		[[H.call(400, 2600, 3500), P.call(D0 + 15000.0, 0.68, 10500.0), P.call(D0 + 40000.0, 0.7, 11000.0), L.call(130.6, 11.6, 4500.0),
			L.call(131.0, 12.6, 2400.0), L.call(131.6, 11.7, 6000.0), P.call(D0 + 40000.0, 0.75, 11500.0), P.call(D0 + 15000.0, 0.74, 9000.0)], 1, [5]],
		# across the outback: Sydney - Alice - Perth, back the southern way over the Bight
		[[L.call(151.0, 33.7, 2600.0), L.call(146.0, 31.0, 10500.0), L.call(134.0, 24.4, 11000.0), L.call(122.0, 29.5, 10800.0),
			L.call(116.3, 31.8, 2500.0), L.call(120.0, 33.0, 10000.0), L.call(131.0, 31.0, 11300.0), L.call(141.0, 34.0, 11000.0),
			L.call(149.0, 34.4, 6000.0)], 2, [2, 3]],
		# up the east coast: Cairns - Brisbane - Sydney - Melbourne and back inland
		[[L.call(145.75, 16.9, 2600.0), L.call(150.5, 23.0, 10000.0), L.call(153.0, 27.4, 3500.0), L.call(151.2, 33.6, 2800.0),
			L.call(145.0, 37.6, 2500.0), L.call(147.0, 33.0, 10500.0), L.call(147.5, 22.0, 11000.0)], 1, [1]],
		# Småland - Iceland: out over the sea, down low over Hella's airstrip and Reykjavík, out north
		# round the Westfjords and home high over the ocean
		[[H.call(1200, 1600, 3200), H.call(-1800, -600, 9500.0), H.call(-5200, -1900, 5000.0), H.call(-6500, -2380, 900.0),
			H.call(-7500, -2650, 700.0), H.call(-8300, -3100, 2500.0), H.call(-7600, -4900, 8000.0), H.call(-3500, -2600, 10500.0),
			H.call(-200, 600, 7000.0)], 1, [6]],
		# round the world, high over the home map
		[[P.call(D0 + 30000.0, -0.6, 11000.0), H.call(-2500, -1800, 10500.0), H.call(2500, 2800, 10500.0), P.call(D0 + 30000.0, 2.3, 11000.0),
			P.call(D0 + 95000.0, 2.3, 11500.0), P.call(D0 + 95000.0, -0.6, 11500.0)], 2, [4, 2]],
	]
	for r in routes:
		var rt := route(r[0], ct)
		var cum: PackedFloat32Array = rt[2]
		for k in r[1]:
			var liv: Dictionary = LIVERIES[r[2][k]]
			var n := model(liv)
			n.visible = false
			add_child(n)
			planes.append({"node": n, "pos": rt[0], "up": rt[1], "cum": cum, "s": cum[cum.size() - 1] * fmod(float(k) / r[1] + 0.13 * planes.size(), 1.0), "alt": 0.0,
				"v": CRUISE_V * (0.95 + 0.1 * fmod(planes.size() * 0.37, 1.0)), "phase": planes.size() * 0.31, "liv": liv.name})

func _process(dt: float) -> void:
	# placed at the end of the frame, once the camera has gone where it goes this frame (the dev
	# cameras are put there by a deferred call too, queued before this one)
	_place.call_deferred(dt)

func _place(dt: float) -> void:
	_t += dt
	if Planet.me == null: return
	var cam := Planet.me.view_cam
	if cam == null or not cam.is_inside_tree(): return
	var cp := cam.global_position
	var me_t := Planet.Xi * cp
	var ms := Planet.surface(me_t)
	var cam_alt := maxf(2.0, (me_t - (ms[0] as Vector3)).dot(ms[1]))
	var cam_up: Vector3 = (Planet.X.basis * (ms[1] as Vector3)).normalized()
	var lim := cam.far * 0.6
	for pl in planes:
		var cum: PackedFloat32Array = pl.cum
		pl.s = fmod(pl.s + pl.v * dt, cum[cum.size() - 1])
		var T := true_xf(pl)
		var n: Node3D = pl.node
		var d := T.origin.distance_to(me_t)
		var alt: float = pl.alt
		var vis := d < SHOW and d < sqrt(2.0 * Planet.R * cam_alt) + sqrt(2.0 * Planet.R * maxf(alt, 1.0)) + 4000.0
		if vis:
			var G := Planet.X * T
			var dc := G.origin.distance_to(cp)
			if dc > lim:
				var dir := (G.origin - cp) / dc
				if dir.dot(cam_up) < 0.05: vis = false      # low over the horizon: it'd draw over the hills
				else:
					var k := lim / dc
					G = Transform3D(G.basis.scaled(Vector3.ONE * k), cp + dir * lim)
			if vis: n.global_transform = G
		n.visible = vis
		if vis:
			animate(n, _t + pl.phase, alt, alt > 7500.0)
			n.get_node("gear").visible = alt < 1200.0

## Strobes, beacons, landing lights, the contrail.
static func animate(n: Node3D, t: float, alt: float, trail: bool) -> void:
	n.get_node("strobe").visible = fmod(t, 1.3) < 0.07
	n.get_node("beacon").visible = fmod(t + 0.4, 1.0) < 0.12
	n.get_node("land").visible = alt < 3000.0
	n.get_node("trail").visible = trail

## Where a plane is, in true coordinates, banked into its turns.
func true_xf(pl: Dictionary) -> Transform3D:
	var cum: PackedFloat32Array = pl.cum
	var pos: PackedVector3Array = pl.pos
	var ups: PackedVector3Array = pl.up
	var i := _seg(cum, pl.s)
	var t: float = (pl.s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.01)
	var p := pos[i].lerp(pos[i + 1], t)
	var up := ups[i].lerp(ups[i + 1], t).normalized()
	var f := (pos[i + 1] - pos[i]).normalized()
	# the bank: how fast the track turns a little ahead
	var j := _seg(cum, fmod(pl.s + 1500.0, cum[cum.size() - 1]))
	var f2 := (pos[j + 1] - pos[j]).normalized()
	var fh := (f - up * f.dot(up)).normalized()
	var f2h := (f2 - up * f2.dot(up)).normalized()
	var turn := asin(clampf(fh.cross(f2h).dot(up), -1.0, 1.0)) / 1500.0
	var bank := clampf(atan(pl.v * pl.v * turn / 9.8), -0.45, 0.45)
	var s0 := Planet.surface(p)
	pl.alt = (p - (s0[0] as Vector3)).dot(s0[1])
	var side := up.cross(f).normalized()
	var u2 := f.cross(side).normalized()
	var bas := Basis(side, u2, f).orthonormalized() * Basis(Vector3.BACK, -bank)
	return Transform3D(bas, p)

static func _seg(cum: PackedFloat32Array, s: float) -> int:
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= s: lo = mid
		else: hi = mid
	return lo

# ---------- the model ----------
static var _mats := {}

static func _mat(kind: String) -> Material:
	if _mats.has(kind): return _mats[kind]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	# no fog: up there you're looking through thin air, and a jet 10 km up is still a crisp white speck
	m.disable_fog = true
	match kind:
		"body":
			m.roughness = 0.45
			m.metallic = 0.15
		"lamp":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"trail":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color = Color(1, 1, 1, 1)
	_mats[kind] = m
	return m

static func _lathe(g: GeoBuilder, st: Array, segs: int, col: Color, off := Vector3.ZERO, squash := 1.0) -> void:
	for k in st.size() - 1:
		var a: Array = st[k]
		var b: Array = st[k + 1]
		var za: float = a[0]
		var ra: float = a[1]
		var ya: float = a[2]
		var zb: float = b[0]
		var rb: float = b[1]
		var yb: float = b[2]
		for i in segs:
			var t0 := TAU * i / segs
			var t1 := TAU * (i + 1) / segs
			var p00 := off + Vector3(cos(t0) * ra, ya + sin(t0) * ra * squash, za)
			var p01 := off + Vector3(cos(t1) * ra, ya + sin(t1) * ra * squash, za)
			var p10 := off + Vector3(cos(t0) * rb, yb + sin(t0) * rb * squash, zb)
			var p11 := off + Vector3(cos(t1) * rb, yb + sin(t1) * rb * squash, zb)
			var n0 := Vector3(cos(t0), sin(t0), 0)
			var n1 := Vector3(cos(t1), sin(t1), 0)
			var o := n0 + n1
			if p00.distance_to(p01) > 0.001: g.smooth_tri(p00, p11, p01, n0, n1, n1, o, col)
			if p10.distance_to(p11) > 0.001: g.smooth_tri(p00, p10, p11, n0, n0, n1, o, col)

static func _surface(g: GeoBuilder, root_le: Vector3, root_c: float, root_t: float, tip_le: Vector3, tip_c: float, tip_t: float, col: Color, vertical := false) -> void:
	var up := Vector3.RIGHT if vertical else Vector3.UP
	var r := [root_le, root_le + Vector3(0, 0, -root_c * 0.3) + up * root_t * 0.5, root_le + Vector3(0, 0, -root_c), root_le + Vector3(0, 0, -root_c * 0.3) - up * root_t * 0.5]
	var t := [tip_le, tip_le + Vector3(0, 0, -tip_c * 0.3) + up * tip_t * 0.5, tip_le + Vector3(0, 0, -tip_c), tip_le + Vector3(0, 0, -tip_c * 0.3) - up * tip_t * 0.5]
	var cen := Vector3.ZERO
	for v in r + t: cen += v
	cen /= 8.0
	for k in 4:
		var q := [r[k], r[(k + 1) % 4], t[(k + 1) % 4], t[k]]
		var qc: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
		g.face(q, qc - cen, col)
	g.face(r, (r[0] + r[2]) * 0.5 - cen, col)
	g.face(t, (t[0] + t[2]) * 0.5 - cen, col)

static func _bx(g: GeoBuilder, c: Vector3, s: Vector3, col: Color) -> void:
	g.box(c.x - s.x * 0.5, c.y - s.y * 0.5, c.z - s.z * 0.5, c.x + s.x * 0.5, c.y + s.y * 0.5, c.z + s.z * 0.5, col)

## A jumbo in a livery: the body as one mesh; the gear, lamps and contrail as their own children
## ("gear", "nav", "strobe", "beacon", "land", "trail"). Forward is +Z, origin on the ground under
## the main gear (gear down), as for the player's jumbo.
static func model(liv: Dictionary) -> Node3D:
	var root := Node3D.new()
	var g := GeoBuilder.new()
	var white := City.col(0xf2f2ee)
	var belly := City.col(0xc9ccd0)
	var grey := City.col(0x8c9096)
	var dark := City.col(0x23262b)
	var glass := City.col(0x141a22)
	var fin := City.col(liv.fin)
	var band := City.col(liv.band)
	var band2 := City.col(liv.band2)
	var cargo: bool = liv.get("cargo", false)
	var Y := 5.6
	_lathe(g, [[-35.0, 0.25, Y + 2.3], [-31.0, 1.2, Y + 1.7], [-26.0, 2.4, Y + 0.9], [-21.0, 3.1, Y + 0.2], [-16.0, 3.25, Y],
		[22.0, 3.25, Y], [26.0, 3.15, Y - 0.05], [29.5, 2.8, Y - 0.2], [32.0, 2.2, Y - 0.45], [34.0, 1.4, Y - 0.7], [35.3, 0.5, Y - 0.9], [35.7, 0.05, Y - 1.0]], 14, white)
	_lathe(g, [[6.0, 0.3, Y + 2.6], [9.0, 1.6, Y + 2.3], [13.0, 2.2, Y + 2.0], [24.0, 2.25, Y + 2.0], [28.0, 2.1, Y + 1.85], [31.0, 1.6, Y + 1.5], [33.0, 0.9, Y + 1.0], [34.0, 0.2, Y + 0.6]], 10, white, Vector3.ZERO, 0.85)
	_bx(g, Vector3(0, Y - 0.6, 3.0), Vector3(6.56, 0.55, 46.0), band)
	_bx(g, Vector3(0, Y - 0.2, 3.0), Vector3(6.58, 0.16, 46.0), band2)
	_bx(g, Vector3(0, Y - 3.05, 2.0), Vector3(4.6, 0.5, 30.0), belly)
	if not cargo:
		_bx(g, Vector3(0, Y + 0.65, 3.0), Vector3(6.54, 0.3, 42.0), glass)
		_bx(g, Vector3(0, Y + 2.85, 20.5), Vector3(4.3, 0.26, 13.0), glass)
	for sx in [-1.0, 1.0]:
		_bx(g, Vector3(sx * 0.9, Y + 2.55, 31.3), Vector3(1.4, 0.5, 0.9), glass)
	# wings, engines on pylons, the tail
	for sx in [-1.0, 1.0]:
		_surface(g, Vector3(sx * 2.6, Y - 2.0, 6.0), 14.0, 1.6, Vector3(sx * 32.0, Y + 0.9, -14.5), 3.8, 0.35, white)
		for ex in [11.5, 20.5]:
			var tt := clampf((ex - 2.6) / 29.4, 0.0, 1.0)
			var le := Vector3(ex, lerpf(Y - 2.0, Y + 0.9, tt), lerpf(6.0, -14.5, tt))
			var c := Vector3(sx * ex, le.y - 2.2, le.z + 2.2)
			_lathe(g, [[-3.2, 0.7, 0.0], [-1.5, 1.25, 0.0], [1.6, 1.45, 0.0], [3.0, 1.38, 0.0], [3.2, 1.2, 0.0]], 10, grey, c)
			_bx(g, c + Vector3(0, 0, 3.22), Vector3(2.3, 2.3, 0.06), dark)
			_bx(g, Vector3(sx * ex, le.y - 1.1, le.z - 0.2), Vector3(0.45, 1.6, 5.0), white)
	_surface(g, Vector3(0, Y + 2.5, -22.5), 11.0, 0.9, Vector3(0, Y + 19.5, -33.0), 4.2, 0.3, fin, true)
	for sx in [-1.0, 1.0]:
		_surface(g, Vector3(sx * 1.0, Y + 1.4, -27.0), 7.0, 0.6, Vector3(sx * 11.0, Y + 2.4, -33.5), 2.6, 0.2, white)
	var body := MeshInstance3D.new()
	body.mesh = g.to_mesh()
	body.material_override = _mat("body")
	body.name = "body"
	root.add_child(body)
	# the gear
	var gg := GeoBuilder.new()
	for gp in [[0.0, 26.0, 0.5], [2.0, 1.5, 1.0], [-2.0, 1.5, 1.0], [5.4, -1.5, 1.0], [-5.4, -1.5, 1.0]]:
		var gx: float = gp[0]
		var gz: float = gp[1]
		_bx(gg, Vector3(gx, 2.1, gz), Vector3(0.35, 3.0, 0.35), grey)
		var pairs: Array = [0.0] if gp[2] < 1.0 else [1.2, -1.2]
		for pz in pairs:
			_bx(gg, Vector3(gx, 0.62, gz + pz), Vector3(1.4, 1.24, 1.24), dark)
	var gear := MeshInstance3D.new()
	gear.mesh = gg.to_mesh()
	gear.material_override = _mat("body")
	gear.name = "gear"
	root.add_child(gear)
	# the lamps
	var lamp := func(nm: String, pts: Array, col: Color, sz: float) -> void:
		var lg := GeoBuilder.new()
		for p in pts: _bx(lg, p, Vector3.ONE * sz, col)
		var mi := MeshInstance3D.new()
		mi.mesh = lg.to_mesh()
		mi.material_override = _mat("lamp")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = nm
		root.add_child(mi)
	var navg := GeoBuilder.new()
	_bx(navg, Vector3(32.2, Y + 0.95, -15.0), Vector3.ONE * 0.6, Color(1.0, 0.1, 0.1))
	_bx(navg, Vector3(-32.2, Y + 0.95, -15.0), Vector3.ONE * 0.6, Color(0.1, 1.0, 0.2))
	_bx(navg, Vector3(0, Y + 2.3, -35.3), Vector3.ONE * 0.5, Color(1, 1, 1))
	var nav := MeshInstance3D.new()
	nav.mesh = navg.to_mesh()
	nav.material_override = _mat("lamp")
	nav.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nav.name = "nav"
	root.add_child(nav)
	lamp.call("strobe", [Vector3(32.4, Y + 0.95, -15.6), Vector3(-32.4, Y + 0.95, -15.6), Vector3(0, Y + 2.3, -35.6)], Color(1.6, 1.6, 1.6), 1.1)
	lamp.call("beacon", [Vector3(0, Y + 3.5, 0.0), Vector3(0, Y - 3.4, 4.0)], Color(1.4, 0.15, 0.05), 0.9)
	lamp.call("land", [Vector3(4.0, Y - 2.1, 8.2), Vector3(-4.0, Y - 2.1, 8.2), Vector3(0, 3.6, 26.4)], Color(1.6, 1.55, 1.4), 0.9)
	# the contrail: four ribbons back from the engines, each a cross so it shows from any side
	var tr := MeshInstance3D.new()
	tr.mesh = _trail_mesh(Y)
	tr.material_override = _mat("trail")
	tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tr.name = "trail"
	tr.visible = false
	root.add_child(tr)
	# the airline's name
	for sx in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = liv.name
		l.font_size = 150
		l.pixel_size = 0.012
		l.modulate = City.hexc(liv.band)
		l.outline_size = 0
		l.position = Vector3(sx * 2.4, Y + 2.9 if not cargo else Y + 1.6, 12.0)
		l.rotation.y = PI / 2 * sx
		l.visibility_range_end = 700.0
		root.add_child(l)
	return root

static var _trail: ArrayMesh

static func _trail_mesh(Y: float) -> ArrayMesh:
	if _trail: return _trail
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var steps := [[-40.0, 0.3, 0.0], [-90.0, 0.6, 0.7], [-300.0, 2.0, 0.65], [-900.0, 9.0, 0.5], [-1800.0, 28.0, 0.3], [-3000.0, 55.0, 0.0]]
	for ex in [-20.5, -11.5, 11.5, 20.5]:
		var c := Vector3(ex, Y - 2.0, 0.0)
		for axis in [Vector3.RIGHT, Vector3.UP]:
			var base := verts.size()
			for st in steps:
				var z: float = st[0]
				var w: float = st[1]
				var a: float = st[2]
				verts.append(c + Vector3(0, 0, z) - axis * w)
				verts.append(c + Vector3(0, 0, z) + axis * w)
				cols.append(Color(1, 1, 1, a))
				cols.append(Color(1, 1, 1, a))
			for k in steps.size() - 1:
				var i0 := base + k * 2
				for q in [i0, i0 + 1, i0 + 3, i0, i0 + 3, i0 + 2]: idx.append(q)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	_trail = ArrayMesh.new()
	_trail.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _trail

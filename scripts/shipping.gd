class_name Shipping
extends Node3D
## Ships on the planet's sea lanes (planet.gd keeps this node): container ships, tankers and a bulk
## carrier on the trading routes between the home waters and Australia's ports, round its coasts
## (Torres Strait, down the Reef to Sydney, round North West Cape to Perth), out to the islands;
## a cruise ship touring them; trawlers and yachts nearer the coasts. Each sails its route at its
## own speed, laid on the sea's true curved surface, moving into the chart like everything else;
## only those near you are shown.

const SHOW := 18000.0

var ships: Array = []         # {node, route: PackedVector2Array of (rho, phi), cum, s, v, bob}
var _t := 0.0

static func _rp(t: Vector3) -> Vector2:
	var s := Planet.surface(t)
	return Vector2(s[2], s[3])

## A route: waypoints as (rho, phi) or as continent points (Vector2 lon/lat in a Vector3 with z = 1),
## densified so the ship follows the planet's surface.
func _route(pts: Array, ct: Continent) -> Array:
	var rp: Array = []
	for p in pts:
		if p is Vector3 and ct:
			var q := Continent.ll(p.x, p.y)
			rp.append(_rp(ct.pose * ct._lay(q.x, q.y, 0.0)))
		else:
			rp.append(p)
	var dense := PackedVector2Array()
	for i in rp.size() - 1:
		var a: Vector2 = rp[i]
		var b: Vector2 = rp[i + 1]
		var dphi := wrapf(b.y - a.y, -PI, PI)
		var L: float = (Planet.at(a.x, a.y)[0] as Vector3).distance_to(Planet.at(b.x, b.y)[0])
		var n := maxi(2, int(L / 400.0))
		for k in n:
			var t := float(k) / n
			dense.append(Vector2(lerpf(a.x, b.x, t), a.y + dphi * t))
	dense.append(rp[rp.size() - 1])
	var cum := PackedFloat32Array([0.0])
	for i in range(1, dense.size()):
		cum.append(cum[i - 1] + (Planet.at(dense[i - 1].x, dense[i - 1].y)[0] as Vector3).distance_to(Planet.at(dense[i].x, dense[i].y)[0]))
	return [dense, cum]

func setup(ct: Continent) -> void:
	var D0 := Planet.D0
	var home_n := Vector2(D0 + 600.0, 0.55)
	var home_e := Vector2(D0 + 600.0, 1.2)
	var home_s := Vector2(D0 + 700.0, 2.2)
	# continent points: Vector3(lon, lat, 1)
	var darwin := Vector3(130.6, 11.6, 1)
	var torres := Vector3(142.2, 9.6, 1)
	var cairns := Vector3(147.4, 16.2, 1)
	var reef_s := Vector3(154.6, 24.5, 1)
	var brisbane := Vector3(154.3, 27.6, 1)
	var sydney := Vector3(152.3, 33.95, 1)
	var bass := Vector3(147.0, 40.0, 1)
	var bight := Vector3(131.0, 33.6, 1)
	var leeuwin := Vector3(114.2, 35.2, 1)
	var perth := Vector3(114.9, 31.95, 1)
	var nwcape := Vector3(112.6, 21.5, 1)
	var broome := Vector3(120.8, 17.5, 1)
	var routes := {
		"home-darwin": [home_n, Vector2(D0 + 40000.0, 0.7), darwin],
		"home-sydney": [home_e, Vector2(D0 + 60000.0, 1.0), torres, cairns, reef_s, brisbane, sydney],
		"home-perth": [home_n, Vector2(D0 + 50000.0, 0.45), nwcape, perth],
		"coast-west": [perth, nwcape, broome, darwin],
		"coast-south": [perth, leeuwin, bight, bass, sydney],
		"home-islands": [home_s, Vector2(D0 + 14000.0, -0.8), Vector2(D0 + 31000.0, -2.3), Vector2(D0 + 54000.0, 0.55), home_n],
	}
	var R := Rng.new(88)
	var plan := [
		["home-darwin", "container", 3], ["home-sydney", "container", 3], ["home-perth", "tanker", 2], ["home-sydney", "bulk", 1],
		["coast-west", "container", 1], ["coast-south", "tanker", 1], ["coast-south", "container", 1], ["home-islands", "cruise", 1],
		["home-darwin", "tanker", 1],
	]
	for p in plan:
		var r := _route(routes[p[0]], ct)
		for k in p[2]:
			_add(p[1], r, R.next(), 14.0 + R.next() * 4.0, R)
	# trawlers and yachts in nearer waters
	var near := [[home_n, Vector2(D0 + 2500.0, 0.3), Vector2(D0 + 3000.0, 0.9), home_n],
		[home_e, Vector2(D0 + 2200.0, 1.5), Vector2(D0 + 1800.0, 1.9), home_e],
		[cairns, Vector3(149.5, 18.6, 1), Vector3(147.8, 18.0, 1), cairns],
		[Vector3(153.9, 26.0, 1), Vector3(154.2, 28.6, 1), Vector3(153.9, 26.0, 1)],
		[Vector3(114.4, 30.6, 1), Vector3(114.2, 33.0, 1), Vector3(114.4, 30.6, 1)]]
	for k in near.size():
		var r := _route(near[k], ct)
		_add("trawler", r, R.next(), 6.0, R)
		_add("yacht", r, R.next(), 4.5, R)

func _add(kind: String, r: Array, at: float, v: float, R: Rng) -> void:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(kind, R)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	mi.material_override = m
	n.add_child(mi)
	n.visible = false
	add_child(n)
	var cum: PackedFloat32Array = r[1]
	ships.append({"node": n, "route": r[0], "cum": cum, "s": at * cum[cum.size() - 1], "v": v, "bob": R.next() * TAU, "kind": kind})

func _process(dt: float) -> void:
	_t += dt
	if Planet.me == null: return
	var me: Vector3 = Planet.me.focus_true
	for sh in ships:
		var cum: PackedFloat32Array = sh.cum
		sh.s = fmod(sh.s + sh.v * dt, cum[cum.size() - 1])
		var T := true_xf(sh)
		var n: Node3D = sh.node
		var near := T.origin.distance_to(me) < SHOW
		n.visible = near
		if near: n.global_transform = Planet.X * T

## Where a ship is, in true coordinates, rocking gently on the sea.
func true_xf(sh: Dictionary) -> Transform3D:
	var cum: PackedFloat32Array = sh.cum
	var rt: PackedVector2Array = sh.route
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= sh.s: lo = mid
		else: hi = mid
	var t: float = (sh.s - cum[lo]) / maxf(cum[hi] - cum[lo], 0.01)
	var a := Planet.at(rt[lo].x, rt[lo].y)
	var b := Planet.at(rt[hi].x, rt[hi].y)
	var p: Vector3 = (a[0] as Vector3).lerp(b[0], t)
	var up: Vector3 = ((a[1] as Vector3).lerp(b[1], t)).normalized()
	var f: Vector3 = ((b[0] as Vector3) - (a[0] as Vector3))
	f = (f - up * f.dot(up)).normalized()
	var roll := sin(_t * 0.7 + sh.bob) * (0.02 if sh.kind in ["yacht", "trawler"] else 0.006)
	var bas := Basis(up.cross(f), up, f).orthonormalized() * Basis(Vector3.BACK, roll)
	return Transform3D(bas, p + up * (sin(_t * 0.9 + sh.bob) * 0.25 - 0.4))

# ---------- the ships ----------
func _mesh(kind: String, R: Rng) -> ArrayMesh:
	var g := GeoBuilder.new()
	var c := func(h: int) -> Color: return City.col(h)
	match kind:
		"container", "bulk", "tanker":
			var L := 170.0 if kind == "container" else 150.0
			var W := 14.0
			var hull: Color = [c.call(0x1c3a5a), c.call(0x8a1c1c), c.call(0x22262a), c.call(0x2a5a3a)][int(R.next() * 4)] if kind != "tanker" else c.call(0x8a2a1c)
			g.box(-W, -6.0, -L * 0.5, W, 4.0, L * 0.38, hull)
			g.box(-W * 0.7, -6.0, L * 0.38, W * 0.7, 4.0, L * 0.47, hull)          # the bow, narrowing
			g.box(-W * 0.35, -5.0, L * 0.47, W * 0.35, 4.0, L * 0.5, hull)
			g.box(-W - 0.05, -6.0, -L * 0.5, W + 0.05, -3.5, L * 0.47, c.call(0x9a2a20))   # red below the line
			g.box(-W + 0.5, 4.0, -L * 0.5, W - 0.5, 4.6, L * 0.44, c.call(0x6a6e72))       # the deck
			# the bridge and accommodation, aft
			g.box(-W + 1.0, 4.6, -L * 0.5 + 4.0, W - 1.0, 22.0, -L * 0.5 + 18.0, c.call(0xeeeeea))
			g.box(-W - 1.5, 20.0, -L * 0.5 + 12.0, W + 1.5, 23.0, -L * 0.5 + 18.0, c.call(0xeeeeea))
			g.box(-2.0, 22.0, -L * 0.5 + 6.0, 2.0, 30.0, -L * 0.5 + 10.0, hull)          # funnel
			if kind == "container":
				var cols := [0xc0392b, 0x2e86c1, 0xf1c40f, 0x27ae60, 0xe67e22, 0x8e44ad, 0xdcdcdc, 0x1abc9c, 0x34495e]
				var z := -L * 0.5 + 22.0
				while z < L * 0.4:
					var hgt := 2 + int(R.next() * 4)
					for row in 5:
						var x := -W + 1.5 + row * 5.3
						for lv in hgt:
							g.box(x, 4.6 + lv * 2.6, z, x + 5.0, 4.6 + lv * 2.6 + 2.5, z + 12.0, c.call(cols[int(R.next() * cols.size())]))
					z += 12.6
			elif kind == "tanker":
				g.box(-0.8, 4.6, -L * 0.5 + 22.0, 0.8, 6.5, L * 0.42, c.call(0x9aa0a6))     # the pipe run
				for k in 6: g.box(-W + 2.0, 4.6, -L * 0.5 + 30.0 + k * 18.0, W - 2.0, 5.4, -L * 0.5 + 31.0 + k * 18.0, c.call(0x9aa0a6))
			else:
				for k in 6: g.box(-W + 2.0, 4.6, -L * 0.5 + 24.0 + k * 19.0, W - 2.0, 6.8, -L * 0.5 + 40.0 + k * 19.0, c.call(0x5a5e62))
				for k in 4: g.box(-0.6, 4.6, -L * 0.5 + 33.0 + k * 28.0, 0.6, 20.0, -L * 0.5 + 34.2 + k * 28.0, c.call(0xe0b020))   # cranes
		"cruise":
			var L := 200.0
			var W := 15.0
			g.box(-W, -6.0, -L * 0.5, W, 8.0, L * 0.4, c.call(0x1a2a4a))
			g.box(-W * 0.6, -6.0, L * 0.4, W * 0.6, 8.0, L * 0.5, c.call(0x1a2a4a))
			for lv in 7:
				var inset := 1.0 + lv * 0.4
				g.box(-W + inset, 8.0 + lv * 3.0, -L * 0.45 + lv * 3.0, W - inset, 11.0 + lv * 3.0, L * 0.34 - lv * 4.0, c.call(0xf4f4f2))
				g.box(-W + inset - 0.05, 9.0 + lv * 3.0, -L * 0.45 + lv * 3.0, W - inset + 0.05, 10.0 + lv * 3.0, L * 0.34 - lv * 4.0, c.call(0x22303c))
			g.box(-3.0, 29.0, -L * 0.25, 3.0, 38.0, -L * 0.25 + 12.0, c.call(0xc0392b))
			g.box(-6.0, 29.0, 0.0, 6.0, 29.5, 20.0, c.call(0x3fb0d8))           # a pool on top
		"trawler":
			g.box(-3.5, -1.5, -11.0, 3.5, 2.0, 9.0, c.call(0x2a5a8a))
			g.box(-2.0, -1.0, 9.0, 2.0, 2.0, 12.0, c.call(0x2a5a8a))
			g.box(-2.5, 2.0, 2.0, 2.5, 6.0, 7.0, c.call(0xeeeeea))
			g.box(-0.2, 2.0, -8.0, 0.2, 11.0, -7.6, c.call(0x8a8a8a))
			g.box(-4.0, 9.0, -8.0, 4.0, 9.3, -7.6, c.call(0x8a8a8a))
		"yacht":
			g.box(-1.6, -0.8, -5.0, 1.6, 0.8, 4.0, c.call(0xf4f4f2))
			g.box(-0.8, -0.5, 4.0, 0.8, 0.8, 5.5, c.call(0xf4f4f2))
			g.box(-0.08, 0.8, -0.5, 0.08, 14.0, -0.2, c.call(0xc8ccd0))
			g.face([Vector3(0, 1.4, -0.4), Vector3(0, 13.5, -0.4), Vector3(0, 1.4, -4.6)], Vector3.RIGHT, c.call(0xfafafa))
			g.face([Vector3(0, 1.4, 0.0), Vector3(0, 12.0, 0.0), Vector3(0, 1.4, 4.6)], Vector3.RIGHT, c.call(0xeaeaea))
	return g.to_mesh()

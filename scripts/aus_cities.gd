class_name AusCities
extends RefCounted
## The Australian cities grown out from their centres (continent.gd): a grid of streets, every fourth
## an arterial, spreading until it meets the water or its ragged edge; houses along the streets (red
## tile and corrugated iron roofs, brick and weatherboard), towers in the middle, parks, and each
## city's landmarks. Built in the city's own flat site frame, with the ground's height sampled once
## on a grid (the planet curves away under a big city, so it isn't flat). Every building is also
## registered with the continent as solid, for cars, you and aircraft.

var ct: Continent
var n: Node3D
var g: GeoBuilder
var xf: Transform3D
var hx0 := 0.0
var hstep := 30.0
var hn := 0
var H := PackedFloat32Array()      # the ground's height in the site's frame (it curves away)
var HA := PackedFloat32Array()     # its height over the sea
var R := 1000.0
var noise := FastNoiseLite.new()
var rng: Rng
# site -> continent, an affine fit (good to a few decimetres across a city)
var o2 := Vector2.ZERO
var ax := Vector2.RIGHT
var az := Vector2.DOWN
var streets := 0
var segs: Array = []           # the streets: [a, b, arterial] in the site's frame
var adj := {}                  # Vector2i (grid point) -> [neighbouring points]
var spacing := 100.0
var houses := 0

func _init(c: Continent, node: Node3D, builder: GeoBuilder, radius: float, seed: int) -> void:
	ct = c
	n = node
	g = builder
	xf = node.transform
	R = radius
	rng = Rng.new(seed)
	noise.seed = seed
	noise.frequency = 1.6
	# the ground, every 30 m over the city's square
	hx0 = -R - 90.0
	hn = int((2.0 * R + 180.0) / hstep) + 1
	H.resize(hn * hn)
	HA.resize(hn * hn)
	var inv := xf.affine_inverse()
	for j in hn:
		for i in hn:
			var lc := ct.local(ct.pose * (xf * Vector3(hx0 + i * hstep, 0.0, hx0 + j * hstep)))
			var h := ct.height(lc.x, lc.y)
			HA[j * hn + i] = h
			H[j * hn + i] = (inv * ct._lay(lc.x, lc.y, h)).y
	var c0 := ct.local(ct.pose * (xf * Vector3.ZERO))
	var cx := ct.local(ct.pose * (xf * Vector3(100, 0, 0)))
	var cz := ct.local(ct.pose * (xf * Vector3(0, 0, 100)))
	o2 = c0
	ax = (cx - c0) / 100.0
	az = (cz - c0) / 100.0

## The ground at (x, z) of the site.
func hq(x: float, z: float) -> float:
	var fx := clampf((x - hx0) / hstep, 0.0, hn - 1.001)
	var fz := clampf((z - hx0) / hstep, 0.0, hn - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	return lerpf(lerpf(H[j * hn + i], H[j * hn + i + 1], u), lerpf(H[(j + 1) * hn + i], H[(j + 1) * hn + i + 1], u), v)

func to_cont(x: float, z: float) -> Vector2: return o2 + ax * x + az * z

## The sea's level at (x, z) of the site (it curves away with the ground).
func sea(x: float, z: float) -> float:
	var fx := clampf((x - hx0) / hstep, 0.0, hn - 1.001)
	var fz := clampf((z - hx0) / hstep, 0.0, hn - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	var d := func(k: int) -> float: return H[k] - HA[k]
	return lerpf(lerpf(d.call(j * hn + i), d.call(j * hn + i + 1), u), lerpf(d.call((j + 1) * hn + i), d.call((j + 1) * hn + i + 1), u), v)

## The other way: a point of the continent in the site's frame.
func from_cont(c: Vector2) -> Vector2:
	var d := c - o2
	var det := ax.x * az.y - az.x * ax.y
	return Vector2((d.x * az.y - az.x * d.y) / det, (ax.x * d.y - d.x * ax.y) / det)

func land(x: float, z: float) -> bool:
	var fx := clampf((x - hx0) / hstep, 0.0, hn - 1.001)
	var fz := clampf((z - hx0) / hstep, 0.0, hn - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	return lerpf(lerpf(HA[j * hn + i], HA[j * hn + i + 1], u), lerpf(HA[(j + 1) * hn + i], HA[(j + 1) * hn + i + 1], u), v) > 1.5

## Inside the city's ragged edge, on dry land.
func in_city(x: float, z: float, k := 1.0) -> bool:
	var r := Vector2(x, z).length()
	var a := atan2(z, x)
	var edge := R * k * (0.72 + 0.28 * (0.5 + 0.5 * noise.get_noise_2d(cos(a), sin(a))))
	return r < edge and land(x, z)

## A building: drawn as a box (with a roof if asked) and registered as solid.
func solid(x0: float, z0: float, x1: float, z1: float, y: float, h: float, wall: Color, roof := Color(0, 0, 0, 0), gable := 0.0) -> void:
	g.box(x0, y - 1.0, z0, x1, y + h, z1, wall)
	if gable > 0.0:
		g.gable(x0 - 0.5, z0 - 0.5, x1 + 0.5, z1 + 0.5, y + h, gable, 0.4, roof, wall, (x1 - x0) > (z1 - z0))
	elif roof.a > 0.0:
		g.box(x0 - 0.3, y + h, z0 - 0.3, x1 + 0.3, y + h + 0.4, z1 + 0.3, roof)
	var c := to_cont((x0 + x1) * 0.5, (z0 + z1) * 0.5)
	ct.add_solid(c, Vector2((x1 - x0) * 0.5, (z1 - z0) * 0.5), h + gable)

## Register a box someone else drew as solid.
func solid_only(x0: float, z0: float, x1: float, z1: float, h: float) -> void:
	ct.add_solid(to_cont((x0 + x1) * 0.5, (z0 + z1) * 0.5), Vector2(absf(x1 - x0) * 0.5, absf(z1 - z0) * 0.5), h)

## A flat ribbon from a to b on the ground, w wide, lifted a little.
func ribbon(a: Vector2, b: Vector2, w: float, lift: float, c: Color) -> void:
	var L := a.distance_to(b)
	if L < 0.5: return
	var d := (b - a) / L
	var s := Vector2(-d.y, d.x) * w * 0.5
	var k := maxi(1, int(ceil(L / 18.0)))
	for i in k:
		var p0 := a + d * (L * i / k)
		var p1 := a + d * (L * (i + 1) / k)
		g.face([Vector3(p0.x + s.x, hq(p0.x + s.x, p0.y + s.y) + lift, p0.y + s.y), Vector3(p1.x + s.x, hq(p1.x + s.x, p1.y + s.y) + lift, p1.y + s.y),
			Vector3(p1.x - s.x, hq(p1.x - s.x, p1.y - s.y) + lift, p1.y - s.y), Vector3(p0.x - s.x, hq(p0.x - s.x, p0.y - s.y) + lift, p0.y - s.y)], Vector3.UP, c)

## The streets and houses. cbd: radius of towers; style: "suburb" (tile roofs), "tropical" (raised
## houses, iron roofs), "outback" (low, iron roofs, wide streets).
func grow(spacing: float, cbd_c: Vector2, cbd: float, style: String, keep_out: Array = []) -> void:
	var asphalt := City.col(0x3a3b3d)
	var art := City.col(0x333436)
	var white := City.col(0xe8e6dc)
	var m := int(R / spacing) + 1
	var blocked := func(p: Vector2) -> bool:
		for k in keep_out:
			if p.distance_to(k[0]) < k[1]: return true
		# off the highway coming through
		var q := to_cont(p.x, p.y)
		return ct.road_d(q.x, q.y) < 24.0
	var segs := []      # [a, b, arterial]
	for i in range(-m, m + 1):
		for j in range(-m, m):
			for dir in 2:
				var a := Vector2(i * spacing, j * spacing) if dir == 0 else Vector2(j * spacing, i * spacing)
				var b := a + (Vector2(0, spacing) if dir == 0 else Vector2(spacing, 0))
				var mid := (a + b) * 0.5
				if not (in_city(a.x, a.y) and in_city(b.x, b.y) and in_city(mid.x, mid.y)): continue
				if not (land(a.lerp(b, 0.25).x, a.lerp(b, 0.25).y) and land(a.lerp(b, 0.75).x, a.lerp(b, 0.75).y)): continue
				if blocked.call(mid): continue
				segs.append([a, b, i % 4 == 0])
	self.segs = segs
	self.spacing = spacing
	for sg in segs:
		for e in [[sg[0], sg[1]], [sg[1], sg[0]]]:
			var k := Vector2i(roundi((e[0] as Vector2).x / spacing), roundi((e[0] as Vector2).y / spacing))
			if not adj.has(k): adj[k] = []
			adj[k].append(e[1])
	for sg in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		if sg[2]:
			ribbon(a, b, 13.0, 0.22, art)
			# a broken centre line
			var d := (b - a).normalized()
			var t := 4.0
			while t < spacing - 6.0:
				ribbon(a + d * t, a + d * (t + 5.0), 0.25, 0.26, white)
				t += 11.0
		else:
			ribbon(a, b, 8.0, 0.18, asphalt)
		streets += 1
	# houses along the streets, towers in the middle
	var roofs := [City.col(0xa84a30), City.col(0x9a3e28), City.col(0x7a7f84), City.col(0x8a9096), City.col(0x5a6a5a)]
	var walls := [City.col(0xb8704a), City.col(0xe8dcc0), City.col(0xf0ece0), City.col(0xc89a70), City.col(0xd8c8a8)]
	var glass := [City.col(0x5f7a8c), City.col(0x7a8e9a), City.col(0x46586a), City.col(0x9aa6ae), City.col(0xc8c2b4), City.col(0x8a7a6a)]
	for sg in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var art_road: bool = sg[2]
		var d := (b - a).normalized()
		var side := Vector2(-d.y, d.x)
		var hw := 6.5 if art_road else 4.0
		var t := 14.0
		while t < spacing - 14.0:
			for sd in [-1.0, 1.0]:
				var p := a + d * t
				var r := p.distance_to(cbd_c)
				if r < cbd:
					# the middle: towers, taller toward the centre
					if rng.next() > 0.7: continue
					var c: Vector2 = p + side * sd * (hw + 14.0)
					if not land(c.x, c.y) or blocked.call(c): continue
					var w := 8.0 + rng.next() * 7.0
					var hh := 18.0 + pow(rng.next(), 1.5) * 140.0 * (1.0 - r / cbd)
					solid(c.x - w, c.y - w, c.x + w, c.y + w, hq(c.x, c.y), hh, glass[int(rng.next() * glass.size())], City.col(0x50555c))
					houses += 1
				else:
					if rng.next() > (0.45 if art_road else 0.72): continue
					var c: Vector2 = p + side * sd * (hw + 9.0)
					if not land(c.x, c.y) or blocked.call(c) or not in_city(c.x, c.y, 1.02): continue
					var cy := hq(c.x, c.y)
					var ww := 5.0 + rng.next() * 2.5
					var dd := 5.5 + rng.next() * 2.0
					var hx := ww if absf(d.x) > 0.5 else dd
					var hz := dd if absf(d.x) > 0.5 else ww
					var wall: Color = walls[int(rng.next() * walls.size())]
					var roof: Color = roofs[int(rng.next() * (2 if style == "suburb" else roofs.size()))] if style != "outback" else roofs[2 + int(rng.next() * 3)]
					var lift := 1.4 if style == "tropical" else 0.0
					if lift > 0.0:
						for px in [-hx + 0.4, hx - 0.4]:
							for pz in [-hz + 0.4, hz - 0.4]:
								g.box(c.x + px - 0.15, cy - 0.5, c.y + pz - 0.15, c.x + px + 0.15, cy + lift, c.y + pz + 0.15, City.col(0x8a8a8a))
					solid(c.x - hx, c.y - hz, c.x + hx, c.y + hz, cy + lift, 3.0, wall, roof, 2.0 if style != "outback" else 1.0)
					# the back-yard: a pool now and then, a gum tree or a palm
					var yard: Vector2 = c + side * sd * 11.0
					if land(yard.x, yard.y) and rng.next() < 0.35:
						var yy := hq(yard.x, yard.y)
						if rng.next() < 0.4:
							g.box(yard.x - 2.5, yy - 0.2, yard.y - 1.5, yard.x + 2.5, yy + 0.06, yard.y + 1.5, City.col(0x3fb0d8))
						elif style == "tropical":
							palm(Vector3(yard.x, yy, yard.y), 6.0 + rng.next() * 4.0)
						else:
							gum(Vector3(yard.x, yy, yard.y), 0.7 + rng.next() * 0.5)
					houses += 1
			t += 26.0

## A park: a green lawn on the ground with trees round it.
func park(c: Vector2, rx: float, rz: float, tropical := false) -> void:
	var grass := City.col(0x5f8a3a)
	var k := 10
	for j in k:
		for i in k:
			var x0 := c.x - rx + 2.0 * rx * i / k
			var x1 := c.x - rx + 2.0 * rx * (i + 1) / k
			var z0 := c.y - rz + 2.0 * rz * j / k
			var z1 := c.y - rz + 2.0 * rz * (j + 1) / k
			if not land((x0 + x1) * 0.5, (z0 + z1) * 0.5): continue
			g.face([Vector3(x0, hq(x0, z0) + 0.12, z0), Vector3(x1, hq(x1, z0) + 0.12, z0), Vector3(x1, hq(x1, z1) + 0.12, z1), Vector3(x0, hq(x0, z1) + 0.12, z1)], Vector3.UP, grass.lightened(0.05 * ((i + j) % 2)))
	for t in int((rx + rz) / 9.0):
		var p := c + Vector2((rng.next() - 0.5) * 1.8 * rx, (rng.next() - 0.5) * 1.8 * rz)
		if not land(p.x, p.y): continue
		if tropical: palm(Vector3(p.x, hq(p.x, p.y), p.y), 8.0 + rng.next() * 5.0)
		else: gum(Vector3(p.x, hq(p.x, p.y), p.y), 0.8 + rng.next() * 0.7)

func gum(p: Vector3, s: float) -> void:
	g.box(p.x - 0.3 * s, p.y, p.z - 0.3 * s, p.x + 0.3 * s, p.y + 7.0 * s, p.z + 0.3 * s, City.col(0xd8d4c8))
	g.box(p.x - 3.0 * s, p.y + 6.0 * s, p.z - 2.6 * s, p.x + 2.8 * s, p.y + 9.0 * s, p.z + 2.4 * s, City.col(0x5a6a3a))
	g.box(p.x - 1.8 * s, p.y + 8.6 * s, p.z - 1.6 * s, p.x + 2.0 * s, p.y + 10.6 * s, p.z + 1.4 * s, City.col(0x4e5e32))

func palm(p: Vector3, h: float) -> void:
	g.box(p.x - 0.22, p.y, p.z - 0.22, p.x + 0.22, p.y + h, p.z + 0.22, City.col(0x7a6548))
	for k in 6:
		var a := k * 1.047
		var d := Vector2(cos(a), sin(a))
		g.box(p.x + minf(0.0, d.x * 3.4) - 0.3, p.y + h - 0.7, p.z + minf(0.0, d.y * 3.4) - 0.3, p.x + maxf(0.0, d.x * 3.4) + 0.3, p.y + h - 0.2, p.z + maxf(0.0, d.y * 3.4) + 0.3, City.col(0x3f7a2e))

## A sign over a landmark, and its name for the street signs.
func landmark(name: String, p: Vector2, h: float, r: float) -> void:
	var l := Label3D.new()
	l.text = name
	l.font_size = 64
	l.pixel_size = 0.09
	l.position = Vector3(p.x, hq(p.x, p.y) + h, p.y)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color(1, 0.95, 0.8, 0.95)
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.visibility_range_begin = 120.0
	l.visibility_range_end = 2600.0
	n.add_child(l)
	ct.landmarks.append([name, to_cont(p.x, p.y), r])

## A stadium: an oval of seating round a green field.
func stadium(c: Vector2, rx: float, rz: float, name: String) -> void:
	var y := hq(c.x, c.y)
	var segs := 28
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var p0 := c + Vector2(cos(a0) * rx, sin(a0) * rz)
		var p1 := c + Vector2(cos(a1) * rx, sin(a1) * rz)
		var q0 := c + Vector2(cos(a0) * (rx + 22.0), sin(a0) * (rz + 22.0))
		var q1 := c + Vector2(cos(a1) * (rx + 22.0), sin(a1) * (rz + 22.0))
		g.face([Vector3(p0.x, y + 1.0, p0.y), Vector3(p1.x, y + 1.0, p1.y), Vector3(q1.x, y + 18.0, q1.y), Vector3(q0.x, y + 18.0, q0.y)], Vector3.UP, City.col(0xc8ccd0) if k % 2 == 0 else City.col(0xb0b4b8))
		g.face([Vector3(q0.x, y - 1.0, q0.y), Vector3(q1.x, y - 1.0, q1.y), Vector3(q1.x, y + 18.0, q1.y), Vector3(q0.x, y + 18.0, q0.y)], Vector3(cos(a0), 0, sin(a0)), City.col(0x9aa0a6))
	g.face([Vector3(c.x - rx, y + 0.3, c.y - rz), Vector3(c.x + rx, y + 0.3, c.y - rz), Vector3(c.x + rx, y + 0.3, c.y + rz), Vector3(c.x - rx, y + 0.3, c.y + rz)], Vector3.UP, City.col(0x4f8a30))
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		var lp := c + Vector2(cos(a) * (rx + 28.0), sin(a) * (rz + 28.0))
		g.box(lp.x - 0.6, y, lp.y - 0.6, lp.x + 0.6, y + 42.0, lp.y + 0.6, City.col(0x9aa0a6))
		g.box(lp.x - 3.0, y + 40.0, lp.y - 3.0, lp.x + 3.0, y + 44.0, lp.y + 3.0, City.col(0xe8e8e0))
	ct.add_solid(to_cont(c.x, c.y), Vector2(rx + 22.0, rz + 22.0), 18.0)
	landmark(name, c, 60.0, rx + 40.0)

## A beach: a lifeguard tower, a pavilion, a few umbrellas on the sand.
func beach(c: Vector2, along: Vector2, name: String, pavilion := true) -> void:
	var y := hq(c.x, c.y)
	var d := along.normalized()
	if pavilion:
		var pv := c + Vector2(-d.y, d.x) * -40.0
		var py := hq(pv.x, pv.y)
		solid(pv.x - 30.0, pv.y - 9.0, pv.x + 30.0, pv.y + 9.0, py, 7.0, City.col(0xe8dcc8), City.col(0xa84a30), 2.5)
	var lt := c
	g.box(lt.x - 0.15, y, lt.y - 0.15, lt.x + 0.15, y + 4.0, lt.y + 0.15, City.col(0xd0d0d0))
	g.box(lt.x - 1.5, y + 4.0, lt.y - 1.5, lt.x + 1.5, y + 6.2, lt.y + 1.5, City.col(0xf0c020))
	g.box(lt.x - 1.7, y + 6.2, lt.y - 1.7, lt.x + 1.7, y + 6.5, lt.y + 1.7, City.col(0xd02020))
	for k in 10:
		var u := c + d * (rng.next() - 0.5) * 300.0 + Vector2(-d.y, d.x) * (rng.next() * 25.0 - 5.0)
		var uy := hq(u.x, u.y)
		if uy < 0.2: continue
		g.box(u.x - 0.05, uy, u.y - 0.05, u.x + 0.05, uy + 2.2, u.y + 0.05, City.col(0xdddddd))
		g.pyramid(u.x, u.y, 1.3, uy + 2.0, 0.6, [City.col(0xd02020), City.col(0x2060d0), City.col(0xf0c020)][k % 3])
	landmark(name, c, 30.0, 220.0)

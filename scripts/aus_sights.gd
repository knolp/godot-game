class_name AusSights
extends RefCounted
## Australia's sights, built onto the land AusLand shaped (continent.gd builds them after the
## towns): the Twelve Apostles and London Arch, the Three Sisters and Echo Point, Mitchell Falls,
## Kakadu's billabong, Karlu Karlu, the Remarkable Rocks, the Bay of Fires, Hill Inlet's swirls off
## Whitehaven Beach, K'gari with the Maheno wreck and Lake McKenzie, Ball's Pyramid, Kings Canyon,
## Wilpena Pound, the Bungle Bungles, Wineglass Bay, Cable Beach, Shell Beach and the Daintree.
## And their animals: emus, camels (a train of them along Cable Beach), crocodiles, dingoes,
## dolphins at Monkey Mia, humpback whales breaching off the east coast, koalas in the gums.

var ct: Continent
var animals: Array = []       # {node, kind, home, p, to, dir, phase, wait, flee, ...}
var rng := Rng.new(4242)
var _mat: StandardMaterial3D
var _meshes := {}

func _init(c: Continent) -> void:
	ct = c
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 0.85

func _c(hex: int) -> Color: return City.col(hex)
func L(lon: float, lat: float) -> Vector2: return Continent.ll(lon, lat)

## The coast: walk from q along dir until the sea; the last dry point.
func coast(q: Vector2, dir: Vector2, max_d := 4000.0) -> Vector2:
	var d := dir.normalized()
	var t := 0.0
	var last := q
	while t < max_d:
		var p := q + d * t
		if ct.inland(p.x, p.y) < 0.0: return last
		last = p
		t += 12.0
	return last

## A site frame at q (continent frame): returns [node, builder, ground(x, z), sea(x, z)].
func site(name: String, q: Vector2) -> Array:
	var n := ct._site(name, q)
	var g := GeoBuilder.new()
	var xf := n.transform
	var inv := xf.affine_inverse()
	var gr := func(x: float, z: float) -> float: return ct.site_ground(xf, x, z)
	var sea := func(x: float, z: float) -> float:
		var lc := ct.local(ct.pose * (xf * Vector3(x, 0.0, z)))
		return (inv * ct._lay(lc.x, lc.y, 0.0)).y
	return [n, g, gr, sea]

func done(s: Array, vis := 16000.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = (s[1] as GeoBuilder).to_mesh()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.visibility_range_end = vis
	(s[0] as Node3D).add_child(mi)

## A name over a sight, for the eye from afar, the signs and the radar.
func name_it(s: Array, text: String, p: Vector3, r: float, radar := true) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.14
	l.position = p
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color(1, 0.95, 0.8, 0.95)
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.visibility_range_begin = 250.0
	l.visibility_range_end = 9000.0
	(s[0] as Node3D).add_child(l)
	var xf: Transform3D = (s[0] as Node3D).transform
	var c := ct.local(ct.pose * (xf * Vector3(p.x, 0.0, p.z)))
	ct.landmarks.append([text, c, r])
	if radar: ct.pois.append([text, c])

## Rounded boulders: a low-poly sphere, one instance each, coloured.
func boulders(s: Array, list: Array) -> void:
	if not _meshes.has("ball"):
		var sm := SphereMesh.new()
		sm.radius = 1.0; sm.height = 2.0; sm.radial_segments = 10; sm.rings = 6
		_meshes.ball = sm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _meshes.ball
	mm.instance_count = list.size()
	for i in list.size():
		var b: Array = list[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(0, b[3], 0)).scaled(b[1]), b[0]))
		mm.set_instance_color(i, b[2])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	mmi.material_override = m
	mmi.visibility_range_end = 9000.0
	(s[0] as Node3D).add_child(mmi)

func build() -> void:
	var t0 := Time.get_ticks_msec()
	_apostles()
	_sisters()
	_mitchell()
	_billabong()
	_marbles()
	_remarkable()
	_fires()
	_whitsundays()
	_kgari()
	_balls_pyramid()
	_simple()
	_life()
	print("  australia sights: %d ms, %d animals" % [Time.get_ticks_msec() - t0, animals.size()])

# ---------- the coast ----------
func _apostles() -> void:
	var s := site("Twelve Apostles", AusLand.APOSTLES)
	var g: GeoBuilder = s[1]
	var sea: Callable = s[3]
	var gr: Callable = s[2]
	var lime := [_c(0xd8b47a), _c(0xc89a60), _c(0xe2c48e), _c(0xb8844e)]
	var stacks := 0
	for k in 9:
		var x := -900.0 + k * 210.0 + rng.next() * 60.0
		var cp := coast(AusLand.APOSTLES + Vector2(x, -800.0), Vector2(0, 1), 2500.0) - AusLand.APOSTLES
		var p := cp + Vector2(rng.next() * 40.0 - 20.0, 55.0 + rng.next() * 90.0)
		var y0: float = sea.call(p.x, p.y) - 6.0
		var h := 48.0 + rng.next() * 22.0
		var w := 7.0 + rng.next() * 5.0
		var lv := 0.0
		var o := Vector2.ZERO
		while lv < h:
			var step := 4.0 + rng.next() * 3.0
			var ww := w * (1.0 - 0.35 * lv / h) * (0.9 + 0.2 * rng.next())
			o += Vector2(rng.next() - 0.5, rng.next() - 0.5) * 1.2
			g.box(p.x + o.x - ww, y0 + 6.0 + lv - 6.0 * float(lv == 0.0), p.y + o.y - ww * 0.8, p.x + o.x + ww, y0 + 6.0 + lv + step, p.y + o.y + ww * 0.8, lime[int(rng.next() * 4)])
			lv += step
		if k == 4:
			# London Arch: a stack with the sea through its middle (its bridge to the land fell in 1990)
			g.box(p.x - w, y0, p.y - 30.0, p.x + w, y0 + 34.0, p.y - 18.0, lime[1])
			g.box(p.x - w, y0 + 22.0, p.y - 18.0, p.x + w, y0 + 34.0, p.y - 4.0, lime[0])
			name_it(s, "London Arch", Vector3(p.x, y0 + 60.0, p.y - 20.0), 120.0, false)
		stacks += 1
	# the lookout on the clifftop, its car park and the path
	var lk := coast(AusLand.APOSTLES + Vector2(0, -800.0), Vector2(0, 1), 2500.0) - AusLand.APOSTLES - Vector2(0, 25.0)
	var ly: float = gr.call(lk.x, lk.y)
	g.box(lk.x - 12.0, ly - 0.5, lk.y - 6.0, lk.x + 12.0, ly + 0.3, lk.y + 10.0, _c(0x8a7a6a))
	for k in 12: g.box(lk.x - 12.0 + k * 2.0, ly + 0.3, lk.y + 9.6, lk.x - 11.9 + k * 2.0, ly + 1.3, lk.y + 9.8, _c(0x444444))
	g.box(lk.x - 12.0, ly + 1.2, lk.y + 9.5, lk.x + 12.0, ly + 1.35, lk.y + 9.9, _c(0x444444))
	name_it(s, "The Twelve Apostles", Vector3(0, 140.0, 200.0), 900.0)
	done(s)

func _sisters() -> void:
	var s := site("Three Sisters", AusLand.SISTERS)
	var g: GeoBuilder = s[1]
	var gr: Callable = s[2]
	var bands := [_c(0xc89a68), _c(0xb07a4c), _c(0xd8b07c), _c(0x9a6a44)]
	for k in 3:
		var x := -70.0 + k * 62.0
		var edge := 40.0 * sin(x / 150.0) + 25.0 * sin(x / 47.0)
		var p := Vector2(x, edge + 38.0 + k * 10.0)
		var base: float = gr.call(p.x, p.y)
		var top: float = gr.call(p.x, edge - 30.0) + 8.0 - k * 6.0
		var w := 16.0 - k * 2.0
		var y := base - 4.0
		var i := 0
		while y < top:
			var ww := w * (0.75 + 0.25 * sin(i * 1.3)) * (1.0 - 0.3 * (y - base) / maxf(top - base, 1.0))
			g.box(p.x - ww, y, p.y - ww * 0.9, p.x + ww, y + 9.0, p.y + ww * 0.9, bands[i % 4])
			y += 9.0
			i += 1
		g.pyramid(p.x, p.y, w * 0.6, top, 10.0, bands[1])
		ct.add_solid(AusLand.SISTERS + p, Vector2(w, w), top - base + 20.0)
	# Echo Point lookout on the cliff edge, opposite the sisters
	var ex := 0.0
	var ee := 40.0 * sin(ex / 150.0) + 25.0 * sin(ex / 47.0)
	var ey: float = gr.call(ex, ee - 18.0)
	g.box(ex - 15.0, ey - 2.0, ee - 30.0, ex + 15.0, ey + 0.4, ee - 6.0, _c(0x9a8f80))
	g.box(ex - 15.0, ey + 0.4, ee - 6.5, ex + 15.0, ey + 1.5, ee - 6.0, _c(0x4a4a4a))
	name_it(s, "The Three Sisters", Vector3(-8.0, ey + 90.0, ee + 60.0), 400.0)
	name_it(s, "Echo Point", Vector3(0.0, ey + 20.0, ee - 18.0), 60.0, false)
	name_it(s, "Jamison Valley", Vector3(0.0, ey - 60.0, ee + 600.0), 600.0, false)
	done(s)

# ---------- water ----------
func _waterfall(g: GeoBuilder, x: float, z: float, top: float, bot: float, w: float, dir: Vector2) -> void:
	# a white sheet down the drop, a little spray at the foot
	var side := Vector2(-dir.y, dir.x) * w * 0.5
	var p := Vector2(x, z)
	g.face([Vector3(p.x - side.x, top + 0.3, p.y - side.y), Vector3(p.x + side.x, top + 0.3, p.y + side.y),
		Vector3(p.x + side.x + dir.x * 4.0, bot, p.y + side.y + dir.y * 4.0), Vector3(p.x - side.x + dir.x * 4.0, bot, p.y - side.y + dir.y * 4.0)], Vector3(dir.x, 0.2, dir.y), _c(0xe8f2f6))
	for k in 5:
		var q := p + dir * (5.0 + k * 2.0) + side * (rng.next() * 2.0 - 1.0)
		g.box(q.x - 2.0, bot - 0.5, q.y - 2.0, q.x + 2.0, bot + 2.0 + rng.next() * 3.0, q.y + 2.0, _c(0xf4f8fa))

func _pool(g: GeoBuilder, c: Vector2, rx: float, rz: float, y: float, colr := Color(0.18, 0.42, 0.5)) -> void:
	var n := 18
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		g.face([Vector3(c.x, y, c.y), Vector3(c.x + cos(a0) * rx, y, c.y + sin(a0) * rz), Vector3(c.x + cos(a1) * rx, y, c.y + sin(a1) * rz)], Vector3.UP, colr)

func _mitchell() -> void:
	var s := site("Mitchell Falls", AusLand.MITCHELL)
	var g: GeoBuilder = s[1]
	var gr: Callable = s[2]
	for k in 4:
		var z := -180.0 + k * 170.0
		var top: float = gr.call(0.0, z - 14.0)
		var bot: float = gr.call(0.0, z + 14.0)
		_waterfall(g, 0.0, z - 6.0, top, bot, 26.0 - k * 2.0, Vector2(0, 1))
		_pool(g, Vector2(0.0, z + 26.0), 30.0, 18.0, bot + 0.4)
		# the creek on the terrace above
		var y: float = gr.call(0.0, z - 80.0)
		g.box(-6.0, y + 0.1, z - 160.0, 6.0, y + 0.5, z - 12.0, Color(0.18, 0.42, 0.5))
	name_it(s, "Mitchell Falls", Vector3(0.0, gr.call(0.0, 0.0) + 70.0, 0.0), 500.0)
	done(s)

func _billabong() -> void:
	var s := site("Billabong", AusLand.BILLABONG)
	var g: GeoBuilder = s[1]
	var gr: Callable = s[2]
	var wy: float = gr.call(0.0, 0.0) + 1.6
	_pool(g, Vector2.ZERO, 250.0, 112.0, wy, Color(0.22, 0.32, 0.26))
	for k in 60:
		var a := rng.next() * TAU
		var r := rng.next() * 0.8
		var q := Vector2(cos(a) * 250.0 * r, sin(a) * 112.0 * r)
		g.box(q.x - 0.9, wy + 0.02, q.y - 0.9, q.x + 0.9, wy + 0.06, q.y + 0.9, _c(0x3a7a3a))     # lily pads
		if k % 6 == 0: g.box(q.x - 0.2, wy + 0.06, q.y - 0.2, q.x + 0.2, wy + 0.3, q.y + 0.2, _c(0xe8a0c8))
	for k in 40:
		var a := TAU * k / 40.0 + rng.next() * 0.1
		var q := Vector2(cos(a) * (275.0 + rng.next() * 30.0), sin(a) * (135.0 + rng.next() * 25.0))
		var y: float = gr.call(q.x, q.y)
		g.box(q.x - 0.3, y, q.y - 0.3, q.x + 0.3, y + 9.0, q.y + 0.3, _c(0xd8d0c0))      # paperbarks
		g.box(q.x - 2.5, y + 7.0, q.y - 2.5, q.x + 2.5, y + 11.0, q.y + 2.5, _c(0x5a6a38))
	name_it(s, "Yellow Water Billabong, Kakadu", Vector3(0.0, wy + 60.0, 0.0), 400.0)
	done(s)

# ---------- rocks ----------
func _marbles() -> void:
	var q := L(134.15, 20.55)
	var s := site("Karlu Karlu", q)
	var gr: Callable = s[2]
	var list := []
	for k in 22:
		var p := Vector2(rng.next() * 260.0 - 130.0, rng.next() * 180.0 - 90.0)
		var y: float = gr.call(p.x, p.y)
		var r := 2.5 + rng.next() * 3.0
		var col := _c(0xc0602c).lerp(_c(0x8a3a1a), rng.next())
		list.append([Vector3(p.x, y + r * 0.7, p.y), Vector3(r * 1.1, r * 0.9, r), col, rng.next() * TAU])
		ct.add_solid(q + p, Vector2(r, r), r * 1.6)
		if k % 3 == 0:
			# one balanced on top, as if set down there
			var r2 := r * (0.6 + rng.next() * 0.3)
			list.append([Vector3(p.x + 0.4, y + r * 1.5 + r2 * 0.8, p.y), Vector3(r2, r2 * 0.95, r2 * 1.05), col.lightened(0.05), rng.next() * TAU])
	boulders(s, list)
	name_it(s, "Karlu Karlu (Devils Marbles)", Vector3(0.0, gr.call(0.0, 0.0) + 40.0, 0.0), 220.0)

func _remarkable() -> void:
	var ki: Vector2 = AusLand.ISLES[1][0]
	var q := coast(ki + Vector2(-500.0, 0.0), Vector2(-0.4, 1.0), 2000.0) - Vector2(-0.4, 1.0).normalized() * 30.0
	var s := site("Remarkable Rocks", q)
	var gr: Callable = s[2]
	var list := []
	var y0: float = gr.call(0.0, 0.0)
	list.append([Vector3(0, y0 - 6.0, 0), Vector3(40.0, 9.0, 30.0), _c(0x9a948c), 0.0])        # the granite dome
	for k in 9:
		var p := Vector2(rng.next() * 50.0 - 25.0, rng.next() * 36.0 - 18.0)
		var r := 3.0 + rng.next() * 4.0
		var col := _c(0xc8782a) if rng.next() < 0.6 else _c(0x8a8680)     # orange lichen, bare granite
		list.append([Vector3(p.x, y0 + 2.0 + r * 0.6, p.y), Vector3(r * 1.3, r * 0.8, r * (0.7 + rng.next() * 0.6)), col, rng.next() * TAU])
		ct.add_solid(q + p, Vector2(r, r), r * 1.8)
	boulders(s, list)
	name_it(s, "Remarkable Rocks", Vector3(0.0, y0 + 40.0, 0.0), 150.0)

func _fires() -> void:
	var c := coast(L(147.6, 41.2), Vector2(1, 0), 3000.0)
	var s := site("Bay of Fires", c)
	var sea: Callable = s[3]
	var list := []
	for k in 40:
		var p := Vector2(rng.next() * 40.0 - 25.0, rng.next() * 600.0 - 300.0)
		var y: float = sea.call(p.x, p.y)
		var r := 1.5 + rng.next() * 3.5
		list.append([Vector3(p.x, y + r * 0.3, p.y), Vector3(r * 1.3, r * 0.75, r), _c(0xd8642a) if rng.next() < 0.65 else _c(0x9a9690), rng.next() * TAU])
	boulders(s, list)
	name_it(s, "Bay of Fires", Vector3(0.0, 40.0, 0.0), 350.0)

# ---------- islands ----------
func _whitsundays() -> void:
	var I: Array = AusLand.ISLES[2]
	var c: Vector2 = I[0]
	var s := site("Whitsundays", c)
	var g: GeoBuilder = s[1]
	var sea: Callable = s[3]
	# Hill Inlet: sand swirled through turquoise shallows at the island's north end
	var hi := Vector2(-60.0, -240.0)
	for k in 14:
		var a0 := -1.2 + k * 0.22
		for b in 6:
			var r0 := 40.0 + b * 22.0 + 10.0 * sin(k * 0.7 + b)
			var r1 := r0 + 12.0
			var a1 := a0 + 0.22
			var col := Color(0.95, 0.96, 0.93) if (b + k / 3) % 2 == 0 else Color(0.35, 0.82, 0.8)
			var y: float = sea.call(hi.x, hi.y) + 0.08 + b * 0.002
			g.face([Vector3(hi.x + cos(a0) * r0, y, hi.y + sin(a0) * r0), Vector3(hi.x + cos(a1) * r0, y, hi.y + sin(a1) * r0),
				Vector3(hi.x + cos(a1) * r1, y, hi.y + sin(a1) * r1), Vector3(hi.x + cos(a0) * r1, y, hi.y + sin(a0) * r1)], Vector3.UP, col)
	name_it(s, "Hill Inlet", Vector3(hi.x, 40.0, hi.y), 200.0, false)
	name_it(s, "Whitehaven Beach", Vector3(260.0, 50.0, 40.0), 300.0)
	name_it(s, "Whitsunday Islands", Vector3(-200.0, 160.0, 0.0), 700.0, false)
	done(s)

func _kgari() -> void:
	var I: Array = AusLand.ISLES[0]
	var c: Vector2 = I[0]
	var s := site("K'gari", c)
	var g: GeoBuilder = s[1]
	var gr: Callable = s[2]
	var sea: Callable = s[3]
	# the Maheno: a rusting liner beached on the ocean side in 1935
	var east := Vector2(cos(I[3]), sin(I[3]))
	var wp := (coast(c, east, 1500.0) - c) - east * 18.0 + Vector2(-east.y, east.x) * -250.0
	var wy: float = sea.call(wp.x, wp.y)
	var along := Vector2(-east.y, east.x)
	var rust := [_c(0x7a3a1e), _c(0x5a2a16), _c(0x8a4a26)]
	for k in 12:
		var q := wp + along * (k * 9.0 - 54.0)
		var hh := 9.0 - absf(k - 6.0) * 0.4 - (3.0 if k % 4 == 1 else 0.0)
		g.box(q.x - 6.0, wy - 2.0, q.y - 5.0, q.x + 6.0, wy + hh, q.y + 5.0, rust[k % 3])
	g.box(wp.x - 2.0, wy + 8.0, wp.y - 2.0, wp.x + 2.0, wy + 12.0, wp.y + 2.0, rust[1])
	ct.add_solid(c + wp, Vector2(55.0, 12.0), 10.0)
	name_it(s, "SS Maheno", Vector3(wp.x, wy + 30.0, wp.y), 120.0, false)
	# Lake McKenzie: a perched freshwater lake, blue over white sand, in the island's middle
	var ly: float = gr.call(0.0, 150.0)
	_pool(g, Vector2(-10.0, 150.0), 70.0, 45.0, ly + 0.2, Color(0.3, 0.62, 0.78))
	_pool(g, Vector2(-10.0, 150.0), 78.0, 52.0, ly + 0.1, Color(0.95, 0.95, 0.9))
	name_it(s, "Lake McKenzie", Vector3(-10.0, ly + 30.0, 150.0), 120.0, false)
	name_it(s, "K'gari (Fraser Island)", Vector3(0.0, 120.0, -300.0), 1200.0)
	name_it(s, "75 Mile Beach", Vector3(wp.x, wy + 50.0, wp.y + 400.0), 400.0, false)
	done(s)

func _balls_pyramid() -> void:
	var q := L(156.8, 31.75)
	var s := site("Ball's Pyramid", q)
	var g: GeoBuilder = s[1]
	var y := -10.0
	var w := 160.0
	var k := 0
	while y < 550.0:
		var ww := w * (1.0 - y / 600.0)
		var o := Vector2(sin(k * 1.7) * 6.0, cos(k * 1.3) * 4.0)
		g.box(o.x - ww * 0.55, y, o.y - ww * 0.25, o.x + ww * 0.55, y + 22.0, o.y + ww * 0.25, _c(0x5a5652).lerp(_c(0x7a746a), float(k % 3) / 2.0))
		y += 22.0
		k += 1
	name_it(s, "Ball's Pyramid", Vector3(0.0, 640.0, 0.0), 800.0)
	done(s, 60000.0)

## Sights that are mostly the land itself: a name, and a few touches.
func _simple() -> void:
	var s := site("Kings Canyon", AusLand.KINGS)
	var g: GeoBuilder = s[1]
	var gr: Callable = s[2]
	var ey: float = gr.call(0.0, 120.0 * sin(0.0))
	_pool(g, Vector2(0.0, 0.0), 14.0, 9.0, ey + 0.3, Color(0.2, 0.38, 0.36))
	for k in 6:
		var a := k * 1.05
		var cy := Vector2(cos(a) * 18.0, sin(a) * 12.0)
		var yy: float = gr.call(cy.x, cy.y)
		g.box(cy.x - 0.3, yy, cy.y - 0.3, cy.x + 0.3, yy + 2.5, cy.y + 0.3, _c(0x6a5a3a))
		g.box(cy.x - 1.6, yy + 2.3, cy.y - 1.6, cy.x + 1.6, yy + 3.0, cy.y + 1.6, _c(0x3f6a2e))
	name_it(s, "Kings Canyon", Vector3(0.0, ey + 170.0, 0.0), 1000.0)
	name_it(s, "Garden of Eden", Vector3(0.0, ey + 25.0, 0.0), 60.0, false)
	done(s)
	var w := site("Wilpena Pound", AusLand.WILPENA)
	name_it(w, "Wilpena Pound", Vector3(0.0, (w[2] as Callable).call(0.0, 0.0) + 320.0, 0.0), 1300.0)
	var b := site("Bungle Bungles", AusLand.BUNGLE)
	name_it(b, "Purnululu: the Bungle Bungles", Vector3(0.0, 200.0, 0.0), 1800.0)
	var wg := site("Wineglass Bay", AusLand.BAYS[0][0])
	name_it(wg, "Wineglass Bay", Vector3(0.0, 60.0, 0.0), 400.0)
	name_it(wg, "The Hazards", Vector3((AusLand.HAZARDS - (AusLand.BAYS[0][0] as Vector2)).x, 260.0, (AusLand.HAZARDS - (AusLand.BAYS[0][0] as Vector2)).y), 600.0, false)
	var dt := site("Daintree", AusLand.DAINTREE)
	name_it(dt, "Daintree Rainforest", Vector3(0.0, 90.0, 0.0), 2600.0)
	var cb := coast(L(122.6, 17.95), Vector2(-1, 0), 4000.0)
	var cbs := site("Cable Beach", cb)
	name_it(cbs, "Cable Beach, Broome", Vector3(0.0, 40.0, 0.0), 500.0)
	var sb := coast(L(114.2, 26.05), Vector2(-1, 0), 4000.0)
	var sbs := site("Shark Bay", sb)
	name_it(sbs, "Shark Bay: Shell Beach, Monkey Mia", Vector3(0.0, 40.0, 0.0), 600.0)

# ---------- the animals ----------
func _mesh_for(kind: String) -> Mesh:
	if _meshes.has(kind): return _meshes[kind]
	var g := GeoBuilder.new()
	match kind:
		"emu":
			var f := _c(0x4a4038)
			g.box(-0.35, 0.9, -0.5, 0.35, 1.45, 0.4, f)
			g.box(-0.08, 1.3, 0.25, 0.08, 1.95, 0.4, _c(0x5a6a8a))
			g.box(-0.09, 1.9, 0.3, 0.09, 2.05, 0.5, _c(0x2a2a2a))
			for sx in [-0.15, 0.15]: g.box(sx - 0.05, 0.0, -0.05, sx + 0.05, 0.95, 0.05, _c(0x6a5a48))
		"camel":
			var f := _c(0xb08a5a)
			g.box(-0.45, 1.3, -1.0, 0.45, 2.0, 0.9, f)
			g.box(-0.35, 1.9, -0.4, 0.35, 2.5, 0.3, f.lightened(0.05))          # the hump
			g.box(-0.18, 1.6, 0.8, 0.18, 2.6, 1.15, f)                          # neck
			g.box(-0.2, 2.45, 1.0, 0.2, 2.75, 1.6, f)                           # head
			for sx in [-0.3, 0.3]:
				for sz in [-0.8, 0.7]: g.box(sx - 0.1, 0.0, sz - 0.1, sx + 0.1, 1.35, sz + 0.1, f.darkened(0.1))
		"croc":
			var f := _c(0x4a5232)
			g.box(-0.5, 0.0, -1.4, 0.5, 0.45, 1.0, f)
			g.box(-0.3, 0.0, 1.0, 0.3, 0.35, 2.2, f)                            # snout
			g.box(-0.25, 0.0, -3.2, 0.25, 0.3, -1.4, f)                         # tail
			for sx in [-0.6, 0.6]:
				for sz in [-0.9, 0.6]: g.box(sx - 0.15, 0.0, sz - 0.2, sx + 0.15, 0.2, sz + 0.2, f.darkened(0.1))
		"dingo":
			var f := _c(0xc8904a)
			g.box(-0.18, 0.45, -0.45, 0.18, 0.8, 0.4, f)
			g.box(-0.13, 0.7, 0.35, 0.13, 0.95, 0.7, f)
			g.box(-0.1, 0.92, 0.4, -0.03, 1.05, 0.48, f)
			g.box(0.03, 0.92, 0.4, 0.1, 1.05, 0.48, f)
			g.box(-0.05, 0.55, -0.85, 0.05, 0.7, -0.45, _c(0xe8d8c0))
			for sx in [-0.12, 0.12]:
				for sz in [-0.35, 0.3]: g.box(sx - 0.04, 0.0, sz - 0.04, sx + 0.04, 0.48, sz + 0.04, f)
		"dolphin":
			var f := _c(0x6a7a88)
			g.box(-0.3, -0.3, -1.1, 0.3, 0.3, 1.0, f)
			g.box(-0.1, -0.08, 1.0, 0.1, 0.08, 1.4, f)
			g.box(-0.05, 0.3, -0.2, 0.05, 0.7, 0.2, f)
			g.box(-0.6, -0.05, -1.4, 0.6, 0.05, -1.1, f)
		"whale":
			var f := _c(0x2e3238)
			g.box(-2.0, -1.8, -6.0, 2.0, 1.8, 5.0, f)
			g.box(-1.6, -1.6, 5.0, 1.6, 1.2, 7.5, f)
			g.box(-1.9, -1.9, -6.0, 1.9, -1.0, 6.0, _c(0xd8d8d8))               # white belly
			g.box(-5.5, -0.3, 1.0, 5.5, 0.1, 3.0, f)                             # long pectoral fins
			g.box(-3.0, -0.2, -9.0, 3.0, 0.2, -7.0, f)                           # flukes
			g.box(-0.8, -0.6, -7.5, 0.8, 0.6, -6.0, f)
		"cattle":
			var f = [_c(0x8a4a2a), _c(0xd8c8b0), _c(0x3a2a22)][int(rng.next() * 3)]
			g.box(-0.45, 0.8, -1.0, 0.45, 1.5, 0.9, f)
			g.box(-0.25, 1.1, 0.9, 0.25, 1.55, 1.4, f)
			g.box(-0.35, 1.45, 1.05, 0.35, 1.55, 1.15, _c(0xd8d0c0))
			for sx in [-0.32, 0.32]:
				for sz in [-0.8, 0.7]: g.box(sx - 0.08, 0.0, sz - 0.08, sx + 0.08, 0.85, sz + 0.08, f.darkened(0.15))
		"koala":
			var f := _c(0x8a8a88)
			g.box(-0.3, 0.0, -0.2, 0.3, 0.6, 0.25, f)
			g.box(-0.22, 0.55, -0.1, 0.22, 0.9, 0.25, f)
			g.box(-0.38, 0.8, 0.0, -0.18, 1.0, 0.15, f.lightened(0.15))
			g.box(0.18, 0.8, 0.0, 0.38, 1.0, 0.15, f.lightened(0.15))
			g.box(-0.06, 0.66, 0.25, 0.06, 0.78, 0.32, _c(0x1a1a1a))
	_meshes[kind] = g.to_mesh()
	return _meshes[kind]

func _spawn(kind: String, home: Vector2, n: int, spread: float, extra := {}) -> void:
	for k in n:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_for(kind)
		mi.material_override = _mat
		mi.visibility_range_end = 1500.0 if kind != "whale" else 6000.0
		ct.add_child(mi)
		var p := home + Vector2(rng.next() - 0.5, rng.next() - 0.5) * spread
		var a := {"node": mi, "kind": kind, "home": home, "p": p, "to": p, "dir": Vector2(0, 1).rotated(rng.next() * TAU),
			"phase": rng.next() * TAU, "wait": rng.next() * 5.0, "flee": 0.0, "i": k}
		a.merge(extra)
		animals.append(a)

func _life() -> void:
	for h in [L(121.0, 28.0), L(139.5, 30.2), L(144.0, 26.0), L(126.0, 26.5), L(117.5, 30.0)]: _spawn("emu", h, 6, 60.0)
	for h in [L(136.0, 24.5), L(128.0, 24.0), L(131.5, 27.0)]: _spawn("camel", h, 4, 50.0)
	# the camel train along Cable Beach at sunset
	var cb := coast(L(122.6, 17.95), Vector2(-1, 0), 4000.0)
	_spawn("camel", cb, 7, 0.0, {"train": true, "a": cb + Vector2(-6.0, -500.0), "b": cb + Vector2(-6.0, 500.0)})
	for h in [AusLand.BILLABONG + Vector2(180.0, 60.0), AusLand.BILLABONG + Vector2(-200.0, -40.0), L(130.7, 12.35), L(145.62, 16.8)]: _spawn("croc", h, 3, 40.0)
	var kg: Vector2 = AusLand.ISLES[0][0]
	_spawn("dingo", kg + Vector2(0, -300), 3, 80.0)
	_spawn("dingo", L(133.0, 22.5), 3, 80.0)
	var mm := coast(L(114.2, 26.05), Vector2(-1, 0), 4000.0) + Vector2(-90.0, 0.0)
	_spawn("dolphin", mm, 5, 60.0, {"sea": true})
	# humpbacks: off Sydney, and in Hervey Bay behind K'gari
	_spawn("whale", L(152.2, 34.2), 1, 0.0, {"sea": true})
	_spawn("whale", L(152.6, 25.6), 1, 0.0, {"sea": true})
	_spawn("whale", L(153.9, 28.0), 1, 0.0, {"sea": true})
	# koalas, up the gums on the hills behind the east coast
	for h in [AusLand.SISTERS + Vector2(-200.0, -300.0), L(152.8, 27.6), L(146.2, 38.0), L(150.5, 33.2)]:
		for k in 3:
			var p: Vector2 = h + Vector2(rng.next() - 0.5, rng.next() - 0.5) * 120.0
			var s := site("Koala", p)
			var g: GeoBuilder = s[1]
			var y: float = (s[2] as Callable).call(0.0, 0.0)
			g.box(-0.4, y, -0.4, 0.4, y + 11.0, 0.4, _c(0xd8d4c8))
			g.box(-3.0, y + 9.0, -2.8, 3.0, y + 13.0, 2.6, _c(0x5a6a3a))
			g.box(-1.6, y + 6.5, -0.1, 0.0, y + 6.8, 0.1, _c(0xc8c4b8))
			done(s, 900.0)
			var ko := MeshInstance3D.new()
			ko.mesh = _mesh_for("koala")
			ko.material_override = _mat
			ko.position = Vector3(-0.9, y + 6.8, 0.0)
			ko.rotation.y = PI * 0.5
			ko.visibility_range_end = 700.0
			(s[0] as Node3D).add_child(ko)
	ct.landmarks.append(["Koalas in the gums", AusLand.SISTERS + Vector2(-200.0, -300.0), 120.0])

## Each frame, near you: they graze, wander, bolt; the sea's animals swim, leap and breach.
func animate(dt: float, me: Vector2) -> void:
	for a in animals:
		var n: Node3D = a.node
		var p: Vector2 = a.p
		var near: bool = p.distance_to(me) < (6000.0 if a.kind == "whale" else 1500.0)
		n.visible = near
		if not near: continue
		a.phase += dt
		match a.kind:
			"dolphin":
				# round and round in the bay, leaping clear now and then
				var c: Vector2 = a.home
				var ang: float = a.phase * 0.25 + a.i * 1.2
				var q: Vector2 = c + Vector2(cos(ang), sin(ang)) * (40.0 + a.i * 7.0)
				var dir: Vector2 = Vector2(-sin(ang), cos(ang))
				var cyc: float = fmod(a.phase + a.i * 1.7, 6.0)
				var y := -1.2 + (3.2 * sin(cyc / 1.6 * PI) if cyc < 1.6 else 0.0)
				_place_sea(n, q, dir, y, (cyc / 1.6 - 0.5) * 1.2 if cyc < 1.6 else 0.0)
			"whale":
				var c2: Vector2 = a.home
				var ang2: float = a.phase * 0.02
				var q2: Vector2 = c2 + Vector2(cos(ang2), sin(ang2)) * 500.0
				var dir2: Vector2 = Vector2(-sin(ang2), cos(ang2))
				var cyc2: float = fmod(a.phase, 40.0)
				var y2 := -2.4
				var pitch := 0.0
				if cyc2 < 4.0:
					# a breach: up out of the sea nearly to its flukes, and a great fall back
					var t := cyc2 / 4.0
					y2 = -6.0 + 16.0 * sin(t * PI)
					pitch = 1.2 * (1.0 - t) - 0.2
				elif cyc2 > 20.0 and cyc2 < 26.0:
					y2 = -1.2      # blowing at the surface
				_place_sea(n, q2, dir2, y2, pitch)
			"croc":
				if p.distance_to(me) < 22.0 and a.flee <= 0.0:
					a.flee = 3.0
					a.to = p + (p - me).normalized() * 14.0
				a.flee -= dt
				if a.flee > 0.0:
					var d: Vector2 = ((a.to as Vector2) - p)
					if d.length() > 0.2: a.p = p + d.normalized() * minf(5.0 * dt, d.length())
					a.dir = d.normalized() if d.length() > 0.2 else a.dir
				ct._stand(n, a.p, a.dir, -0.15)
			_:
				_walker(a, dt, me)

func _walker(a: Dictionary, dt: float, me: Vector2) -> void:
	var n: Node3D = a.node
	var p: Vector2 = a.p
	var fast: float = {"emu": 13.0, "camel": 4.0, "dingo": 9.0, "cattle": 4.5}.get(a.kind, 5.0)
	var slow: float = {"emu": 1.6, "camel": 1.3, "dingo": 2.5, "cattle": 0.8}.get(a.kind, 1.5)
	var shy: float = {"emu": 50.0, "camel": 0.0, "dingo": 35.0, "cattle": 25.0}.get(a.kind, 30.0)
	if a.has("train"):
		# the camel train: nose to tail, plodding up and down the beach
		var A: Vector2 = a.a
		var B: Vector2 = a.b
		var L2 := A.distance_to(B)
		var s: float = fmod(a.phase * slow + L2 * 2.0 - a.i * 6.0, L2 * 2.0)
		var back := s > L2
		var q := A.lerp(B, (L2 * 2.0 - s if back else s) / L2)
		a.p = q
		ct._stand(n, q, (A - B).normalized() if back else (B - A).normalized(), 0.0)
		return
	if shy > 0.0 and p.distance_to(me) < shy and a.flee <= 0.0:
		a.flee = 4.0
		a.to = p + (p - me).normalized() * 90.0
	a.flee -= dt
	var to: Vector2 = a.to
	if p.distance_to(to) < 1.0:
		a.wait -= dt
		if a.wait <= 0.0:
			a.wait = 3.0 + randf() * 8.0
			var h: Vector2 = a.home
			a.to = h + Vector2(randf() - 0.5, randf() - 0.5) * 140.0
		ct._stand(n, p, a.dir, 0.0)
		return
	var sp: float = fast if a.flee > 0.0 else slow
	var dir := (to - p).normalized()
	a.dir = dir
	a.p = p + dir * minf(sp * dt, p.distance_to(to))
	ct._stand(n, a.p, dir, absf(sin(a.phase * sp * 1.5)) * (0.12 if a.flee > 0.0 else 0.03))

## Stand a sea creature at q, y metres above the sea, nose along dir, pitched up by pitch.
func _place_sea(n: Node3D, q: Vector2, dir: Vector2, y: float, pitch: float) -> void:
	var up := ct._up(q.x, q.y)
	var f := Vector3(dir.x, 0, dir.y)
	f = (f - up * f.dot(up)).normalized()
	var b := Basis(up.cross(f), up, f).orthonormalized() * Basis(Vector3.RIGHT, -pitch)
	n.transform = Transform3D(b, ct._lay(q.x, q.y, y))

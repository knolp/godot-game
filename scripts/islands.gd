class_name Islands
extends Node3D
## The islands out in the planet's ocean (planet.gd), each standing in a frame of its own on the
## curved surface, built small and flat-ish (their ground is bent down with the planet's curvature
## so the beaches meet the sea), and carried into the chart with everything else.
##  - Vrakskär: granite humps 14 km out to the north-east, a cargo ship broken on them, and a
##    little beacon. The first thing you'll find.
##  - Vulkanön: a smoking volcano 35 km out to the north-west, half a kilometre high, lava
##    glowing in its crater and down one flank, black sand at its foot.
##  - Palmön: a tropical island nearly 60 km out to the south-east, right under the midday sun:
##    white sand, turquoise shallows, palms, a beach hut with a hammock, a jetty.
##  - Antipoden: on the far side of the world, exactly opposite home: an ice sheet with pressure
##    ridges and icebergs, and a research station nobody seems to be manning.

const RR := Planet.R

## {name, pose (local -> true), size, shallow, height: Callable(x, z) -> metres above the sea,
##  node}
var list: Array = []
var _mats := {}
var _t := 0.0
var _smoke: Array = []
var _lava_mat: StandardMaterial3D

func build() -> void:
	_vrak(Planet.pose(Planet.D0 + 14000.0, -0.9))
	_volcano(Planet.pose(Planet.D0 + 31000.0, -2.4))
	# (where the sun stands overhead at home's midday: the tropics)
	_palm(Planet.pose(Planet.D0 + 54000.0, 0.66))
	_antipode(Planet.pose(2.0 * Planet.D0 + PI * RR, 0.0))
	_australia()

func place(X: Transform3D) -> void:
	for isl in list:
		(isl.node as Node3D).transform = X * (isl.pose as Transform3D)

func _process(dt: float) -> void:
	_t += dt
	for i in _smoke.size():
		var s: MeshInstance3D = _smoke[i]
		var k := fposmod(_t * 0.04 + i * 0.125, 1.0)
		s.position = Vector3(sin(i * 2.1) * 25.0 + k * 120.0, 470.0 + k * 520.0, cos(i * 1.7) * 25.0 + k * 40.0)
		s.scale = Vector3.ONE * (40.0 + 160.0 * k)
		(s.material_override as StandardMaterial3D).albedo_color.a = 0.55 * (1.0 - k) * smoothstep(0.0, 0.08, k)
	if _lava_mat: _lava_mat.emission_energy_multiplier = 2.6 + 0.6 * sin(_t * 1.7) + 0.3 * sin(_t * 5.3)

# ---------- helpers ----------
func _mat(c: Color, rough := 0.85, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var key := "%s/%f/%f/%f" % [c.to_html(), rough, metal, emit]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m

## A clean shore: the land's own height inside, a low beach at rs, then the bottom dropping away
## fast (a gentle underwater slope flickers against the sea from far off).
static func shore(h: float, r: float, rs: float) -> float:
	if r < rs - 25.0: return h
	if r < rs: return lerpf(h, 0.25, smoothstep(rs - 25.0, rs, r))
	return maxf(-60.0, -1.2 - (r - rs) * 0.45)

## A point h above the sea at (x, z) of an island's frame, laid exactly onto the planet's
## surface (the planet curves a little differently along and across, so a simple bend won't do),
## back in the island's frame.
static func lay(pose: Transform3D, x: float, z: float, h: float) -> Vector3:
	var s := Planet.surface(pose * Vector3(x, 0.0, z))
	return pose.affine_inverse() * ((s[0] as Vector3) + (s[1] as Vector3) * h)

## The island's ground: a polar mesh from its height function, coloured by colour_fn.
func _ground(node: Node3D, size: float, height: Callable, colour: Callable, rings := 70, segs := 120) -> void:
	var pose: Transform3D = list[-1].pose
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rad: Array = []
	for i in rings + 1:
		rad.append(size * pow(float(i) / rings, 1.35))
	var pts: Array = []
	for i in rings + 1:
		var row: Array = []
		for j in segs:
			var a := TAU * j / segs
			var x: float = cos(a) * rad[i]
			var z: float = sin(a) * rad[i]
			var h: float = height.call(x, z)
			row.append([lay(pose, x, z, h), (colour.call(x, z, h) as Color).srgb_to_linear()])
			if i == 0: break
		pts.append(row)
	for i in rings:
		for j in segs:
			var j1 := (j + 1) % segs
			var a: Array = pts[i][0 if i == 0 else j]
			var b: Array = pts[i][0 if i == 0 else j1]
			var c: Array = pts[i + 1][j1]
			var d: Array = pts[i + 1][j]
			for v in ([a, d, c] if i == 0 else [a, d, c, a, c, b]):
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	mi.material_override = m
	node.add_child(mi)

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO, segs := 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r1; cm.bottom_radius = r0; cm.height = h; cm.radial_segments = segs; cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _label(parent: Node3D, text: String, pos: Vector3, size := 0.012, yaw := 0.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = size
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = true
	l.modulate = Color(1, 1, 1, 0.9)
	parent.add_child(l)

const HELLO := {
	"Vrakskär": "Vrakskär: bare granite out in the open sea, a beacon, and the M/S Aldebaran broken on the rocks. Whoever she was, she was a long way from anywhere.",
	"Vulkanön": "Vulkanön: half a kilometre of smoking cone. There's lava glowing in the crater, and running down the south-east side. Jungle at its foot.",
	"Palmön": "Palmön: white sand, turquoise water, palms, and right under the midday sun. Someone's left a bar on the beach and a hammock strung between two palms.",
	"Australia": "Australia: a whole continent, red in the middle. Alice Springs and Uluru in the Red Centre, Sydney on its harbour in the south-east, Perth, Darwin, Cairns; highways between them; the Great Barrier Reef off the north-east coast.",
	"Antipoden": "Antipoden: the exact opposite side of the world from home. An ice sheet, icebergs, and a research station with its flag still flying. Nobody answers.",
}

func _add(name: String, pose: Transform3D, size: float, shallow: float, height: Callable) -> Node3D:
	var n := Node3D.new()
	n.name = name
	add_child(n)
	list.append({"name": name, "pose": pose, "size": size, "shallow": shallow, "height": height, "node": n, "hello": HELLO.get(name, name)})
	return n

## Where on the island's ground (in its frame) a thing at (x, z) stands.
func _on(isl_h: Callable, x: float, z: float) -> Vector3:
	return lay(list[-1].pose, x, z, isl_h.call(x, z))

# ---------- Vrakskär ----------
func _vrak(pose: Transform3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.frequency = 0.02
	var hf := func(x: float, z: float) -> float:
		var r := Vector2(x, z).length()
		var hump := 14.0 * (1.0 - smoothstep(20.0, 175.0, r)) + 6.0 * noise.get_noise_2d(x, z) + 3.0
		hump += 12.0 * maxf(0.0, 1.0 - Vector2(x - 60.0, z + 30.0).length() / 60.0)
		hump += 7.0 * maxf(0.0, 1.0 - Vector2(x + 50.0, z - 70.0).length() / 45.0)
		return shore(hump, r, 175.0 + 14.0 * noise.get_noise_2d(x * 2.0, z * 2.0))
	var n := _add("Vrakskär", pose, 260.0, 230.0, hf)
	_ground(n, 300.0, hf, func(x: float, z: float, h: float) -> Color:
		if h < 0.6: return Color(0.2, 0.19, 0.17)                      # wet rock, weed
		var g := 0.5 + 0.5 * noise.get_noise_2d(x * 3.0, z * 3.0)
		# pinkish-grey granite, yellow-green lichen patches
		return Color(0.46, 0.38, 0.36).lerp(Color(0.36, 0.35, 0.34), g).lerp(Color(0.55, 0.55, 0.3), 0.25 * smoothstep(0.55, 0.8, g)))
	# the wreck: a rusty cargo ship, broken-backed, heeled over on the rocks
	var ship := Node3D.new()
	ship.position = _on(hf, -70.0, 40.0) + Vector3(0, -2.0, 0)
	ship.rotation = Vector3(0.05, 0.6, 0.22)
	n.add_child(ship)
	var rust := _mat(Color(0.42, 0.2, 0.12), 0.9, 0.3)
	var hullc := _mat(Color(0.12, 0.14, 0.16), 0.8, 0.4)
	_box(ship, Vector3(13.0, 8.0, 48.0), Vector3(0, 2.0, -26.0), hullc)
	_box(ship, Vector3(12.6, 2.0, 47.0), Vector3(0, 6.4, -26.0), rust)
	var aft := _box(ship, Vector3(13.0, 8.0, 40.0), Vector3(0.5, 0.5, 20.0), hullc, Vector3(-0.1, 0.12, 0.08))
	_box(aft, Vector3(9.0, 9.0, 10.0), Vector3(0, 8.0, 10.0), _mat(Color(0.85, 0.83, 0.78)))     # the bridge
	_cyl(aft, 1.6, 1.4, 7.0, Vector3(0, 15.0, 15.0), _mat(Color(0.7, 0.18, 0.1)))               # the funnel
	_box(ship, Vector3(1.0, 14.0, 1.0), Vector3(0, 13.0, -40.0), rust)                          # a mast
	_label(ship, "M/S ALDEBARAN", Vector3(6.6, 3.0, -30.0), 0.02, PI * 0.5)
	# the beacon on the high point
	var bp := _on(hf, 60.0, -30.0)
	_cyl(n, 1.4, 1.1, 9.0, bp + Vector3(0, 4.5, 0), _mat(Color(0.9, 0.9, 0.88)))
	_cyl(n, 1.15, 1.15, 2.0, bp + Vector3(0, 6.5, 0), _mat(Color(0.8, 0.1, 0.08)))
	_cyl(n, 0.8, 0.6, 1.2, bp + Vector3(0, 9.6, 0), _mat(Color(1.0, 0.9, 0.6), 0.4, 0.0, 3.0))
	var bl := OmniLight3D.new()
	bl.light_color = Color(1.0, 0.85, 0.5)
	bl.omni_range = 60.0
	bl.light_energy = 2.0
	bl.position = bp + Vector3(0, 10.0, 0)
	n.add_child(bl)
	_label(n, "VRAKSKÄR", bp + Vector3(0, 13.0, 0), 0.03)

# ---------- Vulkanön ----------
func _volcano(pose: Transform3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.004
	var rnoise := FastNoiseLite.new()
	rnoise.seed = 78
	rnoise.frequency = 0.0035
	var hf := func(x: float, z: float) -> float:
		var r := Vector2(x, z).length()
		var a := atan2(z, x)
		# ridged flanks, a cone up to the crater's rim, the crater down inside
		var ridge := 18.0 * absf(sin(a * 7.0 + noise.get_noise_2d(x, z) * 3.0)) * smoothstep(1400.0, 300.0, r)
		var cone := 540.0 * pow(maxf(0.0, 1.0 - r / 1500.0), 1.35) + ridge + 22.0 * noise.get_noise_2d(x * 2.0, z * 2.0)
		if r < 190.0: cone = lerpf(400.0, cone, smoothstep(120.0, 190.0, r))
		return shore(cone, r, 1480.0 + 50.0 * noise.get_noise_2d(x * 3.0, z * 3.0))
	var n := _add("Vulkanön", pose, 1650.0, 0.0, hf)
	_ground(n, 1800.0, hf, func(x: float, z: float, h: float) -> Color:
		var r := Vector2(x, z).length()
		if h < 3.0: return Color(0.12, 0.11, 0.11)                     # black sand
		var g := 0.5 + 0.5 * rnoise.get_noise_2d(x, z)
		# jungle low down, giving way to bare ash and old lava higher up, sulphur round the rim
		var green := (1.0 - smoothstep(80.0, 260.0, h + 60.0 * (g - 0.5))) * smoothstep(1520.0, 1380.0, r)
		var rock := Color(0.3, 0.26, 0.24).lerp(Color(0.44, 0.34, 0.28), g)
		rock = rock.lerp(Color(0.2, 0.19, 0.19), smoothstep(300.0, 460.0, h))
		if r < 260.0: rock = rock.lerp(Color(0.62, 0.52, 0.28), 0.4)
		return rock.lerp(Color(0.2, 0.36, 0.14).lerp(Color(0.28, 0.42, 0.16), g), green), 90, 160)
	# the lava lake in the crater, and a glowing tongue down the south-east flank
	_lava_mat = _mat(Color(1.0, 0.38, 0.08), 0.5, 0.0, 3.0)
	_lava_mat = _lava_mat.duplicate()
	var lake := _cyl(n, 115.0, 115.0, 2.0, lay(pose, 0, 0, 402.0), _lava_mat, Vector3.ZERO, 32)
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.45, 0.15)
	lt.light_energy = 6.0
	lt.omni_range = 600.0
	lt.position = Vector3(0, 440.0, 0)
	n.add_child(lt)
	for k in 26:
		var r0 := 190.0 + k * 34.0
		var a := 0.75 + 0.05 * sin(k * 0.9)
		var x := cos(a) * r0
		var z := sin(a) * r0
		var p := _on(hf, x, z)
		var seg := _box(n, Vector3(10.0 + 4.0 * sin(k), 1.2, 38.0), p + Vector3(0, 0.4, 0), _lava_mat)
		seg.look_at_from_position(p + Vector3(0, 0.4, 0), _on(hf, cos(a) * (r0 + 34.0), sin(a) * (r0 + 34.0)) + Vector3(0, 0.4, 0), Vector3.UP)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# smoke, rolling up out of the crater
	var sm := SphereMesh.new()
	sm.radius = 0.5; sm.height = 1.0; sm.radial_segments = 12; sm.rings = 6
	for i in 8:
		var s := MeshInstance3D.new()
		s.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.35, 0.33, 0.32, 0.5)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		s.material_override = m
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(s)
		_smoke.append(s)
	_label(n, "VULKANÖN", _on(hf, 1460.0, 0.0) + Vector3(0, 30.0, 0), 0.06, -PI * 0.5)

# ---------- Palmön ----------
func _palm(pose: Transform3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.008
	var hf := func(x: float, z: float) -> float:
		var r := Vector2(x, z).length() * (1.0 + 0.18 * noise.get_noise_2d(x, z))
		var h := 3.2 * (1.0 - smoothstep(0.0, 380.0, r)) + 9.0 * maxf(0.0, 1.0 - Vector2(x + 60.0, z - 40.0).length() / 140.0)
		return shore(h + 0.5, r, 395.0)
	var n := _add("Palmön", pose, 520.0, 620.0, hf)
	_ground(n, 700.0, hf, func(x: float, z: float, h: float) -> Color:
		if h < 1.4: return Color(0.8, 0.74, 0.6)                        # white sand
		var g := smoothstep(1.4, 3.0, h)
		return Color(0.8, 0.74, 0.6).lerp(Color(0.38, 0.55, 0.22).lerp(Color(0.28, 0.45, 0.16), 0.5 + 0.5 * noise.get_noise_2d(x * 4.0, z * 4.0)), g))
	var R := Rng.new(808)
	var trunk := _mat(Color(0.5, 0.4, 0.28))
	var frond := _mat(Color(0.25, 0.5, 0.18), 0.7)
	var palms: Array = []
	var tries := 0
	while palms.size() < 34 and tries < 500:
		tries += 1
		var a := R.next() * TAU
		var r := 120.0 + R.next() * 260.0
		var x := cos(a) * r
		var z := sin(a) * r
		if hf.call(x, z) < 1.2: continue
		palms.append(Vector2(x, z))
		_palm_tree(n, _on(hf, x, z), 7.0 + R.next() * 6.0, R.next() * TAU, 0.18 + R.next() * 0.25, trunk, frond)
	# the beach hut, the hammock between two palms, the jetty
	var hp := _on(hf, 300.0, 120.0)
	var hut := Node3D.new()
	hut.position = hp
	hut.rotation.y = -0.4
	n.add_child(hut)
	var bamboo := _mat(Color(0.7, 0.6, 0.38))
	var thatch := _mat(Color(0.62, 0.5, 0.3))
	for sx in [-2.0, 2.0]:
		for sz in [-1.6, 1.6]:
			_cyl(hut, 0.1, 0.1, 2.6, Vector3(sx, 1.3, sz), bamboo)
	_box(hut, Vector3(4.4, 0.15, 3.6), Vector3(0, 0.5, 0), bamboo)
	_box(hut, Vector3(4.2, 1.6, 0.08), Vector3(0, 1.3, -1.6), bamboo)
	_cyl(hut, 3.6, 0.05, 1.8, Vector3(0, 3.4, 0), thatch, Vector3.ZERO, 8)
	_label(hut, "BAR", Vector3(0, 2.4, 1.7), 0.01)
	var h0 := _on(hf, 250.0, 60.0)
	var h1 := _on(hf, 256.0, 66.0)
	_palm_tree(n, h0, 9.0, 0.3, 0.12, trunk, frond)
	_palm_tree(n, h1, 9.5, 2.8, 0.1, trunk, frond)
	var hm := _box(n, Vector3(0.9, 0.08, 7.6), (h0 + h1) * 0.5 + Vector3(0, 1.1, 0), _mat(Color(0.85, 0.25, 0.2)))
	hm.look_at_from_position((h0 + h1) * 0.5 + Vector3(0, 1.1, 0), h1 + Vector3(0, 1.1, 0), Vector3.UP)
	var jp := _on(hf, 420.0, -60.0)
	var jet := Node3D.new()
	jet.position = lay(pose, jp.x, jp.z, 0.7)
	jet.rotation.y = -PI * 0.5 + 0.14
	n.add_child(jet)
	_box(jet, Vector3(2.2, 0.2, 60.0), Vector3(0, 0, -30.0), _mat(Color(0.55, 0.42, 0.3)))
	for k in 9:
		for sx in [-1.0, 1.0]:
			_cyl(jet, 0.12, 0.12, 4.0, Vector3(sx, -1.8, -k * 7.0), _mat(Color(0.4, 0.3, 0.22)))
	_label(n, "PALMÖN", _on(hf, -60.0, 40.0) + Vector3(0, 22.0, 0), 0.04)

func _palm_tree(parent: Node3D, base: Vector3, h: float, yaw: float, lean: float, trunk: Material, frond: Material) -> void:
	var t := Node3D.new()
	t.position = base
	t.rotation.y = yaw
	parent.add_child(t)
	# a trunk that leans and curves back up: a few segments
	var p := Vector3.ZERO
	var segs := 5
	var dir := Vector3(sin(lean), cos(lean), 0).normalized()
	for k in segs:
		var len := h / segs
		var q := p + dir * len
		var c := _cyl(t, 0.22 - k * 0.02, 0.2 - k * 0.02, len, (p + q) * 0.5, trunk)
		c.basis = Basis(Quaternion(Vector3.UP, dir))
		p = q
		dir = dir.rotated(Vector3.FORWARD, -lean * 0.35).normalized()
	# the crown: drooping fronds round the top
	for k in 8:
		var a := k * TAU / 8.0 + 0.3
		var f := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.05, 3.2)
		f.mesh = bm
		f.material_override = frond
		f.position = p + Vector3(cos(a) * 1.4, -0.4, sin(a) * 1.4)
		f.rotation = Vector3(0.0, -a + PI * 0.5, 0.0)
		f.rotate_object_local(Vector3.RIGHT, 0.45)
		t.add_child(f)
	for k in 3:
		_cyl(t, 0.16, 0.16, 0.3, p + Vector3(cos(k * 2.1) * 0.25, -0.35, sin(k * 2.1) * 0.25), _mat(Color(0.35, 0.25, 0.12)))   # coconuts

# ---------- Australia ----------
var continent: Continent

func _australia() -> void:
	# out past Palmön, its north coast facing home across the tropics: x east, z south
	var rho := 125000.0
	var phi := 0.86
	var a: Array = Planet.at(rho, phi)
	var n: Vector3 = a[1]
	var ur := ((Planet.at(rho + 10.0, phi)[0] as Vector3) - (a[0] as Vector3)).normalized()
	ur = (ur - n * ur.dot(n)).normalized()
	var pose := Transform3D(Basis(n.cross(ur), n, ur).orthonormalized(), a[0])
	var t0 := Time.get_ticks_msec()
	continent = Continent.new()
	continent.name = "Australia"
	add_child(continent)
	continent.setup(pose)
	print("  australia %d ms" % (Time.get_ticks_msec() - t0))
	list.append({"name": "Australia", "pose": pose, "size": 34000.0, "shallow": 0.0, "height": continent.height, "node": continent, "hello": HELLO["Australia"], "place": continent.place, "local": continent.local, "grip": continent.grip, "solid": continent.solid_true})

# ---------- Antipoden ----------
func _antipode(pose: Transform3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 404
	noise.frequency = 0.01
	var hf := func(x: float, z: float) -> float:
		var r := Vector2(x, z).length() * (1.0 + 0.12 * noise.get_noise_2d(x * 0.3, z * 0.3))
		var ice := 3.0 + 2.5 * maxf(0.0, noise.get_noise_2d(x, z)) + 7.0 * pow(maxf(0.0, absf(noise.get_noise_2d(x * 0.4 + 500.0, z * 0.4)) * -1.0 + 0.12) / 0.12, 3.0)
		# icebergs out on the water
		for b in [Vector2(1500, 300), Vector2(-1300, 900), Vector2(600, -1500), Vector2(-900, -1200), Vector2(1800, -700)]:
			var d := Vector2(x, z).distance_to(b)
			if d < 150.0: return maxf(-30.0, 26.0 * (1.0 - pow(d / 140.0, 4.0)) + 4.0 * noise.get_noise_2d(x * 3.0, z * 3.0))
		return shore(ice, r, 1180.0)
	var n := _add("Antipoden", pose, 2000.0, 0.0, hf)
	_ground(n, 2100.0, hf, func(x: float, z: float, h: float) -> Color:
		if h < 0.0: return Color(0.35, 0.45, 0.55)
		# wind-scoured blue ice in streaks, drifted snow between, the ridges whiter
		var streak := 0.5 + 0.5 * sin(x * 0.02 + 6.0 * noise.get_noise_2d(x * 0.5, z * 0.5))
		var c := Color(0.88, 0.92, 0.97).lerp(Color(0.55, 0.7, 0.86), smoothstep(0.55, 0.95, streak) * 0.8)
		return c.lerp(Color(0.97, 0.98, 1.0), smoothstep(5.0, 9.0, h)), 110, 180)
	# the station: two orange huts on skids, a mast, a flag that hasn't been changed in years
	var sp := _on(hf, 0.0, 0.0)
	var st := Node3D.new()
	st.position = sp
	n.add_child(st)
	var orange := _mat(Color(0.95, 0.45, 0.12), 0.6)
	_box(st, Vector3(10.0, 3.2, 4.0), Vector3(0, 2.1, 0), orange)
	_box(st, Vector3(6.0, 3.2, 4.0), Vector3(9.0, 2.1, 6.0), orange)
	for sx in [-4.0, 4.0]:
		_box(st, Vector3(0.3, 0.3, 4.4), Vector3(sx, 0.4, 0), _mat(Color(0.3, 0.3, 0.3)))
	for k in 4:
		_box(st, Vector3(1.2, 0.9, 0.05), Vector3(-3.5 + k * 2.3, 2.5, 2.03), _mat(Color(0.2, 0.25, 0.3), 0.2, 0.0, 0.4))
	_cyl(st, 0.12, 0.08, 22.0, Vector3(-8.0, 11.0, -3.0), _mat(Color(0.75, 0.75, 0.75), 0.4, 0.8))
	_cyl(st, 0.04, 0.04, 5.0, Vector3(4.0, 2.5, -5.0), _mat(Color(0.7, 0.7, 0.7)))
	_box(st, Vector3(1.8, 1.1, 0.03), Vector3(4.9, 4.4, -5.0), _mat(Color(0.2, 0.35, 0.75)))
	_label(st, "ANTIPODEN", Vector3(0, 4.3, 2.05), 0.012)
	_label(n, "ANTIPODEN", sp + Vector3(0, 40.0, 0), 0.05)

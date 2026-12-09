class_name MoonLand
extends Node3D
## The Moon's landing country: a 6 km square of grey regolith far off beyond the Earth's map
## (so far that nothing of the Earth shows), rolling and pocked with craters of every size, their
## rims a shade brighter, a smooth dark mare in the middle where Månbas Ett stands: a squat
## four-legged lander with its ladder, a Swedish flag, a sign, a few boulders. Walk it in a sixth
## of the Earth's gravity; the Earth hangs in the black sky (space.gd draws it).

const O := Vector2(0.0, -70000.0)      # its middle
const HALF := 3000.0
const N := 160                          # grid cells a side
const CS := HALF * 2.0 / N

var H := PackedFloat32Array()
var col: CityCollision
var rng := RandomNumberGenerator.new()

func contains(x: float, z: float, m := 0.0) -> bool:
	return absf(x - O.x) < HALF - m and absf(z - O.y) < HALF - m

func rect() -> Rect2: return Rect2(O.x - HALF, O.y - HALF, HALF * 2.0, HALF * 2.0)

func ground(x: float, z: float) -> float:
	var fx := clampf((x - O.x + HALF) / CS, 0.0, N - 0.001)
	var fz := clampf((z - O.y + HALF) / CS, 0.0, N - 0.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var w := fz - j
	var n := j * (N + 1) + i
	return (H[n] * (1 - u) + H[n + 1] * u) * (1 - w) + (H[n + N + 1] * (1 - u) + H[n + N + 2] * u) * w

## Where the base is (and where you arrive if you come down near the middle).
func base_at() -> Vector3:
	var b := O + Vector2(30, 40)
	return Vector3(b.x, ground(b.x, b.y), b.y)

func build(collision: CityCollision) -> void:
	col = collision
	rng.seed = 1969
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.0007
	noise.fractal_octaves = 4
	H.resize((N + 1) * (N + 1))
	for j in N + 1:
		for i in N + 1:
			var x := -HALF + i * CS
			var z := -HALF + j * CS
			var r := Vector2(x, z).length()
			# rolling highlands, smoothed to a level mare round the base
			var h := noise.get_noise_2d(x, z) * 90.0 + noise.get_noise_2d(x * 3.1, z * 3.1) * 18.0
			h *= smoothstep(250.0, 900.0, r)
			H[j * (N + 1) + i] = h
	# craters: a bowl, a raised rim, a little central peak in the big ones
	var craters := []
	for k in 90:
		var cr := 40.0 + pow(rng.randf(), 2.6) * 520.0
		var c := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		if c.length() < 380.0 + cr: continue
		craters.append([c, cr])
	# two close by to look at from the base
	craters.append([Vector2(-420, 260), 120.0])
	craters.append([Vector2(380, -520), 210.0])
	for cc in craters:
		var c: Vector2 = cc[0]
		var cr: float = cc[1]
		for j in N + 1:
			var z := -HALF + j * CS
			if absf(z - c.y) > cr * 1.8: continue
			for i in N + 1:
				var x := -HALF + i * CS
				var d := Vector2(x, z).distance_to(c) / cr
				if d > 1.8: continue
				var dh := 0.0
				if d < 1.0: dh = -cr * 0.22 * (1.0 - d * d) + cr * 0.06 * smoothstep(0.7, 1.0, d)
				else: dh = cr * 0.06 * (1.0 - smoothstep(1.0, 1.8, d))
				if cr > 250.0 and d < 0.18: dh += cr * 0.08 * (1.0 - d / 0.18)
				H[j * (N + 1) + i] += dh
	_mesh(craters)
	_base()
	print("  moon: %d craters" % craters.size())

func _mesh(craters: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vals := PackedFloat32Array()
	vals.resize((N + 1) * (N + 1))
	for j in N + 1:
		for i in N + 1:
			var x := -HALF + i * CS
			var z := -HALF + j * CS
			var v := 0.5 + 0.06 * sin(x * 0.013 + z * 0.007) + 0.04 * sin(z * 0.021)
			vals[j * (N + 1) + i] = lerpf(v * 0.78, v, smoothstep(250.0, 900.0, Vector2(x, z).length()))   # the mare darker
	# crater rims a shade brighter, bright ejecta round the big ones (each crater over its own patch)
	for cc in craters:
		var c: Vector2 = cc[0]
		var cr: float = cc[1]
		var reach := cr * (2.6 if cr > 200.0 else 1.25)
		for j in range(maxi(0, int((c.y - reach + HALF) / CS)), mini(N, int((c.y + reach + HALF) / CS)) + 1):
			for i in range(maxi(0, int((c.x - reach + HALF) / CS)), mini(N, int((c.x + reach + HALF) / CS)) + 1):
				var d := Vector2(-HALF + i * CS, -HALF + j * CS).distance_to(c) / cr
				var n := j * (N + 1) + i
				if d > 0.85 and d < 1.25: vals[n] += 0.1 * (1.0 - absf(d - 1.05) / 0.2)
				if cr > 200.0 and d > 1.2 and d < 2.6: vals[n] += 0.05 * (1.0 - (d - 1.2) / 1.4)
	var cols := PackedColorArray()
	cols.resize(vals.size())
	for n in vals.size(): cols[n] = Color(vals[n], vals[n] * 0.98, vals[n] * 0.95) * 0.62   # dark as worn asphalt, really
	for j in N:
		for i in N:
			var a := j * (N + 1) + i
			var idx := [a, a + 1, a + N + 2, a, a + N + 2, a + N + 1]
			for q in idx:
				var qi: int = q
				var x := O.x - HALF + (qi % (N + 1)) * CS
				var z := O.y - HALF + (qi / (N + 1)) * CS
				st.set_color(cols[qi])
				st.add_vertex(Vector3(x, H[qi], z))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/moon_ground.gdshader")
	mi.material_override = m
	add_child(mi)

## Månbas Ett: the lander on its four legs with the ladder down, a Swedish flag, a sign, boulders.
func _base() -> void:
	var b := base_at()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.85, 0.66, 0.25)
	gold.metallic = 0.9
	gold.roughness = 0.35
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.9, 0.9, 0.88)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.45, 0.46, 0.48)
	grey.metallic = 0.6
	var lander := Node3D.new()
	lander.position = b
	add_child(lander)
	_box(lander, Vector3(3.6, 1.6, 3.6), Vector3(0, 2.2, 0), gold)
	_box(lander, Vector3(2.4, 1.8, 2.4), Vector3(0, 3.9, 0), white, Vector3(0, PI / 4, 0))
	_box(lander, Vector3(1.0, 0.8, 1.0), Vector3(0, 5.2, 0), white)
	for k in 4:
		var a := PI / 4 + k * PI / 2
		var foot := Vector3(cos(a) * 3.2, 0.1, sin(a) * 3.2)
		_strut(lander, Vector3(cos(a) * 1.6, 2.0, sin(a) * 1.6), foot, 0.08, grey)
		_box(lander, Vector3(0.9, 0.1, 0.9), foot, grey)
	for k in 6:
		_box(lander, Vector3(0.5, 0.05, 0.12), Vector3(0, 0.4 + k * 0.3, 2.0), grey)
	col.add_box(b.x - 1.8, b.z - 1.8, b.x + 1.8, b.z + 1.8, b.y + 1.3, b.y + 5.6)
	# the flag: blue with the yellow cross, held out stiff on a top bar
	var fp := b + Vector3(7, 0, -3)
	fp.y = ground(fp.x, fp.z)
	_box(self, Vector3(0.05, 2.6, 0.05), fp + Vector3(0, 1.3, 0), grey)
	var flag := Node3D.new()
	flag.position = fp + Vector3(0.62, 2.2, 0)
	add_child(flag)
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.0, 0.32, 0.62)
	var yel := StandardMaterial3D.new()
	yel.albedo_color = Color(1.0, 0.8, 0.0)
	_box(flag, Vector3(1.2, 0.75, 0.02), Vector3.ZERO, blue)
	_box(flag, Vector3(1.2, 0.15, 0.03), Vector3(0, 0, 0), yel)
	_box(flag, Vector3(0.15, 0.75, 0.03), Vector3(-0.15, 0, 0), yel)
	var sign := Label3D.new()
	sign.text = "MÅNBAS ETT\nLandningsplats · est. 2026"
	sign.font_size = 64
	sign.pixel_size = 0.006
	sign.position = b + Vector3(-5, 1.6, 4)
	sign.position.y = ground(sign.position.x, sign.position.z) + 1.4
	sign.modulate = Color(0.95, 0.95, 0.9)
	sign.outline_size = 8
	add_child(sign)
	_box(self, Vector3(0.06, 1.2, 0.06), Vector3(sign.position.x, sign.position.y - 0.8, sign.position.z - 0.05), grey)
	# boulders strewn about
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.42, 0.41, 0.4)
	rock.roughness = 1.0
	for k in 40:
		var q := Vector2(b.x, b.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(14.0, 400.0)
		var s := rng.randf_range(0.4, 2.2)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = s; sm.height = s * 1.3; sm.radial_segments = 7; sm.rings = 4
		mi.mesh = sm
		mi.material_override = rock
		mi.position = Vector3(q.x, ground(q.x, q.y) + s * 0.2, q.y)
		mi.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		add_child(mi)
		if s > 1.0: col.add_circle(q.x, q.y, s * 0.8, mi.position.y - 1.0, mi.position.y + s * 0.6)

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

func _strut(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r; c.bottom_radius = r; c.height = a.distance_to(b); c.radial_segments = 8; c.rings = 1
	mi.mesh = c
	mi.material_override = m
	var d := (b - a).normalized()
	var x := (Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.FORWARD).cross(d).normalized()
	mi.transform = Transform3D(Basis(x, d, x.cross(d)), (a + b) * 0.5)
	parent.add_child(mi)

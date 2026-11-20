class_name Supercar
extends RefCounted
## The model for the one hypercar in town, the "Vind RS": an original mid-engined wedge, low and
## wide, with a long glass canopy, side intakes, a fixed rear wing on swan-neck posts, LED light
## bars and big wheels. Built as a lofted body from a side profile. Local +Z forward (like the
## fleet's cars); 4.6 m long, 2.04 m wide, 1.14 m tall.

## Profile stations from nose to tail: [z, top height, top half-width, bottom half-width, bottom height]
const BODY := [
	[2.32, 0.42, 0.55, 0.86, 0.22], [2.15, 0.56, 0.86, 0.98, 0.16], [1.75, 0.72, 0.92, 1.0, 0.13],
	[1.15, 0.86, 0.9, 1.0, 0.13], [0.55, 0.92, 0.82, 0.96, 0.13], [-0.4, 0.98, 0.8, 0.94, 0.13],
	[-1.2, 0.98, 0.9, 1.02, 0.13], [-1.85, 0.94, 0.94, 1.02, 0.14], [-2.25, 0.86, 0.9, 0.98, 0.2],
	[-2.32, 0.6, 0.86, 0.94, 0.26],
]
## The glass canopy over the cabin: [z, height, half-width]
const CANOPY := [[1.05, 0.86, 0.72], [0.62, 1.04, 0.66], [0.1, 1.14, 0.6], [-0.5, 1.12, 0.58], [-1.1, 1.0, 0.62], [-1.6, 0.95, 0.66]]

static func _loft(st: SurfaceTool, rings: Array, colr: Color, cap := true) -> void:
	st.set_color(colr)
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		for k in a.size():
			var k2: int = (k + 1) % a.size()
			st.add_vertex(a[k]); st.add_vertex(b[k]); st.add_vertex(b[k2])
			st.add_vertex(a[k]); st.add_vertex(b[k2]); st.add_vertex(a[k2])
	if cap:
		for r in [rings[0], rings[rings.size() - 1]]:
			var c := Vector3.ZERO
			for v in r: c += v
			c /= r.size()
			for k in r.size():
				var k2: int = (k + 1) % r.size()
				if r == rings[0]:
					st.add_vertex(c); st.add_vertex(r[k]); st.add_vertex(r[k2])
				else:
					st.add_vertex(c); st.add_vertex(r[k2]); st.add_vertex(r[k])

static func _mat(c: Color, rough := 0.3, metal := 0.0, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if unshaded: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## Returns the model; meta "head" and "tail" hold the lamp materials, "wheels" the wheel nodes.
static func build(paint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "VindRS"
	# body: each station a six-sided section (flat floor, flared sills, tumblehome to the top)
	var rings := []
	for s in BODY:
		var z: float = s[0]
		var yt: float = s[1]
		var wt: float = s[2]
		var wb: float = s[3]
		var yb: float = s[4]
		var ym := yb + (yt - yb) * 0.42
		rings.append([Vector3(-wb * 0.82, yb, z), Vector3(-wb, ym, z), Vector3(-wt, yt, z), Vector3(wt, yt, z), Vector3(wb, ym, z), Vector3(wb * 0.82, yb, z)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st, rings, Color.WHITE)
	st.generate_normals()
	var body := MeshInstance3D.new()
	body.mesh = st.commit()
	body.material_override = _mat(paint, 0.22, 0.35)
	root.add_child(body)
	# canopy
	var crings := []
	for c in CANOPY:
		var z: float = c[0]
		var h: float = c[1]
		var w: float = c[2]
		var base := 0.0
		for i in BODY.size() - 1:
			if z <= BODY[i][0] and z >= BODY[i + 1][0]:
				var t: float = (BODY[i][0] - z) / (BODY[i][0] - BODY[i + 1][0])
				base = lerpf(BODY[i][1], BODY[i + 1][1], t)
		crings.append([Vector3(-w - 0.08, base - 0.02, z), Vector3(-w * 0.8, h, z), Vector3(w * 0.8, h, z), Vector3(w + 0.08, base - 0.02, z)])
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st2, crings, Color.WHITE)
	st2.generate_normals()
	var glass := MeshInstance3D.new()
	glass.mesh = st2.commit()
	glass.material_override = _mat(Color(0.06, 0.08, 0.1), 0.05, 0.6)
	root.add_child(glass)
	var black := _mat(Color(0.03, 0.03, 0.035), 0.5)
	var carbon := _mat(Color(0.08, 0.085, 0.09), 0.35, 0.3)
	# side intakes behind the doors, a splitter, a diffuser with fins
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.06, 0.32, 0.9), Vector3(sx * 0.99, 0.5, -0.75), black, Vector3(0, sx * 0.12, 0))
		_box(root, Vector3(0.05, 0.08, 2.0), Vector3(sx * 1.0, 0.18, 0.1), carbon)                    # side skirt
		_box(root, Vector3(0.04, 0.12, 0.2), Vector3(sx * 0.82, 0.86, 0.95), carbon)                   # mirror stalk
		_box(root, Vector3(0.12, 0.09, 0.2), Vector3(sx * 0.9, 0.92, 0.95), _mat(paint, 0.22, 0.35))   # mirror
	_box(root, Vector3(1.9, 0.04, 0.3), Vector3(0, 0.12, 2.25), carbon)
	_box(root, Vector3(1.6, 0.18, 0.4), Vector3(0, 0.2, -2.15), carbon)
	for fx in [-0.5, -0.17, 0.17, 0.5]:
		_box(root, Vector3(0.03, 0.2, 0.4), Vector3(fx, 0.22, -2.15), carbon)
	# engine cover louvres
	for k in 5:
		_box(root, Vector3(1.1, 0.02, 0.06), Vector3(0, 0.985, -1.3 - k * 0.14), black)
	# the wing: two swan-neck posts and a broad blade
	for sx in [-0.45, 0.45]:
		_box(root, Vector3(0.05, 0.42, 0.14), Vector3(sx, 1.12, -2.05), carbon, Vector3(0.35, 0, 0))
	_box(root, Vector3(1.86, 0.04, 0.36), Vector3(0, 1.33, -2.12), carbon, Vector3(-0.12, 0, 0))
	for sx in [-0.95, 0.95]:
		_box(root, Vector3(0.03, 0.22, 0.42), Vector3(sx, 1.3, -2.12), carbon)
	# lamps: a thin LED bar front and back
	var head := _mat(Color(0.55, 0.55, 0.52), 0.2, 0.0, true)
	var tail := _mat(Color(0.35, 0.04, 0.03), 0.2, 0.0, true)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.42, 0.035, 0.05), Vector3(sx * 0.58, 0.6, 2.2), head, Vector3(0, sx * 0.35, 0))
	_box(root, Vector3(1.7, 0.04, 0.04), Vector3(0, 0.78, -2.31), tail)
	# wheels: big rims behind thin tyres
	var wheels := []
	var tyre := _mat(Color(0.05, 0.05, 0.055), 0.9)
	var rim := _mat(Color(0.12, 0.12, 0.13), 0.25, 0.8)
	var disc := _mat(Color(0.75, 0.15, 0.1), 0.4)
	for wz in [1.45, -1.4]:
		for sx in [-1.0, 1.0]:
			var wn := Node3D.new()
			wn.position = Vector3(sx * 0.9, 0.36, wz)
			root.add_child(wn)
			wheels.append(wn)
			var c := CylinderMesh.new()
			c.top_radius = 0.36; c.bottom_radius = 0.36; c.height = 0.3 if wz < 0 else 0.26; c.radial_segments = 20; c.rings = 1
			var t := MeshInstance3D.new()
			t.mesh = c
			t.material_override = tyre
			t.rotation.z = PI / 2
			wn.add_child(t)
			var r := CylinderMesh.new()
			r.top_radius = 0.27; r.bottom_radius = 0.27; r.height = c.height + 0.02; r.radial_segments = 10; r.rings = 1
			var rm := MeshInstance3D.new()
			rm.mesh = r
			rm.material_override = rim
			rm.rotation.z = PI / 2
			wn.add_child(rm)
			_box(wn, Vector3(0.04, 0.16, 0.12), Vector3(-sx * 0.1, 0.12, 0.08), disc)    # brake caliper
	root.set_meta("head", head)
	root.set_meta("tail", tail)
	root.set_meta("wheels", wheels)
	return root

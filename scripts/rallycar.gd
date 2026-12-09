class_name RallyCar
extends RefCounted
## The rally car at Skåneringen, the "Ulv R4": an original compact three-door hatch built for the
## stages, in the team's white with a blue skirt and a yellow stripe between, number 7 on the doors
## and roof. Squat and wide: bolted-on arch flares over white gravel wheels, a bonnet light pod of
## four spot lamps, a roof scoop, a tall rear wing on the hatch, red mud flaps, tow hooks, a
## splitter. Lofted from a side profile like the Vind RS (supercar.gd). Local +Z forward;
## 4.1 m long, 1.9 m wide over the flares, 1.45 m tall.

## Body stations, nose to tail: [z, shoulder height, shoulder half-width, sill half-width, sill height]
const BODY := [
	[2.05, 0.6, 0.66, 0.8, 0.26], [1.95, 0.76, 0.8, 0.88, 0.21], [1.45, 0.88, 0.84, 0.9, 0.19],
	[0.8, 0.94, 0.85, 0.9, 0.19], [-0.2, 0.96, 0.85, 0.9, 0.19], [-1.2, 0.97, 0.84, 0.9, 0.2],
	[-1.8, 0.95, 0.82, 0.88, 0.26], [-2.02, 0.88, 0.78, 0.84, 0.32],
]
## The glasshouse: [z, height, half-width]
const GLASS := [[0.98, 0.93, 0.8], [0.3, 1.38, 0.68], [-1.1, 1.41, 0.68], [-1.72, 1.13, 0.75], [-1.9, 0.99, 0.78]]

const WHITE := Color(0.94, 0.94, 0.92)
const BLUE := Color(0.08, 0.2, 0.52)
const YELLOW := Color(0.98, 0.78, 0.08)

static func _mat(c: Color, rough := 0.3, metal := 0.0, unshaded := false) -> StandardMaterial3D:
	return Supercar._mat(c, rough, metal, unshaded)

static func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return Supercar._box(parent, size, pos, m, rot)

static func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO, segs := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r; c.bottom_radius = r; c.height = h; c.radial_segments = segs; c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func _lbl(parent: Node3D, text: String, pos: Vector3, h: float, col: Color, yaw: float, outline := 0, outline_col := Color.BLACK) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = h / 96.0
	l.modulate = col
	l.outline_size = outline
	l.outline_modulate = outline_col
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = false
	parent.add_child(l)
	return l

## Returns the model; meta "head" and "tail" hold the lamp materials, "wheels" the wheel nodes
## (front pair first), like the Vind RS.
static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "UlvR4"
	# the body in two lofts: blue below the stripe line, white above
	var lower := []
	var upper := []
	for s in BODY:
		var z: float = s[0]
		var yt: float = s[1]
		var wt: float = s[2]
		var wb: float = s[3]
		var yb: float = s[4]
		var ym := yb + (yt - yb) * 0.4
		var wm := lerpf(wb, wt, 0.25)
		lower.append([Vector3(-wb * 0.85, yb, z), Vector3(-wb, yb + 0.08, z), Vector3(-wm, ym, z), Vector3(wm, ym, z), Vector3(wb, yb + 0.08, z), Vector3(wb * 0.85, yb, z)])
		upper.append([Vector3(-wm, ym, z), Vector3(-wt, yt, z), Vector3(-wt * 0.8, yt + 0.02, z), Vector3(wt * 0.8, yt + 0.02, z), Vector3(wt, yt, z), Vector3(wm, ym, z)])
	var paint_w := _mat(WHITE, 0.25, 0.2)
	var paint_b := _mat(BLUE, 0.25, 0.3)
	for part in [[lower, paint_b], [upper, paint_w]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Supercar._loft(st, part[0], Color.WHITE)
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = part[1]
		root.add_child(mi)
	# the yellow stripe along the join, both sides, kicking up over the rear arch
	var yel := _mat(YELLOW, 0.3, 0.1)
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.02, 0.07, 3.3), Vector3(sx * 0.885, 0.5, 0.15), yel)
		_box(root, Vector3(0.02, 0.07, 0.7), Vector3(sx * 0.875, 0.62, -1.6), yel, Vector3(0.35, 0, 0))
	# the glasshouse, a painted roof over it, the pillars
	var grings := []
	for g in GLASS:
		var z: float = g[0]
		var h: float = g[1]
		var w: float = g[2]
		var base := 0.96
		grings.append([Vector3(-w - 0.05, base - 0.01, z), Vector3(-w * 0.86, h, z), Vector3(w * 0.86, h, z), Vector3(w + 0.05, base - 0.01, z)])
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	Supercar._loft(st2, grings, Color.WHITE)
	st2.generate_normals()
	var glass := MeshInstance3D.new()
	glass.mesh = st2.commit()
	glass.material_override = _mat(Color(0.05, 0.07, 0.09), 0.05, 0.6)
	root.add_child(glass)
	_box(root, Vector3(1.2, 0.04, 1.42), Vector3(0, 1.415, -0.4), paint_w)
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.06, 0.5, 0.08), Vector3(sx * 0.73, 1.16, 0.66), paint_w, Vector3(-0.62, 0, sx * 0.12))   # A-pillar
		_box(root, Vector3(0.06, 0.44, 0.14), Vector3(sx * 0.73, 1.18, -0.35), paint_w)                              # B-pillar
		_box(root, Vector3(0.06, 0.4, 0.3), Vector3(sx * 0.74, 1.2, -1.42), paint_w, Vector3(0.55, 0, 0))            # C-pillar
	# the windscreen banner and the roof number
	_box(root, Vector3(1.3, 0.12, 0.01), Vector3(0, 1.3, 0.5), _mat(BLUE, 0.5), Vector3(-0.98, 0, 0))
	var bl := _lbl(root, "ULV RALLY TEAM", Vector3(0, 1.305, 0.508), 0.075, YELLOW, 0.0)
	bl.rotation.x = -0.98
	var rn := _box(root, Vector3(0.42, 0.005, 0.5), Vector3(0, 1.44, -0.55), _mat(WHITE, 0.6))
	var rl := _lbl(rn, "7", Vector3(0, 0.004, 0), 0.4, Color(0.05, 0.05, 0.06), 0.0)
	rl.rotation.x = -PI / 2
	# door number plates and the team's name along the skirt
	for sx: float in [-1.0, 1.0]:
		var plate := _box(root, Vector3(0.01, 0.34, 0.42), Vector3(sx * 0.875, 0.74, 0.35), _mat(WHITE, 0.6))
		_lbl(plate, "7", Vector3(sx * 0.007, -0.01, 0), 0.3, Color(0.05, 0.05, 0.06), sx * PI / 2)
		_lbl(root, "ULV", Vector3(sx * 0.915, 0.34, -0.25), 0.16, WHITE, sx * PI / 2)
		_lbl(root, "SKÅNERINGEN", Vector3(sx * 0.9, 0.85, -1.05), 0.07, BLUE, sx * PI / 2)
	# arch flares: chunky black boxes over each wheel
	var black := _mat(Color(0.04, 0.04, 0.045), 0.6)
	var wheels := []
	var tyre := _mat(Color(0.05, 0.05, 0.055), 0.95)
	var rim := _mat(Color(0.93, 0.93, 0.9), 0.35, 0.3)
	var disc := _mat(Color(0.55, 0.56, 0.58), 0.3, 0.8)
	for wz: float in [1.3, -1.28]:
		for sx: float in [-1.0, 1.0]:
			_box(root, Vector3(0.12, 0.1, 0.95), Vector3(sx * 0.93, 0.74, wz), black)
			_box(root, Vector3(0.1, 0.32, 0.12), Vector3(sx * 0.92, 0.55, wz + 0.44), black, Vector3(0.5, 0, 0))
			_box(root, Vector3(0.1, 0.32, 0.12), Vector3(sx * 0.92, 0.55, wz - 0.44), black, Vector3(-0.5, 0, 0))
			var wn := Node3D.new()
			wn.position = Vector3(sx * 0.82, 0.33, wz)
			root.add_child(wn)
			wheels.append(wn)
			var t := _cyl(wn, 0.33, 0.24, Vector3.ZERO, tyre, Vector3(0, 0, PI / 2), 20)
			t.name = "tyre"
			_cyl(wn, 0.21, 0.255, Vector3.ZERO, rim, Vector3(0, 0, PI / 2), 12)
			for k in 6:
				var a := TAU * k / 6.0
				_box(wn, Vector3(0.262, 0.03, 0.12), Vector3(0, cos(a) * 0.12, sin(a) * 0.12), rim, Vector3(-a, 0, 0))
			_cyl(wn, 0.05, 0.27, Vector3.ZERO, disc, Vector3(0, 0, PI / 2), 8)
			# mud flaps behind the wheels, red with the team's name
			var mf := _box(root, Vector3(0.3, 0.34, 0.012), Vector3(sx * 0.8, 0.22, wz - 0.48), _mat(Color(0.75, 0.08, 0.06), 0.9))
			_lbl(mf, "ULV", Vector3(0, 0.04, -0.008), 0.08, WHITE, PI)
	# the front: a black splitter and grille, a red tow hook, headlamps; the light pod on the bonnet
	_box(root, Vector3(1.62, 0.04, 0.3), Vector3(0, 0.17, 1.98), black)
	_box(root, Vector3(0.9, 0.14, 0.04), Vector3(0, 0.48, 2.06), black)
	_box(root, Vector3(0.06, 0.06, 0.14), Vector3(0.4, 0.26, 2.07), _mat(Color(0.8, 0.1, 0.06), 0.5))
	var head := _mat(Color(0.55, 0.55, 0.52), 0.2, 0.0, true)
	var tail := _mat(Color(0.35, 0.04, 0.03), 0.2, 0.0, true)
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.36, 0.13, 0.04), Vector3(sx * 0.55, 0.63, 2.0), head, Vector3(0, sx * 0.15, 0))
		_box(root, Vector3(0.22, 0.12, 0.04), Vector3(sx * 0.62, 0.8, -2.02), tail)
	var pod := _box(root, Vector3(1.18, 0.07, 0.3), Vector3(0, 0.88, 1.62), black, Vector3(0.12, 0, 0))
	for k in 4:
		var px := -0.45 + k * 0.3
		_cyl(pod, 0.115, 0.12, Vector3(px, 0.08, 0.05), black, Vector3(PI / 2, 0, 0), 16)
		_cyl(pod, 0.1, 0.02, Vector3(px, 0.08, 0.12), head, Vector3(PI / 2, 0, 0), 16)
	# a roof scoop, the rear wing on its posts, the exhaust
	_box(root, Vector3(0.36, 0.08, 0.3), Vector3(0, 1.46, 0.05), paint_w, Vector3(-0.1, 0, 0))
	_box(root, Vector3(0.3, 0.06, 0.01), Vector3(0, 1.47, 0.205), black)
	for sx: float in [-0.55, 0.55]:
		_box(root, Vector3(0.04, 0.28, 0.18), Vector3(sx, 1.34, -1.84), black, Vector3(0.25, 0, 0))
	_box(root, Vector3(1.6, 0.04, 0.34), Vector3(0, 1.48, -1.92), paint_w, Vector3(-0.1, 0, 0))
	_box(root, Vector3(1.6, 0.06, 0.02), Vector3(0, 1.505, -2.08), _mat(BLUE, 0.3))
	for sx: float in [-0.8, 0.8]:
		_box(root, Vector3(0.025, 0.22, 0.4), Vector3(sx, 1.46, -1.92), black)
	_cyl(root, 0.06, 0.2, Vector3(-0.5, 0.24, -2.05), _mat(Color(0.6, 0.6, 0.62), 0.3, 0.9), Vector3(PI / 2, 0, 0), 12)
	_box(root, Vector3(0.06, 0.06, 0.14), Vector3(0.45, 0.3, -2.06), _mat(Color(0.8, 0.1, 0.06), 0.5))
	# mirrors
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.16, 0.1, 0.12), Vector3(sx * 0.92, 1.03, 0.78), paint_w)
	root.set_meta("head", head)
	root.set_meta("tail", tail)
	root.set_meta("wheels", wheels)
	return root

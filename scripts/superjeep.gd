class_name SuperJeep
extends RefCounted
## Iceland's Super Jeep: a big old boxy four-by-four lifted over 38-inch tyres for the F-roads and
## the glacier rivers. Wide black arch flares over the tyres, a snorkel up the right-hand pillar so
## the engine breathes above the water in a ford, a bull bar with a winch, a roof rack with a light
## bar and the jerrycans, a spare on the tailgate, mud flaps. A made-up tour outfit's name on the
## doors. Local +Z forward; about 5.0 m long, 2.25 m wide over the flares, 2.35 m tall.

const WHEEL_R := 0.48        # 38 inches
const WHEEL_Z := [1.45, -1.4]
const WHEEL_X := 1.0

static func _mat(c: Color, rough := 0.4, metal := 0.0, unshaded := false) -> StandardMaterial3D:
	return Supercar._mat(c, rough, metal, unshaded)

static func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return Supercar._box(parent, size, pos, m, rot)

## Returns the model; meta "head" and "tail" hold the lamp materials, "wheels" the wheel nodes
## (front pair first), like the other cars with their own models.
static func build(paint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "SuperJeep"
	var body := _mat(paint, 0.35, 0.15)
	var black := _mat(Color(0.06, 0.06, 0.065), 0.8)
	var trim := _mat(Color(0.12, 0.12, 0.13), 0.6)
	var steel := _mat(Color(0.62, 0.63, 0.65), 0.3, 0.8)
	var glass := _mat(Color(0.1, 0.13, 0.16), 0.08, 0.3)
	var B := 0.92            # the body's floor, over the axles on the lift
	# the body: a tall box with a bonnet in front, the cabin's glass above the waistline
	_box(root, Vector3(1.92, 0.62, 4.7), Vector3(0, B + 0.31, -0.05), body)                     # lower body
	_box(root, Vector3(1.9, 0.08, 1.35), Vector3(0, B + 0.66, 1.62), body, Vector3(0.03, 0, 0))   # bonnet
	_box(root, Vector3(1.86, 0.62, 3.0), Vector3(0, B + 0.95, -0.72), glass)                    # glasshouse
	# pillars over the glass, so it reads as windows and not a black slab
	for pz: float in [0.74, -0.05, -0.9, -2.18]:
		_box(root, Vector3(1.9, 0.6, 0.1), Vector3(0, B + 0.95, pz), body)
	_box(root, Vector3(1.9, 0.1, 3.05), Vector3(0, B + 1.3, -0.72), body)                       # roof
	_box(root, Vector3(1.88, 0.56, 0.06), Vector3(0, B + 0.95, 0.8), glass, Vector3(-0.22, 0, 0))   # windscreen
	# the grille, the bull bar and its winch
	_box(root, Vector3(1.4, 0.36, 0.05), Vector3(0, B + 0.38, 2.32), trim)
	for k in 6:
		_box(root, Vector3(0.04, 0.3, 0.06), Vector3(-0.5 + k * 0.2, B + 0.38, 2.34), black)
	_box(root, Vector3(1.9, 0.1, 0.1), Vector3(0, B + 0.02, 2.5), black)
	for sx: float in [-0.45, 0.45]:
		_box(root, Vector3(0.08, 0.6, 0.08), Vector3(sx, B + 0.24, 2.5), black)
	_box(root, Vector3(1.0, 0.08, 0.08), Vector3(0, B + 0.52, 2.5), black)
	_box(root, Vector3(0.5, 0.18, 0.2), Vector3(0, B - 0.04, 2.42), trim)                         # winch drum
	# lamps: round headlamps in the grille's ends, tail lamps high on the back corners
	var head := _mat(Color(0.55, 0.55, 0.52), 0.2, 0.0, true)
	var tail := _mat(Color(0.35, 0.04, 0.03), 0.2, 0.0, true)
	for sx: float in [-1.0, 1.0]:
		RallyCar._cyl(root, 0.11, 0.04, Vector3(sx * 0.78, B + 0.42, 2.34), head, Vector3(PI / 2, 0, 0), 14)
		_box(root, Vector3(0.12, 0.34, 0.04), Vector3(sx * 0.88, B + 0.42, -2.42), tail)
		_box(root, Vector3(0.14, 0.12, 0.05), Vector3(sx * 0.86, B + 0.2, 2.36), _mat(Color(0.95, 0.6, 0.15), 0.3))   # indicators
	# the roof rack, a light bar along its front, two jerrycans and a shovel
	for sx: float in [-0.88, 0.88]:
		_box(root, Vector3(0.05, 0.05, 2.7), Vector3(sx, B + 1.44, -0.75), black)
	for k in 5:
		_box(root, Vector3(1.8, 0.04, 0.04), Vector3(0, B + 1.44, 0.55 - k * 0.65), black)
	var bar := _box(root, Vector3(1.3, 0.12, 0.12), Vector3(0, B + 1.52, 0.6), black)
	for k in 6:
		RallyCar._cyl(bar, 0.045, 0.02, Vector3(-0.5 + k * 0.2, 0, 0.065), head, Vector3(PI / 2, 0, 0), 10)
	for k in 2:
		_box(root, Vector3(0.18, 0.42, 0.32), Vector3(-0.3 + k * 0.24, B + 1.66, -1.6), _mat(Color(0.75, 0.16, 0.1), 0.5))
	_box(root, Vector3(0.06, 0.04, 1.2), Vector3(0.6, B + 1.49, -1.0), _mat(Color(0.55, 0.4, 0.22), 0.8))
	# the snorkel: up the right-hand (local -X) A-pillar to a ram head over the roof
	_box(root, Vector3(0.12, 0.95, 0.12), Vector3(-1.0, B + 0.9, 0.88), black, Vector3(-0.2, 0, 0))
	_box(root, Vector3(0.14, 0.14, 0.24), Vector3(-1.0, B + 1.4, 0.82), black)
	_box(root, Vector3(0.12, 0.3, 0.12), Vector3(-0.98, B + 0.38, 1.1), black)
	# the spare on the tailgate, the ladder, the tow bar
	RallyCar._cyl(root, WHEEL_R * 0.92, 0.32, Vector3(0, B + 0.62, -2.62), black, Vector3(PI / 2, 0, 0), 18)
	RallyCar._cyl(root, 0.22, 0.34, Vector3(0, B + 0.62, -2.62), steel, Vector3(PI / 2, 0, 0), 10)
	_box(root, Vector3(1.92, 0.1, 0.12), Vector3(0, B + 0.02, -2.46), black)
	_box(root, Vector3(0.1, 0.08, 0.3), Vector3(0, B - 0.12, -2.62), steel)
	# side steps, mirrors, the door handles
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.22, 0.05, 2.2), Vector3(sx * 1.02, B - 0.06, -0.15), steel)
		_box(root, Vector3(0.08, 0.2, 0.24), Vector3(sx * 1.08, B + 0.78, 0.72), black)
		for hz: float in [0.3, -0.62]:
			_box(root, Vector3(0.03, 0.04, 0.18), Vector3(sx * 0.975, B + 0.5, hz), trim)
		# the outfit's name on the front doors
		RallyCar._lbl(root, "HÁLENDISFERÐIR", Vector3(sx * 0.97, B + 0.24, 0.0), 0.13, Color(0.08, 0.08, 0.09), sx * PI / 2)
	# 38-inch tyres under wide black flares, and mud flaps behind
	var wheels := []
	var tyre := _mat(Color(0.05, 0.05, 0.055), 0.95)
	var rim := _mat(Color(0.18, 0.18, 0.19), 0.4, 0.5)
	for wz: float in WHEEL_Z:
		for sx: float in [-1.0, 1.0]:
			_box(root, Vector3(0.3, 0.12, 1.3), Vector3(sx * 1.0, B + 0.12, wz), black)
			_box(root, Vector3(0.3, 0.4, 0.14), Vector3(sx * 1.0, B - 0.08, wz + 0.62), black, Vector3(0.5, 0, 0))
			_box(root, Vector3(0.3, 0.4, 0.14), Vector3(sx * 1.0, B - 0.08, wz - 0.62), black, Vector3(-0.5, 0, 0))
			var wn := Node3D.new()
			wn.position = Vector3(sx * WHEEL_X, WHEEL_R, wz)
			root.add_child(wn)
			wheels.append(wn)
			var t := RallyCar._cyl(wn, WHEEL_R, 0.42, Vector3.ZERO, tyre, Vector3(0, 0, PI / 2), 22)
			t.name = "tyre"
			# the deep lugs round the tread
			for k in 12:
				var a := TAU * k / 12.0
				_box(wn, Vector3(0.43, 0.05, 0.1), Vector3(0, cos(a) * WHEEL_R, sin(a) * WHEEL_R), tyre, Vector3(-a, 0, 0))
			RallyCar._cyl(wn, 0.25, 0.43, Vector3.ZERO, rim, Vector3(0, 0, PI / 2), 12)
			RallyCar._cyl(wn, 0.07, 0.45, Vector3.ZERO, steel, Vector3(0, 0, PI / 2), 8)
			_box(root, Vector3(0.34, 0.36, 0.015), Vector3(sx * 0.98, 0.34, wz - 0.62), black)
	# the axles and the diff pumpkins under it (it's high enough to see them)
	for wz: float in WHEEL_Z:
		RallyCar._cyl(root, 0.06, 1.9, Vector3(0, WHEEL_R, wz), trim, Vector3(0, 0, PI / 2), 8)
		_box(root, Vector3(0.36, 0.3, 0.3), Vector3(0.15, WHEEL_R, wz), trim)
	_box(root, Vector3(0.12, 0.14, 2.9), Vector3(0.5, WHEEL_R + 0.25, 0.02), trim)
	_box(root, Vector3(0.12, 0.14, 2.9), Vector3(-0.5, WHEEL_R + 0.25, 0.02), trim)
	root.set_meta("head", head)
	root.set_meta("tail", tail)
	root.set_meta("wheels", wheels)
	return root

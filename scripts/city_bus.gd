class_name CityBus
extends RefCounted
## Reykjavík's yellow city bus (a Strætó): a 12 m low-floor single-decker, yellow all over with a
## dark band of windows, the big curved windscreen, the route and destination over it, two pairs of
## doors on the kerb side, the roof pods over the back axle. Local +Z forward; 12.0 m long, 2.55 m
## wide, 3.1 m tall. Its own model, driven like the cars (car_fleet.gd).

const YELLOW := Color(0.98, 0.76, 0.05)
const HALF_LEN := 6.0
const WHEEL_R := 0.5
const WHEEL_Z := [3.55, -2.45]

static func _mat(c: Color, rough := 0.4, metal := 0.0, unshaded := false) -> StandardMaterial3D:
	return Supercar._mat(c, rough, metal, unshaded)

static func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return Supercar._box(parent, size, pos, m, rot)

static func build(route := "14", dest := "Hlemmur") -> Node3D:
	var root := Node3D.new()
	root.name = "CityBus"
	var paint := _mat(YELLOW, 0.35, 0.1)
	var black := _mat(Color(0.06, 0.06, 0.065), 0.8)
	var trim := _mat(Color(0.16, 0.16, 0.17), 0.6)
	var glass := _mat(Color(0.08, 0.1, 0.12), 0.08, 0.3)
	var L := HALF_LEN * 2.0
	# the body: the skirt, the window band, the roof
	# (the skirt in pieces between the wheel arches, a strip over them)
	# The detailed cabin supplies the hollow walls when the doors are open.
	var shell := Node3D.new()
	root.add_child(shell)
	root.set_meta("shell", shell)
	var cuts := [-HALF_LEN]
	for wz: float in [WHEEL_Z[1], WHEEL_Z[0]]: cuts.append_array([wz - 0.66, wz + 0.66])
	cuts.append(HALF_LEN)
	for k in range(0, cuts.size(), 2):
		var z0: float = cuts[k]
		var z1: float = cuts[k + 1]
		_box(shell, Vector3(2.55, 0.75, z1 - z0), Vector3(0, 0.7, (z0 + z1) * 0.5), paint)
	_box(shell, Vector3(2.55, 0.14, L), Vector3(0, 1.1, 0), paint)
	_box(shell, Vector3(1.6, 0.6, L - 0.2), Vector3(0, 0.75, 0), trim)        # the floor pan between the arches
	_box(shell, Vector3(2.5, 1.35, L - 0.3), Vector3(0, 1.85, -0.1), glass)
	_box(root, Vector3(2.55, 0.42, L), Vector3(0, 2.73, 0), paint)
	# window pillars along both sides
	var z := -5.4
	while z < 5.0:
		_box(shell, Vector3(2.56, 1.35, 0.12), Vector3(0, 1.85, z), paint)
		z += 1.45
	# the front: the windscreen in one sweep, the destination sign over it, the lamps
	_box(root, Vector3(2.4, 1.6, 0.06), Vector3(0, 1.75, HALF_LEN + 0.02), glass, Vector3(-0.06, 0, 0))
	_box(root, Vector3(2.0, 0.32, 0.05), Vector3(0, 2.72, HALF_LEN + 0.03), black)
	RallyCar._lbl(root, "%s  %s" % [route, dest], Vector3(0, 2.72, HALF_LEN + 0.06), 0.2, Color(1.0, 0.72, 0.12), 0.0)
	var head := _mat(Color(0.55, 0.55, 0.52), 0.2, 0.0, true)
	var tail := _mat(Color(0.35, 0.04, 0.03), 0.2, 0.0, true)
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(0.42, 0.16, 0.04), Vector3(sx * 0.9, 0.62, HALF_LEN + 0.02), head)
		_box(root, Vector3(0.2, 0.5, 0.04), Vector3(sx * 1.08, 0.95, -HALF_LEN - 0.02), tail)
		_box(root, Vector3(0.08, 0.32, 0.3), Vector3(sx * 1.38, 2.2, HALF_LEN - 0.1), black)   # mirrors on their arms
		_box(root, Vector3(0.3, 0.05, 0.05), Vector3(sx * 1.25, 2.4, HALF_LEN - 0.1), black)
	_box(root, Vector3(2.55, 0.3, 0.1), Vector3(0, 0.3, HALF_LEN), trim)                         # bumpers
	_box(root, Vector3(2.55, 0.3, 0.1), Vector3(0, 0.3, -HALF_LEN), trim)
	_box(root, Vector3(2.3, 1.1, 0.04), Vector3(0, 1.9, -HALF_LEN - 0.01), glass)                # rear window
	RallyCar._lbl(root, route, Vector3(0, 2.72, -HALF_LEN - 0.04), 0.24, Color(1.0, 0.72, 0.12), PI)
	# doors on the kerb side (local -X: they drive on the right), the name along both sides
	var doors := []
	for dz: float in [HALF_LEN - 1.0, 0.3]:
		doors.append([_box(root, Vector3(0.04, 2.25, 1.2), Vector3(-1.28, 1.3, dz), glass), _box(root, Vector3(0.05, 2.25, 0.05), Vector3(-1.29, 1.3, dz), black)])
	root.set_meta("doors", doors)        # (the cab opens them: cab_kits.gd)
	root.set_meta("route", route)
	root.set_meta("dest", dest)
	for sx: float in [-1.0, 1.0]:
		RallyCar._lbl(root, "strætó", Vector3(sx * 1.285, 0.72, -2.4), 0.36, Color(0.05, 0.05, 0.06), sx * PI / 2)
	# the roof: the air-conditioning pod, the hatch
	_box(root, Vector3(1.6, 0.3, 2.6), Vector3(0, 3.08, -3.2), _mat(Color(0.9, 0.9, 0.88), 0.5))
	_box(root, Vector3(0.9, 0.08, 0.9), Vector3(0, 2.97, 1.6), trim)
	# wheels in their arches
	var wheels := []
	var tyre := _mat(Color(0.05, 0.05, 0.055), 0.95)
	var rim := _mat(Color(0.75, 0.76, 0.78), 0.35, 0.5)
	for wz: float in WHEEL_Z:
		for sx: float in [-1.0, 1.0]:
			_box(root, Vector3(0.06, 0.7, 1.32), Vector3(sx * 0.82, 0.7, wz), black)     # the wheel well
			var wn := Node3D.new()
			wn.position = Vector3(sx * 1.1, WHEEL_R, wz)
			root.add_child(wn)
			wheels.append(wn)
			var t := RallyCar._cyl(wn, WHEEL_R, 0.3, Vector3.ZERO, tyre, Vector3(0, 0, PI / 2), 18)
			t.name = "tyre"
			RallyCar._cyl(wn, 0.3, 0.31, Vector3(sx * 0.01, 0, 0), rim, Vector3(0, 0, PI / 2), 10)
	root.set_meta("head", head)
	root.set_meta("tail", tail)
	root.set_meta("wheels", wheels)
	return root

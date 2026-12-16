class_name Train
extends Node3D
## An SJ-style intercity: an orange Rc electric locomotive, two coaches and a driving trailer, so it
## can be driven from either end. It waits at Midtown Central. You drive it like a real one: raise
## the pantograph (I), then the combined lever (W more power, S less and then brake); Space pulls the
## emergency brake. The points at Vestdal send you to Skåne or Norway (J); R changes ends when
## stopped. Same interface as the boats and aircraft, so main treats it like them.

signal toast(text: String)
signal exit_requested

const CARS := [["loco", 15.6], ["coach", 24.5], ["coach", 24.5], ["cab", 24.5]]
const DK_CARS := [["ic3", 20.5], ["ic3m", 20.5], ["ic3", 20.5]]
const GAP := 1.1
const TOP := 44.4                # 160 km/h

var rail: Railway
var dk := false                  # the Danish IC3 on the København-Aarhus line
var cars: Array = CARS
var col: CityCollision
var synth: CarSynth
var cockpit: TrainCockpit
var bodies: Array = []           # Node3D per vehicle, +Z towards the loco's front
var offs: Array = []             # each vehicle's centre, metres from the loco centre towards the tail
var span := 0.0                  # loco centre to the far end of the trailer
var line := Railway.TRUNK
var s := 0.0                     # loco centre along the line
var tail := 1.0                  # the rest of the train lies towards +tail (in s) from the loco
var boarding_brake := false
var cab_end := 0                 # 0: driving from the loco, 1: from the driving trailer
var v := 0.0                     # speed along the driven direction (never negative)
var lever := 0.0                 # -1 full service brake .. +1 full power
var emergency := false
var pant := 0.0                  # pantograph 0 down .. 1 on the wire
var pant_up := false
var breaker := false
var lights := false
var occupied := false
var home := []
var _exit := Vector3.ZERO
var _warn_t := 0.0
var bot := NAN                   # tests: a lever position instead of the keyboard
var pan_n: Node3D
var lamp_mats: Array = []        # [material, vehicle index, end (+1 front / -1 back), white?]
var head_light: SpotLight3D

func _mat(hex: int, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## A pane of glass seen only from outside (the cab looks out through it), facing `face`.
func _pane(parent: Node3D, w: float, h: float, pos: Vector3, face: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = atan2(face.x, face.z)
	parent.add_child(mi)

## A DSB IC3 car: white with a red skirt and red doors, a continuous dark window band, the grey
## roof with its exhausts, and at a driving end the famous black rubber nose round a sloping front.
## `back` puts the driving end at -Z (the last car), otherwise at +Z.
func _ic3(b: Node3D, kind: String, L: float, i: int, back: bool) -> void:
	var white := _mat(0xe9e9e4, 0.35)
	var red := _mat(0xc8102e, 0.4)
	var dark := _mat(0x1c2228, 0.15, 0.3)
	var grey := _mat(0x6a6e72, 0.6)
	var black := _mat(0x141416, 0.8)
	var steel := _mat(0x8a8e92, 0.4, 0.7)
	var hl := L * 0.5
	var cab := kind == "ic3"
	var ez := -1.0 if back else 1.0
	var body_l := L - (1.22 if cab else 0.0)
	var bz := -ez * 0.61 if cab else 0.0
	_box(b, Vector3(2.7, 0.45, L - 0.6), Vector3(0, 1.05, 0), _mat(0x2a2c30, 0.7))
	_box(b, Vector3(3.0, 0.5, body_l), Vector3(0, 1.5, bz), red)                         # the red skirt
	_box(b, Vector3(3.0, 1.1, body_l), Vector3(0, 2.3, bz), white)
	_box(b, Vector3(3.01, 0.8, body_l - 0.4), Vector3(0, 3.25, bz), dark)                 # the window band
	_box(b, Vector3(3.0, 0.4, body_l), Vector3(0, 3.85, bz), white)
	_box(b, Vector3(2.6, 0.3, body_l - 0.2), Vector3(0, 4.15, bz), grey)                  # roof
	for rz in [-hl * 0.45, hl * 0.4]:
		_box(b, Vector3(1.6, 0.35, 2.4), Vector3(0, 4.45, rz), grey)                        # air conditioning
	_box(b, Vector3(0.25, 0.5, 0.25), Vector3(0.6, 4.5, 0.0), black)                       # the diesel's exhaust
	for dz in [-hl * 0.55, hl * 0.55]:
		for sx in [-1.0, 1.0]:
			_box(b, Vector3(0.03, 2.3, 1.3), Vector3(sx * 1.505, 2.55, dz + bz * 0.3), red)    # doors
	for lsd in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "DSB"
		l.font_size = 64
		l.pixel_size = 0.012
		l.modulate = Color(0.78, 0.06, 0.16)
		l.position = Vector3(lsd * 1.51, 2.3, hl * 0.2 * ez)
		l.rotation.y = lsd * PI / 2
		b.add_child(l)
	for bgz in [-hl + 2.6, hl - 2.6]:
		_box(b, Vector3(2.3, 0.55, 2.8), Vector3(0, 0.75, bgz), black)
		_wheelset(b, bgz - 0.95, steel)
		_wheelset(b, bgz + 0.95, steel)
	if not cab:
		for ez2 in [-1.0, 1.0]:
			_box(b, Vector3(1.4, 2.4, 0.6), Vector3(0, 2.6, ez2 * (hl + 0.25)), black)        # gangway
		return
	_box(b, Vector3(1.4, 2.4, 0.6), Vector3(0, 2.6, -ez * (hl + 0.25)), black)
	# the driving end: a sloping front from the skirt up to the roof, the windscreen in it, and
	# the wide black rubber frame round the nose (it lets two sets couple and walk through)
	var front := Node3D.new()
	front.position = Vector3(0, 0, ez * (hl - 1.22))     # (the cab inside has its windscreen at the car's end)
	if back: front.rotation.y = PI
	b.add_child(front)
	_box(front, Vector3(3.0, 1.6, 1.2), Vector3(0, 1.9, 0.6), white)
	_box(front, Vector3(3.0, 0.5, 1.4), Vector3(0, 1.5, 0.7), red)
	_box(front, Vector3(2.92, 0.5, 1.0), Vector3(0, 3.95, 0.5), white)
	_pane(front, 2.5, 0.85, Vector3(0, 3.27, 1.22), Vector3(0, 0, 1), _mat(0x141a20, 0.08, 0.4))
	_box(front, Vector3(3.2, 1.5, 0.45), Vector3(0, 1.75, 1.35), black)                       # the rubber nose
	_box(front, Vector3(2.4, 0.9, 0.12), Vector3(0, 1.75, 1.62), _mat(0x26282a, 0.9))
	for sx in [-1.0, 1.0]:
		_box(front, Vector3(0.35, 2.4, 0.5), Vector3(sx * 1.45, 2.6, 1.15), black)
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(0.3, 0.3, 0.28)
		_box(front, Vector3(0.3, 0.16, 0.04), Vector3(sx * 0.95, 2.62, 1.34), lm)
		lamp_mats.append([lm, i, ez, true])
		var tl := StandardMaterial3D.new()
		tl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tl.albedo_color = Color(0.25, 0.05, 0.04)
		_box(front, Vector3(0.14, 0.12, 0.04), Vector3(sx * 0.6, 2.62, 1.34), tl)
		lamp_mats.append([tl, i, ez, false])
	var top := StandardMaterial3D.new()
	top.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	top.albedo_color = Color(0.3, 0.3, 0.28)
	_box(front, Vector3(0.3, 0.14, 0.04), Vector3(0, 3.92, 1.02), top)
	lamp_mats.append([top, i, ez, true])
	var dest := Label3D.new()
	dest.text = "IC  AARHUS H"
	dest.font_size = 40
	dest.pixel_size = 0.008
	dest.modulate = Color(1.0, 0.72, 0.2)
	dest.double_sided = false
	dest.position = Vector3(0, 3.83, 1.03)
	front.add_child(dest)

func _wheelset(parent: Node3D, z: float, m: Material) -> void:
	for sx in [-1.0, 1.0]:
		var w := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.6; c.bottom_radius = 0.6; c.height = 0.14; c.radial_segments = 14; c.rings = 1
		w.mesh = c
		w.material_override = m
		w.rotation.z = PI / 2
		w.position = Vector3(sx * 0.72, 0.6, z)
		parent.add_child(w)

func setup(collision: CityCollision, r: Railway, danish := false) -> void:
	col = collision
	rail = r
	dk = danish
	if dk: cars = DK_CARS
	synth = CarSynth.new()
	add_child(synth)
	var orange := _mat(0xd4501e, 0.4)
	var black := _mat(0x1a1b1d, 0.6)
	var dark := _mat(0x2c2e32, 0.7)
	var grey := _mat(0x50565e, 0.45)
	var light_grey := _mat(0x9aa0a8, 0.45)
	var roof := _mat(0x5e6266, 0.7)
	var glass := _mat(0x141a20, 0.1, 0.3)
	var steel := _mat(0x8a8e92, 0.4, 0.7)
	var acc := 0.0
	for i in cars.size():
		var kind: String = cars[i][0]
		var L: float = cars[i][1]
		if i > 0: acc += cars[i - 1][1] * 0.5 + GAP + L * 0.5
		offs.append(acc)
		var b := Node3D.new()
		add_child(b)
		bodies.append(b)
		var hl := L * 0.5
		if dk:
			_ic3(b, kind, L, i, i == cars.size() - 1)
			continue
		if kind == "loco":
			_box(b, Vector3(2.75, 0.5, L - 0.6), Vector3(0, 1.15, 0), dark)
			_box(b, Vector3(2.95, 2.65, L), Vector3(0, 2.68, 0), orange)
			_box(b, Vector3(2.96, 0.3, L - 0.2), Vector3(0, 1.55, 0), black)          # the black skirt band
			_box(b, Vector3(2.5, 0.25, L - 3.0), Vector3(0, 4.12, 0), roof)
			for gz in range(-4, 5):
				_box(b, Vector3(2.97, 1.1, 0.5), Vector3(0, 2.9, gz * 0.95), dark)      # machine room grilles
			for ez in [-1.0, 1.0]:
				# cab ends: windscreen, side windows, lamps, buffers
				_pane(b, 2.5, 0.8, Vector3(0, 3.3, ez * (hl + 0.02)), Vector3(0, 0, ez), glass)
				for sx in [-1.0, 1.0]:
					_pane(b, 1.2, 0.75, Vector3(sx * 1.485, 3.25, ez * (hl - 1.3)), Vector3(sx, 0, 0), glass)
					_box(b, Vector3(0.3, 0.3, 0.4), Vector3(sx * 0.9, 1.15, ez * (hl + 0.2)), steel)
				for lp in [Vector3(-0.95, 1.95, 0), Vector3(0.95, 1.95, 0), Vector3(0, 3.95, 0)]:
					var lm := StandardMaterial3D.new()
					lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					lm.albedo_color = Color(0.3, 0.3, 0.28)
					_box(b, Vector3(0.28, 0.2, 0.04), Vector3(lp.x, lp.y, ez * (hl + 0.03)), lm)
					lamp_mats.append([lm, i, ez, true])
				var tl := StandardMaterial3D.new()
				tl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				tl.albedo_color = Color(0.25, 0.05, 0.04)
				_box(b, Vector3(0.18, 0.14, 0.04), Vector3(-0.95, 2.25, ez * (hl + 0.03)), tl)
				lamp_mats.append([tl, i, ez, false])
			for bz in [-4.4, 4.4]:
				_box(b, Vector3(2.4, 0.6, 3.4), Vector3(0, 0.75, bz), black)
				_wheelset(b, bz - 1.1, steel)
				_wheelset(b, bz + 1.1, steel)
			for sd in [-1.0, 1.0]:
				var l := Label3D.new()
				l.text = "SJ          Rc6 1335"
				l.font_size = 48
				l.pixel_size = 0.012
				l.modulate = Color(0.95, 0.95, 0.92)
				l.position = Vector3(sd * 1.49, 2.2, 0)
				l.rotation.y = sd * PI / 2
				b.add_child(l)
			# the pantograph: a folding frame and a pan head that meets the wire
			pan_n = Node3D.new()
			pan_n.position = Vector3(0, 4.25, -3.0)
			b.add_child(pan_n)
			_box(pan_n, Vector3(1.9, 0.06, 0.08), Vector3(0, 1.0, 0), steel)
			_box(pan_n, Vector3(0.06, 1.0, 0.06), Vector3(0, 0.5, 0), steel, Vector3(0.5, 0, 0))
			_box(b, Vector3(0.6, 0.12, 0.6), Vector3(0, 4.28, -3.0), black)
		else:
			_box(b, Vector3(2.7, 0.45, L - 0.4), Vector3(0, 1.05, 0), dark)
			_box(b, Vector3(2.9, 1.25, L), Vector3(0, 1.9, 0), light_grey)
			_box(b, Vector3(2.9, 1.5, L), Vector3(0, 3.27, 0), grey)
			_box(b, Vector3(2.92, 0.12, L - 0.2), Vector3(0, 2.55, 0), orange)       # the orange line
			_box(b, Vector3(2.6, 0.3, L - 0.3), Vector3(0, 4.12, 0), roof)
			var wz := -hl + 3.2
			while wz < hl - 3.0:
				for sx in [-1.0, 1.0]:
					_box(b, Vector3(0.03, 0.75, 1.5), Vector3(sx * 1.46, 3.15, wz), glass)
				wz += 1.95
			for dz in [-hl + 1.4, hl - 1.4]:
				for sx in [-1.0, 1.0]:
					_box(b, Vector3(0.03, 2.1, 0.9), Vector3(sx * 1.46, 2.45, dz), _mat(0x3a3e44, 0.5))
			for bz in [-hl + 3.0, hl - 3.0]:
				_box(b, Vector3(2.3, 0.55, 3.0), Vector3(0, 0.75, bz), black)
				_wheelset(b, bz - 1.0, steel)
				_wheelset(b, bz + 1.0, steel)
			for ez in [-1.0, 1.0]:
				if kind == "cab" and ez < 0: continue
				_box(b, Vector3(1.3, 2.2, 0.7), Vector3(0, 2.6, ez * (hl + 0.3)), black)     # gangway bellows
			if kind == "cab":
				# the driving end, at the back of the train (-Z)
				_pane(b, 2.5, 0.8, Vector3(0, 3.3, -hl - 0.04), Vector3(0, 0, -1), glass)
				_box(b, Vector3(2.92, 0.5, 0.06), Vector3(0, 2.3, -hl - 0.02), orange)
				for lp in [Vector3(-0.95, 1.85, 0), Vector3(0.95, 1.85, 0), Vector3(0, 3.95, 0)]:
					var lm := StandardMaterial3D.new()
					lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					lm.albedo_color = Color(0.3, 0.3, 0.28)
					_box(b, Vector3(0.28, 0.2, 0.04), Vector3(lp.x, lp.y, -hl - 0.05), lm)
					lamp_mats.append([lm, i, -1.0, true])
				var tl := StandardMaterial3D.new()
				tl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				tl.albedo_color = Color(0.25, 0.05, 0.04)
				_box(b, Vector3(0.18, 0.14, 0.04), Vector3(0.95, 2.15, -hl - 0.05), tl)
				lamp_mats.append([tl, i, -1.0, false])
				for sx in [-1.0, 1.0]:
					_box(b, Vector3(0.3, 0.3, 0.4), Vector3(sx * 0.9, 1.05, -hl - 0.2), steel)
	span = offs[offs.size() - 1] + cars[cars.size() - 1][1] * 0.5
	cockpit = TrainCockpit.new()
	cockpit.setup(self)
	bodies[0].add_child(cockpit)
	_seat_cab()
	head_light = SpotLight3D.new()
	head_light.spot_range = 160.0
	head_light.spot_angle = 18.0
	head_light.light_energy = 6.0
	head_light.light_color = Color(1.0, 0.97, 0.9)
	head_light.visible = false
	add_child(head_light)
	# waiting at Midtown Central, the loco at the north end facing Finland; the IC3 in København H
	# at the platform's west end, facing out along the line
	var st: Dictionary = rail.stations[0]
	line = st.line
	s = st.s0 + 1.0 + cars[0][1] * 0.5
	tail = 1.0
	if dk:
		for d in rail.stations:
			if d.line == Railway.DK:
				st = d
				break
		line = Railway.DK
		s = st.s1 - 1.0 - cars[0][1] * 0.5
		tail = -1.0
	home = [line, s, tail]
	_place()

func reset() -> void:
	line = home[0]; s = home[1]; tail = home[2]
	cab_end = 0; v = 0.0; lever = 0.0; emergency = false
	_seat_cab()
	_place()

func _seat_cab() -> void:
	var host: Node3D = bodies[0] if cab_end == 0 else bodies[bodies.size() - 1]
	if cockpit.get_parent() != host: cockpit.reparent(host, false)
	if cab_end == 0:
		cockpit.position = Vector3(0, 0, cars[0][1] * 0.5 - 1.2)
		cockpit.rotation = Vector3(0, PI, 0)
	else:
		var hl: float = cars[cars.size() - 1][1] * 0.5
		cockpit.position = Vector3(0, 0, -hl + 1.2)
		cockpit.rotation = Vector3.ZERO

## [line, s] of the very front of the driven end.
func _lead() -> Array:
	return _at(-cars[0][1] * 0.5) if cab_end == 0 else _at(span)

## Which way the driven end moves, in s.
func fwd() -> float:
	return -tail if cab_end == 0 else tail

## [line, s] of a point d metres from the loco centre towards the tail.
func _at(d: float) -> Array:
	return rail.walk(line, s, tail * d)

func _place() -> void:
	var lc := _at(0.0)
	global_position = rail.pos3(lc[0], lc[1])
	for i in bodies.size():
		var L: float = cars[i][1]
		var bo := L * 0.5 - (4.4 if i == 0 else 3.0)
		var c := _at(offs[i])
		var f := rail.walk(c[0], c[1], -tail * bo)
		var r := rail.walk(c[0], c[1], tail * bo)
		var pf := rail.pos3(f[0], f[1])
		var pr := rail.pos3(r[0], r[1])
		var b: Node3D = bodies[i]
		var d := pf - pr
		if d.length() < 0.01: continue
		b.global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP), (pf + pr) * 0.5)
	var lead: Node3D = bodies[0] if cab_end == 0 else bodies[bodies.size() - 1]
	var ez := 1.0 if cab_end == 0 else -1.0
	var hl: float = (cars[0][1] if cab_end == 0 else cars[cars.size() - 1][1]) * 0.5
	head_light.global_transform = Transform3D(lead.global_basis * Basis(Vector3.UP, 0.0 if cab_end == 1 else PI) * Basis(Vector3.RIGHT, -0.04), lead.global_transform * Vector3(0, 2.4, ez * (hl + 0.5)))

# ---------- shared vehicle interface ----------
func heading_yaw() -> float:
	var lead: Node3D = bodies[0] if cab_end == 0 else bodies[bodies.size() - 1]
	var z := lead.global_basis.z * (1.0 if cab_end == 0 else -1.0)
	return atan2(z.x, z.z)

func speed_kmh() -> float: return v * 3.6

## Close enough to climb into a cab? Either end; you take the cab you are next to.
func near(p: Vector3, r := 4.5) -> bool:
	for e in [0, 1]:
		var b: Node3D = bodies[0] if e == 0 else bodies[bodies.size() - 1]
		var hl: float = (cars[0][1] if e == 0 else cars[cars.size() - 1][1]) * 0.5
		var door := b.global_transform * Vector3(0, 0, (hl - 1.5) * (1.0 if e == 0 else -1.0))
		if Vector2(p.x - door.x, p.z - door.z).length() < r and absf(p.y - door.y) < 4.0:
			if not occupied and e != cab_end and v < 0.3:
				cab_end = e
				_seat_cab()
			return true
	return false

func enter() -> void:
	occupied = true
	synth.active = true
	if not breaker: toast.emit("Press I to raise the pantograph")

func leave() -> bool:
	if v > 0.5:
		toast.emit("Stop the train first")
		return false
	var lead: Node3D = bodies[0] if cab_end == 0 else bodies[bodies.size() - 1]
	var hl: float = (cars[0][1] if cab_end == 0 else cars[cars.size() - 1][1]) * 0.5
	var zc := (hl - 2.0) * (1.0 if cab_end == 0 else -1.0)
	for sx in [-1.0, 1.0]:
		var q := lead.global_transform * Vector3(sx * 2.9, 0, zc)
		var plat: float = rail.platform_y(q.x, q.z)
		if plat > -90.0 or (City.in_world(q.x, q.z, 0.3) and not col.hits(q.x, q.z, City.ground_y(q.x, q.z) + 0.3, 0.3)):
			_exit = Vector3(q.x, City.ground_y(q.x, q.z), q.z)
			occupied = false
			synth.active = false
			lever = minf(lever, -0.3)
			return true
	toast.emit("No room to step down here")
	return false

func exit_point() -> Vector3: return _exit

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	cockpit.active_view = on
	if cam: cockpit.cam = cam

func toggle_pantograph() -> void:
	pant_up = not pant_up
	if dk:
		if not pant_up:
			breaker = false
			toast.emit("Engines off")
		else:
			toast.emit("Starting the engines…")
		return
	if not pant_up:
		breaker = false
		toast.emit("Pantograph down")
	else:
		toast.emit("Pantograph rising… 15 kV")

func toggle_points() -> void:
	if dk:
		toast.emit("No points to set on the InterCity line")
		return
	var near_j := false
	for d in [0.0, span]:
		var p := _at(d)
		if rail.to_junction(p[0], p[1]) < 30.0: near_j = true
	if near_j or _straddles_junction():
		toast.emit("The train is standing on the points")
		return
	rail.sw_branch = not rail.sw_branch
	toast.emit("Points at Vestdal: " + ("Norway (Fjordbu)" if rail.sw_branch else "Skåne (Österby)"))
	synth.play("thunk")

func _straddles_junction() -> bool:
	var a := _at(-cars[0][1] * 0.5)
	var b := _at(span)
	if a[0] != b[0]: return true
	if a[0] == Railway.TRUNK: return (a[1] - rail.sJ) * (b[1] - rail.sJ) < 0.0
	return false

func change_ends() -> void:
	if v > 0.3:
		toast.emit("Stop before changing ends")
		return
	cab_end = 1 - cab_end
	lever = 0.0
	_seat_cab()
	toast.emit("Changed ends: now driving from the " + ("locomotive" if cab_end == 0 else "driving trailer"))

func key(code: int, pressed: bool) -> bool:
	if not pressed: return false
	match code:
		KEY_I:
			cockpit.press("PANT", 1)
			return true
		KEY_L:
			cockpit.press("LIGHTS", 1)
			return true
		KEY_B:
			cockpit.press("HORN", 1)
			return true
		KEY_J:
			cockpit.press("POINTS", 1)
			return true
		KEY_R:
			change_ends()
			return true
		KEY_SPACE:
			cockpit.press("EMERG", 1)
			return true
	return false

func screen_text() -> String:
	var st := _next_station()
	var out := "DSB IC3  KBH-AAR\n" if dk else "VESTDAL: %s\n" % ("NORGE" if rail.sw_branch else "SKÅNE")
	if st.is_empty(): out += "END OF LINE"
	else: out += "%s %.1f km" % [st.name.to_upper(), st.dist / 1000.0]
	if dk:
		out += "\n%s  %s" % ["MOTOR" if breaker else "--", "NØDBREMS" if emergency else ("BREMS %d%%" % int(-lever * 100) if lever < 0 else "TRÆK %d%%" % int(lever * 100))]
		return out
	out += "\n%s  %s" % ["15 kV" if breaker else "--", "NÖDBROMS" if emergency else ("BROMS %d%%" % int(-lever * 100) if lever < 0 else "DRAG %d%%" % int(lever * 100))]
	return out

## The next station ahead of the driven end, following the points as they lie.
func _next_station() -> Dictionary:
	var dir := fwd()
	var lead := _lead()
	var li: int = lead[0]
	var ls: float = lead[1]
	var travelled := 0.0
	while travelled < 6000.0:
		for st in rail.stations:
			if st.line != li: continue
			var mid: float = (st.s0 + st.s1) * 0.5
			if (mid - ls) * dir > 5.0:
				return {"name": st.name, "dist": travelled + absf(mid - ls)}
		# nothing more on this line in this direction: through the junction, if it leads anywhere
		if li == Railway.BRANCH and dir < 0:
			travelled += ls
			li = Railway.TRUNK; ls = rail.sJ
		elif li == Railway.TRUNK and dir > 0 and ls < rail.sJ and rail.sw_branch:
			travelled += rail.sJ - ls
			li = Railway.BRANCH; ls = 0.0
		else:
			return {}
	return {}

# ---------- running ----------
func fly(dt: float) -> void:
	_warn_t -= dt
	if occupied:
		var up := Input.is_action_pressed("forward")
		var dn := Input.is_action_pressed("back")
		if up: lever = minf(1.0, lever + dt * 0.7)
		if dn: lever = maxf(-1.0, lever - dt * 0.9)
		if up and emergency and v < 0.1:
			emergency = false
			toast.emit("Emergency brake released")
	if not is_nan(bot): lever = bot
	# the pantograph rises to the wire, then the main breaker closes
	pant = move_toward(pant, 1.0 if pant_up else 0.0, dt * (0.8 if dk else 0.45))
	if pant_up and pant >= 1.0 and not breaker:
		breaker = true
		toast.emit("Engines running. W: power, S: brake" if dk else "Main breaker closed. W: power, S: brake")
		synth.play("thunk")
	if pan_n: pan_n.scale = Vector3(1, lerpf(0.12, 1.2, pant), 1)
	cockpit.update(dt)
	# forces: traction (power-limited), rolling drag and air, brakes, gravity on the grade
	var dir := fwd()
	var a_tr := 0.0
	if breaker and lever > 0.0 and not emergency: a_tr = lever * minf(0.95, 30.0 / (v + 2.0))
	var a_br := 0.0
	if lever < 0.0: a_br = -lever * 1.15
	if emergency: a_br = 1.7
	var drag := 0.012 + 0.00031 * v * v
	var p0 := _at(0.0)
	var p1 := _at(span)
	var y0 := rail.height(p0[0], p0[1])
	var y1 := rail.height(p1[0], p1[1])
	# rising in the driven direction slows us
	var rise := (y0 - y1) / maxf(span, 1.0) * (1.0 if cab_end == 0 else -1.0)
	var a := a_tr - drag - a_br - 9.8 * rise
	v = 0.0 if boarding_brake else maxf(0.0, v + a * dt)
	# the leading end decides the points when it runs into them from behind
	var lead := _lead()
	if dir < 0.0:
		if lead[0] == Railway.BRANCH and lead[1] < 4.0: rail.sw_branch = true
		elif lead[0] == Railway.TRUNK and lead[1] > rail.sJ and lead[1] - rail.sJ < 4.0: rail.sw_branch = false
	var ds := dir * v * dt
	var nl := rail.walk(line, s, ds)
	var keep := [line, s]
	line = nl[0]; s = nl[1]
	# buffer stops at the ends of the lines
	var nlead := _lead()
	var edge: float = nlead[1]
	var end_hit := false
	if nlead[0] == Railway.TRUNK and (edge < 2.5 or edge > rail.length(Railway.TRUNK) - 2.5): end_hit = true
	if nlead[0] == Railway.BRANCH and edge > rail.length(Railway.BRANCH) - 2.5: end_hit = true
	if nlead[0] == Railway.DK and (edge < 2.5 or edge > rail.length(Railway.DK) - 2.5): end_hit = true
	if end_hit:
		line = keep[0]; s = keep[1]
		if v > 2.0:
			toast.emit("Bang! Into the buffer stop")
			synth.play("clunk")
		v = 0.0
	if v > TOP + 1.5 and _warn_t <= 0.0 and occupied:
		toast.emit("Over the line speed!")
		_warn_t = 5.0
	_place()
	# lamps: white at the driven end, red at the other
	var lit := lights and breaker
	for l in lamp_mats:
		var m: StandardMaterial3D = l[0]
		var at_lead: bool = (l[1] == 0 and l[2] > 0 and cab_end == 0) or (l[1] == bodies.size() - 1 and l[2] < 0 and cab_end == 1)
		var at_tail: bool = (l[1] == 0 and l[2] > 0 and cab_end == 1) or (l[1] == bodies.size() - 1 and l[2] < 0 and cab_end == 0)
		if l[3]: m.albedo_color = Color(1.0, 0.96, 0.85) if lit and at_lead else Color(0.3, 0.3, 0.28)
		else: m.albedo_color = Color(1.0, 0.12, 0.08) if lit and at_tail else Color(0.25, 0.05, 0.04)
	head_light.visible = lit
	synth.turbine = clampf(v / TOP, 0.0, 1.0) * (0.35 + 0.5 * maxf(lever, 0.0)) if breaker else 0.0
	synth.wind = minf(0.3, v / TOP * 0.25)

## Ground points along the train, for the level crossings.
func points() -> Array:
	var out := []
	for d in [0.0, span * 0.5, span]:
		var p := _at(d)
		out.append(rail.pos2(p[0], p[1]))
	return out

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var lead: Node3D = bodies[0] if cab_end == 0 else bodies[bodies.size() - 1]
	if chase:
		var f := lead.global_basis.z * (1.0 if cab_end == 0 else -1.0)
		var H := atan2(f.x, f.z) + look
		var el := clampf(0.28 - pitch_in, -0.05, 1.4)
		var D := 26.0
		var c := lead.global_position + Vector3(0, 3.0, 0)
		var p := Vector3(c.x - sin(H) * cos(el) * D, c.y + sin(el) * D, c.z - cos(H) * cos(el) * D)
		p.y = maxf(p.y, City.ground_y(p.x, p.z) + 1.0)
		return Transform3D(Basis.looking_at(c - p, Vector3.UP), p)
	var eye := cockpit.global_transform * TrainCockpit.EYE
	return Transform3D(cockpit.global_basis * Basis.from_euler(Vector3(pitch_in - 0.06, look, 0), EULER_ORDER_YXZ), eye)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if dk:
		if not pant_up: return "DSB IC3: I starts the engines. Then W/S move the power-brake lever, Space emergency brake, R changes ends when stopped, L lights, B horn. F leaves the cab seat."
		if not breaker: return "Engines starting…"
		var nst := _next_station()
		return "%d km/h  ·  lever %s%d%%%s  ·  W/S lever, Space emergency, R change ends" % [int(speed_kmh()), "+" if lever >= 0 else "−", int(absf(lever) * 100), "" if nst.is_empty() else "  ·  next: %s %.1f km" % [nst.name, nst.dist / 1000.0]]
	if not pant_up: return "Train: I raises the pantograph. Then W/S move the power-brake lever, Space emergency brake, J sets the points at Vestdal (now %s), R changes ends when stopped, L lights, B horn. F leaves the cab seat." % ("Norway" if rail.sw_branch else "Skåne")
	if not breaker: return "Pantograph rising…"
	var st := _next_station()
	var nxt := "" if st.is_empty() else "  ·  next: %s %.1f km" % [st.name, st.dist / 1000.0]
	return "%d km/h  ·  lever %s%d%%  ·  points: %s%s  ·  W/S lever, Space emergency, J points, R change ends" % [int(speed_kmh()), "+" if lever >= 0 else "−", int(absf(lever) * 100), "Norway" if rail.sw_branch else "Skåne", nxt]

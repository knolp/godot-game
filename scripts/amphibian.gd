class_name Amphibian
extends Node3D
## The amphibious boat at Jökulsárlón: a yellow boat-shaped hull on four big wheels, a little cab
## up front for the driver, benches behind under a canopy frame. It drives down the gravel beach on
## its wheels and straight into the lagoon, where it floats and a propeller pushes it, slowly,
## between the icebergs. Same interface as the boats and the snowmobile (main treats it alike).
## Local +Z forward; 10.5 m long, 3.0 m wide.

signal toast(text: String)
signal exit_requested

const LEN := 10.5
const BEAM := 3.0
const DRAFT := 0.95              # hull under the waterline when afloat
const WHEEL_R := 0.72
const TOP_LAND := 11.0           # 40 km/h on the beach
const TOP_WATER := 2.6           # 5 knots in the lagoon
const EYE := Vector3(0.55, 2.55, 3.2)

var col: CityCollision
var synth: CarSynth
var model: Node3D
var wheels: Array = []
var prop: Node3D
var wake: CPUParticles3D
var home: Transform3D

var yaw := 0.0
var v := 0.0
var w := 0.0
var steer := 0.0
var throttle := 0.0
var engine := false
var occupied := false
var afloat := false
var pitch := 0.0
var roll := 0.0
var bot := Vector2.INF            # tests: (throttle, steer)
var bumps := 0
var why := ""
var _exit := Vector3.ZERO
var _bump_t := 0.0
var _said_float := false

func _mat(hex: int, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return Supercar._box(parent, size, pos, m, rot)

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	home = at
	synth = CarSynth.new()
	add_child(synth)
	model = Node3D.new()
	add_child(model)
	# the hull, sitting with its keel just over the axles
	var hull := MeshInstance3D.new()
	hull.mesh = Boat.hull_mesh(LEN, BEAM, 1.5, City.hexc(0xf2c418), City.hexc(0x2a2c30), City.hexc(0x8a8478))
	hull.position = Vector3(0, 0.9, 0)
	model.add_child(hull)
	var white := _mat(0xf2f2ee, 0.4)
	var black := _mat(0x141416, 0.8)
	var steel := _mat(0x9aa0a6, 0.3, 0.8)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.3, 0.42, 0.5, 0.35)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# the cab: up front, white, with a windscreen
	_box(model, Vector3(2.4, 1.2, 1.6), Vector3(0, 2.75, 3.4), white)
	_box(model, Vector3(2.3, 0.75, 0.04), Vector3(0, 2.75, 4.22), glass, Vector3(-0.25, 0, 0))
	_box(model, Vector3(2.5, 0.08, 1.8), Vector3(0, 3.38, 3.35), white)
	_box(model, Vector3(0.5, 0.4, 0.4), Vector3(0.55, 2.3, 3.0), black)          # the wheel's column
	# benches across the open well behind, the canopy frame over them, a rail round the top
	for k in 5:
		_box(model, Vector3(2.4, 0.12, 0.45), Vector3(0, 1.85, 1.8 - k * 1.05), _mat(0xc83a24, 0.7))
		_box(model, Vector3(2.4, 0.5, 0.08), Vector3(0, 2.15, 1.55 - k * 1.05), _mat(0xc83a24, 0.7))
	for z: float in [2.4, 0.0, -2.6]:
		for sx: float in [-1.0, 1.0]:
			_box(model, Vector3(0.06, 1.6, 0.06), Vector3(sx * 1.35, 3.1, z), steel)
		_box(model, Vector3(2.76, 0.06, 0.06), Vector3(0, 3.9, z), steel)
	for sx: float in [-1.0, 1.0]:
		_box(model, Vector3(0.06, 0.06, 5.2), Vector3(sx * 1.35, 3.9, -0.1), steel)
		_box(model, Vector3(0.04, 0.04, 6.0), Vector3(sx * 1.42, 2.7, -0.5), steel)
		Supercar._box(model, Vector3(0.03, 0.35, 3.6), Vector3(sx * 1.48, 1.45, -0.5), white)    # name board
		RallyCar._lbl(model, "JÖKULSÁRLÓN", Vector3(sx * 1.51, 1.45, -0.5), 0.26, Color(0.1, 0.2, 0.45), sx * PI / 2)
	# four big wheels half out of the hull's sides, the propeller under the stern
	var tyre := _mat(0x101010, 0.95)
	var rim := _mat(0xd8d8d4, 0.4, 0.4)
	for wz: float in [3.0, -3.1]:
		for sx: float in [-1.0, 1.0]:
			var wn := Node3D.new()
			wn.position = Vector3(sx * 1.45, WHEEL_R, wz)
			model.add_child(wn)
			wheels.append(wn)
			RallyCar._cyl(wn, WHEEL_R, 0.45, Vector3.ZERO, tyre, Vector3(0, 0, PI / 2), 18)
			RallyCar._cyl(wn, 0.36, 0.47, Vector3.ZERO, rim, Vector3(0, 0, PI / 2), 10)
			for k in 10:
				var a := TAU * k / 10.0
				_box(wn, Vector3(0.46, 0.07, 0.14), Vector3(0, cos(a) * WHEEL_R, sin(a) * WHEEL_R), tyre, Vector3(-a, 0, 0))
	prop = Node3D.new()
	prop.position = Vector3(0, 0.75, -LEN / 2 + 0.2)
	model.add_child(prop)
	for k in 3:
		_box(prop, Vector3(0.08, 0.55, 0.04), Vector3.ZERO, steel, Vector3(0, 0, TAU * k / 3.0))
	# the wake, white water off the stern when it's afloat
	wake = CPUParticles3D.new()
	wake.amount = 50
	wake.lifetime = 1.6
	wake.local_coords = false
	wake.emitting = false
	wake.direction = Vector3(0, 0.4, -1)
	wake.spread = 30
	wake.initial_velocity_min = 0.6
	wake.initial_velocity_max = 1.6
	wake.gravity = Vector3(0, -2.0, 0)
	wake.scale_amount_min = 0.8
	wake.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(1, 1, 1, 0.5)
	q.material = qm
	wake.mesh = q
	wake.position = Vector3(0, 0.6, -LEN / 2)
	model.add_child(wake)
	reset()

func reset() -> void:
	yaw = home.basis.get_euler().y
	v = 0.0; w = 0.0
	var p := home.origin
	p.y = City.ground_y(p.x, p.z)
	global_position = p
	_place(0.0)

# ---------- the shared vehicle interface ----------
func title() -> String: return "The amphibious boat on Jökulsárlón: down the beach on its wheels and into the lagoon among the icebergs. I starts it."
func board_name() -> String: return "the amphibious boat"
func heading_yaw() -> float: return yaw
func speed_kmh() -> float: return absf(v) * 3.6
func near(p: Vector3, r := 3.0) -> bool:
	var d := Vector2(p.x - global_position.x, p.z - global_position.z)
	var f := Vector2(sin(yaw), cos(yaw))
	return absf(d.dot(f)) < LEN / 2 + r * 0.5 and absf(d.dot(Vector2(f.y, -f.x))) < BEAM / 2 + r and absf(p.y - global_position.y) < 4.0

func enter() -> void:
	occupied = true
	synth.active = true

func leave() -> bool:
	if absf(v) > 1.5:
		toast.emit("Stop first")
		return false
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	for o in [side * (BEAM / 2 + 1.0), -side * (BEAM / 2 + 1.0), -fwd * (LEN / 2 + 1.2), fwd * (LEN / 2 + 1.2)]:
		var q: Vector3 = global_position + o
		if City.in_world(q.x, q.z, 0.3) and is_nan(City.water_surface(q.x, q.z)) and not col.hits(q.x, q.z, City.ground_y(q.x, q.z) + 0.3, 0.3):
			_exit = q
			occupied = false
			synth.active = false
			throttle = 0.0
			return true
	toast.emit("Bring it up onto the beach to get off (or F again: over the side into the lagoon, it's cold)")
	return false

func exit_point() -> Vector3: return _exit
func set_cockpit(_on: bool, _cam: Camera3D = null) -> void: pass

func key(code: int, pressed: bool) -> bool:
	if code == KEY_B:
		synth.horn = pressed
		return true
	if not pressed: return false
	match code:
		KEY_I:
			engine = not engine
			synth.play("click")
			toast.emit("Diesel running. W/S drive (on the wheels, then the propeller once it floats), A/D steer" if engine else "Engine off")
			return true
	return false

# ---------- physics ----------
func fly(dt: float) -> void:
	_bump_t -= dt
	var th := 0.0
	var st := 0.0
	if bot != Vector2.INF:
		th = bot.x; st = bot.y
	elif occupied:
		th = Input.get_axis("back", "forward")
		st = Input.get_axis("right", "left")
	throttle = move_toward(throttle, th if engine else 0.0, dt * 2.0)
	steer = move_toward(steer, st, dt * 2.0)
	var p := global_position
	var surf := City.water_surface(p.x, p.z)
	var gy := City.ground_y(p.x, p.z)
	# afloat once the water's deep enough to lift the hull off its wheels
	afloat = not is_nan(surf) and surf - City.land_y(p.x, p.z) > DRAFT
	if afloat and not _said_float and occupied:
		_said_float = true
		toast.emit("Afloat: the propeller's driving now. Mind the icebergs.")
	if not afloat: _said_float = false
	var top := TOP_WATER if afloat else TOP_LAND
	var acc := 0.8 if afloat else 2.4
	var push := acc * throttle * (1.0 - absf(v) / top) if (throttle >= 0.0 or v > 0.3) else acc * 0.6 * throttle
	if throttle < 0.0 and v > 0.3 and not afloat: push = -5.0 * -throttle        # brakes on the beach
	var drag := (0.35 + absf(v) * 0.15) if afloat else (0.3 + absf(v) * 0.02)
	v += (push - signf(v) * minf(drag, absf(v) / maxf(dt, 0.001))) * dt
	# steering: the front wheels on land, the wheels and a rudder (feebly) in the water
	var wk := (v / 5.8 * tan(steer * 0.5)) if not afloat else -0.0 + steer * 0.18 * clampf(absf(v) / 1.2, 0.2, 1.0) * signf(v + 0.01)
	w += (wk - w) * minf(1.0, dt * (5.0 if not afloat else 1.2))
	var nyaw := yaw + w * dt
	var f := Vector3(sin(nyaw), 0, cos(nyaw))
	var np := p + f * v * dt
	# what it runs into: icebergs and piers (and buildings), the edge of the map, ground too steep
	var blocked := false
	for o: float in [LEN * 0.5, -LEN * 0.5, 0.0]:
		var q := np + f * o
		var qs := City.water_surface(q.x, q.z)
		var qy := City.ground_y(q.x, q.z) if is_nan(qs) else maxf(City.land_y(q.x, q.z), qs - DRAFT)
		if col.hits(q.x, q.z, qy + 0.6, BEAM * 0.45) or not (City.iceland and City.iceland.contains(q.x, q.z)):
			blocked = true
			why = "hit at %.0f m (y %.1f)" % [o, qy]
		# (a wall of ground in the way it's going: not the beach it's just come down)
		if not afloat and o * signf(v) > 0.0 and City.ground_y(q.x, q.z) > p.y + 1.6 and is_nan(City.water_surface(q.x, q.z)):
			blocked = true
			why = "wall at %.0f m" % o
	if blocked:
		bumps += 1
		if absf(v) > 1.5 and _bump_t <= 0.0:
			toast.emit("Bump!")
			synth.play("clunk")
			_bump_t = 1.0
		v *= -0.2
		w = 0.0
	else:
		p.x = np.x; p.z = np.z
		yaw = nyaw
	# height: on the wheels, or floating at its waterline; the slope under it on land
	var fs := sin(yaw)
	var fc := cos(yaw)
	var hf := City.ground_y(p.x + fs * 3.0, p.z + fc * 3.0)
	var hr := City.ground_y(p.x - fs * 3.0, p.z - fc * 3.0)
	if not afloat: v -= 9.8 * (hf - hr) / 6.0 * dt
	gy = City.ground_y(p.x, p.z)
	surf = City.water_surface(p.x, p.z)
	var t := Time.get_ticks_msec() * 0.001
	var want_y := gy
	# (afloat, at its waterline over the lagoon's real bottom: the ground lookup stops at the shallows)
	if not is_nan(surf): want_y = maxf(City.land_y(p.x, p.z), surf - DRAFT + (sin(t * 1.1 + p.x * 0.05) * 0.05 if afloat else 0.0))
	p.y += (want_y - p.y) * minf(1.0, dt * (3.0 if afloat else 10.0))
	global_position = p
	var want_p := -atan2(hf - hr, 6.0) if not afloat else -0.03 * throttle + sin(t * 0.9) * 0.01
	var want_r := clampf(v * w, -3, 3) * 0.02 if not afloat else sin(t * 0.7 + 1.0) * 0.015
	pitch += (want_p - pitch) * minf(1.0, dt * 4.0)
	roll += (want_r - roll) * minf(1.0, dt * 4.0)
	_place(dt)
	for k in wheels.size():
		var wn: Node3D = wheels[k]
		wn.rotation.x += v * dt / WHEEL_R
		if k < 2: wn.rotation.y = steer * 0.45
	prop.rotation.z += throttle * dt * 30.0 if engine else 0.0
	wake.emitting = afloat and absf(v) > 0.6
	synth.running = engine
	synth.rpm = 700.0 + 1600.0 * absf(throttle) if engine else 0.0
	synth.load = absf(throttle)

func _place(_dt: float) -> void:
	global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position
	if chase:
		var H := yaw + look
		var el := clampf(0.3 - pitch_in, -0.05, 1.4)
		var D := 15.0
		var ty := p.y + 2.6
		var c := Vector3(p.x - sin(H) * cos(el) * D, ty + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, maxf(City.ground_y(c.x, c.z), City.WATER_Y) + 0.8)
		return Transform3D(Basis.looking_at(Vector3(p.x, ty, p.z) - c, Vector3.UP), c)
	return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in - 0.1, PI + look, 0), EULER_ORDER_YXZ), global_transform * EYE)

func hint() -> String:
	if not engine: return "Amphibious boat: I starts it. W/S drive, A/D steer, B horn, V the view. F gets off on the beach."
	return "%s · %.0f km/h · W/S drive, A/D steer, V view" % ["Afloat, on the propeller" if afloat else "On its wheels", speed_kmh()]

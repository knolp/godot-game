class_name Rocket
extends Node3D
## Nordstjärnan, the spacecraft at Kiruna rymdbas: a single-stage reusable rocket that takes off
## and lands upright on its own legs. 24 m tall, white with black bands, a dark ogive nose with
## the crew cabin's windows below it, four black fins and four landing legs at the base, one big
## engine. It flies on its thrust: point it with W/S (pitch), A/D (yaw) and Q/E (roll), set the
## throttle with Space/Shift (it stays where you leave it; Z cuts it, X is full; opening it lights
## the engine), I lights or stops the engine, G the legs. A stability system holds its attitude when you let go. Over the
## Earth it feels the Earth's gravity and air, over the Moon a sixth of the gravity and no air,
## in space neither (space.gd carries it between them). Touch down gently (under 6 m/s, near
## upright, legs out) or it's a write-off and a new one stands on the pad.

signal toast(text: String)
signal exit_requested
signal exploded(pos: Vector3, size: float, tint: Color)

const MASS := 30000.0
const T_MAX := 760000.0            # about 2.6 g of thrust over the Earth's gravity
const H := 24.0
const RAD := 1.8
const VMAX_SPACE := 2500.0

var col: CityCollision
var synth: CarSynth
var cockpit: RocketCockpit
var spawn: Transform3D
var vel := Vector3.ZERO
var _wreck_t := 0.0
var omega := Vector3.ZERO           # body rates (rad/s) about its own x (pitch), y (roll), z (yaw)
var throttle := 0.0
var engine := false
var assist := true                  # flight assist (J): bleed off sideways drift while the engine burns
var spool := 0.0
var legs := true
var legs_pos := 1.0
var on_ground := true
var occupied := false
var zone := 0                      # 0 the Earth's map, 1 space, 2 the Moon
var space: Space                    # for the cockpit's pointer to the Moon (and home)
var bot := {}
var model: Node3D
var flame: MeshInstance3D
var flame_mat: StandardMaterial3D
var leg_nodes: Array = []
var hide_inside: Array = []
var _crash_t := 0.0
var _exit := Vector3.ZERO
var _t := 0.0

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	spawn = at
	synth = CarSynth.new()
	add_child(synth)
	_build()
	cockpit = RocketCockpit.new()
	cockpit.position = Vector3(0, 17.6, 0)
	cockpit.basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))   # cabin -Z is the nose
	model.add_child(cockpit)
	cockpit.setup(self)
	cockpit.visible = false
	reset()

func reset() -> void:
	global_transform = Planet.to_chart(spawn)
	vel = Vector3.ZERO
	omega = Vector3.ZERO
	throttle = 0.0
	engine = false
	spool = 0.0
	legs = true
	legs_pos = 1.0
	on_ground = true
	zone = 0

# ---------- the model ----------
func _mat(c: Color, rough := 0.4, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _cyl(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, m: Material, segs := 32) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.bottom_radius = r0; c.top_radius = r1; c.height = h; c.radial_segments = segs; c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi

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

func _build() -> void:
	model = Node3D.new()
	model.position.y = 1.0          # it stands on its legs' feet, the engine bell clear of the deck
	add_child(model)
	var white := _mat(Color(0.93, 0.93, 0.91), 0.35, 0.1)
	var black := _mat(Color(0.06, 0.06, 0.07), 0.5)
	var steel := _mat(Color(0.35, 0.36, 0.38), 0.3, 0.8)
	var glass := _mat(Color(0.05, 0.08, 0.1), 0.05, 0.6)
	# the body: the engine section, the tanks, a black interstage band, the cabin section
	_cyl(model, RAD, RAD, 3.0, Vector3(0, 2.5, 0), black)
	_cyl(model, RAD, RAD, 12.0, Vector3(0, 10.0, 0), white)
	_cyl(model, RAD + 0.01, RAD + 0.01, 0.6, Vector3(0, 12.5, 0), black)
	_cyl(model, RAD, RAD * 0.96, 3.0, Vector3(0, 17.5, 0), white)
	# the nose: an ogive in three frusta, dark
	var r := RAD * 0.96
	var y := 19.0
	var prof := [[1.0, 0.0], [0.86, 1.4], [0.6, 2.6], [0.28, 3.6], [0.03, 4.4]]
	for k in prof.size() - 1:
		var a: Array = prof[k]
		var b: Array = prof[k + 1]
		var cm := _cyl(model, r * a[0], r * b[0], b[1] - a[1], Vector3(0, y + (a[1] + b[1]) * 0.5, 0), black)
		hide_inside.append(cm)
	# the cabin's windows: a row of four round the front of the cabin section
	for k in 4:
		var a := -0.5 + k * 0.33
		var w := _box(model, Vector3(0.55, 0.7, 0.06), Vector3(sin(a) * (RAD - 0.0), 18.4, cos(a) * (RAD - 0.0)), glass, Vector3(0, a, 0))
		hide_inside.append(w)
	# fins
	for k in 4:
		var a := PI / 4 + k * PI / 2
		var fin := Node3D.new()
		fin.rotation.y = a
		model.add_child(fin)
		_box(fin, Vector3(0.12, 4.0, 1.6), Vector3(0, 4.6, RAD + 0.7), black, Vector3(0.0, 0, 0))
	# the engine: a big bell under it, and its flame
	_cyl(model, 1.25, 0.6, 1.6, Vector3(0, 0.2, 0), steel)
	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.albedo_color = Color(1.0, 0.6, 0.25, 0.9)
	flame = _cyl(model, 0.4, 1.15, 10.0, Vector3(0, -5.4, 0), flame_mat, 20)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.visible = false
	var fl := OmniLight3D.new()
	fl.name = "glow"
	fl.light_color = Color(1.0, 0.7, 0.4)
	fl.omni_range = 40.0
	fl.position = Vector3(0, -3.0, 0)
	fl.visible = false
	model.add_child(fl)
	# the legs: struts that fold up against the body
	for k in 4:
		var a := k * PI / 2
		var pv := Node3D.new()
		pv.position = Vector3(sin(a) * RAD, 4.0, cos(a) * RAD)
		pv.rotation.y = a
		model.add_child(pv)
		_box(pv, Vector3(0.25, 5.9, 0.25), Vector3(0, -2.95, 0), black)
		_box(pv, Vector3(0.9, 0.12, 0.9), Vector3(0, -5.9, 0), steel)
		leg_nodes.append(pv)
	# the name, the flag
	for sd: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "NORDSTJÄRNAN"
		l.font_size = 96
		l.pixel_size = 0.012
		l.modulate = Color(0.08, 0.1, 0.18)
		l.position = Vector3(sd * (RAD + 0.02), 9.0, 0)
		l.rotation = Vector3(0, sd * PI / 2, PI / 2)
		l.double_sided = false
		model.add_child(l)
	var flag := Node3D.new()
	flag.position = Vector3(0, 14.6, -RAD - 0.01)
	model.add_child(flag)
	_box(flag, Vector3(1.2, 0.75, 0.02), Vector3.ZERO, _mat(Color(0.0, 0.32, 0.58)))
	_box(flag, Vector3(1.2, 0.14, 0.03), Vector3.ZERO, _mat(Color(1.0, 0.8, 0.0)))
	_box(flag, Vector3(0.14, 0.75, 0.03), Vector3(-0.17, 0, 0), _mat(Color(1.0, 0.8, 0.0)))

# ---------- what main.gd asks of a vehicle ----------
func heading_yaw() -> float:
	var f := global_basis.z
	if Vector2(f.x, f.z).length() < 0.2: f = -global_basis.y
	return atan2(f.x, f.z)

func speed_kmh() -> float: return vel.length() * 3.6

func near(p: Vector3, r := 7.0) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < r and absf(p.y - global_position.y) < 5.0

func enter() -> void:
	occupied = true
	synth.active = true
	if not engine: toast.emit("Nordstjärnan: Space opens the throttle and lights the engine (X: full). V: inside.")

func leave() -> bool:
	if not on_ground or vel.length() > 1.0:
		toast.emit("Land first")
		return false
	occupied = false
	synth.active = false
	engine = false
	_exit = global_position + global_basis.x * 5.0
	_exit.y = col.floor_y(_exit.x, _exit.z, global_position.y + 1.0)
	return true

func exit_point() -> Vector3: return _exit

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	for e in hide_inside: (e as Node3D).visible = not on
	cockpit.visible = on
	cockpit.active_view = on
	if cam: cockpit.cam = cam

func altitude() -> float:
	if zone == 1: return global_position.distance_to(Space.E) - Space.RE
	var p := global_position
	return p.y - maxf(City.land_y(p.x, p.z), City.WATER_Y)

func start_stop() -> void:
	engine = not engine
	toast.emit("Ignition." if engine else "Engine off.")
	synth.play("click")

func toggle_legs() -> void:
	if on_ground:
		toast.emit("Not while it's standing on them!")
		return
	legs = not legs
	toast.emit("Legs out." if legs else "Legs up.")
	synth.play("clunk")

func key(code: int, pressed: bool) -> bool:
	if not pressed: return code in [KEY_Q, KEY_E, KEY_Z, KEY_X]
	match code:
		KEY_I:
			start_stop()
			return true
		KEY_G:
			toggle_legs()
			return true
		KEY_J:
			assist = not assist
			toast.emit("Flight assist on: it goes where it points." if assist else "Flight assist off: pure Newton. Turning the nose won't turn your path; burn against the drift.")
			synth.play("click")
			return true
		KEY_Z:
			throttle = 0.0
			return true
		KEY_X:
			throttle = 1.0
			if not engine: start_stop()      # opening the throttle lights it, too
			return true
		KEY_Q, KEY_E:
			return true
	return false

## The gravity here (m/s²): the Earth's, a sixth of it on the Moon, none in space.
func gravity() -> float:
	if zone == 1: return 0.0
	return 9.8 * City.gravity_k(global_position.x, global_position.z)

func fly(dt: float) -> void:
	if _wreck_t > 0.0:
		_wreck_t -= dt
		if _wreck_t <= 0.0:
			visible = true
			var was := occupied
			reset()
			occupied = was
		return
	_t += dt
	_crash_t -= dt
	var pitch := 0.0
	var yaw := 0.0
	var roll := 0.0
	var thr := 0.0
	if not bot.is_empty():
		pitch = bot.get("p", 0.0); yaw = bot.get("y", 0.0); roll = bot.get("r", 0.0); thr = bot.get("t", 0.0)
		if bot.has("throttle"): throttle = bot.throttle
	elif occupied:
		pitch = Input.get_axis("back", "forward")
		yaw = Input.get_axis("left", "right")
		if Input.is_physical_key_pressed(KEY_E): roll += 1
		if Input.is_physical_key_pressed(KEY_Q): roll -= 1
		thr = (1.0 if Input.is_action_pressed("jump") else 0.0) - (1.0 if Input.is_action_pressed("run") else 0.0)
		if thr > 0.0 and not engine and _crash_t <= 0.0: start_stop()     # opening the throttle lights it, too
	throttle = clampf(throttle + thr * 0.5 * dt, 0.0, 1.0)
	spool = move_toward(spool, 1.0 if engine else 0.0, dt * (0.8 if engine else 2.0))
	legs_pos = move_toward(legs_pos, 1.0 if legs else 0.0, dt * 0.6)
	var B := global_basis
	var up := B.y
	var g := gravity()
	# attitude: the reaction-control jets turn it at up to ~25°/s; let go and the stability
	# system stops the turn
	var want := Vector3(pitch, roll, -yaw) * 0.45
	omega = omega.move_toward(want, dt * 1.2)
	if not on_ground:
		var rot := Basis(B.x, omega.x * dt) * Basis(B.y, omega.y * dt) * Basis(B.z, omega.z * dt)
		B = (rot * B).orthonormalized()
	# thrust, gravity, air
	var thrust := T_MAX * throttle * spool
	var acc := up * thrust / MASS + Vector3(0, -g, 0)
	if zone == 0:
		var rho := 1.225 * exp(-global_position.y / 8500.0)
		var v := vel.length()
		if v > 0.1: acc -= vel / v * 0.5 * rho * v * v * 0.35 * PI * RAD * RAD / MASS
	vel += acc * dt
	# the flight assist: while it burns, sideways drift is bled off, so it goes where it points
	# (J turns it off: then it's pure Newton, and turning the nose doesn't turn your path)
	if assist and not on_ground and thrust > 0.0:
		var side := vel - up * vel.dot(up)
		vel -= side * minf(1.0, dt * 0.6 * throttle * spool)
	vel = vel.limit_length(VMAX_SPACE)
	var p := global_position + vel * dt
	# the ground (and the pad's deck), the edges
	if zone != 1:
		var gy := col.floor_y(p.x, p.z, global_position.y + 1.0)
		if p.y <= gy + 0.02:
			var tilt := rad_to_deg(acos(clampf(B.y.dot(Vector3.UP), -1.0, 1.0)))
			var hard := vel.length() > (6.0 if legs_pos > 0.9 else 2.0) or tilt > 20.0
			if not on_ground and vel.length() > 25.0 and _crash_t <= 0.0:
				_crash_t = 3.0
				global_position = Vector3(p.x, gy, p.z)
				toast.emit("Nordstjärnan hit the ground at %d m/s. KABOOM. " % int(vel.length()) + ("A new one stands on the pad at Kiruna." if occupied else "It came down without you."))
				exploded.emit(global_position, 2.5, Color(0.92, 0.92, 0.94))
				visible = false
				_wreck_t = 6.0
				vel = Vector3.ZERO
				return
			if not on_ground and hard and _crash_t <= 0.0:
				toast.emit("Too hard! (%.0f m/s, %.0f° off upright). Nordstjärnan is a write-off; a new one stands on the pad at Kiruna." % [vel.length(), tilt])
				_crash_t = 3.0
				var was := occupied
				reset()
				occupied = was
				return
			p.y = gy
			if not on_ground and vel.length() < 8.0:
				toast.emit("Touchdown." if zone == 0 else "The Nordstjärnan has landed.")
			on_ground = true
			vel = Vector3.ZERO
			omega = Vector3.ZERO
			# settle upright on the legs
			B = B.slerp(Basis(Quaternion(B.y, Vector3.UP) * B.get_rotation_quaternion()), minf(1.0, dt * 2.0)).orthonormalized()
			if thrust > MASS * g * 1.02: on_ground = false
		else:
			on_ground = false
	else:
		on_ground = false
	global_transform = Transform3D(B, p)
	_animate(dt)

func _animate(dt: float) -> void:
	var lit := spool > 0.3 and throttle > 0.02
	flame.visible = lit
	var k := throttle * spool
	flame.scale = Vector3(0.7 + 0.5 * k, 0.4 + 1.0 * k + 0.06 * sin(_t * 60.0), 0.7 + 0.5 * k)
	flame.position.y = -0.6 - 5.0 * flame.scale.y
	flame_mat.albedo_color = Color(1.0, 0.6, 0.25, 0.9).lerp(Color(0.55, 0.7, 1.0, 0.8), 1.0 if zone == 1 else 0.0)
	(model.get_node("glow") as OmniLight3D).visible = lit
	(model.get_node("glow") as OmniLight3D).light_energy = 4.0 * k
	for pv in leg_nodes:
		(pv as Node3D).rotation.x = lerpf(-0.08, 0.55, legs_pos) * -1.0
	cockpit.update(dt)
	synth.turbine = spool * (0.3 + 0.7 * throttle)
	synth.wind = minf(0.4, vel.length() / 400.0) if zone == 0 else 0.0

func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var R := global_basis if zone == 1 else Basis.IDENTITY
	var p := global_position + global_basis.y * 12.0
	if chase:
		var Hh := heading_yaw() + look if zone != 1 else look
		var el := clampf(0.2 - pitch_in, -0.6, 1.4)
		var D := 48.0
		var o := R * Vector3(-sin(Hh) * cos(el) * D, sin(el) * D, -cos(Hh) * cos(el) * D)
		var c := p + o
		if zone != 1: c.y = maxf(c.y, City.ground_y(c.x, c.z) + 1.5)
		return Transform3D(Basis.looking_at(p - c, R * Vector3.UP), c)
	var eye := cockpit.global_transform * RocketCockpit.EYE
	return Transform3D(cockpit.global_basis * Basis.from_euler(Vector3(pitch_in, look, 0), EULER_ORDER_YXZ), eye)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if not engine: return "Nordstjärnan: Space opens the throttle (and lights the engine) · X full, Z cut · I engine on/off · V: inside"
	if on_ground: return "Space opens the throttle; past about 40% it lifts off · W/S pitch · A/D yaw · Q/E roll · G legs"
	return "THR %d%% · W/S pitch · A/D yaw · Q/E roll · Space/Shift throttle · X full · Z cut · G legs · J assist %s" % [int(throttle * 100), "on" if assist else "off"]

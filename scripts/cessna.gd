class_name Cessna
extends Node3D
## A Cessna 172 on Kuusijärvi airfield. High wing, fixed tricycle gear, 160 hp.
##
## Flight model: lift and drag from angle of attack (with a stall past ~16°, earlier with flaps),
## propeller thrust from engine rpm, gravity, and a sideslip force. The yoke commands pitch and roll
## rates; the aircraft weathervanes into the airflow and trims toward an angle of attack you set
## with the trim wheel. On the ground it rolls on its wheels, steers with the nose wheel (rudder)
## and stops with the brakes. Touch down too hard, banked, or nose first and it is a crash.
## Local axes as for the other vehicles: forward is +Z, +X is the left wing.

signal toast(text: String)
signal exit_requested
## A crash at speed: main sets off the explosion here (pos, how big, the paint).
signal exploded(pos: Vector3, size: float, tint: Color)

const MASS := 1000.0
const WING_S := 16.2
const RHO := 1.225
const MAX_THRUST := 3300.0
const G := 9.8

var col: CityCollision
var synth: CarSynth
var spawn: Transform3D
var cockpit: CessnaCockpit

var vel := Vector3.ZERO
var _wreck_t := 0.0                 # burning: back (reset) when it runs out
var on_ground := true
var occupied := false
var throttle := 0.0
var elev := 0.0
var ail := 0.0
var rud := 0.0
var flaps := 0           # 0, 10, 20, 30 degrees as 0..3
var flap_pos := 0.0      # 0..1, follows the lever slowly
var trim := 0.07         # trimmed angle of attack, rad
var brakes := false
var park_brake := true
var ground_pitch := 0.0
var aoa := 0.0
var yaw_rate := 0.0
var side_acc := 0.0
var _crash_t := 0.0
var _bump_t := 0.0

var body: Node3D
var prop: Node3D
var prop_disc: MeshInstance3D
var blades: Node3D
var ail_l: Node3D
var ail_r: Node3D
var flap_l: Node3D
var flap_r: Node3D
var elev_n: Node3D
var rud_n: Node3D
var nose_gear: Node3D
var hide_inside: Array = []
var lights := {}
var landing: SpotLight3D

# ---------- building ----------
func _mat(hex: int, rough := 0.45, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func _mesh(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc
	parent.add_child(mi)
	return mi

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, m, pos, rot)

func _cyl(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO, segs := 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r0; c.bottom_radius = r1; c.height = h; c.radial_segments = segs; c.rings = 1
	return _mesh(parent, c, m, pos, rot)

func _tube(parent: Node3D, a: Vector3, b: Vector3, w: float, m: Material) -> MeshInstance3D:
	var mi := _box(parent, Vector3(w, w * 0.5, a.distance_to(b)), Vector3.ZERO, m)
	mi.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT), (a + b) / 2)
	return mi

func _hinge(parent: Node3D, pos: Vector3, size: Vector3, m: Material) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	_box(n, size, Vector3(0, 0, -size.z / 2), m)
	return n

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	spawn = at
	synth = CarSynth.new()
	add_child(synth)
	_build()
	reset()

func reset() -> void:
	global_transform = Planet.to_chart(spawn)
	vel = Vector3.ZERO
	on_ground = true
	throttle = 0.0; flaps = 0; flap_pos = 0.0; park_brake = true; ground_pitch = 0.0
	if cockpit: cockpit.shutdown()

func _build() -> void:
	body = Node3D.new()
	add_child(body)
	var white := _mat(0xf2f2ee, 0.35)
	var red := _mat(0xb3262a, 0.4)
	var blue := _mat(0x1f3c7a, 0.4)
	var dark := _mat(0x1c1e22, 0.6)
	var metal := _mat(0x9aa1a8, 0.3, 0.8)
	var tyre := _mat(0x151618, 0.9)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.2, 0.28, 0.75)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 1.0
	# cabin and rear fuselage
	hide_inside.append(_box(body, Vector3(1.15, 1.25, 2.0), Vector3(0, 1.3, 0.55), white))
	hide_inside.append(_cyl(body, 0.14, 0.58, 4.7, Vector3(0, 1.32, -2.8), white, Vector3(-PI / 2, 0, 0)))
	for sx in [-1.0, 1.0]:
		hide_inside.append(_box(body, Vector3(0.02, 0.62, 1.55), Vector3(sx * 0.585, 1.55, 0.6), glass))
		hide_inside.append(_box(body, Vector3(0.02, 0.07, 6.5), Vector3(sx * 0.6, 1.05, -1.5), red))
		hide_inside.append(_box(body, Vector3(0.02, 0.04, 6.5), Vector3(sx * 0.6, 0.97, -1.5), blue))
		var l := Label3D.new()
		l.text = "OH-CSK"
		l.font_size = 64
		l.pixel_size = 0.007
		l.modulate = Color(0.1, 0.12, 0.2)
		l.position = Vector3(sx * 0.42, 1.35, -3.0)
		l.rotation.y = sx * PI / 2
		body.add_child(l)
		hide_inside.append(l)
	var ws := _box(body, Vector3(1.05, 0.02, 0.8), Vector3(0, 1.72, 1.4), glass, Vector3(0.75, 0, 0))
	hide_inside.append(ws)
	hide_inside.append(_box(body, Vector3(0.9, 0.02, 0.7), Vector3(0, 1.62, -0.6), glass, Vector3(-0.6, 0, 0)))
	# engine cowling and propeller
	_cyl(body, 0.36, 0.52, 1.1, Vector3(0, 1.0, 2.1), white, Vector3(PI / 2, 0, 0), 20)
	_box(body, Vector3(0.3, 0.12, 0.25), Vector3(0, 0.62, 2.0), dark)     # air intake
	var sp := SphereMesh.new()
	sp.radius = 0.17; sp.height = 0.34
	_mesh(body, sp, red, Vector3(0, 1.0, 2.7), Vector3.ZERO, Vector3(1, 1, 1.4))
	prop = Node3D.new()
	prop.position = Vector3(0, 1.0, 2.72)
	body.add_child(prop)
	blades = Node3D.new()
	prop.add_child(blades)
	_box(blades, Vector3(0.11, 1.9, 0.03), Vector3.ZERO, dark, Vector3(0, 0.25, 0))
	_box(blades, Vector3(0.115, 0.12, 0.035), Vector3(0, 0.88, 0), _mat(0xe0c020))
	_box(blades, Vector3(0.115, 0.12, 0.035), Vector3(0, -0.88, 0), _mat(0xe0c020))
	# at speed the blades become a faint disc, as the eye sees a spinning propeller
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.15, 0.15, 0.16, 0.16)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	prop_disc = _cyl(prop, 0.95, 0.95, 0.01, Vector3.ZERO, dm, Vector3(PI / 2, 0, 0), 40)
	var tip := StandardMaterial3D.new()
	tip.albedo_color = Color(0.9, 0.78, 0.15, 0.1)
	tip.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tip.cull_mode = BaseMaterial3D.CULL_DISABLED
	tip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := TorusMesh.new()
	ring.inner_radius = 0.89; ring.outer_radius = 0.95; ring.rings = 40; ring.ring_segments = 4
	_mesh(prop_disc, ring, tip, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.05, 1))
	# wing, struts, flaps and ailerons
	_box(body, Vector3(11.0, 0.15, 1.5), Vector3(0, 2.0, 1.0), white)
	_box(body, Vector3(11.02, 0.152, 0.12), Vector3(0, 2.0, 1.72), red)
	for sx in [-1.0, 1.0]:
		_tube(body, Vector3(sx * 0.55, 0.85, 0.95), Vector3(sx * 2.55, 1.93, 1.05), 0.07, metal)
	ail_l = _hinge(body, Vector3(4.15, 2.0, 0.25), Vector3(2.4, 0.08, 0.42), white)
	ail_r = _hinge(body, Vector3(-4.15, 2.0, 0.25), Vector3(2.4, 0.08, 0.42), white)
	flap_l = _hinge(body, Vector3(1.75, 1.97, 0.25), Vector3(2.5, 0.07, 0.42), white)
	flap_r = _hinge(body, Vector3(-1.75, 1.97, 0.25), Vector3(2.5, 0.07, 0.42), white)
	# tail
	_box(body, Vector3(3.4, 0.07, 0.75), Vector3(0, 1.4, -4.75), white)
	elev_n = _hinge(body, Vector3(0, 1.4, -5.12), Vector3(3.4, 0.06, 0.45), white)
	_box(body, Vector3(0.07, 1.45, 1.1), Vector3(0, 2.05, -4.85), white, Vector3(-0.32, 0, 0))
	rud_n = _hinge(body, Vector3(0, 2.05, -5.3), Vector3(0.06, 1.35, 0.45), red)
	rud_n.rotation.x = -0.18
	# landing gear
	for sx in [-1.0, 1.0]:
		_tube(body, Vector3(sx * 0.4, 0.72, 0.45), Vector3(sx * 1.2, 0.3, 0.45), 0.07, metal)
		_cyl(body, 0.3, 0.3, 0.15, Vector3(sx * 1.2, 0.3, 0.45), tyre, Vector3(0, 0, PI / 2))
		_box(body, Vector3(0.22, 0.32, 0.7), Vector3(sx * 1.2, 0.42, 0.45), white)   # wheel fairing
	nose_gear = Node3D.new()
	nose_gear.position = Vector3(0, 0.22, 2.25)
	body.add_child(nose_gear)
	_tube(body, Vector3(0, 0.7, 2.1), Vector3(0, 0.25, 2.25), 0.06, metal)
	_cyl(nose_gear, 0.22, 0.22, 0.12, Vector3.ZERO, tyre, Vector3(0, 0, PI / 2))
	# lights: red on the left wingtip, green on the right, white tail; beacon on the fin, strobes on the tips
	lights.nav_l = _lamp(Vector3(5.52, 2.0, 1.2), 0xff2010)
	lights.nav_r = _lamp(Vector3(-5.52, 2.0, 1.2), 0x20ff40)
	lights.tail = _lamp(Vector3(0, 1.45, -5.4), 0xffffff)
	lights.beacon = _lamp(Vector3(0, 2.78, -5.25), 0xff1a10)
	lights.strobe_l = _lamp(Vector3(5.52, 2.0, 0.9), 0xffffff)
	lights.strobe_r = _lamp(Vector3(-5.52, 2.0, 0.9), 0xffffff)
	lights.ldg = _lamp(Vector3(1.6, 2.0, 1.77), 0xfff4d8)
	landing = SpotLight3D.new()
	landing.position = Vector3(1.6, 2.0, 1.8)
	landing.rotation = Vector3(0.12, PI, 0)
	landing.spot_angle = 18
	landing.spot_range = 160
	landing.light_energy = 12
	landing.visible = false
	body.add_child(landing)
	cockpit = CessnaCockpit.new()
	cockpit.rotation.y = PI
	cockpit.visible = false
	body.add_child(cockpit)
	cockpit.setup(self)

func _lamp(pos: Vector3, hex: int) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = City.hexc(hex) * 2.0
	var mi := _box(body, Vector3(0.1, 0.1, 0.1), pos, m)
	mi.visible = false
	return mi

# ---------- boarding and views ----------
func near(p: Vector3, r := 4.0) -> bool:
	var door := global_transform * Vector3(0, 0, 0.6)
	return Vector2(p.x - door.x, p.z - door.z).length() < r and absf(p.y - global_position.y) < 3

func heading_yaw() -> float:
	var f := global_basis.z
	return atan2(f.x, f.z)

func enter() -> void:
	occupied = true
	synth.active = true

func leave() -> bool:
	if not on_ground or vel.length() > 1.0:
		toast.emit("Stop the aircraft first")
		return false
	occupied = false
	synth.active = false
	return true

func exit_point() -> Vector3:
	return global_transform * Vector3(1.6, 0, 0.6)

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	for e in hide_inside:
		e.visible = not on
	cockpit.visible = on
	cockpit.active_view = on
	if cam: cockpit.cam = cam

func key(code: int, pressed: bool) -> bool:
	if not pressed: return code in [KEY_Q, KEY_E, KEY_B]
	match code:
		KEY_I:
			cockpit.quick()
		KEY_P:
			park_brake = not park_brake
			toast.emit("Parking brake " + ("set" if park_brake else "released"))
		KEY_BRACKETRIGHT:
			cockpit.press("FLAPS", 1)
		KEY_BRACKETLEFT:
			cockpit.press("FLAPS", -1)
		KEY_COMMA:
			cockpit.press("TRIM", -1)
		KEY_PERIOD:
			cockpit.press("TRIM", 1)
		KEY_L:
			cockpit.press("LAND", 1)
		_:
			return code in [KEY_Q, KEY_E, KEY_B]
	synth.play("click")
	return true

# ---------- flight ----------
func _bank() -> float:
	return asin(clampf(global_basis.x.y, -1, 1))

func _nose() -> float:
	return asin(clampf(global_basis.z.y, -1, 1))

func fly(dt: float) -> void:
	if _wreck_t > 0.0:
		_wreck_t -= dt
		if _wreck_t <= 0.0:
			visible = true
			reset()
		return
	var ein := Input.get_axis("back", "forward") if occupied else 0.0
	var ain := Input.get_axis("left", "right") if occupied else 0.0
	var rin := 0.0
	if occupied:
		if Input.is_physical_key_pressed(KEY_E): rin += 1
		if Input.is_physical_key_pressed(KEY_Q): rin -= 1
		var up := 1.0 if Input.is_action_pressed("jump") else 0.0
		var dn := 1.0 if Input.is_action_pressed("run") else 0.0
		throttle = clampf(throttle + (up - dn) * 0.45 * dt, 0.0, 1.0)
		brakes = Input.is_physical_key_pressed(KEY_B)
	else:
		brakes = false
	elev = move_toward(elev, ein, dt * 4.0)
	ail = move_toward(ail, ain, dt * 4.0)
	rud = move_toward(rud, rin, dt * 4.0)
	flap_pos = move_toward(flap_pos, flaps / 3.0, dt * 0.25)
	cockpit.update(dt)
	_crash_t -= dt
	_bump_t -= dt
	var b := global_basis
	var pos := global_position
	var v := vel.length()
	var vl := Vector3(vel.dot(b.x), vel.dot(b.y), vel.dot(b.z))
	var q := 0.5 * RHO * v * v
	var thrust := MAX_THRUST * clampf((cockpit.rpm - 600.0) / 2100.0, 0.0, 1.0) * maxf(0.0, 1.0 - v / 78.0)
	var gy := City.ground_y(pos.x, pos.z)
	if on_ground:
		_ground(dt, b, pos, gy, thrust, q)
	else:
		_air(dt, b, pos, gy, thrust, q, vl, v)
	# moving surfaces, propeller, lights, sound
	ail_l.rotation.x = -ail * 0.35
	ail_r.rotation.x = ail * 0.35
	elev_n.rotation.x = elev * 0.4
	rud_n.rotation.y = -rud * 0.4
	flap_l.rotation.x = flap_pos * 0.52
	flap_r.rotation.x = flap_pos * 0.52
	nose_gear.rotation.y = -rud * 0.3 if on_ground else 0.0
	prop.rotation.z += cockpit.rpm / 60.0 * TAU * dt * 0.97
	var spinning := cockpit.rpm > 450.0
	blades.visible = not spinning
	prop_disc.visible = spinning
	var t := Time.get_ticks_msec() / 1000.0
	var pw := cockpit.master
	lights.nav_l.visible = pw and cockpit.nav
	lights.nav_r.visible = pw and cockpit.nav
	lights.tail.visible = pw and cockpit.nav
	lights.beacon.visible = pw and cockpit.beacon and fmod(t, 1.0) < 0.25
	lights.strobe_l.visible = pw and cockpit.strobe and fmod(t, 1.2) < 0.06
	lights.strobe_r.visible = lights.strobe_l.visible
	landing.visible = pw and cockpit.land
	lights.ldg.visible = landing.visible
	synth.running = cockpit.running
	synth.cranking = cockpit.crank_t > 0 and not cockpit.running
	synth.rpm = cockpit.rpm
	synth.load = throttle
	synth.stall = (not on_ground) and aoa > 0.24 - 0.03 * flap_pos and pw
	synth.wind = minf(0.2, v / 70.0 * 0.12) if occupied else 0.0

func _ground(dt: float, b: Basis, pos: Vector3, gy: float, thrust: float, q: float) -> void:
	var yaw := heading_yaw()
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := vel.dot(f)
	var cl := 0.25 + 0.45 * flap_pos + 5.2 * (ground_pitch + 0.02)
	var lift := q * WING_S * cl
	var drag := q * WING_S * (0.035 + 0.05 * flap_pos + 0.05 * cl * cl)
	var load := maxf(0.0, MASS * G - lift)
	var resist := drag + 0.025 * load
	var stop := 0.0
	if brakes or park_brake: stop = (0.5 if park_brake and not brakes else 0.45) * load
	var a := thrust / MASS - signf(s) * minf(absf(s) / dt, (resist + stop) / MASS)
	if absf(s) < 0.05 and thrust < resist + stop: a = -s / dt   # brakes hold it still
	s += a * dt
	# steer with the nose wheel; rotate when pulling back with flying speed
	yaw += -rud * 0.75 * clampf(s / 6.0, -1, 1) * dt
	var want := clampf(-elev, 0.0, 1.0) * 0.2 if s > 18.0 else 0.0
	ground_pitch = move_toward(ground_pitch, want, dt * 0.35)
	f = Vector3(sin(yaw), 0, cos(yaw))
	var np := pos + f * s * dt
	np.y = gy
	if _blocked(np, Basis(Vector3.UP, yaw)):
		if absf(s) > 6.0: _crash("Collision on the ground!"); return
		s = 0.0
		np = pos
		if _bump_t <= 0: toast.emit("Bump"); _bump_t = 1.0
	if not City.in_world(np.x, np.z, 0.0) and gy < -1.2:
		_crash("Into the water!")
		return
	vel = f * s
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -ground_pitch), np)
	aoa = ground_pitch
	yaw_rate = -rud * 0.75 * clampf(s / 6.0, -1, 1)
	side_acc = 0.0
	if lift > MASS * G and s > 20.0:
		on_ground = false
		vel = f * s + Vector3.UP * 0.6
		global_position.y += 0.05

func _air(dt: float, b: Basis, pos: Vector3, gy: float, thrust: float, q: float, vl: Vector3, v: float) -> void:
	var fct := clampf(v / 30.0, 0.0, 1.4)
	aoa = atan2(-vl.y, maxf(vl.z, 0.5))
	var stall_a := 0.28 - 0.03 * flap_pos
	var cl := 0.25 + 0.45 * flap_pos + 5.2 * aoa
	if aoa > stall_a:
		cl = (0.25 + 0.45 * flap_pos + 5.2 * stall_a) * maxf(0.35, 1.0 - (aoa - stall_a) * 4.0)
	elif aoa < -0.22:
		cl = (0.25 + 5.2 * -0.22) * maxf(0.35, 1.0 - (-0.22 - aoa) * 4.0)
	var vdir := vel.normalized() if v > 0.1 else b.z
	var lift_dir := vel.cross(b.x).normalized() if v > 0.1 else b.y
	var force := lift_dir * q * WING_S * cl
	force -= vdir * q * WING_S * (0.032 + 0.05 * flap_pos + 0.048 * cl * cl)
	force += b.z * thrust
	force -= b.x * vl.x * 35.0
	force += Vector3.DOWN * MASS * G
	vel += force / MASS * dt
	# attitude: yoke rates, pitch stability toward the trimmed angle of attack, weathervane, dihedral
	var stalled := aoa > stall_a
	var pr := (elev * 1.1 + (aoa - trim - 0.03 * flap_pos) * 3.0) * fct
	if stalled: pr += 0.6        # the nose drops in a stall
	var rr := (ail * 1.5 - _bank() * 0.18) * fct
	if stalled: rr += sin(Time.get_ticks_msec() * 0.003) * 0.4   # and a wing wants to drop
	var beta := atan2(vl.x, maxf(vl.z, 0.5))
	var yr := (-rud * 0.45 + beta * 2.2) * fct
	var nb := b * Basis(Vector3.RIGHT, pr * dt) * Basis(Vector3.BACK, rr * dt) * Basis(Vector3.UP, yr * dt)
	yaw_rate = yr
	side_acc = -vl.x * 35.0 / MASS
	var np := pos + vel * dt
	np.y = minf(np.y, 3000.0)
	if _blocked(np, nb):
		_crash("Collision!")
		return
	var gnew := City.ground_y(np.x, np.z)
	if np.y <= gnew + 0.02:
		if gnew < -1.2:
			_crash("Ditched in the sea!")
			return
		var nose := asin(clampf(nb.z.y, -1, 1))
		var bank := asin(clampf(nb.x.y, -1, 1))
		if vel.y < -4.0 or absf(bank) > 0.3 or nose < -0.08:
			_crash("Crashed on landing!" if vel.y > -9 else "Crashed!")
			return
		if vel.y < -2.2: toast.emit("Firm landing")
		on_ground = true
		ground_pitch = clampf(nose, 0.0, 0.2)
		var yaw := atan2(nb.z.x, nb.z.z)
		var f := Vector3(sin(yaw), 0, cos(yaw))
		vel = f * maxf(0.0, vel.dot(f))
		np.y = gnew
		global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -ground_pitch), np)
		return
	global_transform = Transform3D(nb.orthonormalized(), np)

func _blocked(p: Vector3, b: Basis) -> bool:
	for o in [Vector3(0, 0.5, 2.6), Vector3(5.4, 2.0, 1.0), Vector3(-5.4, 2.0, 1.0), Vector3(0, 1.4, -5.3)]:
		var w: Vector3 = p + b * o
		if col.hits(w.x, w.z, w.y - 0.6, 0.2): return true
	return false

func _crash(msg: String) -> void:
	if _crash_t > 0: return
	_crash_t = 2.0
	if vel.length() > 28.0 or vel.y < -12.0:
		_kaboom(msg)
		return
	toast.emit(msg + " The Cessna has been towed back to its spot.")
	synth.play("clunk")
	reset()

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position + global_basis.y * 1.4
	if chase:
		var H := heading_yaw() + look
		var el := clampf(0.25 - pitch_in, -0.1, 1.4)
		var D := 15.0
		var c := Vector3(p.x - sin(H) * cos(el) * D, p.y + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 0.8)
		return Transform3D(Basis.looking_at(p - c, Vector3.UP), c)
	var eye := Vector3(-CessnaCockpit.EYE.x, CessnaCockpit.EYE.y, -CessnaCockpit.EYE.z)
	return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in, PI + look, 0), EULER_ORDER_YXZ), global_transform * eye)

func speed_kmh() -> float: return vel.length() * 3.6

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if not cockpit.running:
		if cockpit.crank_t > 0: return "Cranking..."
		return "Press I for a quick start, or: MASTER on, mixture RICH, fuel BOTH, throttle cracked, key to START. V: cockpit."
	if on_ground and park_brake: return "Engine running. P releases the parking brake. Space/Shift throttle, Q/E steer, B brakes."
	if on_ground: return "Full throttle (Space), keep it straight (Q/E), pull back (S) gently at 55 kt. ] flaps down, [ up."
	if synth.stall: return "STALL! Nose down (W) and add power."
	return "W/S pitch, A/D roll, Q/E rudder, Space/Shift throttle, , . trim, [ ] flaps. Land gently at ~60 kt."

## Into the ground (or anything) at speed: no towing this one away in one piece.
func _kaboom(msg: String) -> void:
	toast.emit(msg + " KABOOM. " + ("It'll be towed back to its spot." if occupied else "The Cessna came down without you."))
	exploded.emit(global_position, 1.0, Color(0.92, 0.92, 0.9))
	visible = false
	_wreck_t = 6.0
	vel = Vector3.ZERO
	synth.play("clunk")


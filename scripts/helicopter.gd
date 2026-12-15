class_name Helicopter
extends Node3D
## A light utility helicopter: start the turbine, wait for rotor speed, raise the collective to lift.
## The cyclic tilts the disc (W/S pitch, A/D roll) and the thrust follows the tilt; the pedals (Q/E)
## yaw. Banking turns the nose on its own at speed. Skids settle on any ground, roofs included.
## Local axes as for the cars: forward is +Z, +X is the left side.

signal toast(text: String)
signal exit_requested
## A crash at speed: main sets off the explosion here (pos, how big, the paint).
signal exploded(pos: Vector3, size: float, tint: Color)


var col: CityCollision
var synth: CarSynth
var spawn: Transform3D

var vel := Vector3.ZERO
var _wreck_t := 0.0                 # burning: back (reset) when it runs out
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var engine := false
var rotor := 0.0
var collective := 0.0
var hover_hold := false   # H: trims the collective to hold the current height whenever you let go of Space/Shift
var _col_input := false
var landed := true
var occupied := false
var _bump_t := 0.0
var _cf := 0.0
var _cr := 0.0
var _ped := 0.0

var body: Node3D
var rotor_n: Node3D
var tail_n: Node3D
var exterior: Array = []
var cockpit: HeliCockpit
var lights := {}
var landing: SpotLight3D
var rotor_target := 0.0
var rotor_brake := true

func _mat(hex: int, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc
	parent.add_child(mi)
	return mi

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, mat, pos, rot)

var livery := ""          # "lhg": the Icelandic coast guard's
var reg := "OH-HKJ"

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	spawn = at
	synth = CarSynth.new()
	add_child(synth)
	_build()
	reset()

func reset() -> void:
	global_position = Planet.to_chart(spawn).origin
	yaw = Planet.to_chart(spawn).basis.get_euler().y
	vel = Vector3.ZERO
	pitch = 0.0; roll = 0.0
	engine = false; rotor = 0.0; collective = 0.0; landed = true
	if cockpit:
		cockpit.starting = false
		cockpit.throttle_fly = false
		cockpit.n1 = 0.0
	_apply()

func _build() -> void:
	body = Node3D.new()
	add_child(body)
	# (the coast guard's, Landhelgisgæslan's: day-glo orange over white, with its blue band)
	var red := _mat(0xe8641c if livery == "lhg" else 0xc9302c, 0.35)
	var white := _mat(0xf2f2ee, 0.4)
	var dark := _mat(0x2b2e33, 0.6)
	var metal := _mat(0x9aa1a8, 0.3, 0.8)
	var blade := _mat(0x1b1c1f, 0.7)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.25, 0.4, 0.5, 0.35)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 1.0
	# fuselage
	var cap := CapsuleMesh.new()
	cap.radius = 1.1; cap.height = 4.4; cap.radial_segments = 20; cap.rings = 8
	exterior.append(_mesh(body, cap, red, Vector3(0, 1.55, -0.1), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.92)))
	exterior.append(_box(body, Vector3(2.22, 0.25, 3.0), Vector3(0, 1.45, -0.3), white))
	var sph := SphereMesh.new()
	sph.radius = 1.0; sph.height = 2.0
	exterior.append(_mesh(body, sph, glass, Vector3(0, 1.75, 1.15), Vector3.ZERO, Vector3(1.02, 0.85, 1.05)))
	exterior.append(_box(body, Vector3(1.4, 0.7, 1.6), Vector3(0, 2.45, -0.6), red))           # engine cowling
	# tail boom, fin, stabiliser
	var boom := CylinderMesh.new()
	boom.top_radius = 0.18; boom.bottom_radius = 0.38; boom.height = 5.6; boom.radial_segments = 12
	exterior.append(_mesh(body, boom, red, Vector3(0, 1.9, -4.6), Vector3(-PI / 2, 0, 0)))
	exterior.append(_box(body, Vector3(0.1, 1.7, 0.9), Vector3(0, 2.6, -7.2), red, Vector3(-0.35, 0, 0)))
	exterior.append(_box(body, Vector3(2.2, 0.06, 0.5), Vector3(0, 1.9, -6.2), white))
	# skids
	for sx in [-1.15, 1.15]:
		var sk := CylinderMesh.new()
		sk.top_radius = 0.06; sk.bottom_radius = 0.06; sk.height = 4.2; sk.radial_segments = 8
		exterior.append(_mesh(body, sk, metal, Vector3(sx, 0.08, 0.1), Vector3(PI / 2, 0, 0)))
		for sz in [-0.9, 1.0]:
			exterior.append(_box(body, Vector3(0.07, 0.95, 0.07), Vector3(sx * 0.9, 0.5, sz), metal, Vector3(0, 0, -sx * 0.35)))
	# main rotor
	exterior.append(_box(body, Vector3(0.2, 0.5, 0.2), Vector3(0, 3.0, -0.3), metal))
	rotor_n = Node3D.new()
	rotor_n.position = Vector3(0, 3.3, -0.3)
	body.add_child(rotor_n)
	_box(rotor_n, Vector3(0.45, 0.18, 0.45), Vector3.ZERO, metal)
	for k in 3:
		var a := TAU * k / 3
		_box(rotor_n, Vector3(5.2, 0.05, 0.3), Vector3(cos(a) * 2.7, 0, sin(a) * 2.7), blade, Vector3(0, -a, 0.03))
	# tail rotor on the left side of the fin
	tail_n = Node3D.new()
	tail_n.position = Vector3(0.18, 2.75, -7.3)
	body.add_child(tail_n)
	for k in 2:
		_box(tail_n, Vector3(0.05, 1.3, 0.14), Vector3.ZERO, blade, Vector3(PI / 2 * k, 0, 0))
	# registration
	for side in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = reg
		l.font_size = 64
		l.pixel_size = 0.006
		l.modulate = Color.WHITE
		l.position = Vector3(side * 0.42, 1.95, -4.0)
		l.rotation.y = side * PI / 2
		body.add_child(l)
		exterior.append(l)
	if livery == "lhg":
		var blue := _mat(0x1c3f8a, 0.4)
		for side in [-1.0, 1.0]:
			exterior.append(_box(body, Vector3(0.04, 0.16, 2.6), Vector3(side * 1.12, 1.62, -0.3), blue))
			var g := Label3D.new()
			g.text = "LANDHELGISGÆSLAN"
			g.font_size = 64
			g.pixel_size = 0.0028
			g.modulate = Color("1c3f8a")
			g.position = Vector3(side * 1.13, 1.32, -0.3)
			g.rotation.y = side * PI / 2
			body.add_child(g)
			exterior.append(g)
	# exterior lights: red on the left, green on the right, white on the tail; strobe and beacon
	lights.nav_l = _lamp(Vector3(1.08, 1.55, 0.6), 0xff2010)
	lights.nav_r = _lamp(Vector3(-1.08, 1.55, 0.6), 0x20ff40)
	lights.tail = _lamp(Vector3(0, 2.0, -7.7), 0xffffff)
	lights.strobe = _lamp(Vector3(0, 3.45, -7.4), 0xffffff)
	lights.beacon = _lamp(Vector3(0, 2.85, -1.2), 0xff1a10)
	landing = SpotLight3D.new()
	landing.position = Vector3(0, 0.55, 2.0)
	landing.rotation = Vector3(0.35, PI, 0)
	landing.spot_angle = 22
	landing.spot_range = 120
	landing.light_energy = 10
	landing.light_color = Color(1.0, 0.96, 0.88)
	landing.visible = false
	body.add_child(landing)
	lights.ldg = _lamp(Vector3(0, 0.55, 2.05), 0xfff4d8)
	# the cockpit, built in cabin space (turned half round, so -Z is forward)
	cockpit = HeliCockpit.new()
	cockpit.rotation.y = PI
	cockpit.visible = false
	body.add_child(cockpit)
	cockpit.setup(self)

func _lamp(pos: Vector3, hex: int) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = City.hexc(hex) * 2.0
	var mi := _box(body, Vector3(0.12, 0.12, 0.12), pos, m)
	mi.visible = false
	return mi

func near(p: Vector3, r := 6.0) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < r and absf(p.y - global_position.y) < 4

func heading_yaw() -> float: return yaw
func exit_point() -> Vector3: return global_transform * Vector3(2.8, 0, 0.5)
func speed_kmh() -> float: return Vector2(vel.x, vel.z).length() * 3.6

func enter() -> void:
	occupied = true
	synth.active = true

func leave() -> bool:
	if not landed or vel.length() > 1.5:
		toast.emit("Land first")
		return false
	occupied = false
	synth.active = false
	return true

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	for e in exterior:
		if e is GeometryInstance3D: (e as GeometryInstance3D).visible = not on
	cockpit.visible = on
	cockpit.active_view = on
	if cam: cockpit.cam = cam

func key(code: int, pressed: bool) -> bool:
	if not pressed: return code in [KEY_Q, KEY_E]
	match code:
		KEY_I:
			if (engine or cockpit.starting) and not landed:
				toast.emit("Not in the air!")
			else:
				cockpit.quick()
				synth.play("click")
			return true
		KEY_L:
			cockpit.press("LDG", 1)
			return true
		KEY_M:
			cockpit.press("DOME", 1)
			return true
		KEY_H:
			hover_hold = not hover_hold
			toast.emit("Height hold " + ("on: let go of Space/Shift and she holds her height" if hover_hold else "off"))
			synth.play("click")
			return true
	return code in [KEY_Q, KEY_E]

func _apply() -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	global_basis = b

## The planet's chart moved (planet.gd): carry it across, keeping its own heading.
func planet_move(D: Transform3D) -> void:
	global_transform = D * global_transform
	vel = D.basis * vel
	yaw += atan2(-D.basis.x.z, D.basis.x.x)

func fly(dt: float) -> void:
	if _wreck_t > 0.0:
		_wreck_t -= dt
		if _wreck_t <= 0.0:
			visible = true
			reset()
		return
	var cf := Input.get_axis("back", "forward") if occupied else 0.0
	var cr := Input.get_axis("left", "right") if occupied else 0.0
	var ped := 0.0
	if occupied:
		if Input.is_physical_key_pressed(KEY_E): ped += 1
		if Input.is_physical_key_pressed(KEY_Q): ped -= 1
		var up := 1.0 if Input.is_action_pressed("jump") else 0.0
		var dn := 1.0 if Input.is_action_pressed("run") else 0.0
		_col_input = up != dn
		collective = clampf(collective + (up - dn) * 0.25 * dt, 0.0, 1.0)
	_cf = cf; _cr = cr; _ped = ped
	cockpit.update(dt, cf, cr, ped)
	var spool := 0.12 if rotor_target > rotor else (0.25 if (rotor_brake and not engine) else 0.07)
	rotor = move_toward(rotor, rotor_target, dt * spool)
	var pos := global_position
	var gy := City.ground_y(pos.x, pos.z)
	var agl := pos.y - gy
	var hs := Vector2(vel.x, vel.z).length()
	# attitude follows the cyclic, levelling itself when you let go
	var pt := 0.0 if landed else cf * 0.36
	var rt := 0.0 if landed else cr * 0.42
	pitch += (pt - pitch) * minf(1, dt * 2.2)
	roll += (rt - roll) * minf(1, dt * 2.6)
	var yr := 0.0
	if rotor > 0.5:
		yr = -ped * 1.1 * rotor - (0.0 if landed else roll * 1.1 * clampf(hs / 25.0, 0, 1))
	yaw += yr * dt
	_apply()
	# thrust along the rotor axis; a little extra cushion in ground effect
	var ge := 0.1 * clampf(1.0 - agl / 6.0, 0, 1)
	var up_v := global_basis.y
	if hover_hold and occupied and not landed and not _col_input and rotor > 0.9:
		# the collective that exactly balances gravity at this tilt, nudged to cancel any climb or sink
		var hover_c := 9.8 / maxf(0.1, rotor * rotor * 19.6 * (1.0 + ge) * maxf(0.5, up_v.y))
		collective = move_toward(collective, clampf(hover_c - vel.y * 0.06, 0.0, 1.0), dt * 0.35)
	var thrust := collective * rotor * rotor * 19.6 * (1.0 + ge)
	var acc := up_v * thrust + Vector3(0, -9.8, 0)
	acc -= Vector3(vel.x, 0, vel.z) * 0.18 + Vector3(0, vel.y * 0.55, 0)
	vel += acc * dt
	var np := pos + vel * dt
	np.y = minf(np.y, 700.0)
	# buildings, trees and lamp posts: check the body and the rotor disc
	_bump_t -= dt
	var hit := false
	for o in [Vector2.ZERO, Vector2(3.5, 0), Vector2(-3.5, 0), Vector2(0, 3.5), Vector2(0, -3.5)]:
		if col.hits(np.x + o.x, np.z + o.y, np.y + 0.4, 0.3):
			hit = true
			break
	if hit and not col.hits(pos.x, pos.z, pos.y + 0.4, 0.3):
		np = pos
		if vel.length() > 3 and _bump_t <= 0:
			toast.emit("Rotor strike!")
			synth.play("clunk")
			_bump_t = 1.0
		vel *= -0.25
	# skids on the ground, roofs included
	var fl := col.floor_y(np.x, np.z, maxf(pos.y, np.y) + 0.3)
	if np.y <= fl:
		if vel.y < -13.0 or (not landed and Vector2(vel.x, vel.z).length() > 30.0):
			global_position = Vector3(np.x, fl, np.z)
			_kaboom("The helicopter hit the ground!")
			return
		if vel.y < -7.0:
			toast.emit("Hard landing!")
			synth.play("clunk")
		np.y = fl
		vel.y = maxf(vel.y, 0.0)
		if thrust < 9.7:
			landed = true
			vel.x *= 0.85; vel.z *= 0.85
	elif np.y > fl + 0.15:
		landed = false
	if fl < -1.3 and np.y <= -1.2:
		toast.emit("The helicopter went through the ice... no, into the sea. Towed back to the airfield.")
		reset()
		return
	global_position = np
	# rotors, lights, sound
	rotor_n.rotation.y += rotor * 38.0 * dt
	tail_n.rotation.x += rotor * 160.0 * dt
	var t := Time.get_ticks_msec() / 1000.0
	var pw := cockpit.batt
	lights.nav_l.visible = pw and cockpit.nav
	lights.nav_r.visible = pw and cockpit.nav
	lights.tail.visible = pw and cockpit.nav
	lights.strobe.visible = pw and cockpit.strobe and fmod(t, 1.1) < 0.06
	lights.beacon.visible = pw and cockpit.beacon and fmod(t, 0.9) < 0.3
	landing.visible = pw and cockpit.ldg
	lights.ldg.visible = landing.visible
	synth.heli = rotor
	synth.turbine = cockpit.n1 / 100.0
	synth.load = collective

func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position
	if chase:
		var H := yaw + look
		var el := clampf(0.3 - pitch_in, -0.1, 1.4)
		var D := 16.0
		var ty := p.y + 2.0
		var c := Vector3(p.x - sin(H) * cos(el) * D, ty + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 0.8)
		return Transform3D(Basis.looking_at(Vector3(p.x, ty, p.z) - c, Vector3.UP), c)
	var b := global_basis
	var eye := Vector3(-HeliCockpit.EYE.x, HeliCockpit.EYE.y, -HeliCockpit.EYE.z)
	return Transform3D(b * Basis.from_euler(Vector3(pitch_in, PI + look, 0), EULER_ORDER_YXZ), global_transform * eye)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if cockpit.starting: return "Starting: N1 %d%%" % int(cockpit.n1)
	if not engine and rotor < 0.05: return "Press I for a quick start, or do it yourself: BATT, FUEL, rotor brake off, START, throttle FLY. V: cockpit."
	if engine and not cockpit.throttle_fly: return "Engine at idle. Click the throttle twist grip (or press I) to go to FLY."
	if rotor < 0.95: return "Rotor spooling up: %d%%. Wait for 100%%." % int(rotor * 100)
	if landed: return "Space raises the collective to lift off, Shift lowers it. W/S/A/D cyclic, Q/E pedals."
	var vs := vel.y
	return "Collective %d%% (hover ≈ %d%%)  ·  climb %+.1f m/s  ·  height hold %s (H)  ·  Space/Shift collective, WASD cyclic, Q/E pedals" % [
		int(collective * 100), int(50.0 / maxf(0.5, global_basis.y.y)), vs, "ON" if hover_hold else "off"]

## Into the ground (or anything) at speed: no towing this one away in one piece.
func _kaboom(msg: String) -> void:
	toast.emit(msg + " KABOOM. " + ("It'll be back at the airfield." if occupied else "The helicopter came down without you."))
	exploded.emit(global_position, 1.0, Color(0.85, 0.2, 0.15))
	visible = false
	_wreck_t = 6.0
	vel = Vector3.ZERO
	synth.play("clunk")


class_name Snowmobile
extends Node3D
## A snowmobile: skis in front, a rubber track behind, a two-stroke that screams. Fast on snow and
## ice, hopeless on bare ground. Drives like the cars (thrust, drag, grip, slopes, little jumps)
## but steers with the skis and slides more. Same interface as the boats and aircraft, so main
## treats it like them: F on and off, V for the rider's view or the chase camera.

signal toast(text: String)
signal exit_requested

const TOP_SNOW := 27.0        # m/s, about 97 km/h
const TOP_BARE := 5.0
const ACCEL := 7.0
const WHEELBASE := 1.7

var col: CityCollision
var synth: CarSynth
var cockpit: SnowmobileCockpit
var model: Node3D
var spray: CPUParticles3D
var head_light: SpotLight3D
var head_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var ski_n: Array = []
var colour := 0xc8202a
var home: Transform3D
var home_fuel := Vector3.INF      # (a jerrycan by where it's kept: the glacier tours' hut)

var yaw := 0.0
var v := 0.0
var vs := 0.0
var w := 0.0
var vy := 0.0
var air := false
var pitch := 0.0
var roll := 0.0
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var engine := false
var lights := false
var fuel := 0.9
var occupied := false
var _exit := Vector3.ZERO
var _bump_t := 0.0
var _warn_t := 0.0
var bot := Vector2.INF
var bumps := 0
var why := ""        # tests: (throttle, steer) instead of the keyboard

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

func setup(collision: CityCollision, at: Transform3D, hex := 0xc8202a) -> void:
	col = collision
	colour = hex
	home = at
	synth = CarSynth.new()
	add_child(synth)
	model = Node3D.new()
	add_child(model)
	var body := _mat(colour, 0.35)
	var black := _mat(0x18191b, 0.6)
	var dark := _mat(0x2a2c30, 0.8)
	var steel := _mat(0x9aa0a6, 0.3, 0.8)
	# model space: +Z forward
	_box(model, Vector3(0.62, 0.32, 2.5), Vector3(0, 0.36, -0.55), dark)                    # tunnel over the track
	_box(model, Vector3(0.5, 0.3, 2.2), Vector3(0, 0.2, -0.55), _mat(0x101010, 0.9))         # the track
	for k in 7:
		_box(model, Vector3(0.52, 0.04, 0.06), Vector3(0, 0.05, -1.55 + k * 0.33), black)     # lugs
	_box(model, Vector3(0.7, 0.18, 1.0), Vector3(0, 0.42, 0.75), body)                       # belly
	_box(model, Vector3(0.78, 0.3, 1.1), Vector3(0, 0.7, 0.85), body, Vector3(-0.32, 0, 0))   # hood
	_box(model, Vector3(0.56, 0.2, 0.36), Vector3(0, 0.8, 0.22), black)                      # console
	_box(model, Vector3(0.82, 0.08, 0.5), Vector3(0, 0.62, 1.2), body, Vector3(-0.2, 0, 0))   # nose
	_box(model, Vector3(0.12, 0.08, 0.02), Vector3(-0.22, 0.75, 1.42), _mat(0xf4f4f0, 0.2), Vector3(-0.3, 0, 0))
	head_mat = StandardMaterial3D.new()
	head_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	head_mat.albedo_color = City.hexc(0x888880)
	_box(model, Vector3(0.36, 0.09, 0.03), Vector3(0, 0.72, 1.38), head_mat, Vector3(-0.3, 0, 0))
	# seat and grab handle
	_box(model, Vector3(0.5, 0.18, 1.15), Vector3(0, 0.82, -0.55), black)
	_box(model, Vector3(0.5, 0.05, 0.05), Vector3(0, 0.82, -1.3), steel)
	tail_mat = StandardMaterial3D.new()
	tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tail_mat.albedo_color = City.hexc(0x661111)
	_box(model, Vector3(0.3, 0.06, 0.02), Vector3(0, 0.55, -1.81), tail_mat)
	_box(model, Vector3(0.66, 0.06, 0.25), Vector3(0, 0.45, -1.8), dark, Vector3(0.4, 0, 0))   # snow flap
	# windscreen
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.65, 0.72, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.1
	_box(model, Vector3(0.6, 0.42, 0.01), Vector3(0, 1.14, 0.42), glass, Vector3(-0.45, 0, 0))
	# skis on spindles, which turn with the bars
	for sx in [-1.0, 1.0]:
		var sn := Node3D.new()
		sn.position = Vector3(sx * 0.48, 0.0, 1.05)
		model.add_child(sn)
		ski_n.append(sn)
		_box(sn, Vector3(0.14, 0.04, 1.3), Vector3(0, 0.04, 0), black)
		_box(sn, Vector3(0.14, 0.04, 0.3), Vector3(0, 0.12, 0.72), black, Vector3(-0.6, 0, 0))
		_box(sn, Vector3(0.05, 0.35, 0.05), Vector3(0, 0.22, 0.0), steel)
		_box(model, Vector3(0.42, 0.04, 0.04), Vector3(sx * 0.26, 0.38, 1.05), steel)
	cockpit = SnowmobileCockpit.new()
	cockpit.rotation.y = PI
	model.add_child(cockpit)
	cockpit.setup(self)
	head_light = SpotLight3D.new()
	head_light.position = Vector3(0, 0.75, 1.45)
	head_light.rotation.y = PI
	head_light.rotation.x = -0.12
	head_light.spot_range = 60.0
	head_light.spot_angle = 32.0
	head_light.light_energy = 3.0
	head_light.light_color = Color(1.0, 0.97, 0.88)
	head_light.visible = false
	model.add_child(head_light)
	# snow thrown up behind the track
	spray = CPUParticles3D.new()
	spray.amount = 70
	spray.lifetime = 0.9
	spray.local_coords = false
	spray.emitting = false
	spray.direction = Vector3(0, 0.6, -1)
	spray.spread = 25
	spray.initial_velocity_min = 2.0
	spray.initial_velocity_max = 5.0
	spray.gravity = Vector3(0, -6.0, 0)
	spray.scale_amount_min = 0.5
	spray.scale_amount_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.7))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	spray.color_ramp = fade
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 6
	sm.rings = 3
	var spm := StandardMaterial3D.new()
	spm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spm.vertex_color_use_as_albedo = true
	spm.albedo_color = Color(0.95, 0.97, 1.0)
	sm.material = spm
	spray.mesh = sm
	spray.position = Vector3(0, 0.2, -1.8)
	model.add_child(spray)
	reset()

func reset() -> void:
	global_transform = home
	yaw = home.basis.get_euler().y
	v = 0.0; vs = 0.0; w = 0.0; vy = 0.0; air = false
	var p := global_position
	p.y = City.ground_y(p.x, p.z)
	global_position = p
	_place(0.0)

# ---------- shared vehicle interface ----------
func heading_yaw() -> float: return yaw
func speed_kmh() -> float: return absf(v) * 3.6
func near(p: Vector3, r := 3.0) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < r and absf(p.y - global_position.y) < 3.0

func enter() -> void:
	occupied = true
	synth.active = true

func leave() -> bool:
	if absf(v) > 2.0:
		toast.emit("Stop first")
		return false
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	for o in [side * 1.3, -side * 1.3, Vector3(sin(yaw), 0, cos(yaw)) * -2.6]:
		var q: Vector3 = global_position + o
		if City.in_world(q.x, q.z, 0.3) and not col.hits(q.x, q.z, global_position.y + 0.3, 0.3):
			_exit = q
			occupied = false
			synth.active = false
			throttle = 0.0
			return true
	toast.emit("No room to step off here")
	return false

func exit_point() -> Vector3: return _exit

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	cockpit.active_view = on
	if cam: cockpit.cam = cam

func start_engine() -> void:
	if fuel <= 0.0:
		toast.emit("Out of fuel")
		return
	engine = true
	synth.play("click")
	toast.emit("Two-stroke running. W throttle, S brake, A/D steer")

func key(code: int, pressed: bool) -> bool:
	if not pressed: return false
	match code:
		KEY_I:
			cockpit.press("KEY", 1 if not engine else -1)
			return true
		KEY_L:
			cockpit.press("LIGHTS", 1)
			return true
		KEY_B:
			cockpit.press("HORN", 1)
			return true
		KEY_H:
			cockpit.press("GRIPS", 1)
			return true
		KEY_G:
			if (City.north and City.north.pump_near(global_position.x, global_position.z, 6.0)) or (home_fuel != Vector3.INF and global_position.distance_to(home_fuel) < 12.0):
				fuel = 1.0
				toast.emit("Tank filled")
				synth.play("chime")
			else:
				toast.emit("Find a fuel pump: Huoltoasema, or Fjordbu Bensin" if home_fuel == Vector3.INF else "Fuel's at the glacier tours' hut, where it was parked")
			return true
	return false

## Is there snow or ice under the skis?
func snowy(x: float, z: float) -> bool:
	# (Iceland's ice caps: Vatnajökull and the rest, snow over the ice all year)
	if City.iceland and City.iceland.contains(x, z): return City.iceland.kind_at(x, z) == IcelandLand.I_ICE
	if City.north and City.north.contains(x, z):
		return World.snow_cover(x, z) > 0.35 or City.north.lake_q(x, z) < 1.1
	if City.norway and City.norway.contains(x, z):
		if City.norway.winter_at(x, z) > 0.5: return true
		var l := City.norway.lake_at(x, z)
		if not l.is_empty() and l.frozen: return true
		return City.norway.terrain(x, z) > City.norway._snowline(z)
	return false

func air_temp() -> int:
	var z := global_position.z
	return int(lerpf(-6.0, -22.0, clampf((-z - 400.0) / 1800.0, 0.0, 1.0)))

# ---------- physics ----------
func fly(dt: float) -> void:
	_bump_t -= dt
	_warn_t -= dt
	var th := 0.0
	var br := 0.0
	var st := 0.0
	var inp := Vector2.INF
	if bot != Vector2.INF: inp = bot
	elif occupied: inp = Vector2(Input.get_axis("back", "forward"), Input.get_axis("right", "left"))   # steer: positive = left, like the cars
	if inp != Vector2.INF:
		th = maxf(0.0, inp.x)
		if inp.x < 0.0:
			if v > 0.6: br = 1.0
			else: th = inp.x * 0.5   # reverse, slowly
		st = inp.y
	throttle = move_toward(throttle, th, dt * 3.0) if th >= 0.0 else th
	brake = br
	steer = move_toward(steer, st, dt * 3.5)
	cockpit.update(dt)
	var run := engine and fuel > 0.0
	if not run: throttle = minf(throttle, 0.0) if not engine else throttle
	var p := global_position
	var on_snow := snowy(p.x, p.z)
	var top := TOP_SNOW if on_snow else TOP_BARE
	var push := 0.0
	if run:
		push = ACCEL * throttle * (1.0 - v / top) if throttle >= 0.0 else 3.0 * throttle * (1.0 + v / 4.0)
		fuel = maxf(0.0, fuel - absf(throttle) * dt / 1500.0)
	var drag := 0.15 + absf(v) * 0.012 + v * v * 0.0006
	if not on_snow: drag += 2.5     # skis and track grinding on gravel and tarmac
	var a := push - signf(v) * drag - signf(v) * brake * 9.0
	if absf(v) < 0.3 and absf(push) < drag: a = -v / maxf(dt, 0.001)
	v += a * dt
	if not on_snow and absf(v) > 2.0 and occupied and _warn_t <= 0.0 and run:
		toast.emit("Snowmobiles need snow")
		_warn_t = 6.0
	# steering through the skis; snow lets the tail slide out a little
	var grip := 8.5 if on_snow else 9.0
	var wk := v / WHEELBASE * tan(steer * 0.5)
	if absf(wk * v) > grip: wk *= grip / absf(wk * v)
	w += (wk - w) * minf(1.0, dt * 6.0)
	vs += (-v * w * 0.18 - vs * 2.2) * dt
	var nyaw := yaw + w * dt
	var f := Vector3(sin(nyaw), 0, cos(nyaw))
	var s := Vector3(cos(nyaw), 0, -sin(nyaw))
	var np := p + f * v * dt + s * vs * dt
	var gy := City.ground_y(np.x, np.z)
	var blocked := col.hits(np.x, np.z, maxf(p.y, gy) + 0.45, 0.6) or not City.in_world(np.x, np.z, 0.4)
	if blocked: why = "hit" if col.hits(np.x, np.z, maxf(p.y, gy) + 0.45, 0.6) else "world"
	var frozen := false
	if City.norway:
		var l := City.norway.lake_at(np.x, np.z)
		frozen = not l.is_empty() and l.frozen
	if gy < City.WATER_Y + 0.3 and not frozen and not (City.north and City.north.contains(np.x, np.z) and City.north.lake_q(np.x, np.z) < 1.1):
		blocked = true
		why = "water %.1f" % gy
	if blocked:
		bumps += 1
		if absf(v) > 4.0 and _bump_t <= 0.0:
			toast.emit("Crunch!")
			synth.play("clunk")
			_bump_t = 1.0
		v *= -0.2
		vs = 0.0
		w = 0.0
	else:
		p.x = np.x; p.z = np.z
		yaw = nyaw
	# follow the ground: gravity along the slope, little jumps off crests
	var fs := sin(yaw)
	var fc := cos(yaw)
	var hf := City.ground_y(p.x + fs * 1.3, p.z + fc * 1.3)
	var hr := City.ground_y(p.x - fs * 1.3, p.z - fc * 1.3)
	var hl := City.ground_y(p.x + fc * 0.5, p.z - fs * 0.5)
	var hrt := City.ground_y(p.x - fc * 0.5, p.z + fs * 0.5)
	gy = maxf(City.ground_y(p.x, p.z), (hf + hr) * 0.5)
	if not air: v -= 9.8 * (hf - hr) / 2.6 * dt
	if air or gy < p.y - 0.35:
		vy -= 15.0 * dt
		p.y += vy * dt
		air = true
		if p.y <= gy:
			if vy < -6.0:
				synth.play("clunk")
			p.y = gy; air = false; vy = 0.0
	else:
		var ny := p.y + (gy - p.y) * minf(1.0, dt * 14.0)
		vy = (ny - p.y) / maxf(dt, 0.001)
		p.y = ny
	global_position = p
	pitch += (-atan2(hf - hr, 2.6) - pitch) * minf(1.0, dt * 8.0)
	roll += (atan2(hl - hrt, 1.0) * 0.8 + clampf(v * w, -6, 6) * 0.025 - roll) * minf(1.0, dt * 6.0)
	_place(dt)
	for sn in ski_n: sn.rotation.y = steer * 0.45
	spray.emitting = on_snow and absf(v) > 3.0 and not air
	head_light.visible = lights and engine
	head_mat.albedo_color = City.hexc(0xfff3c4) if lights and engine else City.hexc(0x888880)
	tail_mat.albedo_color = City.hexc(0xff2a1a) if (lights and engine) or brake > 0.0 else City.hexc(0x661111)
	synth.running = run
	synth.rpm = 1600.0 + 7000.0 * absf(throttle) * (0.6 + 0.4 * clampf(absf(v) / top, 0, 1)) if run else 0.0
	synth.load = absf(throttle)
	synth.wind = minf(0.25, absf(v) / TOP_SNOW * 0.2)

func _place(_dt: float) -> void:
	global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position
	if chase:
		var H := yaw + look
		var el := clampf(0.22 - pitch_in, -0.05, 1.4)
		var D := 4.6
		var ty := p.y + 1.25
		var c := Vector3(p.x - sin(H) * cos(el) * D, ty + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 0.6)
		return Transform3D(Basis.looking_at(Vector3(p.x, ty, p.z) - c, Vector3.UP), c)
	var eye := Vector3(-SnowmobileCockpit.EYE.x, SnowmobileCockpit.EYE.y, -SnowmobileCockpit.EYE.z)
	return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in - 0.18, PI + look, 0), EULER_ORDER_YXZ), global_transform * eye)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if not engine: return "Snowmobile: I starts it. W throttle, S brake (reverse when stopped), A/D steer, L light, H heated grips. F gets off."
	if fuel <= 0.0: return "Out of fuel."
	if not snowy(global_position.x, global_position.z): return "No snow here: it will barely move. Find snow or ice."
	return "W throttle, S brake, A/D steer, L light, B horn, H heated grips"

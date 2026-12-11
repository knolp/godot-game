class_name AlienCraft
extends Node3D
## The thing in the hangar at Area FemtioEtt: a disc of liquid-metal hull, 18 m across, with a
## glowing dome and a ring of lights that turns round its rim. It doesn't fly, it is held: wake it
## and it rises on its field and stays where it's put, level, whatever you do; it turns on the
## spot, slides sideways, stops dead when you let go (only a slow drift), and in warp it goes
## many times faster than anything else in the sky, the view tunnelling round you. It can't crash:
## its field pushes it off the ground, the sea and anything built. It hums like a theremin.
##
## W/S forward/back · A/D turn · Q/E slide · Space/Shift rise/sink · X warp · G settle/rise ·
## L the beam · I wake / sleep · V inside / outside.

signal toast(text: String)
signal delivered(counts: Dictionary)    # specimens handed over at Area FemtioEtt

const HOLD := 8                         # how many animals the hold takes

const R_HULL := 9.0
const CRUISE := 70.0             # top speed, m/s
const WARP := 420.0              # in warp
const CLIMB := 30.0
const CEILING := 150000.0

var col: CityCollision
var synth: CarSynth
var cockpit: AlienCockpit
var spawn: Transform3D
var vel := Vector3.ZERO
var yaw := 0.0
var yaw_rate := 0.0
var bank_v := 0.0                # the tilt it shows (it doesn't need to: it does it to be polite)
var pitch_v := 0.0
var charge := 0.0                # 0..1 the field
var powered := false
var landing := true              # settled on the ground (or settling)
var warp := false
var warp_k := 0.0
var beam := false
var cargo := {}                  # species -> how many are aboard
var zone := 0                    # 0 over the Earth's map, 1 in space, 2 over the Moon (space.gd)
var space_basis := Basis.IDENTITY   # in space: which way is "up" (away from where it left)
var look_dir := Vector3.FORWARD     # in space, W flies where you're looking (main sets it)
var on_ground := true
var occupied := false
var _exit := Vector3.ZERO
var _bump_t := 0.0
var bot := {}

var model: Node3D
var hull_mat: ShaderMaterial
var rim: Node3D
var rim_lights: Array = []
var dome_mat: StandardMaterial3D
var core_mat: StandardMaterial3D
var beam_n: MeshInstance3D
var beam_mat: StandardMaterial3D
var beam_light: SpotLight3D
var glow_light: OmniLight3D
var hide_inside: Array = []
var _t := 0.0

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	spawn = at
	synth = CarSynth.new()
	add_child(synth)
	_build()
	cockpit = AlienCockpit.new()
	cockpit.position = Vector3(0, 2.6, 0)   # the eye just over the deck, in the dome
	cockpit.rotation.y = PI          # cabin -Z is the craft's +Z
	model.add_child(cockpit)
	cockpit.setup(self)
	cockpit.visible = false
	reset()

func reset() -> void:
	global_transform = Planet.to_chart(spawn)
	yaw = atan2(global_basis.z.x, global_basis.z.z)
	vel = Vector3.ZERO
	yaw_rate = 0.0
	landing = true
	on_ground = true
	warp = false
	var p := global_position
	p.y = col.floor_y(p.x, p.z, p.y + 1.0)
	global_position = p

# ---------- the model ----------
func _lathe(parent: Node3D, prof: Array, m: Material, segs := 48) -> MeshInstance3D:
	# prof: [radius, height] pairs from the top down
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in prof.size() - 1:
		var a: Vector2 = prof[k]
		var b: Vector2 = prof[k + 1]
		for i in segs:
			var t0 := TAU * i / segs
			var t1 := TAU * (i + 1) / segs
			var p00 := Vector3(cos(t0) * a.x, a.y, sin(t0) * a.x)
			var p01 := Vector3(cos(t1) * a.x, a.y, sin(t1) * a.x)
			var p10 := Vector3(cos(t0) * b.x, b.y, sin(t0) * b.x)
			var p11 := Vector3(cos(t1) * b.x, b.y, sin(t1) * b.x)
			for v in [p00, p01, p11, p00, p11, p10]: st.add_vertex(v)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	parent.add_child(mi)
	return mi

func _build() -> void:
	model = Node3D.new()
	add_child(model)
	hull_mat = ShaderMaterial.new()
	hull_mat.shader = preload("res://shaders/alien_skin.gdshader")
	hull_mat.set_shader_parameter("mode", 0)
	# the hull: a lens, thicker at the middle, a sharp rim; the upper deck rising to the dome
	var y0 := 1.2
	_lathe(model, [Vector2(0.01, y0 + 1.9), Vector2(2.2, y0 + 1.75), Vector2(3.6, y0 + 1.45), Vector2(5.6, y0 + 0.95),
		Vector2(7.6, y0 + 0.45), Vector2(R_HULL, y0 + 0.08), Vector2(R_HULL + 0.15, y0), Vector2(R_HULL, y0 - 0.1),
		Vector2(7.4, y0 - 0.45), Vector2(4.6, y0 - 0.8), Vector2(2.6, y0 - 0.95), Vector2(0.01, y0 - 1.0)], hull_mat)
	# the dome: glassy, lit from inside (hidden when you're in it: the chamber has its own window)
	dome_mat = StandardMaterial3D.new()
	dome_mat.albedo_color = Color(0.3, 0.9, 0.8, 0.4)
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_mat.emission_enabled = true
	dome_mat.emission = Color(0.2, 0.9, 0.75)
	dome_mat.roughness = 0.05
	dome_mat.metallic = 0.3
	var dome := _lathe(model, [Vector2(0.01, y0 + 4.2), Vector2(1.2, y0 + 4.0), Vector2(2.0, y0 + 3.5), Vector2(2.45, y0 + 2.8),
		Vector2(2.6, y0 + 2.1), Vector2(2.6, y0 + 1.7)], dome_mat, 36)
	hide_inside.append(dome)
	# the rim: a band of lights that turns
	rim = Node3D.new()
	rim.position.y = y0
	model.add_child(rim)
	for k in 24:
		var a := TAU * k / 24
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var bulb := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.22; s.height = 0.3; s.radial_segments = 10; s.rings = 5
		bulb.mesh = s
		bulb.material_override = lm
		bulb.position = Vector3(cos(a) * (R_HULL + 0.05), 0, sin(a) * (R_HULL + 0.05))
		rim.add_child(bulb)
		rim_lights.append(lm)
	# underneath: the glowing core ring, and three landing pods
	core_mat = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.3, 1.0, 0.8)
	var core := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.6; tm.outer_radius = 2.2; tm.rings = 48; tm.ring_segments = 8
	core.mesh = tm
	core.material_override = core_mat
	core.position.y = y0 - 0.95
	core.scale = Vector3(1, 0.25, 1)
	model.add_child(core)
	var pod_mat := StandardMaterial3D.new()
	pod_mat.albedo_color = Color(0.5, 0.52, 0.55)
	pod_mat.metallic = 0.9
	pod_mat.roughness = 0.2
	for k in 3:
		var a := TAU * k / 3 + 0.5
		var pod := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.55; sm.height = 0.8; sm.radial_segments = 16; sm.rings = 8
		pod.mesh = sm
		pod.material_override = pod_mat
		pod.position = Vector3(cos(a) * 4.6, 0.3, sin(a) * 4.6)
		model.add_child(pod)
	# the beam: a cone of light down from the core, and a spot to light the ground
	beam_mat = StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(0.4, 1.0, 0.8, 0.12)
	beam_n = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.4; cm.bottom_radius = 7.0; cm.height = 30.0; cm.radial_segments = 24; cm.cap_top = false; cm.cap_bottom = false
	beam_n.mesh = cm
	beam_n.material_override = beam_mat
	beam_n.position.y = y0 - 1.0 - 15.0
	beam_n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(beam_n)
	beam_light = SpotLight3D.new()
	beam_light.light_color = Color(0.5, 1.0, 0.85)
	beam_light.spot_range = 60.0
	beam_light.spot_angle = 18.0
	beam_light.light_energy = 6.0
	beam_light.rotation.x = -PI / 2
	beam_light.position.y = y0 - 1.0
	model.add_child(beam_light)
	glow_light = OmniLight3D.new()
	glow_light.light_color = Color(0.4, 1.0, 0.85)
	glow_light.omni_range = 16.0
	glow_light.position.y = y0 - 2.0
	model.add_child(glow_light)

# ---------- the hold ----------
func cargo_n() -> int:
	var n := 0
	for k in cargo: n += cargo[k]
	return n

## An animal reaches the hold through the beam. False if the hold is full (it drops back down).
func take(sp: String) -> bool:
	if cargo_n() >= HOLD:
		if _bump_t <= 0.0:
			toast.emit("The hold is full. Take them home to Area FemtioEtt.")
			_bump_t = 3.0
		return false
	cargo[sp] = cargo.get(sp, 0) + 1
	var n := cargo_n()
	var a: String = {"sheep": "A sheep", "cow": "A cow", "reindeer": "A reindeer"}.get(sp, "Something")
	toast.emit("%s floats up into the light. %d aboard%s" % [a, n, " · the hold is full" if n >= HOLD else ""])
	synth.play("click")
	return true

## Settled back on its pad in the hangar (or anywhere in the compound) with animals aboard: they're
## taken away.
func _deliver() -> void:
	if cargo.is_empty() or not on_ground or not landing: return
	if Vector2(global_position.x - spawn.origin.x, global_position.z - spawn.origin.z).length() > 55.0: return
	var c := cargo.duplicate()
	cargo.clear()
	delivered.emit(c)

# ---------- what main.gd asks of a vehicle ----------
func heading_yaw() -> float: return yaw
func speed_kmh() -> float: return vel.length() * 3.6
func altitude() -> float:
	if zone == 1: return 9999.0
	return global_position.y - maxf(City.land_y(global_position.x, global_position.z), City.WATER_Y)

func near(p: Vector3, r := 11.0) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < r and absf(p.y - global_position.y) < 5.0

func enter() -> void:
	occupied = true
	synth.active = true
	if not powered: toast.emit("Something like an orb glows in front of you. Touch it (or press I).")

func leave() -> bool:
	if not on_ground or vel.length() > 1.0:
		toast.emit("Settle it on the ground first (G)")
		return false
	occupied = false
	synth.active = false
	_exit = global_transform * Vector3(-R_HULL - 2.0, 0, 0)
	_exit.y = col.floor_y(_exit.x, _exit.z, global_position.y + 2.0)
	return true

func exit_point() -> Vector3: return _exit

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	for e in hide_inside: e.visible = not on
	cockpit.visible = on
	cockpit.active_view = on
	if cam: cockpit.cam = cam
	cockpit.attach_view(on, cam)

func toggle_power() -> void:
	if powered and not on_ground:
		toast.emit("It won't sleep in the air. Settle it first (G).")
		return
	powered = not powered
	toast.emit("It wakes. The hum rises through you." if powered else "It sleeps.")
	if not powered: warp = false

func toggle_land() -> void:
	if not powered: return
	landing = not landing
	if not landing: on_ground = false
	toast.emit("Settling…" if landing else "Rising")

func toggle_warp() -> void:
	if not powered or on_ground:
		toast.emit("Rise first: Space or G lifts it off the ground.")
		return
	warp = not warp
	toast.emit("WARP" if warp else "Out of warp")

func chime() -> void:
	synth.play("click")

func key(code: int, pressed: bool) -> bool:
	if not pressed: return code in [KEY_Q, KEY_E]
	match code:
		KEY_I: cockpit.press("POWER", 1)
		KEY_G: cockpit.press("LAND", 1)
		KEY_X: cockpit.press("WARP", 1)
		KEY_L: cockpit.press("LIGHTS", 1)
		KEY_Q, KEY_E: pass
		_: return false
	return true

# ---------- flight: it is held, not flown ----------
## The planet's chart moved (planet.gd): carry it across, keeping its own heading.
func planet_move(D: Transform3D) -> void:
	global_transform = D * global_transform
	vel = D.basis * vel
	yaw += atan2(-D.basis.x.z, D.basis.x.x)

func fly(dt: float) -> void:
	_t += dt
	_bump_t -= dt
	charge = move_toward(charge, 1.0 if powered else 0.0, dt * (0.5 if powered else 0.3))
	warp_k = move_toward(warp_k, 1.0 if warp else 0.0, dt * (0.6 if warp else 1.2))
	var fwd_in := 0.0
	var turn := 0.0
	var side := 0.0
	var up := 0.0
	if not bot.is_empty():
		fwd_in = bot.get("f", 0.0); turn = bot.get("t", 0.0); side = bot.get("s", 0.0); up = bot.get("u", 0.0)
	elif occupied:
		fwd_in = Input.get_axis("back", "forward")
		turn = Input.get_axis("right", "left")
		if Input.is_physical_key_pressed(KEY_E): side += 1
		if Input.is_physical_key_pressed(KEY_Q): side -= 1
		up = (1.0 if Input.is_action_pressed("jump") else 0.0) - (1.0 if Input.is_action_pressed("run") else 0.0)
	# settled and asked to rise (Space): it lifts off, no need to find G first
	if powered and charge >= 0.6 and landing and on_ground and up > 0.5: toggle_land()
	var pos := global_position
	if zone == 1:
		_fly_space(dt, fwd_in, turn, side, up)
		return
	var floor_y := col.floor_y(pos.x, pos.z, pos.y + 1.0)
	var ground := maxf(City.ground_y(pos.x, pos.z), maxf(floor_y, City.WATER_Y))
	if charge < 0.6 or on_ground and landing:
		# asleep (or sitting): it rests on its pods
		vel = vel.move_toward(Vector3.ZERO, dt * 8.0)
		pos.y = move_toward(pos.y, ground, dt * 2.0) if pos.y > ground else ground
		on_ground = pos.y <= ground + 0.05
		if not on_ground and charge < 0.6: vel.y -= 9.8 * dt
		yaw_rate = 0.0
	else:
		# in warp it goes faster the higher it is (the thinner the air): round the world in minutes
		var top := (WARP * clampf(1.0 + (pos.y - ground) / 2500.0, 1.0, 7.0)) if warp_k > 0.5 else CRUISE
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var want := (fwd * fwd_in - right * side) * top * lerpf(1.0, 1.0, warp_k)
		# up and down go faster the higher it is (the thin air again): from 20 km to the ground in
		# about half a minute, gently over the last few hundred metres
		var agl_k := clampf((pos.y - ground) / 300.0, 1.0, 60.0)
		var want_y := up * CLIMB * (1.0 + 3.0 * warp_k) * (agl_k if up < 0.0 else sqrt(agl_k))
		if landing:
			want_y = clampf((ground - pos.y) * 1.2, -maxf(6.0, (pos.y - ground) * 0.5), 6.0)
			want *= 0.3
		# inertial dampers: it goes where it's told, briskly, and stops dead when let go
		var acc := 30.0 + 160.0 * warp_k
		var vh := Vector3(vel.x, 0, vel.z).move_toward(want, acc * dt)
		vel = Vector3(vh.x, move_toward(vel.y, want_y, 40.0 * dt * maxf(1.0, agl_k * 0.5)), vh.z)
		yaw_rate = move_toward(yaw_rate, turn * (1.4 - 0.9 * warp_k), dt * 4.0)
		yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
		# its field keeps it off things: a cushion over the ground and the sea, and a push away from
		# anything built
		var clear := 2.2 if not landing else 0.0
		if pos.y + vel.y * dt < ground + clear and not landing:
			vel.y = maxf(vel.y, (ground + clear - pos.y) * 4.0)
		if not landing and pos.y > ground + 0.5: on_ground = false
		if landing and pos.y <= ground + 0.08:
			on_ground = true
			vel = Vector3.ZERO
			_deliver()
			pos.y = ground
	# the ceiling: a long way up (high enough to see the whole planet)
	if pos.y > CEILING:
		vel.y = minf(vel.y, 0.0)
		if _bump_t <= 0.0:
			toast.emit("The air gives out: it will climb no higher.")
			_bump_t = 4.0
	var np := pos + vel * dt
	# anything built in the way: the field pushes it back, no crash
	if not on_ground and _blocked(np) and not _blocked(pos):
		vel = -vel * 0.3
		np = pos
		if _bump_t <= 0.0:
			toast.emit("Its field shrugs off the obstacle.")
			_bump_t = 2.0
	if on_ground and landing: np.y = maxf(np.y, ground)
	# the tilt it shows: leaning into its motion, a slow bob when hovering
	var local_v := Vector3(vel.dot(Vector3(cos(yaw), 0, -sin(yaw))), 0, vel.dot(Vector3(sin(yaw), 0, cos(yaw))))
	bank_v = lerpf(bank_v, clampf(local_v.x / 80.0, -0.25, 0.25) + clampf(yaw_rate * 0.15, -0.15, 0.15), minf(1.0, dt * 3.0))
	pitch_v = lerpf(pitch_v, clampf(local_v.z / 120.0, -0.18, 0.18), minf(1.0, dt * 3.0))
	var bob := 0.0 if on_ground else sin(_t * 1.3) * 0.15 * charge
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch_v) * Basis(Vector3.BACK, bank_v), np + Vector3(0, bob, 0))
	_animate(dt)

## In space: no ground, no edge, no air; it flies relative to space_basis (its "up" when it
## left), a good deal faster, and faster still in warp.
func _fly_space(dt: float, fwd_in: float, turn: float, side: float, up: float) -> void:
	on_ground = false
	landing = false
	var B := space_basis
	var top := (WARP * 3.0) if warp_k > 0.5 else CRUISE * 3.0
	var fwd := B * Vector3(sin(yaw), 0, cos(yaw))
	var right := B * Vector3(cos(yaw), 0, -sin(yaw))
	var upv := B * Vector3.UP
	# point and go: W/S along where you look, A/D still turn it, Q/E slide, Space/Shift up/down
	var want := (look_dir.normalized() * fwd_in - right * side) * top + upv * up * CLIMB * 4.0 * (1.0 + 3.0 * warp_k)
	vel = vel.move_toward(want, (40.0 + 400.0 * warp_k) * dt)
	yaw_rate = move_toward(yaw_rate, turn * (1.4 - 0.9 * warp_k), dt * 4.0)
	yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
	bank_v = lerpf(bank_v, clampf(yaw_rate * 0.15, -0.15, 0.15), minf(1.0, dt * 3.0))
	global_transform = Transform3D(B * Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, bank_v), global_position + vel * dt)
	_animate(dt)

func _animate(dt: float) -> void:
	var p := charge
	rim.rotation.y += dt * (0.3 + 2.5 * p + 6.0 * warp_k)
	for k in rim_lights.size():
		var lm: StandardMaterial3D = rim_lights[k]
		var wave := 0.5 + 0.5 * sin(_t * (2.0 + 6.0 * warp_k) - k * 0.6)
		lm.albedo_color = Color(0.2, 0.25, 0.3).lerp(Color(0.3, 1.0, 0.8).lerp(Color(0.8, 0.4, 1.0), warp_k), p * (0.4 + 0.6 * wave))
	core_mat.albedo_color = Color(0.1, 0.12, 0.14).lerp(Color(0.3, 1.0, 0.8).lerp(Color(0.8, 0.4, 1.0), warp_k), p)
	dome_mat.emission_energy_multiplier = 0.1 + 0.9 * p
	hull_mat.set_shader_parameter("power", 0.3 + 0.7 * p)
	beam_n.visible = beam and p > 0.5
	beam_light.visible = beam and p > 0.5
	beam_mat.albedo_color.a = 0.08 + 0.05 * sin(_t * 3.0)
	glow_light.light_energy = 1.5 * p
	cockpit.update(dt)
	synth.alien = p * (0.6 + 0.4 * warp_k)
	synth.alien_pitch = clampf(vel.length() / CRUISE, 0.0, 1.0) * 0.8 + warp_k * 1.2
	synth.wind = minf(0.3, vel.length() / 400.0)

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var B := space_basis if zone == 1 else Basis.IDENTITY
	var p := global_position + B * Vector3(0, 2.5, 0)
	if chase:
		var H := yaw + look
		var el := clampf(0.3 - pitch_in, -0.1, 1.4)
		var D := 34.0
		var o := B * Vector3(-sin(H) * cos(el) * D, sin(el) * D, -cos(H) * cos(el) * D)
		var c := p + o
		if zone != 1: c.y = maxf(c.y, City.ground_y(c.x, c.z) + 1.0)
		return Transform3D(Basis.looking_at(p - c, B * Vector3.UP), c)
	var eye := cockpit.global_transform * AlienCockpit.EYE
	return Transform3D(cockpit.global_basis * Basis.from_euler(Vector3(pitch_in, look, 0), EULER_ORDER_YXZ), eye)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  touch (click)"
	if not powered: return "It's asleep. I (or the orb) wakes it. V: go inside."
	if charge < 0.6: return "It's waking…"
	if on_ground and landing: return "Space or G rises · I sleeps"
	if cargo_n() > 0: return "Hold %d/%d · settle (G) back at Area FemtioEtt to hand them over · L beam" % [cargo_n(), HOLD]
	return "W/S forward/back · A/D turn · Q/E slide · Space/Shift rise/sink · X warp · G settle · L beam (low over animals)"

## Whether the hull, at p, would be inside anything built: the rim's reach round, checked from
## just over the pods to the top of the dome.
func _blocked(p: Vector3) -> bool:
	return col.hits(p.x, p.z, p.y + 0.4, R_HULL * 0.6) or col.hits(p.x, p.z, p.y + 2.6, R_HULL * 0.6)

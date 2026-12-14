class_name Demon
extends Node3D
## The Demon Heart (found in Svartholet's circle). Hold it and it beats in your hand; click and it
## takes you: for a minute you are the demon. Horns, burning eyes, black claws (left mouse rakes
## whatever's in front of you), and wings.
##
## Flying is meant to be easy. Space beats the wings: one beat throws you up off the ground, hold
## it and you keep climbing. Let go and you glide, sinking slowly, going wherever you look: W for
## speed, look down to dive (and pick up a lot of it), look up to trade it for height. A/D slide
## you sideways. Land by flying into the ground; walls just stop you.
## When the minute's up the wings wither: in the air, you fall (you've still a parachute), and the
## Heart has to beat itself back to life for a minute before it'll take you again.

signal toast(text: String)

const DURATION := 60.0
const RECHARGE := 60.0
var active := false
var t_left := 0.0
var recharge := 0.0
var flying := false
var vel := Vector3.ZERO
var col: CityCollision
var synth: CarSynth
var veil: ColorRect
var _flap_t := 0.0
var _beat_t := 0.0
var _vk := 0.0

func setup(collision: CityCollision, layer: CanvasLayer) -> void:
	col = collision
	synth = CarSynth.new()
	add_child(synth)
	veil = ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float k = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float v = smoothstep(0.55, 1.45, length(p));
	COLOR = vec4(0.45, 0.0, 0.02, v * 0.75 * k);
}"""
	m.shader = sh
	veil.material = m
	veil.visible = false
	layer.add_child(veil)

func ready_to_use() -> bool: return not active and recharge <= 0.0

## The Heart takes you.
func begin() -> void:
	active = true
	t_left = DURATION
	flying = false
	synth.active = true
	synth.play("roar")
	veil.visible = true

func end() -> void:
	active = false
	flying = false
	recharge = RECHARGE
	synth.play("thunk")

## Each frame, whatever the state (timers, the veil, the heartbeat while you hold it).
func tick(dt: float, holding: bool) -> void:
	if active:
		t_left -= dt
		_vk = 0.55 + 0.15 * sin(t_left * 6.0) if t_left > 10.0 else 0.55 + 0.4 * absf(sin(t_left * 9.0))
		(veil.material as ShaderMaterial).set_shader_parameter("k", _vk)
	else:
		recharge = maxf(0.0, recharge - dt)
		_vk = maxf(0.0, _vk - dt)
		(veil.material as ShaderMaterial).set_shader_parameter("k", _vk)
		veil.visible = _vk > 0.0
		if holding:
			# the heartbeat: slow when it's ready, faint while it gathers itself again
			_beat_t -= dt
			if _beat_t <= 0.0:
				_beat_t = 0.9 if recharge <= 0.0 else 1.6
				synth.active = true
				synth.play("thunk")
	if not active and not holding and _beat_t < -3.0: synth.active = false

## Off the ground: a beat of the wings throws you up.
func take_off(p: Vector3, v: Vector3) -> void:
	flying = true
	vel = Vector3(v.x, 9.5, v.z)
	_flap_t = 0.0
	synth.play("flap")

## In the air: look is where the camera points, f/s are W/S and A/D, beating is Space held.
## Returns the new position; flying turns false when you've landed.
func fly(dt: float, p: Vector3, look: Vector3, f: float, s: float, beating: bool) -> Vector3:
	var fwd := Vector3(look.x, 0, look.z).normalized()
	var right := fwd.cross(Vector3.UP)
	var pitch := asin(clampf(look.y, -1.0, 1.0))
	# where the wings want to take you: along the look, faster with W, diving if you look down
	var speed := 9.0 + 14.0 * maxf(f, 0.0) - 6.0 * maxf(-f, 0.0)
	var want := fwd * speed + right * s * 7.0
	var sink := -2.2
	if pitch < -0.15:
		# a dive: the steeper, the faster
		var dk := clampf((-pitch - 0.15) / 1.0, 0.0, 1.0)
		want = (fwd * cos(-pitch) - Vector3.UP * sin(-pitch)).normalized() * lerpf(speed, 48.0, dk) + right * s * 7.0
		sink = want.y
	elif pitch > 0.25 and Vector2(vel.x, vel.z).length() > 14.0:
		# pull up out of speed: it carries you up
		sink = minf(12.0, (Vector2(vel.x, vel.z).length() - 12.0) * 0.5 * clampf(pitch, 0.0, 1.0))
	if beating:
		sink = 9.0
		_flap_t -= dt
		if _flap_t <= 0.0:
			_flap_t = 0.32
			synth.play("flap")
	want.y = sink
	vel = vel.lerp(want, minf(1.0, dt * (2.2 if beating else 1.6)))
	var np := p + vel * dt
	# walls stop you (you slide along them), the ground or a roof lands you
	if col.hits(np.x, np.z, np.y + 0.4, 0.4):
		if not col.hits(np.x, p.z, np.y + 0.4, 0.4): np.z = p.z
		elif not col.hits(p.x, np.z, np.y + 0.4, 0.4): np.x = p.x
		else: np = Vector3(p.x, np.y, p.z)
		vel *= 0.6
	var fl := col.floor_y(np.x, np.z, maxf(p.y, np.y) + 0.3)
	if np.y <= fl and vel.y <= 0.5:
		np.y = fl
		flying = false
		synth.play("thunk")
	return np

## The bottom line's text, while you're the demon.
func hint() -> String:
	var tl := "%d s" % ceili(t_left)
	if flying: return "Demon · %s · Space: beat the wings (hold to climb) · W faster · look down to dive, up to climb · A/D slide · left mouse: claws" % tl
	return "Demon · %s · Space: take to the air · left mouse: claws" % tl

## The Heart itself: a dark, glistening lump with burning cracks across it, about fist-sized.
static func heart_model() -> Node3D:
	var r := Node3D.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.02, 0.03)
	m.roughness = 0.25
	m.metallic = 0.1
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(1.0, 0.35, 0.05)
	g.emission_enabled = true
	g.emission = Color(1.0, 0.3, 0.0)
	g.emission_energy_multiplier = 3.0
	for e in [[Vector3(-0.025, 0.02, 0), 0.045], [Vector3(0.025, 0.02, 0), 0.045], [Vector3(0, -0.02, 0), 0.05]]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = e[1]; sm.height = e[1] * 2.0; sm.radial_segments = 12; sm.rings = 6
		mi.mesh = sm
		mi.material_override = m
		mi.position = e[0]
		r.add_child(mi)
	for k in 5:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.006, 0.05, 0.006)
		mi.mesh = bm
		mi.material_override = g
		var a := k * 1.3
		mi.position = Vector3(cos(a) * 0.045, 0.0 + sin(k * 2.1) * 0.02, sin(a) * 0.045)
		mi.rotation = Vector3(sin(k) * 0.8, a, cos(k) * 0.6)
		r.add_child(mi)
	for k in 2:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.008; cm.bottom_radius = 0.012; cm.height = 0.04
		mi.mesh = cm
		mi.material_override = m
		mi.position = Vector3(-0.012 + k * 0.024, 0.07, 0)
		r.add_child(mi)
	r.scale = Vector3.ONE * 1.6
	return r

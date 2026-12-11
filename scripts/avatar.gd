class_name Avatar
extends Node3D
## You, seen from outside (V on foot): a figure in a jacket, jeans and trainers, walking, running,
## jumping, crouching, swimming and web-swinging, animated by hand from how you're moving.
## The origin is between the feet.

var limbs := {}
var hips: Node3D
var torso: Node3D
var head: Node3D
var facing := 0.0                  # which way the body points (vehicle-style yaw: forward sin, cos)
var _phase := 0.0
var _lean := 0.0
var _air := 0.0

const JACKET := Color(0.16, 0.28, 0.5)
const JEANS := Color(0.17, 0.2, 0.3)
const SKIN := Color(0.86, 0.68, 0.55)
const HAIR := Color(0.25, 0.17, 0.1)
const SHOE := Color(0.92, 0.92, 0.9)

func _init() -> void:
	_build()

func _m(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

func _pivot(parent: Node3D, nm: String, at: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = at
	parent.add_child(p)
	limbs[nm] = p
	return p

func _build() -> void:
	var jacket := _m(JACKET)
	var jeans := _m(JEANS)
	var skin := _m(SKIN)
	var hair := _m(HAIR)
	var shoe := _m(SHOE)
	var dark := _m(Color(0.1, 0.1, 0.12))
	hips = Node3D.new()
	hips.position = Vector3(0, 0.95, 0)
	add_child(hips)
	_box(hips, Vector3(0.36, 0.16, 0.22), Vector3(0, 0.0, 0), jeans)
	torso = Node3D.new()
	torso.position = Vector3(0, 0.08, 0)
	hips.add_child(torso)
	_box(torso, Vector3(0.42, 0.56, 0.25), Vector3(0, 0.3, 0), jacket)
	_box(torso, Vector3(0.2, 0.36, 0.02), Vector3(0, 0.32, 0.13), _m(Color(0.85, 0.85, 0.82)))   # the T-shirt in the open jacket
	_box(torso, Vector3(0.3, 0.12, 0.1), Vector3(0, 0.56, -0.14), jacket)                       # the hood
	head = Node3D.new()
	head.position = Vector3(0, 0.62, 0)
	torso.add_child(head)
	_box(head, Vector3(0.1, 0.1, 0.1), Vector3(0, 0.04, 0), skin)
	_box(head, Vector3(0.22, 0.25, 0.24), Vector3(0, 0.2, 0.01), skin)
	_box(head, Vector3(0.24, 0.09, 0.26), Vector3(0, 0.33, -0.005), hair)
	_box(head, Vector3(0.24, 0.16, 0.06), Vector3(0, 0.25, -0.11), hair)
	for ex in [-0.055, 0.055]:
		_box(head, Vector3(0.035, 0.035, 0.01), Vector3(ex, 0.23, 0.13), dark)
	for sx in [-1.0, 1.0]:
		var side := "l" if sx > 0 else "r"
		var arm := _pivot(torso, "arm_" + side, Vector3(0.26 * sx, 0.52, 0))
		_box(arm, Vector3(0.12, 0.32, 0.13), Vector3(0, -0.15, 0), jacket)
		var fore := _pivot(arm, "fore_" + side, Vector3(0, -0.3, 0))
		_box(fore, Vector3(0.11, 0.28, 0.12), Vector3(0, -0.13, 0), jacket)
		_box(fore, Vector3(0.09, 0.1, 0.1), Vector3(0, -0.31, 0), skin)
		var thigh := _pivot(hips, "thigh_" + side, Vector3(0.1 * sx, -0.04, 0))
		_box(thigh, Vector3(0.16, 0.44, 0.17), Vector3(0, -0.22, 0), jeans)
		var shin := _pivot(thigh, "shin_" + side, Vector3(0, -0.44, 0))
		_box(shin, Vector3(0.14, 0.42, 0.15), Vector3(0, -0.21, 0), jeans)
		_box(shin, Vector3(0.13, 0.09, 0.28), Vector3(0, -0.45, 0.05), shoe)
	for c in find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Pose from the motion: horizontal velocity v (m/s), on the ground or not, crouching, swimming,
## or swinging (then rope is the direction up the web, in world space).
func animate(dt: float, pos: Vector3, v: Vector3, ground: bool, crouch: bool, swim: bool, rope := Vector3.ZERO) -> void:
	global_position = pos
	var hv := Vector2(v.x, v.z)
	var sp := hv.length()
	if sp > 0.6: facing = lerp_angle(facing, atan2(v.x, v.z), minf(1.0, dt * 10.0))
	var want := {}
	var tor := Vector3.ZERO
	var hip_y := 0.95
	var body_pitch := 0.0
	_air = move_toward(_air, 0.0 if ground else 1.0, dt * 6.0)
	if rope != Vector3.ZERO:
		# on the web: one arm up the line, legs together, the body hanging along it
		want = {"arm_r": Vector3(-2.9, 0, -0.15), "fore_r": Vector3(0, 0, 0), "arm_l": Vector3(-0.6, 0, 0.5), "fore_l": Vector3(-1.2, 0, 0),
			"thigh_l": Vector3(0.25, 0, 0.05), "thigh_r": Vector3(-0.35, 0, -0.05), "shin_l": Vector3(0.6, 0, 0), "shin_r": Vector3(0.3, 0, 0)}
		var local := rope.normalized()
		body_pitch = clampf(atan2(Vector2(local.x, local.z).dot(Vector2(sin(facing), cos(facing))), local.y), -1.3, 1.3)
	elif swim:
		_phase += dt * (2.0 + sp * 1.5)
		var s := sin(_phase)
		want = {"arm_l": Vector3(-1.6 + 1.4 * s, 0, 0.2), "arm_r": Vector3(-1.6 - 1.4 * s, 0, -0.2), "fore_l": Vector3(-0.3, 0, 0), "fore_r": Vector3(-0.3, 0, 0),
			"thigh_l": Vector3(0.3 * s, 0, 0), "thigh_r": Vector3(-0.3 * s, 0, 0), "shin_l": Vector3(0.4, 0, 0), "shin_r": Vector3(0.4, 0, 0)}
		body_pitch = 1.2
		hip_y = 0.95
	elif not ground:
		want = {"arm_l": Vector3(-0.4, 0, 0.9), "arm_r": Vector3(-0.4, 0, -0.9), "fore_l": Vector3(-0.8, 0, 0), "fore_r": Vector3(-0.8, 0, 0),
			"thigh_l": Vector3(-0.9, 0, 0.05), "thigh_r": Vector3(-0.2, 0, -0.05), "shin_l": Vector3(1.3, 0, 0), "shin_r": Vector3(0.6, 0, 0)}
	else:
		# walking and running: legs and arms swinging against each other, faster and wider with speed
		var run := clampf((sp - 4.5) / 4.0, 0.0, 1.0)
		_phase += dt * sp * lerpf(2.3, 1.45, run)
		var s := sin(_phase)
		var amp := clampf(sp / 4.2, 0.0, 1.0) * lerpf(0.55, 0.9, run)
		var knee := clampf(sp / 4.2, 0.0, 1.0) * lerpf(0.5, 1.4, run)
		want = {"thigh_l": Vector3(-s * amp, 0, 0.03), "thigh_r": Vector3(s * amp, 0, -0.03),
			"shin_l": Vector3(maxf(0.0, -cos(_phase)) * knee + 0.05, 0, 0), "shin_r": Vector3(maxf(0.0, cos(_phase)) * knee + 0.05, 0, 0),
			"arm_l": Vector3(s * amp * 0.9, 0, 0.08), "arm_r": Vector3(-s * amp * 0.9, 0, -0.08),
			"fore_l": Vector3(-0.25 - run * 1.1, 0, 0), "fore_r": Vector3(-0.25 - run * 1.1, 0, 0)}
		tor = Vector3(0.08 + run * 0.2, sin(_phase) * 0.06 * amp, 0)
		hip_y = 0.95 - absf(cos(_phase)) * 0.04 * amp
		if crouch:
			want["thigh_l"] = Vector3(-1.2 - s * amp * 0.3, 0, 0.1)
			want["thigh_r"] = Vector3(-1.2 + s * amp * 0.3, 0, -0.1)
			want["shin_l"] = Vector3(1.6, 0, 0)
			want["shin_r"] = Vector3(1.6, 0, 0)
			tor = Vector3(0.35, 0, 0)
			hip_y = 0.62
		if sp < 0.3:
			# standing: breathing
			_phase = 0.0
			tor = Vector3(0.02 + 0.015 * sin(Time.get_ticks_msec() * 0.002), 0, 0)
	for k in limbs:
		var l: Node3D = limbs[k]
		l.rotation = l.rotation.lerp(want.get(k, Vector3.ZERO), minf(1.0, dt * 12.0))
	torso.rotation = torso.rotation.lerp(tor, minf(1.0, dt * 8.0))
	hips.position.y = lerpf(hips.position.y, hip_y, minf(1.0, dt * 10.0))
	_lean = lerpf(_lean, body_pitch, minf(1.0, dt * 6.0))
	global_basis = Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, _lean)

## Where the right hand is (the web comes from there).
func hand() -> Vector3:
	var f: Node3D = limbs["fore_r"]
	return f.global_transform * Vector3(0, -0.32, 0)

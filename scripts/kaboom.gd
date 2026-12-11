class_name Kaboom
extends Node3D
## An aircraft meeting the ground at speed: a white flash, a fireball boiling up and rolling over
## into black smoke, a shock ring racing out across the ground, burning debris thrown out on
## arcs and trailing smoke, the wreck burning on for a while under a column of smoke, and a
## scorched patch left behind. The boom arrives late from far off (sound is slow), and shakes the
## camera if you're close (Kaboom.shake).
##
## Everything is in this node's own frame, so the planet can carry it when the chart moves.

static var live: Array = []          # the explosions still going, for the camera shake

var size := 1.0
var age := 0.0
var _fire: Array = []                # fireball puffs: {mi, mat, v, r0, r1, t0, life}
var _smoke: Array = []               # smoke puffs: {mi, mat, v, r0, r1, t0, life}
var _debris: Array = []              # {node, v, w, smoking, t}
var _flash: OmniLight3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _burn: MeshInstance3D
var _burn_light: OmniLight3D
var _scorch: MeshInstance3D
var _smoke_t := 0.0
var _boom_at := 0.0
var _boomed := false
var _rng := RandomNumberGenerator.new()
const BURN := 14.0                   # how long the wreck burns
const LIFE := 32.0

static var PUFF: ShaderMaterial
static var _sphere: SphereMesh
static var _cube: BoxMesh
static var _boom_wav: AudioStreamWAV

## Set one off at p (in the parent's frame). s scales it (1 for a light aircraft, 3 for a jumbo);
## tint colours the debris (the aircraft's paint). listener: where the sound's heard from.
static func spawn(parent: Node, p: Vector3, s: float, tint: Color, listener: Vector3) -> Kaboom:
	var k := Kaboom.new()
	k.size = s
	parent.add_child(k)
	k.global_position = p
	k._build(tint, p.distance_to(listener))
	live.append(k)
	return k

## How hard the camera at p shakes from all the explosions going (0..1).
static func shake(p: Vector3) -> float:
	var s := 0.0
	for k in live:
		if not is_instance_valid(k): continue
		var d: float = (k as Kaboom).global_position.distance_to(p)
		var arrive: float = d / 340.0
		var a: float = k.age - arrive
		if a < 0.0: continue
		s += clampf(k.size * 120.0 / maxf(d, 20.0), 0.0, 1.0) * exp(-a * 2.2)
	return minf(s, 1.0)

func _mat(col: Color, emit: float, alpha: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = Color(col.r, col.g, col.b)
		m.emission_energy_multiplier = emit
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	return m

## A puff of fire (emit > 0) or smoke (colour col), one ball of the shared puff shader.
static func puff_mat() -> ShaderMaterial:
	if PUFF == null:
		PUFF = ShaderMaterial.new()
		PUFF.shader = preload("res://shaders/puff.gdshader")
	return PUFF

static func sphere() -> SphereMesh:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 14
		_sphere.rings = 8
		_cube = BoxMesh.new()
	return _sphere

func _puff(list: Array, col: Color, emit: float, v: Vector3, r0: float, r1: float, life: float, at := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = sphere()
	mi.material_override = puff_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = Vector3.ONE * r0
	mi.set_instance_shader_parameter("heat", 1.0 if emit > 0.0 else 0.0)
	mi.set_instance_shader_parameter("alpha", 0.0 if emit <= 0.0 else 1.0)
	mi.set_instance_shader_parameter("seed", _rng.randf() * 10.0)
	mi.set_instance_shader_parameter("col", col)
	add_child(mi)
	list.append({"mi": mi, "v": v, "r0": r0, "r1": r1, "t0": age, "life": life, "col": col})

func _build(tint: Color, dist: float) -> void:
	_rng.randomize()
	sphere()
	var s := size
	# the flash
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.75, 0.4)
	_flash.light_energy = 16.0
	_flash.omni_range = 90.0 * s
	_flash.position = Vector3(0, 4.0 * s, 0)
	add_child(_flash)
	# the fireball: a cluster of hot puffs that swell, rise and cool
	for i in int(16 * sqrt(s)) + 6:
		var d := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.05, 1.0), _rng.randf_range(-1, 1)).normalized()
		_puff(_fire, Color(1.0, 0.85, 0.45), 4.0, d * _rng.randf_range(10, 26) * sqrt(s) + Vector3(0, 10 * s, 0),
			1.5 * s, _rng.randf_range(10, 18) * s, _rng.randf_range(1.6, 2.8), d * 3.0 * s)
	# and a column punching up out of the middle (the mushroom's stem)
	for i in 4:
		_puff(_fire, Color(1.0, 0.8, 0.4), 4.0, Vector3(0, (22 + i * 6) * s, 0), 2.0 * s, (9 - i) * s, 2.4 + i * 0.3, Vector3(0, 2.0 * s, 0))
	# the shock ring across the ground
	_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.92
	tor.outer_radius = 1.0
	tor.rings = 32
	tor.ring_segments = 6
	_ring.mesh = tor
	_ring_mat = _mat(Color(0.95, 0.9, 0.8, 0.6), 0.0, true)
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3(0, 0.5, 0)
	_ring.scale = Vector3(1, 0.3, 1)
	add_child(_ring)
	# debris: chunks of airframe in its paint and bare metal, some of them on fire
	for i in int(14 * sqrt(s)) + 6:
		var mi := MeshInstance3D.new()
		mi.mesh = _cube
		mi.material_override = _mat(tint.darkened(_rng.randf() * 0.5) if _rng.randf() < 0.5 else Color(0.35, 0.36, 0.38), 0.0, false)
		var sz := Vector3(_rng.randf_range(0.3, 1.6), _rng.randf_range(0.1, 0.6), _rng.randf_range(0.3, 2.0)) * sqrt(s)
		mi.scale = sz
		mi.position = Vector3(0, 1.0, 0)
		add_child(mi)
		var d := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.35, 1.3), _rng.randf_range(-1, 1)).normalized()
		_debris.append({"node": mi, "v": d * _rng.randf_range(18, 46) * pow(s, 0.35), "w": Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9), _rng.randf_range(-9, 9)),
			"smoking": _rng.randf() < 0.45, "t": 0.0, "rest": false, "half": sz.y * 0.5})
	# the wreck burning on
	_burn = MeshInstance3D.new()
	_burn.mesh = _sphere
	_burn.material_override = puff_mat()
	_burn.set_instance_shader_parameter("heat", 0.85)
	_burn.set_instance_shader_parameter("alpha", 0.9)
	_burn.set_instance_shader_parameter("seed", 3.0)
	_burn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_burn.scale = Vector3(4.0, 3.0, 4.0) * s
	_burn.visible = false
	add_child(_burn)
	_burn_light = OmniLight3D.new()
	_burn_light.light_color = Color(1.0, 0.55, 0.2)
	_burn_light.light_energy = 0.0
	_burn_light.omni_range = 30.0 * s
	_burn_light.position = Vector3(0, 3.0 * s, 0)
	add_child(_burn_light)
	# the scorched ground
	_scorch = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.06
	cyl.radial_segments = 20
	_scorch.mesh = cyl
	_scorch.material_override = _mat(Color(0.05, 0.045, 0.04), 0.0, false)
	_scorch.scale = Vector3(9.0 * s, 1.0, 9.0 * s)
	_scorch.position = Vector3(0, 0.08, 0)
	_scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_scorch)
	# the sound: it gets here at the speed of sound
	_boom_at = dist / 340.0

func _process(dt: float) -> void:
	age += dt
	var s := size
	if not _boomed and age >= _boom_at:
		_boomed = true
		var ap := AudioStreamPlayer3D.new()
		ap.stream = _boom()
		ap.unit_size = 60.0 * s
		ap.max_distance = 6000.0
		ap.volume_db = 6.0
		ap.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
		add_child(ap)
		ap.play()
	# the flash
	_flash.light_energy = 16.0 * exp(-age * 4.0)
	if age > 1.5: _flash.visible = false
	# the ring
	var rr := 55.0 * s * (1.0 - exp(-age * 3.5))
	_ring.scale = Vector3(rr, 0.3 * (1.0 + age), rr)
	_ring_mat.albedo_color.a = 0.6 * exp(-age * 2.5)
	_ring.visible = age < 2.0
	# the fireball: hot to start with, cooling to soot as it rises
	for f in _fire:
		var t: float = (age - f.t0) / f.life
		var mi: MeshInstance3D = f.mi
		if t >= 1.0:
			if mi.visible:
				mi.visible = false
				# it rolls over into smoke where it was
				_puff(_smoke, Color(0.16, 0.15, 0.14, 0.9), 0.0, Vector3(0, 4.0 * s, 0) + (f.v as Vector3) * 0.15, (f.r1 as float) * 0.9, (f.r1 as float) * 1.8, 9.0, mi.position)
			continue
		f.v = (f.v as Vector3) * (1.0 - dt * 1.3) + Vector3(0, 5.0 * s, 0) * dt
		mi.position += (f.v as Vector3) * dt
		mi.scale = Vector3.ONE * lerpf(f.r0, f.r1, 1.0 - pow(1.0 - t, 3.0))
		mi.set_instance_shader_parameter("heat", 1.0 - smoothstep(0.1, 0.95, t))
		mi.set_instance_shader_parameter("alpha", 1.0 - smoothstep(0.8, 1.0, t))
	# smoke: rising, swelling, thinning
	for p in _smoke:
		var t: float = (age - p.t0) / p.life
		var mi: MeshInstance3D = p.mi
		if t >= 1.0:
			if mi.visible: mi.visible = false
			continue
		mi.position += (p.v as Vector3) * dt + Vector3(1.5, 0, 0.6) * dt
		mi.scale = Vector3.ONE * lerpf(p.r0, p.r1, t)
		mi.set_instance_shader_parameter("alpha", (1.0 - t) * smoothstep(0.0, 0.12, t))
	# debris on its arcs
	for d in _debris:
		if d.rest: continue
		d.t += dt
		var n: MeshInstance3D = d.node
		d.v = (d.v as Vector3) + Vector3(0, -9.8, 0) * dt
		n.position += (d.v as Vector3) * dt
		n.rotation += (d.w as Vector3) * dt
		var gy := City.ground_y(global_position.x + n.position.x, global_position.z + n.position.z) - global_position.y
		if n.position.y < gy + d.half:
			n.position.y = gy + d.half
			if absf(d.v.y) < 3.0:
				d.rest = true
			else:
				d.v = Vector3(d.v.x * 0.4, -d.v.y * 0.25, d.v.z * 0.4)
				d.w = (d.w as Vector3) * 0.5
		if d.smoking and d.t < 3.5 and int(d.t * 12.0) != int((d.t - dt) * 12.0):
			_puff(_smoke, Color(0.25, 0.24, 0.23, 0.75), 0.0, Vector3(0, 1.0, 0), 0.4 * sqrt(s), 1.6 * sqrt(s), 2.5, n.position)
	# the wreck burns, and smokes, for a while
	var burning := age > 0.6 and age < BURN
	_burn.visible = burning
	if burning:
		var fl := 0.8 + 0.2 * sin(age * 23.0) * sin(age * 7.3)
		var fade := 1.0 - smoothstep(BURN - 4.0, BURN, age)
		_burn.scale = Vector3(4.0, 3.2 * fl, 4.0) * s * fade
		_burn.set_instance_shader_parameter("heat", 0.75 + 0.2 * fl)
		_burn_light.light_energy = 3.0 * fl * fade
		_smoke_t -= dt
		if _smoke_t <= 0.0:
			_smoke_t = 0.35
			_puff(_smoke, Color(0.2, 0.19, 0.18, 0.8 * fade), 0.0, Vector3(_rng.randf_range(-1, 1), 6.0 + 3.0 * s, _rng.randf_range(-1, 1)),
				2.0 * s, 9.0 * s, 10.0, Vector3(_rng.randf_range(-2, 2) * s, 2.0 * s, _rng.randf_range(-2, 2) * s))
	else:
		_burn_light.light_energy = 0.0
	# tidy up the puffs that are done
	if int(age) != int(age - dt):
		for list in [_fire, _smoke]:
			var k := 0
			while k < list.size():
				if not (list[k].mi as Node3D).visible and age - list[k].t0 > list[k].life:
					(list[k].mi as Node).queue_free()
					list.remove_at(k)
				else: k += 1
	if age > LIFE:
		live.erase(self)
		queue_free()

## The boom: a crack, then a deep rumble rolling away (made once, 22 kHz mono).
static func _boom() -> AudioStreamWAV:
	if _boom_wav: return _boom_wav
	var rate := 22050
	var n := rate * 4
	var data := PackedByteArray()
	data.resize(n * 2)
	var seed := 1234567
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	for i in n:
		var t := float(i) / rate
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var nz := float(seed) / 1073741823.5 - 1.0
		lp1 += (nz - lp1) * 0.5
		lp2 += (nz - lp2) * 0.04
		lp3 += (lp2 - lp3) * 0.06
		var crack := lp1 * exp(-t * 18.0) * 1.2
		var body := lp2 * 4.0 * exp(-t * 2.2)
		var rumble := lp3 * 18.0 * exp(-t * 0.9) * (0.7 + 0.3 * sin(t * 5.0))
		var thump := sin(TAU * (38.0 + 30.0 * exp(-t * 6.0)) * t) * exp(-t * 3.0) * 0.9
		var v := crack + body + rumble + thump
		v = v / (1.0 + absf(v))
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	_boom_wav = AudioStreamWAV.new()
	_boom_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_boom_wav.mix_rate = rate
	_boom_wav.stereo = false
	_boom_wav.data = data
	return _boom_wav

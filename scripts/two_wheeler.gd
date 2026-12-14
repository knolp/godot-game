class_name TwoWheeler
extends Node3D
## Two wheels in Denmark: a city bike from a Copenhagen rack (pedal it: W, stand on the pedals
## with Shift, S brakes) and a box moped at a farm gate (a 45 km/h two-stroke with a red box on
## its rack). Both lean into the corners, speed up downhill and slow on the climbs, and take a kerb
## in their stride. You can see yourself on it: a rider (an Avatar) sits on whichever one you ride,
## pedalling or with his feet on the pegs. Same interface as the snowmobile, so main treats it as
## one of its vehicles.

signal toast(text: String)
signal exit_requested

const BIKE := 0
const MOPED := 1
const G := 9.8

static var rider: Avatar               # one rider, moved to whichever is ridden

var kind := BIKE
var col: CityCollision
var synth: CarSynth
var cockpit: Dash
var model: Node3D
var fork_n: Node3D
var wheels: Array = []                 # [node, radius]
var crank_n: Node3D
var pedal_n: Array = []                # the two pedals (they stay level as the crank turns)
var head_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var head_light: SpotLight3D
var colour := 0x1f3a2a
var home: Transform3D
var label := ""

var yaw := 0.0
var v := 0.0
var w := 0.0
var vy := 0.0
var air := false
var pitch := 0.0
var roll := 0.0
var steer := 0.0
var throttle := 0.0
var brake := 0.0
var standing := 0.0
var crank := 0.0
var engine := false
var lights := false
var occupied := false
var _exit := Vector3.ZERO
var _bump_t := 0.0
var bot := Vector2.INF                 # tests: (throttle, steer) instead of the keyboard
var bot_stand := false
var bumps := 0
var vmax := 0.0
# the geometry the rider is posed from (model space, +Z forward)
var wr := 0.34                         # wheel radius
var wb := 1.1                          # wheelbase
var hip := Vector3(0, 1.0, -0.32)      # where the rider's hips sit
var crank_c := Vector3(0, 0.3, -0.06)
var crank_r := 0.17
var bars := Vector3(0, 1.06, 0.42)

## The view from the saddle: nothing to click, but main expects a cockpit with a hover.
class Dash extends Node3D:
	var hover := {}
	var active_view := false
	var cam: Camera3D
	var owner_v
	func press(act: String, _dir: int) -> void:
		if owner_v: owner_v.press(act)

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

## A tube from a to b (in parent space), t thick.
func _rod(parent: Node3D, a: Vector3, b: Vector3, t: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = t * 0.5
	c.bottom_radius = t * 0.5
	c.height = a.distance_to(b)
	c.radial_segments = 6
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	var d := (b - a).normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x := d.cross(up).normalized()
	mi.transform = Transform3D(Basis(x, d, x.cross(d)), (a + b) * 0.5)
	parent.add_child(mi)
	return mi

func _wheel(parent: Node3D, at: Vector3, r: float, tyre_w: float, rim: Material, tyre: Material, spokes: int) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var t := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r - tyre_w
	tm.outer_radius = r
	tm.rings = 18
	tm.ring_segments = 6
	t.mesh = tm
	t.material_override = tyre
	t.rotation.z = PI / 2
	n.add_child(t)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.035; hm.bottom_radius = 0.035; hm.height = 0.1; hm.radial_segments = 8
	hub.mesh = hm
	hub.material_override = rim
	hub.rotation.z = PI / 2
	n.add_child(hub)
	for k in spokes:
		var a := PI * k / spokes
		_box(n, Vector3(0.008, (r - tyre_w) * 2.0, 0.008), Vector3.ZERO, rim, Vector3(a, 0, 0))
	wheels.append([n, r])
	return n

func setup(collision: CityCollision, at: Transform3D, which: int, hex: int) -> void:
	col = collision
	kind = which
	colour = hex
	home = at
	synth = CarSynth.new()
	add_child(synth)
	model = Node3D.new()
	add_child(model)
	cockpit = Dash.new()
	cockpit.owner_v = self
	model.add_child(cockpit)
	if kind == BIKE: _build_bike()
	else:
		_build_moped()
		crank = PI / 2          # feet level on the pedals
	head_light = SpotLight3D.new()
	head_light.position = bars + Vector3(0, -0.2, 0.12)
	head_light.rotation = Vector3(-0.1, PI, 0)
	head_light.spot_range = 30.0 if kind == BIKE else 45.0
	head_light.spot_angle = 28.0
	head_light.light_energy = 1.6 if kind == BIKE else 2.6
	head_light.light_color = Color(1.0, 0.97, 0.88)
	head_light.visible = false
	model.add_child(head_light)
	for c in model.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		City.vis(c, 160.0)
	reset()

func _lamp(parent: Node3D, size: Vector3, pos: Vector3, hex: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = City.hexc(hex)
	_box(parent, size, pos, m)
	return m

## A Danish city bike: a step-through frame, upright bars, a basket on the front, mudguards, a
## chain guard, a kickstand and a bell.
func _build_bike() -> void:
	label = "Cykel"
	wr = 0.34; wb = 1.12
	hip = Vector3(0, 1.0, -0.33)
	crank_c = Vector3(0, 0.3, -0.05)
	crank_r = 0.17
	bars = Vector3(0, 1.08, 0.36)
	var frame := _mat(colour, 0.35, 0.3)
	var steel := _mat(0xb8bcc0, 0.25, 0.85)
	var black := _mat(0x161618, 0.7)
	var tyre := _mat(0x1a1a1a, 0.9)
	var leather := _mat(0x6a4024, 0.6)
	var rz := -wb * 0.5
	var fz := wb * 0.5
	_wheel(model, Vector3(0, wr, rz), wr, 0.035, steel, tyre, 8)
	# the frame: a low step-through down tube, seat tube, rear stays, head tube
	var head_top := Vector3(0, 0.98, fz - 0.17)
	var head_bot := Vector3(0, 0.72, fz - 0.12)
	var seat_top := Vector3(0, 0.88, -0.3)
	_rod(model, head_bot, crank_c + Vector3(0, 0.02, 0.06), 0.045, frame)
	_rod(model, head_top + Vector3(0, -0.06, 0), Vector3(0, 0.62, -0.1), 0.035, frame)
	_rod(model, crank_c, seat_top, 0.04, frame)
	for sx in [-0.06, 0.06]:
		_rod(model, crank_c + Vector3(sx, 0, 0), Vector3(sx, wr, rz), 0.022, frame)
		_rod(model, seat_top + Vector3(sx * 0.5, -0.05, 0), Vector3(sx, wr, rz), 0.02, frame)
	_rod(model, head_bot, head_top, 0.05, frame)
	# the saddle on its post, the rack over the back wheel
	_rod(model, seat_top, hip + Vector3(0, -0.06, 0.02), 0.026, steel)
	_box(model, Vector3(0.2, 0.07, 0.28), hip + Vector3(0, -0.04, 0.01), leather)
	_box(model, Vector3(0.16, 0.02, 0.42), Vector3(0, wr * 2 + 0.06, rz + 0.05), steel)
	for sx in [-0.07, 0.07]:
		_rod(model, Vector3(sx, wr * 2 + 0.06, rz - 0.12), Vector3(sx, wr, rz), 0.014, steel)
	# mudguards over both wheels (a few flat segments round each)
	for wz in [rz, fz]:
		for k in 5:
			var a0 := -0.4 + k * 0.45
			var p0 := Vector3(0, wr + cos(a0) * (wr + 0.04), wz + sin(a0) * (wr + 0.04))
			_box(model, Vector3(0.06, 0.008, 0.2), p0, frame, Vector3(a0, 0, 0))
	# chain guard and the crank (turns as you pedal; the pedals stay level)
	_box(model, Vector3(0.012, 0.12, 0.55), Vector3(0.09, wr + 0.01, (crank_c.z + rz) * 0.5), frame)
	crank_n = Node3D.new()
	crank_n.position = crank_c
	model.add_child(crank_n)
	_box(crank_n, Vector3(0.02, 0.2, 0.2), Vector3(0.06, 0, 0), steel)     # chainring
	for sx in [-1.0, 1.0]:
		var arm := _box(crank_n, Vector3(0.02, crank_r, 0.03), Vector3(sx * 0.1, -sx * crank_r * 0.5, 0), steel)
		var pd := Node3D.new()
		pd.position = Vector3(sx * 0.16, -sx * crank_r, 0)
		crank_n.add_child(pd)
		_box(pd, Vector3(0.1, 0.025, 0.07), Vector3.ZERO, black)
		pedal_n.append(pd)
		arm.name = "arm"
	# the front: fork, wheel, bars, basket and lamp all turn together
	fork_n = Node3D.new()
	fork_n.position = Vector3(0, 0, fz - 0.14)
	model.add_child(fork_n)
	var fw := _wheel(fork_n, Vector3(0, wr, 0.14), wr, 0.035, steel, tyre, 8)
	fw.name = "front"
	for sx in [-0.05, 0.05]:
		_rod(fork_n, Vector3(sx, 0.72, 0.02), Vector3(sx, wr, 0.14), 0.022, steel)
	_rod(fork_n, Vector3(0, 0.98, -0.03), bars - fork_n.position + Vector3(0, 0, -0.04), 0.024, steel)
	_rod(fork_n, bars - fork_n.position + Vector3(-0.3, 0, -0.08), bars - fork_n.position + Vector3(0.3, 0, -0.08), 0.022, steel)
	for sx in [-1.0, 1.0]:
		_box(fork_n, Vector3(0.11, 0.03, 0.03), bars - fork_n.position + Vector3(sx * 0.31, 0, -0.1), black)
	_box(fork_n, Vector3(0.03, 0.02, 0.03), bars - fork_n.position + Vector3(0.18, 0.025, -0.08), steel)     # the bell
	# a wicker basket
	var wicker := _mat(0x8a6a3a, 0.85)
	var bc := Vector3(0, 0.86, 0.2)
	for sx in [-0.1, 0.1]:
		_rod(fork_n, Vector3(sx, 0.74, 0.08), Vector3(sx * 1.2, 0.74, 0.3), 0.012, steel)
	_box(fork_n, Vector3(0.36, 0.02, 0.26), bc + Vector3(0, -0.12, 0), wicker)
	for s in [[Vector3(0.36, 0.24, 0.015), Vector3(0, 0, 0.13)], [Vector3(0.36, 0.24, 0.015), Vector3(0, 0, -0.13)], [Vector3(0.015, 0.24, 0.26), Vector3(0.18, 0, 0)], [Vector3(0.015, 0.24, 0.26), Vector3(-0.18, 0, 0)]]:
		_box(fork_n, s[0], bc + s[1], wicker)
	head_mat = _lamp(fork_n, Vector3(0.07, 0.06, 0.03), Vector3(0, 0.78, 0.53), 0x888880)
	tail_mat = _lamp(model, Vector3(0.06, 0.04, 0.02), Vector3(0, wr * 2 + 0.05, rz - 0.18), 0x661111)
	# the kickstand, down while it's parked
	var ks := _rod(model, crank_c + Vector3(0.08, -0.02, -0.12), Vector3(0.2, 0.0, -0.2), 0.02, black)
	ks.name = "kickstand"

## A Puch Maxi-style box moped: step-through frame, a round headlamp, a long seat, the little
## two-stroke under it, a silencer on the right and a red post box on the rack.
func _build_moped() -> void:
	label = "Knallert"
	wr = 0.29; wb = 1.16
	hip = Vector3(0, 0.95, -0.2)
	crank_c = Vector3(0, 0.33, 0.06)
	crank_r = 0.14
	bars = Vector3(0, 1.06, 0.42)
	var body := _mat(colour, 0.3, 0.2)
	var chrome := _mat(0xd8dce0, 0.15, 0.95)
	var black := _mat(0x141416, 0.6)
	var tyre := _mat(0x1a1a1a, 0.9)
	var engine_m := _mat(0x8a8e92, 0.45, 0.6)
	var rz := -wb * 0.5
	var fz := wb * 0.5
	_wheel(model, Vector3(0, wr, rz), wr, 0.06, chrome, tyre, 6)
	# the backbone: from the steering head down and back to under the seat
	var head_top := Vector3(0, 0.92, fz - 0.2)
	var head_bot := Vector3(0, 0.66, fz - 0.14)
	_rod(model, head_bot, Vector3(0, 0.36, 0.05), 0.1, body)
	_rod(model, Vector3(0, 0.36, 0.05), Vector3(0, 0.55, -0.32), 0.09, body)
	_rod(model, head_bot, head_top, 0.07, body)
	_box(model, Vector3(0.2, 0.22, 0.32), Vector3(0, 0.66, -0.34), body)            # the tank under the seat
	_box(model, Vector3(0.26, 0.1, 0.62), Vector3(0, 0.83, -0.32), black)           # the seat
	# engine, pedals for starting, the chain
	_box(model, Vector3(0.2, 0.22, 0.3), Vector3(0, 0.3, -0.02), engine_m)
	_box(model, Vector3(0.22, 0.04, 0.2), Vector3(0, 0.42, -0.02), engine_m)        # cooling fins
	_box(model, Vector3(0.012, 0.08, 0.5), Vector3(0.1, wr + 0.02, rz * 0.5 - 0.05), black)
	crank_n = Node3D.new()
	crank_n.position = crank_c
	model.add_child(crank_n)
	for sx in [-1.0, 1.0]:
		_box(crank_n, Vector3(0.02, crank_r, 0.03), Vector3(sx * 0.12, -sx * crank_r * 0.5, 0), chrome)
		var pd := Node3D.new()
		pd.position = Vector3(sx * 0.17, -sx * crank_r, 0)
		crank_n.add_child(pd)
		_box(pd, Vector3(0.1, 0.025, 0.07), Vector3.ZERO, black)
		pedal_n.append(pd)
	# the silencer: a pipe down from the cylinder and a long chromed can along the right side
	_rod(model, Vector3(-0.06, 0.36, 0.1), Vector3(-0.14, 0.22, -0.15), 0.04, chrome)
	_rod(model, Vector3(-0.14, 0.24, -0.15), Vector3(-0.15, 0.32, -0.6), 0.075, chrome)
	# rear shocks, the rack and the box
	for sx in [-0.11, 0.11]:
		_rod(model, Vector3(sx, wr, rz), Vector3(sx, 0.84, -0.62), 0.035, chrome)
	_box(model, Vector3(0.34, 0.025, 0.46), Vector3(0, 0.86, rz - 0.1), chrome)
	var box_m := _mat(0xc8202a, 0.5) if colour != 0xc8202a else _mat(0xe6c22a, 0.5)
	_box(model, Vector3(0.46, 0.4, 0.52), Vector3(0, 1.08, rz - 0.15), box_m)
	_box(model, Vector3(0.48, 0.03, 0.54), Vector3(0, 1.29, rz - 0.15), black)          # the lid
	_box(model, Vector3(0.1, 0.03, 0.012), Vector3(0, 1.15, rz - 0.42), chrome)          # its latch
	var tag := Label3D.new()
	tag.text = "POST" if box_m.albedo_color.r > 0.6 and box_m.albedo_color.g < 0.3 else "ÆG"
	tag.font_size = 40
	tag.pixel_size = 0.004
	tag.modulate = Color(0.98, 0.96, 0.9)
	tag.position = Vector3(0, 1.08, rz - 0.415)
	tag.rotation.y = PI
	model.add_child(tag)
	# mudguards
	for k in 4:
		var a0 := -0.9 + k * 0.4
		_box(model, Vector3(0.12, 0.01, 0.16), Vector3(0, wr + cos(a0) * (wr + 0.05), rz + sin(a0) * (wr + 0.05)), body, Vector3(a0, 0, 0))
	# the front: telescopic fork, wheel, round lamp, bars, mirrors, speedometer
	fork_n = Node3D.new()
	fork_n.position = Vector3(0, 0, fz - 0.14)
	model.add_child(fork_n)
	var fw := _wheel(fork_n, Vector3(0, wr, 0.14), wr, 0.06, chrome, tyre, 6)
	fw.name = "front"
	for sx in [-0.07, 0.07]:
		_rod(fork_n, Vector3(sx, 0.85, -0.05), Vector3(sx, wr, 0.14), 0.035, chrome)
	for k in 3:
		var a1 := -1.1 + k * 0.45
		_box(fork_n, Vector3(0.1, 0.01, 0.14), Vector3(0, wr + cos(a1) * (wr + 0.04), 0.14 + sin(a1) * (wr + 0.04)), body, Vector3(a1, 0, 0))
	var bl := bars - fork_n.position
	_rod(fork_n, Vector3(0, 0.88, -0.05), bl + Vector3(0, 0, -0.05), 0.03, chrome)
	_rod(fork_n, bl + Vector3(-0.32, 0.02, -0.12), bl + Vector3(0.32, 0.02, -0.12), 0.024, chrome)
	for sx in [-1.0, 1.0]:
		_box(fork_n, Vector3(0.12, 0.035, 0.035), bl + Vector3(sx * 0.33, 0.02, -0.14), black)
		_rod(fork_n, bl + Vector3(sx * 0.24, 0.02, -0.1), bl + Vector3(sx * 0.3, 0.3, -0.06), 0.01, chrome)
		_box(fork_n, Vector3(0.09, 0.06, 0.01), bl + Vector3(sx * 0.3, 0.32, -0.06), chrome)
	var lamp := MeshInstance3D.new()
	var lc := CylinderMesh.new()
	lc.top_radius = 0.085; lc.bottom_radius = 0.075; lc.height = 0.12; lc.radial_segments = 12
	lamp.mesh = lc
	lamp.material_override = chrome
	lamp.position = bl + Vector3(0, -0.12, 0.02)
	lamp.rotation.x = PI / 2
	fork_n.add_child(lamp)
	head_mat = _lamp(fork_n, Vector3(0.13, 0.13, 0.01), bl + Vector3(0, -0.12, 0.085), 0x888880)
	var speedo := _box(fork_n, Vector3(0.1, 0.07, 0.05), bl + Vector3(0, 0.07, -0.06), black, Vector3(-0.5, 0, 0))
	speedo.name = "speedo"
	var dial := Label3D.new()
	dial.name = "dial"
	dial.text = "0"
	dial.font_size = 32
	dial.pixel_size = 0.0018
	dial.modulate = Color(0.95, 0.85, 0.5)
	dial.position = bl + Vector3(0, 0.09, -0.09)
	dial.rotation = Vector3(-0.5, PI, 0)
	fork_n.add_child(dial)
	tail_mat = _lamp(model, Vector3(0.1, 0.05, 0.02), Vector3(0, 0.9, rz - 0.3), 0x661111)
	var ks := _rod(model, Vector3(0.06, 0.3, -0.25), Vector3(0.22, 0.0, -0.42), 0.025, black)
	ks.name = "kickstand"

func reset() -> void:
	global_transform = home
	yaw = home.basis.get_euler().y
	v = 0.0; w = 0.0; vy = 0.0; air = false; steer = 0.0
	var p := global_position
	p.y = City.ground_y(p.x, p.z)
	global_position = p
	roll = 0.12 if kind == BIKE else 0.1          # leaning on its stand
	_place()

# ---------- shared vehicle interface ----------
func heading_yaw() -> float: return yaw
func speed_kmh() -> float: return absf(v) * 3.6
func near(p: Vector3, r := 2.2) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < r and absf(p.y - global_position.y) < 2.5

func enter() -> void:
	occupied = true
	synth.active = true
	if rider == null:
		rider = Avatar.new()
	if rider.get_parent(): rider.get_parent().remove_child(rider)
	model.add_child(rider)
	rider.visible = true
	rider.rotation = Vector3.ZERO
	rider.position = hip - Vector3(0, 0.91, 0)
	rider.head.visible = true
	var ks := model.find_child("kickstand", true, false)
	if ks: ks.visible = false
	if kind == MOPED and not engine:
		toast.emit("Knallert: I kicks the two-stroke into life")

func leave() -> bool:
	if absf(v) > 2.0:
		toast.emit("Slow down first")
		return false
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	for o in [side * 0.9, -side * 0.9, Vector3(sin(yaw), 0, cos(yaw)) * -1.8]:
		var q: Vector3 = global_position + o
		if City.in_world(q.x, q.z, 0.2) and not col.hits(q.x, q.z, global_position.y + 0.3, 0.25):
			_exit = q
			_park()
			return true
	toast.emit("No room to step off here")
	return false

func _park() -> void:
	occupied = false
	synth.active = false
	throttle = 0.0
	v = 0.0
	if rider and rider.get_parent() == model:
		model.remove_child(rider)
	var ks := model.find_child("kickstand", true, false)
	if ks: ks.visible = true

func exit_point() -> Vector3: return _exit

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	cockpit.active_view = on
	if cam: cockpit.cam = cam
	if rider and rider.get_parent() == model: rider.head.visible = not on

func press(act: String) -> void:
	match act:
		"KEY":
			if kind != MOPED: return
			engine = not engine
			if engine:
				synth.play("click")
				toast.emit("Ring-ding-ding: the two-stroke's running. W throttle, S brake, A/D steer")
			else:
				toast.emit("Engine off")
		"LIGHTS":
			lights = not lights
			synth.play("tick")
		"BELL":
			synth.play("ding")

func key(code: int, pressed: bool) -> bool:
	if not pressed: return false
	match code:
		KEY_I:
			press("KEY")
			return kind == MOPED
		KEY_L:
			press("LIGHTS")
			return true
		KEY_B:
			press("BELL" if kind == BIKE else "HORN")
			if kind == MOPED: synth.play("pop")
			return true
	return false

# ---------- riding ----------
func fly(dt: float) -> void:
	_bump_t -= dt
	var th := 0.0
	var br := 0.0
	var st := 0.0
	var stand := false
	var inp := Vector2.INF
	if bot != Vector2.INF:
		inp = bot
		stand = bot_stand
	elif occupied:
		inp = Vector2(Input.get_axis("back", "forward"), Input.get_axis("right", "left"))
		stand = Input.is_physical_key_pressed(KEY_SHIFT)
	if inp == Vector2.INF and not occupied:
		# parked: nothing to do unless it was left rolling
		if absf(v) < 0.05 and not air: return
		inp = Vector2.ZERO
	th = maxf(0.0, inp.x)
	if inp.x < 0.0:
		if v > 0.4: br = -inp.x
		elif kind == BIKE: th = inp.x * 0.35       # walk it backwards
	st = inp.y
	throttle = move_toward(throttle, th, dt * (4.0 if kind == BIKE else 2.5)) if th >= 0.0 else th
	brake = br
	steer = move_toward(steer, st, dt * 3.0)
	standing = move_toward(standing, 1.0 if stand and th > 0.0 and kind == BIKE else 0.0, dt * 4.0)
	var p := global_position
	# forces along the way it's going
	var push := 0.0
	if kind == BIKE:
		var watts := lerpf(260.0, 620.0, standing) * throttle
		push = watts / (95.0 * maxf(absf(v), 1.6)) if throttle >= 0.0 else throttle * 1.5 * (1.0 + v)
	else:
		if engine:
			push = 3.4 * throttle * clampf(1.0 - v / 12.6, 0.0, 1.0)
			if v > 12.6: push = 0.0
	var drag := 0.05 + 0.0034 * v * v * (1.0 if kind == BIKE else 1.25)
	if not City.in_world(p.x, p.z, 0.0): drag += 3.0
	var a := push - signf(v) * drag - signf(v) * brake * (5.0 if kind == BIKE else 6.0)
	if absf(v) < 0.25 and absf(push) < drag: a = -v / maxf(dt, 0.001)
	v += a * dt
	vmax = maxf(vmax, v)
	# steering: the turn tightens as you slow; the bike leans into it
	var wk := v / wb * tan(steer * (0.55 if absf(v) < 4.0 else 0.32))
	var lat := 7.0
	if absf(wk * v) > lat: wk *= lat / absf(wk * v)
	w += (wk - w) * minf(1.0, dt * 6.0)
	var nyaw := yaw + w * dt
	var f := Vector3(sin(nyaw), 0, cos(nyaw))
	var np := p + f * v * dt
	var gy := City.ground_y(np.x, np.z)
	var blocked := col.hits(np.x, np.z, maxf(p.y, gy) + 0.45, 0.3) or not City.in_world(np.x, np.z, 0.2)
	if not blocked and gy < City.WATER_Y + 0.2 and City.land_y(np.x, np.z) < City.WATER_Y - 0.2: blocked = true
	# a kerb or a step it can take: up to a hand's height, more and it stops dead
	if not blocked and not air and gy > p.y + 0.42: blocked = true
	if blocked:
		bumps += 1
		if absf(v) > 3.0 and _bump_t <= 0.0:
			toast.emit("Ouch!" if kind == BIKE else "Crunch!")
			synth.play("clunk")
			_bump_t = 1.0
		v *= -0.15
		w = 0.0
	else:
		p.x = np.x; p.z = np.z
		yaw = nyaw
	# along the ground: gravity on the slope, a hop off kerbs and crests
	var fs := sin(yaw)
	var fc := cos(yaw)
	var hf := City.ground_y(p.x + fs * wb * 0.5, p.z + fc * wb * 0.5)
	var hr := City.ground_y(p.x - fs * wb * 0.5, p.z - fc * wb * 0.5)
	gy = City.ground_y(p.x, p.z)
	if not air: v -= G * clampf((hf - hr) / wb, -0.5, 0.5) * dt
	if air or gy < p.y - 0.18:
		vy -= 14.0 * dt
		p.y += vy * dt
		air = true
		if p.y <= gy:
			if vy < -3.0: synth.play("thunk")
			p.y = gy; air = false; vy = 0.0
	else:
		var ny := p.y + (gy - p.y) * minf(1.0, dt * 18.0)
		vy = (ny - p.y) / maxf(dt, 0.001)
		p.y = ny
	global_position = p
	pitch += (-atan2(hf - hr, wb) - pitch) * minf(1.0, dt * 10.0)
	var want_roll := -atan(v * w / G) if occupied else roll
	if occupied and absf(v) < 0.6: want_roll = 0.0
	roll += (clampf(want_roll, -0.75, 0.75) - roll) * minf(1.0, dt * 5.0)
	_place()
	_animate(dt)

func _place() -> void:
	global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)

## Wheels, crank, bars, lamps, the engine's note, and the rider on top.
func _animate(dt: float) -> void:
	for wn in wheels:
		(wn[0] as Node3D).rotation.x += v / float(wn[1]) * dt
	fork_n.rotation.y = steer * 0.42
	# the crank turns when you pedal (freewheel otherwise); the moped's stays put, your feet on it
	if kind == BIKE and throttle > 0.05:
		crank += maxf(v, 1.2) / wr / 2.4 * dt
	crank_n.rotation.x = crank
	for pd in pedal_n: (pd as Node3D).rotation.x = -crank
	var lit := lights and (engine or kind == BIKE)
	head_light.visible = lit
	head_mat.albedo_color = City.hexc(0xfff3c4) if lit else City.hexc(0x888880)
	tail_mat.albedo_color = City.hexc(0xff2a1a) if lit or brake > 0.0 else City.hexc(0x661111)
	if kind == MOPED:
		var dial := fork_n.get_node_or_null("dial") as Label3D
		if dial: dial.text = "%d" % int(speed_kmh())
		synth.running = engine
		synth.rpm = (2600.0 + 7400.0 * throttle + 3000.0 * clampf(v / 12.6, 0.0, 1.0)) if engine else 0.0
		synth.load = throttle
	else:
		synth.running = false
	synth.wind = minf(0.2, absf(v) / 14.0 * 0.2)
	if rider and rider.get_parent() == model: _pose(dt)

## The rider: hips on the saddle, hands on the grips, feet on the pedals (two-bone legs worked out
## from where each pedal is), up out of the saddle when you stand on them.
func _pose(_dt: float) -> void:
	var lift := standing * 0.2
	var lean := 0.22 + standing * 0.35 + clampf(v / 12.0, 0.0, 1.0) * 0.12
	if kind == MOPED: lean = 0.12
	rider.position = hip - Vector3(0, 0.91, 0) + Vector3(0, lift, 0.06 * standing)
	rider.hips.position.y = 0.95
	rider.torso.rotation = Vector3(lean, 0, 0)
	rider.head.rotation = Vector3(-lean * 0.8, 0, 0)
	for side in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		# where this side's pedal is: (0, -sx r, 0) on the crank, turned by the crank angle
		var pd: Vector3 = crank_c + Vector3(0, -sx * crank_r * cos(crank), -sx * crank_r * sin(crank))
		var hp: Vector3 = rider.position + Vector3(0, 0.91, 0)
		var dy := pd.y + 0.06 - hp.y
		var dz := pd.z - hp.z
		var L1 := 0.44
		var L2 := 0.46
		var D := clampf(sqrt(dy * dy + dz * dz), 0.25, L1 + L2 - 0.005)
		var th0 := atan2(-dz, -dy)
		var al := acos(clampf((L1 * L1 + D * D - L2 * L2) / (2.0 * L1 * D), -1.0, 1.0))
		var gm := acos(clampf((L1 * L1 + L2 * L2 - D * D) / (2.0 * L1 * L2), -1.0, 1.0))
		(rider.limbs["thigh_" + side] as Node3D).rotation = Vector3(th0 - al, 0, 0.04 * sx)
		(rider.limbs["shin_" + side] as Node3D).rotation = Vector3(PI - gm, 0, 0)
		# arms out to the grips
		(rider.limbs["arm_" + side] as Node3D).rotation = Vector3(-0.95 + lean * 0.6, 0, 0.18 * sx)
		(rider.limbs["fore_" + side] as Node3D).rotation = Vector3(-0.45, 0, 0)

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position
	if chase:
		var H := yaw + look
		var el := clampf(0.25 - pitch_in, -0.05, 1.4)
		var D := 3.6
		var ty := p.y + 1.3
		var c := Vector3(p.x - sin(H) * cos(el) * D, ty + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 0.5)
		return Transform3D(Basis.looking_at(Vector3(p.x, ty, p.z) - c, Vector3.UP), c)
	var eye := hip + Vector3(0, 0.78 + standing * 0.25, 0.12 + standing * 0.12)
	return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in - 0.22, PI + look, 0), EULER_ORDER_YXZ), global_transform * eye)

func hint() -> String:
	if kind == BIKE:
		if absf(v) < 0.3: return "Cykel: W pedal, Shift stand on the pedals, S brake (and walk it back), A/D steer, B bell, L lamp. F gets off."
		return "%d km/h  ·  W pedal, Shift stand up, S brake, B bell" % int(speed_kmh())
	if not engine: return "Knallert: I starts the two-stroke. W throttle, S brake, A/D steer, L lamp, B horn. F gets off."
	return "%d km/h  ·  W throttle, S brake, A/D steer, L lamp" % int(speed_kmh())

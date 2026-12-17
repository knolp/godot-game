class_name CarInterior
extends Node3D
## The cabin of whichever car you are driving: a modelled interior with working controls, gauges,
## a live rear-view mirror, and the systems behind them (ignition, gearbox, lights, blinkers,
## wipers, radio, climate, windows, locks, seatbelt). Also drives the exterior lamps of that car.
##
## Cabin space: this node is rotated half a turn under the car, so here +X is the driver's right,
## +Y is up and -Z is forward. The driver sits at x = -0.38 (left-hand drive).

signal toast(text: String)
signal exit_requested

const EYE := Vector3(-0.38, 1.2, 0.22)
const GEARS := ["P", "R", "N", "D"]
const GEAR_TOPS := [0.0, 8.5, 14.5, 21.0, 27.5, 34.5]   # top speed of each automatic gear, m/s
const WIPER_NAMES := ["Off", "Intermittent", "Low", "High"]
const LIGHT_NAMES := ["Off", "Parking lights", "Headlights"]

var car: Vehicle
var st := {}                 # the current car's state (kept on the Vehicle between drives)
var synth: CarSynth
var cab: Node3D              # the interior, shown only in the cockpit view
var ext: Node3D              # exterior lamps, shown in both views
var controls: Array = []     # {node, half, center, name, act, mi}
var hover: Dictionary = {}
var held := ""
var cockpit := true
var _brake := 0.0
var _accel := 0.0

# parts that move
var wheel_rot: Node3D
var stalk_l: Node3D
var stalk_r: Node3D
var gear_lever: Node3D
var hb_lever: Node3D
var glove_lid: Node3D
var visors: Array = []
var wipers: Array = []
var windows: Array = []      # [MeshInstance3D, base_y]
var knobs := {}
var needles := {}
var bars := {}
var lamps := {}              # cluster telltales: name -> Label3D
var leds := {}               # button LEDs: name -> MeshInstance3D
var lcd: Label3D
var radio_lcd: Label3D
var clim_lcd: Label3D
var prnd: Label3D
var belt_strap: MeshInstance3D
var dome: OmniLight3D
var hood_mat: StandardMaterial3D
var dial_mats: Array = []
var head_spots: Array = []
var ext_lamps := {}
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var _mirror_n := 0
var mirror_face: MeshInstance3D
var mirror_live_mat: StandardMaterial3D
var mirror_dull_mat: StandardMaterial3D
var mirror_on := true             # the live rear-view mirror renders the world a second time:
                                  # the "Live rear-view mirror" setting can turn it off

# materials
var M := {}
var sedan_bits: Array = []   # parts only the ordinary sedans have (hidden in the hypercar)
var shell_bits: Array = []   # the sedan's windshield, pillars, cowl, floor and mirrors (hidden in the jeep and the bus)
var door_r_bits: Array = []  # the passenger door's panel (the bus has its doors there instead)
var sedan_rear_l: Array = [] # the rear door on the driver's side (the bus has its wall there)
var mirror_node: Node3D
var wheel_pivot: Node3D
var column: MeshInstance3D
var wiper_pivots: Array = []
var _defaults := {}          # node -> transform as built, for the layouts to start from
var kits: CabKits            # the Super Jeep's and the bus's own cabins (cab_kits.gd)
var dev_eye := Vector3.ZERO  # (tests: move the eye about the cabin, in cabin space)
var hyper_kit: Node3D        # the hypercar's own cockpit, laid over the shared controls
var hyper_leds: Array = []
var hyper_spd: Label3D
var hyper_gear: Label3D
var hyper_rpm: Node3D
var _base_cols := {}
var rally_kit: Node3D        # the rally car's cockpit: roll cage, buckets, hydraulic handbrake
var rally_wheel: Node3D      # its wheel's hub and marker (on the shared wheel)
var hyper_wheel: Node3D      # the hypercar's on the wheel: flat bottom, marker, shift lights, paddles
var rally_spd: Label3D
var rally_gear: Label3D
var rally_lap: Label3D
var rally_trip: Label3D
var rally_rpm: Node3D
var rally_leds: Array = []
var rally_hb: Node3D
var rally_shift: Node3D
var lap_text := "--:--.-"    # set by main while you're at Skåneringen
var _trip0 := 0.0
var _last_ag := 1
var ev_display
var legacy_cluster: Node3D
var legacy_stack: Node3D

func _ready() -> void:
	synth = CarSynth.new()
	add_child(synth)
	_materials()
	cab = Node3D.new()
	cab.rotation.y = PI
	add_child(cab)
	ext = Node3D.new()
	add_child(ext)
	_build_cabin()
	_build_dash()
	_build_cluster()
	_build_stack()
	_build_console()
	_build_doors()
	_build_roof()
	_build_wipers()
	_build_exterior_lamps()
	_build_mirror()
	_build_hyper()
	_build_rally()
	ev_display = preload("res://scripts/ev_dashboard.gd").new()
	ev_display.setup(self)
	for nd in [mirror_node, wheel_pivot] + wiper_pivots:
		_defaults[nd] = (nd as Node3D).transform
	for g in windows:
		_defaults[g[0]] = [(g[0] as Node3D).transform, g[1], (g[0] as MeshInstance3D).mesh]
	kits = CabKits.new(self)
	visible = false

# ---------- helpers ----------
func _mat(hex: int, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func _glow(hex: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = City.hexc(hex)
	return m

func _materials() -> void:
	M.dash = _mat(0x26282c, 0.85)
	M.pad = _mat(0x1d1e21, 0.95)
	M.trim = _mat(0x9aa1a8, 0.35, 0.8)
	M.button = _mat(0x17181b, 0.6)
	M.seat = _mat(0x3a3f47, 1.0)
	M.seat2 = _mat(0x2c3037, 1.0)
	M.liner = _mat(0xb9b3a6, 1.0)
	M.carpet = _mat(0x1b1c1f, 1.0)
	M.door = _mat(0x34363b, 0.9)
	M.wood = _mat(0x4a3424, 0.5)
	M.rubber = _mat(0x0e0f10, 0.9)
	M.wiper = _mat(0x111214, 0.7)
	M.chrome = _mat(0xd8dde2, 0.15, 1.0)
	M.belt = _mat(0x22252a, 0.9)
	M.paper = _mat(0xe8e2d0, 1.0)
	M.mirror = _mat(0x55606a, 0.08, 0.9)
	M.panel = _glow(0x050607)
	M.glass = StandardMaterial3D.new()
	M.glass.albedo_color = Color(0.62, 0.74, 0.8, 0.1)
	M.glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	M.glass.roughness = 0.05
	M.glass.metallic_specular = 1.0
	M.glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	hood_mat = _mat(0xffffff, 0.35)

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## A cylinder whose axis points at the driver (+Z), e.g. a knob or round button.
func _disc(parent: Node3D, r: float, depth: float, pos: Vector3, mat: Material, segs := 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r; c.bottom_radius = r; c.height = depth; c.radial_segments = segs; c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.rotation.x = PI / 2
	mi.position = pos
	parent.add_child(mi)
	return mi

func _node(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n

func _label(parent: Node3D, text: String, pos: Vector3, h: float, colr := Color(0.92, 0.92, 0.9), fs := 48) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = fs
	l.pixel_size = h / fs
	l.modulate = colr
	l.outline_size = 0
	l.position = pos + Vector3(0, 0, 0.002)
	l.double_sided = false
	parent.add_child(l)
	return l

## Make something clickable. half = half-extents of its hit box, around center in the node's space.
func _ctl(node: Node3D, half: Vector3, name: String, act: String, mi: MeshInstance3D = null, center := Vector3.ZERO) -> void:
	if mi:
		mi.material_override = (mi.material_override as StandardMaterial3D).duplicate()
	controls.append({"node": node, "half": half, "center": center, "name": name, "act": act, "mi": mi})

## A square push button with a printed label and an optional status LED.
func _button(parent: Node3D, pos: Vector3, w: float, h: float, text: String, name: String, act: String, led := "") -> MeshInstance3D:
	var b := _box(parent, Vector3(w, h, 0.012), pos, M.button)
	_label(b, text, Vector3(0, -h * 0.08 if led != "" else 0.0, 0.006), h * (0.32 if text.length() > 3 else 0.42))
	if led != "":
		var l := _box(b, Vector3(w * 0.35, h * 0.08, 0.002), Vector3(0, h * 0.32, 0.007), _glow(0x2a2a2a))
		l.material_override = l.material_override.duplicate()
		leds[led] = l
	_ctl(b, Vector3(w / 2, h / 2, 0.012), name, act, b)
	return b

## A round knob with a pointer line; rotate its pivot to show the setting.
func _knob(parent: Node3D, pos: Vector3, r: float, name: String, act: String, key: String) -> Node3D:
	var pv := _node(parent, pos)
	var k := _disc(pv, r, 0.025, Vector3(0, 0, 0.012), M.button, 24)
	_disc(pv, r * 1.15, 0.006, Vector3.ZERO, M.trim, 24)
	_box(pv, Vector3(0.003, r * 0.7, 0.003), Vector3(0, r * 0.5, 0.026), _glow(0xf2f2ee))
	knobs[key] = pv
	_ctl(pv, Vector3(r, r, 0.03), name, act, k, Vector3(0, 0, 0.012))
	return pv

# ---------- the cabin shell ----------
func _build_cabin() -> void:
	# floor, footwell and firewall
	shell_bits.append(_box(cab, Vector3(1.8, 0.06, 2.5), Vector3(0, 0.33, 0.25), M.carpet))
	_box(cab, Vector3(1.8, 0.36, 0.15), Vector3(0, 0.54, -0.93), M.carpet)
	# pedals
	for p in [[-0.48, "Accelerator"], [-0.3, "Brake"]]:
		var w := 0.06 if p[1] == "Accelerator" else 0.1
		_box(cab, Vector3(w, 0.12, 0.02), Vector3(p[0], 0.48, -0.78), M.rubber, Vector3(-0.5, 0, 0))
	# hood seen through the windshield, painted like the car
	sedan_bits.append(_box(cab, Vector3(1.84, 0.1, 1.3), Vector3(0, 0.93, -1.62), hood_mat, Vector3(-0.05, 0, 0)))
	sedan_bits.append(_box(cab, Vector3(1.9, 0.5, 1.3), Vector3(0, 0.6, -1.62), hood_mat))
	shell_bits.append(_box(cab, Vector3(1.7, 0.03, 0.12), Vector3(0, 0.97, -1.02), M.dash))   # cowl
	# seats: driver, passenger, rear bench
	for sx in [-0.38, 0.38]:
		var s := _node(cab, Vector3(sx, 0, 0.35))
		sedan_bits.append(s)
		_box(s, Vector3(0.52, 0.12, 0.52), Vector3(0, 0.44, 0), M.seat)
		_box(s, Vector3(0.5, 0.05, 0.48), Vector3(0, 0.52, 0.0), M.seat2)
		_box(s, Vector3(0.52, 0.66, 0.14), Vector3(0, 0.92, 0.3), M.seat, Vector3(-0.18, 0, 0))
		_box(s, Vector3(0.28, 0.16, 0.1), Vector3(0, 1.36, 0.42), M.seat, Vector3(-0.1, 0, 0))
		_box(s, Vector3(0.03, 0.08, 0.03), Vector3(-0.08, 1.25, 0.4), M.chrome)
		_box(s, Vector3(0.03, 0.08, 0.03), Vector3(0.08, 1.25, 0.4), M.chrome)
	sedan_bits.append(_box(cab, Vector3(1.6, 0.16, 0.5), Vector3(0, 0.5, 1.15), M.seat))
	sedan_bits.append(_box(cab, Vector3(1.6, 0.6, 0.14), Vector3(0, 0.88, 1.42), M.seat, Vector3(-0.15, 0, 0)))
	# windshield, pillars, roof, rear window
	var ws := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.66, 0.7)
	ws.mesh = q
	ws.material_override = M.glass
	ws.position = Vector3(0, 1.175, -0.71)
	ws.rotation.x = 1.0
	cab.add_child(ws)
	shell_bits.append(ws)
	for sx in [-1.0, 1.0]:
		shell_bits.append(_box(cab, Vector3(0.07, 0.75, 0.08), Vector3(sx * 0.84, 1.175, -0.71), M.pad, Vector3(1.0, 0, sx * -0.12)))
		sedan_bits.append(_box(cab, Vector3(0.07, 0.42, 0.1), Vector3(sx * 0.88, 1.16, 0.47), M.liner))       # B-pillar
		sedan_bits.append(_box(cab, Vector3(0.07, 0.45, 0.25), Vector3(sx * 0.86, 1.15, 1.35), M.liner, Vector3(0.4, 0, 0)))
	sedan_bits.append(_box(cab, Vector3(1.84, 0.05, 1.95), Vector3(0, 1.4, 0.55), M.liner))
	var rw := MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(1.5, 0.5)
	rw.mesh = rq
	rw.material_override = M.glass
	rw.position = Vector3(0, 1.15, 1.48)
	rw.rotation.x = 0.6
	cab.add_child(rw)
	sedan_bits.append(rw)
	# side mirror housings outside the front windows
	for sx in [-1.0, 1.0]:
		shell_bits.append(_box(cab, Vector3(0.2, 0.12, 0.08), Vector3(sx * 1.04, 1.02, -0.62), hood_mat))
		shell_bits.append(_box(cab, Vector3(0.17, 0.09, 0.005), Vector3(sx * 1.04, 1.02, -0.578), M.mirror))
	# driver's seatbelt strap, visible when buckled
	belt_strap = _box(cab, Vector3(0.05, 0.85, 0.01), Vector3(-0.42, 0.95, 0.12), M.belt, Vector3(0, 0, 0.72))

func _build_dash() -> void:
	_box(cab, Vector3(1.8, 0.26, 0.42), Vector3(0, 0.85, -0.83), M.dash)
	_box(cab, Vector3(1.8, 0.04, 0.36), Vector3(0, 0.99, -0.85), M.pad)
	sedan_bits.append(_box(cab, Vector3(1.6, 0.025, 0.02), Vector3(0, 0.74, -0.615), M.wood))
	# instrument binnacle
	_box(cab, Vector3(0.48, 0.06, 0.2), Vector3(-0.38, 1.03, -0.7), M.pad)
	# vents
	for vx in [-0.78, -0.07, 0.07, 0.78]:
		var v := _box(cab, Vector3(0.11, 0.05, 0.01), Vector3(vx, 0.935, -0.615), M.button)
		for k in 3: _box(v, Vector3(0.1, 0.004, 0.006), Vector3(0, -0.015 + k * 0.015, 0.005), M.trim)
	# steering column and wheel
	column = _box(cab, Vector3(0.07, 0.07, 0.36), Vector3(-0.38, 0.8, -0.46), M.pad, Vector3(0.35, 0, 0))
	var sw := _node(cab, Vector3(-0.38, 0.86, -0.28), Vector3(0.38, 0, 0))
	wheel_pivot = sw
	wheel_rot = _node(sw, Vector3.ZERO)
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.165; tor.outer_radius = 0.19; tor.rings = 32; tor.ring_segments = 10
	rim.mesh = tor
	rim.material_override = M.rubber
	rim.rotation.x = PI / 2
	wheel_rot.add_child(rim)
	_box(wheel_rot, Vector3(0.33, 0.035, 0.02), Vector3(0, -0.01, 0), M.pad)
	_box(wheel_rot, Vector3(0.035, 0.17, 0.02), Vector3(0, -0.095, 0), M.pad)
	var hub := _box(wheel_rot, Vector3(0.11, 0.09, 0.035), Vector3(0, 0, 0.012), M.pad)
	_label(hub, "MIDTOWN", Vector3(0, 0, 0.018), 0.012, Color(0.7, 0.72, 0.75))
	_ctl(hub, Vector3(0.055, 0.045, 0.02), "Horn (B)", "HORN", hub)
	# steering-wheel buttons: audio on the left spoke, cruise display page on the right
	_button(wheel_rot, Vector3(-0.115, 0.012, 0.012), 0.025, 0.018, "+", "Volume up", "VOL+")
	_button(wheel_rot, Vector3(-0.115, -0.012, 0.012), 0.025, 0.018, "-", "Volume down", "VOL-")
	_button(wheel_rot, Vector3(-0.085, 0.0, 0.012), 0.022, 0.018, ">>", "Next station", "SEEK+")
	_button(wheel_rot, Vector3(0.1, 0.0, 0.012), 0.03, 0.018, "INFO", "Trip computer page", "TRIP")
	_button(wheel_rot, Vector3(0.1, -0.024, 0.012), 0.03, 0.016, "MUTE", "Mute radio", "MUTE")
	# stalks: blinkers and high beam on the left, wipers on the right
	stalk_l = _node(cab, Vector3(-0.47, 0.82, -0.36))
	var sl := _box(stalk_l, Vector3(0.16, 0.022, 0.022), Vector3(-0.08, 0, 0), M.pad)
	_box(stalk_l, Vector3(0.03, 0.03, 0.03), Vector3(-0.165, 0, 0), M.button)
	_ctl(stalk_l, Vector3(0.09, 0.02, 0.02), "Blinker stalk: click up for right, right-click down for left (Z / C)", "STALK_L", sl, Vector3(-0.09, 0, 0))
	var hi := _box(stalk_l, Vector3(0.025, 0.026, 0.026), Vector3(-0.19, 0, 0), M.button)
	_ctl(hi, Vector3(0.015, 0.016, 0.016), "High beam (K)", "HIGH", hi)
	stalk_r = _node(cab, Vector3(-0.29, 0.82, -0.36))
	var sr := _box(stalk_r, Vector3(0.16, 0.022, 0.022), Vector3(0.08, 0, 0), M.pad)
	_ctl(stalk_r, Vector3(0.09, 0.02, 0.02), "Wiper stalk: click faster, right-click slower (X)", "STALK_R", sr, Vector3(0.09, 0, 0))
	var wb := _box(stalk_r, Vector3(0.03, 0.028, 0.028), Vector3(0.175, 0, 0), M.button)
	_label(wb, "~", Vector3(0, 0, 0.015), 0.018)
	_ctl(wb, Vector3(0.016, 0.016, 0.016), "Washer, hold (J)", "WASH", wb)
	# headlight switch left of the wheel, START right of it
	var hk := _knob(cab, Vector3(-0.72, 0.84, -0.61), 0.028, "Headlight switch: off, parking, headlights (L)", "LIGHTS", "lights")
	_label(cab, "0      PARK      ON", Vector3(-0.72, 0.885, -0.612), 0.009)
	var sb := _disc(cab, 0.024, 0.02, Vector3(-0.155, 0.79, -0.6), M.button)
	sb.material_override = sb.material_override.duplicate()
	var sbl := _label(cab, "ENGINE\nSTART\nSTOP", Vector3(-0.155, 0.79, -0.588), 0.022, Color(0.9, 0.9, 0.88), 32)
	sbl.pixel_size = 0.00022
	var ring := _disc(cab, 0.027, 0.012, Vector3(-0.155, 0.79, -0.604), _glow(0x333333))
	ring.material_override = ring.material_override.duplicate()
	leds["START"] = ring
	_ctl(sb, Vector3(0.024, 0.024, 0.02), "Engine START/STOP (I). Hold the brake (S) to start", "START", sb)
	# glovebox
	glove_lid = _node(cab, Vector3(0.42, 0.62, -0.6))
	var lid := _box(glove_lid, Vector3(0.38, 0.13, 0.02), Vector3(0, 0.065, 0), M.dash)
	_box(lid, Vector3(0.06, 0.012, 0.012), Vector3(0, 0.035, 0.012), M.trim)
	_ctl(glove_lid, Vector3(0.19, 0.065, 0.02), "Glovebox", "GLOVE", lid, Vector3(0, 0.065, 0))
	var bin := _box(cab, Vector3(0.36, 0.12, 0.18), Vector3(0.42, 0.67, -0.72), M.carpet)
	var manual := _box(bin, Vector3(0.15, 0.03, 0.11), Vector3(-0.05, -0.04, 0.0), M.paper)
	var ml := _label(manual, "OWNER'S\nMANUAL", Vector3(0, 0.016, 0), 0.016, Color(0.15, 0.15, 0.2), 32)
	ml.rotation.x = -PI / 2
	_box(bin, Vector3(0.08, 0.02, 0.05), Vector3(0.1, -0.05, 0.02), M.trim)

# ---------- instrument cluster ----------
func _dial_tex(redline: float) -> ImageTexture:
	var s := 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(128, 128)
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(c)
			if d < 126: img.set_pixel(x, y, Color(0.03, 0.035, 0.045) if d < 121 else Color(0.55, 0.57, 0.6))
	for i in 41:
		var f := i / 40.0
		var a := deg_to_rad(225.0 - 270.0 * f)
		var major := i % 5 == 0
		var col := Color(0.95, 0.25, 0.2) if f >= redline else Color(0.92, 0.92, 0.9)
		var r0 := 96.0 if major else 106.0
		var r := r0
		while r < 118.0:
			var p := c + Vector2(cos(a), -sin(a)) * r
			var w := 3 if major else 1
			img.fill_rect(Rect2i(int(p.x) - w / 2, int(p.y) - w / 2, w + 1, w + 1), col)
			r += 0.7
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _dial(parent: Node3D, pos: Vector3, r: float, labels: Array, redline: float, key: String, title: String) -> void:
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(r * 2, r * 2)
	face.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _dial_tex(redline)
	face.material_override = m
	dial_mats.append(m)
	face.position = pos + Vector3(0, 0, 0.001)
	parent.add_child(face)
	for i in labels.size():
		var f := float(i) / (labels.size() - 1)
		var a := deg_to_rad(225.0 - 270.0 * f)
		_label(parent, str(labels[i]), pos + Vector3(cos(a), sin(a), 0) * r * 0.64, r * 0.12, Color(0.92, 0.92, 0.9))
	_label(parent, title, pos + Vector3(0, -r * 0.42, 0), r * 0.1, Color(0.7, 0.72, 0.75))
	var pv := _node(parent, pos + Vector3(0, 0, 0.004))
	_box(pv, Vector3(r * 0.04, r * 0.85, 0.002), Vector3(0, r * 0.32, 0), _glow(0xff3b26))
	_disc(pv, r * 0.09, 0.006, Vector3(0, 0, 0.002), M.button)
	needles[key] = pv

func _build_cluster() -> void:
	var cl := _node(cab, Vector3(-0.38, 0.9, -0.612))
	legacy_cluster = cl
	_box(cl, Vector3(0.46, 0.17, 0.004), Vector3(0, 0, -0.003), M.panel)
	_dial(cl, Vector3(-0.115, 0, 0), 0.07, [0, 1, 2, 3, 4, 5, 6, 7, 8], 0.75, "rpm", "x1000 r/min")
	_dial(cl, Vector3(0.115, 0, 0), 0.07, [0, 40, 80, 120, 160, 200, 240], 2.0, "speed", "km/h")
	lcd = _label(cl, "", Vector3(0, 0.0, 0.002), 0.011, Color(0.75, 0.9, 1.0), 32)
	lcd.pixel_size = 0.011 / 32.0
	prnd = _label(cl, "P", Vector3(0, 0.045, 0.002), 0.026, Color(1, 1, 1))
	# fuel and temperature bar gauges
	for g in [["fuel", -0.06, "E", "F"], ["temp", 0.012, "C", "H"]]:
		_label(cl, g[2], Vector3(-0.045, -0.058 + (0.012 if g[0] == "temp" else 0.0), 0.002), 0.009)
		_label(cl, g[3], Vector3(0.045, -0.058 + (0.012 if g[0] == "temp" else 0.0), 0.002), 0.009)
		var y := -0.058 + (0.012 if g[0] == "temp" else 0.0)
		_box(cl, Vector3(0.07, 0.005, 0.001), Vector3(0, y, 0.001), _glow(0x1a1d22))
		var bp := _node(cl, Vector3(-0.035, y, 0.002))
		_box(bp, Vector3(1, 0.005, 0.001), Vector3(0.5, 0, 0), _glow(0xf0c050 if g[0] == "fuel" else 0x7fc8ff))
		bars[g[0]] = bp
	# telltales
	var tt := [["L", "<", 0x30ff60], ["R", ">", 0x30ff60], ["LOW", "LO", 0x30ff60], ["HIGH", "HI", 0x4a8cff], ["PARK", "(P)", 0xff3020],
		["BELT", "BELT", 0xff3020], ["ENG", "ENG", 0xffa020], ["BATT", "BATT", 0xff3020], ["FUEL", "FUEL", 0xffa020], ["DOOR", "LOCK", 0x30ff60]]
	for i in tt.size():
		var x := -0.19 + i * 0.042
		var l := _label(cl, tt[i][1], Vector3(x, 0.072, 0.002), 0.011, Color(0.12, 0.12, 0.12), 32)
		l.set_meta("on", City.hexc(tt[i][2]))
		lamps[tt[i][0]] = l
	var tb := _box(cl, Vector3(0.012, 0.012, 0.012), Vector3(0.205, -0.07, 0.006), M.button)
	_ctl(tb, Vector3(0.008, 0.008, 0.01), "Trip computer: click next page, right-click resets trip", "TRIP", tb)

# ---------- centre stack: hazards, radio, climate ----------
func _build_stack() -> void:
	var s := _node(cab, Vector3(0, 0, -0.6))
	legacy_stack = s
	_box(s, Vector3(0.28, 0.46, 0.04), Vector3(0, 0.71, -0.01), M.dash)
	_box(s, Vector3(0.27, 0.004, 0.005), Vector3(0, 0.905, 0.012), M.trim)
	_box(s, Vector3(0.27, 0.004, 0.005), Vector3(0, 0.735, 0.012), M.trim)
	# hazard button: red triangle that flashes
	var hz := _box(s, Vector3(0.045, 0.03, 0.014), Vector3(0, 0.955, 0.015), M.button)
	var tri := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.011; tm.bottom_radius = 0.011; tm.height = 0.003; tm.radial_segments = 3; tm.rings = 1
	tri.mesh = tm
	tri.material_override = _glow(0x5a1010)
	tri.rotation = Vector3(PI / 2, 0, 0)
	tri.rotate_object_local(Vector3.UP, PI / 2)
	tri.position = Vector3(0, -0.002, 0.008)
	hz.add_child(tri)
	leds["HAZ"] = tri
	_ctl(hz, Vector3(0.023, 0.015, 0.012), "Hazard lights (H)", "HAZARD", hz)
	# door lock buttons beside the hazards
	_button(s, Vector3(-0.07, 0.955, 0.015), 0.035, 0.025, "LOCK", "Lock doors", "LOCK", "LOCK")
	_button(s, Vector3(0.07, 0.955, 0.015), 0.035, 0.025, "UNLK", "Unlock doors", "UNLOCK")
	# radio head unit
	_box(s, Vector3(0.24, 0.07, 0.006), Vector3(0, 0.865, 0.013), M.panel)
	radio_lcd = _label(s, "", Vector3(0, 0.865, 0.017), 0.011, Color(0.55, 1.0, 0.75), 32)
	radio_lcd.pixel_size = 0.011 / 32.0
	_knob(s, Vector3(-0.1, 0.79, 0.012), 0.017, "Radio power and volume: click louder, right-click quieter. Press R for power", "VOL", "vol")
	_label(s, "PWR VOL", Vector3(-0.1, 0.766, 0.013), 0.006)
	_knob(s, Vector3(0.1, 0.79, 0.012), 0.017, "Tune: click next station, right-click previous", "TUNE", "tune")
	_label(s, "TUNE", Vector3(0.1, 0.766, 0.013), 0.006)
	for i in 6:
		_button(s, Vector3(-0.0625 + i * 0.025, 0.8, 0.014), 0.021, 0.018, str(i + 1), "Preset %d: %s (%d)" % [i + 1, CarSynth.STATIONS[i]["name"], i + 1], "P%d" % i, "P%d" % i)
	_button(s, Vector3(-0.045, 0.772, 0.014), 0.03, 0.014, "SEEK<", "Seek down", "SEEK-")
	_button(s, Vector3(0.0, 0.772, 0.014), 0.03, 0.014, "AUDIO", "Radio power (R)", "RADIO")
	_button(s, Vector3(0.045, 0.772, 0.014), 0.03, 0.014, "SEEK>", "Seek up", "SEEK+")
	_box(s, Vector3(0.14, 0.004, 0.004), Vector3(0, 0.752, 0.013), M.rubber)   # CD slot
	# climate
	_box(s, Vector3(0.12, 0.03, 0.005), Vector3(0, 0.705, 0.013), M.panel)
	clim_lcd = _label(s, "", Vector3(0, 0.705, 0.017), 0.01, Color(1.0, 0.75, 0.4), 32)
	clim_lcd.pixel_size = 0.01 / 32.0
	_knob(s, Vector3(-0.095, 0.66, 0.012), 0.024, "Temperature: click warmer, right-click cooler", "TEMP", "temp")
	_label(s, "COLD     HOT", Vector3(-0.095, 0.692, 0.013), 0.006, Color(0.6, 0.75, 1.0))
	_knob(s, Vector3(0.095, 0.66, 0.012), 0.024, "Fan speed: click more, right-click less", "FAN", "fan")
	_label(s, "0  FAN  5", Vector3(0.095, 0.692, 0.013), 0.006)
	_button(s, Vector3(-0.03, 0.67, 0.014), 0.04, 0.024, "A/C", "Air conditioning", "AC", "AC")
	_button(s, Vector3(0.03, 0.67, 0.014), 0.04, 0.024, "REC", "Recirculation", "RECIRC", "RECIRC")
	_button(s, Vector3(-0.03, 0.638, 0.014), 0.04, 0.024, "R.DEF", "Rear window defroster", "DEF", "DEF")
	_button(s, Vector3(0.03, 0.638, 0.014), 0.04, 0.024, "AUTO", "Automatic climate", "AUTO", "AUTO")
	_button(s, Vector3(-0.095, 0.605, 0.014), 0.04, 0.022, "SEAT", "Driver seat heater (3 levels)", "HEAT_D", "HEAT_D")
	_button(s, Vector3(0.095, 0.605, 0.014), 0.04, 0.022, "SEAT", "Passenger seat heater (3 levels)", "HEAT_P", "HEAT_P")
	_box(s, Vector3(0.12, 0.05, 0.006), Vector3(0, 0.56, 0.01), M.rubber)   # phone tray
	_box(s, Vector3(0.02, 0.012, 0.006), Vector3(0.05, 0.585, 0.012), M.trim) # USB

# ---------- console: gear selector, parking brake, belt buckle ----------
func _build_console() -> void:
	_box(cab, Vector3(0.24, 0.24, 1.1), Vector3(0, 0.46, -0.05), M.dash)
	_box(cab, Vector3(0.22, 0.01, 1.05), Vector3(0, 0.585, -0.05), M.pad)
	_box(cab, Vector3(0.12, 0.004, 0.2), Vector3(0, 0.592, -0.3), M.button)
	prnd_plate()
	gear_lever = _node(cab, Vector3(0, 0.59, -0.3))
	_box(gear_lever, Vector3(0.025, 0.12, 0.025), Vector3(0, 0.06, 0), M.trim)
	var gk := _box(gear_lever, Vector3(0.05, 0.07, 0.07), Vector3(0, 0.13, 0), M.pad)
	_ctl(gear_lever, Vector3(0.03, 0.07, 0.04), "Gear selector P R N D: click toward D, right-click toward P (E / Q)", "GEAR", gk, Vector3(0, 0.1, 0))
	# parking brake lever
	hb_lever = _node(cab, Vector3(0, 0.6, 0.05))
	var hl := _box(hb_lever, Vector3(0.035, 0.03, 0.26), Vector3(0, 0, 0.13), M.pad)
	_box(hb_lever, Vector3(0.02, 0.02, 0.03), Vector3(0, 0, 0.27), M.trim)
	_ctl(hb_lever, Vector3(0.025, 0.025, 0.14), "Parking brake (P)", "PARKBRAKE", hl, Vector3(0, 0, 0.13))
	# cupholders and the seatbelt buckle
	for z in [-0.08, -0.0]:
		var cup := _disc(cab, 0.035, 0.004, Vector3(0.0, 0.592, z), M.rubber)
		cup.rotation.x = 0
	var bk := _box(cab, Vector3(0.03, 0.07, 0.03), Vector3(-0.15, 0.62, 0.28), M.rubber)
	_box(bk, Vector3(0.018, 0.01, 0.022), Vector3(0, 0.025, 0.0), _glow(0xb02020))
	_ctl(bk, Vector3(0.02, 0.04, 0.02), "Seatbelt (N)", "BELT", bk)
	# armrest lid
	_box(cab, Vector3(0.22, 0.05, 0.3), Vector3(0, 0.62, 0.36), M.seat2)

func prnd_plate() -> void:
	var pl := _label(cab, "P\nR\nN\nD", Vector3(0.045, 0.596, -0.3), 0.07, Color(0.85, 0.85, 0.85), 32)
	pl.rotation.x = -PI / 2
	pl.pixel_size = 0.0005
	pl.modulate = Color(0.75, 0.75, 0.75)

# ---------- doors: armrest switches, handles, side glass ----------
func _build_doors() -> void:
	var names := ["Driver window", "Passenger window", "Rear left window", "Rear right window"]
	for side in [-1.0, 1.0]:
		var x: float = side * 0.9
		var dp := [_box(cab, Vector3(0.06, 0.62, 1.3), Vector3(x, 0.67, -0.2), M.door),
			_box(cab, Vector3(0.06, 0.62, 0.9), Vector3(x, 0.67, 0.9), M.door),
			_box(cab, Vector3(0.012, 0.06, 1.2), Vector3(x - side * 0.03, 0.95, -0.22), M.wood),
			_box(cab, Vector3(0.1, 0.05, 0.5), Vector3(x - side * 0.07, 0.62, -0.15), M.door),   # armrest
			_box(cab, Vector3(0.04, 0.12, 0.4), Vector3(x - side * 0.04, 0.45, -0.3), M.carpet), # pocket
			_box(cab, Vector3(0.012, 0.05, 0.12), Vector3(x - side * 0.034, 0.76, 0.9), M.button)]
		if side > 0: door_r_bits.append_array(dp)
		else: sedan_rear_l.append(dp[1])
		# window glass: front and rear on each side
		for wi in 2:
			var g := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(1.2 if wi == 0 else 0.82, 0.42)
			g.mesh = q
			g.material_override = M.glass
			g.rotation.y = PI / 2
			g.position = Vector3(side * 0.91, 1.17, -0.27 if wi == 0 else 0.9)
			cab.add_child(g)
			windows.append([g, 1.17])
	# windows order: 0 driver front, 1 rear left (driver side), 2 passenger front, 3 rear right
	windows = [windows[0], windows[2], windows[1], windows[3]]
	# driver door handle and switches on the driver's armrest
	_box(cab, Vector3(0.012, 0.05, 0.13), Vector3(-0.866, 0.76, -0.42), M.button)
	var dh := _box(cab, Vector3(0.014, 0.022, 0.09), Vector3(-0.856, 0.76, -0.42), M.chrome)
	_ctl(dh, Vector3(0.02, 0.025, 0.06), "Door handle: get out (F)", "EXIT", dh)
	var arm := _node(cab, Vector3(-0.83, 0.648, -0.2))
	var zs := [-0.07, -0.03, 0.01, 0.05]
	for i in 4:
		var sw := _box(arm, Vector3(0.025, 0.012, 0.03), Vector3(0, 0, zs[i]), M.button)
		sw.rotation.x = -0.15
		_ctl(sw, Vector3(0.016, 0.012, 0.018), names[i] + (" (O)" if i == 0 else ""), "WIN%d" % i, sw)
	var wl := _box(arm, Vector3(0.022, 0.01, 0.02), Vector3(0.0, 0, 0.095), M.button)
	_ctl(wl, Vector3(0.015, 0.012, 0.014), "Window lock for passengers", "WINLOCK", wl)
	var wled := _box(wl, Vector3(0.006, 0.003, 0.006), Vector3(0, 0.006, 0), _glow(0x332a10))
	wled.material_override = wled.material_override.duplicate()
	leds["WINLOCK"] = wled
	var lk := _box(arm, Vector3(0.022, 0.01, 0.03), Vector3(0.0, 0, -0.12), M.button)
	_ctl(lk, Vector3(0.015, 0.012, 0.02), "Door lock switch", "LOCK", lk)

# ---------- roof: mirror, dome light, visors ----------
func _build_roof() -> void:
	var oc := _box(cab, Vector3(0.26, 0.04, 0.16), Vector3(0, 1.36, -0.34), M.pad)
	sedan_bits.append(oc)
	var db := _box(oc, Vector3(0.05, 0.012, 0.03), Vector3(0, -0.022, 0.02), M.button)
	_ctl(db, Vector3(0.03, 0.012, 0.02), "Dome light (M)", "DOME", db)
	_box(oc, Vector3(0.06, 0.008, 0.05), Vector3(-0.08, -0.02, 0), _glow(0x8a8578))
	_box(oc, Vector3(0.06, 0.008, 0.05), Vector3(0.08, -0.02, 0), _glow(0x8a8578))
	dome = OmniLight3D.new()
	dome.position = Vector3(0, 1.3, -0.2)
	dome.omni_range = 1.8
	dome.light_energy = 0.9
	dome.light_color = Color(1.0, 0.9, 0.75)
	dome.visible = false
	cab.add_child(dome)
	# visors
	for sx in [-0.42, 0.42]:
		var pv := _node(cab, Vector3(sx, 1.37, -0.52))
		sedan_bits.append(pv)
		var v := _box(pv, Vector3(0.36, 0.015, 0.17), Vector3(0, -0.01, 0.085), M.liner)
		_ctl(pv, Vector3(0.18, 0.02, 0.09), "Sun visor", "VISOR_L" if sx < 0 else "VISOR_R", v, Vector3(0, -0.01, 0.085))
		_box(v, Vector3(0.12, 0.002, 0.07), Vector3(0.05, -0.009, 0.0), M.chrome)
		visors.append(pv)

# ---------- the hypercar's cockpit ----------
## Laid over the shared controls when you drive the Vind RS: carbon and black alcantara with orange
## stitching, two carbon buckets with harnesses, a flat-bottomed wheel with shift lights and
## paddles, a digital display hiding the sedan dials, a glass roof with a carbon spine, the low
## painted nose and fender tops ahead of you, orange mood lighting and a row of toggle switches.
func _build_hyper() -> void:
	hyper_kit = Node3D.new()
	cab.add_child(hyper_kit)
	hyper_kit.visible = false
	var carbon := _mat(0x1b1c1f, 0.28, 0.35)
	var alc := _mat(0x131315, 1.0)
	var orange := _mat(0xf28a12, 0.4)
	var glow_o := _glow(0xff8a1e)
	var k := hyper_kit
	# buckets: a carbon shell, padded inserts, orange stitching, a four-point harness
	for sx in [-0.38, 0.38]:
		var b := _node(k, Vector3(sx, 0, 0.38))
		_box(b, Vector3(0.54, 0.1, 0.56), Vector3(0, 0.38, 0), carbon)
		_box(b, Vector3(0.42, 0.06, 0.5), Vector3(0, 0.45, 0.0), alc)
		_box(b, Vector3(0.56, 0.86, 0.12), Vector3(0, 0.86, 0.3), carbon, Vector3(-0.22, 0, 0))
		_box(b, Vector3(0.38, 0.7, 0.04), Vector3(0, 0.84, 0.23), alc, Vector3(-0.22, 0, 0))
		for bx in [-0.24, 0.24]:
			_box(b, Vector3(0.08, 0.5, 0.3), Vector3(bx, 0.78, 0.2), carbon, Vector3(-0.22, 0, 0))      # side bolsters
			_box(b, Vector3(0.06, 0.12, 0.5), Vector3(bx, 0.5, 0.0), carbon)
		_box(b, Vector3(0.008, 0.66, 0.006), Vector3(0, 0.84, 0.205), orange, Vector3(-0.22, 0, 0))   # stitching
		_box(b, Vector3(0.16, 0.06, 0.03), Vector3(0, 1.08, 0.31), _glow(0x2a2a2c), Vector3(-0.22, 0, 0))   # harness slot
		for hx in [-0.1, 0.1]:
			_box(b, Vector3(0.05, 0.62, 0.01), Vector3(hx, 0.82, 0.16), orange, Vector3(-0.2, 0, 0))  # shoulder straps
		_box(b, Vector3(0.36, 0.05, 0.01), Vector3(0, 0.56, 0.0), orange)                              # lap belt
		_box(b, Vector3(0.08, 0.08, 0.02), Vector3(0, 0.56, -0.01), M.chrome)                          # buckle
	# carbon centre tunnel with toggle switches and the start button under a red flip cover
	_box(k, Vector3(0.24, 0.32, 1.1), Vector3(0, 0.5, -0.05), carbon)
	_box(k, Vector3(0.2, 0.02, 0.9), Vector3(0, 0.665, -0.05), alc)
	for i in 5:
		var tz := -0.42 + i * 0.07
		_box(k, Vector3(0.03, 0.012, 0.03), Vector3(0, 0.68, tz), M.chrome)
		_box(k, Vector3(0.008, 0.045, 0.008), Vector3(0, 0.7, tz), M.chrome, Vector3(-0.4, 0, 0))
	var cover := _node(k, Vector3(0.0, 0.69, -0.58), Vector3(-1.1, 0, 0))
	_box(cover, Vector3(0.06, 0.012, 0.07), Vector3(0, 0, 0.035), _mat(0xd01818, 0.3))
	var sb := _disc(k, 0.024, 0.02, Vector3(0, 0.69, -0.58), _mat(0xd01818, 0.4), 16)
	sb.rotation.x = -PI / 2
	_ctl(sb, Vector3(0.025, 0.02, 0.025), "Engine START/STOP (I). Hold the brake (S) to start", "START", sb)
	# carbon over the dash and doors, orange mood light along their edges
	_box(k, Vector3(1.78, 0.012, 0.3), Vector3(0, 1.005, -0.84), carbon)
	_box(k, Vector3(1.6, 0.008, 0.008), Vector3(0, 0.72, -0.62), glow_o)
	for sx in [-1.0, 1.0]:
		_box(k, Vector3(0.008, 0.008, 1.2), Vector3(sx * 0.85, 0.96, -0.2), glow_o)
		_box(k, Vector3(0.05, 0.03, 1.2), Vector3(sx * 0.86, 0.985, -0.2), carbon)
	# digital driver's display in front of the old dials: big speed, gear, an rpm bar
	# a slim screen low in the binnacle, read through the top of the wheel; it stays under the
	# line of the dash so it never blocks the road
	var dd := _node(k, Vector3(-0.38, 0.935, -0.598), Vector3(-0.32, 0, 0))   # just in front of the sedan dials
	_box(dd, Vector3(0.34, 0.11, 0.01), Vector3(0, 0, 0), _glow(0x050607))
	_box(dd, Vector3(0.36, 0.13, 0.012), Vector3(0, 0, -0.008), carbon)
	_box(dd, Vector3(0.38, 0.015, 0.07), Vector3(0, 0.065, 0.02), carbon)        # a hood over it
	hyper_spd = _label(dd, "", Vector3(-0.02, -0.005, 0.007), 0.05, Color(1, 1, 1), 96)
	_label(dd, "KM/H", Vector3(-0.02, -0.042, 0.007), 0.011, Color(0.7, 0.72, 0.75))
	hyper_gear = _label(dd, "", Vector3(0.12, -0.005, 0.007), 0.045, Color(1.0, 0.6, 0.15), 96)
	_box(dd, Vector3(0.3, 0.008, 0.002), Vector3(0, 0.04, 0.006), _glow(0x1a1d22))
	hyper_rpm = _node(dd, Vector3(-0.15, 0.04, 0.008))
	_box(hyper_rpm, Vector3(1, 0.008, 0.002), Vector3(0.5, 0, 0), glow_o)
	# the wheel: flat bottom, an orange top marker, shift lights, paddles (on the shared wheel, so
	# they turn with it, but only shown in the hypercar)
	hyper_wheel = _node(wheel_rot, Vector3.ZERO)
	hyper_wheel.visible = false
	_box(hyper_wheel, Vector3(0.2, 0.04, 0.03), Vector3(0, -0.17, 0), alc)
	_box(hyper_wheel, Vector3(0.014, 0.02, 0.03), Vector3(0, 0.178, 0), orange)
	for i in 9:
		var hx := -0.08 + i * 0.02
		var led := _box(hyper_wheel, Vector3(0.012, 0.008, 0.008), Vector3(hx, 0.12, 0.02), _glow(0x202020))
		hyper_leds.append(led)
	for sx in [-1.0, 1.0]:
		_box(hyper_wheel, Vector3(0.03, 0.09, 0.012), Vector3(sx * 0.14, 0.03, -0.04), carbon)
	# the glass roof and its carbon spine; the low nose and fender tops ahead
	var roof := MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(1.5, 1.6)
	roof.mesh = rq
	var tint := StandardMaterial3D.new()
	tint.albedo_color = Color(0.1, 0.12, 0.14, 0.45)
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.cull_mode = BaseMaterial3D.CULL_DISABLED
	roof.material_override = tint
	roof.position = Vector3(0, 1.33, 0.35)
	roof.rotation.x = PI / 2 + 0.08
	k.add_child(roof)
	_box(k, Vector3(0.12, 0.04, 1.7), Vector3(0, 1.36, 0.35), carbon, Vector3(0.08, 0, 0))
	_box(k, Vector3(1.3, 0.04, 0.9), Vector3(0, 0.82, -1.45), hood_mat, Vector3(0.22, 0, 0))
	for sx in [-1.0, 1.0]:
		_box(k, Vector3(0.24, 0.1, 0.9), Vector3(sx * 0.86, 0.86, -1.5), hood_mat, Vector3(0.18, 0, 0))   # fender crowns
	_box(k, Vector3(1.0, 0.03, 0.05), Vector3(0, 0.92, -1.0), carbon)

# ---------- the rally car's cockpit ----------
## Laid over the shared controls in the Ulv R4: a steel roll cage (main hoop, A-pillar bars, roof
## bars, door bars in an X), two deep buckets in blue with blue harnesses, bare painted metal, a
## suede wheel with a yellow top marker, a slim display (speed, gear, rpm bar, shift lights and the
## lap timer), a tall sequential gear lever and a hydraulic handbrake lever beside it that yanks
## back when you hold Space, a switch panel, the co-driver's tripmaster and pace notes, and a fire
## extinguisher between the seats.
func _rod(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r; c.bottom_radius = r; c.height = a.distance_to(b); c.radial_segments = 10; c.rings = 1
	mi.mesh = c
	mi.material_override = m
	var d := (b - a).normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x := up.cross(d).normalized()
	mi.transform = Transform3D(Basis(x, d, x.cross(d)), (a + b) * 0.5)
	parent.add_child(mi)
	return mi

func _build_rally() -> void:
	rally_kit = Node3D.new()
	cab.add_child(rally_kit)
	rally_kit.visible = false
	var k := rally_kit
	var cage := _mat(0xe8e8e4, 0.4, 0.4)
	var blue := _mat(0x1d3a8a, 1.0)
	var blue_s := _mat(0x2a5ad8, 0.9)
	var yellow := _mat(0xf2c21a, 0.6)
	var black := _mat(0x141416, 0.8)
	var metal := _mat(0x3a3c40, 0.5, 0.5)
	# the roll cage
	var r := 0.022
	for sx: float in [-1.0, 1.0]:
		_rod(k, Vector3(sx * 0.78, 0.36, 0.78), Vector3(sx * 0.74, 1.3, 0.72), r, cage)            # main hoop legs
		_rod(k, Vector3(sx * 0.8, 0.42, -0.66), Vector3(sx * 0.7, 1.3, -0.2), r, cage)             # A-pillar bars
		_rod(k, Vector3(sx * 0.7, 1.3, -0.2), Vector3(sx * 0.74, 1.3, 0.72), r, cage)               # roof bars
		_rod(k, Vector3(sx * 0.82, 0.45, -0.55), Vector3(sx * 0.82, 0.88, 0.7), r, cage)             # door bars, an X
		_rod(k, Vector3(sx * 0.82, 0.88, -0.45), Vector3(sx * 0.82, 0.45, 0.72), r, cage)
		_rod(k, Vector3(sx * 0.74, 1.3, 0.72), Vector3(sx * 0.6, 0.6, 1.6), r, cage)               # back stays
	_rod(k, Vector3(-0.74, 1.3, 0.72), Vector3(0.74, 1.3, 0.72), r, cage)
	_rod(k, Vector3(-0.7, 1.3, -0.2), Vector3(0.7, 1.3, -0.2), r, cage)
	_rod(k, Vector3(-0.76, 0.5, 0.76), Vector3(0.74, 1.28, 0.72), r, cage)                          # hoop diagonal
	_rod(k, Vector3(-0.7, 1.3, -0.2), Vector3(0.74, 1.3, 0.72), r * 0.9, cage)                     # roof X
	_rod(k, Vector3(0.7, 1.3, -0.2), Vector3(-0.74, 1.3, 0.72), r * 0.9, cage)
	_rod(k, Vector3(-0.8, 0.95, -0.62), Vector3(0.8, 0.95, -0.62), r, cage)                        # dash bar
	for p in [Vector3(-0.78, 0.36, 0.78), Vector3(0.78, 0.36, 0.78), Vector3(-0.8, 0.42, -0.66), Vector3(0.8, 0.42, -0.66)]:
		_box(k, Vector3(0.1, 0.01, 0.1), p, metal)                                                   # feet plates
	# a bare roof panel in body colour, a grab handle
	_box(k, Vector3(1.7, 0.03, 1.9), Vector3(0, 1.37, 0.4), hood_mat)
	# buckets: deep shells, wings at the head, blue cloth, blue harnesses
	for sx: float in [-0.38, 0.38]:
		var b := _node(k, Vector3(sx, 0, 0.38))
		_box(b, Vector3(0.5, 0.1, 0.52), Vector3(0, 0.38, 0), black)
		_box(b, Vector3(0.42, 0.06, 0.48), Vector3(0, 0.45, 0.0), blue)
		_box(b, Vector3(0.52, 0.92, 0.1), Vector3(0, 0.88, 0.3), black, Vector3(-0.16, 0, 0))
		_box(b, Vector3(0.38, 0.78, 0.04), Vector3(0, 0.86, 0.24), blue, Vector3(-0.16, 0, 0))
		for bx: float in [-0.24, 0.24]:
			_box(b, Vector3(0.06, 0.6, 0.3), Vector3(bx, 0.8, 0.18), black, Vector3(-0.16, 0, 0))
			_box(b, Vector3(0.08, 0.22, 0.24), Vector3(bx * 0.9, 1.22, 0.3), black, Vector3(-0.16, 0, 0))    # head wings
			_box(b, Vector3(0.06, 0.16, 0.48), Vector3(bx, 0.5, 0.0), black)
		for hx: float in [-0.1, 0.1]:
			_box(b, Vector3(0.05, 0.66, 0.01), Vector3(hx, 0.83, 0.16), blue_s, Vector3(-0.16, 0, 0))
		_box(b, Vector3(0.36, 0.05, 0.01), Vector3(0, 0.56, 0.0), blue_s)
		_box(b, Vector3(0.08, 0.09, 0.02), Vector3(0, 0.56, -0.01), M.chrome)
	# the wheel: suede, deep dish, a yellow top marker
	# (on the shared wheel, so it turns with it, but only shown in the rally car)
	rally_wheel = _node(wheel_rot, Vector3.ZERO)
	rally_wheel.visible = false
	_box(rally_wheel, Vector3(0.03, 0.022, 0.034), Vector3(0, 0.178, 0), yellow)
	_box(rally_wheel, Vector3(0.36, 0.04, 0.03), Vector3(0, 0.0, -0.03), black)
	# the display on the column: speed, gear, rpm bar, shift lights, the lap timer
	var dd := _node(k, Vector3(-0.38, 0.975, -0.6), Vector3(-0.32, 0, 0))     # over the sedan dials, above the rim
	_box(dd, Vector3(0.34, 0.13, 0.01), Vector3.ZERO, _glow(0x050607))
	_box(dd, Vector3(0.37, 0.15, 0.03), Vector3(0, 0, -0.016), black)
	_box(dd, Vector3(0.39, 0.015, 0.08), Vector3(0, 0.075, 0.02), black)
	# a plain hub over the wheel's centre
	var hc := _box(rally_wheel, Vector3(0.12, 0.1, 0.01), Vector3(0, 0, 0.031), black)
	_label(hc, "ULV", Vector3(0, 0, 0.006), 0.022, Color(0.95, 0.78, 0.1))
	rally_spd = _label(dd, "", Vector3(-0.08, 0.008, 0.007), 0.05, Color(1, 1, 1), 96)
	rally_gear = _label(dd, "", Vector3(0.06, 0.008, 0.007), 0.06, Color(1.0, 0.8, 0.15), 96)
	rally_lap = _label(dd, "", Vector3(0.0, -0.046, 0.007), 0.022, Color(0.6, 0.85, 1.0), 64)
	_label(dd, "KM/H", Vector3(-0.08, -0.022, 0.007), 0.01, Color(0.7, 0.72, 0.75))
	_box(dd, Vector3(0.26, 0.008, 0.002), Vector3(0, 0.044, 0.006), _glow(0x1a1d22))
	rally_rpm = _node(dd, Vector3(-0.13, 0.05, 0.008))
	_box(rally_rpm, Vector3(1, 0.008, 0.002), Vector3(0.5, 0, 0), _glow(0x40c0ff))
	for i in 6:
		var led := _box(dd, Vector3(0.018, 0.01, 0.008), Vector3(-0.075 + i * 0.03, 0.062, 0.007), _glow(0x202020))
		led.material_override = led.material_override.duplicate()
		rally_leds.append(led)
	# the switch panel in the middle of the bare dash, START under a red flip cover
	var sp := _node(k, Vector3(0.02, 0.86, -0.62))
	_box(sp, Vector3(0.3, 0.14, 0.012), Vector3.ZERO, black)
	var names := ["IGN", "FUEL", "FAN", "SPOT", "WIPE"]
	for i in 5:
		var tx := -0.11 + i * 0.055
		_box(sp, Vector3(0.012, 0.02, 0.03), Vector3(tx, 0.02, 0.015), M.chrome, Vector3(-0.5, 0, 0))
		_label(sp, names[i], Vector3(tx, -0.025, 0.007), 0.008, Color(0.9, 0.9, 0.85), 32)
	var sb := _disc(sp, 0.018, 0.02, Vector3(0.11, -0.045, 0.01), _mat(0xd01818, 0.4), 16)
	_ctl(sb, Vector3(0.02, 0.02, 0.02), "Engine START/STOP (I). Hold the brake (S) to start", "START", sb)
	# the tall sequential lever and the hydraulic handbrake behind it
	rally_shift = _node(k, Vector3(-0.08, 0.6, -0.2))
	_box(rally_shift, Vector3(0.022, 0.34, 0.022), Vector3(0, 0.17, 0), M.chrome)
	var sk := _box(rally_shift, Vector3(0.045, 0.1, 0.045), Vector3(0, 0.36, 0), black)
	_ctl(rally_shift, Vector3(0.03, 0.06, 0.03), "Gear lever P R N D: click toward D, right-click toward P (E / Q); it kicks with every upshift", "GEAR", sk, Vector3(0, 0.36, 0))
	_box(k, Vector3(0.1, 0.08, 0.16), Vector3(-0.08, 0.6, -0.2), metal)
	rally_hb = _node(k, Vector3(-0.08, 0.6, 0.0))
	_box(rally_hb, Vector3(0.024, 0.46, 0.024), Vector3(0, 0.23, 0), metal)
	_box(rally_hb, Vector3(0.04, 0.12, 0.04), Vector3(0, 0.44, 0), _mat(0xd01818, 0.5))
	_box(k, Vector3(0.08, 0.1, 0.2), Vector3(-0.08, 0.58, 0.0), metal)
	_label(k, "HANDBRAKE  (SPACE)", Vector3(-0.08, 0.64, 0.105), 0.012, Color(0.9, 0.9, 0.85), 32)
	# the co-driver's side: the tripmaster on the dash, pace notes on the seat, the extinguisher
	var tm := _node(k, Vector3(0.4, 0.96, -0.62), Vector3(-0.35, 0, 0))
	_box(tm, Vector3(0.22, 0.09, 0.05), Vector3(0, 0, -0.02), black)
	_box(tm, Vector3(0.19, 0.04, 0.005), Vector3(0, 0.01, 0.006), _glow(0x150404))
	rally_trip = _label(tm, "", Vector3(0, 0.01, 0.01), 0.03, Color(1.0, 0.25, 0.15), 64)
	_label(tm, "TRIP KM", Vector3(0, -0.03, 0.006), 0.008, Color(0.8, 0.8, 0.78), 32)
	var notes := _box(k, Vector3(0.2, 0.02, 0.28), Vector3(0.36, 0.51, 0.28), _mat(0xf2f0e8, 1.0), Vector3(0, 0.2, 0))
	var nl := _label(notes, "SS1  SKÅNERINGEN\n1  L4 > R3-\n2  CR 6 OVER JUMP\n3  KL L2 DON'T CUT", Vector3(0, 0.012, 0), 0.015, Color(0.1, 0.1, 0.15), 32)
	nl.rotation.x = -PI / 2
	_rod(k, Vector3(0, 0.36, 0.55), Vector3(0, 0.36, 0.95), 0.055, _mat(0xd01818, 0.4))
	_box(k, Vector3(0.06, 0.04, 0.06), Vector3(0, 0.36, 0.52), M.chrome)

func _hyper_on(on: bool) -> void:
	hyper_kit.visible = on
	for b in sedan_bits: (b as Node3D).visible = not on
	if _base_cols.is_empty():
		for key in ["dash", "pad", "door", "seat", "seat2"]: _base_cols[key] = [M[key].albedo_color, M[key].roughness, M[key].metallic]
	for key in _base_cols:
		var m: StandardMaterial3D = M[key]
		if on:
			m.albedo_color = City.hexc(0x1b1c1f) if key == "dash" else City.hexc(0x141416)
			m.roughness = 0.3 if key == "dash" else 1.0
			m.metallic = 0.35 if key == "dash" else 0.0
		else:
			m.albedo_color = _base_cols[key][0]; m.roughness = _base_cols[key][1]; m.metallic = _base_cols[key][2]

func _build_mirror() -> void:
	mirror_vp = SubViewport.new()
	mirror_vp.size = Vector2i(384, 112)
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.fov = 26
	mirror_cam.near = 0.3
	mirror_cam.far = 500
	mirror_vp.add_child(mirror_cam)
	var mp := _node(cab, Vector3(0, 1.28, -0.47), Vector3(0.08, -0.18, 0))
	mirror_node = mp
	_box(mp, Vector3(0.012, 0.06, 0.012), Vector3(0, 0.05, -0.01), M.pad)
	_box(mp, Vector3(0.27, 0.08, 0.025), Vector3(0, 0, -0.008), M.pad)
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.25, 0.066)
	face.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = mirror_vp.get_texture()
	m.uv1_scale = Vector3(-1, 1, 1)
	m.uv1_offset = Vector3(1, 0, 0)
	face.mesh = q
	face.material_override = m
	face.position = Vector3(0, 0, 0.006)
	mp.add_child(face)
	mirror_face = face
	mirror_live_mat = m
	# with the live mirror off: plain silvered glass catching the light
	mirror_dull_mat = StandardMaterial3D.new()
	mirror_dull_mat.albedo_color = Color(0.32, 0.35, 0.38)
	mirror_dull_mat.metallic = 0.9
	mirror_dull_mat.roughness = 0.15

func _build_wipers() -> void:
	# both arms pivot at the base of the windshield and sweep across the glass
	var up := Vector3(0, 0.37, 0.58).normalized()      # up along the glass, toward the driver
	for px in [-0.62, 0.05]:
		var pv := Node3D.new()
		pv.basis = Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up))
		pv.position = Vector3(px, 0.99, -1.0)
		cab.add_child(pv)
		wiper_pivots.append(pv)
		var arm := Node3D.new()
		pv.add_child(arm)
		var len := 0.62 if px < 0 else 0.56
		_box(arm, Vector3(len, 0.012, 0.012), Vector3(len / 2, 0, -0.03), M.wiper)
		_box(arm, Vector3(len * 0.9, 0.02, 0.006), Vector3(len * 0.55, 0.0, -0.038), M.rubber)
		_disc(arm, 0.018, 0.02, Vector3(0, 0, -0.02), M.wiper)
		wipers.append(arm)

# ---------- exterior lamps of the car you drive ----------
func _build_exterior_lamps() -> void:
	for side in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(side * 0.62, 0.65, 2.3)
		spot.rotation.y = PI          # SpotLight3D shines along -Z; the car's front is +Z
		spot.rotation.x = -0.06
		spot.light_color = Color(1.0, 0.95, 0.85)
		spot.spot_angle = 28
		spot.spot_range = 45
		spot.light_energy = 6.0
		spot.visible = false
		ext.add_child(spot)
		head_spots.append(spot)
		var s := "L" if side > 0 else "R"   # local +X is the car's left
		ext_lamps["blink_f_" + s] = _ext_lamp(Vector3(side * 0.82, 0.62, 2.265), Vector3(0.18, 0.08, 0.03))
		ext_lamps["blink_r_" + s] = _ext_lamp(Vector3(side * 0.84, 0.75, -2.265), Vector3(0.15, 0.08, 0.03))
		ext_lamps["brake_" + s] = _ext_lamp(Vector3(side * 0.55, 0.66, -2.27), Vector3(0.34, 0.12, 0.03))
		ext_lamps["rev_" + s] = _ext_lamp(Vector3(side * 0.22, 0.66, -2.27), Vector3(0.12, 0.08, 0.03))
		ext_lamps["head_" + s] = _ext_lamp(Vector3(side * 0.6, 0.62, 2.27), Vector3(0.36, 0.12, 0.03))
	ext_lamps["brake_C"] = _ext_lamp(Vector3(0, 1.42, -1.4), Vector3(0.3, 0.03, 0.02))

## Move the lamps onto the body of the car you're in (the models differ in length and height):
## headlamps and front blinkers on its nose, the rest on its tail, the high brake light under the
## back of its roof.
func fit_lamps(b: AABB) -> void:
	var zf := b.end.z + 0.01
	var zr := b.position.z - 0.01
	var hx := b.size.x * 0.5
	var yl := b.position.y + b.size.y * 0.42
	for side in [-1.0, 1.0]:
		var s := "L" if side > 0 else "R"
		ext_lamps["blink_f_" + s].position = Vector3(side * hx * 0.82, yl, zf)
		ext_lamps["head_" + s].position = Vector3(side * hx * 0.6, yl, zf)
		ext_lamps["blink_r_" + s].position = Vector3(side * hx * 0.84, yl + 0.1, zr)
		ext_lamps["brake_" + s].position = Vector3(side * hx * 0.55, yl, zr)
		ext_lamps["rev_" + s].position = Vector3(side * hx * 0.22, yl, zr)
		head_spots[0 if side < 0 else 1].position = Vector3(side * hx * 0.6, yl, zf + 0.05)
	ext_lamps["brake_C"].position = Vector3(0, b.end.y - 0.12, zr + b.size.z * 0.2)
	ext_lamps["brake_C"].visible = false

func _ext_lamp(pos: Vector3, size: Vector3) -> MeshInstance3D:
	var m := _box(ext, size, pos, _glow(0x000000))
	m.material_override = m.material_override.duplicate()
	m.visible = false
	return m

# ---------- state ----------
func _default_state(c: Vehicle) -> Dictionary:
	var h := float((c.index * 2654435761) & 0xffff) / 65535.0
	return {
		"ign": 0, "crank": 0.0, "gear": 0, "ag": 1, "parkbrake": true, "belt": false,
		"blink": 0, "haz": false, "bk_peak": 0.0, "wiper": 0, "wipe_t": 0.0, "wipe_n": 0, "wash": false,
		"lights": 0, "high": false, "radio": false, "station": int(h * 6) % 6, "vol": 0.45, "mute": false, "seek": 0.0,
		"temp": 21.0, "fan": 0, "ac": false, "recirc": false, "def": false, "auto": false, "heat_d": 0, "heat_p": 0,
		"win": [0.0, 0.0, 0.0, 0.0], "win_t": [0.0, 0.0, 0.0, 0.0], "winlock": false, "lock": false, "dome": false,
		"glove": 0.0, "glove_t": 0.0, "visor": [0.0, 0.0], "visor_t": [0.0, 0.0],
		"fuel": 0.3 + 0.65 * h, "eng_temp": 9.0, "odo": 18000.0 + h * 140000.0, "trip": 0.0, "trip_l": 0.0, "page": 0,
		"rpm": 0.0, "belt_t": 0.0,
	}

func attach(c: Vehicle) -> void:
	car = c
	if c.cab.is_empty():
		c.cab = _default_state(c)
		if c.electric: c.cab.fuel = .83
	st = c.cab
	visible = true
	synth.active = true
	hood_mat.albedo_color = c.paint
	_hyper_on(c.hyper or c.rally)
	hyper_kit.visible = c.hyper
	rally_kit.visible = c.rally
	rally_wheel.visible = c.rally
	hyper_wheel.visible = c.hyper
	_layout(c)
	legacy_cluster.visible = not c.electric
	legacy_stack.visible = not c.electric
	ev_display.show_for(c)
	if c.rally:
		for key in ["dash", "pad", "door"]:
			(M[key] as StandardMaterial3D).albedo_color = City.hexc(0x2a2c30) if key != "door" else RallyCar.WHITE.darkened(0.1)
			(M[key] as StandardMaterial3D).roughness = 0.7
			(M[key] as StandardMaterial3D).metallic = 0.0
		_trip0 = st.odo
	_update_transform()

## Put the shared parts back as built, then let the jeep's or the bus's own cabin move what it needs.
func _layout(c: Vehicle) -> void:
	for nd in _defaults:
		var d = _defaults[nd]
		if d is Transform3D: (nd as Node3D).transform = d
	for g in windows:
		var d: Array = _defaults[g[0]]
		(g[0] as Node3D).transform = d[0]
		g[1] = d[1]
		(g[0] as MeshInstance3D).mesh = d[2]
	for b in shell_bits + door_r_bits + sedan_rear_l + [column]: (b as Node3D).visible = true
	kits.show(c)

func detach() -> void:
	if car: car.hidden = false
	ev_display.stop()
	car = null
	visible = false
	synth.active = false
	synth.horn = false
	held = ""
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func running() -> bool: return st.get("ign", 0) == 2
func gear() -> String: return GEARS[st.gear]
func parked_brake() -> bool: return st.parkbrake

func _brake_pressed() -> float:
	return maxf(_brake, Input.get_action_strength("back") if InputMap.has_action("back") else 0.0)

## Pedal and steering inputs for this frame, so the systems can react (brake lights, rpm, fuel).
func set_pedals(accel: float, brake: float) -> void:
	var pressed := accel > 0.1 and _accel <= 0.1
	_accel = accel
	_brake = brake
	if not car or not car.electric or not pressed: return
	if not running():
		toast.emit("Not READY: hold S and press I")
	elif gear() in ["P", "N"]:
		toast.emit("Select D or R with E/Q while holding S")
	elif brake > 0.1:
		toast.emit("Release the brake (S) to move")
	elif st.parkbrake and absf(car.v) < 0.5:
		# Electric parking brake releases when driving away in a powered gear.
		st.parkbrake = false
		synth.play("click")
		toast.emit("Parking brake released")

# ---------- controls ----------
func press(act: String, dir: int) -> void:
	if act.begins_with("EV_") and car.electric:
		ev_display.activate(int(act.trim_prefix("EV_")),dir,car)
		return
	if kits.press(act, dir): return
	var s := st
	var acc_on: bool = s.ign >= 1
	match act:
		"HORN":
			held = "HORN"
		"START":
			if s.ign == 2:
				if absf(car.v) > 2: toast.emit("Stop the car before switching off"); return
				s.ign = 0
				synth.play("click")
			elif _brake_pressed() > 0.3:
				if s.gear != 0 and s.gear != 2: toast.emit("Shift to P or N to start"); return
				if s.fuel <= 0: toast.emit("Battery empty" if car.electric else "Out of fuel"); return
				if car.electric:
					s.ign = 2
					toast.emit("READY · hold S, E three times for D; W to drive")
					return
				s.ign = 1
				s.crank = 0.9
			else:
				s.ign = 1 if s.ign == 0 else 0
				synth.play("click")
				if s.ign == 1: toast.emit("Accessory power on. Hold S and press I to drive" if car.electric else "Accessory power on. Hold the brake (S) and press START to run the engine")
		"GEAR":
			_shift(1 if dir > 0 else -1)
		"PARKBRAKE":
			s.parkbrake = not s.parkbrake
			synth.play("clunk" if s.parkbrake else "click")
		"STALK_L":
			_blinker(-1 if dir > 0 else 1)
		"HIGH":
			s.high = not s.high
			synth.play("click")
		"STALK_R":
			s.wiper = clampi(s.wiper + (1 if dir > 0 else -1), 0, 3)
			synth.play("click")
			if not acc_on and s.wiper > 0: toast.emit("Wipers need the ignition on")
			else: toast.emit("Wipers: " + WIPER_NAMES[s.wiper])
		"WASH":
			held = "WASH"
		"LIGHTS":
			s.lights = (s.lights + (1 if dir > 0 else 2)) % 3
			synth.play("click")
			toast.emit(LIGHT_NAMES[s.lights])
		"HAZARD":
			s.haz = not s.haz
			synth.play("click")
		"LOCK", "UNLOCK":
			s.lock = (not s.lock) if act == "LOCK" else false
			synth.play("clunk")
			toast.emit("Doors locked" if s.lock else "Doors unlocked")
		"RADIO":
			if not acc_on: toast.emit("Turn the ignition on first (I)"); return
			s.radio = not s.radio
			synth.play("click")
		"VOL":
			if not acc_on: toast.emit("Turn the ignition on first (I)"); return
			if not s.radio: s.radio = true
			else: s.vol = clampf(s.vol + 0.08 * dir, 0.0, 1.0)
			s.mute = false
		"VOL+", "VOL-":
			s.vol = clampf(s.vol + (0.08 if act == "VOL+" else -0.08), 0.0, 1.0); s.mute = false
		"MUTE":
			s.mute = not s.mute
		"TUNE", "SEEK+", "SEEK-":
			var d := dir if act == "TUNE" else (1 if act == "SEEK+" else -1)
			if not s.radio: return
			s.station = (s.station + d + 6) % 6
			s.seek = 0.35
		"P0", "P1", "P2", "P3", "P4", "P5":
			if not acc_on: toast.emit("Turn the ignition on first (I)"); return
			s.radio = true
			s.station = int(act.substr(1))
			s.seek = 0.2
			synth.play("click")
		"TEMP":
			s.temp = clampf(s.temp + 0.5 * dir, 16.0, 28.0); s.auto = false
		"FAN":
			s.fan = clampi(s.fan + dir, 0, 5); s.auto = false
		"AC", "RECIRC", "DEF", "AUTO":
			var key: String = {"AC": "ac", "RECIRC": "recirc", "DEF": "def", "AUTO": "auto"}[act]
			s[key] = not s[key]
			synth.play("click")
		"HEAT_D", "HEAT_P":
			var k := "heat_d" if act == "HEAT_D" else "heat_p"
			s[k] = (s[k] + 1) % 4
			synth.play("click")
		"WIN0", "WIN1", "WIN2", "WIN3":
			var i := int(act.substr(3))
			if not acc_on: toast.emit("Power windows need the ignition on"); return
			if s.winlock and i > 0: toast.emit("Window lock is on"); return
			s.win_t[i] = 0.0 if s.win_t[i] > 0.5 else 1.0
		"WINLOCK":
			s.winlock = not s.winlock
			synth.play("click")
		"DOME":
			s.dome = not s.dome
			synth.play("click")
		"GLOVE":
			s.glove_t = 0.0 if s.glove_t > 0.5 else 1.0
			synth.play("thunk")
		"VISOR_L", "VISOR_R":
			var i := 0 if act == "VISOR_L" else 1
			s.visor_t[i] = 0.0 if s.visor_t[i] > 0.5 else 1.0
		"BELT":
			s.belt = not s.belt
			synth.play("click")
		"TRIP":
			if dir < 0:
				s.trip = 0.0; s.trip_l = 0.0
				toast.emit("Trip reset")
			else:
				s.page = (s.page + 1) % 4
		"EXIT":
			exit_requested.emit()

func release() -> void:
	held = ""

func _shift(d: int) -> void:
	var s := st
	var g: int = s.gear + d
	if g < 0 or g > 3: return
	if s.gear == 0 and _brake_pressed() < 0.3:
		toast.emit("Press the brake (S) to shift out of P")
		return
	if (g == 0 or g == 1 or s.gear == 1) and absf(car.v) > 1.5:
		toast.emit("Stop the car before shifting into " + GEARS[g])
		return
	s.gear = g
	synth.play("click")
	if car.electric: toast.emit("Selected " + GEARS[g] + (" · W to move" if running() and g in [1,3] else ""))

func at_pump() -> bool:
	if car.electric: return false
	return City.north != null and City.north.pump_near(car.x, car.z) and absf(car.v) < 0.5

func _refuel() -> void:
	if car.electric: toast.emit("Charging infrastructure is not installed yet"); return
	if not at_pump(): toast.emit("No fuel pump here. Huoltoasema is on Road 51 north of the bridge, Fjordbu Bensin in Norway"); return
	if running(): toast.emit("Switch the engine off before refuelling"); return
	if st.fuel > 0.97: toast.emit("The tank is already full"); return
	st["refuel"] = true
	st["refuel_l"] = 0.0
	toast.emit("Refuelling...")

func _blinker(d: int) -> void:
	st.blink = 0 if st.blink == d else d
	st.bk_peak = 0.0
	synth.play("click")

## Keyboard shortcuts while driving. Returns true if the key was used.
func key(code: int, pressed: bool) -> bool:
	if not pressed:
		if code == KEY_B or code == KEY_J: held = ""
		return code == KEY_B or code == KEY_J
	match code:
		KEY_I: press("START", 1)
		KEY_E: _shift(1)
		KEY_Q: _shift(-1)
		KEY_P: press("PARKBRAKE", 1)
		KEY_Z: _blinker(1)
		KEY_C: _blinker(-1)
		KEY_H: press("HAZARD", 1)
		KEY_X: st.wiper = (st.wiper + 1) % 4; synth.play("click"); toast.emit("Wipers: " + WIPER_NAMES[st.wiper])
		KEY_J: held = "WASH"
		KEY_L: press("LIGHTS", 1)
		KEY_K: press("HIGH", 1)
		KEY_B: held = "HORN"
		KEY_R: press("RADIO", 1)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6: press("P%d" % (code - KEY_1), 1)
		KEY_BRACKETLEFT: press("VOL-", 1)
		KEY_BRACKETRIGHT: press("VOL+", 1)
		KEY_N: press("BELT", 1)
		KEY_O: press("WIN0", 1)
		KEY_M: press("DOME", 1)
		KEY_G: _refuel()
		_: return false
	return true

# ---------- picking ----------
func pick(origin: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var bt := 1.3
	for c in controls:
		var n: Node3D = c.node
		if not n.is_visible_in_tree(): continue
		var inv := n.global_transform.affine_inverse()
		var o: Vector3 = inv * origin - c.center
		var d: Vector3 = inv.basis * dir
		var h: Vector3 = c.half
		var t0 := 0.0
		var t1 := bt
		var ok := true
		for ax in 3:
			if absf(d[ax]) < 1e-7:
				if absf(o[ax]) > h[ax]: ok = false; break
			else:
				var a := (-h[ax] - o[ax]) / d[ax]
				var b := (h[ax] - o[ax]) / d[ax]
				if a > b:
					var tmp := a
					a = b
					b = tmp
				t0 = maxf(t0, a); t1 = minf(t1, b)
				if t0 > t1: ok = false; break
		if ok and t0 < bt:
			bt = t0
			best = c
	return best

func _set_hover(c: Dictionary) -> void:
	if not hover.is_empty() and hover.mi:
		(hover.mi.material_override as StandardMaterial3D).emission_enabled = false
	hover = c
	if not hover.is_empty() and hover.mi:
		var m := hover.mi.material_override as StandardMaterial3D
		m.emission_enabled = true
		m.emission = Color(0.95, 0.75, 0.2)
		m.emission_energy_multiplier = 0.35

# ---------- per frame ----------
func _update_transform() -> void:
	global_transform = car.cab_xform()

func set_cockpit(on: bool, cam: Camera3D) -> void:
	cockpit = on
	cab.visible = on
	car.hidden = on
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED     # (drawn every third frame, in update)
	if not on: _set_hover({})
	cam.near = 0.03 if on else 0.15

## Turn the live rear-view mirror on or off (the setting): off, it's plain silvered glass and the
## world isn't drawn a second time.
func set_mirror(on: bool) -> void:
	mirror_on = on
	if mirror_face: mirror_face.material_override = mirror_live_mat if on else mirror_dull_mat
	if mirror_vp: mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func eye_transform(pitch: float, look: float) -> Transform3D:
	var xf := car.cab_xform()
	var e := Vector3(-EYE.x, EYE.y - (0.12 if car.hyper else (0.06 if car.rally else (-0.27 if car.bus else (-0.06 if car.jeep else 0.0)))), -EYE.z) - dev_eye   # cabin space to car space (you sit lower in the hypercar)
	return Transform3D(xf.basis * Basis.from_euler(Vector3(pitch, PI + look, 0), EULER_ORDER_YXZ), xf * e)

func update(dt: float, cam: Camera3D) -> void:
	var s := st
	_update_transform()
	var av := absf(car.v)
	var on_acc: bool = s.ign >= 1
	# ignition: cranking, then running; the engine warms up and burns fuel
	if s.crank > 0:
		s.crank -= dt
		if s.crank <= 0:
			s.ign = 2
			toast.emit("Engine running. Release the parking brake (P), shift to D (E)")
	var run := running()
	if run and car.electric:
		# Approximate 75 kWh pack; traction and rolling energy plus bounded braking recovery.
		var power := 0.8 + av * (0.27 + 4.5 * _accel)
		var recovery := minf(55.0, av * (2.5 * _brake + (0.8 if _accel < .05 else 0.0)))
		s.fuel = clampf(s.fuel-(power-recovery)*dt/(75.0*3600.0),0,1)
		if s.fuel <= 0: s.ign = 1; toast.emit("Battery empty")
	elif run:
		s.fuel = maxf(0.0, s.fuel - (0.000004 + 0.00006 * _accel * (0.3 + av / 34.0)) * dt * 60.0)
		if s.fuel <= 0: s.ign = 1; toast.emit("Out of fuel")
		s.eng_temp = minf(90.0, s.eng_temp + dt * (0.6 + _accel))
	else:
		s.eng_temp = maxf(9.0, s.eng_temp - dt * 0.05)
	if s.get("refuel", false):
		if not at_pump() or running():
			s.refuel = false
		else:
			var add := minf(dt * 0.07, 1.0 - s.fuel)
			s.fuel += add
			s.refuel_l += add * 50.0
			if s.fuel >= 0.999:
				s.refuel = false
				toast.emit("Tank full: %.1f l of 95E10, %.2f €. Kiitos!" % [s.refuel_l, s.refuel_l * 1.899])
				synth.play("chime")
	var dist := av * dt / 1000.0
	s.odo += dist
	s.trip += dist
	s.rpm = _rpm(dt, av)
	if run: s.trip_l += (0.0002 + 0.004 * _accel) * dt
	# blinkers cancel themselves once the wheel comes back after a turn
	if s.blink != 0 and not s.haz:
		var turn: float = car.steer * s.blink
		s.bk_peak = maxf(s.bk_peak, turn)
		if s.bk_peak > 0.22 and turn < 0.04:
			s.blink = 0
			synth.play("click")
	var flash := fmod(Time.get_ticks_msec() / 1000.0, 0.7) < 0.35
	var prev_flash: bool = s.get("_flash", false)
	var blinking: bool = s.haz or s.blink != 0
	if blinking and flash != prev_flash: synth.play("tick" if flash else "tock")
	s["_flash"] = flash
	var left_on: bool = blinking and flash and (s.haz or s.blink == 1)
	var right_on: bool = blinking and flash and (s.haz or s.blink == -1)
	# wipers
	var wipe_period: float = [0.0, 1.3, 1.25, 0.75][s.wiper] if on_acc else 0.0
	if held == "WASH" and on_acc:
		s.wash = true
		if s.wipe_n < 3: s.wipe_n = 3
	else:
		s.wash = false
	if (wipe_period > 0 or s.wipe_n > 0 or s.wipe_t > 0):
		var per: float = wipe_period if wipe_period > 0 else 1.1
		var before: float = s.wipe_t
		s.wipe_t += dt / per
		if s.wiper == 1 and s.wipe_t > 1.0 and s.wipe_n == 0:
			s.wipe_t = -2.2  # intermittent pause
		if s.wipe_t >= 1.0:
			s.wipe_t = 0.0 if (wipe_period > 0 or s.wipe_n > 1) else 0.0
			if s.wipe_n > 0: s.wipe_n -= 1
			synth.play("thunk")
			if wipe_period == 0 and s.wipe_n == 0: s.wipe_t = 0.0
		elif before < 0 and s.wipe_t >= 0 and s.wiper == 0 and s.wipe_n == 0:
			s.wipe_t = 0.0
	var wa := sin(PI * clampf(s.wipe_t, 0.0, 1.0)) * 1.95
	for w in wipers: w.rotation.z = wa
	# windows, glovebox, visors ease toward their targets
	for i in 4:
		if on_acc: s.win[i] = move_toward(s.win[i], s.win_t[i], dt / 3.0)
		var g: Array = windows[i]
		g[0].position.y = g[1] - s.win[i] * 0.4
		g[0].visible = s.win[i] < 0.97
	s.glove = move_toward(s.glove, s.glove_t, dt * 3.0)
	glove_lid.rotation.x = s.glove * 1.2
	for i in 2:
		s.visor[i] = move_toward(s.visor[i], s.visor_t[i], dt * 4.0)
		visors[i].rotation.x = -s.visor[i] * 1.45
	# moving controls
	wheel_rot.rotation.z = car.steer * 8.0
	stalk_l.rotation.z = 0.14 * s.blink
	stalk_l.rotation.y = -0.12 if s.high else 0.0
	stalk_r.rotation.z = -0.07 * s.wiper - (0.1 if held == "WASH" else 0.0)
	gear_lever.position.z = -0.38 + s.gear * 0.05
	hb_lever.rotation.x = 0.4 if s.parkbrake else 0.0
	belt_strap.visible = s.belt
	knobs.lights.rotation.z = -s.lights * 0.8
	knobs.vol.rotation.z = -s.vol * 4.0
	knobs.tune.rotation.z = -s.station * 0.9
	knobs.temp.rotation.z = 2.0 - (s.temp - 16.0) / 12.0 * 4.0
	knobs.fan.rotation.z = 2.0 - s.fan / 5.0 * 4.0
	dome.visible = s.dome or (s.glove > 0.5 and s.lights > 0)
	# gauges, lamps and displays
	var lit: bool = on_acc
	var back := 1.0 if lit else 0.15
	for m in dial_mats: m.albedo_color = Color(back, back, back)
	needles.rpm.rotation.z = deg_to_rad(135.0 - 270.0 * clampf(s.rpm / 8000.0, 0, 1))
	needles.speed.rotation.z = deg_to_rad(135.0 - 270.0 * clampf(av * 3.6 / 240.0, 0, 1)) if lit else deg_to_rad(135.0)
	bars.fuel.scale.x = 0.07 * s.fuel if lit else 0.0001
	bars.temp.scale.x = 0.07 * clampf((s.eng_temp - 9.0) / 100.0, 0.0, 1.0) if lit else 0.0001
	var belt_warn: bool = lit and not s.belt and (s.ign == 2)
	if belt_warn and av * 3.6 > 15:
		s.belt_t -= dt
		if s.belt_t <= 0: synth.play("chime"); s.belt_t = 2.0
	_lamp("L", left_on)
	_lamp("R", right_on)
	_lamp("LOW", s.lights == 2 and not s.high)
	_lamp("HIGH", s.high and s.lights == 2)
	_lamp("PARK", lit and s.parkbrake)
	_lamp("BELT", belt_warn and (flash or av < 4))
	_lamp("ENG", s.ign == 1 or s.crank > 0)
	_lamp("BATT", s.ign == 1 or s.crank > 0)
	_lamp("FUEL", lit and s.fuel < 0.12)
	_lamp("DOOR", lit and s.lock)
	var g := gear()
	prnd.text = (g + (str(s.ag) if g == "D" and run else "")) if lit else ""
	kits.update(dt, lit)
	if car.hyper:
		hyper_spd.text = str(int(av * 3.6)) if lit else ""
		hyper_gear.text = (g if g != "D" else str(s.ag)) if lit else ""
		var rf := clampf(s.rpm / 8500.0, 0.0, 1.0) if run else 0.0
		hyper_rpm.scale = Vector3(maxf(0.001, rf * 0.3), 1, 1)
		for i in hyper_leds.size():
			var on: bool = run and rf > 0.55 + i * 0.045
			var col := 0x30ff60 if i < 3 else (0xffd020 if i < 6 else 0xff2020)
			if rf > 0.95 and fmod(Time.get_ticks_msec() / 80.0, 2.0) < 1.0: on = true; col = 0x4a8cff
			((hyper_leds[i] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = City.hexc(col if on else 0x202020)
	if car.rally:
		rally_spd.text = str(int(av * 3.6)) if lit else ""
		rally_gear.text = (g if g != "D" else str(s.ag)) if lit else ""
		rally_lap.text = ("LAP " + lap_text) if lit else ""
		rally_trip.text = ("%06.2f" % (s.odo - _trip0)) if lit else ""
		var rr := clampf(s.rpm / 8000.0, 0.0, 1.0) if run else 0.0
		rally_rpm.scale = Vector3(maxf(0.001, rr * 0.26), 1, 1)
		for i in rally_leds.size():
			var on: bool = run and rr > 0.6 + i * 0.06
			if rr > 0.95 and fmod(Time.get_ticks_msec() / 70.0, 2.0) < 1.0: on = true
			((rally_leds[i] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = City.hexc((0xff2020 if i > 3 else 0xffd020) if on else 0x202020)
		var hb := Input.is_action_pressed("jump")
		rally_hb.rotation.x = lerpf(rally_hb.rotation.x, -0.7 if hb else 0.0, minf(1.0, dt * 18.0))
		if s.ag != _last_ag:
			rally_shift.rotation.x = 0.3 if s.ag > _last_ag else -0.3
			_last_ag = s.ag
		rally_shift.rotation.x = lerpf(rally_shift.rotation.x, 0.0, minf(1.0, dt * 8.0))
	if lit:
		var pages := ["ODO %06d km\nTRIP %.1f km" % [int(s.odo), s.trip],
			"RANGE %d km\nFUEL %d%%" % [int(s.fuel * 50.0 / 0.075), int(s.fuel * 100)],
			"AVG %.1f l/100\nENG %d°C" % [s.trip_l / maxf(s.trip, 0.01) * 100.0 if s.trip > 0.05 else 0.0, int(s.eng_temp)],
			"%s   OUT 9°C\n%s" % [Time.get_time_string_from_system().substr(0, 5), "SEATBELT!" if belt_warn else "HAVE A NICE DRIVE"]]
		lcd.text = pages[s.page]
	else:
		lcd.text = ""
	# radio display, scrolling RDS text
	var radio_live: bool = on_acc and s.radio
	if radio_live:
		var stn: Dictionary = CarSynth.STATIONS[s.station]
		var rds: String = stn.rds + stn.rds
		var off := int(Time.get_ticks_msec() / 250.0) % (stn.rds as String).length()
		radio_lcd.text = "FM %s  %s  %s\n%s" % [stn.freq, stn.name, "MUTE" if s.mute else "VOL %d" % int(s.vol * 30), rds.substr(off, 22)]
	else:
		radio_lcd.text = "" if not on_acc else "AUDIO OFF"
	s.seek = maxf(0.0, s.seek - dt)
	if s.auto and run:
		s.fan = 2 if absf(s.temp - 21.0) < 2 else 4
	clim_lcd.text = ("%.1f°  FAN %s%s" % [s.temp, "|".repeat(s.fan) if s.fan > 0 else "OFF", "  AUTO" if s.auto else ""]) if run else ""
	for i in 6: _led("P%d" % i, radio_live and s.station == i, 0x40ff90)
	_led("AC", run and s.ac, 0x40c0ff)
	_led("RECIRC", run and s.recirc, 0x40c0ff)
	_led("DEF", run and s.def, 0xffa020)
	_led("AUTO", run and s.auto, 0x40ff90)
	_led("HEAT_D", run and s.heat_d > 0, [0x000000, 0xff8020, 0xff5010, 0xff2000][s.heat_d])
	_led("HEAT_P", run and s.heat_p > 0, [0x000000, 0xff8020, 0xff5010, 0xff2000][s.heat_p])
	_led("LOCK", s.lock, 0xff8020)
	_led("WINLOCK", s.winlock, 0xffa020)
	_led("START", true, 0x30ff60 if run else (0xffa020 if on_acc else 0x333333))
	(leds.HAZ.material_override as StandardMaterial3D).albedo_color = City.hexc(0xff2010 if (s.haz and flash) else 0x5a1010)
	# exterior lamps
	var low: bool = s.lights == 2
	for sp in head_spots:
		sp.visible = low
		sp.spot_range = 90.0 if s.high else 45.0
		sp.spot_angle = 22.0 if s.high else 30.0
		sp.light_energy = 9.0 if s.high else 6.0
	var braking := _brake > 0.1 and on_acc
	for k in ["L", "R"]:
		_ext("head_" + k, low or s.lights == 1, 0xfff4d8 if low else 0x8a8070)
		_ext("brake_" + k, braking or s.lights > 0, 0xff2a1a if braking else 0x7a0d08)
		_ext("rev_" + k, run and g == "R", 0xffffff)
		var b := left_on if k == "L" else right_on
		_ext("blink_f_" + k, b, 0xffa020)
		_ext("blink_r_" + k, b, 0xffa020)
	_ext("brake_C", braking, 0xff2a1a)
	if car.electric: ev_display.update_dash(car,dt,cockpit)
	# picking and the mirror camera (cockpit only)
	if cockpit:
		var c := pick(cam.global_position, -cam.global_basis.z)
		if c != hover: _set_hover(c)
		var mxf := global_transform * Transform3D(cab.basis, Vector3.ZERO)
		mirror_cam.global_transform = Transform3D(mxf.basis * Basis(Vector3.UP, PI), mxf * Vector3(0, 1.28, -0.4))
		# the mirror's view: drawing the world again costs a whole second frame (shadows and all),
		# so it's redrawn every third frame (20 a second at 60), which the eye doesn't notice
		_mirror_n += 1
		if mirror_on and visible and _mirror_n % 3 == 0 and not (car.electric and ev_display.page == 1): mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# sound
	synth.running = run and not car.electric
	synth.cranking = s.crank > 0
	synth.rpm = s.rpm
	synth.load = _accel if run else 0.0
	synth.horn = held == "HORN"
	synth.radio_on = radio_live and not s.mute
	synth.station = s.station
	synth.volume = s.vol
	synth.seeking = s.seek
	synth.fan = s.fan if run else 0
	synth.washer = s.wash
	var open: float = s.win[0] + s.win[1] + s.win[2] + s.win[3]
	synth.wind = minf(0.25, av / 34.0 * (0.05 + 0.06 * open)) if cockpit else 0.0

func _rpm(dt: float, av: float) -> float:
	var s := st
	if s.crank > 0: return 250.0 + randf() * 80.0
	if not running(): return move_toward(s.rpm, 0.0, dt * 3000.0)
	var g := gear()
	var want: float
	if g == "P" or g == "N":
		want = 780.0 + _accel * 5400.0
	else:
		var ag: int = s.ag
		if ag < 5 and av > GEAR_TOPS[ag] * (0.55 + 0.4 * _accel): ag += 1
		elif ag > 1 and av < GEAR_TOPS[ag - 1] * 0.45: ag -= 1
		if g == "R": ag = 1
		s.ag = ag
		want = 780.0 + 5600.0 * av / GEAR_TOPS[ag]
		if ag == 1: want = maxf(want, 800.0 + _accel * 1900.0)
	return move_toward(s.rpm, clampf(want, 750.0, 6900.0), dt * 9000.0)

func _lamp(n: String, on: bool) -> void:
	var l: Label3D = lamps[n]
	l.modulate = l.get_meta("on") if on else Color(0.1, 0.1, 0.1)

func _led(n: String, on: bool, hex: int) -> void:
	if not leds.has(n): return
	(leds[n].material_override as StandardMaterial3D).albedo_color = City.hexc(hex) if on else City.hexc(0x2a2a2a)

func _ext(n: String, on: bool, hex: int) -> void:
	var m: MeshInstance3D = ext_lamps[n]
	m.visible = on
	if on: (m.material_override as StandardMaterial3D).albedo_color = City.hexc(hex) * 1.6

func hint() -> String:
	if not hover.is_empty():
		return hover.name + "  ·  click"
	var s := st
	if s.get("refuel", false): return "Refuelling: %d%%" % int(s.fuel * 100)
	if at_pump() and not running() and s.fuel < 0.97: return "Fuel pump: press G to fill up."
	if s.ign == 0: return "Hold S (brake) and press I for READY. Click screen tabs to navigate; V: outside view, F: get out." if car.electric else "Hold S (brake) and press I to start. Click any control, or use the keys in the README. V: outside view, F: get out."
	if s.ign == 1 and s.crank <= 0: return "Accessory mode. Hold S and press I for READY." if car.electric else "Ignition on. Hold S and press I to start the engine."
	if s.parkbrake and gear() != "P": return "Parking brake on: W releases it in D/R, or press P." if car.electric else "Parking brake is on: press P to release."
	if gear() == "P": return "Hold S, press E three times for D or once for R." if car.electric else "Hold S and press E to shift out of Park. E/Q change gear: P R N D."
	if car.electric and gear()=="N": return "Neutral: press E for D or Q for R."
	if car.electric and gear()=="R": return "Reverse: W to reverse, S brake; E/Q change gear."
	return "W gas, S brake, A/D steer. Z/C blinkers, L lights, X wipers, R radio, B horn, N seatbelt."

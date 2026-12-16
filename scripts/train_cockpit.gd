class_name TrainCockpit
extends CockpitKit
## The driving cab: the driver sits on the left. In front, a sloping desk with the speedometer and a
## small screen (points at Vestdal, next station, line voltage); to the right the combined power and
## brake lever; buttons for the pantograph, lights and horn, and the red emergency mushroom.
## The cab is the same at both ends of the train; it moves to whichever end you drive from.

const EYE := Vector3(-0.55, 3.22, 0.3)     # cabin space: +X right, -Z forward, y from the rail head

var train: Train
var cam: Camera3D
var bulkhead := Node3D.new()
var active_view := false
var g := {}
var lever_n: Node3D
var lcd: Label3D
var lamps := {}

func setup(t: Train) -> void:
	train = t
	var shell := mat(0xc9c6bc, 0.8)
	var dark := mat(0x2a2c30, 0.7)
	var black := mat(0x17181b, 0.6)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.65, 0.72, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	# the shell: floor, ceiling, back wall, side walls with windows, the windscreen frame
	box(self, Vector3(2.9, 0.05, 2.9), Vector3(0, 2.0, 0.25), dark)
	box(self, Vector3(2.9, 0.05, 2.9), Vector3(0, 3.92, 0.25), shell)
	add_child(bulkhead)
	box(bulkhead, Vector3(2.9, 1.95, 0.05), Vector3(0, 2.96, 1.68), shell)
	box(bulkhead, Vector3(0.7, 1.9, 0.06), Vector3(0, 2.96, 1.64), mat(0x8a8a84, 0.6))    # door to the machine room
	for sx in [-1.0, 1.0]:
		box(self, Vector3(0.05, 0.85, 2.9), Vector3(sx * 1.45, 2.43, 0.25), shell)
		box(self, Vector3(0.05, 0.25, 2.9), Vector3(sx * 1.45, 3.8, 0.25), shell)
		box(self, Vector3(0.05, 0.85, 0.35), Vector3(sx * 1.45, 3.27, -1.05), shell)
		box(self, Vector3(0.05, 0.85, 0.9), Vector3(sx * 1.45, 3.27, 1.25), shell)
		box(self, Vector3(0.02, 0.85, 1.4), Vector3(sx * 1.46, 3.27, 0.1), glass)
	box(self, Vector3(2.9, 0.85, 0.05), Vector3(0, 2.43, -1.22), dark)
	box(self, Vector3(2.9, 0.22, 0.05), Vector3(0, 3.81, -1.22), dark)
	for px in [-1.4, 0.0, 1.4]:
		box(self, Vector3(0.12, 0.9, 0.06), Vector3(px, 3.27, -1.22), dark)
	box(self, Vector3(2.8, 0.86, 0.02), Vector3(0, 3.27, -1.24), glass)
	# the desk
	var desk := node(self, Vector3(-0.45, 2.82, -0.82), Vector3(-0.85, 0, 0))
	box(desk, Vector3(1.6, 0.55, 0.06), Vector3(0, 0, -0.03), mat(0x3a3e44, 0.6))
	box(self, Vector3(2.8, 0.82, 0.5), Vector3(0, 2.41, -0.95), mat(0x3a3e44, 0.6))
	g.speed = gauge(desk, Vector3(-0.2, 0.06, 0.002), 0.11, 225, 270, 40, 4, [[0.8, 1.0, Color(0.9, 0.2, 0.15)]], [0, 50, 100, 150, 200], "KM/H")
	box(desk, Vector3(0.36, 0.2, 0.004), Vector3(0.22, 0.08, 0.002), mat(0x0e1a12, 0.3))
	lcd = label(desk, "", Vector3(0.22, 0.08, 0.006), 0.022, Color(0.55, 1.0, 0.6))
	lcd.width = 360
	lcd.autowrap_mode = TextServer.AUTOWRAP_OFF
	# lamps along the bottom: pantograph up, main breaker, points to Norway
	var lx := -0.6
	for k in ["PANT", "HS", "NORGE"]:
		var lm := disc(desk, 0.014, 0.008, Vector3(lx, -0.17, 0.004), glow(0x303030), 12)
		lamps[k] = lm
		label(desk, k, Vector3(lx, -0.205, 0.004), 0.016)
		lx += 0.12
	# buttons
	button(desk, Vector3(-0.0, -0.17, 0.006), 0.07, 0.04, "PANT", "Pantograph and main breaker (I)", "PANT")
	button(desk, Vector3(0.1, -0.17, 0.006), 0.07, 0.04, "LJUS", "Head lights (L)", "LIGHTS")
	button(desk, Vector3(0.2, -0.17, 0.006), 0.07, 0.04, "TYFON", "Horn (B)", "HORN")
	button(desk, Vector3(0.32, -0.17, 0.006), 0.09, 0.04, "VÄXEL", "Points at Vestdal: Skåne or Norway (J)", "POINTS")
	var mush := disc(desk, 0.035, 0.03, Vector3(0.55, 0.05, 0.015), mat(0xd01818, 0.4), 16)
	ctl(mush, Vector3(0.035, 0.035, 0.03), "Emergency brake (Space)", "EMERG", mush)
	# the combined power and brake lever, right of the driver
	var lb := node(self, Vector3(0.0, 2.88, -0.55))
	box(lb, Vector3(0.12, 0.06, 0.36), Vector3(0, -0.03, 0), black)
	var lp := label(lb, "+", Vector3(0.08, 0.01, -0.15), 0.03)
	lp.rotation.x = -PI / 2
	var lm2 := label(lb, "–", Vector3(0.08, 0.01, 0.15), 0.03)
	lm2.rotation.x = -PI / 2
	lever_n = node(lb, Vector3(0, 0, 0))
	box(lever_n, Vector3(0.025, 0.2, 0.025), Vector3(0, 0.1, 0), mat(0x9aa0a6, 0.3, 0.8))
	var knob_m := box(lever_n, Vector3(0.09, 0.05, 0.05), Vector3(0, 0.21, 0), mat(0x202020, 0.5))
	ctl(lever_n, Vector3(0.05, 0.12, 0.05), "Power / brake: W more power, S brake", "LEVER", knob_m, Vector3(0, 0.15, 0))
	# the driver's seat
	box(self, Vector3(0.55, 0.12, 0.55), Vector3(-0.55, 2.55, 0.45), mat(0x2a3a5a, 0.8))
	box(self, Vector3(0.55, 0.7, 0.1), Vector3(-0.55, 2.95, 0.75), mat(0x2a3a5a, 0.8))

func press(act: String, dir: int) -> void:
	match act:
		"PANT": train.toggle_pantograph()
		"LIGHTS": train.lights = not train.lights
		"HORN":
			train.synth.horn = true
			get_tree().create_timer(0.9).timeout.connect(func(): train.synth.horn = false)
		"POINTS": train.toggle_points()
		"EMERG": train.emergency = true
		"LEVER": train.lever = clampf(train.lever + 0.25 * dir, -1.0, 1.0)
	train.synth.play("click")

func release() -> void:
	pass

func update(_dt: float) -> void:
	set_needle(g.speed, clampf(train.speed_kmh() / 200.0, 0, 1))
	lever_n.rotation.x = -train.lever * 0.6
	lcd.text = train.screen_text()
	_lamp("PANT", train.pant > 0.95, 0x40e060)
	_lamp("HS", train.breaker, 0x40e060)
	_lamp("NORGE", train.rail.sw_branch, 0xf0c020)
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.6))
	elif not hover.is_empty():
		set_hover({})

func _lamp(k: String, on: bool, hex: int) -> void:
	var m := (lamps[k] as MeshInstance3D).material_override as StandardMaterial3D
	m.albedo_color = City.hexc(hex) if on else City.hexc(0x303030)

class_name SnowmobileCockpit
extends CockpitKit
## The rider's view of the snowmobile: handlebars with heated grips, the thumb throttle and the
## brake lever, a switch block on each side (lights, hand warmers, horn on the left; kill switch
## and start on the right), and a pod with the speedometer, rev counter and a small display.

const EYE := Vector3(0.0, 1.36, 0.22)    # cabin space: +X right, -Z forward

var sled: Snowmobile
var cam: Camera3D
var active_view := false
var g := {}
var bars: Node3D
var thumb: Node3D
var lever: Node3D
var key_n: Node3D
var sw := {}
var lcd: Label3D
var grips_on := false

func setup(s: Snowmobile) -> void:
	sled = s
	var black := mat(0x18191b, 0.6)
	var grey := mat(0x3a3c40, 0.5)
	# the instrument pod on the steering column, leaning back towards the rider
	var pod := node(self, Vector3(0, 1.02, -0.36), Vector3(-0.55, 0, 0))
	box(pod, Vector3(0.36, 0.17, 0.08), Vector3(0, 0, -0.04), black)
	g.speed = gauge(pod, Vector3(-0.07, 0.0, 0.002), 0.06, 225, 270, 28, 4, [], [0, 40, 80, 120, 160], "KM/H")
	g.rpm = gauge(pod, Vector3(0.09, 0.012, 0.002), 0.045, 225, 270, 18, 2, [[0.8, 1.0, Color(0.9, 0.2, 0.15)]], [0, 3, 6, 9], "RPM x1000")
	box(pod, Vector3(0.08, 0.03, 0.004), Vector3(0.09, -0.052, 0.003), mat(0x2a3a2a, 0.3))
	lcd = label(pod, "", Vector3(0.09, -0.052, 0.006), 0.012, Color(0.6, 1.0, 0.6))
	# handlebars: a bent bar on risers; the whole thing turns with the skis
	bars = node(self, Vector3(0, 0.98, -0.3))
	box(bars, Vector3(0.05, 0.12, 0.05), Vector3(0, -0.05, 0), grey)
	box(bars, Vector3(0.72, 0.028, 0.028), Vector3(0, 0.02, 0.02), mat(0x9aa0a6, 0.3, 0.8))
	for sx in [-1.0, 1.0]:
		var gp := box(bars, Vector3(0.13, 0.042, 0.042), Vector3(sx * 0.31, 0.02, 0.02), black)
		if sx < 0: ctl(bars, Vector3(0.065, 0.025, 0.025), "Heated grips (H)", "GRIPS", gp, Vector3(-0.31, 0.02, 0.02))
		box(bars, Vector3(0.012, 0.06, 0.012), Vector3(sx * 0.38, 0.02, 0.02), mat(0xc8202a, 0.5))
	# left switch block: lights, hand warmers, horn
	var lb := node(bars, Vector3(-0.21, 0.05, 0.03), Vector3(-0.5, 0, 0))
	box(lb, Vector3(0.07, 0.05, 0.03), Vector3(0, 0, -0.012), black)
	sw.LIGHTS = toggle(lb, Vector3(-0.017, 0.006, 0.004), "LIGHT", "Headlight (L)", "LIGHTS")
	button(lb, Vector3(0.019, 0.006, 0.006), 0.022, 0.018, "♪", "Horn (B)", "HORN")
	# right switch block: kill switch and start button
	var rb := node(bars, Vector3(0.21, 0.05, 0.03), Vector3(-0.5, 0, 0))
	box(rb, Vector3(0.07, 0.05, 0.03), Vector3(0, 0, -0.012), black)
	var kill := box(rb, Vector3(0.026, 0.02, 0.016), Vector3(-0.015, 0.008, 0.006), mat(0xd01818, 0.4))
	ctl(rb, Vector3(0.015, 0.012, 0.012), "Kill switch: stops the engine", "KILL", kill, Vector3(-0.015, 0.008, 0.006))
	button(rb, Vector3(0.018, 0.006, 0.006), 0.02, 0.018, "ST", "Start (I)", "START")
	# thumb throttle on the right grip, brake lever in front of the left grip
	thumb = node(bars, Vector3(0.24, 0.02, 0.05))
	var th := box(thumb, Vector3(0.02, 0.035, 0.012), Vector3(0, 0, 0.012), mat(0xb0b4b8, 0.3, 0.8))
	ctl(thumb, Vector3(0.015, 0.02, 0.012), "Thumb throttle: W", "THROTTLE", th, Vector3(0, 0, 0.012))
	lever = node(bars, Vector3(-0.24, 0.02, -0.03))
	var lv := box(lever, Vector3(0.15, 0.012, 0.012), Vector3(-0.07, 0, -0.03), mat(0xb0b4b8, 0.3, 0.8))
	ctl(lever, Vector3(0.075, 0.012, 0.012), "Brake lever: S", "BRAKE", lv, Vector3(-0.07, 0, -0.03))
	# the key, low on the hood
	key_n = node(self, Vector3(0.12, 0.86, -0.42), Vector3(-0.9, 0, 0))
	box(key_n, Vector3(0.02, 0.035, 0.012), Vector3(0, 0, 0.012), mat(0x1a1a1a, 0.4))
	var k := box(key_n, Vector3(0.012, 0.02, 0.006), Vector3(0, 0.02, 0.014), mat(0xc8b060, 0.3, 0.9))
	ctl(key_n, Vector3(0.02, 0.03, 0.02), "Ignition key: click on, right-click off (I)", "KEY", k, Vector3(0, 0.01, 0.012))

func press(act: String, dir: int) -> void:
	match act:
		"KEY", "START":
			if dir > 0 and not sled.engine: sled.start_engine()
			elif dir < 0: sled.engine = false
		"KILL": sled.engine = false
		"LIGHTS": sled.lights = not sled.lights
		"GRIPS":
			grips_on = not grips_on
			sled.toast.emit("Heated grips " + ("on. Ahh." if grips_on else "off"))
		"HORN":
			sled.synth.horn = true
			get_tree().create_timer(0.4).timeout.connect(func(): sled.synth.horn = false)
		"THROTTLE": sled.toast.emit("Hold W for throttle")
		"BRAKE": sled.toast.emit("Hold S to brake")
	sled.synth.play("click")

func release() -> void:
	pass

func update(dt: float) -> void:
	set_needle(g.speed, clampf(sled.speed_kmh() / 160.0, 0, 1))
	set_needle(g.rpm, clampf(sled.synth.rpm / 9000.0, 0, 1) if sled.engine else 0.0)
	lcd.text = "FUEL %d%%  %+d°C" % [int(sled.fuel * 100), sled.air_temp()]
	bars.rotation.y = sled.steer * 0.45
	thumb.rotation.x = -sled.throttle * 0.6
	lever.rotation.y = sled.brake * 0.3
	key_n.rotation.z = -0.6 if sled.engine else 0.0
	sw.LIGHTS.rotation.x = -0.5 if sled.lights else 0.5
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.2))
	elif not hover.is_empty():
		set_hover({})

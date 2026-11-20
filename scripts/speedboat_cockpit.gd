class_name SpeedboatCockpit
extends CockpitKit
## The helm of the speedboat: a console on the starboard side with speed, rev and fuel gauges,
## the ignition key, nav-light and bilge switches, the horn, the steering wheel and the throttle.

const EYE := Vector3(0.55, 1.42, 0.22)    # cabin space: +X starboard, -Z forward

var boat: Boat
var cam: Camera3D
var active_view := false
var nav := false
var bilge := false
var g := {}
var wheel: Node3D
var lever: Node3D
var key_n: Node3D
var sw := {}
var nav_lamps: Array = []

func setup(b: Boat) -> void:
	boat = b
	var white := mat(0xf4f4f0, 0.35)
	var dark := mat(0x1b1c1e, 0.6)
	# the console rises to just under the windscreen; its gauge face leans back towards the driver
	box(self, Vector3(0.62, 1.16, 0.45), Vector3(0.55, 0.58, -0.62), white)
	box(self, Vector3(0.64, 0.03, 0.16), Vector3(0.55, 1.165, -0.44), mat(0x1b1c1e, 0.6), Vector3(-0.42, 0, 0))
	var face := node(self, Vector3(0.55, 1.03, -0.385), Vector3(-0.42, 0, 0))
	box(face, Vector3(0.6, 0.26, 0.02), Vector3.ZERO, dark)
	g.speed = gauge(face, Vector3(-0.14, 0.03, 0.012), 0.055, 225, 270, 25, 5, [], [0, 10, 20, 30, 40, 50], "KNOTS")
	g.rpm = gauge(face, Vector3(0.0, 0.03, 0.012), 0.045, 225, 270, 30, 5, [[0.85, 1.0, Color(0.9, 0.2, 0.15)]], [0, 2, 4, 6], "RPM x1000")
	g.fuel = gauge(face, Vector3(0.13, 0.05, 0.012), 0.032, 225, 90, 4, 4, [[0.0, 0.12, Color(0.9, 0.2, 0.15)]], ["E", "F"], "FUEL")
	# key, switches, horn on the lower part of the console face
	var low := node(self, Vector3(0.55, 0.62, -0.392))
	key_n = node(low, Vector3(-0.2, 0.0, 0.0))
	disc(low, 0.02, 0.006, Vector3(-0.2, 0, 0.003), mat(0x9aa1a8, 0.3, 0.8), 16)
	var k := box(key_n, Vector3(0.012, 0.03, 0.01), Vector3(0, 0, 0.012), mat(0xc8b060, 0.3, 0.9))
	ctl(key_n, Vector3(0.02, 0.025, 0.02), "Ignition key: click to start, right-click off (I)", "KEY", k, Vector3(0, 0, 0.012))
	label(low, "OFF ON START", Vector3(-0.2, 0.04, 0.004), 0.007)
	sw.NAV = toggle(low, Vector3(-0.06, 0.0, 0.0), "NAV", "Navigation lights (L)", "NAV")
	sw.BILGE = toggle(low, Vector3(0.02, 0.0, 0.0), "BILGE", "Bilge pump", "BILGE")
	button(low, Vector3(0.12, 0.0, 0.008), 0.05, 0.03, "HORN", "Horn (B)", "HORN")
	# steering wheel
	var sp := node(self, Vector3(0.55, 0.86, -0.2), Vector3(-0.5, 0, 0))
	wheel = node(sp, Vector3.ZERO)
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.17; tor.outer_radius = 0.19; tor.rings = 28
	rim.mesh = tor
	rim.material_override = mat(0x2a2c30, 0.5, 0.2)
	rim.rotation.x = PI / 2
	wheel.add_child(rim)
	for a in [0.0, 2.1, 4.2]:
		box(wheel, Vector3(0.015, 0.17, 0.01), Vector3(sin(a), cos(a), 0) * 0.09, mat(0xd8dde2, 0.2, 1.0), Vector3(0, 0, -a))
	disc(wheel, 0.035, 0.03, Vector3.ZERO, dark, 12)
	box(self, Vector3(0.05, 0.05, 0.22), Vector3(0.55, 0.81, -0.3), dark, Vector3(-0.5, 0, 0))
	# throttle lever on the right of the console
	box(self, Vector3(0.1, 0.12, 0.22), Vector3(0.9, 0.82, -0.5), dark)
	lever = node(self, Vector3(0.9, 0.88, -0.5))
	box(lever, Vector3(0.025, 0.22, 0.025), Vector3(0, 0.11, 0), mat(0xd8dde2, 0.2, 1.0))
	var kn := box(lever, Vector3(0.06, 0.05, 0.08), Vector3(0, 0.23, 0), dark)
	ctl(lever, Vector3(0.04, 0.13, 0.05), "Throttle: click ahead, right-click astern (W / S)", "THROTTLE", kn, Vector3(0, 0.12, 0))
	var tl := label(self, "AHEAD\n\nN\n\nASTERN", Vector3(0.96, 0.9, -0.5), 0.012)
	tl.rotation.y = -PI / 2
	# red (port) and green (starboard) bow lights and a white stern light
	for l in [[Vector3(-0.85, 1.25, -2.6), 0xff2010], [Vector3(0.85, 1.25, -2.6), 0x20ff40], [Vector3(0, 1.9, 3.3), 0xffffff]]:
		var m := glow(l[1])
		m.albedo_color = City.hexc(l[1]) * 2.0
		var lamp := box(self, Vector3(0.07, 0.07, 0.07), l[0], m)
		lamp.visible = false
		nav_lamps.append(lamp)
	box(self, Vector3(0.03, 0.8, 0.03), Vector3(0, 1.5, 3.3), mat(0xd8dde2, 0.2, 1.0))

func press(act: String, dir: int) -> void:
	match act:
		"KEY":
			if dir > 0 and not boat.engine:
				if boat.fuel <= 0: boat.toast.emit("Out of fuel"); return
				boat.engine = true
				boat.toast.emit("Outboard running")
			elif dir < 0:
				boat.engine = false
				boat.throttle = 0.0
		"NAV": nav = not nav
		"BILGE": bilge = not bilge
		"HORN":
			boat.synth.horn = true
			get_tree().create_timer(0.6).timeout.connect(func(): boat.synth.horn = false)
		"THROTTLE": boat.throttle = clampf(boat.throttle + 0.15 * dir, -0.5, 1.0)
	boat.synth.play("click")

func release() -> void:
	pass

func update(dt: float) -> void:
	set_needle(g.speed, clampf(boat.knots() / 50.0, 0, 1))
	set_needle(g.rpm, clampf(boat.synth.rpm / 6000.0, 0, 1) if boat.engine else 0.0)
	set_needle(g.fuel, boat.fuel)
	wheel.rotation.z = -boat.rudder * 2.4
	lever.rotation.x = -boat.throttle * 0.7
	key_n.rotation.z = -0.5 if boat.engine else 0.4
	sw.NAV.rotation.x = -0.5 if nav else 0.5
	sw.BILGE.rotation.x = -0.5 if bilge else 0.5
	for l in nav_lamps: l.visible = nav
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.4))
	elif not hover.is_empty():
		set_hover({})

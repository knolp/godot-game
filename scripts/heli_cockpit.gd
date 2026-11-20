class_name HeliCockpit
extends CockpitKit
## The cockpit of OH-HKJ and the systems behind it. Pilot in the right seat, as in most helicopters.
##
## Start-up, as in a light turbine helicopter:
##   BATT on, FUEL VALVE open, rotor brake released, throttle at IDLE, then START.
##   The gas producer (N1) winds up and lights off; open the throttle to FLY for 100% rotor.
## Press I to have all of that done for you.

const ATT_SHADER := preload("res://shaders/attitude.gdshader")
const EYE := Vector3(0.42, 1.86, -0.42)        # cabin space

var heli: Helicopter
var cam: Camera3D
var active_view := false

# switches and systems
var batt := false
var gen := false
var avion := false
var fuel_valve := false
var nav := false
var strobe := false
var beacon := false
var ldg := false
var pitot := false
var dome := false
var rotor_brake := true
var throttle_fly := false
var starting := false
var n1 := 0.0          # gas producer speed, %
var tot := 9.0         # turbine outlet temperature, °C
var fuel := 0.82       # tank fraction
var com := 122.800
var stby := 118.300
var xpdr_alt := false
var _quick := false
var held := ""

# parts that move or change
var gauges := {}
var att_mat: ShaderMaterial
var card: Node3D
var switches := {}
var annun := {}
var cyclic: Node3D
var collective_n: Node3D
var twist: Node3D
var pedals: Array = []
var radio_lbl: Label3D
var clock_lbl: Label3D
var compass_lbl: Label3D
var dome_light: OmniLight3D
var panel_light: OmniLight3D

func setup(h: Helicopter) -> void:
	heli = h
	_shell()
	_panel()
	_pedestal()
	_overhead()
	_controls()

# ---------- cabin: floor, seats, doors, bubble canopy and its frame ----------
func _shell() -> void:
	var floor_m := mat(0x2a2c2f, 0.95)
	var trim := mat(0x3a3d42, 0.8)
	var liner := mat(0x8d8a84, 1.0)
	var frame := mat(0x26282c, 0.6)
	var seat := mat(0x3b3226, 0.95)      # worn brown leather
	box(self, Vector3(1.9, 0.06, 2.2), Vector3(0, 0.63, -0.55), floor_m)
	box(self, Vector3(1.9, 0.05, 1.5), Vector3(0, 2.5, -0.15), liner)          # roof behind the bubble
	box(self, Vector3(1.9, 1.85, 0.06), Vector3(0, 1.57, 0.6), trim)          # rear bulkhead
	# bubble glass: a half ellipsoid pointing forward
	var g := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0; sph.height = 2.0; sph.is_hemisphere = true; sph.radial_segments = 32; sph.rings = 12
	g.mesh = sph
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.72, 0.8, 0.07)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.roughness = 0.05
	gm.metallic_specular = 1.0
	g.material_override = gm
	g.position = Vector3(0, 1.45, -0.9)
	g.rotation.x = -PI / 2
	g.scale = Vector3(1.0, 1.6, 1.15)
	add_child(g)
	# canopy frame: a centre bow and two side bows over the bubble, a sill line, the door posts
	for x0 in [0.0, -0.66, 0.66]:
		var k := sqrt(1.0 - x0 * x0)
		var prev := Vector3.ZERO
		for i in 15:
			var t := deg_to_rad(-38.0 + 128.0 * i / 14.0)
			var p := Vector3(x0, 1.45 + 1.15 * k * sin(t), -0.9 - 1.6 * k * cos(t))
			if i > 0: tube(self, prev, p, 0.045 if x0 == 0.0 else 0.035, frame)
			prev = p
	var prev2 := Vector3.ZERO
	for i in 17:
		var a := deg_to_rad(180.0 * i / 16.0)
		var p := Vector3(cos(a) * 0.985, 1.12, -0.9 - sin(a) * 1.6 * 0.83)
		if i > 0: tube(self, prev2, p, 0.03, frame)
		prev2 = p
	for sx in [-1.0, 1.0]:
		tube(self, Vector3(sx * 0.98, 0.66, -0.9), Vector3(sx * 0.98, 2.48, -0.9), 0.045, frame)
		tube(self, Vector3(sx * 0.98, 0.66, 0.45), Vector3(sx * 0.98, 2.48, 0.45), 0.045, frame)
		tube(self, Vector3(sx * 0.98, 2.47, -0.9), Vector3(sx * 0.98, 2.47, 0.45), 0.05, frame)
		# door: lower panel, window, handle, map pocket
		box(self, Vector3(0.04, 0.45, 1.35), Vector3(sx * 0.98, 0.9, -0.22), trim)
		box(self, Vector3(0.02, 0.18, 0.5), Vector3(sx * 0.955, 0.86, -0.1), mat(0x1e1f22))
		var dw := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.35, 1.3)
		dw.mesh = q
		dw.material_override = gm
		dw.position = Vector3(sx * 0.99, 1.78, -0.22)
		dw.rotation.y = PI / 2
		add_child(dw)
	var hd := box(self, Vector3(0.03, 0.04, 0.14), Vector3(0.95, 1.18, 0.25), mat(0xc0c4c8, 0.3, 0.9))
	ctl(hd, Vector3(0.03, 0.03, 0.08), "Door handle: get out once landed (F)", "EXIT", hd)
	# seats with harnesses
	for sx in [-0.42, 0.42]:
		box(self, Vector3(0.5, 0.3, 0.5), Vector3(sx, 0.82, -0.28), trim)
		box(self, Vector3(0.48, 0.1, 0.48), Vector3(sx, 1.02, -0.28), seat)
		box(self, Vector3(0.48, 0.8, 0.1), Vector3(sx, 1.45, 0.02), seat, Vector3(-0.12, 0, 0))
		box(self, Vector3(0.3, 0.2, 0.08), Vector3(sx, 1.96, 0.08), seat, Vector3(-0.12, 0, 0))
		for hx in [-0.1, 0.1]:
			box(self, Vector3(0.05, 0.62, 0.012), Vector3(sx + hx, 1.5, -0.06), mat(0x3a4a2a), Vector3(-0.3, 0, -hx))
		box(self, Vector3(0.36, 0.05, 0.012), Vector3(sx, 1.1, -0.45), mat(0x3a4a2a))
		box(self, Vector3(0.08, 0.08, 0.02), Vector3(sx, 1.12, -0.45), mat(0xc0c4c8, 0.3, 0.9))
	# headset hanging on the copilot side, fire extinguisher by the pilot's seat
	box(self, Vector3(0.16, 0.14, 0.06), Vector3(-0.6, 1.9, 0.56), mat(0x1b1c1f))
	var ext := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05; cy.bottom_radius = 0.05; cy.height = 0.35
	ext.mesh = cy
	ext.material_override = mat(0xb02020, 0.4)
	ext.position = Vector3(0.8, 0.85, 0.2)
	add_child(ext)
	dome_light = OmniLight3D.new()
	dome_light.position = Vector3(0, 2.35, -0.4)
	dome_light.omni_range = 2.2
	dome_light.light_energy = 0.8
	dome_light.light_color = Color(1.0, 0.9, 0.75)
	dome_light.visible = false
	add_child(dome_light)
	panel_light = OmniLight3D.new()
	panel_light.position = Vector3(0.3, 1.5, -0.9)
	panel_light.omni_range = 0.8
	panel_light.light_energy = 0.0
	panel_light.light_color = Color(1.0, 0.75, 0.55)
	add_child(panel_light)

# ---------- instrument panel ----------
func _panel() -> void:
	var dark := mat(0x232528, 0.85)
	box(self, Vector3(0.92, 0.03, 0.17), Vector3(0.3, 1.665, -1.29), dark)    # glareshield
	box(self, Vector3(0.92, 0.015, 0.02), Vector3(0.3, 1.652, -1.205), mat(0x111214))
	var p := node(self, Vector3(0.3, 1.43, -1.22), Vector3(0.3, 0, 0))
	p.scale = Vector3(1.22, 1.22, 1.22)
	box(p, Vector3(0.72, 0.34, 0.04), Vector3(0.015, 0, -0.02), dark)
	var r := 0.048
	var green := Color(0.2, 0.75, 0.3)
	var yellow := Color(0.95, 0.8, 0.2)
	var red := Color(0.9, 0.2, 0.15)
	gauges.asi = gauge(p, Vector3(0.015, 0.068, 0), r, 240, 300, 50, 10, [[0.16, 0.56, green], [0.56, 0.72, yellow], [0.72, 0.735, red]], [0, 50, 100, 150, 200, 250], "KM/H")
	var att := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(r * 2, r * 2)
	att.mesh = q
	att_mat = ShaderMaterial.new()
	att_mat.shader = ATT_SHADER
	att.material_override = att_mat
	att.position = Vector3(0.14, 0.068, 0.008)
	box(p, Vector3(r * 2.25, r * 2.25, 0.02), Vector3(0.14, 0.068, -0.006), mat(0x1a1b1e, 0.5))
	p.add_child(att)
	var wing := glow(0xf0b020)
	box(p, Vector3(0.028, 0.004, 0.002), Vector3(0.14 - 0.022, 0.068, 0.012), wing)
	box(p, Vector3(0.028, 0.004, 0.002), Vector3(0.14 + 0.022, 0.068, 0.012), wing)
	box(p, Vector3(0.005, 0.005, 0.002), Vector3(0.14, 0.068, 0.012), wing)
	gauges.alt = gauge(p, Vector3(0.265, 0.068, 0), r, 90, 360, 50, 5, [], [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], "ALT FT", 2, true)
	gauges.tach = gauge(p, Vector3(0.015, -0.07, 0), r, 225, 270, 24, 4, [[0.79, 0.865, green]], [0, 20, 40, 60, 80, 100, 120], "N1 / ROTOR %", 2)
	# heading indicator: a compass card that turns under a fixed lubber line
	box(p, Vector3(r * 2.25, r * 2.25, 0.02), Vector3(0.14, -0.07, -0.006), mat(0x1a1b1e, 0.5))
	disc(p, r, 0.012, Vector3(0.14, -0.07, 0.0), mat(0x0b0c0d, 0.4), 28)
	card = node(p, Vector3(0.14, -0.07, 0.008))
	for i in 36:
		var hdg := i * 10
		var a := deg_to_rad(90.0 - hdg)
		var big := i % 3 == 0
		var t := box(card, Vector3(0.0015, r * (0.16 if big else 0.09), 0.001), Vector3(cos(a), sin(a), 0) * r * (0.9 if big else 0.93), glow(0xeeeeea))
		t.rotation.z = a - PI / 2
		if big:
			var txt: String = {0: "N", 9: "E", 18: "S", 27: "W"}.get(i, str(i))
			var l := label(card, txt, Vector3(cos(a), sin(a), 0) * r * 0.66, r * (0.2 if txt.length() == 1 else 0.15), Color(1, 0.85, 0.3) if txt.length() == 1 else Color(0.93, 0.93, 0.9))
			l.rotation.z = a - PI / 2
	box(p, Vector3(0.002, r * 0.25, 0.002), Vector3(0.14, -0.07 + r * 0.85, 0.012), glow(0xf08020))
	var plane := glow(0xf0b020)
	box(p, Vector3(0.004, 0.03, 0.002), Vector3(0.14, -0.07, 0.012), plane)
	box(p, Vector3(0.026, 0.004, 0.002), Vector3(0.14, -0.064, 0.012), plane)
	gauges.vsi = gauge(p, Vector3(0.265, -0.07, 0), r, 350, 340, 40, 5, [], ["2", "1", "0", "1", "2"], "UP  FT/MIN x1000  DN")
	gauges.tq = gauge(p, Vector3(-0.11, 0.068, 0), r * 0.85, 225, 270, 24, 4, [[0.0, 0.83, green], [0.83, 0.845, red]], [0, 40, 80, 120], "TQ %")
	gauges.tot = gauge(p, Vector3(-0.11, -0.07, 0), r * 0.85, 225, 270, 20, 5, [[0.3, 0.74, green], [0.74, 0.76, red]], [0, 500, 1000], "TOT °C")
	gauges.fuel = gauge(p, Vector3(-0.235, 0.068, 0), r * 0.8, 225, 270, 8, 2, [[0.0, 0.1, red]], ["E", "½", "F"], "FUEL")
	# annunciator panel
	var names := [["LOW FUEL", 0xffa020], ["ENG OUT", 0xff3020], ["ROTOR RPM", 0xff3020], ["GEN FAIL", 0xffa020],
		["FUEL VALVE", 0xffa020], ["ROTOR BRK", 0xffa020], ["START", 0xffffff], ["CHIP", 0xffa020]]
	for i in names.size():
		var ax := -0.265 + (i % 2) * 0.06
		var ay := -0.04 - int(i / 2) * 0.022
		box(p, Vector3(0.056, 0.019, 0.006), Vector3(ax, ay, 0.002), mat(0x0a0b0c, 0.4))
		var l := label(p, names[i][0], Vector3(ax, ay, 0.006), 0.0075, Color(0.12, 0.12, 0.12))
		l.set_meta("on", City.hexc(names[i][1]))
		annun[names[i][0]] = l
	clock_lbl = label(p, "", Vector3(-0.235, 0.135, 0.004), 0.013, Color(0.6, 1.0, 0.75))
	label(p, "OH-HKJ   KUUSIJÄRVI", Vector3(0.14, 0.15, 0.004), 0.009, Color(0.75, 0.77, 0.8))
	label(p, "START: BATT ON · FUEL ON · BRK OFF · IDLE · START · FLY", Vector3(0.14, -0.15, 0.004), 0.0075, Color(0.8, 0.8, 0.75))
	# whiskey compass on the glareshield
	var wc := box(self, Vector3(0.08, 0.055, 0.06), Vector3(0.12, 1.71, -1.3), mat(0x15161a))
	compass_lbl = label(wc, "", Vector3(0, 0, 0.037), 0.02, Color(0.95, 0.95, 0.9))

# ---------- pedestal: radios and switches ----------
func _pedestal() -> void:
	var grey := mat(0x2a2c30, 0.85)
	box(self, Vector3(0.3, 0.54, 0.26), Vector3(0, 0.93, -1.34), grey)
	box(self, Vector3(0.3, 0.26, 0.6), Vector3(0, 0.79, -0.86), grey)
	var face := node(self, Vector3(0, 0.98, -1.208))
	box(face, Vector3(0.27, 0.2, 0.006), Vector3(0, 0.05, 0), mat(0x111214, 0.5))
	radio_lbl = label(face, "", Vector3(-0.02, 0.06, 0.004), 0.011, Color(1.0, 0.55, 0.2))
	knob(face, Vector3(0.11, 0.1, 0.004), 0.013, "COM frequency: click up, right-click down", "COM")
	button(face, Vector3(0.11, 0.065, 0.006), 0.022, 0.014, "<>", "Swap active and standby frequency", "SWAP")
	button(face, Vector3(0.11, 0.0, 0.006), 0.022, 0.014, "ALT", "Transponder mode", "XPDR")
	# switch panel on top of the console: forward is ON
	var sp := node(self, Vector3(0, 0.925, -0.86), Vector3(-PI / 2, 0, 0))
	box(sp, Vector3(0.28, 0.56, 0.006), Vector3(0, 0, 0), mat(0x111214, 0.5))
	var row1 := [["BATT", "Battery", "BATT"], ["GEN", "Generator", "GEN"], ["AVION", "Avionics", "AVION"], ["FUEL", "Fuel valve", "FUEL"]]
	var row2 := [["NAV", "Navigation lights", "NAV"], ["STROBE", "Anti-collision strobe", "STROBE"], ["BEACON", "Beacon", "BEACON"], ["PITOT", "Pitot heat", "PITOT"]]
	for i in 4:
		switches[row1[i][2]] = toggle(sp, Vector3(-0.1 + i * 0.066, 0.17, 0.004), row1[i][0], row1[i][1], row1[i][2])
		switches[row2[i][2]] = toggle(sp, Vector3(-0.1 + i * 0.066, 0.06, 0.004), row2[i][0], row2[i][1], row2[i][2])
	# guarded start button
	var sb := disc(sp, 0.018, 0.016, Vector3(-0.07, -0.07, 0.008), mat(0x2a7a3a, 0.5))
	box(sp, Vector3(0.05, 0.05, 0.003), Vector3(-0.07, -0.07, 0.003), mat(0xc8a020, 0.5))
	label(sp, "START", Vector3(-0.07, -0.105, 0.004), 0.009)
	ctl(sb, Vector3(0.02, 0.02, 0.012), "Starter (hold the switches ready: BATT, FUEL, rotor brake off, throttle IDLE)", "START", sb)
	var dl := button(sp, Vector3(0.07, -0.07, 0.008), 0.035, 0.02, "DOME", "Cabin light", "DOME")
	dl.rotation = Vector3.ZERO
	label(sp, "COLLECTIVE HEAD: THROTTLE, LDG LT", Vector3(0, -0.2, 0.004), 0.0075, Color(0.7, 0.7, 0.68))

# ---------- overhead console ----------
func _overhead() -> void:
	var oc := node(self, Vector3(0, 2.465, -0.7), Vector3(PI / 2, 0, 0))
	box(oc, Vector3(0.38, 0.36, 0.04), Vector3.ZERO, mat(0x2a2c30, 0.85))
	for i in 18:
		disc(oc, 0.007, 0.012, Vector3(-0.15 + (i % 9) * 0.037, -0.1 + int(i / 9) * 0.05, 0.026), mat(0x111214), 8)
	label(oc, "CIRCUIT BREAKERS", Vector3(0, -0.15, 0.022), 0.009)
	# rotor brake: a red T-handle, pulled down to brake
	var rb := node(self, Vector3(0.12, 2.43, -0.82))
	box(rb, Vector3(0.012, 0.06, 0.012), Vector3(0, -0.03, 0), mat(0x9aa1a8, 0.3, 0.8))
	var th := box(rb, Vector3(0.09, 0.02, 0.02), Vector3(0, -0.065, 0), mat(0xc02020, 0.5))
	ctl(rb, Vector3(0.05, 0.05, 0.02), "Rotor brake (only below 40% rotor)", "RBRAKE", th, Vector3(0, -0.05, 0))
	switches["RBRAKE"] = rb

# ---------- cyclic, collective, pedals ----------
func _controls() -> void:
	var metal := mat(0x2b2e33, 0.5, 0.4)
	var grip := mat(0x111214, 0.7)
	cyclic = node(self, Vector3(0.42, 0.66, -0.98))
	tube(cyclic, Vector3.ZERO, Vector3(0, 0.45, 0.05), 0.03, metal)
	tube(cyclic, Vector3(0, 0.45, 0.05), Vector3(0, 0.62, 0.12), 0.03, metal)
	var g := box(cyclic, Vector3(0.045, 0.13, 0.05), Vector3(0, 0.69, 0.13), grip, Vector3(-0.25, 0, 0))
	var ptt := box(g, Vector3(0.012, 0.025, 0.012), Vector3(0, 0.0, -0.03), mat(0x8a1a1a))
	ctl(ptt, Vector3(0.012, 0.02, 0.015), "Radio transmit (cyclic trigger)", "PTT", ptt)
	box(g, Vector3(0.016, 0.016, 0.01), Vector3(0, 0.05, 0.022), mat(0x9aa1a8, 0.3, 0.8))
	box(self, Vector3(0.12, 0.03, 0.12), Vector3(0.42, 0.665, -0.98), mat(0x1b1c1f))   # boot
	# collective: pivots at the back, rises at the front; throttle twist grip and switch box on the end
	collective_n = node(self, Vector3(0.17, 0.86, -0.08))
	tube(collective_n, Vector3.ZERO, Vector3(0, 0, -0.55), 0.035, metal)
	twist = node(collective_n, Vector3(0, 0, -0.52))
	var tg := MeshInstance3D.new()
	var tc := CylinderMesh.new()
	tc.top_radius = 0.028; tc.bottom_radius = 0.028; tc.height = 0.14; tc.radial_segments = 12
	tg.mesh = tc
	tg.material_override = grip
	tg.rotation.x = PI / 2
	twist.add_child(tg)
	box(twist, Vector3(0.006, 0.01, 0.14), Vector3(0, 0.03, 0), glow(0xf0f0e8))   # index line shows the twist
	ctl(twist, Vector3(0.035, 0.035, 0.08), "Throttle: IDLE / FLY (twist grip)", "THROTTLE", tg)
	var head := box(collective_n, Vector3(0.07, 0.06, 0.07), Vector3(0, 0.03, -0.64), grip)
	var ll := box(head, Vector3(0.012, 0.012, 0.025), Vector3(0.0, 0.035, 0.0), mat(0xd8dde2, 0.2, 1.0))
	ctl(ll, Vector3(0.02, 0.02, 0.02), "Landing light (L)", "LDG", ll)
	label(head, "LDG LT", Vector3(0, 0, 0.036), 0.009)
	switches["LDG"] = ll
	# anti-torque pedals
	for px in [0.3, 0.54]:
		var pn := node(self, Vector3(px, 0.78, -1.6))
		box(pn, Vector3(0.1, 0.16, 0.025), Vector3.ZERO, metal, Vector3(-0.5, 0, 0))
		box(self, Vector3(0.03, 0.03, 0.2), Vector3(px, 0.7, -1.6), metal)
		pedals.append(pn)

# ---------- controls ----------
func press(act: String, dir: int) -> void:
	match act:
		"BATT": batt = not batt
		"GEN": gen = not gen
		"AVION": avion = not avion
		"FUEL": fuel_valve = not fuel_valve
		"NAV": nav = not nav
		"STROBE": strobe = not strobe
		"BEACON": beacon = not beacon
		"PITOT": pitot = not pitot
		"LDG": ldg = not ldg
		"DOME": dome = not dome
		"RBRAKE":
			if not rotor_brake and heli.rotor > 0.4:
				heli.toast.emit("Rotor brake: only below 40% rotor speed")
				return
			if not rotor_brake and heli.engine:
				heli.toast.emit("Not with the engine running")
				return
			rotor_brake = not rotor_brake
		"THROTTLE":
			throttle_fly = not throttle_fly if dir > 0 else false
			heli.toast.emit("Throttle " + ("FLY" if throttle_fly else "IDLE"))
		"START": _start()
		"COM":
			com = clampf(snappedf(com + 0.025 * dir, 0.005), 118.0, 136.975)
		"SWAP":
			var t := com; com = stby; stby = t
		"XPDR": xpdr_alt = not xpdr_alt
		"PTT":
			if avion and batt:
				heli.toast.emit("Kuusijärvi traffic, OH-HKJ, %s." % ("lifting from the helipad" if heli.landed else "overhead"))
		"EXIT": heli.exit_requested.emit()
	heli.synth.play("click")

func release() -> void:
	held = ""

func _start() -> void:
	if heli.engine or starting: return
	if not batt: heli.toast.emit("No power. BATT on first"); return
	if not fuel_valve: heli.toast.emit("FUEL VALVE is closed"); return
	if rotor_brake: heli.toast.emit("Release the rotor brake (overhead red handle)"); return
	if throttle_fly: heli.toast.emit("Throttle to IDLE for the start"); return
	if fuel <= 0: heli.toast.emit("Tanks are dry"); return
	starting = true
	heli.toast.emit("Starter engaged")

## Press I: run the whole start-up (or shut down) for you.
func quick() -> void:
	if heli.engine or starting:
		throttle_fly = false
		fuel_valve = false
		heli.toast.emit("Shutting down: throttle IDLE, fuel valve closed")
		return
	batt = true; gen = true; avion = true; fuel_valve = true; nav = true; beacon = true; strobe = true
	rotor_brake = false; throttle_fly = false
	_quick = true
	_start()

func instant_run() -> void:
	batt = true; gen = true; avion = true; fuel_valve = true; nav = true; beacon = true; strobe = true
	rotor_brake = false; throttle_fly = true; n1 = 100.0; tot = 640.0
	heli.engine = true

# ---------- per frame ----------
func update(dt: float, cf: float, cr: float, ped: float) -> void:
	# engine: the starter winds N1 up, it lights off near 15% and runs at 60% idle, 100% at FLY
	if starting:
		n1 = move_toward(n1, 62.0, dt * 13.0)
		tot = move_toward(tot, 760.0 if n1 > 15 else 120.0, dt * 260.0)
		if n1 >= 60.0:
			starting = false
			heli.engine = true
			heli.toast.emit("Engine running at idle. Open the throttle to FLY" if not _quick else "Engine running")
			if _quick:
				throttle_fly = true
				_quick = false
	elif heli.engine:
		if not fuel_valve or fuel <= 0:
			heli.engine = false
			heli.toast.emit("Flameout!" if fuel <= 0 else "Engine shut down")
		var want := (97.0 + 4.0 * heli.collective) if throttle_fly else 62.0
		n1 = move_toward(n1, want, dt * 9.0)
		tot = move_toward(tot, (480.0 + 330.0 * heli.collective) if throttle_fly else 420.0, dt * 60.0)
		fuel = maxf(0.0, fuel - dt * (0.00004 + 0.00012 * heli.collective))
	else:
		n1 = move_toward(n1, 0.0, dt * 9.0)
		tot = move_toward(tot, 9.0, dt * 25.0)
	heli.rotor_target = (1.0 if throttle_fly else 0.68) if heli.engine else 0.0
	heli.rotor_brake = rotor_brake
	var power := batt
	var radios := batt and avion
	# instruments
	var v := heli.vel
	var hs := Vector2(v.x, v.z).length() * 3.6
	var alt_ft := maxf(0.0, heli.global_position.y) * 3.281
	set_needle(gauges.asi, clampf(hs / 250.0, 0, 1))
	set_needle(gauges.alt, fmod(alt_ft, 1000.0) / 1000.0, 0)
	set_needle(gauges.alt, fmod(alt_ft, 10000.0) / 10000.0, 1)
	set_needle(gauges.vsi, clampf((v.y * 196.85 / 2000.0 + 1.0) / 2.0, 0, 1))
	set_needle(gauges.tach, clampf(n1 / 120.0, 0, 1), 0)
	set_needle(gauges.tach, clampf(heli.rotor * 100.0 / 120.0, 0, 1), 1)
	set_needle(gauges.tq, clampf(heli.collective * heli.rotor * heli.rotor * 105.0 / 120.0, 0, 1) if heli.engine else 0.0)
	set_needle(gauges.tot, clampf(tot / 1000.0, 0, 1))
	set_needle(gauges.fuel, fuel if power else 0.0)
	att_mat.set_shader_parameter("pitch", heli.pitch)
	att_mat.set_shader_parameter("roll", heli.roll)
	att_mat.set_shader_parameter("power", 1.0 if power else 0.0)
	var hdg := fposmod(rad_to_deg(atan2(sin(heli.yaw), -cos(heli.yaw))), 360.0)
	if power: card.rotation.z = deg_to_rad(hdg)
	var cards := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	compass_lbl.text = "%s %03d" % [cards[roundi(hdg / 45.0) % 8], int(hdg)]
	clock_lbl.text = Time.get_time_string_from_system().substr(0, 5) if power else ""
	radio_lbl.text = ("COM1 %.3f\nSTBY %.3f\nXPDR 7000 %s" % [com, stby, "ALT" if xpdr_alt else "ON"]) if radios else ""
	_annun("LOW FUEL", power and fuel < 0.1)
	_annun("ENG OUT", power and not heli.engine and not starting)
	_annun("ROTOR RPM", power and (heli.rotor < 0.9 and (heli.engine or heli.rotor > 0.1)))
	_annun("GEN FAIL", power and heli.engine and not gen)
	_annun("FUEL VALVE", power and not fuel_valve)
	_annun("ROTOR BRK", power and rotor_brake)
	_annun("START", power and starting)
	_annun("CHIP", false)
	# moving controls
	for k in switches:
		var on: bool = {"BATT": batt, "GEN": gen, "AVION": avion, "FUEL": fuel_valve, "NAV": nav, "STROBE": strobe,
			"BEACON": beacon, "PITOT": pitot, "LDG": ldg, "RBRAKE": rotor_brake}[k]
		if k == "RBRAKE": switches[k].position.y = 2.43 - (0.05 if on else 0.0)
		elif k == "LDG": switches[k].rotation.x = -0.6 if on else 0.4
		else: switches[k].rotation.x = -0.5 if on else 0.5
	cyclic.rotation = Vector3(-cf * 0.18, 0, -cr * 0.18)
	collective_n.rotation.x = heli.collective * 0.32
	twist.rotation.z = 1.2 if throttle_fly else 0.0
	pedals[0].position.z = -1.6 - ped * 0.05
	pedals[1].position.z = -1.6 + ped * 0.05
	dome_light.visible = dome and power
	panel_light.light_energy = 0.35 if (power and nav) else 0.0
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.6))
	elif not hover.is_empty():
		set_hover({})

func _annun(n: String, on: bool) -> void:
	var l: Label3D = annun[n]
	l.modulate = l.get_meta("on") if on else Color(0.13, 0.13, 0.13)

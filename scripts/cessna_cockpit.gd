class_name CessnaCockpit
extends CockpitKit
## Cockpit of OH-CSK: the classic six-pack (airspeed, attitude, altimeter, turn coordinator,
## heading, vertical speed), tachometer, fuel/oil gauges, radio stack, yokes, throttle, mixture,
## carb heat, flap switch, trim wheel, fuel selector, magneto key and the switch row.
## Pilot in the left seat.
##
## Start-up: MASTER on, fuel selector BOTH, mixture RICH, throttle cracked (a little in),
## key to START. The key springs back to BOTH when the engine catches.

const ATT_SHADER := preload("res://shaders/attitude.gdshader")
const EYE := Vector3(-0.3, 1.6, -0.42)       # cabin space

var plane: Cessna
var cam: Camera3D
var active_view := false

var master := false
var avionics := false
var mags := 0            # 0 OFF, 1 R, 2 L, 3 BOTH, 4 START
var mixture := 0.0       # 0 idle cut-off .. 1 full rich
var carb_heat := false
var fuel_sel := 0        # 0 BOTH, 1 LEFT, 2 RIGHT, 3 OFF
var fuel_l := 21.0       # US gallons in each tank
var fuel_r := 19.5
var beacon := false
var land := false
var taxi := false
var nav := false
var strobe := false
var running := false
var rpm := 0.0
var crank_t := 0.0
var oil_t := 9.0
var com := 119.100
var _quick := false
var _starter_t := 0.0
var _dry_t := 0.0

var g := {}
var att_mat: ShaderMaterial
var card: Node3D
var tc_needle: Node3D
var tc_ball: Node3D
var sw := {}
var key_n: Node3D
var throttle_n: Node3D
var mixture_n: Node3D
var carb_n: Node3D
var flap_n: Node3D
var flap_ind: Node3D
var trim_n: Node3D
var trim_ind: Node3D
var sel_n: Node3D
var yokes: Array = []
var pedals: Array = []
var radio_lbl: Label3D
var compass_lbl: Label3D
var clock_lbl: Label3D
var hobbs_lbl: Label3D
var _hobbs := 1843.2

func setup(p: Cessna) -> void:
	plane = p
	_cabin()
	_panel()
	_lower()
	_controls()

func shutdown() -> void:
	running = false; rpm = 0.0; crank_t = 0.0; mags = 0; master = false; avionics = false
	mixture = 0.0; beacon = false; land = false; taxi = false; nav = false; strobe = false

# ---------- cabin ----------
func _cabin() -> void:
	var trim_m := mat(0x8f8879, 0.9)       # beige plastic, as in older 172s
	var carpet := mat(0x3a3530, 1.0)
	var seat := mat(0x5a4a3a, 0.95)
	var frame := mat(0xbdb6a6, 0.85)
	box(self, Vector3(1.12, 0.04, 2.2), Vector3(0, 0.7, -0.35), carpet)
	box(self, Vector3(1.14, 0.04, 1.9), Vector3(0, 1.94, -0.25), mat(0xc9c2b2, 1.0))     # headliner
	box(self, Vector3(1.12, 0.5, 0.2), Vector3(0, 0.97, -1.45), mat(0x2b2a28))           # under the panel
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.7, 0.78, 0.07)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.roughness = 0.05
	glass.metallic_specular = 1.0
	# windshield, side and rear windows
	var ws := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 0.72)
	ws.mesh = q
	ws.material_override = glass
	ws.position = Vector3(0, 1.69, -1.16)
	ws.rotation.x = 0.88
	add_child(ws)
	tube(self, Vector3(0, 1.49, -1.45), Vector3(0, 1.92, -0.88), 0.025, frame)          # centre strip
	for sx in [-1.0, 1.0]:
		tube(self, Vector3(sx * 0.56, 1.49, -1.45), Vector3(sx * 0.56, 1.92, -0.88), 0.06, frame)   # A-pillars
		tube(self, Vector3(sx * 0.57, 0.72, 0.1), Vector3(sx * 0.57, 1.92, 0.1), 0.06, frame)       # door post
		box(self, Vector3(0.04, 0.5, 1.5), Vector3(sx * 0.57, 0.97, -0.55), trim_m)                # door panel
		box(self, Vector3(0.06, 0.06, 0.55), Vector3(sx * 0.53, 1.12, -0.5), trim_m)               # armrest
		var w := MeshInstance3D.new()
		var wq := QuadMesh.new()
		wq.size = Vector2(1.45, 0.7)
		w.mesh = wq
		w.material_override = glass
		w.position = Vector3(sx * 0.575, 1.57, -0.5)
		w.rotation.y = PI / 2
		add_child(w)
		var rw := MeshInstance3D.new()
		rw.mesh = wq
		rw.material_override = glass
		rw.position = Vector3(sx * 0.575, 1.5, 0.75)
		rw.rotation.y = PI / 2
		rw.scale = Vector3(0.9, 0.85, 1)
		add_child(rw)
		box(self, Vector3(0.04, 0.6, 1.0), Vector3(sx * 0.57, 1.0, 0.65), trim_m)
	var hd := box(self, Vector3(0.03, 0.03, 0.12), Vector3(-0.545, 1.2, -0.15), mat(0x9aa1a8, 0.3, 0.8))
	ctl(hd, Vector3(0.03, 0.03, 0.07), "Door handle: get out once stopped (F)", "EXIT", hd)
	# seats, front two and the rear bench
	for sx in [-0.3, 0.3]:
		box(self, Vector3(0.44, 0.12, 0.46), Vector3(sx, 0.9, -0.2), seat)
		box(self, Vector3(0.44, 0.7, 0.1), Vector3(sx, 1.3, 0.08), seat, Vector3(-0.15, 0, 0))
		box(self, Vector3(0.05, 0.25, 0.25), Vector3(sx, 0.78, -0.2), mat(0x6b6e72, 0.4, 0.6))
		for hx in [-0.08, 0.08]:
			box(self, Vector3(0.04, 0.6, 0.01), Vector3(sx + hx, 1.32, 0.0), mat(0x2a2b2d), Vector3(-0.2, 0, -hx * 2))
	box(self, Vector3(1.05, 0.12, 0.45), Vector3(0, 0.9, 0.72), seat)
	box(self, Vector3(1.05, 0.62, 0.1), Vector3(0, 1.25, 0.98), seat, Vector3(-0.12, 0, 0))
	# overhead: air vents and the fuel tank sight gauges in the wing roots
	for sx in [-0.45, 0.45]:
		var vent := disc(self, 0.03, 0.04, Vector3(sx, 1.91, -0.85), mat(0x2b2a28), 12)
		vent.rotation.x = 0
		var fl := label(self, "FUEL", Vector3(sx, 1.9, -0.3), 0.012)
		fl.rotation.x = PI / 2

# ---------- instrument panel ----------
func _panel() -> void:
	var p := node(self, Vector3(0, 1.27, -1.33), Vector3(0.1, 0, 0))
	box(p, Vector3(1.12, 0.42, 0.05), Vector3(0, 0, -0.025), mat(0x2b2a28, 0.85))
	box(self, Vector3(1.12, 0.03, 0.2), Vector3(0, 1.5, -1.42), mat(0x1c1b1a, 0.9))     # glareshield
	var r := 0.052
	var green := Color(0.2, 0.75, 0.3)
	var yellow := Color(0.95, 0.8, 0.2)
	var red := Color(0.9, 0.2, 0.15)
	var white := Color(0.9, 0.9, 0.88)
	# airspeed in knots: white flap arc, green normal, yellow caution, red never-exceed
	g.asi = gauge(p, Vector3(-0.45, 0.09, 0), r, 240, 330, 40, 4, [[0.165, 0.425, white], [0.205, 0.64, green], [0.64, 0.815, yellow], [0.815, 0.83, red]], [0, 40, 80, 120, 160, 200], "KNOTS")
	# attitude indicator
	var att := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(r * 2, r * 2)
	att.mesh = q
	att_mat = ShaderMaterial.new()
	att_mat.shader = ATT_SHADER
	att.material_override = att_mat
	att.position = Vector3(-0.3, 0.09, 0.008)
	box(p, Vector3(r * 2.25, r * 2.25, 0.02), Vector3(-0.3, 0.09, -0.006), mat(0x1a1b1e, 0.5))
	p.add_child(att)
	var wing := glow(0xf08020)
	box(p, Vector3(0.03, 0.004, 0.002), Vector3(-0.3 - 0.024, 0.09, 0.012), wing)
	box(p, Vector3(0.03, 0.004, 0.002), Vector3(-0.3 + 0.024, 0.09, 0.012), wing)
	box(p, Vector3(0.005, 0.005, 0.002), Vector3(-0.3, 0.09, 0.012), wing)
	g.alt = gauge(p, Vector3(-0.15, 0.09, 0), r, 90, 360, 50, 5, [], [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], "ALT FT", 2, true)
	# turn coordinator: a little aeroplane that banks with the turn rate, and the slip ball
	box(p, Vector3(r * 2.25, r * 2.25, 0.02), Vector3(-0.45, -0.05, -0.006), mat(0x1a1b1e, 0.5))
	disc(p, r, 0.012, Vector3(-0.45, -0.05, 0.0), mat(0x0b0c0d, 0.4), 28)
	for a in [-0.35, 0.0, 0.35]:
		var m := box(p, Vector3(0.004, 0.012, 0.002), Vector3(-0.45, -0.05, 0.008) + Vector3(sin(a), -cos(a), 0) * r * 0.82 * (1 if a != 0.0 else 0) + (Vector3(0, -r * 0.82, 0) if a == 0.0 else Vector3.ZERO), glow(0xeeeeea))
		m.rotation.z = a
	for a in [-0.35, 0.35]:
		var m2 := box(p, Vector3(0.012, 0.003, 0.002), Vector3(-0.45, -0.05, 0.008) + Vector3(-cos(a) * signf(a), -sin(absf(a)), 0) * r * 0.62, glow(0xeeeeea))
		m2.rotation.z = a
	label(p, "L        R\n\n2 MIN", Vector3(-0.45, -0.065, 0.008), r * 0.14, Color(0.85, 0.85, 0.82))
	tc_needle = node(p, Vector3(-0.45, -0.045, 0.01))
	box(tc_needle, Vector3(r * 1.3, 0.004, 0.002), Vector3.ZERO, glow(0xf0f0e8))
	box(tc_needle, Vector3(0.004, 0.014, 0.002), Vector3(0, 0.006, 0), glow(0xf0f0e8))
	box(p, Vector3(r * 0.9, 0.012, 0.004), Vector3(-0.45, -0.085, 0.008), mat(0x2a3a30, 0.2))
	tc_ball = node(p, Vector3(-0.45, -0.085, 0.012))
	disc(tc_ball, 0.005, 0.004, Vector3.ZERO, glow(0x101010), 10)
	# heading indicator
	box(p, Vector3(r * 2.25, r * 2.25, 0.02), Vector3(-0.3, -0.05, -0.006), mat(0x1a1b1e, 0.5))
	disc(p, r, 0.012, Vector3(-0.3, -0.05, 0.0), mat(0x0b0c0d, 0.4), 28)
	card = node(p, Vector3(-0.3, -0.05, 0.008))
	for i in 36:
		var a := deg_to_rad(90.0 - i * 10)
		var big := i % 3 == 0
		var t := box(card, Vector3(0.0015, r * (0.16 if big else 0.09), 0.001), Vector3(cos(a), sin(a), 0) * r * (0.9 if big else 0.93), glow(0xeeeeea))
		t.rotation.z = a - PI / 2
		if big:
			var txt: String = {0: "N", 9: "E", 18: "S", 27: "W"}.get(i, str(i))
			var l := label(card, txt, Vector3(cos(a), sin(a), 0) * r * 0.66, r * (0.2 if txt.length() == 1 else 0.15))
			l.rotation.z = a - PI / 2
	var plane_m := glow(0xf08020)
	box(p, Vector3(0.004, 0.03, 0.002), Vector3(-0.3, -0.05, 0.012), plane_m)
	box(p, Vector3(0.026, 0.004, 0.002), Vector3(-0.3, -0.044, 0.012), plane_m)
	g.vsi = gauge(p, Vector3(-0.15, -0.05, 0), r, 350, 340, 40, 5, [], ["2", "1", "0", "1", "2"], "UP  FPM x1000  DN")
	# engine and fuel
	g.tach = gauge(p, Vector3(-0.3, -0.165, 0), r * 0.82, 225, 270, 35, 5, [[0.61, 0.77, green], [0.77, 0.78, red]], [0, 5, 10, 15, 20, 25, 30, 35], "RPM x100")
	g.fuel_l = gauge(p, Vector3(-0.02, 0.1, 0), r * 0.55, 225, 90, 4, 4, [[0.0, 0.1, red]], ["E", "F"], "FUEL L")
	g.fuel_r = gauge(p, Vector3(0.06, 0.1, 0), r * 0.55, 225, 90, 4, 4, [[0.0, 0.1, red]], ["E", "F"], "FUEL R")
	g.oil_t = gauge(p, Vector3(-0.02, 0.02, 0), r * 0.55, 225, 90, 4, 4, [[0.35, 0.8, green]], ["", ""], "OIL °F")
	g.oil_p = gauge(p, Vector3(0.06, 0.02, 0), r * 0.55, 225, 90, 4, 4, [[0.4, 0.85, green]], ["", ""], "OIL PSI")
	g.vac = gauge(p, Vector3(-0.02, -0.06, 0), r * 0.55, 225, 90, 4, 4, [[0.45, 0.65, green]], ["", ""], "SUCTION")
	g.amp = gauge(p, Vector3(0.06, -0.06, 0), r * 0.55, 225, 90, 4, 4, [], ["-", "+"], "AMPS")
	# radio stack
	box(p, Vector3(0.24, 0.2, 0.01), Vector3(0.24, 0.06, 0.0), mat(0x111214, 0.5))
	radio_lbl = label(p, "", Vector3(0.21, 0.08, 0.008), 0.011, Color(1.0, 0.55, 0.2))
	knob(p, Vector3(0.33, 0.12, 0.006), 0.012, "COM frequency: click up, right-click down", "COM")
	button(p, Vector3(0.33, 0.07, 0.008), 0.022, 0.014, "<>", "Swap frequencies", "SWAP")
	button(p, Vector3(0.33, 0.02, 0.008), 0.022, 0.014, "ID", "Transponder ident", "IDENT")
	# flap switch and position indicator
	flap_n = node(p, Vector3(0.18, -0.12, 0.01))
	var fl := box(flap_n, Vector3(0.035, 0.012, 0.03), Vector3(0, 0, 0.015), mat(0xe8e8e4, 0.4))
	ctl(flap_n, Vector3(0.025, 0.02, 0.03), "Flaps: click down 10°, right-click up ( ] and [ )", "FLAPS", fl, Vector3(0, 0, 0.015))
	box(p, Vector3(0.008, 0.08, 0.004), Vector3(0.23, -0.12, 0.004), mat(0x111214))
	for i in 4:
		label(p, str(i * 10), Vector3(0.25, -0.09 - i * 0.022, 0.004), 0.009)
	flap_ind = node(p, Vector3(0.23, -0.09, 0.008))
	box(flap_ind, Vector3(0.016, 0.004, 0.002), Vector3.ZERO, glow(0xf0f0e8))
	label(p, "FLAPS", Vector3(0.2, -0.175, 0.004), 0.009)
	# clock and hobbs meter on the right
	clock_lbl = label(p, "", Vector3(0.45, 0.12, 0.004), 0.016, Color(0.6, 1.0, 0.75))
	hobbs_lbl = label(p, "", Vector3(0.45, 0.07, 0.004), 0.009, Color(0.85, 0.85, 0.8))
	label(p, "OH-CSK   CESSNA 172", Vector3(0.45, 0.0, 0.004), 0.009, Color(0.75, 0.77, 0.8))
	label(p, "MANEUVERING SPEED 99 KIAS\nNO ACROBATIC MANEUVERS", Vector3(0.45, -0.06, 0.004), 0.0065, Color(0.85, 0.85, 0.8))
	var wc := box(self, Vector3(0.07, 0.05, 0.06), Vector3(0, 1.54, -1.4), mat(0x15161a))
	compass_lbl = label(wc, "", Vector3(0, 0, 0.032), 0.018, Color(0.95, 0.95, 0.9))

# ---------- the lower panel: switches, key, push-pull controls ----------
func _lower() -> void:
	var f := node(self, Vector3(0, 1.02, -1.345))
	box(f, Vector3(1.1, 0.12, 0.006), Vector3.ZERO, mat(0x232220, 0.85))
	# master switch (the red split rocker) and avionics
	sw.MASTER = toggle(f, Vector3(-0.5, 0.02, 0.003), "MASTER", "Master switch", "MASTER")
	sw.AVION = toggle(f, Vector3(-0.08, 0.02, 0.003), "AVIONICS", "Avionics power", "AVION")
	# magneto key: OFF R L BOTH START
	key_n = node(f, Vector3(-0.42, 0.01, 0.004))
	disc(f, 0.02, 0.006, Vector3(-0.42, 0.01, 0.002), mat(0x9aa1a8, 0.3, 0.8), 18)
	var k := box(key_n, Vector3(0.012, 0.032, 0.008), Vector3(0, 0.0, 0.01), mat(0xc8b060, 0.3, 0.9))
	ctl(key_n, Vector3(0.02, 0.025, 0.02), "Magneto key: click toward START, right-click toward OFF (I for quick start)", "KEY", k, Vector3(0, 0, 0.01))
	var names := ["OFF", "R", "L", "BOTH", "START"]
	for i in 5:
		var a := deg_to_rad(150.0 - i * 30.0)
		label(f, names[i], Vector3(-0.42 + cos(a) * 0.034, 0.01 + sin(a) * 0.034, 0.003), 0.0055)
	# light switches
	var ls := [["BCN", "Beacon", "BEACON"], ["LAND", "Landing light (L)", "LAND"], ["TAXI", "Taxi light", "TAXI"], ["NAV", "Navigation lights", "NAV"], ["STRB", "Strobes", "STROBE"]]
	for i in ls.size():
		sw[ls[i][2]] = toggle(f, Vector3(-0.34 + i * 0.045, 0.02, 0.003), ls[i][0], ls[i][1], ls[i][2])
	# push-pull knobs: carb heat, throttle, mixture (in = forward = more)
	carb_n = _pushpull(f, Vector3(-0.02, -0.02, 0.0), 0x6b6e72, "CARB HEAT", "Carburettor heat", "CARB", 0.016)
	throttle_n = _pushpull(f, Vector3(0.05, -0.02, 0.0), 0x111214, "THROTTLE", "Throttle: click in, right-click out (Space / Shift)", "THROTTLE", 0.019)
	mixture_n = _pushpull(f, Vector3(0.12, -0.02, 0.0), 0xc02020, "MIXTURE", "Mixture: click rich, right-click lean / cut-off", "MIXTURE", 0.016)
	# parking brake
	var pb := box(f, Vector3(0.05, 0.015, 0.03), Vector3(-0.52, -0.045, 0.02), mat(0x111214))
	ctl(pb, Vector3(0.03, 0.015, 0.02), "Parking brake (P)", "PARK", pb)
	label(f, "PARK BRAKE", Vector3(-0.52, -0.03, 0.004), 0.006)

func _pushpull(parent: Node3D, pos: Vector3, hex: int, caption: String, name: String, act: String, r: float) -> Node3D:
	var n := node(parent, pos)
	var shaft := disc(n, 0.004, 0.09, Vector3(0, 0, 0.045), mat(0xc0c4c8, 0.2, 0.9), 8)
	shaft.position.z = 0.045
	var kn := disc(n, r, 0.02, Vector3(0, 0, 0.095), mat(hex, 0.5), 16)
	ctl(n, Vector3(r, r, 0.02), name, act, kn, Vector3(0, 0, 0.095))
	label(parent, caption, pos + Vector3(0, -0.03, 0.003), 0.0055)
	return n

# ---------- yokes, pedals, trim wheel, fuel selector ----------
func _controls() -> void:
	var dark := mat(0x1c1b1a, 0.7)
	var metal := mat(0xc0c4c8, 0.25, 0.9)
	for sx in [-0.3, 0.3]:
		var y := node(self, Vector3(sx, 1.12, -1.05))
		var shaft := disc(y, 0.012, 0.4, Vector3(0, 0, -0.2), metal, 10)
		shaft.position.z = -0.2
		var hub := node(y, Vector3.ZERO)
		box(hub, Vector3(0.06, 0.06, 0.04), Vector3.ZERO, dark)
		box(hub, Vector3(0.3, 0.035, 0.035), Vector3(0, -0.01, 0), dark)
		for hx in [-0.15, 0.15]:
			box(hub, Vector3(0.04, 0.11, 0.04), Vector3(hx, 0.035, 0), dark)
		box(hub, Vector3(0.008, 0.012, 0.008), Vector3(-0.15, 0.09, 0.02), mat(0x8a1a1a))
		yokes.append([y, hub])
	for px in [-0.38, -0.22, 0.22, 0.38]:
		var pn := node(self, Vector3(px, 0.8, -1.3))
		box(pn, Vector3(0.08, 0.13, 0.02), Vector3.ZERO, metal, Vector3(-0.4, 0, 0))
		pedals.append(pn)
	# trim wheel between the seats
	trim_n = node(self, Vector3(0, 0.82, -0.82))
	var tw := MeshInstance3D.new()
	var tc := CylinderMesh.new()
	tc.top_radius = 0.09; tc.bottom_radius = 0.09; tc.height = 0.025; tc.radial_segments = 20
	tw.mesh = tc
	tw.material_override = mat(0x1c1b1a, 0.6)
	tw.rotation.z = PI / 2
	trim_n.add_child(tw)
	for k in 8:
		var a := k * TAU / 8
		box(trim_n, Vector3(0.03, 0.01, 0.012), Vector3(0, cos(a), sin(a)) * 0.09, mat(0x3a3b3d))
	ctl(trim_n, Vector3(0.03, 0.1, 0.1), "Elevator trim: click nose down, right-click nose up ( , and . )", "TRIM", tw)
	box(self, Vector3(0.06, 0.05, 0.3), Vector3(0, 0.75, -0.82), mat(0x2b2a28))
	trim_ind = node(self, Vector3(0.035, 0.84, -0.82))
	box(trim_ind, Vector3(0.004, 0.012, 0.004), Vector3.ZERO, glow(0xf0f0e8))
	var tl := label(self, "TRIM\nUP\n\nDN", Vector3(0.06, 0.85, -0.8), 0.009)
	tl.rotation.y = PI / 2
	# fuel selector on the floor
	sel_n = node(self, Vector3(0, 0.73, -0.45), Vector3(-PI / 2, 0, 0))
	disc(sel_n, 0.06, 0.006, Vector3(0, 0, -0.002), mat(0x8a1a1a, 0.6), 20)
	var hnd := box(sel_n, Vector3(0.016, 0.1, 0.02), Vector3(0, 0, 0.012), mat(0x1c1b1a))
	ctl(sel_n, Vector3(0.05, 0.06, 0.03), "Fuel selector: BOTH, LEFT, RIGHT, OFF", "FUEL", hnd, Vector3(0, 0, 0.01))
	var sel_names := ["BOTH", "LEFT", "RIGHT", "OFF"]
	var sel_ang := [90.0, 180.0, 0.0, 270.0]
	var lab := node(self, Vector3(0, 0.735, -0.45), Vector3(-PI / 2, 0, 0))
	for i in 4:
		var a := deg_to_rad(sel_ang[i])
		label(lab, sel_names[i], Vector3(cos(a), sin(a), 0) * 0.085, 0.012)

# ---------- controls ----------
func press(act: String, dir: int) -> void:
	match act:
		"MASTER": master = not master
		"AVION": avionics = not avionics
		"BEACON": beacon = not beacon
		"LAND": land = not land
		"TAXI": taxi = not taxi
		"NAV": nav = not nav
		"STROBE": strobe = not strobe
		"CARB": carb_heat = not carb_heat
		"THROTTLE": plane.throttle = clampf(plane.throttle + 0.1 * dir, 0, 1)
		"MIXTURE": mixture = clampf(mixture + 0.25 * dir, 0, 1)
		"KEY":
			mags = clampi(mags + dir, 0, 4)
			if mags == 4: _starter_t = 1.6
		"FUEL": fuel_sel = (fuel_sel + (1 if dir > 0 else 3)) % 4
		"FLAPS":
			plane.flaps = clampi(plane.flaps + dir, 0, 3)
			plane.toast.emit("Flaps %d°" % (plane.flaps * 10))
		"TRIM": plane.trim = clampf(plane.trim - 0.012 * dir, -0.05, 0.2)
		"PARK":
			plane.park_brake = not plane.park_brake
			plane.toast.emit("Parking brake " + ("set" if plane.park_brake else "released"))
		"COM": com = clampf(snappedf(com + 0.025 * dir, 0.005), 118.0, 136.975)
		"SWAP": com = 122.800 if absf(com - 119.1) < 0.01 else 119.100
		"IDENT":
			if master and avionics: plane.toast.emit("Squawking ident")
		"EXIT": plane.exit_requested.emit()
	plane.synth.play("click")

func release() -> void:
	pass

func quick() -> void:
	if running or crank_t > 0:
		mixture = 0.0
		plane.throttle = 0.0
		plane.toast.emit("Shutting down: mixture to idle cut-off")
		return
	master = true; avionics = true; beacon = true; nav = true; strobe = true
	mixture = 1.0; fuel_sel = 0; plane.throttle = maxf(plane.throttle, 0.12)
	mags = 4
	_starter_t = 1.6
	_quick = true
	plane.toast.emit("Master on, mixture rich, fuel both, throttle cracked... clear prop!")

func instant_run() -> void:
	master = true; avionics = true; beacon = true; nav = true; strobe = true
	mixture = 1.0; fuel_sel = 0; mags = 3; running = true; rpm = 2000.0; oil_t = 160.0

# ---------- per frame ----------
func update(dt: float) -> void:
	var fuel_ok := fuel_sel != 3 and ((fuel_sel == 0 and fuel_l + fuel_r > 0) or (fuel_sel == 1 and fuel_l > 0) or (fuel_sel == 2 and fuel_r > 0))
	if not fuel_ok and running: _dry_t += dt
	else: _dry_t = 0.0
	# the key springs back from START to BOTH
	if mags == 4:
		_starter_t -= dt
		if master:
			crank_t += dt
			rpm = move_toward(rpm, 260.0, dt * 600.0)
			if crank_t > 1.1 and mixture > 0.4 and fuel_ok and not running:
				running = true
				plane.toast.emit("Engine running. Release the parking brake (P), throttle up to taxi" if _quick else "Engine running")
				_quick = false
		if _starter_t <= 0 or running:
			mags = 3
			crank_t = 0.0
	else:
		crank_t = 0.0
	var v := plane.vel.length()
	if running:
		if mags == 0 or mixture < 0.15 or _dry_t > 6.0:
			running = false
			plane.toast.emit("Engine stopped" if _dry_t <= 6.0 else "Fuel starvation! Engine stopped")
		var drop := 75.0 if mags == 1 or mags == 2 else 0.0
		var want := (650.0 + 2050.0 * plane.throttle + v * 6.0) * (0.75 + 0.25 * mixture) - drop - (100.0 if carb_heat else 0.0)
		rpm = move_toward(rpm, clampf(want, 0, 2750), dt * 1400.0)
		oil_t = move_toward(oil_t, 150.0 + 40.0 * plane.throttle, dt * 1.5)
		var burn := (2.0 + 7.5 * plane.throttle) / 3600.0 * dt
		if fuel_sel == 1: fuel_l = maxf(0, fuel_l - burn)
		elif fuel_sel == 2: fuel_r = maxf(0, fuel_r - burn)
		else:
			fuel_l = maxf(0, fuel_l - burn / 2); fuel_r = maxf(0, fuel_r - burn / 2)
		_hobbs += dt / 3600.0
	elif mags != 4:
		rpm = move_toward(rpm, v * 12.0 if v > 15 else 0.0, dt * 500.0)
		oil_t = move_toward(oil_t, 9.0, dt * 0.2)
	# instruments
	var b := plane.global_basis
	var vel := plane.vel
	var kt := v * 1.944
	var alt_ft := maxf(0.0, plane.global_position.y) * 3.281
	set_needle(g.asi, clampf(kt / 200.0, 0, 1))
	set_needle(g.alt, fmod(alt_ft, 1000.0) / 1000.0, 0)
	set_needle(g.alt, fmod(alt_ft, 10000.0) / 10000.0, 1)
	set_needle(g.vsi, clampf((vel.y * 196.85 / 2000.0 + 1.0) / 2.0, 0, 1))
	set_needle(g.tach, clampf(rpm / 3500.0, 0, 1))
	var pw := master
	set_needle(g.fuel_l, clampf(fuel_l / 26.0, 0, 1) if pw else 0.0)
	set_needle(g.fuel_r, clampf(fuel_r / 26.0, 0, 1) if pw else 0.0)
	set_needle(g.oil_t, clampf(oil_t / 250.0, 0, 1))
	set_needle(g.oil_p, (0.55 + 0.15 * plane.throttle) if running else 0.0)
	set_needle(g.vac, 0.55 if running else 0.0)
	set_needle(g.amp, (0.6 if running else 0.35) if pw else 0.5)
	var nose := asin(clampf(b.z.y, -1, 1))
	var bank := asin(clampf(b.x.y, -1, 1))
	att_mat.set_shader_parameter("pitch", -nose)
	att_mat.set_shader_parameter("roll", bank)
	att_mat.set_shader_parameter("power", 1.0 if running or plane.vel.length() > 20 else 0.2)
	tc_needle.rotation.z = clampf(-plane.yaw_rate * 2.5, -0.6, 0.6) if pw else 0.0
	tc_ball.position.x = clampf(plane.side_acc * 0.012, -0.018, 0.018)
	var yaw := plane.heading_yaw()
	var hdg := fposmod(rad_to_deg(atan2(sin(yaw), -cos(yaw))), 360.0)
	card.rotation.z = deg_to_rad(hdg)
	var cards := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	compass_lbl.text = "%s %03d" % [cards[roundi(hdg / 45.0) % 8], int(hdg)]
	clock_lbl.text = Time.get_time_string_from_system().substr(0, 5) if pw else ""
	hobbs_lbl.text = "HOBBS %07.1f" % _hobbs
	radio_lbl.text = ("COM1 %.3f\nNAV1 113.70\nXPDR 7000 ALT" % com) if (pw and avionics) else ""
	# moving controls
	for k in sw:
		var on: bool = {"MASTER": master, "AVION": avionics, "BEACON": beacon, "LAND": land, "TAXI": taxi, "NAV": nav, "STROBE": strobe}[k]
		sw[k].rotation.x = -0.5 if on else 0.5
	key_n.rotation.z = deg_to_rad(60.0 - mags * 30.0)
	throttle_n.position.z = (1.0 - plane.throttle) * 0.07
	mixture_n.position.z = (1.0 - mixture) * 0.07
	carb_n.position.z = 0.05 if carb_heat else 0.0
	flap_n.rotation.x = 0.4 if plane.flaps > 0 else 0.0
	flap_ind.position.y = -0.09 - plane.flap_pos * 3.0 * 0.022
	trim_n.rotation.x = plane.trim * 20.0
	trim_ind.position.y = 0.84 + (plane.trim - 0.07) * 0.25
	sel_n.rotation.z = deg_to_rad([0.0, 90.0, -90.0, 180.0][fuel_sel])
	for y in yokes:
		y[0].position.z = -1.05 - plane.elev * 0.07
		y[1].rotation.z = -plane.ail * 0.6
	pedals[0].position.z = -1.3 - plane.rud * 0.04
	pedals[1].position.z = -1.3 + plane.rud * 0.04
	pedals[2].position.z = -1.3 - plane.rud * 0.04
	pedals[3].position.z = -1.3 + plane.rud * 0.04
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.5))
	elif not hover.is_empty():
		set_hover({})

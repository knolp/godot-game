class_name JumboCockpit
extends CockpitKit
## The flight deck of SE-LNA: two seats, six screens (primary flight and navigation displays for both
## pilots, engine indications in the middle), the mode control panel along the glareshield, the
## overhead panel full of switches, and the pedestal with four thrust levers, the reversers, the
## speedbrake and flap levers, the fuel control switches, the parking brake, the autobrake knob and
## the radios. Captain on the left.
##
## Start-up by hand: BATTERY on; APU to START (it runs after a few seconds); then for each engine its
## START switch on and its FUEL CONTROL to RUN: the engine lights and spools up. I does all of it.
## Most of the overhead (pumps, packs, hydraulics, anti-ice, IRS) can be set, and is shown, but the
## aircraft doesn't mind.

const ATT_SHADER := preload("res://shaders/attitude.gdshader")
const EYE := Vector3(-0.55, 0.28, 0.0)       # cabin space: +X right, -Z forward

var plane: Jumbo
var cam: Camera3D
var active_view := false

var battery := false
var apu := 0                     # 0 off, 1 starting, 2 running
var apu_t := 0.0
var start: Array[bool] = [false, false, false, false]
var fuel_ctl: Array[bool] = [false, false, false, false]
var start_t: Array[float] = [0.0, 0.0, 0.0, 0.0]
var sw := {"NAV": false, "BEACON": false, "STROBE": false, "LAND": false, "TAXI": false, "LOGO": false, "WING": false,
	"TURNOFF": false, "SEATBELT": false, "NOSMOKE": true, "PACK1": false, "PACK2": false, "PACK3": false,
	"WAI": false, "EAI": false, "HYD1": false, "HYD2": false, "HYD3": false, "HYD4": false,
	"FP1": false, "FP2": false, "FP3": false, "FP4": false, "GEN1": false, "GEN2": false, "GEN3": false, "GEN4": false,
	"IRS_L": false, "IRS_C": false, "IRS_R": false, "WIPER": false, "DOME": true}
var com := 118.700
var xpdr := 7000
var _quick := false

var nodes := {}          # switch pivots by name
var lamps := {}          # MCP button lamps by act
var labels := {}         # screen texts
var att_mat: ShaderMaterial
var n1g: Array = []
var egtg: Array = []
var thr_n: Array = []
var fuel_n: Array = []
var spdbrk_n: Node3D
var flap_n: Node3D
var gear_n: Node3D
var park_n: Node3D
var ab_n: Node3D
var apu_n: Node3D
var yokes: Array = []
var _tex_cache := {}

func setup(p: Jumbo) -> void:
	plane = p
	_cabin()
	_main_panel()
	_mcp()
	_overhead()
	_pedestal()

func shutdown() -> void:
	battery = false; apu = 0; apu_t = 0.0
	for k in 4:
		start[k] = false; fuel_ctl[k] = false; start_t[k] = 0.0
		plane.running[k] = false; plane.n1[k] = 0.0
	for k in sw: sw[k] = false
	sw.NOSMOKE = true; sw.DOME = true

## Gauge faces are expensive to draw; the same face is drawn once.
func dial_tex(start_a: float, sweep: float, ticks: int, major: int, arcs: Array) -> ImageTexture:
	var key := "%f/%f/%d/%d/%s" % [start_a, sweep, ticks, major, str(arcs)]
	if not _tex_cache.has(key): _tex_cache[key] = super(start_a, sweep, ticks, major, arcs)
	return _tex_cache[key]

# ---------- the room ----------
func _cabin() -> void:
	var wall := mat(0x9a9c98, 0.9)
	var dark := mat(0x2a2c2f, 0.8)
	var floor_m := mat(0x3a3c40, 1.0)
	var seat := mat(0x3b3f46, 0.95)
	box(self, Vector3(3.4, 0.04, 3.2), Vector3(0, -0.92, 0.2), floor_m)
	box(self, Vector3(3.2, 0.04, 2.6), Vector3(0, 1.12, 0.5), mat(0xb8bab6, 0.95))            # ceiling
	box(self, Vector3(3.0, 0.75, 0.3), Vector3(0, -0.55, -1.15), dark)                      # under the panel
	for sx in [-1.0, 1.0]:
		box(self, Vector3(0.05, 2.0, 2.6), Vector3(sx * 1.7, 0.1, 0.5), wall)
		box(self, Vector3(0.5, 0.1, 0.5), Vector3(sx * 1.4, -0.1, -0.2), dark)              # side consoles
		# window frames: the forward panes and the side windows
		tube(self, Vector3(sx * 0.05, 0.05, -1.05), Vector3(sx * 0.05, 0.75, -0.75), 0.06, dark)
		tube(self, Vector3(sx * 1.0, 0.05, -1.0), Vector3(sx * 0.95, 0.75, -0.7), 0.08, dark)
		tube(self, Vector3(sx * 1.6, 0.05, -0.75), Vector3(sx * 1.55, 0.8, -0.45), 0.09, dark)
		box(self, Vector3(1.6, 0.06, 0.08), Vector3(sx * 0.85, 0.78, -0.72), dark)
		# the seats
		var sxp: float = sx * 0.55
		box(self, Vector3(0.55, 0.14, 0.55), Vector3(sxp, -0.45, 0.25), seat)
		box(self, Vector3(0.55, 0.85, 0.12), Vector3(sxp, 0.0, 0.55), seat, Vector3(-0.12, 0, 0))
		box(self, Vector3(0.3, 0.2, 0.1), Vector3(sxp, 0.55, 0.62), seat)
		for ax in [-0.3, 0.3]:
			box(self, Vector3(0.06, 0.06, 0.4), Vector3(sxp + ax, -0.25, 0.25), seat)
		# yokes: a column and a wheel
		var col_n := node(self, Vector3(sxp, -0.92, -0.5))
		box(col_n, Vector3(0.05, 0.4, 0.05), Vector3(0, 0.18, 0), dark)
		var wheel := node(col_n, Vector3(0, 0.38, 0.06))
		box(wheel, Vector3(0.3, 0.03, 0.03), Vector3(0, 0, 0), dark)
		for hx in [-0.14, 0.14]: box(wheel, Vector3(0.03, 0.11, 0.03), Vector3(hx, 0.05, 0), dark)
		label(wheel, "SMÅLANDSFLYG", Vector3(0, -0.03, 0.02), 0.012, Color(0.8, 0.8, 0.75))
		yokes.append([col_n, wheel])
	var hd := box(self, Vector3(0.12, 0.12, 0.05), Vector3(-1.62, 0.0, 0.6), mat(0x9aa1a8, 0.3, 0.8))
	ctl(hd, Vector3(0.06, 0.06, 0.05), "Flight deck door: get out once stopped (F)", "EXIT", hd)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.7, 0.78, 0.06)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.roughness = 0.05
	var ws := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 0.8)
	ws.mesh = q
	ws.material_override = glass
	ws.position = Vector3(0, 0.42, -0.92)
	ws.rotation.x = 0.7
	add_child(ws)

func _screen(parent: Node3D, pos: Vector3, w: float, h: float) -> void:
	box(parent, Vector3(w + 0.03, h + 0.03, 0.02), pos + Vector3(0, 0, -0.008), mat(0x1c1d20, 0.6))
	box(parent, Vector3(w, h, 0.004), pos + Vector3(0, 0, 0.003), glow(0x05070a))

func _text(parent: Node3D, key: String, pos: Vector3, h: float, colr := Color(0.92, 0.95, 0.92)) -> Label3D:
	var l := label(parent, "", pos + Vector3(0, 0, 0.006), h, colr, 48)
	l.font_size = 48
	l.pixel_size = h / 48.0
	labels[key] = l
	return l

# ---------- the main panel: six screens and the gear lever ----------
func _main_panel() -> void:
	var p := node(self, Vector3(0, -0.22, -1.0), Vector3(-0.12, 0, 0))
	box(p, Vector3(3.0, 0.5, 0.04), Vector3(0, 0, -0.03), mat(0x3a3d42, 0.7))
	# captain's PFD: the attitude ball, speed and altitude in boxes, the heading, the modes
	for side in [-1.0, 1.0]:
		var px: float = side * 0.95
		_screen(p, Vector3(px, 0.0, 0), 0.32, 0.32)
		if side < 0:
			var att := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.2, 0.2)
			att.mesh = qm
			att_mat = ShaderMaterial.new()
			att_mat.shader = ATT_SHADER
			att.material_override = att_mat
			att.position = Vector3(px, -0.01, 0.007)
			p.add_child(att)
			var wing := glow(0xf0c020)
			box(p, Vector3(0.045, 0.006, 0.002), Vector3(px - 0.04, -0.01, 0.012), wing)
			box(p, Vector3(0.045, 0.006, 0.002), Vector3(px + 0.04, -0.01, 0.012), wing)
			_text(p, "fma", Vector3(px, 0.135, 0), 0.02, Color(0.35, 1.0, 0.45))
			_text(p, "spd", Vector3(px - 0.125, -0.01, 0), 0.026)
			_text(p, "alt", Vector3(px + 0.125, -0.01, 0), 0.026)
			_text(p, "selspd", Vector3(px - 0.125, 0.09, 0), 0.016, Color(1.0, 0.4, 0.9))
			_text(p, "selalt", Vector3(px + 0.125, 0.09, 0), 0.016, Color(1.0, 0.4, 0.9))
			_text(p, "vs", Vector3(px + 0.125, -0.09, 0), 0.016)
			_text(p, "hdgline", Vector3(px, -0.135, 0), 0.02)
		else:
			_text(p, "fo", Vector3(px, 0.0, 0), 0.02, Color(0.35, 1.0, 0.45))
		# the navigation displays, inboard of each PFD
		var nx: float = side * 0.6
		_screen(p, Vector3(nx, 0.0, 0), 0.32, 0.32)
		_text(p, "nd_hdg" if side < 0 else "nd2", Vector3(nx, 0.11, 0), 0.03, Color(0.95, 0.95, 0.95))
		_text(p, "nd_info" if side < 0 else "nd2b", Vector3(nx, -0.04, 0), 0.017, Color(0.3, 0.95, 1.0))
	# the engines in the middle: four N1 dials and EGT, the gear, flaps, spoilers, fuel below
	_screen(p, Vector3(0, 0.0, 0), 0.4, 0.34)
	for k in 4:
		var gx := -0.15 + k * 0.1
		n1g.append(gauge(p, Vector3(gx, 0.09, 0.008), 0.04, 210, 240, 20, 5, [[0.92, 1.0, Color(0.85, 0.2, 0.15)]], [], "N1"))
		_text(p, "n1_%d" % k, Vector3(gx, 0.04, 0.008), 0.014)
		egtg.append(gauge(p, Vector3(gx, -0.02, 0.008), 0.03, 210, 240, 10, 5, [[0.85, 1.0, Color(0.85, 0.2, 0.15)]], [], "EGT"))
	_text(p, "eicas", Vector3(0, -0.11, 0.008), 0.014, Color(0.3, 0.95, 1.0))
	# the gear lever, right of the engines
	gear_n = node(p, Vector3(0.28, 0.05, 0.0))
	box(gear_n, Vector3(0.05, 0.1, 0.02), Vector3(0, 0, -0.01), mat(0x202226))
	var gl := box(gear_n, Vector3(0.018, 0.018, 0.08), Vector3(0, 0.02, 0.04), mat(0xd8dde2, 0.2, 1.0))
	disc(gear_n, 0.022, 0.02, Vector3(0, 0.02, 0.085), mat(0xeeeeee, 0.3), 12)
	ctl(gear_n, Vector3(0.03, 0.05, 0.06), "Landing gear lever (G)", "GEAR", gl, Vector3(0, 0.02, 0.04))
	label(p, "GEAR", Vector3(0.28, -0.03, 0.002), 0.012)
	_text(p, "gearlights", Vector3(0.36, 0.05, 0.002), 0.014, Color(0.3, 1.0, 0.4))
	# the autobrake knob and the clock
	ab_n = knob(p, Vector3(0.28, -0.09, 0.0), 0.022, "Autobrake: OFF 1 2 3 MAX RTO (O)", "AUTOBRAKE")
	label(p, "AUTO BRAKE", Vector3(0.28, -0.125, 0.002), 0.009)
	_text(p, "ab", Vector3(0.36, -0.09, 0.002), 0.013, Color(0.3, 0.95, 1.0))
	_text(p, "clock", Vector3(-0.28, -0.1, 0.002), 0.016)

# ---------- the mode control panel ----------
func _mcp() -> void:
	var p := node(self, Vector3(0, 0.07, -0.88), Vector3(-0.35, 0, 0))
	box(p, Vector3(1.7, 0.14, 0.04), Vector3(0, 0, -0.025), mat(0x30343a, 0.7))
	label(p, "MODE CONTROL PANEL", Vector3(0, 0.058, 0.0), 0.009, Color(0.75, 0.78, 0.8))
	# windows with their knobs: speed, heading, vertical speed, altitude
	var groups := [["IAS", "SPD", -0.62], ["HDG", "HDG", -0.18], ["V/S", "VS", 0.22], ["ALT", "ALT", 0.6]]
	for gp in groups:
		var x: float = gp[2]
		box(p, Vector3(0.12, 0.04, 0.006), Vector3(x, 0.022, 0.0), glow(0x05070a))
		_text(p, "mcp_" + gp[1], Vector3(x, 0.022, 0.0), 0.026, Color(1.0, 0.72, 0.25))
		label(p, gp[0], Vector3(x, 0.048, 0.0), 0.01, Color(0.85, 0.88, 0.9))
		knob(p, Vector3(x, -0.03, 0.0), 0.022, "%s: left click up, right click down" % gp[0], gp[1])
	# the mode buttons, each with its light
	var btn := [["A/T ARM", "AT", -0.78, 0.0], ["SPD", "SPD_SYNC", -0.48, 0.0], ["HDG SEL", "HDG_SEL", -0.32, -0.03], ["HDG HOLD", "HDG_SYNC", -0.05, -0.03],
		["V/S", "VS_MODE", 0.36, -0.03], ["ALT HOLD", "ALT_SYNC", 0.46, -0.03], ["A/P CMD", "AP", 0.78, 0.0], ["STAB", "STAB", 0.78, -0.045],
		["A/P DISC", "AP_OFF", -0.78, -0.045]]
	for b in btn:
		var bx: float = b[2]
		var by: float = b[3] + 0.005
		button(p, Vector3(bx, by, 0.0), 0.07, 0.03, b[0], b[0] + " (" + _key_for(b[1]) + ")", b[1])
		var lm := box(p, Vector3(0.05, 0.005, 0.004), Vector3(bx, by + 0.019, 0.008), glow(0x40ff60))
		lm.visible = false
		lamps[b[1]] = lm

func _key_for(act: String) -> String:
	return {"AT": "T", "AP": "Z", "HDG_SYNC": "H", "ALT_SYNC": "J", "STAB": "Y", "HDG_SEL": "-/=", "SPD_SYNC": "Home/End", "VS_MODE": "PgUp/PgDn", "AP_OFF": "stick"}.get(act, "click")

# ---------- the overhead panel ----------
func _overhead() -> void:
	var p := node(self, Vector3(0, 0.95, -0.15), Vector3(1.15, 0, 0))
	box(p, Vector3(1.3, 0.9, 0.04), Vector3(0, 0, -0.025), mat(0x5b6066, 0.8))
	var rows := [
		["ELECTRICAL", [["BATTERY", "BATTERY"], ["GEN 1", "GEN1"], ["GEN 2", "GEN2"], ["GEN 3", "GEN3"], ["GEN 4", "GEN4"]]],
		["ENGINE START", [["START 1", "START0"], ["START 2", "START1"], ["START 3", "START2"], ["START 4", "START3"]]],
		["FUEL PUMPS", [["PUMP 1", "FP1"], ["PUMP 2", "FP2"], ["PUMP 3", "FP3"], ["PUMP 4", "FP4"]]],
		["HYDRAULICS", [["HYD 1", "HYD1"], ["HYD 2", "HYD2"], ["HYD 3", "HYD3"], ["HYD 4", "HYD4"]]],
		["AIR · ANTI-ICE", [["PACK 1", "PACK1"], ["PACK 2", "PACK2"], ["PACK 3", "PACK3"], ["WING AI", "WAI"], ["ENG AI", "EAI"]]],
		["IRS", [["IRS L", "IRS_L"], ["IRS C", "IRS_C"], ["IRS R", "IRS_R"], ["WIPERS", "WIPER"], ["DOME", "DOME"]]],
		["LIGHTS", [["LAND", "LAND"], ["TAXI", "TAXI"], ["TURNOFF", "TURNOFF"], ["NAV", "NAV"], ["BEACON", "BEACON"], ["STROBE", "STROBE"], ["LOGO", "LOGO"], ["WING", "WING"]]],
		["CABIN SIGNS", [["SEAT BELTS", "SEATBELT"], ["NO SMOKING", "NOSMOKE"]]],
	]
	var y := 0.38
	for r in rows:
		label(p, r[0], Vector3(-0.6, y + 0.012, 0.0), 0.012, Color(0.9, 0.92, 0.95)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var items: Array = r[1]
		for i in items.size():
			var x := -0.38 + i * 0.12
			var act: String = items[i][1]
			nodes[act] = toggle(p, Vector3(x, y, 0), items[i][0], items[i][0] + " switch", act)
		y -= 0.1
	# the APU: OFF / ON / START
	apu_n = knob(p, Vector3(0.52, 0.28, 0), 0.03, "APU: right click off, left click on, again to start", "APU")
	label(p, "APU", Vector3(0.52, 0.33, 0), 0.012)
	_text(p, "apu", Vector3(0.52, 0.22, 0), 0.012, Color(0.3, 1.0, 0.4))

# ---------- the pedestal ----------
func _pedestal() -> void:
	var p := node(self, Vector3(0, -0.5, -0.45), Vector3(-1.2, 0, 0))
	box(p, Vector3(0.55, 0.75, 0.04), Vector3(0, 0, -0.025), mat(0x30343a, 0.8))
	# the four thrust levers and their reversers
	for k in 4:
		var x := -0.12 + k * 0.08
		var tn := node(p, Vector3(x, -0.05, 0))
		var lever := box(tn, Vector3(0.025, 0.025, 0.12), Vector3(0, 0, 0.06), mat(0x1a1a1c, 0.4))
		box(tn, Vector3(0.06, 0.03, 0.03), Vector3(0, 0, 0.12), mat(0x1a1a1c, 0.4))
		ctl(tn, Vector3(0.035, 0.03, 0.08), "Thrust lever %d: left click up, right click down (Space/Shift all four)" % (k + 1), "THR%d" % k, lever, Vector3(0, 0, 0.06))
		thr_n.append(tn)
	button(p, Vector3(0.0, -0.21, 0.0), 0.2, 0.035, "REVERSE", "Thrust reversers, on the ground (R)", "REV")
	label(p, "THRUST", Vector3(0, 0.19, 0.0), 0.012)
	# speedbrake on the left, flaps on the right
	spdbrk_n = node(p, Vector3(-0.22, 0.0, 0))
	var sbl := box(spdbrk_n, Vector3(0.022, 0.022, 0.1), Vector3(0, 0, 0.05), mat(0x9aa1a8, 0.3, 0.8))
	ctl(spdbrk_n, Vector3(0.03, 0.03, 0.07), "Speedbrake: DOWN · ARM · UP (K)", "SPDBRK", sbl, Vector3(0, 0, 0.05))
	label(p, "SPEED BRAKE", Vector3(-0.22, 0.17, 0.0), 0.009)
	flap_n = node(p, Vector3(0.22, 0.0, 0))
	var fll := box(flap_n, Vector3(0.022, 0.022, 0.1), Vector3(0, 0, 0.05), mat(0xd8dde2, 0.3, 0.8))
	ctl(flap_n, Vector3(0.03, 0.03, 0.07), "Flaps 0-1-5-10-20-25-30 ([ ])", "FLAPS", fll, Vector3(0, 0, 0.05))
	label(p, "FLAPS", Vector3(0.22, 0.17, 0.0), 0.009)
	_text(p, "flaps", Vector3(0.22, -0.12, 0.0), 0.014, Color(0.3, 1.0, 0.4))
	# fuel control switches: RUN up, CUTOFF down
	for k in 4:
		var x := -0.12 + k * 0.08
		fuel_n.append(toggle(p, Vector3(x, -0.28, 0), "FUEL %d" % (k + 1), "Fuel control %d: RUN / CUTOFF" % (k + 1), "FUEL%d" % k))
	# the parking brake, the radios, the transponder
	park_n = toggle(p, Vector3(-0.22, -0.3, 0), "PARK BRK", "Parking brake (P)", "PARK")
	box(p, Vector3(0.45, 0.07, 0.01), Vector3(0, -0.36, 0.0), glow(0x05070a))
	_text(p, "radio", Vector3(0, -0.36, 0.0), 0.016, Color(1.0, 0.72, 0.25))
	knob(p, Vector3(-0.2, -0.36, 0), 0.016, "VHF 1 frequency", "COM")
	knob(p, Vector3(0.2, -0.36, 0), 0.016, "Transponder code", "XPDR")

# ---------- pressing things ----------
func press(act: String, dir: int) -> void:
	var P := plane
	match act:
		"BATTERY": battery = not battery
		"APU":
			if dir < 0: apu = 0
			elif not battery: P.toast.emit("No power: BATTERY first")
			elif apu == 0: apu = 1; apu_t = 0.0; P.toast.emit("APU starting")
		"GEAR":
			if P.on_ground and P.gear_down: P.toast.emit("Not on the ground!")
			else:
				P.gear_down = not P.gear_down
				P.toast.emit("Gear " + ("down" if P.gear_down else "up"))
		"FLAPS":
			P.flap_i = clampi(P.flap_i + (1 if dir > 0 else -1), 0, Jumbo.FLAPS.size() - 1)
			P.toast.emit("Flaps %d" % Jumbo.FLAPS[P.flap_i])
		"PARK":
			P.park_brake = not P.park_brake
			P.toast.emit("Parking brake " + ("set" if P.park_brake else "released"))
		"AUTOBRAKE":
			P.autobrake = (P.autobrake + (1 if dir > 0 else 5)) % 6
			P.toast.emit("Autobrake " + ["OFF", "1", "2", "3", "MAX", "RTO"][P.autobrake])
		"REV":
			if not P.on_ground: P.toast.emit("Reversers only on the ground")
			else:
				P.reverse = not P.reverse
				P.toast.emit("Reverse thrust " + ("deployed" if P.reverse else "stowed"))
		"SPDBRK":
			if P.on_ground:
				P.spoiler_arm = not P.spoiler_arm
				P.toast.emit("Spoilers " + ("armed" if P.spoiler_arm else "down"))
			else:
				if P.speedbrake > 0.0: P.speedbrake = 0.0; P.spoiler_arm = true
				elif P.spoiler_arm: P.spoiler_arm = false; P.speedbrake = 0.0
				else: P.speedbrake = 1.0
				P.toast.emit("Speedbrake " + ("up" if P.speedbrake > 0 else ("armed" if P.spoiler_arm else "down")))
		"AP":
			if not P.ap and P.on_ground: P.toast.emit("The autopilot engages in the air")
			elif not P.ap and not P.any_running(): P.toast.emit("No engines")
			else:
				P.ap = not P.ap
				if P.ap:
					if absf(P.sel_alt - P.altitude_ft()) < 150.0: P.vert_mode = "ALT HOLD"
					else: P.vert_mode = "V/S"
					P.toast.emit("Autopilot: %s %03d°, %s %d ft" % [P.lat_mode, int(P.sel_hdg), "climb to" if P.sel_alt > P.altitude_ft() else "descend to", int(P.sel_alt)])
				else: P.toast.emit("Autopilot off")
		"AP_OFF":
			P.ap = false; P.toast.emit("Autopilot off")
		"AT":
			P.at = not P.at
			if P.at and P.sel_spd < 140.0: P.sel_spd = maxf(160.0, roundf(P.ias_kt() / 5.0) * 5.0)
			P.toast.emit("Autothrottle " + ("on: %d kt" % int(P.sel_spd) if P.at else "off"))
		"STAB":
			P.stab = not P.stab
			P._alt_hold_on = false
			P.toast.emit("Stabiliser ON: let go of the stick and it levels the wings and holds your altitude" if P.stab else "Stabiliser OFF: direct control, it only trims itself for level flight")
		"HDG": P.sel_hdg = fposmod(P.sel_hdg + dir, 360.0); P.lat_mode = "HDG SEL"
		"HDG_SEL": P.lat_mode = "HDG SEL"
		"HDG_SYNC":
			P.sel_hdg = roundf(P.track()); P.lat_mode = "HDG SEL"
			P.toast.emit("Heading %03d°" % int(P.sel_hdg))
		"ALT":
			P.sel_alt = clampf(P.sel_alt + dir * 100.0, 0.0, 43000.0)
			if P.ap and absf(P.sel_alt - P.altitude_ft()) > 200.0: P.vert_mode = "V/S"
		"ALT_SYNC":
			P.sel_alt = roundf(P.altitude_ft() / 100.0) * 100.0; P.vert_mode = "ALT HOLD"
			P.toast.emit("Altitude %d ft" % int(P.sel_alt))
		"VS": P.sel_vs = clampf(P.sel_vs + dir * 100.0, 300.0, 6000.0)
		"VS_MODE": P.vert_mode = "V/S"
		"SPD": P.sel_spd = clampf(P.sel_spd + dir, 120.0, 365.0)
		"SPD_SYNC": P.sel_spd = roundf(P.ias_kt())
		"COM": com = clampf(snappedf(com + 0.025 * dir, 0.005), 118.0, 136.975)
		"XPDR": xpdr = (xpdr + dir * 100 + 7800) % 7800
		"EXIT": P.exit_requested.emit()
		_:
			if act.begins_with("THR"):
				var k := int(act.substr(3))
				P.thr[k] = clampf(P.thr[k] + 0.1 * dir, 0.0, 1.0)
				P.at = false
			elif act.begins_with("START"):
				var k := int(act.substr(5))
				start[k] = not start[k]
			elif act.begins_with("FUEL"):
				var k := int(act.substr(4))
				fuel_ctl[k] = not fuel_ctl[k]
				if not fuel_ctl[k] and P.running[k]:
					P.running[k] = false
					P.toast.emit("Engine %d shut down" % (k + 1))
			elif sw.has(act):
				sw[act] = not sw[act]
	plane.synth.play("click")

func release() -> void:
	pass

## I: everything for a start, in the right order, or a shutdown.
func quick() -> void:
	if plane.any_running():
		for k in 4: fuel_ctl[k] = false; plane.running[k] = false
		apu = 0
		plane.toast.emit("Fuel controls to CUTOFF: engines shutting down")
		return
	battery = true
	for k in ["NAV", "BEACON", "STROBE", "LOGO", "SEATBELT", "PACK1", "PACK2", "PACK3", "HYD1", "HYD2", "HYD3", "HYD4", "FP1", "FP2", "FP3", "FP4", "GEN1", "GEN2", "GEN3", "GEN4", "IRS_L", "IRS_C", "IRS_R"]:
		sw[k] = true
	apu = 2
	for k in 4:
		start[k] = true; fuel_ctl[k] = true; start_t[k] = k * 1.5
	_quick = true
	plane.toast.emit("Battery, APU, pumps... starting engines 4, 3, 2, 1")

func instant_run() -> void:
	quick()
	for k in 4:
		plane.running[k] = true; plane.n1[k] = 0.22; start[k] = false

# ---------- per frame ----------
func update(dt: float) -> void:
	var P := plane
	if apu == 1:
		apu_t += dt
		if apu_t > 4.0: apu = 2; P.toast.emit("APU running")
	if not battery: apu = 0
	for k in 4:
		if start[k] and fuel_ctl[k] and not P.running[k]:
			start_t[k] += dt
			if not battery or apu != 2: start_t[k] = 0.0
			elif start_t[k] > 7.0:
				P.running[k] = true
				start[k] = false
				start_t[k] = 0.0
				if _quick and P.running[0] and P.running[1] and P.running[2] and P.running[3]:
					_quick = false
					P.toast.emit("Four engines running. P releases the parking brake")
				else: P.toast.emit("Engine %d running" % (k + 1))
		if P.running[k] and not fuel_ctl[k]: P.running[k] = false
		# the starter turns it over before it lights
		if start[k] and not P.running[k] and battery and apu == 2: P.n1[k] = move_toward(P.n1[k], 0.1 * start_t[k] / 7.0 + 0.02, dt * 0.1)
	if not active_view and not visible: return
	_instruments(dt)
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.6))
	elif not hover.is_empty():
		set_hover({})

func _instruments(_dt: float) -> void:
	var P := plane
	var pw := battery
	var b := P.global_basis
	var ias := P.ias_kt()
	var alt := P.altitude_ft()
	var hd := P.hdg()
	att_mat.set_shader_parameter("pitch", -asin(clampf(b.z.y, -1, 1)) if pw else 0.0)
	att_mat.set_shader_parameter("roll", asin(clampf(b.x.y, -1, 1)) if pw else 0.0)
	att_mat.set_shader_parameter("power", 1.0 if pw else 0.1)
	var t := func(k: String, s: String): (labels[k] as Label3D).text = s if pw else ""
	t.call("spd", "%3d" % int(ias))
	t.call("alt", "%5d" % int(alt))
	t.call("selspd", "%d" % int(P.sel_spd))
	t.call("selalt", "%d" % int(P.sel_alt))
	t.call("vs", "%+d" % int(roundf(P.vs_fpm() / 50.0) * 50.0))
	t.call("hdgline", "HDG %03d   TRK %03d" % [int(hd), int(P.track())])
	var fma := "%s | %s | %s" % ["SPD" if P.at else "THR", P.lat_mode if P.ap else ("STAB" if P.stab else "DIRECT"), P.vert_mode if P.ap else "---"]
	t.call("fma", fma + ("\nCMD" if P.ap else ""))
	t.call("fo", fma)
	t.call("nd_hdg", "%03d°" % int(hd))
	t.call("nd2", "%03d°" % int(hd))
	var gs := Vector2(P.vel.x, P.vel.z).length() * 1.944
	var where := "OUT AT SEA" if Planet.far else "SMÅLAND"
	t.call("nd_info", "SEL HDG %03d\nGS %d  TAS %d\n%s" % [int(P.sel_hdg), int(gs), int(P.vel.length() * 1.944), where])
	t.call("nd2b", "GS %d\nALT %d" % [int(gs), int(alt)])
	for k in 4:
		set_needle(n1g[k], clampf(P.n1[k] / 1.1, 0, 1) if pw else 0.0)
		set_needle(egtg[k], clampf(P.n1[k] * 0.85, 0, 1) if pw else 0.0)
		t.call("n1_%d" % k, "%.1f" % (P.n1[k] * 100.0))
	var gear := "DOWN" if P.gear_pos > 0.99 else ("UP" if P.gear_pos < 0.01 else "TRANSIT")
	t.call("eicas", "FLAPS %d   GEAR %s\nSPOILERS %s   FUEL %.1f t\n%s" % [Jumbo.FLAPS[P.flap_i], gear,
		"UP" if P.spoilers > 0.3 else ("ARMED" if P.spoiler_arm else "DOWN"), P.fuel / 1000.0, "REV" if P.reverse else ""])
	t.call("gearlights", "▮▮▮▮▮" if P.gear_pos > 0.99 else ("" if P.gear_pos < 0.01 else "· · · · ·"))
	t.call("ab", ["OFF", "1", "2", "3", "MAX", "RTO"][P.autobrake])
	t.call("flaps", "%d" % Jumbo.FLAPS[P.flap_i])
	t.call("clock", Time.get_time_string_from_system().substr(0, 5))
	t.call("apu", ["OFF", "START", "RUN"][apu])
	t.call("radio", "VHF1 %.3f   XPDR %04d" % [com, xpdr])
	(labels.mcp_SPD as Label3D).text = "%d" % int(P.sel_spd) if pw else ""
	(labels.mcp_HDG as Label3D).text = "%03d" % int(P.sel_hdg) if pw else ""
	(labels.mcp_VS as Label3D).text = "%d" % int(P.sel_vs) if pw else ""
	(labels.mcp_ALT as Label3D).text = "%d" % int(P.sel_alt) if pw else ""
	# the lamps on the mode buttons
	lamps.AT.visible = pw and P.at
	lamps.AP.visible = pw and P.ap
	lamps.STAB.visible = pw and P.stab
	lamps.HDG_SEL.visible = pw and P.ap and P.lat_mode == "HDG SEL"
	lamps.ALT_SYNC.visible = pw and P.ap and P.vert_mode == "ALT HOLD"
	lamps.VS_MODE.visible = pw and P.ap and P.vert_mode == "V/S"
	lamps.SPD_SYNC.visible = pw and P.at
	lamps.HDG_SYNC.visible = false
	lamps.AP_OFF.visible = false
	# the switches and levers where they are
	for k in nodes:
		var on := false
		if k == "BATTERY": on = battery
		elif k.begins_with("START"): on = start[int(k.substr(5))]
		elif sw.has(k): on = sw[k]
		(nodes[k] as Node3D).rotation.x = -0.5 if on else 0.5
	for k in 4:
		(thr_n[k] as Node3D).position.y = -0.12 + P.thr[k] * 0.22
		(thr_n[k] as Node3D).rotation.x = 0.5 if P.reverse else 0.0
		(fuel_n[k] as Node3D).rotation.x = -0.5 if fuel_ctl[k] else 0.5
	park_n.rotation.x = -0.5 if P.park_brake else 0.5
	spdbrk_n.position.y = 0.0 + (0.1 if P.speedbrake > 0 else (0.03 if P.spoiler_arm else 0.0))
	flap_n.position.y = 0.1 - P.flap_i * 0.035
	gear_n.rotation.x = -0.6 if P.gear_down else 0.6
	ab_n.rotation.z = -P.autobrake * 0.5
	apu_n.rotation.z = -apu * 0.8
	for y in yokes:
		y[0].rotation.x = P.elev * 0.15
		y[1].rotation.z = -P.ail * 0.6

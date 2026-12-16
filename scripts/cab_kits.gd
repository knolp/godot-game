class_name CabKits
extends RefCounted
## The Super Jeep's and Reykjavík's bus's own cabins, laid over the shared working controls of the
## car interior (car_interior.gd: the key, the gears, the wheel and stalks, the lights, wipers,
## radio, climate, windows all still work). Built the first time you get into one, then kept.
## Static parts are merged into one mesh each (MeshBatch); what moves or lights up is its own node.
##
## The Super Jeep: an upright windscreen between thick pillars, the big flat bonnet with its scoop
## and the black arch flares out at the corners, the snorkel up the right-hand pillar, high-backed
## seats, grab handles, a roof console with the CB and the switches: the diff locks and the tyre
## inflation (let them down to a few psi on snow and the tyres spread and float: more grip on loose
## ground, but not fast); the transfer lever by the gear selector (4L: half the speed, twice the
## pull, for the steep stuff and the rivers); a GPS on the dash with your heading and height above
## the sea, and an inclinometer, pitch and roll.
##
## The bus: you sit up on the driver's platform behind a windscreen that goes down nearly to the
## road, with the mirrors out on their arms; the whole saloon behind you, rows of seats, the yellow
## poles and the stop buttons, the wheelchair bay at the middle doors, the raised back over the
## engine; the fare box and the card reader; the doors (DYR 1, DYR 2) open and close with their
## buttons (and out on the bus too), and the bus won't roll with a door open; passengers press
## for the next stop (the STOPP lamp and its ding), and the next-stop sign moves on as you open up.
##
## Cabin space as for the car interior: +X the driver's right, +Y up, -Z forward.

var ci: CarInterior
var jeep: Node3D
var bus: Node3D
var passenger_seats: Array[Vector2] = []
var J := {}
var B := {}
var _ding_t := 50.0
const STOPS := ["Hlemmur", "Lækjartorg", "Harpa", "Háskóli Íslands", "BSÍ", "Landspítali", "Kringlan", "Laugardalshöll", "Grandi", "Ráðhúsið"]
const TINT := Color(0.62, 0.72, 0.78, 0.1)

func _init(c: CarInterior) -> void:
	ci = c

## Which cabin for this vehicle (none for the ordinary cars).
func show(c: Vehicle) -> void:
	if jeep: jeep.visible = false
	if bus: bus.visible = false
	if not (c.jeep or c.bus): return
	for b in ci.sedan_bits + ci.shell_bits: (b as Node3D).visible = false
	var s := ci.st
	if c.jeep:
		if jeep == null: _build_jeep()
		jeep.visible = true
		for k in [["psi", 28.0], ["air", 0], ["low", false], ["flock", false], ["rlock", false], ["cb", 19]]:
			if not s.has(k[0]): s[k[0]] = k[1]
		_jeep_layout()
	else:
		if bus == null: _build_bus()
		bus.visible = true
		for k in [["d1", 0.0], ["d2", 0.0], ["d1_t", false], ["d2_t", false], ["kneel", false], ["saloon", true], ["stop_req", false], ["stop_i", 0]]:
			if not s.has(k[0]): s[k[0]] = k[1]
		_bus_layout(c)

func press(act: String, dir: int) -> bool:
	var s := ci.st
	var c := ci.car
	if c == null: return false
	match act:
		"LOWRANGE":
			if absf(c.v) > 1.0:
				ci.toast.emit("Stop to shift the transfer case")
			else:
				s.low = not s.low
				ci.toast.emit("4L: low range. Half the speed, twice the pull" if s.low else "4H: high range")
		"AIRDOWN":
			s.air = -1
			ci.toast.emit("Letting the tyres down: they spread out on the snow and float")
		"AIRUP":
			s.air = 1
			ci.toast.emit("Compressor running: pumping the tyres back up for the road" if ci.running() else "The compressor needs the engine running")
		"FLOCK": s.flock = not s.flock
		"RLOCK": s.rlock = not s.rlock
		"CB": s.cb = (int(s.cb) + (1 if dir > 0 else 38)) % 40 + 1
		"DOOR1": s.d1_t = not s.d1_t
		"DOOR2": s.d2_t = not s.d2_t
		"KNEEL": s.kneel = not s.kneel
		"SALOON": s.saloon = not s.saloon
		_: return false
	ci.synth.play("click")
	return true

func update(dt: float, lit: bool) -> void:
	if ci.car == null: return
	if ci.car.jeep and jeep: _jeep_update(dt, lit)
	elif ci.car.bus and bus: _bus_update(dt, lit)

# ====================================================================== the Super Jeep
func _build_jeep() -> void:
	jeep = Node3D.new()
	jeep.name = "jeep_cab"
	ci.cab.add_child(jeep)
	var mb := MeshBatch.new()
	var gl := MeshBatch.new()
	var trim := Color(0.17, 0.175, 0.18)
	var liner := Color(0.5, 0.48, 0.45)
	var black := Color(0.05, 0.05, 0.055)
	var cloth := Color(0.2, 0.21, 0.23)
	var cloth2 := Color(0.33, 0.34, 0.36)
	var rubber := Color(0.07, 0.07, 0.075)
	# the upright windscreen between thick pillars, the header, the roof lining
	gl.pane(Vector2(1.78, 0.64), Vector3(0, 1.3, -0.93), TINT, Vector3(0.22, 0, 0))
	mb.box(Vector3(1.84, 0.08, 0.1), Vector3(0, 1.645, -0.86), trim)
	mb.box(Vector3(1.84, 0.03, 0.05), Vector3(0, 0.995, -0.99), black)
	mb.box(Vector3(1.86, 0.03, 3.0), Vector3(0, 1.665, 0.62), liner)
	for sx: float in [-1.0, 1.0]:
		mb.bar(Vector3(sx * 0.9, 0.96, -1.0), Vector3(sx * 0.88, 1.65, -0.855), 0.09, trim)
		for pz: float in [-0.05, 0.8, 2.08]:
			mb.box(Vector3(0.07, 0.64, 0.12), Vector3(sx * 0.9, 1.31, pz), trim)
		mb.box(Vector3(0.05, 0.64, 1.36), Vector3(sx * 0.91, 0.68, 1.45), trim)       # below the back side glass
		gl.pane(Vector2(1.16, 0.58), Vector3(sx * 0.93, 1.31, 1.44), TINT, Vector3(0, PI / 2, 0))
	mb.box(Vector3(1.8, 0.64, 0.05), Vector3(0, 0.68, 2.25), trim)                     # the tailgate
	gl.pane(Vector2(1.6, 0.52), Vector3(0, 1.31, 2.24), TINT)
	mb.box(Vector3(1.8, 0.04, 3.1), Vector3(0, 0.36, 0.7), rubber)                     # rubber mats
	# high-backed seats with bolsters, a bench behind, the cargo bay
	for sx: float in [-0.4, 0.4]:
		mb.box(Vector3(0.5, 0.14, 0.5), Vector3(sx, 0.47, 0.35), cloth)
		mb.box(Vector3(0.3, 0.02, 0.46), Vector3(sx, 0.55, 0.35), cloth2)
		for bx: float in [-0.22, 0.22]:
			mb.box(Vector3(0.08, 0.1, 0.48), Vector3(sx + bx, 0.58, 0.35), cloth)
		mb.box(Vector3(0.52, 0.76, 0.13), Vector3(sx, 0.96, 0.69), cloth, Vector3(0.16, 0, 0))
		mb.box(Vector3(0.3, 0.62, 0.02), Vector3(sx, 0.95, 0.615), cloth2, Vector3(0.16, 0, 0))
		for bx: float in [-0.23, 0.23]:
			mb.box(Vector3(0.07, 0.55, 0.12), Vector3(sx + bx, 0.92, 0.64), cloth, Vector3(0.16, 0, 0))
		mb.box(Vector3(0.28, 0.2, 0.1), Vector3(sx, 1.46, 0.8), cloth, Vector3(0.1, 0, 0))
		mb.box(Vector3(0.4, 0.1, 0.42), Vector3(sx, 0.36, 0.35), black)
	mb.box(Vector3(1.62, 0.16, 0.5), Vector3(0, 0.52, 1.38), cloth)
	mb.box(Vector3(1.62, 0.66, 0.13), Vector3(0, 0.95, 1.68), cloth, Vector3(0.14, 0, 0))
	for hx: float in [-0.55, 0.0, 0.55]:
		mb.box(Vector3(0.26, 0.17, 0.09), Vector3(hx, 1.37, 1.77), cloth)
	mb.box(Vector3(0.5, 0.34, 0.34), Vector3(-0.42, 0.55, 2.0), Color(0.15, 0.35, 0.65))   # cool box
	mb.box(Vector3(0.52, 0.05, 0.36), Vector3(-0.42, 0.74, 2.0), Color(0.9, 0.9, 0.88))
	mb.box(Vector3(0.62, 0.52, 0.03), Vector3(0.38, 0.65, 2.2), Color(0.95, 0.45, 0.1))     # recovery boards
	mb.box(Vector3(0.62, 0.52, 0.03), Vector3(0.38, 0.65, 2.165), Color(0.9, 0.4, 0.08))
	mb.cyl(0.11, 0.3, Vector3(0.62, 0.53, 1.95), Color(0.75, 0.12, 0.1))                    # rope bag
	# the bonnet ahead, painted like the jeep; the black flares at its corners, the scoop
	ci._box(jeep, Vector3(1.86, 0.08, 1.36), Vector3(0, 1.06, -1.73), ci.hood_mat, Vector3(-0.03, 0, 0))
	ci._box(jeep, Vector3(0.7, 0.06, 0.5), Vector3(0, 1.11, -1.5), ci.hood_mat)
	mb.box(Vector3(0.6, 0.025, 0.03), Vector3(0, 1.145, -1.25), black)
	for sx: float in [-1.0, 1.0]:
		ci._box(jeep, Vector3(0.14, 0.08, 1.3), Vector3(sx * 0.9, 1.04, -1.75), ci.hood_mat)
		mb.box(Vector3(0.17, 0.15, 1.25), Vector3(sx * 1.05, 0.95, -1.75), black)
		# mirrors out on their arms
		mb.bar(Vector3(sx * 0.95, 1.1, -0.86), Vector3(sx * 1.06, 1.14, -0.84), 0.04, black)
		mb.box(Vector3(0.11, 0.25, 0.12), Vector3(sx * 1.13, 1.17, -0.84), black)
		ci._box(jeep, Vector3(0.09, 0.21, 0.005), Vector3(sx * 1.13, 1.17, -0.777), ci.M.mirror)
		# grab handles up the pillars
		mb.rod(Vector3(sx * 0.82, 1.1, -0.93), Vector3(sx * 0.8, 1.48, -0.87), 0.016, black)
	# the snorkel up the right-hand pillar to its ram head over the roof line
	mb.rod(Vector3(1.0, 0.72, -1.1), Vector3(1.0, 1.75, -0.93), 0.06, black, 10)
	mb.box(Vector3(0.15, 0.15, 0.27), Vector3(1.0, 1.81, -0.87), black)
	# the passenger's grab handle on the dash
	mb.rod(Vector3(0.24, 1.06, -0.665), Vector3(0.62, 1.06, -0.665), 0.016, black)
	for hx: float in [0.24, 0.62]:
		mb.box(Vector3(0.03, 0.08, 0.03), Vector3(hx, 1.02, -0.665), black)
	# --- the roof console: CB, diff locks, tyre air
	mb.box(Vector3(0.56, 0.075, 0.22), Vector3(0, 1.625, -0.74), trim)
	var rc := ci._node(jeep, Vector3(0, 1.625, -0.629), Vector3(0.35, 0, 0))
	ci._box(rc, Vector3(0.54, 0.07, 0.004), Vector3(0, 0, 0.0), ci.M.panel)
	ci._box(rc, Vector3(0.12, 0.034, 0.004), Vector3(-0.19, 0.01, 0.003), ci._glow(0x141a10))
	J.cb = ci._label(rc, "", Vector3(-0.19, 0.01, 0.004), 0.02, Color(1.0, 0.62, 0.2))
	ci._button(rc, Vector3(-0.19, -0.022, 0.006), 0.06, 0.018, "CB CH", "CB radio: next channel (right-click back)", "CB")
	ci._button(rc, Vector3(-0.08, 0.008, 0.006), 0.045, 0.028, "F-LÁS", "Front diff lock", "FLOCK")
	ci._button(rc, Vector3(-0.03, 0.008, 0.006), 0.045, 0.028, "A-LÁS", "Rear diff lock", "RLOCK")
	J.led_f = ci._box(rc, Vector3(0.012, 0.005, 0.004), Vector3(-0.08, 0.028, 0.004), ci._glow(0x221a08))
	J.led_r = ci._box(rc, Vector3(0.012, 0.005, 0.004), Vector3(-0.03, 0.028, 0.004), ci._glow(0x221a08))
	ci._button(rc, Vector3(0.04, 0.008, 0.006), 0.05, 0.028, "LOFT -", "Tyres: let them down (for snow, sand, rivers)", "AIRDOWN")
	ci._button(rc, Vector3(0.095, 0.008, 0.006), 0.05, 0.028, "LOFT +", "Tyres: pump them up (compressor, engine running)", "AIRUP")
	J.led_c = ci._box(rc, Vector3(0.012, 0.005, 0.004), Vector3(0.095, 0.028, 0.004), ci._glow(0x221a08))
	J.psi = ci._label(rc, "", Vector3(0.07, -0.022, 0.004), 0.013, Color(1.0, 0.62, 0.2))
	J.low = ci._label(rc, "", Vector3(0.2, 0.0, 0.004), 0.026, Color(0.3, 1.0, 0.4))
	mb.box(Vector3(0.045, 0.08, 0.03), Vector3(-0.3, 1.56, -0.66), black)          # the CB's handset
	# the transfer lever, just behind the gear selector
	J.tlever = ci._node(jeep, Vector3(0.075, 0.59, -0.16))
	ci._box(J.tlever, Vector3(0.016, 0.15, 0.016), Vector3(0, 0.075, 0), ci.M.trim)
	var tk := ci._box(J.tlever, Vector3(0.035, 0.035, 0.035), Vector3(0, 0.16, 0), ci.M.pad)
	ci._label(tk, "4L", Vector3(0, 0.0, 0.019), 0.014)
	ci._ctl(J.tlever, Vector3(0.025, 0.09, 0.025), "Transfer case: 4H / 4L (stopped)", "LOWRANGE", tk, Vector3(0, 0.1, 0))
	# the GPS on the dash, leaning back at you
	mb.box(Vector3(0.03, 0.1, 0.03), Vector3(0.1, 1.04, -0.87), black)
	var gp := ci._node(jeep, Vector3(0.1, 1.13, -0.86), Vector3(-0.3, 0, 0))
	ci._box(gp, Vector3(0.21, 0.14, 0.025), Vector3(0, 0, -0.012), ci.M.pad)
	ci._box(gp, Vector3(0.19, 0.12, 0.002), Vector3(0, 0, 0.001), ci._glow(0x16301e))
	J.gps = ci._label(gp, "", Vector3(0, 0.0, 0.003), 0.017, Color(0.85, 1.0, 0.85))
	# the inclinometer: two windows, the jeep from the side (pitch) and from behind (roll)
	var inc := ci._node(jeep, Vector3(-0.17, 1.075, -0.86), Vector3(-0.3, 0, 0))
	ci._box(inc, Vector3(0.2, 0.1, 0.03), Vector3(0, 0, -0.015), ci.M.pad)
	for k in 2:
		var cx := -0.05 + k * 0.1
		ci._disc(inc, 0.042, 0.004, Vector3(cx, 0, 0.001), ci._glow(0x0c1420), 18)
		var nd := ci._node(inc, Vector3(cx, 0, 0.005))
		ci._box(nd, Vector3(0.06, 0.012, 0.002), Vector3.ZERO, ci._glow(0xf2f2ee))
		ci._box(nd, Vector3(0.022, 0.016, 0.002), Vector3(0, 0.012, 0), ci._glow(0xf2f2ee))
		J["inc%d" % k] = nd
	ci._label(inc, "HALLI  ·  HLIÐ", Vector3(0, -0.04, 0.003), 0.008, Color(0.6, 0.62, 0.65))
	mb.commit(jeep, null, "jeep_static")
	gl.commit(jeep, MeshBatch.glass_mat(), "jeep_glass")

func _jeep_layout() -> void:
	ci.mirror_node.position = Vector3(0, 1.5, -0.8)
	var up := Vector3(0, cos(0.22), sin(0.22))
	var xs := [-0.62, 0.05]
	for i in ci.wiper_pivots.size():
		var pv: Node3D = ci.wiper_pivots[i]
		pv.basis = Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up))
		pv.position = Vector3(xs[i], 1.0, -0.99)
	# the door glass taller, between the jeep's pillars
	var lay := [[-1.0, -0.445, 0.79, 1.2], [1.0, -0.445, 0.79, 1.2], [-1.0, 0.375, 0.85, 0.82], [1.0, 0.375, 0.85, 0.82]]
	for i in 4:
		var g: Array = ci.windows[i]
		var mi: MeshInstance3D = g[0]
		mi.position = Vector3(lay[i][0] * 0.915, 1.3, lay[i][1])
		mi.scale = Vector3(lay[i][2] / lay[i][3], 0.58 / 0.42, 1.0)
		g[1] = 1.3

func _jeep_update(dt: float, lit: bool) -> void:
	var s := ci.st
	var c := ci.car
	# the tyres: down to 6 psi in about 20 s, back up with the compressor in about 40
	if s.air < 0:
		s.psi = move_toward(s.psi, 6.0, dt * 1.1)
		if s.psi <= 6.0: s.air = 0
	elif s.air > 0 and ci.running():
		s.psi = move_toward(s.psi, 28.0, dt * 0.55)
		if s.psi >= 28.0: s.air = 0
	var soft := clampf((28.0 - s.psi) / 22.0, 0.0, 1.0)
	c.loose_k = 0.55 + 0.3 * soft + (0.05 if s.flock else 0.0) + (0.05 if s.rlock else 0.0)
	c.top = 16.0 if s.low else 42.0
	c.acc = 11.0 if s.low else 7.5
	if s.psi < 14.0: c.top = minf(c.top, 22.0)       # soft tyres: 80 km/h and no more
	J.tlever.rotation.x = -0.35 if s.low else 0.25
	(J.led_f.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.6, 0.1) if s.flock and lit else Color(0.13, 0.1, 0.05)
	(J.led_r.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.6, 0.1) if s.rlock and lit else Color(0.13, 0.1, 0.05)
	(J.led_c.material_override as StandardMaterial3D).albedo_color = Color(0.3, 1.0, 0.3) if s.air > 0 and ci.running() else Color(0.05, 0.13, 0.05)
	J.cb.text = ("CH %02d" % int(s.cb)) if lit else ""
	var p := roundi(s.psi)
	J.psi.text = ("%d psi  %d %d %d %d" % [p, p, p, p, p]) if lit else ""
	J.low.text = "4L" if s.low and lit else ""
	# the GPS: heading, height above the sea, speed
	if lit:
		var brg := fposmod(rad_to_deg(atan2(sin(c.yaw), -cos(c.yaw))), 360.0)
		const CARD := ["N", "NA", "A", "SA", "S", "SV", "V", "NV"]
		J.gps.text = "%s %03d°\n%d m y.s.\n%d km/klst" % [CARD[roundi(brg / 45.0) % 8], roundi(brg) % 360, roundi(c.y - City.WATER_Y), roundi(absf(c.v) * 3.6)]
	else:
		J.gps.text = ""
	J.inc0.rotation.z = -(c.pit + c.slope_p) * (1.0 if lit else 0.0)
	J.inc1.rotation.z = (c.roll + c.slope_r) * (1.0 if lit else 0.0)

# ====================================================================== Strætó
## Cabin space here (the cab is lifted onto the driver's step, cab_lift (0.2, 0.55, 4.9)):
## the saloon floor at y -0.1, the ceiling 1.96, windows 0.65..1.9; the walls at x -1.05 (driver's
## side) and 1.45; the windscreen at z -1.1, the back wall at 10.9. Doors on the right at
## z -0.7..0.5 and 4.0..5.2.
const BX0 := -1.05
const BX1 := 1.45
const BZ0 := -1.1
const BZ1 := 10.9
const FL := -0.1
const CEIL := 1.96
const WIN0 := 0.65
const WIN1 := 1.9
const DOOR1 := [-0.7, 0.5]
const DOOR2 := [4.0, 5.2]
const PILLARS := [0.15, 1.6, 3.05, 4.5, 5.95, 7.4, 8.85, 10.3]

func _in_door(z: float, pad := 0.0) -> bool:
	return (z > DOOR1[0] - pad and z < DOOR1[1] + pad) or (z > DOOR2[0] - pad and z < DOOR2[1] + pad)

func _build_bus() -> void:
	bus = Node3D.new()
	bus.name = "bus_cab"
	ci.cab.add_child(bus)
	var mb := MeshBatch.new()
	var gl := MeshBatch.new()
	var lights := MeshBatch.new()
	var wall := Color(0.78, 0.79, 0.77)
	var grey := Color(0.4, 0.41, 0.43)
	var dark := Color(0.12, 0.125, 0.13)
	var black := Color(0.05, 0.05, 0.055)
	var yellow := Color(0.98, 0.76, 0.05)
	var seat := Color(0.13, 0.17, 0.34)
	var seat2 := Color(0.55, 0.1, 0.12)
	var W := BX1 - BX0
	var cx := (BX0 + BX1) * 0.5
	var L := BZ1 - BZ0
	var cz := (BZ0 + BZ1) * 0.5
	# floor, the raised back over the engine, the driver's platform, the ceiling
	mb.box(Vector3(W, 0.04, L), Vector3(cx, FL - 0.02, cz), Color(0.36, 0.37, 0.38))
	for dz in [DOOR1, DOOR2]:
		mb.box(Vector3(0.12, 0.005, dz[1] - dz[0]), Vector3(BX1 - 0.08, FL + 0.003, (dz[0] + dz[1]) * 0.5), yellow)
	mb.box(Vector3(W, 0.22, 3.4), Vector3(cx, FL + 0.11, 9.2), grey)
	mb.box(Vector3(W, 0.01, 0.06), Vector3(cx, FL + 0.225, 7.53), yellow)
	mb.box(Vector3(1.17, 0.43, 1.72), Vector3(-0.465, 0.115, -0.24), grey)
	mb.box(Vector3(0.02, 0.01, 1.72), Vector3(0.12, 0.33, -0.24), yellow)
	mb.box(Vector3(W, 0.03, L), Vector3(cx, CEIL + 0.015, cz), Color(0.86, 0.86, 0.84))
	# the front: below the windscreen, its pillars, the sign box over it, a ledge to the right
	mb.box(Vector3(W, 0.52, 0.06), Vector3(cx, 0.16, BZ0 + 0.02), dark)
	for x in [BX0 + 0.05, BX1 - 0.05]:
		mb.box(Vector3(0.12, 1.6, 0.12), Vector3(x, 1.2, BZ0 + 0.05), black)
	mb.box(Vector3(W, 0.17, 0.2), Vector3(cx, CEIL - 0.085, BZ0 + 0.1), dark)
	mb.box(Vector3(0.5, 0.55, 0.4), Vector3(1.18, 0.17, BZ0 + 0.22), dark)
	mb.box(Vector3(0.5, 0.03, 0.4), Vector3(1.18, 0.46, BZ0 + 0.22), black)
	gl.pane(Vector2(W - 0.2, 1.55), Vector3(cx, 1.18, BZ0 + 0.03), TINT)
	# the walls: below and above the windows, the pillars, the glass (not across the doors)
	for side in [0, 1]:
		var x: float = BX0 + 0.02 if side == 0 else BX1 - 0.02
		var spans := [[BZ0, BZ1]] if side == 0 else [[BZ0, DOOR1[0]], [DOOR1[1], DOOR2[0]], [DOOR2[1], BZ1]]
		for sp in spans:
			var z0: float = sp[0]
			var z1: float = sp[1]
			mb.box(Vector3(0.05, WIN0 - FL, z1 - z0), Vector3(x, (FL + WIN0) * 0.5, (z0 + z1) * 0.5), wall)
			mb.box(Vector3(0.05, CEIL - WIN1, z1 - z0), Vector3(x, (WIN1 + CEIL) * 0.5, (z0 + z1) * 0.5), wall)
			mb.box(Vector3(0.06, 0.04, z1 - z0), Vector3(x - (0.03 if side == 1 else -0.03), WIN0, (z0 + z1) * 0.5), grey)     # the sill
			var g0 := maxf(z0, 0.45) if side == 0 else z0          # (the driver's own window is the car's)
			if z1 - g0 > 0.1: gl.pane(Vector2(z1 - g0, WIN1 - WIN0), Vector3(x, (WIN0 + WIN1) * 0.5, (g0 + z1) * 0.5), TINT, Vector3(0, PI / 2, 0))
		for pz: float in PILLARS:
			if side == 1 and _in_door(pz, 0.1): continue
			mb.box(Vector3(0.06, WIN1 - WIN0, 0.13), Vector3(x, (WIN0 + WIN1) * 0.5, pz), grey)
	mb.box(Vector3(0.06, WIN1 - WIN0, 0.1), Vector3(BX0 + 0.02, (WIN0 + WIN1) * 0.5, 0.45), grey)
	for dz in [DOOR1, DOOR2]:
		for z: float in dz:
			mb.box(Vector3(0.1, CEIL - FL, 0.08), Vector3(BX1 - 0.03, (FL + CEIL) * 0.5, z), black)
	# the back wall and its window
	mb.box(Vector3(W, WIN0 + 0.4 - FL, 0.05), Vector3(cx, (FL + WIN0 + 0.4) * 0.5, BZ1), wall)
	mb.box(Vector3(W, 0.12, 0.05), Vector3(cx, CEIL - 0.06, BZ1), wall)
	for x: float in [BX0 + 0.18, BX1 - 0.18]:
		mb.box(Vector3(0.36, CEIL - WIN0 - 0.4, 0.05), Vector3(x, (WIN0 + 0.4 + CEIL) * 0.5, BZ1), wall)
	gl.pane(Vector2(W - 0.72, CEIL - WIN0 - 0.52), Vector3(cx, (WIN0 + 0.4 + CEIL - 0.12) * 0.5, BZ1 - 0.03), TINT)
	# rows of seats: pairs down both sides, none by the doors, the wheelchair bay opposite the
	# middle doors, the back row right across
	var rows_l := [1.2, 2.0, 2.8, 3.6, 6.0, 6.8, 7.9, 8.7, 9.5]
	var rows_r := [1.2, 2.0, 2.8, 6.0, 6.8, 7.9, 8.7, 9.5]
	for side in [0, 1]:
		var sxc: float = -0.58 if side == 0 else 0.98
		for z: float in (rows_l if side == 0 else rows_r):
			_seat_pair(mb, sxc, z, FL + (0.22 if z > 7.5 else 0.0), seat, seat2, yellow, grey)
	for k in 5:
		var x := BX0 + 0.3 + k * (W - 0.6) / 4.0
		_seat(mb, x, 10.5, FL + 0.22, seat, seat2)
	mb.box(Vector3(0.05, 0.6, 1.1), Vector3(BX0 + 0.06, 0.75, 4.8), seat)                   # the wheelchair bay's back pad
	mb.box(Vector3(0.04, 0.04, 1.1), Vector3(BX0 + 0.1, 1.1, 4.8), yellow)
	# the yellow poles, the rails under the ceiling, the stop buttons on them
	for pz: float in [1.6, 3.3, 5.5, 7.1, 8.3, 9.9]:
		for px: float in [-0.08, 0.5]:
			var base := FL + (0.22 if pz > 7.5 else 0.0)
			mb.rod(Vector3(px, base, pz), Vector3(px, CEIL, pz), 0.02, yellow, 8)
			mb.box(Vector3(0.05, 0.07, 0.05), Vector3(px, 1.05, pz), Color(0.75, 0.08, 0.06))
	for px: float in [-0.08, 0.5]:
		mb.rod(Vector3(px, 1.78, 0.7), Vector3(px, 1.78, 10.3), 0.018, yellow, 8)
	for dz in [DOOR1, DOOR2]:
		mb.rod(Vector3(BX1 - 0.18, FL, dz[1] - 0.04), Vector3(BX1 - 0.18, CEIL, dz[1] - 0.04), 0.02, yellow, 8)
	# lights along the ceiling (switched by the driver), vents between
	for x: float in [BX0 + 0.45, BX1 - 0.45]:
		lights.box(Vector3(0.12, 0.02, L - 2.0), Vector3(x, CEIL - 0.01, cz + 0.6), Color(1, 1, 1))
	mb.rod(Vector3(-0.38, 0.33, -0.62), Vector3(-0.38, 0.84, -0.37), 0.04, Color(0.1, 0.1, 0.11), 10)    # the wheel's column
	mb.box(Vector3(0.22, 0.12, 0.22), Vector3(-0.38, 0.38, -0.6), Color(0.1, 0.1, 0.11))
	# the driver's place: the screen behind, the seat, the fare box, the card reader by the door
	mb.box(Vector3(0.95, 0.6, 0.04), Vector3(-0.56, 0.62, 0.64), grey)
	gl.pane(Vector2(0.95, 0.7), Vector3(-0.56, 1.27, 0.64), Color(0.7, 0.78, 0.82, 0.14))
	mb.box(Vector3(0.04, 1.35, 0.04), Vector3(-0.1, 0.98, 0.64), black)
	mb.box(Vector3(0.42, 0.14, 0.42), Vector3(-0.38, 0.42, 0.35), black)
	mb.box(Vector3(0.52, 0.12, 0.5), Vector3(-0.38, 0.55, 0.33), Color(0.1, 0.1, 0.11))
	mb.box(Vector3(0.52, 0.78, 0.12), Vector3(-0.38, 1.02, 0.6), Color(0.1, 0.1, 0.11), Vector3(0.12, 0, 0))
	mb.box(Vector3(0.3, 0.2, 0.1), Vector3(-0.38, 1.5, 0.67), Color(0.1, 0.1, 0.11))
	mb.box(Vector3(0.14, 0.92, 0.14), Vector3(0.78, FL + 0.46, -0.42), grey)
	mb.box(Vector3(0.3, 0.34, 0.26), Vector3(0.78, 0.98, -0.42), dark)
	var fb := ci._node(bus, Vector3(0.78, 1.04, -0.288), Vector3(-0.2, 0, 0))
	ci._box(fb, Vector3(0.18, 0.1, 0.003), Vector3.ZERO, ci._glow(0x1a3a24))
	B.fare = ci._label(fb, "", Vector3(0, 0, 0.003), 0.02, Color(0.75, 1.0, 0.8))
	mb.rod(Vector3(0.95, FL, 0.75), Vector3(0.95, 1.05, 0.75), 0.025, grey, 8)
	mb.box(Vector3(0.18, 0.24, 0.1), Vector3(0.95, 1.15, 0.75), Color(0.95, 0.76, 0.1))
	var cr := ci._node(bus, Vector3(0.95, 1.18, 0.695), Vector3(0, PI, 0))
	ci._box(cr, Vector3(0.12, 0.08, 0.003), Vector3.ZERO, ci._glow(0x103018))
	ci._label(cr, "KLAPP\nhér", Vector3(0, 0, 0.003), 0.016, Color(0.7, 1.0, 0.75))
	# the next-stop sign hanging from the ceiling, facing back down the bus
	mb.box(Vector3(1.5, 0.16, 0.06), Vector3(0.22, 1.8, 1.0), black)
	mb.box(Vector3(0.03, 0.06, 0.03), Vector3(-0.3, 1.91, 1.0), black)
	mb.box(Vector3(0.03, 0.06, 0.03), Vector3(0.74, 1.91, 1.0), black)
	var ns := ci._node(bus, Vector3(0.22, 1.8, 1.032))
	B.next = ci._label(ns, "", Vector3.ZERO, 0.05, Color(1.0, 0.72, 0.12))
	var ns2 := ci._node(bus, Vector3(0.22, 1.8, 0.968), Vector3(0, PI, 0))
	B.next2 = ci._label(ns2, "", Vector3.ZERO, 0.05, Color(1.0, 0.72, 0.12))
	# the mirrors out at the front corners, hanging down on their arms
	for sx: float in [-1.0, 1.0]:
		var mx := cx + sx * (W * 0.5 + 0.18)
		mb.bar(Vector3(cx + sx * W * 0.5, 1.85, BZ0 + 0.1), Vector3(mx, 1.85, BZ0 - 0.25), 0.05, black)
		mb.bar(Vector3(mx, 1.85, BZ0 - 0.25), Vector3(mx, 1.6, BZ0 - 0.25), 0.05, black)
		mb.box(Vector3(0.12, 0.42, 0.26), Vector3(mx, 1.35, BZ0 - 0.25), black)
		ci._box(bus, Vector3(0.22, 0.38, 0.005), Vector3(mx, 1.35, BZ0 - 0.115), ci.M.mirror)
	# the door leaves: two each, glass in black frames (they swing out and slide apart)
	B.leaves = []
	for di in 2:
		var dz: Array = [DOOR1, DOOR2][di]
		var mid: float = (dz[0] + dz[1]) * 0.5
		var w: float = (dz[1] - dz[0]) * 0.5 - 0.02
		for k in 2:
			var lf := ci._node(bus, Vector3(BX1 - 0.03, (FL + CEIL - 0.05) * 0.5, mid + (k - 0.5) * (w + 0.02)))
			var fr := MeshBatch.new()
			fr.box(Vector3(0.04, CEIL - FL - 0.08, 0.05), Vector3(0, 0, -w * 0.5 + 0.025), black)
			fr.box(Vector3(0.04, CEIL - FL - 0.08, 0.05), Vector3(0, 0, w * 0.5 - 0.025), black)
			fr.box(Vector3(0.04, 0.06, w), Vector3(0, (CEIL - FL) * 0.5 - 0.07, 0), black)
			fr.box(Vector3(0.04, 0.3, w), Vector3(0, -(CEIL - FL) * 0.5 + 0.19, 0), black)
			fr.box(Vector3(0.05, 0.03, w - 0.1), Vector3(-0.03, 0.15, 0), yellow)
			fr.commit(lf, null, "leaf")
			var lg := MeshBatch.new()
			lg.pane(Vector2(w - 0.08, CEIL - FL - 0.5), Vector3(0, 0.08, 0), TINT, Vector3(0, PI / 2, 0))
			lg.commit(lf, MeshBatch.glass_mat(), "leaf_glass")
			B.leaves.append([lf, di, k, lf.position])
	# the bus's own switches, on the dash right of the wheel: doors, kneeling, the saloon lights,
	# the stop-request lamp
	var sp := ci._node(bus, Vector3(0.45, 0.865, -0.612))
	ci._box(sp, Vector3(0.36, 0.17, 0.006), Vector3(0, 0, -0.003), ci.M.panel)
	ci._button(sp, Vector3(-0.12, 0.035, 0.006), 0.07, 0.045, "DYR 1", "Front doors: open / close", "DOOR1")
	ci._button(sp, Vector3(-0.04, 0.035, 0.006), 0.07, 0.045, "DYR 2", "Middle doors: open / close", "DOOR2")
	ci._button(sp, Vector3(0.04, 0.035, 0.006), 0.07, 0.045, "KRJÚPA", "Kneel: lower the kerb side for prams and wheelchairs", "KNEEL")
	ci._button(sp, Vector3(0.12, 0.035, 0.006), 0.07, 0.045, "LJÓS", "Saloon lights", "SALOON")
	B.leds = {}
	for i in 4:
		var key: String = ["d1", "d2", "kneel", "saloon"][i]
		B.leds[key] = ci._box(sp, Vector3(0.02, 0.008, 0.004), Vector3(-0.12 + i * 0.08, 0.068, 0.004), ci._glow(0x1a1408))
	B.stop = ci._box(sp, Vector3(0.14, 0.05, 0.004), Vector3(-0.05, -0.04, 0.003), ci._glow(0x2a0808))
	B.stop_l = ci._label(sp, "STOPP", Vector3(-0.05, -0.04, 0.006), 0.03, Color(0.3, 0.08, 0.06))
	mb.commit(bus, null, "bus_static")
	gl.commit(bus, MeshBatch.glass_mat(), "bus_glass")
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	B.light_mat = lm
	lights.commit(bus, lm, "bus_lights")
	B.lamp = OmniLight3D.new()
	B.lamp.position = Vector3(cx, CEIL - 0.3, 5.0)
	B.lamp.omni_range = 7.5
	B.lamp.light_energy = 0.6
	B.lamp.light_color = Color(1.0, 0.97, 0.92)
	B.lamp.shadow_enabled = false
	bus.add_child(B.lamp)

func _seat(mb: MeshBatch, x: float, z: float, base: float, c: Color, c2: Color, w := 0.43) -> void:
	passenger_seats.append(Vector2(0.2-x,4.9-z))
	mb.box(Vector3(w, 0.12, 0.44), Vector3(x, base + 0.44, z), c)
	mb.box(Vector3(w, 0.55, 0.08), Vector3(x, base + 0.78, z + 0.24), c, Vector3(0.12, 0, 0))
	mb.box(Vector3(w, 0.06, 0.085), Vector3(x, base + 1.04, z + 0.27), c2, Vector3(0.12, 0, 0))

func _seat_pair(mb: MeshBatch, x: float, z: float, base: float, c: Color, c2: Color, bar: Color, leg: Color) -> void:
	_seat(mb, x - 0.22, z, base, c, c2)
	_seat(mb, x + 0.22, z, base, c, c2)
	mb.box(Vector3(0.1, 0.38, 0.3), Vector3(x, base + 0.19, z), leg)
	mb.rod(Vector3(x - 0.38, base + 1.12, z + 0.3), Vector3(x + 0.38, base + 1.12, z + 0.3), 0.014, bar, 6)

func _bus_layout(c: Vehicle) -> void:
	ci.mirror_node.position = Vector3(0.3, 1.62, -0.97)
	# the big wheel, nearly flat, on its own column up from the floor
	ci.wheel_pivot.position = Vector3(-0.38, 0.86, -0.34)
	ci.wheel_pivot.rotation.x = -1.05
	ci.wheel_pivot.scale = Vector3(1.35, 1.35, 1.35)
	ci.column.visible = false
	var up := Vector3(0, 1.0, 0.04).normalized()
	var xs := [-0.55, 0.75]
	for i in ci.wiper_pivots.size():
		var pv: Node3D = ci.wiper_pivots[i]
		pv.basis = Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)).scaled(Vector3(1.7, 1.7, 1.7))
		pv.position = Vector3(xs[i], 0.47, BZ0 + 0.0)
	# the driver's sliding window is the car's driver window; the rest are the bus's own
	var g: Array = ci.windows[0]
	(g[0] as Node3D).position = Vector3(BX0 + 0.015, 1.27, -0.3)
	(g[0] as Node3D).scale = Vector3(1.4 / 1.2, 1.24 / 0.42, 1.0)
	g[1] = 1.27
	for i in range(1, 4): (ci.windows[i][0] as MeshInstance3D).mesh = null
	for b in ci.door_r_bits + ci.sedan_rear_l: (b as Node3D).visible = false
	var route: String = c.model.get_meta("route", "14") if c.model else "14"
	B.route = route

func _bus_update(dt: float, lit: bool) -> void:
	var s := ci.st
	var c := ci.car
	var av := absf(c.v)
	# doors: they won't open on the move; the bus won't move with one open (the door brake)
	for k in ["d1", "d2"]:
		if s[k + "_t"] and av > 1.5:
			s[k + "_t"] = false
			ci.toast.emit("Stop first: the doors won't open on the move")
		var was: float = s[k]
		s[k] = move_toward(s[k], 1.0 if s[k + "_t"] else 0.0, dt * 0.9)
		if was == 0.0 and s[k] > 0.0:
			ci.synth.play("chime")
			# opening at a stop: the request is answered, the sign moves on
			if s.stop_req or randf() < 0.5:
				s.stop_req = false
				s.stop_i = (int(s.stop_i) + 1) % STOPS.size()
	if s.d1 > 0.0 or s.d2 > 0.0: c.v = move_toward(c.v, 0.0, dt * 6.0)
	for lf in B.leaves:
		var o: float = s.d1 if lf[1] == 0 else s.d2
		var e := smoothstep(0.0, 1.0, o)
		var p0: Vector3 = lf[3]
		(lf[0] as Node3D).position = p0 + Vector3(0.14 * minf(1.0, e * 2.5), 0, (-1.0 if lf[2] == 0 else 1.0) * 0.52 * e)
	# the doors out on the bus itself (seen from outside)
	if c.model and c.model.has_meta("doors"):
		var ds: Array = c.model.get_meta("doors")
		for i in ds.size():
			var open: bool = (s.d1 if i == 0 else s.d2) > 0.3
			for n in ds[i]: (n as Node3D).visible = not open
	# a passenger presses for the next stop now and then, on the move
	if av > 5.0 and not s.stop_req:
		_ding_t -= dt
		if _ding_t <= 0.0:
			_ding_t = randf_range(35.0, 110.0)
			s.stop_req = true
			ci.synth.play("chime")
	var req: bool = s.stop_req and lit
	(B.stop.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.15, 0.1) if req else Color(0.16, 0.04, 0.03)
	B.stop_l.modulate = Color(1.0, 0.9, 0.85) if req else Color(0.3, 0.08, 0.06)
	for k in B.leds:
		var on: bool = (s[k] > 0.0) if k in ["d1", "d2"] else bool(s[k])
		(B.leds[k].material_override as StandardMaterial3D).albedo_color = Color(0.4, 1.0, 0.4) if on and lit else Color(0.1, 0.08, 0.04)
	var nxt: String = STOPS[int(s.stop_i) % STOPS.size()]
	var t := ("%s · %s%s" % [B.route, nxt, "  · STOPPAR" if s.stop_req else ""]) if lit else ""
	B.next.text = t
	B.next2.text = t
	B.fare.text = ("Strætó %s\nGóða ferð!" % B.route) if lit else ""
	var on_l: bool = s.saloon and lit
	(B.light_mat as StandardMaterial3D).albedo_color = Color(1.0, 0.98, 0.92) if on_l else Color(0.35, 0.35, 0.34)
	B.lamp.visible = on_l

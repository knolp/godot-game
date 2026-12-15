class_name Norrona
extends Node3D
## The Norröna: the big ferry between Skagen at the top of Jylland and Seyðisfjörður in Iceland's
## east fjords, on a timetable. In port it lies alongside for a couple of minutes, its ramp down;
## then it swings round, out through the fjord or the harbour mouth, and across the open sea on a
## course found at load time through the water, clear of the coasts. Walk up to it at the quay and
## press F to go aboard as a passenger: you ride the crossing on the top deck (T speeds the voyage
## up, V looks at the ship from outside); at the other end the gangway takes you ashore.
## Kinematic (it follows its course; it's too big to be pushed about), forward is +Z, the origin
## on the waterline.

signal toast(text: String)
signal exit_requested

const LEN := 96.0
const BEAM := 17.0
const CRUISE := 9.5           # m/s, about 18 knots
const DWELL := 120.0
const DECK_Y := 17.0          # the top deck you stand on, over the waterline

var ports: Array = []         # {name, berth: Vector2, yaw, gang: Vector2}
var path := PackedVector2Array()    # from ports[0]'s berth to ports[1]'s
var cum := PackedFloat32Array()
var leg := 0                  # 0: sailing ports[0] -> ports[1], 1: back
var s := 0.0                  # along the path (from this leg's start)
var v := 0.0
var yaw := 0.0
var state := "port"           # "port", "swing", "sea"
var at := 0                   # the port it's in (state "port"/"swing")
var dwell := DWELL
var occupied := false
var fast := false
var _exit := Vector3.ZERO
var _said_out := false
var model: Node3D
var synth: CarSynth
var gangway: MeshInstance3D
var ok := false

func setup(p0: Dictionary, p1: Dictionary) -> void:
	ports = [p0, p1]
	synth = CarSynth.new()
	add_child(synth)
	_build()
	path = _route(p0.berth, p1.berth)
	if path.size() < 2:
		printerr("  Norröna: no way through the water from %s %s to %s %s" % [p0.name, p0.berth, p1.name, p1.berth])
		return
	cum = PackedFloat32Array([0.0])
	for k in range(1, path.size()): cum.append(cum[k - 1] + path[k].distance_to(path[k - 1]))
	at = 0
	yaw = p0.yaw
	global_position = Vector3(p0.berth.x, City.WATER_Y, p0.berth.y)
	ok = true
	print("  Norröna: %s to %s, %.1f km of sea (%d points)" % [p0.name, p1.name, cum[cum.size() - 1] / 1000.0, path.size()])

# ---------- the course ----------
## Sea all the way (a coarse search over 40 m cells, kept off the land), then pulled straight
## where the water allows, and laid out every 20 m.
func _route(a: Vector2, b: Vector2) -> PackedVector2Array:
	const C := 40.0
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(900, 900)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(900, 900)
	var nx := int((hi.x - lo.x) / C) + 1
	var nz := int((hi.y - lo.y) / C) + 1
	var cost := PackedFloat32Array()
	cost.resize(nx * nz)
	for j in nz:
		for i in nx:
			var q := lo + Vector2(i, j) * C
			var c := 1.0
			var ly := City.land_y(q.x, q.y)
			# (the last stretch into a berth, up a narrow fjord, anything that's water will do)
			var in_port := q.distance_to(a) < 450.0 or q.distance_to(b) < 450.0
			if ly > (City.WATER_Y + 0.2 if in_port else City.WATER_Y - 0.6): c = INF
			else:
				if ly > City.WATER_Y - 3.0: c += 4.0           # (shoal water: only to come in to a berth)
				# (the closer the shore, the dearer the water)
				for r: float in [40.0, 80.0, 140.0]:
					for k in 8:
						var e := q + Vector2.from_angle(TAU * k / 8.0) * r
						if City.land_y(e.x, e.y) > City.WATER_Y - 1.0: c += 6.0 * 40.0 / r
			cost[j * nx + i] = c
	var start := Vector2i(clampi(int(round((a.x - lo.x) / C)), 0, nx - 1), clampi(int(round((a.y - lo.y) / C)), 0, nz - 1))
	var goal := Vector2i(clampi(int(round((b.x - lo.x) / C)), 0, nx - 1), clampi(int(round((b.y - lo.y) / C)), 0, nz - 1))
	# (the berths lie in close: their own cells are water whatever the shore says)
	for g in [start, goal]: cost[g.y * nx + g.x] = 1.0
	var dist := {start: 0.0}
	var prev := {}
	var open := [[0.0, start, 0.0]]          # [estimate, cell, cost so far]
	while not open.is_empty():
		var bi := 0
		for k in open.size():
			if open[k][0] < open[bi][0]: bi = k
		var cur: Vector2i = open[bi][1]
		var cd: float = open[bi][2]
		open.remove_at(bi)
		if cur == goal: break
		if cd > dist.get(cur, INF) + 0.001: continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var n: Vector2i = cur + d
			if n.x < 0 or n.y < 0 or n.x >= nx or n.y >= nz: continue
			var cn := cost[n.y * nx + n.x]
			if cn == INF: continue
			var nd: float = dist[cur] + Vector2(d).length() * cn
			if nd < dist.get(n, INF):
				dist[n] = nd
				prev[n] = cur
				var h := Vector2(goal - n).length()
				open.append([nd + h, n, nd])
	if not prev.has(goal):
		var close := INF
		var cl := Vector2i.ZERO
		for cc in dist:
			var dd := Vector2(goal - cc).length()
			if dd < close: close = dd; cl = cc
		var nwet := 0
		for cv in cost: if cv < INF: nwet += 1
		printerr("  Norröna route: %d cells reached of %d wet (%d x %d); nearest the goal %s at %s; start cost %s" % [dist.size(), nwet, nx, nz, close * C, lo + Vector2(cl) * C, cost[start.y * nx + start.x]])
		return PackedVector2Array()
	var cells := [goal]
	while cells[-1] != start: cells.append(prev[cells[-1]])
	cells.reverse()
	var pts := [a]
	for k in range(1, cells.size() - 1): pts.append(lo + Vector2(cells[k]) * C)
	pts.append(b)
	# pull it straight: skip ahead while the water between is open
	var out := [pts[0]]
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not _clear(pts[i], pts[j]): j -= 1
		out.append(pts[j])
		i = j
	# every 20 m, the corners eased
	var fine := PackedVector2Array()
	for k in out.size() - 1:
		var p0: Vector2 = out[k]
		var p1: Vector2 = out[k + 1]
		var n := maxi(1, int(p0.distance_to(p1) / 20.0))
		for t in n: fine.append(p0.lerp(p1, float(t) / n))
	fine.append(out[-1])
	for it in 6:
		for k in range(1, fine.size() - 1):
			fine[k] = fine[k].lerp((fine[k - 1] + fine[k + 1]) * 0.5, 0.5)
	return fine

func _clear(a: Vector2, b: Vector2) -> bool:
	if a.distance_to(ports[0].berth) < 450.0 or a.distance_to(ports[1].berth) < 450.0 or b.distance_to(ports[0].berth) < 450.0 or b.distance_to(ports[1].berth) < 450.0:
		# (in port: only the cells' own line, no straightening across the fjord's sides)
		return a.distance_to(b) < 45.0
	var n := int(a.distance_to(b) / 15.0) + 1
	for t in n + 1:
		var q := a.lerp(b, float(t) / n)
		var side := (b - a).normalized().orthogonal() * (BEAM * 0.5 + 25.0)
		for o in [Vector2.ZERO, side, -side]:
			var e: Vector2 = q + o
			if City.land_y(e.x, e.y) > City.WATER_Y - 0.6: return false
	return true

## Where it is on this leg's path at distance d (and the way it's heading).
func _at(d: float) -> Array:
	var L := cum[cum.size() - 1]
	var dd := clampf(d, 0.0, L)
	if leg == 1: dd = L - dd
	var k := 0
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) / 2
		if cum[m] <= dd: lo = m
		else: hi = m
	k = lo
	var t := (dd - cum[k]) / maxf(cum[k + 1] - cum[k], 0.001)
	var p := path[k].lerp(path[k + 1], t)
	var dir := (path[k + 1] - path[k]).normalized()
	if leg == 1: dir = -dir
	return [p, atan2(dir.x, dir.y)]

# ---------- the timetable ----------
func fly(dt: float) -> void:
	if not ok: return
	var k := 16.0 if fast and occupied and state == "sea" else 1.0
	var steps := int(k)
	for i in steps: _step(dt)
	var t := Time.get_ticks_msec() * 0.001
	var p := global_position
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, sin(t * 0.37) * 0.008) * Basis(Vector3.BACK, sin(t * 0.29) * 0.012), Vector3(p.x, City.WATER_Y + sin(t * 0.5) * 0.08, p.z))
	# the gangway: from her side, at the deck door, down to the quay
	gangway.visible = state == "port"
	if gangway.visible:
		var g: Vector2 = ports[at].gang
		var gy := City.ground_y(g.x, g.y) + 0.3
		var side := global_transform * Vector3(0, 0, 0)
		var dir := Vector2(g.x - side.x, g.y - side.z)
		var hull_p: Vector2 = Vector2(side.x, side.z) + dir.normalized() * (BEAM * 0.5)
		var a3 := Vector3(hull_p.x, City.WATER_Y + 5.0, hull_p.y)
		var b3 := Vector3(g.x, gy, g.y)
		var mid := (a3 + b3) * 0.5
		var ln := a3.distance_to(b3)
		gangway.global_transform = Transform3D(Basis.looking_at(b3 - a3, Vector3.UP).scaled(Vector3(1, 1, ln)), mid)
	synth.running = state != "port"
	synth.rpm = 300.0 + 260.0 * v / CRUISE
	synth.load = 0.4

func _step(dt: float) -> void:
	var L := cum[cum.size() - 1]
	match state:
		"port":
			dwell -= dt
			if occupied and dwell < 30.0 and not _said_out:
				_said_out = true
				toast.emit("The Norröna sails for %s in half a minute" % ports[1 - at].name)
			if dwell <= 0.0:
				_said_out = false
				leg = at
				s = 0.0
				state = "swing"
				if occupied: toast.emit("Departing %s for %s. T speeds up the crossing." % [ports[at].name, ports[1 - at].name])
		"swing":
			# round in the harbour until the bow points out along the course
			var want: float = _at(40.0)[1]
			var err := wrapf(want - yaw, -PI, PI)
			yaw += clampf(err, -0.06 * dt, 0.06 * dt)
			if absf(err) < 0.05: state = "sea"
		"sea":
			var left := L - s
			var vt := CRUISE if left > 400.0 else maxf(1.0, CRUISE * left / 400.0)
			v = move_toward(v, vt, dt * (0.12 if vt > v else 0.25))
			s += v * dt
			var here: Array = _at(s)
			var p: Vector2 = here[0]
			global_position = Vector3(p.x, City.WATER_Y, p.y)
			yaw = lerp_angle(yaw, float(_at(s + 30.0)[1]), minf(1.0, dt * 0.3))
			if s >= L - 0.5:
				state = "port"
				at = 1 - at
				dwell = DWELL
				v = 0.0
				if occupied: toast.emit("Alongside in %s. F to go ashore down the gangway." % ports[at].name)

# ---------- the ship ----------
func _mat(c: Color, rough := 0.5) -> StandardMaterial3D:
	return Supercar._mat(c, rough)

func _build() -> void:
	model = Node3D.new()
	add_child(model)
	var white := _mat(Color(0.95, 0.95, 0.93), 0.4)
	var navy := _mat(Color(0.07, 0.12, 0.3), 0.5)
	var glass := _mat(Color(0.08, 0.1, 0.13), 0.1)
	var grey := _mat(Color(0.55, 0.57, 0.6), 0.6)
	var orange := _mat(Color(0.95, 0.45, 0.08), 0.5)
	var hull := MeshInstance3D.new()
	hull.mesh = Boat.hull_mesh(LEN, BEAM, 11.0, Color(0.95, 0.95, 0.93), Color(0.07, 0.12, 0.3), Color(0.5, 0.52, 0.55), false)
	hull.position = Vector3(0, -3.0, 0)
	model.add_child(hull)
	var B := func(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D: return Supercar._box(model, size, pos, m)
	# the navy band along the hull, her name on the bow and the stern
	for sx: float in [-1.0, 1.0]:
		B.call(Vector3(0.1, 2.2, LEN * 0.62), Vector3(sx * BEAM * 0.5, 3.4, -LEN * 0.08), navy)
		RallyCar._lbl(model, "NORRÖNA", Vector3(sx * (BEAM * 0.5 + 0.12), 6.0, LEN * 0.24), 3.2, Color(0.07, 0.12, 0.3), sx * PI / 2)
		RallyCar._lbl(model, "SMYRIL LINE", Vector3(sx * (BEAM * 0.5 + 0.12), 3.4, -LEN * 0.1), 1.6, Color.WHITE, sx * PI / 2)
	RallyCar._lbl(model, "NORRÖNA\nTÓRSHAVN", Vector3(0, 5.5, -LEN * 0.5 - 0.3), 1.6, Color(0.07, 0.12, 0.3), PI)
	# the superstructure: three decks of cabins and lounges stepping back, window bands, the bridge
	var y := 8.0
	for d in 3:
		var ln := LEN * (0.62 - d * 0.06)
		var zc := -LEN * 0.06 + d * 1.5
		B.call(Vector3(BEAM - 1.0 - d * 0.6, 3.0, ln), Vector3(0, y + 1.5, zc), white)
		for sx: float in [-1.0, 1.0]:
			B.call(Vector3(0.1, 1.1, ln - 4.0), Vector3(sx * ((BEAM - 1.0 - d * 0.6) * 0.5 + 0.02), y + 1.6, zc), glass)
		y += 3.0
	# the bridge right forward on top, its wings out over the sides, windows all round its front
	B.call(Vector3(BEAM + 1.0, 2.6, 7.0), Vector3(0, y + 1.3, LEN * 0.2), white)
	B.call(Vector3(BEAM + 0.8, 1.2, 0.1), Vector3(0, y + 1.5, LEN * 0.2 + 3.52), glass)
	# the open top deck (where you stand), its rail, the funnel aft, lifeboats in their davits
	B.call(Vector3(BEAM - 2.6, 0.2, LEN * 0.4), Vector3(0, DECK_Y - 0.1, -LEN * 0.1), grey)
	for sx: float in [-1.0, 1.0]:
		B.call(Vector3(0.06, 1.0, LEN * 0.4), Vector3(sx * (BEAM * 0.5 - 1.3), DECK_Y + 0.5, -LEN * 0.1), white)
	B.call(Vector3(5.0, 9.0, 7.0), Vector3(0, DECK_Y + 4.0, -LEN * 0.25), white)
	B.call(Vector3(5.1, 2.4, 7.1), Vector3(0, DECK_Y + 7.6, -LEN * 0.25), navy)
	for k in 4:
		for sx: float in [-1.0, 1.0]:
			B.call(Vector3(2.4, 2.2, 7.0), Vector3(sx * (BEAM * 0.5 + 0.4), 12.5, -LEN * 0.2 + k * 9.0), orange)
	# the stern's car-deck door
	B.call(Vector3(9.0, 5.5, 0.2), Vector3(0, 3.5, -LEN * 0.5 + 0.2), grey)
	for c in model.get_children():
		if c is GeometryInstance3D: City.vis(c, 5000.0)
	# the gangway, out from her side to the quay while she's in port (laid in _step)
	gangway = MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(2.4, 0.3, 1.0)
	gangway.mesh = gm
	gangway.material_override = grey
	add_child(gangway)
	gangway.top_level = true

# ---------- the shared vehicle interface (you, a passenger) ----------
func title() -> String:
	if state == "port": return "Aboard the Norröna, for %s. She sails in %d s. T speeds up the crossing, V the view." % [ports[1 - at].name, int(dwell)]
	return "Aboard the Norröna"
func board_name() -> String: return "the Norröna (go aboard)"
func heading_yaw() -> float: return yaw
func speed_kmh() -> float: return v * 3.6
func near(p: Vector3, r := 14.0) -> bool:
	if state != "port" or not ok: return false
	var g: Vector2 = ports[at].gang
	return Vector2(p.x, p.z).distance_to(g) < r

func enter() -> void:
	occupied = true
	synth.active = true

func leave() -> bool:
	if state != "port":
		toast.emit("We're at sea! (F again goes over the side.)")
		return false
	var g: Vector2 = ports[at].gang
	_exit = Vector3(g.x, City.ground_y(g.x, g.y), g.y)
	occupied = false
	fast = false
	synth.active = false
	return true

func exit_point() -> Vector3: return _exit
func set_cockpit(_on: bool, _cam: Camera3D = null) -> void: pass

func key(code: int, pressed: bool) -> bool:
	if not pressed: return false
	if code == KEY_T:
		fast = not fast
		toast.emit("The crossing goes by sixteen times as fast" if fast else "Back to the ship's own speed")
		return true
	return false

func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position
	if chase:
		var H := yaw + look
		var el := clampf(0.3 - pitch_in, -0.05, 1.4)
		var D := 120.0
		var ty := p.y + 14.0
		var c := Vector3(p.x - sin(H) * cos(el) * D, ty + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.WATER_Y + 3.0)
		return Transform3D(Basis.looking_at(Vector3(p.x, ty, p.z) - c, Vector3.UP), c)
	# at the rail on the top deck, starboard side, looking out ahead
	var eye := global_transform * Vector3(-(BEAM * 0.5 - 2.0), DECK_Y + 1.7, -LEN * 0.05)
	return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in - 0.05, PI + look, 0), EULER_ORDER_YXZ), eye)

func hint() -> String:
	if state == "port": return "Norröna, in %s: sails for %s in %d s · F ashore · V view" % [ports[at].name, ports[1 - at].name, int(dwell)]
	var left := (cum[cum.size() - 1] - s) / maxf(v, 1.0)
	return "Norröna to %s · %.0f knots · %s about %d min %s· T %s · V view" % [ports[1 - leg].name, v * 1.944, "alongside in" if left < 3600 else "", int(left / 60.0 / (16.0 if fast else 1.0)) + 1, "(sped up) " if fast else "", "normal speed" if fast else "speed up the crossing"]

## At the quay: when it's in, when it sails, when the next one's due.
func quay_status(i: int) -> String:
	if state == "port" and at == i: return "The Norröna is alongside: sails for %s in %d s. F to go aboard." % [ports[1 - i].name, int(dwell)]
	var L := cum[cum.size() - 1]
	var secs := 0.0
	if state == "port": secs = dwell + L / CRUISE * 1.1 + (0.0 if leg != i else 0.0)
	else: secs = (L - s) / CRUISE * 1.1 + (0.0 if 1 - leg == i else DWELL + L / CRUISE * 1.1)
	return "Norröna: due in %s in about %d min" % [ports[i].name, int(secs / 60.0) + 1]

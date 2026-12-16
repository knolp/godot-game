class_name IcelandRides
extends Node3D
## Iceland's vehicles that aren't cars (the Super Jeeps and the bus are the car fleet's, the coast
## guard's helicopter and the glacier snowmobile main's): trillas moored at the village piers,
## Húsavík's whale-watching boat and the humpbacks out in Skjálfandi, the amphibious boat among
## the icebergs on Jökulsárlón, the riding horses and the sheep round-up, the Norröna. Everything
## you board here has the shared vehicle interface (near, enter, leave, fly, key, hint, camera),
## so main treats it like the boats and the snowmobile.

var main: Node
var L: IcelandLand
var col: CityCollision
var rides: Array = []          # what you board with F
var whales: Array = []         # {node, spout, pos: Vector2, yaw, state, t, breaths, pivot_y, theta}
var bay: Array = []            # open water in Skjálfandi the whales roam
var whale_seen_t := 0.0
var rettir: Rettir
var norrona: Norrona
var _rng := RandomNumberGenerator.new()

func setup(m: Node) -> void:
	main = m
	L = m.iceland
	col = m.col
	_rng.seed = 354
	# trillas at three villages' piers, and the whale boat at Húsavík's
	var moor := {"Grindavík": ["trilla_blue", 1.0, "trilla", "Sæbjörg GK"], "Ólafsvík": ["trilla_red", 1.0, "trilla", "Bárður SH"],
		"Djúpivogur": ["trilla_blue", 1.0, "trilla", "Búlandstindur SU"], "Húsavík": ["whaleboat", 1.9, "whaleboat", "Skjálfandi"]}
	for f in L.D.features:
		if f.k != "pier": continue
		var town := _town_at(Vector2(f.x, f.z))
		if not moor.has(town): continue
		var spec: Array = moor[town]
		var b := _moor(Vector2(f.x, f.z), float(f.yaw), float(f.len), spec)
		if b: moor.erase(town)
	_whales()
	_amphibian()
	_horses()
	_norrona()

func _town_at(p: Vector2) -> String:
	var best := ""
	var bd := INF
	for t in L.D.towns:
		var d := p.distance_to(Vector2(t[1], t[2]))
		if d < bd: bd = d; best = t[0]
	return best

## A boat alongside the pier at p (pointing out along angle a, ln long), on whichever side has the
## water for her.
func _moor(p: Vector2, a: float, ln: float, spec: Array) -> Boat:
	var u := Vector2(cos(a), sin(a))
	var n := Vector2(-u.y, u.x)
	var k: float = spec[1]
	var half_b := 1.45 * k
	var spots := []
	for clear in [true, false]:          # (clear of the harbour's own boats if there's a way)
		for f in [0.55, 0.75, 0.9, 0.65, 0.45, 0.82, 0.35, 0.95, 0.25, 0.6, 0.7, 0.5, 0.4, 0.3]:
			for side in [1.0, -1.0]: spots.append([f, side, clear])
	for spot in spots:
		var side: float = spot[1]
		var c: Vector2 = p + u * ln * float(spot[0]) + n * side * (3.0 + half_b + 0.5)
		var ok := true
		for o in [u * 4.0 * k, -u * 4.0 * k, n * side * half_b, Vector2.ZERO]:
			var q: Vector2 = c + o
			if City.land_y(q.x, q.y) > City.WATER_Y - 0.9 * k * 0.6 - 0.2 or col.hits(q.x, q.y, City.WATER_Y - 1.0, 0.2): ok = false
		# (clear of the harbour's own boats lying there)
		if spot[2]:
			for f2 in L.D.features:
				if f2.k == "boat" and c.distance_to(Vector2(f2.x, f2.z)) < 4.0 * k + 5.0: ok = false
		if not ok: continue
		var b := Boat.new()
		add_child(b)
		b.setup_model(col, Transform3D(Basis(Vector3.UP, atan2(u.x, u.y)), Vector3(c.x, City.WATER_Y, c.y)), spec[0], k, spec[2], spec[3])
		b.toast.connect(main.hud.show_toast)
		rides.append(b)
		# (where the only berth with the water for her was taken by one of the harbour's own boats,
		# that one has gone out fishing)
		var gone := 0
		for mi in L.root.get_children():
			if not (mi is MultiMeshInstance3D and String(mi.get_meta("model", "")).begins_with("fishing_boat")): continue
			var mm: MultiMesh = (mi as MultiMeshInstance3D).multimesh
			for i in mm.instance_count:
				var o := mm.get_instance_transform(i).origin
				if Vector2(o.x, o.z).distance_to(c) < 4.0 * k + 5.0:
					mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), o - Vector3(0, 60, 0)))
					gone += 1
		print("  %s %s at (%.0f, %.0f)%s" % [spec[2], spec[3], c.x, c.y, (", %d harbour boat(s) moved off for her" % gone) if gone else ""])
		return b
	return null

## The riding horses: Glói by Hella (horse country), and Skjóni by the réttir in Skagafjörður,
## where the sheep want bringing down off the heath.
func _horses() -> void:
	var glaumbaer := Vector2.INF
	var hella := Vector2.INF
	for f in L.D.features:
		if f.k == "glaumbaer": glaumbaer = Vector2(f.x, f.z)
	for t in L.D.towns:
		if t[0] == "Hella": hella = Vector2(t[1], t[2])
	if glaumbaer != Vector2.INF:
		rettir = Rettir.new()
		add_child(rettir)
		if rettir.setup(main, glaumbaer):
			var side := Vector2(-rettir.gate_dir.y, rettir.gate_dir.x)
			_horse(rettir.c - rettir.gate_dir * 4.0 + side * (Rettir.OUTER + 9.0), atan2(rettir.gate_dir.x, rettir.gate_dir.y), "riding_horse_grey", "Skjóni")
		else:
			rettir.queue_free()
			rettir = null
	if hella != Vector2.INF:
		_horse(hella + Vector2(70, -40), 0.6, "riding_horse_chestnut", "Glói")

func _horse(near: Vector2, yaw: float, glb: String, nm: String) -> void:
	# (on open, level grass near there: room to ride off whichever way)
	var q := Vector2.INF
	for r in range(0, 160, 8):
		for k in maxi(1, r / 4):
			var c: Vector2 = near + Vector2.from_angle(TAU * k / maxi(1, r / 4)) * r
			if not L.contains(c.x, c.y) or not is_nan(City.water_surface(c.x, c.y)) or L.mask_at(c.x, c.y) & NorwayLand.M_ROAD: continue
			var ok := true
			for a in 8:
				var e := c + Vector2.from_angle(TAU * a / 8.0) * 6.0
				if absf(City.ground_y(e.x, e.y) - City.ground_y(c.x, c.y)) > 0.6 or col.hits(e.x, e.y, City.ground_y(e.x, e.y) + 1.0, 1.0): ok = false
			if ok:
				q = c
				break
		if q != Vector2.INF: break
	if q == Vector2.INF: return
	var h := Horse.new()
	add_child(h)
	h.setup(col, Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, City.ground_y(q.x, q.y), q.y)), glb, nm)
	h.toast.connect(main.hud.show_toast)
	h.show = OS.get_cmdline_user_args().has("--horseshow")
	rides.append(h)
	print("  horse %s at (%.0f, %.0f)" % [nm, q.x, q.y])

## The Norröna, between Skagen and Seyðisfjörður: alongside the pier in the fjord, and off the
## shore by Skagen's harbour.
func _norrona() -> void:
	var dk: DenmarkLand = main.denmark
	if dk == null or not dk.ok: return
	var ska := _berth_near(Vector2(-5565, 397), "Skagen")
	# (Seyðisfjörður's own pier is up a fjord too narrow and shoal for her: she lies at its mouth)
	var sey := _berth_near(Vector2(-3845, -3770), "Seyðisfjörður")
	if sey.is_empty() or ska.is_empty():
		print("  Norröna: no berth (%s, %s)" % [not ska.is_empty(), not sey.is_empty()])
		return
	for port in [ska, sey]: _jetty(port)
	norrona = Norrona.new()
	add_child(norrona)
	norrona.setup(ska, sey)
	if not norrona.ok:
		norrona.queue_free()
		norrona = null
		return
	norrona.toast.connect(main.hud.show_toast)
	rides.append(norrona)

## A concrete jetty from the shore out to the berth's side, its deck walkable, bollards along it;
## the gangway point (where you board) at its end.
func _jetty(port: Dictionary) -> void:
	var shore: Vector2 = port.shore
	var berth: Vector2 = port.berth
	var u := (berth - shore).normalized()
	var n := u.orthogonal()
	var end := berth - u * (Norrona.BEAM * 0.5 + 1.2)
	var start := shore - u * 4.0
	var y := maxf(City.ground_y(start.x, start.y), 1.2) + 0.1
	var ln := start.distance_to(end)
	var mid := (start + end) * 0.5
	var con := Supercar._mat(Color(0.62, 0.61, 0.58), 0.9)
	# (its deck is walkable ground in whichever country it's built in)
	var land: NorwayLand = main.denmark if main.denmark and main.denmark.contains(shore.x, shore.y) else L
	var body := Supercar._box(self, Vector3(8.0, y - City.WATER_Y + 3.0, ln), Vector3(mid.x, (y + City.WATER_Y - 3.0) * 0.5, mid.y), con)
	body.rotation.y = atan2(u.x, u.y)
	City.vis(body, 2500.0)
	var dark := Supercar._mat(Color(0.12, 0.12, 0.13), 0.7)
	var s2 := 2.0
	while s2 < ln:
		var q := start + u * s2
		for sd: float in [-1.0, 1.0]:
			var b := q + n * 3.6 * sd
			var bo := Supercar._box(self, Vector3(0.36, 0.5, 0.36), Vector3(b.x, y + 0.25, b.y), dark)
			City.vis(bo, 600.0)
		land.decks.append([q.x - 4.2, q.y - 4.2, q.x + 4.2, q.y + 4.2, y])
		s2 += 4.0
	land.decks.append([end.x - 4.2, end.y - 4.2, end.x + 4.2, end.y + 4.2, y])
	port.gang = end

## A berth for a big ship near p: water ~13 m off a straight piece of shore, clear along her length;
## the gangway onto the shore beside her.
func _berth_near(p: Vector2, name_s: String) -> Dictionary:
	var best := {}
	var bd := INF
	for r in range(20, 400, 10):
		for k in 36:
			var q := p + Vector2.from_angle(TAU * k / 36.0) * r
			if City.land_y(q.x, q.y) > City.WATER_Y - 1.2: continue
			# the nearest land, and which way
			var dl := INF
			var dir := Vector2.ZERO
			for a in 24:
				var d := Vector2.from_angle(TAU * a / 24.0)
				for e in range(4, 40, 2):
					var w := q + d * e
					if City.land_y(w.x, w.y) > City.WATER_Y + 0.3:
						if e < dl: dl = e; dir = d
						break
			if dl < 9.0 or dl > 30.0: continue
			var along := dir.orthogonal()
			var clear := true
			for t in range(-48, 49, 8):
				for o: float in [-Norrona.BEAM * 0.5 - 1.0, Norrona.BEAM * 0.5 + 1.0]:
					var w := q + along * t + dir * o * -1.0 * (1.0 if o > 0.0 else 0.6)
					if City.land_y(w.x, w.y) > City.WATER_Y - 0.4: clear = false
			if not clear: continue
			if r < bd:
				bd = r
				best = {"name": name_s, "berth": q, "yaw": atan2(along.x, along.y), "gang": q + dir * (dl + 3.0), "shore": q + dir * (dl + 1.0)}
		if not best.is_empty(): break
	return best

## The amphibious boat: on the beach at Jökulsárlón, nose to the lagoon.
func _amphibian() -> void:
	var lag := Vector2.INF
	for f in L.D.features:
		if f.k == "jokulsarlon": lag = Vector2(f.x, f.z)
	if lag == Vector2.INF: return
	for r in range(40, 260, 10):
		for k in 24:
			var a := TAU * k / 24.0
			var q := lag + Vector2(cos(a), sin(a)) * r
			if not is_nan(City.water_surface(q.x, q.y)) or not City.in_world(q.x, q.y, 1.0): continue
			if City.ground_y(q.x, q.y) > 8.0 or col.hits(q.x, q.y, City.ground_y(q.x, q.y) + 0.5, 6.0): continue
			# (on the beach, off the Ring Road and its bridge)
			var on_road := false
			for e in 12:
				var w := q + Vector2.from_angle(TAU * e / 12.0) * 6.0
				if L.mask_at(w.x, w.y) & NorwayLand.M_ROAD or L.bridge_y(w.x, w.y) > -90.0: on_road = true
			for e in 16:
				var w := q + Vector2.from_angle(TAU * e / 16.0) * 30.0
				if L.bridge_y(w.x, w.y) > -90.0: on_road = true
			if on_road: continue
			# a way down into the water: deep enough to float a few metres on, open water ahead
			# (no berg in the way of its first run), the bank gentle
			var d := Vector2.ZERO
			for e in 16:
				var dd := Vector2.from_angle(TAU * e / 16.0)
				var wq := q + dd * 22.0
				if City.water_depth(wq.x, wq.y) < 1.6: continue
				if absf(City.ground_y(q.x + dd.x * 8.0, q.y + dd.y * 8.0) - City.ground_y(q.x, q.y)) > 2.5: continue
				var open := true
				for e2 in range(8, 40, 4):
					var w2 := q + dd * e2
					if col.hits(w2.x, w2.y, City.WATER_Y - 1.0, 1.6): open = false
				if open:
					d = dd
					break
			if d == Vector2.ZERO: continue
			var am := Amphibian.new()
			add_child(am)
			am.setup(col, Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(q.x, 0.0, q.y)))
			am.toast.connect(main.hud.show_toast)
			rides.append(am)
			print("  amphibious boat at (%.0f, %.0f) on Jökulsárlón's shore" % [q.x, q.y])
			return

# ---------- the shared interface, for main ----------
func near(p: Vector3):
	for r in rides:
		if r.near(p): return r
	return null

func board_hint(p: Vector3) -> String:
	if norrona:
		for i in 2:
			var g: Vector2 = norrona.ports[i].gang
			if Vector2(p.x, p.z).distance_to(g) < 60.0 and not norrona.near(p): return norrona.quay_status(i)
	for r in rides:
		if r.near(p): return "Press F to board %s." % (r.board_name() if r.has_method("board_name") else (r.title_s if r is Boat else "it"))
	return ""

func fly(dt: float, cam_p: Vector3) -> void:
	for r in rides:
		if r == norrona or r.get("occupied") or Vector2(r.global_position.x - cam_p.x, r.global_position.z - cam_p.z).length() < 1500.0:
			r.fly(dt)
	_whale_step(dt, cam_p)
	if rettir:
		# the sheep run from riders, and from you on foot
		var threats := []
		var riding := false
		for r in rides:
			if r is Horse and (r.occupied or r.bot != Vector2.INF):
				threats.append(Vector2(r.global_position.x, r.global_position.z))
				riding = riding or r.occupied
		if main.driving == null and not main.flying:
			threats.append(Vector2(main.player.x, main.player.z))
		rettir.update(dt, threats, cam_p, riding)

# ---------- the humpbacks in Skjálfandi ----------
func _whales() -> void:
	var hus := Vector2.INF
	for t in L.D.towns:
		if t[0] == "Húsavík": hus = Vector2(t[1], t[2])
	if hus == Vector2.INF: return
	# the open water off the town: deep enough, out of the harbour
	for r in range(160, 900, 40):
		for k in 36:
			var q := hus + Vector2(cos(TAU * k / 36.0), sin(TAU * k / 36.0)) * r
			if L.contains(q.x, q.y) and L.sd(q.x, q.y) < -45.0: bay.append(q)
	if bay.size() < 6: return
	var mesh := ModelLib.asset("res://assets/models/iceland/humpback.glb")
	for i in 3:
		var node := Node3D.new()
		add_child(node)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = ModelLib.asset_mat()
		node.add_child(mi)
		City.vis(mi, 1800.0)
		var spout := _spout()
		add_child(spout)
		var q: Vector2 = bay[_rng.randi() % bay.size()]
		whales.append({"node": node, "mi": mi, "spout": spout, "pos": q, "yaw": _rng.randf() * TAU, "state": "deep", "t": 4.0 + i * 9.0,
			"breaths": 0, "breach": false, "seen": false})
	print("  humpbacks: %d in Skjálfandi, %d spots of open water" % [whales.size(), bay.size()])

## The blow: a column of mist that rises 4 m and drifts off.
func _spout() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 2.2
	p.one_shot = true
	p.explosiveness = 0.85
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 9.0
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 8.5
	p.gravity = Vector3(0.6, -2.2, 0)
	p.damping_min = 1.5
	p.damping_max = 2.5
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.6
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.65))
	g.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.6, 0.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = IsBuild.puff()
	q.material = m
	p.mesh = q
	return p

## Each whale: a few breaths at the surface (the back rolling up, the blow), the arch and the
## terminal dive with the flukes lifting clear, a minute or so down, and up again somewhere else;
## now and then it comes up in a breach, the whole 13 m out of the water.
const PIVOT := Vector3(0, 2.0, 0)          # (its middle, over the model's base)
func _whale_step(dt: float, cam_p: Vector3) -> void:
	whale_seen_t -= dt
	for w in whales:
		w.t -= dt
		var y := City.WATER_Y - 2.6
		var theta := 0.0
		var speed := 1.6
		match w.state:
			"surface":
				# a breath every 10 s: up so the back and the blowhole break the water, then down a little
				var ph := fmod(w.t, 10.0) / 10.0
				var rise := maxf(0.0, sin(ph * PI))
				y = City.WATER_Y - 2.95 + rise * 0.75
				theta = -0.04 + 0.08 * cos(ph * TAU)
				if ph > 0.45 and ph < 0.5 and not w.get("blown", false):
					w.blown = true
					var sp: CPUParticles3D = w.spout
					sp.global_position = (w.node as Node3D).global_transform * Vector3(0, 2.9, 3.8)
					sp.restart()
					sp.emitting = true
				if ph < 0.4: w.blown = false
				if w.t <= 0.0:
					w.breaths -= 1
					if w.breaths <= 0:
						w.state = "dive"; w.t = 7.0
					else:
						w.t = 10.0
			"dive":
				# arch over, nose down; the flukes come up, hang dripping, and slide under
				var k: float = 1.0 - w.t / 7.0
				theta = smoothstep(0.0, 0.75, k) * 1.35
				y = City.WATER_Y - 2.4 - smoothstep(0.45, 1.0, k) * 9.0
				speed = 2.4
				if k > 0.55: _sighting(w, cam_p, "fluke")
				if w.t <= 0.0:
					w.state = "deep"; w.t = 35.0 + _rng.randf() * 30.0
					w.seen = false
			"deep":
				y = City.WATER_Y - 25.0
				speed = 0.0
				if w.t <= 0.0:
					# up somewhere else in the bay, heading on
					var q: Vector2 = bay[_rng.randi() % bay.size()]
					w.pos = q
					w.yaw = _rng.randf() * TAU
					w.breach = _rng.randf() < 0.18
					if w.breach:
						w.state = "breach"; w.t = 4.5
					else:
						w.state = "surface"; w.t = 10.0; w.breaths = 3 + _rng.randi() % 3
			"breach":
				# up out of the water nose first, the turn, the crash on its side
				var k: float = 1.0 - w.t / 4.5
				var arc := sin(clampf(k / 0.8, 0.0, 1.0) * PI)
				y = City.WATER_Y - 9.0 + arc * 13.0
				theta = lerpf(-1.25, 0.6, k)
				speed = 3.0
				if k > 0.15: _sighting(w, cam_p, "breach")
				if w.t <= 0.0:
					var sp: CPUParticles3D = w.spout
					sp.global_position = Vector3(w.pos.x, City.WATER_Y, w.pos.y)
					sp.restart()
					sp.emitting = true
					w.state = "surface"; w.t = 10.0; w.breaths = 2
		# swim on, turning gently away from the shore
		var f := Vector2(sin(w.yaw), cos(w.yaw))
		var ahead: Vector2 = w.pos + f * 60.0
		if L.sd(ahead.x, ahead.y) > -30.0: w.yaw += dt * 0.35
		w.pos += f * speed * dt
		var node: Node3D = w.node
		var roll := sin(Time.get_ticks_msec() * 0.0004 + w.yaw) * 0.05 if w.state == "surface" else (0.9 * clampf((1.0 - w.t / 4.5) * 2.0 - 1.0, 0.0, 1.0) if w.state == "breach" else 0.0)
		node.global_transform = Transform3D(Basis(Vector3.UP, w.yaw), Vector3(w.pos.x, y, w.pos.y)) \
			* Transform3D(Basis.IDENTITY, PIVOT) * Transform3D(Basis(Vector3.RIGHT, theta) * Basis(Vector3.BACK, roll), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -PIVOT)
		node.visible = w.state != "deep"

## You see it from a boat (or the shore) nearby: say so, once per show.
func _sighting(w: Dictionary, cam_p: Vector3, what: String) -> void:
	if w.seen: return
	var p: Vector2 = w.pos
	var d := Vector2(cam_p.x, cam_p.z).distance_to(p)
	if d > 400.0 or whale_seen_t > 0.0: return
	w.seen = true
	whale_seen_t = 6.0
	main.hud.show_toast(("Hnúfubakur! A humpback's flukes, %d m off" if what == "fluke" else "A breach! The whole humpback clear of the water, %d m off") % roundi(d))

class_name Wildlife
extends Node3D
## Game in the woods and fields, for the rifle: moose in the deep forests of Småland and
## Lapland, roe deer along forest edges in Småland and Skåne, wild boar in sounders in the Skåne
## woods, hares out on open ground.
##
## They graze and wander about their patch, and they notice you:
##  - by ear: running carries 140 m, walking 50 m, creeping crouched (C) 18 m; standing still,
##    nothing. A car or anything flying, much further. A shot, half a kilometre.
##  - by eye: moving in the open inside 110 m, in front of them, or standing tall close by.
##  - by nose: if the wind carries from you to them, inside 160 m they're gone. Hunt into the wind.
## Noticed, they stop and stare for a few seconds (the moment for a shot); pushed further, they
## run, away from you, for a hundred metres or more.
##
## Where the bullet goes matters: through the heart and lungs (just behind the shoulder, low)
## the animal runs a short way and falls; head or neck, it drops where it stands; a gut or leg
## shot wounds it, it runs far and lies up, leaving a blood trail on the ground you can follow,
## and you have to find it and finish it. Walk up to a fallen animal and press F to field-dress
## it: meat (sold by the kilo at the shop) and, from a moose bull, a roe buck or a boar, a trophy
## for the cabin wall. Every animal taken goes in your game log with the distance of the shot.

signal toast(text: String)
signal taken(info: Dictionary)          # field-dressed: {sp, name, kg, trophy, d}
signal killed(info: Dictionary)          # fell: {sp, zone, d, clean}

## Species: name, speeds (walk, flee), senses k, meat kg range, size, trophy chance
const SPECIES := {
	"moose": {"name": "Älg (moose)", "walk": 1.1, "flee": 9.0, "meat": [140.0, 230.0], "s": 1.0, "male": 0.5, "xp": 60},
	"roe": {"name": "Rådjur (roe deer)", "walk": 1.0, "flee": 12.0, "meat": [10.0, 18.0], "s": 1.0, "male": 0.5, "xp": 35},
	"boar": {"name": "Vildsvin (wild boar)", "walk": 0.9, "flee": 8.0, "meat": [30.0, 80.0], "s": 1.0, "male": 0.4, "xp": 40},
	"hare": {"name": "Hare", "walk": 0.8, "flee": 11.0, "meat": [2.0, 3.2], "s": 1.0, "male": 0.0, "xp": 15},
}
## Hit zones in the animal's own frame (+Z forward), metres at scale 1: [zone, centre, radii]
const ZONES := {
	"moose": [["head", Vector3(0, 1.95, 1.5), Vector3(0.22, 0.28, 0.4)], ["neck", Vector3(0, 1.72, 1.05), Vector3(0.22, 0.28, 0.32)],
		["vitals", Vector3(0, 1.32, 0.55), Vector3(0.3, 0.32, 0.32)], ["body", Vector3(0, 1.45, -0.05), Vector3(0.45, 0.5, 1.2)],
		["leg", Vector3(0, 0.55, 0.0), Vector3(0.38, 0.55, 0.9)]],
	"roe": [["head", Vector3(0, 0.98, 0.68), Vector3(0.08, 0.1, 0.14)], ["neck", Vector3(0, 0.85, 0.48), Vector3(0.08, 0.13, 0.12)],
		["vitals", Vector3(0, 0.6, 0.25), Vector3(0.11, 0.12, 0.12)], ["body", Vector3(0, 0.65, 0.0), Vector3(0.16, 0.2, 0.46)],
		["leg", Vector3(0, 0.25, 0.0), Vector3(0.14, 0.25, 0.4)]],
	"boar": [["head", Vector3(0, 0.5, 0.88), Vector3(0.15, 0.18, 0.25)], ["neck", Vector3(0, 0.58, 0.58), Vector3(0.2, 0.22, 0.12)],
		["vitals", Vector3(0, 0.47, 0.32), Vector3(0.17, 0.17, 0.16)], ["body", Vector3(0, 0.55, -0.05), Vector3(0.26, 0.32, 0.65)],
		["leg", Vector3(0, 0.15, 0.0), Vector3(0.22, 0.15, 0.5)]],
	"hare": [["head", Vector3(0, 0.3, 0.26), Vector3(0.05, 0.06, 0.08)], ["vitals", Vector3(0, 0.22, 0.04), Vector3(0.09, 0.11, 0.2)],
		["leg", Vector3(0, 0.07, 0.0), Vector3(0.08, 0.07, 0.18)]],
}
const LETHAL := {"head": 5, "neck": 4, "vitals": 3, "body": 2, "leg": 1}

enum { GRAZE, WALK, ALERT, FLEE, WOUNDED, BEDDED, DEATHRUN, FALLING, DEAD, GONE }

var animals: Array = []
var col: CityCollision
var R := Rng.new(1847)
var meshes := {}
var antler_cache := {}
var blood: Array = []          # [node, age]
var _sense_t := 0.0
var _player := Vector3.ZERO
var _noise := 0.0              # how far the player can be heard right now (m)
var _moving := 0.0
var _crouch := false
var mat: StandardMaterial3D
var frozen := false
var elevated := false           # the player's up a hunting tower: their scent carries over, and they're hard to make out             # (dev pictures) nobody moves

func setup(collision: CityCollision) -> void:
	col = collision
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	for sp in SPECIES:
		var m: ArrayMesh = call("_mesh_" + sp)
		m.surface_set_material(0, mat)
		meshes[sp] = m
	var n := 0
	n += _spawn("moose", Rect2(-1300, 420, 1250, 720), 7, [1, 3], Callable(self, "_ok_forest"))
	n += _spawn("moose", Rect2(-850, -1650, 2100, 900), 5, [1, 2], Callable(self, "_ok_north"))
	n += _spawn("roe", Rect2(-1300, 420, 1600, 1200), 7, [1, 3], Callable(self, "_ok_edge"))
	n += _spawn("roe", Rect2(-1350, 2080, 2550, 800), 5, [1, 3], Callable(self, "_ok_edge"))
	n += _spawn("boar", Rect2(-1350, 2080, 2550, 800), 4, [3, 6], Callable(self, "_ok_wood"))
	n += _spawn("boar", Rect2(-1300, 420, 1250, 700), 2, [3, 5], Callable(self, "_ok_wood"))
	n += _spawn("hare", Rect2(-1350, 420, 2600, 2400), 16, [1, 1], Callable(self, "_ok_open"))
	n += _spawn("hare", Rect2(-850, -2500, 2100, 900), 6, [1, 1], Callable(self, "_ok_north"))
	print("  wildlife: %d animals" % n)

# ---------- where they live ----------
func _base_ok(x: float, z: float) -> bool:
	if not City.in_world(x, z, 2.0): return false
	if City.ground_y(x, z) < 1.2: return false
	if Racetrack.inside(x, z, 40.0): return false
	for R2 in [City.south, City.north, City.norway]:
		if R2 != null and R2.contains(x, z):
			if R2.mask_at(x, z) & R2.M_ROAD: return false
			if R2 is NorwayLand and not R2.lake_at(x, z).is_empty(): return false
	if City.south and City.south.town and City.south.town.inside(x, z, 120.0): return false
	return not col.hits(x, z, City.ground_y(x, z) + 0.3, 1.5)

func _ok_forest(x: float, z: float) -> bool: return World.forest(x, z) > 0.55 and _base_ok(x, z)
func _ok_wood(x: float, z: float) -> bool: return World.forest(x, z) > 0.35 and _base_ok(x, z)
func _ok_edge(x: float, z: float) -> bool: return World.forest(x, z) > 0.15 and World.forest(x, z) < 0.7 and _base_ok(x, z)
func _ok_open(x: float, z: float) -> bool: return World.forest(x, z) < 0.3 and _base_ok(x, z)
func _ok_north(x: float, z: float) -> bool:
	return City.north != null and City.north.contains(x, z) and City.north.lake_q(x, z) > 1.2 and not (City.north.mask_at(x, z) & (NorthLand.M_ROAD | NorthLand.M_PAD)) \
		and City.in_world(x, z, 2.0) and not col.hits(x, z, City.ground_y(x, z) + 0.3, 1.5)

func _spawn(sp: String, r: Rect2, groups: int, size: Array, ok: Callable) -> int:
	var made := 0
	var homes: Array[Vector2] = []
	for tries in 500:
		if homes.size() >= groups: break
		var c := r.position + Vector2(R.next() * r.size.x, R.next() * r.size.y)
		if not ok.call(c.x, c.y): continue
		var far := true
		for h in homes:
			if h.distance_to(c) < 260.0: far = false
		if not far: continue
		homes.append(c)
		var n: int = size[0] + int(R.next() * (size[1] - size[0] + 1))
		for k in n:
			var q := c + Vector2.from_angle(R.next() * TAU) * (1.0 + R.next() * 12.0)
			if not ok.call(q.x, q.y): q = c
			animals.append(_make(sp, c, q))
			made += 1
	return made

func _make(sp: String, home: Vector2, q: Vector2) -> Dictionary:
	var spec: Dictionary = SPECIES[sp]
	var male: bool = R.next() < spec.male
	var s := 0.88 + R.next() * 0.24
	var node := MeshInstance3D.new()
	node.mesh = meshes[sp]
	node.visibility_range_end = 900.0
	add_child(node)
	var pts := 0
	if male and sp == "moose": pts = 4 + int(R.next() * 13)
	if male and sp == "roe": pts = 2 + 2 * int(R.next() * 2.6)     # a 2-, 4- or 6-pointer
	var tusk := 0.0
	if male and sp == "boar": tusk = 12.0 + R.next() * 14.0
	if tusk > 0.0:
		var tg := GeoBuilder.new()
		var ivory := Color(0.92, 0.88, 0.78)
		var tl := tusk / 100.0
		for sx in [-1.0, 1.0]:
			_b(tg, Vector3(sx * 0.07, 0.36, 1.0), Vector3(sx * 0.1, 0.39, 1.0 + tl * 0.6), ivory)
			_b(tg, Vector3(sx * 0.075, 0.38, 0.98 + tl * 0.5), Vector3(sx * 0.1, 0.38 + tl * 0.7, 1.0 + tl * 0.65), ivory)
		var tm := MeshInstance3D.new()
		tm.mesh = tg.to_mesh()
		tm.material_override = mat
		node.add_child(tm)
	if pts > 0:
		var ant := MeshInstance3D.new()
		ant.mesh = antler_mesh(sp, pts)
		ant.material_override = mat
		node.add_child(ant)
	var a := {"node": node, "sp": sp, "home": home, "pos": Vector3(q.x, City.ground_y(q.x, q.y), q.y), "yaw": R.next() * TAU, "s": s,
		"male": male, "pts": pts, "tusk": tusk, "goal": q, "t": R.next() * 8.0, "state": GRAZE, "fall": 0.0, "wound": "",
		"bleed": 0.0, "threat": Vector3.ZERO, "hp": 1, "shot_d": 0.0, "away": 0.0}
	_place(a)
	return a

func _place(a: Dictionary) -> void:
	var b := Basis(Vector3.UP, a.yaw)
	if a.state in [FALLING, DEAD]:
		b = b * Basis(Vector3.BACK, a.fall * PI * 0.5)
	elif a.state == BEDDED:
		b = b
	var lift := 0.0
	if a.state == BEDDED: lift = -0.35 * (ZONES[a.sp][-2][1] as Vector3).y if a.sp != "hare" else -0.05
	(a.node as Node3D).transform = Transform3D(b.scaled(Vector3.ONE * a.s), a.pos + Vector3(0, lift + (a.fall * 0.15 * a.s if a.state in [FALLING, DEAD] else 0.0), 0))

# ---------- what the bullet (and the rangefinder) sees ----------
## The segment a..b against every animal's zones: the first animal it enters, with the most
## lethal zone it passes through inside it (a bullet goes on through flesh). {} if none.
func hit(a: Vector3, b: Vector3) -> Dictionary:
	var best := {}
	var mid := (a + b) * 0.5
	var half := a.distance_to(b) * 0.5 + 4.0
	for an in animals:
		if an.state == GONE: continue
		if (an.pos as Vector3).distance_to(mid) > half: continue
		var xf: Transform3D = (an.node as Node3D).global_transform.affine_inverse()
		var la := xf * a
		var lb := xf * b
		var first := INF
		var zone := ""
		for z in ZONES[an.sp]:
			var t := _seg_ellipsoid(la, lb, z[1], z[2])
			if t >= 0.0:
				first = minf(first, t)
				if zone == "" or LETHAL[z[0]] > LETHAL[zone]: zone = z[0]
		if zone != "" and (best.is_empty() or first < best.t):
			best = {"t": first, "kind": "animal", "animal": an, "zone": zone}
	return best

static func _seg_ellipsoid(a: Vector3, b: Vector3, c: Vector3, r: Vector3) -> float:
	var p := (a - c) / r
	var d := (b - a) / r
	var A := d.dot(d)
	var B := 2.0 * p.dot(d)
	var C := p.dot(p) - 1.0
	if C < 0.0: return 0.0
	var disc := B * B - 4.0 * A * C
	if disc < 0.0 or A < 1e-9: return -1.0
	var t := (-B - sqrt(disc)) / (2.0 * A)
	return t if t >= 0.0 and t <= 1.0 else -1.0

## A bullet struck: what happens to the animal.
func struck(r: Dictionary, shooter: Vector3) -> void:
	var an: Dictionary = r.animal
	var zone: String = r.zone
	an.threat = shooter
	an.shot_d = r.dist
	var already: bool = an.state in [WOUNDED, BEDDED, DEATHRUN]
	if an.state in [DEAD, FALLING]: return
	if zone in ["head", "neck"] or an.sp == "hare" or (already and zone != "leg"):
		_fall(an, zone, true)
	elif zone == "vitals":
		an.state = DEATHRUN
		an.t = 1.5 + R.next() * 4.0     # 15-60 m at a run
		an.goal = _away(an, shooter, 60.0)
		an.wound = zone
	else:
		an.state = WOUNDED
		an.wound = zone
		an.t = 20.0 + R.next() * 15.0
		an.goal = _away(an, shooter, 350.0)
		toast.emit("Hit, but not cleanly: it's running. Follow the blood.")

func _fall(an: Dictionary, zone: String, instant: bool) -> void:
	an.state = FALLING
	an.fall = 0.0
	an.wound = zone
	killed.emit({"sp": an.sp, "zone": zone, "d": an.shot_d, "clean": zone in ["head", "neck", "vitals"]})

func _away(an: Dictionary, from: Vector3, d: float) -> Vector2:
	var dir := Vector2(an.pos.x - from.x, an.pos.z - from.z).normalized()
	if dir == Vector2.ZERO: dir = Vector2.from_angle(R.next() * TAU)
	return Vector2(an.pos.x, an.pos.z) + dir.rotated((R.next() - 0.5) * 0.8) * d

## A shot was fired at p: everything within earshot runs.
func heard_shot(p: Vector3) -> void:
	for an in animals:
		if an.state in [GRAZE, WALK, ALERT] and (an.pos as Vector3).distance_to(p) < 480.0:
			_flee(an, p)

func _flee(an: Dictionary, from: Vector3) -> void:
	an.state = FLEE
	an.threat = from
	an.t = 8.0 + R.next() * 6.0
	an.goal = _away(an, from, 160.0 + R.next() * 80.0)

# ---------- every frame ----------
## p: you; noise_m: how far you can be heard; moving: your speed; crouch: crouching.
func update(dt: float, p: Vector3, noise_m: float, moving: float, crouch: bool) -> void:
	if frozen: return
	_player = p
	_noise = noise_m
	_moving = moving
	_crouch = crouch
	_sense_t -= dt
	var sense := _sense_t <= 0.0
	if sense: _sense_t = 0.25
	var w := Wind.at(p.x, p.z)
	for an in animals:
		var pos: Vector3 = an.pos
		var d := Vector2(pos.x - p.x, pos.z - p.z).length()
		if an.state == GONE:
			an.away -= dt
			if an.away <= 0.0 and d > 400.0:
				_respawn(an)
			continue
		if d > 900.0 and an.state in [GRAZE, WALK]: continue
		if sense and an.state in [GRAZE, WALK, ALERT]: _senses(an, d, w)
		var spec: Dictionary = SPECIES[an.sp]
		match an.state:
			GRAZE:
				an.t -= dt
				if an.t <= 0.0:
					an.state = WALK
					an.goal = (an.home as Vector2) + Vector2.from_angle(R.next() * TAU) * R.next() * 40.0
					an.t = 20.0
			WALK:
				an.t -= dt
				if not _go(an, an.goal, spec.walk, dt) or an.t <= 0.0:
					an.state = GRAZE
					an.t = 5.0 + R.next() * 14.0
			ALERT:
				an.t -= dt
				var to: Vector3 = an.threat - pos
				an.yaw = lerp_angle(an.yaw, atan2(to.x, to.z), minf(1.0, dt * 3.0))
				if an.t <= 0.0:
					an.state = GRAZE
					an.t = 3.0
			FLEE:
				an.t -= dt
				if not _go(an, an.goal, spec.flee, dt) or an.t <= 0.0:
					an.state = ALERT
					an.t = 3.0 + R.next() * 3.0
					an.home = Vector2(an.pos.x, an.pos.z)
			WOUNDED:
				an.t -= dt
				_bleed(an, dt)
				var sp: float = spec.flee * (0.5 if an.wound == "leg" else 0.75)
				if not _go(an, an.goal, sp, dt) or an.t <= 0.0:
					an.state = BEDDED
					an.t = 0.0
			BEDDED:
				_bleed(an, dt * 0.1)
				# it lies up; come within 35 m walking (not creeping) and it gets up and goes again
				if d < 35.0 and _moving > 1.5 and not _crouch:
					an.state = WOUNDED
					an.t = 10.0
					an.goal = _away(an, p, 150.0)
			DEATHRUN:
				an.t -= dt
				_bleed(an, dt)
				if not _go(an, an.goal, spec.flee, dt) or an.t <= 0.0:
					_fall(an, "vitals", false)
			FALLING:
				an.fall = minf(1.0, an.fall + dt * 1.6)
				if an.fall >= 1.0: an.state = DEAD
		_place(an)
	for bl in blood.duplicate():
		bl[1] += dt
		if bl[1] > 600.0:
			(bl[0] as Node).queue_free()
			blood.erase(bl)

func _senses(an: Dictionary, d: float, w: Vector3) -> void:
	var pos: Vector3 = an.pos
	var heard := d < _noise
	var to_me := Vector2(_player.x - pos.x, _player.z - pos.z)
	var facing := Vector2(sin(an.yaw), cos(an.yaw))
	var seen := d < 110.0 and facing.dot(to_me.normalized()) > -0.3 and (_moving > 0.8 or (not _crouch and d < 45.0))
	if elevated: seen = seen and d < 40.0
	if an.sp == "moose": seen = seen and d < 80.0        # poor eyes, sharp ears and nose
	var smelled := false
	if w.length() > 0.4 and d < (45.0 if elevated else 160.0):
		var down := Vector2(w.x, w.z).normalized()
		smelled = down.dot(-to_me.normalized()) > 0.75
	if smelled or (heard and an.state == ALERT) or (heard and d < _noise * 0.5):
		_flee(an, _player)
	elif heard or seen:
		if an.state != ALERT:
			an.state = ALERT
			an.threat = _player
			an.t = 3.0 + R.next() * 4.0

## Walk/run toward goal; false once there or blocked.
func _go(an: Dictionary, goal: Vector2, sp: float, dt: float) -> bool:
	var pos: Vector3 = an.pos
	var to := goal - Vector2(pos.x, pos.z)
	if to.length() < 1.0: return false
	an.yaw = lerp_angle(an.yaw, atan2(to.x, to.y), minf(1.0, dt * 5.0))
	var step := Vector2(sin(an.yaw), cos(an.yaw)) * sp * dt
	var q := Vector2(pos.x, pos.z) + step
	if not _walkable(q, pos.y):
		# try to slip round it
		for turn in [0.7, -0.7, 1.4, -1.4]:
			var q2 := Vector2(pos.x, pos.z) + step.rotated(turn)
			if _walkable(q2, pos.y):
				q = q2
				an.yaw = atan2(step.rotated(turn).x, step.rotated(turn).y)
				break
		if not _walkable(q, pos.y): return false
	an.pos = Vector3(q.x, City.ground_y(q.x, q.y) + (absf(sin(Time.get_ticks_msec() * 0.008 * sp)) * 0.05 * minf(sp, 3.0)), q.y)
	return true

func _walkable(q: Vector2, y: float) -> bool:
	if not City.in_world(q.x, q.y, 1.0): return false
	var gy := City.ground_y(q.x, q.y)
	if gy < 0.8 or absf(gy - y) > 1.5: return false
	for R2 in [City.south, City.norway]:
		if R2 != null and R2.contains(q.x, q.y) and not R2.lake_at(q.x, q.y).is_empty(): return false
	return not col.hits(q.x, q.y, gy + 0.4, 0.5)

## Drops of blood on the ground behind a wounded animal, every few metres.
func _bleed(an: Dictionary, dt: float) -> void:
	an.bleed += dt * (2.0 if an.wound == "vitals" else 1.0)
	if an.bleed < 1.0: return
	an.bleed = 0.0
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.12) * (2.0 if an.sp == "moose" else 1.0)
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.02, 0.02)
	m.roughness = 0.3
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var p: Vector3 = an.pos + Vector3(R.next() - 0.5, 0, R.next() - 0.5) * 0.4
	mi.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2).rotated(Vector3.UP, R.next() * TAU), Vector3(p.x, City.ground_y(p.x, p.z) + 0.03, p.z))
	blood.append([mi, 0.0])

## The nearest fallen animal within reach of p, or {}.
func carcass_near(p: Vector3, r := 3.5) -> Dictionary:
	for an in animals:
		if an.state == DEAD and Vector2(an.pos.x - p.x, an.pos.z - p.z).length() < r * an.s * (2.0 if an.sp == "moose" else 1.0):
			return an
	return {}

## Field-dress it: meat and (from a moose bull, a roe buck or a boar) a trophy.
func dress(an: Dictionary, meat_k := 1.0) -> Dictionary:
	var spec: Dictionary = SPECIES[an.sp]
	var kg := int(lerpf(spec.meat[0], spec.meat[1], (an.s - 0.88) / 0.24) * meat_k)
	var trophy := {}
	if an.pts > 0:
		var label := "%d-taggare" % an.pts if an.sp == "moose" else ("%d-punktare" % an.pts)
		trophy = {"sp": an.sp, "name": spec.name, "score": an.pts, "label": label}
	elif an.tusk > 0.0:
		trophy = {"sp": "boar", "name": spec.name, "score": snappedf(an.tusk, 0.1), "label": "%.0f cm tusks" % an.tusk}
	var info := {"sp": an.sp, "name": spec.name, "kg": kg, "trophy": trophy, "d": an.shot_d}
	an.state = GONE
	an.away = 420.0
	(an.node as Node3D).visible = false
	taken.emit(info)
	return info

func _respawn(an: Dictionary) -> void:
	var h: Vector2 = an.home
	an.pos = Vector3(h.x, City.ground_y(h.x, h.y), h.y)
	an.state = GRAZE
	an.fall = 0.0
	an.wound = ""
	(an.node as Node3D).visible = true
	_place(an)

func count_alive(sp: String) -> int:
	var n := 0
	for an in animals:
		if an.sp == sp and an.state not in [DEAD, GONE, FALLING]: n += 1
	return n

func nearest(sp: String, p: Vector3) -> Dictionary:
	var best := {}
	for an in animals:
		if an.sp == sp and an.state in [GRAZE, WALK, ALERT] and (best.is_empty() or (an.pos as Vector3).distance_to(p) < (best.pos as Vector3).distance_to(p)): best = an
	return best

# ---------- the meshes (local +Z forward) ----------
static func _b(G: GeoBuilder, a: Vector3, b: Vector3, c: Color) -> void:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	G.box(lo.x, lo.y, lo.z, hi.x, hi.y, hi.z, c.srgb_to_linear())   # the colours here are written as sRGB

## A tapered box from a to b (for necks, legs, snouts): n slices.
static func _taper(G: GeoBuilder, a: Vector3, b: Vector3, ra: Vector2, rb: Vector2, c: Color, n := 3) -> void:
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var p := a.lerp(b, (t0 + t1) * 0.5)
		var r := ra.lerp(rb, (t0 + t1) * 0.5)
		var h := absf((b - a).y) / n * 0.5 + 0.01
		var l := absf((b - a).z) / n * 0.5 + 0.01
		_b(G, p - Vector3(r.x, maxf(h, r.y), maxf(l, r.y)), p + Vector3(r.x, maxf(h, r.y), maxf(l, r.y)), c)

static func _mesh_moose() -> ArrayMesh:
	var G := GeoBuilder.new()
	var hide := Color(0.24, 0.17, 0.12)
	var dark := Color(0.13, 0.1, 0.08)
	var pale := Color(0.5, 0.45, 0.38)
	# long pale legs
	for lx in [-0.26, 0.26]:
		for lz in [-0.82, 0.72]:
			_taper(G, Vector3(lx, 0.0, lz), Vector3(lx, 1.05, lz), Vector2(0.06, 0.06), Vector2(0.1, 0.12), pale, 3)
			_b(G, Vector3(lx - 0.07, 0, lz - 0.08), Vector3(lx + 0.07, 0.08, lz + 0.1), dark)
	# the body: deep, with the shoulder hump and a sloping back
	_b(G, Vector3(-0.42, 0.98, -1.15), Vector3(0.42, 1.78, 0.9), hide)
	_b(G, Vector3(-0.38, 1.6, 0.1), Vector3(0.38, 2.02, 0.85), hide)       # hump
	_b(G, Vector3(-0.38, 0.95, -1.18), Vector3(0.38, 1.55, -0.85), hide)
	_b(G, Vector3(-0.3, 0.9, 0.2), Vector3(0.3, 1.0, 0.8), dark)            # belly shadow
	# neck and the long head with its overhanging muzzle and dewlap
	_taper(G, Vector3(0, 1.62, 0.85), Vector3(0, 1.92, 1.25), Vector2(0.2, 0.24), Vector2(0.16, 0.2), hide, 3)
	_b(G, Vector3(-0.15, 1.78, 1.2), Vector3(0.15, 2.08, 1.55), hide)
	_b(G, Vector3(-0.13, 1.66, 1.5), Vector3(0.13, 1.98, 1.95), hide)
	_b(G, Vector3(-0.14, 1.62, 1.82), Vector3(0.14, 1.9, 2.02), dark)       # muzzle
	_b(G, Vector3(-0.05, 1.35, 1.3), Vector3(0.05, 1.68, 1.45), dark)       # the bell
	for sx in [-1.0, 1.0]:
		_b(G, Vector3(sx * 0.12, 2.0, 1.3), Vector3(sx * 0.3, 2.12, 1.4), hide)   # ears
	_b(G, Vector3(-0.05, 1.45, -1.25), Vector3(0.05, 1.7, -1.16), dark)     # tail
	return G.to_mesh()

static func _mesh_roe() -> ArrayMesh:
	var G := GeoBuilder.new()
	var coat := Color(0.55, 0.32, 0.18)
	var dark := Color(0.2, 0.14, 0.1)
	var white := Color(0.9, 0.88, 0.82)
	for lx in [-0.1, 0.1]:
		for lz in [-0.36, 0.32]:
			_taper(G, Vector3(lx, 0.0, lz), Vector3(lx, 0.5, lz), Vector2(0.025, 0.025), Vector2(0.04, 0.05), coat.darkened(0.2), 3)
	_b(G, Vector3(-0.16, 0.46, -0.46), Vector3(0.16, 0.86, 0.42), coat)
	_b(G, Vector3(-0.12, 0.5, -0.5), Vector3(0.12, 0.8, -0.44), white)      # the white rump
	_taper(G, Vector3(0, 0.74, 0.38), Vector3(0, 0.95, 0.56), Vector2(0.07, 0.09), Vector2(0.06, 0.07), coat, 3)
	_b(G, Vector3(-0.07, 0.9, 0.52), Vector3(0.07, 1.04, 0.74), coat)
	_b(G, Vector3(-0.05, 0.88, 0.72), Vector3(0.05, 0.97, 0.82), dark)
	for sx in [-1.0, 1.0]:
		_b(G, Vector3(sx * 0.04, 1.02, 0.56), Vector3(sx * 0.12, 1.14, 0.6), coat)
	return G.to_mesh()

static func _mesh_boar() -> ArrayMesh:
	var G := GeoBuilder.new()
	var bristle := Color(0.18, 0.15, 0.13)
	var dark := Color(0.1, 0.09, 0.08)
	for lx in [-0.14, 0.14]:
		for lz in [-0.45, 0.42]:
			_b(G, Vector3(lx - 0.045, 0, lz - 0.045), Vector3(lx + 0.045, 0.32, lz + 0.045), dark)
	# a wedge: high heavy shoulders, low rump, long head down to the snout
	_b(G, Vector3(-0.26, 0.28, -0.6), Vector3(0.26, 0.72, 0.5), bristle)
	_b(G, Vector3(-0.27, 0.5, 0.05), Vector3(0.27, 0.86, 0.6), bristle)
	_b(G, Vector3(-0.22, 0.26, -0.5), Vector3(0.22, 0.32, 0.45), dark)       # the belly
	# the crest of bristles along the spine, standing up over the shoulders
	_b(G, Vector3(-0.05, 0.86, 0.05), Vector3(0.05, 0.94, 0.58), dark)
	_b(G, Vector3(-0.04, 0.72, -0.5), Vector3(0.04, 0.78, 0.05), dark)
	_taper(G, Vector3(0, 0.62, 0.6), Vector3(0, 0.38, 1.12), Vector2(0.2, 0.22), Vector2(0.07, 0.08), bristle, 4)
	_b(G, Vector3(-0.07, 0.31, 1.1), Vector3(0.07, 0.45, 1.17), Color(0.42, 0.32, 0.3))   # the snout's disc
	for sx in [-1.0, 1.0]:
		_b(G, Vector3(sx * 0.08, 0.8, 0.6), Vector3(sx * 0.17, 0.94, 0.66), bristle)       # ears
		_b(G, Vector3(sx * 0.1, 0.62, 0.78), Vector3(sx * 0.12, 0.65, 0.8), Color(0.05, 0.04, 0.04))   # eyes
	_b(G, Vector3(-0.02, 0.45, -0.66), Vector3(0.02, 0.62, -0.6), dark)
	return G.to_mesh()

static func _mesh_hare() -> ArrayMesh:
	var G := GeoBuilder.new()
	var fur := Color(0.52, 0.44, 0.34)
	_b(G, Vector3(-0.08, 0.05, -0.2), Vector3(0.08, 0.3, 0.12), fur)
	_b(G, Vector3(-0.1, 0.0, -0.24), Vector3(0.1, 0.18, -0.02), fur)
	_b(G, Vector3(-0.05, 0.2, 0.1), Vector3(0.05, 0.32, 0.26), fur)
	for sx in [-1.0, 1.0]:
		_b(G, Vector3(sx * 0.015, 0.3, 0.12), Vector3(sx * 0.045, 0.5, 0.16), fur.darkened(0.1))
	_b(G, Vector3(-0.03, 0.14, -0.26), Vector3(0.03, 0.2, -0.22), Color(0.92, 0.9, 0.86))
	return G.to_mesh()

## Antlers: a moose bull's palms (wider and with more points the more points it has), or a roe
## buck's little forked spikes. Also used for the cabin's trophy wall.
static func antler_mesh(sp: String, pts: int) -> ArrayMesh:
	var G := GeoBuilder.new()
	var bone := Color(0.72, 0.62, 0.46)
	if sp == "moose":
		var per := int(ceil(pts / 2.0))
		var span := 0.45 + 0.05 * per
		for sx in [-1.0, 1.0]:
			_b(G, Vector3(sx * 0.12, 2.05, 1.3), Vector3(sx * 0.28, 2.12, 1.38), bone)            # the beam out
			# the palm: a broad flat plate, rising and fanning out
			_b(G, Vector3(sx * 0.26, 2.08, 1.05), Vector3(sx * span, 2.16, 1.42), bone)
			_b(G, Vector3(sx * (span - 0.15), 2.12, 1.0), Vector3(sx * span, 2.38, 1.36), bone)
			for k in per:
				var z := lerpf(1.02, 1.4, float(k) / maxf(1.0, per - 1.0))
				_b(G, Vector3(sx * (span - 0.03), 2.3, z - 0.02), Vector3(sx * (span + 0.1), 2.48 + 0.04 * (k % 2), z + 0.02), bone)
	else:
		for sx in [-1.0, 1.0]:
			_b(G, Vector3(sx * 0.03, 1.08, 0.56), Vector3(sx * 0.06, 1.3, 0.6), bone)
			if pts >= 4: _b(G, Vector3(sx * 0.04, 1.18, 0.6), Vector3(sx * 0.07, 1.22, 0.68), bone)
			if pts >= 6: _b(G, Vector3(sx * 0.045, 1.24, 0.52), Vector3(sx * 0.075, 1.28, 0.56), bone)
	return G.to_mesh()

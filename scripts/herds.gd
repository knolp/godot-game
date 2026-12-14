class_name Herds
extends Node3D
## Live animals out in the countryside, for the alien craft to take: flocks of sheep on Gotland's
## alvar, herds of black-and-white cows on the Skåne farmland, reindeer on the Lapland fells.
## They graze and amble about their patch; when the saucer comes low they scatter from under it,
## and any caught in its beam (L) float up, turning slowly, into the hold. Beam off and they drop
## back down (unhurt: it's a gentle field) and run. Taken animals come back to their herd a while
## later, when nobody's looking.

const SPECIES := {
	"sheep": {"name": "sheep", "speed": 1.0, "flee": 3.6, "r": 0.5},
	"cow": {"name": "cow", "speed": 0.7, "flee": 2.6, "r": 0.9},
	"reindeer": {"name": "reindeer", "speed": 1.2, "flee": 5.5, "r": 0.6},
}
const RESPAWN := 120.0

var animals: Array = []     # dicts: node, sp, home, pos, yaw, goal, t, state, vy, away
var col: CityCollision
var R := Rng.new(5151)
var meshes := {}
var _cam_p := Vector3.ZERO

enum { GRAZE, WALK, FLEE, LIFT, FALL, GONE }

func setup(collision: CityCollision) -> void:
	col = collision
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	for sp in SPECIES:
		var m: ArrayMesh = call("_mesh_" + sp)
		m.surface_set_material(0, mat)
		meshes[sp] = m
	var n := 0
	# Gotland: three flocks on the alvar; Skåne: four herds out on the farmland; Lapland: three
	# herds of reindeer on the fells
	n += _herds("sheep", Rect2(1800, 1550, 900, 1300), 3, 8, Callable(self, "_ok_sheep"))
	n += _herds("cow", Rect2(-1350, 2080, 2550, 760), 4, 6, Callable(self, "_ok_cow"))
	n += _herds("reindeer", Rect2(-850, -2550, 2200, 900), 3, 7, Callable(self, "_ok_reindeer"))
	# Denmark: cows on the pastures of Jylland, Fyn and Sjælland, sheep on the small islands, Møn
	# and Bornholm
	n += _herds("cow", Rect2(-7100, 700, 1700, 4800), 6, 7, Callable(self, "_ok_dk_cow"))
	n += _herds("cow", Rect2(-5300, 2450, 2200, 1100), 4, 6, Callable(self, "_ok_dk_cow"))
	n += _herds("sheep", Rect2(-5200, 3450, 1200, 700), 3, 8, Callable(self, "_ok_dk_sheep"))
	n += _herds("sheep", Rect2(-2550, 3600, 600, 320), 2, 8, Callable(self, "_ok_dk_sheep"))
	n += _herds("sheep", Rect2(420, 3960, 800, 800), 2, 9, Callable(self, "_ok_dk_sheep"))
	print("  herds: %d animals" % n)

## Place `count` herds of `size` animals in the rect, each on open, dry, fairly flat ground.
func _herds(sp: String, r: Rect2, count: int, size: int, ok: Callable) -> int:
	var made := 0
	var homes: Array[Vector2] = []
	for tries in 400:
		if homes.size() >= count: break
		var c := r.position + Vector2(R.next() * r.size.x, R.next() * r.size.y)
		if not _open(c, 25.0) or not ok.call(c.x, c.y): continue
		var far := true
		for h in homes:
			if h.distance_to(c) < 250.0: far = false
		if not far: continue
		homes.append(c)
		if OS.has_environment("HERDDBG"): print("  herd ", sp, " at ", c, " y ", City.ground_y(c.x, c.y))
		for k in size:
			var q := c + Vector2.from_angle(R.next() * TAU) * (2.0 + R.next() * 14.0)
			if not _open(q, 1.0): q = c
			var node := MeshInstance3D.new()
			node.mesh = meshes[sp]
			node.visibility_range_end = 650.0
			var s := 0.9 + R.next() * 0.2
			node.scale = Vector3.ONE * s
			add_child(node)
			var a := {"node": node, "sp": sp, "home": c, "pos": Vector3(q.x, City.ground_y(q.x, q.y), q.y), "yaw": R.next() * TAU,
				"goal": q, "t": R.next() * 6.0, "state": GRAZE, "vy": 0.0, "away": 0.0, "spin": 0.0, "s": s}
			animals.append(a)
			_place(a)
			made += 1
	return made

func _ok_sheep(x: float, z: float) -> bool:
	return City.south != null and City.south.on_gotland(x, z)

func _ok_cow(x: float, z: float) -> bool:
	return World.farm(x, z) > 0.8 and not Racetrack.inside(x, z, 30.0) and City.south != null \
		and City.south.contains(x, z) and not (City.south.mask_at(x, z) & NorwayLand.M_ROAD) and City.south.lake_at(x, z).is_empty()

func _ok_dk_cow(x: float, z: float) -> bool:
	var dk: DenmarkLand = City.denmark
	if dk == null or not dk.contains(x, z) or dk.mask_at(x, z) & (NorwayLand.M_ROAD | NorwayLand.M_CLEAR): return false
	var k := dk.kind_at(x, z)
	return (k == DenmarkLand.K_PASTURE or k == DenmarkLand.K_MARSH) and dk.lake_at(x, z).is_empty()

func _ok_dk_sheep(x: float, z: float) -> bool:
	var dk: DenmarkLand = City.denmark
	if dk == null or not dk.contains(x, z) or dk.mask_at(x, z) & (NorwayLand.M_ROAD | NorwayLand.M_CLEAR): return false
	var k := dk.kind_at(x, z)
	return k == DenmarkLand.K_PASTURE or k == DenmarkLand.K_HEATH or k == DenmarkLand.K_FIELD

func _ok_reindeer(x: float, z: float) -> bool:
	return City.north != null and City.north.contains(x, z) and World.winter(x, z) > 0.6 and City.north.lake_q(x, z) > 1.3 \
		and not (City.north.mask_at(x, z) & (NorthLand.M_ROAD | NorthLand.M_PAD))

func _open(q: Vector2, rad: float) -> bool:
	if not City.in_world(q.x, q.y, rad): return false
	var gy := City.ground_y(q.x, q.y)
	if gy < 1.0: return false
	for k in 4:
		var o := q + Vector2.from_angle(TAU * k / 4.0) * rad
		if not City.in_world(o.x, o.y, 0.5) or absf(City.ground_y(o.x, o.y) - gy) > rad * 0.35 + 0.4: return false
	return not col.hits(q.x, q.y, gy + 0.3, 0.6)

func _place(a: Dictionary) -> void:
	var node: MeshInstance3D = a.node
	var b := Basis(Vector3.UP, a.yaw)
	if a.state == LIFT or a.state == FALL:
		b = b * Basis(Vector3.FORWARD, sin(a.spin) * 0.5) * Basis(Vector3.RIGHT, cos(a.spin * 0.7) * 0.4)
	node.transform = Transform3D(b.scaled(Vector3.ONE * a.s), a.pos)

## Run the herds; `craft` is the alien craft (its beam, height and hold).
func update(dt: float, craft: AlienCraft, cam_p: Vector3) -> void:
	_cam_p = cam_p
	var beam := craft.beam and craft.powered and not craft.on_ground and craft.charge > 0.6
	var cp := craft.global_position
	var alt := craft.altitude()
	var reach := 3.5 + alt * 0.22 if beam and alt < 60.0 else -1.0
	var low := alt < 90.0 and craft.powered
	for a in animals:
		var p: Vector3 = a.pos
		if a.state == GONE:
			a.away -= dt
			if a.away <= 0.0 and Vector2(cam_p.x - a.home.x, cam_p.z - a.home.y).length() > 160.0:
				var h: Vector2 = a.home + Vector2.from_angle(R.next() * TAU) * (2.0 + R.next() * 10.0)
				a.pos = Vector3(h.x, City.ground_y(h.x, h.y), h.y)
				a.state = GRAZE
				a.node.visible = true
				_place(a)
			continue
		var d2 := Vector2(p.x - cp.x, p.z - cp.z)
		var far := Vector2(p.x - cam_p.x, p.z - cam_p.z).length() > 700.0
		if far and a.state != LIFT and a.state != FALL: continue
		# the beam takes it
		if reach > 0.0 and d2.length() < reach and a.state != LIFT:
			a.state = LIFT
			a.vy = 0.0
		match a.state:
			LIFT:
				if reach < 0.0 or d2.length() > reach + 1.5:
					a.state = FALL
				else:
					a.vy = move_toward(a.vy, 5.0, dt * 4.0)
					p.y += a.vy * dt
					var pull := Vector3(cp.x - p.x, 0, cp.z - p.z) * minf(1.0, dt * 3.0)
					p += pull
					a.spin += dt * 1.6
					a.yaw += dt * 0.5
					if p.y >= cp.y - 0.6:
						if craft.take(a.sp):
							a.state = GONE
							a.away = RESPAWN
							a.node.visible = false
						else:
							a.state = FALL
			FALL:
				a.vy -= 6.0 * dt          # the field lets go gently
				p.y += a.vy * dt
				a.spin += dt
				var gy := City.ground_y(p.x, p.z)
				if p.y <= gy:
					p.y = gy
					a.spin = 0.0
					a.state = FLEE
					a.t = 4.0
					a.goal = Vector2(p.x, p.z) + d2.normalized() * 30.0
			_:
				# scatter from under a low saucer
				if low and d2.length() < 30.0 and a.state != FLEE:
					a.state = FLEE
					a.t = 3.0 + R.next() * 2.0
					a.goal = Vector2(p.x, p.z) + d2.normalized() * 25.0
				a.t -= dt
				var spec: Dictionary = SPECIES[a.sp]
				var sp: float = spec.flee if a.state == FLEE else spec.speed
				if a.state == GRAZE:
					if a.t <= 0.0:
						# wander to a new spot near home
						a.state = WALK
						a.goal = a.home + Vector2.from_angle(R.next() * TAU) * R.next() * 18.0
						a.t = 12.0
				else:
					var to: Vector2 = a.goal - Vector2(p.x, p.z)
					if to.length() < 0.8 or a.t <= 0.0:
						a.state = GRAZE
						a.t = 4.0 + R.next() * 10.0
					else:
						var want := atan2(to.x, to.y)
						a.yaw = lerp_angle(a.yaw, want, minf(1.0, dt * 4.0))
						var step := Vector2(sin(a.yaw), cos(a.yaw)) * sp * dt
						var nq := Vector2(p.x, p.z) + step
						if City.in_world(nq.x, nq.y, 0.6) and City.ground_y(nq.x, nq.y) > 0.6 and not col.hits(nq.x, nq.y, p.y + 0.4, 0.4):
							p.x = nq.x; p.z = nq.y
						else:
							a.state = GRAZE
							a.t = 2.0
				p.y = City.ground_y(p.x, p.z) + (absf(sin(Time.get_ticks_msec() * 0.012 * sp)) * 0.04 if a.state != GRAZE else 0.0)
		a.pos = p
		_place(a)

## How many of each are in view (for the tests).
func count(sp: String) -> int:
	var n := 0
	for a in animals:
		if a.sp == sp and a.state != GONE: n += 1
	return n

func nearest(sp: String, p: Vector3) -> Vector3:
	var best := Vector3.INF
	for a in animals:
		if a.sp == sp and a.state != GONE and (best == Vector3.INF or a.pos.distance_to(p) < best.distance_to(p)): best = a.pos
	return best

# ---------- the animals' meshes (local +Z forward) ----------
static func _b(G: GeoBuilder, a: Vector3, b: Vector3, c: Color) -> void:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	G.box(lo.x, lo.y, lo.z, hi.x, hi.y, hi.z, c)

func _mesh_sheep() -> ArrayMesh:
	var G := GeoBuilder.new()
	var wool := Color(0.9, 0.88, 0.82)
	var wool2 := Color(0.84, 0.82, 0.76)
	var dark := Color(0.12, 0.11, 0.1)
	for lx in [-0.16, 0.16]:
		for lz in [-0.3, 0.28]:
			_b(G, Vector3(lx - 0.045, 0, lz - 0.045), Vector3(lx + 0.045, 0.4, lz + 0.045), dark)
	_b(G, Vector3(-0.29, 0.36, -0.46), Vector3(0.29, 0.86, 0.42), wool)
	_b(G, Vector3(-0.24, 0.8, -0.38), Vector3(0.24, 0.94, 0.3), wool2)
	_b(G, Vector3(-0.32, 0.45, -0.3), Vector3(0.32, 0.78, 0.25), wool2)
	_b(G, Vector3(-0.1, 0.6, 0.38), Vector3(0.1, 0.86, 0.66), dark)
	_b(G, Vector3(-0.2, 0.76, 0.46), Vector3(0.2, 0.8, 0.52), dark)
	_b(G, Vector3(-0.12, 0.84, 0.34), Vector3(0.12, 0.92, 0.44), wool)
	_b(G, Vector3(-0.05, 0.5, -0.52), Vector3(0.05, 0.7, -0.44), wool2)
	return G.to_mesh()

func _mesh_cow() -> ArrayMesh:
	var G := GeoBuilder.new()
	var white := Color(0.92, 0.91, 0.88)
	var black := Color(0.08, 0.08, 0.09)
	var pink := Color(0.86, 0.6, 0.6)
	for lx in [-0.28, 0.28]:
		for lz in [-0.72, 0.62]:
			_b(G, Vector3(lx - 0.07, 0, lz - 0.07), Vector3(lx + 0.07, 0.78, lz + 0.07), white if lz < 0 else black)
			_b(G, Vector3(lx - 0.08, 0, lz - 0.08), Vector3(lx + 0.08, 0.1, lz + 0.08), Color(0.2, 0.18, 0.16))
	_b(G, Vector3(-0.38, 0.72, -0.95), Vector3(0.38, 1.42, 0.85), white)
	# the black patches, a little proud of the hide
	_b(G, Vector3(-0.39, 0.9, -0.2), Vector3(0.39, 1.43, 0.55), black)
	_b(G, Vector3(-0.39, 0.95, -0.9), Vector3(0.1, 1.43, -0.45), black)
	_b(G, Vector3(0.2, 0.78, -0.7), Vector3(0.39, 1.2, -0.3), black)
	_b(G, Vector3(-0.17, 1.02, 0.82), Vector3(0.17, 1.45, 1.32), black)
	_b(G, Vector3(-0.06, 1.1, 1.3), Vector3(0.06, 1.42, 1.33), white)
	_b(G, Vector3(-0.15, 1.0, 1.3), Vector3(0.15, 1.15, 1.42), pink)
	_b(G, Vector3(-0.3, 1.36, 1.0), Vector3(-0.15, 1.42, 1.08), Color(0.85, 0.8, 0.68))
	_b(G, Vector3(0.15, 1.36, 1.0), Vector3(0.3, 1.42, 1.08), Color(0.85, 0.8, 0.68))
	_b(G, Vector3(-0.32, 1.28, 0.95), Vector3(-0.17, 1.34, 1.05), black)
	_b(G, Vector3(0.17, 1.28, 0.95), Vector3(0.32, 1.34, 1.05), black)
	_b(G, Vector3(-0.17, 0.6, -0.55), Vector3(0.17, 0.74, -0.2), pink)
	_b(G, Vector3(-0.03, 0.75, -0.99), Vector3(0.03, 1.35, -0.94), black)
	return G.to_mesh()

func _mesh_reindeer() -> ArrayMesh:
	var G := GeoBuilder.new()
	var hide := Color(0.42, 0.36, 0.3)
	var pale := Color(0.86, 0.84, 0.78)
	var dark := Color(0.2, 0.17, 0.14)
	var antler := Color(0.62, 0.52, 0.4)
	for lx in [-0.18, 0.18]:
		for lz in [-0.5, 0.45]:
			_b(G, Vector3(lx - 0.045, 0, lz - 0.045), Vector3(lx + 0.045, 0.72, lz + 0.045), dark if lz > 0 else hide)
	_b(G, Vector3(-0.25, 0.66, -0.66), Vector3(0.25, 1.12, 0.6), hide)
	_b(G, Vector3(-0.22, 0.68, -0.6), Vector3(0.22, 0.75, 0.5), pale)
	_b(G, Vector3(-0.18, 0.92, 0.45), Vector3(0.18, 1.36, 0.82), pale)
	_b(G, Vector3(-0.11, 1.18, 0.76), Vector3(0.11, 1.38, 1.14), hide)
	_b(G, Vector3(-0.08, 1.16, 1.08), Vector3(0.08, 1.28, 1.18), dark)
	_b(G, Vector3(-0.06, 0.9, -0.72), Vector3(0.06, 1.02, -0.64), pale)
	# antlers: a beam each side, swept back, with tines
	for sx in [-1.0, 1.0]:
		_b(G, Vector3(sx * 0.06, 1.36, 0.82), Vector3(sx * 0.1, 1.72, 0.88), antler)
		_b(G, Vector3(sx * 0.08, 1.68, 0.6), Vector3(sx * 0.12, 1.74, 0.88), antler)
		_b(G, Vector3(sx * 0.1, 1.72, 0.5), Vector3(sx * 0.14, 2.0, 0.56), antler)
		_b(G, Vector3(sx * 0.1, 1.72, 0.72), Vector3(sx * 0.13, 1.92, 0.76), antler)
		_b(G, Vector3(sx * 0.05, 1.5, 0.86), Vector3(sx * 0.08, 1.56, 1.04), antler)
	return G.to_mesh()

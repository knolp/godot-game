class_name Jakttorn
## Jakttorn: the wooden hunting towers that stand at the edge of the woods all over Småland and
## Skåne, each looking out over a field or a clearing. Climb up (F at the foot of the ladder) and
## you sit four metres up, above the grass, with a rail to rest the rifle on and a little roof
## over your head, and your scent mostly goes over the animals' heads instead of into their noses.
## F again at the top to climb down.
##
## Where they go is decided from the terrain and the forest alone (with a stream of their own), so
## nothing else in the world moves when they're added.

const H := 4.0          # the platform's height
const HALF := 0.85      # the platform's half width

## [{p: Vector2 (the middle), y (ground), py (platform), f: Vector2 (looking out), foot: Vector3}]
static var towers: Array = []

static func build(S, rect: Rect2, n: int, seed: int, area: String) -> void:
	var R := Rng.new(seed)
	var got := 0
	var tries := 0
	while got < n and tries < 9000:
		tries += 1
		var p := Vector2(rect.position.x + R.next() * rect.size.x, rect.position.y + R.next() * rect.size.y)
		var f0 := World.forest(p.x, p.y)
		if f0 < 0.3 or f0 > 0.7: continue
		if not _ground_ok(S, p, 4.0): continue
		# look out over whichever side is most open
		var best := Vector2.ZERO
		var open := 0.0
		for d in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
			var o := 0.0
			for k in range(1, 6):
				var q: Vector2 = p + d * (25.0 * k)
				if not _ground_ok(S, q, 1.0): o -= 1.0; continue
				o += 1.0 - World.forest(q.x, q.y)
			if o > open: open = o; best = d
		if open < 3.6: continue
		var far := true
		for t in towers:
			if (t.p as Vector2).distance_to(p) < 260.0: far = false
		if Vector2(p.x - Jaktbod.SHOP.x, p.y - Jaktbod.SHOP.y).length() < 200.0 or absf(p.x - Jaktbod.F.x) < 60.0 and p.y < Jaktbod.F.y + 30.0 and p.y > Jaktbod.F.y - Jaktbod.LANE - 60.0: far = false
		if Vector2(p.x - Stuga.C.x, p.y - Stuga.C.y).length() < 60.0: far = false
		if not far: continue
		_tower(S, p, best, area)
		got += 1

static func _ground_ok(S, p: Vector2, m: float) -> bool:
	if not S.contains(p.x, p.y): return false
	if S.mask_at(p.x, p.y) & S.M_ROAD: return false
	if not S.lake_at(p.x, p.y).is_empty(): return false
	if S.town and S.town.inside(p.x, p.y, 20.0): return false
	if Racetrack.inside(p.x, p.y, 30.0): return false
	if World.city_d(p.x, p.y) < 380.0: return false
	var h: float = S.terrain(p.x, p.y)
	if h < 2.0: return false
	if m > 2.0:
		for sp in S.spots:
			if (sp[1] as Vector2).distance_to(p) < 30.0: return false
		for d in [Vector2(m, 0), Vector2(-m, 0), Vector2(0, m), Vector2(0, -m)]:
			if absf(S.terrain(p.x + d.x, p.y + d.y) - h) > 1.6: return false
	return true

static func _tower(S, p: Vector2, f: Vector2, area: String) -> void:
	var A = S.A
	var col: CityCollision = S.col
	S._clear_rect(p.x - 5.0, p.y - 5.0, p.x + 5.0, p.y + 5.0)
	var gy: float = minf(minf(S.terrain(p.x - HALF, p.y - HALF), S.terrain(p.x + HALF, p.y + HALF)), minf(S.terrain(p.x + HALF, p.y - HALF), S.terrain(p.x - HALF, p.y + HALF)))
	var py := gy + H
	var wood := City.col(0x7a6448)
	var grey := City.col(0x6a5e50)       # weathered
	var tin := City.col(0x3a3e3c)
	A._begin("Jakttorn", Rect2(p.x - 4, p.y - 4, 8, 8))
	# four legs, and two rings of braces
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lx: float = p.x + sx * HALF
			var lz: float = p.y + sz * HALF
			A.P.box(lx - 0.07, gy - 0.4, lz - 0.07, lx + 0.07, py + 2.1, lz + 0.07, grey)
			col.add_circle(lx, lz, 0.1, gy - 1.0, py + 2.0)
	for by in [gy + 1.4, gy + 2.8]:
		for sz in [-1.0, 1.0]:
			A.P.box(p.x - HALF, by, p.y + sz * HALF - 0.04, p.x + HALF, by + 0.1, p.y + sz * HALF + 0.04, grey)
		for sx in [-1.0, 1.0]:
			A.P.box(p.x + sx * HALF - 0.04, by, p.y - HALF, p.x + sx * HALF + 0.04, by + 0.1, p.y + HALF, grey)
	# the floor, and a box nobody can walk into under it (so you can't wander beneath it and
	# find yourself standing on the floor)
	A.P.box(p.x - HALF - 0.1, py - 0.12, p.y - HALF - 0.1, p.x + HALF + 0.1, py, p.y + HALF + 0.1, wood)
	col.add_box(p.x - HALF, p.y - HALF, p.x + HALF, p.y + HALF, gy - 1.0, py - 0.15)
	S.decks.append([p.x - HALF - 0.1, p.y - HALF - 0.1, p.x + HALF + 0.1, p.y + HALF + 0.1, py])
	# the rails all round (the one at the front is the gun rest) and boards below them on the
	# sides and the back
	var r := Vector2(f.y, -f.x)     # the right hand, looking out
	for side in [f, -f, r, -r]:
		var c: Vector2 = p + side * (HALF + 0.05)
		var along := Vector2(absf(side.y), absf(side.x)) * (HALF + 0.1)
		A.P.box(c.x - along.x - 0.04, py + 0.9, c.y - along.y - 0.04, c.x + along.x + 0.04, py + 0.98, c.y + along.y + 0.04, wood)
		if side != f:
			A.P.box(c.x - along.x - 0.03, py, c.y - along.y - 0.03, c.x + along.x + 0.03, py + 0.6, c.y + along.y + 0.03, grey)
		col.add_box(c.x - along.x - 0.05, c.y - along.y - 0.05, c.x + along.x + 0.05, c.y + along.y + 0.05, py, py + 0.7)
	# a bench at the back to sit on
	var bc: Vector2 = p - f * (HALF - 0.25)
	var bl := Vector2(absf(f.y), absf(f.x)) * (HALF - 0.1)
	A.P.box(bc.x - bl.x - 0.15 * absf(f.x), py + 0.42, bc.y - bl.y - 0.15 * absf(f.y), bc.x + bl.x + 0.15 * absf(f.x), py + 0.47, bc.y + bl.y + 0.15 * absf(f.y), wood)
	# the roof, sloping back, with a bit of overhang at the front
	var rf: Vector2 = p + f * 0.25
	A.P.box(rf.x - HALF - 0.3, py + 2.1, rf.y - HALF - 0.3, rf.x + HALF + 0.3, py + 2.16, rf.y + HALF + 0.3, tin)
	# the ladder up the back
	var lc: Vector2 = p - f * (HALF + 0.35)
	var lr := Vector2(absf(f.y), absf(f.x)) * 0.25
	for s in [-1.0, 1.0]:
		var q: Vector2 = lc + lr * s
		A.P.box(q.x - 0.04, gy - 0.2, q.y - 0.04, q.x + 0.04, py + 1.0, q.y + 0.04, grey)
	var rung := gy + 0.3
	while rung < py:
		A.P.box(lc.x - lr.x - 0.03, rung, lc.y - lr.y - 0.03, lc.x + lr.x + 0.03, rung + 0.05, lc.y + lr.y + 0.03, wood)
		rung += 0.32
	A._end()
	var foot: Vector2 = p - f * (HALF + 1.1)
	towers.append({"p": p, "y": gy, "py": py, "f": f, "foot": Vector3(foot.x, S.terrain(foot.x, foot.y), foot.y)})
	S.places.append(["Jakttorn", p.x, p.y, 14.0, area])

## The tower whose ladder foot (or platform) is near p, as [index, "up"/"down"], or [].
static func near(p: Vector3) -> Array:
	for i in towers.size():
		var t: Dictionary = towers[i]
		if p.y > t.py - 0.6 and Vector2(p.x - t.p.x, p.z - t.p.y).length() < 1.4: return [i, "down"]
		if (t.foot as Vector3).distance_to(p) < 1.8: return [i, "up"]
	return []

## Is p up on one of the towers?
static func up(p: Vector3) -> bool:
	for t in towers:
		if p.y > t.py - 0.6 and Vector2(p.x - t.p.x, p.z - t.p.y).length() < 1.4: return true
	return false

static func nearest(p: Vector2) -> Dictionary:
	var best := {}
	for t in towers:
		if best.is_empty() or (t.p as Vector2).distance_to(p) < (best.p as Vector2).distance_to(p): best = t
	return best

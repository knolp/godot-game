class_name NordicTraffic
extends Node3D
## Traffic on the Nordic roads out of town (the north and Åbo, Norway, the south of Sweden):
## estates, hatchbacks, vans, the odd camper and timber lorry, and the red regional bus, all
## keeping right, all with their lights on in broad daylight (it's the law up here). They hold
## their distance, stop for you if you're standing (or parked) in their lane, and go on.
## At the end of a road they turn onto one that meets it there (or round in the turning head of a
## cul-de-sac); at a crossing or junction the car nearest it goes and the rest wait their turn.
## Only the ones near you are posed each frame; the rest just move along their roads.

const NEAR := 1600.0
var roads: Array = []          # {pts, h, cum, w, ends: [[[road, s], ...] at the start, ... at the end], zones: [[s, zone], ...]}
var cars: Array = []           # {road, s, dir, v, top, f, node, i, pp, yaw}
var rng := Rng.new(4242)
var _meshes := {}
var _body_mat: StandardMaterial3D
var _lamp_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D
var _frame := 0
var near_count := 0

func _init() -> void:
	_body_mat = StandardMaterial3D.new()
	_body_mat.vertex_color_use_as_albedo = true
	_body_mat.roughness = 0.45
	_body_mat.metallic = 0.25
	_lamp_mat = _lit(Color(1.0, 0.96, 0.85), 2.5)
	_tail_mat = _lit(Color(0.9, 0.08, 0.05), 1.6)

func _lit(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m

## Take roads from any of the regions: each a dictionary with pts (PackedVector2Array, map x/z)
## and h (heights); tracks, paths and very short spurs are left to the walkers.
func add_roads(list: Array, region := "") -> void:
	for r in list:
		if not (r is Dictionary) or not r.has("pts") or not r.has("h"): continue
		if r.get("kind", "") in ["track", "path", "walk", "cycle"] or r.get("path", false): continue
		var pts: PackedVector2Array = r.pts
		var h: PackedFloat32Array = r.h
		if pts.size() < 2 or h.size() != pts.size(): continue
		var cum := PackedFloat32Array()
		cum.append(0.0)
		for k in range(1, pts.size()): cum.append(cum[k - 1] + pts[k].distance_to(pts[k - 1]))
		var L := cum[cum.size() - 1]
		# (short ones carry no cars of their own, but the cars turn onto them)
		if L < 30.0: continue
		var street: bool = r.get("street", false) or r.get("kind", "") == "street"
		var main: bool = r.get("main", false) or r.get("kind", "") == "main"
		roads.append({"pts": pts, "h": h, "cum": cum, "w": float(r.get("w", 3.5)), "street": street, "main": main, "L": L, "dense": r.get("dense", false),
			"ends": [[], []], "zones": [], "region": region})

func build() -> void:
	var t0 := Time.get_ticks_msec()
	var kinds := ["estate", "estate", "hatch", "estate", "suv", "hatch", "van", "estate", "camper", "timber", "bus"]
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		if r.L < 180.0: continue
		var per := 200.0 if r.street else (330.0 if r.main else 480.0)
		if r.dense: per = 95.0          # (Copenhagen's streets are busy)
		var n := clampi(int(r.L / per), 1, 14)
		var top := 13.0 if r.street else (24.0 if r.main else 20.0)
		for k in n:
			var kind: String = kinds[int(rng.next() * kinds.size())]
			if r.street and kind in ["timber", "camper"]: kind = "hatch"
			# (Iceland: no forests for a timber lorry, hired campervans everywhere, the buses yellow)
			if r.region == "iceland":
				if kind == "timber": kind = "camper"
				elif kind == "bus": kind = "bus_is"
			var v := top * (0.88 + rng.next() * 0.1)
			if kind in ["timber", "bus", "bus_is", "camper"]: v = top * 0.8
			var node := _node(kind)
			node.visible = false
			cars.append({"road": ri, "s": (k + rng.next() * 0.6) * r.L / n, "dir": 1.0 if k % 2 == 0 else -1.0, "v": v, "top": v,
				"f": v / top, "big": kind in ["timber", "bus", "bus_is", "camper"], "node": node, "i": 0, "len": 12.0 if kind in ["timber", "bus", "bus_is"] else 5.0, "near": false})
	var nj := _junctions()
	print("  nordic traffic: %d cars on %d roads, %d junctions, %d ms" % [cars.size(), roads.size(), nj, Time.get_ticks_msec() - t0])

## Where the roads meet: each road's ends (and the roads they run on into), and the crossings and
## junctions along it (shared zones the cars take turns through).
func _junctions() -> int:
	var cell := {}
	for ri in roads.size():
		var pts: PackedVector2Array = roads[ri].pts
		for k in pts.size():
			var key := Vector2i(floori(pts[k].x / 16.0), floori(pts[k].y / 16.0))
			if not cell.has(key): cell[key] = []
			cell[key].append(Vector2i(ri, k))
	var zone_at := {}      # 12 m cell → [[centre, zone id], ...]
	var nz := 0
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		var pts: PackedVector2Array = r.pts
		var last := pts.size() - 1
		for e in [0, 1]:
			var k := 0 if e == 0 else last
			var hits := _near_roads(cell, pts[k], ri, 3.0)
			for oj in hits:
				(r.ends[e] as Array).append([oj, roads[oj].cum[hits[oj][0]]])
		# the zones along it: every place another road comes within its width
		var seen := {}
		for k in range(0, pts.size(), 2):
			var hits := _near_roads(cell, pts[k], ri, 0.5)
			for oj in hits:
				var o: Dictionary = roads[oj]
				var m: Vector2 = (pts[k] + (o.pts[hits[oj][0]] as Vector2)) * 0.5
				# (one junction, one zone, whichever road finds it: the zone within 10 m, if any)
				var zk := Vector2i(floori(m.x / 12.0), floori(m.y / 12.0))
				var z := -1
				for dx in [-1, 0, 1]:
					for dzz in [-1, 0, 1]:
						for e in zone_at.get(zk + Vector2i(dx, dzz), []):
							if (e[0] as Vector2).distance_to(m) < 10.0: z = e[1]
				if z < 0:
					z = nz
					nz += 1
					if not zone_at.has(zk): zone_at[zk] = []
					zone_at[zk].append([m, z])
				if not seen.has(z):
					seen[z] = true
					(r.zones as Array).append([r.cum[k], z])
		(r.zones as Array).sort_custom(func(a, b): return a[0] < b[0])
	return nz

## The nearest point of each other road within reach of p: {road: [point index, distance]}.
func _near_roads(cell: Dictionary, p: Vector2, ri: int, reach_extra: float) -> Dictionary:
	var best := {}
	var c0 := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for e in cell.get(c0 + Vector2i(dx, dz), []):
				if e.x == ri: continue
				var o: Dictionary = roads[e.x]
				var d: float = (o.pts[e.y] as Vector2).distance_to(p)
				if d > float(roads[ri].w) + float(o.w) + reach_extra: continue
				if not best.has(e.x) or d < best[e.x][1]: best[e.x] = [e.y, d]
	return best

## At the end of a road: on into one that meets it there, if one does; round in the turning head
## if none does.
func _turn(c: Dictionary, at_end: int) -> void:
	var r: Dictionary = roads[c.road]
	var opts: Array = r.ends[at_end]
	if opts.is_empty():
		c.dir = -1.0 if at_end == 1 else 1.0
		return
	var o: Array = opts[int(rng.next() * opts.size()) % opts.size()]
	var nr: Dictionary = roads[o[0]]
	var s: float = o[1]
	var dir: float
	if s < 10.0: dir = 1.0
	elif s > nr.L - 10.0: dir = -1.0
	else: dir = 1.0 if rng.next() < 0.5 else -1.0
	c.road = o[0]
	c.s = clampf(s, 6.0, nr.L - 6.0)
	c.dir = dir
	c.i = _seek(nr.cum, c.s, 0)
	var top := 13.0 if nr.street else (24.0 if nr.main else 20.0)
	if nr.dense: top = 11.0
	c.top = top * float(c.f) * (0.8 if c.big else 1.0)
	c.v = minf(c.v, 7.0)        # (round the corner slowly)

func _node(kind: String) -> Node3D:
	var variant := int(rng.next() * 8.0)
	var key := "%s/%d" % [kind, variant]
	if not _meshes.has(key): _meshes[key] = _mesh(kind, variant)
	var m: Array = _meshes[key]
	var n := Node3D.new()
	add_child(n)
	for k in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = m[k]
		mi.material_override = [_body_mat, _lamp_mat, _tail_mat][k]
		mi.visibility_range_end = NEAR
		if k > 0: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n

## Each frame: me is where you are (and any car you're in), so they stop for you.
func animate(dt: float, me: Vector3, cam: Vector3) -> void:
	_frame += 1
	near_count = 0
	var by_lane := {}
	for c in cars:
		var r: Dictionary = roads[c.road]
		var L: float = r.L
		c.s += c.v * dt * c.dir
		if c.s > L - 6.0 and c.dir > 0.0:
			c.s = L - 6.0
			_turn(c, 1)
			r = roads[c.road]
		elif c.s < 6.0 and c.dir < 0.0:
			c.s = 6.0
			_turn(c, 0)
			r = roads[c.road]
		var pts: PackedVector2Array = r.pts
		# (a cheap look at where it is: the nearest point it was last at)
		var p0: Vector2 = pts[clampi(c.i, 0, pts.size() - 1)]
		var near: bool = Vector2(cam.x - p0.x, cam.z - p0.y).length() < NEAR + 300.0
		if not near:
			if c.near:
				(c.node as Node3D).visible = false
				c.near = false
			# keep the index roughly right, a step every few frames
			if (_frame + c.road) % 8 == 0: c.i = _seek(r.cum, c.s, c.i)
			continue
		c.near = true
		near_count += 1
		var key: int = c.road * 2 + (1 if c.dir > 0.0 else 0)
		if not by_lane.has(key): by_lane[key] = []
		by_lane[key].append(c)
	# who has each junction: the near car closest to its middle (a car past the middle and leaving
	# still holds it until it's clear)
	var holder := {}
	for key in by_lane:
		for c in by_lane[key]:
			for z in roads[c.road].zones:
				# (from 18 m short of it, so the one that waits has room to stop, to 9 m past it)
				var ds: float = (float(z[0]) - c.s) * c.dir
				if ds < -9.0 or ds > 18.0: continue
				var dz := absf(ds)
				if not holder.has(z[1]) or dz < holder[z[1]][1]: holder[z[1]] = [c, dz]
	# the near ones: hold the gap to the one ahead, give way at the junctions, stop for you, then pose
	for key in by_lane:
		var lane: Array = by_lane[key]
		lane.sort_custom(func(a, b): return a.s * a.dir > b.s * b.dir)
		var ahead = null
		for c in lane:
			var r: Dictionary = roads[c.road]
			c.i = _seek(r.cum, c.s, c.i)
			var at := _at(r, c.s, c.i)
			var p: Vector2 = at[0]
			var d: Vector2 = (at[1] as Vector2) * c.dir
			var right := Vector2(-d.y, d.x)
			var lane_off: float = clampf(r.w * 0.5, 1.6, 2.6)
			var q := p + right * lane_off
			var want: float = c.top
			# you, in the lane ahead (on foot or in a car)
			var rel := Vector2(me.x - q.x, me.z - q.y)
			var along := rel.dot(d)
			if along > 0.0 and along < 30.0 and absf(rel.dot(right)) < 2.6 and absf(me.y - at[2]) < 4.0:
				want = minf(want, maxf(0.0, (along - 7.0) * 0.8))
			if ahead != null:
				var gap: float = absf(ahead.s - c.s) - (ahead.len + c.len) * 0.5
				want = minf(want, maxf(0.0, (gap - 6.0) * 0.7 + ahead.v * 0.5))
			# the next junction ahead: wait short of it while another car has it
			for z in r.zones:
				var dz: float = (float(z[0]) - c.s) * c.dir
				if dz <= 0.0 or dz > 34.0: continue
				var hz = holder.get(z[1])
				if hz != null and hz[0] != c and hz[0].road != c.road:
					want = minf(want, maxf(0.0, (dz - 10.0 - c.len * 0.5) * 0.8))
				break
			var acc := 4.0 if want > c.v else 9.0
			c.v = move_toward(c.v, want, acc * dt)
			ahead = c
			var n: Node3D = c.node
			n.visible = true
			var y: float = at[2]
			var yaw := atan2(d.x, d.y)
			# pitch with the road
			var s2: float = clampf(c.s + c.dir * 3.0, 0.0, r.L)
			var y2: float = _at(r, s2, _seek(r.cum, s2, c.i))[2]
			var pitch := -atan2(y2 - y, 3.0)
			var pos := Vector3(q.x, maxf(y + 0.12, City.ground_y(q.x, q.y)) + 0.02, q.y)
			# (eased: turning onto another road, or round a turning head, the car sweeps round
			# rather than jumping to its new lane and heading)
			if c.has("pp") and (c.pp as Vector3).distance_to(pos) < 14.0:
				var kf := 1.0 - exp(-dt * 7.0)
				pos = (c.pp as Vector3).lerp(pos, kf)
				pos.y = maxf(pos.y, City.ground_y(pos.x, pos.z) + 0.14)
				yaw = lerp_angle(float(c.yaw), yaw, kf)
			c.pp = pos
			c.yaw = yaw
			n.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), pos)

func _seek(cum: PackedFloat32Array, s: float, i: int) -> int:
	i = clampi(i, 0, cum.size() - 2)
	while i < cum.size() - 2 and cum[i + 1] < s: i += 1
	while i > 0 and cum[i] > s: i -= 1
	return i

## Point, direction (along the road's own way) and height at s.
func _at(r: Dictionary, s: float, i: int) -> Array:
	var pts: PackedVector2Array = r.pts
	var h: PackedFloat32Array = r.h
	var cum: PackedFloat32Array = r.cum
	var seg := maxf(cum[i + 1] - cum[i], 0.001)
	var t := clampf((s - cum[i]) / seg, 0.0, 1.0)
	var d := (pts[i + 1] - pts[i]) / seg
	return [pts[i].lerp(pts[i + 1], t), d, lerpf(h[i], h[i + 1], t)]

# ---------- the cars ----------
## Three meshes: the body (vertex colours), the headlamps, the tail lamps. Forward is +Z.
func _mesh(kind: String, variant: int) -> Array:
	var g := GeoBuilder.new()
	var lamp := GeoBuilder.new()
	var tail := GeoBuilder.new()
	var paint: Color = [Color(0.78, 0.8, 0.82), Color(0.08, 0.09, 0.1), Color(0.55, 0.06, 0.06), Color(0.12, 0.2, 0.36),
		Color(0.94, 0.94, 0.92), Color(0.35, 0.37, 0.4), Color(0.16, 0.3, 0.22), Color(0.6, 0.5, 0.38)][variant % 8]
	var glass := Color(0.1, 0.13, 0.16)
	var tyre := Color(0.06, 0.06, 0.06)
	var trim := Color(0.12, 0.12, 0.12)
	var hw := 0.92
	var front := 2.3
	var back := -2.3
	var wheel_z := [1.45, -1.45]
	match kind:
		"estate":
			# the long roof right to the back, upright tailgate: a Swedish estate
			front = 2.45; back = -2.45
			g.box(-hw, 0.32, back, hw, 0.95, front, paint)
			g.box(-hw + 0.06, 0.95, -2.35, hw - 0.06, 1.42, 0.95, glass)
			g.box(-hw + 0.04, 1.4, -2.38, hw - 0.04, 1.5, 0.9, paint)
			g.box(-hw + 0.1, 1.5, -1.9, -hw + 0.18, 1.56, 0.5, Color(0.6, 0.6, 0.62))     # roof rails
			g.box(hw - 0.18, 1.5, -1.9, hw - 0.1, 1.56, 0.5, Color(0.6, 0.6, 0.62))
			g.box(-hw - 0.01, 0.32, back, hw + 0.01, 0.48, front, trim)
			wheel_z = [1.55, -1.5]
		"hatch":
			front = 2.0; back = -2.0; hw = 0.86
			g.box(-hw, 0.3, back, hw, 0.92, front, paint)
			g.box(-hw + 0.06, 0.92, -1.8, hw - 0.06, 1.38, 0.75, glass)
			g.box(-hw + 0.04, 1.36, -1.75, hw - 0.04, 1.45, 0.7, paint)
			g.box(-hw - 0.01, 0.3, back, hw + 0.01, 0.44, front, trim)
			wheel_z = [1.3, -1.3]
		"suv":
			front = 2.4; back = -2.4; hw = 0.96
			g.box(-hw, 0.42, back, hw, 1.15, front, paint)
			g.box(-hw + 0.06, 1.15, -2.25, hw - 0.06, 1.68, 1.0, glass)
			g.box(-hw + 0.04, 1.66, -2.3, hw - 0.04, 1.78, 0.95, paint)
			g.box(-hw - 0.02, 0.4, back, hw + 0.02, 0.62, front, trim)
			wheel_z = [1.5, -1.5]
		"van":
			front = 2.6; back = -2.6; hw = 1.0
			g.box(-hw, 0.35, back, hw, 2.2, 1.6, Color(0.95, 0.95, 0.93))
			g.box(-hw, 0.35, 1.6, hw, 1.15, front, Color(0.95, 0.95, 0.93))
			g.box(-hw + 0.05, 1.15, 1.2, hw - 0.05, 1.95, 1.62, glass)
			g.box(-hw - 0.01, 0.9, -2.0, hw + 0.01, 1.2, 1.0, [Color(0.9, 0.5, 0.1), Color(0.1, 0.35, 0.7), Color(0.85, 0.75, 0.1)][variant % 3])   # a firm's stripe
			wheel_z = [1.7, -1.8]
		"camper":
			front = 3.4; back = -3.4; hw = 1.12
			g.box(-hw, 0.45, back, hw, 3.0, 2.2, Color(0.96, 0.95, 0.92))
			g.box(-hw, 0.45, 2.2, hw, 1.4, front, Color(0.96, 0.95, 0.92))
			g.box(-hw + 0.05, 1.4, 2.1, hw - 0.05, 2.2, 2.6, glass)
			g.box(-hw - 0.01, 1.5, -2.6, hw + 0.01, 2.2, 0.5, glass)
			g.box(-hw - 0.01, 0.8, back, hw + 0.01, 1.0, 2.2, Color(0.2, 0.3, 0.5))
			wheel_z = [2.4, -2.0]
		"timber":
			# a cab and a load of logs: the forest road's own lorry
			front = 6.5; back = -6.0; hw = 1.25
			var cab: Color = [Color(0.85, 0.12, 0.1), Color(0.15, 0.3, 0.55), Color(0.92, 0.92, 0.9)][variant % 3]
			g.box(-hw, 0.7, 4.3, hw, 3.1, front, cab)
			g.box(-hw + 0.05, 2.0, 6.0, hw - 0.05, 2.9, 6.52, glass)
			g.box(-hw + 0.1, 0.8, back, hw - 0.1, 1.2, 4.2, trim)
			for sz in [3.6, -0.5, -5.5]:
				for sx in [-1.2, 1.2]: g.box(sx - 0.08, 1.2, sz - 0.08, sx + 0.08, 3.4, sz + 0.08, trim)    # bunks
			var wood := Color(0.55, 0.4, 0.26)
			for row in 3:
				for k in 4 - row:
					var x := -0.9 + (k + row * 0.5) * 0.6
					g.box(x - 0.27, 1.2 + row * 0.5, -5.8, x + 0.27, 1.72 + row * 0.5, 3.8, wood)
			g.box(-1.0, 1.2, 3.8, 1.0, 2.6, 3.85, Color(0.85, 0.72, 0.55))      # cut ends
			g.box(-1.0, 1.2, -5.85, 1.0, 2.6, -5.8, Color(0.85, 0.72, 0.55))
			wheel_z = [5.4, 1.0, -3.8, -5.0]
		"bus", "bus_is":
			# a red regional bus (in Iceland a yellow one, as Reykjavík's Strætó)
			front = 6.0; back = -6.0; hw = 1.27
			var red := CityBus.YELLOW if kind == "bus_is" else Color(0.78, 0.1, 0.08)
			g.box(-hw, 0.4, back, hw, 3.1, front, red)
			g.box(-hw - 0.01, 1.4, -5.6, hw + 0.01, 2.6, 5.7, glass)
			g.box(-hw + 0.05, 1.0, 5.6, hw - 0.05, 2.8, 6.02, glass)
			g.box(-hw - 0.01, 0.4, back, hw + 0.01, 0.75, front, Color(0.9, 0.85, 0.75))
			g.box(-0.9, 2.75, 6.0, 0.9, 3.0, 6.04, Color(1.0, 0.65, 0.1))      # the destination board
			wheel_z = [4.2, -3.8]
	var wy := 0.36
	for wz in wheel_z:
		for sx in [-hw + 0.05, hw - 0.05]:
			g.box(sx - 0.14, 0.0, wz - wy, sx + 0.14, wy * 2.0, wz + wy, tyre)
	# lights on, always: two headlamps and two tail lamps
	var ly := 0.75 if kind in ["estate", "hatch", "suv"] else 0.95
	for sx in [-hw + 0.22, hw - 0.22]:
		lamp.box(sx - 0.16, ly, front - 0.02, sx + 0.16, ly + 0.14, front + 0.03, Color.WHITE)
		tail.box(sx - 0.14, ly + 0.05, back - 0.03, sx + 0.14, ly + 0.22, back + 0.02, Color.WHITE)
	return [g.to_mesh(), lamp.to_mesh(), tail.to_mesh()]

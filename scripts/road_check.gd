class_name RoadCheck
extends RefCounted
## `--roadcheck` (with --shot): inspects every road of a region once the world is built, the way a
## road engineer would walk it, and reports what's wrong with where it is:
##   grade      steeper than the road's kind allows over 10 m
##   bump       the grade changes sharply (a crest or dip a car would jump or bottom out on)
##   corner     a sharp kink in plan, tighter than its speed allows
##   buried     the ground pokes up through the asphalt somewhere across the carriageway
##   step       where it meets or crosses another road, the two surfaces aren't at one height
##   overlap    it runs along on top of another road (two roads in one place)
##   dead end   an end that meets no other road (and isn't a deliberate turning head)
##   in water   on the sea, a lake or a river with no bridge under it
##   blocked    something solid stands on the carriageway (a building, a wall, a tree, a post)
## and draws a map of them: user://roadcheck_<region>.png (roads grey, problems coloured).

const LIM := {"main": 0.085, "road": 0.09, "street": 0.10, "pass": 0.12, "tundra": 0.10, "track": 0.14, "walk": 0.16, "cycle": 0.08}
const COLS := {"grade": Color(1, 0.55, 0), "bump": Color(1, 0.9, 0), "corner": Color(0.9, 0.3, 1), "buried": Color(0.6, 0.3, 0.1),
	"step": Color(1, 0, 0), "overlap": Color(0, 0.8, 1), "dead end": Color(1, 0.2, 0.6), "in water": Color(0, 0.3, 1), "blocked": Color(0.1, 0.1, 0.1)}

static func _near_other(L: NorwayLand, p: Vector2, ri: int, extra: float) -> Array:
	## The nearest point of another road's centreline to p: [road index, distance, height, direction, width]
	var key := int(floor(p.x / 20.0)) * 100000 + int(floor(p.y / 20.0))
	var best := [-1, INF, NAN, Vector2.ZERO, 0.0, Vector2.ZERO]
	if not L.road_cells.has(key): return best
	for e in L.road_cells[key]:
		if e[0] == ri: continue
		var o: Dictionary = L.roads[e[0]]
		var op: PackedVector2Array = o.pts
		var oh: PackedFloat32Array = o.h
		var q: int = e[1]
		if q >= op.size() - 1: continue
		var a := op[q]
		var b := op[q + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best[1]:
			best = [e[0], d, lerpf(oh[q], oh[q + 1], t), ab.normalized(), float(o.w), a + ab * t]
	return best

static func run(L: NorwayLand, col: CityCollision, label: String, kinds_skip := ["walk", "cycle"]) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var found := {}
	for k in COLS: found[k] = []
	var per_kind := {}
	var add := func(cat: String, p: Vector2, r: Dictionary, val: float) -> void:
		found[cat].append([p, r.name, r.kind, val])
	var total_len := 0.0
	for ri in L.roads.size():
		var r: Dictionary = L.roads[ri]
		if r.kind in kinds_skip: continue
		var pts: PackedVector2Array = r.pts
		var h: PackedFloat32Array = r.h
		var w: float = r.w
		if pts.size() < 2: continue
		var cum := PackedFloat32Array([0.0])
		for k in range(1, pts.size()): cum.append(cum[k - 1] + pts[k].distance_to(pts[k - 1]))
		var L_len := cum[cum.size() - 1]
		total_len += L_len
		per_kind[r.kind] = per_kind.get(r.kind, 0.0) + L_len
		var lim: float = LIM.get(r.kind, 0.1)
		# --- grade and bumps, over 10 m windows
		var last_flag := {"grade": -99.0, "bump": -99.0, "corner": -99.0, "buried": -99.0, "step": -99.0, "in water": -99.0, "blocked": -99.0}
		var j := 0
		var prev_g := NAN
		for k in pts.size():
			while j < pts.size() - 1 and cum[j] - cum[k] < 10.0: j += 1
			if cum[j] - cum[k] < 5.0: break
			var g := (h[j] - h[k]) / (cum[j] - cum[k])
			if absf(g) > lim + 0.005 and cum[k] - last_flag.grade > 20.0:
				last_flag.grade = cum[k]
				add.call("grade", pts[k], r, absf(g))
			if not is_nan(prev_g) and absf(g - prev_g) > 0.06 and cum[k] - last_flag.bump > 20.0 and k % 2 == 0:
				last_flag.bump = cum[k]
				add.call("bump", pts[k], r, absf(g - prev_g))
			if k % 2 == 0: prev_g = g
		# --- corners: the turn over ~8 m
		for k in range(1, pts.size() - 1):
			var a := k
			while a > 0 and cum[k] - cum[a] < 4.0: a -= 1
			var b := k
			while b < pts.size() - 1 and cum[b] - cum[k] < 4.0: b += 1
			if a == k or b == k: continue
			var d1 := (pts[k] - pts[a]).normalized()
			var d2 := (pts[b] - pts[k]).normalized()
			var ang := absf(d1.angle_to(d2))
			var tight := 0.9 if r.kind == "pass" or r.kind == "track" else (0.45 if r.kind == "main" else 0.7)
			if ang > tight and cum[k] - last_flag.corner > 20.0:
				last_flag.corner = cum[k]
				add.call("corner", pts[k], r, rad_to_deg(ang))
		# --- across the carriageway: buried, in water, blocked; and meeting other roads
		var overlap_run := 0.0
		var overlap_at := Vector2.ZERO
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var seg := a.distance_to(b)
			var dir := (b - a) / maxf(seg, 0.001)
			var nrm := Vector2(-dir.y, dir.x)
			var y := h[k]
			var on_bridge := L.bridge_y(a.x, a.y) > -90.0 if L.has_method("bridge_y") else false
			# (a ford is meant to be down in the river between its banks)
			var ford: bool = L is IcelandLand and r.kind == "track" and not is_nan((L as IcelandLand).river_at(a.x, a.y, 6.0))
			if not on_bridge and not ford:
				for f: float in [-0.95, -0.5, 0.0, 0.5, 0.95]:
					var q := a + nrm * w * f
					var gy := L.terrain(q.x, q.y)
					if gy > y + 0.1 and cum[k] - last_flag.buried > 15.0:
						last_flag.buried = cum[k]
						add.call("buried", q, r, gy - y)
						break
				var wet := false
				if L.has_method("sd") and L.sd(a.x, a.y) < -1.0 and L.terrain(a.x, a.y) < City.WATER_Y: wet = true
				if not L.lake_at(a.x, a.y).is_empty(): wet = true
				if L is IcelandLand and r.kind != "track" and not is_nan((L as IcelandLand).river_at(a.x, a.y)) and L.terrain(a.x, a.y) < y - 0.6: wet = true
				if wet and cum[k] - last_flag["in water"] > 20.0:
					last_flag["in water"] = cum[k]
					add.call("in water", a, r, 0.0)
			for f: float in [-0.5, 0.0, 0.5]:
				var q := a + nrm * w * f
				if col.hits(q.x, q.y, y + 0.9, 0.35) and cum[k] - last_flag.blocked > 12.0:
					last_flag.blocked = cum[k]
					add.call("blocked", q, r, 0.0)
					break
			# another road here?
			var o := _near_other(L, a, ri, 0.0)
			if o[0] >= 0 and o[1] < w + float(o[4]) - 0.5:
				var od: Vector2 = o[3]
				var along := absf(dir.dot(od)) > 0.9
				# (the two surfaces compared at one spot: the other road's point, and this road's
				# height right there)
				var oq: Vector2 = o[5]
				var yq := h[k]
				var bdq := INF
				for kk in range(maxi(0, k - 2), mini(pts.size() - 1, k + 3)):
					var sa := pts[kk]
					var sb := pts[kk + 1]
					var tq := clampf((oq - sa).dot(sb - sa) / maxf((sb - sa).length_squared(), 0.0001), 0.0, 1.0)
					var dq := oq.distance_to(sa.lerp(sb, tq))
					if dq < bdq:
						bdq = dq; yq = lerpf(h[kk], h[kk + 1], tq)
				if o[1] < maxf(w, float(o[4])) and absf(float(o[2]) - yq) > 0.15 and cum[k] - last_flag.step > 15.0:
					last_flag.step = cum[k]
					add.call("step", a, r, absf(float(o[2]) - yq))
				if along and o[1] < (w + float(o[4])) * 0.8:
					if overlap_run == 0.0: overlap_at = a
					overlap_run += seg
				else:
					if overlap_run > 14.0: add.call("overlap", overlap_at, r, overlap_run)
					overlap_run = 0.0
			else:
				if overlap_run > 14.0: add.call("overlap", overlap_at, r, overlap_run)
				overlap_run = 0.0
		if overlap_run > 14.0: add.call("overlap", overlap_at, r, overlap_run)
		# --- the ends
		var term: String = r.get("terminus", "")
		var loop := pts[0].distance_to(pts[pts.size() - 1]) < 1.0      # (a ring road meets itself)
		for e in ([] if loop else [0, pts.size() - 1]):
			var p := pts[e]
			var o := _near_other(L, p, ri, 0.0)
			var joined: bool = o[0] >= 0 and o[1] < w + float(o[4]) + 2.0
			var meant: bool = term == "both" or (term == "start" and e == 0) or (term == "end" and e > 0)
			if not joined and not meant:
				# (a road that runs off the region's edge to meet another region's road is fine)
				if L.contains(p.x, p.y) and L.contains(p.x + 30, p.y) and L.contains(p.x - 30, p.y) and L.contains(p.x, p.y + 30) and L.contains(p.x, p.y - 30):
					add.call("dead end", p, r, 0.0)
	# --- report
	var out := {}
	var lines := []
	lines.append("roadcheck %s: %d roads, %.1f km (%s), %d ms" % [label, L.roads.size(), total_len / 1000.0, ", ".join(per_kind.keys().map(func(k): return "%s %.1f km" % [k, per_kind[k] / 1000.0])), Time.get_ticks_msec() - t0])
	for cat in COLS:
		var list: Array = found[cat]
		out[cat] = list.size()
		var by_road := {}
		for f in list: by_road[f[1]] = by_road.get(f[1], 0) + 1
		var worst := by_road.keys()
		worst.sort_custom(func(a, b): return by_road[a] > by_road[b])
		lines.append("  %-9s %5d   %s" % [cat, list.size(), ", ".join(worst.slice(0, 6).map(func(n): return "%s ×%d" % [n, by_road[n]]))])
	for ln in lines: printerr(ln)
	# a few examples of each, with where
	for cat in COLS:
		var list: Array = found[cat]
		for f in list.slice(0, 4):
			printerr("    %s: %s (%s) at %.0f, %.0f  %.2f" % [cat, f[1], f[2], f[0].x, f[0].y, f[3]])
	# every finding, for reading through: user://roadcheck_<region>.txt
	var fa := FileAccess.open("user://roadcheck_%s.txt" % label, FileAccess.WRITE)
	if fa:
		for cat in COLS:
			for f in found[cat]:
				fa.store_line("%s\t%s\t%s\t%.0f\t%.0f\t%.2f" % [cat, f[1], f[2], f[0].x, f[0].y, f[3]])
		fa.close()
	_draw_map(L, found, label)
	out["found"] = found
	return out

static func _draw_map(L: NorwayLand, found: Dictionary, label: String) -> void:
	var s := 0.5        # px per metre
	var W := int((L.X1 - L.X0) * s)
	var H := int((L.Z1 - L.Z0) * s)
	if W * H > 40000000: s = 0.25; W = int((L.X1 - L.X0) * s); H = int((L.Z1 - L.Z0) * s)
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	img.fill(Color(0.93, 0.93, 0.9))
	# land faintly, the sea blue
	for j in range(0, H, 2):
		for i in range(0, W, 2):
			var x := L.X0 + i / s
			var z := L.Z0 + j / s
			var c := Color(0.75, 0.84, 0.92) if L.terrain(x, z) < City.WATER_Y + 0.2 else Color(0.9, 0.9, 0.86)
			img.fill_rect(Rect2i(i, j, 2, 2), c)
	for r in L.roads:
		var pts: PackedVector2Array = r.pts
		var c := Color(0.35, 0.35, 0.35) if r.kind in ["main", "road"] else (Color(0.55, 0.55, 0.55) if r.kind == "street" else Color(0.7, 0.62, 0.5))
		for k in pts.size() - 1:
			var a := (pts[k] - Vector2(L.X0, L.Z0)) * s
			var b := (pts[k + 1] - Vector2(L.X0, L.Z0)) * s
			var n := maxi(1, int(a.distance_to(b)))
			for t in n + 1:
				var q := a.lerp(b, float(t) / n)
				var rad := maxi(1, int(r.w * s))
				img.fill_rect(Rect2i(int(q.x) - rad / 2, int(q.y) - rad / 2, rad, rad), c)
	for cat in found:
		var c: Color = COLS[cat]
		for f in found[cat]:
			var q: Vector2 = (f[0] - Vector2(L.X0, L.Z0)) * s
			img.fill_rect(Rect2i(int(q.x) - 3, int(q.y) - 3, 7, 7), c)
	img.save_png("user://roadcheck_%s.png" % label)

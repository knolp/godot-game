class_name Abo
extends Fyrisstad
## Åbo (Turku) on Finland's east coast, built exactly from its plan (data/abo.json, eleven eras of
## growth from the trading place at Koroinen to the ferry harbour). The Finland builder (north.gd)
## asks it for the ground (the coast, two new islands, the Aura's valley), adds its streets to the
## region's roads, then has it put up the buildings and the landmarks, plant its trees and colour
## the ground and the map. Everything else comes from the town builder it extends (fyrisstad.gd).

const ABO_DATA := "res://data/abo.json"

var shore := PackedInt32Array()   # signed distance to the sea, metres (+ land), 4 m cells
var shore_w := 0
var shore_h := 0
var hills := []                   # [centre, radius]
const QUAY := 2.4                 # the quays stand this high over the Aura
const QUAY_W := 11.0              # and reach this far from the water's edge
var sea_bridge_ends := []         # where the bridges over the sound come ashore
var cath_c := Vector2.ZERO
var castle_c := Vector2.ZERO

func _init(north) -> void:
	super(north, ABO_DATA)
	if not ok: return
	area = "Åbo"
	river_top = 4.2
	river_end = City.WATER_Y + 0.05
	snow_roofs = false
	sign_set = "finland"
	shore_w = int(D.shore_w)
	for row in D.shore:
		for v in String(row).split(","): shore.append(int(v))
	shore_h = shore.size() / shore_w
	for k in D.hills: hills.append([Vector2(D.hills[k][0][0], D.hills[k][0][1]), float(D.hills[k][1])])
	# the cathedral and the castle from their footprints: the biggest of each
	var best := {}
	for b in D.buildings:
		if b.k != "cathedral" and b.k != "castle": continue
		var poly := _poly(b.p)
		var f := _frame(poly)
		var a: float = f[3] * f[4]
		if not best.has(b.k) or a > best[b.k][0]: best[b.k] = [a, f[0]]
	cath_c = best["cathedral"][1]
	castle_c = best["castle"][1]
	pads = [[cath_c, 40.0], [castle_c, 40.0]]
	span_margin = 10.0
	river_box = river_box.grow(120.0)

## Signed distance to the sea at (x, z), metres (+ land); 60 outside the plan.
func shore_d(x: float, z: float) -> float:
	var fx := (x - box.position.x) / 4.0 - 0.5
	var fz := (z - box.position.y) / 4.0 - 0.5
	# outside the plan, the plan's own edge carries on (it used to say "land" everywhere out there,
	# which raised a thin strip of shore out of the open sea along the plan's edges)
	fx = clampf(fx, 0.0, shore_w - 1.001)
	fz = clampf(fz, 0.0, shore_h - 1.001)
	var i := int(fx); var j := int(fz)
	var u := fx - i; var w := fz - j
	var n := j * shore_w + i
	return lerpf(lerpf(shore[n], shore[n + 1], u), lerpf(shore[n + shore_w], shore[n + shore_w + 1], u), w)

## The land from the shore: a low bank, then a gentle rise inland, the old hills on top.
func _land(x: float, z: float, sd: float) -> float:
	var h: float
	if sd < -6.0: h = City.WATER_Y - 2.2 - minf(-sd - 6.0, 40.0) * 0.25
	elif sd < 5.0: h = lerpf(City.WATER_Y - 2.2, 1.6, smoothstep(-6.0, 5.0, sd))
	else: h = 1.6 + minf(sd - 5.0, 140.0) * 0.05
	# up towards the hills west of the town (the land outside it is 20 m and more)
	h += maxf(0.0, 560.0 - x) * 0.045 * smoothstep(5.0, 60.0, sd)
	h += 1.2 * sin(x / 157.0 + 0.7) * sin(z / 193.0 + 0.2) * smoothstep(5.0, 40.0, sd)
	for hl in hills:
		var d := Vector2(x, z).distance_to(hl[0])
		h += 6.0 * exp(-pow(d / float(hl[1]), 2.0)) * smoothstep(0.0, 15.0, sd)
	return h

func ground(x: float, z: float, nat: float) -> float:
	if not ok: return nat
	var w := _blend(x, z)
	if w <= 0.0: return nat
	var sd := shore_d(x, z)
	var h := _land(x, z, sd)
	# out in the open water the sea floor is the sea's own, so it meets the sea round it smoothly
	if sd < -6.0: h = lerpf(h, minf(nat, -8.0), smoothstep(-6.0, -30.0, sd))
	var q := river_q(x, z)
	if q.x < 150.0:
		# the Aura's valley: banks a little over the water, rising at 8 % and fading out by 150 m
		var wy := water_y(q.y)
		var valley := minf(h, wy + 1.9 + maxf(0.0, q.x - RW * 0.5 - 4.0) * 0.08)
		h = lerpf(valley, h, smoothstep(70.0, 150.0, q.x))
		# the quays: flat along both banks at QUAY over the water, a wall down into the channel
		h = lerpf(wy + QUAY, h, smoothstep(RW * 0.5 + QUAY_W, RW * 0.5 + QUAY_W + 14.0, q.x))
		if q.x < RW * 0.5 + 2.0:
			h = lerpf(wy - 2.2, h, smoothstep(RW * 0.5 - 2.0, RW * 0.5 + 2.0, q.x))
	for p in pads:
		var c: Vector2 = p[0]
		var r: float = p[1]
		var d := Vector2(x, z).distance_to(c)
		if d < r * 1.7:
			if not pad_y.has(c): pad_y[c] = _land(c.x, c.y, shore_d(c.x, c.y))
			var keep := 1.0 - smoothstep(RW * 0.5 + 10.0, RW * 0.5 + 64.0, q.x)
			h = lerpf(lerpf(pad_y[c], h, smoothstep(r, r * 1.7, d)), h, keep)
	return lerpf(nat, h, w)

func road_ground(x: float, z: float, h: float) -> float:
	return h

## The ground on the quays (walkable, flat), or -INF away from them.
func quay_y(x: float, z: float) -> float:
	var q := river_q(x, z)
	if q.x < RW * 0.5 or q.x > RW * 0.5 + QUAY_W: return -INF
	return water_y(q.y) + QUAY + 0.05

## A street's heights along its points: on the ground; a street that crosses the Aura or the sound
## rises to a deck over the water on gentle ramps; then smoothed a little.
func street_profile(pts: PackedVector2Array) -> PackedFloat32Array:
	var h := PackedFloat32Array()
	var lift := PackedFloat32Array()
	var over_river := false
	var over_sea := false
	var meets_sea_bridge := false
	for e in sea_bridge_ends:
		if (e as Vector2).distance_to(pts[0]) < 8.0 or (e as Vector2).distance_to(pts[pts.size() - 1]) < 8.0: meets_sea_bridge = true
	for p in pts:
		h.append(S.terrain(p.x, p.y))
		if river_q(p.x, p.y).x < RW * 0.5: over_river = true
		if inside(p.x, p.y) and shore_d(p.x, p.y) < -1.0: over_sea = true
	lift.resize(pts.size())
	for k in pts.size():
		var p := pts[k]
		var want := -INF
		var q0 := river_q(p.x, p.y)
		if over_river or q0.x < RW * 0.5 + 14.0:
			var q := q0
			want = maxf(want, lerpf(water_y(q.y) + QUAY + 0.2, -INF if q.x > RW * 0.5 + 40.0 else h[k], smoothstep(RW * 0.5 + QUAY_W, RW * 0.5 + 40.0, q.x)))
		if over_sea or (meets_sea_bridge and shore_d(p.x, p.y) < 36.0):
			want = maxf(want, lerpf(2.8, h[k], smoothstep(6.0, 36.0, shore_d(p.x, p.y))))
		lift[k] = want
	for k in pts.size(): h[k] = maxf(h[k], lift[k])
	# ramps no steeper than 8 %, both ways
	for pass_i in 2:
		for a in range(1, pts.size()):
			var d := pts[a].distance_to(pts[a - 1])
			if lift[a] > -INF or lift[a - 1] > -INF: h[a] = maxf(h[a], h[a - 1] - 0.08 * d)
		for a in range(pts.size() - 2, -1, -1):
			var d := pts[a].distance_to(pts[a + 1])
			if lift[a] > -INF or lift[a + 1] > -INF: h[a] = maxf(h[a], h[a + 1] - 0.08 * d)
	var out := h.duplicate()
	for pass_i in 2:
		var src := out.duplicate()
		for a in range(1, pts.size() - 1):
			var sm := 0.0
			var n := 0
			for b in range(maxi(0, a - 2), mini(pts.size(), a + 3)):
				sm += src[b]; n += 1
			out[a] = sm / n
			if lift[a] > -INF: out[a] = maxf(out[a], h[a])      # a deck never sags into its ramp
	return out

## The roads must not fill the river's channel or the sea next to a quay.
func keep_ground(x: float, z: float) -> bool:
	return river_q(x, z).x < RW * 0.5 + 2.0 or (inside(x, z) and shore_d(x, z) < -3.0)

# ---------------------------------------------------------------- streets
## The plan's streets as the region's roads; the old Häme road meets the lane from Kuusijärvi.
func add_roads() -> void:
	var n := 0
	var joined := false
	for r in D.roads:
		var ctrl := []
		for q in r.p: ctrl.append(Vector2(q[0], q[1]))
		if ctrl.size() < 2: continue
		if not joined:
			for e in [0, ctrl.size() - 1]:
				if (ctrl[e] as Vector2).distance_to(Vector2(302, -1000)) < 6.0:
					if e == 0: ctrl.push_front(Vector2(236, -1000))
					else: ctrl.push_back(Vector2(236, -1000))
					joined = true
					break
		var hw: float = maxf(1.3, float(r.w) * 0.5)
		if r.k == "path": hw = 1.2
		if true:
			var wet := false
			for q in ctrl: if shore_d(q.x, q.y) < -1.0: wet = true
			if wet:
				sea_bridge_ends.append(ctrl[0])
				sea_bridge_ends.append(ctrl[ctrl.size() - 1])
		S.roads.append({"pts": NorthLand._spline(ctrl, 4.0), "w": hw, "main": false, "street": true, "path": r.k == "path",
			"name": "%s %d" % [area, n]})
		n += 1

var decks := []          # [a, b, ya, yb, half width]: bridge decks, for the ground under a car or a walker
var deck_box := Rect2()

func _bridge_span(A, col: CityCollision, r: Dictionary, pts: PackedVector2Array, rh: PackedFloat32Array, w: float, i0: int, i1: int, stone: Color) -> void:
	super(A, col, r, pts, rh, w, i0, i1, stone)
	for k in range(i0, i1):
		decks.append([pts[k], pts[k + 1], rh[k] + 0.12, rh[k + 1] + 0.12, w + 0.3])
		var bounds := Rect2(pts[k], Vector2.ZERO).expand(pts[k + 1]).grow(w + 1.0)
		deck_box = bounds if deck_box.size == Vector2.ZERO else deck_box.merge(bounds)

## The deck's surface at (x, z), or -INF off the bridges.
func deck_y(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if decks.is_empty() or not deck_box.has_point(p): return -INF
	var best := -INF
	for d in decks:
		var a: Vector2 = d[0]
		var b: Vector2 = d[1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(q) < d[4]:
			var t := 0.0 if a == b else clampf((q - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
			best = maxf(best, lerpf(d[2], d[3], t))
	return best

## Bridges: over the Aura as in the town builder, and the long ones over the sound to the islands.
func _bridges(A, col: CityCollision) -> void:
	super(A, col)
	var stone := City.col(0x8a8680)
	var n := 0
	for r in S.roads:
		if not String(r.get("name", "")).begins_with(area): continue
		var pts: PackedVector2Array = r.pts
		var k := 0
		while k < pts.size():
			if shore_d(pts[k].x, pts[k].y) > -1.0:
				k += 1
				continue
			var i0 := maxi(0, k - 1)
			while i0 > 0 and shore_d(pts[i0].x, pts[i0].y) < 10.0: i0 -= 1
			var i1 := k
			while i1 < pts.size() - 1 and shore_d(pts[i1].x, pts[i1].y) <= 10.0: i1 += 1
			if i1 > i0:
				_bridge_span(A, col, r, pts, r.h, r.w, i0, i1, stone)
				# piers down to the sea bed every 16 m
				var acc := 0.0
				for q in range(i0, i1):
					acc += pts[q].distance_to(pts[q + 1])
					if acc > 16.0:
						acc = 0.0
						var p := pts[q]
						var y: float = r.h[q]
						A.P.box(p.x - 1.2, City.WATER_Y - 6.0, p.y - 1.2, p.x + 1.2, y - 1.3, p.y + 1.2, stone.darkened(0.15))
						col.add_circle(p.x, p.y, 1.3, City.WATER_Y - 6.0, y - 1.3)
				n += 1
			k = i1 + 1
	print("  %s: %d bridges over the sea" % [area, n])

# ---------------------------------------------------------------- landmarks
## The Aura's quays: a granite wall from the water up to the quay, a paved strip along the top,
## on both banks from the town's west end to the mouth.
func _quays(A, col: CityCollision) -> void:
	var granite := City.col(0x8a8884)
	var paving := City.col(0x9a9894)
	var P: GeoBuilder = A.P
	for e: float in [-1.0, 1.0]:
		for k in river.size() - 1:
			var a := river[k]; var b := river[k + 1]
			var na := _normal_at(river, k)
			var nb := _normal_at(river, k + 1)
			var ya := water_y(river_s[k]) + QUAY
			var yb := water_y(river_s[k + 1]) + QUAY
			var wa: Vector2 = a + na * RW * 0.5 * e
			var wb: Vector2 = b + nb * RW * 0.5 * e
			var ta: Vector2 = a + na * (RW * 0.5 + QUAY_W - 1.0) * e
			var tb: Vector2 = b + nb * (RW * 0.5 + QUAY_W - 1.0) * e
			if shore_d(wa.x, wa.y) < 2.0 and shore_d(wb.x, wb.y) < 2.0: continue     # at the mouth: the sea
			var inward := Vector3(-na.x * e, 0, -na.y * e)
			P.face([_v(wa, ya - 4.4), _v(wb, yb - 4.4), _v(wb, yb + 0.05), _v(wa, ya + 0.05)], inward, granite)
			P.face([_v(wa, ya + 0.06), _v(wb, yb + 0.06), _v(tb, yb + 0.06), _v(ta, ya + 0.06)], Vector3.UP, paving)
			if not (S.mask_at(wa.x, wa.y) & NorthLand.M_ROAD): col.add_circle(wa.x, wa.y, 0.2, ya - 0.6, ya + 0.9)

func _landmarks(A, B: GeoBuilder, col: CityCollision) -> void:
	_quays(A, col)
	_tuomiokirkko(A, B, col)
	_linna(A, B, col)
	_fori(A, col)

## Turku Cathedral: a long brick hall church on Unikankare, steep dark roofs, and at its west end the
## square brick tower with a tall green spire, seen from all over the town and from the sea.
func _tuomiokirkko(A, B: GeoBuilder, col: CityCollision) -> void:
	var brick := City.finish(City.col(0x8a3a2c), "brick")
	var roof := City.col(0x34383a)
	var copper := City.col(0x4f7a68)
	var y := float(pad_y.get(cath_c, S.terrain(cath_c.x, cath_c.y))) - 0.3
	var y0 := y - 3.0
	var parts := []
	for b in D.buildings:
		if b.k == "cathedral": parts.append(_frame(_poly(b.p)))
	parts.sort_custom(func(a, b): return a[3] * a[4] > b[3] * b[4])
	var nave: Array = parts[0]
	for k in parts.size():
		var f: Array = parts[k]
		var poly := PackedVector2Array([f[0] - f[1] * f[3] * 0.5 - f[2] * f[4] * 0.5, f[0] + f[1] * f[3] * 0.5 - f[2] * f[4] * 0.5,
			f[0] + f[1] * f[3] * 0.5 + f[2] * f[4] * 0.5, f[0] - f[1] * f[3] * 0.5 + f[2] * f[4] * 0.5])
		var square: bool = absf(f[3] - f[4]) < 2.0
		if square:
			# the tower: brick to 50 m, a cornice, the spire to 88 m
			_walls(B, poly, y0, y + 50.0, brick)
			B.face([_v(poly[0], y + 50.0), _v(poly[1], y + 50.0), _v(poly[2], y + 50.0), _v(poly[3], y + 50.0)], Vector3.UP, roof)
			var c: Vector2 = f[0]
			_walls(B, PackedVector2Array([c + (poly[0] - c) * 1.06, c + (poly[1] - c) * 1.06, c + (poly[2] - c) * 1.06, c + (poly[3] - c) * 1.06]), y + 46.0, y + 47.2, City.col(0xd8cdb8))
			for d: Vector2 in [f[1], -f[1], f[2], -f[2]]:
				var cc: Vector2 = c + d * (f[3] * 0.5 + 0.05)
				var t := Vector2(-d.y, d.x)
				B.face([_v(cc - t * 1.8, y + 39.0), _v(cc + t * 1.8, y + 39.0), _v(cc + t * 1.8, y + 42.6), _v(cc - t * 1.8, y + 42.6)], Vector3(d.x, 0, d.y), City.col(0xd8cdb8))
			_spire(B, c, y + 50.0, f[3] * 0.48, 38.0, copper)
			col.add_box(minf(poly[0].x, minf(poly[1].x, minf(poly[2].x, poly[3].x))), minf(poly[0].y, minf(poly[1].y, minf(poly[2].y, poly[3].y))),
				maxf(poly[0].x, maxf(poly[1].x, maxf(poly[2].x, poly[3].x))), maxf(poly[0].y, maxf(poly[1].y, maxf(poly[2].y, poly[3].y))), y0, y + 50.0)
		else:
			var wh := 20.0 if k == 0 else 18.0
			_walls(B, poly, y0, y + wh, brick)
			_roof(B, f, y + wh, f[4] * 0.62, 0.5, 0.0, roof, brick)
			for e: float in [-1.0, 1.0]:
				var n_out: Vector2 = f[2] * e
				var t0: float = -f[3] * 0.5 + 6.0
				while t0 < f[3] * 0.5 - 5.0:
					_lancet(A, f[0] + f[1] * t0 + n_out * (f[4] * 0.5 + 0.07), n_out, y + 5.0, 10.0, 1.8)
					t0 += 7.5
			_solid(col, f, y0, y + wh + f[4] * 0.6)
	_floodlight(A, nave[0] + nave[2] * (nave[4] * 0.5 + 12.0), y)

## Turku Castle at the river mouth: the tall white medieval keep with steep dark hipped roofs,
## the lower bailey wing beside it.
func _linna(A, B: GeoBuilder, col: CityCollision) -> void:
	var white := City.col(0xe6e2d8)
	var stone := City.col(0xbab4a8)
	var roof := City.col(0x2f3236)
	var y := float(pad_y.get(castle_c, S.terrain(castle_c.x, castle_c.y))) - 0.3
	var y0 := y - 3.0
	for b in D.buildings:
		if b.k != "castle": continue
		var f := _frame(_poly(b.p))
		var poly := _poly(b.p)
		var keep: bool = f[0].distance_to(castle_c) < 1.0
		var wh := 24.0 if keep else 14.0
		_walls(B, poly, y0, y + 1.5, stone)
		_walls(B, poly, y + 1.5, y + wh, white)
		_roof(B, f, y + wh, f[4] * 0.75, 0.4, f[4] * 0.45, roof, white)
		_all_windows(A, poly, y + 3.0, 5 if keep else 3, 3.8, 5.0, 0.9, 1.6, 0.25, 777 + int(keep), false, 8.0)
		_solid(col, f, y0, y + wh + f[4] * 0.7)
		if keep:
			# two small towers at the keep's ends
			for e: float in [-1.0, 1.0]:
				var tc: Vector2 = f[0] + f[1] * (f[3] * 0.5 - 3.0) * e + f[2] * (f[4] * 0.5) * e
				_spire(B, tc, y + wh + 2.0, 2.4, 9.0, roof)
				_walls(B, PackedVector2Array([tc + Vector2(-2.2, -2.2), tc + Vector2(2.2, -2.2), tc + Vector2(2.2, 2.2), tc + Vector2(-2.2, 2.2)]), y0, y + wh + 2.0, white)
	_floodlight(A, castle_c + Vector2(0, 30), y)

## Föri, the little orange ferry across the Aura by the castle: moored at the south bank.
func _fori(A, col: CityCollision) -> void:
	var p := Vector2.ZERO
	for l in D.labels:
		if l.t == "Föri": p = Vector2(l.p[0], l.p[1])
	if p == Vector2.ZERO: return
	var q := river_q(p.x, p.y)
	var k := 0
	var best := INF
	for i in river.size():
		var d := river[i].distance_to(p)
		if d < best: best = d; k = i
	var t := (river[mini(k + 1, river.size() - 1)] - river[maxi(k - 1, 0)]).normalized()
	var n := Vector2(-t.y, t.x)
	var c := river[k] + n * (RW * 0.5 - 4.0)
	var wy := water_y(q.y)
	var hull := City.col(0xe87a1a)
	var P: GeoBuilder = A.P
	# a flat-bottomed ferry across the river: hull, deck, a small wheelhouse
	var u := n
	var L := 12.0
	var W := 4.6
	var poly := PackedVector2Array([c - u * L * 0.5 - t * W * 0.5, c + u * L * 0.5 - t * W * 0.5, c + u * L * 0.5 + t * W * 0.5, c - u * L * 0.5 + t * W * 0.5])
	_walls(P, poly, wy - 0.6, wy + 0.9, hull)
	P.face([_v(poly[0], wy + 0.9), _v(poly[1], wy + 0.9), _v(poly[2], wy + 0.9), _v(poly[3], wy + 0.9)], Vector3.UP, City.col(0x5a5e62))
	var wc := c + u * 2.5
	var wp := PackedVector2Array([wc - u * 1.4 - t * 1.2, wc + u * 1.4 - t * 1.2, wc + u * 1.4 + t * 1.2, wc - u * 1.4 + t * 1.2])
	_walls(P, wp, wy + 0.9, wy + 3.1, City.col(0xf0ece4))
	P.face([_v(wp[0], wy + 3.1), _v(wp[1], wy + 3.1), _v(wp[2], wy + 3.1), _v(wp[3], wy + 3.1)], Vector3.UP, hull)
	_all_windows(A, wp, wy + 1.4, 1, 1.0, 1.0, 0.7, 0.8, 1.0, 5151, false, 1.0)
	col.add_circle(c.x, c.y, 2.4, wy - 1.0, wy + 3.1)

# ---------------------------------------------------------------- trees
## The plan's trees standing in 2010: [x, z, scale, kind] with kind 0 forest, 1 garden, 2 oak.
func tree_list() -> Array:
	var out := []
	for t in D.trees:
		var x: float = t[0]
		var z: float = t[1]
		if S.mask_at(x, z) & NorthLand.M_ROAD or on_river(x, z) or shore_d(x, z) < 2.0: continue
		out.append([x, z, clampf(0.6 + (float(t[2]) - 2.2) * 0.25, 0.6, 1.15), int(t[3])])
	return out

# ---------------------------------------------------------------- colours
func _snow(x: float, z: float) -> float:
	return smoothstep(0.3, 0.7, World.winter(x, z))

func ground_color(x: float, z: float, h: float) -> Variant:
	if not inside(x, z): return null
	var sw := _snow(x, z)
	var sd := shore_d(x, z)
	if sd < 1.5: return City.col(0x8a9298).lerp(City.col(0x6a7a6a), 1.0 - sw)
	match _park_at(x, z):
		"square": return City.col(0xb8b8b2)
		"park": return City.col(0x6a9a42).lerp(City.col(0xe8eef0), sw)
		"oakforest": pass
	var q := river_q(x, z)
	if q.x < RW * 0.5 + 6.0: return City.col(0x7a8478).lerp(City.col(0x9aa4a8), sw)
	if _dev(x, z): return City.col(0x6f9c46).lerp(City.col(0xdfe5e8), sw)
	if _farm(x, z): return _field_col(x, z).lerp(City.col(0xeef2f4), sw)
	return null

func map_color(x: float, z: float) -> Variant:
	if not inside(x, z): return null
	var i := int((x - box.position.x) / 2.0)
	var j := int((z - box.position.y) / 2.0)
	if i >= 0 and j >= 0 and i < bld_w and j * bld_w + i < bld_g.size():
		var e := bld_g[j * bld_w + i]
		if e > 0: return Color(era_col.values()[e - 1])
	if on_river(x, z): return Color("2f6688")
	if shore_d(x, z) < 0.0: return null
	if S.mask_at(x, z) & NorthLand.M_ROAD: return null
	var sw := _snow(x, z)
	match _park_at(x, z):
		"square": return Color("cfc8b8")
		"park": return Color("8cc070").lerp(Color("eef2f3"), sw)
	if _dev(x, z): return Color("a4c486").lerp(Color("dde3e6"), sw)
	if _farm(x, z): return _field_col(x, z).lightened(0.15).lerp(Color("f2f4f5"), sw)
	return null

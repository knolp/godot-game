class_name Railway
extends RefCounted
## The railway. Midtown Central stands just outside the city's west edge. North of it the line runs
## up to Kuusijärvi in Finland; south of it, at Vestdal junction, the Norway line turns west up
## Vestdalen to Fjordbu, and the main line runs on south across the E16, through Småland's forest and
## Skåne's fields to Österby on the south coast.
##
## Two tracks: the trunk (Kuusijärvi → Central → junction → Österby) and the branch (junction →
## Fjordbu). Both are resampled every 3 m and given a gentle profile from the land before the regions
## are built; each region then cuts the trackbed into its terrain (pinning the rails to the road at
## level crossings) and keeps trees and houses off it. Meshes go in once every region exists.

const STEP := 3.0
const GRADE := 0.035
const TRUNK := 0
const BRANCH := 1
const DK := 2               # Denmark's InterCity line, København H to Aarhus H (planned offline)
const GAUGE := 1.435
const PLAT_IN := 1.75       # platform edge, from the track centre
const PLAT_OUT := 7.25
const PLAT_H := 0.58        # above the rail head

const TRUNK_CTRL := [
	Vector2(-175, -955), Vector2(-175, -890), Vector2(-175, -820), Vector2(-176, -780), Vector2(-195, -720),
	Vector2(-245, -650), Vector2(-320, -565), Vector2(-390, -480), Vector2(-438, -400), Vector2(-457, -330),
	Vector2(-458, -292), Vector2(-458, -222), Vector2(-458, -152), Vector2(-458, -100), Vector2(-458, -60),
	Vector2(-458, -10), Vector2(-457, 60), Vector2(-456, 125), Vector2(-450, 200), Vector2(-430, 280),
	Vector2(-392, 380), Vector2(-345, 500), Vector2(-312, 650), Vector2(-300, 800), Vector2(-312, 950),
	Vector2(-328, 1100), Vector2(-318, 1250), Vector2(-290, 1400), Vector2(-245, 1540), Vector2(-208, 1650),
	Vector2(-172, 1780), Vector2(-133, 1920), Vector2(-97, 2070), Vector2(-62, 2220), Vector2(-24, 2380),
	Vector2(16, 2530), Vector2(64, 2665), Vector2(112, 2765), Vector2(152, 2820), Vector2(168, 2860),
	Vector2(170, 2900), Vector2(171, 2975),
]
const BRANCH_CTRL := [
	Vector2(-458, -60), Vector2(-459, -20), Vector2(-470, 20), Vector2(-500, 55), Vector2(-545, 82),
	Vector2(-600, 97), Vector2(-660, 104), Vector2(-725, 109), Vector2(-800, 117), Vector2(-868, 131),
	Vector2(-930, 150), Vector2(-985, 169), Vector2(-1035, 186), Vector2(-1090, 205), Vector2(-1140, 224),
	Vector2(-1201, 246.5), Vector2(-1262, 268.9), Vector2(-1290, 279.3),
]
## [name, line, platform start, platform end, a point on the platform side, area, sign colour]
const STATIONS := [
	["Midtown Central", TRUNK, Vector2(-458, -290), Vector2(-458, -154), Vector2(-300, -220), "Midtown", 0x1d4f9c],
	["Kuusijärvi", TRUNK, Vector2(-175, -947), Vector2(-175, -822), Vector2(0, -880), "Suomi", 0x1d4f9c],
	["Fjordbu", BRANCH, Vector2(-1146, 226.2), Vector2(-1282, 276.3), Vector2(-1200, 150), "Norge", 0x1d4f9c],
	["Österby", TRUNK, Vector2(170.6, 2843), Vector2(171, 2968), Vector2(330, 2930), "Skåne", 0x1d4f9c],
	# Fyrisstad: platform on the town side; the town's Resecentrum (fyrisstad.gd) is the station house
	["Fyrisstad C", TRUNK, Vector2(-283, 1482), Vector2(-249, 1586), Vector2(-330, 1520), "Småland", 0x1d4f9c, "no_house"],
]

## What the station is called on signs and in the place names (in the local language).
const PLACE_NAMES := {"Fyrisstad C": "Fyrisstad C", "Midtown Central": "Midtown Central", "Kuusijärvi": "Kuusijärven asema", "Fjordbu": "Fjordbu stasjon", "Österby": "Österby station"}

var lines: Array = []        # {name, pts: PackedVector2Array, h: PackedFloat32Array, pin: PackedByteArray, len, br (viaducts: PackedByteArray)}
var sJ := 0.0                # the junction, as a distance along the trunk
var stations: Array = []     # {name, line, s0, s1, a, u, n, side, y, box, area}
var crossings: Array = []    # {line, s, p, y, road_dir, w}
var sw_branch := false       # the junction points: false = main line to Skåne, true = Norway
var root: Node3D
var barriers: Array = []     # [pivot, crossing index, up angle]
var xlamps: Array = []       # [material, crossing index, phase]
var _blink := 0.0

func _init() -> void:
	lines.append(_line("Stambanan", TRUNK_CTRL))
	lines.append(_line("Vestdalsbanen", BRANCH_CTRL))
	sJ = project(TRUNK, BRANCH_CTRL[0]).y
	for d in STATIONS:
		var li: int = d[1]
		var s0 := project(li, d[2]).y
		var s1 := project(li, d[3]).y
		if s0 > s1:
			var tmp := s0
			s0 = s1; s1 = tmp
		var a := pos2(li, s0)
		var b := pos2(li, s1)
		var u := (b - a).normalized()
		var n := Vector2(-u.y, u.x)
		var side := 1.0 if (d[4] - a).dot(n) > 0.0 else -1.0
		var bx := Rect2(a, Vector2.ZERO).expand(b).grow(PLAT_OUT + 12.0)
		stations.append({"name": d[0], "line": li, "s0": s0, "s1": s1, "a": a, "u": u, "n": n, "side": side,
			"len": a.distance_to(b), "y": 0.0, "box": bx, "area": d[5], "colour": d[6], "house": d.size() < 8 or d[7] != "no_house"})

## Denmark's line, as tools/denmark_plan.py laid it out: points every 3 m with heights already
## worked out (up on viaducts over the Great Belt and the Little Belt), and its stations.
func add_dk(R: Dictionary) -> void:
	if R.is_empty() or lines.size() != DK: return
	var pts := PackedVector2Array()
	var h := PackedFloat32Array()
	var br := PackedByteArray()
	for q in R.pts:
		pts.append(Vector2(q[0], q[1])); h.append(q[2]); br.append(int(q[3]))
	var pin := PackedByteArray()
	pin.resize(pts.size())
	lines.append({"name": "InterCity", "pts": pts, "h": h, "pin": pin, "len": (pts.size() - 1) * STEP, "br": br})
	for d in R.stations:
		var s0: float = d[1]
		var s1: float = d[2]
		var a := pos2(DK, s0)
		var b := pos2(DK, s1)
		var u := (b - a).normalized()
		var n := Vector2(-u.y, u.x)
		var sp := Vector2(d[3][0], d[3][1])
		var side := 1.0 if (sp - a).dot(n) > 0.0 else -1.0
		for k in range(maxi(0, int((s0 - 15.0) / STEP)), mini(pts.size() - 1, int((s1 + 15.0) / STEP) + 1) + 1): pin[k] = 1
		stations.append({"name": d[0], "line": DK, "s0": s0, "s1": s1, "a": a, "u": u, "n": n, "side": side,
			"len": a.distance_to(b), "y": float(d[4]), "box": Rect2(a, Vector2.ZERO).expand(b).grow(PLAT_OUT + 12.0), "area": "Danmark", "colour": 0xb01a2e, "house": true})
	lines[DK].pin = pin

## Is (line, point k) up on a viaduct?
func bridged(li: int, k: int) -> bool:
	var L: Dictionary = lines[li]
	if not L.has("br"): return false
	var br: PackedByteArray = L.br
	return k >= 0 and k < br.size() and br[k] == 1

## A Catmull-Rom through the control points, resampled every STEP metres along its length.
func _line(name: String, ctrl: Array) -> Dictionary:
	var fine := PackedVector2Array()
	for k in ctrl.size() - 1:
		var p0: Vector2 = ctrl[maxi(k - 1, 0)]
		var p1: Vector2 = ctrl[k]
		var p2: Vector2 = ctrl[k + 1]
		var p3: Vector2 = ctrl[mini(k + 2, ctrl.size() - 1)]
		var n := maxi(1, ceili(p1.distance_to(p2) / 0.5))
		for s in n:
			var t := float(s) / n
			var t2 := t * t
			var t3 := t2 * t
			fine.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	fine.append(ctrl[ctrl.size() - 1])
	var pts := PackedVector2Array([fine[0]])
	var acc := 0.0
	for k in range(1, fine.size()):
		var seg := fine[k].distance_to(fine[k - 1])
		while acc + seg >= STEP:
			var f := (STEP - acc) / seg
			var q := fine[k - 1].lerp(fine[k], f)
			pts.append(q)
			fine[k - 1] = q
			seg = fine[k].distance_to(q)
			acc = 0.0
		acc += seg
	var h := PackedFloat32Array()
	h.resize(pts.size())
	var pin := PackedByteArray()
	pin.resize(pts.size())
	return {"name": name, "pts": pts, "h": h, "pin": pin, "len": (pts.size() - 1) * STEP}

# ---------- geometry along the track ----------
func length(li: int) -> float: return lines[li].len

func pos2(li: int, s: float) -> Vector2:
	var pts: PackedVector2Array = lines[li].pts
	var f := clampf(s / STEP, 0.0, pts.size() - 1.001)
	var i := int(f)
	return pts[i].lerp(pts[i + 1], f - i)

func height(li: int, s: float) -> float:
	var h: PackedFloat32Array = lines[li].h
	var f := clampf(s / STEP, 0.0, h.size() - 1.001)
	var i := int(f)
	return lerpf(h[i], h[i + 1], f - i)

## Rail-head centre at s.
func pos3(li: int, s: float) -> Vector3:
	var p := pos2(li, s)
	return Vector3(p.x, height(li, s), p.y)

## Unit direction of increasing s.
func tangent(li: int, s: float) -> Vector2:
	var pts: PackedVector2Array = lines[li].pts
	var i := clampi(int(s / STEP), 0, pts.size() - 2)
	return (pts[i + 1] - pts[i]).normalized()

## Nearest point: Vector2(distance, s).
func project(li: int, p: Vector2) -> Vector2:
	var pts: PackedVector2Array = lines[li].pts
	var best := INF
	var bs := 0.0
	for k in pts.size() - 1:
		var a := pts[k]
		var ab := pts[k + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := p.distance_squared_to(a + ab * t)
		if d < best:
			best = d; bs = (k + t) * STEP
	return Vector2(sqrt(best), bs)

## Move d metres from (line, s), through the junction as the points are set. Directions match on
## both tracks: +s runs south on the trunk and west on the branch, away from Midtown Central.
func walk(li: int, s: float, d: float) -> Array:
	var ns := s + d
	if li == DK: return [DK, ns]
	if li == TRUNK:
		if sw_branch and s <= sJ and ns > sJ: return [BRANCH, ns - sJ]
		return [TRUNK, ns]
	if ns < 0.0: return [TRUNK, sJ + ns]
	return [BRANCH, ns]

## How far (line, s) is from the junction.
func to_junction(li: int, s: float) -> float:
	if li == DK: return 1e9
	return absf(s - sJ) if li == TRUNK else s

func station_at(li: int, s: float, margin := 0.0) -> Dictionary:
	for st in stations:
		if st.line == li and s >= st.s0 - margin and s <= st.s1 + margin: return st
	return {}

# ---------- the profile ----------
## Heights from the land as it will be before roads (nat: Callable(x, z) -> float): stations level,
## the rest smoothed and held to a gentle grade, cutting and filling as it goes.
func plan(nat: Callable) -> void:
	for li in lines.size():
		var L: Dictionary = lines[li]
		var pts: PackedVector2Array = L.pts
		var h: PackedFloat32Array = L.h
		var pin: PackedByteArray = L.pin
		for k in pts.size():
			h[k] = maxf(nat.call(pts[k].x, pts[k].y), 1.2)
		# the junction: the branch starts at the trunk's height there
		if li == BRANCH:
			var th: PackedFloat32Array = lines[TRUNK].h
			var jk := int(sJ / STEP)
			for k in 4:
				h[k] = th[mini(jk + k, th.size() - 1)]; pin[k] = 1
		for st in stations:
			if st.line != li: continue
			var k0 := maxi(0, int((st.s0 - 12.0) / STEP))
			var k1 := mini(pts.size() - 1, int((st.s1 + 12.0) / STEP) + 1)
			var sum := 0.0
			for k in range(k0, k1 + 1): sum += h[k]
			var y := maxf(sum / (k1 - k0 + 1), 1.5)
			if st.name == "Midtown Central": y = City.CURB + 0.9
			st.y = y
			for k in range(k0, k1 + 1):
				h[k] = y; pin[k] = 1
		for pass_i in 5:
			var hs := h.duplicate()
			for a in pts.size():
				if pin[a] == 1: continue
				var s := 0.0
				var cnt := 0
				for b in range(maxi(0, a - 12), mini(pts.size(), a + 13)):
					s += hs[b]; cnt += 1
				h[a] = s / cnt
		_grade(h, pin, 0, pts.size() - 1)
		L.h = h
		L.pin = pin
	# the branch's first metres follow the trunk exactly
	var th2: PackedFloat32Array = lines[TRUNK].h
	var bh: PackedFloat32Array = lines[BRANCH].h
	for k in 4: bh[k] = th2[mini(int(sJ / STEP) + k, th2.size() - 1)]
	lines[BRANCH].h = bh

func _grade(h: PackedFloat32Array, pin: PackedByteArray, k0: int, k1: int) -> void:
	for pass_i in 3:
		for a in range(maxi(1, k0), k1 + 1):
			if pin[a] == 1: continue
			h[a] = clampf(h[a], h[a - 1] - GRADE * STEP, h[a - 1] + GRADE * STEP)
		for a in range(mini(k1, h.size() - 2), k0 - 1, -1):
			if pin[a] == 1: continue
			h[a] = clampf(h[a], h[a + 1] - GRADE * STEP, h[a + 1] + GRADE * STEP)

## Level crossings with this region's roads: find where the track meets a road, bring the rails to
## the road's surface there and ease the profile into it.
func fix_crossings(region: NorwayLand) -> void:
	for li in lines.size():
		var L: Dictionary = lines[li]
		var pts: PackedVector2Array = L.pts
		var h: PackedFloat32Array = L.h
		var pin: PackedByteArray = L.pin
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			if not region.contains(a.x, a.y): continue
			if bridged(li, k) or bridged(li, k + 1): continue      # the road passes under
			var key := int(floor(a.x / 20.0)) * 100000 + int(floor(a.y / 20.0))
			if not region.road_cells.has(key): continue
			for e in region.road_cells[key]:
				var r: Dictionary = region.roads[e[0]]
				var rp: PackedVector2Array = r.pts
				var rh: PackedFloat32Array = r.h
				var q: int = e[1]
				if q >= rp.size() - 1: continue
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b, rp[q], rp[q + 1])
				if hit == null: continue
				var s := (k + a.distance_to(hit) / STEP) * STEP
				var dup := false
				for c in crossings:
					if c.line == li and absf(c.s - s) < 25.0: dup = true
				if dup: continue
				var t := rp[q].distance_to(hit) / maxf(rp[q].distance_to(rp[q + 1]), 0.01)
				var y: float = lerpf(rh[q], rh[q + 1], t) + 0.12 + 0.02
				crossings.append({"line": li, "s": s, "p": hit, "y": y, "road_dir": (rp[q + 1] - rp[q]).normalized(), "w": r.w, "road": r.name})
				for m in range(maxi(0, k - 30), mini(pts.size(), k + 31)):
					if pin[m] == 1 and absf(m * STEP - s) > 8.0: continue
					h[m] = lerpf(y, h[m], smoothstep(6.0, 85.0, absf(m * STEP - s)))
					if absf(m * STEP - s) < 6.0: pin[m] = 1
				_grade(h, pin, maxi(0, k - 40), mini(pts.size() - 1, k + 40))
		L.h = h
		L.pin = pin

## Cut the trackbed into a height grid (returns the new grid: packed arrays are copied).
func carve(H: PackedFloat32Array, x0: float, z0: float, cs: float, nxc: int, nzc: int) -> PackedFloat32Array:
	var bestd := PackedFloat32Array()
	bestd.resize(H.size())
	bestd.fill(1e9)
	var besth := PackedFloat32Array()
	besth.resize(H.size())
	var x1 := x0 + nxc * cs
	var z1 := z0 + nzc * cs
	for li in lines.size():
		var pts: PackedVector2Array = lines[li].pts
		var hh: PackedFloat32Array = lines[li].h
		for k in pts.size():
			var p := pts[k]
			if p.x < x0 - 30 or p.x > x1 + 30 or p.y < z0 - 30 or p.y > z1 + 30: continue
			if bridged(li, k): continue       # a viaduct leaves the land (and the sea) under it be
			var wide := not station_at(li, k * STEP, 10.0).is_empty()
			var rr := 30.0 if wide else 22.0
			var rc := int(ceil(rr / cs))
			var ci := int((p.x - x0) / cs)
			var cj := int((p.y - z0) / cs)
			for j in range(maxi(0, cj - rc), mini(nzc, cj + rc) + 1):
				for i in range(maxi(0, ci - rc), mini(nxc, ci + rc) + 1):
					var d := Vector2(x0 + i * cs - p.x, z0 + j * cs - p.y).length()
					if wide: d = maxf(0.0, d - 11.0)
					var n := j * (nxc + 1) + i
					if d < bestd[n]:
						bestd[n] = d; besth[n] = hh[k]
	for n in H.size():
		if bestd[n] < 22.0:
			H[n] = lerpf(besth[n] - 0.3, H[n], smoothstep(7.5, 22.0, bestd[n]))
	return H

## Keep trees and houses off the line (stamp: Callable(x, z, r, bit)).
func clear(stamp: Callable, bit: int, x0: float, z0: float, x1: float, z1: float) -> void:
	for li in lines.size():
		var pts: PackedVector2Array = lines[li].pts
		for k in pts.size():
			var p := pts[k]
			if p.x < x0 - 20 or p.x > x1 + 20 or p.y < z0 - 20 or p.y > z1 + 20: continue
			var wide := not station_at(li, k * STEP, 15.0).is_empty()
			stamp.call(p.x, p.y, 20.0 if wide else 8.5, bit)

## Height of a platform at (x, z), or -99. Ramps at each end.
func platform_y(x: float, z: float) -> float:
	var p := Vector2(x, z)
	for st in stations:
		if not st.box.has_point(p): continue
		var d: Vector2 = p - st.a
		var lat: float = d.dot(st.n) * st.side
		if lat < PLAT_IN or lat > PLAT_OUT: continue
		var along: float = d.dot(st.u)
		var L: float = st.len
		if along < -8.0 or along > L + 8.0: continue
		var top: float = st.y + PLAT_H
		if along < 0.0: return lerpf(st.y - 0.3, top, (along + 8.0) / 8.0)
		if along > L: return lerpf(top, st.y - 0.3, (along - L) / 8.0)
		return top
	return -99.0

# ---------- meshes ----------
func build(parent: Node3D, col: CityCollision) -> void:
	var t0 := Time.get_ticks_msec()
	root = Node3D.new()
	root.name = "Railway"
	parent.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	for li in lines.size():
		var pts: PackedVector2Array = lines[li].pts
		var n := pts.size()
		var k0 := 0
		while k0 < n - 1:
			var k1 := mini(n - 1, k0 + 60)
			var bed := GeoBuilder.new()
			var det := GeoBuilder.new()
			var wire := GeoBuilder.new()
			_track_chunk(li, k0, k1, bed, det, wire, col)
			var mid := pos3(li, (k0 + k1) * 0.5 * STEP)
			for spec in [[bed, 2200.0, true], [det, 320.0, false], [wire, 900.0, false]]:
				var g: GeoBuilder = spec[0]
				if g.p.is_empty(): continue
				var mi := MeshInstance3D.new()
				mi.mesh = g.to_mesh()
				mi.material_override = mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if spec[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)
				City.vis(mi, spec[1])
			k0 = k1
		_buffer_stop(li, length(li), col)
		if li != BRANCH: _buffer_stop(li, 0.0, col)
	# one mesh per station (a visibility range is measured to a mesh's middle)
	for st in stations:
		var sb := GeoBuilder.new()
		_station(st, sb, col)
		var smi := MeshInstance3D.new()
		smi.mesh = sb.to_mesh()
		smi.material_override = mat
		root.add_child(smi)
		City.vis(smi, 1500.0)
	for ci in crossings.size(): _crossing(ci, col)
	_junction_sign()
	var total := 0.0
	for li in lines.size(): total += length(li)
	print("  railway: %.1f km of track, %d stations, %d level crossings, %d ms" % [total / 1000.0, stations.size(), crossings.size(), Time.get_ticks_msec() - t0])

## An oriented box: centre c (bottom at c.y), along unit u, half-length a, half-width b, height h.
static func obox(g: GeoBuilder, c: Vector3, u: Vector2, a: float, b: float, h: float, colr: Color) -> void:
	var n := Vector2(-u.y, u.x)
	var q := []
	for s in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		var o: Vector2 = u * a * s[0] + n * b * s[1]
		q.append(Vector2(c.x + o.x, c.z + o.y))
	var lo := c.y
	var hi := c.y + h
	g.face([Vector3(q[0].x, hi, q[0].y), Vector3(q[1].x, hi, q[1].y), Vector3(q[2].x, hi, q[2].y), Vector3(q[3].x, hi, q[3].y)], Vector3.UP, colr)
	for e in 4:
		var p0: Vector2 = q[e]
		var p1: Vector2 = q[(e + 1) % 4]
		var mid := (p0 + p1) * 0.5 - Vector2(c.x, c.z)
		g.face([Vector3(p0.x, lo, p0.y), Vector3(p1.x, lo, p1.y), Vector3(p1.x, hi, p1.y), Vector3(p0.x, hi, p0.y)], Vector3(mid.x, 0, mid.y), colr)

func _track_chunk(li: int, k0: int, k1: int, bed: GeoBuilder, det: GeoBuilder, wire: GeoBuilder, col: CityCollision) -> void:
	var pts: PackedVector2Array = lines[li].pts
	var hh: PackedFloat32Array = lines[li].h
	var stone := City.col(0x77726a)
	var stone2 := City.col(0x66615a)
	var sleeper := City.col(0x8e8a84)
	var head := City.col(0xc4c8cc)
	var rust := City.col(0x5a4a40)
	var steel := City.col(0x8a8e92)
	var cu := City.col(0x4a3a2a)
	for k in range(k0, k1):
		var a := pts[k]
		var b := pts[k + 1]
		var ua := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var ub := (pts[mini(k + 2, pts.size() - 1)] - pts[k]).normalized()
		var na := Vector2(-ua.y, ua.x)
		var nb := Vector2(-ub.y, ub.x)
		var ya := hh[k]
		var yb := hh[k + 1]
		# ballast: a flat top and two slopes down into the ground (or a viaduct's deck)
		var A0 := a + na * 1.9; var A1 := a - na * 1.9
		var B0 := b + nb * 1.9; var B1 := b - nb * 1.9
		bed.face([Vector3(A0.x, ya - 0.22, A0.y), Vector3(B0.x, yb - 0.22, B0.y), Vector3(B1.x, yb - 0.22, B1.y), Vector3(A1.x, ya - 0.22, A1.y)], Vector3.UP, stone)
		if bridged(li, k) and bridged(li, k + 1):
			_viaduct(k, a, b, na, nb, ya, yb, bed, det, col)
		else:
			for sd in [1.0, -1.0]:
				var e0: Vector2 = a + na * 1.9 * sd
				var e1: Vector2 = b + nb * 1.9 * sd
				var o0: Vector2 = a + na * 3.4 * sd
				var o1: Vector2 = b + nb * 3.4 * sd
				bed.face([Vector3(e0.x, ya - 0.22, e0.y), Vector3(e1.x, yb - 0.22, e1.y), Vector3(o1.x, yb - 1.1, o1.y), Vector3(o0.x, ya - 1.1, o0.y)], Vector3(0, 1, 0), stone2)
		# sleepers every 0.6 m
		var s := 0.0
		while s < STEP:
			var f := s / STEP
			var c := a.lerp(b, f)
			var u := ua.lerp(ub, f).normalized()
			obox(det, Vector3(c.x, lerpf(ya, yb, f) - 0.33, c.y), Vector2(-u.y, u.x), 1.3, 0.13, 0.17, sleeper)
			s += 0.6
		# rails: polished head, rusty web
		for sd in [1.0, -1.0]:
			for side in [-1.0, 1.0]:
				var ra: Vector2 = a + na * (GAUGE / 2.0 * sd + 0.035 * side)
				var rb: Vector2 = b + nb * (GAUGE / 2.0 * sd + 0.035 * side)
				det.face([Vector3(ra.x, ya, ra.y), Vector3(rb.x, yb, rb.y), Vector3(rb.x, yb - 0.16, rb.y), Vector3(ra.x, ya - 0.16, ra.y)], Vector3(na.x * side * sd, 0, na.y * side * sd), rust)
			var t0: Vector2 = a + na * (GAUGE / 2.0 * sd - 0.035)
			var t1: Vector2 = a + na * (GAUGE / 2.0 * sd + 0.035)
			var t2: Vector2 = b + nb * (GAUGE / 2.0 * sd + 0.035)
			var t3: Vector2 = b + nb * (GAUGE / 2.0 * sd - 0.035)
			det.face([Vector3(t0.x, ya, t0.y), Vector3(t1.x, ya, t1.y), Vector3(t2.x, yb, t2.y), Vector3(t3.x, yb, t3.y)], Vector3.UP, head)
		# overhead line: contact wire and catenary, zig-zagging a little between the masts
		var span := 54.0
		var sa := k * STEP
		var sb := (k + 1) * STEP
		var stg_a := 0.25 * sin(sa / span * PI)
		var stg_b := 0.25 * sin(sb / span * PI)
		var sag_a := 0.55 * sin(fposmod(sa, span) / span * PI)
		var sag_b := 0.55 * sin(fposmod(sb, span) / span * PI)
		var ca := a + na * stg_a
		var cb := b + nb * stg_b
		wire.face([Vector3(ca.x, ya + 5.5, ca.y), Vector3(cb.x, yb + 5.5, cb.y), Vector3(cb.x, yb + 5.53, cb.y), Vector3(ca.x, ya + 5.53, ca.y)], Vector3(na.x, 0, na.y), cu)
		wire.face([Vector3(ca.x, ya + 6.75 - sag_a, ca.y), Vector3(cb.x, yb + 6.75 - sag_b, cb.y), Vector3(cb.x, yb + 6.78 - sag_b, cb.y), Vector3(ca.x, ya + 6.78 - sag_a, ca.y)], Vector3(na.x, 0, na.y), cu)
		# a mast every span, on the side away from any platform
		if int(sa / span) != int(sb / span) or k == 0:
			var st := station_at(li, sa, 10.0)
			var ms := -1.0 if st.is_empty() else -float(st.side)
			if not crossings.filter(func(cc): return cc.line == li and absf(cc.s - sa) < 12.0).is_empty(): continue
			var m := a + na * 3.6 * ms
			obox(wire, Vector3(m.x, ya - 0.6, m.y), ua, 0.13, 0.13, 7.6, steel)
			# cantilever over the track and the registration arm
			var arm_end := a - na * 0.6 * ms
			var mid := (m + arm_end) * 0.5
			var au := (arm_end - m).normalized()
			obox(wire, Vector3(mid.x, ya + 6.7, mid.y), au, m.distance_to(arm_end) * 0.5, 0.05, 0.1, steel)
			obox(wire, Vector3(mid.x, ya + 5.6, mid.y), au, m.distance_to(arm_end) * 0.5, 0.04, 0.08, steel)
			col.add_circle(m.x, m.y, 0.25, ya - 1.0, ya + 7.5)

## A concrete box-girder viaduct under the track: deck, side beams with a railing, and a pair of
## piers every 36 m down to the ground or the sea bed.
func _viaduct(k: int, a: Vector2, b: Vector2, na: Vector2, nb: Vector2, ya: float, yb: float, bed: GeoBuilder, det: GeoBuilder, col: CityCollision) -> void:
	var conc := City.col(0xb8b4ac)
	var conc2 := City.col(0x8e8a84)
	var rail_c := City.col(0x6a7078)
	var W := 3.3
	for sd in [1.0, -1.0]:
		var e0: Vector2 = a + na * W * sd
		var e1: Vector2 = b + nb * W * sd
		var nrm := Vector3(na.x * sd, 0, na.y * sd)
		# the side of the deck, and its edge beam standing above the ballast
		bed.face([Vector3(e0.x, ya + 0.35, e0.y), Vector3(e1.x, yb + 0.35, e1.y), Vector3(e1.x, yb - 1.7, e1.y), Vector3(e0.x, ya - 1.7, e0.y)], nrm, conc)
		var i0: Vector2 = a + na * (W - 0.3) * sd
		var i1: Vector2 = b + nb * (W - 0.3) * sd
		bed.face([Vector3(i0.x, ya + 0.35, i0.y), Vector3(i1.x, yb + 0.35, i1.y), Vector3(e1.x, yb + 0.35, e1.y), Vector3(e0.x, ya + 0.35, e0.y)], Vector3.UP, conc)
		bed.face([Vector3(i1.x, yb + 0.35, i1.y), Vector3(i0.x, ya + 0.35, i0.y), Vector3(i0.x, ya - 0.22, i0.y), Vector3(i1.x, yb - 0.22, i1.y)], -nrm, conc2)
		# a railing along the top
		det.face([Vector3(e0.x, ya + 1.3, e0.y), Vector3(e1.x, yb + 1.3, e1.y), Vector3(e1.x, yb + 1.22, e1.y), Vector3(e0.x, ya + 1.22, e0.y)], nrm, rail_c)
		if k % 2 == 0:
			obox(det, Vector3(e0.x, ya + 0.35, e0.y), na, 0.04, 0.04, 0.95, rail_c)
	# the underside
	var A0 := a + na * W; var A1 := a - na * W
	var B0 := b + nb * W; var B1 := b - nb * W
	bed.face([Vector3(A1.x, ya - 1.7, A1.y), Vector3(B1.x, yb - 1.7, B1.y), Vector3(B0.x, yb - 1.7, B0.y), Vector3(A0.x, ya - 1.7, A0.y)], Vector3.DOWN, conc2)
	# piers
	if k % 12 == 0:
		var foot := minf(City.land_y(a.x, a.y), ya - 2.0) - 3.0
		obox(bed, Vector3(a.x, foot, a.y), na, 2.6, 1.1, ya - 1.7 - foot, conc)
		obox(bed, Vector3(a.x, ya - 2.3, a.y), na, 3.3, 1.4, 0.6, conc2)
		if City.land_y(a.x, a.y) < City.WATER_Y:
			obox(bed, Vector3(a.x, foot, a.y), na, 3.4, 1.8, City.WATER_Y + 0.6 - foot, conc2)      # the cutwater footing
		for e in [-1.6, 0.0, 1.6]:
			col.add_circle(a.x + na.x * e, a.y + na.y * e, 1.1, foot, ya - 1.7)

func _buffer_stop(li: int, s_end: float, col: CityCollision) -> void:
	var into := -1.0 if s_end > 1.0 else 1.0      # direction from the end back along the line
	var s := s_end + into * 1.5
	var p := pos3(li, s)
	var u := tangent(li, s)
	var g := GeoBuilder.new()
	var red := City.col(0xc8202a)
	var white := City.col(0xf0f0ec)
	var dark := City.col(0x2a2a2c)
	obox(g, p - Vector3(0, 0.3, 0), u, 0.6, 1.4, 0.6, dark)
	obox(g, p + Vector3(0, 0.3, 0), u, 0.25, 1.5, 0.8, red)
	for sd in [-1.0, 1.0]:
		var q: Vector2 = Vector2(p.x, p.z) + Vector2(-u.y, u.x) * 0.9 * sd + u * into * 0.35
		obox(g, Vector3(q.x, p.y + 0.6, q.y), u, 0.12, 0.25, 0.25, white)
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	mi.material_override = m
	root.add_child(mi)
	col.add_circle(p.x, p.z, 1.2, p.y - 0.5, p.y + 1.2)

func _station(st: Dictionary, g: GeoBuilder, col: CityCollision) -> void:
	var a: Vector2 = st.a
	var u: Vector2 = st.u
	var nn: Vector2 = st.n * st.side
	var L: float = st.len
	var y: float = st.y
	var top := y + PLAT_H
	var conc := City.col(0xb0aca4)
	var edge := City.col(0xe8e4dc)
	var yellow := City.col(0xe8c020)
	# the platform: a slab with a white edge and a yellow safety line, ramps at both ends
	var c := a + u * L * 0.5 + nn * (PLAT_IN + PLAT_OUT) * 0.5
	obox(g, Vector3(c.x, y - 1.0, c.y), u, L * 0.5, (PLAT_OUT - PLAT_IN) * 0.5, top - (y - 1.0), conc)
	var e := a + u * L * 0.5 + nn * (PLAT_IN + 0.15)
	obox(g, Vector3(e.x, top - 0.01, e.y), u, L * 0.5, 0.15, 0.02, edge)
	var yl := a + u * L * 0.5 + nn * (PLAT_IN + 0.9)
	obox(g, Vector3(yl.x, top - 0.01, yl.y), u, L * 0.5, 0.06, 0.02, yellow)
	for end in [-1.0, 1.0]:
		var r0: Vector2 = a + u * (L * 0.5 + end * L * 0.5) + nn * (PLAT_IN + PLAT_OUT) * 0.5
		var r1: Vector2 = r0 + u * end * 8.0
		var w0: Vector2 = nn * (PLAT_OUT - PLAT_IN) * 0.5
		g.face([Vector3(r0.x + w0.x, top, r0.y + w0.y), Vector3(r0.x - w0.x, top, r0.y - w0.y), Vector3(r1.x - w0.x, y - 0.3, r1.y - w0.y), Vector3(r1.x + w0.x, y - 0.3, r1.y + w0.y)], Vector3.UP, conc)
	# canopy on posts over the middle of the platform
	var cl := minf(L * 0.45, 50.0)
	var cc := a + u * L * 0.5 + nn * (PLAT_IN + PLAT_OUT) * 0.5
	var post := City.col(0x3a3e44)
	var k := -cl
	while k <= cl + 0.1:
		var pp := cc + u * k
		obox(g, Vector3(pp.x, top, pp.y), u, 0.1, 0.1, 3.4, post)
		col.add_circle(pp.x, pp.y, 0.15, top - 0.5, top + 3.5)
		k += 10.0
	obox(g, Vector3(cc.x, top + 3.4, cc.y), u, cl + 1.0, 2.9, 0.2, City.col(0x5a6068))
	# benches and lamp posts
	k = -cl + 5.0
	while k < cl:
		var bp := cc + u * k + nn * 1.4
		obox(g, Vector3(bp.x, top, bp.y), u, 0.9, 0.22, 0.45, City.col(0x7a5a3a))
		k += 20.0
	# the station house behind the platform
	var house_c := a + u * L * 0.5 + nn * (PLAT_OUT + 6.5)
	var hy := top - 0.6
	var hw := 14.0
	var face := house_c - nn * 4.52
	if st.house:
		var wall := City.col(0x9a4a32)
		var roof := City.col(0x2e3236)
		if st.area == "Danmark":
			# Danish stations: red brick with a slate roof; København H, bigger, under copper
			wall = City.col(0xa04a34); roof = City.col(0x3a3e44); hw = 11.0
			if st.name == "København H":
				roof = City.col(0x5f9a84); hw = 26.0
		match st.name:
			"Kuusijärvi":
				wall = City.col(0xd8b45a); roof = City.col(0x8e3a28); hw = 9.0
			"Fjordbu":
				wall = City.col(0x8b2a1f); roof = City.col(0x2b2d30); hw = 8.0
			"Österby":
				wall = City.col(0xe8dcc0); roof = City.col(0x8e3a28); hw = 10.0
		obox(g, Vector3(house_c.x, hy - 1.0, house_c.y), u, hw, 4.5, 5.6 + 1.0, wall)
		obox(g, Vector3(house_c.x, hy + 5.6, house_c.y), u, hw + 0.5, 5.0, 0.35, roof)
		obox(g, Vector3(house_c.x, hy + 5.95, house_c.y), u, hw + 0.2, 3.0, 0.9, roof)
		# windows and doors on the platform side
		var d := -hw + 2.5
		while d < hw - 1.0:
			var wp := face + u * d
			obox(g, Vector3(wp.x, hy + (0.0 if absf(d) < 1.5 else 1.2), wp.y), u, 0.7 if absf(d) >= 1.5 else 1.0, 0.04, 1.6 if absf(d) >= 1.5 else 2.6, City.col(0x26303a) if absf(d) >= 1.5 else City.col(0x3a2a1e))
			d += 3.4
		# the house is solid
		for q in [-1.0, 1.0]:
			var p0: Vector2 = house_c + u * hw * q
			col.add_circle(p0.x, p0.y, 4.4, hy - 1.0, hy + 6.0)
		var q0 := house_c - u * hw * 0.5
		var q1 := house_c + u * hw * 0.5
		col.add_circle(q0.x, q0.y, 4.4, hy - 1.0, hy + 6.0)
		col.add_circle(q1.x, q1.y, 4.4, hy - 1.0, hy + 6.0)
		col.add_circle(house_c.x, house_c.y, 4.4, hy - 1.0, hy + 6.0)
		# Midtown Central: a paved forecourt from the city's promenade to the station doors
		if st.name == "Midtown Central":
			var paving := City.col(0x9a968e)
			var x0 := house_c.x + 4.5
			var zc := house_c.y
			var x := x0
			while x < City.XMIN + 0.5:
				var x2 := minf(x + 4.0, City.XMIN + 0.5)
				var z := zc - 12.0
				while z < zc + 12.0:
					var z2 := z + 4.0
					g.face([Vector3(x, City.ground_y(x, z) + 0.05, z), Vector3(x2, City.ground_y(x2, z) + 0.05, z), Vector3(x2, City.ground_y(x2, z2) + 0.05, z2), Vector3(x, City.ground_y(x, z2) + 0.05, z2)], Vector3.UP, paving)
					z = z2
				x = x2
			var big := Label3D.new()
			big.text = "MIDTOWN CENTRAL"
			big.font_size = 96
			big.pixel_size = 0.016
			big.modulate = Color(0.96, 0.95, 0.9)
			big.outline_size = 8
			big.outline_modulate = Color(0.1, 0.12, 0.2)
			big.position = Vector3(house_c.x + 4.6, hy + 4.4, house_c.y)
			big.rotation.y = PI / 2
			root.add_child(big)
	# name boards: on the house and hanging under the canopy
	var yaw := atan2(-nn.x, -nn.y)
	var boards := [[cc + nn * 0.0 - u * cl * 0.5, top + 2.85, 0.009], [cc + u * cl * 0.5, top + 2.85, 0.009]]
	if st.house: boards.push_front([face - nn * 0.05 + Vector2.ZERO, hy + 4.4, 0.012])
	for spec in boards:
		var bp: Vector2 = spec[0]
		var board := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(st.name.length() * 0.5 * spec[2] / 0.009 + 0.8, 0.75 * spec[2] / 0.009, 0.08)
		board.mesh = bm
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = City.hexc(st.colour)
		board.material_override = bmat
		board.position = Vector3(bp.x, spec[1], bp.y)
		board.rotation.y = yaw
		root.add_child(board)
		for side in [0.0, PI]:
			var l := Label3D.new()
			l.text = st.name.to_upper()
			l.font_size = 64
			l.pixel_size = spec[2]
			l.modulate = Color.WHITE
			l.position = Vector3(0, 0, 0.045).rotated(Vector3.UP, side)
			l.rotation.y = side
			board.add_child(l)

## St Andrew's crosses, red lamps and barrier arms on each approach.
func _crossing(ci: int, col: CityCollision) -> void:
	var c: Dictionary = crossings[ci]
	var p: Vector2 = c.p
	var rd: Vector2 = c.road_dir
	var rn := Vector2(-rd.y, rd.x)
	var w: float = c.w
	var y: float = c.y
	var tu := tangent(c.line, c.s)
	var white := City.hexc(0xf2f2ee)
	var red := City.hexc(0xc8202a)
	var dark := City.hexc(0x2a2c30)
	for side in [-1.0, 1.0]:
		# the approach on this side: back along the road, past the rails; keep right
		var back: Vector2 = -rd * side
		var cross_d := 4.8 / maxf(absf(back.dot(Vector2(-tu.y, tu.x))), 0.35)
		var right: Vector2 = Vector2(-back.y, back.x) * -1.0
		var base: Vector2 = p + back * cross_d + right * (w + 1.4)
		var gy := y - 0.12
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.12, 3.2, 0.12)
		post.mesh = pm
		post.material_override = _m(dark)
		post.position = Vector3(base.x, gy + 1.6, base.y)
		root.add_child(post)
		col.add_circle(base.x, base.y, 0.15, gy - 1.0, gy + 3.2)
		var yaw := atan2(back.x, back.y)
		var sign_n := Node3D.new()
		sign_n.position = Vector3(base.x, gy + 2.85, base.y)
		sign_n.rotation.y = yaw
		root.add_child(sign_n)
		for r in [0.7854, -0.7854]:
			var bar := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(1.15, 0.16, 0.03)
			bar.mesh = bb
			bar.material_override = _m(white)
			bar.rotation.z = r
			bar.position = Vector3(0, 0, 0.07)
			sign_n.add_child(bar)
			var rim := MeshInstance3D.new()
			var rb := BoxMesh.new()
			rb.size = Vector3(1.2, 0.2, 0.02)
			rim.mesh = rb
			rim.material_override = _m(red)
			rim.rotation.z = r
			rim.position = Vector3(0, 0, 0.055)
			sign_n.add_child(rim)
		for lx in [-0.28, 0.28]:
			var lamp := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = 0.11; lm.height = 0.22; lm.radial_segments = 10; lm.rings = 5
			lamp.mesh = lm
			var lmat := StandardMaterial3D.new()
			lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lmat.albedo_color = Color(0.25, 0.04, 0.03)
			lamp.material_override = lmat
			lamp.position = Vector3(lx, -0.75, 0.1)
			sign_n.add_child(lamp)
			xlamps.append([lmat, ci, 0.0 if lx < 0 else 0.5])
		# the barrier arm across the near lane, pivoting at the post
		var pv := Node3D.new()
		pv.position = Vector3(base.x, gy + 1.05, base.y)
		root.add_child(pv)
		var arm_dir: Vector2 = -right
		pv.rotation.y = atan2(arm_dir.x, arm_dir.y)
		var L := w + 1.4 + 0.2
		var seg := L / 6.0
		for k in 6:
			var a := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.09, 0.09, seg)
			a.mesh = am
			a.material_override = _m(red if k % 2 == 0 else white)
			a.position = Vector3(0, 0, seg * (k + 0.5))
			pv.add_child(a)
		pv.rotation.x = -1.45
		barriers.append([pv, ci, 0.0])

func _m(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m

## A sign at the junction so you know which way the points lie.
func _junction_sign() -> void:
	var p := pos3(TRUNK, sJ - 60.0)
	var n := tangent(TRUNK, sJ - 60.0)
	var q := Vector2(p.x, p.z) + Vector2(-n.y, n.x) * 4.2
	var l := Label3D.new()
	l.text = "VESTDAL\n← NORGE · SKÅNE →"
	l.font_size = 48
	l.pixel_size = 0.01
	l.position = Vector3(q.x, p.y + 3.2, q.y)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	root.add_child(l)

# ---------- running ----------
## Lower the barriers and flash the lamps while the train is near a crossing (train_pts: Vector2s).
func animate(dt: float, train_pts: Array) -> void:
	_blink += dt
	var active := []
	for c in crossings:
		var on := false
		for tp in train_pts:
			if (tp as Vector2).distance_to(c.p) < 230.0:
				on = true
				break
		active.append(on)
	for b in barriers:
		var pv: Node3D = b[0]
		var target := 0.0 if active[b[1]] else -1.45
		pv.rotation.x = move_toward(pv.rotation.x, target, dt * 0.45)
	for l in xlamps:
		var m: StandardMaterial3D = l[0]
		var lit: bool = active[l[1]] and fposmod(_blink * 1.1 + l[2], 1.0) < 0.5
		m.albedo_color = Color(1.0, 0.18, 0.1) if lit else Color(0.25, 0.04, 0.03)

## Rails on the paper map: a black line with white dashes, and the stations as dark bars.
func draw_on_map(img: Image, k: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for li in lines.size():
		var pts: PackedVector2Array = lines[li].pts
		var dist := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var steps := maxi(1, int(a.distance_to(b) / (k * 0.5)))
			for s in steps:
				var q := a.lerp(b, float(s) / steps)
				var px := int((q.x - City.WORLD_X0) / k)
				var pz := int((q.y - City.WORLD_Z0) / k)
				var dash := int((dist + a.distance_to(q)) / 24.0) % 2 == 0
				for dx: int in [-1, 0, 1]:
					for dz: int in [-1, 0, 1]:
						var x := px + dx
						var z := pz + dz
						if x < 0 or z < 0 or x >= w or z >= h: continue
						var inner := dx == 0 and dz == 0
						img.set_pixel(x, z, Color("f4f2ea") if inner and dash else Color("1c1c1e"))
			dist += a.distance_to(b)
	for st in stations:
		var a: Vector2 = st.a
		var u: Vector2 = st.u
		var s := 0.0
		while s <= st.len:
			var q: Vector2 = a + u * s + st.n * st.side * 4.5
			var px := int((q.x - City.WORLD_X0) / k)
			var pz := int((q.y - City.WORLD_Z0) / k)
			for dx: int in [-1, 0, 1]:
				for dz: int in [-1, 0, 1]:
					if px + dx >= 0 and pz + dz >= 0 and px + dx < w and pz + dz < h:
						img.set_pixel(px + dx, pz + dz, Color("c0392b"))
			s += k

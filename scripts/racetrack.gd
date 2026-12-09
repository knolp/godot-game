class_name Racetrack
## Skåneringen: a motor racing circuit out on the flat farmland of eastern Skåne, reached by a
## gravel road off the E4. A 2.3 km loop of dark asphalt with red-and-white kerbs on the corners,
## gravel traps on their outsides, tyre walls and armco round the whole lap, marshal posts. Along
## the main straight: the pit lane behind its wall, a row of garages with the control tower, the
## paddock behind (where the rally car waits by its service tent), the grandstand opposite, the
## start-light gantry over the grid and the chequered line. Out on the back straight an arched
## bridge spans the track. In the infield, a rallycross loop of loose gravel with a jump.
## (SouthLand calls level() before it carves its roads and build() with its places.)

const C := Vector2(860, 2320)       # the middle of it all
const HW := 6.0                     # half the track's width
const GHW := 5.0                    # half the gravel loop's width
const M_GRAVEL := 4                 # SouthLand's mask bit for loose gravel
const SPAWN_LOCAL := Vector2(-110, -180)
const LINE_X := -40.0               # the start/finish line, across the main straight (local x)

## The lap, clockwise seen from above (east along the main straight on the north side, round the
## east end, west along the back straight with its chicane, the hairpin, back through the infield
## esses and up to the line). Local metres from C, +x east, +z south.
const CTRL := [
	Vector2(-200, -122), Vector2(-60, -124), Vector2(80, -124), Vector2(185, -121), Vector2(258, -100),
	Vector2(288, -48), Vector2(258, 2), Vector2(268, 56), Vector2(318, 96), Vector2(300, 140),
	Vector2(205, 150), Vector2(95, 146), Vector2(50, 130), Vector2(5, 132), Vector2(-40, 148), Vector2(-150, 150),
	Vector2(-262, 128), Vector2(-300, 76), Vector2(-262, 40), Vector2(-150, 44), Vector2(-92, 14),
	Vector2(-150, -26), Vector2(-250, -55), Vector2(-268, -100),
]
## The rallycross loop in the infield, and the jump on it (index into its samples).
const GRAVEL := [
	Vector2(-10, -18), Vector2(70, -30), Vector2(160, -24), Vector2(205, 8), Vector2(185, 52),
	Vector2(120, 70), Vector2(60, 44), Vector2(20, 72), Vector2(-30, 52), Vector2(-40, 12),
]

static var pts := PackedVector2Array()     # the lap's centre line, world, every ~2 m, closed
static var nrm := PackedVector2Array()     # left normals
static var kap := PackedFloat32Array()     # signed curvature (1/m), + turning left
static var gpts := PackedVector2Array()    # the gravel loop
static var gnrm := PackedVector2Array()
static var y0 := 0.0
static var inside_sign := 1.0              # which side of the lap (along nrm) is the infield
static var jump := Vector2.ZERO
static var jump_dir := Vector2.RIGHT
static var lamps: Array = []               # the start lights: five columns of materials
static var _lt := 0.0
static var ready := false

static func w(q: Vector2) -> Vector2: return C + q

## Whether (x, z) is on the circuit's ground (its levelled site).
static func inside(x: float, z: float, margin := 0.0) -> bool:
	return absf(x - C.x) < 345.0 + margin and absf(z - C.y) < 200.0 + margin

## Did a car going from (x0, z0) to (x1, z1) just cross the start/finish line, eastbound?
static func crossed(x0: float, z0: float, x1: float, z1: float) -> bool:
	if not ready: return false
	var lx := C.x + LINE_X
	return x0 < lx and x1 >= lx and absf(z1 - (C.y - 123.0)) < HW + 1.0

# ---------- layout ----------
static func _loop(ctrl: Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	for k in n:
		var p0: Vector2 = C + ctrl[(k - 1 + n) % n]
		var p1: Vector2 = C + ctrl[k]
		var p2: Vector2 = C + ctrl[(k + 1) % n]
		var p3: Vector2 = C + ctrl[(k + 2) % n]
		var m := maxi(1, ceili(p1.distance_to(p2) / step))
		for s in m:
			var t := float(s) / m
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	# a couple of smoothing passes, closed
	for pass_i in 3:
		var sm := out.duplicate()
		var N := out.size()
		for i in N:
			sm[i] = (out[(i - 1 + N) % N] + out[i] * 2.0 + out[(i + 1) % N]) * 0.25
		out = sm
	return out

static func _normals(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var N := p.size()
	for i in N:
		var d := (p[(i + 1) % N] - p[(i - 1 + N) % N]).normalized()
		out.append(Vector2(-d.y, d.x))
	return out

## Lay it out and press it into the land: level the site, raise the jump, mark the masks.
static func level(S) -> void:
	pts = _loop(CTRL, 2.0)
	nrm = _normals(pts)
	var N := pts.size()
	kap.resize(N)
	for i in N:
		var a := (pts[i] - pts[(i - 4 + N) % N]).normalized()
		var b := (pts[(i + 4) % N] - pts[i]).normalized()
		var d := pts[(i + 4) % N].distance_to(pts[(i - 4 + N) % N])
		kap[i] = a.angle_to(b) / maxf(d * 0.5, 0.1)
	# which way along nrm is the infield (the shoelace sign)
	var area := 0.0
	for i in N:
		area += pts[i].x * pts[(i + 1) % N].y - pts[(i + 1) % N].x * pts[i].y
	inside_sign = 1.0 if area > 0.0 else -1.0
	# the site's height: its middle, kept clear of the low ground
	var sum := 0.0
	var cnt := 0
	for i in range(-300, 301, 50):
		for j in range(-160, 161, 40):
			sum += S.terrain(C.x + i, C.y + j); cnt += 1
	y0 = maxf(sum / cnt, 3.0)
	var H: PackedFloat32Array = S.H
	for j in S.NZC + 1:
		var z: float = S.Z0 + j * S.CS
		if absf(z - C.y) > 290.0: continue
		for i in S.NXC + 1:
			var x: float = S.X0 + i * S.CS
			if absf(x - C.x) > 430.0: continue
			var d := Vector2(maxf(absf(x - C.x) - 345.0, 0.0), maxf(absf(z - C.y) - 200.0, 0.0)).length()
			var n: int = j * (S.NXC + 1) + i
			H[n] = lerpf(y0, H[n], smoothstep(0.0, 80.0, d))
	# the gravel loop and its jump: a ramp up over 18 m, a crest, a short steep drop
	gpts = _loop(GRAVEL, 2.0)
	gnrm = _normals(gpts)
	var ji := int(gpts.size() * 0.13)
	jump = gpts[ji]
	jump_dir = (gpts[ji + 2] - gpts[ji - 2]).normalized()
	for j in S.NZC + 1:
		var z: float = S.Z0 + j * S.CS
		if absf(z - jump.y) > 30.0: continue
		for i in S.NXC + 1:
			var x: float = S.X0 + i * S.CS
			if absf(x - jump.x) > 30.0: continue
			var q := Vector2(x, z) - jump
			var u := q.dot(jump_dir)
			var v := absf(q.dot(jump_dir.orthogonal()))
			var along := smoothstep(-20.0, 0.0, u) if u < 0.0 else 1.0 - smoothstep(0.0, 9.0, u)
			H[j * (S.NXC + 1) + i] += 1.8 * along * (1.0 - smoothstep(7.0, 13.0, v))
	S.H = H
	# masks: all of it clear of trees and plots; the asphalt is road, the gravel is gravel
	S._clear_rect(C.x - 365.0, C.y - 220.0, C.x + 365.0, C.y + 220.0)
	for i in N:
		S._stamp(pts[i].x, pts[i].y, HW + 0.4, S.M_ROAD)
	for r in _slabs():
		var q0: Vector2 = C + r.position
		var q1: Vector2 = C + r.end
		var zz := q0.y
		while zz <= q1.y:
			var xx := q0.x
			while xx <= q1.x:
				S._stamp(xx, zz, 1.2, S.M_ROAD)
				xx += 2.0
			zz += 2.0
	for p in _pit_lane():
		S._stamp(p.x, p.y, 5.0, S.M_ROAD)
	for i in gpts.size():
		S._stamp(gpts[i].x, gpts[i].y, GHW + 0.4, M_GRAVEL)
	for t in _traps():
		for k in range(t[0], t[1]):
			var i: int = k % N
			var o: Vector2 = nrm[i] * t[2]
			for dd in [9.0, 13.0]:
				var q: Vector2 = pts[i] + o * dd
				S._stamp(q.x, q.y, 4.2, M_GRAVEL)
	ready = true

## The paved areas apart from the lap (local rects): the paddock.
static func _slabs() -> Array:
	return [Rect2(-175, -205, 350, 47)]

## The pit lane: off the lap before the hairpin-to-straight, along behind the pit wall, back on
## after the line of garages (world points).
static func _pit_lane() -> PackedVector2Array:
	var ctrl := [Vector2(-232, -116), Vector2(-200, -132), Vector2(-150, -137), Vector2(150, -137), Vector2(195, -133), Vector2(228, -116)]
	var out := PackedVector2Array()
	for k in ctrl.size() - 1:
		var a: Vector2 = C + ctrl[k]
		var b: Vector2 = C + ctrl[k + 1]
		var m := maxi(1, ceili(a.distance_to(b) / 2.0))
		for s in m: out.append(a.lerp(b, float(s) / m))
	out.append(C + ctrl[ctrl.size() - 1])
	return out

## The corners' gravel traps: [first sample, last sample, side (+1 along nrm, -1 against)], on the
## outside of every proper corner.
static func _traps() -> Array:
	var out := []
	var N := pts.size()
	var i := 0
	while i < N:
		if absf(kap[i]) > 1.0 / 75.0:
			var s := -signf(kap[i])
			var j := i
			while j < i + N and absf(kap[j % N]) > 1.0 / 110.0 and signf(kap[j % N]) == -s: j += 1
			var a := i - 6
			var b := j + 14
			# not along the pit straight: the pit wall is there
			var mid := pts[((a + b) / 2 + N) % N] - C
			if not (mid.y < -110.0 and absf(mid.x) < 200.0):
				out.append([a + N, b + N, s])
			i = j + 1
		else:
			i += 1
	return out

# ---------- building it ----------
static func build(S) -> void:
	if not ready: return
	var A = S.A
	A._begin("Skåneringen", Rect2(C.x - 365, C.y - 220, 730, 440))
	var col: CityCollision = S.col
	var N := pts.size()
	var asphalt := City.col(0x46474a)
	var white := City.col(0xeeeeea)
	var red := City.col(0xd0201a)
	var gravel := City.col(0xc2ab84)
	var y := y0 + 0.06
	# --- the asphalt, its white edge lines, the kerbs on the corners
	for i in N:
		var j := (i + 1) % N
		var a := pts[i]
		var b := pts[j]
		var na := nrm[i]
		var nb := nrm[j]
		A.DEC.face([_v(a + na * HW, y), _v(b + nb * HW, y), _v(b - nb * HW, y), _v(a - na * HW, y)], Vector3.UP, asphalt)
		for sd: float in [-1.0, 1.0]:
			A.DEC.face([_v(a + na * sd * (HW - 0.45), y + 0.012), _v(b + nb * sd * (HW - 0.45), y + 0.012), _v(b + nb * sd * (HW - 0.3), y + 0.012), _v(a + na * sd * (HW - 0.3), y + 0.012)], Vector3.UP, white)
		if absf(kap[i]) > 1.0 / 130.0:
			var kc := red if (i / 1) % 2 == 0 else white
			for sd: float in [-1.0, 1.0]:
				A.DEC.face([_v(a + na * sd * (HW - 0.1), y + 0.02), _v(b + nb * sd * (HW - 0.1), y + 0.02), _v(b + nb * sd * (HW + 1.3), y + 0.05), _v(a + na * sd * (HW + 1.3), y + 0.05)], Vector3.UP, kc)
	# the pit lane
	var pl := _pit_lane()
	for k in pl.size() - 1:
		var a := pl[k]
		var b := pl[k + 1]
		var n := (b - a).normalized().orthogonal()
		A.DEC.face([_v(a + n * 4.5, y - 0.005), _v(b + n * 4.5, y - 0.005), _v(b - n * 4.5, y - 0.005), _v(a - n * 4.5, y - 0.005)], Vector3.UP, asphalt.lightened(0.06))
	for r in _slabs():
		var q0: Vector2 = C + r.position
		var q1: Vector2 = C + r.end
		A.DEC.face([_v(q0, y - 0.01), _v(Vector2(q1.x, q0.y), y - 0.01), _v(q1, y - 0.01), _v(Vector2(q0.x, q1.y), y - 0.01)], Vector3.UP, asphalt.lightened(0.1))
	# --- gravel traps
	for t in _traps():
		for k in range(t[0], t[1]):
			var i: int = k % N
			var j: int = (k + 1) % N
			var s: float = t[2]
			var fade := 1.0 if k > t[0] + 4 and k < t[1] - 5 else 0.55
			A.DEC.face([_v(pts[i] + nrm[i] * s * (HW + 1.4), y - 0.01), _v(pts[j] + nrm[j] * s * (HW + 1.4), y - 0.01),
				_v(pts[j] + nrm[j] * s * (HW + 1.4 + 13.0 * fade), y - 0.01), _v(pts[i] + nrm[i] * s * (HW + 1.4 + 13.0 * fade), y - 0.01)], Vector3.UP, gravel)
	# --- start/finish: a chequered band across, the grid boxes behind it
	var lx := C.x + LINE_X
	var lz := C.y - 123.0
	for r in 2:
		for c in 12:
			var x0 := lx - 1.0 + r * 1.0
			var z0 := lz - HW + c * 1.0
			A.DEC.face([Vector3(x0, y + 0.02, z0), Vector3(x0 + 1.0, y + 0.02, z0), Vector3(x0 + 1.0, y + 0.02, z0 + 1.0), Vector3(x0, y + 0.02, z0 + 1.0)], Vector3.UP, white if (r + c) % 2 == 0 else City.col(0x111111))
	for g in 10:
		var gx := lx - 9.0 - g * 8.0
		var gz := lz + (-2.6 if g % 2 == 0 else 2.6)
		A.DEC.face([Vector3(gx, y + 0.02, gz - 1.3), Vector3(gx + 0.25, y + 0.02, gz - 1.3), Vector3(gx + 0.25, y + 0.02, gz + 1.3), Vector3(gx, y + 0.02, gz + 1.3)], Vector3.UP, white)
		var gl: Label3D = A._label(str(g + 1), Vector3(gx - 1.6, y + 0.03, gz), 1.2, Color(0.95, 0.95, 0.92), PI / 2)
		gl.rotation = Vector3(-PI / 2, PI / 2, 0)
	# --- the gravel loop
	var G := gpts.size()
	for i in G:
		var j := (i + 1) % G
		var a := gpts[i]
		var b := gpts[j]
		var na := gnrm[i]
		var nb := gnrm[j]
		var pa := [a + na * GHW, b + nb * GHW, b - nb * GHW, a - na * GHW]
		var v := []
		for q in pa: v.append(Vector3(q.x, S.terrain(q.x, q.y) + 0.1, q.y))
		A.DEC.face(v, Vector3.UP, gravel.darkened(0.04 * float((i / 3) % 2)))
		# a low bank of tyres along the outside of the bends
		if i % 3 == 0:
			var o: Vector2 = a - na * (GHW + 2.0)
			var od: Vector2 = o - (C + Vector2(85, 20))
			if od.dot(-na) > 0.0:
				_tyres(A.P, col, Vector3(o.x, S.terrain(o.x, o.y), o.y), 1, i)
	A._label("RALLYCROSS", Vector3(jump.x, S.terrain(jump.x, jump.y) + 3.4, jump.y) - Vector3(jump_dir.x, 0, jump_dir.y) * 26.0, 1.3, Color(1.0, 0.8, 0.2), atan2(jump_dir.x, jump_dir.y) + PI, 6)
	# --- armco round the outside, with gaps at the marshal posts; tyre walls in front at corners
	_armco(A, col)
	for t in _traps():
		var s: float = t[2]
		for k in range(t[0] + 4, t[1] - 4, 2):
			var i: int = k % N
			var q: Vector2 = pts[i] + nrm[i] * s * (HW + 15.3)
			if s * inside_sign > 0.0: continue        # the infield side has no armco to pad
			_tyres(A.P, col, _v(q, y0), 3, k)
	# --- the pit wall, the garages, the control tower, the paddock and its rally car's tent
	_pits(A, col)
	_grandstand(A, col)
	_gantry(A, col)
	_bridge(A, col)
	A._end()
	S.racetrack_place = ["Skåneringen", C.x, C.y, 360.0, "Skåne"]
	print("  skåneringen: %d m lap, %d m rallycross loop, at height %.1f" % [int(_length(pts)), int(_length(gpts)), y0])

static func _length(p: PackedVector2Array) -> float:
	var L := 0.0
	for i in p.size(): L += p[i].distance_to(p[(i + 1) % p.size()])
	return L

static func _v(q: Vector2, yy: float) -> Vector3: return Vector3(q.x, yy, q.y)

## A stack of `n` tyres, black with a white band (the kind lining every circuit).
static func _tyres(B: GeoBuilder, col: CityCollision, p: Vector3, n: int, salt: int) -> void:
	var r := 0.36
	var band := City.col(0xf2f2ee) if salt % 2 == 0 else City.col(0xd0201a)
	for k in n:
		var yb := p.y + k * 0.26
		for s in 8:
			var a0 := TAU * s / 8.0
			var a1 := TAU * (s + 1) / 8.0
			var o0 := Vector3(cos(a0), 0, sin(a0)) * r
			var o1 := Vector3(cos(a1), 0, sin(a1)) * r
			var c := band if k == n - 1 else City.col(0x1a1a1c)
			B.face([p + o0 + Vector3(0, yb - p.y, 0), p + o1 + Vector3(0, yb - p.y, 0), p + o1 + Vector3(0, yb - p.y + 0.26, 0), p + o0 + Vector3(0, yb - p.y + 0.26, 0)], (o0 + o1).normalized(), c)
		B.face([p + Vector3(r, yb - p.y + 0.26, 0), p + Vector3(0, yb - p.y + 0.26, r), p + Vector3(-r, yb - p.y + 0.26, 0), p + Vector3(0, yb - p.y + 0.26, -r)], Vector3.UP, City.col(0x101012))
	col.add_circle(p.x, p.z, r, p.y - 1.0, p.y + n * 0.26)

## Armco: a steel W-beam on posts, 15 m off the outside edge all round except the pit straight,
## with a 4 m gap at each marshal post (an orange hut with a flag) every 230 m or so.
static func _armco(A, col: CityCollision) -> void:
	var N := pts.size()
	var steel := City.col(0xb4b8bc)
	var post := City.col(0x6a6e72)
	var off := HW + 16.0
	var since := 120.0
	var posts := 0
	var prev := Vector2.INF
	for i in N:
		var q := pts[i] - nrm[i] * inside_sign * off
		var qn := pts[(i + 1) % N] - nrm[(i + 1) % N] * inside_sign * off
		var m := pts[i] - C
		if m.y < -108.0 and absf(m.x) < 236.0:
			prev = Vector2.INF
			continue
		since += q.distance_to(qn)
		if since > 230.0:
			# a marshal post in the gap
			since = 0.0
			posts += 1
			var o := pts[i] - nrm[i] * inside_sign * (off + 4.0)
			A.WALL.box(o.x - 1.2, y0, o.y - 1.2, o.x + 1.2, y0 + 2.4, o.y + 1.2, City.col(0xe86a10))
			A.P.box(o.x - 1.5, y0 + 2.4, o.y - 1.5, o.x + 1.5, y0 + 2.55, o.y + 1.5, City.col(0xf2f2ee))
			A.WIN.face([Vector3(o.x - 1.21, y0 + 1.2, o.y - 0.6), Vector3(o.x - 1.21, y0 + 1.2, o.y + 0.6), Vector3(o.x - 1.21, y0 + 2.0, o.y + 0.6), Vector3(o.x - 1.21, y0 + 2.0, o.y - 0.6)], Vector3.LEFT, Color(0.55, 0.6, 0.65, 0.0))
			col.add_box(o.x - 1.2, o.y - 1.2, o.x + 1.2, o.y + 1.2, y0 - 1.0, y0 + 2.6)
			A.P.box(o.x + 1.3, y0, o.y + 1.3, o.x + 1.38, y0 + 4.0, o.y + 1.38, post)
			A._slat(A.P, Vector3(o.x + 1.38, y0 + 3.9, o.y + 1.34), Vector3(o.x + 2.3, y0 + 3.6, o.y + 1.34), 0.2, City.col(0xf2d21a) if posts % 2 else City.col(0x1d6a3a))
			prev = Vector2.INF
			continue
		if since < 4.0:
			continue
		if prev != Vector2.INF:
			var d := (q - prev)
			var nn := d.normalized().orthogonal()
			for sd: float in [-1.0, 1.0]:
				var o3 := Vector3(nn.x, 0, nn.y) * sd * 0.08
				A.P.face([_v(prev, y0 + 0.45) + o3, _v(q, y0 + 0.45) + o3, _v(q, y0 + 0.78) + o3, _v(prev, y0 + 0.78) + o3], o3.normalized(), steel)
			col.add_box(minf(prev.x, q.x) - 0.25, minf(prev.y, q.y) - 0.25, maxf(prev.x, q.x) + 0.25, maxf(prev.y, q.y) + 0.25, y0 - 1.0, y0 + 0.85)
		if i % 2 == 0:
			A.P.box(q.x - 0.06, y0, q.y - 0.06, q.x + 0.06, y0 + 0.72, q.y + 0.06, post)
		prev = q

## Along the main straight: the pit wall (concrete, a catch fence on top) between the lap and the
## pit lane, then the garages with their roller doors and numbers, the control tower over them
## with the circuit's name, and the paddock behind with the rally team's tent.
static func _pits(A, col: CityCollision) -> void:
	var concrete := City.finish(City.col(0xd8d6d0), "render")
	var y := y0
	# pit wall at z -131.4 local, from x -190 to 185
	var wz := C.y - 131.4
	A.WALL.box(C.x - 190, y, wz - 0.3, C.x + 185, y + 1.0, wz + 0.3, concrete)
	for k in 38:
		var x := C.x - 190 + k * 10.0
		A.P.box(x - 0.05, y + 1.0, wz - 0.05, x + 0.05, y + 3.4, wz + 0.05, City.col(0x5a5e62))
	_wires(A.P, C.x - 190, C.x + 185, wz, y + 1.0, y + 3.4)
	col.add_box(C.x - 190, wz - 0.3, C.x + 185, wz + 0.3, y - 1.0, y + 3.4)
	# the pit boxes' painted lines on the lane
	for k in 12:
		var x := C.x - 140 + k * 24.0
		A.DEC.face([Vector3(x, y0 + 0.07, C.y - 141.5), Vector3(x + 0.2, y0 + 0.07, C.y - 141.5), Vector3(x + 0.2, y0 + 0.07, C.y - 136.0), Vector3(x, y0 + 0.07, C.y - 136.0)], Vector3.UP, City.col(0xeeeeea))
	# the garages: a long low block, doors facing the lane
	var gz0 := C.y - 158.0
	var gz1 := C.y - 142.0
	var gx0 := C.x - 150.0
	var gx1 := C.x + 150.0
	var wallc := City.finish(City.col(0xe8e6e0), "render")
	A.WALL.box(gx0, y, gz0, gx1, y + 6.0, gz1, wallc)
	A.P.box(gx0 - 0.5, y + 6.0, gz0 - 0.5, gx1 + 0.5, y + 6.35, gz1 + 2.5, City.col(0x3a3c40))
	col.add_box(gx0, gz0, gx1, gz1, y - 1.0, y + 6.4)
	var teams := [0xd0201a, 0x1d4f9c, 0xf2c21a, 0x1d6a3a, 0xe86a10, 0x111111, 0x8a2a9a, 0x2aa8c8, 0xf2f2ee, 0xd0201a]
	for k in 10:
		var x := gx0 + 8.0 + k * 29.0
		A.P.box(x, y + 0.02, gz1, x + 13.0, y + 4.3, gz1 + 0.06, City.col(0x8a8e92))
		for s in 9:
			A.P.box(x, y + 0.3 + s * 0.45, gz1 + 0.06, x + 13.0, y + 0.33 + s * 0.45, gz1 + 0.08, City.col(0x6a6e72))
		A.P.box(x - 0.4, y + 4.4, gz1, x + 13.4, y + 5.3, gz1 + 0.1, City.col(teams[k]))
		A._label("%d" % (k + 1), Vector3(x + 6.5, y + 4.85, gz1 + 0.15), 0.7, Color(1, 1, 1), 0.0, 8)
		A.WIN.face([Vector3(x + 13.5, y + 1.5, gz1 + 0.02), Vector3(x + 15.5, y + 1.5, gz1 + 0.02), Vector3(x + 15.5, y + 3.6, gz1 + 0.02), Vector3(x + 13.5, y + 3.6, gz1 + 0.02)], Vector3.BACK, Color(0.5, 0.55, 0.6, 1.0))
	# the control tower: three floors over the middle of the garages, glass all round the top
	var tx0 := C.x - 34.0
	var tx1 := C.x - 12.0
	A.WALL.box(tx0, y + 6.35, gz0 + 1.0, tx1, y + 13.0, gz1 - 1.0, wallc)
	A.P.box(tx0 - 1.5, y + 13.0, gz0 - 0.5, tx1 + 1.5, y + 13.4, gz1 + 1.0, City.col(0x2a2c30))
	for f in 2:
		var fy := y + 7.0 + f * 3.0
		A.WIN.face([Vector3(tx0 + 0.5, fy, gz1 - 0.98), Vector3(tx1 - 0.5, fy, gz1 - 0.98), Vector3(tx1 - 0.5, fy + 2.2, gz1 - 0.98), Vector3(tx0 + 0.5, fy + 2.2, gz1 - 0.98)], Vector3.BACK, Color(0.45, 0.55, 0.62, 1.0))
	col.add_box(tx0, gz0, tx1, gz1, y + 6.0, y + 13.4)
	A.P.box(tx0, y + 13.4, gz1 - 2.0, tx1, y + 15.2, gz1 - 1.7, City.col(0x1d4f9c))
	A._label("SKÅNERINGEN", Vector3((tx0 + tx1) * 0.5, y + 14.3, gz1 - 1.6), 1.2, Color(1, 1, 1), 0.0, 6)
	# the paddock: light poles, a team truck, the rally car's service tent
	for k in 4:
		var x := C.x - 150.0 + k * 100.0
		A.P.box(x - 0.15, y, C.y - 196.15, x + 0.15, y + 9.0, C.y - 195.85, City.col(0x7a7e82))
		col.add_circle(x, C.y - 196.0, 0.25, y - 1.0, y + 9.0)
	# the team truck: a white box trailer with a blue stripe behind a cab
	var tk := C + Vector2(-60, -186)
	A.WALL.box(tk.x - 7.0, y + 1.1, tk.y - 1.3, tk.x + 6.0, y + 4.0, tk.y + 1.3, City.col(0xf2f2ee))
	A.P.box(tk.x - 7.02, y + 2.2, tk.y - 1.32, tk.x + 6.02, y + 2.6, tk.y + 1.32, City.col(0x1d4f9c))
	A.WALL.box(tk.x + 6.3, y + 0.9, tk.y - 1.25, tk.x + 8.6, y + 3.6, tk.y + 1.25, City.col(0x1d4f9c))
	A.WIN.face([Vector3(tk.x + 8.61, y + 2.3, tk.y - 1.0), Vector3(tk.x + 8.61, y + 2.3, tk.y + 1.0), Vector3(tk.x + 8.61, y + 3.3, tk.y + 1.0), Vector3(tk.x + 8.61, y + 3.3, tk.y - 1.0)], Vector3.RIGHT, Color(0.4, 0.45, 0.5, 0.0))
	for wx in [-5.0, -3.6, 3.8, 7.6]:
		for sz in [-1.0, 1.0]:
			A.P.box(tk.x + wx - 0.5, y, tk.y + sz * 1.3 - 0.15, tk.x + wx + 0.5, y + 1.0, tk.y + sz * 1.3 + 0.15, City.col(0x151517))
	col.add_box(tk.x - 7.0, tk.y - 1.35, tk.x + 8.6, tk.y + 1.35, y - 1.0, y + 4.0)
	A._label("ULV RALLY TEAM", Vector3(tk.x - 0.5, y + 3.3, tk.y + 1.33), 0.6, Color(0.12, 0.2, 0.45), 0.0)
	# the service tent: an open-fronted canopy in the team's colours over a patch of rubber mat
	var sp := C + SPAWN_LOCAL
	var tc := [City.col(0x1d4f9c), City.col(0xf2c21a)]
	for sx: float in [-5.0, 5.0]:
		for sz: float in [-4.0, 4.0]:
			A.P.box(sp.x + sx - 0.05, y, sp.y + sz - 0.05, sp.x + sx + 0.05, y + 3.0, sp.y + sz + 0.05, City.col(0xb0b4b8))
	for s in 10:
		var x0 := sp.x - 5.0 + s * 1.0
		var c: Color = tc[s % 2]
		A.P.face([Vector3(x0, y + 3.0, sp.y - 4.0), Vector3(x0 + 1.0, y + 3.0, sp.y - 4.0), Vector3(x0 + 1.0, y + 3.6, sp.y), Vector3(x0, y + 3.6, sp.y)], Vector3.UP, c)
		A.P.face([Vector3(x0, y + 3.6, sp.y), Vector3(x0 + 1.0, y + 3.6, sp.y), Vector3(x0 + 1.0, y + 3.0, sp.y + 4.0), Vector3(x0, y + 3.0, sp.y + 4.0)], Vector3.UP, c)
		A.P.face([Vector3(x0, y + 3.0, sp.y - 4.0), Vector3(x0 + 1.0, y + 3.0, sp.y - 4.0), Vector3(x0 + 1.0, y + 2.6, sp.y - 4.0), Vector3(x0, y + 2.6, sp.y - 4.0)], Vector3.FORWARD, c)
	A.WALL.face([Vector3(sp.x - 5.0, y, sp.y - 4.0), Vector3(sp.x + 5.0, y, sp.y - 4.0), Vector3(sp.x + 5.0, y + 3.0, sp.y - 4.0), Vector3(sp.x - 5.0, y + 3.0, sp.y - 4.0)], Vector3.BACK, City.col(0x1d4f9c))
	A.DEC.face([Vector3(sp.x - 5.0, y0 + 0.06, sp.y - 4.0), Vector3(sp.x + 5.0, y0 + 0.06, sp.y - 4.0), Vector3(sp.x + 5.0, y0 + 0.06, sp.y + 4.0), Vector3(sp.x - 5.0, y0 + 0.06, sp.y + 4.0)], Vector3.UP, City.col(0x222224))
	# tyres stacked by the tent, a tool chest
	for k in 3:
		_tyres(A.P, col, Vector3(sp.x - 4.2 + k * 0.85, y0, sp.y - 3.3), 4, 1)
	A.WALL.box(sp.x + 3.6, y, sp.y - 3.6, sp.x + 4.6, y + 1.1, sp.y - 2.9, City.col(0xd0201a))
	col.add_box(sp.x - 5.1, sp.y - 4.1, sp.x + 5.1, sp.y - 3.9, y - 1.0, y + 3.0)
	A._label("ULV R4", Vector3(sp.x, y + 2.2, sp.y - 3.95), 0.6, Color(1, 1, 1), 0.0, 4)

## A catch fence's wires: thin horizontal strands between its posts (along x, at z).
static func _wires(B: GeoBuilder, xa: float, xb: float, z: float, ya: float, yb: float) -> void:
	var n := 9
	for k in n:
		var yy := lerpf(ya, yb, float(k) / (n - 1))
		B.box(xa, yy - 0.012, z - 0.012, xb, yy + 0.012, z + 0.012, City.col(0x8a8e92))

## The grandstand across the track from the pits: concrete tiers of blue and yellow seats facing
## the straight, a roof on columns, a catch fence along the front.
static func _grandstand(A, col: CityCollision) -> void:
	var x0 := C.x - 110.0
	var x1 := C.x + 70.0
	var front := C.y - 110.0
	var concrete := City.finish(City.col(0xcfcdc6), "render")
	# catch fence along the infield edge of the straight
	var fz := C.y - 114.5
	for k in 36:
		var x := x0 - 30.0 + k * 7.0
		A.P.box(x - 0.05, y0, fz - 0.05, x + 0.05, y0 + 3.6, fz + 0.05, City.col(0x5a5e62))
	A.WALL.box(x0 - 30.0, y0, fz - 0.15, x1 + 25.0, y0 + 0.9, fz + 0.15, concrete)
	_wires(A.P, x0 - 30.0, x1 + 25.0, fz, y0 + 0.9, y0 + 3.6)
	col.add_box(x0 - 30.0, fz - 0.2, x1 + 25.0, fz + 0.2, y0 - 1.0, y0 + 3.6)
	# the tiers: 12 rows rising away from the track
	var seat := [City.col(0x1d4f9c), City.col(0xf2c21a)]
	for r in 12:
		var z0 := front + r * 0.9
		var top := y0 + 1.2 + r * 0.5
		A.WALL.box(x0, y0, z0, x1, top, z0 + 0.9, concrete)
		var x := x0 + 0.3
		var k := 0
		while x < x1 - 0.6:
			var c: Color = seat[0] if ((int((x - x0) / 15.0) + r / 4) % 2 == 0) else seat[1]
			A.P.box(x, top, z0 + 0.25, x + 0.45, top + 0.22, z0 + 0.7, c)
			A.P.box(x, top + 0.22, z0 + 0.6, x + 0.45, top + 0.55, z0 + 0.7, c)
			x += 0.55
			k += 1
	var back := front + 12 * 0.9
	A.WALL.box(x0, y0, back, x1, y0 + 7.4, back + 0.3, concrete)
	col.add_box(x0, front, x1, back + 0.3, y0 - 1.0, y0 + 7.4)
	# the roof, on columns at the back, cantilevered out over the front rows
	for k in 7:
		var x := x0 + k * (x1 - x0) / 6.0
		A.P.box(x - 0.2, y0 + 7.4, back - 0.2, x + 0.2, y0 + 12.0, back + 0.2, City.col(0xe8e8e4))
	A.P.face([Vector3(x0 - 1.0, y0 + 11.0, front - 2.0), Vector3(x1 + 1.0, y0 + 11.0, front - 2.0), Vector3(x1 + 1.0, y0 + 12.2, back + 0.4), Vector3(x0 - 1.0, y0 + 12.2, back + 0.4)], Vector3.UP, City.col(0xe8e8e4))
	A.P.face([Vector3(x0 - 1.0, y0 + 12.2, back + 0.4), Vector3(x1 + 1.0, y0 + 12.2, back + 0.4), Vector3(x1 + 1.0, y0 + 11.0, front - 2.0), Vector3(x0 - 1.0, y0 + 11.0, front - 2.0)], Vector3.DOWN, City.col(0x9a9c9e))
	A.P.box(x0 - 1.0, y0 + 10.2, front - 2.1, x1 + 1.0, y0 + 11.0, front - 1.9, City.col(0x1d4f9c))
	A._label("SKÅNERINGEN", Vector3((x0 + x1) * 0.5, y0 + 10.6, front - 2.15), 0.7, Color(1, 1, 1), PI, 6)
	# the timing pylon at the end: a tall black board of positions
	var pp := Vector3(x1 + 12.0, y0, front + 4.0)
	A.WALL.box(pp.x - 1.2, pp.y, pp.z - 0.4, pp.x + 1.2, pp.y + 12.0, pp.z + 0.4, City.col(0x16171a))
	col.add_box(pp.x - 1.2, pp.z - 0.4, pp.x + 1.2, pp.z + 0.4, pp.y - 1.0, pp.y + 12.0)
	for k in 8:
		A._label("%d  %02d" % [k + 1, [7, 23, 11, 4, 31, 19, 2, 88][k]], Vector3(pp.x, pp.y + 10.8 - k * 1.2, pp.z - 0.42), 0.8, Color(1.0, 0.85, 0.25) if k == 0 else Color(0.95, 0.95, 0.92), PI, 0)

## The start lights: a gantry over the grid with five columns of two red lamps; they run a start
## (on one by one, then all out) every half minute.
static func _gantry(A, col: CityCollision) -> void:
	var gx := C.x + LINE_X + 2.0
	var za := C.y - 130.2
	var zb := C.y - 115.6
	var steel := City.col(0x2a2c30)
	for z in [za, zb]:
		A.P.box(gx - 0.2, y0, z - 0.2, gx + 0.2, y0 + 7.2, z + 0.2, steel)
		col.add_circle(gx, z, 0.3, y0 - 1.0, y0 + 7.2)
	A.P.box(gx - 0.35, y0 + 6.4, za, gx + 0.35, y0 + 7.2, zb, steel)
	lamps = []
	for c in 5:
		var z := C.y - 125.4 + c * 1.1
		A.P.box(gx - 0.42, y0 + 5.2, z - 0.4, gx - 0.2, y0 + 6.4, z + 0.4, City.col(0x111113))
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.18, 0.02, 0.02)
		for k in 2:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.17; sm.height = 0.1; sm.radial_segments = 12; sm.rings = 4
			mi.mesh = sm
			mi.material_override = m
			mi.position = Vector3(gx - 0.45, y0 + 5.55 + k * 0.5, z)
			mi.rotation.z = PI / 2
			A.cur.add_child(mi)
		lamps.append(m)

## An arched bridge over the back straight, the circuit's name across it.
static func _bridge(A, col: CityCollision) -> void:
	var i := 0
	var bd := INF
	for k in pts.size():
		var d := pts[k].distance_to(C + Vector2(140, 146))
		if d < bd: bd = d; i = k
	var c := pts[i]
	var n := nrm[i]
	var t := n.orthogonal()
	var span := HW + 5.0
	var white := City.col(0xf2f2ee)
	for sd: float in [-1.0, 1.0]:
		var f := c + n * sd * span
		A.WALL.box(f.x - 1.0, y0, f.y - 1.0, f.x + 1.0, y0 + 6.0, f.y + 1.0, City.finish(City.col(0xd8d6d0), "render"))
		col.add_box(f.x - 1.0, f.y - 1.0, f.x + 1.0, f.y + 1.0, y0 - 1.0, y0 + 6.0)
	# the arch: 16 segments of a deep blue band, white letters along both faces
	var prev := Vector3.INF
	for k in 17:
		var a := PI * k / 16.0
		var q := c + n * cos(a) * span
		var h := y0 + 6.0 + sin(a) * 3.2
		var p := Vector3(q.x, h, q.y)
		if prev != Vector3.INF:
			for e: float in [-1.0, 1.0]:
				var o := Vector3(t.x, 0, t.y) * e * 0.8
				A.P.face([prev + o, p + o, p + o + Vector3(0, 1.6, 0), prev + o + Vector3(0, 1.6, 0)], o.normalized(), City.col(0x1d4f9c))
			A.P.face([prev + Vector3(0, 1.6, 0) - Vector3(t.x, 0, t.y) * 0.8, p + Vector3(0, 1.6, 0) - Vector3(t.x, 0, t.y) * 0.8, p + Vector3(0, 1.6, 0) + Vector3(t.x, 0, t.y) * 0.8, prev + Vector3(0, 1.6, 0) + Vector3(t.x, 0, t.y) * 0.8], Vector3.UP, white)
			A.P.face([prev + Vector3(t.x, 0, t.y) * 0.8, p + Vector3(t.x, 0, t.y) * 0.8, p - Vector3(t.x, 0, t.y) * 0.8, prev - Vector3(t.x, 0, t.y) * 0.8], Vector3.DOWN, City.col(0x16305e))
		prev = p
	for e: float in [-1.0, 1.0]:
		var l: Label3D = A._label("SKÅNERINGEN", Vector3(c.x, y0 + 9.9, c.y) + Vector3(t.x, 0, t.y) * e * 0.82, 1.3, Color(1, 1, 1), atan2(t.x * e, t.y * e), 6)
		l.double_sided = false

## Run the start lights.
static func animate(dt: float) -> void:
	if lamps.is_empty(): return
	_lt = fmod(_lt + dt, 30.0)
	var on := 0
	if _lt < 5.0: on = int(_lt) + 1
	elif _lt < 5.6: on = 5
	for c in lamps.size():
		(lamps[c] as StandardMaterial3D).albedo_color = Color(1.0, 0.08, 0.05) if c < on else Color(0.18, 0.02, 0.02)

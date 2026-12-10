class_name Airport
extends RefCounted
## Småland Airport, east of Fyrisstad between lake Möckeln and the coast: runway 09/27, 1.3 km by 45 m
## (short for a jumbo, but this is a small country), a parallel taxiway, the apron with Linnéa's
## stand and a jet bridge, the terminal, the control tower, a hangar and the car park, reached by
## Flygplatsvägen off the E4. Everything is laid out in the runway's own frame: u along it towards
## the east (27's threshold), v to the north (the apron side).

const A := Vector2(110, 1435)        # threshold 09, the west end
const B := Vector2(1400, 1522)       # threshold 27, the east end
const HW := 22.5
const TWY_V := 75.0
const STAND := Vector2(-420.0, 150.0)
static var C := (A + B) * 0.5
static var U := (B - A).normalized()
static var N := Vector2(U.y, -U.x)    # to the north
static var HL := A.distance_to(B) * 0.5
static var y0 := 0.0
static var ready := false

static func w(u: float, v: float) -> Vector2: return C + U * u + N * v
static func w3(u: float, v: float, y: float) -> Vector3:
	var p := w(u, v)
	return Vector3(p.x, y, p.y)
static func local(x: float, z: float) -> Vector2:
	var d := Vector2(x, z) - C
	return Vector2(d.dot(U), d.dot(N))

## Inside the airport's fence (runway, taxiway, apron and buildings), with a margin.
static func inside(x: float, z: float, margin := 0.0) -> bool:
	var l := local(x, z)
	return absf(l.x) < HL + 30.0 + margin and l.y > -45.0 - margin and l.y < 300.0 + margin

## The jumbo's stand: on the apron, nose to the south, towards the taxiway.
static func spawn() -> Transform3D:
	var f := -N
	var yaw := atan2(f.x, f.y)
	return Transform3D(Basis(Vector3.UP, yaw), w3(STAND.x, STAND.y, y0))

## Where fast travel puts you: at the foot of the airstairs.
static func door() -> Vector2:
	var sp := spawn()
	var p := sp * Vector3(9.0, 0, 24.0)
	return Vector2(p.x, p.z)

static func runway_hdg() -> float:
	return fposmod(rad_to_deg(atan2(U.x, -U.y)), 360.0)

## Flatten the site before the roads are carved (so Flygplatsvägen meets it flat).
static func level(S) -> void:
	var sum := 0.0
	var cnt := 0
	for i in range(-600, 601, 100):
		for j in range(-20, 241, 60):
			var p := w(i, j)
			sum += S.terrain(p.x, p.y); cnt += 1
	y0 = clampf(sum / cnt, 4.0, 30.0)
	var H: PackedFloat32Array = S.H
	for j in S.NZC + 1:
		var z: float = S.Z0 + j * S.CS
		if z < C.y - 450.0 or z > C.y + 200.0: continue
		for i in S.NXC + 1:
			var x: float = S.X0 + i * S.CS
			if absf(x - C.x) > HL + 160.0: continue
			var l := local(x, z)
			var d := Vector2(maxf(absf(l.x) - (HL + 40.0), 0.0), maxf(maxf(-45.0 - l.y, l.y - 300.0), 0.0)).length()
			if d > 70.0: continue
			var n: int = j * (S.NXC + 1) + i
			H[n] = lerpf(y0, H[n], smoothstep(0.0, 70.0, d))
	S.H = H
	# no trees, no cottages: all of it clear; the paving is road
	var lo := Vector2(INF, INF)
	var hi := -lo
	for c in [w(-HL - 40, -50), w(HL + 40, -50), w(-HL - 40, 305), w(HL + 40, 305)]:
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y)); hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
	S._clear_rect(lo.x, lo.y, hi.x, hi.y)
	var u := -HL
	while u <= HL:
		for v in [-15.0, 0.0, 15.0]:
			var p := w(u, v)
			S._stamp(p.x, p.y, 9.0, S.M_ROAD)
		u += 8.0
	u = -HL + 60.0
	while u <= HL - 60.0:
		var p := w(u, TWY_V)
		S._stamp(p.x, p.y, 12.0, S.M_ROAD)
		u += 8.0
	for cu in _connectors():
		var vv := HW
		while vv <= TWY_V:
			var p := w(cu, vv)
			S._stamp(p.x, p.y, 11.0, S.M_ROAD)
			vv += 6.0
	var au := -560.0
	while au <= -150.0:
		var av := TWY_V
		while av <= 205.0:
			var p := w(au, av)
			S._stamp(p.x, p.y, 6.0, S.M_ROAD)
			av += 8.0
		au += 8.0
	ready = true

static func _connectors() -> Array: return [-HL + 60.0, -330.0, 120.0, HL - 60.0]

## The road from the E4 to the terminal (added to the south's roads).
static func road_ctrl() -> Array:
	var t := w(-470.0, 262.0)
	var m := w(-650.0, 250.0)
	return [Vector3(26, NAN, 1305), Vector3(m.x, NAN, m.y), Vector3(t.x, NAN, t.y)]

static func build(S) -> void:
	if not ready: return
	var AR = S.A
	var lo := w(-HL - 40, 305)
	AR._begin("Småland Airport", Rect2(lo.x, lo.y, 2 * HL + 80, 360))
	var col: CityCollision = S.col
	var asphalt := City.col(0x3c3d40)
	var concrete := City.col(0x9c9a94)
	var white := City.col(0xeeeee8)
	var yellow := City.col(0xe8c020)
	var y := y0 + 0.08
	var quad := func(B: GeoBuilder, u0: float, v0: float, u1: float, v1: float, yy: float, c: Color) -> void:
		B.face([w3(u0, v0, yy), w3(u1, v0, yy), w3(u1, v1, yy), w3(u0, v1, yy)], Vector3.UP, c)
	# --- the runway and its markings
	quad.call(AR.DEC, -HL - 30, -HW - 4, HL + 30, HW + 4, y - 0.01, asphalt.lightened(0.08))
	quad.call(AR.DEC, -HL, -HW, HL, HW, y, asphalt)
	for sd in [-1.0, 1.0]:
		quad.call(AR.DEC, -HL, sd * (HW - 1.6), HL, sd * (HW - 0.7), y + 0.01, white)        # edge lines
	var u := -HL + 120.0
	while u < HL - 120.0:
		quad.call(AR.DEC, u, -0.45, u + 30.0, 0.45, y + 0.01, white)                          # centre line
		u += 50.0
	for e in [-1.0, 1.0]:
		var ue: float = e * HL
		var inw: float = -e
		# piano keys at the threshold
		for k in 8:
			var vv := -HW + 3.0 + k * 5.4 + (2.0 if k >= 4 else 0.0)
			if absf(vv) < 1.8: continue
			quad.call(AR.DEC, ue + inw * 6.0, vv, ue + inw * 36.0, vv + 1.8, y + 0.01, white)
		# the touchdown zone and the aiming point
		for sd in [-1.0, 1.0]:
			quad.call(AR.DEC, ue + inw * 150.0, sd * 6.0, ue + inw * 195.0, sd * 15.0, y + 0.01, white)
			quad.call(AR.DEC, ue + inw * 260.0, sd * 8.0, ue + inw * 282.0, sd * 12.0, y + 0.01, white)
		var num := "09" if e < 0 else "27"
		var l: Label3D = AR._label(num, w3(ue + inw * 70.0, 0.0, y + 0.03), 14.0, Color(0.95, 0.95, 0.92), 0.0)
		l.rotation = Vector3(-PI / 2, atan2(U.x, U.y) + (0.0 if e < 0 else PI), 0)
		l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		# PAPI: four lights left of the touchdown zone
		for k in 4:
			var pp := w3(ue + inw * 280.0, inw * (HW + 15.0 + k * 9.0), y)     # on the landing pilot's left
			AR.P.box(pp.x - 1.2, y, pp.z - 0.8, pp.x + 1.2, y + 1.2, pp.z + 0.8, City.col(0x30343a))
			AR.DEC.box(pp.x - 0.8, y + 1.2, pp.z - 0.5, pp.x + 0.8, y + 1.7, pp.z + 0.5, City.col(0xff3020) if k < 2 else white)
	# edge lights every 60 m, both sides
	u = -HL
	while u <= HL:
		for sd in [-1.0, 1.0]:
			var p := w3(u, sd * (HW + 2.0), y)
			AR.DEC.box(p.x - 0.25, y, p.z - 0.25, p.x + 0.25, y + 0.45, p.z + 0.25, City.col(0xfff2c0))
		u += 60.0
	# --- the taxiways: the parallel one, its links to the runway, a yellow centre line
	quad.call(AR.DEC, -HL + 40.0, TWY_V - 11.5, HL - 40.0, TWY_V + 11.5, y - 0.005, asphalt.lightened(0.04))
	quad.call(AR.DEC, -HL + 40.0, TWY_V - 0.25, HL - 40.0, TWY_V + 0.25, y + 0.005, yellow)
	for cu in _connectors():
		quad.call(AR.DEC, cu - 11.5, HW, cu + 11.5, TWY_V, y - 0.006, asphalt.lightened(0.04))
		quad.call(AR.DEC, cu - 0.25, HW + 2.0, cu + 0.25, TWY_V, y + 0.004, yellow)
		# a hold line where the taxiway meets the runway
		quad.call(AR.DEC, cu - 11.5, HW + 8.0, cu + 11.5, HW + 9.0, y + 0.006, yellow)
	# --- the apron, the stand's lead-in line
	quad.call(AR.DEC, -560.0, TWY_V + 11.5, -150.0, 205.0, y - 0.004, concrete)
	quad.call(AR.DEC, STAND.x - 0.25, TWY_V, STAND.x + 0.25, STAND.y + 30.0, y + 0.006, yellow)
	quad.call(AR.DEC, STAND.x - 8.0, STAND.y + 31.0, STAND.x + 8.0, STAND.y + 32.0, y + 0.006, yellow)
	# --- the terminal: a long glass hall with a wavy roof, the jet bridge out to the stand
	var glass := City.col(0x5d7a8e)
	var frame := City.col(0xc8ccd0)
	var tv0 := 210.0
	var tv1 := 245.0
	var tu0 := -560.0
	var tu1 := -200.0
	_obox(AR.P, tu0, tv0, tu1, tv1, y, y + 3.0, City.col(0xd8d4cc))
	_obox(AR.WIN, tu0 + 0.2, tv0 - 0.2, tu1 - 0.2, tv1 + 0.2, y + 3.0, y + 13.0, glass)
	var k := 0
	var cu2 := tu0
	while cu2 < tu1:
		var rise := 2.0 * sin(k * 0.9)
		_obox(AR.P, cu2, tv0 - 3.0, cu2 + 20.0, tv1 + 3.0, y + 13.0, y + 14.2 + maxf(0.0, rise), frame)
		_obox(AR.P, cu2 - 0.3, tv0 - 0.4, cu2 + 0.3, tv0, y, y + 13.0, frame)
		cu2 += 20.0
		k += 1
	var tl: Label3D = AR._label("SMÅLAND AIRPORT", w3((tu0 + tu1) * 0.5, tv0 - 0.6, y + 15.6), 4.0, Color(0.15, 0.25, 0.45), atan2(-N.x, -N.y))
	tl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_aabb_col(col, tu0, tv0, tu1, tv1, y, y + 14.0)
	# the jet bridge: a corridor from the terminal to Linnéa's door, on a leg
	_obox(AR.P, STAND.x + 1.0, STAND.y + 20.0, STAND.x + 4.5, tv0, y + 6.0, y + 9.2, City.col(0xb8bcc0))
	_obox(AR.P, STAND.x + 2.0, STAND.y + 30.0, STAND.x + 3.5, STAND.y + 31.5, y, y + 6.0, City.col(0x6a6e74))
	# --- the control tower
	var tu := -130.0
	var tvv := 228.0
	_obox(AR.P, tu - 3.0, tvv - 3.0, tu + 3.0, tvv + 3.0, y, y + 34.0, City.col(0xe4e2dc))
	_obox(AR.P, tu - 5.5, tvv - 5.5, tu + 5.5, tvv + 5.5, y + 34.0, y + 35.0, City.col(0x50555c))
	_obox(AR.WIN, tu - 5.0, tvv - 5.0, tu + 5.0, tvv + 5.0, y + 35.0, y + 39.0, City.col(0x2e4a5c))
	_obox(AR.P, tu - 6.0, tvv - 6.0, tu + 6.0, tvv + 6.0, y + 39.0, y + 40.0, City.col(0x50555c))
	var tp := w3(tu, tvv, y + 40.0)
	AR.P.box(tp.x - 0.15, y + 40.0, tp.z - 0.15, tp.x + 0.15, y + 46.0, tp.z + 0.15, City.col(0xd02020))
	_aabb_col(col, tu - 3.0, tvv - 3.0, tu + 3.0, tvv + 3.0, y, y + 40.0)
	# --- the hangar: a big shed with a curved roof, doors open to the south
	var hu0 := -110.0
	var hu1 := 30.0
	var hv0 := 110.0
	var hv1 := 195.0
	_obox(AR.WALL, hu0, hv0 + 2.0, hu1, hv1, y, y + 22.0, City.col(0xa8acb0))
	for sg in 8:
		var a0 := sg / 8.0
		var a1 := (sg + 1) / 8.0
		var h0 := 22.0 + 8.0 * sin(a0 * PI)
		var h1 := 22.0 + 8.0 * sin(a1 * PI)
		var ua := lerpf(hu0, hu1, a0)
		var ub := lerpf(hu0, hu1, a1)
		AR.P.face([w3(ua, hv0, y + h0), w3(ub, hv0, y + h1), w3(ub, hv1, y + h1), w3(ua, hv1, y + h0)], Vector3.UP, City.col(0x7a8088))
	_obox(AR.DEC, hu0 + 6.0, hv0 + 1.8, hu1 - 6.0, hv0 + 2.2, y, y + 18.0, City.col(0x22252a))
	var hl: Label3D = AR._label("SMÅLANDSFLYG", w3((hu0 + hu1) * 0.5, hv0 - 0.3, y + 25.0), 3.4, Color(0.12, 0.3, 0.56), atan2(N.x, N.y))
	hl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_aabb_col(col, hu0, hv0 + 2.0, hu1, hv1, y, y + 30.0)
	# --- the car park and the fuel farm
	_obox(AR.DEC, -560.0, 250.0, -360.0, 280.0, y - 0.02, y + 0.02, asphalt.lightened(0.12))
	for cx in range(-552, -360, 8):
		_obox(AR.DEC, cx, 250.5, cx + 0.3, 262.0, y + 0.03, y + 0.05, white)
	for fu in [60.0, 80.0, 100.0]:
		var fp := w3(fu, 175.0, y)
		AR.P.box(fp.x - 6.0, y, fp.z - 6.0, fp.x + 6.0, y + 9.0, fp.z + 6.0, City.col(0xe8e8e2))
		col.add_circle(fp.x, fp.z, 6.0, y - 1.0, y + 9.0)
	# --- the windsock, by 09's threshold
	var ws := w3(-HL + 120.0, -HW - 30.0, y)
	AR.P.box(ws.x - 0.12, y, ws.z - 0.12, ws.x + 0.12, y + 7.0, ws.z + 0.12, City.col(0xdddddd))
	AR.P.box(ws.x, y + 6.3, ws.z - 0.4, ws.x + 4.0, y + 7.0, ws.z + 0.4, City.col(0xff7a1a))
	AR._end()
	S.airport_place = ["Småland Airport", C.x, C.y, HL + 60.0, "Småland"]
	print("  småland airport: runway %02d/%02d, %d m, at height %.1f" % [int(roundf(runway_hdg() / 10.0)) % 36, int(roundf(runway_hdg() / 10.0) + 18) % 36, int(2 * HL), y0])

## A box in the runway's frame (u, v), as faces.
static func _obox(B: GeoBuilder, u0: float, v0: float, u1: float, v1: float, ya: float, yb: float, c: Color) -> void:
	var p := [w3(u0, v0, 0), w3(u1, v0, 0), w3(u1, v1, 0), w3(u0, v1, 0)]
	var ctr := (w3(u0, v0, 0) + w3(u1, v1, 0)) * 0.5
	for i in 4:
		var a: Vector3 = p[i]
		var b: Vector3 = p[(i + 1) % 4]
		var out := ((a + b) * 0.5 - ctr)
		B.face([Vector3(a.x, ya, a.z), Vector3(b.x, ya, b.z), Vector3(b.x, yb, b.z), Vector3(a.x, yb, a.z)], out, c)
	B.face([Vector3(p[0].x, yb, p[0].z), Vector3(p[1].x, yb, p[1].z), Vector3(p[2].x, yb, p[2].z), Vector3(p[3].x, yb, p[3].z)], Vector3.UP, c)

static func _aabb_col(col: CityCollision, u0: float, v0: float, u1: float, v1: float, ya: float, yb: float) -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for c in [w(u0, v0), w(u1, v0), w(u1, v1), w(u0, v1)]:
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y)); hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
	col.add_box(lo.x + 1.0, lo.y + 1.0, hi.x - 1.0, hi.y - 1.0, ya - 1.0, yb)

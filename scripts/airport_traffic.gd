class_name AirportTraffic
extends Node3D
## Two more jumbos at Småland Airport, on a loop: in from the east down a 3° glide path onto 27,
## flare, touch down and roll out, turn off and taxi to the second stand on the apron, park with the
## beacon off, push back, taxi out along the parallel taxiway, line up on 27, take off west and climb
## away. Out of sight they come round to the final approach again. The two are spaced half a loop
## apart (with a check that their paths never cross on the ground), so one arrives every few minutes.
##
## Scripted, not flown: a track of (u, v) points in the runway's frame with heights and speeds,
## timed once, then looked up by time.

const STAND2 := Vector2(-260.0, 150.0)
const GLIDE := 0.0524              # tan 3°

var planes: Array = []             # {node, off}
var pts := PackedVector3Array()    # (u, alt, v)
var times := PackedFloat32Array()
var rev := PackedByteArray()       # 1 where it's pushed backwards
var hid := PackedByteArray()       # 1 while it's out of sight, coming round
var period := 0.0
var _t := 0.0

func setup() -> void:
	_build()
	var liv := [Airliners.LIVERIES[0], Airliners.LIVERIES[4]]
	var off := _spacing()
	for k in 2:
		var n := Airliners.model(liv[k])
		add_child(n)
		planes.append({"node": n, "off": k * off, "phase": k * 0.5})
	_place(0.0)

# ---------- the track ----------
var _spd: Array[float] = []

func _add(p: Vector3, s: float, r := false, h := false) -> void:
	pts.append(p)
	_spd.append(s)
	rev.append(1 if r else 0)
	hid.append(1 if h else 0)

## A polyline in (u, v) with its corners rounded to radius r, sampled every step metres.
static func _poly(c: Array, r: float, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.append(c[0])
	for i in range(1, c.size() - 1):
		var a: Vector2 = c[i - 1]
		var b: Vector2 = c[i]
		var d: Vector2 = c[i + 1]
		var u1 := (b - a).normalized()
		var u2 := (d - b).normalized()
		var th := acos(clampf(u1.dot(u2), -1.0, 1.0))
		var tl := minf(r * tan(th * 0.5), minf(a.distance_to(b), b.distance_to(d)) * 0.5)
		var p0 := b - u1 * tl
		_line(out, p0, step)
		# the arc, approximated by a quadratic through the corner
		var p2 := b + u2 * tl
		var n := maxi(2, int(tl * th / step) + 1)
		for k in range(1, n + 1):
			var t := float(k) / n
			out.append(p0.lerp(b, t).lerp(b.lerp(p2, t), t))
	_line(out, c[c.size() - 1], step)
	return out

static func _line(out: PackedVector2Array, to: Vector2, step: float) -> void:
	var from := out[out.size() - 1]
	var n := int(from.distance_to(to) / step)
	for k in range(1, n + 1): out.append(from.lerp(to, float(k) / n))
	if n == 0 and from.distance_to(to) > 0.01: out.append(to)

## Lay a path's points with speeds eased from s0 to s1 (by distance, or as steady acceleration).
func _leg(path: PackedVector2Array, s0: float, s1: float, alt: Callable, r := false, accel := false) -> void:
	var L := 0.0
	for i in range(1, path.size()): L += path[i - 1].distance_to(path[i])
	var d := 0.0
	for i in path.size():
		if i > 0: d += path[i - 1].distance_to(path[i])
		var t := d / maxf(L, 0.01)
		var s := sqrt(lerpf(s0 * s0, s1 * s1, t)) if accel else lerpf(s0, s1, t)
		if i == 0 and not pts.is_empty(): continue
		_add(Vector3(path[i].x, alt.call(path[i]), path[i].y), maxf(s, 0.6), r)

func _hold(sec: float) -> void:
	var p := pts[pts.size() - 1]
	# a hold: the same point again, timed by the seconds asked for
	_add(p, -sec, rev[rev.size() - 1] == 1)

func _build() -> void:
	var HL := Airport.HL
	var td := HL - 320.0
	var zero := func(_p: Vector2) -> float: return 0.0
	# the final approach and the flare
	var fin := PackedVector2Array([Vector2(td + 9500.0, 0.0)])
	_line(fin, Vector2(td, 0.0), 40.0)
	_leg(fin, 80.0, 70.0, func(p: Vector2) -> float:
		var x := p.x - td
		return GLIDE * x * smoothstep(0.0, 320.0, x))
	# the roll-out, the turn-off, the taxi in
	var roll := PackedVector2Array([Vector2(td, 0.0)])
	_line(roll, Vector2(-200.0, 0.0), 15.0)
	_leg(roll, 70.0, 11.0, zero)
	_leg(_poly([Vector2(-200.0, 0.0), Vector2(-330.0, 0.0), Vector2(-330.0, Airport.TWY_V), Vector2(STAND2.x, Airport.TWY_V), Vector2(STAND2.x, STAND2.y)], 28.0, 3.0), 11.0, 1.0, zero)
	_hold(75.0)
	# push back, the nose swinging round to the east
	_leg(_poly([STAND2, Vector2(STAND2.x, Airport.TWY_V), Vector2(STAND2.x - 60.0, Airport.TWY_V)], 30.0, 2.0), 2.8, 1.2, zero, true)
	_hold(10.0)
	# taxi out and line up on 27
	var cu := HL - 60.0
	_leg(_poly([Vector2(STAND2.x - 60.0, Airport.TWY_V), Vector2(cu, Airport.TWY_V), Vector2(cu, 0.0), Vector2(cu - 34.0, 0.0)], 28.0, 3.0), 10.0, 3.0, zero)
	var p := pts[pts.size() - 1]
	_hold(14.0)
	# the take-off roll, rotate, climb away to the west
	var tko := PackedVector2Array([Vector2(p.x, p.z)])
	var lift := p.x - 960.0
	_line(tko, Vector2(lift, 0.0), 15.0)
	_leg(tko, 0.0, 82.0, zero, false, true)
	var climb := PackedVector2Array([Vector2(lift, 0.0)])
	_line(climb, Vector2(lift - 9000.0, 0.0), 40.0)
	_leg(climb, 82.0, 120.0, func(q: Vector2) -> float:
		var x := lift - q.x
		return 0.12 * x * smoothstep(0.0, 200.0, x))
	# out of sight, coming round
	_add(pts[pts.size() - 1], -30.0, false, true)
	# the clock: each point's time from the distances and speeds
	times.append(0.0)
	for i in range(1, pts.size()):
		var dt := 0.0
		if _spd[i] < 0.0: dt = -_spd[i]
		else:
			var a: float = _spd[i - 1] if _spd[i - 1] > 0.0 else _spd[i]
			dt = pts[i - 1].distance_to(pts[i]) / maxf(0.5 * (a + _spd[i]), 0.3)
		times.append(times[i - 1] + dt)
	period = times[times.size() - 1]

## Half a loop apart, nudged until the two never come near each other on the ground.
func _spacing() -> float:
	var best := period * 0.5
	var worst := 1e9
	for k in 21:
		var off := period * (0.4 + 0.01 * k)
		var near := 1e9
		var t := 0.0
		while t < period:
			var a := _at(t)
			var b := _at(fmod(t + off, period))
			if a[0].y < 60.0 and b[0].y < 60.0 and a[3] == 0 and b[3] == 0:
				near = minf(near, Vector2(a[0].x, a[0].z).distance_to(Vector2(b[0].x, b[0].z)))
			t += 1.0
		if near > 70.0: return off
		if -near < worst:
			worst = -near
			best = off
	return best

## [point (u, alt, v), heading (u, v), pushed back, hidden] at time t of the loop.
func _at(t: float) -> Array:
	var lo := 0
	var hi := times.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if times[mid] <= t: lo = mid
		else: hi = mid
	var f := clampf((t - times[lo]) / maxf(times[hi] - times[lo], 0.001), 0.0, 1.0)
	var p := pts[lo].lerp(pts[hi], f)
	# heading from the track around here (skipping held points)
	var a := maxi(lo - 1, 0)
	var b := mini(hi + 1, pts.size() - 1)
	while b < pts.size() - 1 and pts[b].distance_to(pts[a]) < 4.0: b += 1
	while a > 0 and pts[b].distance_to(pts[a]) < 4.0: a -= 1
	var d := pts[b] - pts[a]
	return [p, d, rev[hi], hid[hi]]

func _process(dt: float) -> void:
	_t += dt
	_place(dt)

func _place(_dt: float) -> void:
	if planes.is_empty() or period <= 0.0: return
	for pl in planes:
		var n: Node3D = pl.node
		var s := _at(fmod(_t + pl.off, period))
		var p: Vector3 = s[0]
		var d: Vector3 = s[1]
		n.visible = s[3] == 0
		if not n.visible: continue
		var w := Airport.w(p.x, p.z)
		var dw := Airport.U * d.x + Airport.N * d.z
		if s[2] == 1: dw = -dw
		var yaw := atan2(dw.x, dw.y)
		var hd := Vector2(d.x, d.z).length()
		var pitch := 0.0
		if p.y > 0.3:
			pitch = atan2(d.y * (-1.0 if s[2] == 1 else 1.0), maxf(hd, 0.1)) + deg_to_rad(3.0) * smoothstep(0.3, 5.0, p.y)
		n.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch), Vector3(w.x, Airport.y0 + p.y, w.y))
		n.get_node("gear").visible = p.y < 260.0
		var parked := p.y < 0.5 and Vector2(p.x, p.z).distance_to(STAND2) < 3.0
		Airliners.animate(n, _t + pl.phase, 0.0 if not parked else 99999.0, false)
		n.get_node("beacon").visible = n.get_node("beacon").visible and not parked

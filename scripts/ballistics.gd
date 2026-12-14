class_name Ballistics
## Real external ballistics for the rifle: a point-mass bullet flown in small steps under gravity
## and air drag. Drag is the standard G1 drag function scaled by the bullet's ballistic
## coefficient, with the air thinning with height and the speed of sound setting the Mach number;
## the drag acts on the bullet's speed through the air, so a crosswind pushes it sideways (wind
## drift) and a head- or tailwind changes its drop. So a bullet zeroed at 100 m falls about
## 4 cm below the line at 200 m, 22 cm at 300 m, 1 m at 500 m; you range, read the wind, and dial
## the scope or hold over.
## The cartridge is the 6.5×55 Swedish with a 140 grain soft point.

const V0 := 790.0           # muzzle velocity, m/s
const BC := 0.47            # G1 ballistic coefficient (lb/in²)
const MASS := 0.00907       # kg (140 grain)
const SIGHT_H := 0.045      # scope's axis over the bore, m
const ZERO := 100.0         # zeroed at, m
const G := 9.81
const SOUND := 340.0
const DT := 0.0005          # integration step, s

## The G1 drag coefficient against Mach number (the standard table, thinned).
const G1 := [[0.0, 0.2629], [0.5, 0.2032], [0.6, 0.2034], [0.7, 0.2165], [0.8, 0.2546], [0.85, 0.2901], [0.9, 0.3415],
	[0.95, 0.4084], [1.0, 0.4805], [1.05, 0.5328], [1.1, 0.5654], [1.2, 0.6053], [1.3, 0.6264], [1.4, 0.6362], [1.5, 0.6390],
	[1.6, 0.6385], [1.8, 0.6243], [2.0, 0.6039], [2.2, 0.5826], [2.4, 0.5625], [2.6, 0.5445], [3.0, 0.5165], [4.0, 0.4720]]

static var _zero_angle := NAN

static func cd(mach: float) -> float:
	if mach <= 0.0: return G1[0][1]
	for i in range(1, G1.size()):
		if mach <= G1[i][0]:
			var a: Array = G1[i - 1]
			var b: Array = G1[i]
			return lerpf(a[1], b[1], (mach - a[0]) / (b[0] - a[0]))
	return G1[-1][1]

## Drag deceleration (m/s²) at air-relative speed v and height y: the G1 standard projectile's
## (1 lb, 1 in, so area/mass = 1.117e-3 m²/kg) divided by the BC.
## (Air at the Army Standard Metro density BCs are quoted against; the 0.9 trims this G1 table to
## published drop and velocity tables for the bullet.)
static func drag(v: float, y: float) -> float:
	var rho := 1.2034 * exp(-maxf(y, 0.0) / 8500.0)
	return 0.5 * rho * v * v * cd(v / SOUND) * 1.117e-3 / BC * 0.9

## Advance one bullet state [pos, vel] by dt (in DT steps), in wind (m/s, a vector), gravity g.
static func step(pos: Vector3, vel: Vector3, wind: Vector3, dt: float, g := G, drag_k := 1.0) -> Array:
	var t := 0.0
	while t < dt - 1e-7:
		var h := minf(DT, dt - t)
		var rel := vel - wind
		var v := rel.length()
		var a := Vector3(0, -g, 0)
		if v > 0.01: a -= rel / v * drag(v, pos.y) * drag_k
		vel += a * h
		pos += vel * h
		t += h
	return [pos, vel]

## The bore's elevation above the line of sight that puts the bullet back on the line at ZERO
## metres (found once, by bisection, in still air).
static func zero_angle() -> float:
	if not is_nan(_zero_angle): return _zero_angle
	var lo := 0.0
	var hi := 0.01
	for k in 40:
		var mid := (lo + hi) * 0.5
		var y: float = flat_drop(ZERO, mid, Vector3.ZERO)[0]
		if y < 0.0: lo = mid
		else: hi = mid
	_zero_angle = (lo + hi) * 0.5
	return _zero_angle

## Fly a shot level along +X in still air (or the given wind) and report, at range r, the
## bullet's height relative to the line of sight, its sideways drift, the time of flight and the
## remaining speed: [y, drift, t, v].
static func flat_drop(r: float, angle: float, wind: Vector3) -> Array:
	var p := Vector3(0, -SIGHT_H, 0)
	var v := Vector3(cos(angle), sin(angle), 0) * V0
	var t := 0.0
	while p.x < r and t < 5.0:
		var s := step(p, v, wind, DT)
		p = s[0]; v = s[1]
		t += DT
	return [p.y, p.z, t, v.length()]

## A drop table for the README and the tests: range -> [drop below the line (m), mils to dial,
## drift in 5 m/s full-value crosswind (m), drift mils, time (s), speed (m/s), energy (J)].
static func table(ranges: Array) -> Dictionary:
	var out := {}
	var za := zero_angle()
	for r in ranges:
		var d := flat_drop(r, za, Vector3.ZERO)
		var w := flat_drop(r, za, Vector3(0, 0, 5.0))
		var drop := -float(d[0])
		out[r] = [drop, drop / r * 1000.0, float(w[1]), float(w[1]) / r * 1000.0, float(d[2]), float(d[3]), 0.5 * MASS * float(d[3]) * float(d[3])]
	return out

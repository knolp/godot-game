class_name NorwayLand
extends RefCounted
## Norway, west of the city: the E16 leaves the west end of W 45th St straight into it. From south to north:
##  - Vestlandet: green valleys, steep fjords with waterfalls, red farms, a stave church and the
##    village of Fjordbu at the head of Sørfjorden.
##  - Trollvegen: hairpins up a headwall onto the bare mountain plateau (Fjellet), with snow patches,
##    a lake, cairns and a lodge, then down a long valley to Nordfjorden.
##  - The north: sharp alpine peaks straight out of the sea, and Reinvik, a fishing village with
##    rorbuer on stilts and drying racks for stockfish.
##  - Sápmi: the snowy tundra (vidda) with frozen lakes, dwarf birch, reindeer and a Sámi camp. The
##    E8 crosses it into Finland.
## One heightfield (10 m grid) shaped by noise, then carved by fjords, valleys, lakes and roads.
## Buildings and small things are made with the archipelago's builders, so they share materials,
## lit windows and gardens.

var X0 := -3404.0
var X1 := -394.0         # the city's west edge
var Z0 := -2700.0
var Z1 := 1400.0
const CS := 10.0
var NXC := 301
var NZC := 410
const MRES := 2.0
var MNX := 1505
var MNZ := 2050
const M_ROAD := 1
const M_CLEAR := 2
const FIN_X := -1000.0       # Finland's western edge
const TILE := 500.0          # terrain chunks
const FTILE := 250.0         # forest chunks (smaller, so whole chunks drop out of view sooner)

var root: Node3D
var col: CityCollision
var A: Archipelago           # builders, materials and helpers shared with the islands
var water_mat: Material
var R := Rng.new(4711)

var H := PackedFloat32Array()
var mask := PackedByteArray()
var n_r := FastNoiseLite.new()   # ridged mountains
var n_d := FastNoiseLite.new()   # hills and detail
var n_c := FastNoiseLite.new()   # coastline wobble
var n_t := FastNoiseLite.new()   # tundra swells
var n_f := FastNoiseLite.new()   # forest density

var fjords := []
var valleys := []
var lakes := []
var roads := []
var road_cells := {}
var decks := []                  # [x0, z0, x1, z1, y] quays you can stand on
var places := []                 # [name, x, z, radius, area]
var pumps := []
var parked := []
var bridge := {}
var waterfalls := []
var fall_mat: ShaderMaterial
var lamp_lights := []
var fire_lights := []
var spawn := Vector3.ZERO
var sled_spawn := Transform3D.IDENTITY
var tiles := []                  # Node3D per 500 m tile, ready for streaming

## The grid and features are set up by _grid() and _features(); the south of Sweden extends this
## class and overrides those (and the places), sharing the terrain, road, mesh and building code.
func _init(parent: Node3D, collision: CityCollision, arch: Archipelago, root_name := "Norway") -> void:
	_grid()
	root = Node3D.new()
	root.name = root_name
	parent.add_child(root)
	col = collision
	A = arch
	H.resize((NXC + 1) * (NZC + 1))
	mask.resize(MNX * MNZ)
	n_r.seed = 101; n_r.frequency = 0.0021; n_r.fractal_type = FastNoiseLite.FRACTAL_RIDGED; n_r.fractal_octaves = 4
	n_r.fractal_gain = 0.5
	n_d.seed = 202; n_d.frequency = 0.0045; n_d.fractal_octaves = 3
	n_c.seed = 303; n_c.frequency = 0.004; n_c.fractal_octaves = 2
	n_t.seed = 404; n_t.frequency = 0.0028; n_t.fractal_octaves = 3
	n_f.seed = 505; n_f.frequency = 0.012; n_f.fractal_octaves = 2
	World.init()
	_features()

func _grid() -> void:
	pass

# ---------- queries ----------
func contains(x: float, z: float) -> bool:
	if x <= X0 or x >= City.XMIN or z <= Z0 or z >= Z1: return false
	if x > Fyrisstad.CUT.x and z > Fyrisstad.CUT.y: return false     # Fyrisstad's north-west corner is Småland's
	if x > FIN_X and z < City.ZMIN: return false
	return true

func terrain(x: float, z: float) -> float:
	var fx := clampf((x - X0) / CS, 0, NXC - 0.001)
	var fz := clampf((z - Z0) / CS, 0, NZC - 0.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var w := fz - j
	var n := j * (NXC + 1) + i
	return (H[n] * (1 - u) + H[n + 1] * u) * (1 - w) + (H[n + NXC + 1] * (1 - u) + H[n + NXC + 2] * u) * w

func _mi(x: float, z: float) -> int:
	var i := int((x - X0) / MRES)
	var j := int((z - Z0) / MRES)
	if i < 0 or j < 0 or i >= MNX or j >= MNZ: return -1
	return j * MNX + i

func mask_at(x: float, z: float) -> int:
	var m := _mi(x, z)
	return 0 if m < 0 else mask[m]

## Exact height of the road surface under (x, z), or NAN if no road is near.
func road_y(x: float, z: float) -> float:
	var key := int(floor(x / 20.0)) * 100000 + int(floor(z / 20.0))
	if not road_cells.has(key): return NAN
	var p := Vector2(x, z)
	var best := INF
	var by := NAN
	for e in road_cells[key]:
		var r: Dictionary = roads[e[0]]
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var k: int = e[1]
		var a := pts[k]
		var b := pts[mini(k + 1, pts.size() - 1)]
		var ab := b - a
		var t := 0.0 if ab.length_squared() < 0.01 else clampf((p - a).dot(ab) / ab.length_squared(), 0, 1)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			by = lerpf(rh[k], rh[mini(k + 1, rh.size() - 1)], t)
	return by if best < 9.0 else NAN

func lake_at(x: float, z: float) -> Dictionary:
	for l in lakes:
		if _lake_q(l, x, z) < 1.0: return l
	return {}

func _lake_q(l: Dictionary, x: float, z: float) -> float:
	var a: float = (x - l.c.x) / l.rx
	var b: float = (z - l.c.y) / l.rz
	return sqrt(a * a + b * b) / _lake_r(l, atan2(b, a))

## The shore's wobble at angle a (1 = the plain ellipse). A lake may bring its own shape.
func _lake_r(l: Dictionary, a: float) -> float:
	return 1.0 + l.get("k3", 0.08) * sin(3 * a + l.get("p3", l.ph)) + l.get("k5", 0.05) * sin(5 * a + l.get("p5", 1.3 * l.ph))

## Ground height: terrain, road surfaces, frozen lakes, quays.
func ground(x: float, z: float) -> float:
	var h := terrain(x, z)
	var m := mask_at(x, z)
	if m & M_ROAD:
		var ry := road_y(x, z)
		if not is_nan(ry): h = ry + 0.12
	for l in lakes:
		if l.frozen and _lake_q(l, x, z) < 1.02: h = maxf(h, l.level)
	for dk in decks:
		if x >= dk[0] and x <= dk[2] and z >= dk[1] and z <= dk[3]: h = maxf(h, dk[4])
	return h

## The height of a deck you can stand on at (x, z) (quays, Prekestolen, Trollstunga), or -99.
func deck_y(x: float, z: float) -> float:
	var y := -99.0
	for dk in decks:
		if x >= dk[0] and x <= dk[2] and z >= dk[1] and z <= dk[3]: y = maxf(y, dk[4])
	return y

## How wintry it is here, 0..1 (shared: the vidda, and Finland's snow over the border).
func winter_at(x: float, z: float) -> float:
	return World.winter(x, z)

func grip(x: float, z: float) -> float:
	var winter := winter_at(x, z) > 0.5
	for l in lakes:
		if l.frozen and _lake_q(l, x, z) < 1.0: return 0.22
	var m := mask_at(x, z)
	if m & M_ROAD: return 0.62 if winter else 0.9
	return 0.42 if winter else 0.6

## Deck height of a bridge at (x, z), or -99 (there is none now: the land reaches the city).
func bridge_y(x: float, z: float, m := 0.0) -> float:
	if bridge.is_empty(): return -99.0
	if absf(z - bridge.z) > bridge.hw - m: return -99.0
	if x > City.XMIN + 2.0 or x < bridge.xl - 2.0: return -99.0
	var t := clampf((City.XMIN - x) / (City.XMIN - bridge.xl), 0, 1)
	return lerpf(bridge.ya, bridge.yb, t) + bridge.hump * sin(PI * t)

func place_name(x: float, z: float) -> Array:
	var best := []
	var bd := INF
	for p in places:
		var d := Vector2(x - p[1], z - p[2]).length()
		if d < p[3] and d < bd:
			bd = d
			best = [p[0], p[4]]
	if not best.is_empty(): return best
	if z < -1550: return ["Sápmi", "Vidda"]
	if x > -1250.0 and z > 450.0: return ["Dalsland", "Sverige"]
	if z < -760: return ["Nord-Norge", "Norge"]
	return ["Vestlandet", "Norge"]

func pump_near(x: float, z: float, r := 4.5) -> bool:
	for p in pumps:
		if Vector2(x, z).distance_to(p) < r: return true
	return false

# ---------- the shape of the land ----------
func _features() -> void:
	# fjords: from the open sea in the west, deep and steep-sided
	fjords.append(_poly("Sørfjorden", [Vector2(-3500, 260), Vector2(-3000, 200), Vector2(-2600, 330), Vector2(-2200, 250), Vector2(-1850, 370), Vector2(-1580, 340)], 95.0, 1.9))
	fjords.append(_poly("Aurlandsfjorden", [Vector2(-2230, 250), Vector2(-2170, 420), Vector2(-2240, 570), Vector2(-2190, 720)], 70.0, 2.1))
	fjords.append(_poly("Nordfjorden", [Vector2(-3500, -1190), Vector2(-3000, -1120), Vector2(-2600, -1210), Vector2(-2250, -1150), Vector2(-1900, -1100), Vector2(-1680, -1125)], 110.0, 3.3))
	# valleys: floor height along the line, floor half-width, and how fast the sides rise
	valleys.append(_valley([Vector3(-1500, 2, 345), Vector3(-1400, 4, 330), Vector3(-1300, 6, 315), Vector3(-1150, 14, 285), Vector3(-1020, 19, 220), Vector3(-900, 15, 170), Vector3(-760, 8, 138), Vector3(-600, 3, 128), Vector3(-394, 0.1, 124)], 60.0, 0.9))
	valleys.append(_valley([Vector3(-1470, 3, 340), Vector3(-1490, 12, 200), Vector3(-1500, 22, 60), Vector3(-1505, 30, -10), Vector3(-1505, 92, -175), Vector3(-1505, 94, -260)], 75.0, 1.2))
	valleys.append(_valley([Vector3(-1505, 94, -260), Vector3(-1540, 95, -450), Vector3(-1510, 93, -640), Vector3(-1470, 90, -740)], 140.0, 0.55))
	valleys.append(_valley([Vector3(-1470, 90, -740), Vector3(-1350, 72, -850), Vector3(-1210, 52, -975), Vector3(-1250, 32, -1075), Vector3(-1440, 12, -1135), Vector3(-1700, 2, -1135)], 52.0, 1.0))
	valleys.append(_valley([Vector3(-1680, 3, -1190), Vector3(-1900, 4, -1195), Vector3(-2100, 3, -1255), Vector3(-2400, 4, -1275)], 38.0, 1.5))
	valleys.append(_valley([Vector3(-1700, 3, -1140), Vector3(-1580, 10, -1270), Vector3(-1470, 20, -1410), Vector3(-1350, 22, -1550)], 70.0, 0.8))
	valleys.append(_valley([Vector3(-1460, 3, 400), Vector3(-1600, 5, 445), Vector3(-1760, 6, 458), Vector3(-1950, 7, 485)], 34.0, 1.3))
	# lakes: level is filled in from the land around them
	_lake("Vestdalsvatnet", Vector2(-1080, 290), 62, 24, false)
	_lake("Fjellvatnet", Vector2(-1665, -440), 85, 48, false)
	_lake("Čáhppesjávri", Vector2(-1460, -1960), 150, 75, true)
	_lake("Gávpejávri", Vector2(-1950, -2250), 120, 70, true)
	_lake("Ruoššajávri", Vector2(-2020, -1780), 95, 60, true)
	_lake("Áhkkájávri", Vector2(-1150, -2210), 110, 55, true)
	# Dalsland's long forest lakes, west of the city
	_lake("Stora Le", Vector2(-900, 1000), 175, 48, false)
	_lake("Lelången", Vector2(-1080, 770), 120, 38, false)
	# the old copper mine's open pit in Dalsland
	craters.append([Vector2(-950, 560), 46.0, 24.0])

func _poly(name: String, pts: Array, w: float, steep: float) -> Dictionary:
	var pv := PackedVector2Array(pts)
	var r := Rect2(pv[0], Vector2.ZERO)
	for p in pv: r = r.expand(p)
	return {"name": name, "pts": pv, "w": w, "steep": steep, "box": r.grow(0.55 * w + 160.0)}

func _valley(pts: Array, w: float, k: float) -> Dictionary:
	var pv := PackedVector2Array()
	var fl := PackedFloat32Array()
	for p in pts:
		pv.append(Vector2(p.x, p.z)); fl.append(p.y)
	var r := Rect2(pv[0], Vector2.ZERO)
	for p in pv: r = r.expand(p)
	return {"pts": pv, "floor": fl, "w": w, "k": k, "box": r.grow(w + 320.0)}

func _lake(name: String, c: Vector2, rx: float, rz: float, frozen: bool) -> void:
	lakes.append({"name": name, "c": c, "rx": rx, "rz": rz, "frozen": frozen, "level": 0.0, "ph": R.next() * TAU})

## Distance to a polyline and the fractional index of the nearest point.
static func _poly_q(p: Vector2, pts: PackedVector2Array) -> Vector2:
	var best := INF
	var bt := 0.0
	for k in pts.size() - 1:
		var a := pts[k]
		var ab := pts[k + 1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0, 1)
		var d := p.distance_squared_to(a + ab * t)
		if d < best:
			best = d; bt = k + t
	return Vector2(sqrt(best), bt)

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0, 1)
	return lerpf(b, a, h) - k * h * (1 - h)

## How far inland (x, z) is from the nearest sea coast (negative out at sea): the shared mainland.
func _inland(x: float, z: float) -> float:
	return World.land(x, z)

## The shared land (mountains, fells, lowland, coast), then this region's fjords and valleys cut into it.
var craters: Array = []      # [centre, radius, depth]: open pits

func _natural(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := World.nordland_join(x,z,World.height(x,z))
	for cr in craters:
		var d: float = p.distance_to(cr[0])
		if d < cr[1] * 1.6:
			# terraced sides down to a flat floor, a spoil rim round the top
			var t: float = clampf(d / cr[1], 0.0, 1.0)
			var floor_h: float = World.height(cr[0].x, cr[0].y) - cr[2]
			var steps := floorf(t * 5.0) / 5.0 + smoothstep(0.75, 1.0, fposmod(t * 5.0, 1.0)) / 5.0
			var pit := lerpf(floor_h, h, steps)
			h = minf(h, pit) if d < cr[1] else h + 4.0 * (1.0 - smoothstep(cr[1], cr[1] * 1.6, d)) * smoothstep(cr[1] * 0.95, cr[1] * 1.1, d)
	for f in fjords:
		if not f.box.has_point(p): continue
		var q := _poly_q(p, f.pts)
		var head: float = (f.pts.size() - 1) - q.y
		var wf: float = f.w * clampf(0.55 + head * 0.25, 0.55, 1.0)
		h = _smin(h, -28.0 + maxf(0.0, q.x - 0.55 * wf) * f.steep, 6.0)
	for v in valleys:
		if not v.box.has_point(p): continue
		var q := _poly_q(p, v.pts)
		var k := mini(int(q.y), v.floor.size() - 2)
		var fl := lerpf(v.floor[k], v.floor[k + 1], q.y - k)
		var wall: float = fl + v.k * pow(maxf(0.0, q.x - v.w), 1.25) + 2.0 * smoothstep(0.0, v.w, q.x)
		h = _smin(h, wall, 10.0)
	# Fyrisstad's levelled ground reaches over the border, so both regions meet at the same height
	if Fyrisstad.shared: h = Fyrisstad.shared.ground(x, z, h)
	# the smooth minimum can dip below both; by the city it settles back to street level
	var dc := World.city_d(x, z)
	if dc < 200.0:
		h = lerpf(City.CURB - 0.06, h, smoothstep(0.0, 160.0, dc))
		if dc < 40.0: h = maxf(h, lerpf(City.CURB - 0.06, h, dc / 40.0))
	return h

func _base() -> void:
	for j in NZC + 1:
		for i in NXC + 1:
			H[j * (NXC + 1) + i] = _natural(X0 + i * CS, Z0 + j * CS)
	# lakes: level from the land around, then a bowl
	for l in lakes:
		var lo := INF
		for k in 16:
			var a := TAU * k / 16
			var q: Vector2 = l.c + Vector2(cos(a) * l.rx * 1.15, sin(a) * l.rz * 1.15)
			lo = minf(lo, terrain(q.x, q.y))
		l.level = lo - (0.6 if l.frozen else 1.2)
		if l.has("fixed"): l.level = l.fixed
		if l.level > 120.0: push_warning("lake %s sits high (%.0f m)" % [l.name, l.level])
		for j in NZC + 1:
			var z := Z0 + j * CS
			if absf(z - l.c.y) > l.rz * 1.6: continue
			for i in NXC + 1:
				var x := X0 + i * CS
				if absf(x - l.c.x) > l.rx * 1.6: continue
				var q := _lake_q(l, x, z)
				if q < 1.5:
					var n := j * (NXC + 1) + i
					var bed: float = l.level - 2.5 * (1.0 - smoothstep(0.6, 1.0, q)) - 0.6
					var e0: float = l.get("edge0", 0.92)
					var e1: float = l.get("edge1", 1.45)
					H[n] = lerpf(bed, H[n], smoothstep(e0, e1, q)) if q > e0 else minf(H[n], bed)

# ---------- roads ----------
func _road(name: String, ctrl: Array, w: float, kind: String) -> void:
	roads.append({"name": name, "ctrl": ctrl, "w": w, "kind": kind})

func _layout_roads() -> void:
	var bz := City.st_z(City.BRIDGE_WST)
	var r1 := [Vector3(City.XMIN - 0.5, City.CURB - 0.12, bz), Vector3(City.XMIN - 40.0, NAN, bz), Vector3(-560, NAN, bz + 2.0), Vector3(-700, NAN, 132), Vector3(-830, NAN, 142), Vector3(-900, NAN, 160), Vector3(-1020, NAN, 205),
		Vector3(-1150, NAN, 255), Vector3(-1300, NAN, 300), Vector3(-1400, NAN, 322), Vector3(-1460, NAN, 335)]
	_road("E16", r1, 3.6, "main")
	# Trollvegen: up the valley, four hairpins up the headwall, over Fjellet and down to Nordfjorden
	var r2 := [Vector3(-1460, NAN, 335), Vector3(-1478, NAN, 260), Vector3(-1490, NAN, 160), Vector3(-1500, NAN, 60)]
	# the hairpins: legs across the headwall, climbing evenly from 30 m to the plateau at 93 m
	var hp := [Vector2(-1505, 5)]
	var zk := -15.0
	var east := true
	for k in 4:
		var xe := -1442.0 if east else -1568.0
		var out := 13.0 if east else -13.0
		hp.append(Vector2(xe, zk))
		hp.append(Vector2(xe + out, zk - 18.0))
		hp.append(Vector2(xe, zk - 36.0))
		zk -= 38.0
		east = not east
	hp.append(Vector2(-1505, -190))
	var total := 0.0
	for k in range(1, hp.size()): total += hp[k].distance_to(hp[k - 1])
	var acc := 0.0
	for k in hp.size():
		if k > 0: acc += hp[k].distance_to(hp[k - 1])
		r2.append(Vector3(hp[k].x, 30.0 + 63.0 * acc / total, hp[k].y))
	r2.append_array([Vector3(-1510, NAN, -260), Vector3(-1530, NAN, -360), Vector3(-1540, NAN, -470), Vector3(-1525, NAN, -580),
		Vector3(-1495, NAN, -680), Vector3(-1450, NAN, -760), Vector3(-1350, NAN, -850), Vector3(-1225, NAN, -965), Vector3(-1235, NAN, -1060),
		Vector3(-1330, NAN, -1115), Vector3(-1470, NAN, -1140), Vector3(-1600, NAN, -1145), Vector3(-1690, NAN, -1150)])
	_road("Trollvegen", r2, 3.3, "pass")
	_road("Kystvegen", [Vector3(-1690, NAN, -1150), Vector3(-1760, NAN, -1195), Vector3(-1900, NAN, -1200), Vector3(-2050, NAN, -1240), Vector3(-2200, NAN, -1268), Vector3(-2330, NAN, -1272)], 3.2, "main")
	var fh := City.north.terrain(FIN_X + 2.0, -1730.0) if City.north else 10.0
	_road("E8", [Vector3(-1690, NAN, -1150), Vector3(-1610, NAN, -1250), Vector3(-1520, NAN, -1380), Vector3(-1400, NAN, -1520), Vector3(-1280, NAN, -1640),
		Vector3(-1140, NAN, -1712), Vector3(-1040, NAN, -1728), Vector3(FIN_X + 1.0, fh, -1730)], 3.6, "tundra")
	_road("Siidageaidnu", [Vector3(-1400, NAN, -1520), Vector3(-1450, NAN, -1600), Vector3(-1560, NAN, -1720), Vector3(-1680, NAN, -1840), Vector3(-1760, NAN, -1960)], 2.6, "track")
	_road("E6", [Vector3(-1900,NAN,-1200),Vector3(-1930,NAN,-1290),Vector3(-2090,NAN,-1500),
		Vector3(-2210,NAN,-1740),Vector3(-2180,NAN,-2000),Vector3(-2230,NAN,-2200),
		Vector3(-2160,NAN,-2430),Vector3(-2180,2.6,-2620),Vector3(-2180,2.6,-2700)],4.5,"main")
	_road("Fjordvegen", [Vector3(-1460, NAN, 335), Vector3(-1470, NAN, 395), Vector3(-1600, NAN, 440), Vector3(-1760, NAN, 455), Vector3(-1900, NAN, 478), Vector3(-1945, NAN, 486)], 3.0, "main")

func _spline3(ctrl: Array, step := 3.0) -> Array:
	var out := PackedVector2Array()
	var seg := PackedFloat32Array()
	for k in ctrl.size() - 1:
		var p0: Vector3 = ctrl[maxi(k - 1, 0)]
		var p1: Vector3 = ctrl[k]
		var p2: Vector3 = ctrl[k + 1]
		var p3: Vector3 = ctrl[mini(k + 2, ctrl.size() - 1)]
		var a0 := Vector2(p0.x, p0.z); var a1 := Vector2(p1.x, p1.z); var a2 := Vector2(p2.x, p2.z); var a3 := Vector2(p3.x, p3.z)
		var n := maxi(1, ceili(a1.distance_to(a2) / step))
		for s in n:
			var t := float(s) / n
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * a1) + (-a0 + a2) * t + (2.0 * a0 - 5.0 * a1 + 4.0 * a2 - a3) * t2 + (-a0 + 3.0 * a1 - 3.0 * a2 + a3) * t3))
			seg.append(k + t)
	var last: Vector3 = ctrl[ctrl.size() - 1]
	out.append(Vector2(last.x, last.z))
	seg.append(ctrl.size() - 1)
	return [out, seg]

func _carve_roads() -> void:
	for r in roads:
		var sp := _spline3(r.ctrl)
		var pts: PackedVector2Array = sp[0]
		var seg: PackedFloat32Array = sp[1]
		var ctrl: Array = r.ctrl
		var h := PackedFloat32Array()
		var pinned := PackedByteArray()
		for k in pts.size():
			var s := seg[k]
			var ci := mini(int(s), ctrl.size() - 2)
			var ya: float = ctrl[ci].y
			var yb: float = ctrl[ci + 1].y
			if not is_nan(ya) and not is_nan(yb):
				h.append(lerpf(ya, yb, s - ci)); pinned.append(1)
			else:
				var nat := _road_ground(pts[k].x, pts[k].y)
				if not is_nan(ya) and s - ci < 0.5: nat = lerpf(ya, nat, smoothstep(0.0, 0.5, s - ci))
				if not is_nan(yb) and s - ci > 0.5: nat = lerpf(nat, yb, smoothstep(0.5, 1.0, s - ci))
				var dcx := maxf(maxf(City.XMIN - pts[k].x, pts[k].x - City.XMAX), 0.0)
				var dcz := maxf(maxf(City.ZMIN - pts[k].y, pts[k].y - City.ZMAX), 0.0)
				var near_city := Vector2(dcx, dcz).length() < 80.0
				h.append(maxf(nat, -0.1 if near_city else 1.4)); pinned.append(0)
		# ends given a height (where a road meets the city or another region's road) stay exactly there
		if not is_nan(ctrl[0].y): pinned[0] = 1
		if not is_nan(ctrl[ctrl.size() - 1].y): pinned[pts.size() - 1] = 1
		# smooth the free parts so the road climbs gently; keep pinned hairpins and ends as given
		for pass_i in 4:
			var hs := h.duplicate()
			for a in pts.size():
				if pinned[a] == 1 or a == 0 or a == pts.size() - 1: continue
				var s := 0.0
				var cnt := 0
				for b in range(maxi(0, a - 7), mini(pts.size(), a + 8)):
					s += hs[b]; cnt += 1
				h[a] = s / cnt
		# no steeper than real roads: cut and fill to a maximum grade, both directions
		var g: float = 0.115 if r.kind == "pass" else (0.09 if r.kind == "main" else 0.1)
		for pass_i in 3:
			for a in range(1, pts.size()):
				if pinned[a] == 1: continue
				var d := pts[a].distance_to(pts[a - 1])
				h[a] = clampf(h[a], h[a - 1] - g * d, h[a - 1] + g * d)
			for a in range(pts.size() - 2, -1, -1):
				if pinned[a] == 1 or a == 0: continue
				var d := pts[a].distance_to(pts[a + 1])
				h[a] = clampf(h[a], h[a + 1] - g * d, h[a + 1] + g * d)
		r["pts"] = pts
		r["h"] = h
	# side roads ease into the road they leave from
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		var rp: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var bh := NAN
		var bd := 100.0
		for oi in roads.size():
			if oi == ri: continue
			var op: PackedVector2Array = roads[oi].pts
			for k in op.size():
				var d := op[k].distance_squared_to(rp[0])
				if d < bd:
					bd = d; bh = roads[oi].h[k]
		if not is_nan(bh) and ri > 0:
			for k in mini(16, rp.size()):
				rh[k] = lerpf(bh, rh[k], smoothstep(0, 16, k))
		r.h = rh
	# carve the grid: vertices near a road take its height, then blend out
	var bestd := PackedFloat32Array()
	bestd.resize(H.size())
	bestd.fill(1e9)
	var besth := PackedFloat32Array()
	besth.resize(H.size())
	for r in roads:
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		for k in pts.size():
			var p := pts[k]
			var ci := int((p.x - X0) / CS)
			var cj := int((p.y - Z0) / CS)
			for j in range(maxi(0, cj - 3), mini(NZC, cj + 3) + 1):
				for i in range(maxi(0, ci - 3), mini(NXC, ci + 3) + 1):
					var d := Vector2(X0 + i * CS - p.x, Z0 + j * CS - p.y).length()
					var n := j * (NXC + 1) + i
					if d < bestd[n]:
						bestd[n] = d; besth[n] = rh[k]
	for n in H.size():
		# every grid point within a cell's diagonal of the road edge sits just under the road, so
		# no triangle of the coarse grid can poke up through the asphalt
		if bestd[n] < 24.0 and not _keep_ground(X0 + (n % (NXC + 1)) * CS, Z0 + (n / (NXC + 1)) * CS):
			H[n] = lerpf(besth[n] - 0.3, H[n], smoothstep(9.5, 24.0, bestd[n]))
	_index_roads()

func _index_roads() -> void:
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		var pts: PackedVector2Array = r.pts
		var w: float = r.w
		for k in pts.size():
			var p := pts[k]
			_stamp(p.x, p.y, w + 0.6, M_ROAD)
			_stamp(p.x, p.y, w + 7.0, M_CLEAR)
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var key: int = (int(floor(p.x / 20.0)) + dx) * 100000 + int(floor(p.y / 20.0)) + dz
					if not road_cells.has(key): road_cells[key] = []
					road_cells[key].append([ri, k])

func _lake_area() -> String: return "Norge"

## The paint down the middle of the country roads (Norway's is yellow).
func centre_paint() -> Color: return City.col(0xe0b020)
var moose := true                # moose warning signs (none in Denmark)
var power_lines := true          # poles and wires along the country roads (Denmark's are buried)

## The ground a road is laid along (a region can lift it over a river: a bridge).
func _road_ground(x: float, z: float) -> float:
	return terrain(x, z)

## Grid points the roads must leave alone (a river channel under a bridge).
func _keep_ground(_x: float, _z: float) -> bool:
	return false

func _stamp(x: float, z: float, r: float, bit: int) -> void:
	var i0 := int((x - r - X0) / MRES)
	var i1 := int((x + r - X0) / MRES)
	var j0 := int((z - r - Z0) / MRES)
	var j1 := int((z + r - Z0) / MRES)
	for j in range(maxi(0, j0), mini(MNZ - 1, j1) + 1):
		for i in range(maxi(0, i0), mini(MNX - 1, i1) + 1):
			var px := X0 + (i + 0.5) * MRES
			var pz := Z0 + (j + 0.5) * MRES
			if (px - x) * (px - x) + (pz - z) * (pz - z) <= r * r:
				mask[j * MNX + i] |= bit

func _clear_rect(x0: float, z0: float, x1: float, z1: float) -> void:
	for j in range(maxi(0, int((z0 - Z0) / MRES)), mini(MNZ - 1, int((z1 - Z0) / MRES)) + 1):
		for i in range(maxi(0, int((x0 - X0) / MRES)), mini(MNX - 1, int((x1 - X0) / MRES)) + 1):
			mask[j * MNX + i] |= M_CLEAR

## Flatten a pad for a building (the terrain grid is coarse, so this is a gentle levelling).
func _level(c: Vector2, r: float, y: float) -> void:
	for j in range(maxi(0, int((c.y - r * 1.8 - Z0) / CS)), mini(NZC, int((c.y + r * 1.8 - Z0) / CS) + 1) + 1):
		for i in range(maxi(0, int((c.x - r * 1.8 - X0) / CS)), mini(NXC, int((c.x + r * 1.8 - X0) / CS) + 1) + 1):
			var d := Vector2(X0 + i * CS, Z0 + j * CS).distance_to(c)
			var n := j * (NXC + 1) + i
			H[n] = lerpf(y, H[n], smoothstep(r, r * 1.8, d))

# ---------- build ----------
func build() -> void:
	var t0 := Time.get_ticks_msec()
	_base()
	_layout_roads()
	_carve_roads()
	_rail()
	_settlement_pads()
	var kinds := {}
	for sp in spots: kinds[sp[0]] = kinds.get(sp[0], 0) + 1
	print("  %s plots: %s" % [root.name, kinds])
	var t1 := Time.get_ticks_msec()
	_terrain_mesh()
	_lake_meshes()
	var t2 := Time.get_ticks_msec()
	_road_meshes()
	_welcome()
	_places()
	var t3 := Time.get_ticks_msec()
	_forests()
	_details()
	print("  %s: land %d ms, mesh %d ms, roads+places %d ms, forest %d ms" % [root.name, t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t3])

## Cut the railway's bed into this land, pin it to the roads at level crossings, keep it clear.
func _rail() -> void:
	if City.rail == null: return
	City.rail.fix_crossings(self)
	H = City.rail.carve(H, X0, Z0, CS, NXC, NZC)
	City.rail.clear(Callable(self, "_stamp"), M_CLEAR, X0, Z0, X0 + NXC * CS, Z0 + NZC * CS)
	# keep the landmarks' sites free of trees and houses
	for site in Landmarks.SITES:
		var lc: Vector2 = site[1]
		if contains(lc.x, lc.y): _stamp(lc.x, lc.y, site[2], M_CLEAR)
	for st in City.rail.stations:
		var c: Vector2 = st.a + st.u * st.len * 0.5
		if contains(c.x, c.y): places.append([Railway.PLACE_NAMES.get(st.name, st.name), c.x, c.y, 110.0, "Jernbanestasjon" if st.area == "Norge" else ("Station" if st.area == "Danmark" else "Järnvägsstation")])

## Small things added last, from their own random numbers (a region overrides this and calls
## _furnish too).
func _details() -> void:
	var B := GeoBuilder.new()
	var G := GeoBuilder.new()
	_furnish(B, G)
	Props.commit(B, root, G)
	_direction_signs()
	print("  %s: %d clumps of wild flowers on the verges" % [root.name, Meadow.verges(self)])

## Blue direction signs near both ends of the country roads: the place at the other end and how
## far it is, as you set off down the road.
func _direction_signs() -> void:
	var n := 0
	for r in roads:
		if r.kind in ["street", "track", "walk", "cycle"]: continue
		var pts: PackedVector2Array = r.pts
		var L := 0.0
		for k in range(1, pts.size()): L += pts[k].distance_to(pts[k - 1])
		if L < 400.0: continue
		for end in [0, 1]:
			var far_pt: Vector2 = pts[pts.size() - 1] if end == 0 else pts[0]
			var best := ""
			var bd := 600.0
			for pl in places:
				var d := Vector2(pl[1], pl[2]).distance_to(far_pt)
				if d < bd and not str(pl[0]).begins_with("Fyrisstad ") and str(pl[0]).length() < 16:
					bd = d; best = pl[0]
			if best == "": continue
			# 25 m in from this end, on the right-hand side for traffic heading away
			var acc := 0.0
			var k := 0
			var idxs := range(pts.size()) if end == 0 else range(pts.size() - 1, -1, -1)
			var prev: Vector2 = pts[idxs[0]]
			for i in idxs:
				acc += pts[i].distance_to(prev); prev = pts[i]; k = i
				if acc > 25.0: break
			var nxt: int = clampi(k + (1 if end == 0 else -1), 0, pts.size() - 1)
			var dir := (pts[nxt] - pts[k]).normalized()
			if dir.length() < 0.5: continue
			var q: Vector2 = pts[k] + Vector2(-dir.y, dir.x) * (r.w + 2.0)
			if mask_at(q.x, q.y) & M_ROAD or col.hits(q.x, q.y, terrain(q.x, q.y) + 1.0, 0.5): continue
			var km := ("%.1f" % maxf(0.1, (L - 25.0) / 1000.0)).replace(".", ",")
			_sign(q, "%s %s" % [best, km], Color("1d4f9c"), atan2(dir.x, dir.y))
			n += 1
	print("  %s: %d direction signs" % [root.name, n])

## Bins, benches, bike racks, electricity cabinets and bollards along the streets of the villages
## and towns (snow heaps and snowmen where it is winter).
func _furnish(B: GeoBuilder, G: GeoBuilder = null) -> void:
	var town_ref = get("town")
	var blocked := func(q: Vector2) -> bool:
		if not contains(q.x, q.y) or mask_at(q.x, q.y) & M_ROAD: return true
		if not lake_at(q.x, q.y).is_empty(): return true
		if town_ref and (town_ref.built_at(q.x, q.y) or town_ref.keep_ground(q.x, q.y)): return true
		var gy := terrain(q.x, q.y)
		if gy < 1.0 or absf(terrain(q.x + 1.0, q.y) - gy) > 0.6: return true
		return col.hits(q.x, q.y, gy + 0.6, 0.5)
	var take := func(r): return r.kind == "street"
	# cars parked along the kerbs first (so the bins keep clear of them)
	var spots := Props.kerb_parking(roads, take, blocked)
	parked.append_array(spots)
	var blocked0 := blocked
	blocked = func(q: Vector2) -> bool:
		for c in spots:
			if Vector2(c[0], c[1]).distance_to(q) < 3.2: return true
		return blocked0.call(q)
	var n := Props.street_furniture(B, col, roads, take, Callable(self, "terrain"), blocked, false, G)
	print("  %s: %d bits of street furniture, %d lamps so far" % [root.name, n, Props.lamps_made])

## How thickly the woods grow here, 0..1, as the planter sees it (no random draws). The terrain
## shader paints the canopy from it where the trees themselves are too far off to draw, and the
## shaded forest floor up close. Goes into the terrain vertex colour's alpha, as 1 - cover.
func forest_cover(x: float, z: float, h: float, sl: float) -> float:
	if h < 2.4 or sl > 0.85: return 0.0
	if mask_at(x, z) & (M_CLEAR | M_ROAD): return 0.0
	if not lake_at(x, z).is_empty(): return 0.0
	var tl := _snowline(z) - 55.0
	if h > tl + 10.0: return 0.0
	var d := smoothstep(-0.45, 0.25, n_f.get_noise_2d(x, z)) * (1.0 - smoothstep(tl - 40.0, tl, h) * 0.6)
	if winter_at(x, z) > 0.5: d *= 0.35
	return clampf(d * 1.1, 0.0, 1.0)

func _welcome() -> void:
	_sign(Vector2(City.XMIN - 30.0, City.st_z(City.BRIDGE_WST) + 7.0), "VELKOMMEN TIL NORGE", Color("1d4f9c"), PI / 2)

# ---------- terrain mesh ----------
func _snowline(z: float) -> float:
	return World.snowline(z)

func _terrain_color(x: float, z: float, h: float, sl: float) -> Color:
	var c := World.color(x, z, h, sl)
	var m := mask_at(x, z)
	if m & M_CLEAR and not (m & M_ROAD) and winter_at(x, z) < 0.5 and h > 1.6 and sl < 0.5: c = c.lerp(City.col(0x6a9a3e), 0.25)
	return c

## The land in 500 m tiles, each at two levels of detail: every grid point up close, every 2nd point
## (with a skirt hanging down to hide the seams) beyond the near range. The far mountains cost a
## quarter of the triangles; any coarser and their ridges turn into faceted spikes.
const NEAR_RANGE := 950.0

func _terrain_mesh() -> void:
	var mat := Flora.terrain_mat()
	var tc := int(TILE / CS)
	for tj in range(0, NZC, tc):
		for ti in range(0, NXC, tc):
			var i1 := mini(NXC, ti + tc)
			var j1 := mini(NZC, tj + tc)
			var near := _tile_mesh(ti, tj, i1, j1, 1)
			if near == null: continue
			var tile := Node3D.new()
			tile.name = "tile_%d_%d" % [ti / tc, tj / tc]
			root.add_child(tile)
			tiles.append(tile)
			var mi := MeshInstance3D.new()
			mi.mesh = near
			mi.material_override = mat
			tile.add_child(mi)
			var far := _tile_mesh(ti, tj, i1, j1, 2)
			if far != null:
				City.vis(mi, NEAR_RANGE)
				var fm := MeshInstance3D.new()
				fm.mesh = far
				fm.material_override = mat
				fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				tile.add_child(fm)
				City.vis_begin(fm, NEAR_RANGE)

func _tile_mesh(ti: int, tj: int, i1: int, j1: int, step: int) -> ArrayMesh:
	var s := NXC + 1
	var xs := []
	var zs := []
	var i := ti
	while i < i1:
		xs.append(i); i += step
	xs.append(i1)
	var j := tj
	while j < j1:
		zs.append(j); j += step
	zs.append(j1)
	var w := xs.size()
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var any := false
	for jj in zs:
		for ii in xs:
			var n: int = jj * s + ii
			var x: float = X0 + ii * CS
			var z: float = Z0 + jj * CS
			var h := H[n]
			var hx := H[jj * s + mini(NXC, ii + 1)] - H[jj * s + maxi(0, ii - 1)]
			var hz := H[mini(NZC, jj + 1) * s + ii] - H[maxi(0, jj - 1) * s + ii]
			var sl := maxf(absf(hx), absf(hz)) / (2 * CS)
			pos.append(Vector3(x, h, z))
			nrm.append(Vector3(-hx, 2 * CS, -hz).normalized())
			var tc := _terrain_color(x, z, h, sl)
			tc.a = 1.0 - forest_cover(x, z, h, sl)     # (alpha 1: open ground, the default elsewhere)
			cols.append(tc)
			if (contains(x, z) or contains(x - CS, z) or contains(x, z + CS)) and h > -6.0: any = true
	if not any: return null
	for r in zs.size() - 1:
		for c in w - 1:
			var a := r * w + c
			var b := a + 1
			var cc := a + w
			var d := cc + 1
			var x: float = X0 + (xs[c] + xs[c + 1]) * 0.5 * CS
			var z: float = Z0 + (zs[r] + zs[r + 1]) * 0.5 * CS
			if not contains(x, z): continue
			if pos[a].y < -8 and pos[b].y < -8 and pos[cc].y < -8 and pos[d].y < -8: continue
			idx.append_array([a, b, cc, b, d, cc])
	if idx.is_empty(): return null
	if step > 1:
		# skirts down all four edges so no sky shows between this and a detailed neighbour
		var edges := []
		for c in w - 1: edges.append([c, c + 1])
		for c in w - 1: edges.append([(zs.size() - 1) * w + c + 1, (zs.size() - 1) * w + c])
		for r in zs.size() - 1: edges.append([(r + 1) * w, r * w])
		for r in zs.size() - 1: edges.append([r * w + w - 1, (r + 1) * w + w - 1])
		for e in edges:
			var p0: Vector3 = pos[e[0]]
			var p1: Vector3 = pos[e[1]]
			if p0.y < -8 and p1.y < -8: continue
			var base := pos.size()
			pos.append_array([p0, p1, p1 - Vector3(0, 6, 0), p0 - Vector3(0, 6, 0)])
			nrm.append_array([nrm[e[0]], nrm[e[1]], nrm[e[1]], nrm[e[0]]])
			cols.append_array([cols[e[0]], cols[e[1]], cols[e[1]], cols[e[0]]])
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3, base, base + 2, base + 1, base, base + 3, base + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func _lake_meshes() -> void:
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.86, 0.92, 0.96)
	ice.roughness = 0.25
	ice.metallic_specular = 0.6
	for l in lakes:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs: int = l.get("segs", 48)
		var y: float = l.level + (0.0 if l.frozen else -0.25)
		for k in segs:
			var pts := []
			for kk in [k, k + 1]:
				var a: float = TAU * kk / segs
				var r := _lake_r(l, a)
				pts.append(Vector3(l.c.x + cos(a) * l.rx * r * 1.04, y, l.c.y + sin(a) * l.rz * r * 1.04))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(l.c.x, y, l.c.y)); st.add_vertex(pts[0]); st.add_vertex(pts[1])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = ice if l.frozen else water_mat
		root.add_child(mi)
		places.append([l.name, l.c.x, l.c.y, maxf(l.rx, l.rz), "Sápmi" if l.frozen else _lake_area()])

# ---------- roads on top ----------
func _road_meshes() -> void:
	var B := GeoBuilder.new()
	var asphalt := City.col(0x6b6966)    # worn grey, as Nordic roads look in sunlight
	var snowroad := City.col(0xaab0b6)
	var bank_g := City.col(0x5c6046)
	var bank_w := City.col(0xe2e9ee)
	var yellow := City.col(0xe0b020)
	var white := City.col(0xdcdcd8)
	var rail := City.col(0xb0b4b8)
	var pole := City.col(0x2a2a2a)
	var orange := City.col(0xe86a10)
	for r in roads:
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var w: float = r.w
		var dist := 0.0
		var last_rail := [-99.0, -99.0]
		var last_pole := -99.0
		var last_power := -99.0
		var prev_power := Vector3.INF
		var quiet: bool = r.kind in ["street", "track", "walk", "cycle"]
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var seglen := a.distance_to(b)
			var dir := (b - a) / maxf(seglen, 0.001)
			var nrm := Vector2(-dir.y, dir.x)
			var pa := (pts[maxi(0, k - 1)] - pts[mini(pts.size() - 1, k + 1)]).normalized()
			var na := Vector2(pa.y, -pa.x)
			var pb := (pts[k] - pts[mini(pts.size() - 1, k + 2)]).normalized()
			var nb := Vector2(pb.y, -pb.x)
			# (a lesser road a hair under the one it meets, so their surfaces never fight)
			var zoff: float = r.get("zoff", -0.015 if r.kind == "street" else 0.0)
			var ya := rh[k] + 0.12 + zoff
			var yb := rh[k + 1] + 0.12 + zoff
			var winter := smoothstep(0.3, 0.7, winter_at(a.x, a.y))
			var surf := asphalt.lerp(snowroad, winter)
			if r.kind == "track": surf = City.col(0x8a8070).lerp(snowroad, winter)
			elif r.kind == "walk": surf = City.finish(City.col(0xb0aa9e), "slabs")
			elif r.kind == "cycle": surf = City.col(0x6a5c58)
			var A0 := a + na * w; var A1 := a - na * w
			var B0 := b + nb * w; var B1 := b - nb * w
			B.face([Vector3(A0.x, ya, A0.y), Vector3(B0.x, yb, B0.y), Vector3(B1.x, yb, B1.y), Vector3(A1.x, ya, A1.y)], Vector3.UP, surf)
			# Keep the approach clear where two carriageways meet. A verge
			# spanning the other strip can cover the asphalt on a slope.
			var junction: bool = not quiet and (_at_junction(a, r) or _at_junction(b, r))
			for sd in [1.0, -1.0]:
				var ea: Vector2 = a + na * w * sd
				var eb: Vector2 = b + nb * w * sd
				var oa: Vector2 = a + na * (w + 2.5) * sd
				var ob: Vector2 = b + nb * (w + 2.5) * sd
				if junction and r.get("open_junctions", false):
					var middle := oa.lerp(ob, 0.5)
					if mask_at(middle.x, middle.y) & M_ROAD: continue
				# no verge sloping down into a river channel: a bridge's own side covers that
				if _keep_ground(oa.x, oa.y) or _keep_ground(ob.x, ob.y) or _keep_ground(ea.x, ea.y): continue
				B.face([Vector3(ea.x, ya, ea.y), Vector3(eb.x, yb, eb.y), Vector3(ob.x, terrain(ob.x, ob.y) - 0.05, ob.y), Vector3(oa.x, terrain(oa.x, oa.y) - 0.05, oa.y)], Vector3.UP, bank_g.lerp(bank_w, winter))
			# Norwegian paint: yellow centre dashes, white edges (none on the tracks or under snow)
			# (mitred like the road and following its slope; none where another road crosses or joins)
			if not quiet and winter < 0.6 and not junction:
				var cut := false
				if not cut and int(dist / 4.5) % 2 == 0: _strip2(B, a, b, na, nb, 0.0, 0.07, ya + 0.035, yb + 0.035, centre_paint())
				if not cut:
					_strip2(B, a, b, na, nb, w - 0.3, 0.07, ya + 0.035, yb + 0.035, white)
					_strip2(B, a, b, na, nb, -(w - 0.3), 0.07, ya + 0.035, yb + 0.035, white)
			# guard rails wherever the ground falls away beside the road
			for si in 2:
				var sd := 1.0 if si == 0 else -1.0
				var q := a + na * (w + 7.0) * sd
				var drop := ya - terrain(q.x, q.y)
				var q2 := a + na * (w + 0.6) * sd
				if drop > 2.2 and winter < 0.5:
					var q2b: Vector2 = b + nb * (w + 0.6) * sd
					var ra := Vector3(q2.x,ya,q2.y)
					var rb := Vector3(q2b.x,yb,q2b.y)
					for span: Vector2 in barrier_spans(ra,rb,r):
						var at := dist+span.x*seglen
						var post: bool = at-last_rail[si]>3.8 or span.x>0.0
						_rail_seg(B,ra.lerp(rb,span.x),ra.lerp(rb,span.y),rail,post)
						if post: last_rail[si]=at
			# edge posts (kantstolpar) along the country roads in summer: white with a black band and
			# a reflector, every 50 m, both sides
			if winter <= 0.5 and not quiet and dist - last_pole > 50.0 and not _at_junction(a, r):
				last_pole = dist
				for sd in [1.0, -1.0]:
					var q: Vector2 = a + na * (w + 0.9) * sd
					if mask_at(q.x, q.y) & M_CLEAR and absf(terrain(q.x, q.y) - ya) > 1.5: continue
					var gy := terrain(q.x, q.y)
					B.box(q.x - 0.05, gy - 0.3, q.y - 0.05, q.x + 0.05, gy + 1.1, q.y + 0.05, white)
					B.box(q.x - 0.052, gy + 0.78, q.y - 0.052, q.x + 0.052, gy + 0.98, q.y + 0.052, pole)
					var rf: Vector2 = q - dir * 0.053 * sd
					B.box(rf.x - 0.03, gy + 0.84, rf.y - 0.03, rf.x + 0.03, gy + 0.92, rf.y + 0.03, orange if sd > 0 else white)
			# the power line that follows the country road: wooden poles every 45 m with a crossarm and
			# three sagging wires, a little way off on the left
			if power_lines and winter <= 0.5 and (r.kind == "main" or r.kind == "road") and dist - last_power > 45.0:
				last_power = dist
				var q: Vector2 = a - na * (w + 7.0)
				var gy := terrain(q.x, q.y)
				var ok_spot: bool = not (mask_at(q.x, q.y) & M_ROAD) and lake_at(q.x, q.y).is_empty() and gy > 1.0 and not _at_junction(a, r)
				if ok_spot:
					var top := Vector3(q.x, gy + 8.5, q.y)
					Props.cyl(B, Vector3(q.x, gy - 0.5, q.y), 0.13, 9.2, City.col(0x5a4632), 6)
					var arm := Vector3(dir.y, 0, -dir.x) * 0.0 + Vector3(na.x, 0, na.y)
					Props.bar(B, top - arm * 1.1, top + arm * 1.1, 0.06, City.col(0x5a4632))
					if prev_power != Vector3.INF and prev_power.distance_to(top) < 70.0:
						for e: float in [-1.0, 0.0, 1.0]:
							var p0 := prev_power + arm * e + Vector3(0, 0.12, 0)
							var p1 := top + arm * e + Vector3(0, 0.12, 0)
							var mid := (p0 + p1) * 0.5 - Vector3(0, 0.9, 0)
							Props.bar(B, p0, mid, 0.012, City.col(0x2a2a2a))
							Props.bar(B, mid, p1, 0.012, City.col(0x2a2a2a))
					prev_power = top
				else:
					prev_power = Vector3.INF
			# road signs now and then on the country roads: the speed limit, moose warnings in the woods
			if winter <= 0.5 and not quiet and k % 40 == 20 and not _at_junction(a, r):
				var hs := absi(hash(Vector2i(int(a.x), int(a.y))))
				var sd := 1.0 if hs % 2 == 0 else -1.0
				var q: Vector2 = a + na * (w + 1.6) * sd
				if not mask_at(q.x, q.y) & M_ROAD and terrain(q.x, q.y) > ya - 2.0:
					var facing := Vector3(dir.x, 0, dir.y) * (-1.0 if sd > 0 else 1.0)
					var kind := "speed_70" if hs % 5 < 2 else ("speed_90" if hs % 5 == 2 else "warn_moose")
					if r.kind == "pass" and hs % 5 < 3: kind = "speed_50"
					if kind == "warn_moose" and not moose: kind = "speed_90"
					Signs.road_sign(Vector3(q.x, terrain(q.x, q.y), q.y), facing, kind, B)
			# snow poles along the winter roads, orange tips so the plough finds the road
			if winter > 0.5 and dist - last_pole > 28.0:
				last_pole = dist
				for sd in [1.0, -1.0]:
					var q: Vector2 = a + na * (w + 1.4) * sd
					var gy := terrain(q.x, q.y)
					B.box(q.x - 0.04, gy - 0.3, q.y - 0.04, q.x + 0.04, gy + 2.6, q.y + 0.04, pole)
					B.box(q.x - 0.045, gy + 2.0, q.y - 0.045, q.x + 0.045, gy + 2.6, q.y + 0.045, orange)
			dist += seglen
		# a turning head where a street ends on purpose (a cul-de-sac): a round of asphalt
		var term: String = r.get("terminus", "")
		if term != "" and r.kind != "track" and pts.size() >= 2:
			for ei in ([0] if term == "start" else ([pts.size() - 1] if term == "end" else [0, pts.size() - 1])):
				var e := pts[ei]
				var ey: float = rh[ei] + 0.12 + float(r.get("zoff", 0.0)) + 0.004
				var rad := w + 2.6
				for s in 16:
					var a0 := TAU * s / 16.0
					var a1 := TAU * (s + 1) / 16.0
					B.face([Vector3(e.x, ey, e.y), Vector3(e.x + cos(a1) * rad, ey, e.y + sin(a1) * rad), Vector3(e.x + cos(a0) * rad, ey, e.y + sin(a0) * rad)], Vector3.UP, asphalt)

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/city.gdshader")
	mat.set_shader_parameter("grime_mode", 0)
	mat.set_shader_parameter("roughness", 0.85)
	var mi := MeshInstance3D.new()
	mi.mesh = B.to_mesh()
	mi.material_override = mat
	root.add_child(mi)

## A road's ends that stop on purpose (its "terminus": start, end or both).
func _term_ends(r: Dictionary) -> Array:
	var pts: PackedVector2Array = r.pts
	match String(r.get("terminus", "")):
		"start": return [pts[0]]
		"end": return [pts[pts.size() - 1]]
		"both": return [pts[0], pts[pts.size() - 1]]
	return []

## A guardrail must not obstruct another carriageway at the same elevation.
## Use the same spatial road index as height queries, not a 2D intersection
## alone: a road below a bridge must never remove its protective parapet.
func barrier_blocked(p: Vector3, r: Dictionary, clearance := 0.45) -> bool:
	return barrier_blocked_indexed(p,r,roads,road_cells,clearance)

static func barrier_blocked_indexed(p: Vector3, r: Dictionary, all_roads: Array, cells: Dictionary, clearance: float) -> bool:
	var key := floori(p.x / 20.0) * 100000 + floori(p.z / 20.0)
	var pos := Vector2(p.x,p.z)
	for entry in cells.get(key, []):
		var other: Dictionary = all_roads[entry[0]]
		if is_same(other,r): continue
		var k: int = entry[1]
		if k >= other.pts.size()-1: continue
		var a: Vector2 = other.pts[k]
		var b: Vector2 = other.pts[k+1]
		var q := Geometry2D.get_closest_point_to_segment(pos,a,b)
		if pos.distance_to(q) > float(other.w)+clearance: continue
		var t := a.distance_to(q)/maxf(a.distance_to(b),0.001)
		var y := lerpf(other.h[k],other.h[k+1],t)+0.12
		if absf(y-p.y) < 0.85: return true
	return false

## Return the safe intervals of a proposed rail in normalized segment coordinates.
## Sampling at <=25 cm plus a clearance margin catches even a short diagonal
## crossing; merge contiguous samples to retain long, inexpensive pieces.
func barrier_spans(a: Vector3,b: Vector3,r: Dictionary,clearance := 0.45) -> Array:
	return barrier_spans_indexed(a,b,r,roads,road_cells,clearance)

static func barrier_spans_indexed(a: Vector3,b: Vector3,r: Dictionary,all_roads: Array,cells: Dictionary,clearance: float) -> Array:
	var n := maxi(1,ceili(a.distance_to(b)/0.25))
	var result := []
	var start := -1
	for i in range(n):
		var open := not barrier_blocked_indexed(a.lerp(b,(i+0.5)/n),r,all_roads,cells,clearance)
		if open and start < 0: start=i
		if not open and start >= 0:
			result.append(Vector2(float(start)/n,float(i)/n))
			start=-1
	if start >= 0: result.append(Vector2(float(start)/n,1.0))
	return result

## A painted line from a to b, offset across the road, with the road's mitred normals and slope.
func _strip2(B: GeoBuilder, a: Vector2, b: Vector2, na: Vector2, nb: Vector2, off: float, hw: float, ya: float, yb: float, colr: Color) -> void:
	var p0 := a + na * (off - hw); var p1 := a + na * (off + hw)
	var p2 := b + nb * (off + hw); var p3 := b + nb * (off - hw)
	B.face([Vector3(p0.x, ya, p0.y), Vector3(p1.x, ya, p1.y), Vector3(p2.x, yb, p2.y), Vector3(p3.x, yb, p3.y)], Vector3.UP, colr)

## Is p on another road's carriageway (a junction or crossing), where painted lines stop?
func _at_junction(p: Vector2, r: Dictionary) -> bool:
	var key := int(floor(p.x / 20.0)) * 100000 + int(floor(p.y / 20.0))
	if not road_cells.has(key): return false
	for e in road_cells[key]:
		var o: Dictionary = roads[e[0]]
		if o.name == r.name: continue
		var op: PackedVector2Array = o.pts
		var q: int = e[1]
		if q >= op.size() - 1: continue
		var c := Geometry2D.get_closest_point_to_segment(p, op[q], op[q + 1])
		if p.distance_to(c) < o.w + r.w + 1.0: return true
	return false

func _strip(B: GeoBuilder, a: Vector2, b: Vector2, n: Vector2, off: float, hw: float, y: float, colr: Color) -> void:
	var p0 := a + n * (off - hw); var p1 := a + n * (off + hw)
	var p2 := b + n * (off + hw); var p3 := b + n * (off - hw)
	B.face([Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), Vector3(p3.x, y, p3.y)], Vector3.UP, colr)

## A galvanised guard rail: a W-beam between a and b, and a post at a.
func _rail_seg(B: GeoBuilder, a: Vector3, b: Vector3, colr: Color, post: bool) -> void:
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length() < 0.01: return
	var n := Vector2(-d.y, d.x).normalized() * 0.05
	for hh in [0.55, 0.75]:
		B.face([Vector3(a.x + n.x, a.y + hh - 0.1, a.z + n.y), Vector3(b.x + n.x, b.y + hh - 0.1, b.z + n.y), Vector3(b.x + n.x, b.y + hh + 0.1, b.z + n.y), Vector3(a.x + n.x, a.y + hh + 0.1, a.z + n.y)], Vector3(n.x, 0, n.y).normalized(), colr)
		B.face([Vector3(a.x - n.x, a.y + hh - 0.1, a.z - n.y), Vector3(b.x - n.x, b.y + hh - 0.1, b.z - n.y), Vector3(b.x - n.x, b.y + hh + 0.1, b.z - n.y), Vector3(a.x - n.x, a.y + hh + 0.1, a.z - n.y)], -Vector3(n.x, 0, n.y).normalized(), colr)
	if post:
		B.box(a.x - 0.06, a.y - 0.6, a.z - 0.06, a.x + 0.06, a.y + 0.85, a.z + 0.06, City.col(0x8a8e92))
		col.add_circle(a.x, a.z, 0.15, a.y - 1, a.y + 0.9)

## A road sign on a post with a Label3D face (both sides).
func _sign(p: Vector2, text: String, bg: Color, yaw: float) -> void:
	var y := ground(p.x, p.y)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.12, 2.3, 0.12)
	post.mesh = pm
	post.position = Vector3(p.x, y + 1.15, p.y)
	root.add_child(post)
	col.add_circle(p.x, p.y, 0.15, y - 1, y + 3)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.25 * text.length() + 0.5, 0.7, 0.06)
	board.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = bg
	board.material_override = m
	board.position = Vector3(p.x, y + 2.6, p.y)
	board.rotation.y = yaw
	root.add_child(board)
	for side in [0.0, PI]:
		var l := Label3D.new()
		l.text = text
		l.font_size = 64
		l.pixel_size = 0.0065
		l.modulate = Color.WHITE
		l.position = Vector3(0, 0, 0.035).rotated(Vector3.UP, side)
		l.rotation.y = side
		board.add_child(l)

# ---------- forests ----------
var forest_spacing := 9.5

func _forests() -> void:
	var step := forest_spacing
	var summer := {}      # tile key -> list of [kind, pos, s] for the archipelago planter
	var winter_s := {}
	var winter_b := {}
	var z := Z0 + 15.0
	var count := 0
	while z < Z1 - 10.0:
		var x := X0 + 15.0
		while x < X1 - 10.0:
			var px := x + (R.next() - 0.5) * step * 0.9
			var pz := z + (R.next() - 0.5) * step * 0.9
			x += step
			if not contains(px, pz): continue
			var h := terrain(px, pz)
			if h < 2.4: continue
			var tl := _snowline(pz) - 55.0
			if h > tl + R.next() * 20.0: continue
			if mask_at(px, pz) & (M_CLEAR | M_ROAD): continue
			if not lake_at(px, pz).is_empty(): continue
			var sl := maxf(absf(terrain(px + 3, pz) - terrain(px - 3, pz)), absf(terrain(px, pz + 3) - terrain(px, pz - 3))) / 6.0
			var dens := smoothstep(-0.45, 0.25, n_f.get_noise_2d(px, pz)) * (1.0 - smoothstep(tl - 40.0, tl, h) * 0.6)
			var winter := winter_at(px, pz) > 0.5
			var key0 := int(floor((px - X0) / FTILE)) * 100 + int(floor((pz - Z0) / FTILE))
			# ground cover: boulders everywhere, flowers in the valley meadows, low shrubs
			var gc := R.next()
			if not winter:
				if not summer.has(key0): summer[key0] = []
				if gc < 0.05: summer[key0].append(["boulder", Vector3(px + 3, terrain(px + 3, pz + 2), pz + 2), 0.5 + R.next() * 1.3])
				elif gc < 0.13 and sl < 0.35 and h < 80.0:
					for fi in 4 + int(R.next() * 5):
						var fq := Vector2(px + R.next() * 3 - 1.5, pz + R.next() * 3 - 1.5)
						summer[key0].append(["flower", Vector3(fq.x, terrain(fq.x, fq.y), fq.y), 0.8 + R.next() * 0.5])
				elif gc < 0.22: summer[key0].append(["shrub", Vector3(px - 2, terrain(px - 2, pz + 3), pz + 3), 0.6 + R.next() * 0.7])
			# steep walls: birch, pine and juniper clinging to ledges in the gullies where soil holds
			if sl > 0.85:
				if winter or sl > 2.8 or h > tl - 15.0: continue
				var gully := smoothstep(0.3, 0.7, n_f.get_noise_2d(px * 0.9 + pz * 0.3, pz * 0.9 - px * 0.3))
				if R.next() > (0.25 + 0.6 * gully) * (1.0 - smoothstep(70.0, 180.0, h)): continue
				if not summer.has(key0): summer[key0] = []
				var cr := R.next()
				var ck := "birch" if cr < 0.4 else ("pine" if cr < 0.65 else ("juniper" if cr < 0.85 else "shrub"))
				summer[key0].append([ck, Vector3(px, h - 0.2, pz), 0.55 + R.next() * 0.4])
				count += 1
				continue
			if winter: dens *= 0.28 * (1.0 - smoothstep(-1600.0, -2200.0, pz) * 0.6)
			if R.next() > dens * 0.9: continue
			# (thinner than it was: Norway's hillsides were the heaviest place in the game to draw)
			if absi(hash(Vector2i(int(px * 3.0), int(pz * 3.0)))) % 100 < 30: continue
			var key := int(floor((px - X0) / FTILE)) * 100 + int(floor((pz - Z0) / FTILE))
			var s := 0.7 + R.next() * 0.65
			count += 1
			if winter:
				var birch := R.next() < 0.7
				var dict := winter_b if birch else winter_s
				if not dict.has(key): dict[key] = []
				var sc := s * (0.55 if birch else 0.8)
				dict[key].append(Transform3D(Basis(Vector3.UP, R.next() * TAU).scaled(Vector3(sc, sc * (0.8 + R.next() * 0.4), sc)), Vector3(px, h - 0.3, pz)))
				col.add_circle(px, pz, 0.3 * sc, h - 1, h + 8 * sc)
			else:
				var north_k := smoothstep(-650.0, -1200.0, pz)
				var roll := R.next()
				var kind := "spruce"
				if roll < lerpf(0.18, 0.55, north_k): kind = "birch"
				elif roll < lerpf(0.4, 0.75, north_k): kind = "pine"
				if h > tl - 25.0 and R.next() < 0.5: kind = "juniper"
				if not summer.has(key): summer[key] = []
				summer[key].append([kind, Vector3(px, h, pz), s])
				if kind != "juniper": col.add_circle(px, pz, 0.3 * s, h - 1, h + 10 * s)
				if dens > 0.45 and kind != "juniper": count += _thicket(summer[key], px, pz, kind, dens - 0.15)
				if R.next() < 0.25 and absi(hash(Vector2i(int(px), int(pz)))) % 2 == 0: summer[key].append(["shrub", Vector3(px + R.next() * 4 - 2, h, pz + R.next() * 4 - 2), 0.7 + R.next() * 0.6])
		z += step
	# reeds round the summer lakes
	for l in lakes:
		if l.frozen: continue
		for k in 70:
			var a := R.next() * TAU
			var rr := 1.0 + 0.08 * sin(3 * a + l.ph) + 0.05 * sin(5 * a + 1.3 * l.ph)
			var q: Vector2 = l.c + Vector2(cos(a) * l.rx, sin(a) * l.rz) * rr * (0.93 + R.next() * 0.08)
			if mask_at(q.x, q.y) & M_ROAD: continue
			var key := int(floor((q.x - X0) / FTILE)) * 100 + int(floor((q.y - Z0) / FTILE))
			if not summer.has(key): summer[key] = []
			summer[key].append(["reed_lake", Vector3(q.x, l.level - 1.2, q.y), 0.8 + R.next() * 0.4])
	# summer trees through the archipelago planter (same look as the islands), one node per tile
	for key in summer:
		var node := Node3D.new()
		node.name = "forest_%d" % key
		root.add_child(node)
		A.cur = node
		A.trees = summer[key]
		A._plant()
	A.trees = []
	# snowy spruce and bare birch on the vidda, the same trees as Finland
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	var sp := City.north._spruce_mesh()
	var bi := City.north._birch_mesh()
	var sp_lo := City.north.spruce_far()
	var bi_lo := City.north.birch_far()
	for pair in [[winter_s, sp, sp_lo], [winter_b, bi, bi_lo]]:
		for key in pair[0]:
			var list: Array = pair[0][key]
			for lod in 2:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = pair[1 + lod]
				mm.instance_count = list.size()
				for i in list.size(): mm.set_instance_transform(i, list[i])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				if not Archipelago.FLORA_ON: mi.material_override = mat
				if lod == 0:
					City.vis(mi, Flora.LOD_DIST + 200.0)
				else:
					City.vis(mi, 1500.0)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)
	print("  norway forest: %d trees" % count)

## Closes up a dense wood: one or two more trees of the same kind squeezed in round a tree,
## placed from a hash of the spot (not the shared random stream, so nothing else moves).
func _thicket(list: Array, px: float, pz: float, kind: String, dens: float) -> int:
	var n := 0
	for k in 3:
		var hh := absi(hash(Vector3i(int(px * 7.0), int(pz * 7.0), k)))
		if float(hh % 1000) / 1000.0 > (dens - 0.2) * 1.5: continue
		var a := float(hh % 6283) / 1000.0
		var r := 3.2 + float((hh / 7) % 100) / 60.0
		var q := Vector2(px + cos(a) * r, pz + sin(a) * r)
		if not contains(q.x, q.y) or mask_at(q.x, q.y) & (M_CLEAR | M_ROAD) or not lake_at(q.x, q.y).is_empty(): continue
		var h := terrain(q.x, q.y)
		if h < 2.4 or absf(terrain(q.x + 2, q.y) - h) > 1.6: continue
		var s := 0.6 + float((hh / 13) % 100) / 160.0
		var kk := kind if (hh / 17) % 4 != 0 else ("birch" if kind != "birch" else "spruce")
		list.append([kk, Vector3(q.x, h, q.y), s])
		col.add_circle(q.x, q.y, 0.3 * s, h - 1, h + 10 * s)
		# a fallen log or an old stump now and then, mossy, on the forest floor
		if (hh / 31) % 7 == 0:
			var lq := Vector2(q.x - 2.0, q.y + 1.5)
			list.append(["log" if (hh / 37) % 2 == 0 else "stump", Vector3(lq.x, terrain(lq.x, lq.y), lq.y), 0.8 + float((hh / 41) % 40) / 50.0])
		# undergrowth between the trunks
		if (hh / 23) % 3 == 0: list.append(["shrub", Vector3(q.x + 1.5, terrain(q.x + 1.5, q.y - 1.0), q.y - 1.0), 0.6 + float((hh / 29) % 50) / 80.0])
		n += 1
	return n

# ---------- night, animation, map ----------
func set_night(emis: float) -> void:
	for l in lamp_lights: l.visible = emis > 0.4
	if fall_mat: fall_mat.set_shader_parameter("light", 1.0 - emis * 0.7)
	for l in fire_lights: l.light_energy = 0.6 + emis * 1.8

func animate(dt: float, t: float) -> void:
	if fall_mat: fall_mat.set_shader_parameter("t", t)
	for l in fire_lights:
		l.light_energy *= 0.92 + 0.16 * randf()

func map_color(x: float, z: float) -> Variant:
	if bridge_y(x, z) > -90: return Color("6a6d70")
	if not contains(x, z): return null
	var h := terrain(x, z)
	var l := lake_at(x, z)
	if not l.is_empty(): return Color("dfe8ee") if l.frozen else Color("2f6688")
	if h < -0.4: return null
	if mask_at(x, z) & M_ROAD: return Color("8a9096") if winter_at(x, z) > 0.5 else Color("4a4d52")
	return World.map_color(x, z, h)

# ======================================================================
# places: villages, farms, churches, the pass, the north, Sápmi
# ======================================================================
var spots := []      # buildings chosen before the meshes: [kind, Vector2, w, d, along_x, extra]

func _corners_ok(p: Vector2, hx: float, hz: float, max_rise: float, hmin: float, hmax: float) -> bool:
	var lo := INF
	var hi := -INF
	for o in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz), Vector2.ZERO, Vector2(0, -hz), Vector2(hx, 0), Vector2(0, hz), Vector2(-hx, 0)]:
		var q: Vector2 = p + o
		if not contains(q.x, q.y): return false
		if mask_at(q.x, q.y) & M_CLEAR: return false
		if not lake_at(q.x, q.y).is_empty(): return false
		var h := terrain(q.x, q.y)
		lo = minf(lo, h); hi = maxf(hi, h)
	return lo > hmin and hi < hmax and hi - lo < max_rise

## Find room for a w x d building (plus margin) near c; returns Vector2 or null.
func _pick(c: Vector2, r: float, w: float, d: float, along_x: bool, margin: float, hmin := 1.8, hmax := 400.0, max_rise := 2.2) -> Variant:
	var hx := (w / 2 if along_x else d / 2) + margin
	var hz := (d / 2 if along_x else w / 2) + margin
	for t in 80:
		var a := R.next() * TAU
		var rr := sqrt(R.next()) * r
		var p := c + Vector2(cos(a), sin(a)) * rr
		if not _corners_ok(p, hx, hz, max_rise, hmin, hmax): continue
		var clash := false
		for s in spots:
			var o: Vector2 = s[1]
			if absf(o.x - p.x) < hx + s[5].x and absf(o.y - p.y) < hz + s[5].y: clash = true; break
		if clash: continue
		return p
	return null

func _claim(kind: String, p: Vector2, w: float, d: float, along_x: bool, margin: float, extra := {}) -> void:
	var hx := (w / 2 if along_x else d / 2) + margin
	var hz := (d / 2 if along_x else w / 2) + margin
	spots.append([kind, p, w, d, along_x, Vector2(hx, hz), extra])
	_clear_rect(p.x - hx, p.y - hz, p.x + hx, p.y + hz)

func _try(kind: String, c: Vector2, r: float, w: float, d: float, along_x: bool, margin: float, extra := {}, hmin := 1.8, hmax := 400.0, max_rise := 2.2) -> bool:
	var p: Variant = _pick(c, r, w, d, along_x, margin, hmin, hmax, max_rise)
	if p == null: return false
	_claim(kind, p, w, d, along_x, margin, extra)
	return true

# ---------- planned villages ----------
## Room for a building exactly here? (the same tests as _pick, at one point)
func _try_at(kind: String, p: Vector2, w: float, d: float, along_x: bool, margin: float, extra := {}, max_rise := 2.6) -> bool:
	var hx := (w / 2 if along_x else d / 2) + margin
	var hz := (d / 2 if along_x else w / 2) + margin
	if not _corners_ok(p, hx, hz, max_rise, 1.8, 400.0): return false
	for o in spots:
		var q: Vector2 = o[1]
		if absf(q.x - p.x) < hx + o[5].x and absf(q.y - p.y) < hz + o[5].y: return false
	_claim(kind, p, w, d, along_x, margin, extra)
	return true

func _road_named(name: String) -> Dictionary:
	for r in roads:
		if r.name == name: return r
	return {}

## Plots along a road, the way villages actually grow: one house per plot, all set back the same
## distance, square to the road and with the front door and gate towards it. Plots where the road
## bends too much for a square house, or the ground is wrong, are left as gaps (meadow).
## sides: -1 left, 1 right, 0 both (relative to the road's direction).
func _plots(road: String, s0: float, s1: float, plot_w: float, setback: float, sides: int, kind: String, sizes: Vector2, extra := {}, area := Rect2()) -> int:
	var r := _road_named(road)
	if r.is_empty(): return 0
	var pts: PackedVector2Array = r.pts
	var acc := 0.0
	var next := s0
	var made := 0
	for k in range(1, pts.size() - 1):
		acc += pts[k].distance_to(pts[k - 1])
		if acc < next: continue
		if acc > s1: break
		if area.has_area() and not area.has_point(pts[k]): continue
		next = acc + plot_w
		var dir := (pts[k + 1] - pts[k - 1]).normalized()
		if absf(dir.x) < 0.93 and absf(dir.y) < 0.93: continue
		var along_x := absf(dir.x) > absf(dir.y)
		var n := Vector2(-dir.y, dir.x)
		for side in [-1.0, 1.0]:
			if sides != 0 and int(side) != sides: continue
			var w := sizes.x + R.next() * (sizes.y - sizes.x)
			var d := minf(w * 0.72, 7.5)
			var p: Vector2 = pts[k] + n * side * (r.w + setback + d / 2)
			# snap the house square to the road
			var to_road: Vector2 = -n * side
			var flip := (to_road.y < 0.0) if along_x else (to_road.x < 0.0)
			var ex := extra.duplicate()
			ex["flip"] = flip
			ex["to_road"] = to_road
			ex["road_pt"] = pts[k] + n * side * (r.w + 1.2)
			if _try_at(kind, p, w, d, along_x, 1.6, ex, extra.get("rise", 2.6)): made += 1
	return made

## A house on its plot: the house, a fenced garden reaching the street, a mailbox by the gate,
## a shed or garage, a gravel drive with the car on it, now and then a flag.
func _plot_house(s: Array, wall: Color, roof: Color, fence: String) -> void:
	var p: Vector2 = s[1]
	var ex: Dictionary = s[6]
	var flip: bool = ex.get("flip", false)
	var along_x: bool = s[4]
	var w: float = s[2]
	var d: float = s[3]
	A._cabin(p.x, p.y, w, d, along_x, wall, roof, 0.6, flip)
	var to_road: Vector2 = ex.get("to_road", Vector2(0, 1))
	var side := Vector2(1, 0) if along_x else Vector2(0, 1)
	var half_d := (d / 2)
	var margin := 3.6
	A._garden(p.x, p.y, w, d, along_x, fence, margin, false, flip)
	# mailbox on a post at the road edge, beside the gate
	var rp: Vector2 = ex.get("road_pt", p + to_road * 10.0)
	var mb: Vector2 = rp + side * (w * 0.33 + 1.4)
	var my := terrain(mb.x, mb.y)
	A.P.box(mb.x - 0.05, my - 0.2, mb.y - 0.05, mb.x + 0.05, my + 1.0, mb.y + 0.05, City.col(0x5a5d61))
	A.P.box(mb.x - 0.18, my + 1.0, mb.y - 0.25, mb.x + 0.18, my + 1.3, mb.y + 0.25, City.col(0x2a5a9a) if R.next() < 0.5 else City.col(0xe8e4dc))
	# a shed in the back corner opposite the drive, a garage at the end of the drive
	var back := -to_road
	var sh: Vector2 = p + back * (half_d + margin - 1.6) - side * (w / 2 + margin - 1.8)
	var shy := terrain(sh.x, sh.y)
	if shy > 0.5:
		var sc := City.col(0x8b2a1f) if R.next() < 0.7 else wall
		A.WALL.box(sh.x - 1.3, shy - 0.4, sh.y - 1.1, sh.x + 1.3, shy + 2.1, sh.y + 1.1, sc)
		A.WALL.gable(sh.x - 1.3, sh.y - 1.1, sh.x + 1.3, sh.y + 1.1, shy + 2.1, 0.8, 0.2, City.col(0x2b2d30), sc, true)
		col.add_box(sh.x - 1.3, sh.y - 1.1, sh.x + 1.3, sh.y + 1.1, shy - 0.5, shy + 2.9)
	# the drive: gravel from the road to beside the house, and the family car
	var dv0: Vector2 = rp + side * (w / 2 + 2.2)
	var dv1: Vector2 = p + side * (w / 2 + 2.2) + back * (half_d - 1.0)
	var steps := int(dv0.distance_to(dv1) / 2.0) + 1
	for k in steps:
		var a: Vector2 = dv0.lerp(dv1, float(k) / steps)
		var b: Vector2 = dv0.lerp(dv1, float(k + 1) / steps)
		var n2 := (b - a).normalized().orthogonal() * 1.4
		A.DEC.face([Vector3(a.x + n2.x, terrain(a.x + n2.x, a.y + n2.y) + 0.16, a.y + n2.y), Vector3(b.x + n2.x, terrain(b.x + n2.x, b.y + n2.y) + 0.16, b.y + n2.y),
			Vector3(b.x - n2.x, terrain(b.x - n2.x, b.y - n2.y) + 0.16, b.y - n2.y), Vector3(a.x - n2.x, terrain(a.x - n2.x, a.y - n2.y) + 0.16, a.y - n2.y)], Vector3.UP, City.col(0xa89e88))
	if R.next() < 0.55:
		var cp: Vector2 = dv0.lerp(dv1, 0.6)
		parked.append([cp.x, cp.y, atan2(to_road.x, to_road.y)])
	if R.next() < 0.35: _flag_here(p.x + back.x * (half_d + 2.0) + side.x * 2.0, p.y + back.y * (half_d + 2.0) + side.y * 2.0, terrain(p.x + back.x * (half_d + 2.0), p.y + back.y * (half_d + 2.0)))

## Distance along a road to its point nearest p.
func _s_near(road: String, p: Vector2) -> float:
	var r := _road_named(road)
	if r.is_empty(): return 0.0
	var pts: PackedVector2Array = r.pts
	var best := INF
	var bs := 0.0
	var acc := 0.0
	for k in pts.size():
		if k > 0: acc += pts[k].distance_to(pts[k - 1])
		var d := pts[k].distance_squared_to(p)
		if d < best:
			best = d; bs = acc
	return bs

## Street lamps every `spacing` metres along one side of a road (lit at night).
func _street_lamps(road: String, s0: float, s1: float, spacing: float, side := 1.0) -> void:
	var r := _road_named(road)
	if r.is_empty(): return
	var pts: PackedVector2Array = r.pts
	var acc := 0.0
	var next := s0
	for k in range(1, pts.size() - 1):
		acc += pts[k].distance_to(pts[k - 1])
		if acc < next: continue
		if acc > s1: break
		next = acc + spacing
		var dir := (pts[k + 1] - pts[k - 1]).normalized()
		var n := dir.orthogonal() * side
		var q: Vector2 = pts[k] + n * (r.w + 2.0)
		if mask_at(q.x, q.y) & M_ROAD: continue
		var y := terrain(q.x, q.y)
		var arm: Vector2 = pts[k] + n * (r.w - 0.4)
		A.P.box(q.x - 0.07, y - 0.3, q.y - 0.07, q.x + 0.07, y + 6.2, q.y + 0.07, City.col(0x6a6e72))
		A.P.box(minf(q.x, arm.x) - 0.05, y + 6.1, minf(q.y, arm.y) - 0.05, maxf(q.x, arm.x) + 0.05, y + 6.2, maxf(q.y, arm.y) + 0.05, City.col(0x6a6e72))
		A.P.box(arm.x - 0.3, y + 5.95, arm.y - 0.18, arm.x + 0.3, y + 6.12, arm.y + 0.18, City.col(0x3a3d40))
		A.WIN.box(arm.x - 0.24, y + 5.9, arm.y - 0.13, arm.x + 0.24, y + 5.96, arm.y + 0.13, Color(City.col(0xfff0c8), 1.0))
		var py := terrain(arm.x, arm.y) + 0.3
		Props.POOLS.quad(Vector3(arm.x - 6, py, arm.y + 6), Vector3(arm.x + 6, py, arm.y + 6), Vector3(arm.x + 6, py, arm.y - 6), Vector3(arm.x - 6, py, arm.y - 6), Vector3.UP, 0, 0, 1, 1, Color.WHITE)
		col.add_circle(q.x, q.y, 0.12, y - 1, y + 6.2)

## The place-name sign where a road enters a village (both faces), and the speed limit under it.
func _town_sign(road: String, at: float, name: String, side := 1.0) -> void:
	var r := _road_named(road)
	if r.is_empty(): return
	var pts: PackedVector2Array = r.pts
	var k := 1
	var acc := 0.0
	while k < pts.size() - 2 and acc < at:
		acc += pts[k].distance_to(pts[k - 1]); k += 1
	var dir := (pts[k + 1] - pts[k - 1]).normalized()
	var q: Vector2 = pts[k] + dir.orthogonal() * side * (r.w + 2.4)
	_sign(q, name.to_upper(), Color("1d4f9c"), atan2(dir.x, dir.y))
	# a bus stop a little way into the village, on the same side
	var k2 := k
	var acc2 := 0.0
	while k2 < pts.size() - 2 and acc2 < 70.0:
		acc2 += pts[k2 + 1].distance_to(pts[k2]); k2 += 1
	var d2 := (pts[k2 + 1] - pts[k2 - 1]).normalized()
	var bq: Vector2 = pts[k2] + d2.orthogonal() * side * (r.w + 3.2)
	var bad := false
	for e: float in [-2.5, 0.0, 2.5]:
		var t: Vector2 = bq + d2 * e
		if mask_at(t.x, t.y) & M_ROAD or absf(terrain(t.x, t.y) - terrain(bq.x, bq.y)) > 0.8 or col.hits(t.x, t.y, terrain(t.x, t.y) + 0.8, 1.0): bad = true
	if not bad:
		var by := terrain(bq.x, bq.y)
		var to_road := -d2.orthogonal() * side
		Props.bus_stop(A.P, A.WIN, Vector3(bq.x, by, bq.y), atan2(to_road.x, to_road.y))
		col.add_circle(bq.x, bq.y, 1.4, by, by + 2.4)

func _settlement_pads() -> void:
	# Fjordbu: houses round the junction at the head of the fjord, a church, a fuel station
	_try("church", Vector2(-1420, 400), 60, 22, 10, true, 6)
	# Norwegian villages climb the hillside: houses on stone plinths, up to 5 m of fall across a plot
	_plots("E16", 0.0, 1e9, 21.0, 9.0, 0, "villa", Vector2(8.0, 10.5), {"rise": 5.0}, Rect2(-1470, 260, 260, 100))
	_plots("Fjordvegen", 0.0, 1e9, 21.0, 9.0, 0, "villa", Vector2(8.0, 10.5), {"rise": 5.0}, Rect2(-1650, 370, 200, 130))
	_plots("Trollvegen", 0.0, 200.0, 21.0, 9.0, 0, "villa", Vector2(8.0, 10.0), {"rise": 5.0})
	for k in 2:
		_try("naust", Vector2(-1500, 380), 50, 7, 5, false, 1.5, {}, 0.5, 6.0)
	# Vestdalen: four farms along the valley
	for fc in [Vector2(-800, 175), Vector2(-935, 205), Vector2(-1120, 230), Vector2(-1240, 300)]:
		if _try("farmhouse", fc, 70, 10, 7, R.next() < 0.5, 5, {"garden": true}):
			var hp: Vector2 = spots[-1][1]
			_try("barn", hp, 45, 18, 11, R.next() < 0.5, 2)
			# the farmyard: a silo, a hen house, a well (Quaternius models, see assets/CREDITS.md)
			_try("prop", hp, 40, 5, 5, true, 1, {"model": "farm/Silo.fbx", "h": 11.0})
			_try("prop", hp, 30, 4, 4, R.next() < 0.5, 1, {"model": "farm/ChickenCoop.fbx"})
			_try("prop", hp, 16, 2, 2, true, 1, {"model": "farm/Well.fbx"})
			_try("field", hp, 110, 70, 40, true, 2, {}, 1.8, 400.0)
	# the stave church at the end of Fjordvegen
	_try("stave", Vector2(-1955, 515), 40, 12, 9, false, 8)
	# the plateau: Fjellstua and a turf hut
	_try("lodge", Vector2(-1478, -470), 45, 18, 9, false, 5)
	_try("house", Vector2(-1470, -620), 60, 7, 5.5, true, 3, {"turf": true})
	# Reinvik: white houses up behind the rorbuer, a church
	for k in 9:
		_try("house", Vector2(-2200, -1300), 110, 7.5 + R.next() * 3.0, 6.0, true, 3.5, {"garden": R.next() < 0.6, "north": true})
	_try("church", Vector2(-2100, -1310), 70, 18, 8, true, 4)
	# the Sámi camp
	if not _try("siida", Vector2(-1790, -1990), 40, 60, 60, true, 0, {}, -5.0, 400.0):
		_claim("siida", Vector2(-1780, -1990), 60, 60, true, 0)   # the tundra is lumpy there; clear it anyway

func _places() -> void:
	A.height_fn = Callable(self, "terrain")
	_build_fjordbu()
	_build_farms()
	_build_misc()
	_build_pass()
	_build_reinvik()
	_build_siida()
	_build_waterfalls()
	_build_pulpits()
	A.height_fn = Callable()

func _house_colors(north: bool) -> Array:
	var walls := [0xf2f0ea, 0xf2f0ea, 0x8b2a1f, 0xd8b45a, 0xa8b8c0, 0xe8dcc0] if not north else [0xf2f0ea, 0xf2f0ea, 0xf2f0ea, 0x8b2a1f, 0xe0c060, 0xb8c8d0]
	var roofs := [0x2b2d30, 0x2b2d30, 0x8e3a28, 0x5a7a3a]
	return [City.col(walls[int(R.next() * walls.size())]), City.col(roofs[int(R.next() * roofs.size())])]

func _spot_house(s: Array) -> void:
	var p: Vector2 = s[1]
	var cols := _house_colors(s[6].get("north", false))
	var roof: Color = City.col(0x5a7a3a) if s[6].get("turf", false) else cols[1]
	A._cabin(p.x, p.y, s[2], s[3], s[4], cols[0], roof, 0.6)
	if s[6].get("garden", false):
		var roll := R.next()
		A._garden(p.x, p.y, s[2], s[3], s[4], "gards" if roll < 0.45 else ("picket" if roll < 0.85 else ""), s[5].x - (s[3] / 2 if s[4] else s[2] / 2) - 0.6, false)
	if R.next() < 0.5: _flag_here(p.x + s[5].x - 1.0, p.y + s[5].y - 1.0, terrain(p.x + s[5].x - 1.0, p.y + s[5].y - 1.0))

func _build_fjordbu() -> void:
	A._begin("Fjordbu", Rect2(-1560, 220, 300, 260))
	for s in spots:
		var p: Vector2 = s[1]
		if p.x < -1660 or p.x > -1230 or p.y < 200 or p.y > 500: continue
		match s[0]:
			"house": _spot_house(s)
			"villa":
				var hc := _house_colors(false)
				_plot_house(s, hc[0], hc[1], "picket" if R.next() < 0.6 else "gards")
			"church": _church_no(p, s[4])
			"naust": _naust(p)
	# fuel station beside the E16
	var fp := Vector2(-1335, 0)
	fp.y = _road_z_at("E16", fp.x) + 10.0
	var fy := terrain(fp.x, fp.y)
	var white := City.col(0xf2f2f0)
	var red := City.col(0xc8202a)
	A.P.box(fp.x - 9, fy - 0.3, fp.y - 4, fp.x + 9, fy + 0.08, fp.y + 4, City.col(0x5a5d61))
	for px in [-4.0, 4.0]:
		A.P.box(fp.x + px - 0.5, fy, fp.y - 0.3, fp.x + px + 0.5, fy + 1.7, fp.y + 0.3, white)
		A.P.box(fp.x + px - 0.52, fy + 1.2, fp.y - 0.32, fp.x + px + 0.52, fy + 1.5, fp.y + 0.32, red)
		col.add_box(fp.x + px - 0.5, fp.y - 0.3, fp.x + px + 0.5, fp.y + 0.3, fy - 1, fy + 1.8)
		pumps.append(Vector2(fp.x + px, fp.y - 1.6))
		pumps.append(Vector2(fp.x + px, fp.y + 1.6))
	for cx in [-7.5, 7.5]:
		A.P.box(fp.x + cx - 0.2, fy, fp.y - 0.2, fp.x + cx + 0.2, fy + 4.6, fp.y + 0.2, white)
		col.add_circle(fp.x + cx, fp.y, 0.3, fy - 1, fy + 5)
	A.P.box(fp.x - 9, fy + 4.6, fp.y - 4.5, fp.x + 9, fy + 5.3, fp.y + 4.5, white)
	A.P.box(fp.x - 9.05, fy + 4.75, fp.y - 4.55, fp.x + 9.05, fy + 5.15, fp.y + 4.55, red)
	var shop := fp + Vector2(0, 11)
	var sy := terrain(shop.x, shop.y)
	A.WALL.box(shop.x - 8, sy - 1, shop.y - 4, shop.x + 8, sy + 3.6, shop.y + 4, white)
	A.WALL.box(shop.x - 8.1, sy + 3.6, shop.y - 4.1, shop.x + 8.1, sy + 4.0, shop.y + 4.1, red)
	A.WIN.box(shop.x - 6, sy + 0.4, shop.y - 4.06, shop.x + 3, sy + 2.8, shop.y - 4.0, Color(City.col(0xffe8b0), 1.0))
	col.add_box(shop.x - 8, shop.y - 4, shop.x + 8, shop.y + 4, sy - 1, sy + 4)
	A._label("FJORDBU BENSIN", Vector3(shop.x, sy + 4.6, shop.y - 4.2), 0.9, Color("c8202a"), PI, 6).outline_modulate = Color.WHITE
	_clear_rect(fp.x - 10, fp.y - 5, fp.x + 10, shop.y + 5)
	places.append(["Fjordbu Bensin", fp.x, fp.y, 20.0, "Fjordbu"])
	# a stone quay at the head of the fjord, with boats
	var q := _shore_from(Vector2(-1470, 352), Vector2(-1, 0))
	var qy := 0.9
	A.P.box(q.x - 22, -4.0, q.y - 5, q.x + 2, qy, q.y + 5, City.col(0x8a8680))
	decks.append([q.x - 22, q.y - 5, q.x + 2, q.y + 5, qy])
	for bx in [-12.0, -20.0]:
		var hull := Boat.hull_mesh(7.0, 2.4, 1.1, City.hexc(0xf2f2ee), City.hexc(0x2a4a7a), City.hexc(0xb89a70))
		var mi := MeshInstance3D.new()
		mi.mesh = hull
		mi.position = Vector3(q.x + bx, City.WATER_Y + 0.1, q.y + 8.5)
		mi.rotation.y = PI / 2
		A.cur.add_child(mi)
	places.append(["Fjordbu", -1400, 350, 150.0, "Sørfjorden"])
	var e0 := _s_near("E16", Vector2(-1250, 290))
	var e1 := _s_near("E16", Vector2(-1460, 335))
	_street_lamps("E16", e0, e1, 32.0, -1.0)
	_town_sign("E16", e0 - 15.0, "Fjordbu", 1.0)
	parked.append([-1380.0, 330.0, PI / 2])
	_sign(Vector2(-1450, 318), "TROLLVEGEN  ↑", Color("1d4f9c"), 0.0)
	_sign(Vector2(-1440, 360), "URNES STAVKYRKJE  ←", Color("8a4a1a"), 0.0)
	A._end()

func _road_z_at(name: String, x: float) -> float:
	for r in roads:
		if r.name != name: continue
		var pts: PackedVector2Array = r.pts
		var best := INF
		var bz := 0.0
		for p in pts:
			if absf(p.x - x) < best: best = absf(p.x - x); bz = p.y
		return bz
	return 0.0

func _shore_from(p: Vector2, dir: Vector2) -> Vector2:
	var k := 0.0
	while k < 600:
		var q := p + dir * k
		if terrain(q.x, q.y) < -0.8: return p + dir * maxf(0.0, k - 1.0)
		k += 1.0
	return p

func _flag_here(x: float, z: float, y: float) -> void:
	_flag_no(x, z, y)

func _flag_no(x: float, z: float, y: float) -> void:
	A.P.box(x - 0.06, y, z - 0.06, x + 0.06, y + 7.5, z + 0.06, City.col(0xf2f2ee))
	A.P.box(x - 0.1, y + 7.5, z - 0.1, x + 0.1, y + 7.65, z + 0.1, City.col(0xd8b030))
	var fx := x + 0.08
	var red := City.col(0xba0c2f)
	var white := City.col(0xffffff)
	var blue := City.col(0x00205b)
	A.P.box(fx, y + 6.3, z - 0.01, fx + 1.65, y + 7.4, z + 0.01, red)
	A.P.box(fx + 0.45, y + 6.3, z - 0.02, fx + 0.75, y + 7.4, z + 0.02, white)
	A.P.box(fx, y + 6.7, z - 0.02, fx + 1.65, y + 7.0, z + 0.02, white)
	A.P.box(fx + 0.52, y + 6.3, z - 0.03, fx + 0.68, y + 7.4, z + 0.03, blue)
	A.P.box(fx, y + 6.77, z - 0.03, fx + 1.65, y + 6.93, z + 0.03, blue)
	col.add_circle(x, z, 0.12, y - 1, y + 7)

## A white wooden church with a pointed tower, like the ones in every Norwegian village.
func _church_no(p: Vector2, along_x: bool) -> void:
	var y := terrain(p.x, p.y) + 0.3
	var white := City.col(0xf4f2ec)
	var roof := City.col(0x3a3b3d)
	var hx := 10.0 if along_x else 4.5
	var hz := 4.5 if along_x else 10.0
	A.WALL.box(p.x - hx, y - 1.5, p.y - hz, p.x + hx, y + 6.5, p.y + hz, white)
	A.WALL.gable(p.x - hx, p.y - hz, p.x + hx, p.y + hz, y + 6.5, 4.5, 0.4, roof, white, along_x)
	var t := p + (Vector2(-hx - 2.5, 0) if along_x else Vector2(0, -hz - 2.5))
	A.WALL.box(t.x - 2.5, y - 1.5, t.y - 2.5, t.x + 2.5, y + 13, t.y + 2.5, white)
	A.WALL.pyramid(t.x, t.y, 2.9, y + 13, 1.2, roof)
	A.WALL.box(t.x - 1.4, y + 14.2, t.y - 1.4, t.x + 1.4, y + 16.5, t.y + 1.4, white)
	A.WALL.pyramid(t.x, t.y, 1.7, y + 16.5, 9.0, roof)
	A.P.box(t.x - 0.05, y + 25.5, t.y - 0.05, t.x + 0.05, y + 27.3, t.y + 0.05, City.col(0xd8b030))
	A.P.box(t.x - 0.5, y + 26.6, t.y - 0.05, t.x + 0.5, y + 26.75, t.y + 0.05, City.col(0xd8b030))
	var nrm := [Vector3(0, 0, 1), Vector3(0, 0, -1)] if along_x else [Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	for nv in nrm:
		for k in 4:
			var o := (k - 1.5) * 4.0
			var c: Vector3 = Vector3(p.x, y + 3.6, p.y) + nv * (hz if along_x else hx) + (Vector3(o, 0, 0) if along_x else Vector3(0, 0, o))
			A._window(c, nv, 1.1, 2.6, 1.0, white)
	col.add_box(p.x - hx, p.y - hz, p.x + hx, p.y + hz, y - 1, y + 11)
	col.add_box(t.x - 2.5, t.y - 2.5, t.x + 2.5, t.y + 2.5, y - 1, y + 25)
	places.append(["Kyrkja", p.x, p.y, 30.0, "Norge"])

## A naust: the tarred boathouse at the water's edge, gable to the fjord.
func _naust(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.2
	var c := City.col(0x6a3a28) if R.next() < 0.5 else City.col(0x8b2a1f)
	A.WALL.box(p.x - 3.5, y - 1.5, p.y - 2.5, p.x + 3.5, y + 2.8, p.y + 2.5, c)
	A.WALL.gable(p.x - 3.5, p.y - 2.5, p.x + 3.5, p.y + 2.5, y + 2.8, 2.6, 0.3, City.col(0x5a7a3a), c, true)
	A.P.box(p.x - 3.56, y, p.y - 1.4, p.x - 3.5, y + 2.4, p.y + 1.4, City.col(0x3a2a20))
	col.add_box(p.x - 3.5, p.y - 2.5, p.x + 3.5, p.y + 2.5, y - 1, y + 5)

## A Quaternius model standing on its spot (spot extra: "model", optional "h" height in metres).
func _prop(s: Array) -> void:
	var p: Vector2 = s[1]
	var ex: Dictionary = s[6]
	_model_at(ex["model"], p, (0.0 if s[4] else PI / 2) + (PI if R.next() < 0.5 else 0.0), ex.get("h", 0.0))

## Places a model on the ground (on its lowest corner, sunk a little so no edge floats) with
## collision round its footprint. Returns its height, 0 if the model is missing.
func _model_at(path: String, p: Vector2, yaw: float, height := 0.0, solid := true) -> float:
	var mesh := ModelLib.flat(path)
	if mesh == null: return 0.0
	var bb := mesh.get_aabb()
	var k := 1.0 if height <= 0.0 else height / maxf(bb.size.y, 0.01)
	var b := Basis(Vector3.UP, yaw).scaled(Vector3(k, k, k))
	var lo := INF
	var hi := -INF
	var xs := []
	var zs := []
	for cx in [bb.position.x, bb.end.x]:
		for cz in [bb.position.z, bb.end.z]:
			var w: Vector3 = b * Vector3(cx, 0, cz)
			xs.append(w.x); zs.append(w.z)
			var h := terrain(p.x + w.x, p.y + w.z)
			lo = minf(lo, h); hi = maxf(hi, h)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = A.tree_mat
	mi.transform = Transform3D(b, Vector3(p.x, lo - 0.15, p.y))
	A.cur.add_child(mi)
	City.vis(mi, 900.0)
	if solid:
		col.add_box(p.x + xs.min(), p.y + zs.min(), p.x + xs.max(), p.y + zs.max(), lo - 1.0, lo + bb.size.y * k)
	return bb.size.y * k

## A big red barn (låve) with white trim and a ramp up to the hay loft (låvebru).
func _barn(p: Vector2, along_x: bool) -> void:
	var hx := 9.0 if along_x else 5.5
	var hz := 5.5 if along_x else 9.0
	var lo := INF
	var hi := -INF
	for o in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		var h := terrain(p.x + o.x, p.y + o.y)
		lo = minf(lo, h); hi = maxf(hi, h)
	var y := hi + 0.2
	var red := City.col(0x8b2a1f)
	var white := City.col(0xf4f2ec)
	A.WALL.box(p.x - hx, lo - 1.0, p.y - hz, p.x + hx, y + 0.3, p.y + hz, City.col(0x7a7670))
	A.WALL.box(p.x - hx, y + 0.3, p.y - hz, p.x + hx, y + 6.5, p.y + hz, red)
	A.WALL.gable(p.x - hx, p.y - hz, p.x + hx, p.y + hz, y + 6.5, 5.0, 0.5, City.col(0x2b2d30), red, along_x)
	for cx in [-hx, hx]:
		for cz in [-hz, hz]:
			A.WALL.box(p.x + cx - 0.12, y + 0.3, p.y + cz - 0.12, p.x + cx + 0.12, y + 6.5, p.y + cz + 0.12, white)
	# big doors with the white X on the long side
	var nv := Vector2(0, 1) if along_x else Vector2(1, 0)
	var sd := Vector2(1, 0) if along_x else Vector2(0, 1)
	var dc := p + nv * ((hz if along_x else hx) + 0.05)
	var dhw := Vector2(absf(sd.x), absf(sd.y)) * 2.2 + Vector2(absf(nv.x), absf(nv.y)) * 0.05
	A.P.box(dc.x - dhw.x, y + 0.3, dc.y - dhw.y, dc.x + dhw.x, y + 4.5, dc.y + dhw.y, City.col(0x7a2018))
	for k in 2:
		var a3 := Vector3(dc.x, y + 0.4, dc.y) + Vector3(sd.x, 0, sd.y) * (-2.0 if k == 0 else 2.0) + Vector3(nv.x, 0, nv.y) * 0.08
		var b3 := Vector3(dc.x, y + 4.4, dc.y) + Vector3(sd.x, 0, sd.y) * (2.0 if k == 0 else -2.0) + Vector3(nv.x, 0, nv.y) * 0.08
		A._slat(A.P, a3, b3, 0.08, white)
	A._slat(A.P, Vector3(dc.x, y + 4.5, dc.y) + Vector3(sd.x, 0, sd.y) * -2.2 + Vector3(nv.x, 0, nv.y) * 0.08, Vector3(dc.x, y + 4.5, dc.y) + Vector3(sd.x, 0, sd.y) * 2.2 + Vector3(nv.x, 0, nv.y) * 0.08, 0.08, white)
	# the ramp on the back
	var bk := p - nv * ((hz if along_x else hx) + 0.1)
	var top := Vector3(bk.x, y + 4.0, bk.y)
	var foot := bk - nv * 9.0
	var fy := terrain(foot.x, foot.y)
	for o in [-1.6, 1.6]:
		var oo: Vector3 = Vector3(sd.x, 0, sd.y) * o
		A._slat(A.P, Vector3(foot.x, fy, foot.y) + oo, top + oo, 0.25, City.col(0x7a7670))
	A.P.face([Vector3(foot.x, fy + 0.2, foot.y) - Vector3(sd.x, 0, sd.y) * 1.8, Vector3(foot.x, fy + 0.2, foot.y) + Vector3(sd.x, 0, sd.y) * 1.8, top + Vector3(sd.x, 0.2, sd.y) * 1.8, top - Vector3(sd.x, -0.2, sd.y) * 1.8], Vector3.UP, City.col(0x8a6a4a))
	col.add_box(p.x - hx, p.y - hz, p.x + hx, p.y + hz, lo - 1, y + 11)
	# the stabbur, beside the barn's gable end if there's room (no random draws: placed by hash)
	var hs := absi(hash(Vector2i(int(p.x), int(p.y))))
	for tryk in 4:
		var e := 1.0 if (hs + tryk) % 2 == 0 else -1.0
		var off := sd * e * ((hx if along_x else hz) + 6.5) + nv * (2.0 if tryk < 2 else -4.0)
		var sp := p + off
		if not _corners_ok(sp, 4.0, 4.0, 1.6, 1.8, 400.0) or col.hits(sp.x, sp.y, terrain(sp.x, sp.y) + 1.0, 4.0): continue
		var sy := terrain(sp.x, sp.y)
		var fr := Props.stabbur(A.P, Vector3(sp.x, sy, sp.y), atan2(nv.x, nv.y), hs)
		col.add_box(fr.position.x + 0.6, fr.position.y + 0.6, fr.end.x - 0.6, fr.end.y - 0.6, sy - 1.0, sy + 7.0)
		_stamp(sp.x, sp.y, 8.0, M_CLEAR)
		break

## A hay meadow: mown stripes, a skigard round it, sheep and wrapped bales.
func _field(p: Vector2, w: float, d: float) -> void:
	var x0 := p.x - w / 2
	var x1 := p.x + w / 2
	var z0 := p.y - d / 2
	var z1 := p.y + d / 2
	var g1 := City.col(0x7aa840)
	var g2 := City.col(0x8ab64a)
	var zz := z0
	var row := 0
	while zz < z1 - 0.1:
		var xx := x0
		while xx < x1 - 0.1:
			var q := [Vector2(xx, zz), Vector2(minf(xx + 5, x1), zz), Vector2(minf(xx + 5, x1), minf(zz + 2.5, z1)), Vector2(xx, minf(zz + 2.5, z1))]
			var pts := []
			for v in q: pts.append(Vector3(v.x, terrain(v.x, v.y) + 0.14, v.y))
			A.DEC.face(pts, Vector3.UP, g1 if row % 2 == 0 else g2)
			xx += 5.0
		zz += 2.5
		row += 1
	var corners := [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
	for k in 4:
		A._fence_line(corners[k], corners[(k + 1) % 4], "gards", corners[k].lerp(corners[(k + 1) % 4], 0.5) if k == 2 else null)
	# a row of wrapped silage bales inside one corner of the hayfield
	Props.bales(A.P, Vector2(x0 + 2.5, z0 + 2.5), Vector2(x1, z0 + 2.5), Callable(self, "terrain"), hash(p))
	var wool := City.col(0xeeeae0)
	var dark := City.col(0x2a2826)
	for k in 6 + int(R.next() * 6):
		var sp := Vector2(lerpf(x0 + 3, x1 - 3, R.next()), lerpf(z0 + 3, z1 - 3, R.next()))
		var sy := terrain(sp.x, sp.y)
		var dir := Vector2.from_angle(R.next() * TAU)
		var hw := Vector2(absf(dir.x), absf(dir.y)) * 0.55 + Vector2(0.28, 0.28)
		A.P.box(sp.x - hw.x, sy + 0.35, sp.y - hw.y, sp.x + hw.x, sy + 0.95, sp.y + hw.y, wool)
		var hd := sp + dir * 0.85
		A.P.box(hd.x - 0.15, sy + 0.7, hd.y - 0.15, hd.x + 0.15, sy + 1.05, hd.y + 0.15, dark)
		for lo in [Vector2(0.3, 0.15), Vector2(-0.3, 0.15), Vector2(0.3, -0.15), Vector2(-0.3, -0.15)]:
			var lp: Vector2 = sp + dir * lo.x + dir.orthogonal() * lo.y
			A.P.box(lp.x - 0.05, sy, lp.y - 0.05, lp.x + 0.05, sy + 0.4, lp.y + 0.05, dark)
	# round bales wrapped in white plastic along one edge
	for k in 5:
		var bp := Vector2(x0 + 4 + k * 2.6, z1 - 3.0)
		var by := terrain(bp.x, bp.y)
		_bale(bp, by)

func _bale(p: Vector2, y: float) -> void:
	var white := City.col(0xf2f2ee)
	var segs := 10
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var q0 := Vector3(0, sin(a0), cos(a0)) * 0.7
		var q1 := Vector3(0, sin(a1), cos(a1)) * 0.7
		var c := Vector3(p.x, y + 0.7, p.y)
		A.P.face([c + q0 + Vector3(-0.6, 0, 0), c + q1 + Vector3(-0.6, 0, 0), c + q1 + Vector3(0.6, 0, 0), c + q0 + Vector3(0.6, 0, 0)], (q0 + q1).normalized(), white)
		A.P.face([c + Vector3(-0.6, 0, 0), c + q0 + Vector3(-0.6, 0, 0), c + q1 + Vector3(-0.6, 0, 0)], Vector3.LEFT, white)
		A.P.face([c + Vector3(0.6, 0, 0), c + q0 + Vector3(0.6, 0, 0), c + q1 + Vector3(0.6, 0, 0)], Vector3.RIGHT, white)
	col.add_circle(p.x, p.y, 0.7, y - 1, y + 1.4)

func _build_farms() -> void:
	A._begin("Vestdalen", Rect2(-1300, 100, 600, 260))
	for s in spots:
		var p: Vector2 = s[1]
		if p.x < -1300 or p.x > -650 or p.y < 80 or p.y > 380: continue
		match s[0]:
			"farmhouse":
				var white := R.next() < 0.6
				var wall := City.col(0xf2f0ea) if white else City.col(0x8b2a1f)
				A._cabin(p.x, p.y, s[2], s[3], s[4], wall, City.col(0x5a7a3a) if R.next() < 0.4 else City.col(0x2b2d30), 0.7)
				A._garden(p.x, p.y, s[2], s[3], s[4], "gards", 4.0, false)
				_flag_no(p.x + s[5].x - 1, p.y - s[5].y + 1, terrain(p.x + s[5].x - 1, p.y - s[5].y + 1))
			"barn": _barn(p, s[4])
			"prop": _prop(s)
			"field": _field(p, s[2] - 2, s[3] - 2)
			"house": _spot_house(s)
	places.append(["Vestdalen", -1000, 220, 260.0, "Norge"])
	A._end()

# ---------- Prekestolen and Trollstunga ----------
## Two of the postcard rocks, on the fjord walls: a square-cut pulpit standing out from the cliff
## over Aurlandsfjorden with a sheer face straight down to the water, and a thin tongue of rock
## sticking out into the air high over Nordfjorden. People stand at the edges (one sits with his
## legs over the drop), and a trail of cairns with red T's leads up to each.
func _build_pulpits() -> void:
	A._begin("Prekestolen", Rect2(-2400, 300, 450, 350))
	_pulpit(Vector2(-2083, 481), Vector2(-1, 0), 30.0)
	A._end()
	A._begin("Trollstunga", Rect2(-2600, -1250, 400, 400))
	_tongue(Vector2(-2400, -1058), Vector2(0, -1))
	A._end()

## The block's back edge is at `back`, it stands out `out` metres the way of `dir`.
func _pulpit(back: Vector2, dir: Vector2, out: float) -> void:
	var top := terrain(back.x, back.y) - 0.4
	var side := Vector2(-dir.y, dir.x)
	var hw := 14.0
	var stone := City.finish(City.col(0x6a6560), "rock")
	var dark := City.finish(City.col(0x5c5853), "rock")
	# the outline: the back edge into the hill, then a ragged front, chamfered at the corners
	var outline := [back - side * hw]
	var nf := 7
	for k in nf + 1:
		var t := float(k) / nf
		var u := lerpf(-1.0, 1.0, t)
		var jag := float(absi(hash(k * 13 + 5)) % 100) / 100.0 * 2.5
		var ch := (1.0 - absf(u)) * 0.0 + (5.0 if absf(u) > 0.95 else 0.0)
		outline.append(back + side * u * (hw - (3.0 if absf(u) > 0.95 else 0.0)) + dir * (out - jag - ch * 0.6))
	outline.append(back + side * hw)
	var corners := [back - side * hw, back + side * hw, back + side * hw + dir * out, back - side * hw + dir * out]
	var v3 := func(q: Vector2, y: float) -> Vector3: return Vector3(q.x, y, q.y)
	var B: GeoBuilder = A.P
	# the flat top as a fan from the middle, a little uneven in tone
	var mid := back + dir * out * 0.5
	for k in outline.size():
		var a2: Vector2 = outline[k]
		var b2: Vector2 = outline[(k + 1) % outline.size()]
		B.face([v3.call(mid, top), v3.call(a2, top), v3.call(b2, top)], Vector3.UP, City.finish(City.col(0x7a756e).darkened(0.03 * (k % 3)), "rock"))
	# a crack running across it, parallel to the front
	var cr0 := back + dir * out * 0.4
	for k in 8:
		var a := cr0 - side * hw * 0.8 + side * (1.6 * hw) * k / 8.0 + dir * sin(k * 1.7) * 0.4
		var b := cr0 - side * hw * 0.8 + side * (1.6 * hw) * (k + 1) / 8.0 + dir * sin((k + 1) * 1.7) * 0.4
		B.face([v3.call(a - dir * 0.12, top + 0.02), v3.call(b - dir * 0.12, top + 0.02), v3.call(b + dir * 0.12, top + 0.02), v3.call(a + dir * 0.12, top + 0.02)], Vector3.UP, City.col(0x2a2826))
	# the sheer faces all round (but the back, which is in the hill), banded with ledges
	var foot := -4.0
	for k in outline.size():
		var p0: Vector2 = outline[k]
		var p1: Vector2 = outline[(k + 1) % outline.size()]
		if p0.distance_to(back - side * hw) < 0.1 and p1.distance_to(back + side * hw) < 0.1: continue
		if p1.distance_to(back - side * hw) < 0.1 and p0.distance_to(back + side * hw) < 0.1: continue
		var e2 := (p1 - p0).normalized()
		var n2 := Vector2(e2.y, -e2.x)
		if n2.dot(p0 - mid) < 0: n2 = -n2
		var bands := 12
		for j in bands:
			var y0 := lerpf(foot, top, float(j) / bands)
			var y1 := lerpf(foot, top, float(j + 1) / bands)
			var cj: Color = (stone if j % 3 else dark).darkened(0.04 * ((k + j) % 3))
			B.face([v3.call(p0, y0), v3.call(p1, y0), v3.call(p1, y1), v3.call(p0, y1)], Vector3(n2.x, 0, n2.y), cj)
	col.add_box(minf(corners[0].x, corners[2].x), minf(corners[0].y, corners[2].y), maxf(corners[0].x, corners[2].x), maxf(corners[0].y, corners[2].y), foot, top - 0.35)
	# and you can walk out on it: a deck at the top (inside the ragged edge)
	var d0 := back + dir * (out - 2.8) - side * (hw - 3.4)
	var d1 := back - dir * 1.0 + side * (hw - 3.4)
	decks.append([minf(d0.x, d1.x), minf(d0.y, d1.y), maxf(d0.x, d1.x), maxf(d0.y, d1.y), top])
	_stamp(back.x + dir.x * out * 0.5, back.y + dir.y * out * 0.5, out * 0.75 + hw * 0.5, M_CLEAR)
	# the people out on it: standing near the edge looking out, and one sat with legs over the drop
	var yaw := atan2(dir.x, dir.y)
	for k in 5:
		var q := back + dir * (out - 3.0 - float(k % 2) * 4.0) + side * (k - 2) * 4.5
		Props.seat(Vector3(q.x, top, q.y), yaw + (k - 2) * 0.2, 1)
	var sq := back + dir * (out - 0.15) + side * 2.0
	Props.seat(Vector3(sq.x, top - 0.43, sq.y), yaw, 0)
	_trail(back + dir * 4.0, -dir, 260.0)
	places.append(["Prekestolen", back.x + dir.x * out * 0.5, back.y + dir.y * out * 0.5, 40.0, "Aurlandsfjorden"])

## A tongue of rock pointing out over the drop the way of `dir`.
func _tongue(root_pt: Vector2, dir: Vector2) -> void:
	var y := terrain(root_pt.x, root_pt.y) - 0.6
	var side := Vector2(-dir.y, dir.x)
	var L := 19.0
	var B: GeoBuilder = A.P
	var stone := City.finish(City.col(0x6a6560), "rock")
	var n := 8
	var pts := []
	for k in n + 1:
		var t := float(k) / n
		var w := lerpf(3.2, 1.6, t) * (1.0 + 0.12 * sin(k * 2.1))
		var c := root_pt - dir * 6.0 + dir * (L + 6.0) * t
		var ty := y + t * 1.4                       # rising a little towards the tip
		var th := lerpf(4.0, 1.8, t)
		pts.append([c, w, ty, th])
	for k in n:
		var a: Array = pts[k]
		var b: Array = pts[k + 1]
		var a0: Vector2 = a[0]
		var b0: Vector2 = b[0]
		var aw: float = a[1]
		var bw: float = b[1]
		var ta := Vector3(0, a[2], 0)
		var tb := Vector3(0, b[2], 0)
		var s3 := Vector3(side.x, 0, side.y)
		var al := Vector3(a0.x, 0, a0.y) - s3 * aw
		var ar := Vector3(a0.x, 0, a0.y) + s3 * aw
		var bl := Vector3(b0.x, 0, b0.y) - s3 * bw
		var br := Vector3(b0.x, 0, b0.y) + s3 * bw
		var ua := Vector3(0, float(a[2]) - float(a[3]), 0)
		var ub := Vector3(0, float(b[2]) - float(b[3]), 0)
		B.face([al + ta, ar + ta, br + tb, bl + tb], Vector3.UP, City.finish(City.col(0x7a756e).darkened(0.04 * (k % 2)), "rock"))
		B.face([ar + ua, al + ua, bl + ub, br + ub], Vector3.DOWN, City.finish(City.col(0x4a4644), "rock"))
		B.face([ar + ta, ar + ua, br + ub, br + tb], Vector3(side.x, 0, side.y), stone)
		B.face([al + ua, al + ta, bl + tb, bl + ub], -Vector3(side.x, 0, side.y), stone)
	var tip: Array = pts[n]
	var tc: Vector2 = tip[0]
	var tw: float = tip[1]
	var ty1: float = tip[2]
	var ty0: float = float(tip[2]) - float(tip[3])
	var tl := Vector3(tc.x, 0, tc.y) - Vector3(side.x, 0, side.y) * tw
	var tr := Vector3(tc.x, 0, tc.y) + Vector3(side.x, 0, side.y) * tw
	B.face([tl + Vector3(0, ty1, 0), tr + Vector3(0, ty1, 0), tr + Vector3(0, ty0, 0), tl + Vector3(0, ty0, 0)], Vector3(dir.x, 0, dir.y), stone)
	for k in n:
		var c: Vector2 = pts[k][0]
		var c1: Vector2 = pts[k + 1][0]
		var wd := minf(float(pts[k][1]), float(pts[k + 1][1])) * 0.85
		var yk := (float(pts[k][2]) + float(pts[k + 1][2])) * 0.5
		col.add_circle(c.x, c.y, float(pts[k][1]), float(pts[k][2]) - float(pts[k][3]), yk - 0.35)
		# walkable along its top, out to the tip
		var s2 := Vector2(-dir.y, dir.x) * wd
		var lo := Vector2(minf(minf(c.x, c1.x) - absf(s2.x), c.x - absf(s2.x)), minf(c.y, c1.y) - absf(s2.y))
		var hi := Vector2(maxf(c.x, c1.x) + absf(s2.x), maxf(c.y, c1.y) + absf(s2.y))
		decks.append([lo.x, lo.y, hi.x, hi.y, yk])
	_stamp(root_pt.x + dir.x * 6.0, root_pt.y + dir.y * 6.0, 14.0, M_CLEAR)
	# someone out at the very tip, arms... well, standing proud; a friend taking the picture
	var yaw := atan2(dir.x, dir.y)
	var tq := tc - dir * 1.2
	Props.seat(Vector3(tq.x, ty1, tq.y), yaw + PI, 1)
	var ph := root_pt - dir * 3.0 + side * 3.0
	Props.seat(Vector3(ph.x, terrain(ph.x, ph.y), ph.y), yaw, 1)
	_trail(root_pt - dir * 6.0, -dir, 220.0)
	places.append(["Trollstunga", tc.x, tc.y, 30.0, "Nordfjorden"])

## A hiking trail from `start` down to the nearest road: a worn earth path you can see and walk,
## cairns (varder) with the red T every so often, and hikers on it (Props.TRAILS).
func _trail(start: Vector2, _dir: Vector2, _length: float) -> void:
	# the nearest point on a road (not the forest tracks)
	var goal := Vector2.INF
	var best := 1e9
	for r in roads:
		if r.kind == "track": continue
		var rp: PackedVector2Array = r.pts
		for k in range(1, rp.size()):
			var a: Vector2 = rp[k - 1]
			var ab: Vector2 = rp[k] - a
			var t := clampf((start - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			var q := a + ab * t
			var d := q.distance_to(start)
			if d < best:
				best = d
				goal = q + (start - q).normalized() * (r.w + 1.5)
	if goal == Vector2.INF or best > 1500.0: return
	# wander down towards it, picking each step the way that keeps the slope gentlest
	var pts := PackedVector2Array([start])
	var q := start
	var k := 0
	while q.distance_to(goal) > 7.0 and k < 400:
		var to := (goal - q).normalized()
		var bestd := to
		var bests := 1e9
		var hq := terrain(q.x, q.y)
		for j in 7:
			var dd := to.rotated((j - 3) * 0.28)
			var nq := q + dd * 6.0
			var score := absf(terrain(nq.x, nq.y) - hq) + absf(float(j - 3)) * 0.35
			if mask_at(nq.x, nq.y) & M_ROAD and nq.distance_to(goal) > 10.0: score += 50.0
			if score < bests:
				bests = score
				bestd = dd
		q += bestd * 6.0
		pts.append(q)
		k += 1
	pts.append(goal)
	# the path itself: a strip of trodden earth and stones laid on the ground, a bit narrow
	var earth := City.col(0x6a5a44)
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var n := maxi(1, int(a.distance_to(b) / 1.5))
		var side := (b - a).normalized().orthogonal() * 0.45
		for j in n:
			var p0 := a.lerp(b, float(j) / n)
			var p1 := a.lerp(b, float(j + 1) / n)
			var y0 := ground(p0.x, p0.y) + 0.07
			var y1 := ground(p1.x, p1.y) + 0.07
			var c := earth.darkened(0.08 * ((i + j) % 3))
			A.P.face([Vector3(p0.x - side.x, y0, p0.y - side.y), Vector3(p0.x + side.x, y0, p0.y + side.y),
				Vector3(p1.x + side.x, y1, p1.y + side.y), Vector3(p1.x - side.x, y1, p1.y - side.y)], Vector3.UP, c)
		if i % 4 == 2:
			var cq := a + side * 3.2
			Props.cairn(A.P, Vector3(cq.x, terrain(cq.x, cq.y), cq.y), 1.0 + float(absi(hash(i * 31 + int(a.x))) % 5) / 10.0, int(a.x * 7 + a.y))
	Props.TRAILS.append([pts, Callable(self, "ground")])

## Urnes-style stave church: tiers of tarred shingle roofs and dragon heads on the gables.
func _stave(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.4
	var tar := City.col(0x3a2a1e)
	var tar2 := City.col(0x2a1e16)
	var wood := City.col(0x6a4a30)
	A.WALL.box(p.x - 6, y - 1.5, p.y - 4.5, p.x + 6, y + 0.4, p.y + 4.5, City.col(0x7a7670))
	# the gallery (svalgang) all round, then the nave rising in tiers
	A.WALL.box(p.x - 6, y + 0.4, p.y - 4.5, p.x + 6, y + 2.6, p.y + 4.5, wood)
	A.WALL.gable(p.x - 6, p.y - 4.5, p.x + 6, p.y + 4.5, y + 2.6, 1.0, 0.4, tar, wood, true)
	A.WALL.box(p.x - 4.5, y + 2.6, p.y - 3.2, p.x + 4.5, y + 6.8, p.y + 3.2, wood)
	A.WALL.gable(p.x - 4.5, p.y - 3.2, p.x + 4.5, p.y + 3.2, y + 6.8, 2.6, 0.5, tar, wood, true)
	A.WALL.box(p.x - 2.6, y + 6.8, p.y - 2.2, p.x + 2.6, y + 10.5, p.y + 2.2, wood)
	A.WALL.gable(p.x - 2.6, p.y - 2.2, p.x + 2.6, p.y + 2.2, y + 10.5, 2.2, 0.4, tar2, wood, true)
	A.WALL.box(p.x - 1.0, y + 10.5, p.y - 1.0, p.x + 1.0, y + 13.0, p.y + 1.0, wood)
	A.WALL.pyramid(p.x, p.y, 1.4, y + 13.0, 4.5, tar2)
	# dragon heads curling out from the gable ends
	for sx in [-1.0, 1.0]:
		for lv in [[4.5, 9.4], [2.6, 12.7]]:
			var b := Vector3(p.x + sx * lv[0], lv[1] + y, p.y)
			A._slat(A.P, b, b + Vector3(sx * 1.2, 0.9, 0), 0.12, tar2)
			A._slat(A.P, b + Vector3(sx * 1.2, 0.9, 0), b + Vector3(sx * 1.7, 0.6, 0), 0.1, tar2)
	col.add_box(p.x - 6, p.y - 4.5, p.x + 6, p.y + 4.5, y - 1, y + 13)
	places.append(["Urnes stavkyrkje", p.x, p.y, 35.0, "Sørfjorden"])

func _build_misc() -> void:
	A._begin("Sørfjorden", Rect2(-2100, 400, 300, 200))
	for s in spots:
		if s[0] == "stave": _stave(s[1])
	A._end()

## Waterfalls down the fjord walls: a ribbon that hugs the cliff, streaming in a shader.
func _build_waterfalls() -> void:
	fall_mat = ShaderMaterial.new()
	fall_mat.shader = load("res://shaders/waterfall.gdshader")
	# Systrene: three side by side on the north wall of Sørfjorden; Brudesløret on the south wall;
	# one long fall into Nordfjorden
	var specs := [[-2060.0, -1.0, 3.0, "Systrene"], [-2040.0, -1.0, 2.6, ""], [-2018.0, -1.0, 3.4, ""], [-2420.0, 1.0, 5.0, "Brudesløret"], [-2650.0, -1.0, 4.0, "Storfossen"]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sp in specs:
		var x: float = sp[0]
		var fj: Dictionary = fjords[0] if sp[3] != "Storfossen" else fjords[1]
		# the fjord's centre at this x
		var cz := 0.0
		var pts: PackedVector2Array = fj.pts
		for k in pts.size() - 1:
			if (pts[k].x - x) * (pts[k + 1].x - x) <= 0:
				cz = lerpf(pts[k].y, pts[k + 1].y, (x - pts[k].x) / (pts[k + 1].x - pts[k].x))
		var dir: float = sp[1]
		# walk from the water up the wall until the ground levels out
		var zs := cz
		while terrain(x, zs) < -0.5 and absf(zs - cz) < 400: zs += dir * 1.0
		# climb the wall while it stays steep; stop at the lip, or after 150 m of height
		var ze := zs
		var hi := terrain(x, ze)
		while absf(ze - zs) < 170.0 and hi < 150.0:
			var nh := terrain(x, ze + dir * 4.0)
			if nh - hi < 2.5 and hi > 35.0: break
			hi = nh
			ze += dir * 4.0
		if hi < 35.0: continue
		var w: float = sp[2]
		var n := maxi(4, int(absf(ze - zs) / 2.0))
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for k in n + 1:
			var zz := lerpf(ze, zs - dir * 2.0, float(k) / n)
			var yy := maxf(terrain(x, zz), City.WATER_Y) + 0.9
			var off := -dir * 1.2
			var l := Vector3(x - w / 2, yy, zz + off)
			var r := Vector3(x + w / 2, yy, zz + off)
			if k > 0:
				var v0 := float(k - 1) / n
				var v1 := float(k) / n
				st.set_uv(Vector2(0, v0)); st.add_vertex(prev_l)
				st.set_uv(Vector2(1, v0)); st.add_vertex(prev_r)
				st.set_uv(Vector2(1, v1)); st.add_vertex(r)
				st.set_uv(Vector2(0, v0)); st.add_vertex(prev_l)
				st.set_uv(Vector2(1, v1)); st.add_vertex(r)
				st.set_uv(Vector2(0, v1)); st.add_vertex(l)
			prev_l = l
			prev_r = r
		# spray where it hits the water
		var mist := CPUParticles3D.new()
		mist.position = Vector3(x, City.WATER_Y + 1.0, zs + dir * 1.0)
		mist.amount = 40
		mist.lifetime = 2.5
		mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		mist.emission_box_extents = Vector3(w, 0.5, 1.5)
		mist.direction = Vector3(0, 1, 0)
		mist.spread = 50.0
		mist.initial_velocity_min = 0.8
		mist.initial_velocity_max = 2.0
		mist.gravity = Vector3(0, -0.2, 0)
		mist.scale_amount_min = 1.5
		mist.scale_amount_max = 3.5
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		var mm := StandardMaterial3D.new()
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mm.albedo_color = Color(1, 1, 1, 0.22)
		qm.material = mm
		mist.mesh = qm
		City.vis(mist, 700.0)
		root.add_child(mist)
		if sp[3] != "": places.append([sp[3], x, (zs + ze) / 2, 70.0, "Fjord"])
		waterfalls.append(Vector3(x, hi, ze))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = fall_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## The top of Trollvegen: a viewpoint over the hairpins, cairns over the plateau, Fjellstua.
func _build_pass() -> void:
	A._begin("Fjellet", Rect2(-1700, -800, 400, 650))
	# Utsikten: a steel platform sticking out over the edge
	var vp := Vector2(-1428, -178)
	var vy := terrain(vp.x, vp.y) + 0.3
	var steel := City.col(0x5a5d60)
	A.P.box(vp.x - 2.2, vy, vp.y - 2, vp.x + 2.2, vy + 0.3, vp.y + 16, steel)
	decks.append([vp.x - 2.2, vp.y - 2, vp.x + 2.2, vp.y + 16, vy + 0.3])
	var railc := City.col(0xc8ccd0)
	for sd in [-2.15, 2.15]:
		var zz := vp.y
		while zz <= vp.y + 16.01:
			A.P.box(vp.x + sd - 0.04, vy + 0.3, zz - 0.04, vp.x + sd + 0.04, vy + 1.3, zz + 0.04, railc)
			zz += 2.0
		A.P.box(vp.x + sd - 0.05, vy + 1.25, vp.y, vp.x + sd + 0.05, vy + 1.33, vp.y + 16, railc)
		col.add_box(vp.x + sd - 0.1, vp.y, vp.x + sd + 0.1, vp.y + 16, vy, vy + 1.4)
	A.P.box(vp.x - 2.2, vy + 1.25, vp.y + 15.95, vp.x + 2.2, vy + 1.33, vp.y + 16.05, railc)
	for xx in [-1.1, 0.0, 1.1]:
		A.P.box(vp.x + xx - 0.04, vy + 0.3, vp.y + 15.96, vp.x + xx + 0.04, vy + 1.3, vp.y + 16.04, railc)
	col.add_box(vp.x - 2.2, vp.y + 15.9, vp.x + 2.2, vp.y + 16.1, vy, vy + 1.4)
	for k in 3:
		var q := Vector2(vp.x, vp.y + 4 + k * 5)
		A._slat(A.P, Vector3(q.x, vy, q.y), Vector3(q.x, terrain(q.x, q.y + 8) - 1, q.y + 8), 0.25, steel)
	places.append(["Utsikten", vp.x, vp.y, 40.0, "Trollvegen"])
	places.append(["Trollvegen", -1505, -90, 120.0, "Norge"])
	# cairns (varder) along the plateau road
	var tv: Dictionary = {}
	for r in roads:
		if r.name == "Trollvegen": tv = r
	var pts: PackedVector2Array = tv.pts
	var stone := City.col(0x8a8680)
	for k in range(0, pts.size() - 1, 28):
		var p := pts[k]
		if terrain(p.x, p.y) < 80.0: continue
		var dir := (pts[k + 1] - p).normalized()
		var q := p + dir.orthogonal() * 9.0 * (1.0 if (k / 28) % 2 == 0 else -1.0)
		var qy := terrain(q.x, q.y)
		for lv in 4:
			var r := 0.9 - lv * 0.2
			A.P.box(q.x - r, qy + lv * 0.45 - 0.2, q.y - r * 0.8, q.x + r, qy + lv * 0.45 + 0.3, q.y + r * 0.8, stone.darkened(lv * 0.06))
		col.add_circle(q.x, q.y, 0.9, qy - 1, qy + 2)
	# snow patches that hang on through summer, on the plateau's shady sides
	for k in 30:
		var p := Vector2(-1680 + R.next() * 360, -720 + R.next() * 520)
		var h := terrain(p.x, p.y)
		if h < 86.0 or mask_at(p.x, p.y) & M_CLEAR or not lake_at(p.x, p.y).is_empty(): continue
		var rr := 2.5 + R.next() * 5.0
		var segs := 14
		for s in segs:
			var a0 := TAU * s / segs
			var a1 := TAU * (s + 1) / segs
			var r0 := rr * (0.75 + 0.15 * sin(a0 * 3.0 + k) + 0.1 * sin(a0 * 5.0 + 2.0 * k))
			var r1 := rr * (0.75 + 0.15 * sin(a1 * 3.0 + k) + 0.1 * sin(a1 * 5.0 + 2.0 * k))
			var q0 := p + Vector2(cos(a0), sin(a0)) * r0 * Vector2(1.6, 1.0)
			var q1 := p + Vector2(cos(a1), sin(a1)) * r1 * Vector2(1.6, 1.0)
			A.DEC.face([Vector3(p.x, terrain(p.x, p.y) + 0.2, p.y), Vector3(q0.x, terrain(q0.x, q0.y) + 0.12, q0.y), Vector3(q1.x, terrain(q1.x, q1.y) + 0.12, q1.y)], Vector3.UP, City.col(0xe4ecf0))
	for s in spots:
		var p: Vector2 = s[1]
		if p.y > -150 or p.y < -800: continue
		match s[0]:
			"lodge": _lodge(p)
			"house": _spot_house(s)
	places.append(["Fjellet", -1520, -480, 260.0, "Trollvegen"])
	_sign(Vector2(-1500, -230), "FJELLSTUA  1", Color("1d4f9c"), 0.0)
	_sign(Vector2(-1338, -1108), "REINVIK  ←    FINLAND  E8  →", Color("1d6a3a"), PI / 2)
	A._end()

func _lodge(p: Vector2) -> void:
	var y := terrain(p.x, p.y) + 0.4
	var logs := City.col(0x6a3a28)
	var turf := City.col(0x5a7a3a)
	A.WALL.box(p.x - 4.5, y - 1.5, p.y - 9, p.x + 4.5, y + 5.4, p.y + 9, logs)
	A.WALL.gable(p.x - 4.5, p.y - 9, p.x + 4.5, p.y + 9, y + 5.4, 3.0, 0.5, turf, logs, false)
	for k in 5:
		A._window(Vector3(p.x + 4.5, y + 1.6, p.y - 7 + k * 3.5), Vector3(1, 0, 0), 0.9, 1.1, 0.9, City.col(0xf4f2ec))
		A._window(Vector3(p.x + 4.5, y + 4.0, p.y - 7 + k * 3.5), Vector3(1, 0, 0), 0.9, 1.0, 0.7, City.col(0xf4f2ec))
	A.P.box(p.x + 4.5, y - 0.2, p.y - 3, p.x + 7.5, y + 0.2, p.y + 3, City.col(0x8a6a4a))
	col.add_box(p.x - 4.5, p.y - 9, p.x + 4.5, p.y + 9, y - 1, y + 9)
	_flag_no(p.x + 8, p.y + 6, terrain(p.x + 8, p.y + 6))
	A._label("FJELLSTUA", Vector3(p.x + 4.6, y + 6.2, p.y), 1.2, Color("f4f2ec"), PI / 2, 4)
	places.append(["Fjellstua", p.x, p.y, 35.0, "Fjellet"])

# ---------- Reinvik ----------
## A rorbu: a red fisherman's cabin standing on posts half out over the water.
func _rorbu(shore: Vector2, dir: Vector2) -> void:
	var c := shore + dir * 2.5
	var y := 1.4
	var red := City.col(0x9b2a1f)
	var white := City.col(0xf4f2ec)
	var along_x := absf(dir.y) > 0.5
	var hx := 4.0 if along_x else 3.0
	var hz := 3.0 if along_x else 4.0
	for px in [-hx + 0.3, 0.0, hx - 0.3]:
		for pz in [-hz + 0.3, hz - 0.3]:
			A.P.box(c.x + px - 0.15, -5.0, c.y + pz - 0.15, c.x + px + 0.15, y, c.y + pz + 0.15, City.col(0x4a3a2c))
	A.WALL.box(c.x - hx, y, c.y - hz, c.x + hx, y + 2.8, c.y + hz, red)
	A.WALL.gable(c.x - hx, c.y - hz, c.x + hx, c.y + hz, y + 2.8, 2.2, 0.35, City.col(0x2b2d30), red, along_x)
	for cx in [-hx, hx]:
		for cz in [-hz, hz]:
			A.WALL.box(c.x + cx - 0.1, y, c.y + cz - 0.1, c.x + cx + 0.1, y + 2.8, c.y + cz + 0.1, white)
	var face := c + dir * ((hz if along_x else hx) + 0.01)
	A._window(Vector3(face.x, y + 1.5, face.y), Vector3(dir.x, 0, dir.y), 0.9, 1.0, 1.0 if R.next() < 0.6 else 0.0, white)
	# a little deck in front, out over the water
	var dk := c + dir * ((hz if along_x else hx) + 1.5)
	var dhx := hx if along_x else 1.5
	var dhz := 1.5 if along_x else hz
	A.P.box(dk.x - dhx, y - 0.15, dk.y - dhz, dk.x + dhx, y, dk.y + dhz, City.col(0x8a6a4a))
	decks.append([dk.x - dhx, dk.y - dhz, dk.x + dhx, dk.y + dhz, y])
	col.add_box(c.x - hx, c.y - hz, c.x + hx, c.y + hz, y - 6, y + 5)

## Hjell: the A-frame racks where the cod hangs to dry into stockfish.
func _hjell(p: Vector2, along_x: bool, L: float) -> void:
	var y := terrain(p.x, p.y)
	var wood := City.col(0x7a6650)
	var fish := City.col(0x9a8a70)
	var ax := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var sx := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var c := Vector3(p.x, y, p.y)
	var n := int(L / 3.0)
	for k in n + 1:
		var b := c + ax * (k * 3.0 - L / 2)
		A._slat(A.P, b - sx * 1.4, b + Vector3(0, 3.6, 0), 0.07, wood)
		A._slat(A.P, b + sx * 1.4, b + Vector3(0, 3.6, 0), 0.07, wood)
	for hh in [2.2, 3.0]:
		for sd in [-1.0, 1.0]:
			var off: Vector3 = sx * sd * (1.4 * (1.0 - hh / 3.6))
			A._slat(A.P, c - ax * L / 2 + Vector3(0, hh, 0) + off, c + ax * L / 2 + Vector3(0, hh, 0) + off, 0.04, wood)
			var f := 0.0
			while f < L - 0.4:
				var fp: Vector3 = c - ax * L / 2 + ax * (f + 0.3) + Vector3(0, hh, 0) + off
				A.P.box(fp.x - 0.06, fp.y - 0.75, fp.z - 0.06, fp.x + 0.06, fp.y, fp.z + 0.06, fish.darkened(R.next() * 0.25))
				f += 0.35
	col.add_box(p.x - (L / 2 if along_x else 1.4), p.y - (1.4 if along_x else L / 2), p.x + (L / 2 if along_x else 1.4), p.y + (1.4 if along_x else L / 2), y - 1, y + 3.6)

func _build_reinvik() -> void:
	A._begin("Reinvik", Rect2(-2450, -1420, 450, 300))
	# rorbuer along the shore west of the road's end
	var k := 0
	var x := -2300.0
	while x < -2110.0:
		var shore := _shore_from(Vector2(x, -1262), Vector2(0, 1))
		if shore.y > -1262.0 + 4.0 and shore.y < -1150.0 and terrain(shore.x, shore.y - 6) > 0.4:
			_rorbu(shore, Vector2(0, 1))
			k += 1
		x += 13.0 + R.next() * 8.0
	# a quay with fishing boats
	var q := _shore_from(Vector2(-2090, -1262), Vector2(0, 1))
	A.P.box(q.x - 12, -4.0, q.y - 1, q.x + 12, 1.1, q.y + 10, City.col(0x8a8680))
	decks.append([q.x - 12, q.y - 1, q.x + 12, q.y + 10, 1.1])
	for bx in [-7.0, 6.0]:
		var hull := Boat.hull_mesh(11.0, 3.6, 1.8, City.hexc(0xf2f2ee) if bx < 0 else City.hexc(0x2a5a8a), City.hexc(0xb02a20), City.hexc(0x9a8a70))
		var mi := MeshInstance3D.new()
		mi.mesh = hull
		mi.position = Vector3(q.x + bx, City.WATER_Y + 0.1, q.y + 16)
		A.cur.add_child(mi)
		A.WALL.box(q.x + bx - 1.1, City.WATER_Y + 1.4, q.y + 16.5, q.x + bx + 1.1, City.WATER_Y + 3.6, q.y + 18.5, City.col(0xf2f2ee))
		A.WIN.box(q.x + bx - 1.12, City.WATER_Y + 2.6, q.y + 16.48, q.x + bx + 1.12, City.WATER_Y + 3.3, q.y + 18.52, Color(City.col(0x2e3a46), 1.0))
	# drying racks up on the rocks east of the village
	for hp in [Vector2(-2060, -1300), Vector2(-2040, -1320), Vector2(-2075, -1335)]:
		if terrain(hp.x, hp.y) > 1.0: _hjell(hp, true, 15.0)
	for s in spots:
		var p: Vector2 = s[1]
		if p.x < -2450 or p.x > -2000 or p.y < -1450 or p.y > -1150: continue
		match s[0]:
			"house": _spot_house(s)
			"church": _church_no(p, s[4])
	places.append(["Reinvik", -2200, -1270, 170.0, "Nordfjorden"])
	parked.append([-2180.0, -1262.0, PI / 2])
	A._end()
	print("  reinvik: %d rorbuer" % k)

# ---------- Sápmi ----------
## A lavvu: the Sámi tent, canvas round a cone of poles that stick out at the top.
func _lavvu(p: Vector2, r: float) -> void:
	var y := terrain(p.x, p.y)
	var canvas := City.col(0x8a7e6a).lerp(City.col(0x6a6658), R.next())
	var pole := City.col(0x5a4634)
	var h := r * 1.9
	var segs := 10
	var top := Vector3(p.x, y + h, p.y)
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var b0 := Vector3(p.x + cos(a0) * r, y, p.y + sin(a0) * r)
		var b1 := Vector3(p.x + cos(a1) * r, y, p.y + sin(a1) * r)
		var m0 := b0.lerp(top, 0.82)
		var m1 := b1.lerp(top, 0.82)
		A.WALL.face([b0, b1, m1, m0], (Vector3(cos(a0 + PI / segs), 0.5, sin(a0 + PI / segs))).normalized(), canvas)
		if k % 2 == 0:
			A._slat(A.P, b0.lerp(top, 0.7), top + (top - b0).normalized() * 1.2, 0.05, pole)
	# the door flap, darker
	var d0 := Vector3(p.x + r, y, p.y - 0.5)
	A.P.face([d0, d0 + Vector3(0, 0, 1.0), Vector3(p.x + r * 0.55, y + 1.6, p.y + 0.5), Vector3(p.x + r * 0.55, y + 1.6, p.y - 0.5)], Vector3(1, 0.4, 0), City.col(0x4a3a2c))
	col.add_circle(p.x, p.y, r, y - 1, y + h)

## Reindeer: grey-brown body, pale neck, legs, and a rack of antlers.
func _reindeer(p: Vector2, yaw: float) -> void:
	var y := terrain(p.x, p.y)
	var body := City.col(0x6a5e52).lerp(City.col(0x8a7e72), R.next())
	var pale := City.col(0xd8d0c4)
	var dark := City.col(0x3a3430)
	var f := Vector3(cos(yaw), 0, sin(yaw))
	var s := Vector3(-f.z, 0, f.x)
	var c := Vector3(p.x, y + 1.0, p.y)
	A._slat(A.P, c - f * 0.65, c + f * 0.65, 0.3, body)
	A._slat(A.P, c + f * 0.5 + Vector3(0, -0.05, 0), c + f * 0.95 + Vector3(0, 0.55, 0), 0.17, pale)
	A._slat(A.P, c + f * 0.95 + Vector3(0, 0.55, 0), c + f * 1.35 + Vector3(0, 0.45, 0), 0.12, body)
	for lo in [[0.5, 0.18], [0.5, -0.18], [-0.5, 0.18], [-0.5, -0.18]]:
		var lp: Vector3 = c + f * lo[0] + s * lo[1]
		A._slat(A.P, lp, Vector3(lp.x, y, lp.z), 0.06, dark)
	var hb := c + f * 0.95 + Vector3(0, 0.7, 0)
	for sd in [-1.0, 1.0]:
		var a1: Vector3 = hb + s * sd * 0.25 + Vector3(0, 0.55, 0) - f * 0.2
		var a2: Vector3 = a1 + s * sd * 0.2 + Vector3(0, 0.45, 0) + f * 0.15
		A._slat(A.P, hb, a1, 0.025, pale)
		A._slat(A.P, a1, a2, 0.02, pale)
		A._slat(A.P, a1, a1 + f * 0.3 + Vector3(0, 0.15, 0), 0.02, pale)

func _snowmobile(p: Vector2, yaw: float, colr: Color) -> void:
	var y := terrain(p.x, p.y)
	var f := Vector3(cos(yaw), 0, sin(yaw))
	var s := Vector3(-f.z, 0, f.x)
	var c := Vector3(p.x, y, p.y)
	var black := City.col(0x1e1e20)
	A._slat(A.P, c - f * 1.3 + Vector3(0, 0.3, 0), c + f * 0.6 + Vector3(0, 0.3, 0), 0.38, black)
	A._slat(A.P, c + f * 0.2 + Vector3(0, 0.6, 0), c + f * 1.1 + Vector3(0, 0.55, 0), 0.4, colr)
	A._slat(A.P, c - f * 1.0 + Vector3(0, 0.75, 0), c + f * 0.1 + Vector3(0, 0.8, 0), 0.25, black)
	for sd in [-1.0, 1.0]:
		A._slat(A.P, c + f * 0.8 + s * sd * 0.45 + Vector3(0, 0.05, 0), c + f * 1.6 + s * sd * 0.45 + Vector3(0, 0.2, 0), 0.06, black)
	A.WIN.face([c + f * 0.95 + Vector3(0, 0.85, 0) - s * 0.35, c + f * 0.95 + Vector3(0, 0.85, 0) + s * 0.35, c + f * 0.85 + Vector3(0, 1.3, 0) + s * 0.3, c + f * 0.85 + Vector3(0, 1.3, 0) - s * 0.3], f, Color(City.col(0x9ab0bc), 0.0))
	col.add_circle(p.x, p.y, 1.0, y - 1, y + 1.2)

func _build_siida() -> void:
	var camp: Variant = null
	for s in spots:
		if s[0] == "siida": camp = s[1]
	if camp == null: camp = Vector2(-1780, -1990)
	var c: Vector2 = camp
	A._begin("Sieiddevárri", Rect2(c.x - 100, c.y - 100, 200, 200))
	_lavvu(c + Vector2(-8, -6), 3.2)
	_lavvu(c + Vector2(6, -10), 2.8)
	_lavvu(c + Vector2(-2, 9), 3.6)
	# the gamme: a turf hut, a low mound with a wooden door
	var g := c + Vector2(18, 6)
	var gy := terrain(g.x, g.y)
	var turf := City.col(0xc8ccc8)
	for lv in 5:
		var r := 4.0 * cos(lv * 0.3)
		A.WALL.box(g.x - r, gy + lv * 0.5 - 0.5, g.y - r * 0.8, g.x + r, gy + lv * 0.5, g.y + r * 0.8, turf.darkened(lv * 0.03))
	A.P.box(g.x - 0.6, gy, g.y + 3.1, g.x + 0.6, gy + 1.6, g.y + 3.3, City.col(0x5a4634))
	col.add_box(g.x - 4, g.y - 3.2, g.x + 4, g.y + 3.2, gy - 1, gy + 2.5)
	# a corral of poles and a herd of reindeer
	var rc := c + Vector2(-34, 18)
	var segs := 28
	var rr := 20.0
	var prev := Vector2.ZERO
	for k in segs + 1:
		var a := TAU * k / segs
		var q := rc + Vector2(cos(a), sin(a)) * rr
		var qy := terrain(q.x, q.y)
		A.P.box(q.x - 0.06, qy - 0.2, q.y - 0.06, q.x + 0.06, qy + 1.5, q.y + 0.06, City.col(0x6a5644))
		if k > 0 and k != 7:
			A._slat(A.P, Vector3(prev.x, terrain(prev.x, prev.y) + 1.2, prev.y), Vector3(q.x, qy + 1.2, q.y), 0.04, City.col(0x7a6650))
			A._slat(A.P, Vector3(prev.x, terrain(prev.x, prev.y) + 0.6, prev.y), Vector3(q.x, qy + 0.6, q.y), 0.04, City.col(0x7a6650))
			col.add_box(minf(prev.x, q.x) - 0.1, minf(prev.y, q.y) - 0.1, maxf(prev.x, q.x) + 0.1, maxf(prev.y, q.y) + 0.1, qy - 1, qy + 1.5)
		prev = q
	for k in 22:
		var a := R.next() * TAU
		var q := rc + Vector2(cos(a), sin(a)) * sqrt(R.next()) * (rr - 3)
		_reindeer(q, R.next() * TAU)
	for k in 14:
		var q := c + Vector2(R.next() * 240 - 120, R.next() * 240 - 120)
		if terrain(q.x, q.y) < 1.0 or not lake_at(q.x, q.y).is_empty(): continue
		_reindeer(q, R.next() * TAU)
	# snowmobiles, a sled, firewood, and a fire
	_snowmobile(c + Vector2(15, -14), 0.2, City.col(0x1a5ab8))
	# the red one is real: ride it (main puts a Snowmobile here)
	var sp := c + Vector2(10, -20)
	sled_spawn = Transform3D(Basis(Vector3.UP, -2.6), Vector3(sp.x, terrain(sp.x, sp.y), sp.y))
	var sl := c + Vector2(4, -20)
	var sly := terrain(sl.x, sl.y)
	A.P.box(sl.x - 1.6, sly + 0.25, sl.y - 0.5, sl.x + 1.6, sly + 0.55, sl.y + 0.5, City.col(0x8a6a4a))
	A.P.box(sl.x - 1.8, sly, sl.y - 0.55, sl.x + 1.8, sly + 0.08, sl.y - 0.45, City.col(0x3a2a20))
	A.P.box(sl.x - 1.8, sly, sl.y + 0.45, sl.x + 1.8, sly + 0.08, sl.y + 0.55, City.col(0x3a2a20))
	var fp := c + Vector2(0, -1)
	var fy := terrain(fp.x, fp.y)
	for k in 6:
		var a := TAU * k / 6
		A.P.box(fp.x + cos(a) * 1.0 - 0.18, fy, fp.y + sin(a) * 1.0 - 0.18, fp.x + cos(a) * 1.0 + 0.18, fy + 0.3, fp.y + sin(a) * 1.0 + 0.18, City.col(0x6a6660))
	A.WIN.box(fp.x - 0.35, fy, fp.y - 0.35, fp.x + 0.35, fy + 0.5, fp.y + 0.35, Color(City.col(0xff8a20), 1.0))
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.6, 0.25)
	fire.omni_range = 16.0
	fire.light_energy = 1.0
	fire.position = Vector3(fp.x, fy + 1.2, fp.y)
	A.cur.add_child(fire)
	fire_lights.append(fire)
	# the Sámi flag on a pole
	var fl := c + Vector2(-14, -16)
	var fly := terrain(fl.x, fl.y)
	A.P.box(fl.x - 0.06, fly, fl.y - 0.06, fl.x + 0.06, fly + 7.0, fl.y + 0.06, City.col(0xe8e8e4))
	var stripes := [0xd52b1e, 0x007229, 0xffce00, 0x0035ad]
	var fx := fl.x + 0.08
	var widths := [0.45, 0.15, 0.15, 0.85]
	var xx := fx
	for k in 4:
		A.P.box(xx, fly + 5.9, fl.y - 0.01, xx + widths[k], fly + 6.9, fl.y + 0.01, City.col(stripes[k]))
		xx += widths[k]
	A.P.box(fx + 0.3, fly + 6.1, fl.y - 0.02, fx + 0.6, fly + 6.7, fl.y + 0.02, City.col(0x0035ad))
	A.P.box(fx + 0.6, fly + 6.1, fl.y - 0.02, fx + 0.9, fly + 6.7, fl.y + 0.02, City.col(0xd52b1e))
	places.append(["Sieiddevárri", c.x, c.y, 90.0, "Sápmi"])
	A._end()

class_name Archipelago
extends RefCounted
## The summer archipelago east of the city, Stockholm-style, smaller than life:
##   Stadsholmen    old town on an island: stucco houses in narrow lanes, the palace, a church
##   Lustgården     park island: lawns and oaks, villas, a museum, the Gröna Ängen funfair
##   middle islands granite and pine, red cabins, the harbour village of Ytterholm
##   Rödholmen      red cabins with white corners, jetties, flagpoles, a sauna
##   outer skerries bare rock, sea marks and the Fyrskär lighthouse
## Bridges join the city, Stadsholmen and Lustgården. The ferry M/S Tärnan calls at five jetties.
##
## Chunk-ready: every island is generated from its own description and built into its own Node3D
## (see `chunks`), so the whole region can later be streamed in and out by distance.

const LIT_SHADER := preload("res://shaders/lit_window.gdshader")
const CITY_SHADER := preload("res://shaders/city.gdshader")

const X0 := 400.0
const X1 := 2600.0
const Z0 := -335.0
const Z1 := 1150.0
const DECK_Y := City.WATER_Y + 0.9      # jetty decks
const PLAT_OLD := 2.4                   # Stadsholmen street level
const CELL := 100.0

var col: CityCollision
var root: Node3D
var R := Rng.new(9182)
var n_rock := FastNoiseLite.new()
var n_low := FastNoiseLite.new()

var summer := preload("res://scripts/summer_isles.gd").new()
var islands: Array = []      # {name, c: Vector2, rx, rz, rot, h, plat, rough, kind, seed}
var grid := {}               # cell key -> island indices
var jetties: Array = []      # [x0, z0, x1, z1, y]
var bridges: Array = []      # {a: Vector2, b: Vector2, hw, ya, yb, arch}
var places: Array = []       # [name, x, z, radius, subtitle]
var chunks: Array = []       # {name, rect: Rect2, node: Node3D}
var parked: Array = []
var stops: Array = []        # ferry stops {name, p: Vector2, yaw, gang: Vector2, sign: Label3D}
var route: Array = []        # ferry route points {p: Vector2, stop: int (-1 if not a stop)}
var speedboat_spawn := Transform3D()
var fuel_dock := Vector2.ZERO
var window_mats: Array = []
var spinners: Array = []     # [node, axis, speed]
var drop_ring: Node3D
var lighthouse_lamp: MeshInstance3D
var lighthouse_light: OmniLight3D

# per-chunk builders, swapped while a chunk is being built
var P: GeoBuilder
var WALL: GeoBuilder
var WIN: GeoBuilder
var DEC: GeoBuilder
var trees: Array = []        # [kind, Vector3 pos, scale, Color]
var cur: Node3D

var foliage: ArrayMesh
var trunk: ArrayMesh
var foliage_far: ArrayMesh
var rock_mat: ShaderMaterial
var tree_mat: StandardMaterial3D
const TREE_NEAR := 300.0     # full crowns this close, single blobs beyond
const TREE_FAR := 1000.0
const MODEL_NEAR := 240.0    # the detailed (Quaternius) trees this close, the old blobs beyond
const FLORA_ON := true       # the painted card trees (Flora) instead of the Quaternius models
var flora_near := {}         # "kind#variant" -> [[xform, tint]] for the chunk being planted
var flora_far := {}          # kind -> [[xform, tint]]
var extra_flora := []        # [kind, pos, height, yaw] planted without the shared random stream
## Which models stand in for which of the planter's kinds: [paths, height in metres at scale 1]
const MODELS := {
	"spruce": [["nature/PineTree_2.fbx", "nature/PineTree_4.fbx", "nature/PineTree_1.fbx"], 12.5, Color(0.42, 0.56, 0.45)],
	"pine": [["nature/PineTree_4.fbx", "nature/PineTree_2.fbx"], 13.0, Color(0.52, 0.62, 0.48)],
	"birch": [["nature/BirchTree_1.fbx", "nature/BirchTree_2.fbx", "nature/BirchTree_4.fbx"], 9.5, Color(1.0, 1.04, 0.95)],
	"oak": [["nature/CommonTree_1.fbx", "nature/CommonTree_2.fbx", "nature/CommonTree_3.fbx"], 10.0, Color(0.95, 1.0, 0.92)],
	"willow": [["nature/Willow_1.fbx", "nature/Willow_2.fbx"], 7.0, Color(1.0, 1.05, 0.95)],
	"apple": [["nature/CommonTree_3.fbx"], 5.5, Color(1.0, 1.05, 0.9)],
	"shrub": [["nature/Bush_1.fbx", "nature/Bush_2.fbx", "nature/BushBerries_1.fbx"], 1.0, Color(0.85, 0.9, 0.85)],
	"boulder": [["nature/Rock_1.fbx", "nature/Rock_3.fbx", "nature/Rock_Moss_2.fbx", "nature/Rock_Moss_5.fbx"], 1.3, Color(1, 1, 1)],
	"log": [["nature/WoodLog_Moss.fbx"], 0.7, Color(0.8, 0.78, 0.72)],     # a fallen trunk on the forest floor
	"stump": [["nature/TreeStump_Moss.fbx"], 0.8, Color(0.8, 0.78, 0.72)],
}

func _init(parent: Node3D, collision: CityCollision) -> void:
	root = parent
	col = collision
	n_rock.seed = 77; n_rock.frequency = 0.045; n_rock.fractal_octaves = 3
	n_low.seed = 78; n_low.frequency = 0.008; n_low.fractal_octaves = 2

func _c(hex: int) -> Color: return City.col(hex)

# ---------- island descriptions ----------
func _isl(name: String, c: Vector2, rx: float, rz: float, h: float, kind: String, plat := NAN, rot := 0.0, rough := 0.35) -> Dictionary:
	var d := {"name": name, "c": c, "rx": rx, "rz": rz, "h": h, "kind": kind, "plat": plat, "rot": rot, "rough": rough, "seed": R.next() * 10.0}
	islands.append(d)
	return d

func _layout() -> void:
	_isl("Stadsholmen", Vector2(600, -95), 150, 120, 6.0, "oldtown", PLAT_OLD, 0.0, 0.1)
	_isl("Lustgården", Vector2(985, 165), 235, 170, 16.0, "park", NAN, -0.08, 0.25)
	_isl("Granö", Vector2(1260, -175), 110, 95, 15.0, "forest", NAN, 0.3)
	_isl("Tallholmen", Vector2(1300, 410), 90, 75, 12.0, "forest", NAN, 0.8)
	_isl("Ytterholm", Vector2(1600, 150), 190, 150, 2.2, "village", 2.2, 0.0, 0.2)
	_isl("Ytterholm berget", Vector2(1700, 120), 95, 85, 13.0, "forest", NAN, 0.4)
	_isl("Rödholmen", Vector2(1985, 380), 130, 90, 9.0, "cabins", NAN, 0.15, 0.25)
	_isl("Fyrskär", Vector2(2450, 150), 40, 30, 5.0, "rock", NAN, 0.5, 0.5)
	for f in [[Vector2(1460, -255), 60, 48], [Vector2(1430, 660), 70, 55], [Vector2(1760, -190), 55, 45], [Vector2(1180, 760), 80, 60],
			[Vector2(1860, 580), 65, 52], [Vector2(1560, 860), 85, 60], [Vector2(2050, -120), 70, 55], [Vector2(2150, 720), 75, 55]]:
		_isl("", f[0], f[1], f[2], 9.0 + R.next() * 6, "forest", NAN, R.next() * 3.0)
	_isl("", Vector2(2120, 380), 45, 35, 6.0, "cabins", NAN, 0.3, 0.3)
	_isl("", Vector2(1160, 520), 42, 30, 7.0, "cabins", NAN, 1.1, 0.3)
	_index()
	_ferry_route()
	# outer skerries and islets, kept clear of the ferry route
	var tries := 0
	var made := 0
	while made < 46 and tries < 2000:
		tries += 1
		var x := 1250.0 + R.next() * 1330.0
		var z := -300.0 + R.next() * 1420.0
		var r := 8.0 + R.next() * R.next() * 42.0 + (x - 1250.0) * -0.004
		r = maxf(8.0, r)
		var p := Vector2(x, z)
		if _route_dist(p) < r * 1.5 + 40.0: continue
		var ok := true
		for isl in islands:
			if p.distance_to(isl.c) < r * 1.3 + maxf(isl.rx, isl.rz) * 1.3 + 15:
				ok = false
				break
		if not ok: continue
		var kind := "rock" if x > 1900 or R.next() < 0.5 else "forest"
		_isl("", p, r, r * (0.6 + R.next() * 0.4), 2.5 + r * 0.12 + R.next() * 3.0, kind, NAN, R.next() * 3.0, 0.5)
		made += 1
	summer.layout(self)
	print("  ferry route: %d points, %d stops" % [route.size(), stops.size()])

func _index() -> void:
	grid.clear()
	for i in islands.size():
		var isl: Dictionary = islands[i]
		var m: float = maxf(isl.rx, isl.rz) * 1.45
		for cj in range(int(floor((isl.c.y - m) / CELL)), int(floor((isl.c.y + m) / CELL)) + 1):
			for ci in range(int(floor((isl.c.x - m) / CELL)), int(floor((isl.c.x + m) / CELL)) + 1):
				var k := cj * 10000 + ci
				if not grid.has(k): grid[k] = []
				grid[k].append(i)

## Is this point too shallow or too close to land for the ferry? (city island, the north and the islands)
func _shallow(p: Vector2) -> bool:
	if p.x > City.XMIN - 30 and p.x < City.XMAX + 30 and p.y > City.ZMIN - 30 and p.y < City.ZMAX + 30: return true
	if City.north and City.north.contains(p.x, p.y) and City.north.terrain(p.x, p.y) > -2.6: return true
	return terrain(p.x, p.y) > -2.6

func _clear_line(a: Vector2, b: Vector2, margin: float) -> bool:
	var d := b - a
	var L := d.length()
	if L < 0.1: return true
	var n := Vector2(-d.y, d.x) / L
	var k := 0.0
	while k <= L:
		var p := a + d * (k / L)
		for o in [0.0, margin, -margin]:
			if _shallow(p + n * o): return false
		k += 4.0
	# keep well clear of the bridges
	for br in bridges:
		for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
			if _seg_dist(br.a.lerp(br.b, t), a, b) < 30.0: return false
	return true

## A path from a to b that stays in open water: straight when clear, otherwise A* over a
## 20 m grid of navigable cells, then shortened by skipping any waypoint we can see past.
const NAV := 20.0
var _nav_free := PackedByteArray()
var _nav_w := 0
var _nav_h := 0

func _nav_build() -> void:
	_nav_w = int((X1 - X0 + 400) / NAV); _nav_h = int((Z1 - Z0 + 200) / NAV)
	_nav_free.resize(_nav_w * _nav_h)
	for j in _nav_h:
		for i in _nav_w:
			var p := _nav_p(i, j)
			var ok := true
			for o in [Vector2.ZERO, Vector2(14, 0), Vector2(-14, 0), Vector2(0, 14), Vector2(0, -14), Vector2(10, 10), Vector2(-10, 10), Vector2(10, -10), Vector2(-10, -10)]:
				if _shallow(p + o): ok = false; break
			if ok:
				for br in bridges:
					if _seg_dist(p, br.a, br.b) < 30.0: ok = false; break
			_nav_free[j * _nav_w + i] = 1 if ok else 0

func _nav_p(i: int, j: int) -> Vector2:
	return Vector2(X0 - 200 + (i + 0.5) * NAV, Z0 - 100 + (j + 0.5) * NAV)

func _nav_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x - X0 + 200) / NAV), 0, _nav_w - 1), clampi(int((p.y - Z0 + 100) / NAV), 0, _nav_h - 1))

func _nearest_free(c: Vector2i) -> Vector2i:
	for r in 6:
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				var q := c + Vector2i(di, dj)
				if q.x >= 0 and q.y >= 0 and q.x < _nav_w and q.y < _nav_h and _nav_free[q.y * _nav_w + q.x] == 1: return q
	return c

func _path_to(a: Vector2, b: Vector2) -> Array:
	if _clear_line(a, b, 14.0): return []
	if _nav_free.is_empty(): _nav_build()
	var s := _nearest_free(_nav_cell(a))
	var g := _nearest_free(_nav_cell(b))
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, _nav_w, _nav_h)
	astar.cell_size = Vector2(NAV, NAV)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for j in _nav_h:
		for i in _nav_w:
			if _nav_free[j * _nav_w + i] == 0: astar.set_point_solid(Vector2i(i, j))
	astar.set_point_solid(s, false); astar.set_point_solid(g, false)
	var cells := astar.get_id_path(s, g)
	if cells.is_empty():
		push_warning("ferry route: no water path %s -> %s" % [a, b])
		return []
	var pts := [a]
	for c in cells: pts.append(_nav_p(c.x, c.y))
	pts.append(b)
	# string-pull: from each kept point jump to the furthest one in clear sight
	var out := []
	var k := 0
	while k < pts.size() - 1:
		var far := k + 1
		for m in range(pts.size() - 1, k + 1, -1):
			if _clear_line(pts[k], pts[m], 12.0): far = m; break
		if far < pts.size() - 1: out.append(pts[far])
		k = far
	return out

func _ferry_route() -> void:
	# each stop: from the island's centre walk in `dir` to the shore; a long jetty goes out from there
	# and the ferry lies alongside its T-head, parallel to the shore.
	var defs := [["Stadsholmen", Vector2(1, 0)], ["Lustgården", Vector2(0, -1)], ["Granö", Vector2(0, 1)], ["Ytterholm", Vector2(-1, 0)], ["Rödholmen", Vector2(-1, 0)]]
	for d in defs:
		var isl: Dictionary = {}
		for i in islands:
			if i.name == d[0]: isl = i
		var dir: Vector2 = d[1]
		var shore := _shore_from(isl.c, dir)
		var axis := Vector2(-dir.y, dir.x)
		var length := 30.0
		while length < 70.0:
			var centre: Vector2 = shore + dir * (length + 5.2)
			var ok := true
			for k in range(-22, 23, 4):
				for o in [-9.0, 0.0, 9.0]:
					if _shallow(centre + axis * k + dir * o): ok = false
			if ok: break
			length += 4.0
		var head: Vector2 = shore + dir * length
		var c2: Vector2 = head + dir * 5.2
		stops.append({"name": d[0], "shore": shore, "dir": dir, "len": length, "p": c2, "yaw": atan2(axis.x, axis.y), "gang": head, "axis": axis})
	# order the approach so the ferry passes each jetty straight through, never reversing at it
	var pts := []
	var n := stops.size()
	for i in n:
		var s: Dictionary = stops[i]
		var prev: Vector2 = stops[i - 1].p if i > 0 else s.p - s.axis * 100.0
		var ax: Vector2 = s.axis if (s.p - prev).dot(s.axis) > 0 else -s.axis
		s["in"] = s.p - ax * 90.0 + s.dir * 22.0
		s["out"] = s.p + ax * 90.0 + s.dir * 22.0
	# forward leg A..E, a turning loop out at sea, the return leg E..A calling again, a loop at A
	var seq := []
	for i in n:
		var s: Dictionary = stops[i]
		seq.append({"p": s["in"], "stop": -1}); seq.append({"p": s.p, "stop": i}); seq.append({"p": s["out"], "stop": -1})
	var e: Dictionary = stops[n - 1]
	seq.append({"p": e["out"] + e.dir * 140.0, "stop": -1})
	for i in range(n - 2, 0, -1):
		var s: Dictionary = stops[i]
		seq.append({"p": s["out"], "stop": -1}); seq.append({"p": s.p, "stop": i}); seq.append({"p": s["in"], "stop": -1})
	var a: Dictionary = stops[0]
	seq.append({"p": a["out"] + a.dir * 140.0, "stop": -1})
	seq.append({"p": a["in"] + a.dir * 140.0, "stop": -1})
	route = []
	for i in seq.size():
		route.append(seq[i])
		var nx: Dictionary = seq[(i + 1) % seq.size()]
		for m in _path_to(seq[i].p, nx.p):
			route.append({"p": m, "stop": -1})

func _route_dist(p: Vector2) -> float:
	var best := INF
	for i in route.size() - 1:
		best = minf(best, _seg_dist(p, route[i].p, route[i + 1].p))
	for s in stops:
		best = minf(best, p.distance_to(s.p) - 10.0)
	return best

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0, 1)
	return p.distance_to(a + ab * t)

# ---------- queries ----------
func contains(x: float, z: float) -> bool:
	return x > X0 and x < X1 and z > Z0 and z < Z1 and not (x <= City.XMAX and z >= City.ZMIN and z <= City.ZMAX)

func _island_h(isl: Dictionary, x: float, z: float) -> float:
	var dx: float = x - isl.c.x
	var dz: float = z - isl.c.y
	var cs := cos(isl.rot)
	var sn := sin(isl.rot)
	var a: float = (dx * cs + dz * sn) / isl.rx
	var b: float = (-dx * sn + dz * cs) / isl.rz
	var ang := atan2(b, a)
	var s: float = isl.seed
	var wob := 1.0 + 0.12 * sin(3 * ang + s) + 0.07 * sin(5 * ang + s * 2.1) + 0.04 * sin(9 * ang + s * 3.7) + 0.05 * n_low.get_noise_2d(x, z)
	var d := sqrt(a * a + b * b) / wob
	if d > 1.4: return -99.0
	var t := 1.0 - d
	if isl.kind=="harbour": return summer.relief(dx,dz,d,n_rock.get_noise_2d(x,z))
	var rough: float = isl.rough
	if not is_nan(isl.plat):
		var base := lerpf(-5.0, isl.plat, smoothstep(-0.16, 0.08, t))
		return base + 0.7 * n_rock.get_noise_2d(x, z) * (1.0 - smoothstep(0.02, 0.12, t))
	var hh: float = isl.h
	var dome := pow(smoothstep(-0.2, 0.75, t), 0.85)
	return -5.0 + (hh + 5.0) * dome + n_rock.get_noise_2d(x, z) * hh * rough * smoothstep(-0.1, 0.3, t)

## The land itself: highest island surface here, or the sea bed.
## While Norway borrows these builders (houses, gardens, trees), heights come from its land instead.
var height_fn: Callable

func terrain(x: float, z: float) -> float:
	if height_fn.is_valid(): return height_fn.call(x, z)
	var k := int(floor(z / CELL)) * 10000 + int(floor(x / CELL))
	var h := -8.0
	if grid.has(k):
		for i in grid[k]:
			h = maxf(h, _island_h(islands[i], x, z))
	return h

## The roads and paths (as [a, b, half-width]) that come within the rectangle, for keeping
## grass and props off them.
func roads_near(r: Rect2) -> Array:
	var out := []
	for rd in _roads + _paths:
		var a: Vector2 = rd[0]
		var b: Vector2 = rd[1]
		var bb := Rect2(a, Vector2.ZERO).expand(b).grow(rd[2] + 1.0)
		if bb.intersects(r): out.append(rd)
	return out

func island_at(x: float, z: float) -> Dictionary:
	var k := int(floor(z / CELL)) * 10000 + int(floor(x / CELL))
	var best := {}
	var bh := -1.6
	if grid.has(k):
		for i in grid[k]:
			var h := _island_h(islands[i], x, z)
			if h > bh:
				bh = h
				best = islands[i]
	return best

func deck(x: float, z: float) -> float:
	var y := -99.0
	for j in jetties:
		if x >= j[0] and x <= j[2] and z >= j[1] and z <= j[3]: y = maxf(y, j[4])
	for b in bridges:
		var ab: Vector2 = b.b - b.a
		var t: float = (Vector2(x, z) - b.a).dot(ab) / ab.length_squared()
		if t < -0.01 or t > 1.01: continue
		var q: Vector2 = b.a + ab * t
		if Vector2(x, z).distance_to(q) > b.hw: continue
		y = maxf(y, lerpf(b.ya, b.yb, clampf(t, 0, 1)) + b.arch * sin(PI * clampf(t, 0, 1)))
	return y

func ground(x: float, z: float) -> float:
	var h := maxf(terrain(x, z), deck(x, z))
	return maxf(h, -1.5)

func walkable(x: float, z: float, m: float) -> bool:
	for o in [Vector2(m, 0), Vector2(-m, 0), Vector2(0, m), Vector2(0, -m)]:
		if maxf(terrain(x + o.x, z + o.y), deck(x + o.x, z + o.y)) < -1.0: return false
	return true

func grip(x: float, z: float) -> float:
	var isl := island_at(x, z)
	if isl.is_empty() or deck(x, z) > -90: return 1.0
	return 0.95 if isl.kind == "oldtown" or isl.kind == "village" else 0.7

func place_name(x: float, z: float) -> Array:
	for p in places:
		if Vector2(x, z).distance_to(Vector2(p[1], p[2])) < p[3]: return [p[0], p[4]]
	for b in bridges:
		if _seg_dist(Vector2(x, z), b.a, b.b) < b.hw + 1: return [b.get("name", "Bridge"), "Archipelago"]
	var isl := island_at(x, z)
	if not isl.is_empty() and isl.name != "": return [isl.name, "Archipelago"]
	return ["Skärgården", "Archipelago"]

## The nearest jetty or quay edge a boat can be stepped off onto, within r metres.
func landing_near(p: Vector2, r := 5.0) -> Variant:
	var best: Variant = null
	var bd := r
	for j in jetties:
		var q := Vector2(clampf(p.x, j[0], j[2]), clampf(p.y, j[1], j[3]))
		var d := q.distance_to(p)
		if d < bd:
			bd = d
			best = q
	return best

# ---------- building ----------
func build() -> void:
	var t0 := Time.get_ticks_msec()
	_layout()
	# crowns are drawn a lot (tens of thousands across the islands, Norway and the south), so they
	# are kept light: a lumpy cluster of four low spheres up close, a single blob in the distance
	foliage = CityBuilder.foliage_mesh(3, 13, 7, 4)
	foliage_far = CityBuilder.foliage_mesh(1, 13, 6, 3)
	tree_mat = StandardMaterial3D.new()
	tree_mat.vertex_color_use_as_albedo = true
	tree_mat.roughness = 0.95
	var tc := CylinderMesh.new()
	tc.top_radius = 0.12; tc.bottom_radius = 0.2; tc.height = 1.0; tc.radial_segments = 6; tc.rings = 1
	var ta := tc.get_mesh_arrays()
	var tv: PackedVector3Array = ta[Mesh.ARRAY_VERTEX]
	for i in tv.size(): tv[i].y += 0.5
	ta[Mesh.ARRAY_VERTEX] = tv
	trunk = ArrayMesh.new()
	trunk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ta)
	_bridges()
	for isl in islands:
		_begin(isl.name if isl.name != "" else "islet", Rect2(isl.c - Vector2(isl.rx, isl.rz) * 1.4, Vector2(isl.rx, isl.rz) * 2.8))
		_island_mesh(isl)
		match isl.kind:
			"oldtown": _old_town(isl)
			"park": _park(isl)
			"village": _village(isl)
			"harbour", "summer": summer.build(self,isl)
			"cabins": _cabins(isl)
			"forest":
				if isl.name in ["Granö","Tallholmen"]: summer.grove(self,isl)
				else: _forest(isl, 2.0)
			"rock": _rock_isle(isl)
		if isl.kind!="harbour": _nature(isl)
		_end()
	_wildflowers()
	_begin("ferry jetties", Rect2(X0, Z0, X1 - X0, Z1 - Z0))
	for s in stops: _ferry_jetty(s)
	summer.traffic(self)
	_sea_marks()
	_end()
	places.append(["Stadsholmen", 600.0, -95.0, 175.0, "Old town"])
	places.append(["Lustgården", 985.0, 165.0, 250.0, "Park island"])
	places.append(["Ytterholm", 1560.0, 150.0, 170.0, "Harbour village"])
	places.append(["Rödholmen", 1985.0, 380.0, 150.0, "Red cabins"])
	places.append(["Fyrskär", 2450.0, 150.0, 70.0, "Lighthouse"])
	print("  archipelago built %d ms: %d islands, %d chunks" % [Time.get_ticks_msec() - t0, islands.size(), chunks.size()])

## Lupins, cow parsley and buttercups along the island roads (not in the old town's streets).
func _wildflowers() -> void:
	var paved := {}
	for rd in _roads + _paths:
		var a: Vector2 = rd[0]
		var b: Vector2 = rd[1]
		var hw: float = rd[2] + 0.8
		var n := maxi(1, int(a.distance_to(b) / 1.0))
		for k in n + 1:
			var c := a.lerp(b, float(k) / n)
			for i in range(floori((c.x - hw) / 2.0), floori((c.x + hw) / 2.0) + 1):
				for j in range(floori((c.y - hw) / 2.0), floori((c.y + hw) / 2.0) + 1):
					paved[Vector2i(i, j)] = true
	var ok := func(q: Vector2) -> bool:
		if paved.has(Vector2i(floori(q.x / 2.0), floori(q.y / 2.0))): return false
		var isl := island_at(q.x, q.y)
		if isl.is_empty() or isl.kind == "oldtown": return false
		var gy := terrain(q.x, q.y)
		if gy < 1.3 or deck(q.x, q.y) > -50.0: return false
		return not col.hits(q.x, q.y, gy + 0.5, 0.4)
	print("  archipelago: %d clumps of wild flowers" % Meadow.along(_paths, ok, Callable(self, "terrain"), root))

func _begin(name: String, rect: Rect2) -> void:
	cur = Node3D.new()
	cur.name = name.replace(" ", "_")
	root.add_child(cur)
	P = GeoBuilder.new(); WALL = GeoBuilder.new(); WIN = GeoBuilder.new(); DEC = GeoBuilder.new()
	trees = []
	chunks.append({"name": name, "rect": rect, "node": cur})

func _end() -> void:
	_add(P.to_mesh(), _city_mat(0), true)
	_add(WALL.to_mesh(), _city_mat(2), true)
	_add(DEC.to_mesh(), _city_mat(0), false)
	var wm := ShaderMaterial.new()
	wm.shader = LIT_SHADER
	window_mats.append(wm)
	_add(WIN.to_mesh(), wm, false)
	_plant()

func _city_mat(grime: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CITY_SHADER
	m.set_shader_parameter("grime_mode", grime)
	return m

func _add(mesh: Mesh, mat: Material, shadows: bool) -> void:
	if mesh.get_surface_count() == 0: return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cur.add_child(mi)

func set_night(emis: float) -> void:
	for m in window_mats: m.set_shader_parameter("night", emis)
	if lighthouse_light: lighthouse_light.visible = emis > 0.3

func animate(dt: float) -> void:
	summer.animate(dt)
	for s in spinners:
		s[0].rotate_object_local(s[1], s[2] * dt)
		if s.size() > 3:
			for g in s[3]: g.global_basis = Basis.IDENTITY   # Ferris wheel gondolas hang level
	if drop_ring:
		var t := fmod(Time.get_ticks_msec() / 1000.0, 14.0)
		var y := 4.0 + (t / 7.0) * 44.0 if t < 7.0 else (48.0 - 44.0 * smoothstep(7.0, 7.9, t) if t < 10.0 else 4.0)
		drop_ring.position.y = y
	if lighthouse_lamp:
		lighthouse_lamp.visible = fmod(Time.get_ticks_msec() / 1000.0, 6.0) < 0.9

# ---------- terrain mesh ----------
func _island_mesh(isl: Dictionary) -> void:
	var m: float = maxf(isl.rx, isl.rz) * 1.38
	var cs := 2.0 if isl.kind=="harbour" else clampf(m / 38.0, 1.6, 6.0)
	var n := int(ceil(m * 2.0 / cs))
	var x0: float = isl.c.x - m
	var z0: float = isl.c.y - m
	var s := n + 1
	var H := PackedFloat32Array()
	H.resize(s * s)
	for j in s:
		for i in s:
			H[j * s + i] = _island_h(isl,x0+i*cs,z0+j*cs) if isl.kind in ["summer","harbour"] else terrain(x0+i*cs,z0+j*cs)
	var pos := PackedVector3Array()
	var cols := PackedColorArray()
	pos.resize(s * s); cols.resize(s * s)
	var granite := _c(0x857a72)
	var granite2 := _c(0x998a80)
	var wet := _c(0x4d4741)
	var lichen := _c(0x7b7a62)
	var grass := _c(0x6d8a43)
	var grass2 := _c(0x86a050)
	var forest := _c(0x34492a)
	var cobble := _c(0x8b857d)
	for j in s:
		for i in s:
			var k := j * s + i
			var x := x0 + i * cs
			var z := z0 + j * cs
			var h := H[k]
			pos[k] = Vector3(x, h, z)
			var sl := maxf(absf(H[j * s + mini(n, i + 1)] - H[j * s + maxi(0, i - 1)]), absf(H[mini(n, j + 1) * s + i] - H[maxi(0, j - 1) * s + i])) / (2 * cs)
			var nz := n_rock.get_noise_2d(x * 1.7, z * 1.7)
			var c := granite.lerp(granite2, 0.5 + 0.5 * nz).lerp(lichen, clampf(n_low.get_noise_2d(x * 3, z * 3), 0, 1) * 0.5)
			var veg := 0.0
			match isl.kind:
				"oldtown": veg = 0.35
				"village": veg = 0.75
				"park": veg = 0.9
				"forest", "cabins", "summer", "harbour": veg = 0.9
				_: veg = 0.35
			var v := smoothstep(0.2, 2.5, h + 1.6) * (1.0 - smoothstep(0.35, 0.8, sl)) * veg * smoothstep(-0.4, 0.2, n_low.get_noise_2d(x * 2, z * 2) + veg - 0.4)
			var g := grass.lerp(grass2, 0.5 + 0.5 * nz) if isl.kind == "park" else forest.lerp(grass, 0.4 + 0.4 * nz)
			c = c.lerp(g, clampf(v * 1.4, 0, 1))
			if not isl.kind in ["oldtown", "park"]: c.a = 1.0 - clampf(v * 1.6 - 0.3, 0.0, 1.0) * smoothstep(1.0, 2.5, h)
			if isl.kind == "oldtown" and h > PLAT_OLD - 0.3: c = cobble.lerp(granite, 0.2 * nz)
			if h < -1.0: c = c.lerp(wet, smoothstep(-1.0, -1.7, h))
			cols[k] = c
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var a := j * s + i
			if H[a] < -3.5 and H[a + 1] < -3.5 and H[a + s] < -3.5 and H[a + s + 1] < -3.5: continue
			idx.append_array([a, a + 1, a + s, a + 1, a + s + 1, a + s])
	if idx.is_empty(): return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.generate_normals()
	_add(st.commit(), Flora.terrain_mat(), true)

# ---------- vegetation ----------
func _tree(kind: String, x: float, z: float, s: float) -> void:
	var y := terrain(x, z)
	trees.append([kind, Vector3(x, y, z), s])
	if kind in ["pine", "spruce", "birch", "oak", "apple", "willow"]:
		col.add_circle(x, z, 0.3 * s + (0.3 if kind == "oak" else 0.0), y - 1, y + 10 * s)
	elif kind == "boulder" and s > 1.0:
		col.add_circle(x, z, 0.9 * s, y - 3, y + 0.8 * s)

func _forest(isl: Dictionary, density: float, clear := []) -> void:
	var m: float = maxf(isl.rx, isl.rz)
	var count := int(m * m * 0.012 * density)
	for k in count:
		var a := R.next() * TAU
		var r := sqrt(R.next()) * m * 1.05
		var x: float = isl.c.x + cos(a) * r
		var z: float = isl.c.y + sin(a) * r
		var h := terrain(x, z)
		if h < 0.6: continue
		var blocked := false
		for c in clear:
			if Vector2(x, z).distance_to(c[0]) < c[1]:
				blocked = true
				break
		if blocked: continue
		var roll := R.next()
		# shore rocks get pine and juniper, the sheltered middle spruce and birch
		var inland := h > 3.0
		if h < 1.6 and roll < 0.5: _tree("juniper", x, z, 0.7 + R.next() * 0.6)
		elif inland and roll < 0.4: _tree("spruce", x, z, 0.8 + R.next() * 0.5)
		elif roll < 0.68: _tree("pine", x, z, 0.75 + R.next() * 0.5)
		elif roll < 0.88: _tree("birch", x, z, 0.7 + R.next() * 0.45)
		else: _tree("juniper", x, z, 0.8 + R.next() * 0.6)
		if R.next() < 0.5: _tree("shrub", x + R.next() * 4 - 2, z + R.next() * 4 - 2, 0.7 + R.next() * 0.7)
	# then fill the woods out to the dark, closed canopy of a real skerry, from a private random
	# stream so the shared one (and everything laid out after) is untouched
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(isl.c)
	for k in int(count * 1.6):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * m
		var x: float = isl.c.x + cos(a) * r
		var z: float = isl.c.y + sin(a) * r
		var h := terrain(x, z)
		if h < 1.0 or absf(terrain(x + 2, z) - h) > 1.2: continue
		if clear.any(func(c): return Vector2(x, z).distance_to(c[0]) < c[1]): continue
		var roll := rng.randf()
		_tree("spruce" if roll < 0.35 and h > 2.5 else ("pine" if roll < 0.8 else "birch"), x, z, 0.75 + rng.randf() * 0.5)

# ---------- gardens and the wild bits in between ----------

## A square-section stick from a to b (rails, poles, slanted fence slats, washing lines).
func _slat(B: GeoBuilder, a: Vector3, b: Vector3, r: float, colr: Color) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP)
	if u.length() < 0.1: u = d.cross(Vector3.RIGHT)
	u = u.normalized() * r
	var v := d.cross(u).normalized() * r
	var c := [u + v, u - v, -u - v, -u + v]
	for i in 4:
		var p0: Vector3 = c[i]
		var p1: Vector3 = c[(i + 1) % 4]
		B.face([a + p0, b + p0, b + p1, a + p1], (p0 + p1).normalized(), colr)

## One side of a fence, following the ground: a white picket fence, or a gärdsgård (the old
## slanted round-pole fence). Leaves a gap for the gate if `gate` lies on this side.
func _fence_line(a: Vector2, b: Vector2, style: String, gate: Variant) -> void:
	# some gardens have a clipped hedge (häck) instead of a picket fence
	if style == "picket" and absi(hash(Vector2i(int((a.x + b.x) * 0.1), int((a.y + b.y) * 0.1)))) % 4 == 0: style = "hedge"
	var L := a.distance_to(b)
	var dir := (b - a) / L
	var nrm := dir.orthogonal()
	var n := maxi(1, int(round(L / 2.0)))
	var white := _c(0xf2f0ea)
	var grey := _c(0x8c8272)
	var grey2 := _c(0x7a7062)
	for k in n:
		var p0 := a.lerp(b, float(k) / n)
		var p1 := a.lerp(b, float(k + 1) / n)
		var y0 := terrain(p0.x, p0.y)
		var y1 := terrain(p1.x, p1.y)
		if minf(y0, y1) < 0.35 or absf(y0 - y1) > 1.0: continue
		if gate != null and _seg_dist(gate, p0, p1) < 1.0:
			# gate posts either side of the opening
			for q in [gate - dir * 0.8, gate + dir * 0.8]:
				var gy := terrain(q.x, q.y)
				P.box(q.x - 0.07, gy - 0.2, q.y - 0.07, q.x + 0.07, gy + 1.2, q.y + 0.07, white if style == "picket" else grey)
			continue
		col.add_box(minf(p0.x, p1.x) - 0.1, minf(p0.y, p1.y) - 0.1, maxf(p0.x, p1.x) + 0.1, maxf(p0.y, p1.y) + 0.1, minf(y0, y1) - 1, maxf(y0, y1) + 1.1)
		if style == "hedge":
			var hn := nrm * 0.22
			var hc := _c(0x2e4a22).lerp(_c(0x3e5a2a), float(absi(hash(p0)) % 100) / 100.0)
			var hh := 0.95
			var q0 := [Vector3(p0.x + hn.x, y0, p0.y + hn.y), Vector3(p1.x + hn.x, y1, p1.y + hn.y), Vector3(p1.x - hn.x, y1, p1.y - hn.y), Vector3(p0.x - hn.x, y0, p0.y - hn.y)]
			for e in [[0, 1], [2, 3]]:
				var u: Vector3 = q0[e[0]]
				var v: Vector3 = q0[e[1]]
				P.face([u - Vector3(0, 0.2, 0), v - Vector3(0, 0.2, 0), v + Vector3(0, hh, 0), u + Vector3(0, hh, 0)], (u - Vector3(p0.x, u.y, p0.y)).normalized(), hc)
			P.face([q0[0] + Vector3(0, hh, 0), q0[1] + Vector3(0, hh, 0), q0[2] + Vector3(0, hh, 0), q0[3] + Vector3(0, hh, 0)], Vector3.UP, hc.lightened(0.08))
			# leafy clumps along the top so it is not a perfect box
			for i in int(L / n / 0.45):
				var t := (i + 0.5) / int(L / n / 0.45)
				var q := p0.lerp(p1, t)
				extra_flora.append(["shrub", Vector3(q.x, terrain(q.x, q.y) + 0.1, q.y), 1.3, float(absi(hash(q)) % 628) / 100.0])
			continue
		if style == "picket":
			P.box(p0.x - 0.06, y0 - 0.2, p0.y - 0.06, p0.x + 0.06, y0 + 1.05, p0.y + 0.06, white)
			for hgt in [0.3, 0.75]:
				_slat(P, Vector3(p0.x, y0 + hgt, p0.y), Vector3(p1.x, y1 + hgt, p1.y), 0.025, white)
			var m := int(L / n / 0.28)
			for i in m:
				var t := (i + 0.5) / m
				var q := p0.lerp(p1, t)
				var gy := lerpf(y0, y1, t)
				var hw := Vector2(absf(dir.x), absf(dir.y)) * 0.045 + Vector2(absf(nrm.x), absf(nrm.y)) * 0.015
				P.box(q.x - hw.x, gy + 0.05, q.y - hw.y, q.x + hw.x, gy + 0.95, q.y + hw.y, white)
		else:
			# pairs of upright poles, and slats leaning between them
			for o in [0.11, -0.11]:
				var q: Vector2 = p0 + nrm * o
				_slat(P, Vector3(q.x, y0 - 0.2, q.y), Vector3(q.x, y0 + 1.25, q.y), 0.035, grey2)
			var seg := L / n
			var cnt := int(seg / 0.42)
			for i in cnt:
				var t0 := float(i) / cnt
				var q0 := p0.lerp(p1, t0)
				var q1 := q0 + dir * 1.5
				var t1 := clampf(t0 + 1.5 / seg, 0.0, 1.2)
				_slat(P, Vector3(q0.x, lerpf(y0, y1, t0) + 0.05, q0.y), Vector3(q1.x, lerpf(y0, y1, minf(t1, 1.0)) + 1.0, q1.y), 0.03, grey)

## A garden round a house: fence with a gate in front of the door, mown lawn, lilacs, apple
## trees, a flower bed by the door, a garden table, a woodpile, maybe a washing line and a dass.
## Returns the radius to keep the forest away.
func _garden(x: float, z: float, w: float, d: float, along_x: bool, style: String, margin: float, wild: bool, flip := false) -> float:
	var hx := w / 2 if along_x else d / 2
	var hz := d / 2 if along_x else w / 2
	var front := Vector2(0, 1) if along_x else Vector2(1, 0)
	if flip: front = -front
	var side := Vector2(1, 0) if along_x else Vector2(0, 1)
	var door := Vector2(x, z) + front * (hz if along_x else hx) + side * (w * 0.33)
	var gx := hx + margin
	var gz := hz + margin
	var x0 := x - gx
	var x1 := x + gx
	var z0 := z - gz
	var z1 := z + gz
	if along_x:
		if flip: z0 -= 2.0
		else: z1 += 2.0
	else:
		if flip: x0 -= 2.0
		else: x1 += 2.0
	var fz := z0 if flip else z1      # the front fence line
	var fx := x0 if flip else x1
	var c0 := Vector2(x0, z0)
	var c1 := Vector2(x1, z0)
	var c2 := Vector2(x1, z1)
	var c3 := Vector2(x0, z1)
	if style != "":
		var gate: Vector2 = door + front * absf(fz - door.y if along_x else fx - door.x)
		var sides := [[c0, c1], [c1, c2], [c2, c3], [c3, c0]]
		for sd in sides:
			var on_front: bool = (along_x and is_equal_approx(sd[0].y, fz) and is_equal_approx(sd[1].y, fz)) or (not along_x and is_equal_approx(sd[0].x, fx) and is_equal_approx(sd[1].x, fx))
			_fence_line(sd[0], sd[1], style, gate if on_front else null)
		# a gravel path from the door to the gate
		_path(door + front * 0.9, gate, 0.6, _c(0xc9bb96))
	# mown lawn inside the fence
	var lawn := _c(0x456a2c)
	var lawn2 := _c(0x527633)
	var t := 2.5
	var zz := z0
	while zz < z1 - 0.1:
		var xx := x0
		while xx < x1 - 0.1:
			var q := [Vector2(xx, zz), Vector2(minf(xx + t, x1), zz), Vector2(minf(xx + t, x1), minf(zz + t, z1)), Vector2(xx, minf(zz + t, z1))]
			var ok := true
			var pts := []
			for v in q:
				var hy := terrain(v.x, v.y)
				if hy < 0.35: ok = false
				pts.append(Vector3(v.x, hy + 0.13, v.y))
			if ok: DEC.face(pts, Vector3.UP, lawn.lerp(lawn2, R.next()))
			xx += t
		zz += t
	var inside := func(m: float) -> Vector2:
		return Vector2(lerpf(x0 + m, x1 - m, R.next()), lerpf(z0 + m, z1 - m, R.next()))
	var off_house := func(p: Vector2, m: float) -> bool:
		return absf(p.x - x) > hx + m or absf(p.y - z) > hz + m
	# lilacs in the back corners, an apple tree or two
	var back := -front
	for sgn in [-1.0, 1.0]:
		if R.next() < 0.75:
			var lp: Vector2 = Vector2(x, z) + back * ((hz if along_x else hx) + margin - 1.4) + side * sgn * ((hx if along_x else hz) + margin - 1.6)
			if terrain(lp.x, lp.y) > 0.4: _tree("lilac", lp.x, lp.y, 0.8 + R.next() * 0.35)
	for k in 1 + int(R.next() * 2):
		for tr in 8:
			var ap: Vector2 = inside.call(1.5)
			if off_house.call(ap, 3.0) and ap.distance_to(door) > 4.0 and terrain(ap.x, ap.y) > 0.4:
				_tree("apple", ap.x, ap.y, 0.8 + R.next() * 0.3)
				break
	# flower bed along the front wall, either side of the door
	var wall_line := Vector2(x, z) + front * ((hz if along_x else hx) + 0.45)
	var half_len := (hx if along_x else hz) - 0.4
	var k := -half_len
	while k < half_len:
		var q := wall_line + side * k
		if q.distance_to(door + front * 0.45) > 1.1:
			var gy := terrain(q.x, q.y)
			DEC.box(q.x - 0.25, gy, q.y - 0.25, q.x + 0.25, gy + 0.08, q.y + 0.25, _c(0x4a3a2c))
			_tree("flower", q.x, q.y, 0.9 + R.next() * 0.4)
		k += 0.5
	# garden table and two benches on the front lawn
	var tp := door + front * 3.2 - side * 3.0
	var ty := terrain(tp.x, tp.y)
	if ty > 0.4:
		var wt := _c(0xf0ece2) if R.next() < 0.6 else _c(0x8a6a48)
		P.box(tp.x - 0.8, ty + 0.72, tp.y - 0.45, tp.x + 0.8, ty + 0.78, tp.y + 0.45, wt)
		for e in [Vector2(-0.6, -0.3), Vector2(0.6, -0.3), Vector2(-0.6, 0.3), Vector2(0.6, 0.3)]:
			P.box(tp.x + e.x - 0.04, ty, tp.y + e.y - 0.04, tp.x + e.x + 0.04, ty + 0.72, tp.y + e.y + 0.04, wt)
		for e in [-0.85, 0.85]:
			var bp := tp + Vector2(0, e) if true else tp
			P.box(bp.x - 0.8, ty + 0.42, bp.y - 0.15, bp.x + 0.8, ty + 0.47, bp.y + 0.15, wt)
			P.box(bp.x - 0.75, ty, bp.y - 0.04, bp.x - 0.67, ty + 0.42, bp.y + 0.04, wt)
			P.box(bp.x + 0.67, ty, bp.y - 0.04, bp.x + 0.75, ty + 0.42, bp.y + 0.04, wt)
	# woodpile (vedtrave) against the gable
	var wp := Vector2(x, z) + side * ((hx if along_x else hz) + 0.6)
	var wy := terrain(wp.x, wp.y)
	if wy > 0.4:
		var lx := 0.3 if along_x else 1.2
		var lz := 1.2 if along_x else 0.3
		P.box(wp.x - lx, wy, wp.y - lz, wp.x + lx, wy + 1.2, wp.y + lz, _c(0x9a7650))
		P.box(wp.x - lx - 0.1, wy + 1.2, wp.y - lz - 0.1, wp.x + lx + 0.1, wy + 1.3, wp.y + lz + 0.1, _c(0x2b2d30))
		# lighter cut ends on the visible face
		var e := 0.31 if along_x else 0.0
		var f := 0.0 if along_x else 0.31
		P.box(wp.x - lx + e * 2 - 0.01 if along_x else wp.x - lx, wy + 0.05, wp.y - lz + f * 2 - 0.01 if not along_x else wp.y - lz, wp.x + lx + 0.01, wy + 1.15, wp.y + lz + 0.01, _c(0xc8a878))
	# washing line between two T posts at the back
	if R.next() < 0.45:
		var la := Vector2(x, z) + back * ((hz if along_x else hx) + margin * 0.55) - side * 2.6
		var lb := la + side * 5.2
		var ya := terrain(la.x, la.y)
		var yb := terrain(lb.x, lb.y)
		if minf(ya, yb) > 0.4:
			for q in [[la, ya], [lb, yb]]:
				var qp: Vector2 = q[0]
				var qy: float = q[1]
				P.box(qp.x - 0.05, qy - 0.2, qp.y - 0.05, qp.x + 0.05, qy + 1.9, qp.y + 0.05, _c(0xd8d4cc))
			_slat(P, Vector3(la.x, ya + 1.85, la.y), Vector3(lb.x, yb + 1.85, lb.y), 0.01, _c(0xeeeeee))
			for i in 4:
				var q := la.lerp(lb, 0.15 + i * 0.22)
				var qy := lerpf(ya, yb, 0.15 + i * 0.22) + 1.85
				var cc := _c([0xf4f4f0, 0x3a6ab8, 0xe8c040, 0xd84a3a, 0xf4f4f0][int(R.next() * 5)])
				var hs := Vector2(absf(side.x), absf(side.y)) * 0.35 + Vector2(absf(front.x), absf(front.y)) * 0.02
				P.box(q.x - hs.x, qy - 0.7, q.y - hs.y, q.x + hs.x, qy, q.y + hs.y, cc)
	# the dass (outhouse) out the back on a summer place
	if wild and R.next() < 0.65:
		var op := Vector2(x, z) + back * ((hz if along_x else hx) + margin - 1.5) - side * ((hx if along_x else hz) + margin - 1.4)
		var oy := terrain(op.x, op.y)
		if oy > 0.4 and absf(terrain(op.x + 1, op.y) - oy) < 0.6:
			var red := _c(0x8b2a1f)
			WALL.box(op.x - 0.65, oy - 0.3, op.y - 0.65, op.x + 0.65, oy + 2.1, op.y + 0.65, red)
			WALL.gable(op.x - 0.65, op.y - 0.65, op.x + 0.65, op.y + 0.65, oy + 2.1, 0.5, 0.15, _c(0x2b2d30), red, along_x)
			for cx in [-0.65, 0.65]:
				for cz in [-0.65, 0.65]:
					WALL.box(op.x + cx - 0.05, oy, op.y + cz - 0.05, op.x + cx + 0.05, oy + 2.1, op.y + cz + 0.05, _c(0xf4f2ec))
			# white door facing the house, with the heart cut out
			var dpos := op + front * 0.67
			var dw := Vector2(absf(side.x), absf(side.y)) * 0.38 + Vector2(absf(front.x), absf(front.y)) * 0.03
			P.box(dpos.x - dw.x, oy, dpos.y - dw.y, dpos.x + dw.x, oy + 1.85, dpos.y + dw.y, _c(0xf4f2ec))
			var hp := dpos + front * 0.02
			P.box(hp.x - dw.x * 0.2, oy + 1.45, hp.y - dw.y * 0.2 - 0.001, hp.x + dw.x * 0.2, oy + 1.6, hp.y + dw.y * 0.2 + 0.001, _c(0x2a1a14))
			col.add_box(op.x - 0.7, op.y - 0.7, op.x + 0.7, op.y + 0.7, oy - 1, oy + 2.6)
	# and what a family leaves about the garden: grill, patio set, trampoline, bikes, toys...
	var gate_pt: Vector2 = door + front * absf((fz - door.y) if along_x else (fx - door.x))
	var keep_path := func(q: Vector2, rad: float) -> bool:
		return Geometry2D.get_closest_point_to_segment(q, door, gate_pt).distance_to(q) > rad + 1.0
	Props.yard(P, x0, z0, x1, z1, Rect2(x - hx - 1.2, z - hz - 1.2, hx * 2 + 2.4, hz * 2 + 2.4), front,
		hash(Vector2i(int(x * 10.0), int(z * 10.0))), Callable(self, "terrain"), col, keep_path, false)
	return maxf(x1 - x0, z1 - z0) * 0.6 + 2.0

## Boulders on land and in the shallows, reeds in sheltered water, wild flowers in the grass
## and blueberry/heather under the trees.
func _nature(isl: Dictionary) -> void:
	var c: Vector2 = isl.c
	var area: float = isl.rx * isl.rz
	var rockish: bool = isl.kind == "rock"
	var rand_pt := func(spread: float) -> Vector2:
		var a := R.next() * TAU
		var r := sqrt(R.next()) * spread
		return c + Vector2(cos(a) * isl.rx * r, sin(a) * isl.rz * r)
	for k in int(area * (0.006 if rockish else 0.0035)) + 3:
		var p: Vector2 = rand_pt.call(1.2)
		var h := terrain(p.x, p.y)
		if h < -1.45 or deck(p.x, p.y) > -90: continue
		if isl.kind == "oldtown" and h > PLAT_OLD - 0.5: continue
		if h < 0.3 and _route_dist(p) < 30: continue
		_tree("boulder", p.x, p.y, (0.4 + R.next() * 1.4) * (1.5 if h < 0.3 else 1.0))
	if not rockish and isl.kind != "oldtown":
		var reeds := int((isl.rx + isl.rz) * 0.12)
		for k in reeds:
			var a := R.next() * TAU
			var sh := _shore_from(c, Vector2(cos(a), sin(a)))
			var p := sh + Vector2(cos(a), sin(a)) * (2.0 + R.next() * 5.0)
			var h := terrain(p.x, p.y)
			if h > -1.4 or h < -3.2 or deck(p.x, p.y) > -90 or _route_dist(p) < 30: continue
			var near_jetty := false
			for j in jetties:
				if p.x > j[0] - 8 and p.x < j[2] + 8 and p.y > j[1] - 8 and p.y < j[3] + 8: near_jetty = true
			if near_jetty: continue
			var tang := Vector2(-sin(a), cos(a))
			for i in 2 + int(R.next() * 5):
				var q := p + tang * (R.next() * 2 - 1) * 5.0 + Vector2(cos(a), sin(a)) * (R.next() * 2 - 1) * 1.5
				var qh := terrain(q.x, q.y)
				if qh < -1.4 and qh > -3.3: _tree("reed", q.x, q.y, 0.8 + R.next() * 0.5)
	if isl.kind in ["park", "cabins", "village", "forest","summer"]:
		for k in int(area * 0.006):
			var p: Vector2 = rand_pt.call(1.0)
			var h := terrain(p.x, p.y)
			if h < 0.6 or h > isl.h * 0.85: continue
			if absf(terrain(p.x + 2, p.y) - h) > 0.8: continue
			for i in 3 + int(R.next() * 5):
				var q := p + Vector2(R.next() * 2 - 1, R.next() * 2 - 1) * 1.6
				_tree("flower", q.x, q.y, 0.8 + R.next() * 0.5)
		for k in int(area * (0.004 if isl.kind == "forest" else 0.002)):
			var p: Vector2 = rand_pt.call(1.0)
			if terrain(p.x, p.y) < 0.6: continue
			_tree("shrub", p.x, p.y, 0.8 + R.next() * 0.9)

func _plant() -> void:
	if trees.is_empty(): return
	var trunk_list := []
	var crown_list := []
	var small_list := []    # flowers, fruit, reeds: one tiny blob each, gone beyond 160 m
	var mid_list := []      # shrubs, junipers, boulders: one blob, out to 600 m
	var model_lists := {}   # model path -> [[xform, tint]]
	var far_only := []      # the old blob crowns, now only for the distance
	flora_near = {}
	flora_far = {}
	# bushes added outside the shared random stream (hedges)
	for e in extra_flora: _flora_add(e[0], e[1], e[2], e[3], Color(0.9, 0.95, 0.85), 0.05)
	extra_flora.clear()
	for t in trees:
		var p: Vector3 = t[1]
		var s: float = t[2]
		var yaw := R.next() * TAU
		if _model_tree(t[0], p, s, yaw, model_lists, far_only): continue
		match t[0]:
			"pine":
				var th := (9.0 + R.next() * 4.0) * s
				trunk_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s * 0.9, th, s * 0.9)), p - Vector3(0, 0.3, 0)), City.hexc(0x9a5a38)])
				crown_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(3.0 * s, 1.5 * s, 3.0 * s)), p + Vector3(0, th - 0.4 * s, 0)), City.hexc(0x2e4a26)])
				crown_list.append([Transform3D(Basis(Vector3.UP, yaw + 1.0).scaled(Vector3(2.2 * s, 1.2 * s, 2.2 * s)), p + Vector3(0.6 * s, th - 2.2 * s, 0.3 * s)), City.hexc(0x34522b)])
			"birch":
				var th := (6.5 + R.next() * 3.0) * s
				trunk_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s * 0.7, th, s * 0.7)), p - Vector3(0, 0.3, 0)), City.hexc(0xe8e4dc)])
				crown_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(2.6 * s, 3.4 * s, 2.6 * s)), p + Vector3(0, th, 0)), City.hexc(0x6e9a3a)])
			"oak":
				var th := 4.0 * s
				trunk_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s * 2.2, th + 1, s * 2.2)), p - Vector3(0, 0.3, 0)), City.hexc(0x5a4634)])
				crown_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(6.0 * s, 4.6 * s, 6.0 * s)), p + Vector3(0, th + 2.6 * s, 0)), City.hexc(0x4d7a2e)])
			"juniper":
				_flora_add("juniper", p, 2.2 * s, yaw, Color(1, 1, 1) * (0.9 + 0.2 * fposmod(p.x * 0.37 + p.z * 0.61, 1.0)), 0.05)
			"spruce":  # gran: a dark cone built from stacked tiers
				var th := (10.0 + R.next() * 5.0) * s
				trunk_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s * 0.8, th * 0.7, s * 0.8)), p - Vector3(0, 0.3, 0)), City.hexc(0x5a4434)])
				var tiers := 3
				for k in tiers:
					var f := float(k) / tiers
					var wdt := (2.6 - 2.1 * f) * s
					crown_list.append([Transform3D(Basis(Vector3.UP, yaw + k).scaled(Vector3(wdt, th / tiers * 0.9, wdt)), p + Vector3(0, 1.2 * s + th * f * 0.92 + th / tiers * 0.4, 0)), City.hexc(0x22402a if k % 2 == 0 else 0x284a30)])
			"willow":  # pollarded willow (pilevall): a fat short trunk and a round shock of pale leaves
				var th := 2.6 * s
				trunk_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s * 2.0, th, s * 2.0)), p - Vector3(0, 0.3, 0)), City.hexc(0x5e5448)])
				crown_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(3.0 * s, 2.8 * s, 3.0 * s)), p + Vector3(0, th + 1.4 * s, 0)), City.hexc(0x8aa86a)])
			"lilac":   # syren: a big rounded bush with purple flower heads poking out
				_flora_add("lilac", p, 3.4 * s, yaw, Color(1, 1, 1), 0.1)
				for k in 6:
					var a := R.next() * TAU
					var fy := (0.8 + R.next() * 1.6) * s
					var rr := sqrt(maxf(0.0, 1.0 - pow((fy - 1.4 * s) / (2.3 * s), 2))) * 1.9 * s
					var fc := City.hexc(0x9b78c4 if R.next() < 0.6 else 0xe8e0f0)
					small_list.append([Transform3D(Basis().scaled(Vector3(0.45, 0.6, 0.45) * s), p + Vector3(cos(a) * rr, fy, sin(a) * rr)), fc])
			"apple":
				var th := 1.8 * s
				trunk_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s * 1.2, th + 0.5, s * 1.2)), p - Vector3(0, 0.3, 0)), City.hexc(0x5e4a3a)])
				crown_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(2.8 * s, 2.0 * s, 2.8 * s)), p + Vector3(0, th + 1.4 * s, 0)), City.hexc(0x5d8a36)])
				for k in 7:
					var a := R.next() * TAU
					var fy := th + (0.6 + R.next() * 1.4) * s
					small_list.append([Transform3D(Basis().scaled(Vector3(0.16, 0.16, 0.16)), p + Vector3(cos(a) * 2.5 * s, fy, sin(a) * 2.5 * s)), City.hexc(0xc0302a)])
			"flower":
				var fc := City.hexc([0xf4f0e6, 0xf0c818, 0x8a3ac0, 0xd8285a, 0x2a5ad8, 0xe84a1a][int(R.next() * 6)])
				small_list.append([Transform3D(Basis().scaled(Vector3(0.14, 0.12, 0.14) * s), p + Vector3(0, 0.28 * s, 0)), fc])
				small_list.append([Transform3D(Basis().scaled(Vector3(0.05, 0.16, 0.05) * s), p + Vector3(0, 0.1 * s, 0)), City.hexc(0x4a7432)])
			"shrub":   # blueberry and heather in the woods, low and dark
				mid_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(0.9 * s, 0.45 * s, 0.9 * s)), p + Vector3(0, 0.3 * s, 0)), City.hexc(0x31502c if R.next() < 0.6 else 0x5a4a5e)])
			"reed", "reed_lake":    # a clump of reeds standing up out of the shallows (sea, or a lake 1.2 m below)
				var top := (City.WATER_Y if t[0] == "reed" else p.y + 1.2) + 1.1 * s + 0.2
				for k in 7:
					var a := R.next() * TAU
					var rr := R.next() * 0.9
					var hh := (top - p.y) * (0.8 + R.next() * 0.3)
					small_list.append([Transform3D(Basis().scaled(Vector3(0.06, hh / 2.0, 0.06)), p + Vector3(cos(a) * rr, hh / 2.0, sin(a) * rr)), City.hexc(0x8e9a50 if R.next() < 0.6 else 0xb0a868)])
			"boulder": # rounded granite, half sunk into the ground or the sea
				var gc := City.hexc([0x7e7068, 0x6e6a66, 0x8a7a70, 0x5e5a56][int(R.next() * 4)])
				mid_list.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.3 * s, 0.75 * s, 1.1 * s)), p + Vector3(0, 0.05 * s, 0)), gc])
	_mm(trunk, trunk_list)
	_mm(foliage, crown_list)
	# (each tree picks near or far itself in the shader; the ranges here only drop whole chunks,
	# so they reach a chunk's half-diagonal past the switch)
	# The detailed trees go in quarter tiles (so they drop out sooner past the switch), and cast no
	# shadows: the few-card trees cast them for them (Flora.shadow), out to past the shadows' reach.
	for key in flora_near:
		var kv: PackedStringArray = key.split("#")
		var cells := {}
		for e in flora_near[key]:
			var o: Vector3 = (e[0] as Transform3D).origin
			var ck := Vector2i(int(floor(o.x / NEAR_CELL)), int(floor(o.z / NEAR_CELL)))
			if not cells.has(ck): cells[ck] = []
			cells[ck].append(e)
		for ck in cells:
			_mm_one(Flora.mesh(kv[0], int(kv[1])), cells[ck], 0.0, Flora.LOD_DIST + NEAR_CELL * 0.75, false, true)
	for kind in flora_far:
		_mm_one(Flora.far(kind), flora_far[kind], 0.0, TREE_FAR + 200.0, false, true)
		if Flora.shadow(kind).get_surface_count() > 0:
			# the shadow stand-ins in small cells: each of the sun's cascades then draws only the cells
			# it covers (a big tile went into every cascade whole, thousands of cards four times over)
			var scells := {}
			for e in flora_far[kind]:
				var o: Vector3 = (e[0] as Transform3D).origin
				var ck := Vector2i(int(floor(o.x / SHADOW_CELL)), int(floor(o.z / SHADOW_CELL)))
				if not scells.has(ck): scells[ck] = []
				scells[ck].append(e)
			for ck in scells: _mm_one(Flora.shadow(kind), scells[ck], 0.0, SHADOW_REACH, false, false, true)
	for path in model_lists:
		var near := 420.0 if path.contains("Rock") or path.contains("Bush") else MODEL_NEAR
		_mm_one(ModelLib.flat(path), model_lists[path], 0.0, near)
		if path.contains("Rock"):
			# granite, not the model's flat pale grey (shaders/rock.gdshader)
			if rock_mat == null:
				rock_mat = ShaderMaterial.new()
				rock_mat.shader = preload("res://shaders/rock.gdshader")
			(cur.get_child(cur.get_child_count() - 1) as MultiMeshInstance3D).material_override = rock_mat
	var cones := far_only.filter(func(e): return e[0].basis.y.length() > e[0].basis.x.length() * 2.0)
	var balls := far_only.filter(func(e): return e[0].basis.y.length() <= e[0].basis.x.length() * 2.0)
	if not cones.is_empty(): _mm_one(_far_cone(), cones, MODEL_NEAR, TREE_FAR)
	if not balls.is_empty(): _mm_one(foliage_far, balls, MODEL_NEAR, TREE_FAR)
	if not small_list.is_empty(): _mm_one(foliage_far, small_list, 0.0, 160.0)
	if not mid_list.is_empty(): _mm_one(foliage_far, mid_list, 0.0, 600.0)

## A planter entry as one of the Quaternius models (if that kind has them and they loaded): the
## model up close, a single blob of the right shape and colour for the distance. False otherwise.
func _model_tree(kind: String, p: Vector3, s: float, yaw: float, lists: Dictionary, far_only: Array) -> bool:
	if not MODELS.has(kind): return false
	var spec: Array = MODELS[kind]
	if Flora.has(kind) and FLORA_ON:
		# the painted card trees: the same three draws as the models (so the rest of the world is laid
		# out the same), picking the variant, the height and the tint
		var v := int(R.next() * Flora.VARIANTS) % Flora.VARIANTS
		var hh: float = spec[1] * s * (0.85 + R.next() * 0.3)
		var tk := 0.88 + R.next() * 0.24
		var hue := fposmod(p.x * 0.131 + p.z * 0.217, 1.0)
		var tint := Color(tk * (0.96 + 0.08 * hue), tk, tk * (1.02 - 0.06 * hue))
		if kind == "willow": tint = tint * Color(1.15, 1.12, 0.95)
		_flora_add(kind, p, hh, yaw, tint, 0.1, v)
		return true
	var paths: Array = spec[0]
	var path: String = paths[int(R.next() * paths.size()) % paths.size()]
	var mesh := ModelLib.flat(path)
	if mesh == null: return false
	var h: float = spec[1] * s * (0.85 + R.next() * 0.3)
	var k := h / maxf(mesh.get_aabb().size.y, 0.01)
	var tint: Color = spec[2] * (0.9 + R.next() * 0.2)
	tint.a = 1.0
	var sink := 0.25 if kind == "boulder" else 0.1
	if not lists.has(path): lists[path] = []
	lists[path].append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(k, k, k)), p - Vector3(0, sink * k, 0)), tint])
	# the same tree past MODEL_NEAR: a cone or a ball in the model's green, on a stub of trunk
	var green := Color(0.34, 0.51, 0.25) * tint
	green.a = 1.0
	match kind:
		"spruce", "pine":
			far_only.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(0.3 * h, 0.85 * h, 0.3 * h)), p + Vector3(0, 0.15 * h, 0)), green * 0.8])
		"birch", "oak", "apple", "willow":
			far_only.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(0.28 * h, 0.3 * h, 0.28 * h)), p + Vector3(0, 0.62 * h, 0)), green * 1.08])
	return true

var _cone: ArrayMesh
## A six-sided cone, base radius 1 at y 0, tip at y 1: a distant spruce.
func _far_cone() -> ArrayMesh:
	if _cone: return _cone
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	for k in 6:
		var a0 := TAU * k / 6.0
		var a1 := TAU * (k + 1) / 6.0
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var n := (Vector3(cos((a0 + a1) / 2), 0.5, sin((a0 + a1) / 2))).normalized()
		st.set_normal(n)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(Vector3.UP)
	_cone = st.commit()
	return _cone

func _mm(mesh: Mesh, list: Array) -> void:
	if list.is_empty(): return
	if mesh == foliage:
		_mm_one(foliage, list, 0.0, TREE_NEAR)
		_mm_one(foliage_far, list, TREE_NEAR, TREE_FAR)
	else:
		_mm_one(mesh, list, 0.0, TREE_NEAR + 150.0)   # trunks vanish under the far blobs

## A card tree (Flora) of `kind`, h metres tall, into this chunk's lists (near variant and far).
func _flora_add(kind: String, p: Vector3, h: float, yaw: float, tint: Color, sink: float, variant := -1) -> void:
	if variant < 0: variant = int(fposmod(p.x * 1.37 + p.z * 2.11, 1.0) * Flora.VARIANTS) % Flora.VARIANTS
	var k: float = h / Flora.HEIGHT[kind]
	tint.a = 1.0
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(k, k * (0.92 + 0.16 * fposmod(p.x * 0.7, 1.0)), k)), p - Vector3(0, sink * k, 0))
	var key := "%s#%d" % [kind, variant]
	if not flora_near.has(key): flora_near[key] = []
	flora_near[key].append([xf, tint])
	if not flora_far.has(kind): flora_far[kind] = []
	flora_far[kind].append([xf, tint])

const NEAR_CELL := 125.0      # the detailed trees' tiles
const SHADOW_CELL := 80.0     # the trees' shadow stand-ins' cells
const SHADOW_REACH := 330.0   # and how far they're kept (the sun's shadows reach 260 m; a cell's half-diagonal more)

func _mm_one(mesh: Mesh, list: Array, r0: float, r1: float, override := true, no_shadow := false, shadow_only := false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		mm.set_instance_color(i, list[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if override: mi.material_override = tree_mat
	if no_shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if shadow_only: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	City.vis(mi, r1)
	if r0 > 0.0:
		City.vis_begin(mi, r0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cur.add_child(mi)

# ---------- small pieces ----------
func _label(text: String, pos: Vector3, h: float, colr: Color, yaw := 0.0, outline := 0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = h / 64.0
	l.modulate = colr
	l.outline_size = outline
	l.outline_modulate = Color.BLACK
	l.position = pos
	l.rotation.y = yaw
	cur.add_child(l)
	return l

## A wooden jetty from (x0,z0) to (x1,z1) (axis-aligned), on posts, walkable.
func _jetty(x0: float, z0: float, x1: float, z1: float) -> void:
	var y := DECK_Y
	var wood := _c(0x8a6a4a)
	var post := _c(0x4a3a2c)
	P.box(x0, y - 0.2, z0, x1, y, z1, wood)
	var along_x := (x1 - x0) > (z1 - z0)
	var L := (x1 - x0) if along_x else (z1 - z0)
	var k := 0.0
	while k <= L:
		for side in [0, 1]:
			var px := (x0 + k) if along_x else (x0 if side == 0 else x1)
			var pz := (z0 if side == 0 else z1) if along_x else (z0 + k)
			P.box(px - 0.12, -4.0, pz - 0.12, px + 0.12, y - 0.1, pz + 0.12, post)
		k += 3.0
	jetties.append([x0, z0, x1, z1, y])
	# posts for boats to collide with, and bollards
	col.add_box(x0, z0, x1, z1, City.WATER_Y - 2.0, y - 0.3)

func _flag(x: float, z: float, y: float) -> void:
	P.box(x - 0.06, y, z - 0.06, x + 0.06, y + 7.5, z + 0.06, _c(0xf2f2ee))
	P.box(x - 0.1, y + 7.5, z - 0.1, x + 0.1, y + 7.65, z + 0.1, _c(0xd8b030))
	var fx := x + 0.08
	var blue := _c(0x0062a3)
	var yellow := _c(0xfecb00)
	P.box(fx, y + 6.4, z - 0.01, fx + 1.6, y + 7.4, z + 0.01, blue)
	P.box(fx + 0.5, y + 6.4, z - 0.02, fx + 0.68, y + 7.4, z + 0.02, yellow)
	P.box(fx, y + 6.81, z - 0.02, fx + 1.6, y + 6.99, z + 0.02, yellow)
	col.add_circle(x, z, 0.12, y - 1, y + 7)

## A window: white frame, glass (sometimes lit) and the cross bars (spröjs).
func _window(c: Vector3, n: Vector3, w: float, h: float, lit: float, frame: Color) -> void:
	var t := Vector3(0, 0, 1) if absf(n.x) > 0.5 else Vector3(1, 0, 0)
	var a := c - t * (w / 2 + 0.1) + n * 0.01
	var b := c + t * (w / 2 + 0.1) + n * 0.08
	WALL.box(minf(a.x, b.x), c.y - h / 2 - 0.1, minf(a.z, b.z), maxf(a.x, b.x), c.y + h / 2 + 0.1, maxf(a.z, b.z), frame)
	var g0 := c - t * (w / 2) + n * 0.08
	var g1 := c + t * (w / 2) + n * 0.1
	WIN.box(minf(g0.x, g1.x), c.y - h / 2, minf(g0.z, g1.z), maxf(g0.x, g1.x), c.y + h / 2, maxf(g0.z, g1.z), Color(_c(0x2e3a46), lit))
	var m0 := c - t * (w / 2) + n * 0.1
	var m1 := c + t * (w / 2) + n * 0.13
	WALL.box(minf(m0.x, m1.x), c.y - 0.03, minf(m0.z, m1.z), maxf(m0.x, m1.x), c.y + 0.03, maxf(m0.z, m1.z), frame)
	var v0 := c - t * 0.03 + n * 0.1
	var v1 := c + t * 0.03 + n * 0.13
	WALL.box(minf(v0.x, v1.x), c.y - h / 2, minf(v0.z, v1.z), maxf(v0.x, v1.x), c.y + h / 2, maxf(v0.z, v1.z), frame)
	# a sill under it, curtains drawn to the sides behind the glass, flowers on some sills
	var hs := absi(hash(Vector3i(int(c.x * 10.0), int(c.y * 10.0), int(c.z * 10.0))))
	var s0 := c - t * (w / 2 + 0.14) + Vector3(0, -h / 2 - 0.16, 0)
	var s1 := c + t * (w / 2 + 0.14) + n * 0.2 + Vector3(0, -h / 2 - 0.1, 0)
	WALL.box(minf(s0.x, s1.x), s0.y, minf(s0.z, s1.z), maxf(s0.x, s1.x), s1.y, maxf(s0.z, s1.z), frame)
	if hs % 5 != 0:
		var cur: Color = _c([0xf2efe6, 0xf2efe6, 0xe8dcc0, 0xc8d8e8, 0xd8b8a8, 0xe8e0a8][hs % 6])
		for e: float in [-1.0, 1.0]:
			var k0 := c + t * e * (w / 2 - 0.02) + n * 0.105
			var k1 := c + t * e * (w / 2 - 0.2) + n * 0.11
			WALL.box(minf(k0.x, k1.x), c.y - h / 2 + 0.05, minf(k0.z, k1.z), maxf(k0.x, k1.x), c.y + h / 2 - 0.02, maxf(k0.z, k1.z), cur)
	if hs % 7 == 0:
		var f0 := c - t * (w / 2) + n * 0.12 + Vector3(0, -h / 2 - 0.08, 0)
		var f1 := c + t * (w / 2) + n * 0.32 + Vector3(0, -h / 2 + 0.12, 0)
		P.box(minf(f0.x, f1.x), f0.y, minf(f0.z, f1.z), maxf(f0.x, f1.x), f1.y, maxf(f0.z, f1.z), _c(0x5a4030))
		for k in 5:
			var fp := c + t * ((k + 0.5) / 5.0 - 0.5) * w + n * 0.22 + Vector3(0, -h / 2 + 0.2, 0)
			P.box(fp.x - 0.08, fp.y - 0.06, fp.z - 0.08, fp.x + 0.08, fp.y + 0.08, fp.z + 0.08, _c([0xd84a5a, 0xe8c040, 0xf2f0ea, 0xc85ab8][(hs / 7 + k) % 4]))

## White barge boards along the two sloping edges of a gable end (in the plane x = xg or z = zg).
func _barge(p0: Vector3, top: Vector3, p1: Vector3, out: Vector3, colr: Color) -> void:
	for e in [[p0, top], [top, p1]]:
		var a: Vector3 = e[0] + out * 0.06
		var b: Vector3 = e[1] + out * 0.06
		var up := Vector3(0, 0.22, 0)
		WALL.face([a, b, b - up, a - up], out, colr)

# ---------- the red cabins with white corners ----------
func _cabin(x: float, z: float, w: float, d: float, along_x: bool, wall: Color, roof: Color, lit_chance := 0.5, flip := false) -> float:
	var hx := w / 2 if along_x else d / 2
	var hz := d / 2 if along_x else w / 2
	var lo := INF
	var hi := -INF
	for c in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		var h := terrain(x + c.x, z + c.y)
		lo = minf(lo, h); hi = maxf(hi, h)
	var y := hi + 0.35
	# each house its own: storeys, roof pitch, porch, veranda, door and trim colours, roof clutter.
	# Picked from a hash of the spot, not the shared random stream, so nothing else moves.
	var hs := absi(hash(Vector2i(int(x * 10.0), int(z * 10.0))))
	var pick := func(k: int, n: int) -> int: return (hs / [1, 7, 53, 397, 2851, 19937, 139663, 977087][k % 8]) % n
	var norwegian: bool = City.norway != null and City.norway.contains(x, z) and not (City.south != null and City.south.contains(x, z))
	var wallf := City.finish(wall, "clapboard" if norwegian or pick.call(0, 6) == 0 else "boards")
	var rooff := City.finish(roof, "roof")
	var white := _c(0xf4f2ec)
	var trim: Color = [white, white, white, white, _c(0x2f4a3a), _c(0xe8dcc0)][pick.call(1, 6)]
	if wall.get_luminance() > 0.6: trim = [white, _c(0x3a5a78), _c(0x8b2a1f), _c(0x4a6a4a)][pick.call(1, 4)]
	var doorc: Color = [white, _c(0x2f4a3a), _c(0x24456e), _c(0x7a2a22), _c(0x8a6a48), _c(0x3a3d40)][pick.call(2, 6)]
	WALL.box(x - hx, lo - 1.0, z - hz, x + hx, y, z + hz, City.finish(_c(0x6f6c68), "stone"))     # stone plinth
	var tall: bool = w >= 7.0 and pick.call(3, 10) < 3          # 1½ storeys: knee wall, windows up in the gables
	var wh := 3.4 if tall else 2.6
	WALL.box(x - hx + 0.03, y, z - hz + 0.03, x + hx - 0.03, y + wh, z + hz - 0.03, wallf)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var px: float = x + cx * hx
			var pz: float = z + cz * hz
			WALL.box(px - 0.1, y, pz - 0.1, px + 0.1, y + wh, pz + 0.1, trim)       # the corner boards (knutar)
	WALL.box(x - hx - 0.06, y + wh - 0.18, z - hz - 0.06, x + hx + 0.06, y + wh, z + hz + 0.06, trim)
	var rh: float = minf(hx, hz) * (0.75 + 0.1 * pick.call(4, 5))
	WALL.gable(x - hx, z - hz, x + hx, z + hz, y + wh, rh, 0.4, rooff, wallf, along_x)
	# barge boards on both gable ends
	if along_x:
		for e in [-1.0, 1.0]:
			var xg: float = x + e * (hx + 0.4)
			_barge(Vector3(xg, y + wh - 0.2, z - hz - 0.4), Vector3(xg, y + wh + rh, z), Vector3(xg, y + wh - 0.2, z + hz + 0.4), Vector3(e, 0, 0), trim)
	else:
		for e in [-1.0, 1.0]:
			var zg: float = z + e * (hz + 0.4)
			_barge(Vector3(x - hx - 0.4, y + wh - 0.2, zg), Vector3(x, y + wh + rh, zg), Vector3(x + hx + 0.4, y + wh - 0.2, zg), Vector3(0, 0, e), trim)
	# gutters along both eaves, downpipes at the corners
	var gut := _c(0x3a3d40) if pick.call(5, 3) > 0 else _c(0x8a8d90)
	for e in [-1.0, 1.0]:
		if along_x:
			var gz: float = z + e * (hz + 0.42)
			P.box(x - hx - 0.4, y + wh - 0.32, gz - 0.07, x + hx + 0.4, y + wh - 0.2, gz + 0.07, gut)
			for ex in [-1.0, 1.0]:
				var dx: float = x + ex * (hx - 0.25)
				P.box(dx - 0.04, y - 0.2, gz - 0.04 - e * 0.32, dx + 0.04, y + wh - 0.25, gz + 0.04 - e * 0.32, gut)
		else:
			var gx: float = x + e * (hx + 0.42)
			P.box(gx - 0.07, y + wh - 0.32, z - hz - 0.4, gx + 0.07, y + wh - 0.2, z + hz + 0.4, gut)
			for ez in [-1.0, 1.0]:
				var dz: float = z + ez * (hz - 0.25)
				P.box(gx - 0.04 - e * 0.32, y - 0.2, dz - 0.04, gx + 0.04 - e * 0.32, y + wh - 0.25, dz + 0.04, gut)
	# windows on the long sides, one on each gable (two, upstairs and down, in a taller house), the door
	var long_n := [Vector3(0, 0, 1), Vector3(0, 0, -1)] if along_x else [Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	if flip: long_n.reverse()      # the door on the other long side (towards a street there)
	var L := w
	for nrm in long_n:
		var cnt := 2 if L < 7 else 3
		for k in cnt:
			var t := (k + 0.5) / cnt - 0.5
			var c: Vector3 = Vector3(x, y + 1.45, z) + nrm * (hz if along_x else hx) + (Vector3(t * L, 0, 0) if along_x else Vector3(0, 0, t * L))
			if nrm == long_n[0] and k == cnt - 1: continue
			_window(c, nrm, 0.85, 1.05, 1.0 if R.next() < lit_chance else 0.0, trim)
	var dn: Vector3 = long_n[0]
	var dc := Vector3(x, y, z) + dn * (hz if along_x else hx) + (Vector3(L * 0.33, 0, 0) if along_x else Vector3(0, 0, L * 0.33))
	var dt := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var d0 := dc - dt * 0.5 + dn * 0.02
	var d1 := dc + dt * 0.5 + dn * 0.1
	WALL.box(minf(d0.x, d1.x), y, minf(d0.z, d1.z), maxf(d0.x, d1.x), y + 2.05, maxf(d0.z, d1.z), doorc)
	var f0 := dc - dt * 0.6 + dn * 0.01
	var f1 := dc + dt * 0.6 + dn * 0.08
	WALL.box(minf(f0.x, f1.x), y + 2.05, minf(f0.z, f1.z), maxf(f0.x, f1.x), y + 2.18, maxf(f0.z, f1.z), trim)
	# handle, and a lantern beside the door (lit at night)
	var hp := dc + dt * 0.32 + dn * 0.13
	P.box(hp.x - 0.04, y + 0.95, hp.z - 0.04, hp.x + 0.04, y + 1.05, hp.z + 0.04, _c(0xb8a060))
	var lp := dc - dt * 0.8 + dn * 0.12
	P.box(lp.x - 0.09, y + 1.75, lp.z - 0.09, lp.x + 0.09, y + 2.05, lp.z + 0.09, _c(0x2b2b2b))
	WIN.box(lp.x - 0.06, y + 1.79, lp.z - 0.06, lp.x + 0.06, y + 1.98, lp.z + 0.06, Color(_c(0xffe2a8), 1.0))
	# front step
	var s0 := dc - dt * 0.7 + dn * 0.0
	var s1 := dc + dt * 0.7 + dn * 0.9
	WALL.box(minf(s0.x, s1.x), lo - 0.5, minf(s0.z, s1.z), maxf(s0.x, s1.x), y - 0.02, maxf(s0.z, s1.z), City.finish(_c(0x8a8580), "stone"))
	# an entrance porch (farstukvist): a little gabled roof on two posts over the step
	if pick.call(6, 10) < 4:
		var pr0 := dc - dt * 0.95
		var pr1 := dc + dt * 0.95 + dn * 1.3
		var px0 := minf(pr0.x, pr1.x); var px1 := maxf(pr0.x, pr1.x)
		var pz0 := minf(pr0.z, pr1.z); var pz1 := maxf(pr0.z, pr1.z)
		for e in [-0.85, 0.85]:
			var pp: Vector3 = dc + dt * e + dn * 1.2
			WALL.box(pp.x - 0.06, y, pp.z - 0.06, pp.x + 0.06, y + 2.35, pp.z + 0.06, trim)
		WALL.gable(px0, pz0, px1, pz1, y + 2.35, 0.7, 0.12, rooff, wallf, not along_x)
		# railings either side of the step
		for e in [-0.85, 0.85]:
			var r0: Vector3 = dc + dt * e + dn * 0.1
			var r1: Vector3 = dc + dt * e + dn * 1.2
			P.box(minf(r0.x, r1.x) - 0.03, y + 0.85, minf(r0.z, r1.z) - 0.03, maxf(r0.x, r1.x) + 0.03, y + 0.92, maxf(r0.z, r1.z) + 0.03, trim)
	var gable_win := 1 if not tall else 2
	for e in [-1.0, 1.0]:
		for g in gable_win:
			var gc := Vector3(x, y + 1.5 + g * 1.9, z) + (Vector3(e * hx, 0, 0) if along_x else Vector3(0, 0, e * hz))
			var lit := (R.next() < lit_chance) if g == 0 else (float((hs / 11) % 100) / 100.0 < lit_chance * 0.6)
			_window(gc, Vector3(e, 0, 0) if along_x else Vector3(0, 0, e), 0.7, 0.9, 1.0 if lit else 0.0, trim)
	# a glazed veranda on one gable end (glasveranda), white-framed
	if w >= 6.5 and pick.call(7, 10) < 2:
		var e := 1.0 if hs % 2 == 0 else -1.0
		var vd := 2.2
		var v0: Vector3
		var v1: Vector3
		if along_x:
			v0 = Vector3(x + e * hx, y, z - hz * 0.7); v1 = Vector3(x + e * (hx + vd), y + 2.5, z + hz * 0.3)
		else:
			v0 = Vector3(x - hx * 0.7, y, z + e * hz); v1 = Vector3(x + hx * 0.3, y + 2.5, z + e * (hz + vd))
		var vx0 := minf(v0.x, v1.x); var vx1 := maxf(v0.x, v1.x); var vz0 := minf(v0.z, v1.z); var vz1 := maxf(v0.z, v1.z)
		WALL.box(vx0, lo - 0.5, vz0, vx1, y + 0.6, vz1, wallf)
		WIN.box(vx0 + 0.05, y + 0.6, vz0 + 0.05, vx1 - 0.05, y + 2.4, vz1 - 0.05, Color(_c(0x2e3a46), 1.0 if (hs / 13) % 3 == 0 else 0.0))
		for k in 5:
			var t := k / 4.0
			if along_x:
				var zz := lerpf(vz0, vz1, t)
				WALL.box(vx0 + (vd - 0.05 if e > 0 else 0.0), y + 0.6, zz - 0.04, vx0 + (vd if e > 0 else 0.05), y + 2.5, zz + 0.04, white)
			else:
				var xx := lerpf(vx0, vx1, t)
				WALL.box(xx - 0.04, y + 0.6, vz0 + (vd - 0.05 if e > 0 else 0.0), xx + 0.04, y + 2.5, vz0 + (vd if e > 0 else 0.05), white)
		WALL.box(vx0 - 0.1, y + 2.5, vz0 - 0.1, vx1 + 0.1, y + 2.65, vz1 + 0.1, white)
		col.add_box(vx0, vz0, vx1, vz1, lo - 0.5, y + 2.65)
	# chimney
	var chx := x + (hx * 0.3 if along_x else 0.0)
	var chz := z + (0.0 if along_x else hz * 0.3)
	var chc := white if pick.call(0, 3) > 0 else City.finish(_c(0x8a3a2a), "brick")
	WALL.box(chx - 0.3, y + wh + rh * 0.5, chz - 0.3, chx + 0.3, y + wh + rh + 0.8, chz + 0.3, chc)
	WALL.box(chx - 0.36, y + wh + rh + 0.8, chz - 0.36, chx + 0.36, y + wh + rh + 0.95, chz + 0.36, _c(0x2b2b2b))
	# roof clutter: a roof ladder up to the chimney (takstege), a TV aerial or a satellite dish
	var slope_n := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	if pick.call(2, 10) < 5:
		var lad := Vector3(chx, 0, chz)
		for k in 9:
			var t := k / 8.0
			var off := (hz if along_x else hx) * (1.0 - t) + 0.05
			var py := y + wh + rh * t + 0.12
			var a := lad + slope_n * off - (Vector3(0.22, 0, 0) if along_x else Vector3(0, 0, 0.22))
			var b := lad + slope_n * off + (Vector3(0.22, 0, 0) if along_x else Vector3(0, 0, 0.22))
			P.box(minf(a.x, b.x) - 0.02, py, minf(a.z, b.z) - 0.02, maxf(a.x, b.x) + 0.02, py + 0.04, maxf(a.z, b.z) + 0.02, _c(0x1e1f20))
	var ant: int = pick.call(3, 10)
	if ant < 2:
		var ap := Vector3(chx, y + wh + rh + 0.95, chz)
		P.box(ap.x - 0.025, ap.y, ap.z - 0.025, ap.x + 0.025, ap.y + 1.6, ap.z + 0.025, _c(0x9a9da0))
		for k in 4:
			var ay := ap.y + 1.0 + k * 0.18
			var hl := 0.5 - k * 0.08
			if along_x: P.box(ap.x - 0.015, ay, ap.z - hl, ap.x + 0.015, ay + 0.03, ap.z + hl, _c(0x9a9da0))
			else: P.box(ap.x - hl, ay, ap.z - 0.015, ap.x + hl, ay + 0.03, ap.z + 0.015, _c(0x9a9da0))
	elif ant < 4:
		# the dish on a wall bracket at the back, tilted up toward the southern sky
		var sp := Vector3(x, y + wh - 0.6, z) + (-dn) * ((hz if along_x else hx) + 0.35) + dt * (L * 0.25)
		var bk := Vector3(x, y + wh - 0.6, z) + (-dn) * ((hz if along_x else hx)) + dt * (L * 0.25)
		P.box(minf(sp.x, bk.x) - 0.03, sp.y - 0.03, minf(sp.z, bk.z) - 0.03, maxf(sp.x, bk.x) + 0.03, sp.y + 0.03, maxf(sp.z, bk.z) + 0.03, _c(0x8a8d90))
		var up := Vector3(0, 0.3, 0)
		var sd := dt * 0.3
		var o := -dn * 0.08
		P.face([sp - sd - up + o * 0.0, sp + sd - up, sp + sd + up + o, sp - sd + up + o], -dn + Vector3(0, 0.5, 0), _c(0xe4e4e0))
	col.add_box(x - hx - 0.15, z - hz - 0.15, x + hx + 0.15, z + hz + 0.15, lo - 1.0, y + wh + rh)
	return y

## Walks outward from (x,z) along the four axes and returns [shore point, direction] for the nearest water.
func _to_water(x: float, z: float, maxd := 60.0) -> Array:
	var best := []
	var bd := maxd
	for dir in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var k := 2.0
		while k < bd:
			var p: Vector2 = Vector2(x, z) + dir * k
			if terrain(p.x, p.y) < -0.9:
				bd = k
				best = [Vector2(x, z) + dir * maxf(0.0, k - 2.0), dir]
				break
			k += 1.0
	return best

## A jetty from the shore point outward, `len` metres long, 1.8 m wide.
func _jetty_out(shore: Vector2, dir: Vector2, length: float, wide := 1.8) -> Vector2:
	var end := shore + dir * length
	var a := shore - Vector2(dir.y, dir.x).abs() * wide / 2
	var b := end + Vector2(dir.y, dir.x).abs() * wide / 2
	_jetty(minf(a.x, b.x), minf(a.y, b.y), maxf(a.x, b.x), maxf(a.y, b.y))
	return end

func _rowboat(p: Vector2, along_x: bool) -> void:
	var hull := Boat.hull_mesh(3.6, 1.3, 0.55, City.hexc(0x9a6a40), City.hexc(0x6a4a2c), City.hexc(0x8a6a4a))
	var mi := MeshInstance3D.new()
	mi.mesh = hull
	mi.position = Vector3(p.x, City.WATER_Y + 0.05, p.y)
	mi.rotation.y = PI / 2 if along_x else 0.0
	cur.add_child(mi)

func _cabins(isl: Dictionary) -> void:
	var red := _c(0x8b2a1f)
	var roofs := [_c(0x2b2d30), _c(0x2b2d30), _c(0x8e3a28)]
	var clear := []
	var n: int = 9 if isl.name == "Rödholmen" else 2
	var tries := 0
	var placed := []
	while placed.size() < n and tries < 400:
		tries += 1
		var a := R.next() * TAU
		var r: float = (0.45 + R.next() * 0.35)
		var x: float = isl.c.x + cos(a) * isl.rx * r
		var z: float = isl.c.y + sin(a) * isl.rz * r
		var h := terrain(x, z)
		if h < 1.0 or h > isl.h * 0.8: continue
		var ok := true
		for q in placed:
			if q.distance_to(Vector2(x, z)) < 26: ok = false
		if not ok or Vector2(x, z).distance_to(stops[4].shore) < 30: continue
		var flat := absf(terrain(x + 4, z) - terrain(x - 4, z)) + absf(terrain(x, z + 4) - terrain(x, z - 4))
		if flat > 3.0: continue
		placed.append(Vector2(x, z))
		var w := 7.0 + R.next() * 3.0
		var d := 5.0 + R.next() * 1.5
		var water := _to_water(x, z)
		var along_x: bool = water.is_empty() or absf(water[1].y) > 0.5
		var y := _cabin(x, z, w, d, along_x, red, roofs[int(R.next() * 3)], 0.6)
		var roll := R.next()
		var gr := _garden(x, z, w, d, along_x, "picket" if roll < 0.5 else ("gards" if roll < 0.85 else ""), 4.0 + R.next() * 2.0, true)
		clear.append([Vector2(x, z), maxf(12.0, gr)])
		_flag(x + (w / 2 + 3.0 if along_x else 4.0), z + (3.0 if along_x else w / 2 + 3.0), terrain(x + 4, z + 4))
		if not water.is_empty():
			var end := _jetty_out(water[0], water[1], 9.0 + R.next() * 5.0)
			if R.next() < 0.7: _rowboat(end + Vector2(water[1].y, water[1].x).abs() * 2.0, absf(water[1].x) > 0.5)
			# on the rocks by the jetty: an upturned boat or a kayak, a bench to watch the sunset from
			var rp: Vector2 = water[0] - water[1] * 2.5 + Vector2(water[1].y, -water[1].x) * 3.0
			var ry := terrain(rp.x, rp.y)
			var rr := Props.R.new(hash(rp))
			if ry > 0.3:
				if rr.f() < 0.6: Props.upturned_boat(P, Vector3(rp.x, ry, rp.y), atan2(water[1].x, water[1].y) + PI / 2, rr)
				else:
					var kc: Color = rr.pick([_c(0xe8c020), _c(0xd84a2a), _c(0x2a8ac8)])
					var kd := Vector3(water[1].y, 0, -water[1].x)
					Props.lying(P, Vector3(rp.x, ry + 0.18, rp.y), kd, 0.22, 4.2, kc, kc, 6)
			var bq: Vector2 = water[0] - water[1] * 1.5 - Vector2(water[1].y, -water[1].x) * 3.0
			var by := terrain(bq.x, bq.y)
			if by > 0.3:
				var fwd := Vector3(water[1].x, 0, water[1].y)
				var side := Vector3(water[1].y, 0, -water[1].x)
				Props._obox(P, Vector3(bq.x, by + 0.45, bq.y), side * 0.8, fwd * 0.22, 0.03, _c(0x8a6a48))
				Props._obox(P, Vector3(bq.x, by + 0.75, bq.y) - fwd * 0.22, side * 0.8, fwd * 0.03, 0.2, _c(0x8a6a48))
				for e: float in [-0.7, 0.7]:
					Props.bar(P, Vector3(bq.x, by, bq.y) + side * e, Vector3(bq.x, by + 0.45, bq.y) + side * e, 0.03, _c(0x6a5038))
			# a little red boathouse or a sauna by the water
			if R.next() < 0.6:
				var sp: Vector2 = water[0] - water[1] * 4.0 + Vector2(water[1].y, water[1].x) * 6.0
				if terrain(sp.x, sp.y) > 0.2:
					_cabin(sp.x, sp.y, 3.6, 3.0, along_x, red, _c(0x2b2d30), 0.2)
					clear.append([sp, 6.0])
	if isl.name == "Rödholmen":
		places.append(["Rödholmen bastu", placed[0].x if not placed.is_empty() else isl.c.x, placed[0].y if not placed.is_empty() else isl.c.y, 20.0, "Rödholmen"])
	_forest(isl, 0.9, clear)

# ---------- Stadsholmen, the old town ----------
func _old_town(isl: Dictionary) -> void:
	var c: Vector2 = isl.c
	var y := PLAT_OLD
	var stucco := [0xd8a24a, 0xc76a35, 0xe3c06a, 0xb2492f, 0xe6d3b0, 0xc98a6a, 0xd9b26c, 0xcf7f4f, 0xe8d8a8]
	var white := _c(0xf0ece2)
	var clear := []
	var built: Array[Rect2] = []
	# quays along the shore: a stone edge on the east side where the ferry calls
	for bx in range(-3, 3):
		for bz in range(-3, 3):
			var bc: Vector2 = c + Vector2(bx * 50 + 25, bz * 40 + 20)
			var inside := true
			for o in [Vector2(-22, -16), Vector2(22, -16), Vector2(22, 16), Vector2(-22, 16)]:
				var q: Vector2 = bc + o
				if _island_h(isl, q.x, q.y) < y - 0.2: inside = false
			if not inside: continue
			built.append(Rect2(bc - Vector2(22, 16), Vector2(44, 32)))
			if bc.distance_to(c + Vector2(25, 20)) < 10:      # Stortorget, the square
				_square(bc, y)
				clear.append([bc, 22.0])
				continue
			if bx == 1 and bz == -2:                            # the palace takes a double block
				_palace(bc + Vector2(-25, 0), y)
				continue
			if bx == 2 and bz == -2: continue
			if bx == -2 and bz == 0:                            # the church
				_church(bc, y)
				continue
			_block(bc, 44.0, 32.0, y, stucco, white)
	_old_streets(isl, y)
	_old_park(isl, y, built)
	places.append(["Stortorget", c.x + 25, c.y + 20, 25.0, "Stadsholmen"])
	parked.append([c.x - 70, c.y + 60, PI / 2])
	parked.append([c.x - 70, c.y + 66, PI / 2])
	# the speedboat's jetty on the south shore
	var sh := _shore_from(c + Vector2(-20, 40), Vector2(0, 1))
	var end := _jetty_out(sh, Vector2(0, 1), 16.0, 2.2)
	speedboat_spawn = Transform3D(Basis(Vector3.UP, 0.0), Vector3(end.x + 2.6, City.WATER_Y, end.y - 5))
	_label("BÅTPLATS", Vector3(sh.x - 1.4, DECK_Y + 1.2, sh.y + 1), 0.5, Color.WHITE, PI / 2, 6)

## Cobbled streets in the gaps between the old town's blocks, cut to the flat top of the island,
## plus sloping roads that climb from each bridge landing up to the nearest street corner.
func _old_streets(isl: Dictionary, y: float) -> void:
	var c: Vector2 = isl.c
	var cobble := _c(0x77716a)
	var on_top := func(p: Vector2) -> bool: return _island_h(isl, p.x, p.y) >= y - 0.15
	var palace := Rect2(c + Vector2(0, -80), Vector2(100, 40))
	var square := Rect2(c + Vector2(25 - 18, 20 - 14), Vector2(36, 28))
	var nodes := {}
	var segs := []
	# north-south lanes (6 m between blocks) and east-west lanes (8 m)
	for i in range(-3, 4):
		for j in range(-3, 3):
			segs.append([c + Vector2(i * 50, j * 40), c + Vector2(i * 50, (j + 1) * 40), 3.0])
	for j in range(-3, 4):
		for i in range(-3, 3):
			segs.append([c + Vector2(i * 50, j * 40), c + Vector2((i + 1) * 50, j * 40), 4.0])
	for sg in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var hw: float = sg[2]
		var mid := (a + b) / 2
		if palace.has_point(mid) or square.has_point(mid): continue
		var ok := true
		var nrm := (b - a).normalized().orthogonal()
		for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
			for o in [hw + 1.0, -hw - 1.0]:
				if not on_top.call(a.lerp(b, t) + nrm * o): ok = false
		if not ok: continue
		var x0 := minf(a.x, b.x) - hw
		var x1 := maxf(a.x, b.x) + hw
		var z0 := minf(a.y, b.y) - hw
		var z1 := maxf(a.y, b.y) + hw
		DEC.box(x0, y + 0.01, z0, x1, y + 0.04, z1, cobble)
		nodes[a] = true
		nodes[b] = true
	# bridge landings: follow the bridge's line inland, then turn to the nearest corner
	for br in bridges:
		for end in [[br.a, br.b], [br.b, br.a]]:
			var p: Vector2 = end[0]
			if _island_h(isl, p.x, p.y) < City.WATER_Y: continue
			var dir: Vector2 = (end[0] - end[1]).normalized()
			var q := p
			var k := 0
			while k < 80 and not on_top.call(q):
				q += dir * 2.0
				k += 1
			var best := q
			var bd := INF
			for n in nodes:
				var d: float = (n as Vector2).distance_to(q)
				if d < bd: bd = d; best = n
			_drape_road(p - dir * 1.0, q, 5.0, cobble)
			_drape_road(q, best, 4.0, cobble)

## Slottsparken: the open ground between the old town's houses and the shore becomes a park,
## with lawns, a gravel walk looping round the island, oaks, birches, benches and lamps.
func _old_park(isl: Dictionary, y: float, built: Array[Rect2]) -> void:
	var c: Vector2 = isl.c
	var near_built := func(p: Vector2, m: float) -> bool:
		for r in built:
			if r.grow(m).has_point(p): return true
		return false
	var flat := func(p: Vector2) -> bool: return _island_h(isl, p.x, p.y) >= y - 0.15
	# lawns: 4 m cells on the flat top away from the houses and streets, merged into runs per row
	var cs := 4.0
	var g1 := _c(0x5f8a3c)
	var g2 := _c(0x76a04a)
	var nz := FastNoiseLite.new()
	nz.seed = 77; nz.frequency = 0.03
	var z: float = c.y - isl.rz * 1.3
	while z < c.y + isl.rz * 1.3:
		var run_x := NAN
		var x: float = c.x - isl.rx * 1.3
		while x < c.x + isl.rx * 1.3 + cs:
			var m := Vector2(x + cs / 2, z + cs / 2)
			var ok: bool = x < c.x + isl.rx * 1.3 and not near_built.call(m, 8.0) and flat.call(Vector2(x, z)) and flat.call(Vector2(x + cs, z)) and flat.call(Vector2(x, z + cs)) and flat.call(Vector2(x + cs, z + cs))
			if ok and is_nan(run_x): run_x = x
			elif not ok and not is_nan(run_x):
				var tint := g1.lerp(g2, 0.5 + 0.5 * nz.get_noise_2d((run_x + x) / 2, z))
				DEC.top(run_x, z, x, z + cs, y + 0.03, tint)
				run_x = NAN
			x += cs
		z += cs
	# a gravel walk looping round the island halfway between the houses and the edge of the flat top
	var loop := []
	for k in 36:
		var a := TAU * k / 36.0
		var d := Vector2(cos(a), sin(a))
		var r_built := 0.0
		var r_edge := 0.0
		var r := 0.0
		while r < 260.0:
			var p := c + d * r
			if near_built.call(p, 8.0): r_built = r
			if flat.call(p): r_edge = r
			elif r > r_built + 4.0: break
			r += 2.0
		if r_edge - r_built > 18.0: loop.append(c + d * (r_built + r_edge) / 2.0)
		else: loop.append(null)
	var walk := []
	var gravel := _c(0xc9bb96)
	for k in loop.size():
		var a = loop[k]
		var b = loop[(k + 1) % loop.size()]
		if a == null or b == null: continue
		_path(a, b, 1.6, gravel)
		walk.append([a, b])
	# benches and lamps along the walk
	var wood := _c(0x6a4a2e)
	var iron := _c(0x2a2c2e)
	for k in walk.size():
		var a: Vector2 = walk[k][0]
		var b: Vector2 = walk[k][1]
		var dir := (b - a).normalized()
		var side := dir.orthogonal()
		var p := a.lerp(b, 0.5) + side * 3.0
		var py := terrain(p.x, p.y)
		if k % 2 == 0:
			# bench facing the walk
			var q0 := p - dir * 1.0
			var q1 := p + dir * 1.0
			P.box(minf(q0.x, q1.x) - 0.25, py + 0.42, minf(q0.y, q1.y) - 0.25, maxf(q0.x, q1.x) + 0.25, py + 0.5, maxf(q0.y, q1.y) + 0.25, wood)
			P.box(p.x - 0.1, py, p.y - 0.1, p.x + 0.1, py + 0.42, p.y + 0.1, iron)
		else:
			P.box(p.x - 0.07, py, p.y - 0.07, p.x + 0.07, py + 3.4, p.y + 0.07, iron)
			P.box(p.x - 0.22, py + 3.4, p.y - 0.22, p.x + 0.22, py + 3.8, p.y + 0.22, _c(0xfff0c8))
	# trees: oaks and lindens (oaks) with some birches, kept off the walk, the streets and each other
	var placed := []
	var walk_d := func(p: Vector2) -> float:
		var best := INF
		for w in walk: best = minf(best, _seg_dist(p, w[0], w[1]))
		return best
	for k in 900:
		var p := c + Vector2((R.next() * 2 - 1) * isl.rx * 1.2, (R.next() * 2 - 1) * isl.rz * 1.2)
		if not flat.call(p) or near_built.call(p, 10.0): continue
		if walk_d.call(p) < 4.5: continue
		var on_road := false
		for rd in _roads:
			if _seg_dist(p, rd[0], rd[1]) < rd[2] + 4.0: on_road = true; break
		if on_road: continue
		var crowd := false
		for q in placed:
			if p.distance_to(q) < 9.0: crowd = true; break
		if crowd: continue
		placed.append(p)
		if R.next() < 0.7: _tree("oak", p.x, p.y, 0.75 + R.next() * 0.5)
		else: _tree("birch", p.x, p.y, 0.7 + R.next() * 0.4)

## A road strip laid on the terrain in short pieces, so it follows slopes instead of floating.
var _roads := []   # [a, b, hw] of every draped road, so trees can keep off them
var _paths := []   # [a, b, hw] of the footpaths (only grass and props look at these)

func _drape_road(a: Vector2, b: Vector2, hw: float, colr: Color) -> void:
	_roads.append([a, b, hw])
	var L := a.distance_to(b)
	if L < 0.5: return
	var dir := (b - a) / L
	var nrm := dir.orthogonal() * hw
	var n := maxi(1, int(L / 2.0))
	var gy := func(p: Vector2) -> float: return maxf(terrain(p.x, p.y), deck(p.x, p.y)) + 0.06
	for k in n:
		var p0 := a + dir * (L * k / n)
		var p1 := a + dir * (L * (k + 1) / n)
		var pts := []
		for q in [p0 + nrm, p1 + nrm, p1 - nrm, p0 - nrm]:
			pts.append(Vector3(q.x, gy.call(q), q.y))
		DEC.face(pts, Vector3.UP, colr)
## Walks from inside an island in `dir` until the ground drops to the water; returns the shore point.
func _shore_from(p: Vector2, dir: Vector2) -> Vector2:
	var k := 0.0
	while k < 400:
		var q := p + dir * k
		if terrain(q.x, q.y) < -0.9: return p + dir * maxf(0.0, k - 1.5)
		k += 1.0
	return p

func _block(bc: Vector2, w: float, d: float, y: float, palette: Array, white: Color) -> void:
	# narrow houses all round the block, courtyard in the middle
	var depth := 10.0
	for side in 4:
		var along_x := side < 2
		var L := w if along_x else d - depth * 2
		var x := -L / 2
		while x < L / 2 - 0.5:
			var hw := minf(6.0 + R.next() * 5.0, L / 2 - x)
			var floors := 4 + int(R.next() * 3)
			var hh := floors * 3.1 + 1.0
			var colr := _c(palette[int(R.next() * palette.size())])
			var x0: float
			var z0: float
			var x1: float
			var z1: float
			var nrm: Vector3
			if along_x:
				x0 = bc.x + x; x1 = bc.x + x + hw
				z0 = bc.y - d / 2 if side == 0 else bc.y + d / 2 - depth
				z1 = z0 + depth
				nrm = Vector3(0, 0, -1) if side == 0 else Vector3(0, 0, 1)
			else:
				z0 = bc.y + x; z1 = bc.y + x + hw
				x0 = bc.x - w / 2 if side == 2 else bc.x + w / 2 - depth
				x1 = x0 + depth
				nrm = Vector3(-1, 0, 0) if side == 2 else Vector3(1, 0, 0)
			WALL.box(x0, y - 0.5, z0, x1, y + hh, z1, City.finish(colr, "render"))
			var roofc := _c(0x3a3b3d) if R.next() < 0.7 else _c(0x5f8f7a)
			WALL.gable(x0, z0, x1, z1, y + hh, depth * 0.35, 0.25, roofc, colr, not along_x)
			WALL.box(x0 - 0.05, y + hh - 0.3, z0 - 0.05, x1 + 0.05, y + hh, z1 + 0.05, white)  # cornice
			# windows on the street side, a shop front on the ground floor
			var fc := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2) + nrm * (depth / 2)
			var t := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
			var cnt := maxi(1, int(hw / 2.4))
			for f in range(1, floors):
				for k in cnt:
					var off := ((k + 0.5) / cnt - 0.5) * hw
					_window(fc + t * off + Vector3(0, y + 1.6 + f * 3.1, 0), nrm, 0.95, 1.5, 1.0 if R.next() < 0.45 else 0.0, white)
			var s0 := fc - t * (hw * 0.35) + nrm * 0.02
			var s1 := fc + t * (hw * 0.35) + nrm * 0.1
			WIN.box(minf(s0.x, s1.x), y + 0.4, minf(s0.z, s1.z), maxf(s0.x, s1.x), y + 2.6, maxf(s0.z, s1.z), Color(_c(0x3a3020), 1.0))
			# the shop's sign over its window, a blade sign now and then, a tub of flowers by the door
			var hs := absi(hash(Vector2i(int(fc.x * 4.0), int(fc.z * 4.0))))
			if hs % 4 != 0:
				var sw := minf(hw * 0.7, 3.6)
				Signs.add(fc + nrm * 0.06 + Vector3(0, y + 3.05, 0), t, nrm, sw, sw / 4.0, Signs.pick("sweden", hs / 4), 0.7)
				if hs % 5 == 0: Signs.blade(fc + t * (hw * 0.45) + Vector3(0, y + 3.6, 0), t, nrm, Signs.pick("sweden", hs / 9), P)
				if hs % 3 == 0:
					var tp := fc - t * (hw * 0.42) + nrm * 0.45
					Props.cyl(P, Vector3(tp.x, y, tp.z), 0.28, 0.42, _c(0x5a5d61), 8)
					Props.cyl(P, Vector3(tp.x, y + 0.42, tp.z), 0.25, 0.2, _c([0xd84a5a, 0xe8c040, 0xf2f0ea, 0x9a5ac8][hs % 4]), 8)
			col.add_box(x0, z0, x1, z1, y - 1, y + hh)
			x += hw

func _square(bc: Vector2, y: float) -> void:
	DEC.box(bc.x - 18, y + 0.01, bc.y - 14, bc.x + 18, y + 0.03, bc.y + 14, _c(0x9a948a))
	P.box(bc.x - 1.5, y, bc.y - 1.5, bc.x + 1.5, y + 0.8, bc.y + 1.5, _c(0x7d7a74))
	P.box(bc.x - 0.3, y + 0.8, bc.y - 0.3, bc.x + 0.3, y + 2.2, bc.y + 0.3, _c(0x6a6864))
	col.add_box(bc.x - 1.5, bc.y - 1.5, bc.x + 1.5, bc.y + 1.5, y - 1, y + 2.2)
	for k in 4:
		var a := k * TAU / 4 + 0.6
		_tree("birch", bc.x + cos(a) * 11, bc.y + sin(a) * 9, 0.75)

func _palace(bc: Vector2, y: float) -> void:
	var stone := _c(0xc6b08a)
	var white := _c(0xece4d2)
	var w := 92.0
	var d := 34.0
	var wing := 13.0
	var hh := 21.0
	for r in [[bc.x - w / 2, bc.y - d / 2, bc.x + w / 2, bc.y - d / 2 + wing], [bc.x - w / 2, bc.y + d / 2 - wing, bc.x + w / 2, bc.y + d / 2],
			[bc.x - w / 2, bc.y - d / 2, bc.x - w / 2 + wing, bc.y + d / 2], [bc.x + w / 2 - wing, bc.y - d / 2, bc.x + w / 2, bc.y + d / 2]]:
		WALL.box(r[0], y - 0.5, r[1], r[2], y + hh, r[3], stone)
		P.box(r[0] - 0.3, y + hh, r[1] - 0.3, r[2] + 0.3, y + hh + 1.2, r[3] + 0.3, white)   # balustrade
		col.add_box(r[0], r[1], r[2], r[3], y - 1, y + hh)
	for f in 4:
		var k := 0
		while k < 15:
			var x := bc.x - w / 2 + 4 + k * 6.0
			_window(Vector3(x, y + 3 + f * 4.6, bc.y + d / 2), Vector3(0, 0, 1), 1.2, 2.2, 1.0 if R.next() < 0.3 else 0.0, white)
			_window(Vector3(x, y + 3 + f * 4.6, bc.y - d / 2), Vector3(0, 0, -1), 1.2, 2.2, 1.0 if R.next() < 0.3 else 0.0, white)
			k += 1
	places.append(["Slottet", bc.x, bc.y, 55.0, "Stadsholmen"])

func _church(bc: Vector2, y: float) -> void:
	var ochre := _c(0xc8823e)
	var copper := _c(0x5f9a84)
	WALL.box(bc.x - 10, y - 0.5, bc.y - 14, bc.x + 10, y + 16, bc.y + 14, ochre)
	WALL.gable(bc.x - 10, bc.y - 14, bc.x + 10, bc.y + 14, y + 16, 8.0, 0.4, _c(0x3a3b3d), ochre, false)
	WALL.box(bc.x - 5, y - 0.5, bc.y - 22, bc.x + 5, y + 36, bc.y - 13, ochre)
	WALL.pyramid(bc.x, bc.y - 17.5, 5.4, y + 36, 6.0, copper)
	WALL.box(bc.x - 1.6, y + 42, bc.y - 19.1, bc.x + 1.6, y + 46, bc.y - 15.9, copper)
	WALL.pyramid(bc.x, bc.y - 17.5, 1.8, y + 46, 9.0, copper)
	for k in 3:
		_window(Vector3(bc.x + 10, y + 8, bc.y - 8 + k * 8), Vector3(1, 0, 0), 1.6, 5.0, 1.0, _c(0xe8dcc0))
		_window(Vector3(bc.x - 10, y + 8, bc.y - 8 + k * 8), Vector3(-1, 0, 0), 1.6, 5.0, 1.0, _c(0xe8dcc0))
	disc_clock(bc, y)
	col.add_box(bc.x - 10, bc.y - 14, bc.x + 10, bc.y + 14, y - 1, y + 20)
	col.add_box(bc.x - 5, bc.y - 22, bc.x + 5, bc.y - 13, y - 1, y + 50)
	places.append(["Storkyrkan", bc.x, bc.y, 30.0, "Stadsholmen"])

func disc_clock(bc: Vector2, y: float) -> void:
	for side in [-1.0, 1.0]:
		var l := _label("XII\nIX    III\nVI", Vector3(bc.x + side * 5.05, y + 30, bc.y - 17.5), 0.6, Color(0.95, 0.85, 0.4), side * PI / 2)
		l.outline_size = 0

# ---------- Lustgården ----------
func _park(isl: Dictionary) -> void:
	var c: Vector2 = isl.c
	var clear := []
	# the funfair on the south-west shore, facing the water
	var ff := c + Vector2(-125, 105)
	var fy := terrain(ff.x, ff.y)
	DEC.box(ff.x - 40, fy + 0.05, ff.y - 22, ff.x + 40, fy + 0.08, ff.y + 22, _c(0xb8a888))
	clear.append([ff, 50.0])
	_ferris(ff + Vector2(-18, 8), fy)
	_drop_tower(ff + Vector2(22, 6), fy)
	for k in 6:
		var px := ff.x - 30 + k * 11.0
		var pz := ff.y - 14.0
		var cols := [0xd8402a, 0x2a7ad8, 0xe8c02a, 0x2aa85a, 0xd84aa8, 0xe8e8e0]
		WALL.box(px - 3.5, fy, pz - 3, px + 3.5, fy + 3.2, pz + 3, _c(cols[k]))
		WALL.gable(px - 3.5, pz - 3, px + 3.5, pz + 3, fy + 3.2, 1.6, 0.3, _c(0xf0eee6), _c(cols[k]), true)
		WIN.box(px - 2.5, fy + 0.4, pz + 3.0, px + 2.5, fy + 2.4, pz + 3.08, Color(_c(0x5a3a1a), 1.0))
		col.add_box(px - 3.5, pz - 3, px + 3.5, pz + 3, fy - 1, fy + 4.8)
	var gl := _label("GRÖNA ÄNGEN", Vector3(ff.x, fy + 8, ff.y - 24), 3.0, Color("f0e04a"), 0.0, 10)
	gl.outline_modulate = Color("8a1a2a")
	places.append(["Gröna Ängen", ff.x, ff.y, 55.0, "Lustgården"])
	# museum and villas
	var mu := c + Vector2(-80, -60)
	var my := terrain(mu.x, mu.y) - 0.5
	WALL.box(mu.x - 30, my - 1, mu.y - 14, mu.x + 30, my + 14, mu.y + 14, _c(0xb06a4a))
	WALL.gable(mu.x - 30, mu.y - 14, mu.x + 30, mu.y + 14, my + 14, 7.0, 0.4, _c(0x5f8f7a), _c(0xb06a4a), true)
	WALL.box(mu.x - 6, my - 1, mu.y - 18, mu.x + 6, my + 26, mu.y - 10, _c(0xb06a4a))
	WALL.pyramid(mu.x, mu.y - 14, 6.4, my + 26, 8.0, _c(0x5f8f7a))
	for k in 8:
		_window(Vector3(mu.x - 26 + k * 7.4, my + 6, mu.y + 14), Vector3(0, 0, 1), 1.6, 3.4, 1.0, _c(0xe8dcc0))
	col.add_box(mu.x - 30, mu.y - 18, mu.x + 30, mu.y + 14, my - 1, my + 26)
	clear.append([mu, 40.0])
	places.append(["Museet", mu.x, mu.y, 40.0, "Lustgården"])
	for v in [Vector2(40, -30), Vector2(90, 30), Vector2(-10, 40), Vector2(140, -40)]:
		var p: Vector2 = c + v
		var colr := _c([0xe6d08a, 0xf0ece0, 0xe8c06a, 0xd8e0e8][int(R.next() * 4)])
		_cabin(p.x, p.y, 12.0, 9.0, true, colr, _c(0x3a3b3d), 0.6)
		var gr := _garden(p.x, p.y, 12.0, 9.0, true, "picket", 5.5, false)
		clear.append([p, maxf(16.0, gr)])
	# lawns with oaks to the west, forest on the higher east end
	for k in 90:
		var p := c + Vector2(-200 + R.next() * 260, -120 + R.next() * 260)
		if terrain(p.x, p.y) < 0.8: continue
		var skip := false
		for cl in clear:
			if p.distance_to(cl[0]) < cl[1]: skip = true
		if not skip: _tree("oak", p.x, p.y, 0.8 + R.next() * 0.5)
	var east := isl.duplicate()
	east.c = c + Vector2(130, 0)
	east.rx = 110.0
	east.rz = 140.0
	_forest(east, 0.9, clear)
	# a gravel road from the bridge to the funfair and on to the east
	var path := [bridges[1].b + Vector2(10, 10), c + Vector2(-140, -40), c + Vector2(-140, 60), ff + Vector2(0, -30), c + Vector2(20, 60), c + Vector2(160, 40)]
	for i in path.size() - 1:
		_path(path[i], path[i + 1], 2.6, _c(0xc4b590))
	parked.append([c.x - 120, c.y - 30, 0.0])
	parked.append([c.x - 113, c.y - 30, 0.0])

func _path(a: Vector2, b: Vector2, hw: float, colr: Color, spacing := 4.0) -> void:
	_paths.append([a, b, hw])
	var n := maxi(1, int(a.distance_to(b) / spacing))
	var dir := (b - a).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	for k in n:
		var p0 := a.lerp(b, float(k) / n)
		var p1 := a.lerp(b, float(k + 1) / n)
		var q := [p0 + nrm * hw, p1 + nrm * hw, p1 - nrm * hw, p0 - nrm * hw]
		var pts := []
		for v in q: pts.append(Vector3(v.x, terrain(v.x, v.y) + 0.06, v.y))
		DEC.face(pts, Vector3.UP, colr)
	# along the longer paths (not the garden paths): a bench with a bin, or a bin on its own
	var L := a.distance_to(b)
	if L > 14.0 and hw > 0.8:
		var hs := absi(hash(Vector2i(int(a.x + b.x), int(a.y + b.y))))
		for t in range(1, int(L / 22.0) + 1):
			var hk := absi(hash(Vector3i(int(a.x), int(b.y), t)))
			if hk % 3 == 0: continue
			var sd := 1.0 if hk % 2 == 0 else -1.0
			var q := a + dir * minf(t * 22.0 - 8.0, L - 3.0) + nrm * sd * (hw + 0.9)
			var gy := terrain(q.x, q.y)
			if gy < 0.4 or col.hits(q.x, q.y, gy + 0.6, 0.8): continue
			var face := atan2(-nrm.x * sd, -nrm.y * sd)
			var rr := Props.R.new(hk + hs)
			if hk % 5 < 3:
				Props.bench(P, Vector3(q.x, gy, q.y), face)
				col.add_circle(q.x, q.y, 0.6, gy, gy + 0.9)
				var bq := q + dir * 1.3
				Props.bin(P, Vector3(bq.x, terrain(bq.x, bq.y), bq.y), face, rr)
			else:
				Props.bin(P, Vector3(q.x, gy, q.y), face, rr)
				col.add_circle(q.x, q.y, 0.25, gy, gy + 1.1)

func _ferris(p: Vector2, y: float) -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.9, 0.9, 0.92)
	steel.metallic = 0.6
	steel.roughness = 0.4
	var hub := Vector3(p.x, y + 22, p.y)
	for sx in [-1.0, 1.0]:
		for dz in [-1.0, 1.0]:
			_strut(Vector3(p.x + sx * 1.6, y, p.y + dz * 9), hub + Vector3(sx * 1.6, 0, 0), steel)
	var wheel := Node3D.new()
	wheel.position = hub
	cur.add_child(wheel)
	var gondolas := []
	var gc := [0xd8402a, 0x2a7ad8, 0xe8c02a, 0x2aa85a, 0xd84aa8, 0xf08a2a]
	for k in 16:
		var a := TAU * k / 16
		var spoke := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 20.0, 0.12)
		spoke.mesh = bm
		spoke.material_override = steel
		spoke.position = Vector3(0, sin(a), cos(a)) * 10.0
		spoke.rotation.x = -a
		wheel.add_child(spoke)
		var rim := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(0.18, 0.18, 4.0)
		rim.mesh = rb
		rim.material_override = steel
		rim.position = Vector3(0, sin(a + PI / 16), cos(a + PI / 16)) * 19.9
		rim.rotation.x = -(a + PI / 16)
		wheel.add_child(rim)
		var g := Node3D.new()
		g.position = Vector3(0, sin(a), cos(a)) * 20.0
		wheel.add_child(g)
		var gm := MeshInstance3D.new()
		var gb := BoxMesh.new()
		gb.size = Vector3(1.6, 1.6, 1.6)
		gm.mesh = gb
		var m := StandardMaterial3D.new()
		m.albedo_color = City.hexc(gc[k % gc.size()])
		gm.material_override = m
		gm.position = Vector3(0, -1.2, 0)
		g.add_child(gm)
		gondolas.append(g)
	spinners.append([wheel, Vector3.RIGHT, 0.12, gondolas])
	col.add_box(p.x - 2, p.y - 10, p.x + 2, p.y + 10, y - 1, y + 3)

func _strut(a: Vector3, b: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 0.4, a.distance_to(b))
	mi.mesh = bm
	mi.material_override = m
	cur.add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.RIGHT if absf((b - a).normalized().y) > 0.9 else Vector3.UP), (a + b) / 2)

func _drop_tower(p: Vector2, y: float) -> void:
	var tower := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.2; cm.bottom_radius = 1.6; cm.height = 56.0; cm.radial_segments = 12
	tower.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.92, 0.9)
	tower.material_override = m
	tower.position = Vector3(p.x, y + 28, p.y)
	cur.add_child(tower)
	var top := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.2; tm.bottom_radius = 2.2; tm.height = 4.0
	top.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color("d8402a")
	top.material_override = rm
	top.position = Vector3(p.x, y + 58, p.y)
	cur.add_child(top)
	drop_ring = Node3D.new()
	drop_ring.position = Vector3(p.x, y + 4, p.y)
	cur.add_child(drop_ring)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.7; tor.outer_radius = 3.2; tor.rings = 24
	ring.mesh = tor
	var ym := StandardMaterial3D.new()
	ym.albedo_color = Color("f0c02a")
	ring.material_override = ym
	drop_ring.add_child(ring)
	drop_ring.position = Vector3(p.x, y + 4, p.y)
	col.add_circle(p.x, p.y, 2.0, y - 1, y + 60)

# ---------- Ytterholm, the harbour village ----------
func _village(isl: Dictionary) -> void:
	var c: Vector2 = isl.c
	var clear := []
	var colors := [0x8b2a1f, 0x8b2a1f, 0x8b2a1f, 0xd8b45a, 0xf0ece0, 0xe0c890]
	# houses in two rows facing the harbour on the west side
	for row in 2:
		for k in 6:
			var x: float = c.x - 120 + row * 28 + R.next() * 4
			var z: float = c.y - 75 + k * 30 + R.next() * 4
			if terrain(x, z) < 1.2: continue
			var w := 9.0 + R.next() * 3
			_cabin(x, z, w, 6.5, false, _c(colors[int(R.next() * colors.size())]), _c(0x2b2d30) if R.next() < 0.6 else _c(0x8e3a28), 0.5)
			_garden(x, z, w, 6.5, false, "picket" if R.next() < 0.75 else "gards", 3.2 + R.next() * 1.0, false)
			clear.append([Vector2(x, z), 14.0])
	# the pilot lookout tower (lotstorn)
	var tp := c + Vector2(-40, -60)
	var ty := terrain(tp.x, tp.y)
	var red := _c(0x8b2a1f)
	var white := _c(0xf4f2ec)
	WALL.box(tp.x - 3, ty - 1, tp.y - 3, tp.x + 3, ty + 16, tp.y + 3, red)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			WALL.box(tp.x + cx * 3 - 0.12, ty, tp.y + cz * 3 - 0.12, tp.x + cx * 3 + 0.12, ty + 16, tp.y + cz * 3 + 0.12, white)
	WIN.box(tp.x - 3.3, ty + 16, tp.y - 3.3, tp.x + 3.3, ty + 18.5, tp.y + 3.3, Color(_c(0x2e3a46), 1.0))
	WALL.pyramid(tp.x, tp.y, 3.8, ty + 18.5, 3.2, _c(0x2b2d30))
	col.add_box(tp.x - 3.3, tp.y - 3.3, tp.x + 3.3, tp.y + 3.3, ty - 1, ty + 21)
	clear.append([tp, 8.0])
	places.append(["Lotstornet", tp.x, tp.y, 20.0, "Ytterholm"])
	# harbour: a stone quay, the inn, the boat fuel dock
	var qx: float = stops[3].shore.x + 2.0
	P.box(qx - 6, City.WATER_Y - 2, c.y - 90, qx, terrain(qx - 8, c.y) + 0.05, c.y - 20, _c(0x8a857e))
	P.box(qx - 6, City.WATER_Y - 2, c.y + 20, qx, terrain(qx - 8, c.y) + 0.05, c.y + 100, _c(0x8a857e))
	jetties.append([qx - 6, c.y - 90, qx, c.y - 20, terrain(qx - 8, c.y) + 0.05])
	jetties.append([qx - 6, c.y + 20, qx, c.y + 100, terrain(qx - 8, c.y) + 0.05])
	var inn := c + Vector2(-95, 105)
	_cabin(inn.x, inn.y, 16.0, 9.0, false, _c(0xf0ece0), _c(0x8e3a28), 0.9)
	_label("VÄRDSHUSET", Vector3(inn.x - 4.9, terrain(inn.x, inn.y) + 3.3, inn.y), 0.7, Color("8b2a1f"), -PI / 2)
	clear.append([inn, 14.0])
	var fd := _jetty_out(_shore_from(c + Vector2(-120, -110), Vector2(-1, 0)), Vector2(-1, 0), 14.0, 3.0)
	fuel_dock = fd
	P.box(fd.x + 1.0, DECK_Y, fd.y - 1.5, fd.x + 1.8, DECK_Y + 1.6, fd.y - 0.7, _c(0x1f7a46))
	_label("BÅTMACK", Vector3(fd.x + 1.4, DECK_Y + 2.2, fd.y - 1.1), 0.5, Color.WHITE, -PI / 2, 6)
	places.append(["Båtmacken", fd.x, fd.y, 15.0, "Ytterholm"])
	# moored boats in the harbour
	for k in 4:
		var hull := Boat.hull_mesh(6.0 + R.next() * 3, 2.3, 0.9, City.hexc(0xf2f2ee), City.hexc(0x203a6a), City.hexc(0xc8b088))
		var mi := MeshInstance3D.new()
		mi.mesh = hull
		mi.position = Vector3(qx - 10, City.WATER_Y + 0.05, c.y - 80 + k * 14 + (40 if k > 1 else 0))
		mi.rotation.y = PI / 2
		cur.add_child(mi)
	_forest(isl, 0.3, clear)

# ---------- outer skerries ----------
func _rock_isle(isl: Dictionary) -> void:
	if isl.name == "Fyrskär":
		_lighthouse(isl)
		return
	var m: float = maxf(isl.rx, isl.rz)
	for k in int(m * 0.3):
		var a := R.next() * TAU
		var r := sqrt(R.next()) * m * 0.7
		var x: float = isl.c.x + cos(a) * r
		var z: float = isl.c.y + sin(a) * r
		if terrain(x, z) > 0.8: _tree("juniper", x, z, 0.6 + R.next() * 0.5)
	if m > 30 and R.next() < 0.5:
		var t := terrain(isl.c.x, isl.c.y)
		for k in 4:   # a white-painted cairn (kummel), a sea mark
			var r2 := 1.6 - k * 0.35
			P.box(isl.c.x - r2, t - 0.5 + k * 0.9, isl.c.y - r2, isl.c.x + r2, t + 0.4 + k * 0.9, isl.c.y + r2, _c(0xf2f2ee))
		col.add_box(isl.c.x - 1.6, isl.c.y - 1.6, isl.c.x + 1.6, isl.c.y + 1.6, t - 1, t + 3.6)

func _lighthouse(isl: Dictionary) -> void:
	var p: Vector2 = isl.c
	var y := terrain(p.x, p.y)
	var mk := func(r0: float, r1: float, h: float, yy: float, hex: int) -> void:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r0; cm.bottom_radius = r1; cm.height = h; cm.radial_segments = 16
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = City.hexc(hex)
		mi.material_override = m
		mi.position = Vector3(p.x, yy + h / 2, p.y)
		cur.add_child(mi)
	mk.call(2.0, 2.8, 6.0, y - 1, 0xf2f2ee)
	mk.call(1.8, 2.0, 5.0, y + 5, 0xc8202a)
	mk.call(1.6, 1.8, 5.0, y + 10, 0xf2f2ee)
	mk.call(1.4, 1.6, 4.0, y + 15, 0xc8202a)
	mk.call(2.0, 2.0, 0.3, y + 19, 0x2b2b2b)
	lighthouse_lamp = MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 1.1; lm.bottom_radius = 1.1; lm.height = 1.8
	lighthouse_lamp.mesh = lm
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(2.4, 2.1, 1.4)
	lighthouse_lamp.material_override = glow
	lighthouse_lamp.position = Vector3(p.x, y + 20.2, p.y)
	cur.add_child(lighthouse_lamp)
	mk.call(0.1, 1.4, 1.4, y + 21.1, 0xc8202a)
	lighthouse_light = OmniLight3D.new()
	lighthouse_light.position = Vector3(p.x, y + 20.2, p.y)
	lighthouse_light.omni_range = 60
	lighthouse_light.light_energy = 3.0
	lighthouse_light.light_color = Color(1.0, 0.9, 0.7)
	lighthouse_light.visible = false
	cur.add_child(lighthouse_light)
	_cabin(p.x + 12, p.y + 6, 6.0, 4.5, true, _c(0xf2f2ee), _c(0x8e3a28), 0.1)
	col.add_circle(p.x, p.y, 2.8, y - 1, y + 22)

# ---------- bridges, ferry jetties, sea marks ----------
func _bridge_between(name: String, a: Vector2, b: Vector2, start_on_land: bool) -> void:
	# find where the land ends and starts again along a → b
	var dir := (b - a).normalized()
	var L := a.distance_to(b)
	var s := 0.0
	if start_on_land:
		while s < L and terrain(a.x + dir.x * s, a.y + dir.y * s) > 0.3: s += 1.0
		s = maxf(0.0, s - 6.0)
	var e := L
	while e > s and terrain(a.x + dir.x * e, a.y + dir.y * e) > 0.3: e -= 1.0
	e = minf(L, e + 6.0)
	var pa := a + dir * s
	var pb := a + dir * e
	var ya := City.ground_y(pa.x, pa.y) if not start_on_land else terrain(pa.x, pa.y)
	if a.x <= City.XMAX + 0.5 and not start_on_land: ya = 0.0
	var yb := terrain(pb.x, pb.y)
	bridges.append({"name": name, "a": pa, "b": pb, "hw": 6.5, "ya": ya, "yb": yb, "arch": 3.5})

func _bridges() -> void:
	_bridge_between("Strömbron", Vector2(City.XMAX, City.st_z(City.BRIDGE_ST)), Vector2(560, City.st_z(City.BRIDGE_ST)), false)
	_bridge_between("Lustbron", Vector2(700, -55), Vector2(860, 60), true)
	_begin("bridges", Rect2(City.XMAX, -200, 500, 300))
	var deck_c := _c(0x5a5d61)
	var stone := _c(0x9a948a)
	var rail := _c(0x2d4a3a)
	for br in bridges:
		var a: Vector2 = br.a
		var b: Vector2 = br.b
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var hw: float = br.hw
		var n := maxi(2, int(a.distance_to(b) / 2.5))
		for k in n:
			var t0 := float(k) / n
			var t1 := float(k + 1) / n
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var y0: float = lerpf(br.ya, br.yb, t0) + br.arch * sin(PI * t0)
			var y1: float = lerpf(br.ya, br.yb, t1) + br.arch * sin(PI * t1)
			var q := func(p: Vector2, o: float, y: float) -> Vector3: return Vector3(p.x + nrm.x * o, y, p.y + nrm.y * o)
			P.face([q.call(p0, -hw, y0), q.call(p0, hw, y0), q.call(p1, hw, y1), q.call(p1, -hw, y1)], Vector3.UP, deck_c)
			P.face([q.call(p0, -hw, y0 - 1.2), q.call(p0, hw, y0 - 1.2), q.call(p1, hw, y1 - 1.2), q.call(p1, -hw, y1 - 1.2)], Vector3.DOWN, stone)
			for sd in [-1.0, 1.0]:
				P.face([q.call(p0, sd * hw, y0 - 1.2), q.call(p0, sd * hw, y0), q.call(p1, sd * hw, y1), q.call(p1, sd * hw, y1 - 1.2)], Vector3(nrm.x * sd, 0, nrm.y * sd), stone)
				P.face([q.call(p0, sd * (hw - 0.2), y0 + 1.1), q.call(p0, sd * (hw - 0.2), y0), q.call(p1, sd * (hw - 0.2), y1), q.call(p1, sd * (hw - 0.2), y1 + 1.1)], Vector3(nrm.x * sd, 0, nrm.y * sd), rail)
				P.face([q.call(p0, sd * (hw - 0.2), y0 + 1.1), q.call(p0, sd * (hw - 0.2), y0), q.call(p1, sd * (hw - 0.2), y1), q.call(p1, sd * (hw - 0.2), y1 + 1.1)], Vector3(-nrm.x * sd, 0, -nrm.y * sd), rail)
				var rp: Vector2 = p0.lerp(p1, 0.5) + nrm * sd * (hw - 0.2)
				col.add_box(rp.x - 0.4, rp.y - 0.4, rp.x + 0.4, rp.y + 0.4, minf(y0, y1) - 2.9, maxf(y0, y1) + 1.1)
			if k % 8 == 4:   # piers
				var pm := p0
				P.box(pm.x - 2.5, City.WATER_Y - 3, pm.y - 2.5, pm.x + 2.5, y0 - 1.2, pm.y + 2.5, stone)
				col.add_box(pm.x - 2.5, pm.y - 2.5, pm.x + 2.5, pm.y + 2.5, City.WATER_Y - 3, y0 - 1.5)
			if k % 6 == 0:   # lamp posts
				for sd in [-1.0, 1.0]:
					var lp: Vector2 = p0 + nrm * sd * (hw - 0.4)
					P.box(lp.x - 0.06, y0, lp.y - 0.06, lp.x + 0.06, y0 + 4.5, lp.y + 0.06, rail)
					WIN.box(lp.x - 0.2, y0 + 4.5, lp.y - 0.2, lp.x + 0.2, y0 + 4.9, lp.y + 0.2, Color(_c(0xe0dccc), 1.0))
	_end()

func _ferry_jetty(s: Dictionary) -> void:
	var shore: Vector2 = s.shore
	var dir: Vector2 = s.dir
	var head := _jetty_out(shore, dir, s.len, 2.6)
	# the T-head the ferry lies alongside
	var side := Vector2(dir.y, dir.x).abs()
	var a: Vector2 = head - side * 7.0 - dir * 1.5
	var b: Vector2 = head + side * 7.0 + dir * 0.5
	_jetty(minf(a.x, b.x), minf(a.y, b.y), maxf(a.x, b.x), maxf(a.y, b.y))
	# yellow-and-blue timetable sign at the landward end
	var sp := shore - dir * 2.0
	if s.name == "Rönnvik": sp += s.axis * 1.65
	var gy := maxf(terrain(sp.x, sp.y), DECK_Y)
	P.box(sp.x - 0.06, gy, sp.y - 0.06, sp.x + 0.06, gy + 2.6, sp.y + 0.06, _c(0x2b2b2b))
	var yaw := atan2(-dir.x, -dir.y) + PI
	var l := _label("", Vector3(sp.x, gy + 2.4, sp.y), 0.24, Color.WHITE, yaw, 8)
	l.outline_modulate = Color("0062a3")
	l.double_sided = true
	s["sign"] = l
	col.add_circle(sp.x, sp.y, 0.15, gy - 1, gy + 3)
	places.append([s.name + " brygga", head.x, head.y, 25.0, "Ferry M/S Tärnan"])

func _sea_marks() -> void:
	# red and green spar buoys either side of the fairway
	var red := _c(0xc8202a)
	var green := _c(0x1f8a3a)
	for i in range(1, route.size() - 1, 2):
		var a: Vector2 = route[i].p
		var b: Vector2 = route[i + 1].p
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var m := a.lerp(b, 0.5)
		for sd in [-1.0, 1.0]:
			var p: Vector2 = m + nrm * sd * 32.0
			if terrain(p.x, p.y) > -2.5: continue
			P.box(p.x - 0.18, City.WATER_Y - 1, p.y - 0.18, p.x + 0.18, City.WATER_Y + 2.4, p.y + 0.18, red if sd > 0 else green)
			col.add_circle(p.x, p.y, 0.3, City.WATER_Y - 2, City.WATER_Y + 2.4)

# ---------- map ----------
func map_color(x: float, z: float) -> Variant:
	var d := deck(x, z)
	if d > -90: return Color("6a6d70") if bridges.any(func(b): return _seg_dist(Vector2(x, z), b.a, b.b) < b.hw) else Color("8a6a4a")
	var h := terrain(x, z)
	if h < -1.6: return null
	var isl := island_at(x, z)
	if isl.is_empty(): return Color("8e8279")
	match isl.kind:
		"oldtown": return Color("c8925a") if h > PLAT_OLD - 0.3 else Color("8e8279")
		"park": return Color("6f9a48")
		"village": return Color("a6a07a")
		"rock": return Color("9a8e84")
	return Color("5f7a46") if h > 1.5 else Color("8e8279")

class_name Continent
extends Node3D
## Australia, more or less: a continent of its own on the planet (planet.gd), out past Palmön,
## its north coast facing home across the tropics. Real heights, distances squeezed (a degree of
## longitude or latitude is 1.2 km, so it's about 50 km from Perth to Sydney): a red desert in the
## middle with Uluru, Kata Tjuta and Alice Springs among the MacDonnell Ranges, Lake Eyre's salt,
## the Simpson's dunes, the Great Dividing Range down the green east coast, the Kimberley's
## plateau, the Great Barrier Reef offshore, and Sydney, Perth, Darwin, Cairns, Coober Pedy and a
## few roadhouses joined by the Stuart, the Bruce, the Hume, the Eyre and the Barkly highways.
##
## It's too big for one mesh, so it streams: the land is cut into 2 km chunks, each built at
## three levels of detail (250, 62.5 and 20 m between points) on a worker thread as you come near,
## with skirts to hide the seams. Every point is laid onto the planet's true curved surface, so
## the continent bends away over the horizon like everything else. Its frame: x east, z south
## (north is towards home), y up at its middle.

const KM_DEG := 1200.0                   # metres per degree
const LON0 := 133.3
const LAT0 := 25.0
const CHUNK := 2000.0
const X0 := -26000.0
const Z0 := -18000.0
const NCX := 26
const NCZ := 22
const LODS := [[250.0, 9], [62.5, 33], [20.0, 101]]   # spacing, points along a side
const LOD_NEAR := [0.0, 11000.0, 2600.0]               # nearer than this, that level is wanted

const COAST := [[113.6,26.0],[113.4,24.2],[113.9,22.0],[115.5,21.4],[117.0,20.6],[119.0,20.0],[121.0,19.5],[122.2,17.9],[123.5,16.6],[125.0,15.3],[126.8,13.9],[128.2,14.9],[129.6,15.0],[129.8,13.6],[130.3,12.6],[131.2,12.1],[132.6,11.4],[134.5,12.0],[136.0,12.2],[136.9,12.3],[136.4,13.3],[135.5,14.6],[135.9,15.4],[137.6,16.3],[139.2,17.4],[140.8,17.4],[141.5,15.5],[141.6,13.0],[141.9,11.9],[142.5,10.7],[143.3,12.0],[143.5,14.0],[144.5,14.3],[145.3,15.5],[145.6,16.6],[146.0,17.8],[146.3,18.8],[147.5,19.5],[148.8,20.5],[149.5,21.8],[150.8,22.7],[151.4,24.0],[152.8,25.4],[153.1,26.6],[153.6,28.5],[153.2,30.5],[152.9,31.6],[152.3,32.6],[151.6,33.3],[151.55,33.84],[151.5,34.2],[151.0,34.5],[150.2,35.8],[149.9,37.5],[148.2,37.8],[146.6,38.9],[145.6,38.4],[144.6,38.3],[143.5,38.8],[142.0,38.4],[140.5,37.9],[139.6,36.9],[139.0,35.9],[138.1,35.7],[138.5,34.9],[137.9,33.6],[137.6,33.0],[137.0,34.4],[136.0,34.8],[135.3,34.6],[135.0,33.5],[134.0,32.8],[132.0,32.0],[131.0,31.5],[129.0,31.7],[127.0,32.3],[125.0,32.9],[123.8,33.9],[121.8,33.9],[119.5,34.4],[117.9,35.1],[116.0,34.9],[115.0,34.3],[115.1,33.5],[115.7,32.6],[115.7,31.5],[115.0,30.0],[114.9,29.0],[114.1,27.6]]
const TASMANIA := [[144.7,40.7],[146.6,41.1],[148.3,40.9],[148.3,42.2],[147.8,43.1],[146.9,43.6],[146.0,43.5],[145.2,42.3],[144.6,41.3]]

## [name, lon, lat, flat radius (m), kind]
const TOWNS := [
	["Sydney", 151.19, 33.90, 1500.0, "city"],
	["Perth", 115.86, 31.85, 900.0, "town"],
	["Darwin", 130.84, 12.46, 700.0, "town"],
	["Cairns", 145.55, 16.95, 650.0, "town"],
	["Alice Springs", 133.88, 23.70, 700.0, "outback"],
	["Coober Pedy", 134.75, 29.01, 420.0, "opal"],
	["Tennant Creek", 134.19, 19.65, 260.0, "roadhouse"],
	["Katherine", 132.26, 14.47, 260.0, "roadhouse"],
	["Erldunda", 133.20, 25.20, 180.0, "roadhouse"],
	["Port Augusta", 137.77, 32.49, 300.0, "roadhouse"],
	["Yulara", 130.4, 24.4, 300.0, "resort"],
]
## The highways: [name, [[lon, lat], ...]]
const ROADS := [
	["Stuart Highway", [[130.84,12.46],[131.5,13.6],[132.26,14.47],[133.4,16.5],[133.5,17.6],[134.19,19.65],[134.0,21.5],[133.88,23.70],[133.2,25.2],[133.8,26.5],[134.75,29.01],[136.2,30.6],[137.77,32.49],[138.3,33.7],[138.6,34.6]]],
	["Lasseter Highway", [[133.2,25.2],[132.0,25.22],[130.4,24.4]]],
	["Bruce Highway", [[145.77,16.92],[146.0,18.2],[146.8,19.26],[148.2,20.3],[149.19,21.14],[150.3,22.6],[150.51,23.38],[151.8,24.8],[152.7,26.2],[153.03,27.47],[153.3,28.8],[153.0,30.3],[152.5,31.9],[151.7,33.0],[151.19,33.98]]],
	["Hume Highway", [[151.10,34.02],[150.3,34.6],[148.5,35.4],[147.0,36.1],[145.0,37.6],[143.2,37.6],[141.0,37.3],[139.8,36.0],[138.6,34.6]]],
	["Eyre Highway", [[137.77,32.49],[135.9,32.6],[133.68,32.13],[131.2,31.6],[128.88,31.68],[125.5,32.3],[121.78,32.2],[121.16,30.95],[119.0,31.2],[117.2,31.6],[115.95,31.95]]],
	["Barkly Highway", [[134.19,19.65],[136.3,19.5],[138.0,20.0],[139.49,20.73],[141.5,20.8],[144.0,20.3],[146.8,19.26]]],
]
## Inlets the sea comes into: [[lon, lat], [lon, lat], half width m]
const HARBOURS := [
	[[151.56, 33.84], [151.04, 33.835], 150.0],      # Port Jackson
	[[151.04, 33.835], [150.95, 33.80], 70.0],
	[[115.70, 32.02], [115.90, 31.98], 110.0],        # the Swan
]

var pose: Transform3D                    # this frame -> true coordinates
var pose_i: Transform3D
var n_hill := FastNoiseLite.new()
var n_det := FastNoiseLite.new()
var n_coast := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_col := FastNoiseLite.new()
var coast_v := PackedVector2Array()      # the coastline, metres
var tas_v := PackedVector2Array()
var sdf_grid := PackedFloat32Array()     # metres inland, on a 400 m grid (bilinear between)
const SG := 400.0
var sg_nx := 0
var sg_nz := 0
var towns: Array = []                    # [name, pos (Vector2), radius, kind, ground h]
var flats: Array = []                    # [centre, half size, rotation, height]: airstrips
var roads: Array = []                    # [name, PackedVector2Array]
var harbours: Array = []
var road_cells := {}                     # Vector2i (RC m) -> [[road, i], ...] (segment i..i+1)
var road_h: Array = []                   # per road: the graded height of the road at each point
const RC := 250.0
const ROAD_FLAT := 18.0                  # the road's bed is level this far either side of the centre
const ROAD_REACH := 120.0                # cuttings and embankments reach at most this far
const ROAD_CUT := 28.0                   # and the road stays within this of the land
const PASS_W := 2600.0                   # the ranges dip into passes this far either side of a highway
var pass_cells := {}                     # Vector2i (1 km) -> PackedVector2Array of segment ends (250 m ones)

## 0 on a highway, rising to 1 by PASS_W from it: where the ranges are lowered into passes.
func _pass(x: float, z: float) -> float:
	var k := Vector2i(int(floor(x / 1000.0)), int(floor(z / 1000.0)))
	if not pass_cells.has(k): return 1.0
	var ends: PackedVector2Array = pass_cells[k]
	var p := Vector2(x, z)
	var best := INF
	var i := 0
	while i < ends.size():
		best = minf(best, _seg_d(p, ends[i], ends[i + 1]))
		i += 2
	return smoothstep(200.0, PASS_W, best)
var reefs: Array = []                    # true centre, radius: the Great Barrier Reef's shallows
var pois: Array = []                     # [name, Vector2 (this frame)]: sights for the radar
var sights: AusSights
var traffic: AusTraffic
var cities := {}                         # name -> AusCities (its streets, its ground)
var landmarks: Array = []                # [name, Vector2 (this frame), radius]: for the street signs
var solids := {}                         # Vector2i (25 m cell) -> [[centre, half size, height], ...]
var n_solids := 0
var _cur: AusCities = null               # the city being built (its buildings register as solid)
const SOLID_CELL := 25.0

var chunks := {}                         # Vector2i -> {c: Vector2, lod: [MeshInstance3D x3], trees, want}
var mat: StandardMaterial3D
var tree_mesh: ArrayMesh
var shrub_mesh: ArrayMesh
var tree_meshes: Array = []              # by kind: T_GUM...
var bush_meshes: Array = []              # by kind: B_SPIN...
var tmat: ShaderMaterial                 # the ground: vertex colour freckled with scrub
var n_veg := FastNoiseLite.new()         # creek lines (where it's near zero)
var n_grove := FastNoiseLite.new()       # mulga groves
var _idx_cache := {}
var _thread: Thread
var _mutex := Mutex.new()
var _sem := Semaphore.new()
var _jobs: Array = []                    # [key, lod]
var _done: Array = []                    # [key, lod, arrays, trees]
var _queued := {}
var _quit := false
var _working := false
var _missing := true
var _t := 0.0
var ready_k := false

static func ll(lon: float, lat: float) -> Vector2:
	return Vector2((lon - LON0) * KM_DEG, (lat - LAT0) * KM_DEG)

func setup(p: Transform3D) -> void:
	pose = p
	pose_i = p.affine_inverse()
	AusLand.init()
	process_priority = 1000          # after main has put the camera where it goes this frame
	n_hill.seed = 9001; n_hill.frequency = 0.00012; n_hill.fractal_octaves = 3
	n_det.seed = 9002; n_det.frequency = 0.0016; n_det.fractal_octaves = 2
	n_coast.seed = 9003; n_coast.frequency = 0.00045; n_coast.fractal_octaves = 3
	n_ridge.seed = 9004; n_ridge.frequency = 0.0007; n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED; n_ridge.fractal_octaves = 3
	n_col.seed = 9005; n_col.frequency = 0.0022
	n_veg.seed = 9006; n_veg.frequency = 0.00035; n_veg.fractal_octaves = 2
	n_grove.seed = 9007; n_grove.frequency = 0.0011; n_grove.fractal_octaves = 2
	for c in COAST: coast_v.append(ll(c[0], c[1]))
	for c in TASMANIA: tas_v.append(ll(c[0], c[1]))
	for h in HARBOURS: harbours.append([ll(h[0][0], h[0][1]), ll(h[1][0], h[1][1]), h[2]])
	_build_sdf()
	# the highways: a smooth curve through their towns, sampled every 25 m, kept off the beach; the
	# ranges they cross are lowered into passes (pass_cells); _grade_roads, once the towns and
	# airstrips are in, gives them their heights
	for r in ROADS:
		var ctrl := []
		for q in r[1]: ctrl.append(ll(q[0], q[1]))
		var pts := NorthLand._spline(ctrl, 25.0)
		for _k in 4:
			for i in range(1, pts.size() - 1):
				var d0 := inland(pts[i].x, pts[i].y)
				if d0 > 160.0: continue
				var gr := Vector2(inland(pts[i].x + 40.0, pts[i].y) - inland(pts[i].x - 40.0, pts[i].y), inland(pts[i].x, pts[i].y + 40.0) - inland(pts[i].x, pts[i].y - 40.0))
				if gr.length() > 0.001: pts[i] += gr.normalized() * (160.0 - d0) * 0.8
			var p2 := pts.duplicate()
			for i in range(1, pts.size() - 1): p2[i] = (pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) * 0.25
			pts = p2
		roads.append([r[0], pts])
		for i in range(0, pts.size() - 1, 10):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[mini(i + 10, pts.size() - 1)]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * PASS_W
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * PASS_W
			for cx in range(int(floor(lo.x / 1000.0)), int(floor(hi.x / 1000.0)) + 1):
				for cz in range(int(floor(lo.y / 1000.0)), int(floor(hi.y / 1000.0)) + 1):
					var k := Vector2i(cx, cz)
					if not pass_cells.has(k): pass_cells[k] = PackedVector2Array()
					pass_cells[k].append(a)
					pass_cells[k].append(b)
	for t in TOWNS:
		var p2 := ll(t[1], t[2])
		towns.append([t[0], p2, t[3], t[4], 0.0])
	# each town's ground: the land there before it was levelled
	for t in towns:
		t[4] = maxf(3.0, _natural(t[1].x, t[1].y) * 0.6 + 2.0)
	# airstrips (and Ayers Rock's), level
	for f in [[133.93, 24.45, 0.1], [130.5, 24.75, 0.3], [150.61, 34.33, 0.25], [116.25, 31.95, 1.1], [131.1, 12.55, 0.4]]:
		var c := ll(f[0], f[1])
		flats.append([c, Vector2(650.0, 22.0), f[2], maxf(3.0, _natural(c.x, c.y) * 0.6 + 2.0)])
	for ri in roads.size():
		var pts: PackedVector2Array = roads[ri][1]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (ROAD_REACH + 20.0)
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (ROAD_REACH + 20.0)
			for cx in range(int(floor(lo.x / RC)), int(floor(hi.x / RC)) + 1):
				for cz in range(int(floor(lo.y / RC)), int(floor(hi.y / RC)) + 1):
					var k := Vector2i(cx, cz)
					if not road_cells.has(k): road_cells[k] = []
					road_cells[k].append([ri, i])
	_grade_roads()
	for r in [[144.3, 13.4, 1300.0], [145.9, 15.4, 1500.0], [146.9, 17.3, 1500.0], [148.2, 18.9, 1600.0], [149.8, 20.5, 1600.0], [151.4, 22.1, 1500.0], [152.6, 23.4, 1200.0]]:
		var q := ll(r[0], r[1])
		var s := Planet.surface(pose * Vector3(q.x, 0, q.y))
		reefs.append([s[0], r[2]])
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	tree_mesh = _eucalypt()
	shrub_mesh = _shrub()
	tree_meshes = [tree_mesh, _mulga(), _oak(), _boab(), _pandanus()]
	bush_meshes = [shrub_mesh, _saltbush(), _tussock(), _mound(), _fern()]
	tmat = ShaderMaterial.new()
	tmat.shader = preload("res://shaders/aus_ground.gdshader")
	for i in NCX:
		for j in NCZ:
			var c := Vector2(X0 + (i + 0.5) * CHUNK, Z0 + (j + 0.5) * CHUNK)
			var land := false
			for k in 25:
				var q := c + Vector2((k % 5 - 2) * CHUNK * 0.24, (k / 5 - 2) * CHUNK * 0.24)
				if _sdf(q.x, q.y) > -700.0 or AusLand.isle_sd(q.x, q.y) > -300.0: land = true
			if land: chunks[Vector2i(i, j)] = {"c": c, "lod": [null, null, null], "trees": null, "shrubs": null, "want": 2}
	_build_places()
	_build_roads()
	_build_life()
	sights = AusSights.new(self)
	sights.build()
	traffic = AusTraffic.new(self)
	traffic.build()
	_thread = Thread.new()
	_thread.start(_worker)
	for k in chunks: _queue(k, 0)

## Still building chunks (or waiting to show them)?
func busy() -> bool:
	_mutex.lock()
	var b := not _jobs.is_empty() or not _done.is_empty() or _working or _missing
	_mutex.unlock()
	return b

## Where you are, in this frame: (x, height over the ground's frame plane, z).
func _focus_local() -> Vector3:
	var f: Vector3 = Planet.me.focus_true
	var q := local(f)
	return Vector3(q.x, (pose_i * f - _lay(q.x, q.y, 0.0)).length(), q.y)

## Choose the levels for where the camera is right now.
func refresh() -> void:
	var lc := _focus_local()
	_mutex.lock()
	_cam2 = Vector2(lc.x, lc.z)
	_mutex.unlock()
	_choose(Vector2(lc.x, lc.z), maxf(0.0, lc.y))

## Dev (--ausdbg): which level each chunk near you shows (V shown, h built but hidden, - not built).
func debug() -> void:
	var lc := _focus_local()
	print("ausdbg you at ", lc, " ground ", height(lc.x, lc.z))
	for key in chunks:
		var ch: Dictionary = chunks[key]
		var d: float = (ch.c as Vector2).distance_to(Vector2(lc.x, lc.z))
		if d < 5000.0:
			var st := []
			for l in 3: st.append("-" if ch.lod[l] == null else ("V" if ch.lod[l].visible else "h"))
			print("ausdbg chunk ", key, " d ", int(d), " ", st)

func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_mutex.lock()
		_quit = true
		_mutex.unlock()
		_sem.post()
		_thread.wait_to_finish()

# ---------- the land ----------
func _build_sdf() -> void:
	sg_nx = int((NCX * CHUNK) / SG) + 3
	sg_nz = int((NCZ * CHUNK) / SG) + 3
	sdf_grid.resize(sg_nx * sg_nz)
	for j in sg_nz:
		for i in sg_nx:
			var p := Vector2(X0 - SG + i * SG, Z0 - SG + j * SG)
			sdf_grid[j * sg_nx + i] = maxf(_poly_sd(p, coast_v), _poly_sd(p, tas_v))

static func _poly_sd(p: Vector2, poly: PackedVector2Array) -> float:
	var d := INF
	var inside := false
	var n := poly.size()
	var j := n - 1
	for i in n:
		var a := poly[i]
		var b := poly[j]
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x: inside = not inside
		d = minf(d, _seg_d(p, a, b))
		j = i
	return d if inside else -d

static func _seg_d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _sdf(x: float, z: float) -> float:
	var fx := (x - (X0 - SG)) / SG
	var fz := (z - (Z0 - SG)) / SG
	if fx < 0.0 or fz < 0.0 or fx >= sg_nx - 1 or fz >= sg_nz - 1: return -5000.0
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(sdf_grid[j * sg_nx + i], sdf_grid[j * sg_nx + i + 1], tx)
	var b := lerpf(sdf_grid[(j + 1) * sg_nx + i], sdf_grid[(j + 1) * sg_nx + i + 1], tx)
	return lerpf(a, b, tz)

## Metres inland (negative out at sea), with the coast's own wiggles and the harbours cut in.
func inland(x: float, z: float) -> float:
	var d := _sdf(x, z)
	if d < -1500.0: return maxf(d, AusLand.isle_sd(x, z))
	var calm := AusLand.calm(x, z)
	for t in towns:
		var td: float = (t[1] as Vector2).distance_to(Vector2(x, z))
		if td < t[2] * 2.5: calm = minf(calm, smoothstep(t[2] * 0.6, t[2] * 2.5, td))
	d += (n_coast.get_noise_2d(x, z) * 420.0 + n_det.get_noise_2d(x * 1.7, z * 1.7) * 70.0) * calm
	for h in harbours:
		d = minf(d, _seg_d(Vector2(x, z), h[0], h[1]) - h[2] * (1.0 + 0.35 * calm * n_det.get_noise_2d(x * 3.0, z * 3.0)))
	d = AusLand.bays(x, z, d)
	return maxf(d, AusLand.isle_sd(x, z) + 30.0 * n_det.get_noise_2d(x * 2.0, z * 2.0))

## The land as nature left it (no towns, no airstrips).
func _natural(x: float, z: float) -> float:
	var d := inland(x, z)
	if d < 0.0: return maxf(-70.0, -1.4 + d * 0.3)
	var hills := n_hill.get_noise_2d(x, z) * 0.5 + 0.5
	var h := 14.0 + 30.0 * hills + 4.0 * n_det.get_noise_2d(x, z)
	# a beach, then the land rises
	h = lerpf(0.8, h, smoothstep(30.0, 1500.0, d))
	# the Great Dividing Range, down the east, a few kilometres in from the coast
	if x > 8000.0 and z < 16500.0:
		var gd := smoothstep(500.0, 2400.0, d) * (1.0 - smoothstep(5000.0, 9500.0, d)) * smoothstep(8000.0, 11000.0, x)
		if gd > 0.0:
			gd *= lerpf(0.12, 1.0, _pass(x, z))
			var r := 1.0 - absf(n_ridge.get_noise_2d(x, z))
			h += 420.0 * gd * r * r * (0.55 + 0.45 * hills)
	# Tasmania's hills
	if z > 18500.0: h += 260.0 * smoothstep(300.0, 2500.0, d) * pow(1.0 - absf(n_ridge.get_noise_2d(x * 1.4, z * 1.4)), 2.0)
	# the MacDonnell Ranges: long parallel ridges east and west of Alice
	var mz := (23.65 - LAT0) * KM_DEG
	var mb := smoothstep(1500.0, 700.0, absf(z - mz)) * smoothstep(-3200.0, -1600.0, x) * smoothstep(4200.0, 2600.0, x)
	if mb > 0.0:
		mb *= lerpf(0.1, 1.0, _pass(x, z))
		var s := absf(sin((z - mz + 90.0 * n_det.get_noise_2d(x * 0.5, z * 0.5)) / 520.0 * PI))
		h += 170.0 * mb * pow(1.0 - s, 2.5) * (0.75 + 0.25 * n_hill.get_noise_2d(x * 6.0, 0.0))
	# the Flinders Ranges, north of Adelaide
	var fx := (138.6 - LON0) * KM_DEG
	var fb := smoothstep(1300.0, 500.0, absf(x - fx)) * smoothstep(5600.0, 6800.0, z) * smoothstep(10300.0, 9000.0, z)
	if fb > 0.0:
		fb *= lerpf(0.1, 1.0, _pass(x, z))
		var s2 := absf(sin((x - fx + 60.0 * n_det.get_noise_2d(x, z)) / 260.0 * PI))
		h += 210.0 * fb * pow(1.0 - s2, 4.0)
	# the Kimberley: a high, broken plateau in the north-west
	var kd := Vector2(x, z).distance_to(ll(126.0, 16.6))
	if kd < 4200.0:
		h += 130.0 * smoothstep(4200.0, 2400.0, kd) * (0.75 + 0.25 * n_det.get_noise_2d(x * 2.0, z * 2.0)) * smoothstep(400.0, 1600.0, d)
	# the Simpson Desert's long red dunes, running NNW
	var sd := Vector2(x, z).distance_to(ll(136.6, 25.6))
	if sd < 4800.0:
		var u := x * 0.95 + z * 0.31
		var dune := pow(1.0 - absf(sin(u / 160.0 * PI)), 3.0)
		h += 9.0 * dune * smoothstep(4800.0, 3000.0, sd)
	h = AusLand.shape(x, z, h, d, n_det)
	# Lake Eyre: salt, flat and white, a little above the sea here
	var le := ll(137.3, 28.4)
	var lq := Vector2((x - le.x) / 2700.0, (z - le.y) / 1500.0).length()
	if lq < 1.25: h = lerpf(1.3, h, smoothstep(0.85, 1.25, lq))
	# Uluru: a sandstone whale-back standing straight out of the plain
	h = _rock(x, z, h)
	return h

## How far out from Uluru's middle, as a fraction of its (scalloped) edge: < 1 is the rock.
func _uluru_r(x: float, z: float) -> float:
	var c := ll(131.04, 25.34)
	var dx := x - c.x
	var dz := z - c.y
	var u := dx * cos(0.22) + dz * sin(0.22)
	var v := -dx * sin(0.22) + dz * cos(0.22)
	var a := atan2(v / 440.0, u / 820.0)
	return Vector2(u / 820.0, v / 440.0).length() * (1.0 + 0.025 * sin(a * 23.0) + 0.015 * sin(a * 41.0 + 1.0))

## How much Kata Tjuta's domes rise here (m), 0 off them.
func _kata(x: float, z: float) -> float:
	var kc := ll(128.6, 25.2)
	if Vector2(x, z).distance_to(kc) > 1700.0: return 0.0
	var best := 0.0
	for k in 8:
		var a := k * 2.39996
		var o := kc + Vector2(cos(a), sin(a)) * (140.0 + 95.0 * k)
		var rd := 190.0 + 40.0 * sin(k * 1.7)
		var dd := Vector2(x, z).distance_to(o) / rd
		if dd < 1.0:
			best = maxf(best, (150.0 + 50.0 * cos(k * 2.3)) * pow(1.0 - dd * dd, 0.35))
	return best

func _rock(x: float, z: float, h: float) -> float:
	# Uluru: a sandstone whale-back with walls nearly sheer, standing straight out of the plain
	var r := _uluru_r(x, z)
	if r < 1.3:
		var top := 18.0 + 205.0 * (1.0 - 0.32 * r * r) - 10.0 * absf(sin(x * 0.011 + z * 0.004))
		h = lerpf(h + 6.0 * smoothstep(1.3, 1.0, r), top, smoothstep(1.0, 0.88, r))
	# Kata Tjuta: a huddle of great domes to the west
	var kt := _kata(x, z)
	if kt > 0.0: h = maxf(h, 20.0 + kt)
	return h

## The ground: nature, with the towns and airstrips levelled.
## The ground: the land, the towns and airstrips levelled, and the highways' cuttings and
## embankments: level across the road's bed, easing out to the land either side.
func height(x: float, z: float) -> float:
	var h := _ground(x, z)
	var rn := _road_at(x, z)
	if rn.x > ROAD_REACH: return h
	var diff := absf(h - rn.y)
	var w := clampf(12.0 + diff * 2.5, 12.0, ROAD_REACH - ROAD_FLAT)
	return lerpf(rn.y, h, smoothstep(ROAD_FLAT, ROAD_FLAT + w, rn.x))

## How far from the nearest highway, and the road's height there: Vector2(distance, height).
func _road_at(x: float, z: float) -> Vector2:
	var k := Vector2i(int(floor(x / RC)), int(floor(z / RC)))
	if not road_cells.has(k): return Vector2(INF, 0.0)
	var cell: Array = road_cells[k]
	if cell.size() != 3 or not (cell[0] is PackedVector2Array): return Vector2(INF, 0.0)   # (still being built)
	var ends: PackedVector2Array = cell[0]
	var hs: PackedFloat32Array = cell[1]
	var best := INF
	var bt := 0.0
	var bi := 0
	var p := Vector2(x, z)
	var i := 0
	var n := ends.size()
	while i < n:
		var a := ends[i]
		var ab := ends[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := p.distance_squared_to(a + ab * t)
		if d < best:
			best = d
			bt = t
			bi = i
		i += 2
	return Vector2(sqrt(best), lerpf(hs[bi], hs[bi + 1], bt))

## The highways' heights: the ground along each, smoothed out (two passes of a 600 m running
## average), so they take hills in long gentle grades and cut through dunes instead of riding over
## every one.
func _grade_roads() -> void:
	road_h.clear()
	for r in roads:
		var pts: PackedVector2Array = r[1]
		var n := pts.size()
		var h := PackedFloat32Array()
		h.resize(n)
		for i in n: h[i] = maxf(_ground(pts[i].x, pts[i].y), 1.2)
		for _k in 2:
			var acc := PackedFloat32Array()
			acc.resize(n + 1)
			acc[0] = 0.0
			for i in n: acc[i + 1] = acc[i] + h[i]
			var h2 := PackedFloat32Array()
			h2.resize(n)
			var W := 12
			for i in n:
				var lo := maxi(0, i - W)
				var hi := mini(n - 1, i + W)
				h2[i] = (acc[hi + 1] - acc[lo]) / (hi - lo + 1)
			h = h2
		# no deeper than ROAD_CUT into the land or higher above it (over the ranges it climbs), then
		# smoothed a little again
		for i in n:
			var gd := maxf(_ground(pts[i].x, pts[i].y), 1.2)
			h[i] = clampf(h[i], gd - ROAD_CUT, gd + ROAD_CUT)
		for _k in 3:
			var h3 := h.duplicate()
			for i in range(2, n - 2): h3[i] = (h[i - 2] + h[i - 1] * 2.0 + h[i] * 2.0 + h[i + 1] * 2.0 + h[i + 2]) / 8.0
			h = h3
		# towns: the road comes in level with the town
		for i in n:
			for t in towns:
				var td: float = (t[1] as Vector2).distance_to(pts[i])
				if td < t[2]: h[i] = lerpf(t[4], h[i], smoothstep(t[2] * 0.5, t[2], td))
		road_h.append(h)
	# the cells: each segment's ends and heights, packed, for _road_at
	for k in road_cells:
		var ends := PackedVector2Array()
		var hs := PackedFloat32Array()
		for e in road_cells[k]:
			var pts: PackedVector2Array = roads[e[0]][1]
			var hh: PackedFloat32Array = road_h[e[0]]
			ends.append(pts[e[1]]); ends.append(pts[e[1] + 1])
			hs.append(hh[e[1]]); hs.append(hh[e[1] + 1])
		road_cells[k] = [ends, hs, road_cells[k]]
	if OS.get_cmdline_user_args().has("--roadstats"):
		for ri in roads.size():
			var pts: PackedVector2Array = roads[ri][1]
			var hh: PackedFloat32Array = road_h[ri]
			var g := 0.0
			var cut := 0.0
			var fill := 0.0
			var gi := 0
			var ci := 0
			var fi := 0
			for i in pts.size() - 1:
				var gg := absf(hh[i + 1] - hh[i]) / maxf(pts[i].distance_to(pts[i + 1]), 1.0)
				if gg > g: g = gg; gi = i
				var gd := _ground(pts[i].x, pts[i].y)
				if gd - hh[i] > cut: cut = gd - hh[i]; ci = i
				if hh[i] - gd > fill: fill = hh[i] - gd; fi = i
			var lo := func(i: int) -> String: return "%.2f,%.2f" % [pts[i].x / KM_DEG + LON0, pts[i].y / KM_DEG + LAT0]
			if g > 0.3:
				for j in range(maxi(gi - 4, 0), mini(gi + 5, pts.size())):
					printerr("   %d %s ground %.1f natural %.1f road %.1f inland %.0f pass %.2f" % [j, pts[j], _ground(pts[j].x, pts[j].y), _natural(pts[j].x, pts[j].y), hh[j], inland(pts[j].x, pts[j].y), _pass(pts[j].x, pts[j].y)])
			printerr("roadstats %s: %d points, steepest %.1f%% at %s, deepest cutting %.0f m at %s, highest bank %.0f m at %s" % [roads[ri][0], pts.size(), g * 100.0, lo.call(gi), cut, lo.call(ci), fill, lo.call(fi)])

## The land with the towns and airstrips levelled (everything but the highways).
func _ground(x: float, z: float) -> float:
	var h := _natural(x, z)
	if h < 0.5: return h
	for t in towns:
		var td: float = (t[1] as Vector2).distance_to(Vector2(x, z))
		if td < t[2] * 1.6: h = lerpf(t[4], h, smoothstep(t[2], t[2] * 1.6, td))
	for f in flats:
		var q := (Vector2(x, z) - (f[0] as Vector2)).rotated(-f[2])
		var hs: Vector2 = f[1]
		var e := maxf(absf(q.x) - hs.x, absf(q.y) - hs.y)
		if e < 120.0: h = lerpf(f[3], h, smoothstep(0.0, 120.0, e))
	return h

## How far (m) from the nearest highway's centre line.
func road_d(x: float, z: float) -> float:
	return _road_at(x, z).x

## Colour of the ground (sRGB).
func colour(x: float, z: float, h: float, slope: float) -> Color:
	var d := inland(x, z)
	if h < 0.2: return Color(0.5, 0.45, 0.32)
	var nc := n_col.get_noise_2d(x, z)
	var nd := n_det.get_noise_2d(x * 3.0, z * 3.0)
	if h < 3.0 and d < 120.0: return AusLand.tint(x, z, h, slope, Color(0.86, 0.78, 0.6).lerp(Color(0.8, 0.7, 0.52), 0.5 + 0.5 * nd))     # beach
	# how wet: the green east, the tropical north, the south-west corner, the south coast
	var wet := smoothstep(9000.0, 14000.0, x) * (1.0 - smoothstep(5000.0, 11000.0, d))
	wet = maxf(wet, smoothstep(-6500.0, -12000.0, z) * (1.0 - smoothstep(3500.0, 9000.0, d)) * 0.9)
	wet = maxf(wet, (1.0 - smoothstep(-17000.0, -14000.0, x)) * smoothstep(4500.0, 7000.0, z) * (1.0 - smoothstep(2000.0, 6000.0, d)))
	wet = maxf(wet, smoothstep(11500.0, 13500.0, z) * (1.0 - smoothstep(1500.0, 4500.0, d)) * 0.8)
	wet = maxf(wet, smoothstep(18500.0, 19500.0, z) * 0.95)
	wet = clampf(wet + 0.12 * nc, 0.0, 1.0)
	var red := (1.0 - wet) * smoothstep(2500.0, 8000.0, d)
	var ochre := Color(0.74, 0.55, 0.34).lerp(Color(0.66, 0.5, 0.3), 0.5 + 0.5 * nd)
	var soil := Color(0.8, 0.43, 0.22).lerp(Color(0.72, 0.36, 0.18), 0.5 + 0.5 * nc)
	var spin := Color(0.66, 0.58, 0.32)         # spinifex, straw-yellow
	var c := ochre.lerp(soil, red)
	c = c.lerp(spin, 0.25 * smoothstep(0.2, 0.7, nd) * red)
	var green := Color(0.36, 0.42, 0.22).lerp(Color(0.27, 0.36, 0.17), 0.5 + 0.5 * nc)
	c = c.lerp(green, wet)
	# Lake Eyre's salt
	var le := ll(137.3, 28.4)
	var lq := Vector2((x - le.x) / 2700.0, (z - le.y) / 1500.0).length()
	if lq < 1.05: c = c.lerp(Color(0.93, 0.74, 0.78), smoothstep(1.05, 0.8, lq))    # pink, with the salt-loving algae
	# rock where it's steep; Uluru and Kata Tjuta their own deep orange-red, with dark streaks
	# where the water runs down
	var ur := _uluru_r(x, z)
	var kt := _kata(x, z)
	if ur < 1.03 or kt > 0.0:
		var face := Color(0.78, 0.33, 0.14).lerp(Color(0.66, 0.26, 0.11), 0.5 + 0.5 * nd)
		var streak := pow(absf(sin(atan2(z, x) * 0.0 + (x * 0.7 + z * 0.3) * 0.045)), 6.0) * smoothstep(0.3, 0.7, slope)
		face = face.lerp(Color(0.32, 0.2, 0.15), 0.6 * streak)
		c = face.lightened(0.06 * (1.0 - smoothstep(0.2, 0.5, slope)))
	else: c = c.lerp(Color(0.55, 0.45, 0.38), smoothstep(0.5, 0.9, slope))
	# the Todd River through Alice Springs: a wide bed of pale dry sand
	var al: Vector2 = towns[4][1]
	if absf(z - al.y) < 720.0:
		var kz := (z - al.y + 700.0) / 35.0
		var rx := al.x + 40.0 * sin(kz * 0.3)
		if absf(x - rx) < 26.0: c = c.lerp(Color(0.84, 0.72, 0.55), smoothstep(26.0, 18.0, absf(x - rx)))
	# towns: bare, trodden ground
	for t in towns:
		var td: float = (t[1] as Vector2).distance_to(Vector2(x, z))
		if td < t[2]: c = c.lerp(Color(0.58, 0.5, 0.42), 0.35 * smoothstep(t[2], t[2] * 0.4, td))
	c = AusLand.tint(x, z, h, slope, c)
	return c

## How well tyres grip at a true point: the highways are asphalt, the rest is what's underfoot
## (loose red dirt and gravel, soft dune sand, the salt pan's crust, grass where it's green).
func grip(t: Vector3) -> float:
	var q := local(t)
	var x := q.x
	var z := q.y
	if road_d(x, z) < 6.0: return 1.0
	for f in flats:
		var a := (Vector2(x, z) - (f[0] as Vector2)).rotated(-f[2])
		if absf(a.x) < f[1].x and absf(a.y) < f[1].y: return 1.0
	for tw in towns:
		if (tw[1] as Vector2).distance_to(q) < tw[2] * 0.7: return 0.9
	if _uluru_r(x, z) < 1.0 or _kata(x, z) > 0.0: return 0.95
	var le := ll(137.3, 28.4)
	if Vector2((x - le.x) / 2700.0, (z - le.y) / 1500.0).length() < 1.0: return 0.82
	if q.distance_to(ll(136.6, 25.6)) < 3200.0: return 0.58          # the Simpson's dunes
	var h := height(x, z)
	if h < 3.0 and inland(x, z) < 150.0: return 0.6                  # beach sand
	var c := colour(x, z, h, 0.0)
	return 0.8 if c.g > c.r * 0.85 else 0.7                          # grass, or red dirt

## A building, to bump into: a box in this frame's x, z, so tall over the ground.
func add_solid(c: Vector2, half: Vector2, h: float) -> void:
	var lo := Vector2i(int(floor((c.x - half.x) / SOLID_CELL)), int(floor((c.y - half.y) / SOLID_CELL)))
	var hi := Vector2i(int(floor((c.x + half.x) / SOLID_CELL)), int(floor((c.y + half.y) / SOLID_CELL)))
	for i in range(lo.x, hi.x + 1):
		for j in range(lo.y, hi.y + 1):
			var k := Vector2i(i, j)
			if not solids.has(k): solids[k] = []
			solids[k].append([c, half, h])
	n_solids += 1

## Is a true point inside a building? above: its height over the ground; rad: how fat it is.
func solid_true(t: Vector3, above: float, rad: float) -> bool:
	if solids.is_empty(): return false
	var q := local(t)
	var k := Vector2i(int(floor(q.x / SOLID_CELL)), int(floor(q.y / SOLID_CELL)))
	if not solids.has(k): return false
	for b in solids[k]:
		var d: Vector2 = (q - (b[0] as Vector2)).abs()
		var hs: Vector2 = b[1]
		if d.x < hs.x + rad and d.y < hs.y + rad and above < b[2] - 0.2 and above > -2.0: return true
	return false

## Register a box of the city being built (site coordinates) as solid.
func _reg(x0: float, z0: float, x1: float, z1: float, h: float) -> void:
	if _cur == null: return
	_cur.solid_only(x0, z0, x1, z1, h)

## How likely a tree is here, 0..1.
func tree_k(x: float, z: float, h: float, slope: float) -> float:
	if h < 2.0 or slope > 0.7: return 0.0
	var ov := AusLand.trees(x, z)
	if ov >= 0.0: return ov
	if _uluru_r(x, z) < 1.05 or _kata(x, z) > 0.0: return 0.0
	for t in towns:
		if (t[1] as Vector2).distance_to(Vector2(x, z)) < t[2] * 0.8: return 0.02
	if road_d(x, z) < 14.0: return 0.0
	var d := inland(x, z)
	var wet := smoothstep(9000.0, 14000.0, x) * (1.0 - smoothstep(5000.0, 11000.0, d))
	wet = maxf(wet, smoothstep(-6500.0, -12000.0, z) * (1.0 - smoothstep(3500.0, 9000.0, d)) * 0.8)
	wet = maxf(wet, (1.0 - smoothstep(-17000.0, -14000.0, x)) * smoothstep(4500.0, 7000.0, z) * (1.0 - smoothstep(2000.0, 6000.0, d)))
	wet = maxf(wet, smoothstep(18500.0, 19500.0, z))
	var le := ll(137.3, 28.4)
	if Vector2((x - le.x) / 2700.0, (z - le.y) / 1500.0).length() < 1.05: return 0.0
	return clampf(0.03 + 0.42 * wet + 0.2 * n_col.get_noise_2d(x * 2.0, z * 2.0) * wet, 0.0, 0.55)

# ---------- what grows where ----------
const T_GUM := 0
const T_MULGA := 1
const T_OAK := 2
const T_BOAB := 3
const T_PALM := 4
const TREE_VIS := [3500.0, 2300.0, 2800.0, 3000.0, 1800.0]   # how far each shows
const B_SPIN := 0
const B_SALT := 1
const B_TUSSOCK := 2
const B_MOUND := 3
const B_FERN := 4
const BUSH_VIS := [700.0, 650.0, 420.0, 1000.0, 450.0]
static var RED_CENTRE := Vector2((132.0 - LON0) * KM_DEG, (24.3 - LAT0) * KM_DEG)

## How wet the country is, 0 (desert) to 1: the green east, the tropical north, the south-west, the
## south coast, Tasmania.
func _wet(x: float, z: float, d: float) -> float:
	var wet := smoothstep(9000.0, 14000.0, x) * (1.0 - smoothstep(5000.0, 11000.0, d))
	wet = maxf(wet, smoothstep(-6500.0, -12000.0, z) * (1.0 - smoothstep(3500.0, 9000.0, d)) * 0.9)
	wet = maxf(wet, (1.0 - smoothstep(-17000.0, -14000.0, x)) * smoothstep(4500.0, 7000.0, z) * (1.0 - smoothstep(2000.0, 6000.0, d)))
	wet = maxf(wet, smoothstep(11500.0, 13500.0, z) * (1.0 - smoothstep(1500.0, 4500.0, d)) * 0.8)
	return maxf(wet, smoothstep(18500.0, 19500.0, z) * 0.95)

## The Nullarbor ("no trees"): saltbush and bluebush to the horizon.
static func _nullarbor(x: float, z: float) -> float:
	return smoothstep(-9800.0, -8600.0, x) * (1.0 - smoothstep(-1800.0, -600.0, x)) * smoothstep(6200.0, 7000.0, z)

## The tropical north: savanna, boabs, pandanus, termite mounds.
static func _tropic(z: float) -> float:
	return smoothstep(-6000.0, -8500.0, z)

## Nothing grows here: the rocks, the salt lake, the roads, the towns' middles.
func _bare(x: float, z: float, road: float) -> bool:
	if _uluru_r(x, z) < 1.05 or _kata(x, z) > 0.0: return true
	if road_d(x, z) < road: return true
	var le := ll(137.3, 28.4)
	return Vector2((x - le.x) / 2700.0, (z - le.y) / 1500.0).length() < 1.1

## Which tree grows at (x, z) for a roll r (0..1): T_GUM..T_PALM, or -1 for none. Ghost gums where
## it's wet and along the dry creek lines (river red gums), mulga in groves across the arid middle,
## desert oaks round the red centre, boabs in the Kimberley, pandanus palms up north.
func tree_kind(x: float, z: float, h: float, slope: float, r: float) -> int:
	if h < 2.0 or slope > 0.7: return -1
	var ov := AusLand.trees(x, z)
	if ov >= 0.0: return T_GUM if r < ov * 0.75 else (T_PALM if r < ov else -1)
	for t in towns:
		if (t[1] as Vector2).distance_to(Vector2(x, z)) < t[2] * 0.8: return T_GUM if r < 0.03 else -1
	if _bare(x, z, 14.0): return -1
	var d := inland(x, z)
	var wet := _wet(x, z, d)
	var dry := 1.0 - wet
	var trop := _tropic(z)
	var grove := smoothstep(-0.15, 0.45, n_grove.get_noise_2d(x, z))
	var gum := 0.03 + 0.42 * wet + 0.2 * n_col.get_noise_2d(x * 2.0, z * 2.0) * wet + 0.1 * trop
	var cr := absf(n_veg.get_noise_2d(x, z))
	if cr < 0.035 and d > 1200.0: gum = maxf(gum, 0.6 * dry * smoothstep(0.035, 0.01, cr))
	var mulga := dry * smoothstep(1500.0, 4000.0, d) * (0.1 + 0.45 * grove) * (1.0 - 0.75 * trop)
	var oak := dry * 0.1 * (1.0 - smoothstep(4500.0, 9000.0, Vector2(x, z).distance_to(RED_CENTRE))) * (0.4 + grove)
	var boab := trop * 0.09 * (1.0 - smoothstep(-6000.0, -3500.0, x))
	var palm := trop * (0.025 + 0.1 * (1.0 - smoothstep(600.0, 2500.0, d)))
	var f := 1.0 - _nullarbor(x, z) * 0.97
	var acc := maxf(gum, 0.0) * f
	if r < acc: return T_GUM
	acc += mulga * f
	if r < acc: return T_MULGA
	acc += oak * f
	if r < acc: return T_OAK
	acc += boab * f
	if r < acc: return T_BOAB
	acc += palm * f
	if r < acc: return T_PALM
	return -1

## Which low plant grows at (x, z) for a roll r: spinifex hummocks in the arid middle, saltbush in
## the south and all over the Nullarbor, tussock grass and termite mounds in the tropical savanna,
## ferns and understorey in the wet forests; -1 for none.
func bush_kind(x: float, z: float, h: float, slope: float, r: float) -> int:
	if h < 2.5 or slope > 0.8: return -1
	for t in towns:
		if (t[1] as Vector2).distance_to(Vector2(x, z)) < t[2] * 0.7: return -1
	if _bare(x, z, 10.0): return -1
	var d := inland(x, z)
	if d < 300.0: return -1
	var wet := _wet(x, z, d)
	var trop := _tropic(z)
	var nb := _nullarbor(x, z)
	var dry := (1.0 - wet) * (1.0 - trop)
	var spin := dry * (1.0 - nb) * smoothstep(1500.0, 3500.0, d) * 0.6 * (1.0 - smoothstep(4000.0, 8000.0, z) * 0.6)
	var salt := maxf(nb * 0.42, dry * 0.16 * smoothstep(2500.0, 7000.0, z))
	var tuss := trop * (1.0 - wet * 0.3) * 0.5
	var mound := trop * 0.03 * smoothstep(800.0, 2500.0, d)
	var fern := wet * (1.0 - trop) * 0.28
	var acc := spin
	if r < acc: return B_SPIN
	acc += salt
	if r < acc: return B_SALT
	acc += tuss
	if r < acc: return B_TUSSOCK
	acc += mound
	if r < acc: return B_MOUND
	acc += fern
	if r < acc: return B_FERN
	return -1

## How scrubby the ground looks from a distance (the freckles in the ground's shader), 0..1.
func scrub(x: float, z: float, h: float, slope: float) -> float:
	if h < 2.2: return 0.0
	var d := inland(x, z)
	if d < 150.0: return 0.0
	if _bare(x, z, 9.0): return 0.0
	var wet := _wet(x, z, d)
	var grove := smoothstep(-0.3, 0.5, n_grove.get_noise_2d(x, z))
	var k := 0.3 + 0.3 * grove + 0.35 * wet
	var cr := absf(n_veg.get_noise_2d(x, z))
	if cr < 0.04 and d > 1200.0: k = maxf(k, 0.85)
	k = lerpf(k, 0.55, _nullarbor(x, z))
	return clampf(k * (1.0 - smoothstep(0.45, 0.8, slope)) * smoothstep(150.0, 600.0, d), 0.0, 1.0)

# ---------- names, for the signs ----------
## [the place, the state] at (x, z) of this frame.
func place(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	var state := "Northern Territory"
	if x < -3800.0: state = "Western Australia"
	elif z > 18000.0: state = "Tasmania"
	elif x > 9000.0: state = "Queensland" if z < 6500.0 else ("New South Wales" if z < 12800.0 else "Victoria")
	elif z > 6500.0: state = "South Australia"
	for lm in landmarks:
		if (lm[1] as Vector2).distance_to(p) < lm[2]: return [lm[0], state]
	for t in towns:
		if (t[1] as Vector2).distance_to(p) < t[2] * 2.2: return [t[0], state]
	if p.distance_to(ll(131.04, 25.34)) < 2500.0: return ["Uluru", state]
	if p.distance_to(ll(128.6, 25.2)) < 2200.0: return ["Kata Tjuta", state]
	var le := ll(137.3, 28.4)
	if Vector2((x - le.x) / 2700.0, (z - le.y) / 1500.0).length() < 1.3: return ["Kati Thanda–Lake Eyre", state]
	if p.distance_to(ll(136.6, 25.6)) < 3200.0: return ["The Simpson Desert", state]
	var ck := Vector2i(int(floor(x / RC)), int(floor(z / RC)))
	if road_cells.has(ck):
		for e in road_cells[ck][2]:
			var pts: PackedVector2Array = roads[e[0]][1]
			if _seg_d(p, pts[e[1]], pts[e[1] + 1]) < 31.0: return [roads[e[0]][0], state]
	var d := inland(x, z)
	if d < 0.0: return ["The Coral Sea" if x > 9000.0 and z < 6000.0 else ("The Great Australian Bight" if z > 6000.0 and x < 6000.0 else "Open ocean"), "off Australia"]
	if absf(z - (23.65 - LAT0) * KM_DEG) < 1500.0 and x > -3200.0 and x < 4200.0: return ["The MacDonnell Ranges", state]
	if p.distance_to(Vector2(0, 0)) < 9000.0 and d > 3000.0: return ["The Red Centre", state]
	if z < -9000.0: return ["The Top End", state]
	if x > 9000.0 and d > 1500.0 and d < 9000.0: return ["The Great Dividing Range", state]
	if z > 6500.0 and z < 9000.0 and x < 0.0 and d < 6000.0: return ["The Nullarbor Plain", state]
	return ["The Outback", state] if d > 3500.0 else ["The coast", state]

# ---------- streaming the land ----------
func _queue(key: Vector2i, lod: int) -> void:
	var qk := Vector3i(key.x, key.y, lod)
	if _queued.has(qk): return
	_queued[qk] = true
	_mutex.lock()
	_jobs.append([key, lod])
	_mutex.unlock()
	_sem.post()

func _worker() -> void:
	while true:
		_sem.wait()
		_mutex.lock()
		if _quit:
			_mutex.unlock()
			return
		if _jobs.is_empty():
			_mutex.unlock()
			continue
		# nearest first
		var best := 0
		var bd := INF
		for i in _jobs.size():
			var c: Vector2 = chunks[_jobs[i][0]].c
			var dd: float = c.distance_to(_cam2) - (_jobs[i][1] * 4000.0)
			if dd < bd: bd = dd; best = i
		var job: Array = _jobs.pop_at(best)
		_working = true
		_mutex.unlock()
		var out := _make_chunk(job[0], job[1])
		_mutex.lock()
		_done.append([job[0], job[1], out[0], out[1], out[2]])
		_working = false
		_mutex.unlock()

var _cam2 := Vector2.ZERO

func _idx(n: int) -> PackedInt32Array:
	if _idx_cache.has(n): return _idx_cache[n]
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	# the skirt: a second ring under the edge
	var ring: Array = []
	for i in n: ring.append(i)
	for j in range(1, n): ring.append(j * n + n - 1)
	for i in range(n - 2, -1, -1): ring.append((n - 1) * n + i)
	for j in range(n - 2, 0, -1): ring.append(j * n)
	var base := n * n
	for k in ring.size():
		var a: int = ring[k]
		var b: int = ring[(k + 1) % ring.size()]
		var sa := base + k
		var sb := base + (k + 1) % ring.size()
		idx.append_array([a, sa, b, b, sa, sb])
	_idx_cache[n] = [idx, ring]
	return idx

## Build one chunk at one level (on the worker): [mesh arrays, tree transforms, shrub transforms].
func _make_chunk(key: Vector2i, lod: int) -> Array:
	var ch: Dictionary = chunks[key]
	var c: Vector2 = ch.c
	var sp: float = LODS[lod][0]
	var n: int = LODS[lod][1]
	var o := c - Vector2(CHUNK, CHUNK) * 0.5
	var origin := _lay(c.x, c.y, 0.0)
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = height(o.x + i * sp, o.y + j * sp)
	var verts := PackedVector3Array()
	verts.resize(n * n)
	var cols := PackedColorArray()
	cols.resize(n * n)
	for j in n:
		for i in n:
			var x := o.x + i * sp
			var z := o.y + j * sp
			var h := hs[j * n + i]
			verts[j * n + i] = _lay(x, z, h) - origin
			var hx := hs[j * n + mini(i + 1, n - 1)] - hs[j * n + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, n - 1) * n + i] - hs[maxi(j - 1, 0) * n + i]
			var slope := Vector2(hx, hz).length() / (2.0 * sp)
			var cl := colour(x, z, h, slope).srgb_to_linear()
			cl.a = scrub(x, z, h, slope)
			cols[j * n + i] = cl
	var uvs := PackedVector2Array()
	uvs.resize(n * n)
	for j in n:
		for i in n:
			uvs[j * n + i] = Vector2(o.x + i * sp, o.y + j * sp)
	var norms := PackedVector3Array()
	norms.resize(n * n)
	for j in n:
		for i in n:
			var a := verts[j * n + mini(i + 1, n - 1)] - verts[j * n + maxi(i - 1, 0)]
			var b := verts[mini(j + 1, n - 1) * n + i] - verts[maxi(j - 1, 0) * n + i]
			norms[j * n + i] = b.cross(a).normalized()
	# the skirt hangs under the edge
	_idx(n)
	var ring: Array = _idx_cache[n][1]
	for k in ring:
		var v: Vector3 = verts[k]
		verts.append(v - norms[k] * (14.0 + sp * 0.3))
		norms.append(norms[k])
		cols.append(cols[k])
		uvs.append(uvs[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = _idx_cache[n][0]
	# trees with the middle level (by kind, in tiles); the low plants close in
	var trees: Array = []
	var shrubs: Array = []
	if lod == 1:
		for kd in tree_meshes.size():
			var tl := []
			for t in TILES_T * TILES_T: tl.append([])
			trees.append(tl)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		var step := 30.0
		var m := int(CHUNK / step)
		for j in m:
			for i in m:
				var x := o.x + (i + rng.randf()) * step
				var z := o.y + (j + rng.randf()) * step
				var r := rng.randf()
				var yaw := rng.randf() * TAU
				var s := 0.7 + rng.randf() * 0.7
				var h := height(x, z)
				var kd := tree_kind(x, z, h, absf(height(x + 6.0, z) - h) / 6.0, r)
				if kd < 0: continue
				var p := _lay(x, z, h - 0.3)
				var sc := Vector3.ONE * s
				if kd == T_MULGA: sc = Vector3(s, s * (0.8 + 0.4 * r), s)
				var b := Basis(Quaternion(Vector3.UP, _up(x, z))) * Basis(Vector3.UP, yaw).scaled(sc)
				(trees[kd][_tile2(i, j, m, TILES_T)] as Array).append(Transform3D(b, p - origin))
	if lod == 2:
		for kd in bush_meshes.size():
			var tl := []
			for t in TILES * TILES: tl.append([])
			shrubs.append(tl)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key) + 7
		var step := 13.0
		var m := int(CHUNK / step)
		for j in m:
			for i in m:
				var x := o.x + (i + rng.randf()) * step
				var z := o.y + (j + rng.randf()) * step
				var r := rng.randf()
				var yaw := rng.randf() * TAU
				var s := 0.6 + rng.randf() * 0.9
				var r2 := rng.randf()
				if r > 0.7: continue          # (cheap early out: no kind is likelier than that)
				var h := height(x, z)
				var kd := bush_kind(x, z, h, 0.0, r)
				if kd < 0: continue
				var p := _lay(x, z, h - 0.15)
				var sc := Vector3(s, s * (0.6 + r2 * 0.5), s)
				if kd == B_SPIN: sc *= 1.3
				if kd == B_MOUND:
					# the magnetic ones are thin slabs, all facing north-south
					sc = Vector3(s, s * (0.8 + r2 * 0.7), s * (0.35 if r2 > 0.5 else 1.0))
					if r2 > 0.5: yaw = 0.0
				shrubs[kd][_tile(i, j, m)].append(Transform3D(Basis(Quaternion(Vector3.UP, _up(x, z))) * Basis(Vector3.UP, yaw).scaled(sc), p - origin))
	return [arr, trees, shrubs]

const TILES := 4        # trees and scrub go in tiles of a chunk, each culled at its own distance
const TILES_T := 2      # (trees in bigger tiles: there are more kinds of them, and they're seen further)

static func _tile2(i: int, j: int, m: int, nt: int) -> int:
	return mini(j * nt / m, nt - 1) * nt + mini(i * nt / m, nt - 1)

static func _tile(i: int, j: int, m: int) -> int:
	return mini(j * TILES / m, TILES - 1) * TILES + mini(i * TILES / m, TILES - 1)

## A point h above the sea at (x, z) of this frame, on the planet's true surface.
func _lay(x: float, z: float, h: float) -> Vector3:
	var s := Planet.surface(pose * Vector3(x, 0.0, z))
	return pose_i * ((s[0] as Vector3) + (s[1] as Vector3) * h)

## The (x, z) of this frame under a true point: the inverse of _lay (a few rounds of correction,
## since out at the edges the planet has curved well away from this frame's flat plane).
func local(t: Vector3) -> Vector2:
	var s0: Vector3 = Planet.surface(t)[0]
	var want := pose_i * s0
	var q := Vector2(want.x, want.z)
	for i in 3:
		var got := pose_i * (Planet.surface(pose * Vector3(q.x, 0.0, q.y))[0] as Vector3)
		q += Vector2(want.x - got.x, want.z - got.z)
	return q

## Which way is up at (x, z), in this frame.
func _up(x: float, z: float) -> Vector3:
	var s := Planet.surface(pose * Vector3(x, 0.0, z))
	return (pose_i.basis * (s[1] as Vector3)).normalized()

var _far_dt := 0.0

func _process(dt: float) -> void:
	_t += dt
	if Planet.me == null: return
	var lc := _focus_local()
	_mutex.lock()
	_cam2 = Vector2(lc.x, lc.z)
	var done := _done.duplicate()
	_done.clear()
	_mutex.unlock()
	var t0 := Time.get_ticks_usec()
	var k := 0
	while k < done.size():
		var d: Array = done[k]
		_install(d[0], d[1], d[2], d[3], d[4])
		k += 1
		if Time.get_ticks_usec() - t0 > 4000: break
	if k < done.size():
		# (what didn't fit in this frame goes back for the next)
		_mutex.lock()
		_done = done.slice(k) + _done
		_mutex.unlock()
	# from far off (at home, say) the continent's below the horizon: look after it now and then
	var far_off := Vector2(lc.x, lc.z).length() > 45000.0
	_far_dt += dt
	if far_off and Engine.get_process_frames() % 30 != 0: return
	dt = _far_dt
	_far_dt = 0.0
	_choose(Vector2(lc.x, lc.z), maxf(0.0, lc.y))
	_animate(dt, Vector2(lc.x, lc.z))
	if sights: sights.animate(dt, Vector2(lc.x, lc.z))
	if traffic: traffic.animate(dt, Vector2(lc.x, lc.z), lc.y)

func _install(key: Vector2i, lod: int, arr: Array, trees: Array, shrubs: Array) -> void:
	var ch: Dictionary = chunks[key]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = tmat
	mi.position = _lay(ch.c.x, ch.c.y, 0.0)
	mi.visible = false
	add_child(mi)
	if ch.lod[lod]: ch.lod[lod].queue_free()
	ch.lod[lod] = mi
	if lod == 1:
		_free_all(ch.trees)
		ch.trees = []
		for kd in trees.size():
			ch.trees.append_array(_scatter(trees[kd], tree_meshes[kd], mi.position, TREE_VIS[kd], kd != T_PALM))
	if lod == 2:
		_free_all(ch.shrubs)
		ch.shrubs = []
		for kd in shrubs.size():
			ch.shrubs.append_array(_scatter(shrubs[kd], bush_meshes[kd], mi.position, BUSH_VIS[kd], kd == B_MOUND))

## How far the trees and plants show, from the view-distance setting (0.5..1 of their full range).
var detail := 1.0

func set_detail(view: float) -> void:
	var d := lerpf(0.5, 1.0, clampf((view - 0.4) / 0.6, 0.0, 1.0))
	if is_equal_approx(d, detail): return
	var k := d / detail
	detail = d
	for key in chunks:
		var ch: Dictionary = chunks[key]
		for a in [ch.trees, ch.shrubs]:
			if a == null: continue
			for n in a:
				var mmi := n as MultiMeshInstance3D
				mmi.visibility_range_end *= k
				mmi.visibility_range_end_margin *= k

## MultiMeshes of one mesh, one per tile, each culled by distance on its own.
func _scatter(tiles: Array, mesh: Mesh, at: Vector3, vis: float, shadow: bool) -> Array:
	vis *= detail
	var out := []
	for xs in tiles:
		if xs.is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xs.size()
		for i in xs.size(): mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = at
		mmi.material_override = mat
		mmi.visibility_range_end = vis
		mmi.visibility_range_end_margin = vis * 0.1
		if not shadow: mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		out.append(mmi)
	return out

func _free_all(a) -> void:
	if a == null: return
	for n in a: (n as Node).queue_free()

func _show_all(a, on: bool) -> void:
	if a == null: return
	for n in a: (n as Node3D).visible = on

## Which level each chunk shows: the finest wanted that's built (else the next coarser), and ask
## the worker for what's missing; drop fine levels far behind.
func _choose(cam: Vector2, alt: float) -> void:
	var missing := false
	for key in chunks:
		var ch: Dictionary = chunks[key]
		var d: float = (ch.c as Vector2).distance_to(cam) + alt * 0.6
		var want := 0
		if d < LOD_NEAR[2]: want = 2
		elif d < LOD_NEAR[1]: want = 1
		for l in range(1, want + 1):
			if ch.lod[l] == null: _queue(key, l)
		var show := -1
		for l in range(want, -1, -1):
			if ch.lod[l] != null: show = l; break
		if show != want: missing = true
		for l in 3:
			if ch.lod[l]: ch.lod[l].visible = l == show
		_show_all(ch.trees, show >= 1)
		_show_all(ch.shrubs, show >= 2)
		# free what's well out of range
		if d > LOD_NEAR[2] * 2.2 and ch.lod[2]:
			ch.lod[2].queue_free(); ch.lod[2] = null
			_free_all(ch.shrubs); ch.shrubs = null
			_queued.erase(Vector3i(key.x, key.y, 2))
		if d > LOD_NEAR[1] * 1.8 and ch.lod[1]:
			ch.lod[1].queue_free(); ch.lod[1] = null
			_free_all(ch.trees); ch.trees = null
			_queued.erase(Vector3i(key.x, key.y, 1))
	_missing = missing

# ---------- trees ----------
func _eucalypt() -> ArrayMesh:
	var g := GeoBuilder.new()
	var bark := Color(0.82, 0.8, 0.74).srgb_to_linear()      # ghost gum: white trunk
	var leaf := Color(0.42, 0.48, 0.32).srgb_to_linear()
	var leaf2 := Color(0.36, 0.42, 0.27).srgb_to_linear()
	g.sides(-0.25, 0.0, -0.25, 0.25, 6.5, 0.25, bark)
	g.box(-3.0, 5.8, -2.4, 2.6, 8.6, 2.2, leaf)
	g.box(-1.6, 8.4, -1.8, 2.0, 10.2, 1.2, leaf2)
	return g.to_mesh()

func _shrub() -> ArrayMesh:
	var g := GeoBuilder.new()
	var c := Color(0.66, 0.56, 0.3).srgb_to_linear()      # spinifex: a straw-yellow, grey-green-tipped hummock
	g.sides(-0.9, 0.0, -0.9, 0.9, 0.45, 0.9, c)
	g.top(-0.9, -0.9, 0.9, 0.9, 0.45, c.lightened(0.06))
	g.box(-0.55, 0.45, -0.6, 0.6, 0.8, 0.55, Color(0.58, 0.58, 0.36).srgb_to_linear())
	return g.to_mesh()

func _mulga() -> ArrayMesh:
	var g := GeoBuilder.new()
	var bark := Color(0.32, 0.26, 0.2).srgb_to_linear()
	var leaf := Color(0.47, 0.5, 0.36).srgb_to_linear()      # mulga: grey-green, a wide flat crown
	g.sides(-0.12, 0.0, -0.12, 0.12, 2.0, 0.12, bark)
	g.box(-2.2, 1.7, -1.9, 2.0, 3.2, 2.1, leaf)
	g.box(-1.2, 3.1, -1.0, 1.4, 3.8, 1.2, leaf.darkened(0.08))
	return g.to_mesh()

func _oak() -> ArrayMesh:
	var g := GeoBuilder.new()
	var bark := Color(0.24, 0.2, 0.17).srgb_to_linear()
	var leaf := Color(0.28, 0.33, 0.26).srgb_to_linear()     # desert oak: dark, drooping, tall and narrow
	g.sides(-0.22, 0.0, -0.22, 0.22, 4.0, 0.22, bark)
	g.box(-1.5, 3.0, -1.5, 1.5, 9.0, 1.5, leaf)
	g.box(-0.9, 9.0, -0.9, 0.9, 11.5, 0.9, leaf.darkened(0.1))
	return g.to_mesh()

func _boab() -> ArrayMesh:
	var g := GeoBuilder.new()
	var bark := Color(0.62, 0.56, 0.5).srgb_to_linear()      # boab: a fat grey bottle of a trunk
	var leaf := Color(0.4, 0.5, 0.27).srgb_to_linear()
	g.box(-1.3, 0.0, -1.3, 1.3, 2.6, 1.3, bark)
	g.box(-0.9, 2.6, -0.9, 0.9, 4.4, 0.9, bark)
	for a in 3:
		var dx := cos(a * TAU / 3.0 + 0.4) * 1.5
		var dz := sin(a * TAU / 3.0 + 0.4) * 1.5
		g.box(dx - 1.2, 4.6, dz - 1.2, dx + 1.2, 5.8, dz + 1.2, leaf)
	return g.to_mesh()

func _pandanus() -> ArrayMesh:
	var g := GeoBuilder.new()
	var trunk := Color(0.5, 0.44, 0.36).srgb_to_linear()     # pandanus: a thin trunk, a tuft of spiky fronds
	var leaf := Color(0.36, 0.5, 0.24).srgb_to_linear()
	g.sides(-0.14, 0.0, -0.14, 0.14, 4.8, 0.14, trunk)
	for a in 6:
		var dir := Vector3(cos(a * TAU / 6.0), 0.0, sin(a * TAU / 6.0))
		var side := Vector3(-dir.z, 0.0, dir.x) * 0.35
		var base := Vector3(0, 4.7, 0)
		var tip := base + dir * 2.6 + Vector3(0, 0.6 - 1.4 * (a % 2), 0)
		g.face([base - side, base + side, tip], Vector3.UP, leaf)
		g.face([base - side, tip, base + side], Vector3.DOWN, leaf.darkened(0.2))
	g.box(-0.4, 4.4, -0.4, 0.4, 5.3, 0.4, leaf)
	return g.to_mesh()

func _saltbush() -> ArrayMesh:
	var g := GeoBuilder.new()
	var c := Color(0.55, 0.6, 0.53).srgb_to_linear()          # saltbush and bluebush: silvery grey-green
	g.sides(-0.7, 0.0, -0.7, 0.7, 0.6, 0.7, c)
	g.top(-0.7, -0.7, 0.7, 0.7, 0.6, c.lightened(0.1))
	g.box(-0.4, 0.6, -0.4, 0.4, 0.85, 0.4, c.lightened(0.05))
	return g.to_mesh()

func _tussock() -> ArrayMesh:
	var g := GeoBuilder.new()
	var c := Color(0.78, 0.68, 0.38).srgb_to_linear()         # tall golden savanna grass
	g.pyramid(0.0, 0.0, 0.45, 0.0, 1.3, c)
	g.pyramid(0.35, 0.2, 0.3, 0.0, 1.0, c.darkened(0.08))
	return g.to_mesh()

func _mound() -> ArrayMesh:
	var g := GeoBuilder.new()
	var c := Color(0.72, 0.48, 0.28).srgb_to_linear()         # a termite mound, the red-brown of the dirt
	g.box(-0.9, 0.0, -0.8, 0.9, 1.4, 0.8, c)
	g.box(-0.6, 1.4, -0.55, 0.6, 2.8, 0.55, c.darkened(0.04))
	g.box(-0.35, 2.8, -0.3, 0.35, 3.8, 0.3, c.darkened(0.08))
	g.pyramid(0.0, 0.0, 0.2, 3.8, 0.7, c.darkened(0.1))
	return g.to_mesh()

func _fern() -> ArrayMesh:
	var g := GeoBuilder.new()
	var c := Color(0.24, 0.38, 0.17).srgb_to_linear()         # the forest's understorey
	g.box(-0.9, 0.0, -0.8, 0.9, 0.9, 0.8, c)
	g.box(-0.5, 0.9, -0.5, 0.6, 1.4, 0.4, c.lightened(0.06))
	return g.to_mesh()

# ---------- the towns and the sights ----------
## A frame standing on the ground at (x, z) of this frame, north still north.
func site_xf(x: float, z: float) -> Transform3D:
	var up := _up(x, z)
	var e := Vector3(1, 0, 0)
	e = (e - up * e.dot(up)).normalized()
	return Transform3D(Basis(e, up, e.cross(up)).orthonormalized(), _lay(x, z, 0.0))

## The ground's height at (x, z) of a site's frame (its own flat coordinates).
func site_ground(xf: Transform3D, x: float, z: float) -> float:
	var lc := local(pose * (xf * Vector3(x, 0.0, z)))
	return (xf.affine_inverse() * _lay(lc.x, lc.y, height(lc.x, lc.y))).y

func _site(name: String, at: Vector2) -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.transform = site_xf(at.x, at.y)
	add_child(n)
	return n

func _c(hex: int) -> Color: return City.col(hex)

func _label(parent: Node3D, text: String, pos: Vector3, px := 0.5) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.pixel_size = px
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color(1, 0.95, 0.85, 0.9)
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.visibility_range_end = 26000.0
	l.visibility_range_begin = 450.0      # names for finding a place from afar; up close you're there
	parent.add_child(l)

func _mesh(parent: Node3D, g: GeoBuilder, vis := 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	if vis > 0.0: mi.visibility_range_end = vis
	parent.add_child(mi)

var _town_c := Vector2.ZERO       # the town being built's centre

## Whether (x, z) of the town being built is clear of the highways by r metres.
func _clear(x: float, z: float, r: float) -> bool:
	return road_d(_town_c.x + x, _town_c.y + z) > r

func _build_places() -> void:
	for t in towns:
		_town_c = t[1]
		var n := _site(t[0], t[1])
		var g := GeoBuilder.new()
		var gf := func(x: float, z: float) -> float: return site_ground(n.transform, x, z)
		var spr: Dictionary = SPRAWL.get(t[0], {})
		_cur = AusCities.new(self, n, g, spr.get("r", 300.0), t[0].hash())
		match t[3]:
			"city": _sydney(n, g, gf)
			"town": _town(n, g, gf, t[0], t[2])
			"outback": _alice(n, g, gf)
			"opal": _coober(n, g, gf)
			"resort": _yulara(n, g, gf)
			_: _roadhouse(n, g, gf, t[0])
		if not spr.is_empty():
			_grow(t[0], _cur, spr)
			cities[t[0]] = _cur
		_mesh(n, g, 14000.0)
		_cur = null
		_label(n, t[0], Vector3(0, 220.0 if t[3] == "city" else 120.0, 0), 0.6 if t[3] == "city" else 0.4)
	# Uluru and Kata Tjuta's names, high over them
	var u := _site("Uluru", ll(131.04, 25.34))
	_label(u, "Uluru", Vector3(0, 480.0, 0), 0.5)
	var k := _site("Kata Tjuta", ll(128.6, 25.2))
	_label(k, "Kata Tjuta", Vector3(0, 280.0, 0), 0.4)
	# the airstrips: asphalt, a centre line, a windsock
	for f in flats:
		var a := _site("strip", f[0])
		var g2 := GeoBuilder.new()
		var hs: Vector2 = f[1]
		var gy := site_ground(a.transform, 0, 0) + 0.12
		var rot: float = f[2]
		var ca := cos(rot)
		var sa := sin(rot)
		var q := func(u: float, v: float, y: float) -> Vector3: return Vector3(u * ca - v * sa, y, u * sa + v * ca)
		g2.quad(q.call(-hs.x, -hs.y, gy), q.call(hs.x, -hs.y, gy), q.call(hs.x, hs.y, gy), q.call(-hs.x, hs.y, gy), Vector3.UP, 0, 0, 1, 1, _c(0x3a3a3c))
		var dash := -hs.x + 30.0
		while dash < hs.x - 30.0:
			g2.quad(q.call(dash, -0.4, gy + 0.03), q.call(dash + 18.0, -0.4, gy + 0.03), q.call(dash + 18.0, 0.4, gy + 0.03), q.call(dash, 0.4, gy + 0.03), Vector3.UP, 0, 0, 1, 1, _c(0xf0f0e8))
			dash += 40.0
		var ws: Vector3 = q.call(-hs.x + 40.0, hs.y + 18.0, 0.0)
		ws.y = site_ground(a.transform, ws.x, ws.z)
		g2.box(ws.x - 0.08, ws.y, ws.z - 0.08, ws.x + 0.08, ws.y + 6.0, ws.z + 0.08, _c(0xdddddd))
		g2.box(ws.x, ws.y + 5.4, ws.z - 0.25, ws.x + 2.2, ws.y + 5.9, ws.z + 0.25, _c(0xff7a1a))
		_mesh(a, g2, 9000.0)

## The highways: an asphalt ribbon with red dirt shoulders and a broken white line, laid on the
## ground every 15 m.
func _build_roads() -> void:
	var asphalt := _c(0x34312e)
	var shoulder := _c(0x8a5a3a)
	var white := _c(0xe8e6dc)
	for ri in roads.size():
		var pts: PackedVector2Array = roads[ri][1]
		var hh: PackedFloat32Array = road_h[ri]
		var n := pts.size()
		# the road in pieces of about 2 km, each its own mesh (so each is culled on its own)
		var i0 := 0
		while i0 < n - 1:
			var i1 := mini(i0 + 80, n - 1)
			var g := GeoBuilder.new()
			var sides := []
			for i in range(i0, i1 + 1):
				var d := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
				sides.append(Vector2(-d.y, d.x))
			for i in range(i0, i1):
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[i + 1]
				var sa: Vector2 = sides[i - i0]
				var sb: Vector2 = sides[i + 1 - i0]
				for band in [[-6.5, -3.6, shoulder, 0.26], [-3.6, 3.6, asphalt, 0.32], [3.6, 6.5, shoulder, 0.26]]:
					var w0: float = band[0]
					var w1: float = band[1]
					var lift: float = band[3]
					var p00 := a + sa * w0
					var p01 := b + sb * w0
					var p11 := b + sb * w1
					var p10 := a + sa * w1
					g.quad(_lay(p00.x, p00.y, hh[i] + lift), _lay(p01.x, p01.y, hh[i + 1] + lift), _lay(p11.x, p11.y, hh[i + 1] + lift), _lay(p10.x, p10.y, hh[i] + lift), Vector3.UP, 0, 0, 1, 1, band[2])
				# the broken centre line: 9 m dashes every 25 m
				var m0 := a.lerp(b, 0.1)
				var m1 := a.lerp(b, 0.46)
				var mh0 := lerpf(hh[i], hh[i + 1], 0.1) + 0.36
				var mh1 := lerpf(hh[i], hh[i + 1], 0.46) + 0.36
				g.quad(_lay(m0.x - sa.x * 0.12, m0.y - sa.y * 0.12, mh0), _lay(m1.x - sa.x * 0.12, m1.y - sa.y * 0.12, mh1), _lay(m1.x + sa.x * 0.12, m1.y + sa.y * 0.12, mh1), _lay(m0.x + sa.x * 0.12, m0.y + sa.y * 0.12, mh0), Vector3.UP, 0, 0, 1, 1, white)
			var mi := MeshInstance3D.new()
			mi.mesh = g.to_mesh()
			mi.material_override = _road_mat()
			mi.visibility_range_end = 12000.0
			add_child(mi)
			i0 = i1

var _rmat: StandardMaterial3D

func _road_mat() -> StandardMaterial3D:
	if _rmat: return _rmat
	_rmat = StandardMaterial3D.new()
	_rmat.vertex_color_use_as_albedo = true
	_rmat.roughness = 0.9
	_rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _rmat

# ---------- Sydney ----------
func _sydney(n: Node3D, g: GeoBuilder, gf: Callable) -> void:
	var R := Rng.new(61)
	var glass := [_c(0x5f7a8c), _c(0x7a8e9a), _c(0x46586a), _c(0x9aa6ae), _c(0xc8c2b4)]
	# the harbour runs east-west just north of the middle (z about -260 here)
	var hz := (33.84 - 33.90) * KM_DEG
	# Sydney Tower: a thin shaft and its golden turret, over the city
	var st := Vector3(-90.0, 0, hz + 430.0)
	st.y = gf.call(st.x, st.z)
	for k in 8:
		var a := k * TAU / 8.0
		g.box(st.x + cos(a) * 3.5 - 0.6, st.y, st.z + sin(a) * 3.5 - 0.6, st.x + cos(a) * 3.5 + 0.6, st.y + 236.0, st.z + sin(a) * 3.5 + 0.6, _c(0xb8bcc0))
	g.box(st.x - 2.5, st.y, st.z - 2.5, st.x + 2.5, st.y + 236.0, st.z + 2.5, _c(0x9aa0a6))
	_reg(st.x - 4.5, st.z - 4.5, st.x + 4.5, st.z + 4.5, 268.0)
	for k in 6:
		var r := 13.0 - absf(k - 2.5) * 1.6
		g.box(st.x - r, st.y + 218.0 + k * 3.2, st.z - r, st.x + r, st.y + 221.2 + k * 3.2, st.z + r, _c(0xc9a24a) if k % 2 == 0 else _c(0x5a6a7a))
	g.box(st.x - 0.4, st.y + 237.0, st.z - 0.4, st.x + 0.4, st.y + 268.0, st.z + 0.4, _c(0xd0d0d0))
	# the Opera House on its point east of the bridge: a granite podium and the white shells
	var op := Vector3(120.0, 0, hz + 235.0)
	op.y = gf.call(op.x, op.z)
	g.box(op.x - 62, op.y - 2, op.z - 38, op.x + 62, op.y + 7, op.z + 38, _c(0xc9a88a))
	_reg(op.x - 62, op.z - 38, op.x + 62, op.z + 38, 30.0)
	g.box(op.x - 70, op.y - 2, op.z - 46, op.x + 70, op.y + 1.5, op.z + 46, _c(0xb89a80))
	for sl in [[-42.0, -8.0, 34.0, -1.0], [-22.0, -8.0, 28.0, -1.0], [-6.0, -8.0, 20.0, -1.0], [-34.0, 16.0, 16.0, 1.0],
			[8.0, 14.0, 30.0, -1.0], [27.0, 14.0, 25.0, -1.0], [42.0, 14.0, 18.0, -1.0], [20.0, -20.0, 14.0, 1.0]]:
		_sail(g, Vector3(op.x + sl[0], op.y + 7.0, op.z + sl[1]), sl[2], sl[3])
	# the Harbour Bridge: a steel arch over the water, a lower chord and a flatter upper one tied
	# by a lattice, the deck hung from it, granite pylons at each end
	var bx := -40.0
	var z0 := hz - 250.0
	var z1 := hz + 250.0
	var deck := 50.0
	var steel := _c(0x5c6066)
	var dark := _c(0x44484e)
	var stone := _c(0xc4b79c)
	for side in [-1.0, 1.0]:
		var bz: float = z0 if side < 0 else z1
		for e in [-19.0, 19.0]:
			var py: float = gf.call(bx + e, bz)
			g.box(bx + e - 6, py - 2, bz - 11, bx + e + 6, deck + 38.0, bz + 11, stone)
			_reg(bx + e - 6, bz - 11, bx + e + 6, bz + 11, deck + 38.0 - py)
			g.box(bx + e - 7, deck + 36.0, bz - 12, bx + e + 7, deck + 39.0, bz + 12, stone.darkened(0.08))
	var yb := func(t: float) -> float: return deck - 14.0 + 112.0 * 4.0 * t * (1.0 - t)
	var yt := func(t: float) -> float: return deck + 22.0 + 86.0 * 4.0 * t * (1.0 - t)
	var segs := 40
	for sg in segs:
		var t0 := float(sg) / segs
		var t1 := float(sg + 1) / segs
		var za := lerpf(z0, z1, t0)
		var zb := lerpf(z0, z1, t1)
		var ba: float = yb.call(t0)
		var bb: float = yb.call(t1)
		var ta: float = yt.call(t0)
		var tb: float = yt.call(t1)
		for e in [-14.0, 14.0]:
			var x: float = bx + e
			# the chords: bands of plate on both sides of each arch
			for dx in [-1.2, 1.2]:
				g.face([Vector3(x + dx, ba, za), Vector3(x + dx, bb, zb), Vector3(x + dx, bb + 5.0, zb), Vector3(x + dx, ba + 5.0, za)], Vector3(dx, 0, 0), steel)
				g.face([Vector3(x + dx, ta - 3.0, za), Vector3(x + dx, tb - 3.0, zb), Vector3(x + dx, tb, zb), Vector3(x + dx, ta, za)], Vector3(dx, 0, 0), steel)
			g.face([Vector3(x - 1.2, ta, za), Vector3(x + 1.2, ta, za), Vector3(x + 1.2, tb, zb), Vector3(x - 1.2, tb, zb)], Vector3.UP, dark)
			g.face([Vector3(x - 1.2, ba, za), Vector3(x + 1.2, ba, za), Vector3(x + 1.2, bb, zb), Vector3(x - 1.2, bb, zb)], Vector3.DOWN, dark)
			# the lattice between them: a post and a diagonal each panel
			g.box(x - 0.5, ba + 4.0, za - 0.5, x + 0.5, ta - 2.0, za + 0.5, steel)
			var mid := (za + zb) * 0.5
			var my := ((ba + bb) * 0.5 + (ta + tb) * 0.5) * 0.5
			g.box(x - 0.4, my - 2.0, mid - 0.4, x + 0.4, my + 2.0, mid + 0.4, steel)
			# hangers down to the deck
			if ba > deck + 6.0 and sg % 2 == 0:
				g.box(x - 0.3, deck, za - 0.3, x + 0.3, ba, za + 0.3, dark)
		# cross-bracing over the top between the two arches
		if sg % 2 == 0: g.box(bx - 14.0, ta - 1.5, za - 0.6, bx + 14.0, ta - 0.5, za + 0.6, dark)
		g.box(bx - 18, deck - 2.0, za, bx + 18, deck, zb, _c(0x3a3a3a))
	# the approach spans out beyond the pylons, down to the ground
	for side in [-1.0, 1.0]:
		var zs: float = z0 if side < 0 else z1
		for k in 8:
			var za2: float = zs + side * (12.0 + k * 30.0)
			var zb2: float = za2 + side * 30.0
			var gy2: float = gf.call(bx, zb2)
			var yy := lerpf(deck, gy2 + 1.0, clampf((k + 1) / 8.0, 0.0, 1.0))
			var yy0 := lerpf(deck, gy2 + 1.0, clampf(k / 8.0, 0.0, 1.0))
			g.box(bx - 18, minf(yy, yy0) - 2.0, minf(za2, zb2), bx + 18, maxf(yy, yy0), maxf(za2, zb2), _c(0x3a3a3a))
			g.box(bx - 4, gy2 - 1.0, zb2 - 2, bx + 4, minf(yy, yy0) - 2.0, zb2 + 2, stone)

## One of the Opera House's shells: a pointed white hood, its open mouth facing along z (dir).
func _sail(g: GeoBuilder, at: Vector3, h: float, dir: float) -> void:
	h *= 1.35
	var w := h * 0.7
	var L := h * 1.05
	var A := at + Vector3(-w * 0.5, 0, 0)
	var B := at + Vector3(w * 0.5, 0, 0)
	var T := at + Vector3(0, h, 0.4 * L * dir)
	var R1 := at + Vector3(0, 0.72 * h, -0.4 * L * dir)
	var Bk := at + Vector3(0, 0, -L * dir)
	var white := _c(0xf6f3ec)
	var shade := _c(0xe2ded4)
	g.face([A, T, R1], Vector3(-1, 0.4, 0), white)
	g.face([A, R1, Bk], Vector3(-1, 0.3, 0), shade)
	g.face([B, R1, T], Vector3(1, 0.4, 0), white)
	g.face([B, Bk, R1], Vector3(1, 0.3, 0), shade)
	g.face([A, B, T], Vector3(0, 0.2, dir), _c(0xb8ab94))     # the glass wall under the mouth

# ---------- the cities grown out ----------
## How far each city spreads, its street spacing, its towers, its style.
const SPRAWL := {
	"Sydney": {"r": 2400.0, "sp": 100.0, "cbd_c": Vector2(-60, 400), "cbd": 520.0, "style": "suburb"},
	"Perth": {"r": 1700.0, "sp": 95.0, "cbd_c": Vector2(0, 0), "cbd": 330.0, "style": "suburb"},
	"Darwin": {"r": 1150.0, "sp": 90.0, "cbd_c": Vector2(60, -60), "cbd": 220.0, "style": "tropical"},
	"Cairns": {"r": 1050.0, "sp": 90.0, "cbd_c": Vector2(80, 0), "cbd": 160.0, "style": "tropical"},
	"Alice Springs": {"r": 1150.0, "sp": 110.0, "cbd_c": Vector2(0, 0), "cbd": 0.0, "style": "outback"},
}

func _grow(name: String, C: AusCities, spr: Dictionary) -> void:
	var keep := []
	match name:
		"Sydney":
			var hz := (33.84 - 33.90) * KM_DEG
			# the bridge and its approaches, the Opera House, Sydney Tower stay clear of the grid
			for k in 12: keep.append([Vector2(-40.0, hz - 500.0 + k * 90.0), 40.0])
			keep.append([Vector2(120.0, hz + 235.0), 120.0])
			keep.append([Vector2(-90.0, hz + 430.0), 30.0])
			keep.append([Vector2(260.0, 150.0), 110.0])        # the Botanic Garden
			keep.append([Vector2(-60.0, 300.0), 90.0])         # Hyde Park
			keep.append([Vector2(-260.0, 470.0), 115.0])       # the cricket ground
			keep.append([Vector2(390.0, 240.0), 90.0])         # Bondi
			keep.append([Vector2(220.0, -420.0), 120.0])       # the zoo
		"Perth":
			keep.append([Vector2(-110.0, 120.0), 90.0])        # Kings Park
			keep.append([Vector2(20.0, 125.0), 30.0])          # the Bell Tower
			keep.append([Vector2(320.0, 60.0), 120.0])         # the stadium
		"Darwin":
			keep.append([Vector2(60.0, -120.0), 60.0])         # Parliament House
			keep.append([Vector2(-300.0, -40.0), 80.0])        # Mindil Beach
		"Cairns":
			keep.append([Vector2(150.0, 0.0), 60.0])           # the Lagoon
		"Alice Springs":
			keep.append([Vector2(0.0, 30.0), 480.0])           # the old town and Todd Mall
			keep.append([Vector2(-360.0, -60.0), 60.0])        # the Ghan's station
			for k in 30: keep.append([Vector2(40.0 * sin(k * 0.6 * 0.3 * 3.0), -1100.0 + k * 75.0), 45.0])   # the Todd's bed
	# the airstrips are kept clear of streets and houses
	for f in flats:
		var fc := C.from_cont(f[0])
		if fc.length() > C.R + 800.0: continue
		var fd := Vector2(cos(f[2]), sin(f[2]))
		var t := -680.0
		while t <= 680.0:
			keep.append([fc + fd * t, 55.0])
			t += 40.0
	C.grow(spr.sp, spr.cbd_c, spr.cbd, spr.style, keep)
	match name:
		"Sydney":
			C.park(Vector2(260.0, 150.0), 90.0, 60.0)
			C.landmark("Royal Botanic Garden", Vector2(260.0, 150.0), 30.0, 110.0)
			C.park(Vector2(-60.0, 300.0), 55.0, 85.0)
			C.landmark("Hyde Park", Vector2(-60.0, 300.0), 25.0, 90.0)
			C.stadium(Vector2(-260.0, 470.0), 75.0, 60.0, "Sydney Cricket Ground")
			C.beach(Vector2(395.0, 240.0), Vector2(-0.15, 1.0), "Bondi Beach")
			C.park(Vector2(220.0, -420.0), 100.0, 80.0)
			C.landmark("Taronga Zoo", Vector2(220.0, -420.0), 30.0, 120.0)
			C.landmark("Sydney Harbour Bridge", Vector2(-40.0, -72.0), 150.0, 240.0)
			C.landmark("Sydney Opera House", Vector2(120.0, 163.0), 70.0, 120.0)
			C.landmark("Sydney Tower", Vector2(-90.0, 358.0), 300.0, 40.0)
			C.landmark("Darling Harbour", Vector2(-260.0, -10.0), 30.0, 120.0)
			C.landmark("Blue Mountains", Vector2(-2600.0, 600.0), 400.0, 900.0)
		"Perth":
			C.park(Vector2(-110.0, 120.0), 75.0, 55.0)
			C.landmark("Kings Park", Vector2(-110.0, 120.0), 30.0, 90.0)
			var bt := Vector2(20.0, 125.0)
			var by := C.hq(bt.x, bt.y)
			for k in 10:
				var r := 7.0 - k * 0.6
				C.g.box(bt.x - r, by + k * 7.0, bt.y - r, bt.x + r, by + k * 7.0 + 7.0, bt.y + r, City.col(0x6a8a9a) if k % 2 == 0 else City.col(0x9ab8c4))
			C.solid_only(bt.x - 7.0, bt.y - 7.0, bt.x + 7.0, bt.y + 7.0, 70.0)
			C.landmark("The Bell Tower", bt, 85.0, 40.0)
			C.landmark("Elizabeth Quay", Vector2(40.0, 150.0), 20.0, 60.0)
			C.stadium(Vector2(320.0, 60.0), 80.0, 62.0, "Perth Stadium")
			C.beach(Vector2(-178.0, -260.0), Vector2(0.0, 1.0), "Cottesloe Beach")
			C.landmark("Swan River", Vector2(-80.0, 185.0), 20.0, 70.0)
		"Darwin":
			var ph := Vector2(60.0, -120.0)
			C.solid(ph.x - 35.0, ph.y - 22.0, ph.x + 35.0, ph.y + 22.0, C.hq(ph.x, ph.y), 22.0, City.col(0xf2f0ea), City.col(0xb8b4ac))
			C.landmark("Parliament House", ph, 40.0, 60.0)
			C.beach(Vector2(-300.0, -50.0), Vector2(0.9, -0.5), "Mindil Beach", false)
			for k in 8:
				var sp := Vector2(-300.0 + k * 9.0, 0.0)
				var sy := C.hq(sp.x, sp.y)
				C.g.pyramid(sp.x, sp.y, 3.2, sy + 2.4, 1.6, [City.col(0xd02020), City.col(0xf0c020), City.col(0x2a8a4a)][k % 3])
				C.g.box(sp.x - 3.0, sy, sp.y - 3.0, sp.x + 3.0, sy + 2.4, sp.y + 3.0, City.col(0xe8dcc0))
			C.landmark("Mindil Beach Markets", Vector2(-270.0, 0.0), 20.0, 50.0)
			var wh := Vector2(150.0, -230.0)
			C.g.box(wh.x - 12.0, -2.0, wh.y - 140.0, wh.x + 12.0, 2.6, wh.y, City.col(0x8a8070))
			C.landmark("Stokes Hill Wharf", wh + Vector2(0, -70), 20.0, 80.0)
		"Cairns":
			var lg := Vector2(150.0, 0.0)
			var ly := C.hq(lg.x, lg.y)
			C.g.box(lg.x - 45.0, ly - 0.5, lg.y - 20.0, lg.x + 45.0, ly + 0.15, lg.y + 20.0, City.col(0x3fb0d8))
			C.g.box(lg.x - 50.0, ly - 0.6, lg.y - 25.0, lg.x + 50.0, ly + 0.08, lg.y + 25.0, City.col(0xe8dcc0))
			for k in 8: C.palm(Vector3(lg.x - 50.0 + k * 14.0, ly, lg.y - 28.0), 9.0)
			C.landmark("Esplanade Lagoon", lg, 25.0, 60.0)
			for k in 6:
				var bp := Vector2(230.0 + k * 14.0, 180.0)
				C.g.box(bp.x - 2.0, -0.4, bp.y - 8.0, bp.x + 2.0, 1.4, bp.y + 8.0, City.col(0xf0f0f0))
				C.g.box(bp.x - 0.1, 1.4, bp.y - 0.1, bp.x + 0.1, 12.0, bp.y + 0.1, City.col(0xd0d0d0))
			C.landmark("Marlin Marina", Vector2(260.0, 180.0), 20.0, 70.0)
		"Alice Springs":
			var ah := Vector2(380.0, -380.0)
			var ay := C.hq(ah.x, ah.y)
			C.g.box(ah.x - 2.0, ay, ah.y - 2.0, ah.x + 2.0, ay + 14.0, ah.y + 2.0, City.col(0xd8c8a8))
			C.g.pyramid(ah.x, ah.y, 2.2, ay + 14.0, 2.0, City.col(0xd8c8a8))
			C.landmark("Anzac Hill", ah, 30.0, 60.0)
			C.landmark("Todd Mall", Vector2(-60.0, 0.0), 18.0, 120.0)
			# the Telegraph Station, north up the Todd: stone buildings in the gums
			var tg := Vector2(80.0, -950.0)
			for k in 4:
				var o := tg + Vector2((k % 2) * 30.0 - 15.0, (k / 2) * 24.0 - 12.0)
				C.solid(o.x - 8.0, o.y - 5.0, o.x + 8.0, o.y + 5.0, C.hq(o.x, o.y), 3.2, City.col(0xb08a68), City.col(0x8a9096), 1.4)
			C.landmark("Telegraph Station", tg, 22.0, 70.0)
			# the Ghan, in at the station: a platform and a long silver train
			var gs := Vector2(-360.0, -60.0)
			var gy0 := C.hq(gs.x, gs.y)
			C.ribbon(Vector2(gs.x - 4.0, gs.y - 500.0), Vector2(gs.x - 4.0, gs.y + 500.0), 3.2, 0.25, City.col(0x5a4a3a))
			C.g.box(gs.x + 0.5, gy0 - 0.5, gs.y - 120.0, gs.x + 6.0, gy0 + 1.0, gs.y + 120.0, City.col(0xc8b8a0))
			for k in 14:
				var cz := gs.y - 110.0 + k * 17.0
				var cy := C.hq(gs.x - 4.0, cz)
				C.g.box(gs.x - 5.6, cy + 0.6, cz - 8.0, gs.x - 2.4, cy + 4.4, cz + 8.0, City.col(0xc8ccd0) if k > 0 else City.col(0xb02a20))
				C.g.box(gs.x - 5.65, cy + 3.0, cz - 7.5, gs.x - 2.35, cy + 3.5, cz + 7.5, City.col(0xb02a20))
			C.solid_only(gs.x - 5.6, gs.y - 120.0, gs.x - 2.4, gs.y + 130.0, 4.4)
			C.landmark("The Ghan", gs, 14.0, 130.0)
	print("  %s: %d streets, %d buildings" % [name, C.streets, C.houses])

# ---------- small towns ----------
func _town(n: Node3D, g: GeoBuilder, gf: Callable, name: String, rad: float) -> void:
	var R := Rng.new(name.hash())
	var tropical := name == "Darwin" or name == "Cairns"
	if tropical:
		for i in 40:
			var a := R.next() * TAU
			var rr := 80.0 + R.next() * rad
			var x := cos(a) * rr
			var z := sin(a) * rr
			var gy: float = gf.call(x, z)
			if gy < 1.0: continue
			_palm(g, Vector3(x, gy, z), 7.0 + R.next() * 5.0, R.next() * TAU)

func _palm(g: GeoBuilder, p: Vector3, h: float, a: float) -> void:
	var trunk := _c(0x7a6548)
	var leaf := _c(0x3f7a2e)
	g.box(p.x - 0.2, p.y, p.z - 0.2, p.x + 0.2, p.y + h, p.z + 0.2, trunk)
	for k in 6:
		var d := Vector2(cos(a + k * 1.047), sin(a + k * 1.047))
		g.box(p.x + d.x * 1.6 - 0.4, p.y + h - 0.6, p.z + d.y * 1.6 - 0.4, p.x + d.x * 1.6 + 0.4, p.y + h - 0.2, p.z + d.y * 1.6 + 0.4, leaf)
		g.box(p.x + minf(0.0, d.x * 3.0) - 0.3, p.y + h - 1.2, p.z + minf(0.0, d.y * 3.0) - 0.3, p.x + maxf(0.0, d.x * 3.0) + 0.3, p.y + h - 0.8, p.z + maxf(0.0, d.y * 3.0) + 0.3, leaf)

## A building with a corrugated roof and a veranda all round: the outback's way of building.
func _veranda(g: GeoBuilder, x: float, z: float, gy: float, w: float, d: float, wall: Color, roof: Color) -> void:
	g.box(x - w, gy - 1.0, z - d, x + w, gy + 3.4, z + d, wall)
	_reg(x - w, z - d, x + w, z + d, 5.0)
	g.box(x - w - 2.4, gy + 3.4, z - d - 2.4, x + w + 2.4, gy + 3.6, z + d + 2.4, roof)
	for sx in [-w - 2.2, w + 2.2]:
		for sz in [-d - 2.2, d + 2.2]:
			g.box(x + sx - 0.1, gy, z + sz - 0.1, x + sx + 0.1, gy + 3.4, z + sz + 0.1, _c(0x6a5a48))
	g.gable(x - w, z - d, x + w, z + d, gy + 3.6, 1.6, 0.3, roof, wall, w > d)

func _alice(n: Node3D, g: GeoBuilder, gf: Callable) -> void:
	var R := Rng.new(1872)
	# the Todd River: a wide dry bed of pale sand through the middle, river gums along it
	for k in 40:
		var z := -700.0 + k * 35.0
		var x := 40.0 * sin(k * 0.3)
		if k % 3 == 0:
			for s in [-34.0, 34.0]:
				var gy2: float = gf.call(x + s, z)
				var tb := _c(0xe8e4dc)
				g.box(x + s - 0.4, gy2, z - 0.4, x + s + 0.4, gy2 + 9.0, z + 0.4, tb)
				g.box(x + s - 4.5, gy2 + 7.0, z - 4.0, x + s + 4.5, gy2 + 12.0, z + 4.0, _c(0x5a6a3a))
	# the town: low buildings with verandas, along a grid
	for i in 60:
		var x := -420.0 + (i % 10) * 85.0 + R.next() * 20.0
		var z := -260.0 + (i / 10) * 95.0 + R.next() * 20.0
		if absf(x - 40.0 * sin((z + 700.0) / 35.0 * 0.3)) < 60.0: continue
		if not _clear(x, z, 34.0): continue
		var gy: float = gf.call(x, z)
		_veranda(g, x, z, gy, 7.0 + R.next() * 8.0, 6.0 + R.next() * 5.0, [_c(0xe8dcc0), _c(0xd0b890), _c(0xc8a078)][i % 3], [_c(0x9aa0a4), _c(0x7a8a6a), _c(0xa84a30)][int(R.next() * 3)])
	# Anzac Hill's flag, the roadhouse, the sign
	var gy0: float = gf.call(380.0, -380.0)
	g.box(379.8, gy0, -380.2, 380.2, gy0 + 12.0, -379.8, _c(0xdddddd))
	g.box(380.2, gy0 + 10.0, -380.1, 383.2, gy0 + 11.8, -379.9, _c(0x1a3a8a))
	_roadsign(g, gf, Vector3(-80.0, 0, 640.0), "ALICE SPRINGS", n)

func _roadsign(g: GeoBuilder, gf: Callable, p: Vector3, text: String, parent: Node3D) -> void:
	var gy: float = gf.call(p.x, p.z)
	g.box(p.x - 2.6, gy, p.z - 0.1, p.x - 2.4, gy + 3.2, p.z + 0.1, _c(0x8a8a8a))
	g.box(p.x + 2.4, gy, p.z - 0.1, p.x + 2.6, gy + 3.2, p.z + 0.1, _c(0x8a8a8a))
	g.box(p.x - 3.0, gy + 2.0, p.z - 0.05, p.x + 3.0, gy + 3.6, p.z + 0.05, _c(0x1d6b3a))
	for s in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = text
		l.font_size = 48
		l.pixel_size = 0.012
		l.position = Vector3(p.x, gy + 2.8, p.z + 0.07 * s)
		l.rotation.y = 0.0 if s > 0 else PI
		l.visibility_range_end = 300.0
		parent.add_child(l)

func _coober(n: Node3D, g: GeoBuilder, gf: Callable) -> void:
	var R := Rng.new(1915)
	# mullock heaps: pale cones of spoil from the opal shafts, everywhere
	for i in 140:
		var a := R.next() * TAU
		var rr := 150.0 + R.next() * 900.0
		var x := cos(a) * rr
		var z := sin(a) * rr
		var gy: float = gf.call(x, z)
		var hh := 3.0 + R.next() * 5.0
		var w := hh * 1.3
		var col := _c(0xd8c8b0) if R.next() < 0.6 else _c(0xc89a70)
		if not _clear(x, z, w + 14.0): continue
		g.pyramid(x, z, w, gy - 0.5, hh, col)
	# a few buildings above ground, the rest dug in: doors in the low hill
	for i in 14:
		var x := -150.0 + R.next() * 300.0
		var z := -100.0 + R.next() * 200.0
		var hw := 6.0 + R.next() * 4.0
		if not _clear(x, z, hw + 18.0): continue
		_veranda(g, x, z, gf.call(x, z), hw, 5.0, _c(0xd8b890), _c(0x9aa0a4))
	for i in 10:
		var x := -300.0 + i * 60.0
		var z := 260.0
		if not _clear(x, z, 16.0): continue
		var gy: float = gf.call(x, z)
		g.box(x - 1.0, gy, z - 0.2, x + 1.0, gy + 2.2, z + 0.2, _c(0x5a4030))
		g.box(x - 4.0, gy - 1.0, z - 6.0, x + 4.0, gy + 3.0, z + 0.0, _c(0xc89a70))
	_roadsign(g, gf, Vector3(60.0, 0, -420.0), "COOBER PEDY", n)

func _yulara(n: Node3D, g: GeoBuilder, gf: Callable) -> void:
	# the resort: low, sand-coloured, white sails over the courtyards
	for i in 12:
		var a := i * TAU / 12.0
		var x := cos(a) * 120.0
		var z := sin(a) * 80.0
		if not _clear(x, z, 26.0): continue
		var gy: float = gf.call(x, z)
		g.box(x - 16, gy - 1, z - 8, x + 16, gy + 5, z + 8, _c(0xc8a07a))
		_reg(x - 16, z - 8, x + 16, z + 8, 7.0)
		g.pyramid(x, z, 9.0, gy + 5.0, 5.0, _c(0xf4f1ea))
	_roadsign(g, gf, Vector3(0.0, 0, 220.0), "ULURU-KATA TJUTA", n)

func _roadhouse(n: Node3D, g: GeoBuilder, gf: Callable, name: String) -> void:
	# the town's spot is where the highways meet, so the roadhouse stands off to the side: of a ring
	# of places round the junction, the one furthest from any road
	var c := Vector2.ZERO
	for t in towns:
		if t[0] == name: c = t[1]
	var foot := [Vector2(0, 0), Vector2(-14, -10), Vector2(14, 10), Vector2(0, 30), Vector2(0, -70), Vector2(42, 14), Vector2(-20, 40)]
	var o := Vector2.ZERO
	var best := -1.0
	for k in 24:
		var cand := Vector2(cos(k * TAU / 24.0), sin(k * TAU / 24.0)) * (70.0 + 20.0 * (k % 2))
		var clear := INF
		for f in foot: clear = minf(clear, road_d(c.x + cand.x + f.x, c.y + cand.y + f.y))
		if clear > best:
			best = clear
			o = cand
	var gy: float = gf.call(o.x, o.y)
	_veranda(g, o.x, o.y, gy, 12.0, 8.0, _c(0xe0d0b0), _c(0xa84a30))
	# the fuel canopy and its pumps, a road train parked out the back
	g.box(o.x - 10.0, gy + 4.6, o.y + 18.0, o.x + 10.0, gy + 5.2, o.y + 30.0, _c(0xf0e8d8))
	_reg(o.x - 10.0, o.y + 18.0, o.x + 10.0, o.y + 30.0, 5.2)
	for sx in [-8.0, 8.0]:
		g.box(o.x + sx - 0.2, gy, o.y + 23.8, o.x + sx + 0.2, gy + 4.6, o.y + 24.2, _c(0x8a8a8a))
		g.box(o.x + sx - 0.5, gy, o.y + 25.5, o.x + sx + 0.5, gy + 1.6, o.y + 26.5, _c(0xd02020))
	for k in 3:
		var z := o.y - 40.0 - k * 15.0
		var gy2: float = gf.call(o.x, z)
		g.box(o.x - 1.3, gy2 + 1.0, z - 6.5, o.x + 1.3, gy2 + 4.0, z + 6.5, _c(0xd8d0c0) if k > 0 else _c(0xb02a20))
		for w in [-4.5, 0.0, 4.5]:
			g.box(o.x - 1.4, gy2, z + w - 0.5, o.x + 1.4, gy2 + 1.0, z + w + 0.5, _c(0x202020))
	_reg(o.x - 1.5, o.y - 77.0, o.x + 1.5, o.y - 33.0, 4.0)
	# a windmill: the outback's water pump
	var wx := o.x + 40.0
	var wz := o.y + 10.0
	var wy: float = gf.call(wx, wz)
	g.box(wx - 0.2, wy, wz - 0.2, wx + 0.2, wy + 10.0, wz + 0.2, _c(0x9a9a9a))
	for k in 8:
		var a := k * TAU / 8.0
		g.box(wx + cos(a) * 1.6 - 0.15, wy + 10.0 + sin(a) * 1.6 - 0.15, wz - 0.4, wx + cos(a) * 1.6 + 0.15, wy + 10.0 + sin(a) * 1.6 + 0.15, wz - 0.3, _c(0xbcbcbc))
	g.box(wx - 2.0, wy, wz + 4.0, wx + 2.0, wy + 2.0, wz + 8.0, _c(0x6a6a6a))
	_roadsign(g, gf, Vector3(o.x - 20.0, 0, o.y + 40.0), name.to_upper() + " ROADHOUSE", n)

# ---------- life: road trains on the highways, mobs of kangaroos ----------
var trucks: Array = []        # {node, road, s, dir, v}
var roos: Array = []          # {node, home, p, to, phase, wait}
var road_len: Array = []      # per road: cumulative length at each point

## Where along a highway: [point, direction] at distance s.
func _along(r: int, s: float) -> Array:
	var pts: PackedVector2Array = roads[r][1]
	var cum: PackedFloat32Array = road_len[r]
	s = clampf(s, 0.0, cum[cum.size() - 1])
	var i := 0
	var hi := cum.size() - 1
	while hi - i > 1:
		var mid := (i + hi) / 2
		if cum[mid] <= s: i = mid
		else: hi = mid
	var a := pts[i]
	var b := pts[i + 1]
	var t := (s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001)
	return [a.lerp(b, t), (b - a).normalized()]

## Stand a node at (x, z) of this frame, facing along dir (a direction in x, z).
func _stand(n: Node3D, p: Vector2, dir: Vector2, lift: float) -> void:
	var up := _up(p.x, p.y)
	var f := Vector3(dir.x, 0, dir.y)
	f = (f - up * f.dot(up)).normalized()
	n.transform = Transform3D(Basis(up.cross(f), up, f).orthonormalized(), _lay(p.x, p.y, height(p.x, p.y) + lift))

func _build_life() -> void:
	for r in roads:
		var pts: PackedVector2Array = r[1]
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size()): cum.append(cum[i - 1] + pts[i - 1].distance_to(pts[i]))
		road_len.append(cum)
	# road trains: a prime mover and three trailers, 50 m of truck
	var g := GeoBuilder.new()
	var red := _c(0xb3261e)
	var chrome := _c(0xc8ccd0)
	var tyre := _c(0x1c1c1c)
	var box := _c(0xe6e1d6)
	g.box(-1.25, 1.0, 0.0, 1.25, 3.4, 2.6, red)          # cab
	g.box(-1.25, 1.0, 2.6, 1.25, 2.2, 4.6, red)          # bonnet
	g.box(-1.3, 0.5, 4.6, 1.3, 1.4, 5.0, chrome)         # roo bar
	g.box(-0.9, 3.4, 0.2, -0.7, 4.6, 0.4, chrome)        # stacks
	g.box(0.7, 3.4, 0.2, 0.9, 4.6, 0.4, chrome)
	for k in 3:
		var z0 := -2.0 - k * 15.5
		g.box(-1.25, 1.3, z0 - 14.5, 1.25, 4.1, z0, box)
		g.box(-1.0, 0.9, z0 - 14.5, 1.0, 1.3, z0, _c(0x3a3a3a))
		for wz in [z0 - 1.5, z0 - 2.8, z0 - 12.0, z0 - 13.3]:
			g.box(-1.3, 0.0, wz - 0.5, 1.3, 1.0, wz + 0.5, tyre)
	for wz in [3.6, 0.5, -0.8]:
		g.box(-1.3, 0.0, wz - 0.5, 1.3, 1.0, wz + 0.5, tyre)
	var tm := g.to_mesh()
	var tmat := StandardMaterial3D.new()
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 0.6
	var R := Rng.new(1788)
	for ri in roads.size():
		var cum: PackedFloat32Array = road_len[ri]
		var n := clampi(int(cum[cum.size() - 1] / 9000.0), 1, 3)
		for k in n:
			var mi := MeshInstance3D.new()
			mi.mesh = tm
			mi.material_override = tmat
			mi.visibility_range_end = 5000.0
			add_child(mi)
			trucks.append({"node": mi, "road": ri, "s": R.next() * cum[cum.size() - 1], "dir": 1.0 if k % 2 == 0 else -1.0, "v": 24.0 + R.next() * 4.0})
	# kangaroos
	var kg := GeoBuilder.new()
	var fur := _c(0x9a6a48)
	var pale := _c(0xc8a888)
	kg.box(-0.22, 0.55, -0.35, 0.22, 1.05, 0.25, fur)      # body
	kg.box(-0.18, 0.95, 0.05, 0.18, 1.35, 0.35, fur)       # chest
	kg.box(-0.1, 1.3, 0.2, 0.1, 1.55, 0.5, fur)            # head
	kg.box(-0.1, 1.55, 0.22, -0.04, 1.75, 0.3, fur)        # ears
	kg.box(0.04, 1.55, 0.22, 0.1, 1.75, 0.3, fur)
	kg.box(-0.08, 0.35, -1.2, 0.08, 0.55, -0.3, fur)       # tail
	kg.box(-0.25, 0.0, -0.2, -0.12, 0.6, 0.3, pale)        # legs, feet forward
	kg.box(0.12, 0.0, -0.2, 0.25, 0.6, 0.3, pale)
	kg.box(-0.12, 0.85, 0.3, 0.12, 1.0, 0.45, pale)        # arms
	var km := kg.to_mesh()
	for m in [[133.6, 24.2], [132.4, 25.7], [135.2, 22.4], [134.4, 23.4], [146.3, 27.2], [117.6, 30.6], [140.4, 31.6], [131.2, 25.9]]:
		var c := ll(m[0], m[1])
		for k in 6:
			var mi := MeshInstance3D.new()
			mi.mesh = km
			mi.material_override = tmat
			mi.visibility_range_end = 900.0
			add_child(mi)
			var p := c + Vector2(R.next() - 0.5, R.next() - 0.5) * 40.0
			roos.append({"node": mi, "home": c, "p": p, "to": p, "phase": R.next() * TAU, "wait": R.next() * 4.0, "flee": 0.0})

func _animate(dt: float, me: Vector2) -> void:
	for t in trucks:
		var cum: PackedFloat32Array = road_len[t.road]
		var L := cum[cum.size() - 1]
		t.s += t.v * dt * t.dir
		if t.s > L: t.s = L; t.dir = -1.0
		elif t.s < 0.0: t.s = 0.0; t.dir = 1.0
		var at := _along(t.road, t.s)
		var p: Vector2 = at[0]
		var near := p.distance_to(me) < 6000.0
		(t.node as Node3D).visible = near
		if not near: continue
		var d: Vector2 = (at[1] as Vector2) * t.dir
		# they keep left, as they do there
		_stand(t.node, p + Vector2(d.y, -d.x) * 1.9, d, 0.25)
	for r in roos:
		var n: Node3D = r.node
		var near: bool = (r.p as Vector2).distance_to(me) < 1500.0
		n.visible = near
		if not near: continue
		var p: Vector2 = r.p
		# something big coming: off they go, away from it
		if p.distance_to(me) < 45.0 and r.flee <= 0.0:
			r.flee = 4.0
			r.to = p + (p - me).normalized() * 80.0
		r.flee -= dt
		var to: Vector2 = r.to
		if p.distance_to(to) < 1.0:
			r.wait -= dt
			if r.wait <= 0.0:
				r.wait = 2.0 + randf() * 6.0
				var h: Vector2 = r.home
				r.to = h + Vector2(randf() - 0.5, randf() - 0.5) * 120.0
			_stand(n, p, Vector2(sin(r.phase), cos(r.phase)), 0.0)
			continue
		var sp := 11.0 if r.flee > 0.0 else 4.5
		var dir := (to - p).normalized()
		r.p = p + dir * minf(sp * dt, p.distance_to(to))
		r.phase += dt * sp * 1.1
		_stand(n, r.p, dir, absf(sin(r.phase)) * (0.9 if r.flee > 0.0 else 0.5))

# ---------- for the menus ----------
## Where fast travel puts you: beside the town, out of its buildings.
const ARRIVE := {"Uluru": [131.04, 25.34, 0.0, 700.0], "Sydney": [151.19, 33.90, -800.0, 250.0]}
func arrive(name: String) -> Vector2:
	if name == "Alice Springs":
		var ts: Array = truck_spots()[0]
		return (ts[0] as Vector2) + Vector2(-(ts[1] as Vector2).y, (ts[1] as Vector2).x) * 16.0
	var a: Array = ARRIVE[name]
	return ll(a[0], a[1]) + Vector2(a[2], a[3])

## Where the road trains wait to be driven: on the Stuart Highway south of Alice Springs, facing
## into town, and north of Port Augusta, facing up the track. [position, direction] in this frame.
func truck_spots() -> Array:
	var out := []
	var alice := ll(133.88, 23.70)
	var d1 := (ll(133.2, 25.2) - alice).normalized()
	out.append([alice + d1 * 1500.0 + Vector2(-d1.y, d1.x) * 2.0, -d1])
	var pa := ll(137.77, 32.49)
	var d2 := (ll(136.2, 30.6) - pa).normalized()
	out.append([pa + d2 * 420.0 + Vector2(-d2.y, d2.x) * 2.0, d2])
	return out

## The coast for the planet map (which is drawn out from home: a point rho over the surface at
## bearing phi sits at (cos phi, sin phi) * rho). That far round the world the map would smear
## the continent sideways, so it's drawn at its true shape, set down where its middle is.
func outline_map() -> Array:
	var m := func(t: Vector3) -> Vector2:
		var sf := Planet.surface(t)
		return Vector2(cos(sf[3]), sin(sf[3])) * sf[2]
	var c0: Vector2 = m.call(pose.origin)
	var ex: Vector2 = ((m.call(pose * Vector3(500, 0, 0)) as Vector2) - c0).normalized()
	var ez: Vector2 = ((m.call(pose * Vector3(0, 0, 500)) as Vector2) - c0).normalized()
	var out := []
	for poly in [coast_v, tas_v]:
		var pp := PackedVector2Array()
		for q in poly: pp.append(c0 + ex * q.x + ez * q.y)
		out.append(pp)
	return out

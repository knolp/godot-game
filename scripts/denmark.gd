class_name DenmarkLand
extends SouthLand
## Denmark, south-west of Skåne across the Öresund: Jylland with its dunes and heaths and the
## Limfjord, Fyn and the South Funen islands, Sjælland with Copenhagen, Lolland-Falster, Møn's
## white cliffs, and Bornholm far out to the east.
##
## The land is made offline (tools/denmark_gen.py and tools/denmark_plan.py) and read from
## data/denmark.bin (heights, ground colours, kinds of ground, the distance to the sea) and
## data/denmark.json (the roads and bridges, Copenhagen's streets and buildings, the towns, farms,
## churches, mills, turbines, lighthouses and the rest). This class lays it out with Norway's
## terrain and road code and Skåne's builders (it only changes what the land is and what stands on
## it); dk_build.gd puts up the buildings and the landmarks, dk_life.gd keeps the harbour moving.

const DATA := "res://data/denmark.json"
const BIN := "res://data/denmark.bin"
const PLAN_BIN := "res://data/denmark_plan.bin"
const CB := Rect2(-2720.0, 2260.0, 860.0, 720.0)     # Copenhagen's box (x0, z0, w, h)

# kinds of ground (the generator's)
const K_SEA := 0
const K_FIELD := 1
const K_PASTURE := 2
const K_BEECH := 3
const K_HEATH := 4
const K_DUNE := 5
const K_BEACH := 6
const K_TOWN := 7
const K_CHALK := 8
const K_GRANITE := 10
const K_MARSH := 11
const K_PINE := 12
const K_CITY := 13

var D: Dictionary
var DH := PackedFloat32Array()     # the land as generated (before the roads)
var DC := PackedByteArray()        # ground colour, rgb per grid point
var DK := PackedByteArray()        # kind of ground per grid point
var DR := PackedByteArray()        # which part of Denmark (1 Jylland ... 8 the small islands)
var SDB := PackedByteArray()       # signed distance to the sea, int16 quarter metres (+ land)
var PL := PackedByteArray()        # the plan at 4 m: 1 building, 2 road, 3 park, 4 square, 5 court, 6 beach
var PW := 0
var PH := 0
var CPH_Y := 2.5
var ok := false

var bridge_cells := {}            # Vector2i(20 m cell) -> [[a, b, ya, yb, half width]]
var bridge_runs := []             # [road index, k0, k1]
var facade_mats: Array = []       # lit at night (time_of_day.gd)
var builder                       # DkBuild
var city_mats: Array = []         # Midtown's glass facade and shopfront materials (their textures are shared)
var life                          # DkLife (boats), made by main
var walk_routes: Array = []       # extra routes for People: PackedVector2Array
var flags_made := 0

func _grid() -> void:
	X0 = -7700.0
	X1 = 1400.0
	Z0 = 0.0
	Z1 = 6300.0
	NXC = 910
	NZC = 630
	MNX = 4550
	MNZ = 3150

func _features() -> void:
	moose = false
	power_lines = false
	n_field.seed = 707; n_field.frequency = 0.01
	if not FileAccess.file_exists(DATA): return
	D = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	CPH_Y = float(D.get("cph_y", 2.5))
	var n := (NXC + 1) * (NZC + 1)
	var raw := FileAccess.get_file_as_bytes(BIN).decompress(int(D.raw), FileAccess.COMPRESSION_GZIP)
	if raw.size() < n * 11:
		push_error("denmark.bin is short: %d" % raw.size())
		return
	DH = raw.slice(0, n * 4).to_float32_array()
	DC = raw.slice(n * 4, n * 7)
	DK = raw.slice(n * 7, n * 8)
	DR = raw.slice(n * 8, n * 9)
	SDB = raw.slice(n * 9, n * 11)
	PW = int(D.plan_w); PH = int(D.plan_h)
	PL = FileAccess.get_file_as_bytes(PLAN_BIN).decompress(PW * PH, FileAccess.COMPRESSION_GZIP)
	# a few lakes: the Silkeborg lakes, North Sjælland's, and Egeskov's moat-lake
	_lake("Julsø", Vector2(-6150, 2450), 95, 45, false)
	_lake("Esrum Sø", Vector2(-2520, 1900), 80, 55, false)
	_lake("Arresø", Vector2(-2780, 1960), 120, 70, false)
	_lake("Furesø", Vector2(-2640, 2170), 85, 50, false)
	_lake("Egeskov Sø", Vector2(-4990, 3300), 48, 38, false)
	for l in lakes:
		if l.name == "Egeskov Sø": l.k3 = 0.02; l.k5 = 0.02
	ok = true

# ---------- queries ----------
func contains(x: float, z: float) -> bool:
	if x <= X0 or x >= X1 or z <= Z0 or z >= Z1: return false
	if x > -3404.0 and z < 1400.0: return false      # Norway and Dalsland
	if x > -1660.0 and z < 3300.0: return false      # Skåne
	return true

func in_cph(x: float, z: float) -> bool:
	return CB.has_point(Vector2(x, z))

func _gi(x: float, z: float) -> int:
	var i := clampi(roundi((x - X0) / CS), 0, NXC)
	var j := clampi(roundi((z - Z0) / CS), 0, NZC)
	return j * (NXC + 1) + i

func kind_at(x: float, z: float) -> int:
	return DK[_gi(x, z)] if ok else 0

func region_at(x: float, z: float) -> int:
	return DR[_gi(x, z)] if ok else 0

## Signed distance to the sea in metres (+ on land), bilinear.
func sd(x: float, z: float) -> float:
	if not ok: return -100.0
	var fx := clampf((x - X0) / CS, 0, NXC - 0.001)
	var fz := clampf((z - Z0) / CS, 0, NZC - 0.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var w := fz - j
	var n := j * (NXC + 1) + i
	var a := SDB.decode_s16(n * 2) * (1.0 - u) + SDB.decode_s16(n * 2 + 2) * u
	var b := SDB.decode_s16((n + NXC + 1) * 2) * (1.0 - u) + SDB.decode_s16((n + NXC + 2) * 2) * u
	return (a * (1.0 - w) + b * w) * 0.25

func plan_at(x: float, z: float) -> int:
	var i := int((x - X0) / 4.0)
	var j := int((z - Z0) / 4.0)
	if i < 0 or j < 0 or i >= PW or j >= PH: return 0
	return PL[j * PW + i]

func winter_at(_x: float, _z: float) -> float: return 0.0

## Ground: the terrain and roads as Norway's; in Copenhagen the quays are level to their edge.
func ground(x: float, z: float) -> float:
	var h := super(x, z)
	if in_cph(x, z) and sd(x, z) > -0.3: h = maxf(h, CPH_Y)
	return h

func grip(x: float, z: float) -> float:
	var m := mask_at(x, z)
	if m & M_ROAD: return 0.9
	var k := kind_at(x, z)
	if k == K_BEACH or k == K_DUNE: return 0.5
	return 0.62

## The deck of a bridge at (x, z) (any of Denmark's, even where it reaches over Skåne), or -99.
func bridge_y(x: float, z: float, m := 0.0) -> float:
	var key := Vector2i(floori(x / 20.0), floori(z / 20.0))
	if not bridge_cells.has(key): return -99.0
	var p := Vector2(x, z)
	var best := -99.0
	for s in bridge_cells[key]:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		if p.distance_to(a + ab * t) < float(s[4]) - m: best = maxf(best, lerpf(s[2], s[3], t) + 0.12)
	return best

func place_name(x: float, z: float) -> Array:
	var best := []
	var bd := INF
	for p in places:
		var d := Vector2(x - p[1], z - p[2]).length()
		if d < p[3] and d < bd:
			bd = d
			best = [p[0], p[4]]
	if not best.is_empty(): return best
	if in_cph(x, z): return ["København", "Danmark"]
	var r := region_at(x, z)
	if r > 0 and r < D.regions.size(): return [D.regions[r], "Danmark"]
	return ["Danmark", "Danmark"]

# ---------- the land ----------
func _base() -> void:
	if not ok:
		H.fill(-10.0)
		return
	H = DH.duplicate()
	# lakes: level from the land round them, then a bowl (as Norway's)
	for l in lakes:
		var lo := INF
		for k in 16:
			var a := TAU * k / 16
			var q: Vector2 = l.c + Vector2(cos(a) * l.rx * 1.15, sin(a) * l.rz * 1.15)
			lo = minf(lo, terrain(q.x, q.y))
		l.level = maxf(lo - 1.2, 0.4)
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
					H[n] = lerpf(bed, H[n], smoothstep(0.92, 1.45, q)) if q > 0.92 else minf(H[n], bed)

func _lake_area() -> String: return "Danmark"

## Roads are laid on the land; over water they rise onto a bridge (higher the further out).
func _road_ground(x: float, z: float) -> float:
	if in_cph(x, z): return CPH_Y
	var s := sd(x, z)
	if s < 1.0: return maxf(terrain(x, z), 2.8 + clampf(-s, 0.0, 70.0) * 0.12)
	return terrain(x, z)

## The roads never fill the sea (bridges go over it) nor touch Copenhagen's level ground; the
## causeway to Rømø is the one road that is built up out of the water.
func _keep_ground(x: float, z: float) -> bool:
	if x > -7275.0 and x < -7135.0 and absf(z - 4718.0) < 40.0: return false
	return in_cph(x, z) or sd(x, z) < 2.0

func _carve_roads() -> void:
	# (Norway's, with a spatial lookup where it compared every road with every other)
	for r in roads:
		# (straight streets need fewer points than the winding country roads)
		var sp := _spline3(r.ctrl, 6.0 if r.kind in ["street", "walk", "cycle", "track"] else 4.0)
		var pts: PackedVector2Array = sp[0]
		var seg: PackedFloat32Array = sp[1]
		var ctrl: Array = r.ctrl
		var h := PackedFloat32Array()
		var pinned := PackedByteArray()
		var all_pinned := true
		for k in pts.size():
			var s := seg[k]
			var ci := mini(int(s), ctrl.size() - 2)
			var ya: float = ctrl[ci].y
			var yb: float = ctrl[ci + 1].y
			if not is_nan(ya) and not is_nan(yb):
				h.append(lerpf(ya, yb, s - ci)); pinned.append(1)
			else:
				all_pinned = false
				var nat := _road_ground(pts[k].x, pts[k].y)
				if not is_nan(ya) and s - ci < 0.5: nat = lerpf(ya, nat, smoothstep(0.0, 0.5, s - ci))
				if not is_nan(yb) and s - ci > 0.5: nat = lerpf(nat, yb, smoothstep(0.5, 1.0, s - ci))
				h.append(maxf(nat, 1.4)); pinned.append(0)
		if not is_nan(ctrl[0].y): pinned[0] = 1
		if not is_nan(ctrl[ctrl.size() - 1].y): pinned[pts.size() - 1] = 1
		if not all_pinned:
			for pass_i in 4:
				var hs := h.duplicate()
				for a in pts.size():
					if pinned[a] == 1 or a == 0 or a == pts.size() - 1: continue
					var sm := 0.0
					var cnt := 0
					for b in range(maxi(0, a - 7), mini(pts.size(), a + 8)):
						sm += hs[b]; cnt += 1
					h[a] = sm / cnt
			var g: float = 0.09 if r.kind == "main" else 0.1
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
		r["pinned"] = all_pinned
		r["dense"] = r.kind == "street" and in_cph(pts[0].x, pts[0].y)
	# side roads ease into the road they leave from (looked up by 10 m cell)
	var pc := {}
	for ri in roads.size():
		var rp: PackedVector2Array = roads[ri].pts
		for k in rp.size():
			var key := Vector2i(floori(rp[k].x / 10.0), floori(rp[k].y / 10.0))
			if not pc.has(key): pc[key] = []
			pc[key].append([ri, k])
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		if r.pinned: continue
		var rp: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var bh := NAN
		var bd := 100.0
		var c0 := Vector2i(floori(rp[0].x / 10.0), floori(rp[0].y / 10.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for e in pc.get(c0 + Vector2i(dx, dz), []):
					if e[0] == ri: continue
					var d: float = roads[e[0]].pts[e[1]].distance_squared_to(rp[0])
					if d < bd:
						bd = d; bh = roads[e[0]].h[e[1]]
		if not is_nan(bh) and ri > 0:
			for k in mini(16, rp.size()):
				rh[k] = lerpf(bh, rh[k], smoothstep(0, 16, k))
		r.h = rh
	# carve the grid: points near a road take its height (not in the sea, nor in Copenhagen)
	var bestd := PackedFloat32Array()
	bestd.resize(H.size())
	bestd.fill(1e9)
	var besth := PackedFloat32Array()
	besth.resize(H.size())
	for r in roads:
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		if in_cph(pts[0].x, pts[0].y) and in_cph(pts[pts.size() - 1].x, pts[pts.size() - 1].y): continue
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
		if bestd[n] < 24.0 and not _keep_ground(X0 + (n % (NXC + 1)) * CS, Z0 + (n / (NXC + 1)) * CS):
			H[n] = lerpf(besth[n] - 0.3, H[n], smoothstep(9.5, 24.0, bestd[n]))
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		var pts: PackedVector2Array = r.pts
		var w: float = r.w
		var clear: float = w + (7.0 if r.kind == "main" else 4.0)
		for k in pts.size():
			var p := pts[k]
			_stamp(p.x, p.y, w + 0.6, M_ROAD)
			if k < pts.size() - 1:
				var pm := (p + pts[k + 1]) * 0.5
				_stamp(pm.x, pm.y, w + 0.6, M_ROAD)
			if k % 2 == 0 or k == pts.size() - 1:
				_stamp(p.x, p.y, clear, M_CLEAR)
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var key: int = (int(floor(p.x / 20.0)) + dx) * 100000 + int(floor(p.y / 20.0)) + dz
					if not road_cells.has(key): road_cells[key] = []
					road_cells[key].append([ri, k])
	_find_bridges()

## Where a road runs over water (or high over the land, as the Öresund bridge does over Skåne's
## shore), it is a bridge: its deck segments go into a lookup for the ground under a car.
func _find_bridges() -> void:
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var k := 0
		while k < pts.size():
			if not _over_water(pts[k], rh[k]):
				k += 1
				continue
			var k0 := maxi(0, k - 1)
			var k1 := k
			while k1 < pts.size() - 1 and _over_water(pts[k1 + 1], rh[k1 + 1]): k1 += 1
			k1 = mini(pts.size() - 1, k1 + 1)
			bridge_runs.append([ri, k0, k1])
			for q in range(k0, k1):
				var a := pts[q]
				var b := pts[q + 1]
				var hw: float = r.w + 0.4
				var s := [a, b, rh[q], rh[q + 1], hw]
				# every cell the deck reaches into (a car's corner can be in the next cell over)
				for cx in range(floori((minf(a.x, b.x) - hw) / 20.0), floori((maxf(a.x, b.x) + hw) / 20.0) + 1):
					for cz in range(floori((minf(a.y, b.y) - hw) / 20.0), floori((maxf(a.y, b.y) + hw) / 20.0) + 1):
						var c := Vector2i(cx, cz)
						if not bridge_cells.has(c): bridge_cells[c] = []
						bridge_cells[c].append(s)
			k = k1 + 1
	print("  denmark: %d bridges" % bridge_runs.size())

func _over_water(p: Vector2, y: float) -> bool:
	if not contains(p.x, p.y): return true
	return sd(p.x, p.y) < 0.5 and y > terrain(p.x, p.y) + 1.0

## Street furniture and parked cars along the towns' streets (lamps on posts); in Copenhagen,
## whose lamps hang on wires over the street, every other street gets benches, bins and racks.
func _furnish(B: GeoBuilder, G: GeoBuilder = null) -> void:
	var blocked := func(q: Vector2) -> bool:
		if not contains(q.x, q.y) or mask_at(q.x, q.y) & M_ROAD: return true
		if not lake_at(q.x, q.y).is_empty(): return true
		var gy := terrain(q.x, q.y)
		if gy < 1.0 or absf(terrain(q.x + 1.0, q.y) - gy) > 0.6: return true
		return col.hits(q.x, q.y, gy + 0.6, 0.5)
	var streets := func(r): return r.kind == "street"
	var spots := Props.kerb_parking(roads, streets, blocked)
	parked.append_array(spots)
	var blocked2 := func(q: Vector2) -> bool:
		for c in spots:
			if Vector2(c[0], c[1]).distance_to(q) < 3.2: return true
		return blocked.call(q)
	var town := func(r): return r.kind == "street" and not in_cph(r.pts[0].x, r.pts[0].y)
	var cph := func(r): return r.kind == "street" and in_cph(r.pts[0].x, r.pts[0].y) and absi(hash(r.name)) % 2 == 0
	var n := Props.street_furniture(B, col, roads, town, Callable(self, "terrain"), blocked2, false, G)
	n += Props.street_furniture(B, col, roads, cph, Callable(self, "terrain"), blocked2, false, null)
	print("  %s: %d bits of street furniture, %d lamps so far, %d cars parked" % [root.name, n, Props.lamps_made, spots.size()])

# ---------- the roads ----------
func _layout_roads() -> void:
	if not ok: return
	var sweden_y := 2.6
	if City.south:
		var v9: Dictionary = City.south._road_named("Väg 9")
		if not v9.is_empty(): sweden_y = v9.h[v9.h.size() - 1]
	for r in D.roads:
		var ctrl := []
		for q in r.p:
			var y: float = NAN if q[2] == null else float(q[2])
			ctrl.append(Vector3(q[0], y, q[1]))
		if r.n == "Øresundsbron": ctrl[0].y = sweden_y
		_road(r.n, ctrl, float(r.w), r.k)

func centre_paint() -> Color: return City.col(0xdcdcd8)

# ---------- places ----------
func _settlement_pads() -> void:
	if not ok: return
	# keep the trees off everything that will be built: the buildings, the features, the parks
	for b in D.buildings:
		var L: float = b[5]
		var Dp: float = b[6]
		var r := maxf(L, Dp) * 0.62 + 2.0
		_stamp(b[1], b[2], r, M_CLEAR)
	for f in D.features:
		var r: float = {"farm": 34.0, "church": 18.0, "windmill": 8.0, "turbine": 6.0, "lighthouse": 8.0, "summerhouse": 9.0,
			"harbour": 30.0, "boathouse": 7.0, "kronborg": 70.0, "egeskov": 0.0, "hammershus": 45.0, "klodshuset": 30.0,
			"domkirke": 26.0, "buriedchurch": 12.0, "roundchurch": 14.0, "hojerup": 12.0, "vikingships": 30.0,
			"bunker": 0.0, "dolmen": 5.0, "lifeguard": 3.0}.get(f.k, 0.0)
		if r > 0.0: _stamp(f.x, f.z, r, M_CLEAR)
	for pk in D.parks:
		if pk[0] == "court" or pk[0] == "park": continue
		var pts: Array = pk[2]
		var c := Vector2.ZERO
		for q in pts: c += Vector2(q[0], q[1])
		c /= pts.size()
		var rad := 0.0
		for q in pts: rad = maxf(rad, c.distance_to(Vector2(q[0], q[1])))
		if rad < 60.0: _stamp(c.x, c.y, rad, M_CLEAR)
	# level ground for the farms, churches and castles
	for f in D.features:
		if f.k in ["farm", "church", "domkirke", "kronborg", "klodshuset", "windmill", "roundchurch", "hojerup", "summerhouse"]:
			var c := Vector2(f.x, f.z)
			var r: float = {"farm": 26.0, "kronborg": 50.0, "klodshuset": 26.0, "domkirke": 20.0, "summerhouse": 7.0}.get(f.k, 12.0)
			var y := terrain(c.x, c.y)
			_level(c, r, y)

func _places() -> void:
	if not ok: return
	A.height_fn = Callable(self, "terrain")
	builder = DkBuild.new(self)
	builder.build_all()
	for l in D.labels:
		places.append([l[0], l[1], l[2], l[3], l[4]])
	for t in D.towns:
		if not t[0] in ["København"]: pass
	A.height_fn = Callable()

func _welcome() -> void:
	if not ok: return
	_sign(Vector2(-1925, 2676), "VELKOMMEN TIL DANMARK", Color("c8102e"), -PI / 2)
	_sign(Vector2(-1925, 2650), "KØBENHAVN  CENTRUM", Color("1d4f9c"), -PI / 2)

func _details() -> void:
	if not ok: return
	var F := GeoBuilder.new()
	var G := GeoBuilder.new()
	_furnish(F, G)
	Props.commit(F, root, G)
	_direction_signs()
	# flowers on the verges of the country roads and the cycle paths (poppies and all), not every
	# stretch: the open fields would have them all the way along
	var segs := []
	for r in roads:
		if r.kind != "main" and r.kind != "cycle": continue
		var pts: PackedVector2Array = r.pts
		for k in range(1, pts.size()):
			if (k / 40) % 2 == 1 and r.kind == "main": continue
			if in_cph(pts[k].x, pts[k].y) or bridge_y(pts[k].x, pts[k].y) > -90: continue
			segs.append([pts[k - 1], pts[k], r.w])
	var okf := func(q: Vector2) -> bool: return Meadow._ground_ok(self, q, null)
	Meadow.poppies = true
	print("  %s: %d clumps of wild flowers on the verges" % [root.name, Meadow.along(segs, okf, Callable(self, "terrain"), root)])
	Meadow.poppies = false
	builder.details()
	life = DkLife.new()
	life.setup(self)
	for w in D.walks:
		var line := PackedVector2Array()
		for q in w: line.append(Vector2(q[0], q[1]))
		walk_routes.append(line)

## The sea's tiles have nothing to draw: skip them before working out every vertex.
func _tile_mesh(ti: int, tj: int, i1: int, j1: int, step: int) -> ArrayMesh:
	var any := false
	var j := tj
	while j <= j1 and not any:
		var i := ti
		while i <= i1:
			var n := j * (NXC + 1) + i
			if DH[n] > -8.0 or H[n] > -8.0:
				if contains(X0 + i * CS, Z0 + j * CS):
					any = true
					break
			i += 2
		j += 2
	if not any: return null
	return super(ti, tj, i1, j1, step)

# ---------- colours ----------
func _terrain_color(x: float, z: float, h: float, sl: float) -> Color:
	if not ok: return City.col(0x3a6a8a)
	var n := _gi(x, z)
	var c := Color8(DC[n * 3], DC[n * 3 + 1], DC[n * 3 + 2]).srgb_to_linear()
	var k := DK[n]
	var m := mask_at(x, z)
	if m & M_CLEAR and not (m & M_ROAD) and (k == K_FIELD or k == K_PASTURE) and sl < 0.4: c = c.lerp(City.col(0x6a9a3e), 0.35)
	# chalk and granite show on steep faces everywhere they are
	if k == K_CHALK or (sl > 0.9 and region_at(x, z) == 5): c = c.lerp(City.col(0xeeeee6), smoothstep(0.4, 1.2, sl))
	elif sl > 0.9 and k == K_GRANITE: c = c.lerp(City.col(0x8a8078), 0.6)
	return c

func forest_cover(x: float, z: float, h: float, sl: float) -> float:
	if not ok or h < 1.2: return 0.0
	if mask_at(x, z) & (M_CLEAR | M_ROAD): return 0.0
	if not lake_at(x, z).is_empty(): return 0.0
	match kind_at(x, z):
		K_BEECH: return 0.85
		K_PINE: return 0.95
		K_HEATH: return 0.12
	return 0.0

func map_color(x: float, z: float) -> Variant:
	if not contains(x, z): return null
	var by := bridge_y(x, z)
	if by > -90: return Color("8a8e92")
	if not lake_at(x, z).is_empty(): return Color("2f6688")
	var h := terrain(x, z)
	if h < -0.4: return null
	var pl := plan_at(x, z)
	match pl:
		1: return Color("b07a5a") if in_cph(x, z) else Color("b8806a")
		2: return Color("5a5d62")
	if mask_at(x, z) & M_ROAD: return Color("4a4d52")
	match pl:
		3, 5: return Color("7aae58")
		4: return Color("cfc8b8")
		6: return Color("e8dcb0")
	var n := _gi(x, z)
	var c := Color8(DC[n * 3], DC[n * 3 + 1], DC[n * 3 + 2])
	return c.lightened(0.08)

# ---------- trees ----------
func _forests() -> void:
	if not ok: return
	var step := 9.5
	var summer := {}
	var count := 0
	var key_of := func(x: float, z: float) -> int: return int(floor((x - X0) / FTILE)) * 100 + int(floor((z - Z0) / FTILE))
	var z := Z0 + 12.0
	while z < Z1 - 10.0:
		var x := X0 + 12.0
		while x < X1 - 10.0:
			var px := x + (R.next() - 0.5) * step * 0.9
			var pz := z + (R.next() - 0.5) * step * 0.9
			x += step
			var k := kind_at(px, pz)
			if k == K_SEA or k == K_FIELD or k == K_CITY or k == K_TOWN or k == K_BEACH: continue
			if not contains(px, pz): continue
			var h := terrain(px, pz)
			if h < 1.2: continue
			if mask_at(px, pz) & (M_CLEAR | M_ROAD): continue
			if not lake_at(px, pz).is_empty(): continue
			var key: int = key_of.call(px, pz)
			var roll := R.next()
			var kind := ""
			var s := 0.75 + R.next() * 0.55
			match k:
				K_BEECH:
					# beech woods (oak-shaped crowns), birch at the edges, a spruce stand now and then
					if roll < 0.78:
						var kr := R.next()
						kind = "oak" if kr < 0.72 else ("birch" if kr < 0.9 else "spruce")
				K_PINE:
					if roll < 0.82: kind = "spruce" if R.next() < 0.55 else "pine"
				K_HEATH:
					if roll < 0.16: kind = "juniper" if R.next() < 0.5 else ("shrub" if R.next() < 0.7 else "pine")
					elif roll < 0.3:
						if not summer.has(key): summer[key] = []
						for fi in 3:
							var fq := Vector2(px + R.next() * 3 - 1.5, pz + R.next() * 3 - 1.5)
							summer[key].append(["flower", Vector3(fq.x, terrain(fq.x, fq.y), fq.y), 0.7 + R.next() * 0.4])
				K_DUNE:
					# marram grass on the dunes, a wind-bent pine on the landward side
					if roll < 0.22: kind = "reed"; s = 0.5 + R.next() * 0.4
					elif roll < 0.25 and sd(px, pz) > 120.0: kind = "pine"
				K_PASTURE, K_MARSH:
					if roll < 0.012: kind = "oak" if R.next() < 0.6 else "willow"
					elif roll < 0.03: kind = "shrub"
				K_CHALK, K_GRANITE:
					if roll < 0.08: kind = "shrub"
			if kind == "": continue
			if not summer.has(key): summer[key] = []
			if absi(hash(Vector2i(int(px * 3.0), int(pz * 3.0)))) % 100 < 22 and kind in ["oak", "spruce", "pine"]: continue
			summer[key].append([kind, Vector3(px, h, pz), s])
			if kind in ["oak", "birch", "spruce", "pine", "willow"]: col.add_circle(px, pz, 0.3 * s, h - 1, h + 9 * s)
			count += 1
		z += step
	# the plan's trees: Copenhagen's boulevards, parks and courtyards, the towns, the hedgerows
	for t in D.trees:
		var tx: float = t[0]
		var tz: float = t[1]
		if mask_at(tx, tz) & M_ROAD or terrain(tx, tz) < 0.8: continue
		var key: int = key_of.call(tx, tz)
		if not summer.has(key): summer[key] = []
		var h2 := terrain(tx, tz)
		if in_cph(tx, tz): h2 = maxf(h2, CPH_Y)
		summer[key].append([t[3], Vector3(tx, h2, tz), float(t[2])])
		if t[3] != "shrub" and t[3] != "lilac": col.add_circle(tx, tz, 0.3, h2 - 1, h2 + 9)
		count += 1
	for l in lakes:
		for k in 50:
			var a := R.next() * TAU
			var q: Vector2 = l.c + Vector2(cos(a) * l.rx, sin(a) * l.rz) * _lake_r(l, a) * (0.93 + R.next() * 0.08)
			if mask_at(q.x, q.y) & M_ROAD or l.name == "Egeskov Sø": continue
			var key: int = key_of.call(q.x, q.y)
			if not summer.has(key): summer[key] = []
			summer[key].append(["reed_lake", Vector3(q.x, l.level - 1.2, q.y), 0.8 + R.next() * 0.4])
	for key in summer:
		var node := Node3D.new()
		node.name = "forest_%d" % key
		root.add_child(node)
		A.cur = node
		A.trees = summer[key]
		A._plant()
	A.trees = []
	print("  denmark forest: %d trees" % count)

# ---------- night and motion ----------
func set_night(emis: float) -> void:
	super(emis)
	for m in facade_mats: m.set_shader_parameter("emis_energy", emis * 0.75)
	if builder: builder.set_night(emis)

func animate(dt: float, t: float) -> void:
	for sp in spinners:
		(sp[0] as Node3D).rotate_object_local(sp[1], dt * sp[2])
	if builder: builder.animate(dt, t)
	if life: life.update(dt, t)

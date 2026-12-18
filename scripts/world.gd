class_name World
## The shape of the whole mainland and what grows on it, shared by Finland, Norway and the south so
## the land runs on from one region into the next without a seam:
##  - land(x, z): how far inland a point is from one organic coastline (negative out at sea);
##  - biomes: alpine Norway, the vidda/fell tundra in the far north, Skåne's farmland in the south,
##    and boreal lowland forest everywhere else, each fading into the next over a few hundred
##    metres along noisy edges;
##  - height, winter and ground colour built from those.
## Regions add their own carved features on top (fjords, valleys, lakes, roads, pads).

const G := 40.0              # signed-distance grid spacing
const RMAX := 520.0          # distances are exact up to this far from the coast
const GX0 := City.WORLD_X0
const GZ0 := City.WORLD_Z0
const ARCH := Rect2(400, -335, 2200, 1485)     # the archipelago's own sea and islands

static var _ok := false
static var GNX := 0
static var GNZ := 0
static var SDF := PackedFloat32Array()
static var coast := PackedVector2Array()

static var n_r := FastNoiseLite.new()     # ridged mountains (Norway's)
static var n_d := FastNoiseLite.new()     # hills and detail
static var n_c := FastNoiseLite.new()     # small coastline and snowline wobble
static var n_t := FastNoiseLite.new()     # tundra swells
static var n_f := FastNoiseLite.new()     # patchiness (forest, lichen, streaks)
static var n_k := FastNoiseLite.new()     # big coast bays and headlands
static var n_b := FastNoiseLite.new()     # biome edges
static var n_w := FastNoiseLite.new()     # forest density for the lowland and the snow
static var n_cell := FastNoiseLite.new()  # Skåne fields: one value per field
static var n_edge := FastNoiseLite.new()  # Skåne fields: distance to the field's edge

## Clockwise round the mainland (x east, z south). Splined, then noise breaks it up further.
const OUTLINE := [
	# from the city's north-east corner up Finland's east coast, round a wide bay
	Vector2(396, -330), Vector2(440, -380), Vector2(540, -430), Vector2(660, -500), Vector2(760, -600),
	Vector2(850, -730), Vector2(960, -820), Vector2(1100, -900), Vector2(1210, -1010), Vector2(1190, -1160),
	Vector2(1060, -1260), Vector2(910, -1330), Vector2(830, -1450), Vector2(880, -1580), Vector2(1010, -1640),
	Vector2(1160, -1710), Vector2(1240, -1850), Vector2(1210, -2000), Vector2(1130, -2140), Vector2(1000, -2260),
	Vector2(860, -2330),
	# the north coast, with a long fjord in the north of Finland, west along the top of Sápmi
	Vector2(700, -2360), Vector2(570, -2280), Vector2(470, -2170), Vector2(380, -2110), Vector2(300, -2180),
	Vector2(250, -2320), Vector2(140, -2400), Vector2(-60, -2410), Vector2(-300, -2360), Vector2(-520, -2410),
	Vector2(-760, -2390), Vector2(-980, -2330), Vector2(-1160, -2390), Vector2(-1380, -2420), Vector2(-1640, -2390),
	Vector2(-1900, -2420), Vector2(-2150, -2380), Vector2(-2400, -2420), Vector2(-2650, -2390), Vector2(-2850, -2300),
	Vector2(-2990, -2150),
	# Norway's open west coast, south (the fjords are cut into it separately)
	Vector2(-3060, -1950), Vector2(-3030, -1700), Vector2(-3090, -1450), Vector2(-3040, -1200), Vector2(-3080, -950),
	Vector2(-3020, -700), Vector2(-3070, -450), Vector2(-3030, -200), Vector2(-3080, 60), Vector2(-3030, 330),
	Vector2(-3070, 600), Vector2(-3010, 860), Vector2(-2900, 1050),
	# Norway's south coast to the Kattegat
	Vector2(-2750, 1150), Vector2(-2550, 1180), Vector2(-2400, 1110), Vector2(-2250, 1170), Vector2(-2060, 1230),
	Vector2(-1900, 1180), Vector2(-1760, 1220), Vector2(-1650, 1320),
	# a bay, then down Skåne's west coast
	Vector2(-1560, 1410), Vector2(-1430, 1440), Vector2(-1300, 1500), Vector2(-1230, 1620), Vector2(-1300, 1760),
	Vector2(-1420, 1850), Vector2(-1480, 2000), Vector2(-1440, 2200), Vector2(-1490, 2420), Vector2(-1500, 2640),
	Vector2(-1430, 2850), Vector2(-1340, 2980),
	# east along the south coast
	Vector2(-1200, 3060), Vector2(-950, 3020), Vector2(-700, 3080), Vector2(-430, 3050), Vector2(-150, 3090),
	Vector2(120, 3040), Vector2(330, 3035), Vector2(560, 3070), Vector2(820, 3030), Vector2(1060, 2960),
	Vector2(1300, 2860),
	# up the east coast of Skåne and Småland, past a sound
	Vector2(1420, 2660), Vector2(1340, 2450), Vector2(1420, 2250), Vector2(1360, 2050), Vector2(1270, 1910),
	Vector2(1170, 1790), Vector2(1230, 1650), Vector2(1380, 1560), Vector2(1350, 1420), Vector2(1220, 1330),
	Vector2(1000, 1270), Vector2(780, 1240), Vector2(570, 1215), Vector2(420, 1170),
	# north up the shore beside the archipelago to the city's south-east corner
	Vector2(350, 1030), Vector2(320, 850), Vector2(340, 660), Vector2(315, 480), Vector2(350, 380), Vector2(396, 335),
]

static func init() -> void:
	if _ok: return
	_ok = true
	n_r.seed = 101; n_r.frequency = 0.0021; n_r.fractal_type = FastNoiseLite.FRACTAL_RIDGED; n_r.fractal_octaves = 4
	n_r.fractal_gain = 0.5
	n_d.seed = 202; n_d.frequency = 0.0045; n_d.fractal_octaves = 3
	n_c.seed = 303; n_c.frequency = 0.004; n_c.fractal_octaves = 2
	n_t.seed = 404; n_t.frequency = 0.0028; n_t.fractal_octaves = 3
	n_f.seed = 505; n_f.frequency = 0.012; n_f.fractal_octaves = 2
	n_k.seed = 616; n_k.frequency = 0.0024; n_k.fractal_octaves = 4
	n_b.seed = 727; n_b.frequency = 0.0011; n_b.fractal_octaves = 3
	n_w.seed = 23; n_w.frequency = 0.006; n_w.fractal_octaves = 3
	for n in [n_cell, n_edge]:
		n.seed = 838
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.0085
		n.cellular_jitter = 0.85
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.domain_warp_enabled = true
		n.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
		n.domain_warp_amplitude = 22.0
		n.domain_warp_frequency = 0.006
		n.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
	n_cell.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	n_edge.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_build_sdf()

## Closed Catmull-Rom through OUTLINE, then the signed distance to it on a 40 m grid
## (inside by scanline, distance by stamping each edge's neighbourhood).
static func _build_sdf() -> void:
	var t0 := Time.get_ticks_msec()
	var n := OUTLINE.size()
	coast = PackedVector2Array()
	for k in n:
		var p0: Vector2 = OUTLINE[(k - 1 + n) % n]
		var p1: Vector2 = OUTLINE[k]
		var p2: Vector2 = OUTLINE[(k + 1) % n]
		var p3: Vector2 = OUTLINE[(k + 2) % n]
		var steps := maxi(1, ceili(p1.distance_to(p2) / 45.0))
		for s in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			coast.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	GNX = int((City.WORLD_X1 - GX0) / G) + 1
	GNZ = int((City.WORLD_Z1 - GZ0) / G) + 1
	SDF.resize(GNX * GNZ)
	SDF.fill(RMAX)
	var m := coast.size()
	for k in m:
		var a := coast[k]
		var b := coast[(k + 1) % m]
		var ab := b - a
		var l2 := maxf(ab.length_squared(), 0.001)
		var i0 := maxi(0, int((minf(a.x, b.x) - RMAX - GX0) / G))
		var i1 := mini(GNX - 1, int((maxf(a.x, b.x) + RMAX - GX0) / G) + 1)
		var j0 := maxi(0, int((minf(a.y, b.y) - RMAX - GZ0) / G))
		var j1 := mini(GNZ - 1, int((maxf(a.y, b.y) + RMAX - GZ0) / G) + 1)
		for j in range(j0, j1 + 1):
			var pz := GZ0 + j * G
			var row := j * GNX
			for i in range(i0, i1 + 1):
				var p := Vector2(GX0 + i * G, pz)
				var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				if d < SDF[row + i]: SDF[row + i] = d
	# sign: outside is negative (even-odd crossings along each row)
	for j in GNZ:
		var pz := GZ0 + j * G
		var xs := PackedFloat32Array()
		for k in m:
			var a := coast[k]
			var b := coast[(k + 1) % m]
			if (a.y <= pz) != (b.y <= pz):
				xs.append(a.x + (pz - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var c := 0
		for i in GNX:
			var px := GX0 + i * G
			while c < xs.size() and xs[c] < px: c += 1
			if c % 2 == 0: SDF[j * GNX + i] = -SDF[j * GNX + i]
	print("  world outline: %d points, sdf %d ms" % [m, Time.get_ticks_msec() - t0])

static func _sdf(x: float, z: float) -> float:
	var fx := clampf((x - GX0) / G, 0, GNX - 1.001)
	var fz := clampf((z - GZ0) / G, 0, GNZ - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var w := fz - j
	var n := j * GNX + i
	return (SDF[n] * (1 - u) + SDF[n + 1] * u) * (1 - w) + (SDF[n + GNX] * (1 - u) + SDF[n + GNX + 1] * u) * w

## Distance to the city's rectangle (0 inside it).
static func city_d(x: float, z: float) -> float:
	var dx := maxf(maxf(City.XMIN - x, x - City.XMAX), 0.0)
	var dz := maxf(maxf(City.ZMIN - z, z - City.ZMAX), 0.0)
	return Vector2(dx, dz).length()

static func _rect_d(r: Rect2, x: float, z: float) -> float:
	var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
	return Vector2(dx, dz).length()

## How far inside the region grids a point is, so no land ever runs off the edge of a grid.
static func _bounds_d(x: float, z: float) -> float:
	var d := minf(z - (-2700.0), x - (-3404.0))
	d = minf(d, 3300.0 - z)
	if z > 1400.0: d = minf(d, x - (-1660.0))
	if z < City.ZMIN: d = minf(d, 1504.0 - x)
	return d

## Signed distance inland from the mainland's coast (negative out at sea).
static func land(x: float, z: float) -> float:
	var d := _sdf(x, z)
	if d < -RMAX + 1.0: return d
	# keep the shore steady where it meets the city and the archipelago's edge
	var calm := smoothstep(30.0, 280.0, minf(city_d(x, z), _rect_d(ARCH, x, z)))
	d += (n_k.get_noise_2d(x, z) * 95.0 + n_c.get_noise_2d(x * 2.6, z * 2.6) * 22.0) * calm
	return minf(d, _bounds_d(x, z) - 140.0)

# ---------- biomes ----------
## Edge noise shared by the biome borders (metres).
static func _edge(x: float, z: float) -> float:
	return n_b.get_noise_2d(x, z) * 280.0

## Norway's mountains: everything west of a ragged line a kilometre or so out from the city,
## fading out towards Norway's south coast.
static func alpine(x: float, z: float) -> float:
	if x > -470.0 or z > 1400.0: return 0.0
	var e := _edge(x, z)
	return smoothstep(-650.0, -1250.0, x + e * 0.6) * (1.0 - smoothstep(780.0, 1220.0, z + e * 0.6))

## The vidda and the Lapland fells across the far north.
static func _fell_relief(x: float, z: float) -> float:
	if z > -1270.0 or x < -3000.0: return 0.0
	var e := _edge(x + 900.0, z)
	return smoothstep(-1380.0, -1680.0, z + e * 0.35) * smoothstep(-3000.0, -2350.0, x)

## Skåne's open farmland.
static func farm(x: float, z: float) -> float:
	if z < 1540.0: return 0.0
	return smoothstep(1780.0, 2180.0, z + _edge(x, z + 4000.0) * 0.8)

# Keep the original hills and road grades independent of the vegetation boundary.
static func tundra(x: float,z: float) -> float:
	if z > -4800: return 0.0
	return smoothstep(5050,6500,-z+_edge(x,z))

# The Atlantic moderates the western valleys. Cold reaches farther south
# inland, with a warmer pocket around the head of the Gulf of Bothnia.
static func northern_winter(x: float,z: float,h: float) -> float:
	if z > -2900: return 0.0
	var ocean := smoothstep(420,-650,x)
	var gulf := 1.0-smoothstep(200,1450,absf(x-2410))
	var limit := 5230.0 + ocean*1260.0 + gulf*420.0
	var variation := _edge(x,z)*1.6 + n_c.get_noise_2d(x,z)*165.0
	var cold := -z + variation + maxf(h-8.0,0.0)*9.0
	var snow := smoothstep(limit-660,limit+530,cold)
	var alpine_snow := smoothstep(64,127,h+variation*0.055+smoothstep(-3800,-6200,z)*24.0)
	return maxf(snow,alpine_snow)

static func winter(x: float, z: float) -> float:
	if City.finland and City.finland.contains(x,z): return City.finland.winter_at(x,z)
	return 0.0

## Snow on the ground: winter, broken into patches where it is thawing.
static func snow_cover(x: float, z: float) -> float:
	var w := winter(x, z)
	if w <= 0.0 or w >= 1.0: return w
	return clampf(w + n_f.get_noise_2d(x * 0.7, z * 0.7) * 0.9 * (1.0 - absf(2.0 * w - 1.0)), 0.0, 1.0)

## Lowland forest density 0..1 (where the woods are thick and where they open into clearings).
static func forest(x: float, z: float) -> float:
	return smoothstep(-0.15, 0.3, n_w.get_noise_2d(x, z))

# ---------- height ----------
# Match the Nordland survey at the north edge of both older mainland grids.
static func nordland_join(x: float,z: float,h: float) -> float:
	if z >= -2260 or x >= -400: return h
	var w := smoothstep(-2260,-2510,z)*smoothstep(-400,-530,x)
	var rough := n_f.get_noise_2d(x,z)*110.0*smoothstep(-2700,-2520,z)
	var shore := 2.6-10.6*clampf((-2720+rough-x)/100,0,1)
	var target := lerpf(maxf(h,shore),shore,smoothstep(-2440,-2680,z))
	return lerpf(h,target,w)

static func height(x: float, z: float) -> float:
	var hills := n_d.get_noise_2d(x, z) * 0.5 + 0.5
	var dc := city_d(x, z)
	var tame := smoothstep(120.0, 700.0, dc)
	# lowland: rolling forest country with low ridges
	var h := 6.0 + 24.0 * hills + 5.0 * n_t.get_noise_2d(x * 2.0, z * 2.0)
	h += 12.0 * maxf(0.0, n_r.get_noise_2d(x * 0.5 + 900.0, z * 0.5)) * smoothstep(-400.0, -1100.0, z)
	# Norway's mountains
	var alp := alpine(x, z)
	if alp > 0.0:
		var rid := (n_r.get_noise_2d(x, z) + 1.0) * 0.5
		var north_k := smoothstep(-500.0, -1100.0, z)
		var amp := lerpf(235.0, 265.0, north_k)
		var ha := 22.0 * (0.4 + 0.6 * tame) + hills * 40.0 + amp * pow(rid, lerpf(1.8, 2.05, north_k)) * tame
		h = lerpf(h, ha, alp)
	# the fells: low, rolling, the odd rounded top
	var tund := _fell_relief(x, z)
	if tund > 0.0:
		var tv := (n_t.get_noise_2d(x, z) + 1.0) * 0.5
		var th := 8.0 + tv * 16.0 + 46.0 * pow(maxf(0.0, n_t.get_noise_2d(x * 0.6 + 700.0, z * 0.6)), 2.0) + 2.0 * n_d.get_noise_2d(x * 4, z * 4)
		h = lerpf(h, th, tund)
	# Skåne: nearly flat, long gentle swells, a low ridge in the east
	var fm := farm(x, z)
	if fm > 0.0:
		var hs := 3.0 + 8.0 * hills + 2.0 * n_t.get_noise_2d(x * 1.5, z * 1.5) + 14.0 * maxf(0.0, n_r.get_noise_2d(x * 0.5 + 300.0, z * 0.5)) * smoothstep(400.0, 1100.0, x)
		h = lerpf(h, hs, fm)
	# coast: the land comes down to a low shore, then the sea floor, with skerries offshore
	var inl := land(x, z)
	h = lerpf(4.0 + hills * 12.0, h, smoothstep(30.0, lerpf(160.0, 420.0, alp), inl))
	h = lerpf(-18.0, h, smoothstep(-90.0, 30.0, inl))
	if inl < -15.0 and inl > -280.0 and dc > 250.0:
		var sk := n_d.get_noise_2d(x * 1.6 + 500.0, z * 1.6) - smoothstep(-40.0, -280.0, inl) * 0.25
		sk -= 0.25 * (1.0 - smoothstep(-0.1, 0.3, n_b.get_noise_2d(x * 2.0, z * 2.0 + 5000.0)))
		if sk > 0.31: h = maxf(h, -3.0 + (sk - 0.31) * 50.0)
	# the city: down to street level along its edges, solid ground right beside it
	h = lerpf(City.CURB - 0.06, h, smoothstep(0.0, 160.0, dc))
	if dc < 40.0: h = maxf(h, lerpf(City.CURB - 0.06, h, dc / 40.0))
	return h

# ---------- colour ----------
static func snowline(z: float) -> float:
	return lerpf(215.0, 165.0, smoothstep(100.0, -1300.0, z))

## Skåne field under (x, z): [crop value -1..1, edge distance]. Irregular warped cells.
static func field(x: float, z: float) -> Vector2:
	return Vector2(n_cell.get_noise_2d(x, z), n_edge.get_noise_2d(x, z))

static func crop_color(v: float) -> Color:
	var u := v * 0.5 + 0.5
	if u < 0.16: return City.col(0xf2d21a)        # rapeseed in flower
	if u < 0.34: return City.col(0xb4b45a)        # wheat, still green-gold
	if u < 0.52: return City.col(0x8cb04c)        # young barley
	if u < 0.64: return City.col(0x4f7a32)        # sugar beet
	if u < 0.82: return City.col(0x6f9a42)        # pasture
	if u < 0.91: return City.col(0x7a5e46)        # ploughed
	return City.col(0xc8b878)                     # hay, cut and drying

## Natural ground colour (vertex colours are linear). sl is the slope (rise over run).
static func color(x: float, z: float, h: float, sl: float) -> Color:
	var nn := n_d.get_noise_2d(x * 3.0, z * 3.0)
	var north_k := smoothstep(-600.0, -1300.0, z)
	var fo := forest(x, z)
	# lowland: meadow green, darker moss under the woods
	var grass := City.col(0x5b8a36).lerp(City.col(0x6f9440), 0.5 + 0.5 * nn).lerp(City.col(0x6b7a42), north_k * 0.7)
	var c := grass.lerp(City.col(0x46663a).lerp(City.col(0x55703e), 0.5 + 0.5 * nn), fo * 0.75)
	# the mountains: heath, rock bands and snow above the snowline
	var alp := alpine(x, z)
	if alp > 0.0 or sl > 0.6:
		var sline := snowline(z)
		var heath := City.col(0x7a7a4a).lerp(City.col(0x6a5a44), 0.5 + 0.5 * nn)
		var rock := City.col(0x6e6c69).lerp(City.col(0x55524f), 0.5 + 0.5 * n_d.get_noise_2d(x * 9.0, z * 9.0))
		var strata := 0.5 + 0.5 * sin(h * 0.35 + n_d.get_noise_2d(x * 2.0, z * 2.0) * 3.0)
		rock = rock.lerp(City.col(0x464442), strata * 0.45).lerp(City.col(0x8a8680), clampf(n_f.get_noise_2d(x * 1.5, h * 2.0) * 0.8, 0.0, 0.5))
		var streak := smoothstep(0.35, 0.7, n_f.get_noise_2d(x * 0.9 + z * 0.3, z * 0.9 - x * 0.3))
		rock = rock.lerp(City.col(0x56703a), (0.25 + streak * 0.6) * (1.0 - smoothstep(60.0, 180.0, h)))
		c = c.lerp(heath, smoothstep(sline - 110.0, sline - 30.0, h + nn * 14.0) * alp)
		c = c.lerp(rock, smoothstep(0.75, 1.5, sl + smoothstep(40.0, 160.0, h) * 0.5 * alp + nn * 0.25))
		c = c.lerp(City.col(0xf1f5f7), smoothstep(sline - 6.0, sline + 18.0, h + nn * 20.0) * (1.0 - 0.85 * smoothstep(0.9, 1.4, sl)))
	# the fells: lichen and dwarf birch, browner
	var tund := tundra(x, z)
	if tund > 0.0:
		c = c.lerp(City.col(0x7c7a52).lerp(City.col(0x8e8a66), 0.5 + 0.5 * nn), tund * 0.6)
	# Skåne's fields, edged with hedgerows and the odd copse
	var fm := farm(x, z)
	if fm > 0.0 and sl < 0.3:
		var f := field(x, z)
		var fc := crop_color(f.x)
		var hedge := 1.0 - smoothstep(-0.985, -0.95, f.y)
		fc = fc.lerp(City.col(0x3e5a2c), hedge * 0.85)
		c = c.lerp(fc, fm * 0.92)
	# winter: snow, greyer under the trees, rock showing on the steep bits
	var w := snow_cover(x, z)
	if w > 0.0:
		var snow := City.col(0xeef3f6).lerp(City.col(0xd3dee8), fo * 0.7 + 0.15 * n_f.get_noise_2d(x * 0.6, z * 0.6))
		c = c.lerp(snow, w * (1.0 - 0.75 * smoothstep(0.6, 1.2, sl)))
	# shore: sand in the south, shingle and grey rock further north, sea floor below
	if h < 1.6:
		var shore := smoothstep(1.6, 0.1, h) * (1.0 - smoothstep(70.0, 170.0, land(x, z)))
		if shore > 0.0:
			var sand := City.col(0xd8cca0).lerp(City.col(0x9a958a), smoothstep(800.0, -400.0, z))
			c = c.lerp(sand.lerp(City.col(0x8a8270), clampf(-h / 3.0, 0, 1)), shore)
	return c

## Flat colour for the world map (sRGB), before hill shading.
static func map_color(x: float, z: float, h: float) -> Color:
	var fo := forest(x, z)
	var c := Color("74a052").lerp(Color("4a7040"), fo * 0.85)
	var alp := alpine(x, z)
	if alp > 0.0:
		var sline := snowline(z)
		c = c.lerp(Color("8a8466"), smoothstep(sline - 120.0, sline - 20.0, h) * alp)
		c = c.lerp(Color("f2f5f6"), smoothstep(sline - 4.0, sline + 12.0, h))
	var tund := tundra(x, z)
	if tund > 0.0: c = c.lerp(Color("8f8c62"), tund * 0.6)
	var fm := farm(x, z)
	if fm > 0.0:
		var f := field(x, z)
		var fc := crop_color(f.x).linear_to_srgb()
		fc = fc.lerp(Color("74a052"), 0.3).lerp(Color("4a6a36"), (1.0 - smoothstep(-0.985, -0.95, f.y)) * 0.7)
		c = c.lerp(fc, fm * 0.9)
	var w := snow_cover(x, z)
	if w > 0.0: c = c.lerp(Color("eef2f4").lerp(Color("b9c6cc"), fo * 0.6), w)
	if h < 1.5: c = c.lerp(Color("d6caa0").lerp(Color("a8a496"), smoothstep(800.0, -400.0, z)), smoothstep(1.5, 0.3, h) * (1.0 - smoothstep(70.0, 170.0, land(x, z))))
	return c

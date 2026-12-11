class_name AusLand
extends RefCounted
## Australia's landforms beyond the broad strokes (continent.gd asks these as it shapes the land):
## islands (K'gari, Kangaroo Island, the Whitsundays with Whitehaven Beach), bays (Wineglass Bay),
## and the shapes and colours of the sights: Wilpena Pound's ring of peaks, Kings Canyon, the Bungle
## Bungles' striped domes, Mitchell Falls' terraces, the Blue Mountains' escarpment and the Three
## Sisters, the Twelve Apostles' cliffs, Kakadu's billabong, the Daintree, the pink of Lake Eyre.
## All pure functions of (x, z) in the continent's frame, safe to call from the land's worker thread.

static var ready := false
static var ISLES: Array = []          # [centre, rx, rz, rot, name]
static var BAYS: Array = []           # [centre, radius]
static var CALM: Array = []           # [centre, radius]: coasts here follow the outline exactly
static var WILPENA := Vector2.ZERO
static var KINGS := Vector2.ZERO
static var BUNGLE := Vector2.ZERO
static var MITCHELL := Vector2.ZERO
static var SISTERS := Vector2.ZERO
static var APOSTLES := Vector2.ZERO
static var BILLABONG := Vector2.ZERO
static var DAINTREE := Vector2.ZERO
static var HAZARDS := Vector2.ZERO
static var SANDBAR := [Vector2.ZERO, Vector2.ZERO]

static func init() -> void:
	if ready: return
	var L := func(lon: float, lat: float) -> Vector2: return Continent.ll(lon, lat)
	ISLES = [
		[L.call(153.2, 25.25), 230.0, 1150.0, 0.3, "K'gari", 38.0],
		[L.call(137.2, 35.92), 900.0, 330.0, 0.05, "Kangaroo Island", 70.0],
		[L.call(149.12, 20.22), 300.0, 210.0, -0.4, "Whitsunday Island", 140.0],
		[L.call(148.93, 20.08), 170.0, 120.0, 0.3, "Hook Island", 110.0],
		[L.call(148.9, 20.38), 110.0, 90.0, 0.0, "Hamilton Island", 70.0],
		[L.call(148.33, 42.34), 160.0, 300.0, 0.1, "Freycinet Peninsula", 0.0],
	]
	SANDBAR = [L.call(153.0, 26.18), L.call(152.92, 26.35)]
	BAYS = [[L.call(148.36, 42.12), 230.0]]
	HAZARDS = L.call(148.33, 42.32)
	WILPENA = L.call(138.55, 31.55)
	KINGS = L.call(131.6, 24.3)
	BUNGLE = L.call(128.4, 17.6)
	MITCHELL = L.call(125.95, 15.55)
	SISTERS = L.call(149.0, 34.35)
	APOSTLES = L.call(143.1, 38.68)
	BILLABONG = L.call(132.5, 12.95)
	DAINTREE = L.call(145.4, 16.1)
	CALM = [[BAYS[0][0], 900.0], [APOSTLES, 2600.0], [L.call(148.3, 41.2), 900.0], [L.call(136.6, 36.2), 900.0], [L.call(122.0, 17.95), 900.0]]
	ready = true

## Signed distance into the islands (positive inside), the biggest of them.
static func isle_sd(x: float, z: float) -> float:
	var best := -INF
	var p := Vector2(x, z)
	for I in ISLES:
		var d: Vector2 = (p - (I[0] as Vector2)).rotated(-I[3])
		var rx: float = I[1]
		var rz: float = I[2]
		var r := Vector2(d.x / rx, d.y / rz).length()
		best = maxf(best, (1.0 - r) * minf(rx, rz))
	# K'gari's south tip reaches the mainland across a sand bar at low tide
	var a: Vector2 = SANDBAR[0]
	var b: Vector2 = SANDBAR[1]
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	best = maxf(best, 22.0 - p.distance_to(a + ab * t))
	return best

## The coastline's own wiggles, damped where a sight needs the coast where it's drawn.
static func calm(x: float, z: float) -> float:
	var c := 1.0
	for k in CALM:
		var d := Vector2(x, z).distance_to(k[0])
		if d < k[1]: c = minf(c, smoothstep(k[1] * 0.5, k[1], d))
	return c

## Bays cut into the coast.
static func bays(x: float, z: float, d: float) -> float:
	for B in BAYS:
		d = minf(d, Vector2(x, z).distance_to(B[0]) - B[1])
	return d

## The landforms: called with the land's height h at (x, z), d metres inland.
static func shape(x: float, z: float, h: float, d: float, n: FastNoiseLite) -> float:
	var p := Vector2(x, z)
	# the islands' own hills (K'gari's are dunes)
	for I in ISLES:
		var hill: float = I[5]
		if hill <= 0.0: continue
		var dq: Vector2 = (p - (I[0] as Vector2)).rotated(-I[3])
		var r := Vector2(dq.x / I[1], dq.y / I[2]).length()
		if r < 1.0:
			h = maxf(h, 1.0 + hill * pow(1.0 - r, 0.8) * (0.75 + 0.25 * n.get_noise_2d(x * 3.0, z * 3.0)))
	# Wilpena Pound: a ring of jagged peaks round a raised, sunken floor
	var wr := p.distance_to(WILPENA)
	if wr < 2000.0:
		var jag := 0.75 + 0.25 * n.get_noise_2d(x * 4.0, z * 4.0)
		h += 300.0 * exp(-pow((wr - 1050.0) / 170.0, 2.0)) * jag
		h += 45.0 * smoothstep(1250.0, 900.0, wr)
	# Kings Canyon: a sandstone plateau with sheer walls, a narrow gorge winding through it
	var kq := (p - KINGS).rotated(-0.3)
	if absf(kq.x) < 1100.0 and absf(kq.y) < 700.0:
		var e := maxf(absf(kq.x) / 900.0, absf(kq.y) / 500.0)
		var plat := smoothstep(1.08, 0.98, e)
		var gz := 120.0 * sin(kq.x / 230.0) + 40.0 * sin(kq.x / 80.0)
		var gorge := smoothstep(34.0, 18.0, absf(kq.y - gz)) * smoothstep(1000.0, 800.0, absf(kq.x))
		h += 110.0 * plat * (1.0 - gorge) + 4.0 * plat * n.get_noise_2d(x * 6.0, z * 6.0)
	# the Bungle Bungles: a crowd of beehive domes
	var bd := p.distance_to(BUNGLE)
	if bd < 1900.0:
		var hb := h
		var cell := Vector2i(int(floor((x - BUNGLE.x) / 190.0)), int(floor((z - BUNGLE.y) / 190.0)))
		for i in range(cell.x - 1, cell.x + 2):
			for j in range(cell.y - 1, cell.y + 2):
				var hh := absi(hash(Vector2i(i, j)))
				var c := BUNGLE + Vector2((i + 0.25 + float(hh % 100) / 200.0) * 190.0, (j + 0.25 + float((hh / 100) % 100) / 200.0) * 190.0)
				if c.distance_to(BUNGLE) > 1700.0: continue
				var rr := 55.0 + float((hh / 10000) % 50)
				var q := p.distance_to(c) / rr
				if q < 1.0: h = maxf(h, hb + (50.0 + float((hh / 7) % 40)) * pow(1.0 - q * q, 0.45))
	# Mitchell Falls: the creek steps down four terraces towards the sea
	var mq := p - MITCHELL
	if absf(mq.x) < 500.0 and mq.y > -700.0 and mq.y < 500.0:
		var w := smoothstep(500.0, 250.0, absf(mq.x)) * smoothstep(-700.0, -450.0, mq.y)
		var drop := 0.0
		for s in 4: drop += 26.0 * smoothstep(-180.0 + s * 170.0 - 5.0, -180.0 + s * 170.0 + 5.0, mq.y)
		h += (115.0 - drop) * w
		h -= 5.0 * smoothstep(14.0, 6.0, absf(mq.x)) * w
	# the Blue Mountains' escarpment: the plateau breaks off into the Jamison Valley
	var sq := p - SISTERS
	if absf(sq.x) < 1500.0 and sq.y > -900.0 and sq.y < 1300.0:
		var edge := 40.0 * sin(sq.x / 150.0) + 25.0 * sin(sq.x / 47.0)
		var xf := smoothstep(1500.0, 1100.0, absf(sq.x))
		var below := smoothstep(edge - 8.0, edge + 8.0, sq.y)          # 0 up on the plateau, 1 down in the valley
		var top := 230.0 * smoothstep(-900.0, -500.0, sq.y) * (1.0 - 0.74 * below)
		# (the valley opens out into the land beyond, rather than ending in a wall)
		h = lerpf(h, maxf(h, top + h * 0.3), xf * smoothstep(1300.0, 750.0, sq.y))
	# the Twelve Apostles: the coast stands up in cliffs
	var ad := p.distance_to(APOSTLES)
	if ad < 2600.0 and d > 0.0:
		h = maxf(h, 46.0 * smoothstep(2.0, 30.0, d) * smoothstep(2600.0, 1800.0, ad))
	# Kakadu: the billabong, a sheet of still water in a hollow
	var bq := (p - BILLABONG) / Vector2(260.0, 120.0)
	if bq.length() < 1.3: h -= 3.0 * smoothstep(1.3, 0.8, bq.length())
	# the Hazards: pink granite domes over Wineglass Bay
	var hz := p.distance_to(HAZARDS)
	if hz < 700.0 and d > 0.0: h += 200.0 * pow(maxf(0.0, 1.0 - hz / 700.0), 1.5) * (0.85 + 0.15 * n.get_noise_2d(x * 5.0, z * 5.0))
	return h

## Colours of the sights (c is the land's colour so far).
static func tint(x: float, z: float, h: float, slope: float, c: Color) -> Color:
	var p := Vector2(x, z)
	if p.distance_to(BUNGLE) < 1900.0 and h > 60.0:
		# the domes' bands: orange where it's dry, dark grey-black where the cyanobacteria hold the damp
		var band := 0.5 + 0.5 * sin(h * 0.24)
		return Color(0.86, 0.48, 0.18).lerp(Color(0.2, 0.18, 0.17), smoothstep(0.35, 0.75, band))
	if absf(((p - KINGS).rotated(-0.3)).x) < 1100.0 and absf(((p - KINGS).rotated(-0.3)).y) < 700.0 and slope > 0.4:
		return Color(0.72, 0.3, 0.13).lerp(Color(0.55, 0.2, 0.1), smoothstep(0.6, 1.4, slope))
	var mq := p - MITCHELL
	if absf(mq.x) < 650.0 and mq.y > -800.0 and mq.y < 650.0:
		return Color(0.66, 0.32, 0.16).lerp(Color(0.45, 0.5, 0.3), smoothstep(0.5, 0.1, slope) * 0.55)
	if p.distance_to(WILPENA) < 1500.0 and slope > 0.45:
		return c.lerp(Color(0.6, 0.38, 0.28), 0.7)
	if absf((p - SISTERS).x) < 1500.0 and (p - SISTERS).y > -100.0 and (p - SISTERS).y < 1300.0 and slope > 0.6:
		return Color(0.78, 0.6, 0.4).lerp(Color(0.62, 0.42, 0.28), 0.5 + 0.5 * sin(h * 0.4))
	if p.distance_to(HAZARDS) < 700.0 and h > 20.0:
		return Color(0.82, 0.62, 0.55).lerp(Color(0.5, 0.52, 0.4), smoothstep(0.4, 0.15, slope) * 0.5)
	if p.distance_to(APOSTLES) < 2600.0 and slope > 0.5:
		return Color(0.86, 0.72, 0.5).lerp(Color(0.74, 0.55, 0.36), 0.5 + 0.5 * sin(h * 0.8))
	if h < 3.0 and h > 0.2:
		# silica-white sand on the Whitsundays and K'gari; Shark Bay's Shell Beach
		for k in [0, 2, 3, 4]:
			var I: Array = ISLES[k]
			if p.distance_to(I[0]) < maxf(I[1], I[2]) * 1.2: return Color(0.97, 0.97, 0.94)
		if p.distance_to(Continent.ll(113.65, 26.05)) < 600.0: return Color(0.96, 0.94, 0.9)
	if p.distance_to(DAINTREE) < 2600.0 and h > 2.0:
		return c.lerp(Color(0.14, 0.28, 0.12), 0.75)
	var lq := (p - BILLABONG) / Vector2(260.0, 120.0)
	if lq.length() < 1.5: return c.lerp(Color(0.32, 0.4, 0.2), 0.7 * smoothstep(1.5, 1.0, lq.length()))
	return c

## Tree density over-rides: the Daintree's rainforest is dense to the water; none in the canyon.
static func trees(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if p.distance_to(DAINTREE) < 2600.0: return 0.9 * smoothstep(2600.0, 1800.0, p.distance_to(DAINTREE))
	if p.distance_to(BUNGLE) < 1800.0: return 0.0
	var lq := (p - BILLABONG) / Vector2(260.0, 120.0)
	if lq.length() < 1.0: return 0.0
	if lq.length() < 1.8: return 0.5
	return -1.0

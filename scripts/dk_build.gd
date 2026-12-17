class_name DkBuild
extends RefCounted
## Puts up what stands in Denmark (denmark.gd's plan, from data/denmark.json):
##  - every building of Copenhagen and the towns: walls with painted window bays (a facade texture,
##    so a whole block of flats is a few quads), shopfronts along the ground floor on the busy
##    streets, pitched, mansard, gabled or flat roofs, chimneys, the odd copper corner spire;
##  - Copenhagen's landmarks: the City Hall and its tower, Tivoli, Christiansborg, the Marble Church,
##    Amalienborg, the Round Tower, Vor Frelsers Kirke's spiral spire, Kastellet, the Opera, CopenHill
##    with its ski slope, the Silo, Rosenborg, the harbour bath, Trekroner;
##  - the country's: Kronborg, Egeskov in its lake, Hammershus, the round church, the church in the
##    sand, the toy-brick house, the Viking ships at Roskilde, H.C. Andersen's house;
##  - farms, white village churches, windmills, wind turbines (some out at sea), lighthouses,
##    bunkers in the dunes, summer houses, harbours, boathouses, bathing jetties, lifeguard towers;
##  - the bridges (piers, decks, rails; the Öresund bridge's pylons and cables, the Great Belt's
##    suspension bridge, the Little Belt's steel trusses), the quays along every canal, and the
##    streets' pavements, cycle tracks and lamps hung over the middle of the street.
## Everything is boxes and prisms into GeoBuilders (merged per area), from the plan and from hashes
## of each spot; nothing draws on the regions' shared random streams.

const F_SHOP := 1
const F_GABLE := 2
const F_TIMBER := 4
const F_FLAT := 8
const F_WHITE_EDGE := 16
const F_MANSARD := 32
const F_CORNER := 64
const STOREY := 3.2
const BAY := 3.4

var L                               # DenmarkLand
var A: Archipelago
var col: CityCollision
var fac_mat: ShaderMaterial
var tim_mat: ShaderMaterial
var shop_mat: ShaderMaterial
var glass_mat: ShaderMaterial
var spinners: Array = []            # [node, axis, speed]
var bobbers: Array = []             # [node, base y, phase]: steam rings rising off CopenHill
var lamps: Array = []               # lighthouse lamps (blink at night)
var rotor_mesh: ArrayMesh
var rotor_mat: StandardMaterial3D
var red_mat: StandardMaterial3D
var copper_mat: StandardMaterial3D
var bulb_mat: StandardMaterial3D        # Tivoli's lights on the rides that turn (lit at night)
var night := 0.0

func _init(land) -> void:
	L = land
	A = land.A
	col = land.col

func _c(hex: int) -> Color: return City.col(hex)

var _vmat: StandardMaterial3D
func _vcol() -> StandardMaterial3D:
	if _vmat == null:
		_vmat = StandardMaterial3D.new()
		_vmat.vertex_color_use_as_albedo = true
		_vmat.vertex_color_is_srgb = true
		_vmat.roughness = 0.7
	return _vmat
static func _v(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)

func build_all() -> void:
	var t0 := Time.get_ticks_msec()
	_materials()
	_buildings()
	var t1 := Time.get_ticks_msec()
	A._begin("København Landmarks", DenmarkLand.CB)
	_cph_landmarks()
	A._end()
	_vis_chunk(A.cur, 3500.0)
	var t2 := Time.get_ticks_msec()
	_features()
	var t3 := Time.get_ticks_msec()
	_bridges()
	_quays()
	print("  denmark: buildings %d ms, landmarks %d ms, features %d ms, bridges+quays %d ms" % [t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t3])

func details() -> void:
	_street_dress()

# ======================================================================= materials
## The window bays the facades are painted with: a 512 px texture of 8 x 8 bays (BAY wide, a STOREY
## high), the wall itself near white so the vertex colour shows through. Render: tall windows with
## white frames and a cross, a sill, a line along each floor. Timber: a dark frame of posts and
## rails with small windows between, braces where there's no window.
static func _facade_tex(timber: bool, seed: int) -> Array:
	var S := 512
	var C := 64
	var a := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var e := Image.create(S, S, false, Image.FORMAT_RGBA8)
	e.fill(Color.BLACK)
	a.fill(Color(0.96, 0.955, 0.94))
	var r := Props.R.new(seed)
	var wood := Color(0.2, 0.14, 0.1)
	for k in 1600:
		var px := r.i(S)
		var py := r.i(S)
		a.fill_rect(Rect2i(px, py, 2, 1), Color(0.9, 0.89, 0.87))
	for row in 8:
		for cc in 8:
			var x := cc * C
			var y := row * C
			var lit := r.f() < 0.34
			var warm := r.f()
			var wx: int
			var wy: int
			var ww: int
			var wh: int
			if timber:
				a.fill_rect(Rect2i(x, y, C, 5), wood)
				a.fill_rect(Rect2i(x, y + C - 5, C, 5), wood)
				a.fill_rect(Rect2i(x, y, 5, C), wood)
				if r.f() < 0.3:
					# no window: a brace across the panel
					for t in 48:
						a.fill_rect(Rect2i(x + 8 + t, y + 56 - t, 4, 4), wood)
					continue
				wx = x + 19; wy = y + 16; ww = 26; wh = 28
				a.fill_rect(Rect2i(wx - 4, wy - 4, ww + 8, wh + 8), wood)
			else:
				a.fill_rect(Rect2i(x, y, C, 3), Color(0.86, 0.85, 0.83))
				wx = x + 20; wy = y + 11; ww = 24; wh = 38
			# the frame (white), the glass, the cross bars, the sill
			a.fill_rect(Rect2i(wx - 3, wy - 3, ww + 6, wh + 6), Color(1, 1, 1))
			for k in wh:
				a.fill_rect(Rect2i(wx, wy + k, ww, 1), Color(0.24, 0.3, 0.38).lerp(Color(0.1, 0.13, 0.17), float(k) / wh))
			var cur := r.f()
			if cur < 0.3:
				a.fill_rect(Rect2i(wx, wy, ww, int(wh * (0.2 + r.f() * 0.5))), Color(0.86, 0.83, 0.76))
			elif cur < 0.6:
				var cc2 := Color(0.85, 0.82, 0.74) if r.f() < 0.6 else Color(0.62, 0.3, 0.26)
				a.fill_rect(Rect2i(wx, wy, ww / 4, wh), cc2)
				a.fill_rect(Rect2i(wx + ww - ww / 4, wy, ww / 4, wh), cc2)
			a.fill_rect(Rect2i(wx + ww / 2 - 1, wy, 2, wh), Color(1, 1, 1))
			a.fill_rect(Rect2i(wx, wy + wh / 3, ww, 2), Color(1, 1, 1))
			a.fill_rect(Rect2i(wx - 4, wy + wh + 3, ww + 8, 3), Color(0.78, 0.77, 0.75))
			if lit:
				var lc := Color8(255, 210, 150) if warm < 0.65 else Color8(255, 236, 205)
				var al := 0.55 + r.f() * 0.45
				e.fill_rect(Rect2i(wx, wy, ww, wh), Color(lc.r * al, lc.g * al, lc.b * al))
	return [CityTextures._tex(a), CityTextures._tex(e)]

func _mat(maps: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/city.gdshader")
	m.set_shader_parameter("albedo_tex", maps[0])
	m.set_shader_parameter("emis_tex", maps[1])
	m.set_shader_parameter("grime_mode", 1)
	L.facade_mats.append(m)
	return m

func _materials() -> void:
	fac_mat = _mat(_facade_tex(false, 4101))
	tim_mat = _mat(_facade_tex(true, 4102))
	if L.city_mats.size() == 2:
		# Midtown's own glass and shopfront textures (no second copy in video memory)
		var gm: ShaderMaterial = L.city_mats[0]
		var sm: ShaderMaterial = L.city_mats[1]
		glass_mat = _mat([gm.get_shader_parameter("albedo_tex"), gm.get_shader_parameter("emis_tex")])
		shop_mat = _mat([sm.get_shader_parameter("albedo_tex"), sm.get_shader_parameter("emis_tex")])
	else:
		var sh := CityTextures.shops(Rng.new(4103))
		shop_mat = _mat([sh["map"], sh["emis"]])
		var gl := CityTextures.facade(2, Rng.new(4104), [4105])
		glass_mat = _mat([gl["map"], gl["emis"]])
	rotor_mat = StandardMaterial3D.new()
	rotor_mat.albedo_color = City.hexc(0xf0f2f2)
	rotor_mat.roughness = 0.5
	red_mat = StandardMaterial3D.new()
	red_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red_mat.albedo_color = Color(1.0, 0.1, 0.05)
	bulb_mat = StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.92, 0.7)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.85, 0.55)
	bulb_mat.emission_energy_multiplier = 0.0
	copper_mat = StandardMaterial3D.new()
	copper_mat.albedo_color = City.hexc(0x5f9a84)
	copper_mat.roughness = 0.6
	# one wind turbine rotor, shared by them all: three blades round a hub
	var B := GeoBuilder.new()
	for k in 3:
		var ang := k * TAU / 3.0
		var d := Vector3(-sin(ang), cos(ang), 0)
		var s := Vector3(cos(ang), sin(ang), 0)
		var p0 := d * 1.2
		var p1 := d * 34.0
		B.face([p0 - s * 1.0, p1 - s * 0.3, p1 + s * 0.25, p0 + s * 0.7], Vector3(0, 0, 1), Color.WHITE)
		B.face([p0 - s * 1.0, p0 + s * 0.7, p1 + s * 0.25, p1 - s * 0.3], Vector3(0, 0, -1), Color.WHITE)
	B.box(-1.1, -1.1, -0.2, 1.1, 1.1, 1.6, Color.WHITE)
	rotor_mesh = B.to_mesh()

## Detail meshes in an area fade out with distance (walls stay).
func _vis_chunk(n: Node3D, walls: float) -> void:
	for ch in n.get_children():
		if not (ch is MeshInstance3D): continue
		var mi := ch as MeshInstance3D
		var m := mi.material_override
		var far := walls
		if m is ShaderMaterial and (m as ShaderMaterial).shader == Archipelago.LIT_SHADER: far = 1300.0
		elif mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: far = 420.0
		elif m is ShaderMaterial and int((m as ShaderMaterial).get_shader_parameter("grime_mode")) == 0: far = minf(walls, 1500.0)
		City.vis(mi, far)

func _commit(B: GeoBuilder, m: Material, shadows := true, far := 3500.0) -> void:
	if B.p.is_empty(): return
	var mi := MeshInstance3D.new()
	mi.mesh = B.to_mesh()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	A.cur.add_child(mi)
	City.vis(mi, far)

# ======================================================================= buildings
func _buildings() -> void:
	var groups := {}
	var bl: Array = L.D.buildings
	for i in bl.size():
		var b: Array = bl[i]
		var key := Vector2i(floori(float(b[1]) / 300.0), floori(float(b[2]) / 300.0))
		if not groups.has(key): groups[key] = []
		groups[key].append(i)
	var n := 0
	for key in groups:
		A._begin("Huse_%d_%d" % [key.x, key.y], Rect2(key.x * 300.0, key.y * 300.0, 300.0, 300.0))
		var FB := GeoBuilder.new()
		var TB := GeoBuilder.new()
		var SB := GeoBuilder.new()
		var GB := GeoBuilder.new()
		for i in groups[key]:
			_house(bl[i], i, FB, TB, SB, GB)
			n += 1
		_commit(FB, fac_mat)
		_commit(TB, tim_mat)
		_commit(SB, shop_mat, true, 900.0)
		_commit(GB, glass_mat)
		A._end()
		_vis_chunk(A.cur, 3500.0)
	print("  denmark: %d buildings in %d chunks" % [n, groups.size()])

## A textured wall quad from a to b (outward normal out), y0..y1; u runs on from u0. Returns the u
## it ends at.
func _wall(B: GeoBuilder, a: Vector2, b: Vector2, out: Vector2, y0: float, y1: float, colr: Color, tw: float, th: float, u0: float, v0: float) -> float:
	var right := Vector2(out.y, -out.x)       # to the right, looking at the wall from outside
	if (b - a).dot(right) < 0.0:
		var t := a
		a = b
		b = t
	var ln := a.distance_to(b)
	var u1 := u0 + ln / tw
	B.quad(_v(a, y0), _v(b, y0), _v(b, y1), _v(a, y1), Vector3(out.x, 0, out.y), u0, v0, u1, v0 + (y1 - y0) / th, colr)
	return u1

func _house(b: Array, idx: int, FB: GeoBuilder, TB: GeoBuilder, SB: GeoBuilder, GB: GeoBuilder) -> void:
	var k: String = b[0]
	var c := Vector2(b[1], b[2])
	var u := Vector2(b[3], b[4])
	var Lh: float = b[5]
	var Dp: float = b[6]
	var floors: int = int(b[7])
	var wall := _c(int(b[8]))
	var roofc := _c(int(b[9]))
	var flags: int = int(b[10])
	var nin := Vector2(-u.y, u.x)
	var out := -nin
	var hu := u * Lh * 0.5
	var hn := nin * Dp * 0.5
	var poly := PackedVector2Array([c - hu - hn, c + hu - hn, c + hu + hn, c - hu + hn])
	var lo := INF
	var hi := -INF
	for q in poly:
		var hq: float = L.terrain(q.x, q.y)
		lo = minf(lo, hq); hi = maxf(hi, hq)
	var cph: bool = L.in_cph(c.x, c.y)
	var floor_y: float = (L.CPH_Y + 0.06) if cph else hi + 0.15
	var y0: float = (minf(lo, L.CPH_Y) - 1.2) if cph else lo - 0.8
	var modern := flags & F_FLAT != 0
	var shop := flags & F_SHOP != 0
	var storey := 3.4 if modern else STOREY
	var gf := 3.9 if shop else storey
	var top := floor_y + gf + (floors - 1) * storey
	if k == "house": top = floor_y + 3.0 + (1.2 if floors > 1 else 0.0)
	var hs := absi(hash(idx * 131 + 7))
	var plinth := City.finish(_c(0x6f6c68), "stone")
	Fyrisstad._walls(A.WALL, poly, y0, floor_y, plinth)
	var tb: GeoBuilder = GB if modern else (TB if flags & F_TIMBER else FB)
	var tw := 32.0 if modern else BAY * 8.0
	var th := 28.0 if modern else STOREY * 8.0
	var uo := float(hs % 8) / 8.0
	var vo := float((hs / 8) % 8) / 8.0
	if k == "naval": wall = wall.lightened(0.05)
	for e in 4:
		var a := poly[e]
		var bq := poly[(e + 1) % 4]
		var mid := (a + bq) * 0.5
		var on := (mid - c).normalized()
		if e == 0 and shop:
			_wall(SB, a, bq, on, floor_y, floor_y + gf, _c(0xd8d4cc) if hs % 3 else wall.darkened(0.2), 32.0, gf, float(hs % 8) / 8.0, 0.0)
			uo = _wall(tb, a, bq, on, floor_y + gf, top, wall, tw, th, uo, vo)
		else:
			uo = _wall(tb, a, bq, on, floor_y, top, wall, tw, th, uo, vo)
	# the roof
	var f := [c, u, nin, Lh, Dp]
	var roof_h := 0.0
	var rf := City.finish(roofc, "roof")
	if modern:
		Fyrisstad._flat(A.WALL, poly, top, rf, wall.darkened(0.12))
		roof_h = 0.8
		# plant boxes, a terrace rail, the lift tower
		if hs % 3 == 0: A.WALL.box(c.x - 2.5, top, c.y - 2.5, c.x + 2.5, top + 3.0, c.y + 2.5, wall.darkened(0.1))
	elif flags & F_GABLE:
		var fg := [c, nin, u, Dp, Lh]
		roof_h = Lh * 0.62
		Fyrisstad._roof(A.WALL, fg, top, roof_h, 0.25, 0.0, rf, wall)
		# a hoist beam under the gable's peak (Nyhavn's houses have them)
		var peak := c + out * (Dp * 0.5 + 0.1)
		A.P.box(peak.x - 0.12, top + roof_h * 0.55, peak.y - 0.12, peak.x + 0.12, top + roof_h * 0.65, peak.y + 0.12, _c(0x3a2a20))
	elif flags & F_MANSARD:
		roof_h = _mansard(A.WALL, f, top, rf, wall, hs)
	else:
		var pitch := 0.42 if k != "house" else 0.5
		if roofc == _c(0x8a7a58): pitch = 0.62
		roof_h = Dp * pitch
		Fyrisstad._roof(A.WALL, f, top, roof_h, 0.35, Dp * 0.4 if k == "house" and hs % 3 == 0 else 0.0, rf, wall)
	if flags & F_WHITE_EDGE:
		# Skagen's roofs: the eaves and the ridge picked out in white
		for e2: float in [-1.0, 1.0]:
			var ea: Vector2 = c - hu * 1.04 + nin * e2 * (Dp * 0.5 + 0.35)
			var eb: Vector2 = c + hu * 1.04 + nin * e2 * (Dp * 0.5 + 0.35)
			Props.bar(A.P, _v(ea, top - 0.18), _v(eb, top - 0.18), 0.12, _c(0xf6f4ee))
		Props.bar(A.P, _v(c - hu * 1.04, top + roof_h + 0.05), _v(c + hu * 1.04, top + roof_h + 0.05), 0.12, _c(0xf6f4ee))
	# chimneys on the pitched roofs
	if not modern and hs % 2 == 0:
		for e3 in 1 + hs % 2:
			var t := (-0.3 + 0.6 * e3) if hs % 2 == 0 and e3 > 0 else -0.25
			var cq: Vector2 = c + u * Lh * t + nin * Dp * 0.12
			var cy := top + roof_h * 0.7
			A.WALL.box(cq.x - 0.45, cy - 1.0, cq.y - 0.35, cq.x + 0.45, cy + 1.3, cq.y + 0.35, City.finish(_c(0x8a4a3a), "brick"))
	# a copper-capped corner tower on the old blocks
	if flags & F_CORNER:
		var tc: Vector2 = c + hu * 0.9 + out * Dp * 0.35
		A.WALL.box(tc.x - 2.2, top - 1.0, tc.y - 2.2, tc.x + 2.2, top + 3.4, tc.y + 2.2, wall)
		A.WALL.pyramid(tc.x, tc.y, 2.6, top + 3.4, 7.0, _c(0x5f9a84))
		A.P.box(tc.x - 0.08, top + 10.0, tc.y - 0.08, tc.x + 0.08, top + 12.0, tc.y + 0.08, _c(0xc8a040))
	Fyrisstad._solid(col, f, y0, top + roof_h * 0.6)
	# shop signs over the shopfronts, a blade sign now and then
	if shop:
		var o3 := Vector3(out.x, 0, out.y)
		var right := Vector3(-o3.z, 0, o3.x)
		var nsh := maxi(1, int(Lh / 8.0))
		for s in nsh:
			var h2 := absi(hash(Vector3i(idx, s, 3)))
			if h2 % 3 == 0: continue
			var p: Vector2 = c - nin * (Dp * 0.5 + 0.07) + u * (-Lh * 0.5 + (s + 0.5) * Lh / nsh)
			var w := 2.4 + float(h2 % 12) / 10.0
			Signs.add(Vector3(p.x, floor_y + gf - 0.55, p.y), right, o3, w, w / 4.0, Signs.pick("denmark", h2 / 3), 0.6)
			if (h2 / 5) % 5 == 0:
				Signs.blade(Vector3(p.x, floor_y + gf - 1.0, p.y) + right * (w * 0.5 + 0.5), right, o3, Signs.pick("denmark", h2 / 11), A.P)
	# a front door (some open: interiors.gd), and bikes leaning on the wall in town
	var front := c - nin * (Dp * 0.5 + 0.02)
	if not modern and hs % 5 == 0 and k != "naval":
		var dp: Vector2 = front + u * Lh * (0.22 if hs % 2 else -0.22)
		var o3 := Vector3(out.x, 0, out.y)
		var dcols := [Color(0.15, 0.3, 0.22), Color(0.2, 0.3, 0.5), Color(0.5, 0.12, 0.1), Color(0.55, 0.42, 0.28), Color(0.9, 0.9, 0.88)]
		Interiors.door_mesh(A.P, Vector3(dp.x, floor_y, dp.y), o3, dcols[(hs / 7) % dcols.size()], floor_y - 0.4)
		if hs % 15 == 0:
			Interiors.add_door(Vector3(dp.x, floor_y, dp.y), o3, "villa1" if k != "house" else "villa0", "the flats" if k != "house" else "a house")
	if cph and hs % 6 == 0 and not modern:
		var rr := Props.R.new(hs)
		for kb in 2 + hs % 2:
			var bp: Vector2 = front + out * 0.7 + u * (-Lh * 0.4 + kb * 0.75 + float(hs % 5))
			Props.bike(A.DEC, Vector3(bp.x, L.CPH_Y, bp.y), atan2(out.x, out.y) + 1.4, rr)

## A Copenhagen mansard: a steep lower slope in from the eaves, a low pitched cap, a row of dormers.
func _mansard(B: GeoBuilder, f: Array, y: float, roof: Color, wall: Color, hs: int) -> float:
	var c: Vector2 = f[0]; var u: Vector2 = f[1]; var n: Vector2 = f[2]
	var hl: float = f[3] * 0.5
	var hw: float = f[4] * 0.5
	var ins := 1.5
	var rise := 3.0
	var a0 := [c - u * hl - n * hw, c + u * hl - n * hw, c + u * hl + n * hw, c - u * hl + n * hw]
	var a1 := [c - u * (hl - 0.05) - n * (hw - ins), c + u * (hl - 0.05) - n * (hw - ins), c + u * (hl - 0.05) + n * (hw - ins), c - u * (hl - 0.05) + n * (hw - ins)]
	var dark := roof.darkened(0.15)
	for e in [0, 2]:
		var p0: Vector2 = a0[e]; var p1: Vector2 = a0[(e + 1) % 4]
		var q0: Vector2 = a1[e]; var q1: Vector2 = a1[(e + 1) % 4]
		var on: Vector2 = ((p0 + p1) * 0.5 - c).normalized()
		B.face([_v(p0, y), _v(p1, y), _v(q1, y + rise), _v(q0, y + rise)], Vector3(on.x, 0.6, on.y), dark)
		# dormers along the slope
		var nd: int = int(f[3] / 4.5)
		for d in nd:
			if (hs / (d + 1)) % 3 == 0: continue
			var t: float = -hl + (d + 0.5) * f[3] / nd
			var dq: Vector2 = (p0 + p1) * 0.5 + u * t * (1.0 if e == 0 else -1.0) + (c - (p0 + p1) * 0.5).normalized() * 0.8
			B.box(dq.x - 0.7, y + 0.6, dq.y - 0.7, dq.x + 0.7, y + 2.3, dq.y + 0.7, wall.lightened(0.1))
			A.WIN.face([_v(dq + on * 0.71 - u * 0.4, y + 0.9), _v(dq + on * 0.71 + u * 0.4, y + 0.9), _v(dq + on * 0.71 + u * 0.4, y + 2.0), _v(dq + on * 0.71 - u * 0.4, y + 2.0)],
				Vector3(on.x, 0, on.y), Color(_c(0x2e3a46), 0.3 if (hs + d) % 4 == 0 else 0.0))
	# the ends, and the cap
	for e in [1, 3]:
		var p0: Vector2 = a0[e]; var p1: Vector2 = a0[(e + 1) % 4]
		var q0: Vector2 = a1[e]; var q1: Vector2 = a1[(e + 1) % 4]
		var on: Vector2 = ((p0 + p1) * 0.5 - c).normalized()
		B.face([_v(p0, y), _v(p1, y), _v(q1, y + rise), _v(q0, y + rise)], Vector3(on.x, 0, on.y), wall)
	var f2 := [c, u, n, f[3], f[4] - ins * 2.0]
	Fyrisstad._roof(B, f2, y + rise, 1.6, 0.1, 0.0, roof, dark)
	return rise + 1.6

# ======================================================================= helpers
## A box turned to the yaw (and tilted round its long axis), centre c (bottom at c.y).
func _obox(B: GeoBuilder, c: Vector3, yaw: float, hx: float, hz: float, h: float, colr: Color, tilt := 0.0) -> void:
	var bas := Basis(Vector3.UP, yaw) * Basis(Vector3(1, 0, 0), tilt)
	var X := bas * Vector3(hx, 0, 0)
	var Y := bas * Vector3(0, h, 0)
	var Z := bas * Vector3(0, 0, hz)
	var p := [c - X - Z, c + X - Z, c + X + Z, c - X + Z]
	var q := [p[0] + Y, p[1] + Y, p[2] + Y, p[3] + Y]
	for e in 4:
		var mid: Vector3 = (p[e] + p[(e + 1) % 4]) * 0.5 - c
		B.face([p[e], p[(e + 1) % 4], q[(e + 1) % 4], q[e]], Vector3(mid.x, 0, mid.z), colr)
	B.face([q[0], q[1], q[2], q[3]], Y, colr)

## A rectangle footprint turned to the yaw: walls, a pitched roof, collision.
func _shed(c: Vector2, yaw: float, Lx: float, Dz: float, wh: float, wall: Color, roof: Color, pitch := 0.45, y := NAN, B: GeoBuilder = null) -> float:
	if B == null: B = A.WALL
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	var poly := PackedVector2Array([c - u * Lx * 0.5 - n * Dz * 0.5, c + u * Lx * 0.5 - n * Dz * 0.5, c + u * Lx * 0.5 + n * Dz * 0.5, c - u * Lx * 0.5 + n * Dz * 0.5])
	if is_nan(y):
		y = -INF
		for q in poly: y = maxf(y, L.terrain(q.x, q.y))
		y += 0.2
	Fyrisstad._walls(B, poly, y - 1.2, y + wh, wall)
	var f := [c, u, n, Lx, Dz]
	if pitch > 0.0: Fyrisstad._roof(B, f, y + wh, Dz * pitch, 0.35, 0.0, City.finish(roof, "roof") if roof.a > 0.97 else roof, wall)
	else: Fyrisstad._flat(B, poly, y + wh, roof, wall.darkened(0.1))
	Fyrisstad._solid(col, f, y - 1.0, y + wh + Dz * pitch * 0.6)
	return y

func _windows_on(a: Vector2, b: Vector2, out: Vector2, y: float, n: int, w: float, h: float, frame: Color, lit := 0.4) -> void:
	for k in n:
		var m := a.lerp(b, (k + 0.5) / n) + out * 0.06
		var d := (b - a).normalized()
		A.P.face([_v(m - d * (w * 0.5 + 0.12), y - 0.12), _v(m + d * (w * 0.5 + 0.12), y - 0.12), _v(m + d * (w * 0.5 + 0.12), y + h + 0.12), _v(m - d * (w * 0.5 + 0.12), y + h + 0.12)], Vector3(out.x, 0, out.y), frame)
		var m2 := m + out * 0.02
		A.WIN.face([_v(m2 - d * w * 0.5, y), _v(m2 + d * w * 0.5, y), _v(m2 + d * w * 0.5, y + h), _v(m2 - d * w * 0.5, y + h)], Vector3(out.x, 0, out.y),
			Color(_c(0x2e3a46), lit if absi(hash(Vector2i(int(m.x * 10.0), int(m.y * 10.0)))) % 100 < 45 else 0.0))

## Dannebrog on a white pole (every Dane's garden has one).
func _flag(x: float, z: float, y: float, h := 8.0) -> void:
	A.P.box(x - 0.06, y - 0.3, z - 0.06, x + 0.06, y + h, z + 0.06, _c(0xf2f2ee))
	A.P.box(x - 0.11, y + h, z - 0.11, x + 0.11, y + h + 0.16, z + 0.11, _c(0xd8b030))
	var fx := x + 0.08
	var red := _c(0xc8102e)
	var white := _c(0xf4f4f0)
	A.P.box(fx, y + h - 1.15, z - 0.012, fx + 1.75, y + h - 0.05, z + 0.012, red)
	A.P.box(fx + 0.52, y + h - 1.15, z - 0.02, fx + 0.7, y + h - 0.05, z + 0.02, white)
	A.P.box(fx, y + h - 0.69, z - 0.02, fx + 1.75, y + h - 0.51, z + 0.02, white)
	col.add_circle(x, z, 0.12, y - 1, y + h)

func _cyl(c: Vector3, r: float, h: float, colr: Color, n := 12, B: GeoBuilder = null) -> void:
	Props.cyl(B if B else A.WALL, c, r, h, colr, n)

func _cone(c: Vector3, r: float, h: float, colr: Color, n := 12, B: GeoBuilder = null) -> void:
	if B == null: B = A.WALL
	var tip := c + Vector3(0, h, 0)
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var p0 := c + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var mid := (p0 + p1) * 0.5 - c
		B.face([p0, p1, tip], Vector3(mid.x, r * 0.5, mid.z), colr)

func _dome(c: Vector3, r: float, colr: Color, rings := 6, n := 16, B: GeoBuilder = null) -> void:
	if B == null: B = A.WALL
	for k in rings:
		var t0 := PI * 0.5 * k / rings
		var t1 := PI * 0.5 * (k + 1) / rings
		for s in n:
			var a0 := TAU * s / n
			var a1 := TAU * (s + 1) / n
			var p00 := c + Vector3(cos(a0) * cos(t0), sin(t0), sin(a0) * cos(t0)) * r
			var p01 := c + Vector3(cos(a1) * cos(t0), sin(t0), sin(a1) * cos(t0)) * r
			var p11 := c + Vector3(cos(a1) * cos(t1), sin(t1), sin(a1) * cos(t1)) * r
			var p10 := c + Vector3(cos(a0) * cos(t1), sin(t1), sin(a0) * cos(t1)) * r
			var mid := (p00 + p11) * 0.5 - c
			if k == rings - 1: B.face([p00, p01, p11], mid, colr)
			else: B.face([p00, p01, p11, p10], mid, colr)

## A stepped gable on the end of a wall from a to b (white churches, the old merchants' houses).
func _stepped(a: Vector2, b: Vector2, y: float, h: float, steps: int, colr: Color, th := 0.6) -> void:
	var c := (a + b) * 0.5
	var d := (b - a)
	var L := d.length()
	var u := d / L
	var n := Vector2(-u.y, u.x)
	for k in steps:
		var w := L * 0.5 * (1.0 - float(k) / steps)
		var p0 := c - u * w - n * th * 0.5
		var p1 := c + u * w + n * th * 0.5
		var y0 := y + h * k / steps
		var y1 := y + h * (k + 1) / steps
		A.WALL.box(minf(p0.x, p1.x), y0, minf(p0.y, p1.y), maxf(p0.x, p1.x), y1, maxf(p0.y, p1.y), colr)

# ======================================================================= the features
func _features() -> void:
	var groups := {}
	for f in L.D.features:
		var key := Vector2i(floori(float(f.x) / 600.0), floori(float(f.z) / 600.0))
		if not groups.has(key): groups[key] = []
		groups[key].append(f)
	var counts := {}
	for key in groups:
		A._begin("Land_%d_%d" % [key.x, key.y], Rect2(key.x * 600.0, key.y * 600.0, 600.0, 600.0))
		for f in groups[key]:
			counts[f.k] = counts.get(f.k, 0) + 1
			_feature(f)
		A._end()
		_vis_chunk(A.cur, 4000.0)
	print("  denmark features: ", counts)

func _feature(f: Dictionary) -> void:
	if true:
		if true:
			var p := Vector2(f.x, f.z)
			var yaw: float = f.yaw
			match f.k:
				"farm": _farm(p, yaw, f)
				"church": _church(p, yaw)
				"domkirke": _domkirke(p, yaw, f.get("town", ""))
				"windmill": _mill(p, yaw, f.get("black", false))
				"turbine": _turbine(p, f.get("sea", false))
				"lighthouse": _lighthouse(p, f.get("style", "white"))
				"bunker": _bunker(p, yaw, f.get("tilt", 0.0))
				"summerhouse": _summerhouse(p, yaw, _c(int(f.get("wall", 0x2a2a28))))
				"harbour": _harbour(p, yaw, f.get("name", ""))
				"boathouse": _boathouse(p, yaw)
				"badebro": _badebro(p, yaw)
				"lifeguard": _lifeguard(p)
				"dolmen": _dolmen(p, yaw)
				"ship": _ship(p, yaw, f.get("size", 18.0))
				"kronborg": _kronborg(p)
				"egeskov": _egeskov(p)
				"hammershus": _hammershus(p)
				"roundchurch": _roundchurch(p)
				"buriedchurch": _buriedchurch(p)
				"klodshuset": _klodshuset(p)
				"grenen": _grenen(p)
				"hojerup": _church(p, PI * 0.5, true)
				"vikingships": _vikingships(p)
				"hcandersen": _hcandersen(p)

func _farm(p: Vector2, yaw: float, f: Dictionary) -> void:
	var y: float = L.terrain(p.x, p.y) + 0.2
	var hs := absi(hash(Vector2i(int(p.x), int(p.y))))
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	var wall := _c(int(f.get("wall", 0xf2f0e8)))
	var thatch: bool = f.get("thatch", false)
	var roof := _c(0x8a7a58) if thatch else _c(0xa84a30)
	if f.get("style", "") == "firlaenget":
		# four long wings round a cobbled yard: the house, the stables, the barn, a gate wing
		var W := 32.0
		var Dw := 7.0
		for e in 4:
			var ue: Vector2 = u if e % 2 == 0 else n
			var off: Vector2 = (n if e % 2 == 0 else u) * (W * 0.5 - Dw * 0.5) * (1.0 if e < 2 else -1.0)
			var Lw := W if e % 2 == 0 else W - Dw * 2.0
			var wcol := wall if e == 0 else (wall if hs % 2 == 0 else _c(0xb04030))
			var yaw_e := atan2(ue.y, ue.x)
			if e == 3:
				# the gate wing, in two halves with the gateway between
				for hlf: float in [-1.0, 1.0]:
					_shed(p + off + ue * hlf * (Lw * 0.25 + 1.5), yaw_e, Lw * 0.5 - 3.0, Dw, 3.0, wcol, roof, 0.62 if thatch else 0.5, y)
				continue
			_shed(p + off, yaw_e, Lw, Dw, 3.2 if e == 0 else 3.6, wcol, roof, 0.62 if thatch else 0.5, y)
			if e == 0:
				var on := off.normalized()
				_windows_on(p + off + on * Dw * 0.5 - ue * Lw * 0.42, p + off + on * Dw * 0.5 + ue * Lw * 0.42, on, y + 0.9, 7, 0.9, 1.2, _c(0xf2f2ee))
				_windows_on(p + off - on * Dw * 0.5 - ue * Lw * 0.42, p + off - on * Dw * 0.5 + ue * Lw * 0.42, -on, y + 0.9, 7, 0.9, 1.2, _c(0xf2f2ee))
				# half-timbering on the farmhouse
				if hs % 3 != 0:
					for t in 15:
						var tq: Vector2 = p + off + on * (Dw * 0.5 + 0.03) + ue * (-Lw * 0.5 + 1.0 + t * (Lw - 2.0) / 14.0)
						A.P.box(tq.x - 0.08, y, tq.y - 0.08, tq.x + 0.08, y + 3.2, tq.y + 0.08, _c(0x3a2a20))
		A.DEC.face([_v(p - u * 9 - n * 9, y + 0.05), _v(p + u * 9 - n * 9, y + 0.05), _v(p + u * 9 + n * 9, y + 0.05), _v(p - u * 9 + n * 9, y + 0.05)], Vector3.UP, City.finish(_c(0x8a8478), "slabs"))
		_flag(p.x + u.x * 22.0, p.y + u.y * 22.0, L.terrain(p.x + u.x * 22.0, p.y + u.y * 22.0))
	else:
		# a modern farm: the brick house, a big steel barn, silos, the bales
		var hp := p + u * 16.0
		_shed(hp, yaw, 14.0, 9.0, 3.0, _c(0xa85a40) if hs % 2 else _c(0xd8c078), _c(0xa84a30) if hs % 3 else _c(0x3a3d40), 0.5)
		_windows_on(hp - n * 4.55 - u * 5.5, hp - n * 4.55 + u * 5.5, -n, L.terrain(hp.x, hp.y) + 1.0, 4, 1.2, 1.2, _c(0xf2f2ee))
		var bp := p - u * 8.0
		var bc := _c(0x5a6a5a) if hs % 2 else _c(0x8a8e92)
		_shed(bp, yaw, 38.0, 18.0, 6.0, bc, bc.darkened(0.25), 0.18)
		for k in 2:
			var sq: Vector2 = bp + n * 14.0 + u * (k * 6.0 - 3.0)
			_cyl(Vector3(sq.x, L.terrain(sq.x, sq.y) - 0.3, sq.y), 2.6, 14.0, _c(0xb8bcc0), 12)
			_cone(Vector3(sq.x, L.terrain(sq.x, sq.y) + 13.7, sq.y), 2.7, 1.8, _c(0x9a9ea2), 12)
			col.add_circle(sq.x, sq.y, 2.6, L.terrain(sq.x, sq.y) - 1, L.terrain(sq.x, sq.y) + 15)
		Props.bales(A.P, p + n * 20.0 - u * 10.0, p + n * 20.0 + u * 6.0, Callable(L, "terrain"), hs)
		_flag(hp.x + n.x * 9.0, hp.y + n.y * 9.0, L.terrain(hp.x + n.x * 9.0, hp.y + n.y * 9.0))

## A white village church: the nave under red tiles, the west tower with stepped gables.
func _church(p: Vector2, yaw: float, cliff := false) -> void:
	var y: float = L.terrain(p.x, p.y) + 0.2
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	var white := _c(0xf4f2ec)
	var roof := _c(0xa84a30)
	_shed(p, yaw, 20.0, 9.0, 6.0, white, roof, 0.75, y)
	if not cliff: _shed(p + u * 12.5, yaw, 6.0, 7.0, 5.0, white, roof, 0.7, y)
	var t := p - u * 12.5
	var tw := 3.6
	var tpoly := PackedVector2Array([t - u * tw - n * tw, t + u * tw - n * tw, t + u * tw + n * tw, t - u * tw + n * tw])
	Fyrisstad._walls(A.WALL, tpoly, y - 1.0, y + 16.0, white)
	# the saddle roof between two stepped gables (to the sides)
	Fyrisstad._roof(A.WALL, [t, n, u, tw * 2.0, tw * 2.0], y + 16.0, 4.6, 0.05, 0.0, City.finish(roof, "roof"), white)
	for e: float in [-1.0, 1.0]:
		_stepped(t - n * tw * e - u * tw, t - n * tw * e + u * tw, y + 16.0, 5.2, 5, white, 0.5)
	# arched windows (tall narrow), the bell openings
	for e: float in [-1.0, 1.0]:
		_windows_on(p + n * 4.55 * e - u * 7.0, p + n * 4.55 * e + u * 7.0, n * e, y + 2.0, 4, 0.9, 2.4, white, 0.25)
	for d: Vector2 in [u, -u, n, -n]:
		var q: Vector2 = t + d * (tw + 0.04)
		var s := Vector2(-d.y, d.x)
		A.P.face([_v(q - s * 0.4, y + 12.5), _v(q + s * 0.4, y + 12.5), _v(q + s * 0.4, y + 14.2), _v(q - s * 0.4, y + 14.2)], Vector3(d.x, 0, d.y), _c(0x2a2a2c))
	Fyrisstad._solid(col, [t, u, n, tw * 2.0, tw * 2.0], y - 1.0, y + 21.0)
	# the churchyard wall and a few gravestones
	var R2 := 16.0
	for k in 24:
		var a0 := TAU * k / 24.0
		var q0 := p + Vector2(cos(a0), sin(a0)) * Vector2(R2 * 1.5, R2)
		if k % 6 == 0: continue
		var q1 := p + Vector2(cos(a0 + TAU / 24.0), sin(a0 + TAU / 24.0)) * Vector2(R2 * 1.5, R2)
		Props.bar(A.P, _v(q0, L.terrain(q0.x, q0.y) + 0.5), _v(q1, L.terrain(q1.x, q1.y) + 0.5), 0.35, _c(0xe8e6e0))
	for k in 10:
		var hsh := absi(hash(Vector3i(int(p.x), int(p.y), k)))
		var gq := p + n * (6.5 + float(hsh % 5)) * (1.0 if k % 2 else -1.0) + u * (float(hsh % 17) - 8.0)
		var gy: float = L.terrain(gq.x, gq.y)
		A.P.box(gq.x - 0.3, gy - 0.2, gq.y - 0.08, gq.x + 0.3, gy + 0.8, gq.y + 0.08, _c(0x6a6a68) if hsh % 3 else _c(0x9a9890))
	L.places.append(["Kirke", p.x, p.y, 24.0, "Danmark"])

func _domkirke(p: Vector2, yaw: float, town: String) -> void:
	var y: float = L.terrain(p.x, p.y) + 0.2
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	var brick := City.finish(_c(0x9a3b2b), "brick")
	var roof := _c(0x34383a) if town != "Roskilde" else _c(0x5f9a84)
	_shed(p, yaw, 38.0, 13.0, 16.0, brick, roof, 0.6, y)
	_shed(p + u * 6.0, yaw + PI * 0.5, 24.0, 10.0, 14.0, brick, roof, 0.6, y)
	for e: float in [-1.0, 1.0]:
		_windows_on(p + n * 6.55 * e - u * 15.0, p + n * 6.55 * e + u * 15.0, n * e, y + 4.0, 6, 1.6, 7.0, _c(0xb8b0a0), 0.3)
	var twin := town == "Roskilde" or town == "Ribe"
	for e: float in ([-1.0, 1.0] if twin else [0.0]):
		var t := p - u * 22.0 + n * e * 4.5
		var tw := 3.4
		var tpoly := PackedVector2Array([t - u * tw - n * tw, t + u * tw - n * tw, t + u * tw + n * tw, t - u * tw + n * tw])
		Fyrisstad._walls(A.WALL, tpoly, y - 1.0, y + 30.0, brick)
		Fyrisstad._spire(A.WALL, t, y + 30.0, tw * 1.05, 22.0, _c(0x5f9a84))
		col.add_box(t.x - tw, t.y - tw, t.x + tw, t.y + tw, y - 1.0, y + 40.0)
	L.places.append(["%s Domkirke" % town if town != "" else "Domkirke", p.x, p.y, 40.0, town])

func _mill(p: Vector2, yaw: float, black: bool) -> void:
	var y: float = L.terrain(p.x, p.y)
	var body := _c(0x2a2a2c) if black else _c(0xf2f0ea)
	for k in 6:
		var r := 3.4 - k * 0.32
		_cyl(Vector3(p.x, y + k * 2.2 - (1.0 if k == 0 else 0.0), p.y), r, 2.3 + (1.0 if k == 0 else 0.0), body, 8)
	# the gallery round the waist, the cap
	Props.ring(A.P, Vector3(p.x, y + 4.6, p.y), Vector3(1, 0, 0), Vector3(0, 0, 1), 3.6, 0.08, _c(0xf2f0ea) if black else _c(0x4a3a2c), 16)
	_dome(Vector3(p.x, y + 13.2, p.y), 2.1, _c(0x3a3b3d) if not black else _c(0x6a4a38), 4, 10)
	var hub := Node3D.new()
	var f := Vector2(cos(yaw), sin(yaw))
	hub.position = Vector3(p.x + f.x * 2.3, y + 13.6, p.y + f.y * 2.3)
	hub.rotation.y = -yaw + PI * 0.5
	A.cur.add_child(hub)
	var sail := StandardMaterial3D.new()
	sail.albedo_color = City.hexc(0xe8e2d4) if not black else City.hexc(0xd8d0c0)
	sail.roughness = 0.9
	var B := GeoBuilder.new()
	for k in 4:
		var a := k * PI / 2
		var d := Vector3(cos(a), sin(a), 0)
		var s := Vector3(-sin(a), cos(a), 0)
		B.box(-0.1, -0.1, -0.06, 0.1, 0.1, 0.06, Color.WHITE)
		B.face([d * 0.8 - s * 0.1, d * 7.2 - s * 0.1, d * 7.2 + s * 0.1, d * 0.8 + s * 0.1], Vector3(0, 0, 1), Color.WHITE)
		B.face([d * 1.6 + s * 0.1, d * 7.0 + s * 0.1, d * 7.0 + s * 1.3, d * 1.6 + s * 1.3], Vector3(0, 0, 1), Color.WHITE)
		B.face([d * 1.6 + s * 0.1, d * 7.0 + s * 0.1, d * 7.0 + s * 1.3, d * 1.6 + s * 1.3], Vector3(0, 0, -1), Color(0.85, 0.85, 0.82))
	var mi := MeshInstance3D.new()
	mi.mesh = B.to_mesh()
	mi.material_override = sail
	hub.add_child(mi)
	City.vis(mi, 2500.0)
	spinners.append([hub, Vector3(0, 0, 1), 0.45])
	col.add_circle(p.x, p.y, 3.4, y - 1, y + 14)
	L.places.append(["Mølle", p.x, p.y, 18.0, "Danmark"])

## A wind turbine: the tower and nacelle in the area's mesh, one shared rotor mesh spinning.
func _turbine(p: Vector2, sea: bool) -> void:
	var y: float = City.WATER_Y - 3.0 if sea else L.terrain(p.x, p.y) - 0.5
	var white := _c(0xeceeee)
	if sea:
		_cyl(Vector3(p.x, y - 6.0, p.y), 2.6, 9.0 + 3.0, _c(0xe8c020), 12)
		A.P.box(p.x - 3.0, City.WATER_Y + 4.5, p.y - 3.0, p.x + 3.0, City.WATER_Y + 5.0, p.y + 3.0, _c(0x9a9ea2))
		y = City.WATER_Y + 5.0
	for k in 6:
		var r0 := 1.9 - k * 0.2
		_cyl(Vector3(p.x, y + k * 12.0, p.y), r0, 12.2, white, 10, A.P)
	A.P.box(p.x - 1.6, y + 72.0, p.y - 4.5, p.x + 1.6, y + 75.0, p.y + 2.0, white)
	var hub := Node3D.new()
	hub.position = Vector3(p.x, y + 73.5, p.y + 2.3)
	A.cur.add_child(hub)
	var mi := MeshInstance3D.new()
	mi.mesh = rotor_mesh
	mi.material_override = rotor_mat
	hub.add_child(mi)
	City.vis(mi, 5000.0)
	spinners.append([hub, Vector3(0, 0, 1), 0.8 + float(absi(hash(Vector2i(int(p.x), int(p.y)))) % 40) / 100.0])
	var light := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.4; lm.height = 0.8; lm.radial_segments = 6; lm.rings = 3
	light.mesh = lm
	light.material_override = red_mat
	light.position = Vector3(p.x, y + 75.6, p.y)
	light.visible = false
	A.cur.add_child(light)
	L.red_lights.append(light)
	col.add_circle(p.x, p.y, 2.0, y - 10, y + 76)

func _lighthouse(p: Vector2, style: String) -> void:
	var y: float = L.terrain(p.x, p.y) - 0.3
	var h := 20.0
	var body := _c(0xf2f2ee)
	var r := 2.6
	match style:
		"skagen": h = 44.0; body = _c(0x9a948a); r = 4.0
		"red": h = 24.0; body = City.finish(_c(0xa84a38), "brick"); r = 3.0
		"rubjerg": h = 22.0; r = 2.8
		"square": h = 34.0; r = 3.0
		"small": h = 9.0; r = 1.4
	if style == "square" or style == "rubjerg":
		A.WALL.box(p.x - r, y, p.y - r, p.x + r, y + h, p.y + r, body)
	else:
		_cyl(Vector3(p.x, y, p.y), r, h, body, 16)
	if style == "small" or style == "white":
		_cyl(Vector3(p.x, y + h - 2.5, p.y), r + 0.05, 2.0, _c(0xc8302a), 16)
	# the gallery, the lantern, the cap
	_cyl(Vector3(p.x, y + h, p.y), r + 0.9, 0.3, _c(0x3a3d40), 16)
	A.WIN.box(p.x - r * 0.6, y + h + 0.3, p.y - r * 0.6, p.x + r * 0.6, y + h + 2.6, p.y + r * 0.6, Color(_c(0xfff0c0), 1.0))
	_dome(Vector3(p.x, y + h + 2.6, p.y), r * 0.75, _c(0x2a2c2e) if style != "white" else _c(0xc8302a), 3, 12)
	col.add_circle(p.x, p.y, r, y - 1, y + h + 4)
	if style == "skagen":
		_shed(p + Vector2(10, 0), 0.0, 14.0, 7.0, 3.2, _c(0xf0c43c), _c(0xa84a30), 0.6)

func _bunker(p: Vector2, yaw: float, tilt: float) -> void:
	var y: float = L.terrain(p.x, p.y) - 1.1
	var con := City.finish(_c(0x8a8680), "stone")
	_obox(A.P, Vector3(p.x, y, p.y), yaw, 3.4, 2.8, 2.8, con, tilt)
	var f := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-f.y, f.x)
	# the embrasure facing the sea, dark
	var q := p + n * 2.85
	A.P.face([_v(q - f * 1.4, y + 1.5), _v(q + f * 1.4, y + 1.5), _v(q + f * 1.4, y + 2.0), _v(q - f * 1.4, y + 2.0)], Vector3(n.x, 0, n.y), _c(0x1a1a1c))
	col.add_circle(p.x, p.y, 3.2, y, y + 2.8)

## A summer house: low, dark-stained boards, white window frames, a black or turf roof, a deck
## out front and (often) a flagpole. Kept simple: there are over a hundred of them.
func _summerhouse(p: Vector2, yaw: float, wall: Color) -> void:
	var hs := absi(hash(Vector2i(int(p.x), int(p.y))))
	var q := snappedf(yaw, PI * 0.5)
	var u := Vector2(cos(q), sin(q))
	var n := Vector2(-u.y, u.x)
	var Lh := 9.0 + float(hs % 4)
	var Dz := 6.5
	var roof := _c(0x5a7a3a) if hs % 3 == 0 and wall.r < 0.3 else _c(0x2b2d30)
	var y := _shed(p, q, Lh, Dz, 2.7, City.finish(wall, "boards"), roof, 0.42)
	var white := _c(0xf2f2ee)
	_windows_on(p - n * (Dz * 0.5) - u * Lh * 0.38, p - n * (Dz * 0.5) + u * Lh * 0.38, -n, y + 0.8, 3, 1.1, 1.2, white, 0.45)
	_windows_on(p + n * (Dz * 0.5) - u * Lh * 0.3, p + n * (Dz * 0.5) + u * Lh * 0.3, n, y + 0.8, 2, 0.9, 1.0, white, 0.35)
	# the deck, a garden chair or two
	var t := p - n * (Dz * 0.5 + 2.0)
	var x0 := minf(t.x - u.x * Lh * 0.4 - n.x * 2.0, t.x + u.x * Lh * 0.4 + n.x * 2.0)
	var x1 := maxf(t.x - u.x * Lh * 0.4 - n.x * 2.0, t.x + u.x * Lh * 0.4 + n.x * 2.0)
	var z0 := minf(t.y - u.y * Lh * 0.4 - n.y * 2.0, t.y + u.y * Lh * 0.4 + n.y * 2.0)
	var z1 := maxf(t.y - u.y * Lh * 0.4 - n.y * 2.0, t.y + u.y * Lh * 0.4 + n.y * 2.0)
	A.P.box(x0, y - 0.5, z0, x1, y, z1, City.finish(_c(0x8a6a4a), "planks"))
	if hs % 3 == 0: Props.seat(Vector3(t.x, y, t.y), atan2(-n.x, -n.y), 0)
	if hs % 2 == 0:
		var fq := p - n * (Dz * 0.5 + 6.0) + u * (Lh * 0.5 + 2.0)
		_flag(fq.x, fq.y, L.terrain(fq.x, fq.y), 7.0)

func _harbour(p: Vector2, yaw: float, name: String) -> void:
	# a stone pier straight out to sea (square to the map, so it's a deck you can stand on)
	var d := Vector2(cos(yaw), sin(yaw))
	var ax := Vector2(signf(d.x), 0) if absf(d.x) > absf(d.y) else Vector2(0, signf(d.y))
	var Lp := 55.0
	var a := p - ax * 6.0
	var b := p + ax * Lp
	var n := Vector2(-ax.y, ax.x)
	var x0 := minf(a.x, b.x) - absf(n.x) * 4.0
	var x1 := maxf(a.x, b.x) + absf(n.x) * 4.0
	var z0 := minf(a.y, b.y) - absf(n.y) * 4.0
	var z1 := maxf(a.y, b.y) + absf(n.y) * 4.0
	A.P.box(x0, City.WATER_Y - 5.0, z0, x1, 1.3, z1, City.finish(_c(0x8a8680), "stone"))
	L.decks.append([x0, z0, x1, z1, 1.3])
	var rr := Props.R.new(absi(hash(Vector2i(int(p.x), int(p.y)))))
	for k in 6:
		var q := p + ax * (12.0 + k * 7.0) + n * 7.5 * (1.0 if k % 2 else -1.0)
		Props.boat(A.P, Vector3(q.x, City.WATER_Y + 0.05, q.y), Vector3(ax.x, 0, ax.y), rr, k % 3 == 0)
	for k in 7:
		var q := p + ax * (4.0 + k * 8.0) + n * 3.7
		A.P.box(q.x - 0.2, 1.3, q.y - 0.2, q.x + 0.2, 1.9, q.y + 0.2, _c(0x2a2a2c))
	# a red harbour shed and a fish house at the root of the pier
	_shed(p - ax * 14.0 + n * 12.0, atan2(ax.y, ax.x), 14.0, 8.0, 4.0, _c(0xa8302a), _c(0x2b2d30), 0.55)
	_shed(p - ax * 14.0 - n * 12.0, atan2(ax.y, ax.x), 10.0, 7.0, 3.6, _c(0xf0c43c) if name.begins_with("Skagen") else _c(0xf2f0ea), _c(0xa84a30), 0.55)
	Props.lifebuoy(A.P, Vector3(p.x + n.x * 3.4, 1.3, p.y + n.y * 3.4), atan2(n.x, n.y))
	_flag(p.x - ax.x * 4.0 + n.x * 4.5, p.y - ax.y * 4.0 + n.y * 4.5, 1.3)

func _boathouse(p: Vector2, yaw: float) -> void:
	var y := maxf(L.terrain(p.x, p.y), City.WATER_Y + 0.6)
	var red := City.finish(_c(0xa02a22), "boards")
	_shed(p, yaw, 6.0, 4.5, 2.6, red, _c(0x2b2d30), 0.7, y)
	var d := Vector2(cos(yaw), sin(yaw))
	var q := p + d * 3.05
	var n := Vector2(-d.y, d.x)
	A.P.face([_v(q - n * 1.3, y), _v(q + n * 1.3, y), _v(q + n * 1.3, y + 2.2), _v(q - n * 1.3, y + 2.2)], Vector3(d.x, 0, d.y), _c(0xf2f0ea))
	A.P.face([_v(q - n * 1.1 + d * 0.02, y), _v(q + n * 1.1 + d * 0.02, y), _v(q + n * 1.1 + d * 0.02, y + 2.0), _v(q - n * 1.1 + d * 0.02, y + 2.0)], Vector3(d.x, 0, d.y), red.darkened(0.2))

func _badebro(p: Vector2, yaw: float) -> void:
	var d := Vector2(cos(yaw), sin(yaw))
	var ax := Vector2(signf(d.x), 0) if absf(d.x) > absf(d.y) else Vector2(0, signf(d.y))
	var n := Vector2(-ax.y, ax.x)
	var Lj := 48.0
	var a := p - ax * 4.0
	var b := p + ax * Lj
	var y := City.WATER_Y + 1.7
	var wood := City.finish(_c(0x9a7a5a), "planks")
	var x0 := minf(a.x, b.x) - absf(n.x) * 0.9
	var x1 := maxf(a.x, b.x) + absf(n.x) * 0.9
	var z0 := minf(a.y, b.y) - absf(n.y) * 0.9
	var z1 := maxf(a.y, b.y) + absf(n.y) * 0.9
	A.P.box(x0, y - 0.2, z0, x1, y, z1, wood)
	L.decks.append([x0, z0, x1, z1, y])
	for k in int(Lj / 4.0):
		for e: float in [-1.0, 1.0]:
			var q := p + ax * (k * 4.0) + n * 0.8 * e
			A.P.box(q.x - 0.1, City.WATER_Y - 3.0, q.y - 0.1, q.x + 0.1, y - 0.2, q.y + 0.1, _c(0x5a4a3a))
	# the platform at the end, a ladder, a bench
	var e2 := b + ax * 2.5
	A.P.box(e2.x - 3.0, y - 0.2, e2.y - 3.0, e2.x + 3.0, y, e2.y + 3.0, wood)
	L.decks.append([e2.x - 3.0, e2.y - 3.0, e2.x + 3.0, e2.y + 3.0, y])
	Props.bench(A.P, Vector3(e2.x, y, e2.y), atan2(ax.x, ax.y))
	Props.seat(Vector3(e2.x + n.x * 1.5, y, e2.y + n.y * 1.5), atan2(ax.x, ax.y), 1)
	Props.seat(Vector3(e2.x - n.x * 1.0, y, e2.y - n.y * 1.0), atan2(-ax.x, -ax.y), 0)

func _lifeguard(p: Vector2) -> void:
	var y: float = L.terrain(p.x, p.y)
	var wood := _c(0xe8e2d4)
	for e in 4:
		var q := p + Vector2(1.0 if e % 2 else -1.0, 1.0 if e < 2 else -1.0) * 1.1
		A.P.box(q.x - 0.1, y - 0.4, q.y - 0.1, q.x + 0.1, y + 3.4, q.y + 0.1, wood)
	A.WALL.box(p.x - 1.5, y + 3.4, p.y - 1.5, p.x + 1.5, y + 5.6, p.y + 1.5, _c(0xf2f2ee))
	A.WALL.pyramid(p.x, p.y, 1.8, y + 5.6, 1.0, _c(0xc8302a))
	A.P.box(p.x - 0.04, y + 6.4, p.y - 0.04, p.x + 0.04, y + 9.0, p.y + 0.04, _c(0xf2f2ee))
	A.P.box(p.x + 0.05, y + 8.2, p.y - 0.01, p.x + 1.2, y + 8.9, p.y + 0.01, _c(0x2a8a3a))
	col.add_circle(p.x, p.y, 1.5, y, y + 6)
	var rr := Props.R.new(absi(hash(Vector2i(int(p.x), int(p.y)))))
	for k in 14:
		var q := p + Vector2(rr.f() * 70.0 - 35.0, rr.f() * 70.0 - 35.0)
		var qs: float = L.sd(q.x, q.y)
		if qs < 4.0 or qs > 30.0: continue
		var qy: float = L.terrain(q.x, q.y)
		Props.beach_spot(A.P, Vector3(q.x, qy, q.y), rr)
		Props.seat(Vector3(q.x + 0.9, qy, q.y), rr.f() * TAU, 0)

func _dolmen(p: Vector2, yaw: float) -> void:
	var y: float = L.terrain(p.x, p.y)
	var stone := City.finish(_c(0x7a7670), "rock")
	var u := Vector2(cos(yaw), sin(yaw))
	var n := Vector2(-u.y, u.x)
	for e in 4:
		var q := p + u * (1.2 if e % 2 else -1.2) + n * (0.9 if e < 2 else -0.9)
		_obox(A.P, Vector3(q.x, y - 0.3, q.y), yaw + e * 0.3, 0.45, 0.35, 1.7, stone)
	_obox(A.P, Vector3(p.x, y + 1.35, p.y), yaw, 2.2, 1.6, 0.7, stone, 0.08)
	col.add_circle(p.x, p.y, 2.0, y, y + 2.1)
	L.places.append(["Dysse", p.x, p.y, 15.0, "Danmark"])

## An old wooden sailing ship moored in Nyhavn: a dark hull, a deckhouse, two masts with yards.
func _ship(p: Vector2, yaw: float, size: float) -> void:
	var f := Vector3(cos(yaw), 0, sin(yaw))
	var hs := absi(hash(Vector2i(int(p.x), int(p.y))))
	var cols := [[0x1e1e20, 0xa82a22], [0x2a4a2a, 0xe8e0c8], [0x5a3a22, 0xe8c040], [0x1a2a4a, 0xf2f0e8], [0x6a1a1a, 0x1e1e20]]
	var cc: Array = cols[hs % cols.size()]
	var hull := Boat.hull_mesh(size, size * 0.24, 2.4, City.hexc(cc[0]), City.hexc(cc[1]), City.hexc(0x9a7a5a), true)
	var mi := MeshInstance3D.new()
	mi.mesh = hull
	mi.material_override = _vcol()
	mi.position = Vector3(p.x, City.WATER_Y + 0.4, p.y)
	mi.rotation.y = -yaw + PI * 0.5
	A.cur.add_child(mi)
	City.vis(mi, 900.0)
	var base := Vector3(p.x, City.WATER_Y + 2.4, p.y)
	var masts := [0.25, -0.15] if size > 16.0 else [0.1]
	for mk in masts:
		var mp: Vector3 = base + f * size * float(mk)
		var mh := size * 0.95
		Props.bar(A.P, mp, mp + Vector3(0, mh, 0), 0.14, _c(0x6a4a2a))
		for yk in 3:
			var yy := mh * (0.45 + yk * 0.22)
			var s := Vector3(-f.z, 0, f.x) * (size * 0.18 * (1.0 - yk * 0.2))
			Props.bar(A.P, mp + Vector3(0, yy, 0) - s, mp + Vector3(0, yy, 0) + s, 0.06, _c(0x5a3a1a))
		Props.bar(A.P, mp + Vector3(0, mh, 0), base + f * size * 0.55, 0.02, _c(0x2a2a2a))
		Props.bar(A.P, mp + Vector3(0, mh, 0), base - f * size * 0.5, 0.02, _c(0x2a2a2a))
	A.P.box(base.x - 1.2, base.y, base.z - 1.2, base.x + 1.2, base.y + 1.6, base.z + 1.2, _c(0x8a6a4a))

func _kronborg(p: Vector2) -> void:
	var y: float = L.terrain(p.x, p.y) + 0.2
	var sand := City.finish(_c(0xc8b89a), "stone")
	var copper := _c(0x5f9a84)
	var S := 26.0
	# the bastions: a low grassy rampart ring, then the castle round its courtyard
	for k in 8:
		var a0 := TAU * k / 8.0 + 0.39
		var a1 := TAU * (k + 1) / 8.0 + 0.39
		var q0 := p + Vector2(cos(a0), sin(a0)) * 52.0
		var q1 := p + Vector2(cos(a1), sin(a1)) * 52.0
		Props.bar(A.P, _v(q0, y + 1.5), _v(q1, y + 1.5), 2.2, City.finish(_c(0x6a8a4a), "rock"))
	for e in 4:
		var d := Vector2(1, 0).rotated(e * PI * 0.5)
		var nn := Vector2(-d.y, d.x)
		var c := p + d * (S - 5.0)
		_shed(c, atan2(nn.y, nn.x), S * 2.0, 10.0, 16.0, sand, copper, 0.55, y)
		_windows_on(c + d * 5.05 - nn * S * 0.85, c + d * 5.05 + nn * S * 0.85, d, y + 3.0, 10, 1.2, 2.2, _c(0xe8e0d0), 0.2)
		_windows_on(c + d * 5.05 - nn * S * 0.85, c + d * 5.05 + nn * S * 0.85, d, y + 9.0, 10, 1.2, 2.2, _c(0xe8e0d0), 0.2)
		var t := p + d * S + nn * S
		_cyl(Vector3(t.x, y - 1.0, t.y), 5.0, 26.0, sand, 8)
		_cone(Vector3(t.x, y + 25.0, t.y), 5.2, 6.0, copper, 8)
		_cyl(Vector3(t.x, y + 31.0, t.y), 1.8, 4.0, copper, 8)
		_cone(Vector3(t.x, y + 35.0, t.y), 1.9, 9.0 + (8.0 if e == 0 else 0.0), copper, 8)
		col.add_circle(t.x, t.y, 5.0, y - 1, y + 30)
	L.places.append(["Kronborg", p.x, p.y, 70.0, "Helsingør"])
	_flag(p.x + 40.0, p.y, y, 12.0)

func _egeskov(p: Vector2) -> void:
	var lake: Dictionary = L.lake_at(p.x, p.y)
	var wl: float = lake.level - 0.25 if not lake.is_empty() else L.terrain(p.x, p.y)
	var brick := City.finish(_c(0xa84a38), "brick")
	var roof := _c(0x34383a)
	var copper := _c(0x5f9a84)
	for e: float in [-1.0, 1.0]:
		var c := p + Vector2(0, 5.5 * e)
		_shed(c, 0.0, 30.0, 10.0, 14.0, brick, roof, 0.7, wl + 0.2)
		_windows_on(c + Vector2(-13, 5.05 * e), c + Vector2(13, 5.05 * e), Vector2(0, e), wl + 3.0, 7, 1.1, 2.0, _c(0xf2f0ea), 0.25)
		_windows_on(c + Vector2(-13, 5.05 * e), c + Vector2(13, 5.05 * e), Vector2(0, e), wl + 8.0, 7, 1.1, 2.0, _c(0xf2f0ea), 0.25)
		for sx: float in [-1.0, 1.0]:
			var t := c + Vector2(15.5 * sx, 4.5 * e)
			_cyl(Vector3(t.x, wl - 2.0, t.y), 3.0, 20.0, brick, 8)
			_cone(Vector3(t.x, wl + 18.0, t.y), 3.2, 9.0, copper, 8)
			col.add_circle(t.x, t.y, 3.0, wl - 2, wl + 20)
	# the bridge to the shore
	var b0 := p + Vector2(15.0, 0)
	var b1 := p + Vector2(58.0, 0)
	A.P.box(b0.x, wl + 0.2, b0.y - 2.0, b1.x, wl + 0.8, b1.y + 2.0, City.finish(_c(0x8a8680), "stone"))
	L.decks.append([b0.x, b0.y - 2.0, b1.x, b1.y + 2.0, wl + 0.8])
	L.decks.append([p.x - 15.0, p.y - 10.5, p.x + 15.0, p.y + 10.5, wl + 0.4])
	L.places.append(["Egeskov Slot", p.x, p.y, 60.0, "Fyn"])

func _hammershus(p: Vector2) -> void:
	var y: float = L.terrain(p.x, p.y)
	var stone := City.finish(_c(0x8a8478), "rock")
	var rr := Props.R.new(77)
	# broken curtain walls round the hilltop, the tall ruined keep
	for k in 14:
		var a0 := TAU * k / 14.0
		var a1 := TAU * (k + 0.8) / 14.0
		var q0 := p + Vector2(cos(a0) * 42.0, sin(a0) * 28.0)
		var q1 := p + Vector2(cos(a1) * 42.0, sin(a1) * 28.0)
		var hh := 3.0 + rr.f() * 6.0
		var yq: float = minf(L.terrain(q0.x, q0.y), L.terrain(q1.x, q1.y))
		Props.bar(A.P, _v(q0, yq + hh * 0.5), _v(q1, yq + hh * 0.5), hh * 0.5, stone)
	var t := p + Vector2(-8, -4)
	for e in 4:
		var d := Vector2(1, 0).rotated(e * PI * 0.5)
		var nn := Vector2(-d.y, d.x)
		var c := t + d * 6.0
		var hh := 20.0 - e * 3.5
		A.WALL.box(minf((c - nn * 6).x, (c + nn * 6 + d * 1.6).x), y - 1, minf((c - nn * 6).y, (c + nn * 6 + d * 1.6).y),
			maxf((c - nn * 6).x, (c + nn * 6 + d * 1.6).x), y + hh, maxf((c - nn * 6).y, (c + nn * 6 + d * 1.6).y), stone)
		for wk in 3:
			var wq := c + d * 1.65 + nn * (wk - 1) * 3.0
			A.P.face([_v(wq - nn * 0.5, y + 9 + wk), _v(wq + nn * 0.5, y + 9 + wk), _v(wq + nn * 0.5, y + 11.5 + wk), _v(wq - nn * 0.5, y + 11.5 + wk)], Vector3(d.x, 0, d.y), _c(0x2a2826))
	col.add_box(t.x - 8, t.y - 8, t.x + 8, t.y + 8, y - 1, y + 20)
	L.places.append(["Hammershus", p.x, p.y, 60.0, "Bornholm"])

func _roundchurch(p: Vector2) -> void:
	var y: float = L.terrain(p.x, p.y)
	var white := _c(0xf2f0ea)
	_cyl(Vector3(p.x, y - 1.0, p.y), 10.0, 11.0, white, 20)
	_cone(Vector3(p.x, y + 10.0, p.y), 10.6, 8.0, _c(0x3a3a3c), 20)
	for k in 6:
		var a := TAU * k / 6.0
		var q := p + Vector2(cos(a), sin(a)) * 10.0
		_obox(A.P, Vector3(q.x, y - 0.5, q.y), -a, 1.0, 1.6, 7.0, white, 0.0)
	_shed(p + Vector2(15, 0), 0.0, 10.0, 7.0, 6.0, white, _c(0xa84a30), 0.7)
	col.add_circle(p.x, p.y, 10.0, y - 1, y + 18)
	L.places.append(["Østerlars Rundkirke", p.x, p.y, 30.0, "Bornholm"])

func _buriedchurch(p: Vector2) -> void:
	var y: float = L.terrain(p.x, p.y) - 2.0
	var white := _c(0xf4f2ec)
	var tw := 4.0
	var t := p
	var u := Vector2(1, 0)
	var n := Vector2(0, 1)
	var tpoly := PackedVector2Array([t - u * tw - n * tw, t + u * tw - n * tw, t + u * tw + n * tw, t - u * tw + n * tw])
	Fyrisstad._walls(A.WALL, tpoly, y - 1.0, y + 15.0, white)
	Fyrisstad._roof(A.WALL, [t, n, u, tw * 2.0, tw * 2.0], y + 15.0, 4.8, 0.05, 0.0, City.finish(_c(0xa84a30), "roof"), white)
	for e: float in [-1.0, 1.0]:
		_stepped(t - n * tw * e - u * tw, t - n * tw * e + u * tw, y + 15.0, 5.5, 5, white, 0.5)
	# the sand drifted up against it
	Props.boulder(A.P, Vector3(p.x + 8, y - 2.0, p.y + 3), 6.0, 17)
	col.add_box(t.x - tw, t.y - tw, t.x + tw, t.y + tw, y - 1, y + 20)
	L.places.append(["Den Tilsandede Kirke", p.x, p.y, 40.0, "Skagen"])

## A house of stacked toy bricks: white blocks with studs on top, the odd red, yellow, blue and
## green one (no brand: just bricks).
func _klodshuset(p: Vector2) -> void:
	var y: float = L.terrain(p.x, p.y) + 0.1
	var cols := [0xf2f2f0, 0xd8302a, 0xf2c41a, 0x1e5ab4, 0x2a9a3a, 0xf2f2f0, 0xf2f2f0]
	var blocks := [[0, 0, 0, 24, 18, 8], [-6, 4, 8, 12, 10, 7], [8, -4, 8, 10, 12, 7], [-8, -6, 15, 8, 8, 6], [6, 6, 15, 10, 8, 6], [0, 0, 21, 8, 8, 6],
		[14, 10, 0, 8, 8, 5], [-15, -10, 0, 8, 8, 5]]
	for k in blocks.size():
		var bk: Array = blocks[k]
		var cc := _c(cols[k % cols.size()])
		var c := p + Vector2(bk[0], bk[1])
		var by: float = y + float(bk[2])
		var hx: float = float(bk[3]) * 0.5
		var hz: float = float(bk[4]) * 0.5
		A.WALL.box(c.x - hx, by - (1.0 if bk[2] == 0 else 0.0), c.y - hz, c.x + hx, by + float(bk[5]), c.y + hz, cc)
		for sx in int(bk[3] / 4):
			for sz in int(bk[4] / 4):
				_cyl(Vector3(c.x - hx + 2.0 + sx * 4.0, by + float(bk[5]), c.y - hz + 2.0 + sz * 4.0), 1.1, 0.8, cc, 8, A.P)
		col.add_box(c.x - hx, c.y - hz, c.x + hx, c.y + hz, by - 1.0, by + float(bk[5]))
	L.places.append(["Klodshuset", p.x, p.y, 50.0, "Billund"])

func _grenen(p: Vector2) -> void:
	var y: float = maxf(L.terrain(p.x, p.y), City.WATER_Y + 0.3)
	A.P.box(p.x - 0.1, y - 0.4, p.y - 0.1, p.x + 0.1, y + 2.4, p.y + 0.1, _c(0x6a4a2a))
	A._label("GRENEN", Vector3(p.x, y + 2.7, p.y), 0.5, _c(0xf2f0ea), 0.0, 8)
	_flag(p.x + 3.0, p.y + 2.0, y, 6.0)
	L.places.append(["Grenen", p.x, p.y, 60.0, "Skagen"])

func _vikingships(p: Vector2) -> void:
	# the museum by the fjord (a low concrete hall with a glass front), three longships moored
	var y: float = L.terrain(p.x, p.y) + 0.2
	_shed(p, 0.0, 36.0, 16.0, 5.0, _c(0xb8b4aa), _c(0x7a7e82), 0.0)
	var q := p
	for t in 60:
		q = p + Vector2(0, -t * 2.0)
		if L.sd(q.x, q.y) < -6.0: break
	for k in 3:
		var sp := q + Vector2(-16.0 + k * 16.0, -4.0)
		var hull := Boat.hull_mesh(16.0, 3.4, 1.6, City.hexc(0x5a3a22), City.hexc(0x3a2a1a), City.hexc(0x8a6a4a), true)
		var mi := MeshInstance3D.new()
		mi.mesh = hull
		mi.material_override = _vcol()
		mi.position = Vector3(sp.x, City.WATER_Y + 0.3, sp.y)
		mi.rotation.y = PI * 0.5
		A.cur.add_child(mi)
		var base := Vector3(sp.x, City.WATER_Y + 1.6, sp.y)
		# the dragon post at the bow, the mast and the striped sail
		Props.bar(A.P, base + Vector3(7.5, 0, 0), base + Vector3(8.6, 2.6, 0), 0.18, _c(0x5a3a22))
		Props.bar(A.P, base, base + Vector3(0, 10.0, 0), 0.16, _c(0x6a4a2a))
		for s in 6:
			var c2 := _c(0xb82a22) if s % 2 == 0 else _c(0xf2ece0)
			A.P.face([base + Vector3(-0.1, 4.0 + s * 1.0, -2.8), base + Vector3(-0.1, 4.0 + s * 1.0, 2.8), base + Vector3(-0.1, 5.0 + s * 1.0, 2.8), base + Vector3(-0.1, 5.0 + s * 1.0, -2.8)], Vector3(1, 0, 0), c2)
			A.P.face([base + Vector3(-0.12, 4.0 + s * 1.0, -2.8), base + Vector3(-0.12, 5.0 + s * 1.0, -2.8), base + Vector3(-0.12, 5.0 + s * 1.0, 2.8), base + Vector3(-0.12, 4.0 + s * 1.0, 2.8)], Vector3(-1, 0, 0), c2)
	L.places.append(["Vikingeskibsmuseet", p.x, p.y, 50.0, "Roskilde"])

func _hcandersen(p: Vector2) -> void:
	_shed(p, 0.3, 14.0, 7.0, 3.0, _c(0xf0c43c), _c(0xa84a30), 0.62)
	L.places.append(["H.C. Andersens Hus", p.x, p.y, 20.0, "Odense"])

# ======================================================================= Copenhagen's landmarks
func _cph_landmarks() -> void:
	var y: float = L.CPH_Y
	for f in L.D.features:
		var p := Vector2(f.x, f.z)
		match f.k:
			"cityhall": _cityhall(p, y)
			"tivoli": _tivoli(p, y)
			"christiansborg": _christiansborg(p, y)
			"borsen": _borsen(Vector2(-2281, 2645), y)
			"marmorkirken": _marmorkirken(p, y)
			"amalienborg": _amalienborg(p, y)
			"rundetaarn": _rundetaarn(p, y)
			"vorfrelser": _vorfrelser(p, y)
			"kastellet": _kastellet(p, y)
			"opera": _opera(p, y)
			"copenhill": _copenhill(p, y)
			"silo": _silo(p, y)
			"rosenborg": _rosenborg(p, y)
			"harbourbath": _harbourbath(p)
			"trekroner": _trekroner(p)

func _cityhall(p: Vector2, y: float) -> void:
	var brick := City.finish(_c(0xa8483a), "brick")
	var roof := _c(0x3a3d40)
	var c := Vector2(-2389, 2713)
	_shed(c, 0.0, 48.0, 36.0, 20.0, brick, roof, 0.3, y)
	for e: float in [-1.0, 1.0]:
		_windows_on(c + Vector2(-22, 18.05 * e), c + Vector2(22, 18.05 * e), Vector2(0, e), y + 3.0, 11, 1.4, 2.4, _c(0xe8e0d0), 0.35)
		_windows_on(c + Vector2(-22, 18.05 * e), c + Vector2(22, 18.05 * e), Vector2(0, e), y + 9.0, 11, 1.4, 2.4, _c(0xe8e0d0), 0.35)
		_windows_on(c + Vector2(-22, 18.05 * e), c + Vector2(22, 18.05 * e), Vector2(0, e), y + 14.5, 11, 1.4, 2.2, _c(0xe8e0d0), 0.35)
	# the tower at the east corner: brick to 62 m, the copper spire to 105 m
	var t := Vector2(-2369, 2697)
	A.WALL.box(t.x - 4.5, y - 1, t.y - 4.5, t.x + 4.5, y + 62, t.y + 4.5, brick)
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var q := t + d * 4.55
		var s := Vector2(-d.y, d.x)
		A.P.face([_v(q - s * 1.6, y + 50), _v(q + s * 1.6, y + 50), _v(q + s * 1.6, y + 53.2), _v(q - s * 1.6, y + 53.2)], Vector3(d.x, 0, d.y), _c(0xe8dcc0))
		A.P.face([_v(q - s * 1.1 + d * 0.02, y + 50.5), _v(q + s * 1.1 + d * 0.02, y + 50.5), _v(q + s * 1.1 + d * 0.02, y + 52.7), _v(q - s * 1.1 + d * 0.02, y + 52.7)], Vector3(d.x, 0, d.y), _c(0x2a2a2c))
	Fyrisstad._spire(A.WALL, t, y + 62.0, 4.8, 43.0, _c(0x5f9a84))
	col.add_box(t.x - 4.5, t.y - 4.5, t.x + 4.5, t.y + 4.5, y - 1, y + 62)
	_flag(-2400.0, 2690.0, y, 10.0)

func _tivoli(p: Vector2, y: float) -> void:
	var rr := Props.R.new(1843)
	# the main gate on Vesterbrogade: white with a green dome either side of the arch
	var g := Vector2(-2440, 2703)
	A.WALL.box(g.x - 10, y - 1, g.y - 3, g.x - 3, y + 9, g.y + 3, _c(0xf2ece0))
	A.WALL.box(g.x + 3, y - 1, g.y - 3, g.x + 10, y + 9, g.y + 3, _c(0xf2ece0))
	A.WALL.box(g.x - 10, y + 9, g.y - 3, g.x + 10, y + 11, g.y + 3, _c(0xf2ece0))
	for e: float in [-1.0, 1.0]:
		_dome(Vector3(g.x + 6.5 * e, y + 11, g.y), 3.2, _c(0x5f9a84), 4, 12)
	A._label("TIVOLI", Vector3(g.x, y + 10, g.y - 3.1), 1.0, _c(0xd8b030), PI, 10)
	for k in 41:
		var bx := g.x - 10.0 + k * 0.5
		A.WIN.box(bx - 0.08, y + 11.05, g.y - 3.12, bx + 0.08, y + 11.2, g.y - 3.05, Color(_c(0xfff0c0), 1.0))
	for k in 18:
		for e: float in [-10.05, 10.05]:
			A.WIN.box(g.x + e - 0.08, y + k * 0.6, g.y - 3.12, g.x + e + 0.08, y + k * 0.6 + 0.15, g.y - 3.05, Color(_c(0xfff0c0), 1.0))
	# the pagoda by the lake
	var pg := Vector2(-2468, 2790)
	for k in 4:
		var w := 5.0 - k * 0.9
		A.WALL.box(pg.x - w * 0.8, y + k * 3.0 - (1.0 if k == 0 else 0.0), pg.y - w * 0.8, pg.x + w * 0.8, y + k * 3.0 + 2.2, pg.y + w * 0.8, _c(0xb82a22))
		A.WALL.pyramid(pg.x, pg.y, w * 1.1, y + k * 3.0 + 2.2, 1.0, _c(0x2a6a4a))
		var rr2 := w * 1.1
		for e in 16:
			var t := float(e) / 16.0 * 4.0
			var side := int(t)
			var f := t - side
			var corners := [Vector2(-rr2, -rr2), Vector2(rr2, -rr2), Vector2(rr2, rr2), Vector2(-rr2, rr2)]
			var cq: Vector2 = pg + (corners[side] as Vector2).lerp(corners[(side + 1) % 4], f)
			A.WIN.box(cq.x - 0.1, y + k * 3.0 + 2.1, cq.y - 0.1, cq.x + 0.1, y + k * 3.0 + 2.3, cq.y + 0.1, Color(_c(0xffd8a0), 1.0))
	col.add_box(pg.x - 4, pg.y - 4, pg.x + 4, pg.y + 4, y - 1, y + 12)
	# the old wooden roller coaster's mountain and its track
	var mt := Vector2(-2482, 2722)
	Props.boulder(A.P, Vector3(mt.x, y - 2.0, mt.y), 9.0, 31)
	var prev := Vector3.INF
	for k in 41:
		var a := TAU * k / 40.0
		var q := mt + Vector2(cos(a) * 15.0, sin(a) * 10.0)
		var ty := y + 5.0 + 4.0 * sin(a * 2.0)
		var tq := Vector3(q.x, ty, q.y)
		if prev != Vector3.INF:
			Props.bar(A.P, prev, tq, 0.35, _c(0xe8e0d0))
			A.WIN.box(tq.x - 0.1, tq.y + 0.4, tq.z - 0.1, tq.x + 0.1, tq.y + 0.6, tq.z + 0.1, Color(_c(0xfff0c0), 1.0))
		if k % 3 == 0: Props.bar(A.P, Vector3(q.x, y, q.y), tq, 0.15, _c(0x8a6a4a))
		prev = tq
	# the star flyer: a tall mast with the swings turning round its top
	var sf := Vector2(-2445, 2790)
	_cyl(Vector3(sf.x, y - 0.5, sf.y), 1.2, 62.0, _c(0xd8d4cc), 8)
	var hub := Node3D.new()
	hub.position = Vector3(sf.x, y + 52.0, sf.y)
	A.cur.add_child(hub)
	var B := GeoBuilder.new()
	for k in 12:
		var a := TAU * k / 12.0
		var d := Vector3(cos(a), 0, sin(a))
		Props.bar(B, Vector3.ZERO, d * 9.0 + Vector3(0, 1.0, 0), 0.1, Color(0.9, 0.8, 0.3))
		Props.bar(B, d * 9.0 + Vector3(0, 1.0, 0), d * 11.0 - Vector3(0, 4.0, 0), 0.03, Color(0.3, 0.3, 0.3))
		B.box(d.x * 11.0 - 0.4, -4.6, d.z * 11.0 - 0.4, d.x * 11.0 + 0.4, -4.0, d.z * 11.0 + 0.4, Color(0.85, 0.2, 0.2) if k % 2 else Color(0.2, 0.4, 0.85))
	var SB := GeoBuilder.new()
	for k in 24:
		var a := TAU * k / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		for e in 3:
			var q := d * (3.0 + e * 3.0) + Vector3(0, 0.35 + e * 0.33, 0)
			SB.box(q.x - 0.12, q.y - 0.12, q.z - 0.12, q.x + 0.12, q.y + 0.12, q.z + 0.12, Color.WHITE)
	var bmi := MeshInstance3D.new()
	bmi.mesh = SB.to_mesh()
	bmi.material_override = bulb_mat
	hub.add_child(bmi)
	var smi := MeshInstance3D.new()
	smi.mesh = B.to_mesh()
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = true
	sm.vertex_color_is_srgb = true
	smi.material_override = sm
	hub.add_child(smi)
	spinners.append([hub, Vector3.UP, 1.1])
	# a carousel under its striped canopy
	var cr := Vector2(-2412 - 26, 2745)
	_cyl(Vector3(cr.x, y, cr.y), 6.0, 0.6, _c(0xe8d8a0), 16)
	var chub := Node3D.new()
	chub.position = Vector3(cr.x, y + 0.6, cr.y)
	A.cur.add_child(chub)
	var CB2 := GeoBuilder.new()
	for k in 16:
		var a0 := TAU * k / 16.0
		var a1 := TAU * (k + 1) / 16.0
		CB2.face([Vector3(0, 6.0, 0), Vector3(cos(a1) * 6.5, 3.6, sin(a1) * 6.5), Vector3(cos(a0) * 6.5, 3.6, sin(a0) * 6.5)], Vector3.UP, Color(0.85, 0.15, 0.15) if k % 2 else Color(0.95, 0.93, 0.88))
		if k % 2 == 0:
			var hp := Vector3(cos(a0) * 4.5, 0, sin(a0) * 4.5)
			Props.bar(CB2, hp, hp + Vector3(0, 3.6, 0), 0.04, Color(0.9, 0.8, 0.3))
			CB2.box(hp.x - 0.5, 0.8, hp.z - 0.2, hp.x + 0.5, 1.6, hp.z + 0.2, Color(0.95, 0.95, 0.95))
	var CBB := GeoBuilder.new()
	for k in 32:
		var a := TAU * k / 32.0
		var q := Vector3(cos(a) * 6.55, 3.55, sin(a) * 6.55)
		CBB.box(q.x - 0.1, q.y - 0.1, q.z - 0.1, q.x + 0.1, q.y + 0.1, q.z + 0.1, Color.WHITE)
	var cbm := MeshInstance3D.new()
	cbm.mesh = CBB.to_mesh()
	cbm.material_override = bulb_mat
	chub.add_child(cbm)
	var cmi := MeshInstance3D.new()
	cmi.mesh = CB2.to_mesh()
	cmi.material_override = sm
	chub.add_child(cmi)
	spinners.append([chub, Vector3.UP, 0.5])
	col.add_circle(cr.x, cr.y, 6.0, y, y + 6)
	# lights strung over the paths, flower beds, benches
	var G := A.WIN
	for k in 10:
		var a := Vector3(-2496 + rr.f() * 60.0, y + 4.0, 2710 + rr.f() * 85.0)
		var b := a + Vector3(rr.f() * 30.0 - 15.0, 0, rr.f() * 30.0 - 15.0)
		Props.string_lights(A.P, G, a, b, 0.8, k)
		Props.bar(A.P, Vector3(a.x, y, a.z), a, 0.06, _c(0x2a5a3a))
		Props.bar(A.P, Vector3(b.x, y, b.z), b, 0.06, _c(0x2a5a3a))
	for k in 16:
		var q := Vector2(-2495 + rr.f() * 62.0, 2712 + rr.f() * 82.0)
		if absf(q.x + 2455) < 24 and absf(q.y - 2765) < 15: continue
		Props.bench(A.P, Vector3(q.x, y, q.y), rr.f() * TAU)
		Props.seat(Vector3(q.x, y, q.y), rr.f() * TAU, 0)
	L.places.append(["Tivoli", p.x, p.y, 55.0, "København"])

func _christiansborg(p: Vector2, y: float) -> void:
	var stone := City.finish(_c(0xb8b4a8), "stone")
	var copper := _c(0x5f9a84)
	var c := Vector2(-2318, 2645)
	_shed(c + Vector2(0, -18), 0.0, 52.0, 14.0, 20.0, stone, copper, 0.45, y)
	_shed(c + Vector2(0, 18), 0.0, 52.0, 14.0, 20.0, stone, copper, 0.45, y)
	_shed(c + Vector2(-20, 0), PI * 0.5, 22.0, 12.0, 20.0, stone, copper, 0.45, y)
	for e: float in [-1.0, 1.0]:
		var wc := c + Vector2(0, 18 * e + 7.05 * e)
		_windows_on(wc - Vector2(24, 0), wc + Vector2(24, 0), Vector2(0, e), y + 3.0, 12, 1.4, 2.6, _c(0xe8e0d0), 0.3)
		_windows_on(wc - Vector2(24, 0), wc + Vector2(24, 0), Vector2(0, e), y + 9.0, 12, 1.4, 2.6, _c(0xe8e0d0), 0.3)
		_windows_on(wc - Vector2(24, 0), wc + Vector2(24, 0), Vector2(0, e), y + 14.5, 12, 1.4, 2.2, _c(0xe8e0d0), 0.3)
	# the tower over the middle of the front: to 50 m, the crown spire to 90 m
	var t := c + Vector2(4, -18)
	A.WALL.box(t.x - 6, y + 18, t.y - 6, t.x + 6, y + 50, t.y + 6, stone)
	A.WALL.pyramid(t.x, t.y, 6.4, y + 50, 6.0, copper)
	_cyl(Vector3(t.x, y + 56, t.y), 3.0, 6.0, copper, 8)
	_dome(Vector3(t.x, y + 62, t.y), 3.2, copper, 4, 8)
	Fyrisstad._spire(A.WALL, t, y + 65.0, 1.6, 22.0, _c(0xc8a040))
	col.add_box(t.x - 6, t.y - 6, t.x + 6, t.y + 6, y, y + 50)
	# the riding ground (sand) inside, and the forecourt
	A.DEC.face([_v(c + Vector2(-12, -10), y + 0.04), _v(c + Vector2(22, -10), y + 0.04), _v(c + Vector2(22, 10), y + 0.04), _v(c + Vector2(-12, 10), y + 0.04)], Vector3.UP, _c(0xc8b48a))
	_flag(c.x + 4.0, c.y - 32.0, y, 12.0)

func _borsen(p: Vector2, y: float) -> void:
	var brick := City.finish(_c(0x9a4a32), "brick")
	_shed(p, PI * 0.5, 52.0, 9.0, 8.0, brick, _c(0x5f9a84), 0.55, y)
	for e: float in [-1.0, 1.0]:
		_windows_on(p + Vector2(4.55 * e, -24), p + Vector2(4.55 * e, 24), Vector2(e, 0), y + 2.5, 12, 1.2, 2.2, _c(0xe8dcc0), 0.3)
	# the dragon-tail spire: four tails twisted round each other up to a point
	var base := Vector3(p.x, y + 12.5, p.y)
	A.WALL.box(p.x - 2.5, y + 8.0, p.y - 2.5, p.x + 2.5, y + 13.0, p.y + 2.5, brick)
	for k in 4:
		var prev := Vector3.INF
		for s in 14:
			var t := float(s) / 13.0
			var a := k * PI * 0.5 + t * TAU * 1.5
			var r := 1.8 * (1.0 - t)
			var q := base + Vector3(cos(a) * r, t * 26.0, sin(a) * r)
			if prev != Vector3.INF: Props.bar(A.WALL, prev, q, 0.35 * (1.0 - t * 0.7), _c(0x5f9a84))
			prev = q
	col.add_box(p.x - 4.5, p.y - 26, p.x + 4.5, p.y + 26, y - 1, y + 12)

func _marmorkirken(p: Vector2, y: float) -> void:
	var marble := City.finish(_c(0xd8d4c8), "stone")
	_cyl(Vector3(p.x, y - 1.0, p.y), 15.0, 21.0, marble, 24)
	for k in 12:
		var a := TAU * k / 12.0
		var q := p + Vector2(cos(a), sin(a)) * 15.6
		_cyl(Vector3(q.x, y, q.y), 0.6, 15.0, _c(0xe8e4d8), 6, A.P)
	_cyl(Vector3(p.x, y + 20.0, p.y), 13.0, 5.0, marble, 24)
	_dome(Vector3(p.x, y + 25.0, p.y), 13.0, _c(0x5f9a84), 8, 24)
	_cyl(Vector3(p.x, y + 37.8, p.y), 2.4, 5.0, _c(0x5f9a84), 10)
	_cone(Vector3(p.x, y + 42.8, p.y), 2.6, 4.5, _c(0xc8a040), 10)
	col.add_circle(p.x, p.y, 15.0, y - 1, y + 38)
	L.places.append(["Marmorkirken", p.x, p.y, 25.0, "København"])

func _amalienborg(p: Vector2, y: float) -> void:
	var stone := City.finish(_c(0xd8d0c0), "stone")
	for k in 4:
		var a := PI * 0.25 + k * PI * 0.5
		var d := Vector2(cos(a), sin(a))
		var c := p + d * 22.0
		var yaw := a + PI * 0.5
		_shed(c, yaw, 16.0, 9.0, 12.0, stone, _c(0x4a4e52), 0.45, y)
		var n := -d
		_windows_on(c + n * 4.55 - Vector2(-n.y, n.x) * 7.0, c + n * 4.55 + Vector2(-n.y, n.x) * 7.0, n, y + 2.6, 5, 1.2, 2.3, _c(0xf2f0ea), 0.35)
		_windows_on(c + n * 4.55 - Vector2(-n.y, n.x) * 7.0, c + n * 4.55 + Vector2(-n.y, n.x) * 7.0, n, y + 7.4, 5, 1.2, 2.3, _c(0xf2f0ea), 0.35)
		# the guard's red-and-white striped sentry box at each palace
		var sb := c + n * 6.5
		A.P.box(sb.x - 0.7, y, sb.y - 0.7, sb.x + 0.7, y + 2.6, sb.y + 0.7, _c(0xc8302a))
		A.P.box(sb.x - 0.72, y + 1.0, sb.y - 0.72, sb.x + 0.72, y + 1.5, sb.y + 0.72, _c(0xf2f0ea))
		Props.seat(Vector3(sb.x + n.x * 1.2, y, sb.y + n.y * 1.2), atan2(n.x, n.y), 1)
	# the king on his horse in the middle
	A.WALL.box(p.x - 2.5, y - 0.5, p.y - 4.0, p.x + 2.5, y + 4.0, p.y + 4.0, _c(0xb8b4a8))
	_obox(A.P, Vector3(p.x, y + 4.0, p.y), 0.0, 0.8, 2.2, 1.8, _c(0x3a5a4a))
	_obox(A.P, Vector3(p.x, y + 5.6, p.y - 0.3), 0.0, 0.4, 0.4, 1.8, _c(0x3a5a4a))
	col.add_box(p.x - 2.5, p.y - 4.0, p.x + 2.5, p.y + 4.0, y - 1, y + 7)
	A.DEC.face([_v(p + Vector2(-17, -17), y + 0.05), _v(p + Vector2(17, -17), y + 0.05), _v(p + Vector2(17, 17), y + 0.05), _v(p + Vector2(-17, 17), y + 0.05)], Vector3.UP, City.finish(_c(0xa8a090), "slabs"))

func _rundetaarn(p: Vector2, y: float) -> void:
	var brick := City.finish(_c(0x9a4a32), "brick")
	_cyl(Vector3(p.x, y - 1.0, p.y), 8.0, 36.0, brick, 20)
	_cyl(Vector3(p.x, y + 35.0, p.y), 8.4, 0.5, _c(0xe8e0d0), 20)
	_dome(Vector3(p.x, y + 35.5, p.y), 3.2, _c(0x5f9a84), 4, 12)
	for k in 12:
		var a := TAU * k / 12.0
		var q := p + Vector2(cos(a), sin(a)) * 8.4
		Props.bar(A.P, _v(q, y + 35.5), _v(q, y + 36.6), 0.04, _c(0x2a2a2c))
	col.add_circle(p.x, p.y, 8.0, y - 1, y + 36)

func _vorfrelser(p: Vector2, y: float) -> void:
	var brick := City.finish(_c(0x9a4a32), "brick")
	_shed(p + Vector2(0, 14), PI * 0.5, 30.0, 14.0, 14.0, brick, _c(0x3a3d40), 0.55, y)
	var tw := 5.0
	A.WALL.box(p.x - tw, y - 1, p.y - tw, p.x + tw, y + 42, p.y + tw, brick)
	# the spiral spire: black and stepped, with the gold stair winding round the outside
	var base := y + 42.0
	for k in 10:
		var r := 4.2 * (1.0 - k / 10.0)
		_cyl(Vector3(p.x, base + k * 3.0, p.y), r, 3.0, _c(0x2a2a2c), 8)
	var prev := Vector3.INF
	for s in 90:
		var t := s / 89.0
		var a := t * TAU * 3.5
		var r := 4.4 * (1.0 - t * 0.98) + 0.25
		var q := Vector3(p.x + cos(a) * r, base + t * 30.0, p.y + sin(a) * r)
		if prev != Vector3.INF: Props.bar(A.WALL, prev, q, 0.28, _c(0xd8b040))
		prev = q
	A.P.box(p.x - 0.08, base + 30.0, p.y - 0.08, p.x + 0.08, base + 34.0, p.y + 0.08, _c(0xd8b040))
	Props.ring(A.P, Vector3(p.x, base + 33.0, p.y), Vector3(1, 0, 0), Vector3(0, 1, 0), 0.8, 0.08, _c(0xd8b040), 10)
	col.add_box(p.x - tw, p.y - tw, p.x + tw, p.y + tw, y - 1, y + 42)
	L.places.append(["Vor Frelsers Kirke", p.x, p.y, 22.0, "Christianshavn"])

func _kastellet(p: Vector2, y: float) -> void:
	# the red barracks in rows inside the star, the windmill on the rampart, the church
	for k in 4:
		var c := p + Vector2(-18.0 + (k % 2) * 36.0, -12.0 + (k / 2) * 24.0)
		_shed(c, 0.0, 30.0, 8.0, 6.0, _c(0xb03a2a), _c(0xa84a30), 0.55, y)
		_windows_on(c + Vector2(-13, 4.05), c + Vector2(13, 4.05), Vector2(0, 1), y + 1.2, 8, 1.0, 1.6, _c(0xf2f0ea))
		_windows_on(c + Vector2(-13, -4.05), c + Vector2(13, -4.05), Vector2(0, -1), y + 1.2, 8, 1.0, 1.6, _c(0xf2f0ea))
	_mill(p + Vector2(0, -28), 0.5, false)
	_flag(p.x, p.y + 30.0, y, 12.0)

func _opera(p: Vector2, y: float) -> void:
	var c := Vector2(-2085, 2504)
	# the dark stone house, the glass front onto the harbour, the great flat roof reaching out
	A.WALL.box(c.x - 8, y - 2, c.y - 20, c.x + 20, y + 28, c.y + 20, City.finish(_c(0x5a5a58), "stone"))
	var GB := GeoBuilder.new()
	_wall(GB, Vector2(c.x - 14, c.y - 20), Vector2(c.x - 14, c.y + 20), Vector2(-1, 0), y, y + 26.0, _c(0xd8dee4), 32.0, 28.0, 0.0, 0.0)
	A.WALL.box(c.x - 14, y, c.y - 20, c.x - 8, y + 0.4, c.y + 20, _c(0x8a8a88))
	A.WALL.box(c.x - 28, y + 30, c.y - 27, c.x + 22, y + 32.5, c.y + 27, _c(0xe8e8e6))
	for k in 3:
		Props.bar(A.P, Vector3(c.x - 26, y, c.y - 20 + k * 20), Vector3(c.x - 26, y + 30, c.y - 20 + k * 20), 0.3, _c(0xb8b8b8))
	_commit(GB, glass_mat)
	col.add_box(c.x - 14, c.y - 20, c.x + 20, c.y + 20, y - 2, y + 32)
	L.places.append(["Operaen", c.x, c.y, 40.0, "Holmen"])

func _copenhill(p: Vector2, y: float) -> void:
	# a power plant with a ski slope on its roof: the roof rises from 12 m at the south end to 80 m
	var x0 := -2006.0
	var x1 := -1924.0
	var z0 := 2494.0
	var z1 := 2556.0
	var lo := y + 12.0
	var hi := y + 80.0
	var alu := _c(0x8a8e92)
	var B := A.WALL
	B.face([Vector3(x0, y - 1, z1), Vector3(x1, y - 1, z1), Vector3(x1, lo, z1), Vector3(x0, lo, z1)], Vector3(0, 0, 1), alu)
	B.face([Vector3(x0, y - 1, z0), Vector3(x1, y - 1, z0), Vector3(x1, hi, z0), Vector3(x0, hi, z0)], Vector3(0, 0, -1), alu)
	for sx: float in [x0, x1]:
		B.face([Vector3(sx, y - 1, z0), Vector3(sx, y - 1, z1), Vector3(sx, lo, z1), Vector3(sx, hi, z0)], Vector3(signf(sx - (x0 + x1) * 0.5), 0, 0), alu)
	# the slope: green, with the white ski runs down it
	B.face([Vector3(x0, hi, z0), Vector3(x1, hi, z0), Vector3(x1, lo, z1), Vector3(x0, lo, z1)], Vector3(0, 1, 0.9), _c(0x4a8a3a))
	for k in 3:
		var rx := x0 + 18.0 + k * 22.0
		A.P.face([Vector3(rx - 3, hi + 0.05, z0 + 1), Vector3(rx + 3, hi + 0.05, z0 + 1), Vector3(rx + 3, lo + 0.05, z1 - 1), Vector3(rx - 3, lo + 0.05, z1 - 1)], Vector3(0, 1, 0.9), _c(0xf2f4f6))
	# the stacked planter bricks on the facades (light bands)
	for k in 10:
		var by := y + 4.0 + k * 7.0
		A.P.face([Vector3(x0, by, z0 - 0.05), Vector3(x1, by, z0 - 0.05), Vector3(x1, by + 0.8, z0 - 0.05), Vector3(x0, by + 0.8, z0 - 0.05)], Vector3(0, 0, -1), _c(0x6a6e72))
	# the chimney and its steam rings
	var ch := Vector3(x0 + 12.0, hi - 5.0, z0 + 8.0)
	_cyl(ch, 4.0, 45.0, _c(0xb8bcc0), 12)
	col.add_box(x0, z0, x1, z1, y - 1, lo)
	for k in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 2.4; tm.outer_radius = 3.4
		tm.rings = 12; tm.ring_segments = 8
		ring.mesh = tm
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(0.96, 0.97, 0.98, 0.75)
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = rm
		ring.position = ch + Vector3(0, 45.0 + k * 20.0, 0)
		A.cur.add_child(ring)
		bobbers.append([ring, ch.y + 45.0, k * 12.0])
	L.places.append(["CopenHill", p.x, p.y, 60.0, "Amager"])

func _silo(p: Vector2, y: float) -> void:
	A.WALL.box(p.x - 9, y - 1, p.y - 9, p.x + 9, y + 62, p.y + 9, _c(0x4a4440))
	for k in 18:
		var wy := y + 4.0 + k * 3.2
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var q := p + d * 9.05
			var s := Vector2(-d.y, d.x)
			for wk in 3:
				var wq := q + s * (wk - 1) * 5.0 + d * 0.4
				A.WALL.box(minf(wq.x - s.x * 1.6, wq.x + s.x * 1.6) - absf(d.x) * 0.4, wy, minf(wq.y - s.y * 1.6, wq.y + s.y * 1.6) - absf(d.y) * 0.4,
					maxf(wq.x - s.x * 1.6, wq.x + s.x * 1.6) + absf(d.x) * 0.4, wy + 2.2, maxf(wq.y - s.y * 1.6, wq.y + s.y * 1.6) + absf(d.y) * 0.4, _c(0x6a605a))
				A.WIN.face([_v(wq + d * 0.42 - s * 1.2, wy + 0.3), _v(wq + d * 0.42 + s * 1.2, wy + 0.3), _v(wq + d * 0.42 + s * 1.2, wy + 1.9), _v(wq + d * 0.42 - s * 1.2, wy + 1.9)],
					Vector3(d.x, 0, d.y), Color(_c(0x2e3a46), 0.5 if (k + wk) % 3 == 0 else 0.0))
	col.add_box(p.x - 9, p.y - 9, p.x + 9, p.y + 9, y - 1, y + 62)

func _rosenborg(p: Vector2, y: float) -> void:
	var brick := City.finish(_c(0xa8483a), "brick")
	_shed(p, 0.0, 26.0, 12.0, 14.0, brick, _c(0x5f9a84), 0.7, y)
	for e: float in [-1.0, 1.0]:
		var t := p + Vector2(13.0 * e, -6.0)
		_cyl(Vector3(t.x, y - 1, t.y), 3.0, 18.0, brick, 8)
		_cone(Vector3(t.x, y + 17, t.y), 3.2, 10.0, _c(0x5f9a84), 8)
	_windows_on(p + Vector2(-11, 6.05), p + Vector2(11, 6.05), Vector2(0, 1), y + 3.0, 6, 1.2, 2.4, _c(0xe8dcc0), 0.3)
	L.places.append(["Rosenborg Slot", p.x, p.y, 30.0, "København"])

func _harbourbath(p: Vector2) -> void:
	var y := City.WATER_Y + 1.0
	var wood := City.finish(_c(0x9a7a5a), "planks")
	var x0 := -2134.0
	var x1 := -2117.0
	var z0 := 2812.0
	var z1 := 2852.0
	A.P.box(x0, y - 0.3, z0, x1, y, z0 + 4.0, wood)
	A.P.box(x0, y - 0.3, z1 - 4.0, x1, y, z1, wood)
	A.P.box(x0, y - 0.3, z0, x0 + 3.0, y, z1, wood)
	for dk in [[x0, z0, x1, z0 + 4.0, y], [x0, z1 - 4.0, x1, z1, y], [x0, z0, x0 + 3.0, z1, y]]: L.decks.append(dk)
	# the diving tower
	A.P.box(x0 + 1.0, y, z1 - 3.5, x0 + 2.6, y + 5.0, z1 - 2.0, _c(0xe8e4dc))
	A.P.box(x0 + 0.5, y + 5.0, z1 - 4.0, x0 + 4.0, y + 5.3, z1 - 1.5, wood)
	for k in 8:
		Props.seat(Vector3(x0 + 2.0 + k * 1.8, y, z0 + 2.0), PI, 0 if k % 3 else 1)
	L.places.append(["Havnebadet", -2125, 2832, 25.0, "Islands Brygge"])

func _trekroner(p: Vector2) -> void:
	var y := City.WATER_Y + 3.0
	var stone := City.finish(_c(0x8a8478), "rock")
	_cyl(Vector3(p.x, City.WATER_Y - 4.0, p.y), 24.0, 7.0, stone, 20)
	A.DEC.face([Vector3(p.x - 20, y + 0.05, p.y - 20), Vector3(p.x + 20, y + 0.05, p.y - 20), Vector3(p.x + 20, y + 0.05, p.y + 20), Vector3(p.x - 20, y + 0.05, p.y + 20)], Vector3.UP, _c(0x6a9a4a))
	L.decks.append([p.x - 20, p.y - 20, p.x + 20, p.y + 20, y])
	_lighthouse(p + Vector2(8, 0), "small")
	L.places.append(["Trekroner Fort", p.x, p.y, 30.0, "Øresund"])

# ======================================================================= bridges
func _bridges() -> void:
	A._begin("Broer", Rect2(L.X0, L.Z0, L.X1 - L.X0, L.Z1 - L.Z0))
	var concrete := City.finish(_c(0xb4b2ac), "stone")
	var dark := _c(0x6a6a68)
	for run in L.bridge_runs:
		var r: Dictionary = L.roads[run[0]]
		var pts: PackedVector2Array = r.pts
		var rh: PackedFloat32Array = r.h
		var w: float = r.w
		var k0: int = run[1]
		var k1: int = run[2]
		var acc := 0.0
		var last_pier := -99.0
		var span := 0.0
		for k in range(k0, k1): span += pts[k].distance_to(pts[k + 1])
		var city: bool = L.in_cph(pts[k0].x, pts[k0].y)
		for k in range(k0, k1):
			var a := pts[k]
			var b := pts[k + 1]
			var d := (b - a).normalized()
			var n := Vector2(-d.y, d.x)
			var ya := rh[k] + 0.105
			var yb := rh[k + 1] + 0.105
			# the deck's sides and underside
			for e: float in [-1.0, 1.0]:
				var ea := a + n * (w + 0.5) * e
				var eb := b + n * (w + 0.5) * e
				# Keep the structural side BELOW the asphalt continuously. Only
				# build raised kerbs, rails and collision posts on safe spans.
				A.P.face([_v(ea,ya-1.3),_v(eb,yb-1.3),_v(eb,yb),_v(ea,ya)],Vector3(n.x*e,0,n.y*e),concrete)
				var ra := a+n*(w+0.35)*e
				var rb := b+n*(w+0.35)*e
				for interval: Vector2 in L.barrier_spans(_v(ra,ya),_v(rb,yb),r,0.65):
					var p0 := ra.lerp(rb,interval.x)
					var p1 := ra.lerp(rb,interval.y)
					var e0 := ea.lerp(eb,interval.x)
					var e1 := ea.lerp(eb,interval.y)
					var h0 := lerpf(ya,yb,interval.x)
					var h1 := lerpf(ya,yb,interval.y)
					A.P.face([_v(e0,h0),_v(e1,h1),_v(e1,h1+0.25),_v(e0,h0+0.25)],Vector3(n.x*e,0,n.y*e),concrete)
					A.P.face([_v(e0,h0+0.25),_v(e1,h1+0.25),_v(e1-n*0.5*e,h1+0.25),_v(e0-n*0.5*e,h0+0.25)],Vector3.UP,concrete)
					var color := _c(0x8a9096) if not city else _c(0x2a4a3a)
					Props.bar(A.P,_v(p0,h0+1.0),_v(p1,h1+1.0),0.05,color)
					if interval.x>0.0 or int(acc/2.5)!=int((acc+a.distance_to(b))/2.5):
						Props.bar(A.P,_v(p0,h0+0.25),_v(p0,h0+1.0),0.04,color)
						if acc>14.0 and span-acc>14.0: col.add_circle(p0.x,p0.y,0.25,h0-0.5,h0+1.1)
			A.P.face([_v(a + n * (w + 0.5), ya - 1.3), _v(b + n * (w + 0.5), yb - 1.3), _v(b - n * (w + 0.5), yb - 1.3), _v(a - n * (w + 0.5), ya - 1.3)], Vector3.DOWN, concrete.darkened(0.2))
			acc += a.distance_to(b)
			# piers down to the sea bed
			if span > 40.0 and acc - last_pier > (45.0 if not city else 30.0) and k > k0 and k < k1 - 1:
				last_pier = acc
				var bed: float = minf(L.terrain(a.x, a.y), City.WATER_Y - 3.0)
				for e: float in [-1.0, 1.0]:
					var q := a + n * w * 0.55 * e
					_cyl(Vector3(q.x, bed - 1.0, q.y), 1.1, ya - 1.3 - bed + 1.0, concrete, 8, A.P)
					col.add_circle(q.x, q.y, 1.1, bed - 1.0, ya - 1.3)
		match r.name:
			"Øresundsbron": _cable_stayed(r, [-1540.0, -1630.0], 60.0)
			"E20":
				_suspension(r, -3850.0, -3950.0, 58.0)
				_truss(r, -5275.0, -5525.0)
			"E47": _cable_stayed(r, [-2688.0], 48.0, true)
	A._end()
	_vis_chunk(A.cur, 9000.0)

## The point of a road nearest x (for the bridges' towers), as [point, height, direction].
func _at_x(r: Dictionary, x: float, by_z := false) -> Array:
	var pts: PackedVector2Array = r.pts
	var best := 0
	var bd := INF
	for k in pts.size():
		var d := absf((pts[k].y if by_z else pts[k].x) - x)
		if d < bd:
			bd = d; best = k
	var k2 := mini(best + 1, pts.size() - 1)
	var k1 := maxi(best - 1, 0)
	return [pts[best], r.h[best], (pts[k2] - pts[k1]).normalized()]

## Pylons in pairs either side of the deck, harp cables fanning down to it.
func _cable_stayed(r: Dictionary, xs: Array, top: float, by_z := false) -> void:
	var con := City.finish(_c(0xc8c6c0), "stone")
	for x in xs:
		var at := _at_x(r, x, by_z)
		var p: Vector2 = at[0]
		var y: float = at[1]
		var d: Vector2 = at[2]
		var n := Vector2(-d.y, d.x)
		var w: float = r.w + 2.0
		for e: float in [-1.0, 1.0]:
			var q := p + n * w * e
			A.WALL.box(q.x - 1.4, City.WATER_Y - 8.0, q.y - 1.4, q.x + 1.4, y + top, q.y + 1.4, con)
			col.add_box(q.x - 1.4, q.y - 1.4, q.x + 1.4, q.y + 1.4, City.WATER_Y - 8.0, y + top)
			for k in 9:
				var hy := y + top * 0.45 + k * top * 0.06
				for s: float in [-1.0, 1.0]:
					var dq: Vector2 = p + d * s * (14.0 + k * 9.0) + n * (r.w + 0.6) * e
					var dy: float = _at_x(r, (dq.y if by_z else dq.x), by_z)[1] + 0.3
					Props.bar(A.P, _v(q, hy), _v(dq, dy), 0.07, _c(0xe8e8e6))
		A.WALL.box(minf((p - n * w).x, (p + n * w).x) - 1.4, y - 2.5, minf((p - n * w).y, (p + n * w).y) - 1.4, maxf((p - n * w).x, (p + n * w).x) + 1.4, y - 1.2, maxf((p - n * w).y, (p + n * w).y) + 1.4, con)

## Two tall pylons, the main cables hanging between them and down to anchor blocks, hangers to the deck.
func _suspension(r: Dictionary, xa: float, xb: float, top: float) -> void:
	var con := City.finish(_c(0xc8c6c0), "stone")
	var A0 := _at_x(r, xa)
	var B0 := _at_x(r, xb)
	var pa: Vector2 = A0[0]
	var pb: Vector2 = B0[0]
	var d: Vector2 = (pb - pa).normalized()
	var n := Vector2(-d.y, d.x)
	var w: float = r.w + 2.2
	var ytop: float = maxf(A0[1], B0[1]) + top
	for e: float in [-1.0, 1.0]:
		for pp: Vector2 in [pa, pb]:
			var q := pp + n * w * e
			A.WALL.box(q.x - 1.6, City.WATER_Y - 8.0, q.y - 1.6, q.x + 1.6, ytop, q.y + 1.6, con)
			col.add_box(q.x - 1.6, q.y - 1.6, q.x + 1.6, q.y + 1.6, City.WATER_Y - 8.0, ytop)
		# the main cable: a parabola between the towers, straight down to the anchorages
		var L2 := pa.distance_to(pb)
		var prev := Vector3.INF
		for k in 25:
			var t := float(k) / 24.0
			var q := pa + d * L2 * t + n * w * e
			var deck: float = lerpf(A0[1], B0[1], t)
			var cy: float = lerpf(ytop, deck + 3.0, 1.0 - pow(2.0 * t - 1.0, 2.0))
			var cq := _v(q, cy)
			if prev != Vector3.INF: Props.bar(A.P, prev, cq, 0.35, _c(0x6a6e72))
			if k > 0 and k < 24: Props.bar(A.P, cq, _v(q, deck + 0.3), 0.05, _c(0x8a8e92))
			prev = cq
		for s in [[pa, -d], [pb, d]]:
			var p0: Vector2 = s[0]
			var dd: Vector2 = s[1]
			var anc: Vector2 = p0 + dd * 55.0 + n * w * e
			var ay: float = _at_x(r, anc.x)[1] - 1.0
			Props.bar(A.P, _v(p0 + n * w * e, ytop), _v(anc, ay), 0.35, _c(0x6a6e72))
			A.WALL.box(anc.x - 3, ay - 6, anc.y - 3, anc.x + 3, ay + 1.0, anc.y + 3, con)
	for pp: Vector2 in [pa, pb]:
		A.WALL.box(minf((pp - n * w).x, (pp + n * w).x) - 1.6, ytop - 4.0, minf((pp - n * w).y, (pp + n * w).y) - 1.6, maxf((pp - n * w).x, (pp + n * w).x) + 1.6, ytop - 1.5, maxf((pp - n * w).y, (pp + n * w).y) + 1.6, con)
	L.places.append(["Storebæltsbroen", (pa.x + pb.x) * 0.5, (pa.y + pb.y) * 0.5, 160.0, "Storebælt"])

## The old Little Belt bridge: steel trusses either side of the deck, arched over each span.
func _truss(r: Dictionary, xa: float, xb: float) -> void:
	var steel := _c(0x4a5a58)
	var spans := 3
	var A0 := _at_x(r, xa)
	var B0 := _at_x(r, xb)
	var pa: Vector2 = A0[0]
	var pb: Vector2 = B0[0]
	var d: Vector2 = (pb - pa).normalized()
	var n := Vector2(-d.y, d.x)
	var Ltot := pa.distance_to(pb)
	var w: float = r.w + 0.8
	var y: float = A0[1] + 0.1
	for e: float in [-1.0, 1.0]:
		for s in spans:
			var s0 := Ltot * s / spans
			var s1 := Ltot * (s + 1) / spans
			var prev_top := Vector3.INF
			var prev_bot := Vector3.INF
			for k in 13:
				var t := float(k) / 12.0
				var q := pa + d * lerpf(s0, s1, t) + n * w * e
				var top := y + 3.0 + 7.0 * sin(PI * t)
				var vt := _v(q, top)
				var vb := _v(q, y)
				Props.bar(A.P, vb, vt, 0.12, steel)
				if prev_top != Vector3.INF:
					Props.bar(A.P, prev_top, vt, 0.22, steel)
					Props.bar(A.P, prev_bot, vb, 0.2, steel)
					Props.bar(A.P, (prev_bot if k % 2 else prev_top), (vt if k % 2 else vb), 0.1, steel)
				prev_top = vt
				prev_bot = vb
			# the stone pier between spans
			var pq := pa + d * s0
			A.WALL.box(pq.x - 3.0, City.WATER_Y - 8.0, pq.y - w - 1.0, pq.x + 3.0, y - 1.3, pq.y + w + 1.0, City.finish(_c(0x9a948a), "stone"))
	# cross bracing over the top
	for k in 18:
		var q := pa + d * Ltot * (k + 0.5) / 18.0
		var t := fposmod((k + 0.5) / 6.0, 1.0)
		var top := y + 3.0 + 7.0 * sin(PI * t)
		Props.bar(A.P, _v(q - n * w, top), _v(q + n * w, top), 0.1, steel)
	L.places.append(["Lillebæltsbroen", (pa.x + pb.x) * 0.5, (pa.y + pb.y) * 0.5, 140.0, "Lillebælt"])

# ======================================================================= quays
func _quays() -> void:
	A._begin("Kajer", DenmarkLand.CB)
	var granite := City.finish(_c(0x8a8884), "stone")
	var paving := City.finish(_c(0x9a9890), "slabs")
	var y: float = L.CPH_Y
	for qd in L.D.quays:
		var pts := PackedVector2Array()
		for q in qd: pts.append(Vector2(q[0], q[1]))
		var acc := 0.0
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var ln := a.distance_to(b)
			if ln < 0.05: continue
			var d := (b - a) / ln
			var n := Vector2(-d.y, d.x)
			# which side is the water?
			var mid := (a + b) * 0.5
			if L.sd(mid.x + n.x * 4.0, mid.y + n.y * 4.0) > L.sd(mid.x - n.x * 4.0, mid.y - n.y * 4.0): n = -n
			A.P.face([_v(a, City.WATER_Y - 4.0), _v(b, City.WATER_Y - 4.0), _v(b, y + 0.05), _v(a, y + 0.05)], Vector3(n.x, 0, n.y), granite)
			A.P.face([_v(a, y + 0.05), _v(b, y + 0.05), _v(b - n * 6.5, y + 0.05), _v(a - n * 6.5, y + 0.05)], Vector3.UP, paving)
			# a granite kerb along the edge, bollards, iron rings, a ladder now and then
			A.P.face([_v(a + n * 0.01, y + 0.05), _v(b + n * 0.01, y + 0.05), _v(b - n * 0.5, y + 0.05), _v(a - n * 0.5, y + 0.05)], Vector3.UP, _c(0x7a7874))
			var s := 0.0
			while s < ln:
				var q := a + d * s
				var gacc := acc + s
				if L.mask_at(q.x, q.y) & NorwayLand.M_ROAD == 0:
					if int(gacc) % 16 == 0:
						A.P.box(q.x - n.x * 0.6 - 0.22, y, q.y - n.y * 0.6 - 0.22, q.x - n.x * 0.6 + 0.22, y + 0.6, q.y - n.y * 0.6 + 0.22, _c(0x2a2a2c))
					col.add_circle(q.x + n.x * 0.1, q.y + n.y * 0.1, 0.3, y - 0.5, y + 0.9)
				s += 2.0
			acc += ln
	A._end()
	_vis_chunk(A.cur, 2500.0)

# ======================================================================= the streets
## Copenhagen's streets: slab pavements to the building line, cycle tracks along the bigger ones,
## lamps hung on wires over the middle of the street; café tables on Strøget and along Nyhavn.
func _street_dress() -> void:
	A._begin("Gader", DenmarkLand.CB)
	var slab := City.finish(_c(0xa8a49c), "slabs")
	var cyc := _c(0x5a5654)
	var kerb := _c(0x8a8680)
	var wire := _c(0x2a2a2c)
	var y: float = L.CPH_Y
	var nl := 0
	for ri: int in L.roads.size():
		var r: Dictionary = L.roads[ri]
		var pts: PackedVector2Array = r.pts
		if not L.in_cph(pts[0].x, pts[0].y): continue
		var w: float = r.w
		var big: bool = r.kind == "street" and w >= 3.4
		var dy: float = 0.003 * (ri % 7)
		var acc := 0.0
		var last_lamp := -10.0
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var ln := a.distance_to(b)
			if ln < 0.01: continue
			var d := (b - a) / ln
			var n := Vector2(-d.y, d.x)
			var wet: bool = L.sd(a.x, a.y) < 0.5 or L.sd(b.x, b.y) < 0.5
			if r.kind == "street" and not wet:
				for e: float in [-1.0, 1.0]:
					if big:
						A.DEC.face([_v(a + n * w * e, y + 0.13 + dy), _v(b + n * w * e, y + 0.13 + dy), _v(b + n * (w + 1.9) * e, y + 0.13 + dy), _v(a + n * (w + 1.9) * e, y + 0.13 + dy)], Vector3.UP, cyc)
					var w0 := w + (1.9 if big else 0.0)
					A.DEC.face([_v(a + n * w0 * e, y + 0.16 + dy), _v(b + n * w0 * e, y + 0.16 + dy), _v(b + n * (w0 + 0.3) * e, y + 0.16 + dy), _v(a + n * (w0 + 0.3) * e, y + 0.16 + dy)], Vector3.UP, kerb)
					A.DEC.face([_v(a + n * (w0 + 0.3) * e, y + 0.15 + dy), _v(b + n * (w0 + 0.3) * e, y + 0.15 + dy), _v(b + n * (w0 + 4.4) * e, y + 0.15 + dy), _v(a + n * (w0 + 4.4) * e, y + 0.15 + dy)], Vector3.UP, slab)
			# the lamps on their wires, every 32 m
			if r.kind == "street" and acc - last_lamp > 32.0 and not wet:
				last_lamp = acc
				var p0 := a + n * (w + 4.6)
				var p1 := a - n * (w + 4.6)
				var mid := (p0 + p1) * 0.5
				Props.bar(A.P, _v(p0, y + 9.0), _v(mid, y + 8.6), 0.015, wire)
				Props.bar(A.P, _v(mid, y + 8.6), _v(p1, y + 9.0), 0.015, wire)
				A.P.box(mid.x - 0.35, y + 8.2, mid.y - 0.35, mid.x + 0.35, y + 8.6, mid.y + 0.35, _c(0x3a3a3c))
				A.WIN.box(mid.x - 0.3, y + 8.1, mid.y - 0.3, mid.x + 0.3, y + 8.22, mid.y + 0.3, Color(_c(0xfff0c8), 1.0))
				Props.POOLS.quad(Vector3(mid.x - 7, y + 0.3, mid.y + 7), Vector3(mid.x + 7, y + 0.3, mid.y + 7), Vector3(mid.x + 7, y + 0.3, mid.y - 7), Vector3(mid.x - 7, y + 0.3, mid.y - 7), Vector3.UP, 0, 0, 1, 1, Color.WHITE)
				nl += 1
			# café tables on the pedestrian streets and Nyhavn's sunny side
			if r.kind == "walk" and (r.name == "Strøget" or r.name == "Nyhavn Nord") and int(acc / 9.0) != int((acc + ln) / 9.0):
				var hs := absi(hash(Vector2i(int(a.x), int(a.y))))
				var side := 1.0 if r.name == "Strøget" and hs % 2 == 0 else -1.0
				if r.name == "Nyhavn Nord": side = 1.0 if (pts[pts.size() - 1] - pts[0]).x > 0 else -1.0
				var tq := a + n * (w - 1.0) * side
				Props.bistro(A.P, Vector3(tq.x, y, tq.y), Vector3(d.x, 0, d.y), _c([0xb8302a, 0x2a4a7a, 0xe8e2d0, 0x3a6a4a][hs % 4]))
				Props.seat(Vector3(tq.x + d.x * 0.8, y, tq.y + d.y * 0.8), atan2(-d.x, -d.y), 2)
				Props.seat(Vector3(tq.x - d.x * 0.8, y, tq.y - d.y * 0.8), atan2(d.x, d.y), 2)
			acc += ln
	# Nyhavn's sunny side: strings of lights from post to post along the café quay
	var nx := -2256.0
	while nx < -2170.0:
		var a3 := Vector3(nx, y + 3.6, 2541.5)
		var b3 := Vector3(nx + 12.0, y + 3.6, 2541.5)
		var prev3 := a3
		for k in 16:
			var t := float(k) / 15.0
			var q3 := a3.lerp(b3, t) - Vector3(0, 0.6 * 4.0 * t * (1.0 - t), 0)
			if k > 0: Props.bar(A.P, prev3, q3, 0.008, _c(0x1a1a1a))
			prev3 = q3
			A.WIN.box(q3.x - 0.09, q3.y - 0.2, q3.z - 0.09, q3.x + 0.09, q3.y - 0.02, q3.z + 0.09, Color(_c(0xffd890), 1.0))
		Props.bar(A.P, Vector3(nx, y, 2541.5), a3, 0.05, _c(0x2a2a2c))
		col.add_circle(nx, 2541.5, 0.1, y, y + 3.6)
		nx += 12.0
	A._end()
	_vis_chunk(A.cur, 900.0)
	print("  copenhagen: %d street lamps" % nl)

# ======================================================================= night, motion
func set_night(emis: float) -> void:
	night = emis
	if bulb_mat: bulb_mat.emission_energy_multiplier = emis * 3.0

func animate(dt: float, t: float) -> void:
	for sp in spinners:
		(sp[0] as Node3D).rotate_object_local(sp[1], dt * sp[2])
	for b in bobbers:
		var n: Node3D = b[0]
		var h := fposmod(t * 3.0 + float(b[2]), 36.0)
		n.position.y = float(b[1]) + 2.0 + h
		var s := 1.0 + h / 30.0
		n.scale = Vector3(s, 1.0, s)
		n.visible = h < 32.0

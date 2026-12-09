class_name Props
## Small things that make a place look lived in: what stands in a Swedish garden in summer (a
## grill, a table and chairs under a parasol, a trampoline, a swing, a sandpit, washing on the
## line, bikes, wheelie bins, a rain butt, a wheelbarrow, toys), and what lies about the
## countryside (wrapped silage bales, upturned boats). Everything is plain boxes and prisms added
## to the caller's GeoBuilders, so a whole village is still one mesh per material.
##
## Randomness comes from a hash of the spot (Props.R), never the regions' shared random streams,
## so adding props moves nothing else in the world.

const BLACK := Color(0.02, 0.02, 0.022)
static var lit_mats: Array = []
static var lamps_made := 0      # the glowing-glass materials made by commit (lit at night)

## Where people can sit (or stand about), for People to fill near the camera:
## [Vector3 on the ground under the seat, yaw they face, kind (0 sitting, 1 standing, 2 sitting at a table)]
static var SEATS: Array = []
static func seat(p: Vector3, face_yaw: float, kind := 0) -> void:
	SEATS.append([p, face_yaw, kind])

static var POOLS := GeoBuilder.new()  # pools of lamplight on the ground under the street lamps
static var pool_mat: StandardMaterial3D

static func set_night(n: float) -> void:
	for m in lit_mats: m.set_shader_parameter("night", n)
	if pool_mat: pool_mat.albedo_color = Color(1, 1, 1, n * 0.9)

## A pool of light on the ground round p at night (radius r).
static func _pool(p: Vector3, r: float, lift := 0.3) -> void:
	var y := p.y + lift
	POOLS.quad(Vector3(p.x - r, y, p.z + r), Vector3(p.x + r, y, p.z + r), Vector3(p.x + r, y, p.z - r), Vector3(p.x - r, y, p.z - r), Vector3.UP, 0, 0, 1, 1, Color.WHITE)

## The light pools, as one mesh (call once at the end).
static func finish_pools(root: Node3D) -> void:
	if POOLS.p.is_empty(): return
	pool_mat = StandardMaterial3D.new()
	pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.disable_fog = true
	pool_mat.albedo_texture = CityTextures.pool()
	pool_mat.albedo_color = Color(1, 1, 1, 0)
	pool_mat.render_priority = 2
	var mi := MeshInstance3D.new()
	mi.mesh = POOLS.to_mesh()
	mi.material_override = pool_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
const STEEL := Color(0.42, 0.43, 0.45)

## A tiny deterministic random stream for one yard.
class R:
	var s := 1
	func _init(seed: int) -> void: s = absi(seed) % 2147483646 + 1
	func f() -> float:
		s = (s * 48271) % 2147483647
		return float(s) / 2147483647.0
	func i(n: int) -> int: return int(f() * n) % n
	func pick(a: Array): return a[i(a.size())]

static func lin(hex: int) -> Color:
	return City.col(hex)

## An upright prism (cylinder) with `n` sides: base centre c, radius r, height h.
static func cyl(B: GeoBuilder, c: Vector3, r: float, h: float, colr: Color, n := 10, cap := true) -> void:
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var p0 := c + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var nm := Vector3(cos((a0 + a1) / 2), 0, sin((a0 + a1) / 2))
		B.face([p0, p1, p1 + Vector3(0, h, 0), p0 + Vector3(0, h, 0)], nm, colr)
		if cap: B.face([c + Vector3(0, h, 0), p0 + Vector3(0, h, 0), p1 + Vector3(0, h, 0)], Vector3.UP, colr)

## A lying cylinder (a bale, a log) along direction dir (unit, horizontal), centre c.
static func lying(B: GeoBuilder, c: Vector3, dir: Vector3, r: float, length: float, colr: Color, ends: Color, n := 10) -> void:
	var u := dir.cross(Vector3.UP).normalized()
	var a := c - dir * length / 2
	var b := c + dir * length / 2
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var o0 := u * cos(a0) * r + Vector3.UP * sin(a0) * r
		var o1 := u * cos(a1) * r + Vector3.UP * sin(a1) * r
		B.face([a + o0, b + o0, b + o1, a + o1], (o0 + o1).normalized(), colr)
		B.face([a, a + o1, a + o0], -dir, ends)
		B.face([b, b + o0, b + o1], dir, ends)

## A thin bar from a to b (square section, half-width t).
static func bar(B: GeoBuilder, a: Vector3, b: Vector3, t: float, colr: Color) -> void:
	var d := b - a
	if d.length() < 0.001: return
	var ax := d.normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.95 else Vector3.RIGHT).normalized() * t
	var v := ax.cross(u).normalized() * t
	for q in [[u, v], [v, -u], [-u, -v], [-v, u]]:
		var p0: Vector3 = q[0]
		var p1: Vector3 = q[1]
		B.face([a + p0, b + p0, b + p1, a + p1], (p0 + p1).normalized(), colr)

## A ring of bars (a wheel, a trampoline frame) round centre c in the plane spanned by e1, e2.
static func ring(B: GeoBuilder, c: Vector3, e1: Vector3, e2: Vector3, r: float, t: float, colr: Color, n := 12) -> void:
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		bar(B, c + (e1 * cos(a0) + e2 * sin(a0)) * r, c + (e1 * cos(a1) + e2 * sin(a1)) * r, t, colr)

# ---------- garden things ----------
static func kettle_grill(B: GeoBuilder, p: Vector3) -> void:
	for k in 3:
		var a := TAU * k / 3.0
		bar(B, p + Vector3(cos(a) * 0.3, 0, sin(a) * 0.3), p + Vector3(cos(a) * 0.18, 0.62, sin(a) * 0.18), 0.015, BLACK)
	cyl(B, p + Vector3(0, 0.6, 0), 0.29, 0.2, BLACK, 10)
	cyl(B, p + Vector3(0, 0.8, 0), 0.27, 0.12, BLACK, 10)
	cyl(B, p + Vector3(0, 0.92, 0), 0.04, 0.04, STEEL, 6)
	B.box(p.x - 0.2, 0.18 + p.y, p.z - 0.2, p.x + 0.2, 0.2 + p.y, p.z + 0.2, STEEL)

static func gas_grill(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var c := p
	# the cart, the hood, two side shelves
	_obox(B, c + Vector3(0, 0.42, 0), s * 0.38, f * 0.25, 0.42, Color(0.08, 0.08, 0.09))
	_obox(B, c + Vector3(0, 0.98, 0), s * 0.36, f * 0.24, 0.14, STEEL)
	for e: float in [-1.0, 1.0]:
		_obox(B, c + s * e * 0.6 + Vector3(0, 0.85, 0), s * 0.2, f * 0.22, 0.02, Color(0.08, 0.08, 0.09))
	bar(B, c + f * 0.3 + s * -0.25 + Vector3(0, 1.08, 0), c + f * 0.3 + s * 0.25 + Vector3(0, 1.08, 0), 0.012, STEEL)
	# the gas bottle (gasol) beside it
	cyl(B, c + s * 0.7 + f * 0.05, 0.13, 0.5, lin(0xd8d4c8), 8)

## An oriented box: centre c (at its middle height h), half-extent vectors hx, hz, half-height hh.
static func _obox(B: GeoBuilder, c: Vector3, hx: Vector3, hz: Vector3, hh: float, colr: Color) -> void:
	var up := Vector3(0, hh, 0)
	var cs := [c - hx - hz, c + hx - hz, c + hx + hz, c - hx + hz]
	for k in 4:
		var a: Vector3 = cs[k]
		var b: Vector3 = cs[(k + 1) % 4]
		var out := ((a + b) * 0.5 - c).normalized()
		B.face([a - up, b - up, b + up, a + up], out, colr)
	B.face([cs[0] + up, cs[1] + up, cs[2] + up, cs[3] + up], Vector3.UP, colr)
	B.face([cs[0] - up, cs[1] - up, cs[2] - up, cs[3] - up], Vector3.DOWN, colr)

static func garden_set(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var wood: Color = r.pick([lin(0x8a6a48), lin(0x6e5038), lin(0xe8e4dc), lin(0x3a3d40)])
	_obox(B, p + Vector3(0, 0.73, 0), s * 0.8, f * 0.45, 0.025, wood)
	for e: Vector2 in [Vector2(-0.7, -0.38), Vector2(0.7, -0.38), Vector2(-0.7, 0.38), Vector2(0.7, 0.38)]:
		bar(B, p + s * e.x + f * e.y, p + s * e.x + f * e.y + Vector3(0, 0.72, 0), 0.025, wood)
	# chairs round it, one pushed back
	for k in 4:
		var side := 1.0 if k < 2 else -1.0
		var along := -0.4 if k % 2 == 0 else 0.4
		var cp := p + f * side * (0.85 + (0.25 if k == 1 else 0.0)) + s * along
		_obox(B, cp + Vector3(0, 0.45, 0), s * 0.22, f * 0.22, 0.02, wood)
		for e: Vector2 in [Vector2(-0.18, -0.18), Vector2(0.18, -0.18), Vector2(-0.18, 0.18), Vector2(0.18, 0.18)]:
			bar(B, cp + s * e.x + f * e.y, cp + s * e.x + f * e.y + Vector3(0, 0.44, 0), 0.018, wood)
		_obox(B, cp + f * side * 0.2 + Vector3(0, 0.72, 0), s * 0.22, f * 0.02, 0.26, wood)
		if k != 1: seat(cp + f * side * 0.04, atan2(-f.x * side, -f.z * side), 2)
	# a parasol, often
	if r.f() < 0.6:
		var cloth: Color = r.pick([lin(0xe8e2d0), lin(0x2f5a8a), lin(0xb83a2e), lin(0x4a7a4a), lin(0xd8b040)])
		bar(B, p, p + Vector3(0, 2.4, 0), 0.025, lin(0xd8d4cc))
		var top := p + Vector3(0, 2.45, 0)
		var n := 8
		for k in n:
			var a0 := TAU * k / n
			var a1 := TAU * (k + 1) / n
			var e0 := p + Vector3(cos(a0) * 1.4, 2.0, sin(a0) * 1.4)
			var e1 := p + Vector3(cos(a1) * 1.4, 2.0, sin(a1) * 1.4)
			B.face([top, e1, e0], Vector3.UP, cloth)
			B.face([top, e0, e1], Vector3.DOWN, cloth.darkened(0.3))

static func trampoline(B: GeoBuilder, p: Vector3, r: R) -> void:
	var rad := 1.6 + r.f() * 0.6
	var pad: Color = r.pick([lin(0x2a5aa8), lin(0x3a8a3a), lin(0x2a2a2a), lin(0xc84a3a)])
	var h := 0.85
	# the mat, its padded rim, the legs, the safety-net poles
	var n := 14
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var c := p + Vector3(0, h, 0)
		B.face([c, c + Vector3(cos(a1), 0, sin(a1)) * rad * 0.86, c + Vector3(cos(a0), 0, sin(a0)) * rad * 0.86], Vector3.UP, BLACK)
		B.face([c + Vector3(cos(a0), 0, sin(a0)) * rad * 0.86, c + Vector3(cos(a1), 0, sin(a1)) * rad * 0.86,
			c + Vector3(cos(a1), 0.04, sin(a1)) * rad, c + Vector3(cos(a0), 0.04, sin(a0)) * rad], Vector3.UP, pad)
	for k in 6:
		var a := TAU * k / 6.0
		var q := p + Vector3(cos(a), 0, sin(a)) * rad
		bar(B, q, q + Vector3(0, h, 0), 0.025, STEEL)
		bar(B, q + Vector3(0, h, 0), q + Vector3(0, h + 1.7, 0), 0.02, BLACK)
	ring(B, p + Vector3(0, h + 1.7, 0), Vector3.RIGHT, Vector3.BACK, rad, 0.015, BLACK, 12)

static func swing(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var top := 2.1
	for e: float in [-1.2, 1.2]:
		var c := p + s * e
		bar(B, c - f * 0.7, c + Vector3(0, top, 0), 0.04, lin(0x6e7a3a))
		bar(B, c + f * 0.7, c + Vector3(0, top, 0), 0.04, lin(0x6e7a3a))
	bar(B, p - s * 1.3 + Vector3(0, top, 0), p + s * 1.3 + Vector3(0, top, 0), 0.05, lin(0x6e7a3a))
	for e: float in [-0.5, 0.5]:
		var c := p + s * e
		bar(B, c - s * 0.2 + Vector3(0, top, 0), c - s * 0.2 + Vector3(0, 0.45, 0), 0.008, STEEL)
		bar(B, c + s * 0.2 + Vector3(0, top, 0), c + s * 0.2 + Vector3(0, 0.45, 0), 0.008, STEEL)
		_obox(B, c + Vector3(0, 0.43, 0), s * 0.24, f * 0.12, 0.02, lin(0xc83a2a) if e < 0 else lin(0x2a5aa8))

static func sandpit(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	_obox(B, p + Vector3(0, 0.12, 0), s * 0.95, f * 0.95, 0.12, lin(0x8a6a48))
	_obox(B, p + Vector3(0, 0.13, 0), s * 0.85, f * 0.85, 0.12, lin(0xd8c89a))
	# a bucket and spade
	cyl(B, p + s * 0.3 + Vector3(0, 0.25, 0), 0.08, 0.13, r.pick([lin(0xd83a2a), lin(0xe8c030), lin(0x2a7ac8)]), 6)

static func washing_line(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var len := 4.0
	for e: float in [-0.5, 0.5]:
		var c := p + s * e * len
		bar(B, c, c + Vector3(0, 1.8, 0), 0.035, STEEL)
		bar(B, c - f * 0.5 + Vector3(0, 1.8, 0), c + f * 0.5 + Vector3(0, 1.8, 0), 0.03, STEEL)
	for l: float in [-0.35, 0.0, 0.35]:
		bar(B, p - s * len * 0.5 + f * l + Vector3(0, 1.78, 0), p + s * len * 0.5 + f * l + Vector3(0, 1.78, 0), 0.006, lin(0xdedede))
	# sheets, shirts, towels hanging from the front line
	var x := -len * 0.45
	while x < len * 0.4:
		var w := 0.35 + r.f() * 0.9
		var h := 0.4 + r.f() * 0.6
		var cloth: Color = r.pick([lin(0xf2f2ee), lin(0xf2f2ee), lin(0x6a9ad0), lin(0xd84a4a), lin(0xe8d070), lin(0x5aa070), lin(0x404858)])
		var a := p + s * x + f * 0.35 + Vector3(0, 1.77, 0)
		var b := a + s * w
		B.face([a, b, b - Vector3(0, h, 0), a - Vector3(0, h, 0)], f, cloth)
		B.face([a, a - Vector3(0, h, 0), b - Vector3(0, h, 0), b], -f, cloth)
		x += w + 0.15 + r.f() * 0.3

static func bike(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var frame: Color = r.pick([lin(0x2a2a2a), lin(0x2a5a9a), lin(0xb83a2e), lin(0xe8e4dc), lin(0x3a6a4a), lin(0xd8c8a0)])
	var wr := 0.34
	var back := p - f * 0.52 + Vector3(0, wr, 0)
	var front := p + f * 0.52 + Vector3(0, wr, 0)
	ring(B, back, f, Vector3.UP, wr, 0.012, BLACK, 10)
	ring(B, front, f, Vector3.UP, wr, 0.012, BLACK, 10)
	var seat := p - f * 0.2 + Vector3(0, 0.95, 0)
	var head := p + f * 0.38 + Vector3(0, 1.0, 0)
	var crank := p + Vector3(0, 0.32, 0)
	for e in [[back, seat], [seat, crank], [crank, back], [crank, head], [seat, head], [head, front]]:
		bar(B, e[0], e[1], 0.018, frame)
	_obox(B, seat + Vector3(0, 0.03, 0), f * 0.12, s * 0.06, 0.025, BLACK)
	bar(B, head + Vector3(0, 0.08, 0) - s * 0.28, head + Vector3(0, 0.08, 0) + s * 0.28, 0.015, BLACK)
	# a basket on the front, sometimes
	if r.f() < 0.35: _obox(B, front + Vector3(0, 0.55, 0) - f * 0.05, f * 0.17, s * 0.2, 0.12, lin(0x9a7a4a))

static func wheelie_bins(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	# Swedish households sort their rubbish: a green bin and a darker one, side by side
	for k in 2:
		var c := p + s * (k - 0.5) * 0.72
		var colr := lin(0x2e5a34) if k == 0 else lin(0x2a2c2e)
		_obox(B, c + Vector3(0, 0.5, 0), s * 0.3, f * 0.36, 0.5, colr)
		_obox(B, c + Vector3(0, 1.02, 0) - f * 0.02, s * 0.32, f * 0.4, 0.025, colr.darkened(0.2))

static func rain_butt(B: GeoBuilder, p: Vector3) -> void:
	cyl(B, p, 0.32, 0.95, lin(0x2a4a2e), 10)

static func wheelbarrow(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	_obox(B, p + Vector3(0, 0.48, 0), f * 0.42, s * 0.3, 0.14, lin(0x2a6a3a))
	ring(B, p + f * 0.55 + Vector3(0, 0.18, 0), f, Vector3.UP, 0.18, 0.03, BLACK, 8)
	for e: float in [-0.25, 0.25]:
		bar(B, p + f * 0.55 + s * e * 0.4 + Vector3(0, 0.2, 0), p - f * 0.85 + s * e + Vector3(0, 0.55, 0), 0.018, STEEL)
		bar(B, p - f * 0.3 + s * e + Vector3(0, 0.36, 0), p - f * 0.35 + s * e, 0.018, STEEL)

static func toys(B: GeoBuilder, p: Vector3, r: R) -> void:
	# a ball and a ride-on car left out on the lawn
	cyl(B, p + Vector3(0.6, 0, 0.2), 0.12, 0.24, r.pick([lin(0xe83a2a), lin(0x2a8ae8), lin(0xe8d030)]), 8)
	var body: Color = r.pick([lin(0xd8302a), lin(0xe8c020)])
	B.box(p.x - 0.35, p.y + 0.1, p.z - 0.2, p.x + 0.35, p.y + 0.35, p.z + 0.2, body)
	B.box(p.x - 0.1, p.y + 0.35, p.z - 0.18, p.x + 0.2, p.y + 0.55, p.z + 0.18, lin(0x2a2a2a))
	for e: Vector2 in [Vector2(-0.25, -0.21), Vector2(0.25, -0.21), Vector2(-0.25, 0.21), Vector2(0.25, 0.21)]:
		B.box(p.x + e.x - 0.08, p.y, p.z + e.y - 0.03, p.x + e.x + 0.08, p.y + 0.15, p.z + e.y + 0.03, BLACK)

static func hammock_chair(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	# a deck chair (solstol) with striped canvas
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var cloth: Color = r.pick([lin(0x2a5a9a), lin(0xc83a2e), lin(0x3a7a4a), lin(0xe8c040)])
	for e: float in [-0.28, 0.28]:
		bar(B, p + s * e - f * 0.5, p + s * e + f * 0.45 + Vector3(0, 0.85, 0), 0.02, lin(0xb89a70))
		bar(B, p + s * e + f * 0.4, p + s * e - f * 0.1 + Vector3(0, 0.45, 0), 0.02, lin(0xb89a70))
	B.face([p - s * 0.27 - f * 0.45 + Vector3(0, 0.15, 0), p + s * 0.27 - f * 0.45 + Vector3(0, 0.15, 0),
		p + s * 0.27 + f * 0.4 + Vector3(0, 0.8, 0), p - s * 0.27 + f * 0.4 + Vector3(0, 0.8, 0)], Vector3.UP - f, cloth)

## Furnishes a garden: x0..x1, z0..z1 is the fenced plot, (hx0..hx1, hz0..hz1) the house with a
## margin, `front` the direction toward the road. ground(x, z) gives the lawn height, ok(x, z)
## says a spot is free (not a path, a tree, a shed). B gets the props.
static func yard(B: GeoBuilder, x0: float, z0: float, x1: float, z1: float, house: Rect2, front: Vector2, seed: int, ground: Callable, col: CityCollision, ok := Callable(), washing := true) -> void:
	var r := R.new(seed)
	var used: Array = []
	var place := func(rad: float) -> Variant:
		for t in 14:
			var q := Vector2(lerpf(x0 + rad + 0.4, x1 - rad - 0.4, r.f()), lerpf(z0 + rad + 0.4, z1 - rad - 0.4, r.f()))
			if house.grow(rad).has_point(q): continue
			if ok.is_valid() and not ok.call(q, rad): continue
			var clash := false
			for u in used:
				if q.distance_to(u[0]) < rad + u[1] + 0.4: clash = true
			if clash: continue
			var gy: float = ground.call(q.x, q.y)
			if gy < 0.4: continue
			if col and col.hits(q.x, q.y, gy + 0.5, rad * 0.8): continue
			used.append([q, rad])
			return Vector3(q.x, gy + 0.13, q.y)
		return null
	var yaw0 := atan2(front.x, front.y)
	# the grill and the patio set go together, behind or beside the house
	if r.f() < 0.8:
		var p = place.call(1.8)
		if p != null:
			garden_set(B, p, yaw0 + PI / 2 * r.i(4), r)
			var g = place.call(0.5)
			if g != null:
				if r.f() < 0.55: kettle_grill(B, g)
				else: gas_grill(B, g, yaw0 + PI * r.i(2))
	var menu := ["trampoline", "swing", "sandpit", "bike", "bike", "barrow", "toys", "chair", "chair"]
	if washing: menu.append("washing")
	var n := 2 + r.i(4)
	for k in n:
		var what: String = r.pick(menu)
		var yaw := yaw0 + r.f() * TAU
		match what:
			"trampoline":
				var p = place.call(2.3)
				if p != null:
					trampoline(B, p, r)
					if col: col.add_circle(p.x, p.z, 2.0, p.y, p.y + 0.9)
			"swing":
				var p = place.call(1.6)
				if p != null: swing(B, p, yaw)
			"sandpit":
				var p = place.call(1.1)
				if p != null: sandpit(B, p, yaw, r)
			"washing":
				var p = place.call(2.2)
				if p != null: washing_line(B, p, yaw, r)
			"bike":
				var p = place.call(0.7)
				if p != null:
					bike(B, p, yaw, r)
			"barrow":
				var p = place.call(0.8)
				if p != null: wheelbarrow(B, p, yaw)
			"toys":
				var p = place.call(0.8)
				if p != null: toys(B, p, r)
			"chair":
				var p = place.call(0.6)
				if p != null: hammock_chair(B, p, yaw, r)

## Wrapped silage bales (the white "tractor eggs"), in a row along a field edge from a toward b.
static func bales(B: GeoBuilder, a: Vector2, b: Vector2, ground: Callable, seed: int) -> void:
	var r := R.new(seed)
	var dir := (b - a).normalized()
	var n := 3 + r.i(6)
	var white := lin(0xeceeea) if r.f() < 0.8 else lin(0x2a2c2a)
	for k in n:
		var q := a + dir * k * 1.6 + Vector2(dir.y, -dir.x) * (r.f() - 0.5) * 0.4
		var gy: float = ground.call(q.x, q.y)
		lying(B, Vector3(q.x, gy + 0.62, q.y), Vector3(dir.x, 0, dir.y), 0.62, 1.2, white, white.darkened(0.15), 12)

## An upturned rowing boat drawn up on a shore at p, pointing along yaw.
static func upturned_boat(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var hull: Color = r.pick([lin(0xe8e4dc), lin(0x8a2a22), lin(0x2a4a6a), lin(0x3a6a4a)])
	var L := 1.9
	var top := p + Vector3(0, 0.55, 0)
	B.face([top - f * L, top + f * L * 0.8, p + f * L + s * 0.0 + Vector3(0, 0.3, 0)], s, hull)
	for e: float in [-1.0, 1.0]:
		B.face([top - f * L * 0.9, top + f * L * 0.8, p + f * L * 0.75 + s * e * 0.5, p - f * L * 0.9 + s * e * 0.6], s * e + Vector3(0, 0.5, 0), hull)
	B.face([top - f * L * 0.9, p - f * L * 0.9 + s * 0.6, p - f * L * 0.9 - s * 0.6], -f, hull.darkened(0.2))

# ---------- in front of shops ----------
## What stands outside a small shop: a bike rack (with bikes), a pavement sign, flower tubs, a
## bench, the yellow post box on the wall, an ice-cream flag. c is the middle of the shop front on
## the ground, right runs along the front, out away from it; set picks the sign language.
static func shop_front(B: GeoBuilder, c: Vector3, right: Vector3, out: Vector3, seed: int, set_name: String, ground: Callable) -> void:
	var r := R.new(seed)
	var at := func(along: float, off: float) -> Vector3:
		var q := c + right * along + out * off
		return Vector3(q.x, ground.call(q.x, q.z), q.z)
	# bike rack with a few bikes
	var rk: Vector3 = at.call(-4.0, 2.2)
	for k in 5:
		var q := rk + right * (k - 2) * 0.6
		ring(B, q + Vector3(0, 0.35, 0), out, Vector3.UP, 0.33, 0.015, STEEL, 8)
	var yaw := atan2(out.x, out.z)
	for k in 1 + r.i(3):
		bike(B, rk + right * (r.i(5) - 2) * 0.6 + out * 0.15, yaw, r)
	# a pavement sign (A-frame) with a sign face both sides
	var ap: Vector3 = at.call(2.5 + r.f(), 1.6)
	var fr := Vector3(0, 0, 0)
	for e: float in [-1.0, 1.0]:
		var base := ap + out * e * 0.3
		var top := ap + Vector3(0, 1.0, 0)
		B.face([base - right * 0.32, base + right * 0.32, top + right * 0.32, top - right * 0.32], out * e + Vector3(0, 0.3, 0), lin(0x1e1f20))
		Signs.add(ap + out * e * 0.16 + Vector3(0, 0.55, 0), right * e, (out * e + Vector3(0, 0.3, 0)).normalized(), 0.58, 0.145, Signs.pick(set_name, seed / 3 + 1), 0.0)
	# flower tubs either side of the door
	for e: float in [-1.0, 1.0]:
		var fp: Vector3 = at.call(e * 1.4, 0.6)
		cyl(B, fp, 0.3, 0.45, lin(0x5a5d61), 8)
		cyl(B, fp + Vector3(0, 0.45, 0), 0.26, 0.18, r.pick([lin(0xd84a5a), lin(0xe8c040), lin(0xf2f0ea), lin(0x9a5ac8)]), 8)
	# a bench, sometimes an ice-cream flag
	# (one in three is a café: two little tables with chairs where the bench would be)
	var cafe := absi(hash(seed * 31 + 7)) % 3 == 0
	if r.f() < 0.6 and not cafe:
		var bp: Vector3 = at.call(5.0, 1.0)
		_obox(B, bp + Vector3(0, 0.45, 0), right * 0.8, out * 0.22, 0.03, lin(0x8a6a48))
		_obox(B, bp + Vector3(0, 0.75, 0) - out * 0.22, right * 0.8, out * 0.03, 0.2, lin(0x8a6a48))
		for e: float in [-0.7, 0.7]:
			bar(B, bp + right * e, bp + right * e + Vector3(0, 0.45, 0), 0.03, BLACK)
		for e: float in [-0.4, 0.4]: seat(bp + right * e + out * 0.03, yaw)
	if cafe:
		var cr := R.new(seed * 13 + 5)
		var tone: Color = cr.pick([BLACK, lin(0x2a4a3a), lin(0xd8d4cc), lin(0x8a5a3a)])
		for k in 2:
			bistro(B, at.call(4.4 + k * 1.9, 1.1), right, tone)
	if r.f() < 0.5:
		var gp: Vector3 = at.call(-1.0, 2.6)
		bar(B, gp, gp + Vector3(0, 2.6, 0), 0.025, STEEL)
		var fl := gp + Vector3(0, 2.55, 0)
		B.face([fl, fl + right * 0.5, fl + right * 0.5 - Vector3(0, 1.7, 0), fl - Vector3(0, 1.7, 0)], out, lin(0xf2f0ea))
		B.face([fl, fl - Vector3(0, 1.7, 0), fl + right * 0.5 - Vector3(0, 1.7, 0), fl + right * 0.5], -out, lin(0xf2f0ea))
		cyl(B, fl + right * 0.25 - Vector3(0, 0.6, 0) + out * 0.01, 0.15, 0.02, lin(0xd84a5a), 8, false)
	# the post box on the wall
	if r.f() < 0.5:
		var pb := c + right * (3.0 + r.f()) + Vector3(0, 1.1, 0) + out * 0.15
		var gy: float = ground.call(pb.x, pb.z)
		B.box(pb.x - 0.2, gy + 1.0, pb.z - 0.2, pb.x + 0.2, gy + 1.6, pb.z + 0.2, lin(0xe8b818))

## A little round café table with a chair either side (along `right`), both registered as seats.
static func bistro(B: GeoBuilder, p: Vector3, right: Vector3, tone: Color) -> void:
	cyl(B, p, 0.04, 0.72, tone, 6)
	cyl(B, p, 0.22, 0.03, tone, 8)
	cyl(B, p + Vector3(0, 0.72, 0), 0.34, 0.03, lin(0xe8e4dc), 12)
	for e: float in [-1.0, 1.0]:
		var cp := p + right * e * 0.62
		var f := -right * e                       # the way the sitter faces
		var s := Vector3(f.z, 0, -f.x)
		_obox(B, cp + Vector3(0, 0.45, 0), s * 0.2, f * 0.2, 0.02, tone)
		for q: Vector2 in [Vector2(-0.16, -0.16), Vector2(0.16, -0.16), Vector2(-0.16, 0.16), Vector2(0.16, 0.16)]:
			bar(B, cp + s * q.x + f * q.y, cp + s * q.x + f * q.y + Vector3(0, 0.44, 0), 0.015, tone)
		_obox(B, cp - f * 0.19 + Vector3(0, 0.72, 0), s * 0.2, f * 0.015, 0.25, tone)
		seat(cp + f * 0.02, atan2(f.x, f.z), 2)
	# a cup or two on the table
	B.box(p.x - 0.1, p.y + 0.75, p.z - 0.04, p.x - 0.03, p.y + 0.82, p.z + 0.03, lin(0xf2f0ea))

# ---------- the Swedish countryside ----------
## Rings people dance round (a midsummer pole): [Vector3 centre on the ground, radius]. People
## turns each into a little circular route, thickly filled.
static var RINGS: Array = []

## A midsommarstång: a tall pole wound with birch leaves and flowers, a crossbar near the top with a
## leafy wreath hanging from each end, a little wreath on top, and blue and yellow ribbons.
static func maypole(B: GeoBuilder, p: Vector3, yaw: float, h := 8.0) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var leaf := lin(0x3e6a2a)
	var leaf2 := lin(0x58843a)
	var blooms := [lin(0xf2f0e8), lin(0xf2c81e), lin(0x6a4ab0), lin(0xd84a3a), lin(0xe080b0)]
	cyl(B, p, 0.16, h, leaf, 8)
	# the leaves wound round the pole, a lighter green spiral, and flowers stuck in all the way up
	for k in int(h * 5):
		var t := float(k) / (h * 5)
		var a := t * h * 2.2
		var q := p + Vector3(cos(a) * 0.17, t * h, sin(a) * 0.17)
		B.box(q.x - 0.07, q.y, q.z - 0.07, q.x + 0.07, q.y + 0.16, q.z + 0.07, leaf2)
		if k % 3 == 0:
			var c: Color = blooms[k % blooms.size()]
			B.box(q.x - 0.045, q.y + 0.05, q.z - 0.045, q.x + 0.045, q.y + 0.12, q.z + 0.045, c)
	# the crossbar, and the two big wreaths hanging from it
	var bar_y := p.y + h * 0.78
	_obox(B, Vector3(p.x, bar_y - 0.12, p.z), s * 1.9, f * 0.12, 0.24, leaf)
	for e: float in [-1.0, 1.0]:
		var wc := Vector3(p.x, bar_y - 1.25, p.z) + s * e * 1.55
		bar(B, Vector3(p.x, bar_y - 0.1, p.z) + s * e * 1.55, wc + Vector3(0, 0.95, 0), 0.03, leaf)
		ring(B, wc, s, Vector3.UP, 0.95, 0.16, leaf, 16)
		for k in 8:
			var a := TAU * k / 8
			var q := wc + s * cos(a) * 0.95 + Vector3(0, sin(a) * 0.95, 0)
			B.box(q.x - 0.07, q.y - 0.07, q.z - 0.07, q.x + 0.07, q.y + 0.07, q.z + 0.07, blooms[k % blooms.size()])
		# ribbons fluttering from the bottom of the wreath
		for r in 2:
			var top := wc - Vector3(0, 0.95, 0) + s * (r - 0.5) * 0.2
			var col := lin(0x1a5aa8) if r == 0 else lin(0xf2c81e)
			B.face([top - f * 0.04, top + f * 0.04, top + f * 0.04 + Vector3(0, -1.1, 0) + s * e * 0.25, top - f * 0.04 + Vector3(0, -1.1, 0) + s * e * 0.25], s, col)
			B.face([top + f * 0.04, top - f * 0.04, top - f * 0.04 + Vector3(0, -1.1, 0) + s * e * 0.25, top + f * 0.04 + Vector3(0, -1.1, 0) + s * e * 0.25], -s, col)
	ring(B, p + Vector3(0, h + 0.2, 0), s, f, 0.35, 0.09, leaf2, 10)
	# a flag on top
	bar(B, p + Vector3(0, h, 0), p + Vector3(0, h + 0.9, 0), 0.02, lin(0xe8e4dc))

## The midsummer table: a long trestle table in white cloth with benches both sides (seats for
## People), dishes of herring and potatoes, strawberries, jugs, and a birch-twig vase.
static func long_table(B: GeoBuilder, p: Vector3, dir: Vector3, L: float) -> void:
	var s := Vector3(-dir.z, 0, dir.x)
	var wood := lin(0x8a6a48)
	var cloth := lin(0xf4f2ec)
	_obox(B, p + Vector3(0, 0.74, 0), dir * L * 0.5, s * 0.45, 0.03, cloth)
	for e: float in [-1.0, 1.0]:
		var side := s * e
		_obox(B, p + side * 0.47 + Vector3(0, 0.55, 0), dir * L * 0.5, side * 0.02 * e * e, 0.2, cloth)  # the cloth hanging down
		_obox(B, p + side * 0.85 + Vector3(0, 0.43, 0), dir * L * 0.5, s * 0.15, 0.03, wood)
		for k in int(L / 1.2):
			var at := -L * 0.5 + 0.6 + k * 1.2
			seat(p + dir * at + side * 0.9, atan2(-side.x, -side.z), 2)
			# a plate and a glass at each place
			var pl := p + dir * at + side * 0.28 + Vector3(0, 0.77, 0)
			cyl(B, pl, 0.12, 0.012, lin(0xffffff), 8)
			cyl(B, pl + dir * 0.2 + side * 0.08, 0.03, 0.1, lin(0xd8e8e8), 6)
	for k in int(L / 0.8):
		var at := -L * 0.5 + 0.4 + k * 0.8
		var q := p + dir * at + Vector3(0, 0.77, 0)
		match k % 4:
			0: cyl(B, q, 0.13, 0.05, lin(0xd84a3a), 8)                       # strawberries
			1: cyl(B, q, 0.12, 0.06, lin(0xe8d070), 8)                       # new potatoes
			2: cyl(B, q, 0.05, 0.22, lin(0xe8f0f0), 6)                       # a jug
			_:
				cyl(B, q, 0.05, 0.15, lin(0x3a6a8a), 6)                      # a vase of flowers
				for j in 4: B.box(q.x - 0.03 + j * 0.02, q.y + 0.15, q.z - 0.02, q.x - 0.01 + j * 0.02, q.y + 0.3, q.z + 0.02, [lin(0xf2f0e8), lin(0x6a4ab0), lin(0xf2c81e), lin(0xd84a3a)][j])

## A hässja: hay hung up to dry on wires between posts, a long tent-shaped ridge of hay in a field.
static func hassja(B: GeoBuilder, a: Vector3, b: Vector3, ground: Callable) -> void:
	var L := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var d := (b - a); d.y = 0; d = d.normalized()
	var s := Vector3(-d.z, 0, d.x)
	var hay := lin(0x9a8c50)
	var n := maxi(2, int(L / 2.0))
	for k in n + 1:
		var q := a + d * L * k / n
		q.y = ground.call(q.x, q.z)
		bar(B, q, q + Vector3(0, 1.75, 0), 0.04, lin(0x6a5a44))
		if k == 0: continue
		var p0 := a + d * L * (k - 1) / n
		p0.y = ground.call(p0.x, p0.z)
		var t0 := p0 + Vector3(0, 1.65, 0)
		var t1 := q + Vector3(0, 1.65, 0)
		# each span hung in strips of hay, ragged along the bottom, some greener, some sun-bleached
		var strips := 8
		for e: float in [-1.0, 1.0]:
			for j in strips:
				var hs := absi(hash(Vector3i(int(q.x * 10.0), int(q.z * 10.0), j + int(e) * 10)))
				var u0 := float(j) / strips
				var u1 := float(j + 1) / strips
				var c := City.finish(hay.lerp(lin(0x6a7a3a), float(hs % 5) / 9.0).lerp(lin(0xc8b880), float((hs / 7) % 3) / 8.0).darkened(float((hs / 5) % 4) * 0.06), "boards")
				var a0 := t0.lerp(t1, u0)
				var a1 := t0.lerp(t1, u1)
				var drop0 := 0.12 + float((hs / 20) % 10) / 25.0
				var drop1 := 0.12 + float((hs / 200) % 10) / 25.0
				var b0 := p0.lerp(q, u0) + s * e * (0.55 + float(hs % 3) * 0.03) + Vector3(0, drop0, 0)
				var b1 := p0.lerp(q, u1) + s * e * (0.55 + float((hs / 3) % 3) * 0.03) + Vector3(0, drop1, 0)
				var nv := (s * e + Vector3(0, 0.6, 0)).normalized()
				B.face([a0, a1, b1, b0], nv, c)
				B.face([a1, a0, b0, b1], -nv, c.darkened(0.35))
	for q: Vector3 in [a, b]:
		var gq := Vector3(q.x, ground.call(q.x, q.z), q.z)
		B.face([gq + Vector3(0, 1.65, 0), gq + s * 0.55 + Vector3(0, 0.25, 0), gq - s * 0.55 + Vector3(0, 0.25, 0)], d, hay.darkened(0.15))

## A lone red barn (lada) in the fields: Falu red boards, white corner boards and barge boards,
## a big double door and a grey tin roof. Returns its footprint for collision.
static func barn(B: GeoBuilder, p: Vector3, yaw: float, seed: int) -> Rect2:
	var r := R.new(seed)
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var hl := 5.0 + r.f() * 3.0         # half length along s
	var hd := 3.5 + r.f() * 1.0         # half depth along f
	var wh := 3.2 + r.f() * 0.8
	var red := City.finish(lin(0x8b2a1f).darkened(r.f() * 0.15), "boards")
	var white := lin(0xe8e4dc)
	var roof := City.finish(lin(0x5a5c5e) if r.f() < 0.6 else lin(0x6a2a22), "roof")
	_obox(B, p - Vector3(0, 0.6, 0), s * hl, f * hd, wh + 0.6, red)
	var ridge := wh + hd * 0.85
	for e: float in [-1.0, 1.0]:
		var g := p + s * e * hl
		B.face([g - f * hd + Vector3(0, wh, 0), g + f * hd + Vector3(0, wh, 0), g + Vector3(0, ridge, 0)], s * e, red)
		var e0 := p + f * e * (hd + 0.4) + Vector3(0, wh - 0.3, 0)
		var top := p + Vector3(0, ridge + 0.05, 0)
		var n := (f * e * 0.85 + Vector3.UP).normalized()
		B.face([e0 - s * (hl + 0.4), e0 + s * (hl + 0.4), top + s * (hl + 0.4), top - s * (hl + 0.4)], n, roof)
		B.face([e0 + s * (hl + 0.4), e0 - s * (hl + 0.4), top - s * (hl + 0.4), top + s * (hl + 0.4)], -n, roof.darkened(0.4))
		# white corner boards
		for c: float in [-1.0, 1.0]:
			var cp := p + s * e * (hl + 0.02) + f * c * (hd + 0.02)
			B.box(cp.x - 0.1, p.y, cp.z - 0.1, cp.x + 0.1, p.y + wh, cp.z + 0.1, white)
		# barge boards up the gables
		var g0 := p + s * e * (hl + 0.05)
		bar(B, g0 - f * (hd + 0.4) + Vector3(0, wh - 0.3, 0), g0 + Vector3(0, ridge + 0.05, 0), 0.07, white)
		bar(B, g0 + f * (hd + 0.4) + Vector3(0, wh - 0.3, 0), g0 + Vector3(0, ridge + 0.05, 0), 0.07, white)
	# the big double door on the long side, framed white with the diagonal braces
	var dc := p + f * (hd + 0.03)
	var dw := 1.6
	_obox(B, dc + Vector3(0, 0, 0), s * dw, f * 0.03, 2.8, red.darkened(0.1))
	for e: float in [-1.0, 1.0]:
		bar(B, dc + s * e * dw, dc + s * e * dw + Vector3(0, 2.8, 0), 0.06, white)
		bar(B, dc + s * e * dw + Vector3(0, 0.1, 0) + f * 0.02, dc + Vector3(0, 2.7, 0) + f * 0.02, 0.05, white)
	bar(B, dc + Vector3(0, 2.85, 0) - s * dw, dc + Vector3(0, 2.85, 0) + s * dw, 0.06, white)
	bar(B, dc - s * 0.02, dc - s * 0.02 + Vector3(0, 2.8, 0), 0.04, white)
	# a little hay-loft hatch in the gable
	var hp := p + s * (hl + 0.03) + Vector3(0, wh + 0.6, 0)
	_obox(B, hp, f * 0.5, s * 0.02, 0.5, red.darkened(0.25))
	var lo := p - s * hl - f * hd
	var hi := p + s * hl + f * hd
	return Rect2(minf(lo.x, hi.x), minf(lo.z, hi.z), absf(hi.x - lo.x), absf(hi.z - lo.z))

## A glacial erratic (flyttblock): a big rounded granite boulder, grey with a pink cast, mottled
## with lichen. r is its rough radius.
static func boulder(B: GeoBuilder, p: Vector3, r: float, seed: int) -> void:
	var rr := R.new(seed)
	var ns := 16
	var nr := 9
	var rad := []
	for j in nr + 1:
		var row := []
		for i in ns: row.append(1.0 + (rr.f() - 0.5) * 0.22)
		rad.append(row)
	var base: Color = rr.pick([lin(0x6a6460), lin(0x746660), lin(0x5e5c5a), lin(0x7a6e66)])
	var squash := 0.7 + rr.f() * 0.25
	var stretch := 1.0 + rr.f() * 0.5
	var yaw := rr.f() * TAU
	var pt := func(i: int, j: int) -> Vector3:
		var th := PI * float(j) / nr                 # 0 top .. PI bottom
		var ph := TAU * float(i % ns) / ns + yaw
		var k: float = rad[j][i % ns] * r
		return p + Vector3(cos(ph) * sin(th) * k * stretch, cos(th) * k * squash + r * squash * 0.35, sin(ph) * sin(th) * k)
	var centre := p + Vector3(0, r * squash * 0.35, 0)
	# smooth-shaded: each corner's normal points out from the middle (squashed like the stone)
	var nv := func(q: Vector3) -> Vector3:
		var d := q - centre
		return Vector3(d.x / (stretch * stretch), d.y / (squash * squash), d.z).normalized()
	for j in nr:
		for i in ns:
			var a: Vector3 = pt.call(i, j)
			var b: Vector3 = pt.call(i + 1, j)
			var c: Vector3 = pt.call(i + 1, j + 1)
			var d: Vector3 = pt.call(i, j + 1)
			var out := ((a + b + c + d) * 0.25 - centre).normalized()
			var hs := absi(hash(Vector3i(seed, i, j)))
			var c0: Color = base.darkened(0.08 * (hs % 3) / 2.0)
			if j >= nr - 3: c0 = c0.darkened(0.15).lerp(lin(0x3a4a26), 0.25)      # damp and mossy low down
			c0 = City.finish(c0, "rock")
			B.smooth_tri(a, b, c, nv.call(a), nv.call(b), nv.call(c), out, c0)
			B.smooth_tri(a, c, d, nv.call(a), nv.call(c), nv.call(d), out, c0)

# ---------- Finnish Lapland ----------
## A reindeer (poro): grey-brown with a pale neck and belly, antlers branching up and forward.
## grazing lowers the head to dig in the snow.
static func reindeer(B: GeoBuilder, p: Vector3, yaw: float, seed: int, grazing := false) -> void:
	var r := R.new(seed)
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var coat: Color = r.pick([lin(0x6a5a4a), lin(0x5a4c40), lin(0x7a6a58), lin(0x8a8278), lin(0x4a3e34)])
	var pale := lin(0xd8d0c4)
	var k := 0.85 + r.f() * 0.25
	var body := p + Vector3(0, 0.95 * k, 0)
	_obox(B, body, f * 0.62 * k, s * 0.22 * k, 0.24 * k, coat)
	_obox(B, body - Vector3(0, 0.2 * k, 0), f * 0.5 * k, s * 0.2 * k, 0.06 * k, pale)       # belly
	for e: Vector2 in [Vector2(0.48, 1), Vector2(0.48, -1), Vector2(-0.48, 1), Vector2(-0.48, -1)]:
		var lp := p + f * e.x * k + s * e.y * 0.14 * k
		bar(B, lp, lp + Vector3(0, 0.98 * k, 0), 0.045 * k, coat.darkened(0.2))
		B.box(lp.x - 0.05, lp.y, lp.z - 0.05, lp.x + 0.05, lp.y + 0.12, lp.z + 0.05, pale)
	# the neck and head, up or down to the snow
	var neck0 := body + f * 0.55 * k + Vector3(0, 0.12 * k, 0)
	var head := neck0 + (f * 0.45 + Vector3(0, -0.85, 0)) * k if grazing else neck0 + (f * 0.25 + Vector3(0, 0.42, 0)) * k
	bar(B, neck0, head, 0.12 * k, pale)
	var hd := (f * 0.25 + Vector3(0, -0.2 if grazing else -0.05, 0)).normalized()
	bar(B, head, head + hd * 0.32 * k, 0.07 * k, coat)
	B.box(head.x + hd.x * 0.3 * k - 0.04, head.y + hd.y * 0.3 * k - 0.04, head.z + hd.z * 0.3 * k - 0.04,
		head.x + hd.x * 0.3 * k + 0.04, head.y + hd.y * 0.3 * k + 0.02, head.z + hd.z * 0.3 * k + 0.04, lin(0x2a2420))
	# antlers: two beams sweeping back and up, with tines
	var ant := lin(0xb8a888)
	var big := 0.6 + r.f() * 0.6
	for e: float in [-1.0, 1.0]:
		var a0 := head + Vector3(0, 0.08, 0) + s * e * 0.06
		var a1 := a0 + (s * e * 0.2 - f * 0.25 + Vector3(0, 0.45, 0)) * big
		var a2 := a1 + (s * e * 0.1 + f * 0.15 + Vector3(0, 0.35, 0)) * big
		bar(B, a0, a1, 0.018, ant)
		bar(B, a1, a2, 0.015, ant)
		bar(B, a1, a1 + (f * 0.22 + Vector3(0, 0.12, 0)) * big, 0.012, ant)
		bar(B, a2, a2 + (f * 0.15 + s * e * 0.08 + Vector3(0, 0.1, 0)) * big, 0.011, ant)
		bar(B, a0 + (a1 - a0) * 0.3, a0 + (a1 - a0) * 0.3 + (f * 0.2 + Vector3(0, 0.05, 0)) * big, 0.012, ant)
	# a tuft of a tail
	var tl := body - f * 0.62 * k + Vector3(0, 0.1, 0)
	B.box(tl.x - 0.05, tl.y - 0.1, tl.z - 0.05, tl.x + 0.05, tl.y + 0.05, tl.z + 0.05, pale)

## A kota: the Lappish hut, a cone of split logs round a smoke hole, a low door, snow banked at its
## foot. Returns where the smoke comes out.
static func kota(B: GeoBuilder, p: Vector3, yaw: float, r: float) -> Vector3:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var h := r * 1.5
	var n := 14
	var top := p + Vector3(0, h, 0)
	var wood := lin(0x6a5038)
	for k in n:
		var a0 := TAU * k / n + yaw
		var a1 := TAU * (k + 1) / n + yaw
		var e0 := p + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var e1 := p + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var t0 := p + Vector3(cos(a0) * 0.35, h * 0.92, sin(a0) * 0.35)
		var t1 := p + Vector3(cos(a1) * 0.35, h * 0.92, sin(a1) * 0.35)
		var nrm := Vector3(cos((a0 + a1) * 0.5), 0.55, sin((a0 + a1) * 0.5)).normalized()
		B.face([e0, e1, t1, t0], nrm, City.finish(wood.darkened(0.08 * (k % 3)), "boards"))
		B.face([e1, e0, t0, t1], -nrm, lin(0x2a2018))
		# snow banked at the foot, and lying on the lower boards
		var s0 := e0.lerp(t0, 0.18)
		var s1 := e1.lerp(t1, 0.18)
		B.face([e0 + nrm * 0.05, e1 + nrm * 0.05, s1 + nrm * 0.05, s0 + nrm * 0.05], nrm, lin(0xe8eef2))
		# the poles sticking out at the top
		bar(B, t0, top + (t0 - p - Vector3(0, h * 0.92, 0)) * 0.6 + Vector3(0, 0.3, 0), 0.04, wood.darkened(0.3))
	# the door: a dark low opening framed in logs
	var d := p + f * r * 0.98
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	B.face([d - s * 0.45, d + s * 0.45, d + s * 0.4 + Vector3(0, 1.55, 0) - f * 0.35, d - s * 0.4 + Vector3(0, 1.55, 0) - f * 0.35], f, lin(0x1a1410))
	return top + Vector3(0, 0.2, 0)

## A laavu: an open lean-to shelter of logs facing a fire ring, a bench of logs inside, firewood
## stacked at the side; the fire itself glows in G. Returns the fire's spot (for smoke).
static func laavu(B: GeoBuilder, G: GeoBuilder, p: Vector3, yaw: float) -> Vector3:
	var f := Vector3(sin(yaw), 0, cos(yaw))       # the open side faces f
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var wood := lin(0x7a5a3e)
	var hw := 2.2
	# the back wall, sloping roof up to the front beam, and the two triangle sides
	var back_lo := p - f * 1.4
	var front_hi := p + f * 0.9 + Vector3(0, 2.3, 0)
	var back_hi := back_lo + Vector3(0, 0.9, 0)
	for k in 7:
		var y := 0.13 * k
		lying(B, back_lo + Vector3(0, y + 0.07, 0), s, 0.07, hw * 2.0, wood.darkened(0.06 * (k % 2)), lin(0xb89a70), 6)
	var roof := City.finish(lin(0x5a4636), "boards")
	B.face([back_hi - s * hw, back_hi + s * hw, front_hi + s * hw, front_hi - s * hw], (f * 0.6 + Vector3.UP).normalized(), roof)
	B.face([back_hi + s * hw, back_hi - s * hw, front_hi - s * hw, front_hi + s * hw], -(f * 0.6 + Vector3.UP).normalized(), wood.darkened(0.3))
	var snow := lin(0xe8eef2)
	B.face([back_hi - s * hw + Vector3(0, 0.08, 0), back_hi + s * hw + Vector3(0, 0.08, 0), front_hi + s * hw + Vector3(0, 0.08, 0), front_hi - s * hw + Vector3(0, 0.08, 0)], (f * 0.6 + Vector3.UP).normalized(), snow)
	for e: float in [-1.0, 1.0]:
		var sp := s * e * hw
		B.face([back_lo + sp, p + f * 0.9 + sp, front_hi + sp, back_hi + sp], s * e, City.finish(wood, "boards"))
		B.face([p + f * 0.9 + sp, back_lo + sp, back_hi + sp, front_hi + sp], -s * e, wood.darkened(0.3))
		bar(B, p + f * 0.9 + sp, front_hi + sp, 0.08, wood.darkened(0.15))
	lying(B, p - f * 0.6 + Vector3(0, 0.32, 0), s, 0.16, hw * 1.7, wood, lin(0xb89a70), 8)   # the log bench
	# the fire ring of stones in front, logs in a tent, the glowing embers and flames
	var fp := p + f * 2.6
	for k in 9:
		var a := TAU * k / 9
		var q := fp + Vector3(cos(a) * 0.62, 0, sin(a) * 0.62)
		B.box(q.x - 0.13, q.y - 0.05, q.z - 0.13, q.x + 0.13, q.y + 0.16, q.z + 0.13, lin(0x6a6866).darkened(0.1 * (k % 3)))
	for k in 5:
		var a := TAU * k / 5
		bar(B, fp + Vector3(cos(a) * 0.4, 0.02, sin(a) * 0.4), fp + Vector3(0, 0.6, 0), 0.05, lin(0x3a2a1e))
	G.box(fp.x - 0.3, fp.y, fp.z - 0.3, fp.x + 0.3, fp.y + 0.1, fp.z + 0.3, Color(lin(0xff5a10), 0.5))
	_pool(fp, 4.5, 0.9)
	for k in 4:
		var a := TAU * k / 4 + 0.3
		var fl := fp + Vector3(cos(a) * 0.12, 0.08, sin(a) * 0.12)
		G.face([fl - s * 0.12, fl + s * 0.12, fl + Vector3(0, 0.55 - 0.1 * k, 0)], f, Color(lin([0xffa020, 0xff7a10, 0xffc040, 0xff6010][k]), 0.5))
		G.face([fl + s * 0.12, fl - s * 0.12, fl + Vector3(0, 0.55 - 0.1 * k, 0)], -f, Color(lin([0xffa020, 0xff7a10, 0xffc040, 0xff6010][k]), 0.5))
	# a stack of firewood at the side, and a chopping block with the axe in it
	var wp := p + s * (hw + 0.7) - f * 0.6
	for k in 4:
		for j in 4 - k:
			lying(B, wp + Vector3(0, 0.12 + k * 0.22, 0) + f * (j - (3 - k) * 0.5) * 0.24, s, 0.11, 0.9, lin(0x8a6a4a), lin(0xd8c090), 6)
	var cb := p + s * (hw + 0.9) + f * 1.6
	cyl(B, cb, 0.25, 0.5, lin(0x7a5a3e), 8)
	bar(B, cb + Vector3(0.05, 0.5, 0), cb + Vector3(0.25, 1.0, 0.1), 0.025, lin(0x8a6a4a))
	return fp + Vector3(0, 0.6, 0)

## A glass igloo (lasi-iglu) for watching the northern lights from bed: a white-framed dome of
## glass with a small timber entrance, snow heaped round the foot. The glass is drawn in G, lit
## warm from inside at night.
static func glass_igloo(B: GeoBuilder, G: GeoBuilder, p: Vector3, yaw: float, r: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var ns := 12
	var nr := 4
	var frame := lin(0xf0f0ee)
	var glass := Color(lin(0x1a2a38), 1.0)
	var pt := func(i: int, j: int) -> Vector3:
		var th := PI * 0.5 * float(j) / nr
		var ph := TAU * float(i) / ns + yaw
		return p + Vector3(cos(ph) * cos(th) * r, sin(th) * r * 0.9 + 0.35, sin(ph) * cos(th) * r)
	for j in nr:
		for i in ns:
			var a: Vector3 = pt.call(i, j)
			var b: Vector3 = pt.call(i + 1, j)
			var c: Vector3 = pt.call(i + 1, j + 1)
			var d: Vector3 = pt.call(i, j + 1)
			var nrm := ((a + b + c + d) * 0.25 - p).normalized()
			if j == nr - 1:
				G.face([a, b, c], nrm, glass)
			else:
				G.face([a, b, c, d], nrm, glass)
			bar(B, a, b, 0.035, frame)
			bar(B, a, d, 0.035, frame)
	_pool(p, r + 3.5)
	# the snowy base ring and the entrance porch
	ring(B, p + Vector3(0, 0.15, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), r + 0.1, 0.35, lin(0xe8eef2), 16)
	var e := p + f * (r + 0.4)
	_obox(B, e, s * 0.7, f * 0.6, 2.1, City.finish(lin(0x4a3a2c), "boards"))
	_obox(B, e + Vector3(0, 2.1, 0), s * 0.85, f * 0.75, 0.15, lin(0xe8eef2))
	G.box(e.x + f.x * 0.6 - 0.35, e.y + 0.0, e.z + f.z * 0.6 - 0.35, e.x + f.x * 0.62 + 0.35, e.y + 1.9, e.z + f.z * 0.62 + 0.35, Color(lin(0x2a2018), 0.0))
	G.box(e.x + f.x * 0.65 + s.x * 0.5 - 0.08, e.y + 1.9, e.z + f.z * 0.65 + s.z * 0.5 - 0.08, e.x + f.x * 0.65 + s.x * 0.5 + 0.08, e.y + 2.06, e.z + f.z * 0.65 + s.z * 0.5 + 0.08, Color(lin(0xffd890), 0.5))

# ---------- Norway ----------
## Hiking trails People walks: [PackedVector2Array, ground Callable].
static var TRAILS: Array = []

## A varde: a cairn of piled stones along a mountain path, the DNT's red T painted on top.
static func cairn(B: GeoBuilder, p: Vector3, h: float, seed: int) -> void:
	var r := R.new(seed)
	var y := p.y - 0.1
	var w := h * 0.45
	while y < p.y + h:
		var k := 1.0 - (y - p.y) / (h * 1.15)
		var sw := w * k * (0.8 + r.f() * 0.3)
		var sh := 0.15 + r.f() * 0.12
		var o := Vector3((r.f() - 0.5) * 0.08, 0, (r.f() - 0.5) * 0.08)
		B.box(p.x + o.x - sw, y, p.z + o.z - sw * (0.8 + r.f() * 0.3), p.x + o.x + sw, y + sh, p.z + o.z + sw, lin(0x7a7672).darkened(r.f() * 0.25).lerp(lin(0x9a9a78), r.f() * 0.2))
		y += sh * 0.92
	# the red T on the top stone
	B.box(p.x - 0.14, y - 0.02, p.z - 0.03, p.x + 0.14, y + 0.015, p.z + 0.03, lin(0xc8281e))
	B.box(p.x - 0.03, y - 0.02, p.z - 0.03, p.x + 0.03, y + 0.015, p.z + 0.18, lin(0xc8281e))

## A stabbur: the farm's storehouse up on stone-footed posts against the mice, a log upper floor
## jutting out over the lower one, a turf roof, steps up to the door left standing apart.
static func stabbur(B: GeoBuilder, p: Vector3, yaw: float, seed: int) -> Rect2:
	var r := R.new(seed)
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var tar := lin(0x4a3424) if r.f() < 0.6 else lin(0x8b2a1f)
	var logs := City.finish(tar, "clapboard")
	var hw := 2.2
	var hd := 1.8
	var post_h := 0.9
	for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, -1), Vector2(0, 1)]:
		var q := p + s * e.x * (hw - 0.3) + f * e.y * (hd - 0.3)
		B.box(q.x - 0.2, q.y - 0.4, q.z - 0.2, q.x + 0.2, q.y + 0.25, q.z + 0.2, lin(0x7a7672))       # stone foot
		B.box(q.x - 0.14, q.y + 0.25, q.z - 0.14, q.x + 0.14, q.y + post_h, q.z + 0.14, tar.darkened(0.2))
	var y0 := post_h
	_obox(B, p + Vector3(0, y0, 0), s * hw, f * hd, 2.0, logs)
	# the upper floor sticks out on all sides (svalgang)
	var y1 := y0 + 2.0
	_obox(B, p + Vector3(0, y1, 0), s * (hw + 0.5), f * (hd + 0.5), 1.6, logs)
	# turf roof: steep, green, a fringe of grass over the eaves; the barge boards
	var ridge := y1 + 1.6 + (hd + 0.5) * 0.9
	var green := lin(0x5a7a3a)
	for e: float in [-1.0, 1.0]:
		var e0 := p + f * e * (hd + 0.9) + Vector3(0, y1 + 1.45, 0)
		var top := p + Vector3(0, ridge, 0)
		var nrm := (f * e * 0.9 + Vector3.UP).normalized()
		B.face([e0 - s * (hw + 0.8), e0 + s * (hw + 0.8), top + s * (hw + 0.8), top - s * (hw + 0.8)], nrm, City.finish(green, "roof"))
		B.face([e0 + s * (hw + 0.8), e0 - s * (hw + 0.8), top - s * (hw + 0.8), top + s * (hw + 0.8)], -nrm, tar.darkened(0.4))
		_obox(B, e0 - Vector3(0, 0.12, 0) + f * e * 0.05, s * (hw + 0.8), f * 0.12, 0.14, City.finish(green.darkened(0.15), "roof"))
		var g := p + s * e * (hw + 0.55)
		B.face([g - f * (hd + 0.5) + Vector3(0, y1 + 1.6, 0), g + f * (hd + 0.5) + Vector3(0, y1 + 1.6, 0), g + Vector3(0, ridge - 0.1, 0)], s * e, logs)
		bar(B, g + s * e * 0.3 - f * (hd + 0.9) + Vector3(0, y1 + 1.45, 0), g + s * e * 0.3 + Vector3(0, ridge + 0.05, 0), 0.06, lin(0xd8cca8))
		bar(B, g + s * e * 0.3 + f * (hd + 0.9) + Vector3(0, y1 + 1.45, 0), g + s * e * 0.3 + Vector3(0, ridge + 0.05, 0), 0.06, lin(0xd8cca8))
	# the door with its iron fittings, and the loose steps up to it
	var dc := p + f * (hd + 0.03) + Vector3(0, y0, 0)
	_obox(B, dc, s * 0.45, f * 0.03, 1.7, lin(0x6a4a30))
	B.box(dc.x - 0.05, dc.y + 0.8, dc.z - 0.05, dc.x + 0.05, dc.y + 0.9, dc.z + 0.05, lin(0x1a1a1a))
	for k in 3:
		var st := p + f * (hd + 0.6 + (2 - k) * 0.3) + Vector3(0, p.y - p.y, 0)
		_obox(B, st + Vector3(0, 0.0, 0), s * 0.55, f * 0.16, 0.25 + k * 0.3, lin(0x7a7672))
	var lo := p - s * (hw + 0.9) - f * (hd + 1.6)
	var hi := p + s * (hw + 0.9) + f * (hd + 1.6)
	return Rect2(minf(lo.x, hi.x), minf(lo.z, hi.z), absf(hi.x - lo.x), absf(hi.z - lo.z))

# ---------- squares ----------
## A market stall: a table of produce under a pitched canvas on four poles, crates stacked by it.
static func stall(B: GeoBuilder, p: Vector3, yaw: float, r: R, canvas: Color, G: GeoBuilder = null) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var hw := 1.4
	var hd := 1.1
	for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var q := p + s * e.x * hw + f * e.y * hd
		bar(B, q, q + Vector3(0, 2.2, 0), 0.025, lin(0xd8d4cc))
	# the canvas: two slopes and a valance round the front
	var r0 := p + Vector3(0, 2.75, 0)
	var e0 := p + Vector3(0, 2.2, 0)
	for e: float in [-1.0, 1.0]:
		var ridge_a := r0 - s * (hw + 0.1)
		var ridge_b := r0 + s * (hw + 0.1)
		var eave_a := e0 - s * (hw + 0.1) + f * e * (hd + 0.25)
		var eave_b := e0 + s * (hw + 0.1) + f * e * (hd + 0.25)
		B.face([ridge_a, ridge_b, eave_b, eave_a], f * e + Vector3(0, 1.5, 0), canvas)
		B.face([ridge_a, eave_a, eave_b, ridge_b], -(f * e + Vector3(0, 1.5, 0)), canvas.darkened(0.25))
		B.face([eave_a, eave_b, eave_b - Vector3(0, 0.25, 0), eave_a - Vector3(0, 0.25, 0)], f * e, canvas.darkened(0.1))
		if G: string_lights(B, G, eave_a - Vector3(0, 0.26, 0) + f * e * 0.03, eave_b - Vector3(0, 0.26, 0) + f * e * 0.03, 0.12, int(p.x * 13.0 + p.z * 7.0) + int(e), 0.2)
	# the table and what is for sale on it: crates of fruit, vegetables, flowers, or fish on ice
	_obox(B, p + f * 0.55 + Vector3(0, 0.8, 0), s * hw * 0.95, f * 0.5, 0.03, lin(0x8a6a48))
	seat(p - f * 0.15 + s * 0.4, yaw, 1)      # the stallholder
	var goods: Array = [[0xc83a2a, 0xe8b030, 0x5a9a3a], [0xe86a2a, 0xd8c040, 0x7a3a8a], [0xd84a6a, 0xf2f0ea, 0xe8d040], [0xc8d0d8, 0x9aa8b0, 0xe8e8e8], [0x5a8a2a, 0x8a6a3a, 0xd8a050]][r.i(5)]
	for k in 5:
		var cp := p + f * 0.55 + s * (k - 2) * 0.52 + Vector3(0, 0.83, 0)
		_obox(B, cp + Vector3(0, 0.08, 0), s * 0.23, f * 0.3, 0.08, lin(0x9a7a50))
		_obox(B, cp + Vector3(0, 0.17, 0), s * 0.21, f * 0.28, 0.02, lin(goods[k % 3]))
	for k in 2 + r.i(3):
		var cp := p - f * 0.6 + s * (r.f() - 0.5) * 2.0
		_obox(B, cp + Vector3(0, 0.15 + 0.3 * (k % 2), 0), s * 0.25, f * 0.2, 0.15, lin(0x9a7a50) if k % 3 else lin(0x2a6aa8))

## Fills a square with market stalls in rows (leaving the middle for its statue or fountain), and
## puts benches and lamp posts round the edge. c is the centre, u and n the square's axes,
## lu x ln its size.
static func market(B: GeoBuilder, c: Vector2, u: Vector2, n: Vector2, lu: float, ln: float, seed: int, ground: Callable, canvas_hex := -1, G: GeoBuilder = null) -> void:
	var r := R.new(seed)
	var U := Vector3(u.x, 0, u.y)
	var N := Vector3(n.x, 0, n.y)
	var yaw := atan2(n.x, n.y)
	var canvases := [0xe8782a, 0xe8782a, 0xd8d4c8, 0x2a5a8a, 0xb83a2e, 0x3a7a4a]
	var rows := maxi(1, int((ln - 10.0) / 9.0))
	var cols := maxi(1, int((lu - 6.0) / 4.0))
	for j in rows:
		var t := -0.5 + (j + 0.5) / rows
		for i in cols:
			var s := -0.5 + (i + 0.5) / cols
			var q := c + u * s * (lu - 6.0) + n * t * (ln - 10.0)
			if q.distance_to(c) < 7.0: continue
			if r.f() < 0.25: continue
			var gy: float = ground.call(q.x, q.y)
			var cv: int = canvas_hex if canvas_hex >= 0 and r.f() < 0.8 else canvases[r.i(canvases.size())]
			stall(B, Vector3(q.x, gy + 0.08, q.y), yaw + (PI if j % 2 else 0.0), r, lin(cv), G)
	# benches facing in, lamp posts at the corners and midpoints
	for e: float in [-1.0, 1.0]:
		for k in 3:
			var q := c + n * e * (ln * 0.5 - 1.2) + u * (k - 1) * lu * 0.3
			var gy: float = ground.call(q.x, q.y)
			var bp := Vector3(q.x, gy + 0.08, q.y)
			_obox(B, bp + Vector3(0, 0.45, 0), U * 0.8, N * 0.22, 0.03, lin(0x8a6a48))
			_obox(B, bp + Vector3(0, 0.75, 0) + N * e * 0.22, U * 0.8, N * 0.03, 0.2, lin(0x8a6a48))
			for s2: float in [-0.7, 0.7]:
				bar(B, bp + U * s2, bp + U * s2 + Vector3(0, 0.45, 0), 0.03, BLACK)
			for s2: float in [-0.4, 0.4]: seat(bp + U * s2 + N * e * 0.03, atan2(-N.x * e, -N.z * e))
	for cx: float in [-0.5, 0.0, 0.5]:
		for cz: float in [-0.5, 0.5]:
			var q := c + u * cx * lu + n * cz * ln
			var gy: float = ground.call(q.x, q.y)
			bar(B, Vector3(q.x, gy, q.y), Vector3(q.x, gy + 4.2, q.y), 0.06, lin(0x2a2c2e))
			cyl(B, Vector3(q.x, gy + 4.2, q.y), 0.22, 0.45, lin(0x2a2c2e), 6)
			if G: G.box(q.x - 0.16, gy + 4.3, q.y - 0.16, q.x + 0.16, gy + 4.6, q.y + 0.16, Color(lin(0xfff0c8), 1.0))
	# at Christmas, strings of lights from lamp post to lamp post, across the square and corner to corner
	if G:
		var tops := {}
		for cx: float in [-0.5, 0.0, 0.5]:
			for cz: float in [-0.5, 0.5]:
				var q := c + u * cx * lu + n * cz * ln
				tops[Vector2(cx, cz)] = Vector3(q.x, ground.call(q.x, q.y) + 4.1, q.y)
		var k := 0
		for pair: Array in [[Vector2(-0.5, -0.5), Vector2(-0.5, 0.5)], [Vector2(0, -0.5), Vector2(0, 0.5)], [Vector2(0.5, -0.5), Vector2(0.5, 0.5)],
				[Vector2(-0.5, -0.5), Vector2(0, 0.5)], [Vector2(0, -0.5), Vector2(0.5, 0.5)], [Vector2(-0.5, 0.5), Vector2(0, -0.5)], [Vector2(0, 0.5), Vector2(0.5, -0.5)]]:
			string_lights(B, G, tops[pair[0]], tops[pair[1]], 1.2, seed + k, 0.5)
			k += 1

## A string of lights hung from a to b, sagging `sag` metres in the middle, a bulb every `step`
## metres: warm white or many-coloured (by seed). The bulbs glow their own colour (lit_window, alpha 0.5).
static func string_lights(B: GeoBuilder, G: GeoBuilder, a: Vector3, b: Vector3, sag: float, seed: int, step := 0.5) -> void:
	var L := a.distance_to(b)
	var n := maxi(2, int(L / step))
	var colourful := absi(hash(seed)) % 2 == 0
	var cols := [lin(0xff3020), lin(0x30ff40), lin(0x4060ff), lin(0xffc020), lin(0xff40c0)]
	var prev := a
	for k in n + 1:
		var t := float(k) / n
		var q := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		if k > 0: bar(B, prev, q, 0.006, BLACK)
		prev = q
		if k == 0 or k == n: continue
		var c: Color = cols[(k + absi(seed)) % 5] if colourful else lin(0xffd890)
		var h := 0.03 if step < 0.4 else 0.04
		G.box(q.x - h, q.y - h * 2.0, q.z - h, q.x + h, q.y, q.z + h, Color(c, 0.5))

## A Christmas tree (julgran) on a square: a tall spruce of stacked cones, strung with lights, a star on top.
static func christmas_tree(B: GeoBuilder, G: GeoBuilder, p: Vector3, h: float) -> void:
	var green := lin(0x1e3a24)
	cyl(B, p, 0.25, h * 0.15, lin(0x4a3424), 6)
	var tiers := 6
	for k in tiers:
		var y0 := p.y + h * (0.1 + 0.14 * k)
		var rad := h * 0.3 * (1.0 - float(k) / tiers) + 0.25
		var top := Vector3(p.x, y0 + h * 0.28, p.z)
		for j in 10:
			var a0 := TAU * j / 10.0
			var a1 := TAU * (j + 1) / 10.0
			var e0 := Vector3(p.x + cos(a0) * rad, y0, p.z + sin(a0) * rad)
			var e1 := Vector3(p.x + cos(a1) * rad, y0, p.z + sin(a1) * rad)
			var nrm := ((e0 + e1) * 0.5 - Vector3(p.x, y0 - rad * 0.6, p.z)).normalized()
			B.face([e0, top, e1], nrm, green.lightened(0.04 * (j % 3)))
			B.face([e0, e1, Vector3(p.x, y0 + 0.2, p.z)], Vector3.DOWN, green.darkened(0.3))
	# a spiral of warm lights round it, and the star
	var turns := 5.0
	var m := 90
	for k in m:
		var t := float(k) / m
		var y := p.y + h * (0.12 + 0.82 * t)
		var rad := (h * 0.3 * (1.0 - (t * 0.86)) + 0.2) * 0.92
		var a := t * turns * TAU
		var q := Vector3(p.x + cos(a) * rad, y, p.z + sin(a) * rad)
		G.box(q.x - 0.06, q.y - 0.06, q.z - 0.06, q.x + 0.06, q.y + 0.06, q.z + 0.06, Color(lin(0xffd890), 0.5))
	var st := p + Vector3(0, h * 1.05, 0)
	G.box(st.x - 0.25, st.y - 0.25, st.z - 0.06, st.x + 0.25, st.y + 0.25, st.z + 0.06, Color(lin(0xffe070), 0.5))
	G.box(st.x - 0.06, st.y - 0.25, st.z - 0.25, st.x + 0.06, st.y + 0.25, st.z + 0.25, Color(lin(0xffe070), 0.5))

# ---------- street furniture ----------
## A litter bin on a post (the green Swedish park bin), or a round street bin.
static func bin(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	if r.f() < 0.6:
		bar(B, p, p + Vector3(0, 1.0, 0), 0.035, lin(0x2a3a30))
		_obox(B, p + f * 0.2 + Vector3(0, 0.78, 0), s * 0.2, f * 0.16, 0.25, lin(0x2e4a36))
		_obox(B, p + f * 0.2 + Vector3(0, 1.05, 0), s * 0.21, f * 0.17, 0.02, lin(0x1e2a22))
	else:
		cyl(B, p, 0.26, 0.85, lin(0x3a3d40), 10)
		cyl(B, p + Vector3(0, 0.85, 0), 0.28, 0.06, lin(0x2a2c2e), 10)

## The grey electricity cabinet (elskåp) that stands on every street corner.
static func utility_box(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var c: Color = r.pick([lin(0x8a8d88), lin(0x9aa098), lin(0x5a6a5a)])
	_obox(B, p + Vector3(0, 0.6, 0), s * 0.45, f * 0.22, 0.6, c)
	_obox(B, p + Vector3(0, 1.23, 0), s * 0.48, f * 0.25, 0.03, c.darkened(0.2))
	# a sticker or two
	var st := p + f * 0.225 + Vector3(0, 0.8, 0)
	B.face([st - s * 0.1, st + s * 0.05, st + s * 0.05 + Vector3(0, 0.12, 0), st - s * 0.1 + Vector3(0, 0.12, 0)], f, r.pick([lin(0xe8c030), lin(0xf2f0ea), lin(0xd84a3a)]))

static func bollards(B: GeoBuilder, p: Vector3, along: Vector3) -> void:
	for k in 3:
		var q := p + along * (k - 1) * 1.4
		cyl(B, q, 0.1, 0.8, lin(0x3a3d40), 8)
		cyl(B, q + Vector3(0, 0.62, 0), 0.105, 0.06, lin(0xe8e4dc), 8)

static func bench(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	_obox(B, p + Vector3(0, 0.45, 0), s * 0.85, f * 0.22, 0.03, lin(0x8a6a48))
	_obox(B, p + Vector3(0, 0.78, 0) - f * 0.22, s * 0.85, f * 0.03, 0.18, lin(0x8a6a48))
	for e: float in [-0.7, 0.7]:
		bar(B, p + s * e, p + s * e + Vector3(0, 0.45, 0), 0.03, BLACK)
		bar(B, p + s * e - f * 0.22, p + s * e - f * 0.22 + Vector3(0, 0.95, 0), 0.025, BLACK)
	for e: float in [-0.42, 0.42]: seat(p + s * e - f * 0.03, yaw)

static func snow_pile(B: GeoBuilder, p: Vector3, along: Vector3, r: R) -> void:
	var n := Vector3(-along.z, 0, along.x)
	var white := lin(0xe8eef2)
	for k in 3:
		var c := p + along * (k - 1) * (1.0 + r.f() * 0.6)
		var hw := 0.7 + r.f() * 0.5
		var h := 0.5 + r.f() * 0.6
		B.face([c - along * hw - n * 0.6, c + along * hw - n * 0.6, c + along * hw * 0.6 + Vector3(0, h, 0), c - along * hw * 0.6 + Vector3(0, h, 0)], -n + Vector3(0, 0.7, 0), white)
		B.face([c + along * hw + n * 0.6, c - along * hw + n * 0.6, c - along * hw * 0.6 + Vector3(0, h, 0), c + along * hw * 0.6 + Vector3(0, h, 0)], n + Vector3(0, 0.7, 0), white)

static func snowman(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var white := lin(0xf2f6f8)
	cyl(B, p, 0.42, 0.62, white, 10)
	cyl(B, p + Vector3(0, 0.6, 0), 0.3, 0.46, white, 10)
	cyl(B, p + Vector3(0, 1.04, 0), 0.2, 0.34, white, 10)
	B.box(p.x + f.x * 0.2 - 0.03, p.y + 1.18, p.z + f.z * 0.2 - 0.03, p.x + f.x * 0.36 + 0.03, p.y + 1.22, p.z + f.z * 0.36 + 0.03, lin(0xe86a10))
	cyl(B, p + Vector3(0, 1.36, 0), 0.17, 0.2, lin(0x2a2a2a), 8)
	bar(B, p + Vector3(0, 0.85, 0) - Vector3(f.z, 0, -f.x) * 0.25, p + Vector3(0, 1.1, 0) - Vector3(f.z, 0, -f.x) * 0.7, 0.015, lin(0x5a4030))

## A bus stop: the shelter with a bench inside, the green-and-yellow stop sign, a bin.
static func bus_stop(B: GeoBuilder, glass: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))       # toward the road
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var steel := lin(0x4a4e52)
	for e: Vector2 in [Vector2(-1.4, -0.7), Vector2(1.4, -0.7), Vector2(-1.4, 0.6), Vector2(1.4, 0.6)]:
		bar(B, p + s * e.x + f * e.y, p + s * e.x + f * e.y + Vector3(0, 2.3, 0), 0.035, steel)
	_obox(B, p + Vector3(0, 2.33, 0), s * 1.55, f * 0.85, 0.04, steel)
	# glass back and sides
	var back := p - f * 0.7
	glass.face([back - s * 1.4 + Vector3(0, 0.2, 0), back + s * 1.4 + Vector3(0, 0.2, 0), back + s * 1.4 + Vector3(0, 2.2, 0), back - s * 1.4 + Vector3(0, 2.2, 0)], f, Color(lin(0x9ab0b8), 0.0))
	for e: float in [-1.4, 1.4]:
		var sd := p + s * e
		glass.face([sd - f * 0.7 + Vector3(0, 0.2, 0), sd + f * 0.2 + Vector3(0, 0.2, 0), sd + f * 0.2 + Vector3(0, 2.2, 0), sd - f * 0.7 + Vector3(0, 2.2, 0)], s * e, Color(lin(0x9ab0b8), 0.0))
	bench(B, p - f * 0.45, yaw)
	seat(p + f * 0.5 + s * 1.0, yaw + 0.4, 1)
	# the stop sign on its post, by the kerb
	var sp := p + f * 1.0 + s * 2.0
	bar(B, sp, sp + Vector3(0, 2.6, 0), 0.03, lin(0x8a8d90))
	_obox(B, sp + Vector3(0, 2.3, 0) + f * 0.03, Vector3(f.z, 0, -f.x) * 0.25, f * 0.02, 0.25, lin(0xe8c030))
	_obox(B, sp + Vector3(0, 2.3, 0) + f * 0.035, Vector3(f.z, 0, -f.x) * 0.2, f * 0.02, 0.2, lin(0x2a7a4a))
	bin(B, p + s * 2.2 - f * 0.3, yaw, R.new(int(p.x * 7 + p.z)))

## A recycling station (återvinningsstation): a row of big containers, each its own colour.
static func recycling(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var cols := [0x2a6a3a, 0xe8e4dc, 0x2a5aa8, 0xd8b030, 0x8a5a3a, 0x5a5d61]
	for k in cols.size():
		var c := p + s * (k - 2.5) * 1.9
		_obox(B, c + Vector3(0, 0.9, 0), s * 0.85, f * 0.8, 0.9, lin(cols[k]))
		_obox(B, c + Vector3(0, 1.85, 0), s * 0.8, f * 0.75, 0.06, lin(cols[k]).darkened(0.25))
		# the round chute on the front
		cyl(B, c + f * 0.81 + Vector3(0, 1.25, 0), 0.16, 0.02, BLACK, 8, false)
		B.face([c + f * 0.805 - s * 0.16 + Vector3(0, 1.1, 0), c + f * 0.805 + s * 0.16 + Vector3(0, 1.1, 0), c + f * 0.805 + s * 0.16 + Vector3(0, 1.42, 0), c - f * 0.0 + f * 0.805 - s * 0.16 + Vector3(0, 1.42, 0)], f, BLACK)

static func picnic_table(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var wood := lin(0x8a6a48)
	_obox(B, p + Vector3(0, 0.75, 0), s * 0.9, f * 0.38, 0.03, wood)
	for e: float in [-0.65, 0.65]:
		_obox(B, p + f * e + Vector3(0, 0.45, 0), s * 0.9, f * 0.13, 0.025, wood)
		for a: float in [-0.45, 0.45]: seat(p + f * e * 1.05 + s * a, atan2(-f.x * e, -f.z * e), 2)
	for e: float in [-0.7, 0.7]:
		bar(B, p + s * e - f * 0.65, p + s * e + f * 0.25 + Vector3(0, 0.75, 0), 0.04, wood)
		bar(B, p + s * e + f * 0.65, p + s * e - f * 0.25 + Vector3(0, 0.75, 0), 0.04, wood)

## A builder's skip (container) with rubble in it, and traffic cones round a hole in the road.
static func skip(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var c: Color = r.pick([lin(0xd86a1a), lin(0x2a5aa8), lin(0x3a6a3a)])
	_obox(B, p + Vector3(0, 0.6, 0), s * 1.9, f * 0.9, 0.6, c)
	_obox(B, p + Vector3(0, 1.1, 0), s * 1.6, f * 0.7, 0.12, lin(0x7a6e60))
	for k in 4:
		var q := p + s * (r.f() - 0.5) * 2.6 + f * (r.f() - 0.5) * 1.0 + Vector3(0, 1.25, 0)
		B.box(q.x - 0.25, q.y - 0.1, q.z - 0.15, q.x + 0.25, q.y + 0.15, q.z + 0.15, r.pick([lin(0x9a7a50), lin(0xa8a8a0), lin(0x6a4a30)]))

static func cone(B: GeoBuilder, p: Vector3) -> void:
	B.box(p.x - 0.2, p.y, p.z - 0.2, p.x + 0.2, p.y + 0.04, p.z + 0.2, BLACK)
	cyl(B, p, 0.14, 0.7, lin(0xe8601a), 6)
	cyl(B, p + Vector3(0, 0.3, 0), 0.142, 0.12, lin(0xf2f2ee), 6, false)

## Street furniture along streets: bins, benches, bike racks, electricity cabinets, bollards; in
## winter, ploughed snow heaps and the odd snowman. roads are dicts with pts and w; take(r) picks
## the ones that are streets; blocked(q) keeps things off buildings and other roads.
static func street_furniture(B: GeoBuilder, col: CityCollision, roads: Array, take: Callable, ground: Callable, blocked: Callable, winter: bool, G: GeoBuilder = null) -> int:
	var n := 0
	for rd in roads:
		if not take.call(rd): continue
		var pts: PackedVector2Array = rd.pts
		var w: float = rd.w
		var acc := 0.0
		var next := 15.0
		# street lamps every 30 m, alternating sides
		if G:
			var la := 0.0
			var ln := 8.0
			var flip := 1.0
			for k in range(1, pts.size() - 1):
				la += pts[k].distance_to(pts[k - 1])
				if la < ln: continue
				ln = la + 30.0
				flip = -flip
				var dir0 := (pts[k + 1] - pts[k - 1]).normalized()
				var nr := Vector2(-dir0.y, dir0.x) * flip
				var q: Vector2 = pts[k] + nr * (w + 1.1)
				if blocked.call(q): continue
				var gy: float = ground.call(q.x, q.y)
				street_lamp(B, G, Vector3(q.x, gy, q.y), Vector3(-nr.x, 0, -nr.y))
				lamps_made += 1
				col.add_circle(q.x, q.y, 0.12, gy, gy + 5.0)
		for k in range(1, pts.size() - 1):
			acc += pts[k].distance_to(pts[k - 1])
			if acc < next: continue
			var hs := absi(hash(Vector2i(int(pts[k].x * 3.0), int(pts[k].y * 3.0))))
			next = acc + 26.0 + float(hs % 24)
			var dir := (pts[k + 1] - pts[k - 1]).normalized()
			var side := 1.0 if hs % 2 == 0 else -1.0
			var nrm := Vector2(-dir.y, dir.x) * side
			var q: Vector2 = pts[k] + nrm * (w + 1.3)
			if blocked.call(q) or blocked.call(q + nrm * 0.8): continue
			var gy: float = ground.call(q.x, q.y)
			var p := Vector3(q.x, gy, q.y)
			var face := atan2(-nrm.x, -nrm.y)            # facing the street
			var along := Vector3(dir.x, 0, dir.y)
			var r := R.new(hs)
			var roll := r.f()
			if winter and roll < 0.35:
				snow_pile(B, p + Vector3(nrm.x, 0, nrm.y) * 0.4, along, r)
				if r.f() < 0.25: snowman(B, p + Vector3(nrm.x, 0, nrm.y) * 2.2 + along * 2.0, face)
			elif roll < 0.6:
				bin(B, p, face, r)
				col.add_circle(q.x, q.y, 0.25, gy, gy + 1.1)
				if r.f() < 0.4:
					bench(B, p + along * 1.4, face)
					col.add_circle(q.x + dir.x * 1.4, q.y + dir.y * 1.4, 0.6, gy, gy + 0.9)
			elif roll < 0.75:
				utility_box(B, p, face, r)
				col.add_circle(q.x, q.y, 0.45, gy, gy + 1.3)
			elif roll < 0.88 and not winter:
				for j in 4:
					ring(B, p + along * (j - 1.5) * 0.65 + Vector3(0, 0.36, 0), Vector3(nrm.x, 0, nrm.y), Vector3.UP, 0.34, 0.016, STEEL, 8)
				for j in 1 + r.i(3):
					bike(B, p + along * (r.i(4) - 1.5) * 0.65, face + PI / 2, r)
			elif roll < 0.95:
				bollards(B, p, along)
			else:
				skip(B, p + Vector3(nrm.x, 0, nrm.y) * 1.2, atan2(dir.x, dir.y) + PI / 2, r)
				col.add_circle(q.x + nrm.x * 1.2, q.y + nrm.y * 1.2, 1.2, gy, gy + 1.3)
				for j in 3: cone(B, p - along * (2.6 + j * 0.9) - Vector3(nrm.x, 0, nrm.y) * 0.6)
			n += 1
	return n

## Adds the props in B (and the glass in G, if any) to root as meshes with the city material.
static func commit(B: GeoBuilder, root: Node3D, G: GeoBuilder = null) -> void:
	if not B.p.is_empty():
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/city.gdshader")
		mat.set_shader_parameter("grime_mode", 2)
		var mi := MeshInstance3D.new()
		mi.mesh = B.to_mesh()
		mi.material_override = mat
		root.add_child(mi)
	if G and not G.p.is_empty():
		var gm := ShaderMaterial.new()
		gm.shader = preload("res://shaders/lit_window.gdshader")
		lit_mats.append(gm)
		var gi := MeshInstance3D.new()
		gi.mesh = G.to_mesh()
		gi.material_override = gm
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gi)

## A playground: swings, a sandpit, a slide, a springy rocker, a bench for the parents.
static func playground(B: GeoBuilder, p: Vector3, yaw: float, r: R) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	swing(B, p - s * 3.0, yaw)
	sandpit(B, p + s * 2.5 + f * 1.5, yaw, r)
	# the slide: a little tower with a ladder and a chute
	var t := p + f * -2.5 + s * 1.0
	for e: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		bar(B, t + s * e.x + f * e.y, t + s * e.x + f * e.y + Vector3(0, 2.4, 0), 0.04, lin(0x3a6a3a))
	_obox(B, t + Vector3(0, 1.4, 0), s * 0.55, f * 0.55, 0.04, lin(0x8a6a48))
	B.pyramid(t.x, t.z, 0.7, t.y + 2.4, 0.7, lin(0xc83a2a))
	var c0 := t + f * 0.55 + Vector3(0, 1.4, 0)
	var c1 := t + f * 2.6 + Vector3(0, 0.25, 0)
	B.face([c0 - s * 0.25, c0 + s * 0.25, c1 + s * 0.25, c1 - s * 0.25], Vector3.UP + f, lin(0xe8c020))
	bar(B, t - f * 0.55, t - f * 1.2 + Vector3(0, 1.4, 0), 0.03, lin(0x8a6a48))
	# a spring rocker shaped (roughly) like a horse
	var h := p + s * 0.5 + f * 2.5
	cyl(B, h, 0.06, 0.35, lin(0x3a3d40), 6)
	_obox(B, h + Vector3(0, 0.5, 0), f * 0.4, s * 0.12, 0.12, r.pick([lin(0xe83a2a), lin(0x2a7ad8), lin(0xe8c020)]))
	_obox(B, h + f * 0.35 + Vector3(0, 0.75, 0), f * 0.12, s * 0.1, 0.18, r.pick([lin(0xe83a2a), lin(0x2a7ad8), lin(0xe8c020)]))
	bench(B, p - f * 4.5, yaw)

## A beach umbrella with a towel and a cool box under it.
static func beach_spot(B: GeoBuilder, p: Vector3, r: R) -> void:
	var cloth: Color = r.pick([lin(0xe8e2d0), lin(0x2f5a8a), lin(0xb83a2e), lin(0xe8a030), lin(0x3a8a8a)])
	bar(B, p - Vector3(0, 0.3, 0), p + Vector3(0, 2.1, 0), 0.02, lin(0xd8d4cc))
	var top := p + Vector3(0, 2.2, 0)
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		var e0 := p + Vector3(cos(a0) * 1.2, 1.8, sin(a0) * 1.2)
		var e1 := p + Vector3(cos(a1) * 1.2, 1.8, sin(a1) * 1.2)
		B.face([top, e1, e0], Vector3.UP, cloth if k % 2 == 0 else lin(0xf2f0ea))
		B.face([top, e0, e1], Vector3.DOWN, (cloth if k % 2 == 0 else lin(0xf2f0ea)).darkened(0.3))
	var yaw := r.f() * TAU
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var tw: Color = r.pick([lin(0xd84a6a), lin(0x2a8ad8), lin(0xe8d040), lin(0x5ab86a), lin(0xf2f0ea)])
	var tp := p + f * 0.9 + Vector3(0, 0.03, 0)
	B.face([tp - s * 0.45 - f * 0.9, tp + s * 0.45 - f * 0.9, tp + s * 0.45 + f * 0.9, tp - s * 0.45 + f * 0.9], Vector3.UP, tw)
	if r.f() < 0.6: _obox(B, p - f * 0.6 + s * 0.6 + Vector3(0, 0.2, 0), s * 0.25, f * 0.18, 0.2, r.pick([lin(0x2a6ad8), lin(0xe83a2a)]))

## The lifebuoy on its post (livboj), at every beach and jetty.
static func lifebuoy(B: GeoBuilder, p: Vector3, yaw: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	bar(B, p - Vector3(0, 0.3, 0), p + Vector3(0, 1.8, 0), 0.05, lin(0xe8e4dc))
	_obox(B, p + f * 0.06 + Vector3(0, 1.5, 0), s * 0.35, f * 0.03, 0.3, lin(0xe8e4dc))
	ring(B, p + f * 0.12 + Vector3(0, 1.45, 0), s, Vector3.UP, 0.24, 0.05, lin(0xe8601a), 10)

## Spots for parked cars along streets, at the kerb (returned as [x, z, yaw] for CarFleet).
static func kerb_parking(roads: Array, take: Callable, blocked: Callable, every := 38.0, chance := 0.45) -> Array:
	var out := []
	for rd in roads:
		if not take.call(rd): continue
		var pts: PackedVector2Array = rd.pts
		var w: float = rd.w
		var acc := 0.0
		var next := 20.0
		for k in range(1, pts.size() - 1):
			acc += pts[k].distance_to(pts[k - 1])
			if acc < next: continue
			next = acc + every
			var hs := absi(hash(Vector2i(int(pts[k].x * 5.0) + 7, int(pts[k].y * 5.0))))
			if float(hs % 100) / 100.0 > chance: continue
			var dir := (pts[k + 1] - pts[k - 1]).normalized()
			var side := -1.0 if hs % 2 == 0 else 1.0
			var q: Vector2 = pts[k] + Vector2(-dir.y, dir.x) * side * (w + 1.4)
			if blocked.call(q) or blocked.call(q + dir * 2.4) or blocked.call(q - dir * 2.4): continue
			out.append([q.x, q.y, atan2(dir.x, dir.y) + (PI if (hs / 3) % 2 == 0 else 0.0)])
	return out


## A town street lamp: a slim grey post curving out over the street, a lamp head that glows at night.
static func street_lamp(B: GeoBuilder, G: GeoBuilder, p: Vector3, to_street: Vector3) -> void:
	var grey := lin(0x5a5e62)
	cyl(B, p - Vector3(0, 0.3, 0), 0.07, 5.6, grey, 6)
	var top := p + Vector3(0, 5.3, 0)
	var head := top + to_street * 1.7 + Vector3(0, 0.15, 0)
	bar(B, top, top + to_street * 0.6 + Vector3(0, 0.25, 0), 0.04, grey)
	bar(B, top + to_street * 0.6 + Vector3(0, 0.25, 0), head, 0.04, grey)
	B.box(head.x - 0.28, head.y - 0.05, head.z - 0.28, head.x + 0.28, head.y + 0.08, head.z + 0.28, lin(0x2a2c2e))
	G.box(head.x - 0.22, head.y - 0.1, head.z - 0.22, head.x + 0.22, head.y - 0.04, head.z + 0.22, Color(lin(0xfff0c8), 1.0))
	var r := 5.5
	var y := p.y + 0.3
	POOLS.quad(Vector3(head.x - r, y, head.z + r), Vector3(head.x + r, y, head.z + r), Vector3(head.x + r, y, head.z - r), Vector3(head.x - r, y, head.z - r), Vector3.UP, 0, 0, 1, 1, Color.WHITE)

## A small boat afloat at p (water level), bow toward dir: a rowing boat, a little motorboat with a
## windscreen, or a cabin boat. Moored, so it sits still.
static func boat(B: GeoBuilder, p: Vector3, dir: Vector3, r: R, big := false) -> void:
	var f := dir.normalized()
	var s := Vector3(f.z, 0, -f.x)
	var kind := r.i(3) if not big else 3
	var L: float = [2.1, 2.8, 3.8, 9.0][kind]
	var Wd: float = [0.7, 0.95, 1.25, 2.6][kind]
	var hull: Color = r.pick([lin(0xf2f0ea), lin(0xf2f0ea), lin(0x2a4a6a), lin(0x8a2a22), lin(0x3a6a4a), lin(0xd8d0b8)])
	var top := 0.35 if kind < 3 else 1.1
	var bot := -0.25
	var stern := p - f * L * 0.5
	var bow := p + f * L * 0.5
	var pts := [stern - s * Wd * 0.85, p - s * Wd, bow - s * Wd * 0.3, bow + f * 0.15, bow + s * Wd * 0.3, p + s * Wd, stern + s * Wd * 0.85]
	for k in pts.size():
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[(k + 1) % pts.size()]
		var out := ((a + b) * 0.5 - p).normalized()
		B.face([a + Vector3(0, bot, 0) + (p - a) * 0.25, b + Vector3(0, bot, 0) + (p - b) * 0.25, b + Vector3(0, top, 0), a + Vector3(0, top, 0)], out, hull)
	# the deck (or the bottom boards in a rowing boat), a stripe along the gunwale
	var deck := []
	for q in pts: deck.append(q + Vector3(0, top - (0.25 if kind == 0 else 0.02), 0))
	B.face(deck, Vector3.UP, lin(0x9a7a50) if kind == 0 else lin(0xe8e4dc))
	match kind:
		0:
			_obox(B, p + Vector3(0, 0.2, 0), s * Wd * 0.85, f * 0.12, 0.02, lin(0x8a6a48))
		1:
			_obox(B, p + f * 0.3 + Vector3(0, top + 0.18, 0), s * Wd * 0.7, f * 0.03, 0.18, Color(lin(0x6a8a9a)))
			_obox(B, stern + f * 0.1 + Vector3(0, top + 0.05, 0), s * 0.15, f * 0.12, 0.3, BLACK)
		2:
			_obox(B, p - f * 0.2 + Vector3(0, top + 0.55, 0), s * Wd * 0.7, f * L * 0.22, 0.55, lin(0xf2f0ea))
			_obox(B, p - f * 0.2 + s * Wd * 0.71 + Vector3(0, top + 0.7, 0), s * 0.02, f * L * 0.18, 0.18, lin(0x2a3a4a))
			_obox(B, p - f * 0.2 - s * Wd * 0.71 + Vector3(0, top + 0.7, 0), s * 0.02, f * L * 0.18, 0.18, lin(0x2a3a4a))
		3:
			# a restaurant boat: a long saloon with windows, a mast with flags
			_obox(B, p - f * 0.5 + Vector3(0, top + 1.1, 0), s * Wd * 0.8, f * L * 0.32, 1.1, lin(0xf2f0ea))
			for e: float in [-1.0, 1.0]:
				_obox(B, p - f * 0.5 + s * e * Wd * 0.81 + Vector3(0, top + 1.3, 0), s * 0.02, f * L * 0.28, 0.4, lin(0x2a3a4a))
			_obox(B, p - f * 0.5 + Vector3(0, top + 2.25, 0), s * Wd * 0.9, f * L * 0.36, 0.05, lin(0x2a4a6a))
			bar(B, p + f * L * 0.2 + Vector3(0, top, 0), p + f * L * 0.2 + Vector3(0, top + 5.0, 0), 0.05, lin(0xd8d4cc))

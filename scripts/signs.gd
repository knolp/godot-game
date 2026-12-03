class_name Signs
## Shop signs, from one painted atlas (assets/signs/signs.png, data/signs.json): flat signs over
## shop windows, blade signs sticking out from the wall, letters fixed to a facade. All the signs
## in the world go into one mesh with one material (a few hundred quads), added at the end.

const ATLAS := "res://assets/signs/signs.png"
static var B := GeoBuilder.new()
static var mat: ShaderMaterial
static var sets := {}
static var cols := 8
static var rows := 16

static func _load() -> void:
	if not sets.is_empty(): return
	var f := FileAccess.open("res://data/signs.json", FileAccess.READ)
	if f == null: return
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	sets = d.sets
	cols = int(d.cols); rows = int(d.rows)

## A sign index from a set ("midtown", "sweden", "norway", "finland"), picked by seed.
static func pick(set_name: String, seed: int) -> int:
	_load()
	var s: Array = sets.get(set_name, [0])
	return int(s[absi(seed) % s.size()])

## A flat sign: centre c, `right` the unit direction along the wall, `out` the wall normal,
## w x h metres, atlas cell idx, lit 0..1 at night. Drawn on both faces when `blade`.
static func add(c: Vector3, right: Vector3, out: Vector3, w: float, h: float, idx: int, lit := 0.6, blade := false) -> void:
	var u0 := float(idx % cols) / cols + 0.001
	var v0 := float(idx / cols) / rows + 0.001
	var u1 := u0 + 1.0 / cols - 0.002
	var v1 := v0 + 1.0 / rows - 0.002
	# the text reads left to right for someone facing the sign (whatever `right` the caller gave)
	var hr := Vector3.UP.cross(out).normalized() * w * 0.5
	var hu := Vector3(0, h * 0.5, 0)
	var colr := Color(1, 1, 1, lit)
	var p := c + out * 0.02
	_quad(p - hr - hu, p + hr - hu, p + hr + hu, p - hr + hu, out, Vector2(u0, v1), Vector2(u1, v0), colr)
	if blade:
		var q := c - out * 0.02
		_quad(q + hr - hu, q - hr - hu, q - hr + hu, q + hr + hu, -out, Vector2(u0, v1), Vector2(u1, v0), colr)

static func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, uv_lo: Vector2, uv_hi: Vector2, colr: Color) -> void:
	var s := B.p.size()
	B.p.append_array([a, b, c, d])
	for k in 4:
		B.n.append(n); B.c.append(colr)
	B.u.append_array([Vector2(uv_lo.x, uv_lo.y), Vector2(uv_hi.x, uv_lo.y), Vector2(uv_hi.x, uv_hi.y), Vector2(uv_lo.x, uv_hi.y)])
	B.idx.append_array([s, s + 2, s + 1, s, s + 3, s + 2])

## A road sign on a grey post: base on the ground at g, facing `out` (toward oncoming traffic),
## kind one of the "traffic" names in data/signs.json (warn_moose, speed_70, bus, parking...).
static func road_sign(g: Vector3, out: Vector3, kind: String, P: GeoBuilder, size := 0.75) -> void:
	_load()
	if not sets.has(kind): return
	var idx: int = sets[kind][0]
	var grey := Color(0.32, 0.33, 0.34)
	Props.bar(P, g - Vector3(0, 0.3, 0), g + Vector3(0, 2.0 + size, 0), 0.03, grey)
	var c := g + Vector3(0, 2.0 + size * 0.5, 0) + out * 0.05
	var hr := Vector3.UP.cross(out).normalized() * size * 0.5
	var hu := Vector3(0, size * 0.5, 0)
	var u0 := float(idx % cols) / cols + 0.001
	var v0 := float(idx / cols) / rows + 0.001
	var u1 := u0 + 0.25 / cols - 0.002
	var v1 := v0 + 1.0 / rows - 0.002
	_quad(c - hr - hu, c + hr - hu, c + hr + hu, c - hr + hu, out, Vector2(u0, v1), Vector2(u1, v0), Color(1, 1, 1, 0.15))
	# the plain grey back of the plate
	var b := c - out * 0.02
	P.face([b - hr * 0.9 - hu * 0.9, b + hr * 0.9 - hu * 0.9, b + hr * 0.9 + hu * 0.9, b - hr * 0.9 + hu * 0.9], -out, grey)

## A blade sign hanging from a bracket, sticking out from the wall at `at` (on the wall face).
static func blade(at: Vector3, right: Vector3, out: Vector3, idx: int, P: GeoBuilder, lit := 0.4) -> void:
	var c := at + out * 0.75
	Props.bar(P, at + Vector3(0, 0.42, 0), at + out * 1.4 + Vector3(0, 0.42, 0), 0.02, Color(0.03, 0.03, 0.03))
	add(c, out, right, 1.2, 0.3, idx, lit, true)

## Puts all the signs into the world (call once, after everything is built).
static func finish(root: Node3D) -> void:
	if B.p.is_empty(): return
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/sign.gdshader")
	if ResourceLoader.exists(ATLAS): mat.set_shader_parameter("atlas", load(ATLAS))
	var mi := MeshInstance3D.new()
	mi.mesh = B.to_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

static func set_night(n: float) -> void:
	if mat: mat.set_shader_parameter("night", n)

class_name Flora
## The trees and bushes, built from cards: a trunk with a bark texture, and leafy cards cut out
## of a painted foliage atlas (tools/flora/make_textures.py), the way trees are made for games
## that aim at a photo look. A spruce is a trunk, three crossed cards with a whole-spruce picture
## at its core, and whorls of drooping branch cards round it; a pine, birch or oak is a trunk and
## clusters of crossed leaf cards in the shape of its crown. Each kind has a few variants for up
## close and one cheap version for the distance (just the crossed core cards and a few branches).
##
## Every mesh has two surfaces with their own materials (bark, leaves), so callers draw them
## without a material_override; the instance colour of a MultiMesh tints the leaves only.

const ATLAS := "res://assets/flora/foliage.png"
const BARK := "res://assets/flora/bark.png"
const LEAF_SHADER := preload("res://shaders/foliage.gdshader")
const BARK_SHADER := preload("res://shaders/bark.gdshader")

# foliage atlas cells (4 x 4)
enum { FROND, PINE_TUFT, BIRCH_LEAF, BROAD_LEAF, SPRUCE, PINE, BIRCH, BROAD, SNOW_FROND, SNOW_SPRUCE, BARE_BIRCH, JUNIPER, BUSH, GRASS, MEADOW, REED }
# bark atlas columns
enum { B_SPRUCE, B_PINE, B_BIRCH, B_OAK }

## Height in metres of each kind as built (callers that size by the mesh's height don't care).
const HEIGHT := {"spruce": 16.0, "pine": 15.0, "birch": 11.0, "oak": 11.0, "willow": 7.0, "apple": 5.5,
	"juniper": 2.8, "shrub": 1.1, "snow_spruce": 11.4, "bare_birch": 8.5, "lilac": 3.2}
const VARIANTS := 3

static var leaf_mat: ShaderMaterial
static var leaf_far_mat: ShaderMaterial
static var leaf_shadow_mat: ShaderMaterial
static var bark_mat: ShaderMaterial
## Where the detailed trees give way to the few-card ones (metres from the camera, per tree).
const LOD_DIST := 170.0

## Pull the detailed trees in (view distance setting: k 0.4..1).
static func set_detail(k: float) -> void:
	materials()
	for m in [leaf_mat, leaf_far_mat, bark_mat]: m.set_shader_parameter("lod_dist", LOD_DIST * clampf(k, 0.35, 1.0))

## Tell the tree materials where the player's camera is (each frame), for the per-tree detail switch.
static func set_view(p: Vector3) -> void:
	if leaf_mat == null: return
	for m in [leaf_mat, leaf_far_mat, bark_mat]: m.set_shader_parameter("view_pos", p)
static var _cache := {}

static var _terrain: ShaderMaterial
## The shared material for open ground (shaders/terrain.gdshader).
static func terrain_mat() -> ShaderMaterial:
	if _terrain == null:
		_terrain = ShaderMaterial.new()
		_terrain.shader = preload("res://shaders/terrain.gdshader")
	return _terrain

static func has(kind: String) -> bool:
	return HEIGHT.has(kind)

static func materials() -> void:
	if leaf_mat: return
	leaf_mat = ShaderMaterial.new()
	leaf_mat.shader = LEAF_SHADER
	bark_mat = ShaderMaterial.new()
	bark_mat.shader = BARK_SHADER
	if ResourceLoader.exists(ATLAS):
		leaf_mat.set_shader_parameter("atlas", load(ATLAS))
		bark_mat.set_shader_parameter("bark", load(BARK))
	leaf_far_mat = leaf_mat.duplicate()
	leaf_far_mat.set_shader_parameter("lod", 1)
	leaf_shadow_mat = leaf_mat.duplicate()
	leaf_shadow_mat.set_shader_parameter("lod", 2)
	leaf_shadow_mat.set_shader_parameter("wind", 0.0)
	for m in [leaf_mat, leaf_far_mat, bark_mat]: m.set_shader_parameter("lod_dist", LOD_DIST)

## The detailed tree, variant 0..VARIANTS-1.
static func mesh(kind: String, variant := 0) -> ArrayMesh:
	var key := "%s#%d" % [kind, variant % VARIANTS]
	if not _cache.has(key): _cache[key] = _build(kind, variant % VARIANTS, false)
	return _cache[key]

## The distant tree: a handful of cards.
static func far(kind: String) -> ArrayMesh:
	var key := kind + "#far"
	if not _cache.has(key): _cache[key] = _build(kind, 0, true)
	return _cache[key]

## The shadow stand-in: the distant tree's leaf cards alone, never switched off by distance. The
## trees near you cast their shadows with this (a fifth of the triangles of the detailed tree, and
## drawn once into the shadow map instead of the detailed tree being drawn there).
static func shadow(kind: String) -> ArrayMesh:
	var key := kind + "#shadow"
	if _cache.has(key): return _cache[key]
	var f := far(kind)
	var m := ArrayMesh.new()
	for si in f.get_surface_count():
		if f.surface_get_material(si) != leaf_far_mat: continue
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f.surface_get_arrays(si))
		m.surface_set_material(m.get_surface_count() - 1, leaf_shadow_mat)
	_cache[key] = m
	return m

## A tuft of grass: three crossed cards of atlas cell `cell`, w wide and h tall, normals up.
static func tuft(cell: int, w: float, h: float) -> ArrayMesh:
	materials()
	var P := Parts.new()
	for k in 3:
		var a := PI * k / 3.0 + 0.3
		var dx := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var p := [-dx, dx, dx + Vector3(0, h, 0), -dx + Vector3(0, h, 0)]
		_card(P, cell, p, [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], [0.0, 0.0, 1.0, 1.0], [0.5, 0.5, 1.0, 1.0])
	var m := ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = P.lv; a[Mesh.ARRAY_NORMAL] = P.ln; a[Mesh.ARRAY_TEX_UV] = P.lu; a[Mesh.ARRAY_TEX_UV2] = P.lu2
	a[Mesh.ARRAY_COLOR] = P.lc; a[Mesh.ARRAY_INDEX] = P.li
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

# ---------- building ----------
class Parts:
	var bv := PackedVector3Array(); var bn := PackedVector3Array(); var bu := PackedVector2Array(); var bc := PackedColorArray()
	var lv := PackedVector3Array(); var ln := PackedVector3Array(); var lu := PackedVector2Array(); var lu2 := PackedVector2Array(); var lc := PackedColorArray()
	var bi := PackedInt32Array(); var li := PackedInt32Array()
	var lu2b := PackedVector2Array()
	var st := 1
	func rnd() -> float:
		st = (st * 16807) % 2147483647
		return float(st - 1) / 2147483646.0

static func _cell_uv(cell: int, u: float, v: float) -> Vector2:
	# a hair of inset so neighbouring cells never bleed in
	return Vector2((cell % 4 + 0.004 + u * 0.992) * 0.25, (cell / 4 + 0.004 + v * 0.992) * 0.25)

## A quad card: corners p (bottom-left, bottom-right, top-right, top-left in texture terms),
## normals n, sway weights w, brightness ao, all per corner.
static func _card(P: Parts, cell: int, p: Array, n: Array, w: Array, ao: Array) -> void:
	var o := P.lv.size()
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for k in 4:
		P.lv.append(p[k]); P.ln.append((n[k] as Vector3).normalized())
		P.lu.append(_cell_uv(cell, uvs[k].x, uvs[k].y))
		P.lu2.append(Vector2(w[k], 0.0))
		var a: float = ao[k]
		P.lc.append(Color(a, a, a))
	P.li.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

## A tapered trunk or branch from a to b, `sides` sided, with bark column `col`.
static func _limb(P: Parts, a: Vector3, b: Vector3, r0: float, r1: float, col: int, sides := 6, ao := 1.0) -> void:
	var d := (b - a)
	var len := d.length()
	var ax := d / len
	var u := ax.cross(Vector3.FORWARD if absf(ax.y) > 0.9 else Vector3.UP).normalized()
	var v := ax.cross(u).normalized()
	var o := P.bv.size()
	for ring in 2:
		var c := a if ring == 0 else b
		var r := r0 if ring == 0 else r1
		for k in sides + 1:
			var t := TAU * k / sides
			var nn := (u * cos(t) + v * sin(t))
			P.bv.append(c + nn * r)
			P.bn.append(nn)
			P.bu.append(Vector2((col + 0.01 + 0.98 * float(k) / sides) * 0.25, (a.y + (len if ring else 0.0)) / 3.0))
			P.bc.append(Color(ao, ao, ao))
	for k in sides:
		var i0 := o + k
		var i1 := o + sides + 1 + k
		P.bi.append_array([i0, i1, i0 + 1, i0 + 1, i1, i1 + 1])

## Three crossed upright cards through the axis, w wide and h tall, from y0.
static func _core(P: Parts, cell: int, y0: float, w: float, h: float, n := 3, rot := 0.0, ao := 0.85) -> void:
	for k in n:
		var a := rot + PI * k / n
		var dx := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var p := [Vector3(0, y0, 0) - dx, Vector3(0, y0, 0) + dx, Vector3(0, y0 + h, 0) + dx, Vector3(0, y0 + h, 0) - dx]
		# normals bend outward from the axis and up, so the cards light like a rounded crown
		var nm := []
		for q in p: nm.append((Vector3(q.x, 0, q.z).normalized() * 0.8 + Vector3(0, 0.6, 0)))
		_card(P, cell, p, nm, [0.0, 0.0, 0.3, 0.3], [ao * 0.6, ao * 0.6, ao, ao])

## A puff of leaves: three crossed cards of size s round c, normals pointing away from the crown
## centre cc (so the whole crown shades like one rounded mass).
static func _puff(P: Parts, cell: int, c: Vector3, s: float, cc: Vector3, sway: float, ao: float) -> void:
	for k in 3:
		var yaw := P.rnd() * TAU
		var tilt := (P.rnd() - 0.5) * 1.2 if k < 2 else PI / 2 + (P.rnd() - 0.5) * 0.6
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		var dx := b.x * s * 0.5
		var dy := b.y * s * 0.5
		var p := [c - dx - dy, c + dx - dy, c + dx + dy, c - dx + dy]
		var nm := []
		var aos := []
		for q in p:
			var out: Vector3 = (q - cc)
			nm.append(out.normalized() + Vector3(0, 0.35, 0))
			# darker inside the crown and underneath
			aos.append(ao * clampf(0.6 + 0.5 * out.normalized().y * 0.5 + 0.25 * out.length() / maxf(s, 0.01), 0.45, 1.1))
		_card(P, cell, p, nm, [sway, sway, sway, sway], aos)

## A drooping spruce branch from the trunk at height y, direction a, length L.
static func _frond(P: Parts, cell: int, y: float, a: float, L: float, r0: float, H: float, ao: float) -> void:
	var dir := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-sin(a), 0, cos(a))
	var roll := (P.rnd() - 0.5) * 0.7
	var up := Vector3.UP.rotated(dir, roll)
	var sideb := side.rotated(dir, roll)
	var hw := L * 0.5
	var p0 := dir * r0 + Vector3(0, y, 0)
	var droop := L * (0.22 + 0.18 * P.rnd())
	var pm := p0 + dir * L * 0.55 + Vector3(0, -droop, 0)
	var p1 := p0 + dir * L + Vector3(0, -droop * 0.75, 0)
	# two quads: trunk to the bend, bend to the upturned tip
	var nrm0 := (up * 0.8 + dir * 0.5)
	var w0 := y / H * 0.4
	var w1 := w0 + L / H * 1.5
	var o := P.lv.size()
	var rows := [[p0, 0.0, w0, ao * 0.55], [pm, 0.55, (w0 + w1) * 0.5, ao * 0.85], [p1, 1.0, w1, ao]]
	for r in rows:
		var c: Vector3 = r[0]
		var u: float = r[1]
		for sd in [-1.0, 1.0]:
			P.lv.append(c + sideb * hw * sd * (0.4 + 0.6 * sin(clampf(u * 1.3, 0.0, 1.0) * PI * 0.5 + 0.3)))
			P.ln.append(nrm0.normalized())
			P.lu.append(_cell_uv(cell, u, 0.5 + 0.5 * sd))
			P.lu2.append(Vector2(r[2], 0.0))
			P.lc.append(Color(r[3], r[3], r[3]))
	for q in 2:
		var i := o + q * 2
		P.li.append_array([i, i + 1, i + 3, i, i + 3, i + 2])

static func _spruce(P: Parts, H: float, far_: bool, snow: bool) -> void:
	var frond_cell := SNOW_FROND if snow else FROND
	var core_cell := SNOW_SPRUCE if snow else SPRUCE
	var lean := Vector3((P.rnd() - 0.5) * 0.02, 1, (P.rnd() - 0.5) * 0.02).normalized()
	if not far_: _limb(P, Vector3(0, -0.4, 0), lean * H * 0.93, 0.02 * H, 0.004 * H, B_SPRUCE, 7, 0.8)
	_core(P, core_cell, 0.02 * H, 0.62 * H, H * 0.99, 3 if not far_ else 2, P.rnd() * PI, 0.8)
	var whorls := 18 if not far_ else 4
	var rot := P.rnd() * TAU
	for i in whorls:
		var t := (i + P.rnd() * 0.4) / whorls          # 0 at the bottom
		var y := H * (0.1 + 0.86 * t)
		var L := (0.27 * H * pow(1.0 - t, 0.85) + 0.02 * H) * (0.8 + 0.35 * P.rnd())
		var n := 4 if not far_ else 3
		rot += 0.9 + P.rnd() * 0.5
		for k in n:
			if not far_ and P.rnd() < 0.12: continue
			var a := rot + TAU * k / n + (P.rnd() - 0.5) * 0.5
			_frond(P, frond_cell, y, a, L * (1.0 if not far_ else 1.15), 0.01 * H, H, 0.55 + 0.45 * t)

static func _pine(P: Parts, H: float, far_: bool) -> void:
	var bend := Vector3((P.rnd() - 0.5) * 0.08, 1, (P.rnd() - 0.5) * 0.08).normalized()
	var top := bend * H * 0.86 + Vector3((P.rnd() - 0.5) * 0.6, 0, (P.rnd() - 0.5) * 0.6)
	var cc := top - Vector3(0, H * 0.1, 0)
	if far_:
		_core(P, PINE, 0.0, 0.7 * H, H, 2, P.rnd() * PI, 0.85)
		_puff(P, PINE_TUFT, cc, H * 0.3, cc - Vector3(0, H * 0.1, 0), 0.4, 0.95)
		return
	var mid := bend * H * 0.5
	_limb(P, Vector3(0, -0.4, 0), mid, 0.016 * H, 0.011 * H, B_PINE, 7, 0.85)
	_limb(P, mid, top, 0.011 * H, 0.004 * H, B_PINE, 6, 1.0)
	var n := 12 + int(P.rnd() * 5)
	for k in n:
		var a := P.rnd() * TAU
		var r := sqrt(P.rnd()) * H * 0.19
		var y := H * (0.62 + 0.3 * P.rnd()) * (1.0 - 0.25 * r / (H * 0.19))
		var c := Vector3(cos(a) * r, y, sin(a) * r) + bend * 0.0
		if r > H * 0.08: _limb(P, Vector3(top.x * y / top.y, y - H * 0.04, top.z * y / top.y), c, 0.005 * H, 0.002 * H, B_PINE, 4)
		_puff(P, PINE_TUFT, c, H * (0.12 + 0.06 * P.rnd()), cc - Vector3(0, H * 0.08, 0), 0.5 + 0.3 * P.rnd(), 0.9)

static func _broad(P: Parts, H: float, far_: bool, kind: String) -> void:
	var birch := kind == "birch"
	var cell := BIRCH_LEAF if birch else (BUSH if kind == "lilac" else BROAD_LEAF)
	var far_cell := BIRCH if birch else BROAD
	var trunk_h := H * (0.82 if birch else 0.5)
	var cy := H * (0.62 if birch else 0.6)
	var rx := H * (0.2 if birch else 0.33)
	var ry := H * (0.33 if birch else 0.3)
	if kind == "apple": rx = H * 0.42; ry = H * 0.28; cy = H * 0.62
	if kind == "willow": rx = H * 0.36; ry = H * 0.3
	if kind == "lilac": rx = H * 0.4; ry = H * 0.42; cy = H * 0.5; trunk_h = H * 0.3
	if far_:
		_core(P, far_cell, 0.0, H * 0.75 if birch else H * 0.95, H, 2, P.rnd() * PI, 0.9)
		_puff(P, cell, Vector3(0, cy + ry * 0.4, 0), rx * 1.6, Vector3(0, cy - ry, 0), 0.5, 1.0)
		return
	var lean := Vector3((P.rnd() - 0.5) * (0.12 if birch else 0.05), 1, (P.rnd() - 0.5) * 0.05).normalized()
	var top := lean * trunk_h
	var r0 := H * (0.014 if birch else 0.045)
	_limb(P, Vector3(0, -0.4, 0), top, r0, r0 * 0.4, B_BIRCH if birch else B_OAK, 7)
	# a few main limbs reaching into the crown
	for k in (4 if birch else 6):
		var a := TAU * k / (4.0 if birch else 6.0) + P.rnd()
		var b := Vector3(cos(a) * rx * 0.6, cy + (P.rnd() - 0.2) * ry * 0.6, sin(a) * rx * 0.6)
		_limb(P, top * (0.7 + 0.2 * P.rnd()), b, r0 * 0.4, r0 * 0.12, B_BIRCH if birch else B_OAK, 4)
	var n := 16 if birch else 26
	if kind == "lilac": n = 12
	if kind == "apple": n = 18
	var cc := Vector3(top.x, cy, top.z)
	for k in n:
		var dir := Vector3(P.rnd() * 2 - 1, P.rnd() * 2 - 1, P.rnd() * 2 - 1)
		if dir.length() > 1.0: dir = dir.normalized()
		var c := cc + Vector3(dir.x * rx, dir.y * ry, dir.z * rx) * 0.85
		if birch: c.y -= (1.0 - absf(dir.y)) * H * 0.04      # birch twigs hang
		_puff(P, cell, c, (rx + ry) * (0.55 + 0.25 * P.rnd()), cc - Vector3(0, ry * 0.3, 0), 0.6 + 0.4 * P.rnd(), 0.95)

static func _build(kind: String, variant: int, far_: bool) -> ArrayMesh:
	materials()
	var P := Parts.new()
	P.st = 1 + variant * 7919 + kind.hash() % 100000
	if P.st <= 0: P.st += 2147483000
	for k in 3: P.rnd()
	var H: float = HEIGHT[kind]
	match kind:
		"spruce": _spruce(P, H, far_, false)
		"snow_spruce": _spruce(P, H, far_, true)
		"pine": _pine(P, H, far_)
		"birch", "oak", "apple", "willow", "lilac": _broad(P, H, far_, kind)
		"bare_birch":
			if not far_: _limb(P, Vector3(0, -0.4, 0), Vector3(0.1, H * 0.55, 0), 0.016 * H, 0.008 * H, B_BIRCH, 7)
			_core(P, BARE_BIRCH, 0.0, H * 0.95, H, 3 if not far_ else 2, P.rnd() * PI, 1.0)
		"juniper":
			_core(P, JUNIPER, -0.1, H * 0.55, H, 3 if not far_ else 2, P.rnd() * PI, 0.9)
		"shrub":
			for k in (5 if not far_ else 2):
				var a := P.rnd() * TAU
				_puff(P, BUSH, Vector3(cos(a) * H * 0.4, H * (0.35 + 0.2 * P.rnd()), sin(a) * H * 0.4), H * 1.1, Vector3(0, 0, 0), 0.2, 0.9)
	var m := ArrayMesh.new()
	if P.bv.size() > 0:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = P.bv; a[Mesh.ARRAY_NORMAL] = P.bn; a[Mesh.ARRAY_TEX_UV] = P.bu; a[Mesh.ARRAY_COLOR] = P.bc
		a[Mesh.ARRAY_INDEX] = P.bi
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, bark_mat)
	if P.lv.size() > 0:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = P.lv; a[Mesh.ARRAY_NORMAL] = P.ln; a[Mesh.ARRAY_TEX_UV] = P.lu; a[Mesh.ARRAY_TEX_UV2] = P.lu2
		a[Mesh.ARRAY_COLOR] = P.lc; a[Mesh.ARRAY_INDEX] = P.li
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, leaf_far_mat if far_ else leaf_mat)
	return m

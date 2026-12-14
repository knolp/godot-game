class_name ModelLib
## Quaternius models (CC0, see assets/CREDITS.md) baked for use in the world: every model's parts
## and flat-colour materials are merged into ONE mesh with the colours as vertex colours, so a
## whole forest of a kind of tree is one MultiMesh and one draw call, sharing the vertex-colour
## material the hand-made trees use. Cached by path.

const DIR := "res://assets/quaternius/"
static var _cache := {}
static var _size := {}

## The merged mesh, or null if the model is missing (callers keep their own shapes then).
static func flat(path: String) -> ArrayMesh:
	if _cache.has(path): return _cache[path]
	var mesh: ArrayMesh = null
	# the headless (test) renderer keeps no mesh data, so there is nothing to bake: a stand-in cube,
	# so that the world is laid out exactly as in the game (the same random draws)
	if headless() and ResourceLoader.exists(DIR + path): mesh = _stand_in()
	elif ResourceLoader.exists(DIR + path):
		var ps: PackedScene = load(DIR + path)
		if ps: mesh = _bake(ps.instantiate())
	_cache[path] = mesh
	if mesh: _size[path] = mesh.get_aabb()
	return mesh

## The model scaled so it stands `height` metres tall (for code that sizes its own meshes).
static func scaled(path: String, height: float) -> ArrayMesh:
	var key := "%s@%.2f" % [path, height]
	if _cache.has(key): return _cache[key]
	var mesh: ArrayMesh = null
	var base := flat(path)
	if base:
		var k := height / maxf(base.get_aabb().size.y, 0.01)
		if headless(): mesh = base
		else:
			var ps: PackedScene = load(DIR + path)
			mesh = _bake(ps.instantiate(), k)
	_cache[key] = mesh
	return mesh

## Like flat(), with the vertex alpha marking parts by material name (the rest get 0), so a
## shader can paint, light or gloss them: e.g. {"Blue": 1.0, "Headlights": 0.5}.
static func tagged(path: String, tags: Dictionary) -> ArrayMesh:
	var key := path + "#" + str(tags)
	if _cache.has(key): return _cache[key]
	var mesh: ArrayMesh = null
	if headless() and ResourceLoader.exists(DIR + path): mesh = _stand_in()
	elif ResourceLoader.exists(DIR + path):
		var ps: PackedScene = load(DIR + path)
		if ps: mesh = _bake(ps.instantiate(), 1.0, tags)
	_cache[key] = mesh
	return mesh

## A model of our own (assets/models/, made in Blender: tools/models/): its parts' colours taken
## as they are, times the per-vertex shade it was painted with, baked into one mesh for asset_mat.
static func asset(path: String) -> ArrayMesh:
	var key := "asset:" + path
	if _cache.has(key): return _cache[key]
	var mesh: ArrayMesh = null
	if headless() and ResourceLoader.exists(path): mesh = _stand_in()
	elif ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps: mesh = _bake(ps.instantiate(), 1.0, {}, true)
	_cache[key] = mesh
	return mesh

static var _asset_mat: StandardMaterial3D
static func asset_mat() -> StandardMaterial3D:
	if _asset_mat == null:
		_asset_mat = StandardMaterial3D.new()
		_asset_mat.vertex_color_use_as_albedo = true
		_asset_mat.vertex_color_is_srgb = true
		_asset_mat.roughness = 0.9
	return _asset_mat

static func headless() -> bool:
	return DisplayServer.get_name() == "headless"

static var _cube: ArrayMesh
static func _stand_in() -> ArrayMesh:
	if _cube == null:
		var b := BoxMesh.new()
		var a := b.get_mesh_arrays()
		var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in vv.size(): vv[i] += Vector3(0, 0.5, 0)
		a[Mesh.ARRAY_VERTEX] = vv
		_cube = ArrayMesh.new()
		_cube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return _cube

## Bounding box of a baked model (model space; y = 0 is its base).
static func box(path: String) -> AABB:
	if not _size.has(path): flat(path)
	return _size.get(path, AABB(Vector3.ZERO, Vector3.ONE))

static func _bake(root: Node, k := 1.0, tags := {}, raw := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var stack := [[root, Transform3D(Basis.IDENTITY.scaled(Vector3(k, k, k)), Vector3.ZERO)]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var node: Node = e[0]
		var xf: Transform3D = e[1]
		if node is Node3D: xf = xf * (node as Node3D).transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			var m := mi.mesh
			for s in m.get_surface_count():
				var mat := mi.get_active_material(s)
				var c := Color(0.7, 0.7, 0.7)
				if mat is StandardMaterial3D: c = (mat as StandardMaterial3D).albedo_color
				# a little brighter and more saturated to sit with the game's own colours
				var g := (c.r + c.g + c.b) / 3.0
				if raw: pass
				elif tags.is_empty(): c = Color(g + (c.r - g) * 1.6, g + (c.g - g) * 1.6, g + (c.b - g) * 1.6) * 1.18
				else: c = c * 1.05
				if not tags.is_empty(): c.a = tags.get(mat.resource_name if mat else "", 0.0)
				var arr := m.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var vc: PackedColorArray = arr[Mesh.ARRAY_COLOR] if raw and arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
				var nb := xf.basis.inverse().transposed()
				var count := idx.size() if idx.size() > 0 else v.size()
				for j in count:
					var i: int = idx[j] if idx.size() > 0 else j
					st.set_color(c if vc.size() <= i else Color(c.r * vc[i].r, c.g * vc[i].g, c.b * vc[i].b, c.a))
					if n.size() > i: st.set_normal((nb * n[i]).normalized())
					st.add_vertex(xf * v[i])
					any = true
		for ch in node.get_children(): stack.append([ch, xf])
	root.free()
	if not any: return null
	st.index()
	return st.commit()

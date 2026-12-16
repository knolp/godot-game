class_name MeshBatch
extends RefCounted
## Many small boxes, cylinders and panes merged into one mesh with their colours in the vertices:
## one draw call for a whole cabin's worth of parts instead of one each (the interiors would
## otherwise cost hundreds). Parts are placed by size, position and rotation as with a MeshInstance3D,
## optionally inside a parent transform (so a group can be built leaning or turned).
##     var mb := MeshBatch.new()
##     mb.box(Vector3(1, 0.1, 1), Vector3(0, 0.5, 0), Color.RED)
##     mb.commit(parent)                # opaque, vertex-coloured
## Glass goes in its own batch, committed with MeshBatch.glass_mat().

var st := SurfaceTool.new()
var n := 0
var xf := Transform3D.IDENTITY      # the parent frame for what's added (set it, add, set it back)

static var _box_a: Array
static var _cyl_a := {}
static var _quad_a: Array
static var _mat: StandardMaterial3D
static var _glass: StandardMaterial3D

func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func _add(arrays: Array, t: Transform3D, c: Color) -> void:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb := t.basis.inverse().transposed()
	for i in idx:
		st.set_color(c)
		st.set_normal((nb * nr[i]).normalized())
		st.add_vertex(t * v[i])
	n += 1

func box(size: Vector3, pos: Vector3, c: Color, rot := Vector3.ZERO) -> void:
	if _box_a.is_empty():
		var b := BoxMesh.new()
		_box_a = b.get_mesh_arrays()
	_add(_box_a, xf * Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos), c)

## A cylinder along its own Y (rotate it to lie along X or Z).
func cyl(r: float, h: float, pos: Vector3, c: Color, rot := Vector3.ZERO, segs := 12, r_top := -1.0) -> void:
	var key := "%d:%.3f" % [segs, (r_top / r) if r_top >= 0 else 1.0]
	if not _cyl_a.has(key):
		var cm := CylinderMesh.new()
		cm.top_radius = (r_top / r) if r_top >= 0 else 1.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = segs
		cm.rings = 1
		_cyl_a[key] = cm.get_mesh_arrays()
	_add(_cyl_a[key], xf * Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(r, h, r)), pos), c)

## A flat pane facing +Z (its size in X and Y).
func pane(size: Vector2, pos: Vector3, c: Color, rot := Vector3.ZERO) -> void:
	if _quad_a.is_empty():
		var q := QuadMesh.new()
		_quad_a = q.get_mesh_arrays()
	_add(_quad_a, xf * Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(size.x, size.y, 1.0)), pos), c)

## A bar (box) from a to b, w thick.
func bar(a: Vector3, b: Vector3, w: float, c: Color) -> void:
	var d := b - a
	if d.length() < 1e-4: return
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	var bas := Basis.looking_at(d, up) * Basis.from_scale(Vector3(w, w, d.length()))
	_add(_box_a if not _box_a.is_empty() else _prime_box(), xf * Transform3D(bas, (a + b) * 0.5), c)

func _prime_box() -> Array:
	var b := BoxMesh.new()
	_box_a = b.get_mesh_arrays()
	return _box_a

## A round bar from a to b (a cylinder), r thick.
func rod(a: Vector3, b: Vector3, r: float, c: Color, segs := 8) -> void:
	var d := b - a
	if d.length() < 1e-4: return
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var bas := Basis(x * r, y * d.length(), z * r)
	var key := "%d:1.000" % segs
	if not _cyl_a.has(key):
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0; cm.bottom_radius = 1.0; cm.height = 1.0; cm.radial_segments = segs; cm.rings = 1
		_cyl_a[key] = cm.get_mesh_arrays()
	_add(_cyl_a[key], xf * Transform3D(bas, (a + b) * 0.5), c)

func commit(parent: Node3D, m: Material = null, name := "batch") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	if n == 0: return mi
	mi.mesh = st.commit()
	mi.material_override = m if m else vc_mat()
	parent.add_child(mi)
	return mi

static func vc_mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.75
	return _mat

## See-through glass, faintly tinted (the vertex colour's alpha says how much).
static func glass_mat() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.vertex_color_use_as_albedo = true
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass.roughness = 0.05
		_glass.metallic = 0.2
		_glass.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return _glass

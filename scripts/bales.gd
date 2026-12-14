class_name Bales
## Round bales out in Denmark's fields: hay tied with orange twine lying where the baler dropped
## them, and white plastic-wrapped ones lined up by the farms. The models are made in Blender
## (tools/models/bale.py: modelled, UV-mapped and textured there, exported as glTF) and drawn
## as two MultiMeshes, one per kind.

const HAY := "res://assets/models/haybale.glb"
const WRAPPED := "res://assets/models/haybalewrapped.glb"
static var spots: Array = []         # [centre, wrapped?] per group placed (tests and pictures)

static func _mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path): return null
	var ps: PackedScene = load(path)
	var root := ps.instantiate()
	var mi := root.find_children("*", "MeshInstance3D", true, false)
	var m: Mesh = (mi[0] as MeshInstance3D).mesh if not mi.is_empty() else null
	root.free()
	return m

## Bales round some of the farms (deterministic). Returns how many.
static func scatter(parent: Node3D, dk, col: CityCollision) -> int:
	if dk == null or not dk.ok: return 0
	var lists := {HAY: [], WRAPPED: []}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3901
	for f in dk.D.features:
		if f.k != "farm": continue
		if rng.randf() > 0.45: continue
		var fp := Vector2(f.x, f.z)
		var wrapped := rng.randf() < 0.45
		var a := rng.randf() * TAU
		var dist := rng.randf_range(40.0, 70.0) if not wrapped else rng.randf_range(30.0, 40.0)
		var c := fp + Vector2(cos(a), sin(a)) * dist
		var row := Vector2(cos(a + PI / 2), sin(a + PI / 2))
		var n := rng.randi_range(3, 7)
		for k in n:
			var q: Vector2
			var yaw: float
			if wrapped:
				q = c + row * (k - n * 0.5) * 1.45      # side by side in a row, ends touching
				yaw = atan2(row.y, -row.x) + rng.randf_range(-0.04, 0.04)
			else:
				q = c + Vector2(rng.randf_range(-22, 22), rng.randf_range(-22, 22))
				yaw = rng.randf() * TAU
			if not _ok(dk, col, q): continue
			var y := City.ground_y(q.x, q.y) - 0.04
			var hy := (City.ground_y(q.x + 0.6, q.y) - City.ground_y(q.x - 0.6, q.y)) / 1.2
			var hz := (City.ground_y(q.x, q.y + 0.6) - City.ground_y(q.x, q.y - 0.6)) / 1.2
			var up := Vector3(-hy, 1.0, -hz).normalized()
			var b := Basis(Vector3.UP, yaw)
			b = Basis(Quaternion(Vector3.UP, up)) * b
			var s := rng.randf_range(0.95, 1.05)
			lists[HAY if not wrapped else WRAPPED].append(Transform3D(b.scaled(Vector3(s, s, s)), Vector3(q.x, y, q.y)))
			col.add_circle(q.x, q.y, 0.6, y, y + 1.15)
			if k == n - 1: spots.append([q, wrapped, snappedf(y, 0.1)])
	var total := 0
	for path in lists:
		var xs: Array = lists[path]
		var mesh := _mesh(path)
		if mesh == null or xs.is_empty(): continue
		# in chunks, so each is culled (and faded out) by itself
		var chunks := {}
		for t in xs:
			var key := Vector2i(floori(t.origin.x / 600.0), floori(t.origin.z / 600.0))
			if not chunks.has(key): chunks[key] = []
			chunks[key].append(t)
		for key in chunks:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = chunks[key].size()
			for i in mm.instance_count: mm.set_instance_transform(i, chunks[key][i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			parent.add_child(mmi)
			City.vis(mmi, 700.0)
		total += xs.size()
	return total

static func _ok(dk, col: CityCollision, q: Vector2) -> bool:
	if not dk.contains(q.x, q.y) or dk.in_cph(q.x, q.y): return false
	if dk.sd(q.x, q.y) < 12.0: return false
	if dk.plan_at(q.x, q.y) != 0: return false
	var k: int = dk.kind_at(q.x, q.y)
	if k != DenmarkLand.K_FIELD and k != DenmarkLand.K_PASTURE: return false
	if dk.bridge_y(q.x, q.y) > -50.0: return false
	if dk.mask_at(q.x, q.y) & (NorwayLand.M_ROAD | NorwayLand.M_CLEAR): return false
	if col.hits(q.x, q.y, City.ground_y(q.x, q.y) + 0.5, 1.0): return false
	return true

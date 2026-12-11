class_name MeshTiler
extends Node
## Cuts the world's few huge merged meshes (a whole town's houses in one, say) into tiles, so that
## what's behind you or out of the sun's shadow range is skipped instead of drawn whole. A mesh of
## a town 1 km across was drawn in full if any corner of it was in view, and drawn again into
## every shadow cascade it touched.
##
## Runs after the world is built, a few milliseconds a frame (GDScript on worker threads isn't
## safe in this Godot), nearest meshes first; each mesh is swapped for its tiles (children of the
## old node, with its materials and settings) once they're all made. Nothing changes but what gets
## culled.

const CELL := 200.0            # tile size, metres
const MIN_TRIS := 30000        # only meshes this big...
const MIN_SIZE := 350.0        # ...and this wide are worth it
const BUDGET := 3000           # microseconds a frame
var budget := BUDGET           # (the dev pictures take it all at once)

var _jobs: Array = []          # {node, surfaces (arrays), mats, d}
var done := 0
var tiles := 0

## Find the big meshes under root and start cutting them up.
var _t0 := 0

func start(root: Node) -> void:
	_t0 = Time.get_ticks_msec()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D): continue
		var mi := n as MeshInstance3D
		if not (mi.mesh is ArrayMesh) or mi.get_child_count() > 0: continue
		var am: ArrayMesh = mi.mesh
		var tris := 0
		var ok := true
		for si in am.get_surface_count():
			if am.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES or am.surface_get_array_index_len(si) <= 0: ok = false
			if am.surface_get_format(si) & (Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1): ok = false
			tris += am.surface_get_array_index_len(si) / 3
		if tris >= MIN_TRIS and OS.get_cmdline_user_args().has("--tilerdebug"):
			printerr("tiler: %s %d tris, ok %s, fmt %d, aabb %s, kids %d" % [mi.get_path(), tris, ok, am.surface_get_format(0), am.get_aabb().size, mi.get_child_count()])
		if not ok or tris < MIN_TRIS: continue
		var ab := am.get_aabb()
		if Vector2(ab.size.x, ab.size.z).length() < MIN_SIZE: continue
		var surfs := []
		var mats := []
		for si in am.get_surface_count():
			surfs.append(am.surface_get_arrays(si))
			mats.append(am.surface_get_material(si))
		if (surfs[0] as Array).is_empty() or surfs[0][Mesh.ARRAY_VERTEX] == null: continue     # (no arrays to be had: headless)
		var job := {"node": mi, "surfs": surfs, "mats": mats, "d": 0.0}
		var cam := root.get_viewport().get_camera_3d()
		if cam: job.d = (mi.global_transform * ab).get_center().distance_to(cam.global_position)
		_jobs.append(job)
	# the ones nearest you first
	_jobs.sort_custom(func(a, b): return a.d < b.d)
	_run()

## Cut and swap, one mesh after another, yielding a frame whenever the budget's spent.
func _run() -> void:
	set_process(false)
	_slice0 = Time.get_ticks_usec()
	for job in _jobs:
		var box := Box.new()
		await _cut(job.surfs, box)
		job.surfs = []
		if is_instance_valid(job.node) and box.out != null and (box.out as Dictionary).size() > 1:
			await _swap(job, box.out)
	print("  mesh tiler: %d meshes cut into %d tiles, %d ms" % [done, tiles, Time.get_ticks_msec() - _t0])
	_jobs.clear()

var _slice0 := 0

## Spent this frame's share? Then wait for the next.
func _tick() -> void:
	if Time.get_ticks_usec() - _slice0 > budget:
		await get_tree().process_frame
		_slice0 = Time.get_ticks_usec()

## The tiles: cell -> per surface, its arrays (positions, normals, colours and UVs, whichever the
## mesh has). A triangle goes to the tile its first corner is in.
class Box extends RefCounted:
	var out = null

func _cut(surfs: Array, box: Box) -> void:
	var out := {}
	for si in surfs.size():
		var arr: Array = surfs[si]
		if arr.size() < Mesh.ARRAY_MAX or arr[Mesh.ARRAY_VERTEX] == null or arr[Mesh.ARRAY_INDEX] == null: continue
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if pos.is_empty(): continue
		var has_n: bool = arr[Mesh.ARRAY_NORMAL] != null
		var has_c: bool = arr[Mesh.ARRAY_COLOR] != null
		var has_u: bool = arr[Mesh.ARRAY_TEX_UV] != null
		var has_u2: bool = arr[Mesh.ARRAY_TEX_UV2] != null
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if has_n else PackedVector3Array()
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR] if has_c else PackedColorArray()
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if has_u else PackedVector2Array()
		var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2] if has_u2 else PackedVector2Array()
		# each triangle's tile
		var keys := {}
		var tri_cell := PackedInt32Array()
		var ntri := idx.size() / 3
		tri_cell.resize(ntri)
		for t in ntri:
			if t & 4095 == 0: await _tick()
			var q := pos[idx[t * 3]]
			var key := int(floor(q.x / CELL)) * 65536 + int(floor(q.z / CELL))
			var ci: int = keys.get(key, -1)
			if ci < 0:
				ci = keys.size()
				keys[key] = ci
			tri_cell[t] = ci
		if keys.size() <= 1:
			# (all one tile: keep it as it is)
			for key in keys: 
				if not out.has(key): out[key] = {}
				out[key][si] = arr
			continue
		# the triangles sorted by tile (a counting sort: packed arrays held in an Array are copies)
		var nc := keys.size()
		var start := PackedInt32Array()
		start.resize(nc + 1)
		start.fill(0)
		for t in ntri: start[tri_cell[t] + 1] += 1
		for c in nc: start[c + 1] += start[c]
		var fill := start.duplicate()
		var order := PackedInt32Array()
		order.resize(ntri)
		for t in ntri:
			var c := tri_cell[t]
			order[fill[c]] = t
			fill[c] += 1
		var mark := PackedInt32Array()
		mark.resize(pos.size())
		mark.fill(-1)
		var local := PackedInt32Array()
		local.resize(pos.size())
		for key in keys:
			await _tick()
			var ci: int = keys[key]
			var tl := order.slice(start[ci], start[ci + 1])
			var P := PackedVector3Array()
			var N := PackedVector3Array()
			var C := PackedColorArray()
			var U := PackedVector2Array()
			var U2 := PackedVector2Array()
			var I := PackedInt32Array()
			I.resize(tl.size() * 3)
			var w := 0
			for t in tl:
				for j in 3:
					var vi := idx[t * 3 + j]
					if mark[vi] != ci:
						mark[vi] = ci
						local[vi] = P.size()
						P.append(pos[vi])
						if has_n: N.append(nrm[vi])
						if has_c: C.append(col[vi])
						if has_u: U.append(uv[vi])
						if has_u2: U2.append(uv2[vi])
					I[w] = local[vi]
					w += 1
			var na := []
			na.resize(Mesh.ARRAY_MAX)
			na[Mesh.ARRAY_VERTEX] = P
			if has_n: na[Mesh.ARRAY_NORMAL] = N
			if has_c: na[Mesh.ARRAY_COLOR] = C
			if has_u: na[Mesh.ARRAY_TEX_UV] = U
			if has_u2: na[Mesh.ARRAY_TEX_UV2] = U2
			na[Mesh.ARRAY_INDEX] = I
			if not out.has(key): out[key] = {}
			out[key][si] = na
	box.out = out

## Make the tiles (the mesh stays whole till they're all in), then show them instead.
func _swap(job: Dictionary, out: Dictionary) -> void:
	var made := []
	for key in out:
		await _tick()
		var mi: MeshInstance3D = job.node
		if not is_instance_valid(mi): return
		var m := ArrayMesh.new()
		for si in out[key]:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[key][si])
			m.surface_set_material(m.get_surface_count() - 1, job.mats[si])
		var t := MeshInstance3D.new()
		t.mesh = m
		t.material_override = mi.material_override
		t.cast_shadow = mi.cast_shadow
		t.layers = mi.layers
		t.visibility_range_begin = mi.visibility_range_begin
		t.visibility_range_end = mi.visibility_range_end
		t.visibility_range_begin_margin = mi.visibility_range_begin_margin
		t.visibility_range_end_margin = mi.visibility_range_end_margin
		t.gi_mode = mi.gi_mode
		if mi.has_meta("vis_end"): City.vis(t, mi.get_meta("vis_end"))
		if mi.has_meta("vis_begin"): City.vis_begin(t, mi.get_meta("vis_begin"))
		t.visible = false
		mi.add_child(t)
		made.append(t)
	var node: MeshInstance3D = job.node
	if not is_instance_valid(node): return
	for t in made: t.visible = true
	tiles += made.size()
	node.mesh = null
	done += 1

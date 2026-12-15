class_name MeshStreamer
extends Node
## Keeps only what you can see in video memory. The world is built whole at load (its collision,
## roads and plans are all needed on the CPU anyway), but most of its meshes are only drawn within
## a few hundred metres (their visibility range) or within the camera's far plane. A mesh further
## off than that is read back once, kept compressed in ordinary memory, and its GPU buffers are
## freed; when you come near again it's uploaded back, a few per frame (all at once after a
## teleport). The MeshInstance3D and its ArrayMesh stay as they are: only the rendering server's
## copy of the surfaces comes and goes.
##
## Only meshes used by a single instance and worth the trouble (16 KB or more) take part; shared
## meshes (trees, props, models) and MultiMeshes stay resident. `--nostream` turns it off.

const MIN_BYTES := 16384
const MARGIN_OUT := 400.0        # gone this far past its range: freed
const MARGIN_IN := 220.0         # back within this of its range: uploaded again
const CHECKS_PER_FRAME := 1200
const LOAD_BYTES_PER_FRAME := 6 * 1048576
const UNLOAD_MS_PER_FRAME := 2.0

# entry: [MeshInstance3D, ArrayMesh (null while out), raw size once saved, saved (zstd), size, materials, resident, local AABB]
var entries: Array = []
var cursor := 0
var resident_bytes := 0
var total_bytes := 0
var last_cam := Vector3.INF
var far_default := 3800.0
var unloads := 0
var loads := 0
var known := {}                  # MeshInstance3D -> true: already looked at
var tiler: MeshTiler             # its tiles are taken in once it's done cutting
var _root: Node
var eye: Callable             # where the view is (main's: a fixed dev camera is applied late in the frame)
var camera: Camera3D          # (main's: the viewport's own can be another while in a cockpit view)
var _frames := 0
var _dbg_at := 12

static func _surf_bytes(d: Dictionary) -> int:
	var n := 0
	for k in ["vertex_data", "attribute_data", "skin_data", "index_data"]:
		if d.has(k) and d[k] is PackedByteArray: n += (d[k] as PackedByteArray).size()
	return n

## Finds the meshes that can take part (skipping those in `skip`: the tiler is about to replace
## them). Run once the world is up; again (rescan) to take in what was added since.
func setup(root: Node, skip := {}) -> void:
	_root = root
	_scan(root, skip)
	print("  streamer: %d meshes take part, %.0f MB" % [entries.size(), total_bytes / 1048576.0])

func _scan(root: Node, skip: Dictionary) -> void:
	var users := {}
	var cands: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		stack.append_array(nd.get_children())
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D
			var m := mi.mesh
			if m == null or not (m is ArrayMesh): continue
			users[m] = users.get(m, 0) + 1
			if (m as ArrayMesh).get_blend_shape_count() > 0 or mi.skin != null: continue
			cands.append(mi)
	for mi in cands:
		if known.has(mi) or skip.has(mi): continue
		var m: ArrayMesh = mi.mesh
		if users[m] != 1: continue
		known[mi] = true
		var sz := VramReport._mesh_bytes(m)
		if sz < MIN_BYTES: continue
		entries.append([mi, m, 0, PackedByteArray(), sz, [], true, m.get_aabb()])
		resident_bytes += sz
		total_bytes += sz

## The distance at which an entry is drawn no more.
func _range(e: Array) -> float:
	var mi: MeshInstance3D = e[0]
	var r := mi.visibility_range_end
	if r <= 0.0: r = far_default
	return minf(r + mi.visibility_range_end_margin, far_default)

func _dist(e: Array, p: Vector3) -> float:
	var mi: MeshInstance3D = e[0]
	var bb: AABB = mi.global_transform * (e[7] as AABB)
	var q := p.clamp(bb.position, bb.end)
	return p.distance_to(q)

func _ok(e: Array) -> bool:
	var mi: MeshInstance3D = e[0]
	if not is_instance_valid(mi): return false
	# (something else gave it another mesh meanwhile: it isn't ours to manage any more)
	return mi.mesh == e[1] if e[6] else mi.mesh == null

func _unload(e: Array) -> void:
	var mi: MeshInstance3D = e[0]
	var m: ArrayMesh = e[1]
	if (e[3] as PackedByteArray).is_empty():
		# read back once (the mesh never changes), kept compressed; the materials kept aside
		var surfs: Array = m.get("_surfaces")
		var mats := []
		for d in surfs:
			mats.append(d.get("material"))
			d.erase("material")
		var raw := var_to_bytes(surfs)
		e[3] = raw.compress(FileAccess.COMPRESSION_ZSTD)
		e[5] = mats
		e[2] = raw.size()
	# dropping the mesh frees its buffers on the GPU
	mi.mesh = null
	e[1] = null
	e[6] = false
	resident_bytes -= int(e[4])
	unloads += 1

func _load(e: Array) -> void:
	var mi: MeshInstance3D = e[0]
	var raw := (e[3] as PackedByteArray).decompress(int(e[2]), FileAccess.COMPRESSION_ZSTD)
	var surfs: Array = bytes_to_var(raw)
	var mats: Array = e[5]
	for si in surfs.size():
		if si < mats.size() and mats[si] != null: surfs[si]["material"] = mats[si]
	var m := ArrayMesh.new()
	m.set("_surfaces", surfs)
	mi.mesh = m
	e[1] = m
	e[6] = true
	resident_bytes += int(e[4])
	loads += 1

## Brings everything in line with the camera at p at once (after loading, after a teleport):
## `max_ms` bounds the work before it hands back a frame (it's called again until done).
var _settle_i := 0
func settle(p: Vector3, max_ms := 40.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while _settle_i < entries.size():
		if Time.get_ticks_msec() - t0 > max_ms: return false
		var e: Array = entries[_settle_i]
		_settle_i += 1
		var mi: MeshInstance3D = e[0]
		if not _ok(e): continue
		var d := _dist(e, p)
		var r := _range(e)
		if e[6] and d > r + MARGIN_OUT: _unload(e)
		elif not e[6] and d < r + MARGIN_IN: _load(e)
	_settle_i = 0
	return true

func _process(_dt: float) -> void:
	if tiler != null and tiler._jobs.is_empty():
		# the tiler's done: its tiles take part too
		tiler = null
		var n0 := entries.size()
		_scan(_root, {})
		print("  streamer: +%d tiles, %d meshes, %.0f MB in all" % [entries.size() - n0, entries.size(), total_bytes / 1048576.0])
	if entries.is_empty(): return
	var cam := camera if is_instance_valid(camera) else get_viewport().get_camera_3d()
	if cam == null: return
	far_default = cam.far
	var p: Vector3 = eye.call() if eye.is_valid() else cam.global_position
	# a jump (a teleport, the planet re-centring): bring the new place in at once
	if last_cam == Vector3.INF or p.distance_to(last_cam) > 250.0:
		var tj := Time.get_ticks_msec()
		for e in entries:
			if e[6]: continue
			var mi: MeshInstance3D = e[0]
			if _ok(e) and _dist(e, p) < _range(e) + MARGIN_IN: _load(e)
		_dbg_at = _frames + 1
		if Time.get_ticks_msec() - tj > 50: print("streamer: brought the new place in, %d ms" % (Time.get_ticks_msec() - tj))
	if OS.get_cmdline_user_args().has("--streamdebug") and _frames % 5 == 0: printerr("streamdebug frame %d cam %s resident %.0f MB, %d out %d in" % [_frames, p, resident_bytes / 1048576.0, unloads, loads])
	last_cam = p
	_frames += 1
	if _frames == _dbg_at and OS.get_cmdline_user_args().has("--streamdebug"):
		var shown := 0
		for e in entries:
			var mi: MeshInstance3D = e[0]
			if not is_instance_valid(mi): continue
			var d := _dist(e, p)
			if d > 1200.0 or not "Island" in str(mi.get_path()): continue
			printerr("streamdebug %s d=%.0f r=%.0f resident=%s rs=%d saved=%d vis=%s path=%s" % [mi.name, d, _range(e), e[6], 0 if e[1] == null else (e[1] as ArrayMesh).get_surface_count(), (e[3] as PackedByteArray).size(), mi.is_visible_in_tree(), mi.get_path()])
			shown += 1
			if shown > 40: break
	var load_budget := LOAD_BYTES_PER_FRAME
	var t0 := Time.get_ticks_usec()
	var n := mini(CHECKS_PER_FRAME, entries.size())
	for k in n:
		cursor = (cursor + 1) % entries.size()
		var e: Array = entries[cursor]
		var mi: MeshInstance3D = e[0]
		if not _ok(e): continue
		var d := _dist(e, p)
		var r := _range(e)
		if not e[6]:
			if d < r + MARGIN_IN and load_budget > 0:
				_load(e)
				load_budget -= int(e[4])
		elif d > r + MARGIN_OUT and (Time.get_ticks_usec() - t0) < UNLOAD_MS_PER_FRAME * 1000.0:
			_unload(e)

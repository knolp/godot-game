class_name VramReport
extends RefCounted
## `--vram`: where the video memory goes, once the world has loaded. Godot's own counters give the
## totals (textures, buffers); this walks every node, material and mesh and adds up what each
## holds, so the totals can be split by kind: render targets and shadow maps, asset textures (by
## who uses them), mesh geometry (by region), MultiMesh instance data, and what's left over.
## Shaders aren't in it: compiled pipelines live in the driver's memory, not in video memory
## Godot allocates (and are small next to these).

static func _tex_bytes(t: Texture) -> int:
	if t == null: return 0
	if t is ViewportTexture: return 0          # (counted with the render targets)
	if t is Texture2D:
		var img := (t as Texture2D).get_image()
		if img == null: return (t as Texture2D).get_width() * (t as Texture2D).get_height() * 4
		var b := img.get_data_size()
		# a texture that will get mipmaps on the GPU but has none in the image
		if not img.has_mipmaps() and not img.is_compressed() and (t is NoiseTexture2D or t is GradientTexture2D): pass
		return b
	if t is Texture3D:
		var n := 0
		for im in (t as Texture3D).get_data(): n += (im as Image).get_data_size()
		return n
	if t is TextureLayered:
		var tl := t as TextureLayered
		var im0 := tl.get_layer_data(0)
		return (im0.get_data_size() if im0 else 0) * tl.get_layers()
	return 0

static func _mat_textures(m: Material, out: Array) -> void:
	if m == null: return
	if m is BaseMaterial3D:
		for i in BaseMaterial3D.TEXTURE_MAX:
			var t := (m as BaseMaterial3D).get_texture(i)
			if t: out.append(t)
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader:
			for u in sm.shader.get_shader_uniform_list():
				var v = sm.get_shader_parameter(u.name)
				if v is Texture: out.append(v)
	if m.next_pass: _mat_textures(m.next_pass, out)

## The mesh's buffers on the GPU, by its arrays' formats (positions, normals and tangents packed
## the way Godot 4 stores them, colours as RGBA8, indices 16 or 32 bit).
static func _mesh_bytes(mesh: Mesh) -> int:
	if mesh == null: return 0
	var n := 0
	for si in mesh.get_surface_count():
		var vc := 0
		var ic := 0
		var fmt := 0
		if mesh is ArrayMesh:
			var am := mesh as ArrayMesh
			vc = am.surface_get_array_len(si)
			ic = am.surface_get_array_index_len(si)
			fmt = am.surface_get_format(si)
		else:
			var arr := mesh.surface_get_arrays(si)
			if arr.is_empty(): continue
			vc = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			ic = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] != null else 0
			fmt = Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TEX_UV
		var stride := 12
		if fmt & Mesh.ARRAY_FORMAT_NORMAL: stride += 4
		if fmt & Mesh.ARRAY_FORMAT_TANGENT: stride += 4
		if fmt & Mesh.ARRAY_FORMAT_COLOR: stride += 4
		if fmt & Mesh.ARRAY_FORMAT_TEX_UV: stride += 8
		if fmt & Mesh.ARRAY_FORMAT_TEX_UV2: stride += 8
		if fmt & Mesh.ARRAY_FORMAT_BONES: stride += 8
		if fmt & Mesh.ARRAY_FORMAT_WEIGHTS: stride += 8
		n += vc * stride + ic * (2 if vc < 65536 else 4)
	return n

static func run(main: Node) -> void:
	var tree := main.get_tree()
	for f in 30: await tree.process_frame
	var vp := main.get_viewport()
	var MB := 1048576.0
	var total := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var tex_total := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var buf_total := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)

	# ---- walk everything
	var tex_owner := {}          # Texture -> group
	var mesh_seen := {}
	var mesh_by := {}            # group -> bytes
	var mm_by := {}              # group -> bytes
	var mm_count := 0
	var mesh_count := 0
	var particles := 0
	var stack: Array = [tree.root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		stack.append_array(nd.get_children())
		# the group: the region or system it belongs to (the child of main, or of a region's root)
		var top: Node = nd
		while top.get_parent() != null and top.get_parent() != main and top.get_parent() != tree.root: top = top.get_parent()
		var grp := String(top.name)
		var mats: Array = []
		var mesh: Mesh = null
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D
			mesh = mi.mesh
			mats.append(mi.material_override); mats.append(mi.material_overlay)
			if mesh:
				for si in mesh.get_surface_count():
					mats.append(mesh.surface_get_material(si)); mats.append(mi.get_surface_override_material(si))
		elif nd is MultiMeshInstance3D:
			var mmi := nd as MultiMeshInstance3D
			mats.append(mmi.material_override)
			if mmi.multimesh:
				var mm := mmi.multimesh
				mesh = mm.mesh
				var per := (48 if mm.transform_format == MultiMesh.TRANSFORM_3D else 32) + (16 if mm.use_colors else 0) + (16 if mm.use_custom_data else 0)
				mm_by[grp] = mm_by.get(grp, 0) + mm.instance_count * per
				mm_count += 1
				if mesh:
					for si in mesh.get_surface_count(): mats.append(mesh.surface_get_material(si))
		elif nd is CPUParticles3D:
			var cp := nd as CPUParticles3D
			mesh = cp.mesh
			particles += cp.amount
			mm_by["particles"] = mm_by.get("particles", 0) + cp.amount * 80
			if mesh:
				for si in mesh.get_surface_count(): mats.append(mesh.surface_get_material(si))
		elif nd is GPUParticles3D:
			var gp := nd as GPUParticles3D
			particles += gp.amount
			mm_by["particles"] = mm_by.get("particles", 0) + gp.amount * 160
			mats.append(gp.process_material)
			for p in gp.draw_passes:
				var dm := gp.get_draw_pass_mesh(p)
				if dm: mats.append(dm.surface_get_material(0))
		elif nd is Sprite3D:
			if (nd as Sprite3D).texture: tex_owner[(nd as Sprite3D).texture] = tex_owner.get((nd as Sprite3D).texture, grp)
		elif nd is Label3D:
			pass
		elif nd is TextureRect:
			if (nd as TextureRect).texture: tex_owner[(nd as TextureRect).texture] = tex_owner.get((nd as TextureRect).texture, "HUD/UI")
		elif nd is CanvasItem and (nd as CanvasItem).material:
			mats.append((nd as CanvasItem).material)
		elif nd is WorldEnvironment:
			var e := (nd as WorldEnvironment).environment
			if e and e.sky: mats.append(e.sky.sky_material)
		if mesh and not mesh_seen.has(mesh):
			mesh_seen[mesh] = true
			mesh_by[grp] = mesh_by.get(grp, 0) + _mesh_bytes(mesh)
			mesh_count += 1
		var texs: Array = []
		for m in mats: _mat_textures(m, texs)
		for t in texs:
			if not tex_owner.has(t): tex_owner[t] = grp if not (nd is CanvasItem) else "HUD/UI"
	# the world map (HUD minimap and the pause menu share one) is kept as a script variable too
	var tex_by := {}
	var tex_list := []
	for t in tex_owner:
		var b := _tex_bytes(t)
		var g: String = tex_owner[t]
		tex_by[g] = tex_by.get(g, 0) + b
		tex_list.append([b, g, (t as Resource).resource_path if (t as Resource).resource_path != "" else t.get_class(), (t as Texture2D).get_width() if t is Texture2D else 0, (t as Texture2D).get_height() if t is Texture2D else 0])
	tex_list.sort_custom(func(a, b): return a[0] > b[0])

	# ---- render targets, estimated from the viewport and the settings
	var sz := Vector2(vp.get_visible_rect().size) * vp.scaling_3d_scale
	var px := sz.x * sz.y
	var msaa: int = [1, 2, 4, 8][vp.msaa_3d]
	var env: Environment = main.get("env")
	var rt := {}
	rt["colour (HDR, RGBA16F)"] = px * 8.0 * (1 + (msaa if msaa > 1 else 0))
	rt["depth"] = px * 4.0 * (1 + (msaa if msaa > 1 else 0))
	rt["normal/roughness"] = px * 4.0 * (1 + (msaa if msaa > 1 else 0))
	if env and env.glow_enabled: rt["glow (mip chain)"] = px * 8.0 * 0.66
	if env and env.ssao_enabled: rt["SSAO"] = px * 0.25 * 2.0 * 3
	if env and env.ssr_enabled: rt["SSR"] = px * 8.0 * 1.5
	rt["screen copies, luminance, 2D"] = px * 8.0 * 1.4 + Vector2(vp.get_visible_rect().size).x * Vector2(vp.get_visible_rect().size).y * 4.0
	var ds := int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))
	var dbits := 4 if ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits", true) == false else 2
	rt["sun shadow map %d²" % ds] = ds * ds * dbits
	var ps := int(vp.positional_shadow_atlas_size)
	rt["lamp shadow atlas %d²" % ps] = ps * ps * (2 if vp.positional_shadow_atlas_16_bits else 4)
	rt["sky (radiance cubemap)"] = 256 * 256 * 6 * 8 * 1.33 if env and env.sky else 0
	var rt_sum := 0.0
	for k in rt: rt_sum += rt[k]
	var asset_tex := 0
	for g in tex_by: asset_tex += tex_by[g]
	var mesh_sum := 0
	for g in mesh_by: mesh_sum += mesh_by[g]
	var mm_sum := 0
	for g in mm_by: mm_sum += mm_by[g]

	var L := func(s: String) -> void: printerr("vram " + s)
	L.call("=== %s, %dx%d at render scale %.2f, MSAA %dx" % [RenderingServer.get_video_adapter_name(), int(vp.get_visible_rect().size.x), int(vp.get_visible_rect().size.y), vp.scaling_3d_scale, msaa])
	L.call("total %.0f MB = textures %.0f MB + buffers %.0f MB (+ %.0f MB other)" % [total / MB, tex_total / MB, buf_total / MB, (total - tex_total - buf_total) / MB])
	L.call("-- textures %.0f MB:" % (tex_total / MB))
	L.call("   asset textures (found on materials): %.0f MB in %d textures" % [asset_tex / MB, tex_owner.size()])
	var gk := tex_by.keys()
	gk.sort_custom(func(a, b): return tex_by[a] > tex_by[b])
	for g in gk.slice(0, 14): L.call("      %-28s %6.1f MB" % [g, tex_by[g] / MB])
	L.call("   render targets + shadow maps (estimated): %.0f MB" % (rt_sum / MB))
	for k in rt: L.call("      %-28s %6.1f MB" % [k, rt[k] / MB])
	L.call("   left over (fonts, imported but unused, engine defaults, estimate error): %.0f MB" % ((tex_total - asset_tex - rt_sum) / MB))
	L.call("   biggest single textures:")
	for e in tex_list.slice(0, 16): L.call("      %6.1f MB  %5dx%-5d %-22s %s" % [e[0] / MB, e[3], e[4], e[1], e[2]])
	L.call("-- buffers %.0f MB:" % (buf_total / MB))
	L.call("   mesh geometry (estimated from formats): %.0f MB in %d meshes" % [mesh_sum / MB, mesh_count])
	var mk := mesh_by.keys()
	mk.sort_custom(func(a, b): return mesh_by[a] > mesh_by[b])
	for g in mk.slice(0, 16): L.call("      %-28s %6.1f MB" % [g, mesh_by[g] / MB])
	L.call("   MultiMesh instance data + particles: %.0f MB (%d multimeshes, %d particles)" % [mm_sum / MB, mm_count, particles])
	var qk := mm_by.keys()
	qk.sort_custom(func(a, b): return mm_by[a] > mm_by[b])
	for g in qk.slice(0, 8): L.call("      %-28s %6.1f MB" % [g, mm_by[g] / MB])
	L.call("   left over (uniforms, lights, culling, staging, estimate error): %.0f MB" % ((buf_total - mesh_sum - mm_sum) / MB))
	var st = main.get("streamer")
	if st and (st as MeshStreamer).entries.size() > 0:
		var ms := st as MeshStreamer
		L.call("-- streaming: %d meshes take part, %.0f MB of them resident of %.0f MB (%d out, %d back in so far)" % [ms.entries.size(), ms.resident_bytes / MB, ms.total_bytes / MB, ms.unloads, ms.loads])

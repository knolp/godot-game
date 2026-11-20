extends SceneTree
## Prints the structure of imported models: mesh nodes, size, surfaces and material colours.
## godot --headless -s tools/inspect_models.gd -- res://assets/test
func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	for f in DirAccess.get_files_at(dir):
		if not (f.ends_with(".fbx") or f.ends_with(".glb")): continue
		var ps: PackedScene = load(dir + "/" + f)
		var n := ps.instantiate()
		var box := AABB()
		var first := true
		var info := []
		var stack := [[n, Transform3D.IDENTITY]]
		while not stack.is_empty():
			var e = stack.pop_back()
			var node: Node = e[0]
			var xf: Transform3D = e[1]
			if node is Node3D: xf = xf * (node as Node3D).transform
			if node is MeshInstance3D:
				var mi := node as MeshInstance3D
				var bb := xf * mi.mesh.get_aabb()
				if first: box = bb; first = false
				else: box = box.merge(bb)
				var mats := []
				for s in mi.mesh.get_surface_count():
					var m := mi.get_active_material(s)
					if m is StandardMaterial3D:
						mats.append("%s%s" % [(m as StandardMaterial3D).albedo_color.to_html(false), "+tex" if (m as StandardMaterial3D).albedo_texture else ""])
					else: mats.append(str(m))
				info.append("%s(%d tris?, %s)" % [mi.name, mi.mesh.get_faces().size() / 3, ",".join(mats)])
			for c in node.get_children(): stack.append([c, xf])
		print("%s: size %s, origin-min %s | %s" % [f, box.size, box.position, " ".join(info)])
	quit()

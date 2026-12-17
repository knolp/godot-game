extends RefCounted
## Fjell E4, an original Scandinavian electric fastback. Local forward +Z.
static func build(paint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "FjellE4"
	var rings := []
	for s in [[2.3,.52,.73,.85],[2.12,.73,.94,.96],[1.5,.83,.94,.98],[.7,.84,.96,.98],[-.7,.87,.96,.98],[-1.65,.91,.94,.98],[-2.15,.85,.88,.95],[-2.3,.56,.78,.85]]:
		var z: float = s[0]
		var h: float = s[1]
		var w: float = s[2]
		var b: float = s[3]
		rings.append([Vector3(-b*.9,.2,z),Vector3(-b,.42,z),Vector3(-w,h,z),Vector3(w,h,z),Vector3(b,.42,z),Vector3(b*.9,.2,z)])
	_loft(root,rings,Supercar._mat(paint,.24,.25))
	rings.clear()
	for s in [[1.14,.83,.79],[.65,1.31,.68],[.14,1.48,.65],[-.65,1.46,.65],[-1.38,1.17,.73],[-1.95,.87,.83]]:
		var z: float = s[0]
		var h: float = s[1]
		var w: float = s[2]
		rings.append([Vector3(-.84,.81,z),Vector3(-w,h,z),Vector3(w,h,z),Vector3(.84,.81,z)])
	_loft(root,rings,Supercar._mat(Color("283946"),.14,.62))
	var dark := Supercar._mat(Color("1d2226"),.45)
	var chrome := Supercar._mat(Color("b1bbc4"),.28,.65)
	var head := Supercar._mat(Color("a2adb3"),.3,0,true)
	var tail := Supercar._mat(Color("72242c"),.3,0,true)
	Supercar._box(root,Vector3(1.48,.04,.055),Vector3(0,.64,2.25),head)
	Supercar._box(root,Vector3(1.55,.055,.05),Vector3(0,.78,-2.25),tail)
	Supercar._box(root,Vector3(1.2,.09,.07),Vector3(0,.3,2.27),dark)
	Supercar._box(root,Vector3(.48,.12,.02),Vector3(0,.47,-2.31),chrome)
	for side: float in [-1,1]:
		for z in [-.58,.48]:
			Supercar._box(root,Vector3(.018,.035,.15),Vector3(side*.957,.75,z),dark)
		Supercar._box(root,Vector3(.18,.09,.22),Vector3(side*.94,.98,.69),dark)
	var wheels := []
	for z: float in [1.41,-1.41]:
		for side: float in [-1,1]:
			var wheel := Node3D.new()
			wheel.position = Vector3(side*.88,.36,z)
			root.add_child(wheel)
			wheels.append(wheel)
			for spec in [[.36,.25,dark],[.245,.264,chrome],[.135,.27,dark]]:
				var mesh := CylinderMesh.new()
				mesh.top_radius=spec[0]; mesh.bottom_radius=spec[0]; mesh.height=spec[1]; mesh.radial_segments=24
				var mi := MeshInstance3D.new()
				mi.mesh=mesh; mi.material_override=spec[2]; mi.rotation.z=PI/2
				wheel.add_child(mi)
	root.set_meta("wheels",wheels)
	root.set_meta("head",head)
	root.set_meta("tail",tail)
	return root

static func _loft(root: Node3D,rings: Array,mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Supercar._loft(st,rings,Color.WHITE)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh=st.commit(); mi.material_override=mat
	root.add_child(mi)

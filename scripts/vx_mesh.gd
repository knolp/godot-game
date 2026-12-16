extends RefCounted
## Low-poly sections. Bake all fixed pieces on a pivot into a single vertex-coloured surface.
var surface := SurfaceTool.new()

func _init() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)

func face(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, paint: int) -> void:
	surface.set_color(City.hexc(paint))
	surface.add_vertex(a)
	if (b-a).cross(c-a).dot(inside-a) > 0:
		surface.add_vertex(b)
		surface.add_vertex(c)
	else:
		surface.add_vertex(c)
		surface.add_vertex(b)

func loft(rings: Array, paint: int, trim := []) -> void:
	for i in rings.size()-1:
		var a: Array = rings[i]
		var b: Array = rings[i+1]
		var mid: Vector3 = (a[0]+a[a.size()/2]+b[0]+b[b.size()/2])*0.25
		for k in a.size():
			var n := (k+1)%a.size()
			var color: int = trim[k] if k < trim.size() and trim[k] else paint
			face(a[k],a[n],b[n],mid,color)
			face(a[k],b[n],b[k],mid,color)
		for r in [a,b]:
			if r != rings.front() and r != rings.back(): continue
			for k in range(1,r.size()-1):
				face(r[0],r[k],r[k+1],mid,paint)

# Each station gives its centre and the horizontal and vertical radii.
func body(stations: Array, paint: int, trim := [], basis := Basis.IDENTITY) -> void:
	var rings := []
	for s in stations:
		var ring := []
		for p in [Vector2(-0.49,1),Vector2(0.49,1),Vector2(0.88,0.54),Vector2(1,0.02),
				Vector2(0.68,-0.77),Vector2(0.36,-1),Vector2(-0.36,-1),Vector2(-0.68,-0.77),
				Vector2(-1,0.02),Vector2(-0.88,0.54)]:
			ring.append(s[0]+basis*Vector3(p.x*s[1],p.y*s[2],0))
		rings.append(ring)
	loft(rings,paint,trim)

func rail(a: Vector3, b: Vector3, w: float, h: float, paint: int) -> void:
	var axis := (b-a).normalized()
	var basis := Basis.looking_at(axis,Vector3.UP if absf(axis.y)<0.98 else Vector3.FORWARD)
	var x := basis.x*w*0.5
	var y := basis.y*h*0.5
	loft([[a-x-y,a+x-y,a+x+y,a-x+y],[b-x-y,b+x-y,b+x+y,b-x+y]],paint)

func finish(parent: Node3D, material: Material = null) -> MeshInstance3D:
	surface.generate_normals()
	surface.index()
	var mi := MeshInstance3D.new()
	mi.mesh = surface.commit()
	if material == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.63
		material = m
	mi.material_override = material
	parent.add_child(mi)
	return mi

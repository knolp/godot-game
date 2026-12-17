extends RefCounted
## Fjell E4: authored original fastback in Blender, not a procedural box car.
## tools/models/ev/fjell_e4.py exports the curved body and the separate wheel.
const BODY := "res://assets/models/ev/e4_body.glb"
const WHEEL := "res://assets/models/ev/e4_wheel.glb"

static func build(paint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "FjellE4"
	var body: Node3D = (load(BODY) as PackedScene).instantiate()
	body.name = "Coachwork"
	root.add_child(body)
	var skin := _material(Color(paint.r,paint.g,paint.b),0.29,0.42)
	skin.clearcoat_enabled = true
	skin.clearcoat = 0.32
	skin.clearcoat_roughness = 0.25
	var head := _material(Color("dce9fb"),0.22,0.05)
	head.emission_enabled = true
	head.emission = Color("dce9fb")
	head.emission_energy_multiplier = 0.65
	var tail := _material(Color("c72236"),0.28,0.05)
	tail.emission_enabled = true
	tail.emission = Color("df182d")
	tail.emission_energy_multiplier = 0.5
	# Keep the separate imported PBR materials for glass, rubber, dark trim,
	# alloy and lenses. Replace only the named paint and active light surfaces.
	for mi: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if not m: continue
			match m.resource_name:
				"Fjell_Paint": mi.set_surface_override_material(i,skin)
				"Fjell_Head": mi.set_surface_override_material(i,head)
				"Fjell_Tail": mi.set_surface_override_material(i,tail)
	var wheels := []
	var spins := []
	var wheel_scene := load(WHEEL) as PackedScene
	for z in [1.42,-1.42]:
		for side in [-1.0,1.0]:
			var steer := Node3D.new()
			steer.position = Vector3(side*0.85,0.36,z)
			root.add_child(steer)
			wheels.append(steer)
			var spin := Node3D.new()
			steer.add_child(spin)
			spins.append(spin)
			var part: Node3D = wheel_scene.instantiate()
			part.scale.x = side
			spin.add_child(part)
	root.set_meta("wheels",wheels)
	root.set_meta("wheel_spins",spins)
	root.set_meta("head",head)
	root.set_meta("tail",tail)
	return root

static func _material(c: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = roughness
	m.metallic = metallic
	return m

class_name CarFleet
extends RefCounted
## Every car on the street, drawn as one MultiMesh per part (paint, glass, tyres, rims, lights, taxi sign),
## plus the driving model for the car you are in, ported from the browser version's updateGround().

const TOP := 34.0      # top speed, m/s
const ACC := 9.0
const MAX_STEER := 0.55
const WHEELBASE := 2.8
const GRIP := 9.8

var cars: Array = []
var col: CityCollision
var mm := {}           # part name -> MultiMesh
var hyper_car: Vehicle = null
var rally_car: Vehicle = null
var electric_car: Vehicle = null
var own_models: Array = []      # the Super Jeeps and the bus: cars with their own models and lamps
var head_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D

const CELL := 200.0       # cars are drawn in blocks this size, so each block can fade by distance
const MODEL_R := 320.0    # the detailed (Quaternius) cars this close, the plain boxes beyond
## The car models and which of their materials take the car's paint (alpha 1), the head and tail
## lights (0.5, 0.25: they glow at night) and the windows (0.75: glossy). The taxi and the police
## car keep their own livery.
const MODELS := [
	["cars/NormalCar1.fbx", 30, {"Blue": 1.0}],
	["cars/NormalCar2.fbx", 26, {"LightBlue": 1.0}],
	["cars/SUV.fbx", 24, {"White": 1.0}],
	["cars/SportsCar2.fbx", 8, {"White": 1.0}],
	["cars/SportsCar.fbx", 4, {"Orange": 1.0, "DarkOrange": 1.0}],
	["cars/Cop.fbx", 3, {}],
]
const TAXI_MODEL := ["cars/Taxi.fbx", 0, {}]
var car_shader: Shader
var car_mats: Array = []
var model_meshes: Array = []
var _root: Node3D

var CARCOL := [0x1c1d21, 0xe8e8e4, 0x9aa0a6, 0x26365a, 0x8f2620, 0x2f4b3a, 0x55585e]
const TAXI := 0xf6c21c

func _init(root: Node3D, collision: CityCollision, spots: Array, R: Rng) -> void:
	col = collision
	_root = root
	for i in spots.size():
		var s: Array = spots[i]
		var car := Vehicle.new()
		car.index = i
		car.x = s[0]; car.z = s[1]; car.yaw = s[2]
		car.y = City.ground_y(car.x, car.z)
		var hex: int = TAXI if R.next() < 0.12 else R.pick(CARCOL)
		car.taxi = hex == TAXI
		car.paint = City.hexc(hex)
		cars.append(car)
		col.update_car(car)
	_build_meshes(root)
	# one hypercar, parked on 7th Ave near where you start
	var best: Vehicle = null
	for car in cars:
		if car.taxi: continue
		# room to drive out: nothing parked within 9 m
		var free := true
		for o in cars:
			if o != car and Vector2(o.x - car.x, o.z - car.z).length() < 9.0: free = false; break
		if not free: continue
		if best == null or Vector2(car.x - City.ave_x(4), car.z - City.st_z(5)).length() < Vector2(best.x - City.ave_x(4), best.z - City.st_z(5)).length():
			best = car
	if best:
		make_hyper(best, root)
	for car in cars:
		place(car)

## Convert a real parking bay to the E4; do not obstruct a road or add a new collision slot.
func make_electric(car: Vehicle, root: Node3D) -> void:
	car.electric = true
	car.top = 48.0
	car.acc = 12.0
	car.grip_k = 1.05
	car.drag_k = 0.00034
	car.wade = 0.5
	car.paint = Color("477781")
	car.model = preload("res://scripts/electric_car.gd").build(car.paint)
	root.add_child(car.model)
	electric_car = car
	own_models.append(car)
	place(car)
	print("  Fjell E4 at (%.1f, %.1f)" % [car.x,car.z])

func make_hyper(car: Vehicle, root: Node3D) -> void:
	car.hyper = true
	car.top = 105.0          # flat out about 340 km/h
	car.acc = 17.0
	car.grip_k = 1.35
	car.drag_k = 0.0002
	car.paint = City.hexc(0xf28a12)
	car.model = Supercar.build(car.paint)
	root.add_child(car.model)
	hyper_car = car
	print("  hypercar at (%.1f, %.1f) yaw %.2f" % [car.x, car.z, car.yaw])

# ---------- meshes ----------
static func _bake(prim: PrimitiveMesh, xf: Transform3D, taper := false) -> Array:
	var a := prim.get_mesh_arrays()
	var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in vv.size():
		var p := vv[i]
		if taper and p.y > 0:
			p.x *= 0.84
			p.z = p.z * 0.66 + 0.03
		vv[i] = xf * p
	a[Mesh.ARRAY_VERTEX] = vv
	a[Mesh.ARRAY_NORMAL] = null
	a[Mesh.ARRAY_TANGENT] = null
	return a

static func _merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in parts:
		var tmp := ArrayMesh.new()
		tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		st.append_from(tmp, 0, Transform3D.IDENTITY)
	st.generate_normals()
	return st.commit()

static func _box(sx: float, sy: float, sz: float, ox: float, oy: float, oz: float, taper := false) -> Array:
	var b := BoxMesh.new()
	return _bake(b, Transform3D(Basis.from_scale(Vector3(sx, sy, sz)), Vector3(ox, oy, oz)), taper)

static func _wheels(r: float, h: float, segs: int, xo: float) -> ArrayMesh:
	var parts := []
	for w in [[0.86, 1.42], [-0.86, 1.42], [0.86, -1.42], [-0.86, -1.42]]:
		var c := CylinderMesh.new()
		c.top_radius = r; c.bottom_radius = r; c.height = h; c.radial_segments = segs; c.rings = 1
		parts.append(_bake(c, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(w[0] * xo, 0.34, w[1]))))
	return _merge(parts)

## Paint, glass, tyres, rims and lamps as separate meshes so each can take its own material.
static func part_meshes() -> Dictionary:
	return {
		"paint": _merge([_box(1.9, 0.6, 4.5, 0, 0.6, 0), _box(1.46, 0.06, 1.66, 0, 1.4, -0.13)]),
		"glass": _merge([_box(1.72, 0.5, 2.5, 0, 1.13, -0.2, true)]),
		"tyre": _wheels(0.34, 0.24, 18, 1.0),
		"rim": _wheels(0.2, 0.26, 12, 1.01),
		"head": _merge([_box(1.7, 0.14, 0.08, 0, 0.62, 2.26)]),
		"tail": _merge([_box(1.7, 0.12, 0.08, 0, 0.66, -2.26)]),
		"sign": _merge([_box(0.62, 0.2, 0.24, 0, 1.52, -0.2)]),
	}

func _mat(c: Color, unshaded := false, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if unshaded: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _build_meshes(root: Node3D) -> void:
	var meshes := part_meshes()
	head_mat = _mat(City.hexc(0x888880), true)
	tail_mat = _mat(City.hexc(0x661111), true)
	var paint := _mat(Color.WHITE, false, 0.35)
	paint.vertex_color_use_as_albedo = true
	var glass := _mat(City.hexc(0x14171b), false, 0.15)
	# which model each car is, then the cars by block and model
	var total := 0
	for m in MODELS: total += m[1]
	var R := Rng.new(4242)
	var groups := {}   # [cell, model index (-1 boxes)] -> [car indices]
	var model_of := {}
	for car in cars:
		var mi := MODELS.size()     # the taxi
		if not car.taxi:
			var r := R.next() * total
			mi = 0
			while mi < MODELS.size() - 1 and r >= MODELS[mi][1]:
				r -= MODELS[mi][1]
				mi += 1
		model_of[car.index] = mi
		car.look = mi
		var cell := Vector2i(floori(car.x / CELL), floori(car.z / CELL))
		for key in [[cell, mi], [cell, -1]]:
			if not groups.has(key): groups[key] = []
			groups[key].append(car.index)
	var model_mesh := []
	for k in MODELS.size() + 1:
		var spec: Array = TAXI_MODEL if k == MODELS.size() else MODELS[k]
		var tags: Dictionary = spec[2].duplicate()
		tags["Headlights"] = 0.5
		tags["WhiteLights"] = 0.5
		tags["TailLights"] = 0.25
		tags["Windows"] = 0.75
		model_mesh.append(_front_to_z(ModelLib.tagged(spec[0], tags)))
	model_meshes = model_mesh
	for car in cars:
		if car.look >= 0 and model_mesh[car.look] == null: car.look = -1
	car_shader = Shader.new()
	car_shader.code = CAR_SHADER
	var cm := ShaderMaterial.new()
	cm.shader = car_shader
	car_mats.append(cm)
	for key in groups:
		var idx: Array = groups[key]
		var mi: int = key[1]
		var c: Vector2i = key[0]
		var parts := {}
		if mi < 0:
			parts = {"paint": [meshes["paint"], paint], "glass": [meshes["glass"], glass]}
		elif model_mesh[mi] != null:
			parts = {"model": [model_mesh[mi], cm]}
		else:
			# no model: the sedan parts up close too
			parts = {"tyre": [meshes["tyre"], _mat(City.hexc(0x141517), false, 0.9)], "rim": [meshes["rim"], _mat(City.hexc(0x9aa1a8), false, 0.4)],
				"head": [meshes["head"], head_mat], "tail": [meshes["tail"], tail_mat], "sign": [meshes["sign"], _mat(City.hexc(0xfff2b0), true)]}
		for part in parts:
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.use_colors = part == "paint" or part == "model"
			m.use_custom_data = part == "model"
			m.mesh = parts[part][0]
			m.instance_count = idx.size()
			var node := MultiMeshInstance3D.new()
			node.multimesh = m
			node.material_override = parts[part][1]
			root.add_child(node)
			# the plain boxes stand in for every car of the block beyond the model range
			if mi < 0 and model_mesh[0] != null:
				City.vis_begin(node, MODEL_R)
				City.vis(node, 1400.0)       # (and gone where a car's a speck)
			elif part == "model":
				City.vis(node, MODEL_R)
			for j in idx.size():
				var car: Vehicle = cars[idx[j]]
				if part == "sign" and not car.taxi: continue
				car.slots.append([m, j])
				if part == "paint": m.set_instance_color(j, car.paint)
				if part == "model":
					m.set_instance_custom_data(j, car.paint)
					m.set_instance_color(j, Color.WHITE)

## The baked car turned so its headlights face +Z like the game's cars.
func _front_to_z(mesh: ArrayMesh) -> ArrayMesh:
	if mesh == null or ModelLib.headless(): return mesh
	var a := mesh.surface_get_arrays(0)
	var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var cc: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var zs := 0.0
	var n := 0
	for i in vv.size():
		if absf(cc[i].a - 0.5) < 0.05: zs += vv[i].z; n += 1
	if n == 0 or zs / n > 0.0: return mesh
	var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in vv.size():
		vv[i] = Vector3(-vv[i].x, vv[i].y, -vv[i].z)
		if nn.size() > i: nn[i] = Vector3(-nn[i].x, nn[i].y, -nn[i].z)
	a[Mesh.ARRAY_VERTEX] = vv
	a[Mesh.ARRAY_NORMAL] = nn
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out

const CAR_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform float lights = 0.0;
varying vec4 vc;
void vertex() {
	vc = COLOR;
	if (COLOR.a > 0.9) vc.rgb = INSTANCE_CUSTOM.rgb;
}
void fragment() {
	ALBEDO = vc.rgb;
	float a = vc.a;
	ROUGHNESS = a > 0.9 ? 0.32 : (a > 0.65 ? 0.12 : 0.75);
	SPECULAR = a > 0.65 ? 0.7 : 0.4;
	if (a > 0.4 && a < 0.6) EMISSION = vec3(1.0, 0.95, 0.8) * lights * 2.5;
	if (a > 0.15 && a < 0.35) EMISSION = vec3(1.0, 0.08, 0.04) * (0.3 + lights * 1.8);
}
"""

## Give the car you get into a copy of its model of its own. The street cars are drawn in blocks,
## the detailed models up close and plain boxes far off, judged by the block it was parked in; once
## you drive it away, that block's switch would swap your car for the plain box (and back) as you
## go, so from then on it's drawn on its own, always as itself.
func adopt(car: Vehicle) -> void:
	if car.model or car.solo or car.look < 0: return
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = model_meshes[car.look]
	m.instance_count = 1
	m.set_instance_custom_data(0, car.paint)
	m.set_instance_color(0, Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = car_mats[0]
	node.custom_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
	_root.add_child(node)
	City.vis(node, 1200.0)
	car.solo = node

## The bounds of the car's body as drawn (for its lamps), or the sedan's.
func body_box(car: Vehicle) -> AABB:
	if car.electric: return AABB(Vector3(-0.98, 0.2, -2.31), Vector3(1.96, 1.28, 4.62))
	if car.rally: return AABB(Vector3(-0.88, 0.2, -2.04), Vector3(1.76, 1.25, 4.1))
	if car.jeep: return AABB(Vector3(-1.0, 0.9, -2.45), Vector3(2.0, 1.4, 4.9))
	if car.bus: return AABB(Vector3(-1.28, 0.3, -6.0), Vector3(2.56, 2.8, 12.0))
	if car.hyper: return AABB(Vector3(-1.0, 0.2, -2.33), Vector3(2.0, 0.95, 4.66))
	if car.look >= 0 and model_meshes[car.look] != null:
		return (model_meshes[car.look] as Mesh).get_aabb()
	return AABB(Vector3(-0.95, 0.0, -2.27), Vector3(1.9, 1.45, 4.54))

func place(car: Vehicle) -> void:
	var xf := car.xform()
	if car.truck: _trail(car)
	if car.solo:
		car.solo.visible = not car.hidden
		car.solo.multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3.ZERO))
		car.solo.global_transform = xf
	if car.model:
		car.model.visible = not car.hidden
		car.model.global_transform = xf
		for wn in car.model.get_meta("wheel_spins",car.model.get_meta("wheels")):
			(wn as Node3D).rotation.x += car.v * 0.016 / 0.36
		var front: Array = car.model.get_meta("wheels")
		(front[0] as Node3D).rotation.y = car.steer
		(front[1] as Node3D).rotation.y = car.steer
	for sl in car.slots:
		if car.hidden or car.model or car.solo:
			(sl[0] as MultiMesh).set_instance_transform(sl[1], Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))
		else:
			(sl[0] as MultiMesh).set_instance_transform(sl[1], xf)

## The rally car, the Ulv R4 (rallycar.gd), parked at (x, z) facing yaw: not one of the street
## cars (no multimesh slot), just its own model.
func make_rally(root: Node3D, x: float, z: float, yaw: float) -> void:
	var car := Vehicle.new()
	car.index = cars.size()
	car.x = x; car.z = z; car.yaw = yaw
	car.y = City.ground_y(x, z)
	car.rally = true
	car.top = 56.0           # about 200 km/h
	car.acc = 13.5
	car.grip_k = 1.12
	car.drag_k = 0.0004
	car.paint = RallyCar.WHITE
	car.model = RallyCar.build()
	root.add_child(car.model)
	cars.append(car)
	col.update_car(car)
	place(car)
	rally_car = car
	print("  rally car at (%.1f, %.1f)" % [x, z])

## Iceland's Super Jeep (superjeep.gd) at (x, z) facing yaw: its own model, not a street car.
func make_jeep(root: Node3D, x: float, z: float, yaw: float, paint: Color) -> Vehicle:
	var car := Vehicle.new()
	car.index = cars.size()
	car.x = x; car.z = z; car.yaw = yaw
	car.y = City.ground_y(x, z)
	car.jeep = true
	car.top = 42.0           # about 150 km/h, and it feels it
	car.acc = 7.5
	car.grip_k = 1.0
	car.drag_k = 0.0009
	car.half_len = 2.5
	car.wheelbase = 2.85
	car.wade = 1.25          # the snorkel's mouth is up by the roof
	car.cab_lift = Vector3(0, 0.55, -0.1)
	car.paint = paint
	car.model = SuperJeep.build(paint)
	root.add_child(car.model)
	cars.append(car)
	col.update_car(car)
	place(car)
	own_models.append(car)
	return car

## Reykjavík's yellow Strætó (city_bus.gd) at (x, z) facing yaw.
func make_bus(root: Node3D, x: float, z: float, yaw: float, route: String, dest: String) -> Vehicle:
	var car := Vehicle.new()
	car.index = cars.size()
	car.x = x; car.z = z; car.yaw = yaw
	car.y = City.ground_y(x, z)
	car.bus = true
	car.top = 24.0           # about 85 km/h
	car.acc = 3.6           # (a low first gear: it climbs Reykjavík's hills, slowly)
	car.grip_k = 0.9
	car.drag_k = 0.0012
	car.half_len = CityBus.HALF_LEN
	car.wheelbase = 6.0
	car.wade = 0.7
	car.cab_lift = Vector3(0.2, 0.55, 4.9)   # the driver's floor, up a step from the low floor of the saloon
	car.paint = CityBus.YELLOW
	car.model = CityBus.build(route, dest)
	root.add_child(car.model)
	cars.append(car)
	col.update_car(car)
	place(car)
	own_models.append(car)
	return car

## A road train: a prime mover and three trailers following on behind (Australia, continent.gd),
## at (x, y, z) facing yaw. Not one of the street cars: its own models, and out round the planet.
func make_truck(root: Node3D, p: Vector3, yaw: float) -> Vehicle:
	var car := Vehicle.new()
	car.index = cars.size()
	car.x = p.x; car.y = p.y; car.z = p.z; car.yaw = yaw
	car.truck = true
	car.top = 29.0           # about 105 km/h
	car.acc = 2.6
	car.grip_k = 0.85
	car.drag_k = 0.0009
	car.half_len = 3.4
	car.wheelbase = 4.6
	car.cab_lift = Vector3(0, 1.25, 1.3)
	car.paint = Color(0.7, 0.12, 0.1)
	var tm := RoadTrain.meshes()
	car.model = Node3D.new()
	root.add_child(car.model)
	var mi := MeshInstance3D.new()
	mi.mesh = tm[0]
	mi.material_override = RoadTrain.material()
	car.model.add_child(mi)
	var wheels := []
	for wz in [2.6, -2.0]:
		for wx in [-1.15, 1.15]:
			var wn := Node3D.new()
			wn.position = Vector3(wx, 0.55, wz)
			var wm := MeshInstance3D.new()
			var cy := CylinderMesh.new()
			cy.top_radius = 0.55; cy.bottom_radius = 0.55; cy.height = 0.35; cy.radial_segments = 14
			wm.mesh = cy
			wm.rotation.z = PI / 2
			wm.material_override = RoadTrain.tyre()
			wn.add_child(wm)
			car.model.add_child(wn)
			wheels.append(wn)
	car.model.set_meta("wheels", wheels)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	for k in 3:
		var tn := MeshInstance3D.new()
		tn.mesh = tm[1]
		tn.material_override = RoadTrain.material()
		root.add_child(tn)
		car.trailers.append(tn)
		car.t_pos.append(p - fwd * (3.0 + 15.5 * (k + 1) - 6.0))
		car.t_yaw.append(yaw)
	cars.append(car)
	place(car)
	return car

## Trailers follow the unit in front: each one's nose is pulled to the hitch behind it.
func _trail(car: Vehicle) -> void:
	var hitch := Vector3(car.x, car.y, car.z) - Vector3(sin(car.yaw), 0, cos(car.yaw)) * 2.6
	for k in car.trailers.size():
		var a: Vector3 = car.t_pos[k]
		var d := Vector3(hitch.x - a.x, 0, hitch.z - a.z)
		if d.length() > 0.01:
			car.t_yaw[k] = atan2(d.x, d.z)
		var f := Vector3(sin(car.t_yaw[k]), 0, cos(car.t_yaw[k]))
		a = hitch - f * 12.0
		a.y = City.ground_y(a.x, a.z)
		car.t_pos[k] = a
		var front_y := City.ground_y(hitch.x, hitch.z)
		var pitch := atan2(front_y - a.y, 12.0)
		(car.trailers[k] as Node3D).global_transform = Transform3D(Basis(Vector3.UP, car.t_yaw[k]) * Basis(Vector3.RIGHT, -pitch), a)
		hitch = a - f * 2.6

## The car whose outline is within reach of the player, closest first.
func nearest(px: float, pz: float, reach := 1.6) -> Vehicle:
	var best: Vehicle = null
	var bd := INF
	for car in col.cars_near(px, pz):
		if not car.contains(px, pz, reach): continue
		var d := Vector2(car.x - px, car.z - pz).length()
		if d < bd:
			bd = d
			best = car
	return best

# ---------- driving ----------
func _blocked(car: Vehicle, nx: float, nz: float, nyaw: float) -> bool:
	var s := sin(nyaw)
	var c := cos(nyaw)
	for f in [-2.2, 0.0, 2.2]:
		for r in [-0.95, 0.95]:
			var px: float = nx + s * f + c * r
			var pz: float = nz + c * f - s * r
			if not City.in_world(px, pz, 0.6): return true
			# round the planet there's no map edge, only the sea: drive to the water's edge, no further
			if Planet.far and City.ground_y(px, pz) < Planet.SEA - 0.4: return true
			if col.hits(px, pz, car.y + 0.3, 0.05, car): return true
	# water too deep to go on into: a bit past where the engine drowns, the car would float off
	if not Planet.far:
		var ws := City.water_surface(nx + s * 2.0, nz + c * 2.0)
		if not is_nan(ws) and ws - City.ground_y(nx + s * 2.0, nz + c * 2.0) > car.wade + 0.45: return true
	return false

## Advance the car one step. accel and brake are pedal positions 0..1; steer_in > 0 turns left.
## gear is "P", "R", "N" or "D"; the engine only drives the wheels when running.
func drive(car: Vehicle, dt: float, accel: float, brake: float, steer_in: float, handbrake: bool, gear: String, running: bool) -> float:
	var av := absf(car.v)
	var sg := signf(car.v)
	var surf := City.grip(car.x, car.z)
	# the rally car's tyres bite into loose ground far better than street tyres (it still slides)
	if car.rally and surf < 0.85: surf = lerpf(surf, 0.85, 0.45)
	# so do the Super Jeep's 38-inch tyres let down soft (and it's heavy: it doesn't slide like one)
	if car.jeep and surf < 0.85: surf = lerpf(surf, 0.85, car.loose_k)
	var G := GRIP * surf * car.grip_k
	var stop_a := av / maxf(dt, 0.001)
	var push := 0.0
	if running and gear == "D":
		push = (22.0 if car.v < -0.3 else car.acc * (1 - car.v / car.top)) * accel
		if not car.electric and brake < 0.05 and car.v < 1.6: push += 1.2   # torque-converter creep
	elif running and gear == "R":
		push = (-ACC * 0.7 * accel if car.v > -9 else 0.0)
		if not car.electric and brake < 0.05 and car.v > -1.2: push -= 1.0
	if car.caravan: push *= 0.68
	var resist := 0.25 + av * 0.012                    # rolling resistance
	if running and gear == "D" and accel < 0.05: resist += (0.9 + av * 0.045 if car.electric else 0.4 + av * 0.03)   # engine braking
	resist += 24.0 * brake
	if gear == "P": resist += 14.0
	if handbrake: resist += G * 0.6
	var a := 0.0
	if av > 0.05:
		# friction opposes motion but never pushes the car backwards on its own
		a = push - sg * resist
		var nv := car.v + a * dt
		if signf(nv) != sg and signf(push) != signf(nv): a = -car.v / maxf(dt, 0.001)
	elif absf(push) > resist:
		a = push - signf(push) * resist
	else:
		a = -car.v / maxf(dt, 0.001)
	var _unused_stop := stop_a
	# tyres can only deliver so much: wheelspin under power, lock-up under braking
	var spin := 0.0
	if a * car.v < 0:
		if absf(a) > G * 1.05: a = signf(a) * G * 1.05
	elif absf(a) > G * 0.9:
		spin = (absf(a) - G * 0.9) / absf(a)
		a = signf(a) * G * 0.9
	a -= car.drag_k * car.v * av
	car.v += a * dt
	# wading: the water holds it back, and over the air intake it drowns the engine
	car.drowned = false
	if not Planet.far:
		# (the depth at the wheels: a ford's road runs along under the water)
		var ws := City.water_surface(car.x, car.z)
		var depth := 0.0 if is_nan(ws) else ws - car.y
		if depth > 0.08:
			car.v *= 1.0 - minf(0.85, depth * (0.5 if car.jeep else 1.1)) * dt
			car.drowned = running and depth > car.wade
	av = absf(car.v)
	# steering: full lock sits just past the grip limit at speed
	var lock := minf(MAX_STEER, atan(car.wheelbase * GRIP * (0.5 + 0.5 * surf) * 1.25 / maxf(av * av, 1)))
	car.steer += (steer_in * lock - car.steer) * minf(1, dt * (7.0 if steer_in == 0 else 5.0))
	var wk := car.v / car.wheelbase * tan(car.steer)
	var need := absf(wk * car.v)
	if handbrake: wk *= 1.3
	elif need > G: wk *= 0.5 + 0.5 * G / need
	# with grip a slide pulls the nose back into line; with the rear locked the tail swings out
	var al := atan2(car.vs, av + 3) * (-1.0 if car.v < 0 else 1.0) * dt * minf(1, av / 4) * 4
	if handbrake:
		var hk := minf(1.2, 2.8 / WHEELBASE) * minf(1, av / 6) * (1.35 if car.rally else 1.0)
		car.w += (wk - car.w) * minf(1, dt * 1.5) + (steer_in * 3.2 * dt - al) * hk
	else:
		car.w += (wk - car.w) * minf(1, dt * 9) + al * 1.2
	car.w = clampf(car.w, -2.4, 2.4)
	var dy := car.w * dt
	var cd := cos(dy)
	var sd := sin(dy)
	var nv := car.v * cd + car.vs * sd
	var ns := car.vs * cd - car.v * sd
	car.v = nv
	car.vs = ns
	var lat_g := G * (0.3 if handbrake else 1.0) * (1 - 0.6 * spin)
	# on gravel it lets the tail hang out under power: a drift you hold with the throttle
	if car.rally and City.grip(car.x, car.z) < 0.85 and accel > 0.5: lat_g *= 0.72
	car.vs -= signf(car.vs) * minf(absf(car.vs), lat_g * dt)
	car.v *= 1 - minf(0.5, absf(car.vs) * 0.03) * dt
	var nyaw := car.yaw + dy
	var sn := sin(nyaw)
	var cs := cos(nyaw)
	var nx := car.x + (sn * car.v + cs * car.vs) * dt
	var nz := car.z + (cs * car.v - sn * car.vs) * dt
	var bumped := 0.0
	var clear := not _blocked(car, nx, nz, nyaw) or _blocked(car, car.x, car.z, car.yaw)
	if clear and car.caravan and (nx!=car.x or nz!=car.z or nyaw!=car.yaw):
		clear = car.caravan.follow(car,nx,nz,nyaw)
	if clear:
		car.x = nx; car.z = nz; car.yaw = nyaw
	else:
		bumped = absf(car.v) + absf(car.vs)
		car.v *= -0.25; car.vs *= -0.25; car.w *= 0.3
	# follow the ground: over curbs, and up and down hills (gravity pulls along the slope)
	var gy := City.ground_y(car.x, car.z)
	var fs := sin(car.yaw)
	var fc := cos(car.yaw)
	var hf := City.ground_y(car.x + fs * 2.0, car.z + fc * 2.0)
	var hr := City.ground_y(car.x - fs * 2.0, car.z - fc * 2.0)
	var hlft := City.ground_y(car.x + fc * 0.9, car.z - fs * 0.9)
	var hrgt := City.ground_y(car.x - fc * 0.9, car.z + fs * 0.9)
	var off_island := Planet.far or car.z < City.ZMIN - 1 or car.x < City.XMIN - 1 or car.x > City.XMAX + 1 or car.z > City.ZMAX + 1
	var sp := -atan2(hf - hr, 4.0) if off_island else 0.0
	var sr := atan2(hlft - hrgt, 1.8) if off_island else 0.0
	if off_island:
		car.v -= 9.8 * (hf - hr) / 4.0 * dt
		gy = maxf(gy, (hf + hr) / 2.0)
	car.slope_p += (sp - car.slope_p) * minf(1, dt * 8)
	car.slope_r += (sr - car.slope_r) * minf(1, dt * 8)
	if car.air or gy < car.y - 0.4:
		car.vy -= 17 * dt
		car.y += car.vy * dt
		car.air = true
		if car.y <= gy:
			car.y = gy; car.air = false; car.vy = 0
	else:
		car.y += (gy - car.y) * minf(1, dt * 14)
	# body movement: roll out of the corner, squat and dive
	var a_lat := clampf(car.v * car.w, -G, G)
	var k := minf(1, dt * 6)
	car.roll += (a_lat * 0.0035 * Vehicle.HEIGHT - car.roll) * k
	car.pit += (clampf(-a * 0.0028, -0.035, 0.035) - car.pit) * k
	if not Planet.far: col.update_car(car)     # (out round the planet, the map's grid isn't where you are)
	place(car)
	return bumped

func set_lights(emis: float) -> void:
	var t := minf(1.0, emis * 1.2)
	head_mat.albedo_color = City.hexc(0x888880).lerp(City.hexc(0xfff3c4), t)
	tail_mat.albedo_color = City.hexc(0x661111).lerp(City.hexc(0xff2a1a), t)
	for m in car_mats: (m as ShaderMaterial).set_shader_parameter("lights", t)
	for mc in [hyper_car, rally_car] + own_models:
		if mc == null: continue
		(mc.model.get_meta("head") as StandardMaterial3D).albedo_color = Color(0.55, 0.55, 0.52).lerp(Color(0.95, 0.97, 1.0), maxf(t, 0.5))
		(mc.model.get_meta("tail") as StandardMaterial3D).albedo_color = Color(0.35, 0.04, 0.03).lerp(Color(1.0, 0.1, 0.05), maxf(t, 0.4))

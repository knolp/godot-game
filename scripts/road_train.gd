class_name RoadTrain
extends RefCounted
## The drivable road train's models: a red prime mover with a roo bar, twin stacks and a sleeper
## cab, and a trailer (three follow it, car_fleet.gd). The prime mover's origin is its middle on
## the ground, a trailer's its rear axles; forward is +Z.

static var _m: Array = []
static var _mat: StandardMaterial3D
static var _tyre: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.55
	return _mat

static func tyre() -> StandardMaterial3D:
	if _tyre == null:
		_tyre = StandardMaterial3D.new()
		_tyre.albedo_color = Color(0.08, 0.08, 0.08)
		_tyre.roughness = 0.9
	return _tyre

static func meshes() -> Array:
	if not _m.is_empty(): return _m
	var red := City.col(0xb3261e)
	var dark := City.col(0x1c1c1e)
	var chrome := City.col(0xc8ccd0)
	var glass := City.col(0x1e2a34)
	var g := GeoBuilder.new()
	g.box(-1.0, 0.7, -3.4, 1.0, 1.1, 3.0, dark)                   # chassis
	g.box(-1.25, 1.1, 1.4, 1.25, 2.2, 3.3, red)                  # bonnet
	g.box(-1.3, 0.55, 3.3, 1.3, 1.6, 3.55, chrome)               # roo bar
	for bx in [-1.1, -0.55, 0.0, 0.55, 1.1]:
		g.box(bx - 0.05, 0.6, 3.5, bx + 0.05, 1.9, 3.6, chrome)
	g.box(-1.25, 1.1, -0.2, 1.25, 3.4, 1.4, red)                 # the cab
	g.box(-1.2, 2.3, 1.38, 1.2, 3.1, 1.42, glass)                # windscreen
	for sx in [-1.0, 1.0]:
		g.box(sx * 1.26 - 0.02, 2.3, 0.1, sx * 1.26 + 0.02, 3.0, 1.2, glass)
		g.box(sx * 1.35, 2.2, 1.0, sx * 1.35 + sx * 0.25, 2.8, 1.1, chrome)     # mirrors
		g.box(sx * 1.05 - 0.12, 2.2, -0.5, sx * 1.05 + 0.12, 4.9, -0.26, chrome)  # stacks
	g.box(-1.25, 1.1, -1.8, 1.25, 3.5, -0.2, red)                # sleeper
	g.box(-1.25, 3.4, -1.0, 1.25, 3.8, 1.2, red.lightened(0.1))  # fairing
	g.box(-1.1, 1.1, -3.3, 1.1, 1.3, -2.0, City.col(0x50555c))   # fifth wheel
	for sx in [-1.0, 1.0]:
		g.box(sx * 1.25 - 0.15, 0.9, -1.6, sx * 1.25 + 0.15, 1.5, -0.4, chrome)  # fuel tanks
	var tr := GeoBuilder.new()
	var box := City.col(0xe6e1d6)
	tr.box(-1.25, 1.3, -2.6, 1.25, 4.1, 11.6, box)
	tr.box(-1.0, 0.9, -2.6, 1.0, 1.3, 11.6, City.col(0x3a3a3a))
	tr.box(-1.26, 1.3, -2.62, 1.26, 1.6, 11.62, City.col(0xb3261e))
	for wz in [-1.3, 0.0, 1.3]:
		for sx in [-1.0, 1.0]:
			tr.box(sx * 1.25 - 0.18, 0.0, wz - 0.52, sx * 1.25 + 0.18, 1.05, wz + 0.52, dark)
	tr.box(-1.2, 0.4, 9.6, -0.9, 1.3, 9.9, City.col(0x8a8a8a))   # landing legs
	tr.box(0.9, 0.4, 9.6, 1.2, 1.3, 9.9, City.col(0x8a8a8a))
	for sx in [-1.0, 1.0]:
		tr.box(sx * 1.0 - 0.12, 0.2, -2.65, sx * 1.0 + 0.12, 0.9, -2.55, dark)   # mud flaps
		tr.box(sx * 1.0 - 0.15, 1.35, -2.66, sx * 1.0 + 0.15, 1.6, -2.62, City.col(0xff2a1a))  # tail lights
	_m = [g.to_mesh(), tr.to_mesh()]
	return _m

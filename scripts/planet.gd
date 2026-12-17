class_name Planet
extends Node3D
## The world is a planet, and you can fly all the way round it.
##
## Its shape: the whole map lies in a flat circle on top (radius D0 round C, at sea level), and
## from that circle's edge the surface curves away with radius R, round and under, to a flat
## circle the same size on the far side: a sphere with a disc let into it, about 395 km round.
## Everything outside the map is ocean, with a few islands (islands.gd).
##
## The map stays flat and is never touched. What changes while you're out at sea is the frame
## things are drawn and simulated in (the "chart"):
##  - At home (over the map) the chart is the map's own coordinates. Nothing is different.
##  - Past the map's edge, the chart is a flat frame tangent to the planet under the camera,
##    with the sea at the usual WATER_Y and "up" straight up, so the vehicles' flight models run
##    exactly as they do at home. Every 200 m the chart is moved on to where you are now, and
##    everything is carried across: you (and your vehicle) by the change of frame, the map as a
##    whole (each of its top-level nodes moved as one rigid piece: it really is flat), the
##    islands, the ocean. Coordinates near the camera therefore stay small, and nothing jitters
##    however far round the world you go.
##  - The ocean is drawn twice: a coarse mesh of the whole planet, and a fine disc round the
##    camera whose vertices the shader lays onto the true curved surface; they curve away below
##    you into a real horizon.
##  - The sun is fixed to the planet, so fly far enough and it sets.
## The map's own systems (traffic, people, trains, animals, grass) sleep while you're away.

signal recentered(D: Transform3D)      # old chart -> new chart; main carries its local things with it
signal toast(text: String)

const C := Vector2(-2430.0, 1780.0)     # the middle of the map (Denmark and Iceland made it bigger)
const D0 := 12000.0                       # the flat circle the map lies in
const R := 60000.0                       # the planet's curvature beyond it
const SEA := -1.6                        # sea level (City.WATER_Y)
const RECENTER := 100.0
const FAR_IN := D0 + 60.0
const FAR_OUT := D0 - 250.0

static var far := false
static var X := Transform3D.IDENTITY     # true (the map's frame, extended round the planet) -> chart
static var Xi := Transform3D.IDENTITY    # chart -> true
static var me: Planet

var islands: Islands
var shipping: Shipping
var airliners: Airliners
var focus_true := Vector3.ZERO       # where the player (or the free camera) is, in true coordinates
var ocean_mat: ShaderMaterial
var coarse: MeshInstance3D
var patch: MeshInstance3D
var atmo: MeshInstance3D
var atmo_mat: ShaderMaterial
var map_nodes: Array = []                # the map's top-level nodes: [node, original transform or null]
var keep_fn: Callable                    # () -> the nodes that aren't the map (main's)
var water_mat: ShaderMaterial            # the map's own water (stops at the edge of the circle)
var sky_mat: ShaderMaterial
var env: Environment
var tod: TimeOfDay
var base_far := 3800.0
var wave_off := Vector2.ZERO
var alt := 0.0
var _cum := 0.35
var _cir := 0.6
var _was_far := false
var _cost := 0.0
var _seen := {}                         # how long the last move of the chart took (ms)

# ---------- the shape ----------
## The surface point nearest to p (true coordinates): [point, normal, rho (distance over the
## surface from C), phi (the bearing from C, radians from +x towards +z)].
static func surface(p: Vector3) -> Array:
	var h := Vector2(p.x - C.x, p.z - C.y)
	var r := h.length()
	var dir := h / r if r > 0.001 else Vector2(1, 0)
	var phi := atan2(dir.y, dir.x)
	if r <= D0:
		if p.y > SEA - R:
			return [Vector3(p.x, SEA, p.z), Vector3.UP, r, phi]
		return [Vector3(p.x, SEA - 2.0 * R, p.z), Vector3.DOWN, D0 + PI * R + (D0 - r), phi]
	var th := clampf(atan2(r - D0, p.y - (SEA - R)), 0.0, PI)
	var rr := D0 + R * sin(th)
	return [Vector3(C.x + dir.x * rr, SEA - R + R * cos(th), C.y + dir.y * rr), Vector3(dir.x * sin(th), cos(th), dir.y * sin(th)), D0 + R * th, phi]

## The surface point and its normal at distance rho from C over the surface, bearing phi.
static func at(rho: float, phi: float) -> Array:
	var dir := Vector2(cos(phi), sin(phi))
	if rho <= D0:
		return [Vector3(C.x + dir.x * rho, SEA, C.y + dir.y * rho), Vector3.UP]
	var th := (rho - D0) / R
	if th >= PI:
		var r := maxf(0.0, D0 - (rho - D0 - PI * R))
		return [Vector3(C.x + dir.x * r, SEA - 2.0 * R, C.y + dir.y * r), Vector3.DOWN]
	var rr := D0 + R * sin(th)
	return [Vector3(C.x + dir.x * rr, SEA - R + R * cos(th), C.y + dir.y * rr), Vector3(dir.x * sin(th), cos(th), dir.y * sin(th))]

## A frame standing on the surface at rho, phi: x along the circle of latitude, y up, z down the
## meridian away from home. (As a Transform3D from that local frame to true coordinates.)
static func pose(rho: float, phi: float) -> Transform3D:
	var a := at(rho, phi)
	var n: Vector3 = a[1]
	var e := Vector3(-sin(phi), 0.0, cos(phi))
	e = (e - n * e.dot(n)).normalized()
	return Transform3D(Basis(e, n, e.cross(n)).orthonormalized(), a[0])

static func to_chart(t: Transform3D) -> Transform3D: return X * t
static func to_true(p: Vector3) -> Vector3: return Xi * p

## Over the surface from C to p (true coordinates).
static func rho_of(p: Vector3) -> float: return surface(p)[2]

## The ground under (x, z) in the chart, out at sea: an island's land, or the sea floor.
static func ground(x: float, z: float) -> float:
	var g := SEA - 40.0
	if me and me.islands:
		var t := Xi * Vector3(x, SEA, z)
		for isl in me.islands.list:
			var P: Transform3D = isl.pose
			if (P.origin as Vector3).distance_to(t) > isl.size + 50.0: continue
			var s := surface(t)
			var h := 0.0
			if isl.has("local"):
				var q: Vector2 = (isl.local as Callable).call(t)
				h = (isl.height as Callable).call(q.x, q.y)
			else:
				var l := P.affine_inverse() * (s[0] as Vector3)
				h = (isl.height as Callable).call(l.x, l.z)
			g = maxf(g, (X * ((s[0] as Vector3) + (s[1] as Vector3) * h)).y)
	return g

## Is (x, y, z) of the chart inside a building out round the planet (a continent's)? rad: how fat.
static func solid(x: float, z: float, y: float, rad: float) -> bool:
	if me and me.islands:
		var t := Xi * Vector3(x, SEA, z)
		for isl in me.islands.list:
			if not isl.has("solid"): continue
			if ((isl.pose as Transform3D).origin as Vector3).distance_to(t) > isl.size + 50.0: continue
			return (isl.solid as Callable).call(Xi * Vector3(x, y, z), y - ground(x, z), rad)
	return false

## How well tyres grip at (x, z) in the chart: whatever the land there says, else firm.
static func grip(x: float, z: float) -> float:
	if me and me.islands:
		var t := Xi * Vector3(x, SEA, z)
		for isl in me.islands.list:
			if not isl.has("grip"): continue
			if ((isl.pose as Transform3D).origin as Vector3).distance_to(t) > isl.size + 50.0: continue
			return (isl.grip as Callable).call(t)
	return 1.0

## Dry land under (x, z) in the chart (for things that ask about the land, not the sea floor).
static func land(x: float, z: float) -> float:
	var g := ground(x, z)
	return g if g > SEA - 0.5 else -8.0

# ---------- building ----------
func setup(e: Environment, sky: ShaderMaterial, t: TimeOfDay, map_water: ShaderMaterial) -> void:
	me = self
	env = e
	sky_mat = sky
	tod = t
	water_mat = map_water
	var cu = sky_mat.get_shader_parameter("cumulus")
	var ci = sky_mat.get_shader_parameter("cirrus")
	_cum = cu if cu != null else 0.35
	_cir = ci if ci != null else 0.6
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = preload("res://shaders/ocean.gdshader")
	ocean_mat.set_shader_parameter("cap", Vector4(C.x, C.y, D0, R))
	_build_coarse()
	_build_patch()
	islands = Islands.new()
	add_child(islands)
	islands.build()
	shipping = Shipping.new()
	add_child(shipping)
	var t0 := Time.get_ticks_msec()
	shipping.setup(islands.continent)
	print("  shipping: %d ships, %d ms" % [shipping.ships.size(), Time.get_ticks_msec() - t0])
	t0 = Time.get_ticks_msec()
	airliners = Airliners.new()
	add_child(airliners)
	airliners.setup(islands.continent)
	print("  airliners: %d jumbos, %d ms" % [airliners.planes.size(), Time.get_ticks_msec() - t0])
	_shallows()
	_atmosphere()
	_apply_chart()

## The whole planet, coarse: rings out from the circle's edge to the far side, a little below
## the true surface so the fine disc always covers it close to.
func _build_coarse() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var NR := 200
	var NP := 256
	var total := 2.0 * D0 + PI * R
	var rows: Array = []
	for i in NR + 1:
		var rho := lerpf(D0 - 10.0, total, float(i) / NR)
		var row: Array = []
		for j in NP:
			var a := at(rho, TAU * j / NP)
			var n: Vector3 = a[1]
			row.append([a[0] - n * 9.0, n])
		rows.append(row)
	for i in NR:
		for j in NP:
			var j1 := (j + 1) % NP
			var q := [rows[i][j], rows[i][j1], rows[i + 1][j1], rows[i + 1][j]]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_normal(q[k][1])
				st.add_vertex(q[k][0])
	coarse = MeshInstance3D.new()
	coarse.mesh = st.commit()
	coarse.material_override = ocean_mat
	coarse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coarse.extra_cull_margin = 16384.0
	coarse.visible = false        # (the fine disc reaches past the horizon from any height you can fly to)
	add_child(coarse)

## The fine disc round the camera: rings at geometric spacing out to a long way, laid onto the
## surface in the shader. Its vertices hold (distance over the surface, 0, bearing) as x/z of a
## flat disc.
func _build_patch() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radii: Array = [0.0]
	var r := 6.0
	while r < 160000.0:
		radii.append(r)
		r *= 1.085
	radii.append(160000.0)
	var NP := 160
	for i in radii.size() - 1:
		for j in NP:
			var a0 := TAU * j / NP
			var a1 := TAU * (j + 1) / NP
			var r0: float = radii[i]
			var r1: float = radii[i + 1]
			var v := [Vector3(cos(a0) * r0, 0, sin(a0) * r0), Vector3(cos(a1) * r0, 0, sin(a1) * r0), Vector3(cos(a1) * r1, 0, sin(a1) * r1), Vector3(cos(a0) * r1, 0, sin(a0) * r1)]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v[k])
	patch = MeshInstance3D.new()
	patch.mesh = st.commit()
	patch.material_override = ocean_mat.duplicate()
	(patch.material_override as ShaderMaterial).set_shader_parameter("lay", true)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.extra_cull_margin = 16384.0
	patch.custom_aabb = AABB(Vector3(-300000, -300000, -300000), Vector3(600000, 600000, 600000))
	add_child(patch)

## The islands' shallows, turquoise over the sand, for the ocean shader.
func _shallows() -> void:
	var arr := PackedVector4Array()
	for isl in islands.list:
		if isl.shallow <= 0.0: continue
		var o: Vector3 = (isl.pose as Transform3D).origin
		arr.append(Vector4(o.x, o.y, o.z, isl.shallow))
	if islands.continent:
		for r in islands.continent.reefs:
			arr.append(Vector4(r[0].x, r[0].y, r[0].z, r[1]))
	while arr.size() < 12: arr.append(Vector4(0, 0, 0, 0))
	for m in [ocean_mat, patch.material_override]:
		(m as ShaderMaterial).set_shader_parameter("shallow", arr)

## A thin glowing shell, seen from high up.
func _atmosphere() -> void:
	atmo_mat = ShaderMaterial.new()
	atmo_mat.shader = preload("res://shaders/atmosphere.gdshader")
	var am := SphereMesh.new()
	am.radius = 1.0; am.height = 2.0; am.radial_segments = 96; am.rings = 48
	atmo = MeshInstance3D.new()
	atmo.mesh = am
	atmo.material_override = atmo_mat
	atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	atmo.extra_cull_margin = 16384.0
	add_child(atmo)

## The map's own top-level nodes, which move as one piece while you're away. `keep` are the
## things that aren't the map (the camera, the sun, the UI, the planet itself, your vehicles).
func collect_map(root: Node, keep: Array) -> void:
	map_nodes.clear()
	for c in root.get_children():
		if c in keep or c == self: continue
		if c is CanvasLayer or c is WorldEnvironment or c is Camera3D or c is DirectionalLight3D: continue
		map_nodes.append([c, (c as Node3D).transform if c is Node3D else null])

# ---------- the chart ----------
## The chart standing on the surface under true point p, with east carried over from `east`.
static func _chart_at(p: Vector3, east: Vector3) -> Transform3D:
	var s := surface(p)
	var n: Vector3 = s[1]
	var e := (east - n * east.dot(n))
	if e.length() < 0.1: e = Vector3(1, 0, 0) - n * n.x
	e = e.normalized()
	var B := Basis(e, n, e.cross(n)).orthonormalized()
	# chart -> true: up the chart's y from SEA, then into the frame on the surface
	return Transform3D(B, s[0]) * Transform3D(Basis.IDENTITY, Vector3(0, -SEA, 0))

## Called each frame with the place that matters (you, or your vehicle) in chart coordinates.
var view_cam: Camera3D                  # the camera the world is seen through (the airliners need it)

func update(dt: float, focus: Vector3, cam: Camera3D) -> void:
	view_cam = cam
	focus_true = Xi * focus
	var t := Xi * focus
	var rho: float = surface(t)[2]
	if not far and rho > FAR_IN:
		_set_chart(_chart_at(t, Xi.basis.x), true)
	elif far and rho < FAR_OUT:
		_set_chart(Transform3D.IDENTITY, false)
	elif far and Vector2(focus.x, focus.z).length() > RECENTER:
		_set_chart(_chart_at(t, Xi.basis.x), true)
	# the first sight of each island
	if far and Engine.get_process_frames() % 20 == 0:
		var ft := Xi * focus
		for isl in islands.list:
			if not _seen.has(isl.name) and ((isl.pose as Transform3D).origin as Vector3).distance_to(ft) < isl.size + 1600.0:
				_seen[isl.name] = true
				toast.emit(isl.hello)
	_sky(dt, cam, focus)

## Leave the open sea for home (before a teleport, a fast travel, a respawn).
func go_home() -> void:
	if far: _set_chart(Transform3D.IDENTITY, false)

func _set_chart(new_xi: Transform3D, now_far: bool) -> void:
	if now_far and not far and keep_fn.is_valid():
		collect_map(get_parent(), keep_fn.call())
	var D := new_xi.affine_inverse() * Xi          # old chart -> new chart
	Xi = new_xi
	X = new_xi.affine_inverse()
	far = now_far
	# the waves stay put on the water
	var dt := D * Vector3.ZERO
	wave_off = Vector2(fposmod(wave_off.x - dt.x, 10000.0), fposmod(wave_off.y - dt.z, 10000.0))
	if not far: wave_off = Vector2.ZERO
	var t0 := Time.get_ticks_usec()
	_apply_chart()
	recentered.emit(D)
	_cost = (Time.get_ticks_usec() - t0) * 0.001
	if far != _was_far:
		_was_far = far
		toast.emit("Out past the edge of the map: open ocean, all the way round the world. Tab shows the planet." if far else "Home waters.")

func _apply_chart() -> void:
	coarse.transform = X
	for m in map_nodes:
		var n: Node = m[0]
		if not is_instance_valid(n): continue
		n.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
		if m[1] != null:
			(n as Node3D).transform = X * (m[1] as Transform3D)
	if islands: islands.place(X)
	for m in [ocean_mat, patch.material_override]:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("chart_x", X)
		sm.set_shader_parameter("chart_xi", Xi)
		sm.set_shader_parameter("wave_off", wave_off)
	if water_mat:
		water_mat.set_shader_parameter("chart_xi", Xi)
		water_mat.set_shader_parameter("wave_off", wave_off)
	if tod: tod.frame_basis = X.basis

# ---------- the sky for how high you are ----------
func _sky(_dt: float, cam: Camera3D, focus: Vector3) -> void:
	var t := Xi * focus
	var s := surface(t)
	alt = (t - (s[0] as Vector3)).dot(s[1])
	# where the fine disc is laid from: the surface under the camera, in the chart
	var pm := patch.material_override as ShaderMaterial
	if water_mat: pm.set_shader_parameter("albedo", water_mat.get_shader_parameter("albedo"))
	pm.set_shader_parameter("cam_ground", X * (s[0] as Vector3))
	pm.set_shader_parameter("cam_up", X.basis * (s[1] as Vector3))
	var e := X.basis * Vector3(1, 0, 0)
	pm.set_shader_parameter("cam_east", e)
	# the atmosphere's shell: round the planet's middle, a little bigger than it
	var mid := Vector3(C.x, SEA - R, C.y)
	atmo.transform = X * Transform3D(Basis.from_scale(Vector3(D0 + R * 1.035, R * 1.035, D0 + R * 1.035)), mid)
	atmo_mat.set_shader_parameter("sun_dir", tod.sun.global_basis.z if tod and tod.sun else Vector3.UP)
	atmo.visible = alt > 6000.0
	# the sky goes black and starry, the haze and clouds thin out, the view opens up
	var k := smoothstep(2500.0, 26000.0, alt)
	if k > 0.0:
		sky_mat.set_shader_parameter("top_color", (sky_mat.get_shader_parameter("top_color") as Color).lerp(Color.BLACK, k))
		sky_mat.set_shader_parameter("hor_color", (sky_mat.get_shader_parameter("hor_color") as Color).lerp(Color(0.01, 0.01, 0.02), k))
		var st = sky_mat.get_shader_parameter("star")
		sky_mat.set_shader_parameter("star", maxf(st if st != null else 0.15, k))
		env.ambient_light_energy *= lerpf(1.0, 0.4, k)
	env.fog_density *= 1.0 - smoothstep(600.0, 9000.0, alt)
	sky_mat.set_shader_parameter("cumulus", _cum * (1.0 - smoothstep(1500.0, 5000.0, alt)))
	sky_mat.set_shader_parameter("cirrus", _cir * (1.0 - smoothstep(4000.0, 12000.0, alt)))
	var horizon := sqrt(maxf(0.0, 2.0 * R * maxf(alt, 0.0) + alt * alt))
	cam.far = clampf(maxf(base_far, horizon * 1.25 + (16000.0 if far else 0.0)), base_far, 420000.0)

## Where you are on the planet, for the map: [rho, phi] of the focus.
static func where(focus: Vector3) -> Vector2:
	var s := surface(Xi * focus)
	return Vector2(s[2], s[3])

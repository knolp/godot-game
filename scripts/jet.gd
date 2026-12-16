class_name Jet
extends Node3D
## The VX-1 "Glada", a single-seat VTOL strike fighter of my own design: a swept wing, twin canted
## fins, side intakes, a lift fan behind the canopy and a rear nozzle that swivels down for hover.
## Same vehicle interface as the Cessna and the helicopter.
##
## Two ways to fly, and you slide between them with the nozzle (N):
##  - Hover (nozzle down): the flight computer holds the attitude for you. W/S tilt forward/back,
##    A/D tilt sideways, Q/E turn; Space/Shift climb and sink, let go and it holds its height.
##  - Wingborne (nozzle aft): a fighter. W/S pitch, A/D roll, Q/E rudder, Space/Shift throttle;
##    full throttle lights the afterburner. Gear up (G) once you're flying.
## Body space: +Z forward, +Y up, +X left.

signal toast(text: String)
signal exit_requested
## A crash at speed: main sets off the explosion here (pos, how big, the paint).
signal exploded(pos: Vector3, size: float, tint: Color)

const MASS := 14000.0
const G := 9.8
const T_MAX := 196000.0
const WING_S := 42.0
const RHO := 1.225

var col: CityCollision
var synth: CarSynth
var cockpit: JetCockpit
var spawn: Transform3D
var vel := Vector3.ZERO
var _wreck_t := 0.0
var canopy_mi: MeshInstance3D       # the canopy glass (it goes first when you eject)
var ejected := false                 # burning: back (reset) when it runs out
var omega := Vector3.ZERO       # body rates: x pitch (negative = nose up), y yaw (positive = left), z roll (positive = right)
var throttle := 0.0
var thrust := 0.0
var spool := 0.0                 # engine 0..1
var engine := false
var nozzle := 0.0                # 0 aft .. 1 straight down
var nozzle_target := 1.0
var gear := true
var gear_pos := 1.0
var brakes := false
var on_ground := true
var occupied := false
var lights := true
var burner := false
var ab_k := 0.0                  # how far the afterburner's push has come in, 0..1
var vapor: MeshInstance3D        # the cone of vapour round it at the speed of sound
var _boom := false
var _crash_t := 0.0
var _warn_t := 0.0
var _exit := Vector3.ZERO
var nm := "VX-1"                 # what it's called in the messages
var thrust_k := 1.0              # the Gripen's engine is no hover-jet's
var rotates := false             # conventional: pull back on the take-off run to lift the nose
var bot := {}                    # tests: {"ein", "ain", "rin", "up", "dn"} instead of the keyboard
var rate_k := Vector3.ONE        # (the XF-41: how hard the stick turns it, pitch / yaw / roll)
var vmax_k := 1.0                # (and how far out the wall of drag sits)
var ab_mult := 2.5               # the afterburner's push over the dry thrust
var rot_v := 52.0                # rotation speed, m/s
var land_vy := 7.5               # the hardest landing the gear takes, m/s down
var cd0_k := 1.0                 # the clean airframe's drag (the XF-41's is slipperier)

var model: Node3D
var nozzle_n: Node3D
var fan_doors: Node3D
var gear_nodes: Array = []
var flame: MeshInstance3D
var flame_mat: StandardMaterial3D
var nav: Array = []
var hide_inside: Array = []
var landing: SpotLight3D

func _mat(hex: int, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r0; c.bottom_radius = r1; c.height = h; c.radial_segments = 14; c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## A flat surface (wing, tailplane, fin) from a planform polygon in its own plane, given thickness.
func _plate(parent: Node3D, poly: Array, t: float, m: Material, xf := Transform3D.IDENTITY) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [1.0, -1.0]:
		st.set_normal(Vector3(0, side, 0))
		for k in range(1, poly.size() - 1):
			var a: Vector2 = poly[0]
			var b: Vector2 = poly[k]
			var c: Vector2 = poly[k + 1]
			st.add_vertex(Vector3(a.x, side * t / 2, a.y)); st.add_vertex(Vector3(b.x, side * t / 2, b.y)); st.add_vertex(Vector3(c.x, side * t / 2, c.y))
	for k in poly.size():
		var a: Vector2 = poly[k]
		var b: Vector2 = poly[(k + 1) % poly.size()]
		var n := Vector3(b.y - a.y, 0, -(b.x - a.x)).normalized()
		st.set_normal(n)
		st.add_vertex(Vector3(a.x, t / 2, a.y)); st.add_vertex(Vector3(b.x, t / 2, b.y)); st.add_vertex(Vector3(b.x, -t / 2, b.y))
		st.add_vertex(Vector3(a.x, t / 2, a.y)); st.add_vertex(Vector3(b.x, -t / 2, b.y)); st.add_vertex(Vector3(a.x, -t / 2, a.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mm: StandardMaterial3D = m.duplicate()
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mm
	mi.transform = xf
	parent.add_child(mi)
	return mi

func _hull(parent: Node3D, stations: Array, m: Material) -> MeshInstance3D:
	var rings := []
	for s in stations:
		var r := []
		for k in 10:
			var a := TAU * k / 10.0
			r.append(Vector3(-s[2] * sin(a), s[1] - s[3] * cos(a), s[0]))
		rings.append(r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Supercar._loft(st, rings, Color.WHITE)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	parent.add_child(mi)
	return mi

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	spawn = at
	synth = CarSynth.new()
	add_child(synth)
	_build()
	cockpit = JetCockpit.new()
	cockpit.position = Vector3(0, 0, 3.75)
	cockpit.rotation.y = PI
	model.add_child(cockpit)
	cockpit.setup(self)
	cockpit.visible = false
	reset()

func reset() -> void:
	if canopy_mi: canopy_mi.visible = true
	ejected = false
	global_transform = Planet.to_chart(spawn)
	vel = Vector3.ZERO
	omega = Vector3.ZERO
	throttle = 0.0
	nozzle = 1.0
	nozzle_target = 1.0
	gear = true
	gear_pos = 1.0
	on_ground = true
	var p := global_position
	p.y = City.ground_y(p.x, p.z)
	global_position = p

const VxMesh = preload("res://scripts/vx_mesh.gd")
var vx_input := Vector2.ZERO

func _foil(mesh: VxMesh, side: float, stations: Array, paint: int) -> void:
	var rings := []
	for st in stations:
		var front := Vector3(side*st[0],2.08,st[1])
		var rear := Vector3(front.x,2.08,st[2])
		var rise := Vector3.UP*float(st[3])
		rings.append([front,front.lerp(rear,0.27)+rise,front.lerp(rear,0.82)+rise*0.42,
			rear,front.lerp(rear,0.36)-rise*0.62])
	mesh.loft(rings,paint,[0xb7c9d0,paint,0x354858,0x445563,0x536b7d])

func _build() -> void:
	model = Node3D.new()
	add_child(model)
	# Glada: a broad graphite spine, ice-grey shoulders and orange identification bands.
	var shell := VxMesh.new()
	var y0 := 2.0
	var black := _mat(0x151b26)
	var steel := _mat(0x8597a1,0.38,0.55)
	var trim := [0x344452,0x8297a4,0xb4c6cf,0x526576,0x374957,0x273342,0x374957,0x526576,0xb4c6cf,0x8297a4]
	shell.body([[Vector3(0,1.94,8.6),0.018,0.02],[Vector3(0,2.01,7.15),0.47,0.39]],0x303e4d)
	shell.body([[Vector3(0,2.01,7.15),0.47,0.39],[Vector3(0,2.04,5.5),0.78,0.61],
		[Vector3(0,2.03,3.55),1.06,0.79],[Vector3(0,2,1.25),1.72,0.98],
		[Vector3(0,2,-1.3),1.93,0.98],[Vector3(0,2.04,-4.2),1.64,0.88],
		[Vector3(0,2.1,-6.8),0.93,0.69],[Vector3(0,2.1,-7.7),0.68,0.61]],0x647988,trim)
	hide_inside.append(shell.finish(model))
	var glass := _mat(0x204354,0.18,0.38)
	canopy_mi = _hull(model,[[5.62,2.58,0.08,0.1],[4.72,2.77,0.52,0.49],
		[3.57,2.87,0.68,0.68],[2.5,2.9,0.64,0.59],[1.32,2.89,0.42,0.24],
		[1.1,2.86,0.22,0.07]],glass)
	hide_inside.append(canopy_mi)
	var air := VxMesh.new()
	for side in [-1,1]:
		var s := float(side)
		# Swept, tapered sections with a separate dark trailing bevel.
		_foil(air,s,[[0.86,3.82,-4.55,0.34],[2.22,0.95,-4.26,0.22],
			[4.95,-1.93,-3.77,0.09]],0x879daa)
		_foil(air,s,[[4.95,-1.93,-3.77,0.09],[5.19,-2.16,-3.72,0.08]],0xff702b)
		_foil(air,s,[[5.19,-2.16,-3.72,0.08],[5.62,-2.49,-3.61,0.055]],0x243546)
		_foil(air,s,[[0.6,-4.94,-7.72,0.14],[3.22,-6.98,-7.51,0.042]],0x627a8a)
		# Paired outward-canted fins grow from the engine shoulders.
		for section in [[0,1.66,0x263a4a],[1.66,1.84,0xff702b],[1.84,2.07,0xa9bbc0]]:
			var rings := []
			for h in [section[0],section[1]]:
				var p := Vector3(s*(1.02+0.46*h),2.27+h,-4.04-1.24*h)
				var end := Vector3(p.x,p.y,-7.29-0.09*h)
				var dx := Vector3(s*(0.12-0.042*h),0,0)
				rings.append([p,p.lerp(end,0.31)+dx,end+dx*0.24,end-dx*0.24,p.lerp(end,0.31)-dx])
			air.loft(rings,section[2])
		var lip := Vector3(s*1.29,1.98,3.13)
		air.body([[lip,0.42,0.5],[Vector3(s*1.48,2.04,1.8),0.54,0.59],
			[Vector3(s*1.59,2,-1.0),0.49,0.52],[Vector3(s*1.22,2.1,-5.7),0.36,0.28],
			[Vector3(s*1.07,2.16,-7.22),0.13,0.13]],0x5d7486,trim)
		air.body([[lip+Vector3.BACK*0.015,0.34,0.405],[lip,0.35,0.41]],0x0b1621)
		air.rail(lip+Vector3(-0.26,0.42,0.02),lip+Vector3(0.26,0.42,0.02),0.03,0.046,0xff7229)
		var nl := _box(model,Vector3(0.12,0.08,0.2),Vector3(s*5.6,2.1,-3.0),_mat(0xff2020 if s>0 else 0x20ff40))
		(nl.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		nav.append(nl)
	# Recessed lift fan and contrasting turbine vanes.
	for k in 12:
		var d := Vector3(cos(k*TAU/12),0,sin(k*TAU/12))
		air.rail(d*0.12+Vector3.UP*3.012,d.rotated(Vector3.UP,0.32)*0.63+Vector3.UP*3.012,0.086,0.012,0x688394)
	air.finish(model)
	_cyl(model,0.68,0.68,0.02,Vector3(0,2.995,0),black)
	_cyl(model,0.14,0.17,0.04,Vector3(0,3.026,0),steel)
	fan_doors = Node3D.new()
	fan_doors.position = Vector3(0,3.09,-0.84)
	model.add_child(fan_doors)
	var hatch := VxMesh.new()
	hatch.body([[Vector3(0,0,0),0.6,0.03],[Vector3(0,0,-0.27),0.78,0.035],
		[Vector3(0,0,-1.43),0.78,0.035],[Vector3(0,0,-1.68),0.56,0.03]],0x617888)
	hatch.rail(Vector3(0,0.037,-0.16),Vector3(0,0.037,-1.53),0.13,0.006,0xff762c)
	hatch.finish(fan_doors).rotation.y = PI
	# the swivelling rear nozzle, with an afterburner flame inside it
	nozzle_n = Node3D.new()
	nozzle_n.position = Vector3(0, y0 + 0.1, -7.7)
	model.add_child(nozzle_n)
	_cyl(nozzle_n, 0.62, 0.52, 1.2, Vector3(0, 0, -0.6), steel, Vector3(PI / 2, 0, 0))
	_cyl(nozzle_n, 0.5, 0.5, 0.02, Vector3(0, 0, -1.2), black, Vector3(PI / 2, 0, 0))
	var petals := VxMesh.new()
	for i in 16:
		var d := Vector3(cos(i*TAU/16),sin(i*TAU/16),0)
		var t := Vector3(-d.y,d.x,0)
		var rings := []
		for p in [[-0.12,0.63,0.116],[-0.74,0.62,0.111],[-1.28,0.54,0.095]]:
			var mid := d*float(p[1])+Vector3.BACK*float(p[0])
			var w := t*float(p[2])
			rings.append([mid-w,mid+w,mid+w-d*0.045,mid-w-d*0.045])
		petals.loft(rings,0x475161 if i%2 else 0x647180)
	petals.finish(nozzle_n)
	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.albedo_color = Color(1.0, 0.55, 0.2, 0.7)
	flame = _cyl(nozzle_n, 0.42, 0.05, 4.0, Vector3(0, 0, -3.2), flame_mat, Vector3(-PI / 2, 0, 0))
	flame.visible = false
	# the vapour cone: a pale shroud from the cockpit back, seen only right at the speed of sound
	var vm := StandardMaterial3D.new()
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.cull_mode = BaseMaterial3D.CULL_DISABLED
	vm.albedo_color = Color(1, 1, 1, 0.0)
	vapor = _cyl(model, 0.3, 3.4, 7.0, Vector3(0, y0 + 0.3, -0.8), vm, Vector3(-PI / 2, 0, 0))
	vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# landing gear: nose leg and two mains, wheels touching the ground at y = 0
	for spec in [[Vector3(0, 0, 5.2), 0.32], [Vector3(1.35, 0, -1.2), 0.42], [Vector3(-1.35, 0, -1.2), 0.42]]:
		var gn := Node3D.new()
		gn.position = spec[0]
		model.add_child(gn)
		gear_nodes.append(gn)
		var r: float = spec[1]
		_box(gn, Vector3(0.14, y0 - 0.6, 0.14), Vector3(0, r + (y0 - 0.6) / 2, 0), steel)
		_cyl(gn, r, r, 0.3, Vector3(0, r, 0), black, Vector3(0, 0, PI / 2))
	landing = SpotLight3D.new()
	landing.position = Vector3(0, y0 - 0.6, 5.0)
	landing.rotation = Vector3(-0.2, PI, 0)
	landing.spot_range = 160.0
	landing.spot_angle = 22.0
	landing.light_energy = 4.0
	landing.visible = false
	model.add_child(landing)

# ---------- shared vehicle interface ----------
func heading_yaw() -> float:
	var f := global_basis.z
	return atan2(f.x, f.z)

func speed_kmh() -> float: return vel.length() * 3.6

func near(p: Vector3, r := 6.0) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < r and absf(p.y - global_position.y) < 4.0

func enter() -> void:
	occupied = true
	synth.active = true
	if not engine: toast.emit("%s: press I to start the engine" % nm)

func leave() -> bool:
	if not on_ground or vel.length() > 1.0:
		toast.emit("Land and stop first")
		return false
	occupied = false
	synth.active = false
	_exit = global_transform * Vector3(-3.2, 0, 3.0)
	_exit.y = City.ground_y(_exit.x, _exit.z)
	return true

func exit_point() -> Vector3: return _exit

## Where the pilot's eye is, in the cockpit's space (the ejection seat goes from below it).
func eye_local() -> Vector3: return JetCockpit.EYE

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	for e in hide_inside: e.visible = not on and not (ejected and e == canopy_mi)
	cockpit.visible = on
	cockpit.active_view = on
	if cam: cockpit.cam = cam

func start_stop() -> void:
	engine = not engine
	toast.emit("Engine spooling up…" if engine else "Engine off")
	synth.play("click")

func toggle_nozzle() -> void:
	nozzle_target = 0.0 if nozzle_target > 0.5 else 1.0
	toast.emit("Nozzle down: hover" if nozzle_target > 0.5 else "Nozzle aft: wingborne flight")

func toggle_gear() -> void:
	if on_ground and gear:
		toast.emit("Not on the ground!")
		return
	gear = not gear
	toast.emit("Gear down" if gear else "Gear up")
	synth.play("thunk")

func key(code: int, pressed: bool) -> bool:
	if not pressed: return code in [KEY_Q, KEY_E, KEY_B]
	match code:
		KEY_I:
			cockpit.press("START", 1)
			return true
		KEY_N:
			cockpit.press("NOZZLE", 1)
			return true
		KEY_G:
			cockpit.press("GEAR", 1)
			return true
		KEY_L:
			cockpit.press("LIGHTS", 1)
			return true
		KEY_Q, KEY_E, KEY_B:
			return true
	return false

## The vertical part of what the wings lift right now (to let the computer hand over to them).
func _wing_lift() -> float:
	var v := vel.length()
	if v < 1.0: return 0.0
	var b := global_basis
	var vf := vel.dot(b.z)
	var alpha := atan2(-vel.dot(b.y), maxf(absf(vf), 0.1))
	var cl := clampf(0.12 + 3.6 * alpha, -1.3, 1.3)
	return maxf(0.0, 0.5 * RHO * v * v * WING_S * cl * b.y.y)

func _bank() -> float: return asin(clampf(global_basis.x.y, -1.0, 1.0))
func _nose() -> float: return asin(clampf(global_basis.z.y, -1.0, 1.0))
func altitude() -> float: return global_position.y - maxf(City.land_y(global_position.x, global_position.z), City.WATER_Y)

# ---------- flight ----------
func fly(dt: float) -> void:
	if _wreck_t > 0.0:
		_wreck_t -= dt
		if _wreck_t <= 0.0:
			visible = true
			reset()
		return
	_crash_t -= dt
	_warn_t -= dt
	var ein := 0.0
	var ain := 0.0
	var rin := 0.0
	var up := 0.0
	var dn := 0.0
	if not bot.is_empty():
		ein = bot.get("ein", 0.0); ain = bot.get("ain", 0.0); rin = bot.get("rin", 0.0); up = bot.get("up", 0.0); dn = bot.get("dn", 0.0)
	elif occupied:
		ein = Input.get_axis("back", "forward")
		ain = Input.get_axis("left", "right")
		if Input.is_physical_key_pressed(KEY_E): rin += 1
		if Input.is_physical_key_pressed(KEY_Q): rin -= 1
		up = 1.0 if Input.is_action_pressed("jump") else 0.0
		dn = 1.0 if Input.is_action_pressed("run") else 0.0
		brakes = Input.is_physical_key_pressed(KEY_B)
		if up > 0.0 and not engine: start_stop()      # opening the throttle starts it, too
	vx_input = Vector2(ain,ein)
	spool = move_toward(spool, 1.0 if engine else 0.0, dt * (0.25 if engine else 0.35))
	nozzle = move_toward(nozzle, nozzle_target, dt * 0.16)
	gear_pos = move_toward(gear_pos, 1.0 if gear else 0.0, dt * 0.6)
	var b := global_basis
	var fwd := b.z
	var upv := b.y
	var left := b.x
	var pos := global_position
	var v := vel.length()
	var hover := nozzle > 0.5
	# thrust: down through the nozzle in hover (height held by the computer), aft in flight
	var na := nozzle * PI / 2
	var tdir := (fwd * cos(na) + upv * sin(na)).normalized()
	# below this the computer holds height: through the transition it keeps adding enough thrust
	# to stay up until the wings carry the weight
	var vs_cmd := (up - dn) * 7.0
	if vs_cmd < 0.0: vs_cmd = maxf(vs_cmd * 2.2, -lerpf(1.5, 15.0, smoothstep(3.0, 120.0, altitude())))   # quick from high up, gentle near the ground
	var need := MASS * (G + (vs_cmd - vel.y) * 1.4) - _wing_lift()
	var t_hold := clampf(need / maxf(tdir.y, 0.25), 0.0, T_MAX) * spool
	if hover:
		thrust = minf(t_hold, T_MAX * 0.97 * spool)
		throttle = thrust / T_MAX
	else:
		throttle = clampf(throttle + (up - dn) * 0.4 * dt, 0.0, 1.0)
		thrust = throttle * T_MAX * spool
		if nozzle > 0.12: thrust = maxf(thrust, t_hold)
	burner = not hover and throttle > 0.97 and spool > 0.95
	# the afterburner (full throttle): two and a half times the dry thrust, and the airframe is
	# cleared to go supersonic, so the wall of drag sits much further out
	ab_k = move_toward(ab_k, 1.0 if burner else 0.0, dt * 0.8)
	if burner: thrust *= ab_mult
	thrust *= thrust_k
	var force := tdir * thrust + Vector3(0, -MASS * G, 0)
	# wings
	var q := 0.5 * RHO * v * v
	if v > 1.0:
		var vd := vel / v
		var vf := vel.dot(fwd)
		var vu := vel.dot(upv)
		var alpha := atan2(-vu, maxf(absf(vf), 0.1))
		var cl := clampf(0.12 + 3.6 * alpha, -1.3, 1.3)
		if absf(alpha) > 0.42: cl *= 0.45
		var lift_dir := (upv - vd * upv.dot(vd))
		if lift_dir.length() > 0.01: force += lift_dir.normalized() * q * WING_S * cl * (1.0 if vf > 0 else 0.2)
		var vmax := lerpf(215.0, 520.0, ab_k) * vmax_k
		var cd := 0.045 * cd0_k + 0.09 * cl * cl + 0.035 * gear_pos + 0.6 * pow(maxf(0.0, (v - vmax) / 70.0), 2.0)
		force -= vd * q * WING_S * cd
		# the fuselage resists sliding sideways and falling flat
		var vside := vel.dot(left)
		force -= left * vside * absf(vside) * 0.5 * RHO * 22.0
		force -= upv * vu * absf(vu) * 0.5 * RHO * 30.0 * (1.0 - minf(1.0, absf(vf) / 60.0))
	vel += force / MASS * dt
	# wingborne, the airframe flies where it points: the wings and fins turn the airflow (and with it
	# the whole flight path) towards the nose instead of letting it skid sideways or backwards
	var wb := (1.0 - nozzle) * clampf((v - 25.0) / 40.0, 0.0, 1.0)
	if wb > 0.0 and not on_ground:
		var sp := vel.length()
		var want := fwd * sp
		if vel.dot(fwd) < 0.0: want = fwd * sp * 0.3      # pointed backwards: bleed most of it off
		vel = vel.lerp(want, minf(1.0, dt * 2.2 * wb))
	# controls: in hover the computer holds an attitude; in flight the stick commands rates, with
	# authority from the airflow (and the reaction jets while the nozzle is down)
	var eff := clampf(q / (0.5 * RHO * 80.0 * 80.0), 0.0, 1.0) * (1.0 - nozzle) + nozzle * spool
	var cmd := Vector3.ZERO
	if hover:
		# the stick asks for a ground speed (forward up to 20 m/s, sideways 12); the computer tilts
		# and, with the reaction jets and the swivelling nozzle, brakes to it
		var yaw := atan2(fwd.x, fwd.z)
		var fh := Vector3(sin(yaw), 0, cos(yaw))
		var rh := Vector3(-cos(yaw), 0, sin(yaw))
		var vf := vel.dot(fh)
		var vr := vel.dot(rh)
		var ef := ein * 20.0 - vf
		var er := ain * 12.0 - vr
		var nose_t := clampf(-ef * 0.03, -0.3, 0.3)
		var bank_t := clampf(er * 0.035, -0.3, 0.3)
		cmd = Vector3(-(nose_t - _nose()) * 3.0, -rin * 0.9, (bank_t - _bank()) * 3.0)
		var hb := (fh * ef + rh * er) * 0.8
		if hb.length() > 6.0: hb = hb.normalized() * 6.0
		vel += hb * dt * nozzle * spool
	else:
		cmd = Vector3(ein * 1.3 * rate_k.x, -rin * 0.6 * rate_k.y, ain * 2.8 * rate_k.z) * maxf(eff, 0.25)
		if v > 30.0: cmd.y += vel.dot(left) / v * 3.0       # weathervane into the airflow
		# banked, the nose comes round with the turn (coordinated, the way the flight computer flies it)
		cmd.y += -_bank() * 0.6 * (1.0 - nozzle)
	omega = omega.lerp(cmd, minf(1.0, dt * 4.0))
	if on_ground:
		omega.z = 0.0
		# a conventional take-off: past rotation speed, pulling back lifts the nose
		omega.x = minf(cmd.x, 0.0) * 0.7 if rotates and vel.dot(fwd) > rot_v and ein < 0.0 else 0.0
		var roll_v := vel.dot(fwd)
		omega.y = -rin * clampf(absf(roll_v) / 8.0, 0.0, 1.0) * 0.5 * signf(roll_v) - rin * 0.6 * nozzle * spool
	b = b * Basis(Vector3.RIGHT, omega.x * dt) * Basis(Vector3.UP, omega.y * dt) * Basis(Vector3.BACK, omega.z * dt)
	b = b.orthonormalized()
	pos += vel * dt
	# ground and things to fly into
	var gy := City.ground_y(pos.x, pos.z)
	if pos.y <= gy + 0.02:
		if not on_ground:
			var bad := vel.y < -land_vy or gear_pos < 0.9 or absf(_bank()) > 0.45 or _nose() < -0.25
			if bad:
				_crash("Crashed on landing.")
				return
			synth.play("thunk")
		on_ground = true
		pos.y = gy
		if vel.y < 0: vel.y = 0.0
		# level out on the ground, keep the heading
		var yaw := atan2(b.z.x, b.z.z)
		var keep := 0.0
		if rotates and vel.dot(b.z) > 40.0: keep = clampf(asin(clampf(b.z.y, -1.0, 1.0)), 0.0, 0.24)
		b = b.slerp(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -keep), minf(1.0, dt * 6.0))
		var vh := Vector3(vel.x, 0, vel.z)
		var vf2 := vh.dot(Vector3(sin(yaw), 0, cos(yaw)))
		var decel := 0.4 + (6.0 if brakes else 0.0)
		vf2 = move_toward(vf2, 0.0, decel * dt)
		vel = Vector3(sin(yaw) * vf2, vel.y, cos(yaw) * vf2)
		if gy < City.WATER_Y + 0.2 and City.land_y(pos.x, pos.z) < City.WATER_Y:
			_crash("Splash! Ditched in the sea.")
			return
	elif pos.y - gy > 0.4:
		on_ground = false
	if not on_ground and col.hits(pos.x, pos.z, pos.y + 1.6, 1.4):
		_crash("Flew into something.")
		return
	global_transform = Transform3D(b, pos)
	_animate(dt)

func _animate(dt: float) -> void:
	nozzle_n.rotation.x = -nozzle * PI / 2      # swings down under the tail for hover
	fan_doors.rotation.x = -nozzle * 1.1
	for gn in gear_nodes: (gn as Node3D).scale = Vector3(1, maxf(0.02, gear_pos), 1)
	for gn in gear_nodes: (gn as Node3D).visible = gear_pos > 0.05
	flame.visible = burner or (nozzle > 0.5 and spool > 0.6)
	flame.scale = Vector3(1.0 + 0.25 * ab_k, (1.0 + 0.8 * ab_k + 0.08 * sin(Time.get_ticks_msec() * 0.05)) if burner else 0.45, 1.0 + 0.25 * ab_k)
	flame_mat.albedo_color = Color(1.0, 0.55, 0.2, 0.75).lerp(Color(1.0, 0.85, 0.6, 0.85), ab_k * 0.5) if burner else Color(0.6, 0.7, 1.0, 0.35)
	# the sound barrier: a vapour cone flickers on as it goes through, and a boom
	var mach := vel.length() / 340.0
	var va := clampf(1.0 - absf(mach - 1.0) / 0.06, 0.0, 1.0) * 0.45
	(vapor.material_override as StandardMaterial3D).albedo_color.a = va * (0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.03))
	vapor.visible = va > 0.01
	if mach > 1.0 and not _boom:
		_boom = true
		toast.emit("Mach 1. Somewhere below, a sonic boom rattles the windows.")
	elif mach < 0.95: _boom = false
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 1.2) < 0.08
	for n in nav: n.visible = lights and (blink or true)
	landing.visible = lights and gear
	cockpit.update(dt)
	synth.running = false
	synth.turbine = spool * (0.45 + 0.55 * clampf(throttle, 0.0, 1.0))
	synth.wind = minf(0.35, vel.length() / 250.0 * 0.35) + (0.12 if burner else 0.0)

func _crash(msg: String) -> void:
	if _crash_t > 0: return
	_crash_t = 2.0
	if vel.length() > 30.0 or vel.y < -12.0:
		_kaboom(msg)
		return
	toast.emit(msg + " The %s is back %s." % [nm, "on its pad" if nm == "VX-1" else "in its shelter"])
	print("  jet crash: ", msg, " at ", global_position, " v ", vel)
	synth.play("clunk")
	reset()

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position + global_basis.y * 2.6
	if chase:
		var H := heading_yaw() + look
		var el := clampf(0.22 - pitch_in, -0.1, 1.4)
		var D := 24.0
		var c := Vector3(p.x - sin(H) * cos(el) * D, p.y + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 1.0)
		return Transform3D(Basis.looking_at(p - c, Vector3.UP), c)
	var eye := cockpit.global_transform * JetCockpit.EYE
	return Transform3D(cockpit.global_basis * Basis.from_euler(Vector3(pitch_in, look, 0), EULER_ORDER_YXZ), eye)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if not engine: return "VX-1: hold Space to start the engine and lift off in hover (I: engine on/off). V: cockpit."
	if spool < 0.95: return "Spooling up… %d%%" % int(spool * 100)
	if nozzle_target > 0.5:
		return "HOVER  ·  Space/Shift climb/sink (let go = hold height) · W/S/A/D tilt · Q/E turn · N: nozzle aft for flight"
	return "FLIGHT  ·  W/S pitch · A/D roll · Q/E rudder · Space/Shift throttle · G gear · N: nozzle down to hover"

## Into the ground (or anything) at speed: no towing this one away in one piece.
func _kaboom(msg: String) -> void:
	toast.emit(msg + " KABOOM. " + ("It'll be back on its pad." if occupied else "The %s came down without you." % nm))
	exploded.emit(global_position, 1.3, Color(0.49, 0.52, 0.55))
	visible = false
	_wreck_t = 6.0
	vel = Vector3.ZERO
	synth.play("clunk")


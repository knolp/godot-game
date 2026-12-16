class_name XF41
extends Jet
## XF-41 "Nightjar": a fictional American prototype stealth fighter, kept at the Hrafnsnes
## Experimental Flight Station on Iceland's north coast (hrafnsnes.gd). The model is Blender's
## (tools/models/xf41/xf41.py): a long chined nose, a blended body, twin canted fins, caret intakes,
## flat nozzles, an amber bubble canopy that hinges up at the back. What moves is turned here: the
## all-moving tailplanes, the flaperons, the rudders, the canopy, the gear and its doors.
##
## It flies on the VX-1's flight model (Jet) with the nozzle fixed aft, tuned hot: more thrust than
## anything else in the sky, half again the Gripen's roll rate, a wall of drag much further out, an
## easy rotation and a forgiving undercarriage. With ASSIST on (the default) the flight computer
## levels the wings and holds your height when you let go of the stick, and won't let you stall.
##
## The training kit is make-believe: a cannon firing tracers and a rack of eight "rockets" that only
## ever meet the station's holographic targets (and the ground). Rearmed and refuelled when you stop
## by the hangar. The cockpit (xf41_cockpit.gd) has every switch working.

const MODELS := "res://assets/models/xf41/xf41_%s.glb"
const PIV_STAB := Vector3(2.3, 1.78, -8.0)
const PIV_CANOPY := Vector3(0.0, 2.86, 3.45)
const FLAP_A := Vector3(4.0, 1.8425, -4.35)
const FLAP_B := Vector3(6.75, 1.74625, -3.37)
const RUD_A := Vector3(1.4034, 2.7346, -7.62)
const RUD_B := Vector3(2.3240, 4.6220, -7.70)
const NEAR := 320.0                     # past this the one-piece distant model takes over
const GUN_MAX := 480
const RKT_MAX := 8
const CAMS := ["Chase", "Close chase", "Low and behind", "Wingman"]

var stabs: Array = []                   # [pivot, side]
var flaps: Array = []                   # [pivot, side, axis]
var rudders: Array = []                 # [pivot, side, axis]
var gear_legs: Array = []               # [pivot, fold sign]
var doors: Array = []                   # [pivot, side]
var canopy_n: Node3D
var canopy_open := 0.0
var canopy_want := false
var near_parts: Array = []
var far_mi: MeshInstance3D
var glow_mats: Array = []
var flames: Array = []
var strobe: Array = []
var landing_on := false
var power := false                      # main power: the displays boot on it
var boot_t := 0.0                       # seconds since power came on
var assist := true
var cam_mode := 0
var fuel := 1.0
var gload := 1.0
var _pv := Vector3.ZERO
# the training kit
var weapon := 0                         # 0 the cannon, 1 the rockets
var gun_rounds := GUN_MAX
var rockets := RKT_MAX
var trigger := false
var _gun_t := 0.0
var rkt_cd := 0.0                       # the rail's cooldown
var tracers: MultiMeshInstance3D
var _tr: Array = []                     # [pos, vel, life]
var _rk: Array = []                     # [node, vel, life, target]
var targets: Array = []                 # the station's holograms (Node3D, meta "down" = seconds down)
var tgt_i := -1                         # the designated one
var score := 0
var hits := 0
var gates: Array = []                   # the Raven Run's gates (Node3D), in order
var mission_i := -1                     # the next gate (-1: not running)
var mission_t := 0.0
var best_t := INF
var caution := ""                       # what the master caution / warning lamps are about
var warning := ""
var acked := ""                         # what's been acknowledged (the lamp stays off till it changes)
var home_p := Vector3.INF               # by the hangar: rearm and refuel here
var glass_m: StandardMaterial3D
var map_tex: Texture2D                  # the world map, for the navigation page (main sets it)
var wpts: Array = []                    # [name, Vector2]: the navigation waypoints (Hrafnsnes sets them)

func waypoints() -> Array: return wpts

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	spawn = at
	nm = "XF-41"
	thrust_k = 0.46
	ab_mult = 2.3
	vmax_k = 1.3
	rate_k = Vector3(1.25, 1.1, 1.45)
	rot_v = 46.0
	land_vy = 9.5
	cd0_k = 0.55
	rotates = true
	synth = CarSynth.new()
	add_child(synth)
	_build_xf41()
	cockpit = XF41Cockpit.new()
	cockpit.position = Vector3(0, 0.12, 4.65)
	cockpit.rotation.y = PI
	model.add_child(cockpit)
	cockpit.setup(self)
	cockpit.visible = false
	home_p = at.origin
	reset()

func reset() -> void:
	super()
	nozzle = 0.0
	nozzle_target = 0.0
	canopy_want = false
	canopy_open = 0.0

func eye_local() -> Vector3: return XF41Cockpit.PILOT_EYE

func toggle_nozzle() -> void:
	pass                                # (no swivelling nozzle: flat 2D ones, fixed for take-off)

# ---------------------------------------------------------------- the model
func _part(name: String, m: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ModelLib.asset(MODELS % name)
	mi.material_override = m
	(parent if parent else model).add_child(mi)
	return mi

## A part turned about a hinge: a pivot at p (in a holder mirrored for the left side), the mesh
## inside it put back where it was modelled.
func _hinged(name: String, p: Vector3, side: float, m: Material) -> Node3D:
	var holder := Node3D.new()
	holder.scale = Vector3(side, 1, 1)
	model.add_child(holder)
	var pv := Node3D.new()
	pv.position = p
	holder.add_child(pv)
	var mi := _part(name, m, pv)
	mi.position = -p
	near_parts.append(mi)
	return pv

# Close-range trim uses the same stations as tools/models/xf41/xf41.py.
# Keep the rim on the moving glass so it follows the canopy hinge.
func _surface_trim() -> void:
	var rim := MeshBatch.new()
	rim.xf.origin = -PIV_CANOPY
	var panels := MeshBatch.new()
	var seal := Color("202935")
	var alloy := Color("626976")
	var stations := [Vector2(3.45,0.40),Vector2(3.8,0.50),Vector2(4.5,0.57),
		Vector2(5.3,0.58),Vector2(6.1,0.52),Vector2(6.7,0.36),Vector2(7.1,0.06)]
	for side: float in [-1.0,1.0]:
		for i in stations.size()-1:
			var a: Vector2 = stations[i]
			var b: Vector2 = stations[i+1]
			rim.bar(Vector3(side*a.y,2.85,a.x),Vector3(side*b.y,2.85,b.x),0.065,seal)
		for p in [[3.45,0.4,0.36],[3.8,0.50,0.50],[6.7,0.36,0.2]]:
			var prev := Vector3(side*p[1],2.85,p[0])
			for i in range(1,6):
				var t := i * PI / 10
				var next := Vector3(side*cos(t)*p[1],2.85+sin(t)*p[2],p[0])
				rim.bar(prev,next,0.042,seal)
				prev = next
		# Wing skin joints and clipped tip caps follow the sloping upper surface.
		for line in [[2.28,2.42,6.63,-3.04],[3.2,0.82,3.2,-4.75],[3.2,-3.84,6.55,-3.14],[6.36,-2.36,6.36,-3.4]]:
			panels.bar(Vector3(side*line[0],2.104-0.06*(line[0]-1.5),line[1]),
				Vector3(side*line[2],2.104-0.06*(line[2]-1.5),line[3]),0.022,Color("414954"))
		panels.box(Vector3(0.09,0.092,0.56),Vector3(side*6.77,1.748,-3.05),alloy)
		var x := side * 0.78
		panels.box(Vector3(0.99,0.64,0.03),Vector3(x,1.95,-9.35),Color("171920"))
		for sy: float in [-1.0,1.0]:
			panels.box(Vector3(1.0,0.05,0.105),Vector3(x,1.95+sy*0.31,-9.73),seal)
			for i in 7:
				panels.box(Vector3(0.134,0.036,0.72),Vector3(x+(i-3)*0.141,1.95+sy*0.35,-9.40),
					alloy if i%2 else Color("505561"),Vector3(-sy*0.048,0,0))
			panels.box(Vector3(0.062,0.61,0.16),Vector3(x+sy*0.48,1.95,-9.72),alloy)
	for mi in [rim.commit(canopy_n,null,"seal"),panels.commit(model,null,"skin_detail")]:
		mi.visibility_range_end = 95.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hide_inside.append(mi)

func _build_xf41() -> void:
	model = Node3D.new()
	add_child(model)
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.55
	skin.metallic = 0.3
	skin.metallic_specular = 0.4
	var glassm := StandardMaterial3D.new()
	glassm.albedo_color = Color(0.37, 0.33, 0.24, 0.28)
	glassm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glassm.roughness = 0.04
	glassm.metallic = 0.28
	glassm.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_m = glassm
	for nm2 in ["body", "nose"]: near_parts.append(_part(nm2, skin))
	var pit := _part("pit", skin)
	near_parts.append(pit)
	hide_inside.append(pit)
	for side: float in [1.0, -1.0]:
		stabs.append([_hinged("stab", PIV_STAB, side, skin), side])
		var fa := _hinged("flap", FLAP_A, side, skin)
		flaps.append([fa, side, (FLAP_B - FLAP_A).normalized()])
		var ru := _hinged("rudder", RUD_A, side, skin)
		rudders.append([ru, side, (RUD_B - RUD_A).normalized()])
	canopy_n = Node3D.new()
	canopy_n.position = PIV_CANOPY
	model.add_child(canopy_n)
	canopy_mi = _part("canopy", glassm, canopy_n)
	canopy_mi.position = -PIV_CANOPY
	canopy_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_parts.append(canopy_mi)
	_surface_trim()
	far_mi = _part("far", skin)
	far_mi.visibility_range_begin = NEAR
	far_mi.visibility_range_begin_margin = 20.0
	for p in near_parts:
		(p as GeometryInstance3D).visibility_range_end = NEAR
		(p as GeometryInstance3D).visibility_range_end_margin = 20.0
	var dark := _mat(0x15171a, 0.6, 0.2)
	var steel := _mat(0x8a9098, 0.35, 0.8)
	var tyre := _mat(0x101112, 0.9)
	var bay := _mat(0x6a6e72, 0.7)
	# the undercarriage: the nose leg folds forward, the mains forward and up into the body
	for spec in [[Vector3(0, 1.48, 7.3), 0.3, 1.15, 1.0, 0.22], [Vector3(1.55, 1.3, -0.25), 0.42, 0.86, 1.0, 0.3], [Vector3(-1.55, 1.3, -0.25), 0.42, 0.86, 1.0, 0.3]]:
		var pv := Node3D.new()
		pv.position = spec[0]
		model.add_child(pv)
		var r: float = spec[1]
		var leg: float = spec[2]
		_box(pv, Vector3(0.1, leg, 0.1), Vector3(0, -leg / 2, 0), steel)
		_box(pv, Vector3(0.2, 0.22, 0.2), Vector3(0, -leg * 0.35, 0.08), bay)
		_cyl(pv, 0.05, 0.05, 0.45, Vector3(0, -leg * 0.55, 0.22), steel, Vector3(0.6, 0, 0))
		_cyl(pv, r, r, spec[4], Vector3(0, -leg, 0), tyre, Vector3(0, 0, PI / 2))
		_cyl(pv, r * 0.55, r * 0.55, spec[4] + 0.02, Vector3(0, -leg, 0), _mat(0x5a5e64, 0.4, 0.6), Vector3(0, 0, PI / 2))
		var strut := MeshBatch.new()
		for side: float in [-1.0,1.0]:
			strut.rod(Vector3(side*0.22,0,-0.23),Vector3(0,-leg*0.53,0),0.033,Color("a7b3ba"))
			strut.cyl(r*0.3,0.028,Vector3(side*(spec[4]/2+0.02),-leg,0),Color("2b333c"),Vector3(0,0,PI/2),10)
		strut.cyl(0.09,0.13,Vector3(0,-leg*0.55,0),Color("adbabc"))
		strut.commit(pv).visibility_range_end = 85.0
		gear_legs.append([pv, spec[3]])
		gear_nodes.append(pv)
	# the bay doors: two each side of the nose bay, one long one outboard of each main
	for spec in [[Vector3(0.2, 1.47, 7.0), 0.36, 1.3, 1.0], [Vector3(-0.2, 1.47, 7.0), 0.36, 1.3, -1.0],
			[Vector3(1.15, 1.26, -0.5), 0.8, 1.7, -1.0], [Vector3(-1.15, 1.26, -0.5), 0.8, 1.7, 1.0]]:
		var dp := Node3D.new()
		dp.position = spec[0]
		model.add_child(dp)
		_box(dp, Vector3(spec[1], 0.03, spec[2]), Vector3(-float(spec[3]) * float(spec[1]) * 0.5, 0, 0), _mat(0x2c2f34, 0.55, 0.3))
		doors.append([dp, spec[3]])
	# the nozzles' glow and the afterburner flames
	nozzle_n = Node3D.new()
	model.add_child(nozzle_n)
	fan_doors = Node3D.new()
	model.add_child(fan_doors)
	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flame_mat.albedo_color = Color(1.0, 0.55, 0.2, 0.7)
	for sx: float in [0.78, -0.78]:
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.albedo_color = Color(0.2, 0.05, 0.02)
		glow_mats.append(gm)
		_box(model, Vector3(0.82, 0.5, 0.02), Vector3(sx, 1.95, -9.38), gm)
		var fl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.5, 1.0)
		fl.mesh = bm
		fl.material_override = flame_mat
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.position = Vector3(sx, 1.95, -10.3)
		fl.visible = false
		model.add_child(fl)
		flames.append(fl)
	flame = flames[0]
	# the vapour cone at the speed of sound
	var vm := StandardMaterial3D.new()
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.cull_mode = BaseMaterial3D.CULL_DISABLED
	vm.albedo_color = Color(1, 1, 1, 0.0)
	vapor = _cyl(model, 0.3, 3.6, 7.0, Vector3(0, 2.2, 0.2), vm, Vector3(-PI / 2, 0, 0))
	vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vapor.visible = false
	# lights: red to port (+x), green to starboard, white aft, the strobes, the landing light
	for spec in [[Vector3(6.82, 1.75, -3.0), Color(1, 0.12, 0.08)], [Vector3(-6.82, 1.75, -3.0), Color(0.1, 1, 0.3)], [Vector3(0, 2.0, -9.1), Color(1, 1, 1)]]:
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = spec[1] * 1.6
		nav.append(_box(model, Vector3(0.1, 0.06, 0.14), spec[0], lm))
	for p: Vector3 in [Vector3(0, 2.8, -1.5), Vector3(0, 1.2, 1.0)]:
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(1.6, 0.25, 0.2)
		strobe.append(_box(model, Vector3(0.12, 0.05, 0.12), p, sm))
	landing = SpotLight3D.new()
	landing.position = Vector3(0, 1.1, 7.0)
	landing.rotation = Vector3(-0.1, PI, 0)
	landing.spot_range = 220.0
	landing.spot_angle = 18.0
	landing.light_energy = 5.0
	landing.shadow_enabled = false
	landing.visible = false
	model.add_child(landing)
	# markings: low-visibility grey, as on the real ones
	var lo := Color(0.42, 0.44, 0.47)
	for sx: float in [1.0, -1.0]:
		_text(Vector3(sx * 0.98, 2.15, 6.6), sx * PI / 2, "XF-41", 0.16, lo)
		_text(Vector3(sx * 0.82, 2.25, 7.9), sx * PI / 2, "U.S. AIR FORCE", 0.07, lo)
		var fin_t := Vector3(sx * 1.95, 3.85, -6.9)
		var lb := _text(fin_t, sx * PI / 2, "AF 41-0007\nNIGHTJAR", 0.1, lo)
		lb.rotation.z = -sx * deg_to_rad(26)
		_insignia(Vector3(sx * 3.6, 1.97, -2.5), sx, lo)
	# the tracers: one multimesh for all of them
	tracers = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var tm := BoxMesh.new()
	tm.size = Vector3(0.12, 0.12, 9.0)
	mm.mesh = tm
	mm.instance_count = 80
	mm.visible_instance_count = 0
	tracers.multimesh = mm
	var trm := StandardMaterial3D.new()
	trm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trm.albedo_color = Color(1.6, 1.2, 0.5)
	tracers.material_override = trm
	tracers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracers.top_level = true
	add_child(tracers)

func _text(p: Vector3, yaw_l: float, t: String, h: float, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = 48
	l.pixel_size = h / 40.0
	l.modulate = c
	l.position = p
	l.rotation.y = yaw_l
	l.double_sided = false
	l.visibility_range_end = 120.0
	model.add_child(l)
	return l

## The roundel's star and bars, flat on the wing (low-vis: a grey outline's worth).
func _insignia(p: Vector3, side: float, c: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.55
	var pts := []
	for k in 10:
		var a := PI / 2 + k * TAU / 10.0
		var rr := r if k % 2 == 0 else r * 0.38
		pts.append(Vector3(cos(a) * rr, 0, -sin(a) * rr))
	for k in 10:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3.ZERO); st.add_vertex(pts[(k + 1) % 10]); st.add_vertex(pts[k])
	for bx: float in [-1.0, 1.0]:
		var x0 := bx * r * 0.55
		var x1 := bx * r * 1.6
		for v in [Vector3(x0, 0, -0.1), Vector3(x1, 0, -0.1), Vector3(x1, 0, 0.12), Vector3(x0, 0, -0.1), Vector3(x1, 0, 0.12), Vector3(x0, 0, 0.12)]:
			st.set_normal(Vector3.UP); st.add_vertex(v if bx > 0 else Vector3(v.x, 0, v.z))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position = p
	mi.visibility_range_end = 150.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(mi)

# ---------------------------------------------------------------- flying
func start_stop() -> void:
	if not engine and not power:
		power = true
		boot_t = 0.0
	engine = not engine
	toast.emit("Engines spooling up…" if engine else "Engines off")
	synth.play("click")

func fly(dt: float) -> void:
	if power: boot_t += dt
	if occupied and bot.is_empty() and _wreck_t <= 0.0:
		var ein := Input.get_axis("back", "forward")
		var ain := Input.get_axis("left", "right")
		var rin := 0.0
		if Input.is_physical_key_pressed(KEY_E): rin += 1
		if Input.is_physical_key_pressed(KEY_Q): rin -= 1
		var up := 1.0 if Input.is_action_pressed("jump") else 0.0
		var dn := 1.0 if Input.is_action_pressed("run") else 0.0
		brakes = Input.is_physical_key_pressed(KEY_B)
		if up > 0.0 and not engine:
			start_stop()
		var st := assisted(ein, ain)
		bot = {"ein": st.x, "ain": st.y, "rin": rin, "up": up, "dn": dn}
		super(dt)
		bot = {}
	else:
		super(dt)
	if dt > 0.0 and visible:
		var acc := (vel - _pv) / dt + Vector3(0, G, 0)
		gload = lerpf(gload, acc.dot(global_basis.y) / G, minf(1.0, dt * 6.0))
		_pv = vel
		if engine: fuel = maxf(0.0, fuel - dt * (0.0002 + 0.0009 * throttle + (0.0035 if burner else 0.0)))
		if fuel <= 0.0 and engine:
			engine = false
			toast.emit("Bingo… flameout. Out of fuel.")
	_weapons(dt)
	_cautions()
	mission_step(dt)
	# the ground crew at the hangar: stopped there, you're rearmed and refuelled
	if on_ground and vel.length() < 0.5 and home_p != Vector3.INF and global_position.distance_to(home_p) < 60.0:
		if gun_rounds < GUN_MAX or rockets < RKT_MAX or fuel < 1.0:
			gun_rounds = mini(GUN_MAX, gun_rounds + int(dt * 120.0) + 1)
			if rockets < RKT_MAX and fmod(Time.get_ticks_msec() / 1000.0, 1.5) < dt: rockets += 1
			fuel = minf(1.0, fuel + dt * 0.08)

## The flight computer (ASSIST): with the stick let go it levels the wings and holds the height;
## it won't let the nose hang up at low speed, and eases a hard landing. (ein, ain) in, out.
func assisted(ein: float, ain: float) -> Vector2:
	if not assist or on_ground or vel.length() < 40.0: return Vector2(ein, ain)
	if absf(ain) < 0.05: ain = clampf(-_bank() * 1.4 - omega.z * 0.2, -0.7, 0.7)
	if absf(ein) < 0.05 and absf(_bank()) < 0.9:
		# Level the flight path. A positive local X rate already pitches
		# down, so oppose it before the climb turns into a dive.
		var climb := vel.y / vel.length()
		ein = clampf(1.65 * climb - 0.5 * omega.x, -0.6, 0.6)
	if vel.length() < 75.0 and _nose() > 0.25: ein = maxf(ein, 0.4)
	if gear and altitude() < 25.0 and vel.y < -5.5: ein = minf(ein, -0.35)
	return Vector2(ein, ain)

func _cautions() -> void:
	var w := ""
	var c := ""
	if not on_ground and not gear and altitude() < 60.0 and vel.y < -4.0: w = "PULL UP"
	elif not on_ground and _alpha() > 24.0: w = "STALL"
	if fuel < 0.15: c = "FUEL LOW"
	elif canopy_open > 0.05 and vel.length() > 30.0: c = "CANOPY"
	elif not on_ground and gear and vel.length() > 140.0: c = "GEAR SPEED"
	elif gload > 8.5: c = "OVER G"
	warning = w
	caution = c
	if acked != "" and acked != w + "|" + c: acked = ""
	synth.stall = w == "STALL" and acked == ""

func _alpha() -> float:
	if vel.length() < 5.0: return 0.0
	var b := global_basis
	return rad_to_deg(atan2(-vel.dot(b.y), maxf(vel.dot(b.z), 0.1)))

func ack() -> void:
	acked = warning + "|" + caution

# ---------------------------------------------------------------- the training kit
func cycle_target() -> void:
	var live := []
	for i in targets.size():
		if (targets[i] as Node3D).visible: live.append(i)
	if live.is_empty():
		tgt_i = -1
		return
	# the nearest ahead first, then round the rest
	live.sort_custom(func(a, b): return _tdist(a) < _tdist(b))
	var k := live.find(tgt_i)
	tgt_i = live[(k + 1) % live.size()]
	synth.play("tick")

func _tdist(i: int) -> float:
	return (targets[i] as Node3D).global_position.distance_to(global_position)

func fire_rocket() -> void:
	if rockets <= 0 or rkt_cd > 0.0 or not power: return
	rockets -= 1
	rkt_cd = 0.9
	var side := 1.0 if rockets % 2 == 0 else -1.0
	var n := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07; cm.bottom_radius = 0.09; cm.height = 1.6; cm.radial_segments = 8
	n.mesh = cm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.85, 0.86, 0.88)
	n.material_override = rm
	var tail := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.18, 2.4, 0.18)
	tail.mesh = tb
	tail.material_override = flame_mat
	tail.position = Vector3(0, -2.0, 0)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(tail)
	n.top_level = true
	add_child(n)
	var p := global_transform * Vector3(side * 2.4, 1.6, 0.5)
	n.global_transform = Transform3D(Basis.looking_at(-global_basis.z, global_basis.y) * Basis(Vector3.RIGHT, -PI / 2), p)
	_rk.append([n, vel + global_basis.z * 60.0, 9.0, tgt_i])
	synth.play("rocket")

func _weapons(dt: float) -> void:
	_gun_t -= dt
	rkt_cd = maxf(0.0, rkt_cd - dt)
	var firing := trigger or (occupied and Input.is_physical_key_pressed(KEY_R))
	if firing and power and not on_ground:
		if weapon == 0 and gun_rounds > 0 and _gun_t <= 0.0:
			_gun_t = 0.05
			gun_rounds = maxi(0, gun_rounds - 3)
			var mz := global_transform * Vector3(0.95, 2.35, 6.2)
			var spread := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.004
			var dir := (global_basis * (Vector3(0, 0.012, 1) + spread)).normalized()
			_tr.append([mz, vel + dir * 1050.0, 2.2])
			synth.play("gun")
		elif weapon == 1:
			fire_rocket()
	# tracers: straight lines, a little drop; they hit the holograms or the ground
	var mm := tracers.multimesh
	var k := 0
	var i := _tr.size() - 1
	while i >= 0:
		var t: Array = _tr[i]
		var p0: Vector3 = t[0]
		var v: Vector3 = t[1]
		v.y -= 9.8 * dt
		var p1 := p0 + v * dt
		t[0] = p1; t[1] = v; t[2] -= dt
		var gone: bool = t[2] <= 0.0 or p1.y < City.ground_y(p1.x, p1.z)
		if not gone:
			for j in targets.size():
				var tg: Node3D = targets[j]
				if tg.visible and _seg_dist(p0, p1, tg.global_position) < 7.0:
					_hit(j, 50)
					gone = true
					break
		if gone:
			_tr.remove_at(i)
		elif k < mm.instance_count:
			mm.set_instance_transform(k, Transform3D(Basis.looking_at(v.normalized(), Vector3.UP if absf(v.normalized().y) < 0.99 else Vector3.RIGHT), p1))
			k += 1
		i -= 1
	mm.visible_instance_count = k
	# rockets: they find the designated target, if there's one, and go off near it
	i = _rk.size() - 1
	while i >= 0:
		var r: Array = _rk[i]
		var n: Node3D = r[0]
		var v: Vector3 = r[1]
		var ti: int = r[3]
		var sp := minf(v.length() + 260.0 * dt, 620.0)
		var want := v.normalized()
		if ti >= 0 and ti < targets.size() and (targets[ti] as Node3D).visible:
			var to := ((targets[ti] as Node3D).global_position - n.global_position).normalized()
			want = want.slerp(to, minf(1.0, dt * 2.6)).normalized()
		v = want * sp
		v.y -= 2.0 * dt
		var p0 := n.global_position
		var p1 := p0 + v * dt
		r[1] = v
		r[2] -= dt
		var boom: bool = r[2] <= 0.0 or p1.y < City.ground_y(p1.x, p1.z)
		for j in targets.size():
			var tg: Node3D = targets[j]
			if tg.visible and _seg_dist(p0, p1, tg.global_position) < 14.0:
				_hit(j, 150)
				boom = true
				break
		if boom:
			exploded.emit(p1, 3.0, Color(1.0, 0.6, 0.25))
			n.queue_free()
			_rk.remove_at(i)
		else:
			n.global_transform = Transform3D(Basis.looking_at(v.normalized(), Vector3.UP if absf(v.normalized().y) < 0.99 else Vector3.RIGHT) * Basis(Vector3.RIGHT, -PI / 2), p1)
		i -= 1

func _seg_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return (a + ab * t).distance_to(p)

func _hit(j: int, pts: int) -> void:
	var tg: Node3D = targets[j]
	tg.visible = false
	tg.set_meta("down", 25.0)
	score += pts
	hits += 1
	exploded.emit(tg.global_position, 2.0, Color(0.4, 0.9, 1.0))
	synth.play("boom")
	toast.emit("Target %d down  ·  +%d  ·  score %d" % [j + 1, pts, score])
	if j == tgt_i: tgt_i = -1

## The Raven Run: through the gates in order, against the clock.
func start_mission() -> void:
	if gates.is_empty(): return
	if mission_i >= 0:
		mission_i = -1
		toast.emit("Raven Run abandoned")
		return
	mission_i = 0
	mission_t = 0.0
	toast.emit("Raven Run: %d gates round the north. Clock's running." % gates.size())

func mission_step(dt: float) -> void:
	if mission_i < 0: return
	mission_t += dt
	var g: Node3D = gates[mission_i]
	if g.global_position.distance_to(global_position) < 55.0:
		mission_i += 1
		synth.play("chime")
		if mission_i >= gates.size():
			var first := mission_t < best_t
			best_t = minf(best_t, mission_t)
			toast.emit("Raven Run done in %s%s" % [_clock(mission_t), "  ·  a new best" if first else "  ·  best %s" % _clock(best_t)])
			mission_i = -1
		else:
			toast.emit("Gate %d  ·  %s" % [mission_i, _clock(mission_t)])

static func _clock(t: float) -> String:
	return "%d:%04.1f" % [int(t / 60.0), fmod(t, 60.0)]

# ---------------------------------------------------------------- animation
func _animate(dt: float) -> void:
	# the gear swings up into the bays, the doors open round it and close after
	for g in gear_legs:
		var pv: Node3D = g[0]
		pv.rotation.x = -(1.0 - gear_pos) * 1.62 * float(g[1])
		pv.visible = gear_pos > 0.03
	var door := clampf(minf(gear_pos * 4.0, 1.0) if gear else (1.0 if gear_pos > 0.05 else 0.0), 0.0, 1.0)
	for d in doors: (d[0] as Node3D).rotation.z = float(d[1]) * door * 1.45
	# tailplanes with the stick, flaperons with the roll (and down for landing), rudders with the yaw
	var pitch := clampf(omega.x * 0.35, -0.35, 0.35)
	for s in stabs: (s[0] as Node3D).rotation.x = pitch - float(s[1]) * omega.z * 0.05
	var flap_dn := 0.25 if gear and not on_ground else (0.15 if gear else 0.0)
	for f in flaps:
		(f[0] as Node3D).basis = Basis(f[2], clampf(float(f[1]) * omega.z * 0.16 + flap_dn, -0.45, 0.45))
	for r in rudders:
		(r[0] as Node3D).basis = Basis(r[2], clampf(omega.y * 0.5, -0.4, 0.4))
	# the canopy, hinged at the back
	canopy_open = move_toward(canopy_open, 1.0 if canopy_want else 0.0, dt * 0.45)
	canopy_n.rotation.x = -canopy_open * 0.62
	# the nozzles' glow and the afterburner
	var hot := spool * (0.3 + 0.7 * throttle)
	for gm in glow_mats: (gm as StandardMaterial3D).albedo_color = Color(0.15, 0.04, 0.02).lerp(Color(1.8, 0.7, 0.3), hot * 0.6 + ab_k * 0.4)
	for fl in flames:
		var f: MeshInstance3D = fl
		f.visible = burner
		f.scale = Vector3(1.0, 1.0, 2.0 + 1.6 * ab_k + 0.25 * sin(Time.get_ticks_msec() * 0.05))
		f.position.z = -9.8 - f.scale.z * 0.5
	flame_mat.albedo_color = Color(1.0, 0.5, 0.22, 0.6).lerp(Color(0.6, 0.7, 1.0, 0.55), ab_k * 0.4)
	var mach := vel.length() / 340.0
	var va := clampf(1.0 - absf(mach - 1.0) / 0.06, 0.0, 1.0) * 0.45
	(vapor.material_override as StandardMaterial3D).albedo_color.a = va * (0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.03))
	vapor.visible = va > 0.01
	if mach > 1.0 and not _boom:
		_boom = true
		toast.emit("Mach 1. The boom rolls in over the bay.")
	elif mach < 0.95: _boom = false
	var t := Time.get_ticks_msec() / 1000.0
	var blink := fmod(t, 1.2) < 0.1
	for k in nav.size(): (nav[k] as Node3D).visible = lights and (k < 2 or blink)
	for k in strobe.size(): (strobe[k] as Node3D).visible = lights and engine and fmod(t + k * 0.5, 1.0) < 0.08
	landing.visible = landing_on and gear_pos > 0.9
	cockpit.update(dt)
	synth.running = false
	synth.turbine = spool * (0.5 + 0.5 * clampf(throttle, 0.0, 1.0))
	synth.wind = minf(0.38, vel.length() / 260.0 * 0.38) + (0.16 if burner else 0.0)
	# far away the whole aircraft is one mesh; the parts that move are hidden from it
	far_mi.visible = not occupied or not cockpit.visible

# ---------------------------------------------------------------- camera and hints
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position + global_basis.y * 2.3
	if chase:
		var H := heading_yaw() + look
		var el := clampf(0.18 - pitch_in, -0.15, 1.4)
		var D := 22.0
		var side := 0.0
		match cam_mode:
			1: D = 13.0; el = clampf(0.1 - pitch_in, -0.15, 1.4)
			2: D = 17.0; el = clampf(-0.04 - pitch_in, -0.2, 1.4); side = 0.25
			3: D = 26.0; H += PI / 2.2; el = clampf(0.05 - pitch_in, -0.3, 1.4)
		H += side
		var c := Vector3(p.x - sin(H) * cos(el) * D, p.y + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 1.0)
		return Transform3D(Basis.looking_at(p - c, Vector3.UP), c)
	# Tilt the neutral view eight degrees to include the console. Fade
	# the bias at steep angles so the pilot retains full look travel.
	var pitch := pitch_in - 0.145 * maxf(0.0, 1.0 - absf(pitch_in))
	var eye := cockpit.global_transform * XF41Cockpit.PILOT_EYE
	return Transform3D(cockpit.global_basis * Basis.from_euler(Vector3(pitch, look, 0), EULER_ORDER_YXZ), eye)

func key(code: int, pressed: bool) -> bool:
	if code == KEY_R: return true
	if not pressed: return code in [KEY_Q, KEY_E, KEY_B]
	match code:
		KEY_I: cockpit.press("START", 1)
		KEY_G: cockpit.press("GEAR", 1)
		KEY_L: cockpit.press("EXTLT", 1)
		KEY_K: fire_rocket()
		KEY_X: cockpit.press("WPN", 1)
		KEY_T: cockpit.press("TGT", 1)
		KEY_Y: cockpit.press("ACK", 1)
		KEY_J: cockpit.press("ASSIST", 1)
		KEY_O: cockpit.press("CANOPY", 1)
		KEY_U: cockpit.press("CAM", 1)
		KEY_M: cockpit.press("PG_MTAC", 1)
		KEY_Q, KEY_E, KEY_B: pass
		_: return false
	return true

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	super(on, cam)
	glass_m.albedo_color.a = 0.08 if on else 0.28       # (from inside, the amber's only a tint)
	far_mi.visible = not on

func leave() -> bool:
	var ok := super()
	if ok:
		trigger = false
		canopy_want = true
	return ok

func enter() -> void:
	super()
	canopy_want = false

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if not engine: return "XF-41 Nightjar: I (or Space) powers up and starts the engines. V: cockpit. O: canopy."
	if spool < 0.95: return "Spooling up… %d%%" % int(spool * 100)
	if on_ground:
		return "%d km/h  ·  Space throttle (full: afterburner)  ·  hold S past 165 km/h to rotate  ·  Q/E nosewheel  ·  B brakes" % int(speed_kmh())
	var w := "GUN %d" % gun_rounds if weapon == 0 else "RKT %d" % rockets
	return "%d km/h  ·  %.1f G  ·  %s (R fires, X swaps, K rocket, T target)  ·  ASSIST %s (J)  ·  G gear" % [int(speed_kmh()), gload, w, "on" if assist else "off"]

class_name Gripen
extends Jet
## JAS 39 Gripen E, in its shelter at the west end of Småland Airport. A conventional fighter, not a
## hover jet: one engine with an afterburner (full throttle), a delta wing with canards that move
## with the stick, elevons, a single fin, and a nose you lift off the runway at rotation speed
## (hold S past ~200 km/h). Two-tone grey with the Swedish roundels, IRIS-T on the wingtips,
## Meteors under the wings and a drop tank. The cockpit is gripen_cockpit.gd: the wide area
## display and a wide-angle HUD. Flies on the VX-1's flight model with the nozzle fixed aft.

var canards: Array = []
var elevons: Array = []          # [node, side]
var helmet: Node3D
var map_tex: Texture2D           # the world map, for the moving map on the WAD (main sets it)
var contacts: Callable           # () -> Array of [Vector3, String]: what the radar sees (main sets it)
var gload := 1.0
var fuel := 1.0
var _pv := Vector3.ZERO
var shelter: Node3D

func setup(collision: CityCollision, at: Transform3D) -> void:
	col = collision
	spawn = at
	nm = "Gripen"
	thrust_k = 0.3
	rotates = true
	synth = CarSynth.new()
	add_child(synth)
	_build_gripen()
	cockpit = GripenCockpit.new()
	cockpit.position = Vector3(0, 0, 4.3)
	cockpit.rotation.y = PI
	model.add_child(cockpit)
	cockpit.setup(self)
	cockpit.visible = false
	_shelter()
	reset()

func reset() -> void:
	super()
	nozzle = 0.0
	nozzle_target = 0.0
	fuel = 1.0

func eye_local() -> Vector3: return GripenCockpit.PILOT_EYE

func toggle_nozzle() -> void:
	toast.emit("No hover in this one: the Gripen takes off from a runway (or a stretch of road)")

func key(code: int, pressed: bool) -> bool:
	if pressed and code == KEY_N:
		toggle_nozzle()
		return true
	return super(code, pressed)

# ---------- the airframe ----------
func _build_gripen() -> void:
	model = Node3D.new()
	add_child(model)
	var top := _mat(0x7f888f, 0.5, 0.15)
	var belly := _mat(0x9ea6ac, 0.5, 0.15)
	var radome := _mat(0x6a7278, 0.45, 0.1)
	var dark := _mat(0x3a3f44, 0.6)
	var black := _mat(0x121416, 0.5)
	var steel := _mat(0xa4a8ae, 0.3, 0.85)
	var white := _mat(0xe8e8e4, 0.5)
	var y0 := 2.0
	# the fuselage: a long, slim body, wider where the intakes join it. In three pieces: the middle
	# one, round the cockpit, is hidden from inside (the tub and the panel are the cockpit's own)
	_hull(model, [[8.0, y0 + 0.02, 0.02, 0.02], [7.3, y0 + 0.02, 0.28, 0.28], [6.3, y0, 0.45, 0.46], [5.8, y0, 0.52, 0.52]], top)
	var mid := _hull(model, [[5.8, y0, 0.52, 0.52], [5.2, y0, 0.58, 0.55], [4.0, y0, 0.62, 0.56], [2.6, y0, 0.82, 0.6]], top)
	hide_inside.append(mid)
	_hull(model, [[2.6, y0, 0.82, 0.6], [1.5, y0 + 0.03, 1.08, 0.7], [0.0, y0 + 0.05, 1.12, 0.76],
		[-2.0, y0 + 0.05, 1.05, 0.74], [-4.0, y0 + 0.05, 0.86, 0.68], [-5.6, y0 + 0.08, 0.62, 0.58], [-6.6, y0 + 0.08, 0.5, 0.5]], top)
	_hull(model, [[8.01, y0 + 0.02, 0.025, 0.025], [7.3, y0 + 0.02, 0.29, 0.29], [6.4, y0, 0.45, 0.46], [6.0, y0, 0.5, 0.505]], radome)
	# a lighter belly
	_box(model, Vector3(1.6, 0.1, 7.5), Vector3(0, y0 - 0.66, -1.2), belly)
	# the dorsal spine from the canopy to the fin
	_hull(model, [[2.7, y0 + 0.5, 0.05, 0.05], [2.0, y0 + 0.66, 0.36, 0.22], [-1.5, y0 + 0.72, 0.4, 0.26], [-4.8, y0 + 0.66, 0.3, 0.2], [-6.0, y0 + 0.55, 0.05, 0.05]], top)
	# the canopy: one piece, gold-tinted, with a frame at the front
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.45, 0.3, 0.38)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.04
	glass.metallic = 0.6
	var can := _hull(model, [[5.8, y0 + 0.56, 0.05, 0.05], [5.3, y0 + 0.72, 0.34, 0.24], [4.2, y0 + 0.88, 0.44, 0.38],
		[3.3, y0 + 0.83, 0.42, 0.33], [2.6, y0 + 0.66, 0.25, 0.14]], glass)
	hide_inside.append(can)
	canopy_mi = can
	for k in 7:
		var a := PI * (k + 0.5) / 7.0
		hide_inside.append(_box(model, Vector3(0.05, 0.1, 0.06), Vector3(-cos(a) * 0.36, y0 + 0.66 + sin(a) * 0.26, 5.3), dark, Vector3(0, 0, a - PI / 2)))
	# the pilot's helmet, seen from outside while you're in it
	helmet = Node3D.new()
	helmet.position = Vector3(0, y0 + 0.95, 4.25)
	model.add_child(helmet)
	var hm := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.15; sph.height = 0.32; sph.radial_segments = 10; sph.rings = 6
	hm.mesh = sph
	hm.material_override = _mat(0xd8d8d0, 0.5)
	helmet.add_child(hm)
	_box(helmet, Vector3(0.22, 0.08, 0.06), Vector3(0, 0.0, 0.13), _mat(0x3a2a10, 0.1, 0.6))
	helmet.visible = false
	# the intakes, either side under the canopy, and the splitter plates
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.5, 0.78, 2.9), Vector3(sx * 0.98, y0 - 0.08, 1.85), top)
		_box(model, Vector3(0.44, 0.7, 0.06), Vector3(sx * 1.0, y0 - 0.08, 3.3), black)
		_box(model, Vector3(0.04, 0.85, 0.9), Vector3(sx * 0.73, y0 - 0.06, 3.0), dark)
	# canards: all-moving, ahead of the wing, turning with the pitch
	for sx in [-1.0, 1.0]:
		var cn := Node3D.new()
		cn.position = Vector3(sx * 1.15, y0 + 0.28, 2.3)
		model.add_child(cn)
		canards.append(cn)
		var poly := [Vector2(0, 0.85), Vector2(sx * 1.95, -0.45), Vector2(sx * 1.95, -0.8), Vector2(0, -0.8)]
		_plate(cn, poly, 0.05, top)
	# the delta wing, with elevons along the trailing edge
	for sx in [-1.0, 1.0]:
		_plate(model, [Vector2(sx * 0.9, 1.0), Vector2(sx * 4.2, -3.55), Vector2(sx * 4.2, -4.0), Vector2(sx * 0.9, -4.75)], 0.09, top, Transform3D(Basis(), Vector3(0, y0 - 0.15, 0)))
		_plate(model, [Vector2(sx * 0.95, 0.9), Vector2(sx * 4.1, -3.5), Vector2(sx * 4.1, -3.9), Vector2(sx * 0.95, -4.7)], 0.02, belly, Transform3D(Basis(), Vector3(0, y0 - 0.2, 0)))
		for half in [0, 1]:
			var x0 := 0.95 if half == 0 else 2.6
			var x1 := 2.55 if half == 0 else 4.15
			var el := Node3D.new()
			var z0 := lerpf(-4.75, -4.0, (x0 - 0.9) / 3.3)
			el.position = Vector3(float(sx) * (x0 + x1) * 0.5, y0 - 0.15, z0 - 0.1)
			model.add_child(el)
			elevons.append([el, sx])
			var zt0 := lerpf(-4.75, -4.0, (x0 - 0.9) / 3.3) - el.position.z
			var zt1 := lerpf(-4.75, -4.0, (x1 - 0.9) / 3.3) - el.position.z
			var lx: float = sx * (x0 - x1) * 0.5
			_plate(el, [Vector2(lx, zt0), Vector2(-lx, zt1), Vector2(-lx, zt1 - 0.55), Vector2(lx, zt0 - 0.6)], 0.06, dark)
		# wingtip rails with IRIS-T, and a Meteor under the wing
		_box(model, Vector3(0.08, 0.12, 2.0), Vector3(sx * 4.25, y0 - 0.15, -3.4), dark)
		_missile(Vector3(sx * 4.25, y0 - 0.15, -2.4), 2.9, 0.064, white, dark)
		_box(model, Vector3(0.1, 0.3, 1.6), Vector3(sx * 2.5, y0 - 0.36, -2.2), dark)
		_missile(Vector3(sx * 2.5, y0 - 0.65, -1.3), 3.65, 0.09, white, dark)
		# the roundels: a blue disc with three yellow crowns, on top of the wing and the intakes
		_roundel(Vector3(sx * 3.0, y0 - 0.1, -3.1), Vector3.UP, 0.42)
		_roundel(Vector3(sx * 1.24, y0 + 0.05, 1.6), Vector3(sx, 0, 0), 0.26)
	# the fin, with the wing number
	_plate(model, [Vector2(0, -2.6), Vector2(2.9, -5.15), Vector2(2.9, -6.05), Vector2(0, -6.6)], 0.1, top,
		Transform3D(Basis(Vector3(0, 0, 1), PI / 2), Vector3(0, y0 + 0.62, 0)))
	_plate(model, [Vector2(0.15, -6.0), Vector2(2.75, -5.95), Vector2(2.75, -6.4), Vector2(0.15, -6.62)], 0.11, dark,
		Transform3D(Basis(Vector3(0, 0, 1), PI / 2), Vector3(0, y0 + 0.62, 0)))
	for sx in [-1.0, 1.0]:
		var num := Label3D.new()
		num.text = "39-271"
		num.font_size = 64
		num.pixel_size = 0.0075
		num.modulate = Color(0.2, 0.22, 0.25)
		num.position = Vector3(sx * 0.06, y0 + 1.55, -4.9)
		num.rotation.y = sx * PI / 2
		num.double_sided = false
		model.add_child(num)
		var nose := Label3D.new()
		nose.text = "271"
		nose.font_size = 64
		nose.pixel_size = 0.006
		nose.modulate = Color(0.25, 0.27, 0.3)
		nose.position = Vector3(sx * 0.62, y0 - 0.15, 5.6)
		nose.rotation.y = sx * PI / 2
		nose.double_sided = false
		model.add_child(nose)
	# the engine: an RM16 (F414) in the tail, its nozzle petals, the afterburner flame
	nozzle_n = Node3D.new()
	nozzle_n.position = Vector3(0, y0 + 0.08, -6.6)
	model.add_child(nozzle_n)
	_cyl(nozzle_n, 0.46, 0.4, 0.9, Vector3(0, 0, -0.45), _mat(0x4a4038, 0.4, 0.7), Vector3(-PI / 2, 0, 0))
	_cyl(nozzle_n, 0.36, 0.36, 0.05, Vector3(0, 0, -0.88), black, Vector3(-PI / 2, 0, 0))
	fan_doors = Node3D.new()
	model.add_child(fan_doors)
	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flame_mat.albedo_color = Color(1.0, 0.55, 0.2, 0.75)
	flame = _cyl(nozzle_n, 0.33, 0.06, 2.2, Vector3(0, 0, -1.95), flame_mat, Vector3(-PI / 2, 0, 0))
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.visible = false
	# a drop tank on the centreline, and the gun's port by the left intake
	_hull(model, [[1.4, y0 - 1.15, 0.03, 0.03], [0.6, y0 - 1.15, 0.28, 0.28], [-1.6, y0 - 1.15, 0.3, 0.3], [-2.8, y0 - 1.15, 0.03, 0.03]], belly)
	_box(model, Vector3(0.1, 0.35, 1.0), Vector3(0, y0 - 0.82, -0.6), dark)
	_box(model, Vector3(0.05, 0.08, 0.2), Vector3(-0.98, y0 - 0.38, 1.0), black)
	# the pitot probe
	_cyl(model, 0.02, 0.02, 0.8, Vector3(0, y0 + 0.02, 8.35), steel, Vector3(-PI / 2, 0, 0))
	# navigation lights: red to port (left, +x), green to starboard, white on the fin
	for spec in [[Vector3(4.25, y0 - 0.05, -2.2), Color(1, 0.15, 0.1)], [Vector3(-4.25, y0 - 0.05, -2.2), Color(0.1, 1, 0.3)], [Vector3(0, y0 + 3.5, -5.9), Color(1, 1, 1)]]:
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = spec[1]
		nav.append(_box(model, Vector3(0.08, 0.08, 0.08), spec[0], lm))
	# the vapour cone at the speed of sound
	var vm := StandardMaterial3D.new()
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.cull_mode = BaseMaterial3D.CULL_DISABLED
	vm.albedo_color = Color(1, 1, 1, 0.0)
	vapor = _cyl(model, 0.3, 3.0, 6.0, Vector3(0, y0 + 0.3, -0.4), vm, Vector3(-PI / 2, 0, 0))
	vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# landing gear: the nose leg under the cockpit, the mains folding into the fuselage
	for spec in [[Vector3(0, 0, 4.6), 0.26, 1.5], [Vector3(1.15, 0, -0.9), 0.34, 1.3], [Vector3(-1.15, 0, -0.9), 0.34, 1.3]]:
		var gn := Node3D.new()
		gn.position = spec[0]
		model.add_child(gn)
		gear_nodes.append(gn)
		var r: float = spec[1]
		var leg: float = spec[2]
		_box(gn, Vector3(0.12, leg, 0.12), Vector3(0, r + leg / 2, 0), steel)
		_box(gn, Vector3(0.22, 0.25, 0.3), Vector3(0, r + 0.15, 0), dark)
		_cyl(gn, r, r, 0.22, Vector3(0, r, 0), black, Vector3(0, 0, PI / 2))
	landing = SpotLight3D.new()
	landing.position = Vector3(0, 1.2, 4.7)
	landing.rotation = Vector3(-0.12, PI, 0)
	landing.spot_range = 180.0
	landing.spot_angle = 20.0
	landing.light_energy = 4.0
	landing.visible = false
	model.add_child(landing)

## A missile along +z from `at` (its nose forward), with cruciform fins.
func _missile(at: Vector3, length: float, r: float, body: Material, fin: Material) -> void:
	_cyl(model, r, r, length, at + Vector3(0, 0, -length * 0.5), body, Vector3(-PI / 2, 0, 0))
	_cyl(model, 0.005, r, length * 0.1, at + Vector3(0, 0, length * 0.05), body, Vector3(-PI / 2, 0, 0))
	for k in 4:
		var a := PI / 4 + k * PI / 2
		_box(model, Vector3(0.012, r * 3.2, length * 0.1), at + Vector3(cos(a) * r * 1.6, sin(a) * r * 1.6, -length * 0.92), fin, Vector3(0, 0, a + PI / 2))

## The Swedish roundel: a blue disc with three yellow crowns, on a surface facing `n`.
func _roundel(at: Vector3, n: Vector3, r: float) -> void:
	var holder := Node3D.new()
	holder.position = at
	model.add_child(holder)
	if n.y < 0.5: holder.basis = Basis(Vector3(0, 0, 1), -signf(n.x) * PI / 2)
	var blue := _mat(0x1d5ca8, 0.5)
	var gold := _mat(0xf2c418, 0.4)
	_cyl(holder, r, r, 0.012, Vector3(0, 0.0, 0), blue)
	for k in 3:
		var a := PI / 2 + k * TAU / 3.0
		var c := Vector3(cos(a) * r * 0.42, 0.008, -sin(a) * r * 0.42)
		_box(holder, Vector3(r * 0.36, 0.006, r * 0.14), c + Vector3(0, 0, r * 0.05), gold)
		for j in 3:
			_box(holder, Vector3(r * 0.07, 0.006, r * 0.13), c + Vector3((j - 1) * r * 0.13, 0, -r * 0.07), gold)

## The shelter it stands in: an arched hangar open to the taxiway, the wing's sign over the door.
func _shelter() -> void:
	shelter = Node3D.new()
	get_parent().add_child(shelter)
	shelter.global_transform = spawn
	var roof := _mat(0x6e7468, 0.8, 0.2)
	var conc := _mat(0x9a968c, 0.9)
	var R := 9.5
	var D := 24.0
	for k in 12:
		var a := PI * (k + 0.5) / 12.0
		_box(shelter, Vector3(2.55, 0.25, D), Vector3(cos(a) * R, sin(a) * R * 0.8, -2.0), roof, Vector3(0, 0, a - PI / 2))
	for k in 12:
		var a := PI * (k + 0.5) / 12.0
		_box(shelter, Vector3(2.55, 0.3, 0.4), Vector3(cos(a) * R, sin(a) * R * 0.8, D * 0.5 - 2.0), conc, Vector3(0, 0, a - PI / 2))
	_box(shelter, Vector3(2 * R, R * 0.8, 0.4), Vector3(0, R * 0.4, -D * 0.5 - 2.0), conc)
	_box(shelter, Vector3(2 * R - 1, 0.06, D), Vector3(0, 0.03, -2.0), _mat(0x6a6a66, 0.9))
	for z in range(-12, 18, 3):
		_box(shelter, Vector3(0.3, 0.07, 1.6), Vector3(0, 0.05, z), _mat(0xe8c020, 0.6))
	var sign := Label3D.new()
	sign.text = "FLYGVAPNET  ·  F 17"
	sign.font_size = 96
	sign.pixel_size = 0.014
	sign.modulate = Color(0.95, 0.85, 0.3)
	sign.outline_size = 10
	sign.outline_modulate = Color(0.08, 0.1, 0.14)
	sign.position = Vector3(0, R * 0.8 + 0.8, D * 0.5 - 1.6)
	shelter.add_child(sign)
	for c in shelter.find_children("*", "MeshInstance3D", true, false):
		City.vis(c as MeshInstance3D, 900.0)
	# its walls are solid: the arch's sides and the back
	var bp: Vector3 = spawn * Vector3(0, 0, -D * 0.5 - 2.0)
	col.add_circle(bp.x, bp.z, 1.0, spawn.origin.y - 1.0, spawn.origin.y + 7.0)
	for zz in [-12.0, -6.0, 0.0, 6.0]:
		for sx in [-1.0, 1.0]:
			var q: Vector3 = spawn * Vector3(sx * R, 0, zz)
			col.add_circle(q.x, q.z, 1.2, spawn.origin.y - 1.0, spawn.origin.y + 3.0)

# ---------- flying ----------
func fly(dt: float) -> void:
	super(dt)
	if dt > 0.0 and visible:
		var acc := (vel - _pv) / dt + Vector3(0, G, 0)
		gload = lerpf(gload, acc.dot(global_basis.y) / G, minf(1.0, dt * 6.0))
		_pv = vel
		if engine: fuel = maxf(0.0, fuel - dt * (0.00025 + 0.0011 * throttle + (0.004 if burner else 0.0)))

func _animate(dt: float) -> void:
	for gn in gear_nodes:
		(gn as Node3D).scale = Vector3(1, maxf(0.02, gear_pos), 1)
		(gn as Node3D).visible = gear_pos > 0.05
	flame.visible = burner or spool > 0.5
	flame.scale = Vector3(1.0 + 0.1 * ab_k, (0.8 + 0.4 * ab_k + 0.1 * sin(Time.get_ticks_msec() * 0.05)) if burner else 0.25, 1.0 + 0.1 * ab_k)
	flame.position.z = -0.88 - 1.1 * flame.scale.y
	flame_mat.albedo_color = Color(1.0, 0.5, 0.2, 0.5).lerp(Color(1.0, 0.75, 0.55, 0.6), ab_k * 0.5) if burner else Color(0.55, 0.65, 1.0, 0.15)
	# canards and elevons follow the body rates the stick asks for
	for cn in canards:
		(cn as Node3D).rotation.x = clampf(omega.x * 0.35, -0.45, 0.45)
	for e in elevons:
		(e[0] as Node3D).rotation.x = clampf(-omega.x * 0.3 + float(e[1]) * omega.z * 0.12, -0.45, 0.45)
	nozzle_n.scale = Vector3.ONE * (1.0 + 0.12 * ab_k)
	var mach := vel.length() / 340.0
	var va := clampf(1.0 - absf(mach - 1.0) / 0.06, 0.0, 1.0) * 0.45
	(vapor.material_override as StandardMaterial3D).albedo_color.a = va * (0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.03))
	vapor.visible = va > 0.01
	if mach > 1.0 and not _boom:
		_boom = true
		toast.emit("Mach 1. A sonic boom rolls over Småland.")
	elif mach < 0.95: _boom = false
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 1.2) < 0.1
	for k in nav.size(): (nav[k] as Node3D).visible = lights and (k < 2 or blink)
	landing.visible = lights and gear
	helmet.visible = occupied and not cockpit.visible
	cockpit.update(dt)
	synth.running = false
	synth.turbine = spool * (0.45 + 0.55 * clampf(throttle, 0.0, 1.0))
	synth.wind = minf(0.35, vel.length() / 250.0 * 0.35) + (0.14 if burner else 0.0)

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position + global_basis.y * 2.4
	if chase:
		var H := heading_yaw() + look
		var el := clampf(0.2 - pitch_in, -0.1, 1.4)
		var D := 21.0
		var c := Vector3(p.x - sin(H) * cos(el) * D, p.y + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 1.0)
		return Transform3D(Basis.looking_at(p - c, Vector3.UP), c)
	var eye := cockpit.global_transform * GripenCockpit.PILOT_EYE
	return Transform3D(cockpit.global_basis * Basis.from_euler(Vector3(pitch_in, look, 0), EULER_ORDER_YXZ), eye)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if not engine: return "JAS 39 Gripen: I (or Space) starts the engine. Space/Shift throttle, full = afterburner. Q/E steer the nosewheel, B brakes. V: cockpit."
	if spool < 0.95: return "Spooling up… %d%%" % int(spool * 100)
	if on_ground:
		return "%d km/h  ·  Space throttle (full: afterburner)  ·  hold S past 200 km/h to rotate  ·  Q/E nosewheel  ·  B brakes" % int(speed_kmh())
	return "%d km/h  ·  %.1f G  ·  W/S pitch · A/D roll · Q/E rudder · Space/Shift throttle · G gear" % [int(speed_kmh()), gload]

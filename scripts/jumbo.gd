class_name Jumbo
extends Node3D
## SE-LNA "Linnéa", a Boeing 747-400-like jumbo of Smålandsflyg, at Småland Airport (airport.gd).
##
## Four engines with spool-up lag, flaps (0-1-5-10-20-25-30) and slats, gear that retracts,
## spoilers (armed for landing, or as a speedbrake), thrust reversers, autobrake, nose-wheel steering.
## Air thins with height (thrust and lift with it), so it cruises fast and high.
##
## Flying it: the flight controls are fly-by-wire. With STAB on (the default), the stick asks for a
## pitch rate and a roll rate; let go and it holds the flight path and rolls the wings level. The
## autopilot (A/P) on the glareshield's mode control panel flies a selected heading (HDG SEL, at up to
## 25° of bank), climbs or descends to a selected altitude (at a selected vertical speed) and holds it
## (ALT HOLD), and the autothrottle (A/T) holds a selected speed. Set them by clicking the knobs, or
## from the keyboard (see hint()).
##
## Local axes as for the other aircraft: forward is +Z, +X is the left wing; the origin is on the
## ground under the main gear.

signal toast(text: String)
signal exit_requested
## A crash at speed: main sets off the explosion here (pos, how big, the paint).
signal exploded(pos: Vector3, size: float, tint: Color)

const MASS := 230000.0
const WING_S := 511.0
const RHO0 := 1.225
const ENG_T := 245000.0         # each of the four, sea level, static
const G := 9.8
const FLAPS := [0, 1, 5, 10, 20, 25, 30]
const CEIL := 13100.0
const VR := 72.0                # rotate, m/s (140 kt)
const FUSE_Y := 5.6             # fuselage centre over the ground with the gear down

var col: CityCollision
var synth: CarSynth
var spawn: Transform3D
var cockpit: JumboCockpit

var vel := Vector3.ZERO
var _wreck_t := 0.0                 # burning: back (reset) when it runs out
var on_ground := true
var occupied := false
var thr: Array[float] = [0.0, 0.0, 0.0, 0.0]     # thrust lever positions
var n1: Array[float] = [0.0, 0.0, 0.0, 0.0]      # fan speed 0..1.05
var running: Array[bool] = [false, false, false, false]
var reverse := false
var elev := 0.0
var ail := 0.0
var rud := 0.0
var flap_i := 0
var flap_pos := 0.0                 # 0..1 (30°)
var gear_down := true
var gear_pos := 1.0
var spoiler_arm := false
var speedbrake := 0.0               # lever 0..1 in the air
var spoilers := 0.0                 # what's actually up
var autobrake := 0                  # 0 OFF, 1, 2, 3, 4 MAX, 5 RTO
var brakes := false
var park_brake := true
var ground_pitch := 0.0
var aoa := 0.0
var yaw_rate := 0.0
var side_acc := 0.0
var fuel := 98000.0                 # kg

# fly-by-wire and the autopilot
var stab := true
var ap := false                     # A/P command
var at := false                     # autothrottle
var lat_mode := "HDG SEL"           # "HDG SEL", "HDG HOLD"
var vert_mode := "ALT HOLD"         # "V/S", "ALT HOLD", "ALT"
var sel_hdg := 94.0
var sel_alt := 3000.0               # feet
var sel_vs := 1800.0                # feet per minute
var sel_spd := 250.0                # knots (indicated)
var _gamma_hold := 0.0
var _alt_hold := 0.0
var _alt_hold_on := false
var _bank_hold := 0.0
var _crash_t := 0.0
var _bump_t := 0.0
var _touch_t := 0.0
var _ab_on := false

var body: Node3D
var gear_nodes: Array = []
var flap_nodes: Array = []
var spoiler_nodes: Array = []
var ail_nodes: Array = []
var elev_nodes: Array = []
var rud_node: Node3D
var fans: Array = []
var lights := {}
var landing_l: Array = []
var hide_inside: Array = []

# ---------- building ----------
func _mat(hex: int, rough := 0.4, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func _mi(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## A body of revolution along Z: [z, radius, y offset of the centre] stations, nose last.
func _lathe(st: Array, segs := 28, squash := 1.0) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in st.size() - 1:
		var a: Array = st[k]
		var b: Array = st[k + 1]
		for i in segs:
			var t0 := TAU * i / segs
			var t1 := TAU * (i + 1) / segs
			var p00 := Vector3(cos(t0) * a[1], a[2] + sin(t0) * a[1] * squash, a[0])
			var p01 := Vector3(cos(t1) * a[1], a[2] + sin(t1) * a[1] * squash, a[0])
			var p10 := Vector3(cos(t0) * b[1], b[2] + sin(t0) * b[1] * squash, b[0])
			var p11 := Vector3(cos(t1) * b[1], b[2] + sin(t1) * b[1] * squash, b[0])
			for v in [p00, p11, p01, p00, p10, p11]: s.add_vertex(v)
	s.generate_normals()
	return s.commit()

## A flat-ish lifting surface: root and tip chords (leading edge point, chord, thickness), both
## along -Z from the leading edge.
func _surface(root_le: Vector3, root_c: float, root_t: float, tip_le: Vector3, tip_c: float, tip_t: float, vertical := false) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.RIGHT if vertical else Vector3.UP
	var r := [root_le, root_le + Vector3(0, 0, -root_c * 0.3) + up * root_t * 0.5, root_le + Vector3(0, 0, -root_c), root_le + Vector3(0, 0, -root_c * 0.3) - up * root_t * 0.5]
	var t := [tip_le, tip_le + Vector3(0, 0, -tip_c * 0.3) + up * tip_t * 0.5, tip_le + Vector3(0, 0, -tip_c), tip_le + Vector3(0, 0, -tip_c * 0.3) - up * tip_t * 0.5]
	for k in 4:
		var a: Vector3 = r[k]
		var b: Vector3 = r[(k + 1) % 4]
		var c: Vector3 = t[(k + 1) % 4]
		var d: Vector3 = t[k]
		for v in [a, c, b, a, d, c]: s.add_vertex(v)
	for v in [r[0], r[2], r[1], r[0], r[3], r[2], t[0], t[1], t[2], t[0], t[2], t[3]]: s.add_vertex(v)
	s.generate_normals()
	var m := s.commit()
	return m

func setup(collision: CityCollision, at_xf: Transform3D) -> void:
	col = collision
	spawn = at_xf
	synth = CarSynth.new()
	add_child(synth)
	_build()
	cockpit = JumboCockpit.new()
	cockpit.position = Vector3(0, FUSE_Y + 2.35, 29.6)
	cockpit.rotation.y = PI
	body.add_child(cockpit)
	cockpit.setup(self)
	cockpit.visible = false
	# from the flight deck you see out, not the outside of the aircraft
	hide_inside.clear()
	for c in body.get_children():
		if c != cockpit and not (c is Light3D): hide_inside.append(c)
	reset()

func reset() -> void:
	global_transform = Planet.to_chart(spawn)
	vel = Vector3.ZERO
	on_ground = true
	gear_down = true; gear_pos = 1.0
	flap_i = 0; flap_pos = 0.0
	thr = [0.0, 0.0, 0.0, 0.0]
	park_brake = true; ground_pitch = 0.0; reverse = false
	ap = false; at = false; speedbrake = 0.0; spoilers = 0.0; spoiler_arm = false
	var p := global_position
	p.y = City.ground_y(p.x, p.z)
	global_position = p
	if cockpit: cockpit.shutdown()

func _build() -> void:
	body = Node3D.new()
	add_child(body)
	var white := _mat(0xf2f2ee, 0.35)
	var belly := _mat(0xc9ccd0, 0.4, 0.3)
	var blue := _mat(0x1f4f8f, 0.4)
	var yellow := _mat(0xf0c020, 0.4)
	var grey := _mat(0x8c9096, 0.4, 0.5)
	var dark := _mat(0x2a2c30, 0.6)
	var glass := _mat(0x141a22, 0.1, 0.4)
	var Y := FUSE_Y
	# the fuselage: tail cone up and back, the long barrel, the nose
	var fs := [[-35.0, 0.25, Y + 2.3], [-31.0, 1.2, Y + 1.7], [-26.0, 2.4, Y + 0.9], [-21.0, 3.1, Y + 0.2], [-16.0, 3.25, Y],
		[22.0, 3.25, Y], [26.0, 3.15, Y - 0.05], [29.5, 2.8, Y - 0.2], [32.0, 2.2, Y - 0.45], [34.0, 1.4, Y - 0.7], [35.3, 0.5, Y - 0.9], [35.7, 0.05, Y - 1.0]]
	var fuse := _mi(body, _lathe(fs, 32), white)
	hide_inside.append(fuse)
	# the upper deck hump, forward
	var hs := [[6.0, 0.3, Y + 2.6], [9.0, 1.6, Y + 2.3], [13.0, 2.2, Y + 2.0], [24.0, 2.25, Y + 2.0], [28.0, 2.1, Y + 1.85], [31.0, 1.6, Y + 1.5], [33.0, 0.9, Y + 1.0], [34.0, 0.2, Y + 0.6]]
	var hump := _mi(body, _lathe(hs, 24, 0.85), white)
	hide_inside.append(hump)
	# cheatline and belly
	var stripe := BoxMesh.new()
	stripe.size = Vector3(6.56, 0.55, 46.0)
	_mi(body, stripe, blue, Vector3(0, Y - 0.6, 3.0))
	var stripe2 := BoxMesh.new()
	stripe2.size = Vector3(6.58, 0.16, 46.0)
	_mi(body, stripe2, yellow, Vector3(0, Y - 0.2, 3.0))
	var bel := BoxMesh.new()
	bel.size = Vector3(4.6, 0.5, 30.0)
	_mi(body, bel, belly, Vector3(0, Y - 3.05, 2.0))
	# windows: a row each side, the upper deck's, the flight deck's
	var wm := BoxMesh.new()
	wm.size = Vector3(6.54, 0.32, 0.22)
	var z := -18.0
	while z < 24.0:
		_mi(body, wm, glass, Vector3(0, Y + 0.65, z))
		z += 1.05
	var wu := BoxMesh.new()
	wu.size = Vector3(4.3, 0.28, 0.2)
	z = 14.0
	while z < 27.0:
		_mi(body, wu, glass, Vector3(0, Y + 2.85, z))
		z += 1.05
	for sx in [-1.0, 1.0]:
		var fw := BoxMesh.new()
		fw.size = Vector3(0.9, 0.55, 0.1)
		_mi(body, fw, glass, Vector3(sx * 0.6, Y + 2.62, 31.6), Vector3(-0.75, sx * 0.35, 0))
		_mi(body, fw, glass, Vector3(sx * 1.25, Y + 2.5, 31.0), Vector3(-0.5, sx * 0.9, 0))
	# name and livery
	for sx in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "SMÅLANDSFLYG"
		l.font_size = 160
		l.pixel_size = 0.012
		l.modulate = City.hexc(0x1f4f8f)
		l.outline_size = 0
		l.position = Vector3(sx * 2.27, Y + 3.05, 18.0)
		l.rotation.y = PI / 2 * sx
		body.add_child(l)
		hide_inside.append(l)
		var r := Label3D.new()
		r.text = "SE-LNA  Linnéa"
		r.font_size = 64
		r.pixel_size = 0.012
		r.modulate = City.hexc(0x202020)
		r.outline_size = 0
		r.position = Vector3(sx * 3.3, Y + 1.25, -14.0)
		r.rotation.y = PI / 2 * sx
		body.add_child(r)
	# the wings: low, swept 37°, with dihedral
	for sx in [-1.0, 1.0]:
		var w := _surface(Vector3(sx * 2.6, Y - 2.0, 6.0), 14.0, 1.6, Vector3(sx * 32.0, Y + 0.9, -14.5), 3.8, 0.35)
		_mi(body, w, white)
		# the trailing edge: flaps (inboard, outboard), ailerons, spoilers on top
		for f in [[4.0, 12.0], [13.5, 22.0]]:
			var x0: float = f[0]
			var x1: float = f[1]
			var le0 := _wing_te(x0)
			var le1 := _wing_te(x1)
			var hn := Node3D.new()
			hn.position = Vector3(sx * x0, le0.y, le0.z)
			body.add_child(hn)
			var fm := _surface(Vector3.ZERO, 2.4, 0.25, Vector3(sx * (x1 - x0), le1.y - le0.y, le1.z - le0.z), 1.8, 0.2)
			_mi(hn, fm, belly)
			flap_nodes.append([hn, (le1 - le0)])
			var sn := Node3D.new()
			sn.position = Vector3(sx * x0, le0.y + 0.3, le0.z + 2.0)
			body.add_child(sn)
			var sm := BoxMesh.new()
			sm.size = Vector3(x1 - x0, 0.06, 1.6)
			_mi(sn, sm, grey, Vector3(sx * (x1 - x0) * 0.5, 0, -0.8))
			spoiler_nodes.append(sn)
		var an := Node3D.new()
		var ae := _wing_te(23.0)
		an.position = Vector3(sx * 23.0, ae.y, ae.z)
		body.add_child(an)
		var am := BoxMesh.new()
		am.size = Vector3(6.0, 0.18, 1.4)
		_mi(an, am, belly, Vector3(sx * 3.0, 0, -0.7))
		ail_nodes.append([an, sx])
		# the four engines, on pylons ahead of the wing
		for ex in [11.5, 20.5]:
			var le := _wing_le(ex)
			var c := Vector3(sx * ex, le.y - 2.2, le.z + 2.2)
			var nac := _lathe([[-3.2, 0.7, 0.0], [-1.5, 1.25, 0.0], [1.6, 1.45, 0.0], [3.0, 1.38, 0.0], [3.2, 1.2, 0.0]], 22)
			_mi(body, nac, grey, c)
			var inlet := CylinderMesh.new()
			inlet.top_radius = 1.2; inlet.bottom_radius = 1.2; inlet.height = 0.2
			_mi(body, inlet, dark, c + Vector3(0, 0, 3.15), Vector3(PI / 2, 0, 0))
			var fan := Node3D.new()
			fan.position = c + Vector3(0, 0, 3.0)
			body.add_child(fan)
			var blade := BoxMesh.new()
			blade.size = Vector3(0.18, 2.2, 0.04)
			for k in 4: _mi(fan, blade, grey, Vector3.ZERO, Vector3(0, 0, k * PI / 4))
			var spin := CylinderMesh.new()
			spin.top_radius = 0.05; spin.bottom_radius = 0.35; spin.height = 0.7
			_mi(fan, spin, white, Vector3(0, 0, 0.3), Vector3(PI / 2, 0, 0))
			fans.append(fan)
			var py := BoxMesh.new()
			py.size = Vector3(0.45, 1.6, 5.0)
			_mi(body, py, white, Vector3(sx * ex, le.y - 1.1, le.z - 0.2))
	# the tail: fin (with the livery), rudder, stabilisers and elevators
	var fin := _surface(Vector3(0, Y + 2.5, -22.5), 11.0, 0.9, Vector3(0, Y + 19.5, -33.0), 4.2, 0.3, true)
	_mi(body, fin, blue)
	var fl := Label3D.new()
	fl.text = "S"
	fl.font_size = 200
	fl.pixel_size = 0.03
	fl.modulate = City.hexc(0xf0c020)
	fl.outline_size = 0
	for sx in [-1.0, 1.0]:
		var f2 := fl.duplicate() as Label3D
		f2.position = Vector3(sx * 0.5, Y + 11.5, -29.0)
		f2.rotation.y = PI / 2 * sx
		body.add_child(f2)
	rud_node = Node3D.new()
	rud_node.position = Vector3(0, Y + 2.8, -32.6)
	body.add_child(rud_node)
	var rm := BoxMesh.new()
	rm.size = Vector3(0.35, 15.0, 2.2)
	_mi(rud_node, rm, blue, Vector3(0, 7.5, -1.1), Vector3(-0.38, 0, 0))
	for sx in [-1.0, 1.0]:
		var hst := _surface(Vector3(sx * 1.0, Y + 1.4, -27.0), 7.0, 0.6, Vector3(sx * 11.0, Y + 2.4, -33.5), 2.6, 0.2)
		_mi(body, hst, white)
		var en := Node3D.new()
		en.position = Vector3(sx * 1.4, Y + 1.5, -33.2)
		body.add_child(en)
		var em := BoxMesh.new()
		em.size = Vector3(8.0, 0.16, 1.6)
		_mi(en, em, belly, Vector3(sx * 4.6, 0.4, -0.2))
		elev_nodes.append(en)
	# landing gear: the nose gear and four main bogies, each folding up into the belly
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.62; tyre.bottom_radius = 0.62; tyre.height = 0.5; tyre.radial_segments = 14
	var strut := BoxMesh.new()
	strut.size = Vector3(0.35, 3.0, 0.35)
	for gp in [[0.0, 26.0, 0.5], [2.0, 1.5, 1.0], [-2.0, 1.5, 1.0], [5.4, -1.5, 1.0], [-5.4, -1.5, 1.0]]:
		var gn := Node3D.new()
		gn.position = Vector3(gp[0], 0, gp[1])
		body.add_child(gn)
		_mi(gn, strut, grey, Vector3(0, 2.1, 0))
		var pairs: Array = [[0.0]] if gp[2] < 1.0 else [[1.2], [-1.2]]
		for pz in pairs:
			for wx in [-0.45, 0.45]:
				_mi(gn, tyre, dark, Vector3(wx, 0.62, pz[0]), Vector3(0, 0, PI / 2))
		gear_nodes.append(gn)
	# lights
	lights.nav_l = _lamp(Vector3(32.2, Y + 0.95, -15.0), 0xff2020)     # +X is the left wing: red
	lights.nav_r = _lamp(Vector3(-32.2, Y + 0.95, -15.0), 0x20ff40)
	lights.tail = _lamp(Vector3(0, Y + 2.3, -35.2), 0xffffff)
	lights.beacon = _lamp(Vector3(0, Y + 3.45, 0.0), 0xff2a10)
	lights.beacon2 = _lamp(Vector3(0, Y - 3.3, 4.0), 0xff2a10)
	lights.strobe_l = _lamp(Vector3(32.3, Y + 0.95, -15.6), 0xffffff)
	lights.strobe_r = _lamp(Vector3(-32.3, Y + 0.95, -15.6), 0xffffff)
	lights.logo = _lamp(Vector3(0, Y + 3.5, -24.0), 0xfff0c0)
	for sx in [-1.0, 1.0]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(sx * 4.0, Y - 2.0, 8.0)
		sl.rotation = Vector3(-0.05, PI, 0)
		sl.spot_range = 600.0
		sl.spot_angle = 14.0
		sl.light_energy = 6.0
		sl.light_color = Color(1.0, 0.96, 0.88)
		sl.visible = false
		body.add_child(sl)
		landing_l.append(sl)

func _wing_le(x: float) -> Vector3:
	var t := clampf((x - 2.6) / (32.0 - 2.6), 0.0, 1.0)
	return Vector3(x, lerpf(FUSE_Y - 2.0, FUSE_Y + 0.9, t), lerpf(6.0, -14.5, t))

func _wing_te(x: float) -> Vector3:
	var t := clampf((x - 2.6) / (32.0 - 2.6), 0.0, 1.0)
	var le := _wing_le(x)
	return le + Vector3(0, 0, -lerpf(14.0, 3.8, t))

func _lamp(pos: Vector3, hex: int) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 0.22; s.height = 0.44; s.radial_segments = 8; s.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = City.hexc(hex)
	var mi := _mi(body, s, m, pos)
	mi.visible = false
	return mi

# ---------- the interface the other aircraft share ----------
func near(p: Vector3, r := 6.0) -> bool:
	# the door: forward, left side, up the airstairs
	var door := global_transform * Vector3(3.4, 0, 24.0)
	return Vector2(p.x - door.x, p.z - door.z).length() < r and absf(p.y - global_position.y) < 4

func heading_yaw() -> float:
	var f := global_basis.z
	return atan2(f.x, f.z)

func enter() -> void:
	occupied = true
	synth.active = true

func leave() -> bool:
	if not on_ground or vel.length() > 1.0:
		toast.emit("Stop the aircraft first")
		return false
	occupied = false
	synth.active = false
	return true

func exit_point() -> Vector3:
	return global_transform * Vector3(6.0, 0, 24.0)

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	for e in hide_inside:
		e.visible = not on
	cockpit.visible = on
	cockpit.active_view = on
	if cam: cockpit.cam = cam

func planet_move(D: Transform3D) -> void:
	global_transform = D * global_transform
	vel = D.basis * vel

func altitude_ft() -> float: return maxf(0.0, _alt_m()) * 3.281
func planet_alt() -> float:
	return (Planet.Xi * global_position).distance_to(Planet.surface(Planet.Xi * global_position)[0]) if Planet.far else global_position.y
func rho() -> float: return RHO0 * exp(-maxf(0.0, _alt_m()) / 8500.0)
func _alt_m() -> float: return planet_alt() if Planet.far else global_position.y
func ias_kt() -> float: return vel.length() * sqrt(rho() / RHO0) * 1.944
func hdg() -> float:
	var f := global_basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)
func track() -> float:
	if Vector2(vel.x, vel.z).length() < 2.0: return hdg()
	return fposmod(rad_to_deg(atan2(vel.x, -vel.z)), 360.0)
func vs_fpm() -> float: return vel.y * 196.85
func any_running() -> bool: return running[0] or running[1] or running[2] or running[3]

func key(code: int, pressed: bool) -> bool:
	if not pressed: return code in [KEY_Q, KEY_E, KEY_B]
	var shift := Input.is_key_pressed(KEY_SHIFT)
	match code:
		KEY_I: cockpit.quick()
		KEY_P: cockpit.press("PARK", 1)
		KEY_G: cockpit.press("GEAR", 1)
		KEY_BRACKETRIGHT: cockpit.press("FLAPS", 1)
		KEY_BRACKETLEFT: cockpit.press("FLAPS", -1)
		KEY_Z: cockpit.press("AP", 1)
		KEY_T: cockpit.press("AT", 1)
		KEY_H: cockpit.press("HDG_SYNC", 1)
		KEY_J: cockpit.press("ALT_SYNC", 1)
		KEY_MINUS: cockpit.press("HDG", -10 if shift else -1)
		KEY_EQUAL: cockpit.press("HDG", 10 if shift else 1)
		KEY_PAGEUP: cockpit.press("ALT", 10)
		KEY_PAGEDOWN: cockpit.press("ALT", -10)
		KEY_HOME: cockpit.press("SPD", 10)
		KEY_END: cockpit.press("SPD", -10)
		KEY_R: cockpit.press("REV", 1)
		KEY_K: cockpit.press("SPDBRK", 1)
		KEY_O: cockpit.press("AUTOBRAKE", 1)
		KEY_L: cockpit.press("LAND", 1)
		KEY_Y: cockpit.press("STAB", 1)
		_: return code in [KEY_Q, KEY_E, KEY_B]
	return true

# ---------- flight ----------
func _bank() -> float: return asin(clampf(global_basis.x.y, -1, 1))
func _nose() -> float: return asin(clampf(global_basis.z.y, -1, 1))

## The bot (tests): set inputs directly.
var bot := {}
var dbg := ""

func fly(dt: float) -> void:
	if _wreck_t > 0.0:
		_wreck_t -= dt
		if _wreck_t <= 0.0:
			visible = true
			reset()
		return
	var ein := 0.0
	var ain := 0.0
	var rin := 0.0
	if not bot.is_empty():
		ein = bot.get("e", 0.0); ain = bot.get("a", 0.0); rin = bot.get("r", 0.0)
		brakes = bot.get("b", false)
		if bot.has("t"):
			for k in 4: thr[k] = bot.t
	elif occupied:
		ein = Input.get_axis("back", "forward")
		ain = Input.get_axis("left", "right")
		if Input.is_physical_key_pressed(KEY_E): rin += 1
		if Input.is_physical_key_pressed(KEY_Q): rin -= 1
		var up := 1.0 if Input.is_action_pressed("jump") else 0.0
		var dn := 1.0 if Input.is_action_pressed("run") else 0.0
		if up - dn != 0.0:
			if at:
				at = false
				toast.emit("Autothrottle off")
			for k in 4: thr[k] = clampf(thr[k] + (up - dn) * 0.35 * dt, 0.0, 1.0)
		brakes = Input.is_physical_key_pressed(KEY_B)
	else:
		brakes = false
	# touching the stick takes the autopilot off, as it would
	if not ap or on_ground: _alt_hold_on = _alt_hold_on and not on_ground
	if ap: _alt_hold_on = false
	if ap and (absf(ein) > 0.5 or absf(ain) > 0.5):
		ap = false
		toast.emit("Autopilot disconnect")
		synth.play("clunk")
	elev = move_toward(elev, ein, dt * 3.0)
	ail = move_toward(ail, ain, dt * 3.0)
	rud = move_toward(rud, rin, dt * 3.0)
	flap_pos = move_toward(flap_pos, FLAPS[flap_i] / 30.0, dt * 0.06)
	gear_pos = move_toward(gear_pos, 1.0 if gear_down else 0.0, dt * 0.12)
	_crash_t -= dt
	_bump_t -= dt
	cockpit.update(dt)
	_autothrottle(dt)
	# engines: fan speed follows the lever, slowly; reverse only on the ground
	var thrust := 0.0
	var r := rho() / RHO0
	var v := vel.length()
	for k in 4:
		var want: float = (0.22 + 0.8 * thr[k]) if running[k] else 0.0
		n1[k] = move_toward(n1[k], want, dt * (0.09 if want > n1[k] else 0.12))
		var tk: float = ENG_T * clampf((n1[k] - 0.2) / 0.82, 0.0, 1.0) * pow(r, 0.75) * maxf(0.0, 1.0 - v / 420.0)
		thrust += tk
		fans[k].rotation.z += n1[k] * 40.0 * dt
		if running[k]: fuel = maxf(0.0, fuel - (0.3 + 2.4 * n1[k]) * dt)
	if reverse and on_ground: thrust = -thrust * 0.45
	# spoilers: armed, they come up on touchdown; in the air the speedbrake lever
	var want_sp := speedbrake * 0.6 if not on_ground else (1.0 if (spoiler_arm or speedbrake > 0.0) and _touch_t > 0.4 else 0.0)
	spoilers = move_toward(spoilers, want_sp, dt * 1.5)
	var b := global_basis
	var pos := global_position
	var vl := Vector3(vel.dot(b.x), vel.dot(b.y), vel.dot(b.z))
	var q := 0.5 * rho() * v * v
	var gy := City.ground_y(pos.x, pos.z)
	if on_ground:
		_touch_t += dt
		_ground(dt, b, pos, gy, thrust, q)
	else:
		_touch_t = 0.0
		_air(dt, b, pos, gy, thrust, q, vl, v)
	_animate(dt)

func _cl(a: float) -> float:
	return 0.28 + 0.75 * flap_pos + 5.0 * a - 0.5 * spoilers

func _ground(dt: float, b: Basis, pos: Vector3, gy: float, thrust: float, q: float) -> void:
	var yaw := heading_yaw()
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := vel.dot(f)
	var cl := _cl(ground_pitch)
	var lift := q * WING_S * cl
	var drag := q * WING_S * (0.022 + 0.06 * flap_pos + 0.02 * gear_pos + 0.04 * spoilers + 0.045 * cl * cl)
	var load := maxf(0.0, MASS * G - lift)
	var resist := drag + 0.015 * load
	# brakes: the pedals, the parking brake, or the autobrake once it's down and the levers are back
	var dec := 0.0
	if brakes: dec = 4.2
	elif park_brake: dec = 4.0
	elif autobrake > 0 and autobrake < 5 and _touch_t > 1.0 and _levers() < 0.1 and s > 5.0:
		dec = [0.0, 1.6, 2.4, 3.2, 4.2][autobrake]
		if not _ab_on: _ab_on = true
	elif autobrake == 5 and _levers() < 0.05 and s > 20.0 and _touch_t > 2.0:
		dec = 3.4       # rejected take-off
	var a := thrust / MASS - signf(s) * minf(absf(s) / dt, resist / MASS + dec)
	if absf(s) < 0.05 and absf(thrust) < resist + dec * MASS: a = -s / dt
	s += a * dt
	# nose-wheel steering: the rudder pedals, and the tiller (A/D) while slow
	var steer := clampf(rud + (ail if s < 25.0 else 0.0), -1.0, 1.0)
	var R := maxf(32.0, s * s / 2.5)
	var yr := -steer * s / R
	yaw += yr * dt
	# rotate when pulling back with flying speed; the tail meets the runway past 11°
	var want := clampf(-elev, 0.0, 1.0) * 0.21 if s > VR - 6.0 else 0.0
	ground_pitch = move_toward(ground_pitch, want, dt * 0.05)
	if ground_pitch > 0.19 and _bump_t <= 0:
		toast.emit("Tail strike!")
		_bump_t = 3.0
	f = Vector3(sin(yaw), 0, cos(yaw))
	var np := pos + f * s * dt
	np.y = gy
	if _blocked(np, Basis(Vector3.UP, yaw)):
		if absf(s) > 5.0: _crash("Collision on the ground!"); return
		s = 0.0
		np = pos
		if _bump_t <= 0: toast.emit("Bump"); _bump_t = 1.0
	if gy < Planet.SEA - 0.8 and not Planet.far and not City.in_world(np.x, np.z, 0.0):
		_crash("Into the water!")
		return
	vel = f * s
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -ground_pitch), np)
	aoa = ground_pitch
	yaw_rate = yr
	side_acc = 0.0
	if lift > MASS * G and s > VR - 5.0:
		on_ground = false
		vel = f * s + Vector3.UP * 0.8
		global_position.y += 0.05
		_gamma_hold = 0.05
		_bank_hold = 0.0
		autobrake = 0 if autobrake == 5 else autobrake

func _levers() -> float:
	return (thr[0] + thr[1] + thr[2] + thr[3]) / 4.0

func _air(dt: float, b: Basis, pos: Vector3, gy: float, thrust: float, q: float, vl: Vector3, v: float) -> void:
	aoa = atan2(-vl.y, maxf(vl.z, 0.5))
	var stall_a := 0.26 + 0.06 * flap_pos
	var cl := _cl(aoa)
	if aoa > stall_a: cl = _cl(stall_a) * maxf(0.4, 1.0 - (aoa - stall_a) * 4.0)
	var vdir := vel.normalized() if v > 0.1 else b.z
	var lift_dir := vel.cross(b.x).normalized() if v > 0.1 else b.y
	# drag: profile, flaps, gear, spoilers, induced, and the rise as it nears Mach 0.9
	var mach_drag := 0.03 * smoothstep(250.0, 290.0, v)
	var cd := 0.019 + 0.06 * flap_pos + 0.022 * gear_pos + 0.05 * spoilers + 0.042 * cl * cl + mach_drag
	var force := lift_dir * q * WING_S * cl
	force -= vdir * q * WING_S * cd
	force += b.z * thrust
	force -= b.x * vl.x * 9000.0
	force += Vector3.DOWN * MASS * G
	vel += force / MASS * dt
	var fct := clampf(v / 60.0, 0.0, 1.2)
	var bank := _bank()
	var gamma := asin(clampf(vel.y / maxf(v, 1.0), -1, 1))
	var stalled := aoa > stall_a
	var pr := 0.0       # pitch rate: + is nose down (as the other aircraft)
	var rr := 0.0       # roll rate: + rolls right
	if ap:
		# the autopilot: roll to the bank the heading needs, pitch to the flight path the vertical mode needs
		var err := wrapf(sel_hdg - track(), -180.0, 180.0) if lat_mode == "HDG SEL" else 0.0
		var want_bank := clampf(err * 1.2, -25.0, 25.0) * PI / 180.0
		rr = clampf((want_bank - bank) * 1.2, -0.1, 0.1)
		var alt := _alt_m() * 3.281
		var vs_t := 0.0
		var d_alt := sel_alt - alt
		if absf(d_alt) < 40.0: vert_mode = "ALT HOLD"
		elif vert_mode == "ALT HOLD" and absf(d_alt) > 200.0: vert_mode = "V/S"
		if vert_mode == "ALT HOLD": vs_t = clampf(d_alt * 0.6, -600.0, 600.0)        # fpm
		else:
			# V/S: hold the selected rate; ease into the selected altitude over the last part
			vs_t = signf(d_alt) * absf(sel_vs)
			var cap := absf(sel_vs) * 0.25
			if absf(d_alt) < cap: vs_t *= maxf(0.15, absf(d_alt) / cap)
		var g_t := asin(clampf(vs_t / 196.85 / maxf(v, 1.0), -0.25, 0.25))
		pr = -clampf((g_t - gamma) * 1.4, -0.05, 0.05) * cos(bank)
		# keep the nose up in the turn
		pr -= absf(sin(bank)) * 0.012
	elif stab:
		# fly-by-wire: the stick asks for a pitch rate; let go and it levels off and holds the
		# altitude it was at (a little past it, as it rounds out), and rolls the wings level
		if absf(elev) > 0.05:
			pr = elev * 0.09
			_alt_hold_on = false
		else:
			if not _alt_hold_on:
				_alt_hold = _alt_m() + vel.y * 2.5
				_gamma_hold = clampf(gamma, -0.08, 0.0)
				_alt_hold_on = true
			var vs_t := clampf((_alt_hold - _alt_m()) * 0.25, -10.0, 10.0)
			var g_t := asin(clampf(vs_t / maxf(v, 1.0), -0.2, 0.2))
			# on final (gear down, landing flaps, low): keep coming down the path you were on
			if gear_down and flap_i >= 5 and altitude() < 300.0: g_t = _gamma_hold
			pr = -clampf((g_t - gamma) * 1.2, -0.05, 0.05) * cos(bank) - absf(sin(bank)) * 0.012
		if absf(ail) > 0.05:
			rr = ail * 0.22
		else:
			# let go: it rolls the wings level, gently
			rr = clampf(-bank * 0.8, -0.09, 0.09)
	else:
		# direct law: it trims itself for level flight at the speed it's doing, nothing more
		var cl_lvl := (MASS * G * cos(gamma) - thrust * sin(gamma + aoa)) / maxf(q * WING_S, 1.0) * (1.0 - 4.0 * gamma)
		var a_trim := clampf((cl_lvl - 0.28 - 0.75 * flap_pos + 0.5 * spoilers) / 5.0, -0.2, 0.2)
		pr = (elev * 0.12 + (aoa - a_trim) * 1.2) * fct
		rr = (ail * 0.3 - bank * 0.06) * fct
	# protection: no deep stalls, no over-banking
	if aoa > stall_a - 0.03: pr = maxf(pr, 0.04 + (aoa - stall_a + 0.03) * 2.0)
	if stalled: pr += 0.08
	if absf(bank) > 0.6 and signf(rr) == signf(bank): rr *= 0.3
	pr *= fct; rr *= fct
	var beta := atan2(vl.x, maxf(vl.z, 0.5))
	var yr := (-rud * 0.12 + beta * 2.0) * fct
	var nb := b * Basis(Vector3.RIGHT, pr * dt) * Basis(Vector3.BACK, rr * dt) * Basis(Vector3.UP, yr * dt)
	yaw_rate = yr
	side_acc = -vl.x * 9000.0 / MASS
	var np := pos + vel * dt
	var top := CEIL
	if np.y > top and not Planet.far:
		np.y = top; vel.y = minf(vel.y, 0.0)
	if _blocked(np, nb):
		_crash("Collision!")
		return
	var gnew := City.ground_y(np.x, np.z)
	if np.y <= gnew + 0.02:
		if gnew < Planet.SEA - 0.5:
			_crash("Ditched in the sea!")
			return
		var nose := asin(clampf(nb.z.y, -1, 1))
		var bk := asin(clampf(nb.x.y, -1, 1))
		if gear_pos < 0.95:
			_crash("Landed with the gear up!")
			return
		if vel.y < -5.0 or absf(bk) > 0.15 or nose < -0.03:
			_crash("Crashed on landing!")
			return
		toast.emit("Firm landing" if vel.y < -2.8 else ("Butter!" if vel.y > -1.0 else "Touchdown"))
		on_ground = true
		_touch_t = 0.0
		_ab_on = false
		ground_pitch = clampf(nose, 0.0, 0.18)
		var yaw := atan2(nb.z.x, nb.z.z)
		var f := Vector3(sin(yaw), 0, cos(yaw))
		vel = f * maxf(0.0, vel.dot(f))
		np.y = gnew
		ap = false
		global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -ground_pitch), np)
		return
	global_transform = Transform3D(nb.orthonormalized(), np)

## The autothrottle: hold the selected speed with all four levers together.
func _autothrottle(dt: float) -> void:
	if not at: return
	if on_ground and vel.length() < 30.0:
		return
	var err := sel_spd - ias_kt()
	var want := clampf(_levers() + err * 0.004 * dt * 10.0, 0.0, 1.0)
	for k in 4: thr[k] = move_toward(thr[k], want, dt * 0.15)

func _animate(dt: float) -> void:
	for fnn in flap_nodes:
		var hn: Node3D = fnn[0]
		var ax: Vector3 = (fnn[1] as Vector3).normalized()
		hn.transform.basis = Basis(ax, -flap_pos * 0.55 * signf(ax.x))
		hn.position = hn.position     # (pivot stays at the trailing edge)
	for sn in spoiler_nodes: (sn as Node3D).rotation.x = -spoilers * 0.9
	for an in ail_nodes: (an[0] as Node3D).rotation.x = -ail * 0.3 * an[1]
	for en in elev_nodes: (en as Node3D).rotation.x = elev * 0.3
	rud_node.rotation.y = -rud * 0.4
	var gv := gear_pos > 0.02
	for gn in gear_nodes:
		(gn as Node3D).visible = gv
		(gn as Node3D).position.y = (1.0 - gear_pos) * 3.0
	var t := Time.get_ticks_msec() / 1000.0
	var pw := cockpit.battery
	lights.nav_l.visible = pw and cockpit.sw.NAV
	lights.nav_r.visible = lights.nav_l.visible
	lights.tail.visible = lights.nav_l.visible
	lights.beacon.visible = pw and cockpit.sw.BEACON and fmod(t, 1.1) < 0.2
	lights.beacon2.visible = pw and cockpit.sw.BEACON and fmod(t + 0.5, 1.1) < 0.2
	lights.strobe_l.visible = pw and cockpit.sw.STROBE and fmod(t, 1.3) < 0.06
	lights.strobe_r.visible = lights.strobe_l.visible
	lights.logo.visible = pw and cockpit.sw.LOGO
	for l in landing_l: (l as Light3D).visible = pw and cockpit.sw.LAND
	var spool := (n1[0] + n1[1] + n1[2] + n1[3]) / 4.0
	synth.running = false
	synth.turbine = spool
	synth.wind = minf(0.35, vel.length() / 250.0 * 0.3)
	synth.stall = (not on_ground) and aoa > 0.24 + 0.06 * flap_pos and pw

func _blocked(p: Vector3, b: Basis) -> bool:
	for o in [Vector3(0, FUSE_Y - 1.0, 35.0), Vector3(31.0, FUSE_Y + 0.8, -15.0), Vector3(-31.0, FUSE_Y + 0.8, -15.0), Vector3(0, FUSE_Y + 15.0, -32.0), Vector3(0, FUSE_Y - 2.5, 0.0)]:
		var w: Vector3 = p + b * o
		if col.hits(w.x, w.z, w.y - 0.6, 0.3):
			return true
	return false

func _crash(msg: String) -> void:
	if _crash_t > 0: return
	_crash_t = 2.0
	if vel.length() > 35.0 or vel.y < -12.0:
		_kaboom(msg)
		return
	toast.emit(msg + " Linnéa has been towed back to her stand.")
	synth.play("clunk")
	reset()

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position + global_basis.y * (FUSE_Y + 2.0)
	if chase:
		var H := heading_yaw() + look
		var el := clampf(0.2 - pitch_in, -0.1, 1.4)
		var D := 95.0
		var c := Vector3(p.x - sin(H) * cos(el) * D, p.y + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 1.5)
		return Transform3D(Basis.looking_at(p - c, Vector3.UP), c)
	var eye := cockpit.position + Vector3(-JumboCockpit.EYE.x, JumboCockpit.EYE.y, -JumboCockpit.EYE.z)
	return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in, PI + look, 0), EULER_ORDER_YXZ), global_transform * eye)

func speed_kmh() -> float: return vel.length() * 3.6
func altitude() -> float: return _alt_m() - City.ground_y(global_position.x, global_position.z)

func hint() -> String:
	if cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  left click / right click"
	if not any_running():
		return "I: quick start. Or by hand: BATTERY on, APU start, then each engine's START switch and its FUEL CONTROL to RUN. V: flight deck."
	if on_ground and park_brake: return "P releases the parking brake. Space/Shift thrust, Q/E or A/D steer, B brakes. ] flaps 10 or 20 for take-off."
	if on_ground: return "Full thrust (Space), rotate (S) at 140 kt and keep pulling gently to climb; let go and STAB levels off. G gear up."
	if synth.stall: return "STALL! Nose down and add thrust."
	var ap_s := "A/P %s · %s %03d° · %s %d ft" % ["ON" if ap else "off", lat_mode, int(sel_hdg), vert_mode, int(sel_alt)] if ap else "Z autopilot, H hold heading, J hold altitude, T autothrottle"
	return ap_s + "  ·  -/= heading, PgUp/PgDn altitude, Home/End speed, Y stab " + ("on" if stab else "off")

## Into the ground (or anything) at speed: no towing this one away in one piece.
func _kaboom(msg: String) -> void:
	toast.emit(msg + " KABOOM. " + ("She'll be back on her stand (don't ask how)." if occupied else "Linnéa came down without you."))
	exploded.emit(global_position, 3.0, Color(0.95, 0.95, 0.93))
	visible = false
	_wreck_t = 6.0
	vel = Vector3.ZERO
	synth.play("clunk")


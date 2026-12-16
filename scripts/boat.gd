class_name Boat
extends Node3D
## Boats: a planing speedboat and the archipelago ferry M/S Tärnan, which share the water physics.
##
## Water physics: thrust from the throttle, quadratic drag, a rudder that only bites with way on,
## a little sideways slip in tight turns, bow lift as a speedboat gets on the plane, and a gentle
## swell. Running into a shore, jetty or bridge pier stops you dead.
##
## The ferry runs on autopilot, calling at the five jetties in order and back again, waiting at
## each. You can walk about its deck while it sails (see main.gd), or take the helm from the
## wheelhouse door; leave the helm and the autopilot carries on to the next stop.
## Local axes as for the other vehicles: forward is +Z, +X is the port (left) side.

signal toast(text: String)
signal exit_requested
signal docked(stop: int)

var kind := "speedboat"
var length := 6.4
var beam := 2.4
var top := 22.0
var accel := 5.0
var turn := 1.1
var draft := 0.6
var col: CityCollision
var synth: CarSynth
var cockpit = null           # SpeedboatCockpit, or the trilla's wheelhouse (TrillaCockpit)

var yaw := 0.0
var v := 0.0
var vs := 0.0
var w := 0.0
var throttle := 0.0
var rudder := 0.0
var engine := false
var fuel := 0.8
var occupied := false
var helm := false            # ferry: the player has the wheel
var aboard := false          # ferry: the player is on deck
var auto := false
var route: Array = []
var stops: Array = []
var ri := 0
var rdir := 1
var dwell := 0.0
var at_stop := -1
var last_stop := 0
var _bump_t := 0.0
var _pitch := 0.0
var _roll := 0.0
var _exit: Vector3

var model: Node3D
var spray: CPUParticles3D
var wheel_n: Node3D
var radar_n: Node3D
var hull_parts: Array = []

# ---------- hull ----------
## A boat hull from cross-sections: V bottom, chine, topsides, a pointed bow, a flat transom.
## Origin at the waterline amidships; forward is +Z. Returns a mesh with three vertex colours:
## topsides, bottom (below the boot stripe), deck.
static func hull_mesh(L: float, B: float, Hs: float, top_c: Color, bottom_c: Color, deck_c: Color, open_deck := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 12
	var secs := []
	for i in N + 1:
		var t := float(i) / N                     # 0 stern .. 1 bow
		var z := -L / 2 + t * L
		var bw := B / 2 * (1.0 - pow(maxf(0.0, (t - 0.55) / 0.45), 1.6))
		bw = maxf(bw, 0.02)
		var sheer := Hs + 0.25 * Hs * pow(t, 2.0)
		var keel := -0.35 * Hs * (1.0 - 0.5 * t)
		var chine_y := -0.05 * Hs
		secs.append([Vector3(0, keel, z), Vector3(bw * 0.85, chine_y, z), Vector3(bw, sheer, z), Vector3(-bw * 0.85, chine_y, z), Vector3(-bw, sheer, z)])
	# (Godot's front faces wind clockwise as seen from outside)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colr: Color) -> void:
		st.set_color(colr)
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
	for i in N:
		var s0: Array = secs[i]
		var s1: Array = secs[i + 1]
		# bottom, each side
		quad.call(s0[0], s1[0], s1[1], s0[1], bottom_c)
		quad.call(s0[3], s1[3], s1[0], s0[0], bottom_c)
		# topsides
		quad.call(s0[1], s1[1], s1[2], s0[2], top_c)
		quad.call(s0[4], s1[4], s1[3], s0[3], top_c)
		# inside of the topsides (seen from the cockpit)
		quad.call(s0[2], s1[2], s1[1], s0[1], deck_c.darkened(0.15))
		quad.call(s0[3], s1[3], s1[4], s0[4], deck_c.darkened(0.15))
		# foredeck over the front third, cockpit sole elsewhere
		if not open_deck or i >= int(N * 0.62):
			quad.call(s0[4], s1[4], s1[2], s0[2], deck_c)
		else:
			var y0 := 0.12 * Hs
			quad.call(Vector3(-s0[2].x * 0.9, y0, s0[2].z), Vector3(-s1[2].x * 0.9, y0, s1[2].z), Vector3(s1[2].x * 0.9, y0, s1[2].z), Vector3(s0[2].x * 0.9, y0, s0[2].z), deck_c.darkened(0.08))
	# transom
	var s: Array = secs[0]
	quad.call(s[3], s[0], s[1], s[1], top_c)
	quad.call(s[3], s[1], s[2], s[4], top_c)
	st.generate_normals()
	# (the hull's colours are in its vertices: without this every hull came out plain white)
	if _hull_mat == null:
		_hull_mat = StandardMaterial3D.new()
		_hull_mat.vertex_color_use_as_albedo = true
		_hull_mat.vertex_color_is_srgb = true
		_hull_mat.roughness = 0.6
	st.set_material(_hull_mat)
	return st.commit()

static var _hull_mat: StandardMaterial3D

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

func _label(parent: Node3D, text: String, pos: Vector3, h: float, colr: Color, yaw_l: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = h / 64.0
	l.modulate = colr
	l.position = pos
	l.rotation.y = yaw_l
	l.double_sided = false        # (painted on the outside: not seen through the hull from inside)
	parent.add_child(l)
	return l

# ---------- setup ----------
func setup_speedboat(collision: CityCollision, at: Transform3D) -> void:
	kind = "speedboat"
	col = collision
	length = 6.4; beam = 2.4; top = 21.0; accel = 4.6; turn = 1.0; draft = 0.6
	synth = CarSynth.new()
	add_child(synth)
	model = Node3D.new()
	add_child(model)
	var hull := MeshInstance3D.new()
	hull.mesh = hull_mesh(length, beam, 0.95, City.hexc(0xf4f4f0), City.hexc(0x1d3a70), City.hexc(0xd8d4c8))
	var hm := StandardMaterial3D.new()
	hm.vertex_color_use_as_albedo = true
	hm.roughness = 0.3
	hull.material_override = hm
	model.add_child(hull)
	# windscreen, seats, outboard, rails
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.3, 0.45, 0.55, 0.3)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_box(model, Vector3(2.0, 0.45, 0.04), Vector3(0, 1.3, 0.75), glass, Vector3(-0.5, 0, 0))
	var seat := _mat(0xece8de, 0.8)
	_box(model, Vector3(2.0, 0.35, 0.7), Vector3(0, 0.4, -2.3), seat)
	_box(model, Vector3(2.0, 0.5, 0.2), Vector3(0, 0.75, -2.65), seat)
	_box(model, Vector3(0.6, 0.35, 0.6), Vector3(-0.55, 0.42, -0.2), seat)
	_box(model, Vector3(0.6, 0.35, 0.6), Vector3(0.55, 0.42, -0.2), seat)
	var eng := _mat(0x1a1b1d, 0.4)
	_box(model, Vector3(0.55, 0.8, 0.6), Vector3(0, 1.0, -3.45), eng)
	_box(model, Vector3(0.18, 1.1, 0.25), Vector3(0, 0.15, -3.5), eng)
	_label(model, "Yamaha", Vector3(0, 1.1, -3.76), 0.14, Color.WHITE, PI)
	var chrome := _mat(0xd8dde2, 0.15, 1.0)
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.03, 0.03, 2.0), Vector3(sx * 0.8, 1.3, 2.0), chrome, Vector3(0, sx * 0.12, 0))
	cockpit = SpeedboatCockpit.new()
	cockpit.rotation.y = PI
	model.add_child(cockpit)
	cockpit.setup(self)
	spray = CPUParticles3D.new()
	spray.amount = 120
	spray.lifetime = 1.2
	spray.local_coords = false
	spray.emitting = false
	spray.direction = Vector3(0, 1, 0)
	spray.spread = 40
	spray.initial_velocity_min = 2
	spray.initial_velocity_max = 5
	spray.gravity = Vector3(0, -9.8, 0)
	var sm := QuadMesh.new()
	sm.size = Vector2(0.35, 0.35)
	var spm := StandardMaterial3D.new()
	spm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spm.albedo_color = Color(1, 1, 1, 0.55)
	sm.material = spm
	spray.mesh = sm
	spray.position = Vector3(0, 0.0, -3.4)
	add_child(spray)
	global_transform = at
	yaw = at.basis.get_euler().y
	_place(0.0)

## A boat from one of the Blender models (Iceland's, assets/models/iceland/): the inshore fishing boat
## (kind "trilla", 8 m) or Húsavík's old oak boat taking people out to the whales (kind
## "whaleboat", about 15 m). Both have a wheelhouse you sit in, with its instruments
## (TrillaCockpit, laid over the model at the wheelhouse's place, WH); a diesel thudding under it.
## (k scales the old models, which had no insides; the new ones are built full size.)
var eye_local := Vector3.INF
var title_s := ""
var home_p := Vector3.INF
## Where each boat's wheelhouse floor meets its aft wall, mid-ships, and the hull's lines: as in
## tools/models/iceland/trilla.py's BOATS.
const WH := {"trilla": Vector3(0, 1.0, 0.1), "whaleboat": Vector3(0, 1.35, 1.6)}
const LINES := {"trilla": [8.2, 1.45, 1.0, 0.5, 0.45], "whaleboat": [15.2, 2.75, 1.35, 0.8, 0.7]}   # L, half beam, deck, bulwark, bow rise

## The hull's half breadth at z along the boat (the same curve as the Blender loft).
static func hull_half(which: String, z: float) -> float:
	var ln: Array = LINES[which]
	var L: float = ln[0]
	var hb: float = ln[1]
	var t := clampf((z + L * 0.475) / L, 0.0, 1.0)
	if t < 0.45: return hb * (0.84 + 0.16 * sin(t / 0.45 * PI / 2))
	var u := (t - 0.45) / 0.55
	return hb * pow(maxf(0.015, 1.0 - pow(u, 2.1)), 0.62)

static func hull_sheer(which: String, z: float) -> float:
	var ln: Array = LINES[which]
	var t := clampf((z + ln[0] * 0.475) / ln[0], 0.0, 1.0)
	return ln[2] + ln[3] + ln[4] * t * t * t

func setup_model(collision: CityCollision, at: Transform3D, glb: String, k: float, which: String, name_s: String) -> void:
	kind = which
	col = collision
	title_s = name_s
	length = 8.0 * k; beam = 2.9 * k; draft = 0.9 * k
	top = 5.2 if which == "trilla" else 6.0          # about 10 and 12 knots
	accel = 0.9 if which == "trilla" else 0.7
	turn = 0.55 if which == "trilla" else 0.4
	synth = CarSynth.new()
	add_child(synth)
	model = Node3D.new()
	add_child(model)
	var mi := MeshInstance3D.new()
	mi.mesh = ModelLib.asset("res://assets/models/iceland/%s.glb" % glb)
	mi.material_override = ModelLib.asset_mat()
	var inside := WH.has(which) and not glb.begins_with("fishing_boat")
	if not inside: mi.scale = Vector3(k, k, k)
	model.add_child(mi)
	if inside:
		cockpit = TrillaCockpit.new()
		cockpit.position = WH[which]
		cockpit.rotation.y = PI
		model.add_child(cockpit)
		cockpit.setup(self)
		eye_local = cockpit.transform * TrillaCockpit.EYE
		# her name on the bows and across the transom, her port of registry under it
		var ln: Array = LINES[which]
		var zb: float = ln[0] * 0.27
		var yb: float = ln[2] + 0.12
		# (turned to lie along the hull as it narrows towards the bow)
		var taper := atan2(hull_half(which, zb - 0.5) - hull_half(which, zb + 0.5), 1.0)
		for sx in [-1.0, 1.0]:
			var lb := _label(model, name_s, Vector3(sx * (hull_half(which, zb) + 0.03), yb, zb), 0.22 if which == "trilla" else 0.34, Color(0.1, 0.12, 0.16) if which == "trilla" else Color(0.95, 0.95, 0.92), sx * PI / 2)
			lb.rotation.y -= sx * taper
		var zt: float = -ln[0] * 0.475 - 0.02
		_label(model, name_s, Vector3(0, ln[2] + 0.12, zt), 0.2 if which == "trilla" else 0.3, Color(0.1, 0.12, 0.16) if which == "trilla" else Color(0.95, 0.95, 0.92), PI)
		_label(model, "GRINDAVÍK" if name_s.ends_with("GK") else ("ÓLAFSVÍK" if name_s.ends_with("SH") else ("DJÚPIVOGUR" if name_s.ends_with("SU") else "HÚSAVÍK")),
			Vector3(0, ln[2] - 0.12, zt), 0.12 if which == "trilla" else 0.2, Color(0.1, 0.12, 0.16) if which == "trilla" else Color(0.95, 0.95, 0.92), PI)
		# the stern light, white, on the ensign staff's side
		var sl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.1, 0.06)
		sl.mesh = bm
		var slm := StandardMaterial3D.new()
		slm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		slm.albedo_color = Color(2.2, 2.2, 2.0)
		sl.material_override = slm
		sl.position = Vector3(0, hull_sheer(which, zt) + 0.1, zt + 0.1)
		sl.visible = false
		model.add_child(sl)
		cockpit.lamps["stern"] = sl
	else:
		for sx in [-1.0, 1.0]:
			_label(model, name_s, Vector3(sx * 1.3 * k, 1.0 * k, 2.6 * k), 0.24 * k, Color(0.1, 0.12, 0.16), sx * PI / 2)
		_label(model, name_s, Vector3(0, 0.95 * k, -3.95 * k), 0.24 * k, Color(0.1, 0.12, 0.16), PI)
		eye_local = Vector3(0.35 * k, 2.35 * k, -1.05 * k)
	global_transform = at
	yaw = at.basis.get_euler().y
	home_p = at.origin
	fuel = 1.0
	_place(0.0)

func title() -> String:
	if kind == "trilla": return "%s, a trilla: an inshore fishing boat. I starts the diesel." % title_s
	if kind == "whaleboat": return "%s, whale-watching out of Húsavík: the humpbacks are out in Skjálfandi. I starts the diesel." % title_s
	return title_s

func setup_ferry(collision: CityCollision, arch: Archipelago) -> void:
	kind = "ferry"
	col = collision
	length = 34.0; beam = 8.6; top = 6.5; accel = 0.45; turn = 0.16; draft = 2.2
	engine = true
	auto = true
	route = arch.route
	stops = arch.stops
	synth = CarSynth.new()
	add_child(synth)
	model = Node3D.new()
	add_child(model)
	var hull := MeshInstance3D.new()
	hull.mesh = hull_mesh(length, beam, 2.2, City.hexc(0xf4f4f0), City.hexc(0x1b1c1e), City.hexc(0x9a7a56), false)
	var hm := StandardMaterial3D.new()
	hm.vertex_color_use_as_albedo = true
	hm.roughness = 0.45
	hull.material_override = hm
	model.add_child(hull)
	var white := _mat(0xf4f4f0, 0.5)
	var dark := _mat(0x1b1c1e, 0.5)
	var glass := _mat(0x1d2a36, 0.1)
	var wood := _mat(0x8a6a48, 0.8)
	var green := _mat(0x1f5a3a, 0.5)
	# main deck saloon with a window band, the sun deck on its roof, the wheelhouse forward
	_box(model, Vector3(6.5, 2.6, 14.4), Vector3(0, 3.5, 1.0), white)
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.05, 1.0, 12.6), Vector3(sx * 3.27, 3.9, 1.0), glass)
	_box(model, Vector3(6.5, 1.0, 0.05), Vector3(0, 3.9, 8.22), glass)
	_box(model, Vector3(7.2, 0.15, 15.2), Vector3(0, 4.85, 1.0), wood)
	_box(model, Vector3(3.6, 2.2, 3.4), Vector3(0, 6.0, 6.2), white)
	_box(model, Vector3(3.62, 0.9, 3.42), Vector3(0, 6.4, 6.2), glass)
	_box(model, Vector3(4.0, 0.12, 3.8), Vector3(0, 7.15, 6.2), dark)
	# funnel, mast, ensign
	_box(model, Vector3(1.6, 2.4, 2.0), Vector3(0, 6.1, -2.0), dark)
	_box(model, Vector3(1.62, 0.4, 2.02), Vector3(0, 6.6, -2.0), _mat(0x0062a3, 0.5))
	_box(model, Vector3(0.12, 5.0, 0.12), Vector3(0, 9.0, 7.0), white)
	var flag := Node3D.new()
	flag.position = Vector3(0, 3.4, -16.4)
	model.add_child(flag)
	_box(flag, Vector3(0.08, 2.6, 0.08), Vector3(0, 0, 0), white)
	_box(flag, Vector3(0.02, 0.9, 1.5), Vector3(0, 0.9, -0.75), _mat(0x0062a3, 0.6))
	_box(flag, Vector3(0.03, 0.9, 0.18), Vector3(0, 0.9, -0.55), _mat(0xfecb00, 0.6))
	_box(flag, Vector3(0.03, 0.16, 1.5), Vector3(0, 0.9, -0.75), _mat(0xfecb00, 0.6))
	# railings along the main deck, benches on the aft deck, lifebuoys
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.05, 0.05, 30.0), Vector3(sx * 4.1, 3.25, -1.0), white)
		var k := -15.0
		while k < 14.0:
			_box(model, Vector3(0.04, 1.0, 0.04), Vector3(sx * 4.1, 2.75, k), white)
			k += 1.5
		_box(model, Vector3(0.05, 0.05, 15.0), Vector3(sx * 3.5, 5.9, 1.0), white)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.28; tm.outer_radius = 0.4
		ring.mesh = tm
		ring.material_override = _mat(0xff5a1a, 0.6)
		ring.position = Vector3(sx * 3.3, 3.8, -6.6)
		ring.rotation.z = PI / 2
		model.add_child(ring)
	for k in 3:
		_box(model, Vector3(5.5, 0.45, 0.5), Vector3(0, 2.45, -9.0 - k * 1.8), wood)
		_box(model, Vector3(5.5, 0.6, 0.08), Vector3(0, 2.8, -9.25 - k * 1.8), wood)
	for sx in [-1.0, 1.0]:
		_label(model, "M/S TÄRNAN", Vector3(sx * 3.75, 2.4, 13.0), 0.7, Color("1b1c1e"), sx * PI / 2)
	_label(model, "TÄRNAN\nVAXHOLM", Vector3(0, 2.1, -17.05), 0.45, Color("1b1c1e"), PI)
	_label(model, "TÄRNAN", Vector3(0, 6.9, 7.93), 0.5, Color("1f5a3a"), 0.0)
	# wheelhouse interior: wheel, radar, compass
	wheel_n = Node3D.new()
	wheel_n.position = Vector3(0, 6.1, 7.3)
	model.add_child(wheel_n)
	var tor := MeshInstance3D.new()
	var t2 := TorusMesh.new()
	t2.inner_radius = 0.38; t2.outer_radius = 0.44
	tor.mesh = t2
	tor.material_override = wood
	tor.rotation.x = PI / 2
	wheel_n.add_child(tor)
	for k in 8:
		_box(wheel_n, Vector3(0.04, 1.0, 0.04), Vector3.ZERO, wood, Vector3(0, 0, k * PI / 8))
	_box(model, Vector3(2.8, 1.0, 0.5), Vector3(0, 5.4, 7.6), green)
	var radar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25; cm.bottom_radius = 0.25; cm.height = 0.02
	radar.mesh = cm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.05, 0.2, 0.08)
	radar.material_override = rm
	radar.position = Vector3(0.9, 5.92, 7.5)
	model.add_child(radar)
	radar_n = Node3D.new()
	radar_n.position = Vector3(0.9, 5.94, 7.5)
	model.add_child(radar_n)
	var sweep := StandardMaterial3D.new()
	sweep.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sweep.albedo_color = Color(0.4, 1.0, 0.5)
	_box(radar_n, Vector3(0.01, 0.005, 0.24), Vector3(0, 0, 0.12), sweep)
	var s0: Dictionary = stops[0]
	yaw = s0.yaw
	global_position = Vector3(s0.p.x, City.WATER_Y, s0.p.y)
	at_stop = 0
	dwell = 20.0
	_place(0.0)

# ---------- shared ----------
func heading_yaw() -> float: return yaw
func speed_kmh() -> float: return absf(v) * 3.6
func knots() -> float: return absf(v) * 1.944
func near(p: Vector3, r := 4.0) -> bool:
	if Vector2(p.x - global_position.x, p.z - global_position.z).length() >= r + length * 0.3: return false
	if absf(p.y - global_position.y) < 4: return true
	# A village quay can stand well above the waterline.
	return kind in ["trilla","whaleboat"] and City.iceland != null and absf(City.iceland.deck_y(p.x,p.z)-p.y)<0.3

func enter() -> void:
	occupied = true
	synth.active = true

func leave() -> bool:
	if absf(v) > 1.0:
		toast.emit("Slow down and come alongside a jetty first")
		return false
	# step off onto the nearest jetty, quay or shore beside the boat
	var best: Variant = null
	var bd := 6.0
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	for o in [side * (beam / 2 + 1.0), -side * (beam / 2 + 1.0), fwd * (length / 2 + 1.0), side * (beam / 2 + 2.5), -side * (beam / 2 + 2.5)]:
		var q: Vector3 = global_position + o
		if City.in_world(q.x, q.z, 0.3) and o.length() < bd:
			bd = o.length()
			best = q
	if best == null:
		toast.emit("Come alongside a jetty or the shore to get off")
		return false
	_exit = best
	occupied = false
	synth.active = false
	return true

func exit_point() -> Vector3: return _exit

func set_cockpit(on: bool, cam: Camera3D = null) -> void:
	if cockpit:
		cockpit.active_view = on
		if cam: cockpit.cam = cam

func key(code: int, pressed: bool) -> bool:
	if code == KEY_B and cockpit == null:
		synth.horn = pressed
		return true
	if not pressed: return false
	match code:
		KEY_I:
			if cockpit: cockpit.press("KEY", 1 if not engine else -1)
			else:
				engine = not engine
				synth.play("click")
				toast.emit("Diesel running. W/S throttle (it stays where you leave it), A/D the rudder" if engine else "Engine off")
			return true
		KEY_B:
			if cockpit: cockpit.press("HORN", 1)
			return true
		KEY_L:
			if cockpit: cockpit.press("NAV", 1)
			return true
		KEY_G:
			if home_p != Vector3.INF and Vector2(global_position.x - home_p.x, global_position.z - home_p.z).length() < 40.0:
				fuel = 1.0
				toast.emit("Tank filled at the harbour. Takk!")
				synth.play("chime")
			elif kind == "speedboat" and City.arch and Vector2(global_position.x, global_position.z).distance_to(City.arch.fuel_dock) < 9:
				fuel = 1.0
				toast.emit("Tank filled at Båtmacken. Tack!")
				synth.play("chime")
			else:
				toast.emit("The boat fuel dock (Båtmacken) is in Ytterholm harbour")
			return true
	return false

## Is there shore, a jetty or a pier at this point (for the hull to run into)?
func _hits(p: Vector3) -> bool:
	if City.land_y(p.x, p.z) > City.WATER_Y - draft * 0.6: return true
	return col.hits(p.x, p.z, City.WATER_Y - 1.0, 0.2)

func _place(dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0 + global_position.x * 0.01
	var plane := clampf((absf(v) - 6.0) / 9.0, 0.0, 1.0) if kind == "speedboat" else 0.0
	var swell := 0.6 if kind == "speedboat" else (0.5 if kind == "trilla" else (0.35 if kind == "whaleboat" else 0.25))
	var want_p := -0.09 * plane + (-0.04 * clampf(throttle, 0, 1) if kind == "speedboat" and absf(v) > 2 else 0.0) + sin(t * 1.7) * 0.012 * swell
	var want_r := rudder * clampf(absf(v) / top, 0, 1) * (0.14 if kind == "speedboat" else 0.03) + sin(t * 1.3 + 1.0) * 0.02 * swell
	_pitch += (want_p - _pitch) * minf(1.0, dt * 3.0)
	_roll += (want_r - _roll) * minf(1.0, dt * 3.0)
	var y := City.WATER_Y + sin(t * 1.1) * 0.06 * swell + plane * 0.12
	var p := global_position
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll), Vector3(p.x, y, p.z))

var bot := Vector2.INF      # tests: (throttle, rudder) instead of the keyboard
func fly(dt: float) -> void:
	_bump_t -= dt
	if bot != Vector2.INF:
		throttle = bot.x
		rudder = bot.y
	elif kind == "ferry":
		if auto and not helm: _autopilot(dt)
		elif helm: _manual()
	elif occupied:
		_manual()
	else:
		throttle = move_toward(throttle, 0.0, dt)
		rudder = 0.0
	if cockpit: cockpit.update(dt)
	var run := engine and fuel > 0.0
	var thrust := 0.0
	if run:
		thrust = (accel * throttle * (1.0 - v / top)) if throttle >= 0.0 else accel * 0.45 * throttle * (1.0 + v / (top * 0.3))
	var drag := (accel / (top * top)) * v * absf(v) + 0.02 * v
	if kind == "speedboat" and run and throttle > 0: fuel = maxf(0.0, fuel - throttle * dt / 900.0)
	v += (thrust - drag) * dt
	if dwell > 0.0: v = 0.0
	var steer := clampf(absf(v) / (top * 0.25), 0.0, 1.0) * signf(v)
	var wt := -rudder * turn * steer
	w += (wt - w) * minf(1.0, dt * (2.5 if kind == "speedboat" else 0.8))
	vs += (-v * w * 0.12 - vs * 1.6) * dt
	var nyaw := yaw + w * dt
	var fwd := Vector3(sin(nyaw), 0, cos(nyaw))
	var side := Vector3(cos(nyaw), 0, -sin(nyaw))
	var np := global_position + fwd * v * dt + side * vs * dt
	var blocked := false
	if not (auto and not helm):   # the timetabled ferry follows a checked route
		for o in [fwd * (length * 0.5), -fwd * (length * 0.5), side * (beam * 0.5), -side * (beam * 0.5), fwd * (length * 0.3) + side * beam * 0.35, fwd * (length * 0.3) - side * beam * 0.35]:
			if _hits(np + o):
				blocked = true
				break
	if blocked:
		if absf(v) > 2.5 and _bump_t <= 0:
			toast.emit("Aground!" if absf(v) > 5 else "Bump")
			synth.play("clunk")
			_bump_t = 1.0
		v *= -0.2
		vs = 0.0
		w = 0.0
	else:
		global_position = np
		yaw = nyaw
	_place(dt)
	if spray:
		spray.emitting = absf(v) > 5.0
		spray.amount = 120
	if wheel_n: wheel_n.rotation.z = -rudder * 2.5
	if radar_n: radar_n.rotation.y += dt * 2.0
	synth.running = run
	synth.rpm = 900.0 + 4800.0 * absf(throttle) if kind == "speedboat" else 380.0 + 300.0 * absf(throttle)
	synth.load = absf(throttle)
	synth.wind = minf(0.2, absf(v) / top * 0.15) if kind == "speedboat" else 0.0

func _manual() -> void:
	var th := Input.get_axis("back", "forward")
	var dt := get_process_delta_time()
	throttle = clampf(throttle + th * dt * (0.6 if kind == "speedboat" else 0.3), -0.5, 1.0)
	if th == 0.0 and absf(throttle) < 0.05: throttle = 0.0
	rudder = move_toward(rudder, Input.get_axis("left", "right"), dt * 3.0)

# ---------- ferry autopilot ----------
func _autopilot(dt: float) -> void:
	if dwell > 0.0:
		dwell -= dt
		throttle = 0.0
		rudder = 0.0
		var s: Dictionary = stops[at_stop]
		var dy := wrapf(s.yaw - yaw, -PI, PI)
		var tyaw: float = s.yaw if absf(dy) < PI / 2 else s.yaw + PI
		yaw = lerp_angle(yaw, tyaw, minf(1.0, dt * 0.8))
		var p := global_position
		global_position = p.lerp(Vector3(s.p.x, p.y, s.p.y), minf(1.0, dt * 0.8))
		if dwell <= 0.0:
			at_stop = -1
			_advance()
		return
	var target: Vector2 = route[ri].p
	var here := Vector2(global_position.x, global_position.z)
	var to := target - here
	var dist := to.length()
	var want := atan2(to.x, to.y)
	var err := wrapf(want - yaw, -PI, PI)
	rudder = clampf(-err * 2.2, -1.0, 1.0)
	var stop_i: int = route[ri].stop
	var thr := clampf(1.0 - absf(err) / 1.4, 0.25, 1.0)
	if stop_i >= 0:
		thr = minf(thr, clampf(dist / 70.0, 0.12, 1.0))
		if dist < 6.0 and absf(v) < 2.6:
			at_stop = stop_i
			last_stop = stop_i
			dwell = 25.0
			v = 0.0
			docked.emit(stop_i)
			if aboard: toast.emit("%s. Gangway open: F to go ashore." % stops[stop_i].name)
			synth.play("chime")
			return
	else:
		# slow down ahead of a sharp bend: the yaw rate is capped, so the turn radius grows with speed
		var nxt: Vector2 = route[(ri + 1) % route.size()].p
		var bend := absf(wrapf(atan2(nxt.x - target.x, nxt.y - target.y) - want, -PI, PI))
		if bend > 0.6 and dist < 110.0: thr = minf(thr, lerpf(0.7, 0.3, clampf((bend - 0.6) / 1.5, 0, 1)))
		if dist < (22.0 if bend < 0.6 else 12.0):
			_advance()
			return
	throttle = move_toward(throttle, thr, dt * 0.3)

func _advance() -> void:
	ri = (ri + 1) % route.size()

## Ferry status line for the jetty sign at stop i.
func status_for(i: int) -> String:
	var name: String = stops[i].name
	if at_stop == i: return "M/S TÄRNAN\n%s\nAt the jetty. Departs in %d s" % [name, int(dwell)]
	var j := ri
	var dist := Vector2(global_position.x, global_position.z).distance_to(route[ri].p)
	var steps := 0
	while steps < route.size():
		if route[j].stop == i: break
		var nj := (j + 1) % route.size()
		dist += route[j].p.distance_to(route[nj].p)
		if route[nj].stop >= 0 and route[nj].stop != i: dist += 25.0 * top   # time at each stop
		j = nj
		steps += 1
	var mins := dist / top / 60.0
	return "M/S TÄRNAN\n%s\nNext ferry in about %d min" % [name, maxi(1, roundi(mins))]

## Deck walking for passengers, in ferry-local coordinates (x across, z along).
func deck_ok(lx: float, lz: float) -> bool:
	var half := 3.75 if lz < 10.0 else 3.75 * maxf(0.0, (16.5 - lz) / 6.5)
	if absf(lx) > half or lz < -16.0 or lz > 16.0: return false
	if absf(lx) < 3.35 and lz > -6.3 and lz < 8.3: return false   # the saloon
	return true

const DECK_H := 2.25
func gangway_local() -> Vector3:
	if at_stop < 0: return Vector3.ZERO
	var g: Vector2 = stops[at_stop].gang
	return global_transform.affine_inverse() * Vector3(g.x, global_position.y, g.y)

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position
	if chase or kind == "ferry":
		var H := yaw + look
		var el := clampf(0.25 - pitch_in, -0.05, 1.4)
		var D := 10.0 if kind == "speedboat" else (14.0 if kind == "trilla" else (24.0 if kind == "whaleboat" else 32.0))
		var ty := p.y + (1.5 if kind == "speedboat" else (2.5 if kind == "trilla" else (4.0 if kind == "whaleboat" else 5.0)))
		var c := Vector3(p.x - sin(H) * cos(el) * D, ty + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.WATER_Y + 0.8)
		return Transform3D(Basis.looking_at(Vector3(p.x, ty, p.z) - c, Vector3.UP), c)
	if eye_local != Vector3.INF:
		return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in - 0.08, PI + look, 0), EULER_ORDER_YXZ), global_transform * eye_local)
	var eye := Vector3(-SpeedboatCockpit.EYE.x, SpeedboatCockpit.EYE.y, -SpeedboatCockpit.EYE.z)
	# glance down a little by default, so the gauges and the bow are both in view
	return Transform3D(global_basis * Basis.from_euler(Vector3(pitch_in - 0.26, PI + look, 0), EULER_ORDER_YXZ), global_transform * eye)

func hint() -> String:
	if cockpit and cockpit.active_view and not cockpit.hover.is_empty(): return cockpit.hover.name + "  ·  click"
	if kind in ["trilla", "whaleboat"]:
		if not engine: return "%s: I starts the diesel. W/S throttle, A/D rudder, B horn, G fuel at her harbour. F leaves the helm." % title_s
		if fuel <= 0: return "Out of diesel."
		return "%s · %.0f kn · W/S throttle %d%% · A/D rudder · V view · F leave helm" % [title_s, knots(), roundi(throttle * 100.0)]
	if not engine: return "Speedboat: I starts the outboard. W/S throttle, A/D steer, B horn. F leaves the helm."
	if fuel <= 0: return "Out of fuel. Paddle... or fast travel."
	return "W/S throttle (it stays where you leave it), A/D steer, B horn, L nav lights"

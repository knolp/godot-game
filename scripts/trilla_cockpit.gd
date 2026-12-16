class_name TrillaCockpit
extends CockpitKit
## The wheelhouse of a trilla (and of Húsavík's whale boat, the same wheelhouse on a bigger boat):
## what moves, lights up or gets clicked, built over the Blender model's shell and furniture
## (tools/models/iceland/trilla.py). The glass in the window frames; a sloping instrument panel on
## the console with a spoked wheel, the engine gauges (revs, temperature, oil, fuel), the key, the
## horn and the light switches; a chart plotter, north up, drawn from the real seabed round the
## boat, with your track and the depth, speed and course; the compass in its binnacle; the single
## throttle lever; and on the shelf over the windows the VHF, the echo sounder (the bottom and the
## fish scrolling past) and the rudder angle indicator. The red and green side lights, the masthead
## and stern lights, the deck floodlight, a lamp in the wheelhouse when you're in it.
##
## Cabin space as in the Blender script: the origin on the wheelhouse floor at the middle of the aft
## wall, +X starboard, +Y up, -Z forward. The node sits at (0, DK, ZA) in the boat, turned round.

const EYE := Vector3(0.45, 1.5, -1.22)      # sitting in the helm chair
const HW := 0.95
const LEN := 2.3
const H := 2.0
const WIN0 := 0.95
const WIN1 := 1.8
const RANGES := [150.0, 300.0, 600.0, 1200.0, 2400.0]

var boat: Boat
var cam: Camera3D
var active_view := false
var nav := false
var deck := false
var wipe := false
var bilge := false
var vhf_ch := 16
var g := {}
var wheel: Node3D
var lever: Node3D
var key_n: Node3D
var card: Node3D
var sw := {}
var lamps := {}
var deck_light: OmniLight3D
var cabin_light: OmniLight3D
var screens: Array = []           # [material, lit colour] for the things that go dark with the power
var labels: Array = []            # read-outs that go blank with the power
var eng_temp := 8.0

# the chart plotter
const CW := 80
const CH := 60
var chart_img: Image
var chart_next: Image
var chart_tex: ImageTexture
var chart_c := Vector2.INF        # world centre of the chart on screen
var chart_r := 300.0              # half its width, m
var range_i := 1
var _row := -1                    # the next row of chart_next to draw (-1: not drawing)
var _next_c := Vector2.ZERO
var _next_r := 300.0
var marker: Node3D
var track_mesh: ImmediateMesh
var track: Array = []
var _track_t := 0.0
var plot_lbl: Label3D
var range_lbl: Label3D
var scr_size := Vector2(0.34, 0.255)
# the echo sounder
var snd_img: Image
var snd_tex: ImageTexture
var snd_lbl: Label3D
var _snd_t := 0.0
var snd_range := 50.0
var vhf_lbl: Label3D
var _lbl_t := 0.0

func setup(b: Boat) -> void:
	boat = b
	var mb := MeshBatch.new()
	var gl := MeshBatch.new()
	var dark := Color(0.09, 0.095, 0.1)
	var grey := Color(0.2, 0.21, 0.22)
	var white := Color(0.9, 0.9, 0.87)
	# --- the glass in the frames: three panes ahead, a long one each side, the aft window
	var tint := Color(0.62, 0.72, 0.78, 0.13)
	for x0x1 in [[-0.91, -0.35], [-0.27, 0.27], [0.35, 0.91]]:
		gl.pane(Vector2(x0x1[1] - x0x1[0], WIN1 - WIN0), Vector3((x0x1[0] + x0x1[1]) / 2, (WIN0 + WIN1) / 2, -LEN + 0.03), tint)
	for s in [-1.0, 1.0]:
		gl.pane(Vector2(1.4, WIN1 - WIN0), Vector3(s * (HW - 0.03), (WIN0 + WIN1) / 2, -1.45), tint, Vector3(0, PI / 2, 0))
	gl.pane(Vector2(0.7, WIN1 - WIN0), Vector3(0.4, (WIN0 + WIN1) / 2, -0.03), tint)
	gl.commit(self, MeshBatch.glass_mat(), "glass")
	# --- the instrument panel, sloping back from the console towards the helm chair
	var pan := node(self, Vector3(0, 1.06, -1.945), Vector3(-0.72, 0, 0))
	mb.xf = pan.transform
	mb.box(Vector3(1.8, 0.32, 0.03), Vector3(0, 0, -0.016), dark)
	mb.box(Vector3(1.8, 0.012, 0.02), Vector3(0, 0.16, 0.0), grey)
	mb.xf = Transform3D.IDENTITY
	mb.box(Vector3(1.8, 0.025, 0.24), Vector3(0, 1.18, -2.13), Color(0.36, 0.25, 0.16))     # the cover over it, teak
	mb.box(Vector3(1.8, 0.25, 0.02), Vector3(0, 1.05, -2.25), dark)
	# --- engine gauges, the key and the horn round the wheel
	g.rpm = gauge(pan, Vector3(0.76, 0.0, 0.0), 0.065, 225, 270, 25, 5, [[0.88, 1.0, Color(0.9, 0.2, 0.15)]], [0, 5, 10, 15, 20, 25], "RPM x100")
	g.temp = gauge(pan, Vector3(0.11, 0.085, 0.0), 0.03, 180, 180, 6, 3, [[0.85, 1.0, Color(0.9, 0.2, 0.15)]], ["C", "H"], "TEMP")
	g.oil = gauge(pan, Vector3(0.19, 0.085, 0.0), 0.03, 180, 180, 6, 3, [[0.0, 0.12, Color(0.9, 0.2, 0.15)]], [0, 6], "OIL bar")
	g.fuel = gauge(pan, Vector3(0.03, 0.085, 0.0), 0.03, 180, 180, 4, 2, [[0.0, 0.12, Color(0.9, 0.2, 0.15)]], ["E", "F"], "FUEL")
	key_n = node(pan, Vector3(0.11, -0.035, 0.0))
	disc(key_n.get_parent(), 0.022, 0.006, Vector3(0.11, -0.035, 0.003), mat(0x9aa1a8, 0.3, 0.8), 16)
	var k := box(key_n, Vector3(0.012, 0.032, 0.01), Vector3(0, 0, 0.012), mat(0xc8b060, 0.3, 0.9))
	ctl(key_n, Vector3(0.022, 0.025, 0.02), "Ignition key: click to start the diesel, right-click to stop it (I)", "KEY", k, Vector3(0, 0, 0.012))
	label(pan, "OFF   ON   START", Vector3(0.11, 0.0, 0.004), 0.007)
	button(pan, Vector3(0.11, -0.115, 0.008), 0.07, 0.03, "HORN", "Horn (B)", "HORN")
	# light switches and the bilge pump on the left
	sw.NAV = toggle(pan, Vector3(-0.82, -0.05, 0.0), "NAV", "Navigation lights (L)", "NAV")
	sw.DECK = toggle(pan, Vector3(-0.75, -0.05, 0.0), "DECK", "Deck floodlight", "DECK")
	sw.BILGE = toggle(pan, Vector3(-0.68, -0.05, 0.0), "BILGE", "Bilge pump", "BILGE")
	label(pan, "LJÓS · LIGHTS", Vector3(-0.75, 0.04, 0.004), 0.009, Color(0.7, 0.72, 0.75))
	# --- the chart plotter
	mb.xf = pan.transform
	mb.box(Vector3(scr_size.x + 0.05, scr_size.y + 0.05, 0.03), Vector3(-0.3, 0.0, 0.008), Color(0.05, 0.05, 0.055))
	mb.xf = Transform3D.IDENTITY
	chart_img = Image.create(CW, CH, false, Image.FORMAT_RGB8)
	chart_img.fill(Color(0.02, 0.03, 0.04))
	chart_next = chart_img.duplicate()
	chart_tex = ImageTexture.create_from_image(chart_img)
	var scr := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = scr_size
	scr.mesh = q
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = chart_tex
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	scr.material_override = sm
	scr.position = Vector3(-0.3, 0.0, 0.025)
	pan.add_child(scr)
	screens.append([sm, Color(1, 1, 1)])
	marker = node(pan, Vector3(-0.3, 0.0, 0.027))
	var mk := glow(0xff5a1a)
	box(marker, Vector3(0.004, 0.018, 0.001), Vector3(0, 0.002, 0), mk)
	box(marker, Vector3(0.012, 0.003, 0.001), Vector3(0, -0.003, 0), mk)
	box(marker, Vector3(0.007, 0.003, 0.001), Vector3(0, 0.009, 0), mk)
	track_mesh = ImmediateMesh.new()
	var tr := MeshInstance3D.new()
	tr.mesh = track_mesh
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(0.95, 0.2, 0.85)
	tr.material_override = tm
	tr.position = Vector3(-0.3, 0.0, 0.026)
	pan.add_child(tr)
	plot_lbl = label(pan, "", Vector3(-0.3, -0.112, 0.028), 0.012, Color(0.95, 0.95, 0.9))
	plot_lbl.modulate = Color(0.1, 0.12, 0.14)
	plot_lbl.font_size = 40
	plot_lbl.pixel_size = 0.012 / 40.0
	range_lbl = label(pan, "", Vector3(-0.42, 0.112, 0.028), 0.01, Color(0.1, 0.12, 0.14))
	labels.append_array([plot_lbl, range_lbl])
	button(pan, Vector3(-0.07, 0.07, 0.008), 0.05, 0.035, "+", "Plotter: zoom in", "ZOOM_IN")
	button(pan, Vector3(-0.07, 0.025, 0.008), 0.05, 0.035, "-", "Plotter: zoom out", "ZOOM_OUT")
	label(pan, "SJÓKORT", Vector3(-0.3, 0.145, 0.004), 0.009, Color(0.7, 0.72, 0.75))
	# --- the wheel: eight spokes through a wooden rim, with handles
	var sp := node(pan, Vector3(0.45, -0.1, 0.14))
	wheel = node(sp, Vector3.ZERO)
	var teak := mat(0x7a5232, 0.55)
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.145; tor.outer_radius = 0.17; tor.rings = 32; tor.ring_segments = 8
	rim.mesh = tor
	rim.material_override = teak
	rim.rotation.x = PI / 2
	wheel.add_child(rim)
	for i in 8:
		var a := i * PI / 4
		var d := Vector3(sin(a), cos(a), 0)
		var spk := box(wheel, Vector3(0.016, 0.22, 0.016), d * 0.11, teak, Vector3(0, 0, -a))
		spk.name = "spoke"
		box(wheel, Vector3(0.026, 0.06, 0.026), d * 0.215, teak, Vector3(0, 0, -a))
	disc(wheel, 0.035, 0.05, Vector3.ZERO, mat(0x8a6a3a, 0.35, 0.7), 14)
	box(pan, Vector3(0.035, 0.035, 0.14), Vector3(0.45, -0.1, 0.07), mat(0x2a2c30, 0.4, 0.5))
	# --- the compass in its binnacle on the cover, right of the wheel
	var bn := node(self, Vector3(0.74, 1.19, -2.1))
	mb.cyl(0.075, 0.07, bn.position + Vector3(0, 0.035, 0), Color(0.12, 0.12, 0.13), Vector3.ZERO, 16)
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.068; sph.height = 0.068; sph.is_hemisphere = true; sph.radial_segments = 16; sph.rings = 6
	dome.mesh = sph
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.8, 0.9, 0.95, 0.15)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.roughness = 0.02
	dome.material_override = dm
	dome.position = Vector3(0, 0.07, 0)
	bn.add_child(dome)
	card = node(bn, Vector3(0, 0.085, 0))
	var cd := disc(card, 0.058, 0.004, Vector3.ZERO, mat(0x1c1d20, 0.5), 20)
	cd.rotation = Vector3.ZERO
	for p in [["N", Vector3(0, 0, -0.04), Color(1.0, 0.35, 0.25)], ["E", Vector3(0.04, 0, 0), Color(0.95, 0.95, 0.9)],
			["S", Vector3(0, 0, 0.04), Color(0.95, 0.95, 0.9)], ["W", Vector3(-0.04, 0, 0), Color(0.95, 0.95, 0.9)]]:
		var l := label(card, p[0], p[1] + Vector3(0, 0.003, 0), 0.022, p[2])
		l.rotation.x = -PI / 2
	box(bn, Vector3(0.004, 0.03, 0.004), Vector3(0, 0.1, -0.062), glow(0xf0f0e8))         # the lubber line, forward
	# --- the throttle: a single lever on the console's starboard end (ahead, neutral, astern)
	# (on the starboard wall, under your right hand from the helm chair)
	mb.box(Vector3(0.1, 0.12, 0.24), Vector3(0.85, 0.9, -1.5), Color(0.12, 0.12, 0.13))
	mb.box(Vector3(0.03, 0.2, 0.3), Vector3(0.895, 0.9, -1.5), Color(0.36, 0.25, 0.16))
	lever = node(self, Vector3(0.84, 0.96, -1.5))
	box(lever, Vector3(0.018, 0.2, 0.018), Vector3(0, 0.1, 0), mat(0xd8dde2, 0.2, 1.0))
	var kn := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = 0.02; ks.height = 0.04; ks.radial_segments = 12; ks.rings = 6
	kn.mesh = ks
	kn.material_override = mat(0x1a1b1d, 0.4)
	kn.position = Vector3(0, 0.21, 0)
	lever.add_child(kn)
	ctl(lever, Vector3(0.035, 0.13, 0.04), "Throttle: click for more ahead, right-click back toward astern (W / S)", "THROTTLE", kn, Vector3(0, 0.12, 0))
	var tl := label(self, "ÁFRAM     AFTUR", Vector3(0.79, 0.965, -1.5), 0.011)
	tl.rotation = Vector3(0, -PI / 2, 0)
	# --- on the shelf over the windows: the echo sounder, the VHF, the rudder indicator
	# (set into the overhead console's face, leaning down towards you)
	var oz := -LEN + 0.35 + 0.002
	var oy := H - 0.1
	var sf := node(self, Vector3(-0.32, oy, oz), Vector3(0.0, 0, 0))
	mb.box(Vector3(0.24, 0.17, 0.01), sf.position + Vector3(0, 0, 0.003), Color(0.06, 0.06, 0.065))
	snd_img = Image.create(64, 48, false, Image.FORMAT_RGB8)
	snd_img.fill(Color(0.02, 0.05, 0.12))
	snd_tex = ImageTexture.create_from_image(snd_img)
	var ss := MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(0.19, 0.13)
	ss.mesh = sq
	var ssm := StandardMaterial3D.new()
	ssm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ssm.albedo_texture = snd_tex
	ss.material_override = ssm
	ss.position = Vector3(0, 0.0, 0.009)
	sf.add_child(ss)
	screens.append([ssm, Color(1, 1, 1)])
	snd_lbl = label(sf, "", Vector3(0.06, 0.05, 0.011), 0.016, Color(1.0, 0.95, 0.4))
	labels.append(snd_lbl)
	label(sf, "DÝPTARMÆLIR", Vector3(-0.07, -0.075, 0.009), 0.007, Color(0.7, 0.72, 0.75))
	var vf := node(self, Vector3(0.1, oy, oz + 0.03))
	mb.box(Vector3(0.24, 0.1, 0.06), vf.position + Vector3(0, 0, -0.03), Color(0.1, 0.1, 0.11))
	box(vf, Vector3(0.1, 0.04, 0.004), Vector3(-0.04, 0.012, 0.0), glow(0x1c2a1a))
	vhf_lbl = label(vf, "", Vector3(-0.04, 0.012, 0.004), 0.026, Color(0.55, 1.0, 0.55))
	labels.append(vhf_lbl)
	button(vf, Vector3(0.045, 0.02, 0.004), 0.03, 0.02, "CH+", "VHF: channel up", "CH+")
	button(vf, Vector3(0.045, -0.006, 0.004), 0.03, 0.02, "CH-", "VHF: channel down", "CH-")
	button(vf, Vector3(0.085, 0.02, 0.004), 0.03, 0.02, "16", "VHF: back to channel 16, the calling and distress channel", "CH16")
	label(vf, "VHF  ·  RÁS 16", Vector3(-0.04, -0.03, 0.002), 0.008, Color(0.7, 0.72, 0.75))
	# the handset on its hook, its cord
	mb.box(Vector3(0.05, 0.1, 0.035), Vector3(0.28, oy - 0.1, oz + 0.02), Color(0.08, 0.08, 0.085))
	mb.rod(Vector3(0.28, oy - 0.15, oz + 0.02), Vector3(0.2, oy - 0.05, oz + 0.01), 0.006, Color(0.08, 0.08, 0.085))
	g.rudder = gauge(node(self, Vector3(0.5, oy, oz + 0.012)), Vector3.ZERO, 0.055, 130, 80, 8, 4,
		[[0.0, 0.5, Color(0.85, 0.2, 0.15)], [0.5, 1.0, Color(0.2, 0.8, 0.3)]], ["40", "0", "40"], "STÝRI")
	# --- the lights: side lights on the wheelhouse, the masthead light, the stern light, the floodlight
	for l in [["port", Vector3(-HW - 0.075, WIN1 + 0.08, -LEN + 0.3), 0xff2010], ["stbd", Vector3(HW + 0.075, WIN1 + 0.08, -LEN + 0.3), 0x20ff40],
			["mast", Vector3(0, H + 2.6, -0.77), 0xfff8e8]]:
		var m := glow(l[2])
		m.albedo_color = City.hexc(l[2]) * 2.2
		var lamp := box(self, Vector3(0.07, 0.12, 0.2) if l[0] != "mast" else Vector3(0.11, 0.15, 0.11), l[1], m)
		lamp.visible = false
		lamps[l[0]] = lamp
	deck_light = OmniLight3D.new()
	deck_light.position = Vector3(0, H + 0.1, 0.6)
	deck_light.omni_range = 9.0
	deck_light.light_energy = 1.6
	deck_light.light_color = Color(1.0, 0.95, 0.85)
	deck_light.visible = false
	add_child(deck_light)
	cabin_light = OmniLight3D.new()
	cabin_light.position = Vector3(0, H - 0.25, -1.1)
	cabin_light.omni_range = 2.6
	cabin_light.light_energy = 0.35
	cabin_light.light_color = Color(1.0, 0.92, 0.8)
	cabin_light.visible = false
	add_child(cabin_light)
	mb.commit(self, null, "panels")
	# only drawn near: the details inside don't matter from across the harbour
	_near_only(self)
	for l in lamps.values(): (l as GeometryInstance3D).visibility_range_end = 0.0

func _near_only(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D: (c as GeometryInstance3D).visibility_range_end = 70.0
		_near_only(c)

func powered() -> bool: return boat.engine

func press(act: String, dir: int) -> void:
	match act:
		"KEY":
			if dir > 0 and not boat.engine:
				if boat.fuel <= 0: boat.toast.emit("Out of diesel"); return
				boat.engine = true
				boat.toast.emit("The diesel coughs and settles into its thud. W/S throttle (it stays where you leave it), A/D the rudder")
			elif dir < 0 and boat.engine:
				boat.engine = false
				boat.throttle = 0.0
		"NAV": nav = not nav
		"DECK": deck = not deck
		"BILGE": bilge = not bilge
		"HORN":
			boat.synth.horn = true
			get_tree().create_timer(0.8).timeout.connect(func(): boat.synth.horn = false)
		"THROTTLE": boat.throttle = clampf(boat.throttle + 0.15 * dir, -0.5, 1.0)
		"ZOOM_IN": range_i = maxi(0, range_i - 1); _row = -1
		"ZOOM_OUT": range_i = mini(RANGES.size() - 1, range_i + 1); _row = -1
		"CH+": vhf_ch = (vhf_ch % 88) + 1
		"CH-": vhf_ch = ((vhf_ch + 86) % 88) + 1
		"CH16": vhf_ch = 16
	boat.synth.play("click")

func release() -> void:
	pass

## Heading in degrees, 0 north (the world's -Z), 90 east (+X).
func bearing() -> float:
	return fposmod(rad_to_deg(atan2(sin(boat.yaw), -cos(boat.yaw))), 360.0)

func update(dt: float) -> void:
	var on := powered()
	var rpm := (650.0 + 1550.0 * absf(boat.throttle)) if on else 0.0
	eng_temp = move_toward(eng_temp, 80.0 if on else 8.0, dt * (1.2 if on else 0.2))
	set_needle(g.rpm, rpm / 2500.0)
	set_needle(g.temp, clampf((eng_temp - 40.0) / 80.0, 0, 1))
	set_needle(g.oil, (3.2 + 1.2 * absf(boat.throttle)) / 6.0 if on else 0.0)
	set_needle(g.fuel, boat.fuel)
	set_needle(g.rudder, 0.5 + 0.5 * clampf(boat.rudder, -1, 1))
	wheel.rotation.z = -boat.rudder * 2.6
	lever.rotation.x = -boat.throttle * 0.75
	key_n.rotation.z = -0.5 if on else 0.4
	for k in sw: (sw[k] as Node3D).rotation.x = -0.5 if get(k.to_lower()) else 0.5
	for k in lamps: (lamps[k] as Node3D).visible = nav and on
	deck_light.visible = deck and on
	cabin_light.visible = active_view
	# the compass card stays level and north, whatever the boat does
	card.global_basis = Basis.IDENTITY
	for s in screens: (s[0] as StandardMaterial3D).albedo_color = s[1] if on else Color(0.02, 0.02, 0.025)
	for l in labels: (l as Label3D).visible = on
	var near := active_view or (cam != null and cam.global_position.distance_to(global_position) < 25.0)
	if on and near:
		_plotter(dt)
		_sounder(dt)
	if on:
		vhf_lbl.text = "%02d" % vhf_ch
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.6))
	elif not hover.is_empty():
		set_hover({})

# ---------- the chart plotter ----------
func _plotter(dt: float) -> void:
	var here := Vector2(boat.global_position.x, boat.global_position.z)
	var R: float = RANGES[range_i]
	# start a new chart when the boat nears the edge of this one, or the range changed
	if _row < 0 and (chart_c == Vector2.INF or absf(chart_r - R) > 1.0 or (here - chart_c).length() > R * 0.4):
		_row = 0
		_next_c = here
		_next_r = R
	if _row >= 0:
		var rows := 4
		var hz := _next_r * float(CH) / CW
		for j in range(_row, mini(CH, _row + rows)):
			var wz := _next_c.y + (float(j) / (CH - 1) - 0.5) * 2.0 * hz
			for i in CW:
				var wx := _next_c.x + (float(i) / (CW - 1) - 0.5) * 2.0 * _next_r
				chart_next.set_pixel(i, j, _chart_colour(wx, wz))
		_row += rows
		if _row >= CH:
			_row = -1
			var t := chart_img
			chart_img = chart_next
			chart_next = t
			chart_tex.update(chart_img)
			chart_c = _next_c
			chart_r = _next_r
	if chart_c == Vector2.INF: return
	# the boat on it, the track behind
	var hz2 := chart_r * float(CH) / CW
	var rel := here - chart_c
	marker.position = Vector3(-0.3 + rel.x / (2.0 * chart_r) * scr_size.x, -rel.y / (2.0 * hz2) * scr_size.y, 0.027)
	marker.rotation.z = -deg_to_rad(bearing())
	_track_t -= dt
	if _track_t <= 0.0:
		_track_t = 2.0
		if track.is_empty() or (track[track.size() - 1] as Vector2).distance_to(here) > 4.0:
			track.append(here)
			if track.size() > 120: track.pop_front()
		track_mesh.clear_surfaces()
		var pts := []
		for p: Vector2 in track:
			var r: Vector2 = p - chart_c
			if absf(r.x) < chart_r and absf(r.y) < hz2:
				pts.append(Vector3(r.x / (2.0 * chart_r) * scr_size.x, -r.y / (2.0 * hz2) * scr_size.y, 0))
		if pts.size() >= 2:
			track_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
			for p in pts: track_mesh.surface_add_vertex(p)
			track_mesh.surface_end()
	_lbl_t -= dt
	if _lbl_t <= 0.0:
		_lbl_t = 0.25
		var d := City.WATER_Y - City.land_y(here.x, here.y)
		plot_lbl.text = "DÝPI %.1f m   %.1f kn   %03d°" % [maxf(0.0, d), boat.knots(), roundi(bearing()) % 360]
		range_lbl.text = ("%d m" % roundi(chart_r)) if chart_r < 1000.0 else ("%.1f km" % (chart_r / 1000.0))

func _chart_colour(x: float, z: float) -> Color:
	var y := City.land_y(x, z)
	var d := City.WATER_Y - y
	if d <= 0.0:
		# land: buff, a little darker up the hills; the shore line dark
		if d > -0.6: return Color(0.28, 0.24, 0.16)
		return Color(0.86, 0.78, 0.55).darkened(clampf(-d / 400.0, 0.0, 0.35))
	# the sea in depth bands (the band edges read as contours)
	if d < 2.0: return Color(0.55, 0.78, 0.86)
	if d < 5.0: return Color(0.62, 0.84, 0.92)
	if d < 10.0: return Color(0.72, 0.89, 0.95)
	if d < 20.0: return Color(0.82, 0.93, 0.97)
	if d < 50.0: return Color(0.9, 0.96, 0.99)
	return Color(0.97, 0.99, 1.0)

# ---------- the echo sounder ----------
func _sounder(dt: float) -> void:
	_snd_t -= dt
	if _snd_t > 0.0: return
	_snd_t = 0.2
	var p := boat.global_position
	var d := maxf(0.5, City.WATER_Y - City.land_y(p.x, p.z))
	# the range steps so the bottom stays on the screen
	for r in [10.0, 20.0, 50.0, 100.0, 200.0, 400.0]:
		snd_range = r
		if d < r * 0.85: break
	snd_img.blit_rect(snd_img, Rect2i(1, 0, 63, 48), Vector2i(0, 0))
	var bottom := int(d / snd_range * 47.0)
	var rng := randf()
	for j in 48:
		var c := Color(0.02, 0.06, 0.16)
		if j > bottom: c = Color(0.55, 0.2, 0.08).darkened(clampf(float(j - bottom) / 14.0, 0.0, 0.7))
		elif j == bottom or j == bottom - 1: c = Color(0.95, 0.3, 0.12)
		elif j < 2: c = Color(0.15, 0.3, 0.6)        # the surface clutter
		snd_img.set_pixel(63, j, c)
	# now and then a fish, or a shoal, in mid-water
	if d > 8.0 and rng < 0.12:
		var fj := int(randf_range(0.3, 0.9) * bottom)
		for k in randi_range(1, 4):
			snd_img.set_pixel(63, clampi(fj + k - 2, 2, bottom - 2), Color(1.0, 0.85, 0.2) if k % 2 == 0 else Color(0.95, 0.45, 0.15))
	snd_tex.update(snd_img)
	snd_lbl.text = "%.1f" % d

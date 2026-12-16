class_name XF41Cockpit
extends JetCockpit
## The XF-41's cockpit. A dashboard that wraps round you in one sculpted sweep, a panoramic display
## across the middle with the flight, navigation and weapons pages, a systems display to the left,
## the mission display to the right, a standby instrument, the HUD on its combiner over the
## glareshield, the side consoles angled up to your hands: the throttle to the left, the side-stick
## to the right. Charcoal and gunmetal, rubber on the grips; ice-blue displays, amber cautions, red
## warnings, a cyan glow under the glareshield's lip that you dim with the INT LT knob.
##
## All five displays are drawn into ONE small 2D viewport (Displays, below) and each screen shows
## its part of it, so there's one render target for the lot, updated only while you're in the seat
## with the power on, and a dozen times a second at that. Everything you can see you can click:
## the list is in press(). Cabin space: +X right, +Y up (the aircraft's own heights), -Z forward;
## the node sits at (0, 0, 4.65) in the aircraft, turned round.

const PILOT_EYE := Vector3(0.0, 3.02, 0.0)
const VP := Vector2i(1024, 640)
# regions of the viewport: x, y, w, h
const R_CENTRE := Rect2(0, 0, 896, 320)
const R_STBY := Rect2(896, 0, 128, 128)
const R_LEFT := Rect2(0, 320, 384, 320)
const R_RIGHT := Rect2(384, 320, 384, 320)
const R_HUD := Rect2(768, 320, 256, 320)
const PAGES := ["FLT", "NAV", "WPN"]

var xf                                  # the XF41
var vp: SubViewport
var disp: Control
var screens: Array = []                 # [material, region, is_hud]
var page := 0
var map_km := 6.0
var wpt := 0
var int_lt := 0.6
var inst_brt := 0.9
var hud_brt := 0.85
var night := false
var radio_ch := 0
var stick_n: Node3D
var thr_x: Node3D
var gear_x: Node3D
var canopy_n2: Node3D
var knobs := {}                         # act -> node
var leds := {}                          # name -> material
var lamp_mc: StandardMaterial3D
var lamp_mw: StandardMaterial3D
var strip_m: StandardMaterial3D
var flood: OmniLight3D
var _redraw := 0.0

func setup(j: Jet) -> void:
	jet = j
	xf = j
	var charcoal := Color(0.14, 0.15, 0.165)
	var gunmetal := Color(0.23, 0.245, 0.265)
	var black := Color(0.06, 0.065, 0.07)
	var rubber := Color(0.09, 0.09, 0.095)
	var mb := MeshBatch.new()
	# --- the displays, all from the one viewport
	vp = SubViewport.new()
	vp.size = VP
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	disp = Displays.new()
	disp.ck = self
	disp.size = Vector2(VP)
	vp.add_child(disp)
	# --- the tub, its floor, the sills with the canopy's locks along them
	mb.box(Vector3(0.94, 0.03, 3.2), Vector3(0, 2.05, -0.55), black)
	for sx: float in [-1.0, 1.0]:
		mb.box(Vector3(0.03, 0.82, 3.2), Vector3(sx * 0.47, 2.46, -0.55), charcoal)
		mb.box(Vector3(0.07, 0.04, 3.1), Vector3(sx * 0.48, 2.755, -0.55), gunmetal)
		for z: float in [0.55, -0.25, -1.05]:
			mb.box(Vector3(0.05, 0.05, 0.08), Vector3(sx * 0.46, 2.79, z), Color(0.5, 0.52, 0.55))
			mb.box(Vector3(0.02, 0.03, 0.05), Vector3(sx * 0.44, 2.82, z - 0.02), Color(0.75, 0.6, 0.1))
	# --- the seat: the pan, a tall back and headrest, the ejection handle between your knees
	mb.box(Vector3(0.48, 0.1, 0.48), Vector3(0, 2.38, 0.05), charcoal)
	mb.box(Vector3(0.5, 0.75, 0.12), Vector3(0, 2.78, 0.38), charcoal, Vector3(0.14, 0, 0))
	mb.box(Vector3(0.34, 0.36, 0.14), Vector3(0, 3.28, 0.45), black, Vector3(0.1, 0, 0))
	mb.box(Vector3(0.36, 0.05, 0.12), Vector3(0, 3.48, 0.45), Color(0.55, 0.12, 0.1))
	for sx: float in [-1.0, 1.0]:
		mb.box(Vector3(0.06, 0.65, 0.1), Vector3(sx * 0.27, 2.78, 0.34), gunmetal, Vector3(0.14, 0, 0))
	for k in 5:
		mb.box(Vector3(0.022, 0.08, 0.022), Vector3(-0.05 + k * 0.025, 2.47, -0.24), Color(0.95, 0.78, 0.1) if k % 2 == 0 else black)
	# --- the side consoles, sloping up to your hands
	for sx: float in [-1.0, 1.0]:
		mb.xf = Transform3D(Basis.from_euler(Vector3(0, 0, sx * 0.22)), Vector3(sx * 0.35, 2.52, -0.25))
		mb.box(Vector3(0.22, 0.04, 1.1), Vector3.ZERO, gunmetal)
		mb.box(Vector3(0.2, 0.005, 1.06), Vector3(0, 0.021, 0), black)
		mb.xf = Transform3D.IDENTITY
		mb.box(Vector3(0.2, 0.42, 1.1), Vector3(sx * 0.37, 2.29, -0.25), charcoal)
	# --- the instrument panel: three facets wrapping round you, leaning back, the displays set in
	# them; below, the knee panel down to the floor
	var tilt := -0.32
	var pc := node(self, Vector3(0, 2.7, -0.66), Vector3(tilt, 0, 0))
	mb.xf = pc.transform
	mb.box(Vector3(0.7, 0.34, 0.05), Vector3(0, 0, -0.03), charcoal)
	mb.box(Vector3(0.66, 0.25, 0.02), Vector3(0, 0, -0.006), Color(0.03, 0.03, 0.035))
	mb.box(Vector3(0.7, 0.025, 0.06), Vector3(0, 0.17, -0.03), gunmetal)
	mb.xf = Transform3D.IDENTITY
	_screen(pc, Vector2(0.62, 0.2214), Vector3(0, 0.0, 0.006), R_CENTRE, false)
	var osb := ["FLT", "NAV", "WPN", "ZM-", "ZM+", "WPT"]
	var osb_act := ["PG_FLT", "PG_NAV", "PG_WPN", "ZOOM_OUT", "ZOOM_IN", "WPT"]
	var osb_tip := ["Display: flight page", "Display: navigation map", "Display: weapons and loadout", "Map: zoom out", "Map: zoom in", "Navigation: next waypoint (right-click back)"]
	for i in 6:
		button(pc, Vector3(-0.25 + i * 0.1, -0.138, 0.004), 0.07, 0.02, osb[i], osb_tip[i], osb_act[i])
	mb.box(Vector3(0.74, 0.5, 0.4), Vector3(0, 2.3, -0.82), black)
	for side: float in [-1.0, 1.0]:
		var a := side * 0.62
		var sc := node(self, Vector3(side * 0.43, 2.68, -0.52), Vector3(tilt, -a, 0))
		mb.xf = sc.transform
		mb.box(Vector3(0.27, 0.3, 0.05), Vector3(0, 0, -0.03), charcoal)
		mb.box(Vector3(0.23, 0.2, 0.02), Vector3(0, 0.01, -0.006), Color(0.03, 0.03, 0.035))
		mb.box(Vector3(0.27, 0.025, 0.06), Vector3(0, 0.15, -0.03), gunmetal)
		mb.xf = Transform3D.IDENTITY
		mb.box(Vector3(0.26, 0.45, 0.3), Vector3(side * 0.47, 2.3, -0.62), black)
		_screen(sc, Vector2(0.21, 0.175), Vector3(0, 0.01, 0.006), R_LEFT if side < 0 else R_RIGHT, false)
		if side > 0:
			button(sc, Vector3(-0.08, -0.105, 0.004), 0.05, 0.018, "TGT", "Designate the next target (T)", "TGT")
			button(sc, Vector3(-0.027, -0.105, 0.004), 0.05, 0.018, "WPN", "Weapon: cannon / rockets (X)", "WPN")
			button(sc, Vector3(0.027, -0.105, 0.004), 0.05, 0.018, "RUN", "Raven Run: start or abandon the timed course", "MSN")
			button(sc, Vector3(0.08, -0.105, 0.004), 0.05, 0.018, "RST", "Training: reset the score", "RESET")
		else:
			button(sc, Vector3(-0.05, -0.105, 0.004), 0.08, 0.018, "DAY/NT", "Displays: night mode", "NIGHT")
			button(sc, Vector3(0.05, -0.105, 0.004), 0.08, 0.018, "RADIO", "Radio: on / off", "RADIO")
	# the glareshield: a low hood over the panel, its lip lit from under in cyan
	mb.box(Vector3(0.78, 0.035, 0.3), Vector3(0, 2.885, -0.76), black)
	for side: float in [-1.0, 1.0]:
		mb.box(Vector3(0.3, 0.035, 0.26), Vector3(side * 0.5, 2.86, -0.62), black, Vector3(0, -side * 0.62, side * 0.06))
	strip_m = glow(0x2ad8ff)
	box(self, Vector3(0.74, 0.008, 0.01), Vector3(0, 2.864, -0.612), strip_m)
	# the HUD: its projector on the hood, two short posts, the combiner glass
	mb.box(Vector3(0.16, 0.05, 0.14), Vector3(0, 2.925, -0.78), black)
	for sx: float in [-1.0, 1.0]:
		mb.box(Vector3(0.01, 0.06, 0.01), Vector3(sx * 0.085, 2.96, -0.75), gunmetal)
	# the standby instrument, small and square, low on the left of the panel; the HUD on its combiner
	var sb := node(self, Vector3(-0.3, 2.53, -0.6), Vector3(tilt, 0.2, 0))
	mb.xf = sb.transform
	mb.box(Vector3(0.09, 0.09, 0.025), Vector3(0, 0, -0.012), Color(0.03, 0.03, 0.035))
	mb.xf = Transform3D.IDENTITY
	_screen(sb, Vector2(0.075, 0.075), Vector3(0, 0, 0.002), R_STBY, false)
	var hud_n := node(self, Vector3(0, 3.04, -0.74), Vector3(-0.15, 0, 0))
	_screen(hud_n, Vector2(0.16, 0.2), Vector3.ZERO, R_HUD, true)
	# the master caution and warning, on the hood's lip either side of the HUD: click to acknowledge
	lamp_mc = glow(0x3a2a08)
	lamp_mw = glow(0x3a0808)
	for spec in [[-0.2, lamp_mc, "CAUTION"], [0.2, lamp_mw, "WARN"]]:
		var lp := box(self, Vector3(0.07, 0.03, 0.012), Vector3(spec[0], 2.92, -0.615), spec[1], Vector3(-0.2, 0, 0))
		ctl(lp.get_parent(), Vector3(0.036, 0.017, 0.015), "Master caution / warning: acknowledge (Y)", "ACK", lp, lp.position)
		var l := label(self, spec[2], Vector3(spec[0], 2.92, -0.607), 0.011, Color(0.1, 0.08, 0.05))
		l.rotation.x = -0.2
	# --- left console: power, engines, lights, canopy, assist; the throttle
	var lc := node(self, Vector3(-0.35, 2.545, -0.25), Vector3(-PI / 2, 0, 0.22))
	toggle(lc, Vector3(-0.05, 0.42, 0.006), "PWR", "Main power: the displays boot", "PWR")
	toggle(lc, Vector3(0.0, 0.42, 0.006), "ENG", "Engines: start / stop (I)", "START")
	toggle(lc, Vector3(0.05, 0.42, 0.006), "ASSIST", "Flight assist: wings level, height hold, stall guard (J)", "ASSIST")
	toggle(lc, Vector3(-0.05, 0.32, 0.006), "EXT LT", "Exterior lights: nav and strobes (L)", "EXTLT")
	toggle(lc, Vector3(0.0, 0.32, 0.006), "LDG LT", "Landing light (with the gear down)", "LDGLT")
	_knob(lc, Vector3(0.0, 0.2, 0.006), "INT LT", "Interior lighting (right-click dimmer)", "INTLT")
	_knob(lc, Vector3(-0.055, 0.2, 0.006), "INST", "Display brightness (right-click dimmer)", "INSTBRT")
	var cn := node(lc, Vector3(0.06, 0.2, 0.006))
	box(cn, Vector3(0.014, 0.05, 0.014), Vector3(0, 0, 0.025), mat(0x8a9098, 0.3, 0.8))
	var ch := box(cn, Vector3(0.04, 0.02, 0.025), Vector3(0, 0, 0.05), mat(0xd8b020, 0.5))
	ctl(cn, Vector3(0.02, 0.015, 0.03), "Canopy: open / close (O)", "CANOPY", ch, Vector3(0, 0, 0.04))
	canopy_n2 = cn
	label(lc, "CANOPY", Vector3(0.06, 0.16, 0.003), 0.008, Color(0.75, 0.85, 0.95))
	thr_x = node(self, Vector3(-0.37, 2.6, -0.12))
	var tg := box(thr_x, Vector3(0.05, 0.08, 0.1), Vector3(0, 0.1, -0.02), mat(0x1a1b1c, 0.8))
	box(thr_x, Vector3(0.025, 0.1, 0.03), Vector3(0, 0.04, 0), mat(0x3a3f45, 0.4, 0.6))
	box(thr_x, Vector3(0.012, 0.012, 0.012), Vector3(0.02, 0.135, -0.05), glow(0xd02020))
	ctl(thr_x, Vector3(0.03, 0.06, 0.055), "Throttle: click forward, right-click back (Space / Shift; full = afterburner)", "THROTTLE", tg, Vector3(0, 0.08, -0.02))
	# the gear lever, its wheel-shaped knob, on the panel's left wing
	gear_x = node(self, Vector3(-0.36, 2.46, -0.5), Vector3(0, 0.5, 0))
	box(gear_x, Vector3(0.012, 0.012, 0.09), Vector3(0, 0, 0.045), mat(0x8a9098, 0.3, 0.8))
	var gk := disc(gear_x, 0.022, 0.016, Vector3(0, 0, 0.095), mat(0xe8e8e0, 0.6), 14)
	ctl(gear_x, Vector3(0.025, 0.025, 0.06), "Landing gear (G)", "GEAR", gk, Vector3(0, 0, 0.06))
	leds.GEAR = glow(0x0a2a0a)
	box(self, Vector3(0.02, 0.012, 0.01), Vector3(-0.3, 2.5, -0.585), leds.GEAR, Vector3(0, 0.5, 0))
	# --- right console: radio, navigation, camera, HUD; the side-stick
	var rc := node(self, Vector3(0.35, 2.545, -0.25), Vector3(-PI / 2, 0, -0.22))
	_knob(rc, Vector3(-0.05, 0.42, 0.006), "CH", "Radio channel (right-click back)", "CH")
	_knob(rc, Vector3(0.0, 0.42, 0.006), "WPT", "Navigation waypoint (right-click back)", "WPT")
	_knob(rc, Vector3(0.05, 0.42, 0.006), "CAM", "Outside camera for V: chase, close, low, wingman", "CAM")
	_knob(rc, Vector3(-0.05, 0.2, 0.006), "HUD", "HUD brightness (right-click dimmer)", "HUDBRT")
	toggle(rc, Vector3(0.0, 0.32, 0.006), "NIGHT", "Displays: night mode", "NIGHT")
	toggle(rc, Vector3(0.05, 0.32, 0.006), "RADIO", "Radio: on / off", "RADIO")
	stick_n = node(self, Vector3(0.36, 2.58, -0.2))
	box(stick_n, Vector3(0.02, 0.08, 0.02), Vector3(0, 0.04, 0), mat(0x3a3f45, 0.4, 0.6))
	var sg := box(stick_n, Vector3(0.042, 0.11, 0.05), Vector3(0, 0.13, 0), mat(0x141516, 0.85))
	box(stick_n, Vector3(0.014, 0.025, 0.014), Vector3(0, 0.17, -0.03), mat(0xb01818, 0.5))
	box(stick_n, Vector3(0.02, 0.01, 0.02), Vector3(0, 0.193, -0.005), mat(0x2a2c30, 0.6))
	ctl(stick_n, Vector3(0.025, 0.07, 0.03), "Side-stick (W/S A/D)  ·  click: fire the selected weapon once", "FIRE", sg, Vector3(0, 0.12, 0))
	# labels on the consoles' faces, backlit
	label(lc, "PWR    ENG   ASSIST", Vector3(0.0, 0.455, 0.003), 0.008, Color(0.75, 0.88, 1.0))
	label(lc, "EXT LT  LDG LT", Vector3(-0.025, 0.355, 0.003), 0.008, Color(0.75, 0.88, 1.0))
	label(lc, "INST   INT LT", Vector3(-0.03, 0.235, 0.003), 0.008, Color(0.75, 0.88, 1.0))
	label(rc, "CH     WPT    CAM", Vector3(0.0, 0.455, 0.003), 0.008, Color(0.75, 0.88, 1.0))
	label(rc, "NIGHT  RADIO", Vector3(0.025, 0.355, 0.003), 0.008, Color(0.75, 0.88, 1.0))
	label(rc, "HUD", Vector3(-0.05, 0.235, 0.003), 0.008, Color(0.75, 0.88, 1.0))
	mb.commit(self, null, "pit")
	# a little cyan light to see the pit by at night (dimmed with INT LT)
	flood = OmniLight3D.new()
	flood.position = Vector3(0, 2.95, -0.45)
	flood.omni_range = 1.4
	flood.light_color = Color(0.5, 0.85, 1.0)
	flood.shadow_enabled = false
	add_child(flood)
	for c in find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _screen(parent: Node3D, sz: Vector2, at: Vector3, region: Rect2, hud: bool) -> void:
	var scr := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = sz
	scr.mesh = qm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = vp.get_texture()
	sm.uv1_scale = Vector3(region.size.x / VP.x, region.size.y / VP.y, 1)
	sm.uv1_offset = Vector3(region.position.x / VP.x, region.position.y / VP.y, 0)
	if hud:
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	scr.material_override = sm
	scr.position = at
	scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(scr)
	screens.append([sm, region, hud])

func _knob(parent: Node3D, pos: Vector3, txt: String, tip: String, act: String) -> void:
	var k := node(parent, pos)
	var d := disc(k, 0.016, 0.018, Vector3(0, 0, 0.009), mat(0x1a1b1d, 0.7), 14)
	box(k, Vector3(0.004, 0.012, 0.004), Vector3(0, 0.008, 0.02), glow(0xf2f2ee))
	ctl(k, Vector3(0.018, 0.018, 0.015), tip, act, d, Vector3(0, 0, 0.01))
	knobs[act] = k

func press(act: String, dir: int) -> void:
	match act:
		"PWR":
			xf.power = not xf.power
			xf.boot_t = 0.0
			if not xf.power: xf.engine = false
			jet.toast.emit("Main power " + ("on: displays starting" if xf.power else "off"))
		"START":
			if not xf.power:
				xf.power = true
				xf.boot_t = 0.0
			jet.start_stop()
		"ASSIST":
			xf.assist = not xf.assist
			jet.toast.emit("Flight assist " + ("on" if xf.assist else "off: it's all yours"))
		"EXTLT": jet.lights = not jet.lights
		"LDGLT": xf.landing_on = not xf.landing_on
		"INTLT": int_lt = clampf(int_lt + 0.2 * dir, 0.0, 1.0)
		"INSTBRT": inst_brt = clampf(inst_brt + 0.15 * dir, 0.25, 1.0)
		"HUDBRT": hud_brt = clampf(hud_brt + 0.15 * dir, 0.0, 1.0)
		"NIGHT": night = not night
		"CANOPY":
			if not xf.canopy_want and jet.vel.length() > 25.0:
				jet.toast.emit("Not at this speed")
			else:
				xf.canopy_want = not xf.canopy_want
		"GEAR": jet.toggle_gear()
		"THROTTLE": jet.throttle = clampf(jet.throttle + 0.1 * dir, 0.0, 1.0)
		"PG_FLT": page = 0
		"PG_NAV": page = 1
		"PG_WPN": page = 2
		"ZOOM_IN": map_km = maxf(1.5, map_km / 2.0)
		"ZOOM_OUT": map_km = minf(48.0, map_km * 2.0)
		"WPT": wpt = posmod(wpt + dir, maxi(1, xf.waypoints().size()))
		"CH":
			radio_ch = posmod(radio_ch + dir, JetCockpit.STATIONS.size())
			jet.synth.station = radio_ch
		"RADIO": jet.synth.radio_on = not jet.synth.radio_on
		"CAM":
			xf.cam_mode = posmod(xf.cam_mode + dir, XF41.CAMS.size())
			jet.toast.emit("Outside camera (V): " + XF41.CAMS[xf.cam_mode])
		"TGT": xf.cycle_target()
		"WPN": xf.weapon = 1 - xf.weapon
		"MSN": xf.start_mission()
		"RESET": xf.score = 0; xf.hits = 0
		"ACK": xf.ack()
		"FIRE":
			if xf.weapon == 1: xf.fire_rocket()
			else: xf.trigger = true; get_tree().create_timer(0.25).timeout.connect(func(): xf.trigger = false)
		"NOZZLE": pass
	jet.synth.play("click")

func release() -> void:
	pass

func aim_at_panel() -> void:
	pass

func update(dt: float) -> void:
	# the moving things: they follow the aircraft even with nobody looking
	thr_x.rotation.x = -jet.throttle * 0.6
	gear_x.rotation.x = -0.5 if jet.gear else 0.5
	canopy_n2.rotation.x = -0.6 if xf.canopy_want else 0.3
	var ein := 0.0
	var ain := 0.0
	if not jet.bot.is_empty():
		ein = jet.bot.get("ein", 0.0); ain = jet.bot.get("ain", 0.0)
	stick_n.rotation = stick_n.rotation.lerp(Vector3(-ein * 0.25, 0, -ain * 0.28), 0.3)
	var on: bool = visible and xf.power
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not visible: return
	# brightness: the displays (dark with no power), the HUD, the cyan strip and the flood
	for s in screens:
		var m: StandardMaterial3D = s[0]
		var b: float = (hud_brt if s[2] else inst_brt) if xf.power else 0.0
		m.albedo_color = Color(b, b, b, b if s[2] else 1.0) * (1.15 if not s[2] else 1.0)
		if not s[2] and not xf.power: m.albedo_color = Color(0.02, 0.022, 0.025)
	strip_m.albedo_color = Color(0.16, 0.85, 1.0) * (int_lt * 1.4 if xf.power else 0.0)
	flood.visible = xf.power and int_lt > 0.05
	flood.light_energy = int_lt * 0.6
	var t := Time.get_ticks_msec() / 1000.0
	var unacked: bool = (xf.warning + "|" + xf.caution) != xf.acked
	lamp_mc.albedo_color = Color(1.6, 0.9, 0.1) if xf.caution != "" and unacked and fmod(t, 0.8) < 0.5 else Color(0.22, 0.15, 0.04)
	lamp_mw.albedo_color = Color(1.8, 0.15, 0.1) if xf.warning != "" and unacked and fmod(t, 0.5) < 0.3 else Color(0.22, 0.04, 0.03)
	(leds.GEAR as StandardMaterial3D).albedo_color = Color(0.3, 1.2, 0.3) if jet.gear_pos > 0.98 else (Color(1.4, 0.8, 0.1) if jet.gear_pos > 0.02 else Color(0.04, 0.1, 0.04))
	for k in knobs:
		var v := 0.0
		match k:
			"INTLT": v = int_lt
			"INSTBRT": v = inst_brt
			"HUDBRT": v = hud_brt
			"CH": v = radio_ch / 6.0
			"WPT": v = wpt / 8.0
			"CAM": v = xf.cam_mode / 4.0
		(knobs[k] as Node3D).rotation.z = -v * 4.5 + 2.2
	_redraw -= dt
	if on and _redraw <= 0.0:
		_redraw = 1.0 / 15.0
		disp.queue_redraw()
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.2))
	elif not hover.is_empty():
		set_hover({})

func heading() -> float:
	var f: Vector3 = jet.global_basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


## Everything the displays show, drawn into the one viewport, region by region.
class Displays extends Control:
	var ck
	const ICE := Color(0.62, 0.9, 1.0)
	const CYAN := Color(0.2, 0.85, 1.0)
	const AMBER := Color(1.0, 0.72, 0.15)
	const RED := Color(1.0, 0.25, 0.2)
	const WHITE := Color(0.92, 0.96, 1.0)
	const GREEN := Color(0.4, 1.0, 0.55)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _bg(r: Rect2) -> void:
		var night: bool = ck.night
		draw_rect(r, Color(0.0, 0.0, 0.0) if night else Color(0.02, 0.05, 0.08))
		draw_rect(r.grow(-3), Color(0.1, 0.25, 0.32, 0.6) if not night else Color(0.05, 0.12, 0.15, 0.6), false, 1.0)

	func _c(c: Color) -> Color:
		return c.darkened(0.45) if ck.night else c

	func _t(p: Vector2, s: String, sz: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
		draw_string(ThemeDB.fallback_font, p, s, align, w, sz, _c(c))

	func _draw() -> void:
		if ck == null: return
		var xf = ck.xf
		var bt: float = xf.boot_t
		draw_rect(Rect2(0, 0, ck.VP.x, ck.VP.y), Color(0, 0, 0, 0))
		# the boot: each display wakes in turn, the maker's splash, the self-test, then the pages
		# (the centre first: its attitude picture runs over its edges, and the others paint over that)
		var regs := [[ck.R_CENTRE, 0.9], [ck.R_LEFT, 0.4], [ck.R_RIGHT, 1.4], [ck.R_STBY, 0.2]]
		for rr in regs:
			var r: Rect2 = rr[0]
			var t0: float = rr[1]
			if bt < t0: draw_rect(r, Color(0, 0, 0)); continue
			if bt < t0 + 2.2:
				_bg(r)
				var c := r.get_center()
				if r.size.x > 200:
					_t(Vector2(r.position.x, c.y - 26), "ASTERION AEROSPACE", 22, CYAN, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
					_t(Vector2(r.position.x, c.y + 4), "XF-41  NIGHTJAR  ·  MISSION SYSTEMS", 15, ICE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
				var f := clampf((bt - t0) / 2.2, 0, 1)
				draw_rect(Rect2(r.position.x + r.size.x * 0.2, c.y + 24, r.size.x * 0.6 * f, 4), _c(CYAN))
				continue
			if bt < t0 + 3.6:
				_bg(r)
				_t(r.position + Vector2(12, 28), "BIT IN PROGRESS", 16, AMBER)
				for k in 5:
					var ok := bt > t0 + 2.3 + k * 0.25
					_t(r.position + Vector2(12, 56 + k * 20), ["PWR BUS", "IMU", "AIR DATA", "DISPLAY", "WPN SIM"][k] + ("  ....  GO" if ok else "  ...."), 13, GREEN if ok else ICE)
				continue
			if r == ck.R_LEFT: _systems(r, xf)
			elif r == ck.R_CENTRE: [_flight, _nav, _weapons][ck.page].call(r, xf)
			elif r == ck.R_RIGHT: _mission(r, xf)
			else: _standby(r, xf)
		if bt > 3.0: _hud(ck.R_HUD, xf)

	# ---- the left display: engines, fuel, systems
	func _systems(r: Rect2, xf) -> void:
		_bg(r)
		var p := r.position
		_t(p + Vector2(12, 24), "SYS  ·  ENG", 16, CYAN)
		for k in 2:
			var c := p + Vector2(80 + k * 130, 110)
			var n2: float = xf.spool * (0.62 + 0.38 * xf.throttle)
			draw_arc(c, 46, PI * 0.75, PI * 2.25, 40, _c(Color(0.2, 0.35, 0.42)), 6.0)
			draw_arc(c, 46, PI * 0.75, PI * 0.75 + PI * 1.5 * n2, 40, _c(AMBER if xf.burner else CYAN), 6.0)
			_t(c + Vector2(-46, 8), "%d" % int(n2 * 100), 22, WHITE, HORIZONTAL_ALIGNMENT_CENTER, 92)
			_t(c + Vector2(-46, 30), "N2 %s" % ["L", "R"][k], 12, ICE, HORIZONTAL_ALIGNMENT_CENTER, 92)
		var egt := int(300 + xf.spool * (350 + 380 * xf.throttle) + (200 if xf.burner else 0))
		_t(p + Vector2(20, 190), "EGT  %d °C" % egt, 15, WHITE)
		_t(p + Vector2(20, 212), "FUEL %d kg" % int(xf.fuel * 8200), 15, AMBER if xf.fuel < 0.15 else WHITE)
		draw_rect(Rect2(p + Vector2(170, 200), Vector2(190, 10)), _c(Color(0.2, 0.3, 0.35)))
		draw_rect(Rect2(p + Vector2(170, 200), Vector2(190 * xf.fuel, 10)), _c(AMBER if xf.fuel < 0.15 else CYAN))
		var gear_s: String = "DOWN" if xf.gear_pos > 0.98 else ("UP" if xf.gear_pos < 0.02 else "TRANSIT")
		_t(p + Vector2(20, 240), "GEAR %s   CANOPY %s" % [gear_s, "OPEN" if xf.canopy_open > 0.02 else "LOCKED"], 14, GREEN if gear_s == "DOWN" else (AMBER if gear_s == "TRANSIT" else WHITE))
		_t(p + Vector2(20, 262), "HYD 4000 psi   ASSIST %s   AB %s" % ["ON" if xf.assist else "OFF", "LIT" if xf.burner else "--"], 13, ICE)
		var radio: String = ("RADIO " + JetCockpit.STATIONS[ck.radio_ch]) if xf.synth.radio_on else "RADIO OFF"
		_t(p + Vector2(20, 290), radio + "   CAM " + XF41.CAMS[xf.cam_mode], 13, ICE)

	# ---- the panoramic display: the flight page
	func _flight(r: Rect2, xf) -> void:
		_bg(r)
		var p := r.position
		var c := Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.52)
		# the attitude: sky over ground, rolled and pitched
		var b: Basis = xf.global_basis
		var pitch := rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0)))
		var bank: float = -xf._bank()
		var ppd := 4.0
		draw_set_transform(c, bank, Vector2.ONE)
		var hz := pitch * ppd
		draw_rect(Rect2(Vector2(-260, -400 + hz), Vector2(520, 400)), _c(Color(0.08, 0.28, 0.5)))
		draw_rect(Rect2(Vector2(-260, hz), Vector2(520, 400)), _c(Color(0.28, 0.2, 0.1)))
		draw_line(Vector2(-260, hz), Vector2(260, hz), _c(WHITE), 2.0)
		for L in range(-30, 35, 10):
			if L == 0: continue
			var y := hz - L * ppd
			draw_line(Vector2(-30, y), Vector2(30, y), _c(WHITE), 1.5)
			_t(Vector2(34, y + 5), str(L), 11, WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_rect(Rect2(c.x - 270, p.y, 20, r.size.y), Color(0.02, 0.05, 0.08))
		draw_line(c + Vector2(-60, 0), c + Vector2(-20, 0), _c(AMBER), 4.0)
		draw_line(c + Vector2(20, 0), c + Vector2(60, 0), _c(AMBER), 4.0)
		draw_circle(c, 4, _c(AMBER))
		# speed and height in their boxes, heading across the top
		var tas: float = xf.speed_kmh()
		_tape(Rect2(p + Vector2(16, 40), Vector2(150, 240)), tas, 50.0, "KM/H", "%d", WHITE)
		_tape(Rect2(p + Vector2(r.size.x - 166, 40), Vector2(150, 240)), xf.altitude(), 100.0, "M AGL", "%d", WHITE)
		var hd: float = ck.heading()
		_t(Vector2(c.x - 60, p.y + 26), "%03d°" % roundi(hd), 22, WHITE, HORIZONTAL_ALIGNMENT_CENTER, 120)
		_t(p + Vector2(16, 300), "M %.2f   G %.1f   AOA %d°   VS %+d m/s" % [xf.vel.length() / 340.0, xf.gload, roundi(xf._alpha()), roundi(xf.vel.y)], 14, ICE)
		_t(p + Vector2(r.size.x - 300, 300), "THR %d%%%s" % [roundi(xf.throttle * 100), "  AB" if xf.burner else ""], 14, AMBER if xf.burner else ICE)
		_pages(r)

	func _tape(r: Rect2, v: float, step: float, unit: String, fmt: String, col: Color) -> void:
		draw_rect(r, _c(Color(0.0, 0.03, 0.05, 0.85)))
		var mid := r.position.y + r.size.y * 0.5
		var pps := 0.9
		var base := floorf(v / step) * step
		for k in range(-4, 6):
			var val := base + k * step
			var y := mid - (val - v) * pps
			if y < r.position.y + 6 or y > r.end.y - 6: continue
			draw_line(Vector2(r.position.x, y), Vector2(r.position.x + 14, y), _c(ICE), 1.5)
			_t(Vector2(r.position.x + 18, y + 5), fmt % int(val), 13, ICE)
		draw_rect(Rect2(r.position.x, mid - 16, r.size.x, 32), _c(Color(0, 0, 0)))
		draw_rect(Rect2(r.position.x, mid - 16, r.size.x, 32), _c(col), false, 2.0)
		_t(Vector2(r.position.x + 8, mid + 8), fmt % int(v), 22, col)
		_t(Vector2(r.position.x + 4, r.end.y + 14), unit, 11, ICE)

	func _pages(r: Rect2) -> void:
		var names := ["FLT", "NAV", "WPN", "ZM-", "ZM+", "WPT"]
		for i in 6:
			var x := r.position.x + r.size.x * 0.5 + (-0.25 + i * 0.1) / 0.62 * r.size.x - 24
			var on: bool = i == ck.page
			_t(Vector2(x, r.end.y - 6), names[i], 12, CYAN if on else Color(0.5, 0.6, 0.65), HORIZONTAL_ALIGNMENT_CENTER, 48)

	# ---- the panoramic display: the navigation map, north up, the waypoints on it
	func _nav(r: Rect2, xf) -> void:
		_bg(r)
		var c := r.get_center()
		var p: Vector3 = xf.global_position
		var m_per_px: float = ck.map_km * 1000.0 / r.size.x
		var tex: Texture2D = xf.map_tex
		if tex:
			var k := 4.0 / m_per_px
			var src_c := Vector2(p.x - City.WORLD_X0, p.z - City.WORLD_Z0) / 4.0
			var half := r.size / k * 0.5
			draw_texture_rect_region(tex, r.grow(-4), Rect2(src_c - half, half * 2.0), _c(Color(0.55, 0.7, 0.82)))
		var wps: Array = xf.waypoints()
		for i in wps.size():
			var q: Vector2 = (wps[i][1] - Vector2(p.x, p.z)) / m_per_px + c
			if not r.grow(-6).has_point(q): continue
			var sel: bool = i == ck.wpt
			draw_rect(Rect2(q - Vector2(5, 5), Vector2(10, 10)), _c(AMBER if sel else CYAN), sel, 2.0)
			_t(q + Vector2(8, 4), wps[i][0], 12, AMBER if sel else ICE)
		for g in xf.gates:
			var gp: Vector3 = (g as Node3D).global_position
			var q2: Vector2 = (Vector2(gp.x, gp.z) - Vector2(p.x, p.z)) / m_per_px + c
			if r.grow(-6).has_point(q2): draw_circle(q2, 3, _c(Color(0.9, 0.5, 1.0)))
		# the aircraft, pointing its way
		var hd := deg_to_rad(ck.heading())
		var dir := Vector2(sin(hd), -cos(hd))
		draw_colored_polygon(PackedVector2Array([c + dir * 12, c + dir.orthogonal() * 7 - dir * 7, c - dir.orthogonal() * 7 - dir * 7]), _c(WHITE))
		if not wps.is_empty():
			var w: Array = wps[ck.wpt % wps.size()]
			var d: Vector2 = w[1] - Vector2(p.x, p.z)
			var brg := fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
			_t(r.position + Vector2(14, 26), "WPT %d  %s  ·  %03d°  %.1f km" % [ck.wpt + 1, w[0], roundi(brg), d.length() / 1000.0], 16, AMBER)
		_t(Vector2(r.end.x - 120, r.position.y + 26), "%.1f km" % ck.map_km, 14, ICE)
		_pages(r)

	# ---- the panoramic display: the loadout
	func _weapons(r: Rect2, xf) -> void:
		_bg(r)
		var p := r.position
		_t(p + Vector2(16, 30), "STORES  ·  TRAINING SIMULATION", 18, CYAN)
		var c := Vector2(r.get_center().x, p.y + 170)
		# the aircraft from above, its stations
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -90), c + Vector2(26, -30), c + Vector2(150, 30), c + Vector2(150, 48), c + Vector2(30, 40),
			c + Vector2(40, 80), c + Vector2(-40, 80), c + Vector2(-30, 40), c + Vector2(-150, 48), c + Vector2(-150, 30), c + Vector2(-26, -30)]), _c(Color(0.12, 0.22, 0.28)))
		for i in XF41.RKT_MAX:
			var side := -1 if i % 2 == 0 else 1
			var x := side * (50 + (i / 2) * 22)
			var live: bool = i < xf.rockets
			draw_rect(Rect2(c + Vector2(x - 5, 10), Vector2(10, 34)), _c(WHITE if live else Color(0.25, 0.3, 0.33)), live)
		var gsel: bool = xf.weapon == 0
		_t(p + Vector2(40, 270), "GUN  %d" % xf.gun_rounds, 22, AMBER if gsel else ICE)
		_t(p + Vector2(r.size.x - 220, 270), "RKT  %d / %d" % [xf.rockets, XF41.RKT_MAX], 22, ICE if gsel else AMBER)
		var cd: float = 1.0 - xf.rkt_cd / 0.9
		draw_rect(Rect2(p + Vector2(r.size.x - 220, 280), Vector2(170, 6)), _c(Color(0.2, 0.3, 0.35)))
		draw_rect(Rect2(p + Vector2(r.size.x - 220, 280), Vector2(170 * cd, 6)), _c(GREEN if cd >= 1.0 else AMBER))
		_t(p + Vector2(40, 296), "SELECTED: " + ("CANNON" if gsel else "ROCKETS"), 14, WHITE)
		_t(p + Vector2(r.size.x * 0.5 - 140, 296), "rearm: stop by the hangar", 12, ICE)
		_pages(r)

	# ---- the right display: training and the Raven Run
	func _mission(r: Rect2, xf) -> void:
		_bg(r)
		var p := r.position
		_t(p + Vector2(12, 24), "MSN  ·  HRAFNSNES RANGE", 16, CYAN)
		_t(p + Vector2(12, 52), "SCORE %d   HITS %d" % [xf.score, xf.hits], 18, WHITE)
		var live := 0
		for tg in xf.targets:
			if (tg as Node3D).visible: live += 1
		_t(p + Vector2(12, 76), "TARGETS UP %d / %d" % [live, xf.targets.size()], 14, ICE)
		if xf.tgt_i >= 0 and xf.tgt_i < xf.targets.size():
			var d: float = (xf.targets[xf.tgt_i] as Node3D).global_position.distance_to(xf.global_position)
			_t(p + Vector2(12, 98), "DESIG T%d  %.1f km" % [xf.tgt_i + 1, d / 1000.0], 15, AMBER)
		else:
			_t(p + Vector2(12, 98), "DESIG --   (TGT)", 15, ICE)
		# a small plan of the range round the base: the targets and you
		var c := p + Vector2(r.size.x * 0.5, 190)
		var sc := 70.0 / 2500.0
		var me: Vector3 = xf.global_position
		var home: Vector3 = xf.home_p
		draw_arc(c, 70, 0, TAU, 40, _c(Color(0.2, 0.4, 0.5)), 1.0)
		for i in xf.targets.size():
			var tg: Node3D = xf.targets[i]
			var q: Vector2 = c + Vector2(tg.global_position.x - home.x, tg.global_position.z - home.z) * sc
			draw_circle(q, 3.0, _c((AMBER if i == xf.tgt_i else CYAN) if tg.visible else Color(0.3, 0.35, 0.4)))
		var mq: Vector2 = c + Vector2(me.x - home.x, me.z - home.z) * sc
		if mq.distance_to(c) < 75: draw_circle(mq, 4, _c(WHITE))
		if xf.mission_i >= 0:
			_t(p + Vector2(12, 286), "RAVEN RUN  GATE %d/%d  %s" % [xf.mission_i + 1, xf.gates.size(), XF41._clock(xf.mission_t)], 15, Color(0.95, 0.6, 1.0))
		else:
			_t(p + Vector2(12, 286), "RAVEN RUN  READY" + ("   BEST " + XF41._clock(xf.best_t) if xf.best_t < INF else ""), 14, ICE)
		if xf.warning != "": _t(p + Vector2(12, 120), "WARNING  " + xf.warning, 15, RED)
		elif xf.caution != "": _t(p + Vector2(12, 120), "CAUTION  " + xf.caution, 15, AMBER)

	# ---- the standby: a tiny attitude ball, speed and height
	func _standby(r: Rect2, xf) -> void:
		draw_rect(r, Color(0, 0, 0))
		var c := r.get_center()
		var b: Basis = xf.global_basis
		var pitch := rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0)))
		draw_set_transform(c, -xf._bank(), Vector2.ONE)
		draw_rect(Rect2(Vector2(-60, -120 + pitch * 1.5), Vector2(120, 120)), _c(Color(0.1, 0.3, 0.55)))
		draw_rect(Rect2(Vector2(-60, pitch * 1.5), Vector2(120, 120)), _c(Color(0.35, 0.22, 0.1)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 22)), Color(0, 0, 0))
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - 22), Vector2(r.size.x, 22)), Color(0, 0, 0))
		draw_line(c + Vector2(-24, 0), c + Vector2(24, 0), _c(AMBER), 3.0)
		_t(r.position + Vector2(4, 16), "%d" % int(xf.speed_kmh()), 13, WHITE)
		_t(r.position + Vector2(4, r.size.y - 6), "%d m" % int(xf.altitude()), 13, WHITE)

	# ---- the HUD: green-blue lines on the combiner, the world behind them
	func _hud(r: Rect2, xf) -> void:
		var c := r.get_center()
		var col := Color(0.35, 1.0, 0.85)
		var b: Basis = xf.global_basis
		var pitch := rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0)))
		var ppd := 9.0
		draw_set_transform(c, -xf._bank(), Vector2.ONE)
		for L in range(-20, 25, 5):
			var y := (pitch - L) * ppd
			if absf(y) > 140: continue
			var hw := 70.0 if L == 0 else 34.0
			draw_line(Vector2(-hw, y), Vector2(-12, y), col, 2.0 if L == 0 else 1.2)
			draw_line(Vector2(12, y), Vector2(hw, y), col, 2.0 if L == 0 else 1.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# the flight path marker: where the aircraft is actually going
		var v: Vector3 = xf.vel
		if v.length() > 20.0:
			var lv := b.inverse() * v.normalized()
			var fpm := c + Vector2(-rad_to_deg(atan2(lv.x, lv.z)), -rad_to_deg(atan2(lv.y, lv.z))) * ppd * Vector2(-1, 1)
			draw_arc(fpm, 7, 0, TAU, 16, col, 2.0)
			draw_line(fpm + Vector2(7, 0), fpm + Vector2(16, 0), col, 2.0)
			draw_line(fpm - Vector2(7, 0), fpm - Vector2(16, 0), col, 2.0)
			draw_line(fpm - Vector2(0, 7), fpm - Vector2(0, 13), col, 2.0)
		draw_line(c + Vector2(-6, 0), c + Vector2(6, 0), col, 1.5)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(8, 20), "%d" % int(xf.speed_kmh()), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(r.size.x - 70, 20), "%d" % int(xf.altitude()), HORIZONTAL_ALIGNMENT_RIGHT, 62, 18, col)
		draw_string(ThemeDB.fallback_font, Vector2(c.x - 30, r.end.y - 16), "%03d" % roundi(ck.heading()), HORIZONTAL_ALIGNMENT_CENTER, 60, 16, col)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(8, r.end.y - r.position.y - 16), ("GUN %d" % xf.gun_rounds) if xf.weapon == 0 else ("RKT %d" % xf.rockets), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
		# the designated target: a box where it is, or an arrow to it
		if xf.tgt_i >= 0 and xf.tgt_i < xf.targets.size():
			var tg: Node3D = xf.targets[xf.tgt_i]
			var lt: Vector3 = b.inverse() * (tg.global_position - xf.global_position)
			if lt.z > 1.0:
				var q := c + Vector2(rad_to_deg(atan2(lt.x, lt.z)) * -ppd, rad_to_deg(atan2(lt.y, lt.z)) * -ppd)
				if r.grow(-10).has_point(q):
					draw_rect(Rect2(q - Vector2(10, 10), Vector2(20, 20)), Color(1.0, 0.75, 0.2), false, 2.0)
				else:
					var d := (q - c).normalized()
					draw_line(c + d * 60, c + d * 90, Color(1.0, 0.75, 0.2), 3.0)
		if xf.warning != "" and fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4:
			draw_string(ThemeDB.fallback_font, Vector2(r.position.x, c.y + 60), xf.warning, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, Color(1.0, 0.3, 0.25))

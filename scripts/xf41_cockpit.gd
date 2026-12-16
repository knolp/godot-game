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
## with the power on, and up to 15 times a second at that. Everything you can see you can click:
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
const PAGES := ["FLT", "NAV", "WPN", "MTAC"]
const PORTRAIT := preload("res://assets/models/xf41/mtac.webp")
const CHATTER := [
	"Whoever parked a\nbike on runway 20,\nplease collect it.",
	"That raven is back.\nHe knows the door\ncode, Nightjar.",
	"Coffee machine is\nworking again. Keep\nthe brass rings out."
]

var xf                                  # the XF41
var vp: SubViewport
var displays: Array[Control] = []
var screens: Array = []                 # [material, region, is_hud]
var page := 0
var previous_page := 0
var transmission := 0
var call_time := 0.0
var caption := ""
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
	var rubber := Color("111923")
	var mb := MeshBatch.new()
	# --- the displays, all from the one viewport
	vp = SubViewport.new()
	vp.size = VP
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	# Separate clip rectangles prevent the rolled horizon or navigation
	# labels from spilling onto adjacent screens in the shared atlas.
	for region: Rect2 in [R_CENTRE,R_STBY,R_LEFT,R_RIGHT,R_HUD]:
		var clip := Control.new()
		clip.position = region.position
		clip.size = region.size
		clip.clip_contents = true
		vp.add_child(clip)
		var disp := Displays.new()
		disp.ck = self
		disp.region = region
		disp.position = -region.position
		disp.size = Vector2(VP)
		clip.add_child(disp)
		displays.append(disp)
	# --- the tub, its floor, the sills with the canopy's locks along them
	mb.box(Vector3(0.94, 0.03, 3.2), Vector3(0, 2.05, -0.55), black)
	for sx: float in [-1.0, 1.0]:
		mb.box(Vector3(0.03, 0.82, 3.2), Vector3(sx * 0.47, 2.46, -0.55), charcoal)
		mb.box(Vector3(0.07, 0.04, 3.1), Vector3(sx * 0.48, 2.755, -0.55), gunmetal)
		for z: float in [0.55, -0.25, -1.05]:
			mb.box(Vector3(0.05, 0.05, 0.08), Vector3(sx * 0.46, 2.79, z), Color(0.5, 0.52, 0.55))
			mb.box(Vector3(0.02, 0.03, 0.05), Vector3(sx * 0.44, 2.82, z - 0.02), Color("45556a"))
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
	# Keep both wings of the dash inside the 455 mm sill. The bottom of
	# each display clears the switch decks even at the outermost corner.
	var shell := Trim.new()
	var tilt := -0.34
	var pc := node(self, Vector3(0, 2.757, -0.705), Vector3(tilt, 0, 0))
	var ink := Color("8edff1")
	strip_m = glow(0x2ad8ff)
	var edge := MeshBatch.new()
	_frame(shell, mb, pc, 0.261, 0.128)
	_screen(pc, Vector2(0.474, 0.1693), Vector3(0, 0.009, 0.004), R_CENTRE, false)
	var osb := ["FLT", "NAV", "WPN", "MTAC", "ZM-", "ZM+", "WPT"]
	var osb_act := ["PG_FLT", "PG_NAV", "PG_WPN", "PG_MTAC", "ZOOM_OUT", "ZOOM_IN", "WPT"]
	var osb_tip := ["Display: flight page", "Display: navigation map", "Display: weapons and loadout", "Commander video link: open / return (M)", "Map: zoom out", "Map: zoom in", "Navigation: next waypoint (right-click back)"]
	for i in osb.size():
		button(pc, Vector3((i - 3) * 0.067, -0.099, 0.006), 0.060, 0.029, osb[i], osb_tip[i], osb_act[i])
	for side: float in [-1.0, 1.0]:
		var sc := node(self, Vector3(side * 0.352, 2.739, -0.631), Vector3(tilt, -side * 0.55, 0))
		_frame(shell, mb, sc, 0.112, 0.119)
		_screen(sc, Vector2(0.189, 0.1575), Vector3(0, 0.01, 0.004), R_LEFT if side < 0 else R_RIGHT, false)
		if side > 0:
			var tips := ["Designate the next target (T)", "Weapon: cannon / rockets (X)", "Raven Run: start or abandon the timed course", "Training: reset the score"]
			for i in 4:
				button(sc, Vector3((i - 1.5) * 0.048, -0.09, 0.006), 0.043, 0.026, ["TGT","WPN","RUN","RST"][i], tips[i], ["TGT","WPN","MSN","RESET"][i])
		else:
			button(sc, Vector3(-0.049, -0.09, 0.006), 0.089, 0.026, "DAY/NT", "Displays: night mode", "NIGHT")
			button(sc, Vector3(0.049, -0.09, 0.006), 0.089, 0.026, "RADIO", "Radio: on / off", "RADIO")
		for facet in [pc, sc]:
			var width := 0.26 if facet == pc else 0.111
			var h := 0.127 if facet == pc else 0.118
			var a: Vector3 = facet.transform * Vector3(0, h, 0.016)
			var b: Vector3 = facet.transform * Vector3(side * width, h, 0.016)
			shell.rail(a, b, 0.13, 0.021, 0x101923)
			edge.bar(a + Vector3(0,-0.01,0.065), b + Vector3(0,-0.01,0.065), 0.003, Color.WHITE)
		shell.rail(Vector3(side * 0.46,2.84,-0.56), Vector3(side * 0.46,2.78,-0.31), 0.039,0.04,0x263645)
		shell.rail(Vector3(side * 0.445,2.57,-0.51), Vector3(side * 0.445,2.57,0.21), 0.025,0.044,0x233440)
		edge.bar(Vector3(side * 0.431,2.581,-0.51), Vector3(side * 0.431,2.581,0.2), 0.004, Color.WHITE)
	# Recessed projector and edge supports leave the centre of the combiner clear.
	shell.body([[Vector3(0,2.895,-0.87),0.17,0.042],[Vector3(0,2.89,-0.675),0.125,0.029]],0x1d2b37)
	for side: float in [-1.0, 1.0]:
		shell.rail(Vector3(side*0.115,2.90,-0.71),Vector3(side*0.142,3.015,-0.735),0.012,0.018,0x415767)
	var hud_n := node(self, Vector3(0, 3.02, -0.74))
	_screen(hud_n, Vector2(0.278, 0.3475), Vector3.ZERO, R_HUD, true)
	lamp_mc = glow(0x3a2a08)
	lamp_mw = glow(0x3a0808)
	for spec in [[-0.2, lamp_mc, "CAUTION"], [0.2, lamp_mw, "WARN"]]:
		var mount := node(self, Vector3(spec[0], 2.899, -0.667), Vector3(-0.23,0,0))
		mb.xf = mount.transform
		mb.box(Vector3(0.093,0.037,0.06),Vector3(0,0,-0.029),black)
		var lp := box(mount, Vector3(0.081, 0.026, 0.01), Vector3.ZERO, spec[1])
		ctl(mount, Vector3(0.041, 0.017, 0.015), "Master caution / warning: acknowledge (Y)", "ACK", lp)
		label(mount, spec[2], Vector3(0,0,0.005), 0.013, Color("c9ced0"))
	# Sloping pedestal, with the backup instrument and lighting controls
	# between the knees. All positions are relative to the panel face.
	var ped := node(self, Vector3(0,2.544,-0.59),Vector3(-0.64,0,0))
	_frame(shell, mb, ped, 0.234, 0.119)
	shell.body([[Vector3(0,2.29,-0.72),0.25,0.27],[Vector3(0,2.29,-0.53),0.178,0.146]],0x13202b)
	_screen(ped, Vector2(0.099,0.099), Vector3(0,0.035,0.006),R_STBY,false)
	for side: float in [-1.0,1.0]:
		mb.xf = ped.transform
		mb.box(Vector3(0.139,0.117,0.005),Vector3(side*0.133,0.024,0.002),Color("1a2a3a"))
		for i in 7:
			mb.box(Vector3(0.009,0.038,0.006),Vector3(side*(0.092+i*0.015),-0.075,0.003),black)
		edge.xf = ped.transform
		edge.box(Vector3(0.126,0.002,0.002),Vector3(0.132*side,0.083,0.006),Color.WHITE)
	label(ped,"POWER",Vector3(-0.133,0.095,0.003),0.012,ink)
	label(ped,"LIGHTING",Vector3(0.133,0.095,0.003),0.012,ink)
	toggle(ped,Vector3(-0.177,0.03,0.006),"PWR","Main power: the displays boot","PWR")
	toggle(ped,Vector3(-0.133,0.03,0.006),"ENG","Engines: start / stop (I)","START")
	toggle(ped,Vector3(-0.089,0.03,0.006),"ASSIST","Flight assist (J)","ASSIST")
	_knob(ped,Vector3(0.089,0.03,0.006),"INST","Display brightness (right-click dimmer)","INSTBRT")
	_knob(ped,Vector3(0.133,0.03,0.006),"INT LT","Interior lighting (right-click dimmer)","INTLT")
	_knob(ped,Vector3(0.177,0.03,0.006),"HUD","HUD brightness (right-click dimmer)","HUDBRT")
	gear_x = node(ped, Vector3(0,-0.064,0.004))
	box(gear_x,Vector3(0.012,0.012,0.048),Vector3(0,0,0.024),mat(0x899cab,0.35,0.6))
	var gk := disc(gear_x,0.019,0.015,Vector3(0,0,0.05),mat(0xe4e9de),14)
	ctl(gear_x,Vector3(0.023,0.022,0.03),"Landing gear (G)","GEAR",gk,Vector3(0,0,0.043))
	leds.GEAR = glow(0x0a2a0a)
	box(ped,Vector3(0.023,0.009,0.005),Vector3(-0.047,-0.064,0.005),leds.GEAR)
	label(ped,"GEAR",Vector3(0.047,-0.064,0.004),0.012,ink)
	# Match the roll of the actual decks before turning local +Z upward.
	var lc := _deck(mb, -1.0)
	var rc := _deck(mb, 1.0)
	toggle(lc,Vector3(-0.058,0.077,0.006),"EXT LT","Exterior lights: nav and strobes (L)","EXTLT")
	toggle(lc,Vector3(0,0.077,0.006),"LDG LT","Landing light (with the gear down)","LDGLT")
	_knob(rc,Vector3(-0.058,0.085,0.006),"CH","Radio channel (right-click back)","CH")
	_knob(rc,Vector3(0,0.085,0.006),"WPT","Navigation waypoint (right-click back)","WPT")
	_knob(rc,Vector3(0.058,0.085,0.006),"CAM","Outside camera for V: chase, close, low, wingman","CAM")
	toggle(rc,Vector3(-0.058,-0.012,0.006),"NIGHT","Displays: night mode","NIGHT")
	toggle(rc,Vector3(0.058,-0.012,0.006),"RADIO","Radio: on / off","RADIO")
	var cn := node(lc, Vector3(0.058, 0.077, 0.006))
	box(cn, Vector3(0.011,0.01,0.042),Vector3(0,0,0.021),mat(0x899cab,0.35,0.6))
	var ch := disc(cn,0.013,0.039,Vector3(0,0,0.045),mat(0xf4b638),10)
	ch.rotation = Vector3(0,0,PI/2)
	ctl(cn, Vector3(0.021,0.017,0.028), "Canopy: open / close (O)", "CANOPY", ch, Vector3(0,0,0.033))
	canopy_n2 = cn
	label(lc,"CANOPY",Vector3(0.058,0.041,0.006),0.01,ink)
	shell.finish(self)
	edge.commit(self,strip_m,"light_pipes")
	mb.xf = Transform3D.IDENTITY
	thr_x = node(self, Vector3(-0.37, 2.6, -0.12))
	var tg := box(thr_x, Vector3(0.05, 0.08, 0.1), Vector3(0, 0.1, -0.02), mat(0x1a1b1c, 0.8))
	box(thr_x, Vector3(0.025, 0.1, 0.03), Vector3(0, 0.04, 0), mat(0x3a3f45, 0.4, 0.6))
	box(thr_x, Vector3(0.012, 0.012, 0.012), Vector3(0.02, 0.135, -0.05), glow(0xd02020))
	ctl(thr_x, Vector3(0.043, 0.06, 0.055), "Throttle: click forward, right-click back (Space / Shift; full = afterburner)", "THROTTLE", tg, Vector3(0, 0.08, -0.02))
	stick_n = node(self, Vector3(0.36, 2.58, -0.2))
	box(stick_n, Vector3(0.02, 0.08, 0.02), Vector3(0, 0.04, 0), mat(0x3a3f45, 0.4, 0.6))
	box(stick_n, Vector3(0.042, 0.11, 0.05), Vector3(0, 0.13, 0), mat(0x141516, 0.85))
	box(stick_n, Vector3(0.014, 0.025, 0.014), Vector3(0, 0.17, -0.03), mat(0xb01818, 0.5))
	box(stick_n, Vector3(0.02, 0.01, 0.02), Vector3(0, 0.193, -0.005), mat(0x2a2c30, 0.6))
	for grip in [stick_n,thr_x]:
		mb.xf = grip.transform
		mb.cyl(0.048,0.076,Vector3(0,-0.034,0),rubber,Vector3.ZERO,10,0.023)
		var handle := Trim.new()
		if grip == stick_n:
			handle.body([[Vector3(0,0.08,0),0.027,0.034],[Vector3(0,0.142,0.009),0.03,0.032],
				[Vector3(0,0.172,0),0.039,0.033]],0x273440,[],Basis(Vector3.RIGHT,PI/2))
		else:
			handle.body([[Vector3(-0.043,0.10,-0.02),0.052,0.039],[Vector3(0.042,0.10,-0.02),0.052,0.039]],
				0x283644,[],Basis(Vector3.UP,PI/2))
		var cover := handle.finish(grip)
		for key in controls:
			if key.node == grip: key.mi = cover
	mb.commit(self, null, "pit")
	# a little cyan light to see the pit by at night (dimmed with INT LT)
	flood = OmniLight3D.new()
	flood.position = Vector3(0, 2.96, -0.16)
	flood.omni_range = 1.4
	flood.light_color = Color(0.5, 0.85, 1.0)
	flood.shadow_enabled = false
	add_child(flood)
	# Matte, self-lit keycaps keep white captions legible under direct sun.
	for key in controls:
		if key.node is MeshInstance3D:
			key.mi.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for c in find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _frame(shell: Trim, mb: MeshBatch, panel: Node3D, x: float, y: float) -> void:
	var rings := []
	for offset in [Vector2(-0.082,0.008),Vector2(-0.011,0.0),Vector2(0,0.009)]:
		var w: float = x - offset.y
		var h: float = y - offset.y
		var ring := []
		for v in [Vector2(w-0.017,h),Vector2(w,h-0.017),Vector2(w,-h+0.017),Vector2(w-0.017,-h),
				Vector2(-w+0.017,-h),Vector2(-w,-h+0.017),Vector2(-w,h-0.017),Vector2(-w+0.017,h)]:
			ring.append(panel.transform * Vector3(v.x,v.y,offset.x))
		rings.append(ring)
	shell.loft(rings,0x182634)
	mb.xf = panel.transform
	for side: float in [-1.0,1.0]:
		mb.box(Vector3(x*1.6,0.003,0.002),Vector3(0,side*(y-0.014),0.001),Color("46596b"))
		for sy: float in [-1.0,1.0]:
			mb.cyl(0.004,0.003,Vector3(side*(x-0.023),sy*(y-0.021),0.001),Color("859299"),Vector3(PI/2,0,0),6)

func _deck(mb: MeshBatch, side: float) -> Node3D:
	var deck := node(self,Vector3(side*0.35,2.52,-0.39))
	deck.basis = Basis(Vector3.BACK,side*0.22) * Basis(Vector3.RIGHT,-PI/2)
	deck.position += deck.basis.z * 0.024
	mb.xf = deck.transform
	mb.box(Vector3(0.183,0.211,0.006),Vector3(0,0.035,0),Color("1a2a3a"))
	mb.box(Vector3(0.174,0.003,0.003),Vector3(0,0.028,0.004),Color("748498"))
	for i in 9:
		mb.box(Vector3(0.026,0.006,0.004),Vector3(side*0.073,-0.094-0.018*i,0.003),Color("425568"))
	return deck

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
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	scr.material_override = sm
	scr.position = at
	scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(scr)
	screens.append([sm, region, hud])

func _knob(parent: Node3D, pos: Vector3, txt: String, tip: String, act: String) -> void:
	label(parent,txt,pos + Vector3(0,-0.028,0),0.01,Color("d4edff"))
	disc(parent,0.02,0.005,pos,mat(0x687d8c,0.45,0.4),14)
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
		"PG_MTAC":
			if page == 3:
				page = previous_page
			else:
				previous_page = page
				page = 3
				transmission = 0
				caption = ""
				call_time = 0.0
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
		"NOZZLE": pass
	jet.synth.play("click")

# The commander sends short, silent check-ins. Latch each caption for its
# entire transmission so digits don't change mid-sentence.
func _check_in() -> String:
	if xf.warning != "":
		return "Nightjar, check your\nwarning panel.\n" + xf.warning
	if xf.fuel < 0.18:
		return "Fuel at %d percent.\nTime to head home,\nNightjar." % roundi(xf.fuel * 100)
	if xf.mission_i >= 0:
		return "Raven Run. Gate %d\nof %d coming up.\nClock reads %s." % [xf.mission_i + 1, xf.gates.size(), XF41._clock(xf.mission_t)]
	if transmission % 3 == 0:
		if xf.on_ground:
			return "Nightjar, this is\nHrafnsnes. I have\nyou on the ground."
		return "Nightjar, I read\n%d metres AGL.\nFuel at %d percent." % [roundi(xf.altitude()), roundi(xf.fuel * 100)]
	if transmission % 3 == 1 and not xf.waypoints().is_empty():
		var wp: Array = xf.waypoints()[wpt % xf.waypoints().size()]
		var here := Vector2(jet.global_position.x, jet.global_position.z)
		return "Your waypoint is\n%.1f km away. Check\nNAV for the route." % [here.distance_to(wp[1]) / 1000.0]
	return CHATTER[(transmission / 3) % CHATTER.size()]

func release() -> void:
	pass

# Called after the flight camera has followed this frame's aircraft movement.
func aim_at_panel() -> void:
	if active_view and visible and jet.occupied and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.2))
	elif not hover.is_empty():
		set_hover({})

func update(dt: float) -> void:
	if not visible:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_redraw = 0.0
		if not hover.is_empty(): set_hover({})
		return
	thr_x.rotation.x = -jet.throttle * 0.6
	gear_x.rotation.x = 0.5 if jet.gear else -0.5
	canopy_n2.rotation.x = -0.6 if xf.canopy_want else 0.3
	var ein := 0.0
	var ain := 0.0
	if not jet.bot.is_empty():
		ein = jet.bot.get("ein", 0.0); ain = jet.bot.get("ain", 0.0)
	stick_n.rotation = stick_n.rotation.lerp(Vector3(-ein * 0.25, 0, -ain * 0.28), 0.3)
	var states := {"PWR":xf.power,"START":xf.engine,"ASSIST":xf.assist,"EXTLT":xf.lights,
		"LDGLT":xf.landing_on,"RADIO":xf.synth.radio_on,"NIGHT":night}
	for c in controls:
		if states.has(c.act) and not c.node is MeshInstance3D:
			c.node.rotation.x = -0.56 if states[c.act] else 0.56
		elif c.act in ["PG_FLT","PG_NAV","PG_WPN","PG_MTAC","NIGHT","RADIO"]:
			var selected: bool = states.get(c.act,c.act == "PG_" + PAGES[page])
			c.mi.material_override.albedo_color = Color("126582") if selected and xf.power else Color("273441")
	if not xf.power:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_redraw = 0.0
	# brightness: the displays (dark with no power), the HUD, the cyan strip and the flood
	for s in screens:
		var m: StandardMaterial3D = s[0]
		var b: float = (hud_brt if s[2] else inst_brt) if xf.power else 0.0
		m.albedo_color = Color(b, b, b, b if s[2] else 1.0) * (1.15 if not s[2] else 1.0)
		if not s[2] and not xf.power: m.albedo_color = Color(0.02, 0.022, 0.025)
	strip_m.albedo_color = Color(0.16, 0.85, 1.0) * (int_lt * 1.25 if xf.power else 0.0)
	flood.visible = xf.power and int_lt > 0.05
	flood.light_energy = int_lt
	var t := Time.get_ticks_msec() / 1000.0
	var unacked: bool = (xf.warning + "|" + xf.caution) != xf.acked
	lamp_mc.albedo_color = Color(1.6, 0.9, 0.1) if xf.caution != "" and unacked and fmod(t, 0.8) < 0.5 else Color(0.22, 0.15, 0.04)
	lamp_mw.albedo_color = Color(1.8, 0.15, 0.1) if xf.warning != "" and unacked and fmod(t, 0.5) < 0.3 else Color(0.22, 0.04, 0.03)
	(leds.GEAR as StandardMaterial3D).albedo_color = Color(0.3, 1.2, 0.3) if jet.gear_pos > 0.98 else (Color(1.4, 0.8, 0.1) if jet.gear_pos > 0.02 else Color(0.04, 0.1, 0.04))
	if not xf.power:
		leds.GEAR.albedo_color = Color("101921")
		lamp_mc.albedo_color = Color("211e17")
		lamp_mw.albedo_color = Color("211819")
	for k in knobs:
		var v := 0.0
		match k:
			"INTLT": v = int_lt
			"INSTBRT": v = inst_brt
			"HUDBRT": v = hud_brt
			"CH": v = float(radio_ch) / (STATIONS.size()-1)
			"WPT": v = float(wpt) / maxi(1,xf.waypoints().size()-1)
			"CAM": v = float(xf.cam_mode) / (XF41.CAMS.size()-1)
		(knobs[k] as Node3D).rotation.z = -v * 4.5 + 2.2
	if page == 3 and xf.power and xf.boot_t >= 4.5:
		if caption.is_empty() or call_time >= 5.5:
			caption = _check_in()
			transmission += 1
			call_time = 0.0
		call_time += dt
	elif not xf.power:
		caption = ""
	_redraw -= dt
	if xf.power and _redraw <= 0.0:
		_redraw = 1.0 / 15.0
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		for display in displays: display.queue_redraw()

func heading() -> float:
	var f: Vector3 = jet.global_basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


## Everything the displays show, drawn into the one viewport, region by region.
class Displays extends Control:
	var ck
	var region: Rect2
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
		if region == ck.R_HUD:
			if bt > 3.0: _hud(region, xf)
			return
		var regs := [[ck.R_CENTRE, 0.9], [ck.R_LEFT, 0.4], [ck.R_RIGHT, 1.4], [ck.R_STBY, 0.2]]
		for rr in regs:
			if rr[0] != region: continue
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
			elif r == ck.R_CENTRE: [_flight, _nav, _weapons, _mtac][ck.page].call(r, xf)
			elif r == ck.R_RIGHT: _mission(r, xf)
			else: _standby(r, xf)

	# ---- the left display: engines, fuel, systems
	func _systems(r: Rect2, xf) -> void:
		_bg(r)
		var p := r.position
		_t(p + Vector2(12, 26), "SYS  /  ENGINES", 20, CYAN)
		for k in 2:
			var c := p + Vector2(99 + k * 186, 98)
			var n2: float = xf.spool * (0.62 + 0.38 * xf.throttle)
			draw_arc(c, 46, PI * 0.75, PI * 2.25, 40, _c(Color(0.2, 0.35, 0.42)), 6.0)
			draw_arc(c, 46, PI * 0.75, PI * 0.75 + PI * 1.5 * n2, 40, _c(AMBER if xf.burner else CYAN), 6.0)
			_t(c + Vector2(-46, 8), "%d" % int(n2 * 100), 30, WHITE, HORIZONTAL_ALIGNMENT_CENTER, 92)
			_t(c + Vector2(-46, 30), "N2 %s" % ["L", "R"][k], 12, ICE, HORIZONTAL_ALIGNMENT_CENTER, 92)
		var egt := int(300 + xf.spool * (350 + 380 * xf.throttle) + (200 if xf.burner else 0))
		_t(p + Vector2(20, 180), "EGT  %d °C" % egt, 18, WHITE)
		_t(p + Vector2(20, 212), "FUEL %d kg" % int(xf.fuel * 8200), 18, AMBER if xf.fuel < 0.15 else WHITE)
		draw_rect(Rect2(p + Vector2(183, 199), Vector2(178, 10)), _c(Color(0.2, 0.3, 0.35)))
		draw_rect(Rect2(p + Vector2(183, 199), Vector2(178 * xf.fuel, 10)), _c(AMBER if xf.fuel < 0.15 else CYAN))
		var gear_s: String = "DOWN" if xf.gear_pos > 0.98 else ("UP" if xf.gear_pos < 0.02 else "TRANSIT")
		_t(p + Vector2(20, 240), "GEAR %s   CANOPY %s" % [gear_s, "OPEN" if xf.canopy_open > 0.02 else "LOCKED"], 17, GREEN if gear_s == "DOWN" else (AMBER if gear_s == "TRANSIT" else WHITE))
		_t(p + Vector2(20, 262), "ASSIST %s   AB %s" % ["ON" if xf.assist else "OFF", "LIT" if xf.burner else "--"], 16, ICE)
		var radio: String = ("RADIO " + JetCockpit.STATIONS[ck.radio_ch]) if xf.synth.radio_on else "RADIO OFF"
		_t(p + Vector2(20, 290), radio + "   CAM " + XF41.CAMS[xf.cam_mode], 16, ICE)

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
		draw_rect(Rect2(Vector2(-260, -400 + hz), Vector2(520, 400)), _c(Color(0.075, 0.26, 0.39)))
		draw_rect(Rect2(Vector2(-260, hz), Vector2(520, 400)), _c(Color(0.24, 0.18, 0.15)))
		draw_line(Vector2(-260, hz), Vector2(260, hz), _c(WHITE), 2.0)
		for L in range(-30, 35, 10):
			if L == 0: continue
			var y := hz - L * ppd
			draw_line(Vector2(-30, y), Vector2(30, y), _c(WHITE), 1.5)
			_t(Vector2(39, y + 5), str(L), 16, WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_rect(Rect2(c.x - 270, p.y, 20, r.size.y), Color(0.02, 0.05, 0.08))
		draw_line(c + Vector2(-60, 0), c + Vector2(-20, 0), _c(AMBER), 4.0)
		draw_line(c + Vector2(20, 0), c + Vector2(60, 0), _c(AMBER), 4.0)
		draw_circle(c, 4, _c(AMBER))
		# speed and height in their boxes, heading across the top
		var tas: float = xf.speed_kmh()
		_tape(Rect2(p + Vector2(12, 44), Vector2(154, 222)), tas, 50.0, "KM/H", "%d", WHITE)
		_tape(Rect2(p + Vector2(r.size.x - 166, 44), Vector2(154, 222)), xf.altitude(), 100.0, "M AGL", "%d", WHITE)
		draw_rect(Rect2(p,Vector2(896,38)),_c(Color("0c1a28")))
		draw_rect(Rect2(p+Vector2(0,275),Vector2(896,45)),_c(Color("0c1a28")))
		var hd: float = ck.heading()
		_t(Vector2(c.x - 60, p.y + 30), "%03d°" % roundi(hd), 28, WHITE, HORIZONTAL_ALIGNMENT_CENTER, 120)
		_t(p + Vector2(16, 304), "M %.2f   G %.1f   AOA %d°   VS %+d m/s" % [xf.vel.length() / 340.0, xf.gload, roundi(xf._alpha()), roundi(xf.vel.y)], 19, ICE)
		_t(p + Vector2(r.size.x - 210, 304), "THR %d%%%s" % [roundi(xf.throttle * 100), "  AB" if xf.burner else ""], 19, AMBER if xf.burner else ICE)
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
			_t(Vector2(r.position.x + 18, y + 6), fmt % int(val), 17, ICE)
		draw_rect(Rect2(r.position.x, mid - 22, r.size.x, 44), _c(Color(0, 0, 0)))
		draw_rect(Rect2(r.position.x, mid - 22, r.size.x, 44), _c(col), false, 2.0)
		_t(Vector2(r.position.x + 8, mid + 11), fmt % int(v), 32, col)
		_t(Vector2(r.position.x + 4, r.position.y - 16), unit, 21, ICE)

	# Original four-pose sprite sheet. Keep the headset and eyes completely
	# still by sampling just the lower face from the speaking frames.
	func _mtac(r: Rect2, _xf) -> void:
		var green := Color("79ff9c")
		var dim := Color("389961")
		var t: float = ck.call_time
		var text: String = ck.caption
		var i := int(t * 15.0)
		var pose := 0
		if i < text.length():
			var ch := text[i].to_lower()
			if ch in "ou": pose = 3
			elif ch in "ae": pose = 2
			elif ch not in "bmp .,!?:\n": pose = 1
		var p := r.position
		draw_rect(r, Color("021009"))
		var portrait := Rect2(p + Vector2(10,10), Vector2(300,300))
		draw_texture_rect_region(PORTRAIT, portrait, Rect2(0,0,256,256), _c(Color.WHITE))
		if pose != 0:
			var jaw := Rect2(98,138,68,42)
			var dst := Rect2(portrait.position + jaw.position * 300 / 256, jaw.size * 300 / 256)
			jaw.position += Vector2(pose % 2, pose >> 1) * 256
			draw_texture_rect_region(PORTRAIT, dst, jaw, _c(Color.WHITE))
		for y in range(0,300,4):
			draw_rect(Rect2(p + Vector2(10,10+y), Vector2(300,1)), Color(0,0.07,0.03,0.34))
		draw_rect(portrait, _c(dim), false, 2.0)
		for corner in [portrait.position, portrait.end]:
			var span: float = 25 if corner == portrait.position else -25
			draw_line(corner,corner+Vector2(span,0),_c(green),5)
			draw_line(corner,corner+Vector2(0,span),_c(green),5)
		_t(p + Vector2(336,44), "MTAC   /   HRAFNSNES", 27, green)
		_t(p + Vector2(338,79), "COMMANDER", 23, green)
		draw_line(p + Vector2(338,94),p + Vector2(870,94),_c(dim),2)
		var y := 144
		for line in text.split("\n"):
			_t(p + Vector2(336,y), line, 36, Color("c4ffd2"))
			y += 45
		draw_line(p + Vector2(338,259),p + Vector2(870,259),_c(dim),2)
		draw_circle(p + Vector2(347,286),7,_c(green if i < text.length() else dim))
		_t(p + Vector2(366,295), "RECEIVING" if i < text.length() else "STANDBY", 22, green)
		_t(p + Vector2(710,295), "M   /   BACK", 22, green)
		_pages(r)

	func _pages(r: Rect2) -> void:
		# Active tab directly above its physical key.
		draw_rect(Rect2(r.position.x + 13 + ck.page * 126.65, r.end.y - 6, 110, 5), _c(Color("79ff9c") if ck.page == 3 else CYAN))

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
		var col := Color(0.4, 1.0, 0.8)
		for x in [8,178]:
			draw_rect(Rect2(r.position + Vector2(x,2),Vector2(70,25)),Color(0,0.06,0.08,0.72))
		draw_rect(Rect2(r.position+Vector2(26,214),Vector2(144,26)),Color(0,0.06,0.08,0.72))
		var b: Basis = xf.global_basis
		var pitch := rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0)))
		var ppd := r.size.x * 0.74 / 0.278 * PI / 180.0
		draw_set_transform(c, -xf._bank(), Vector2.ONE)
		for L in range(-20, 25, 5):
			var y := (pitch - L) * ppd
			if absf(y) > 140: continue
			var hw := 70.0 if L == 0 else 34.0
			draw_line(Vector2(-hw, y), Vector2(-12, y), col, 2.5 if L == 0 else 1.8)
			draw_line(Vector2(12, y), Vector2(hw, y), col, 2.5 if L == 0 else 1.8)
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
		draw_string(ThemeDB.fallback_font, r.position + Vector2(10, 20), "%d" % int(xf.speed_kmh()), HORIZONTAL_ALIGNMENT_CENTER, 66, 18, col)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(r.size.x - 70, 20), "%d" % int(xf.altitude()), HORIZONTAL_ALIGNMENT_CENTER, 66, 18, col)
		draw_string(ThemeDB.fallback_font, Vector2(c.x - 30, r.end.y - 86), "%03d" % roundi(ck.heading()), HORIZONTAL_ALIGNMENT_CENTER, 60, 16, col)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(30, r.end.y - r.position.y - 86), ("GUN %d" % xf.gun_rounds) if xf.weapon == 0 else ("RKT %d" % xf.rockets), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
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

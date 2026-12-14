class_name GripenCockpit
extends JetCockpit
## The Gripen E's cockpit, after Saab's: no dials at all. Across the panel, one 19 by 8 inch
## Wide Area Display (WAD) in three parts: a heading-up moving map of the real world with range
## rings and whatever else is flying, the primary flight display (attitude, speed and altitude
## tapes, heading, G and Mach), and the tactical page (a radar sector with its contacts, the stores,
## the engine and the fuel). Above it the wide-angle HUD: a pitch ladder that sits on the real
## horizon, the flight path marker, heading tape, speed and altitude boxes, G, Mach, angle of
## attack, and diamonds on the aircraft the radar holds. Round it: the glareshield with the
## warning lights, the small standby display, side consoles full of backlit switches, the throttle
## (left) and centre stick that move with you, the gear handle, the Martin-Baker seat with its
## yellow-and-black handle, the canopy bow with three mirrors. Cabin space: +X right, -Z forward.

const PILOT_EYE := Vector3(0.0, 2.88, 0.05)
const HUD_D := 0.91                   # eye to the HUD's image plane
const HUD_W := 0.42
const HUD_H := 0.32
const HUD_PX := Vector2i(720, 548)
const WAD_PX := Vector2i(1200, 500)

var gr                                # the Gripen
var stick_n: Node3D
var wad_vp: SubViewport
var hud_vp: SubViewport
var sb_vp: SubViewport
var lamps := {}                       # name -> [material, on colour, off colour]
var master_arm := false
var map_km := 8.0                     # the moving map's range, across

func setup(j: Jet) -> void:
	jet = j
	gr = j
	var tub := mat(0x2b2f34, 0.75)
	var panel_m := mat(0x22262a, 0.6)
	var black := mat(0x101214, 0.55)
	var steel := mat(0x9aa1a8, 0.3, 0.85)
	# the tub: floor, sides, the canopy rails along the top
	box(self, Vector3(0.95, 0.04, 2.0), Vector3(0, 1.8, -0.2), tub)
	for sx in [-1.0, 1.0]:
		box(self, Vector3(0.04, 0.78, 2.0), Vector3(sx * 0.47, 2.18, -0.2), tub)
		box(self, Vector3(0.1, 0.05, 2.0), Vector3(sx * 0.45, 2.57, -0.2), black)
	# --- the side consoles: rows of backlit switches, knobs and little lamps
	for sx in [-1.0, 1.0]:
		var con := node(self, Vector3(sx * 0.33, 2.33, -0.05), Vector3(-PI / 2, 0, 0))
		box(con, Vector3(0.24, 0.95, 0.03), Vector3(0, 0, -0.015), panel_m)
		var names := ["ENG", "FUEL", "ECS", "OXY", "HYD", "APU"] if sx < 0 else ["COMM", "IFF", "EW", "LTS", "NAV", "DATA"]
		for r in 6:
			var zz := 0.38 - r * 0.13
			box(con, Vector3(0.22, 0.004, 0.002), Vector3(0, zz + 0.055, 0.001), glow(0x2a6a4a))
			label(con, names[r], Vector3(-0.08, zz + 0.035, 0.0), 0.012, Color(0.75, 1.0, 0.85))
			for c in 3:
				var tx := -0.04 + c * 0.05
				if (r + c) % 3 == 0:
					disc(con, 0.011, 0.014, Vector3(tx, zz, 0.007), black, 12)
					box(con, Vector3(0.002, 0.008, 0.002), Vector3(tx, zz + 0.004, 0.015), glow(0xf2f2ee))
				else:
					box(con, Vector3(0.016, 0.022, 0.004), Vector3(tx, zz, 0.002), steel)
					box(con, Vector3(0.004, 0.004, 0.018), Vector3(tx, zz + 0.004, 0.012), mat(0xd8dde2, 0.2, 1.0), Vector3(0.35 if (r * c) % 2 == 0 else -0.35, 0, 0))
			var lm := glow(0x3a2a10)
			box(con, Vector3(0.012, 0.012, 0.004), Vector3(0.095, zz, 0.003), lm)
			lamps["%s%d" % ["L" if sx < 0 else "R", r]] = [lm, Color(0.3, 1.0, 0.45) if r % 2 == 0 else Color(1.0, 0.7, 0.15), Color(0.08, 0.1, 0.08)]
	# engine start and the lights on the right console, master arm (with its guard) on the left
	var rcon := node(self, Vector3(0.33, 2.34, -0.45), Vector3(-PI / 2, 0, 0))
	button(rcon, Vector3(-0.04, 0.0, 0.006), 0.06, 0.035, "START", "Engine start / stop (I)", "START")
	toggle(rcon, Vector3(0.05, 0.0, 0.0), "LTS", "Lights (L)", "LIGHTS")
	var lcon := node(self, Vector3(-0.33, 2.34, -0.5), Vector3(-PI / 2, 0, 0))
	box(lcon, Vector3(0.05, 0.045, 0.02), Vector3(0.04, 0.0, 0.01), mat(0xb82020, 0.5))
	toggle(lcon, Vector3(0.04, 0.0, 0.022), "MASTER ARM", "Master arm (safe on the ground)", "ARM")
	knob(lcon, Vector3(-0.05, 0.0, 0.0), 0.018, "Map range on the WAD", "RANGE")
	# --- the throttle, by the left hand: a grip covered in switches, AB detent at the end
	var thr_base := node(self, Vector3(-0.34, 2.36, -0.02))
	box(thr_base, Vector3(0.07, 0.03, 0.3), Vector3(0, 0, 0), black)
	box(thr_base, Vector3(0.075, 0.004, 0.02), Vector3(0, 0.017, -0.12), glow(0xc07010))
	thr_n = node(thr_base, Vector3(0, 0, 0.1))
	box(thr_n, Vector3(0.025, 0.12, 0.025), Vector3(0, 0.06, 0), steel)
	var tg := box(thr_n, Vector3(0.05, 0.06, 0.09), Vector3(0, 0.13, -0.02), mat(0x1c1e21, 0.7))
	box(thr_n, Vector3(0.012, 0.012, 0.012), Vector3(0.02, 0.16, -0.05), mat(0xb82020, 0.5))
	box(thr_n, Vector3(0.01, 0.01, 0.01), Vector3(-0.02, 0.165, -0.04), steel)
	ctl(thr_n, Vector3(0.03, 0.05, 0.05), "Throttle: Space / Shift (full: afterburner)", "THROTTLE", tg, Vector3(0, 0.13, -0.02))
	# --- the centre stick, between the knees: it leans with your hand
	stick_n = node(self, Vector3(0, 1.86, -0.3))
	box(stick_n, Vector3(0.1, 0.03, 0.1), Vector3(0, 0.0, 0), black)
	box(stick_n, Vector3(0.026, 0.4, 0.026), Vector3(0, 0.2, 0), black)
	var grip := node(stick_n, Vector3(0, 0.44, 0), Vector3(0.25, 0, 0))
	box(grip, Vector3(0.045, 0.12, 0.05), Vector3(0, 0, 0), mat(0x1c1e21, 0.7))
	box(grip, Vector3(0.012, 0.03, 0.012), Vector3(0, 0.0, -0.032), mat(0xb82020, 0.5))      # trigger
	box(grip, Vector3(0.014, 0.012, 0.014), Vector3(0, 0.065, -0.012), mat(0xb82020, 0.5))  # weapon release
	disc(grip, 0.009, 0.01, Vector3(0.015, 0.06, 0.012), steel, 10)
	# --- the instrument panel, the glareshield, the HUD
	var pan := node(self, Vector3(0, 2.45, -0.7), Vector3(-0.42, 0, 0))
	box(pan, Vector3(0.82, 0.36, 0.04), Vector3(0, -0.02, -0.03), panel_m)
	box(pan, Vector3(0.545, 0.245, 0.02), Vector3(0, 0.0, -0.005), black)               # the WAD's bezel
	for k in 12:
		var kx := -0.24 + k * (0.48 / 11.0)
		box(pan, Vector3(0.026, 0.008, 0.008), Vector3(kx, 0.112, 0.006), mat(0x3a3e44, 0.5))
		box(pan, Vector3(0.026, 0.008, 0.008), Vector3(kx, -0.112, 0.006), mat(0x3a3e44, 0.5))
	wad_vp = _viewport(WAD_PX, false)
	var wd := WadDraw.new()
	wd.ck = self
	wd.size = Vector2(WAD_PX)
	wad_vp.add_child(wd)
	_screen(pan, wad_vp, Vector2(0.5, 0.5 * WAD_PX.y / WAD_PX.x), Vector3(0, 0, 0.006))
	# the standby display under it, and the gear handle on the left
	sb_vp = _viewport(Vector2i(FlightGauges.SIZE), false)
	var fg := FlightGauges.new()
	fg.jet = j
	var sbg := ColorRect.new()
	sbg.color = Color(0.02, 0.025, 0.03)
	sbg.size = FlightGauges.SIZE
	sb_vp.add_child(sbg)
	sb_vp.add_child(fg)
	box(pan, Vector3(0.16, 0.08, 0.02), Vector3(0.0, -0.165, 0.0), black)
	_screen(pan, sb_vp, Vector2(0.15, 0.15 * FlightGauges.SIZE.y / FlightGauges.SIZE.x), Vector3(0.0, -0.165, 0.011))
	gear_n = node(pan, Vector3(-0.33, -0.08, 0.02))
	box(gear_n, Vector3(0.012, 0.012, 0.08), Vector3(0, 0, 0.04), steel)
	var gw := disc(gear_n, 0.022, 0.014, Vector3(0, 0, 0.085), mat(0xe8e8e0, 0.4), 14)
	ctl(gear_n, Vector3(0.03, 0.03, 0.06), "Landing gear (G)", "GEAR", gw, Vector3(0, 0, 0.06))
	label(pan, "GEAR", Vector3(-0.33, -0.13, 0.002), 0.012, Color(0.75, 1.0, 0.85))
	for k in 3:
		var gl := glow(0x0a200e)
		box(pan, Vector3(0.016, 0.016, 0.006), Vector3(-0.36 + k * 0.03, -0.0, 0.004), gl)
		lamps["G%d" % k] = [gl, Color(0.25, 1.0, 0.35), Color(0.04, 0.12, 0.05)]
	# the glareshield and its warning lights
	var gs := node(self, Vector3(0, 2.62, -0.7))
	box(gs, Vector3(0.86, 0.04, 0.26), Vector3(0, 0, 0), black)
	box(gs, Vector3(0.86, 0.08, 0.02), Vector3(0, -0.03, 0.13), black)
	for spec in [["MASTER\nCAUTION", -0.33, Color(1.0, 0.68, 0.1)], ["WARN", -0.24, Color(1.0, 0.15, 0.1)], ["FIRE", 0.24, Color(1.0, 0.15, 0.1)], ["AB", 0.33, Color(0.3, 1.0, 0.4)]]:
		var wm := glow(0x1a1208)
		var wb := box(gs, Vector3(0.07, 0.045, 0.01), Vector3(spec[1], -0.03, 0.142), wm)
		var wl := label(wb, spec[0], Vector3(0, 0, 0.006), 0.009 if spec[0].length() > 5 else 0.013, Color(0.1, 0.08, 0.05))
		wl.name = "txt"
		lamps[spec[0]] = [wm, spec[2], Color(0.12, 0.09, 0.05)]
	# the HUD: its projector on the glareshield and the wide combiner glass; on the projector's face
	# the up-front control panel, its keys and its little green read-out lit from behind
	box(self, Vector3(0.26, 0.07, 0.2), Vector3(0, 2.675, -0.8), black)
	var ufc := node(self, Vector3(0, 2.62, -0.565), Vector3(-0.2, 0, 0))
	box(ufc, Vector3(0.24, 0.075, 0.012), Vector3(0, 0, 0), mat(0x16181b, 0.6))
	var ro := label(ufc, "COM1 243.000   NAV WP3   IFF M3 2271", Vector3(0, 0.024, 0.007), 0.0095, Color(0.4, 1.0, 0.55), 40)
	ro.no_depth_test = false
	for r in 2:
		for k in 8:
			var key := box(ufc, Vector3(0.022, 0.016, 0.008), Vector3(-0.098 + k * 0.028, -0.004 - r * 0.021, 0.008), mat(0x2a2e33, 0.5))
			label(key, ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "CLR", "ENT", "COM", "NAV", "IFF", "A/P"][r * 8 + k], Vector3(0, 0, 0.004), 0.0075, Color(0.85, 1.0, 0.9), 24)
	var comb := StandardMaterial3D.new()
	comb.albedo_color = Color(0.5, 0.75, 0.6, 0.07)
	comb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	comb.metallic = 0.4
	comb.roughness = 0.05
	box(self, Vector3(HUD_W + 0.02, HUD_H + 0.02, 0.006), Vector3(0, PILOT_EYE.y, PILOT_EYE.z - HUD_D - 0.01), comb, Vector3(0.0, 0, 0))
	for sx in [-1.0, 1.0]:
		box(self, Vector3(0.008, HUD_H * 0.6, 0.008), Vector3(sx * (HUD_W * 0.5 + 0.012), PILOT_EYE.y - HUD_H * 0.25, PILOT_EYE.z - HUD_D - 0.01), black)
	hud_vp = _viewport(HUD_PX, true)
	var hd := HudDraw.new()
	hd.ck = self
	hd.size = Vector2(HUD_PX)
	hud_vp.add_child(hd)
	var hq := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(HUD_W, HUD_H)
	hq.mesh = qm
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.no_depth_test = true
	hm.albedo_texture = hud_vp.get_texture()
	hm.render_priority = 2
	hq.material_override = hm
	hq.position = Vector3(0, PILOT_EYE.y, PILOT_EYE.z - HUD_D)
	hq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hq)
	# the canopy bow with its three mirrors
	for k in 11:
		var a := PI * k / 10.0
		var p0 := Vector3(-cos(a) * 0.44, 2.58 + sin(a) * 0.58, -0.98 + sin(a) * 0.05)
		var a1 := PI * (k + 1) / 10.0
		var p1 := Vector3(-cos(a1) * 0.44, 2.58 + sin(a1) * 0.58, -0.98 + sin(a1) * 0.05)
		if k < 10: tube(self, p0, p1, 0.035, black)
	for mx in [-0.24, 0.0, 0.24]:
		var my := 2.58 + sqrt(1.0 - pow(mx / 0.44, 2.0)) * 0.58 - 0.05
		var mi := box(self, Vector3(0.1, 0.035, 0.01), Vector3(mx, my, -0.95), mat(0x9ab0c0, 0.05, 0.9), Vector3(0.3, 0, 0))
		mi.name = "mirror"
	# the coaming from the glareshield to the windscreen, the bulkhead under the panel
	box(self, Vector3(0.9, 0.03, 0.42), Vector3(0, 2.6, -1.0), black)
	box(self, Vector3(0.9, 0.62, 0.04), Vector3(0, 2.1, -1.05), tub)
	# rudder pedals
	for sx in [-1.0, 1.0]:
		box(self, Vector3(0.1, 0.16, 0.03), Vector3(sx * 0.16, 1.92, -0.9), mat(0x3a3e44, 0.6, 0.3), Vector3(-0.4, 0, 0))
	# --- the Martin-Baker seat: the pan, the back, the headbox, the yellow-and-black handle
	var seat := mat(0x2e3238, 0.8)
	box(self, Vector3(0.46, 0.1, 0.46), Vector3(0, 2.06, 0.22), seat)
	box(self, Vector3(0.48, 0.75, 0.12), Vector3(0, 2.5, 0.5), seat, Vector3(-0.15, 0, 0))
	box(self, Vector3(0.36, 0.3, 0.16), Vector3(0, 3.06, 0.6), mat(0x3a3e44, 0.7))
	label(self, "DANGER\nEJECTION SEAT", Vector3(0, 3.08, 0.515), 0.012, Color(0.95, 0.2, 0.15)).rotation.y = 0.0
	for sx in [-1.0, 1.0]:
		box(self, Vector3(0.05, 0.4, 0.4), Vector3(sx * 0.27, 2.2, 0.25), seat)
	var handle := node(self, Vector3(0, 2.12, -0.03))
	for k in 6:
		box(handle, Vector3(0.03, 0.03, 0.03), Vector3(-0.075 + k * 0.03, 0.03, 0), mat(0xf2c418 if k % 2 == 0 else 0x121212, 0.5))
	box(handle, Vector3(0.02, 0.05, 0.02), Vector3(-0.09, 0.0, 0), mat(0xf2c418, 0.5))
	box(handle, Vector3(0.02, 0.05, 0.02), Vector3(0.09, 0.0, 0), mat(0xf2c418, 0.5))
	for c in find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _viewport(px: Vector2i, transparent: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = px
	vp.transparent_bg = transparent
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	return vp

func _screen(parent: Node3D, vp: SubViewport, sz: Vector2, at: Vector3) -> MeshInstance3D:
	var scr := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = sz
	scr.mesh = qm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = vp.get_texture()
	sm.albedo_color = Color(1.15, 1.15, 1.15)
	scr.material_override = sm
	scr.position = at
	parent.add_child(scr)
	return scr

func press(act: String, dir: int) -> void:
	match act:
		"START": jet.start_stop()
		"GEAR": jet.toggle_gear()
		"LIGHTS": jet.lights = not jet.lights
		"THROTTLE": jet.throttle = clampf(jet.throttle + 0.1 * dir, 0.0, 1.0)
		"ARM":
			master_arm = not master_arm
			jet.toast.emit("Master arm " + ("ON (nothing's loaded with anything but paint)" if master_arm else "SAFE"))
		"RANGE":
			map_km = 4.0 if map_km >= 32.0 else map_km * 2.0
			jet.toast.emit("Map: %d km across" % int(map_km))
		"NOZZLE": jet.toggle_nozzle()
	jet.synth.play("click")

func update(_dt: float) -> void:
	thr_n.rotation.x = -jet.throttle * 0.7
	gear_n.rotation.x = 0.0 if jet.gear else 0.9
	# the stick follows the hand (or the test pilot)
	var ein := 0.0
	var ain := 0.0
	if not jet.bot.is_empty():
		ein = jet.bot.get("ein", 0.0); ain = jet.bot.get("ain", 0.0)
	elif jet.occupied:
		ein = Input.get_axis("back", "forward"); ain = Input.get_axis("left", "right")
	stick_n.rotation = stick_n.rotation.lerp(Vector3(-ein * 0.22, 0, -ain * 0.25), 0.25)
	var on := visible
	for vp in [wad_vp, hud_vp, sb_vp]:
		(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on: return
	# the lamps
	var low_slow: bool = not jet.gear and jet.altitude() < 150.0 and jet.vel.length() < 90.0
	var stall: bool = not jet.on_ground and _alpha() > 22.0
	_lamp("MASTER\nCAUTION", low_slow or gr.fuel < 0.15 or gr.gload > 8.0)
	_lamp("WARN", stall or (low_slow and jet.vel.y < -6.0))
	_lamp("FIRE", false)
	_lamp("AB", jet.burner)
	for k in 3: _lamp("G%d" % k, jet.gear_pos > 0.98)
	var t := Time.get_ticks_msec() / 1000.0
	for k in 6:
		_lamp("L%d" % k, jet.engine and (k != 5 or jet.spool < 0.9))
		_lamp("R%d" % k, (k + int(t * 0.5)) % 4 != 0)
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.2))
	elif not hover.is_empty():
		set_hover({})

func _lamp(nm: String, on: bool) -> void:
	if not lamps.has(nm): return
	var l: Array = lamps[nm]
	(l[0] as StandardMaterial3D).albedo_color = l[1] if on else l[2]

## Angle of attack in degrees: how far the air meets the wing below the nose.
func _alpha() -> float:
	var v: Vector3 = jet.vel
	if v.length() < 5.0: return 0.0
	var b: Basis = jet.global_basis
	return rad_to_deg(atan2(-v.dot(b.y), maxf(v.dot(b.z), 0.1)))

func _heading() -> float:
	var f: Vector3 = jet.global_basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)

func _contacts() -> Array:
	if gr.contacts.is_valid(): return gr.contacts.call()
	return []

# ======================================================================== the HUD
class HudDraw extends Control:
	var ck
	const GREEN := Color(0.3, 1.0, 0.45, 1.0)
	const DIM := Color(0.3, 1.0, 0.45, 0.6)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_dt: float) -> void:
		if ck and ck.visible: queue_redraw()

	## Pixels per degree on the image plane (it's collimated: lines sit on the world behind them).
	func _ppd() -> float:
		return GripenCockpit.HUD_D * tan(deg_to_rad(1.0)) * GripenCockpit.HUD_PX.x / GripenCockpit.HUD_W

	func _draw() -> void:
		if ck == null: return
		var j: Jet = ck.jet
		var font := ThemeDB.fallback_font
		var W := size.x
		var H := size.y
		var c := Vector2(W * 0.5, H * 0.5)
		var ppd := _ppd()
		var b := j.global_basis
		var pitch := rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0)))
		var bank := -j._bank()
		var rot := Transform2D(bank, Vector2.ZERO)
		# the pitch ladder: every 5°, solid above the horizon, dashed below, numbers at the ends
		var p0 := int(floor((pitch - 25.0) / 5.0)) * 5
		for L in range(p0, p0 + 55, 5):
			var dy := (pitch - L) * ppd
			var half := 150.0 if L == 0 else 90.0
			var gap := 40.0
			for sd in [-1.0, 1.0]:
				var a: Vector2 = c + rot * Vector2(sd * gap, dy)
				var e: Vector2 = c + rot * Vector2(sd * half, dy)
				if L < 0:
					for k in 4:
						draw_line(a.lerp(e, k / 4.0), a.lerp(e, (k + 0.6) / 4.0), GREEN, 3.5)
				else:
					draw_line(a, e, GREEN, 3.5)
				if L != 0:
					var tick: Vector2 = rot * Vector2(0, 12.0 if L > 0 else -12.0)
					draw_line(e, e + tick, GREEN, 3.5)
					draw_string(font, e + rot * Vector2(sd * 12.0 - (24.0 if sd < 0 else 0.0), 6.0), str(absi(L)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, GREEN)
		# the waterline (where the nose points) and the flight path marker (where you're going)
		draw_polyline(PackedVector2Array([c + Vector2(-34, 0), c + Vector2(-16, 0), c + Vector2(-8, 10), c + Vector2(0, 0), c + Vector2(8, 10), c + Vector2(16, 0), c + Vector2(34, 0)]), GREEN, 3.5)
		var v: Vector3 = j.vel
		if v.length() > 8.0:
			var vl := b.inverse() * v
			var fx := rad_to_deg(atan2(-vl.x, maxf(vl.z, 0.1))) * ppd
			var fy := -rad_to_deg(atan2(vl.y, maxf(vl.z, 0.1))) * ppd
			var fp := c + Vector2(clampf(fx, -W * 0.42, W * 0.42), clampf(fy, -H * 0.42, H * 0.42))
			draw_arc(fp, 11.0, 0, TAU, 20, GREEN, 3.5)
			draw_line(fp + Vector2(-26, 0), fp + Vector2(-11, 0), GREEN, 3.5)
			draw_line(fp + Vector2(11, 0), fp + Vector2(26, 0), GREEN, 3.5)
			draw_line(fp + Vector2(0, -11), fp + Vector2(0, -22), GREEN, 3.5)
		# the heading tape along the top
		var hdg: float = ck._heading()
		var hy := 34.0
		for k in range(-30, 31, 5):
			var hv := int(roundf(hdg / 5.0)) * 5 + k
			var x := c.x + (hv - hdg) * ppd * 0.5
			if x < 60 or x > W - 60: continue
			var big := posmod(hv, 10) == 0
			draw_line(Vector2(x, hy), Vector2(x, hy + (12 if big else 6)), GREEN, 3.5)
			if big: draw_string(font, Vector2(x - 12, hy - 4), "%02d" % (posmod(hv, 360) / 10), HORIZONTAL_ALIGNMENT_CENTER, 24, 26, GREEN)
		draw_rect(Rect2(c.x - 26, hy + 16, 52, 24), GREEN, false, 2.0)
		draw_string(font, Vector2(c.x - 26, hy + 34), "%03d" % int(hdg), HORIZONTAL_ALIGNMENT_CENTER, 52, 26, GREEN)
		# speed (km/h, as the Swedish air force flies) and altitude (metres) in boxes either side
		var kmh := v.length() * 3.6
		draw_rect(Rect2(28, c.y - 16, 96, 32), GREEN, false, 2.0)
		draw_string(font, Vector2(28, c.y + 9), "%d" % int(kmh), HORIZONTAL_ALIGNMENT_CENTER, 96, 31, GREEN)
		draw_string(font, Vector2(28, c.y + 40), "M %.2f" % (v.length() / 340.0), HORIZONTAL_ALIGNMENT_CENTER, 96, 26, GREEN)
		var alt := j.global_position.y - City.WATER_Y
		draw_rect(Rect2(W - 124, c.y - 16, 96, 32), GREEN, false, 2.0)
		draw_string(font, Vector2(W - 124, c.y + 9), "%d" % int(alt), HORIZONTAL_ALIGNMENT_CENTER, 96, 31, GREEN)
		var ra: float = j.altitude()
		if ra < 500.0: draw_string(font, Vector2(W - 124, c.y + 40), "R %d" % int(ra), HORIZONTAL_ALIGNMENT_CENTER, 96, 26, GREEN)
		draw_string(font, Vector2(W - 124, c.y - 26), "%+d" % int(v.y), HORIZONTAL_ALIGNMENT_CENTER, 96, 23, DIM)
		# G, angle of attack, throttle and the afterburner, the gear
		draw_string(font, Vector2(36, H - 92), "G %.1f" % ck.gr.gload, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, GREEN)
		draw_string(font, Vector2(36, H - 66), "α %d" % int(ck._alpha()), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, GREEN)
		draw_string(font, Vector2(W - 150, H - 92), ("AB  " if j.burner else "") + "%d%%" % int(j.throttle * 100), HORIZONTAL_ALIGNMENT_RIGHT, 114, 29, GREEN)
		if j.gear: draw_string(font, Vector2(W - 150, H - 66), "GEAR", HORIZONTAL_ALIGNMENT_RIGHT, 114, 26, GREEN)
		if ck.master_arm: draw_string(font, Vector2(c.x - 60, H - 40), "ARM  IRIS-T", HORIZONTAL_ALIGNMENT_CENTER, 120, 26, GREEN)
		# the bank scale under the ladder
		for a in [-45, -30, -20, -10, 0, 10, 20, 30, 45]:
			var ang := deg_to_rad(float(a)) + PI / 2
			var r0 := 150.0
			var p := c + Vector2(cos(ang), sin(ang)) * r0 + Vector2(0, 20)
			draw_line(p, p + Vector2(cos(ang), sin(ang)) * (12.0 if a % 30 == 0 else 7.0), GREEN, 3.5)
		var pa := -bank + PI / 2
		var pp := c + Vector2(cos(pa), sin(pa)) * 146.0 + Vector2(0, 20)
		draw_colored_polygon(PackedVector2Array([pp, pp + Vector2(cos(pa + 0.06), sin(pa + 0.06)) * -12.0, pp + Vector2(cos(pa - 0.06), sin(pa - 0.06)) * -12.0]), GREEN)
		# diamonds on what the radar holds, if it's in the HUD's field of view
		var eye: Vector3 = j.global_position
		for ct in ck._contacts():
			var rel: Vector3 = b.inverse() * ((ct[0] as Vector3) - eye)
			if rel.z < 50.0: continue
			var sx := rad_to_deg(atan2(-rel.x, rel.z)) * ppd
			var sy := -rad_to_deg(atan2(rel.y, rel.z)) * ppd
			if absf(sx) > W * 0.46 or absf(sy) > H * 0.46: continue
			var q := c + Vector2(sx, sy)
			draw_polyline(PackedVector2Array([q + Vector2(0, -12), q + Vector2(12, 0), q + Vector2(0, 12), q + Vector2(-12, 0), q + Vector2(0, -12)]), GREEN, 3.5)
			draw_string(font, q + Vector2(16, 6), "%.1f" % ((ct[0] as Vector3).distance_to(eye) / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, GREEN)

# ======================================================================== the WAD
class WadDraw extends Control:
	var ck
	const BG := Color(0.02, 0.03, 0.045)
	const FRAME := Color(0.28, 0.34, 0.4)
	const TXT := Color(0.85, 0.92, 1.0)
	const CYAN := Color(0.3, 0.85, 1.0)
	const GRN := Color(0.35, 1.0, 0.5)
	const AMB := Color(1.0, 0.72, 0.2)
	const RED := Color(1.0, 0.3, 0.25)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_dt: float) -> void:
		if ck and ck.visible: queue_redraw()

	func _draw() -> void:
		if ck == null: return
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(Vector2.ZERO, size), BG)
		# (the map's turned picture spills over: the panes after it paint their own background)
		_map(Rect2(0, 36, 470, 430), font)
		draw_rect(Rect2(470, 36, 730, 430), BG)
		_pfd(Rect2(470, 36, 360, 430), font)
		draw_rect(Rect2(830, 36, 370, 430), BG)
		_tac(Rect2(830, 36, 370, 430), font)
		# soft keys along the top, the status line along the bottom
		draw_rect(Rect2(0, 0, size.x, 36), Color(0.05, 0.07, 0.09))
		var keys := ["MAP", "TAC", "PFD", "SMS", "ENG", "FUEL", "COM", "EW", "DL", "SYS"]
		for k in keys.size():
			var r := Rect2(8 + k * 119, 5, 110, 26)
			var lit: bool = k in [0, 1, 2]
			draw_rect(r, Color(0.1, 0.16, 0.2) if lit else Color(0.07, 0.09, 0.11))
			draw_rect(r, CYAN if lit else FRAME, false, 1.5)
			draw_string(font, r.position + Vector2(0, 19), keys[k], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, TXT if lit else FRAME)
		draw_rect(Rect2(0, 466, size.x, 34), Color(0.05, 0.07, 0.09))
		var j: Jet = ck.jet
		var tod := Time.get_time_dict_from_system()
		draw_string(font, Vector2(14, 489), "JAS 39E  39-271  F 17     %s     MASTER ARM %s     %s" % ["ENG RUN" if j.engine else "ENG OFF", "ON" if ck.master_arm else "SAFE", "%02d:%02d:%02d" % [tod.hour, tod.minute, tod.second]], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TXT)
		for x in [470.0, 830.0]:
			draw_line(Vector2(x, 36), Vector2(x, 466), FRAME, 3.0)

	# ---- the moving map: heading up, the world's own map under range rings and contacts
	func _map(r: Rect2, font: Font) -> void:
		var j: Jet = ck.jet
		var c := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.62)
		var p := j.global_position
		var hdg := deg_to_rad(ck._heading())
		var m_per_px: float = ck.map_km * 1000.0 / r.size.x
		var tex: Texture2D = ck.gr.map_tex
		if tex:
			var k := 4.0 / m_per_px                # screen px per texture px
			var src_c := Vector2(p.x - City.WORLD_X0, p.z - City.WORLD_Z0) / 4.0
			var half := Vector2(r.size.x, r.size.x) * 0.75 / k
			draw_set_transform(c, -hdg, Vector2(k, k))
			draw_texture_rect_region(tex, Rect2(-half, half * 2.0), Rect2(src_c - half, half * 2.0), Color(0.62, 0.66, 0.72))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_rect(r, Color(0.08, 0.12, 0.1))
		# range rings, a compass round the outer one
		for k in [0.25, 0.5]:
			draw_arc(c, r.size.x * k, 0, TAU, 64, Color(1, 1, 1, 0.35), 1.5, true)
		var rr := r.size.x * 0.5
		for d in range(0, 360, 10):
			var a := deg_to_rad(float(d)) - hdg - PI / 2
			var dir := Vector2(cos(a), sin(a))
			draw_line(c + dir * rr, c + dir * (rr - (12.0 if d % 30 == 0 else 6.0)), Color(1, 1, 1, 0.7), 1.5)
			if d % 90 == 0:
				draw_string(font, c + dir * (rr - 26.0) + Vector2(-8, 6), ["N", "E", "S", "W"][d / 90], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TXT)
		draw_string(font, c + Vector2(r.size.x * 0.25 + 4, -4), "%d" % int(ck.map_km * 0.25), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TXT)
		draw_string(font, c + Vector2(r.size.x * 0.5 - 30, -4), "%d KM" % int(ck.map_km * 0.5), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TXT)
		# what else is flying (or driving) out there
		for ct in ck._contacts():
			var q: Vector3 = ct[0]
			var rel := Vector2(q.x - p.x, q.z - p.z) / m_per_px
			rel = rel.rotated(-hdg)
			var s := c + rel
			if not r.grow(-6).has_point(s): continue
			var col := AMB if ct[1] == "air" else CYAN
			draw_rect(Rect2(s - Vector2(6, 6), Vector2(12, 12)), col, false, 2.0)
		# own ship
		var ship := PackedVector2Array([c + Vector2(0, -14), c + Vector2(9, 8), c + Vector2(0, 3), c + Vector2(-9, 8)])
		draw_colored_polygon(ship, Color(1, 1, 1))
		draw_line(c, c + Vector2(0, -r.size.y * 0.6), Color(1, 1, 1, 0.4), 1.0)
		draw_rect(Rect2(r.position + Vector2(8, 8), Vector2(150, 26)), Color(0, 0, 0, 0.6))
		draw_string(font, r.position + Vector2(14, 27), "MAP  HDG UP  %d KM" % int(ck.map_km), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CYAN)

	# ---- the primary flight display
	func _pfd(r: Rect2, font: Font) -> void:
		var j: Jet = ck.jet
		var c := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.46)
		var b := j.global_basis
		var pitch := rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0)))
		var bank := -j._bank()
		var ppd := 4.2
		var ar := Rect2(r.position + Vector2(56, 14), Vector2(r.size.x - 112, r.size.y * 0.72))
		# sky and ground: a big quad split by the rotated horizon
		var n := Vector2(sin(bank), -cos(bank))
		var hc := c + n * (-pitch * ppd)
		var t := Vector2(cos(bank), sin(bank))
		var big := 900.0
		var win := PackedVector2Array([ar.position, Vector2(ar.end.x, ar.position.y), ar.end, Vector2(ar.position.x, ar.end.y)])
		for half in [[n, Color(0.18, 0.45, 0.78)], [-n, Color(0.45, 0.3, 0.16)]]:
			var hn: Vector2 = half[0]
			for pg in Geometry2D.intersect_polygons(PackedVector2Array([hc - t * big, hc + t * big, hc + t * big + hn * big, hc - t * big + hn * big]), win):
				draw_colored_polygon(pg, half[1])
		var hl := Geometry2D.clip_polyline_with_polygon(PackedVector2Array([hc - t * big, hc + t * big]), win)
		for seg in hl: draw_polyline(seg, Color(1, 1, 1), 2.0)
		for L in range(-30, 35, 10):
			if L == 0: continue
			var lc := hc + n * (L * ppd)
			var w := 38.0 if L % 20 == 0 else 22.0
			draw_line(lc - t * w, lc + t * w, Color(1, 1, 1, 0.9), 2.0)
			draw_string(font, lc + t * (w + 4) + Vector2(0, 6), str(absi(L)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))
		# mask everything outside the attitude window with the background
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, ar.position.y - r.position.y), BG)
		draw_rect(Rect2(r.position.x, ar.end.y, r.size.x, r.end.y - ar.end.y), BG)
		draw_rect(Rect2(r.position.x, ar.position.y, ar.position.x - r.position.x, ar.size.y), BG)
		draw_rect(Rect2(ar.end.x, ar.position.y, r.end.x - ar.end.x, ar.size.y), BG)
		draw_rect(ar, FRAME, false, 2.0)
		# the aircraft symbol
		draw_polyline(PackedVector2Array([c + Vector2(-60, 0), c + Vector2(-22, 0), c + Vector2(-14, 10)]), Color(1, 0.85, 0.1), 4.0)
		draw_polyline(PackedVector2Array([c + Vector2(60, 0), c + Vector2(22, 0), c + Vector2(14, 10)]), Color(1, 0.85, 0.1), 4.0)
		draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), Color(1, 0.85, 0.1))
		# speed and altitude tapes
		var kmh := j.vel.length() * 3.6
		var alt := j.global_position.y - City.WATER_Y
		for side in [0, 1]:
			var x0 := r.position.x + 4.0 if side == 0 else ar.end.x + 4.0
			var val := kmh if side == 0 else alt
			var step := 50.0 if side == 0 else 100.0
			draw_rect(Rect2(x0, ar.position.y, 48, ar.size.y), Color(0.06, 0.08, 0.1))
			var v0 := floorf((val - step * 3.0) / step) * step
			for k in 8:
				var vv := v0 + k * step
				var y := c.y - (vv - val) * (ar.size.y / (step * 6.0))
				if y < ar.position.y + 8 or y > ar.end.y - 4: continue
				draw_line(Vector2(x0 + (40 if side == 0 else 0), y), Vector2(x0 + (48 if side == 0 else 8), y), TXT, 1.5)
				if vv >= 0: draw_string(font, Vector2(x0 + (0 if side == 0 else 10), y + 5), "%d" % int(vv), HORIZONTAL_ALIGNMENT_LEFT, 38, 12, TXT)
			draw_rect(Rect2(x0 - 2, c.y - 13, 52, 26), Color(0, 0, 0))
			draw_rect(Rect2(x0 - 2, c.y - 13, 52, 26), TXT, false, 1.5)
			draw_string(font, Vector2(x0 - 2, c.y + 6), "%d" % int(val), HORIZONTAL_ALIGNMENT_CENTER, 52, 15, Color(1, 1, 1))
		draw_string(font, Vector2(r.position.x + 4, ar.position.y - 2), "KM/H", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CYAN)
		draw_string(font, Vector2(ar.end.x + 4, ar.position.y - 2), "M", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CYAN)
		# heading arc under the attitude window
		var hdg: float = ck._heading()
		var hcen := Vector2(c.x, ar.end.y + 66)
		draw_arc(hcen, 60, PI * 1.12, PI * 1.88, 32, TXT, 1.5, true)
		for d in range(-40, 41, 10):
			var hv := int(roundf(hdg / 10.0)) * 10 + d
			var a := deg_to_rad(hv - hdg) * 1.0 - PI / 2
			if absf(a + PI / 2) > 0.4 * PI: continue
			var dir := Vector2(cos(a), sin(a))
			draw_line(hcen + dir * 60, hcen + dir * 50, TXT, 1.5)
			if posmod(hv, 30) == 0: draw_string(font, hcen + dir * 38 + Vector2(-10, 4), "%d" % (posmod(hv, 360) / 10), HORIZONTAL_ALIGNMENT_CENTER, 20, 12, TXT)
		draw_string(font, hcen + Vector2(-30, -64), "%03d°" % int(hdg), HORIZONTAL_ALIGNMENT_CENTER, 60, 16, Color(1, 1, 1))
		draw_string(font, Vector2(r.position.x + 8, r.end.y - 8), "G %.1f" % ck.gr.gload, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GRN)
		draw_string(font, Vector2(r.end.x - 90, r.end.y - 8), "M %.2f" % (j.vel.length() / 340.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GRN)

	# ---- the tactical page: radar sector with contacts, the stores, the engine and fuel
	func _tac(r: Rect2, font: Font) -> void:
		var j: Jet = ck.jet
		var apex := r.position + Vector2(r.size.x * 0.5, 250)
		var R := 210.0
		var rng := 40000.0
		draw_colored_polygon(PackedVector2Array([apex, apex + Vector2(-R * sin(PI / 3), -R * cos(PI / 3)), apex + Vector2(0, -R), apex + Vector2(R * sin(PI / 3), -R * cos(PI / 3))]), Color(0.03, 0.1, 0.08))
		for k in [0.25, 0.5, 0.75, 1.0]:
			draw_arc(apex, R * k, -PI / 2 - PI / 3, -PI / 2 + PI / 3, 24, Color(0.35, 1.0, 0.5, 0.35), 1.2, true)
		for a in [-PI / 3, -PI / 6, 0.0, PI / 6, PI / 3]:
			draw_line(apex, apex + Vector2(sin(a), -cos(a)) * R, Color(0.35, 1.0, 0.5, 0.25), 1.0)
		# the sweep
		var sw := sin(Time.get_ticks_msec() * 0.0015) * PI / 3
		draw_line(apex, apex + Vector2(sin(sw), -cos(sw)) * R, Color(0.35, 1.0, 0.5, 0.8), 2.0)
		var b := j.global_basis
		var np := 0
		for ct in ck._contacts():
			var rel: Vector3 = b.inverse() * ((ct[0] as Vector3) - j.global_position)
			var d := Vector2(rel.x, rel.z).length()
			if d > rng or rel.z <= 0.0: continue
			var az := atan2(-rel.x, rel.z)
			if absf(az) > PI / 3: continue
			var s := apex + Vector2(sin(az), -cos(az)) * (d / rng * R)
			var col := AMB if ct[1] == "air" else CYAN
			draw_rect(Rect2(s - Vector2(6, 6), Vector2(12, 12)), col, false, 2.0)
			draw_string(font, s + Vector2(9, 4), "%+d" % int((ct[0] as Vector3).y / 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
			np += 1
		draw_string(font, r.position + Vector2(10, 22), "TAC  RDR 40 KM   %d TRK" % np, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, GRN)
		# the stores: the wingtips, under the wings, the tank, the gun
		var sy := 270.0
		draw_line(Vector2(r.position.x + 10, sy), Vector2(r.end.x - 10, sy), FRAME, 1.5)
		var sc := Vector2(r.position.x + r.size.x * 0.5, sy + 40)
		draw_polyline(PackedVector2Array([sc + Vector2(0, -26), sc + Vector2(70, 14), sc + Vector2(70, 20), sc + Vector2(12, 18), sc + Vector2(0, 26), sc + Vector2(-12, 18), sc + Vector2(-70, 20), sc + Vector2(-70, 14), sc + Vector2(0, -26)]), TXT, 1.5)
		var armc := RED if ck.master_arm else GRN
		for st in [[-74, "IR-T"], [-40, "MTR"], [0, "TNK"], [40, "MTR"], [74, "IR-T"]]:
			draw_rect(Rect2(sc + Vector2(st[0] - 4, 22), Vector2(8, 10)), armc)
			draw_string(font, sc + Vector2(st[0] - 22, 48), st[1], HORIZONTAL_ALIGNMENT_CENTER, 44, 12, TXT)
		draw_string(font, Vector2(r.position.x + 10, sy + 20), "SMS  GUN 120", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TXT)
		# engine and fuel
		var ey := sy + 110.0
		var n2: float = j.spool * (68.0 + 32.0 * j.throttle)
		var egt: float = j.spool * (420.0 + 380.0 * j.throttle + (120.0 if j.burner else 0.0))
		var fuel_kg: float = ck.gr.fuel * 3400.0
		for k in 3:
			var x := r.position.x + 20 + k * 116
			var f: float = [n2 / 104.0, egt / 950.0, ck.gr.fuel][k]
			var colr: Color = [GRN, AMB if egt > 850.0 else GRN, AMB if ck.gr.fuel < 0.2 else GRN][k]
			draw_rect(Rect2(x, ey, 96, 10), Color(0.1, 0.12, 0.14))
			draw_rect(Rect2(x, ey, 96 * clampf(f, 0.0, 1.0), 10), colr)
			draw_string(font, Vector2(x, ey + 28), ["N2 %d%%" % int(n2), "EGT %d" % int(egt), "FUEL %d" % int(fuel_kg)][k], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TXT)
		if j.burner: draw_string(font, Vector2(r.end.x - 60, ey - 8), "A/B", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, AMB)

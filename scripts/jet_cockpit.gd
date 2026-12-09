class_name JetCockpit
extends CockpitKit
## The VX-1's cockpit: a head-up display on the combiner glass (speed, height, climb, throttle,
## nozzle angle, gear), the instrument panel with the airspeed and altimeter dials either side of
## a multi-function display (attitude, altitude and radar height, climb, speed, heading, mode:
## FlightGauges drawn into a SubViewport and shown on the screen), the throttle and nozzle levers
## by the left hand, the gear handle on the right, a start button and the light switch.
## Everything you fly by is in here, nothing is drawn over the view. Cabin space: +X right,
## -Z forward.

const EYE := Vector3(0.0, 3.02, 0.25)

var jet: Jet
var cam: Camera3D
var active_view := false
var hud: Label3D
var thr_n: Node3D
var noz_n: Node3D
var gear_n: Node3D
var g := {}
var mfd_vp: SubViewport

func setup(j: Jet) -> void:
	jet = j
	var dark := mat(0x2a2e33, 0.7)
	var black := mat(0x15171a, 0.6)
	# tub, coaming and the front panel
	box(self, Vector3(1.1, 0.05, 2.4), Vector3(0, 2.2, 0.2), dark)
	for sx in [-1.0, 1.0]:
		box(self, Vector3(0.06, 0.65, 2.4), Vector3(sx * 0.55, 2.5, 0.2), dark)
		box(self, Vector3(0.25, 0.04, 1.4), Vector3(sx * 0.45, 2.72, 0.1), dark)
	var panel := node(self, Vector3(0, 2.6, -0.62), Vector3(-0.35, 0, 0))
	box(panel, Vector3(1.0, 0.42, 0.04), Vector3(0, 0, -0.02), mat(0x23272b, 0.6))
	g.spd = gauge(panel, Vector3(-0.28, 0.02, 0.002), 0.085, 225, 270, 30, 5, [], [0, 200, 400, 600], "KT")
	g.alt = gauge(panel, Vector3(0.28, 0.02, 0.002), 0.085, 90, 360, 50, 5, [], [0, 2, 4, 6, 8], "ALT x100 m", 1, true)
	button(panel, Vector3(0.0, -0.14, 0.006), 0.09, 0.05, "START", "Engine start / stop (I)", "START")
	# the multi-function display between the dials: drawn at twice its size for crisp figures
	mfd_vp = SubViewport.new()
	mfd_vp.size = Vector2i(FlightGauges.SIZE * 2.0)
	mfd_vp.transparent_bg = false
	mfd_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var fg := FlightGauges.new()
	fg.jet = j
	fg.scale = Vector2(2, 2)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.04)
	bg.size = FlightGauges.SIZE * 2.0
	mfd_vp.add_child(bg)
	mfd_vp.add_child(fg)
	add_child(mfd_vp)
	box(panel, Vector3(0.38, 0.185, 0.02), Vector3(0, 0.035, 0.0), black)          # the bezel
	var scr := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.35, 0.35 * FlightGauges.SIZE.y / FlightGauges.SIZE.x)
	scr.mesh = qm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = mfd_vp.get_texture()
	sm.albedo_color = Color(1.1, 1.1, 1.1)
	scr.material_override = sm
	scr.position = Vector3(0, 0.035, 0.0115)
	panel.add_child(scr)
	# the head-up display: a tilted glass with green figures on it
	box(self, Vector3(0.22, 0.12, 0.08), Vector3(0, 2.82, -0.72), black)
	var comb := StandardMaterial3D.new()
	comb.albedo_color = Color(0.4, 0.8, 0.5, 0.12)
	comb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	box(self, Vector3(0.24, 0.2, 0.005), Vector3(0, 3.0, -0.78), comb, Vector3(0.25, 0, 0))
	hud = label(self, "", Vector3(0, 3.05, -0.79), 0.02, Color(0.45, 1.0, 0.55), 48)
	hud.width = 400
	hud.no_depth_test = true
	# throttle and nozzle levers on the left console, gear handle on the right
	var lc := node(self, Vector3(-0.45, 2.75, 0.05))
	box(lc, Vector3(0.2, 0.04, 0.45), Vector3(0, -0.02, 0), black)
	thr_n = node(lc, Vector3(-0.04, 0, 0))
	var tk := box(thr_n, Vector3(0.05, 0.14, 0.05), Vector3(0, 0.07, 0), mat(0x30343a, 0.5))
	ctl(thr_n, Vector3(0.04, 0.08, 0.04), "Throttle: Space / Shift", "THROTTLE", tk, Vector3(0, 0.07, 0))
	noz_n = node(lc, Vector3(0.06, 0, 0))
	var nk := box(noz_n, Vector3(0.03, 0.1, 0.03), Vector3(0, 0.05, 0), mat(0xd8d8d0, 0.4))
	ctl(noz_n, Vector3(0.03, 0.06, 0.03), "Nozzle lever: hover / flight (N)", "NOZZLE", nk, Vector3(0, 0.05, 0))
	var rc := node(self, Vector3(0.45, 2.75, -0.1))
	box(rc, Vector3(0.2, 0.04, 0.3), Vector3(0, -0.02, 0), black)
	gear_n = node(rc, Vector3(0, 0, 0))
	var gk := box(gear_n, Vector3(0.04, 0.12, 0.04), Vector3(0, 0.06, 0), mat(0xe8e8e0, 0.4))
	ctl(gear_n, Vector3(0.04, 0.07, 0.04), "Gear (G)", "GEAR", gk, Vector3(0, 0.06, 0))
	var ls := toggle(rc, Vector3(0.05, 0.02, 0.1), "LTS", "Lights (L)", "LIGHTS")
	ls.rotation.x = -PI / 2
	# canopy bow and the seat headrest
	box(self, Vector3(0.9, 0.06, 0.06), Vector3(0, 3.35, -0.9), black)
	box(self, Vector3(0.45, 0.5, 0.12), Vector3(0, 2.95, 0.75), mat(0x30343a, 0.8))

func press(act: String, dir: int) -> void:
	match act:
		"START": jet.start_stop()
		"NOZZLE": jet.toggle_nozzle()
		"GEAR": jet.toggle_gear()
		"LIGHTS": jet.lights = not jet.lights
		"THROTTLE": jet.throttle = clampf(jet.throttle + 0.1 * dir, 0.0, 1.0)
	jet.synth.play("click")

func release() -> void:
	pass

func update(_dt: float) -> void:
	var kt := jet.vel.length() * 1.944
	set_needle(g.spd, clampf(kt / 600.0, 0, 1))
	set_needle(g.alt, fposmod(jet.altitude() / 1000.0, 1.0))
	thr_n.rotation.x = -jet.throttle * 0.8
	noz_n.rotation.x = -jet.nozzle * 1.2
	gear_n.rotation.x = 0.0 if jet.gear else -0.8
	# the display only renders while you are in the cockpit
	mfd_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if not visible: return
	hud.text = "%3d KT      %4d M\nVS %+.1f   THR %d%%%s\nNOZ %2d°   %s" % [int(kt), int(jet.altitude()), jet.vel.y, int(jet.throttle * 100), " AB" if jet.burner else "", int(jet.nozzle * 90), "GEAR DN" if jet.gear else "GEAR UP"]
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.2))
	elif not hover.is_empty():
		set_hover({})

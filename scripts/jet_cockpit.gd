class_name JetCockpit
extends CockpitKit
## The VX-1's cockpit: a head-up display on the combiner glass (speed, height, climb, throttle,
## nozzle angle, gear), the instrument panel with the airspeed and altimeter dials either side of
## a multi-function display (attitude, altitude and radar height, climb, speed, heading, mode:
## FlightGauges drawn into a SubViewport and shown on the screen), the throttle and nozzle levers
## by the left hand, the gear handle on the right, centre stick and backlit pushbuttons.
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

const Trim = preload("res://scripts/vx_mesh.gd")
var vx_stick: Node3D
var vx_status: Label3D
var vx_power: MeshInstance3D
var vx_lights: MeshInstance3D
var vx_screen: FlightGauges
var refresh := 0.0

func setup(j: Jet) -> void:
	jet = j
	var black := mat(0x101923)
	var tub := Trim.new()
	tub.rail(Vector3(0,2.2,-0.75),Vector3(0,2.2,0.64),1.2,0.06,0x1d2831)
	# Upholstered bucket, shoulder bolsters, consoles and a segmented windscreen arch.
	tub.body([[Vector3(0,2.56,0.68),0.29,0.36],[Vector3(0,2.56,0.54),0.26,0.32]],0x445151)
	tub.body([[Vector3(0,2.99,0.73),0.21,0.19],[Vector3(0,2.99,0.56),0.17,0.16]],0x26353c)
	tub.rail(Vector3(0,2.31,0.61),Vector3(0,2.31,-0.07),0.53,0.13,0x46534f)
	for side in [-1,1]:
		var s := float(side)
		tub.rail(Vector3(s*0.244,2.35,0.47),Vector3(s*0.21,2.87,0.51),0.086,0.13,0x233136)
		tub.rail(Vector3(s*0.58,2.48,0.72),Vector3(s*0.55,2.48,-0.88),0.09,0.68,0x1b2835)
		tub.rail(Vector3(s*0.55,2.82,0.72),Vector3(s*0.53,2.82,-0.88),0.094,0.05,0x526576)
		tub.rail(Vector3(s*0.446,2.56,0.48),Vector3(s*0.446,2.56,-0.68),0.226,0.24,0x2d3e4d)
		var bow := [Vector3(s*0.53,2.82,-0.75),Vector3(s*0.47,3.15,-0.71),
			Vector3(s*0.32,3.34,-0.63),Vector3(s*0.16,3.415,-0.58),Vector3(0,3.43,-0.57)]
		for k in bow.size()-1:
			tub.rail(bow[k],bow[k+1],0.032,0.032,0x23303e)
			tub.rail(bow[k]*0.994,bow[k+1]*0.994,0.012,0.012,0x8c9da3)
		tub.rail(Vector3(s*0.53,2.82,-0.75),Vector3(s*0.31,2.853,-0.56),0.083,0.046,0x182431)
		tub.rail(Vector3(s*0.49,2.684,-0.46),Vector3(s*0.49,2.684,0.31),0.009,0.006,0xe48538)
		tub.rail(Vector3(s*0.52,2.565,-0.83),Vector3(s*0.52,2.565,-0.37),0.18,0.455,0x263645)
		tub.rail(Vector3(s*0.465,2.705,-0.53),Vector3(s*0.465,2.705,-0.35),0.17,0.07,0x415767)
	tub.rail(Vector3(0,2.46,-0.86),Vector3(0,2.46,-0.72),1.07,0.64,0x182431)
	tub.finish(self)
	var panel := node(self,Vector3(0,2.635,-0.545),Vector3(-0.39,0,0))
	var dash := Trim.new()
	dash.body([[Vector3(0,0,-0.24),0.57,0.23],[Vector3(0,0,-0.048),0.548,0.22],
		[Vector3.ZERO,0.51,0.205]],0x2d404f,[0x141e2a,0x182433,0x415766])
	dash.body([[Vector3(0,0.04,0),0.241,0.126],[Vector3(0,0.04,0.018),0.233,0.117]],0x101821)
	for side in [-1,1]:
		var s := float(side)
		dash.rail(Vector3(0,0.197,0.027),Vector3(s*0.265,0.197,0.027),0.074,0.027,0x111c27)
		dash.rail(Vector3(s*0.265,0.197,0.027),Vector3(s*0.474,0.116,0.027),0.034,0.034,0x111c27)
		dash.rail(Vector3(s*0.236,-0.081,0.008),Vector3(s*0.236,0.122,0.008),0.009,0.01,0x83a1ae)
	dash.finish(panel)
	g.spd = gauge(panel,Vector3(-0.342,0.012,0.014),0.085,225,270,30,5,[],[0,200,400,600],"KT")
	g.alt = gauge(panel,Vector3(0.342,0.012,0.014),0.085,90,360,50,5,[],[0,2,4,6,8],"AGL x100 m",1,true)
	vx_power = button(panel,Vector3(-0.321,-0.128,0.016),0.122,0.05,"ENGINE","Engine start / stop (I)","START")
	vx_lights = button(panel,Vector3(0.321,-0.128,0.016),0.122,0.05,"LIGHTS","Lights (L)","LIGHTS")
	for keycap in [vx_power,vx_lights]:
		(keycap.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vx_status = label(panel,"",Vector3(0,-0.117,0.021),0.017,Color("94e6ed"))
	# the multi-function display between the dials: drawn at twice its size for crisp figures
	mfd_vp = SubViewport.new()
	mfd_vp.size = Vector2i(FlightGauges.SIZE * 2.0)
	mfd_vp.transparent_bg = false
	mfd_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vx_screen = FlightGauges.new()
	vx_screen.jet = j
	vx_screen.scale = Vector2(2, 2)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.04)
	bg.size = FlightGauges.SIZE * 2.0
	mfd_vp.add_child(bg)
	mfd_vp.add_child(vx_screen)
	add_child(mfd_vp)
	vx_screen.set_process(false)
	var scr := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.436, 0.436 * FlightGauges.SIZE.y / FlightGauges.SIZE.x)
	scr.mesh = qm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = mfd_vp.get_texture()
	sm.albedo_color = Color(1.1, 1.1, 1.1)
	scr.material_override = sm
	scr.position = Vector3(0, 0.04, 0.024)
	panel.add_child(scr)
	# Combiner, console guides and moving controls.
	var comb := mat(0x548f93)
	comb.albedo_color.a = 0.09
	comb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pane := box(self,Vector3(0.39,0.212,0.003),Vector3(0,3.0,-0.699),comb,Vector3(0.14,0,0))
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hud = label(self,"",Vector3(0,3.015,-0.67),0.022,Color("80ffbd"),48)
	hud.outline_size = 5
	var rails := Trim.new()
	for x in [-0.46,-0.373,0.419]:
		rails.rail(Vector3(x,2.683,-0.41),Vector3(x,2.683,0.01),0.045,0.006,0x0b121e)
	for s in [-1,1]:
		rails.rail(Vector3(s*0.18,2.8,-0.65),Vector3(s*0.195,2.94,-0.705),0.017,0.021,0x324555)
	rails.finish(self)
	thr_n = node(self,Vector3(-0.46,2.68,-0.14))
	var tk := box(thr_n,Vector3(0.032,0.122,0.035),Vector3(0,0.061,0),black)
	box(thr_n,Vector3(0.082,0.042,0.073),Vector3(0,0.125,0),mat(0x67818d))
	ctl(thr_n,Vector3(0.041,0.079,0.039),"Throttle ±10% in flight · auto in hover","THROTTLE",tk,Vector3(0,0.077,0))
	noz_n = node(self,Vector3(-0.373,2.68,-0.19))
	var nk := box(noz_n,Vector3(0.023,0.124,0.023),Vector3(0,0.062,0),mat(0xbcc7cc))
	box(noz_n,Vector3(0.056,0.05,0.056),Vector3(0,0.117,0),mat(0xf4792a))
	ctl(noz_n,Vector3(0.03,0.074,0.03),"Hover / flight (N)","NOZZLE",nk,Vector3(0,0.071,0))
	gear_n = node(self,Vector3(0.419,2.68,-0.19))
	var gk := box(gear_n,Vector3(0.024,0.12,0.024),Vector3(0,0.06,0),mat(0xc0c9cd))
	disc(gear_n,0.04,0.038,Vector3(0,0.12,0),black,12).rotation = Vector3(0,0,PI/2)
	ctl(gear_n,Vector3(0.036,0.08,0.04),"Landing gear (G)","GEAR",gk,Vector3(0,0.08,0))
	vx_stick = node(self,Vector3(0,2.245,-0.092))
	var grip := Trim.new()
	grip.rail(Vector3.ZERO,Vector3(0,0.211,0),0.036,0.04,0x657785)
	grip.rail(Vector3(0,0.19,0),Vector3(0,0.313,-0.036),0.059,0.06,0x1b2731)
	grip.body([[Vector3(0,0.31,-0.07),0.04,0.044],[Vector3(0,0.31,0),0.038,0.033]],0x374858)
	grip.finish(vx_stick)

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

func update(dt: float) -> void:
	if not visible or not active_view or not jet.occupied:
		mfd_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		refresh = 0.0
		if not hover.is_empty(): set_hover({})
		return
	if cam: set_hover(pick(cam.global_position,-cam.global_basis.z,1.2))
	vx_stick.rotation = Vector3(-jet.vx_input.y*0.22,0,-jet.vx_input.x*0.24)
	thr_n.rotation.x = -jet.throttle*0.8
	noz_n.rotation.x = -jet.nozzle*0.86
	gear_n.rotation.x = -0.8*(1.0-jet.gear_pos)
	refresh -= dt
	if refresh > 0: return
	refresh = maxf(0.0, refresh + 1.0/20.0)
	vx_screen.queue_redraw()
	mfd_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var kt := jet.vel.length()*1.944
	var agl := jet.altitude()
	set_needle(g.spd,clampf(kt/600.0,0,1))
	set_needle(g.alt,fposmod(agl/1000.0,1.0))
	var gear_text := "DN" if jet.gear_pos >= 0.999 else ("UP" if jet.gear_pos <= 0.001 else "MOV")
	var mode := "HOVER" if jet.nozzle_target > 0.5 else "FLIGHT"
	vx_status.text = "RPM %3d%%   %s   GEAR %s%s" % [roundi(jet.spool*100),mode,gear_text,"   BRK" if jet.brakes else ""]
	(vx_power.material_override as StandardMaterial3D).albedo_color = Color("147264" if jet.engine else "683628")
	(vx_lights.material_override as StandardMaterial3D).albedo_color = Color("186385" if jet.lights else "243240")
	hud.text = "%3d KT        %4d M AGL\n\nVS %+.1f     THR %d%%%s\nNOZ %2d°     GEAR %s" % [int(kt),int(agl),jet.vel.y,int(jet.throttle*100)," AB" if jet.burner else "",roundi(jet.nozzle*90),gear_text]

extends SceneTree
var failures := 0
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		failures += 1

func run() -> void:
	var road := preload("res://scripts/road_network.gd").new()
	road.build([
		{"name":"Main street","kind":"main","w":3.0,"pts":PackedVector2Array([Vector2(0,0),Vector2(0,20),Vector2(0,40)]),"h":[0,0,0]},
		{"name":"East road","kind":"road","w":2.5,"pts":PackedVector2Array([Vector2(0,40),Vector2(20,40),Vector2(40,40)]),"h":[0,0,0]},
		{"name":"Island","kind":"road","w":2.5,"pts":PackedVector2Array([Vector2(120,120),Vector2(140,120)]),"h":[0,0]},
	],[["Start",0,0,5],["Finish",40,40,5],["Island",140,120,5]])
	var nav := preload("res://scripts/navigation_service.gd").new()
	nav.register_network("Test",road)
	nav.update(Vector3.ZERO,0,0,true)
	nav.set_destination("Finish")
	check(nav.status=="Navigating" and is_equal_approx(nav.remaining,80),"Connected route length")
	check(nav.instruction.begins_with("Turn left"),"Turn guidance")
	nav.update(Vector3(0,0,40),0,1,true)
	check(is_equal_approx(nav.remaining,40),"Route updates from current position")
	nav.set_destination("Island")
	check(nav.status=="No connected driving route" and nav.route_points.is_empty(),"No phantom path over water")
	nav.update(Vector3(900,0,900),0,1,true)
	check(nav.status=="No road coverage","No coverage handling")
	var junction := preload("res://scripts/road_network.gd").new()
	junction.build([
		{"kind":"street","w":3.0,"pts":PackedVector2Array([Vector2(-1,0),Vector2(12,0)]),"h":[0,0]},
		{"kind":"street","w":3.0,"pts":PackedVector2Array([Vector2(0,-8),Vector2(0,8)]),"h":[0,0]},
	],[])
	var nearest := junction.graph.get_closest_point(Vector3(-1,0,0))
	check(junction.xy(nearest).is_equal_approx(Vector2.ZERO),"Ignore trimmed overhang when snapping to a junction")
	var scene := Node3D.new()
	root.add_child(scene)
	var car := Vehicle.new()
	car.electric = true
	var model := preload("res://scripts/electric_car.gd").build(Color.WHITE)
	scene.add_child(model)
	check(model.get_meta("wheels").size()==4,"Model wheels")
	check(model.get_meta("wheel_spins").size()==4,"Independent wheel spin pivots")
	var painted := 0
	var headlamps := 0
	for mi: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for i in mi.mesh.get_surface_count():
			var material := mi.get_surface_override_material(i)
			if material == model.get_meta("head"): headlamps += 1
			if material is StandardMaterial3D and material.albedo_color == Color.WHITE: painted += 1
	check(painted>0 and headlamps>0,"Imported coachwork and headlamp material overrides")
	var interior := CarInterior.new()
	scene.add_child(interior)
	var camera := Camera3D.new()
	scene.add_child(camera)
	interior.ev_display.navigation.register_network("Test",road)
	interior.attach(car)
	interior.set_cockpit(true,camera)
	interior.set_pedals(0,1)
	interior.press("START",1)
	check(interior.running(),"Instant READY without cranking")
	interior.set_pedals(1,0)
	check(interior.parked_brake(),"Throttle in P must not release parking brake")
	interior.set_pedals(0,1)
	interior.key(KEY_E,true)
	check(interior.gear()=="R","Brake interlock permits reverse")
	interior.set_pedals(1,0)
	check(not interior.parked_brake(),"EV electronic parking brake releases in R")
	interior.set_pedals(0,1)
	interior.key(KEY_E,true)
	interior.key(KEY_E,true)
	interior.key(KEY_P,true)
	interior.set_pedals(1,0)
	check(interior.gear()=="D" and not interior.parked_brake(),"EV electronic parking brake releases in D")
	interior.set_pedals(0,1)
	car.cab.gear=0

	interior.ev_display.selection = "Finish"
	interior.press("EV_4",1)
	check(interior.ev_display.navigation.destination=="Finish","Route control")
	interior.press("EV_1",1)
	check(interior.ev_display.page==1,"Camera control")
	interior.update(.16,camera)
	car.cab.gear=1
	interior.update(.16,camera)
	check(interior.ev_display.page==1,"Reverse camera")
	car.cab.gear=3
	interior.update(.16,camera)
	check(interior.ev_display.page==0,"Return to map after reverse")
	interior.detach()
	check(interior.ev_display.rear_vp.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Camera disabled after exit")
	print("EV/navigation checks failed: ",failures)
	scene.queue_free()
	await process_frame
	quit(1 if failures else 0)

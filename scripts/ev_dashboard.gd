extends Node3D
## The E4's center display. A small offscreen 2D screen and an on-demand rear camera.
const Navigation = preload("res://scripts/navigation_service.gd")
const MapView = preload("res://scripts/navigation_map.gd")
var navigation := Navigation.new()
var panel: Screen
var screen_vp: SubViewport
var rear_vp: SubViewport
var rear_cam: Camera3D
var cluster: Label3D
var page := 0
var selection := ""
var _frame := 0
var _refresh := 0.0
const WIDTH := .50
const HEIGHT := .30
const TABS := ["MAP","CAMERA","VEHICLE","‹ DEST","ROUTE","DEST ›"]

class Screen extends Control:
	var dash
	var map
	var charge := 0.0
	var speed := 0.0
	var drive_gear := "P"
	var trip := 0.0
	var ready_to_drive := false
	var parkbrake := false
	var powered := false
	var temperature := 21.0
	var rear: Texture2D
	const INK := Color("e6edf2")
	const MUTE := Color("a6b9c9")
	func _line(p: Vector2, value: String, size := 22, color := INK) -> void:
		draw_string(ThemeDB.fallback_font,p,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)
	func _draw() -> void:
		draw_rect(Rect2(0,0,800,480),Color("14232e"))
		if not powered:
			_line(Vector2(315,244),"FJELL  E4",34,MUTE)
			return
		var nav = dash.navigation
		_line(Vector2(20,40),["NAVIGATION","REAR CAMERA","VEHICLE"][dash.page],27)
		_line(Vector2(600,39),"%s  •  %d%%" % [drive_gear,roundi(charge*100)],24,MUTE)
		if dash.page == 0:
			_line(Vector2(20,78),nav.instruction.left(68) if not nav.instruction.is_empty() else nav.status,20)
			_line(Vector2(20,408),("Select: "+dash.selection if dash.selection != nav.destination else "To: "+nav.destination) + ("   "+Navigation.format_distance(nav.remaining) if nav.status=="Navigating" else "") if not dash.selection.is_empty() else "Choose a destination",23)
		elif dash.page == 1:
			draw_texture_rect(rear,Rect2(0,60,800,337),false,Color.WHITE,false)
			for i in 3:
				var y := 210.0+i*65
				var w := 90.0+i*67
				draw_line(Vector2(400-w,y),Vector2(400+w,y),Color("e7bc49"),3,true)
			_line(Vector2(20,409),"Check surroundings before reversing",23)
		else:
			_line(Vector2(35,120),"%d%%  BATTERY" % roundi(charge*100),36)
			draw_rect(Rect2(35,150,730,25),Color("344957"))
			draw_rect(Rect2(35,150,730*charge,25),Color("63c7a2"))
			_line(Vector2(35,215),"Estimated range    %d km" % roundi(charge*360),27)
			_line(Vector2(35,265),"Trip    %.1f km" % trip,27)
			_line(Vector2(35,315),"Cabin    %.1f °C" % temperature,27)
			_line(Vector2(35,367),("READY · PARK BRAKE" if parkbrake else "READY") if ready_to_drive else "Accessory mode",24,Color("e7bc49") if parkbrake else Color("63c7a2"))
		for i in 6:
			var r := Rect2(i*800.0/6,430,800.0/6-2,50)
			draw_rect(r,Color("286080") if i==dash.page else Color("273d4c"))
			_line(r.position+Vector2(12,32),dash.TABS[i],20)

func setup(interior: CarInterior) -> void:
	interior.cab.add_child(self)
	position = Vector3(.105,1.02,-.52)
	rotation.y = -.12
	var bezel := interior._box(self,Vector3(WIDTH+.018,HEIGHT+.018,.025),Vector3.ZERO,interior.M.pad)
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen_vp = SubViewport.new()
	screen_vp.size = Vector2i(800,480)
	screen_vp.disable_3d = true
	screen_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(screen_vp)
	panel = Screen.new()
	panel.dash = self
	panel.size = Vector2(800,480)
	screen_vp.add_child(panel)
	panel.map = MapView.new()
	panel.map.navigation = navigation
	panel.map.position = Vector2(0,86)
	panel.map.map_size = Vector2(800,294)
	panel.map.size = panel.map.map_size
	panel.add_child(panel.map)
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(WIDTH,HEIGHT)
	face.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = screen_vp.get_texture()
	face.material_override = material
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.position.z = .014
	add_child(face)
	for i in 6:
		interior._ctl(self,Vector3(WIDTH/12-.001,HEIGHT*25/480,.008),("Map · right-click to zoom" if i==0 else ("Route · right-click to cancel" if i==4 else TABS[i])),"EV_%d" % i,null,Vector3(-WIDTH*.5+WIDTH*(i+.5)/6,-HEIGHT*.5+HEIGHT*25/480,.018))
	rear_vp = SubViewport.new()
	rear_vp.size = Vector2i(480,240)
	rear_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(rear_vp)
	rear_cam = Camera3D.new()
	rear_cam.fov = 85
	rear_cam.near = .08
	rear_cam.far = 140
	rear_vp.add_child(rear_cam)
	panel.rear = rear_vp.get_texture()
	# A separate minimal driver instrument, not hidden behind the center screen.
	var instrument := interior._box(interior.cab,Vector3(.34,.115,.028),Vector3(-.38,1.015,-.57),interior.M.pad)
	instrument.set_meta("ev_cluster",true)
	cluster = interior._label(instrument,"",Vector3(0,0,.017),.029,Color("d9edf6"),64)
	visible = false
	instrument.visible = false

func show_for(car: Vehicle) -> void:
	visible = car.electric
	cluster.get_parent().visible = visible
	if visible:
		page = int(car.cab.get("ev_page",0))
		selection = str(car.cab.get("ev_destination",""))
		navigation.update(Vector3(car.x,car.y,car.z),car.yaw,0,true)
		navigation.set_destination(selection)
		_refresh = 0

func stop() -> void:
	visible = false
	cluster.get_parent().visible = false
	screen_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	rear_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func activate(index: int, dir: int, car: Vehicle) -> void:
	if car.cab.ign == 0: return
	if index <= 2:
		page = index
		if index == 0 and dir < 0:
			panel.map.metres_per_pixel *= 2
			if panel.map.metres_per_pixel > 32: panel.map.metres_per_pixel = .5
	elif index == 4:
		if dir < 0: navigation.clear_route()
		else: navigation.set_destination(selection)
	else:
		var names := navigation.destinations()
		if not names.is_empty():
			var i := names.find(selection)
			selection = names[posmod(i+(1 if index==5 else -1),names.size())]
	car.cab.ev_page = page
	car.cab.ev_destination = navigation.destination
	_refresh = 0

func update_dash(car: Vehicle, dt: float, active: bool) -> void:
	var s := car.cab
	cluster.text = "%3d  km/h    %s\n%d%%  %s" % [roundi(absf(car.v)*3.6),CarInterior.GEARS[s.gear],roundi(s.fuel*100),("READY / PB" if s.parkbrake else "READY") if s.ign==2 else "ACC"] if s.ign>0 else ""
	if not active:
		rear_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if s.gear == 1 and s.get("ev_last_gear",0) != 1: page = 1
	elif s.gear != 1 and s.get("ev_last_gear",0) == 1 and page == 1: page = 0
	s.ev_last_gear = s.gear
	s.ev_page = page
	if page==1 and s.ign>0:
		# Car forward is +Z, while a Godot camera looks down -Z.
		var xf := car.xform()
		rear_cam.global_transform = Transform3D(xf.basis*Basis(Vector3.RIGHT,-.16),xf*Vector3(0,.84,-2.36))
		_frame += 1
		if _frame%4 == 0: rear_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_refresh -= dt
	if _refresh > 0: return
	_refresh = .15
	navigation.update(Vector3(car.x,car.y,car.z),car.yaw,.15)
	if selection.is_empty() and not navigation.destinations().is_empty(): selection = "Skagen" if navigation.destinations().has("Skagen") else navigation.destinations()[0]
	panel.map.visible = page==0 and s.ign>0
	panel.charge = s.fuel
	panel.speed = absf(car.v)
	panel.drive_gear = CarInterior.GEARS[s.gear]
	panel.trip = s.trip
	panel.powered = s.ign>0
	panel.temperature = s.temp
	panel.ready_to_drive = s.ign==2
	panel.parkbrake = s.parkbrake
	panel.queue_redraw()
	panel.map.queue_redraw()
	screen_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

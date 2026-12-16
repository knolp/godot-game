extends Node3D
## A single axle follows a fixed-length A-frame. Local +Z points at the tow car.
const DRAW := 3.72
const DOOR := 0.64
var tow: Vehicle
var angle := 0.0
var hinge := Node3D.new()
var step: MeshInstance3D
var jack: MeshInstance3D
var lamp := OmniLight3D.new()
var opened := false
var lit := false
var game: Node
var testing := false

func setup(world: Node, car: Vehicle, stripe: Color) -> void:
	game = world
	world.add_child(self)
	_build(stripe)
	angle = car.yaw
	var p := _ball(car) - car.forward()*DRAW
	global_transform = _pose(p,angle)
	game.col.vans.append(self)
	_link(car)

func _ball(car: Vehicle) -> Vector3:
	return Vector3(car.x,car.y,car.z)-car.forward()*(car.half_len+0.23)

func _pose(p: Vector3, yaw: float) -> Transform3D:
	var f := Vector3(sin(yaw),0,cos(yaw))
	var a := p+f*2
	var b := p-f*2
	var ha := City.ground_y(a.x,a.z)
	var hb := City.ground_y(b.x,b.z)
	p.y = maxf(City.ground_y(p.x,p.z),(ha+hb)*0.5)
	return Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-atan2(ha-hb,4)),p)

func blocks(x: float,z: float,y: float,r: float,skip) -> bool:
	if testing or (tow and skip==tow) or absf(x-position.x)>5+r or absf(z-position.z)>5+r: return false
	var q := to_local(Vector3(x,y,z))
	return q.y<2.7 and q.y> -1.6 and absf(q.x)<1.17+r and absf(q.z)<2.44+r

func _clear(xf: Transform3D,car: Vehicle) -> bool:
	for z: float in [-2.4,-1.2,0,1.2,2.4]:
		for x: float in [-1.09,0,1.09]:
			var q := xf*Vector3(x,0,z)
			if not City.in_world(q.x,q.z,0.2) or absf(q.y-City.ground_y(q.x,q.z))>0.85: return false
			if game.col.hits(q.x,q.z,q.y+0.22,0.14,car): return false
	return true

func follow(car: Vehicle,x: float,z: float,yaw: float) -> bool:
	var ball := Vector3(x,car.y,z)-Vector3(sin(yaw),0,cos(yaw))*(car.half_len+0.23)
	var d := ball-position
	var next := atan2(d.x,d.z)
	if absf(angle_difference(yaw,next))>1.14: return false
	var xf := _pose(ball-Vector3(sin(next),0,cos(next))*DRAW,next)
	testing = true
	var ok := _clear(xf,car)
	testing = false
	if not ok: return false
	global_transform = xf
	angle = next
	return true

func _link(car: Vehicle) -> void:
	if tow: tow.caravan = null
	tow = car
	if tow: tow.caravan = self
	jack.visible = not tow

func _candidate() -> Vehicle:
	var tip := position+Vector3(sin(angle),0,cos(angle))*DRAW
	for car in game.col.cars_near(tip.x,tip.z):
		if car.bus or car.truck or car.caravan or absf(car.v)>0.2: continue
		if _ball(car).distance_to(tip)<1.05 and absf(angle_difference(car.yaw,angle))<0.7: return car
	return null

func outside(p: Vector3) -> String:
	if p.distance_squared_to(position)>28 or (tow and absf(tow.v)>0.2): return ""
	var q := to_local(p)
	if absf(q.y)>1.65: return ""
	if q.z>2.42 and q.z<4.2 and absf(q.x)<1.95:
		if tow: return "F: unhitch caravan"
		return "F: hitch caravan" if _candidate() else "Reverse a car close to the coupling"
	if q.x< -1.08 and q.x> -3 and absf(q.z-DOOR)<1.15:
		return "F: step inside" if opened else "F: open caravan door"
	return ""

func use_outside(p: Vector3,walk) -> bool:
	if outside(p)=="": return false
	if to_local(p).z>2.42:
		if tow:
			_link(null)
			game.hud.show_toast("Caravan parked on its support leg")
		else:
			var car := _candidate()
			if car and follow(car,car.x,car.z,car.yaw):
				_link(car)
				set_open(false)
				game.hud.show_toast("Coupling locked")
			else: game.hud.show_toast("Line up the rear bumper with the coupling")
	elif opened:
		walk.vehicle = self
		walk.aboard = true
		walk.feet = Vector2(-0.74,DOOR)
		walk.yaw = -PI/2
		set_open(false)
		walk._start_walk()
	else: set_open(true)
	return true

func set_open(on: bool) -> void:
	opened = on
	create_tween().tween_property(hinge,"rotation:y",-1.92 if on else 0.0,0.32)
	step.visible = on

func valid(p: Vector2) -> bool:
	if absf(p.x)>0.86 or p.y< -0.83 or p.y>1.35: return false
	if p.x>0.38 and p.y<1.18: return false
	return p.x> -0.33 or (p.y>0.08 and p.y<1.22)

func action(p: Vector2,yaw: float) -> String:
	var f := Vector2(-sin(yaw),-cos(yaw))
	if f.x< -0.45 and p.y>0.04 and p.y<1.24: return "exit van"
	if f.y< -0.48 and p.y<0.05: return "sleep"
	if f.y>0.55 and p.y>0.45: return "sit at table"
	if f.x>0.35: return "lamp"
	return ""

func use_inside(act: String,w) -> void:
	match act:
		"exit van":
			for d: float in [1.94,2.35]:
				var q := to_global(Vector3(-d,0,DOOR))
				q.y = City.ground_y(q.x,q.z)
				if absf(q.y-position.y)>1.1 or not City.in_world(q.x,q.z,0.35) or game.col.hits(q.x,q.z,q.y+0.3,0.36): continue
				set_open(true)
				w._land(q)
				return
			game.hud.show_toast("Door blocked. Move the caravan to clear ground.")
		"sleep":
			while game.tod.current_name()!="Day": game.tod.next()
			game.tod.step(0.0,true)
			game.hud.time_btn.text = "Day"
			game.inv.save()
			game.hud.show_toast("Morning light slips through the curtains.")
		"sit at table":
			w.seat = Vector2(-0.48,1.94)
			w.seated = true
			w.yaw = 0.0
			game.player.pitch = -0.16
		"lamp":
			lit = not lit
			lamp.visible = lit
			game.hud.show_toast("Reading light on" if lit else "Reading light off")

func _build(stripe: Color) -> void:
	var shell := MeshBatch.new()
	var glass := MeshBatch.new()
	var ivory := Color("f5e6ca")
	var ink := Color("243039")
	var oak := Color("ba7849")
	var brass := Color("ffb448")
	var linen := Color("ffeccc")
	var sea := Color("226265")
	var wheel := Vector3(0,0,PI/2)
	shell.box(Vector3(2.3,0.19,4.84),Vector3(0,0.47,0),ink)
	shell.box(Vector3(2.31,0.05,4.83),Vector3(0,0.59,0),oak)
	shell.box(Vector3(2.38,0.13,4.93),Vector3(0,2.7,0),ivory)
	shell.box(Vector3(0.94,0.13,0.85),Vector3(0,2.81,0),ink)
	shell.box(Vector3(0.88,0.08,0.79),Vector3(0,2.89,0),ivory)
	for s: float in [-1,1]:
		var x := 1.12*s
		shell.cyl(0.365,0.23,Vector3(x,0.365,-0.23),ink,wheel,16)
		shell.cyl(0.21,0.25,Vector3(x,0.365,-0.23),ivory,wheel)
		shell.cyl(0.115,0.27,Vector3(x,0.365,-0.23),stripe,wheel)
		shell.box(Vector3(0.22,0.075,0.94),Vector3(x,0.77,-0.23),ink)
		shell.bar(Vector3(s*0.91,0.41,2.31),Vector3(0,0.41,DRAW),0.105,ink)
		for span in ([[-2.4,0.17],[1.11,2.4]] if s<0 else [[-2.4,0.17],[0.17,2.4]]):
			var z: float = (span[0]+span[1])/2
			var l: float = span[1]-span[0]
			shell.box(Vector3(0.09,1.05,l),Vector3(x,0.99,z),ivory)
			shell.box(Vector3(0.09,0.39,l),Vector3(x,2.46,z),ivory)
			shell.box(Vector3(0.025,0.31,l),Vector3(s*1.17,1.12,z),stripe)
			shell.box(Vector3(0.025,0.044,l),Vector3(s*1.17,1.35,z),brass)
			glass.box(Vector3(0.018,0.76,l-0.31),Vector3(x,1.89,z),Color("67a3bc"))
			for end: float in [-1,1]:
				var edge := z+end*(l-0.18)/2
				shell.box(Vector3(0.1,0.77,0.18),Vector3(x,1.89,edge),ivory)
				shell.box(Vector3(0.105,0.77,0.045),Vector3(x,1.89,edge-end*0.092),ink)
				for k in 3:
					shell.box(Vector3(0.06,0.85,0.07),Vector3(s*(1.027+0.022*(k%2)),1.9,edge-end*k*0.063),stripe.lightened(k*0.08))
		# Picture windows above the bed and dinette.
		var end_z := s*2.39
		shell.box(Vector3(2.33,1.045,0.09),Vector3(0,0.99,end_z),ivory)
		shell.box(Vector3(2.34,0.4,0.09),Vector3(0,2.46,end_z),ivory)
		shell.box(Vector3(2.33,0.31,0.026),Vector3(0,1.12,s*2.44),stripe)
		shell.box(Vector3(2.37,0.13,0.12),Vector3(0,0.5,s*2.45),ink)
		glass.box(Vector3(1.82,0.76,0.02),Vector3(0,1.89,end_z),Color("6fa6b6"))
		for j: float in [-1,1]:
			shell.box(Vector3(0.27,0.77,0.095),Vector3(j*1.03,1.89,end_z),ivory)
			shell.box(Vector3(0.052,0.77,0.105),Vector3(j*0.89,1.89,end_z),ink)
			shell.box(Vector3(0.27,0.12,0.08),Vector3(j*0.89,0.76,s*2.46),Color("bc3528") if s<0 else brass)
		# Roof lockers and brass pulls.
		for k in 3:
			var z := -1.51+1.52*k
			shell.box(Vector3(0.35,0.31,1.5),Vector3(0.91*s,2.47,z),oak)
			shell.box(Vector3(0.03,0.24,1.42),Vector3(0.73*s,2.47,z),ivory)
			shell.box(Vector3(0.04,0.035,0.23),Vector3(0.7*s,2.41,z),ink)
	shell.box(Vector3(0.62,0.15,0.04),Vector3(0,0.78,-2.46),brass)
	shell.cyl(0.09,0.18,Vector3(0,0.42,DRAW),ink)
	var leg := MeshBatch.new()
	leg.cyl(0.043,0.45,Vector3(0,0.24,3.32),ink)
	leg.box(Vector3(0.28,0.04,0.25),Vector3(0,0.025,3.32),ink)
	jack = leg.commit(self)
	add_child(hinge)
	hinge.position = Vector3(-1.12,0,0.17)
	var door := MeshBatch.new()
	door.box(Vector3(0.1,2.21,0.938),Vector3(0,1.57,0.47),ivory)
	door.box(Vector3(0.13,0.31,0.938),Vector3(0,1.12,0.47),stripe)
	door.box(Vector3(0.12,0.59,0.61),Vector3(0,1.98,0.47),ink)
	door.box(Vector3(0.125,0.49,0.51),Vector3(0,1.98,0.47),Color("587985"))
	door.box(Vector3(0.21,0.065,0.19),Vector3(0,1.48,0.76),ink)
	door.commit(hinge)
	var stair := MeshBatch.new()
	stair.box(Vector3(0.42,0.08,0.84),Vector3(-1.36,0.29,DOOR),ink)
	step = stair.commit(self)
	step.visible = false
	# Mattress, folded quilt, pillows and a woven runner.
	shell.box(Vector3(2.13,0.42,1.34),Vector3(0,0.82,-1.67),oak)
	shell.box(Vector3(2.13,0.16,1.33),Vector3(0,1.1,-1.67),linen)
	shell.box(Vector3(1.52,0.09,1.34),Vector3(0.29,1.2,-1.67),sea)
	for i in 6:
		shell.box(Vector3(0.065,0.01,1.34),Vector3(-0.33+0.22*i,1.25,-1.67),Color("529494"))
	for z: float in [-2,-1.34]:
		shell.box(Vector3(0.43,0.16,0.54),Vector3(-0.8,1.24,z),linen)
	shell.box(Vector3(0.81,0.018,2.15),Vector3(0,0.625,0.18),sea)
	for i in 12:
		shell.box(Vector3(0.81,0.01,0.035),Vector3(0,0.637,-0.8+i*0.18),ivory)
	# Galley, inset sink, swan-neck tap and switch.
	shell.box(Vector3(0.57,0.78,1.91),Vector3(0.79,1,0.14),sea)
	shell.box(Vector3(0.66,0.074,1.95),Vector3(0.75,1.41,0.14),oak)
	shell.box(Vector3(0.36,0.015,0.54),Vector3(0.74,1.45,0.39),ink)
	shell.box(Vector3(0.31,0.017,0.48),Vector3(0.74,1.451,0.39),Color("84969e"))
	shell.cyl(0.023,0.29,Vector3(0.97,1.58,0.39),brass)
	shell.bar(Vector3(0.97,1.72,0.39),Vector3(0.79,1.72,0.39),0.046,brass)
	shell.box(Vector3(0.06,0.12,0.11),Vector3(0.48,1.29,0.55),brass)
	shell.box(Vector3(2.1,0.43,0.54),Vector3(0,0.83,2.04),sea)
	shell.box(Vector3(2.1,0.47,0.14),Vector3(0,1.25,2.25),sea)
	shell.box(Vector3(1.24,0.066,0.49),Vector3(0,1.32,1.48),oak)
	shell.cyl(0.045,0.69,Vector3(0,0.97,1.48),ink)
	shell.box(Vector3(0.32,0.07,0.59),Vector3(0,2.595,0),linen)
	shell.commit(self)
	glass.commit(self,MeshBatch.glass_mat())
	add_child(lamp)
	lamp.position = Vector3(0,2.4,0)
	lamp.light_color = Color("ffcf91")
	lamp.omni_range = 2.85
	lamp.light_energy = 1.8
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 20.0
	lamp.distance_fade_length = 10.0
	lamp.visible = false

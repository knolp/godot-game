extends RefCounted
## Foot position and view yaw live in the current vehicle's frame. Driving
## borrows the existing cockpit, leaving the passenger state intact.
const Caravan := preload("res://scripts/caravan.gd")
const Coach := preload("res://scripts/rail_saloon.gd")
const BUS_DOORS := [5.0,0.3]
var game: Node
var vehicle
var coach: Coach
var aboard := false
var driving := false
var seated := false
var feet := Vector2.ZERO
var seat := Vector2.ZERO
var yaw := PI
var door := Vector2.ZERO # side (+/-1), local z
var open := 0.0
var eye_height := 1.6
var entry := Vector3.ZERO
var dry_entry := false
var entry_local := Vector3.ZERO


func _init(main: Node) -> void:
	game = main

func frame() -> Transform3D:
	if vehicle is Vehicle: return vehicle.xform()
	if vehicle is Train: return vehicle.bodies[coach.index].global_transform
	return vehicle.global_transform

func _me() -> Vector3:
	return Vector3(game.player.x,game.player.y,game.player.z)

func _bus_door(z: float) -> String:
	return "d1" if z==BUS_DOORS[0] else "d2"

func _show_bus() -> void:
	var ci: CarInterior = game.interior
	if ci.car != vehicle: ci.attach(vehicle)
	ci.set_cockpit(false,game.cam)
	ci.cab.visible = true
	vehicle.hidden = aboard
	game.fleet.place(vehicle)
	vehicle.model.get_meta("shell").visible = false
	ci.set_pedals(0,0)

func abandon() -> void:
	if vehicle is Vehicle:
		var ci: CarInterior = game.interior
		ci.st.d1_t = false
		ci.st.d2_t = false
		ci.st.d1 = 0.0
		ci.st.d2 = 0.0
		ci.kits.update(0,false)
		ci.detach()
		vehicle.model.get_meta("shell").visible = true
		game.fleet.place(vehicle)
	if coach:
		coach.close()
		coach = null
	if vehicle is Train:
		vehicle.boarding_brake = false
		vehicle.lever = minf(vehicle.lever,-0.3)
	if vehicle is Train or vehicle is Boat:
		vehicle.synth.active = false
	vehicle = null
	aboard = false
	driving = false
	seated = false
	open = 0.0
	game.cam.near = 0.15

func _outside() -> Array:
	var me := _me()
	for bus in game.fleet.own_models:
		if not bus.bus or not bus.contains(me.x,me.z,2.4): continue
		var p: Vector3 = bus.xform().affine_inverse()*me
		if absf(p.y)>2.0: continue
		for z: float in BUS_DOORS:
			if p.x< -0.85 and absf(p.z-z)<1.9: return [bus,0,Vector2(-1,z)]
		return [bus]
	for t in [game.train,game.dk_train]:
		if not t or me.distance_squared_to(t.global_position)>115*115: continue
		for i in t.bodies.size():
			var p: Vector3 = t.bodies[i].to_local(me)
			if absf(p.x)>4.4 or absf(p.y)>3.5: continue
			for z: float in Coach.doors(t,i):
				if absf(p.z-z)<2.3: return [t,i,Vector2(-1 if p.x<0 else 1,z)]
			if (i==0 and p.z>0 or i==t.bodies.size()-1 and p.z<0) and absf(absf(p.z)-t.cars[i][1]*0.5)<3.0:
				return [t,i,Vector2(-1 if p.x<0 else 1,Coach.doors(t,i)[1 if i==0 else 0])]
	return []

func exterior_hint() -> String:
	if vehicle: return "Doors opening…" if open<0.92 else "Walk in through the open door  ·  F to step aboard"
	var camp_prompt: String = game.camp.hint(_me())
	if camp_prompt!="": return camp_prompt
	for van in game.col.vans:
		var prompt: String = van.outside(_me())
		if prompt!="": return prompt
	var hit := _outside()
	if hit.size()==1: return "Board at the front or middle doors on the kerb side"
	if not hit.is_empty():
		return "F: open bus doors" if hit[0] is Vehicle else "F: open train door"
	return ""

func outside_use() -> bool:
	if vehicle:
		if open>=0.92: _board()
		return true
	if game.camp.interact(_me(),self): return true
	for van in game.col.vans:
		if van.use_outside(_me(),self): return true
	var hit := _outside()
	if hit.is_empty(): return false
	if hit.size()==1 or absf(hit[0].v)>0.1: return true
	vehicle = hit[0]
	door = hit[2]
	if vehicle is Vehicle:
		_show_bus()
		vehicle.cab[_bus_door(door.y)+"_t"] = true
	else:
		vehicle.boarding_brake = true
		_select_coach(hit[1])
		vehicle.synth.play("thunk")
	return true

func _select_coach(index: int) -> void:
	if vehicle.v<0.1 and (index==0 or index==vehicle.cars.size()-1):
		vehicle.cab_end = 0 if index==0 else 1
		vehicle._seat_cab()
	coach = Coach.new(vehicle,index)

func _board() -> void:
	aboard = true
	feet = Vector2(door.x*0.94,door.y)
	yaw = door.x*PI/2
	if vehicle is Vehicle:
		_show_bus()
	else:
		vehicle.synth.active = true
	_start_walk()

func _start_walk() -> void:
	game.third = false
	game.player.pitch = -0.1
	game.player.ground = true
	game.player.swimming = false
	game.player.crouch = false
	game.player.vx = 0
	game.player.vy = 0
	game.player.vz = 0
	game.cam.near = 0.035
	eye_height = _height()
	_camera(0)

func board_boat(boat: Boat) -> void:
	if absf(boat.v)>1.0:
		game.hud.show_toast("Wait for the boat to slow down")
		return
	vehicle = boat
	aboard = true
	dry_entry = game.player.ground and not game.player.swimming
	entry = _me()
	entry_local = boat.to_local(entry)
	boat.synth.active = true
	feet = Vector2(0,-1.15)
	if boat.kind=="whaleboat": feet = Vector2(signf(entry_local.x)*1.3,-1.35)
	yaw = PI
	_start_walk()

# Door approach uses the same threshold for the key and for walking in.
func tick(dt: float) -> void:
	if not vehicle or driving: return
	if vehicle is Vehicle:
		game.interior.update(dt,game.cam)
		open = vehicle.cab[_bus_door(door.y)]
	elif coach:
		open = move_toward(open,1.0 if door.x!=0 else 0.0,dt*1.65)
		coach.slide(door.y,door.x,open)
	if not aboard:
		var p := frame().affine_inverse()*_me()
		var dist := p.x*door.x
		if dist<0 or dist>5 or absf(p.z-door.y)>4.8 or absf(vehicle.v)>0.1:
			abandon()
			return
		var towards := -sin(game.player.yaw-frame().basis.get_euler().y)*door.x
		if open>=0.92 and absf(p.z-door.y)<0.74 and dist<2.35 and towards< -0.25 and Input.get_axis("back","forward")>0:
			_board()
		return
	if not seated:
		var stick := Input.get_vector("left","right","forward","back")
		var delta := stick.rotated(-yaw)*dt*(3.25 if Input.is_action_pressed("run") else 1.85)
		move(delta)
	if aboard: _camera(dt)

func move(delta: Vector2) -> void:
	var count := maxi(1,ceili(delta.length()/0.08))
	for i in count:
		var p := feet+delta/count
		if _valid(Vector2(p.x,feet.y)): feet.x=p.x
		if _valid(Vector2(feet.x,p.y)):
			feet.y=p.y
		elif absf(delta.y)>absf(delta.x):
			# Guide a slightly off-centre approach into narrow aisles and doors.
			var guide := 0.0
			if vehicle is Boat:
				if vehicle.kind=="speedboat" or absf(p.y-Boat.WH[vehicle.kind].z)>0.42: continue
				guide = 0.42
			if absf(feet.x-guide)<0.98 and _valid(Vector2(guide,p.y)):
				var x := move_toward(feet.x,guide,absf(delta.y)/count)
				if _valid(Vector2(x,feet.y)): feet.x=x
		if open>=0.92 and door.x!=0 and absf(feet.y-door.y)<0.43 and feet.x*door.x>1.46:
			_exit_door()
			return

func _valid(p: Vector2) -> bool:
	var x := p.x
	var z := p.y
	if vehicle is Caravan: return vehicle.valid(p)
	if vehicle is Boat:
		match vehicle.kind:
			"speedboat": return absf(x)<0.83 and z> -1.84 and z< -0.61
			"trilla","whaleboat":
				var za: float = Boat.WH[vehicle.kind].z
				if z>za-0.18:
					# The wheelhouse has a narrow port-side opening and a bench inside.
					if z<za+0.29: return x>0.24 and x<0.65
					return z<za+1.26 and x> -0.12 and x<0.55
				if vehicle.kind=="trilla":
					if x>0.39 and z< -0.36 and z> -2.02: return false
					if x>0.63 and z> -0.79: return false
					return z> -2.41 and absf(x)<1.05
				if z< -1.72 and z> -6.3 and absf(x)<0.76: return false
				if z>za-0.91 and x>0.63 and x<1.04: return false
				return z> -6.64 and absf(x)<1.77
		return false
	if door.x!=0 and open>0.92 and absf(z-door.y)<0.43 and x*door.x>=0 and absf(x)<1.61: return true
	if coach:
		if z<coach.lo+0.28 or z>coach.hi-0.28:
			return coach.cab_side!=0 and vehicle.cockpit.get_parent()==coach.root.get_parent() and z*coach.cab_side>0 and absf(x)<0.25 and absf(z)<coach.half-1.08
		for dz: float in coach.door_z:
			if absf(z-dz)<0.98: return absf(x)<1.15
		return absf(x)<0.28
	if z>5.28 or z< -5.15: return false
	if absf(z-5.0)<0.44: return x> -1.03 and x<0.23
	if absf(z-0.3)<0.55: return absf(x)<1.02
	return absf(x)<0.14

func _height() -> float:
	if vehicle==game.camp: return game.camp.seats[0 if seat.y<0 else 1].y
	if vehicle is Caravan: return 0.62
	if coach:
		return Coach.FLOOR+0.26*smoothstep(coach.half-3.48,coach.half-2.7,feet.y*coach.cab_side)
	if vehicle is Vehicle: return 0.45+0.22*smoothstep(2.42,2.86,-feet.y)
	if vehicle.kind=="speedboat": return 0.114
	return Boat.WH[vehicle.kind].y

func _camera(dt: float) -> void:
	var p: Player = game.player
	var xy := seat if seated else feet
	var xf := frame()
	var h := _height()
	eye_height = lerpf(eye_height,h,minf(1,dt*12))
	var pos := xf*Vector3(xy.x,h,xy.y)
	p.x=pos.x
	p.y=pos.y
	p.z=pos.z
	p.yaw = xf.basis.get_euler().y+yaw
	p.fov = p.base_fov
	var eye := 1.22 if seated else (1.55 if vehicle is Vehicle else 1.63)
	var view := Basis.from_euler(Vector3(p.pitch,yaw,0),EULER_ORDER_YXZ)
	game.cam.global_transform = xf*Transform3D(view,Vector3(xy.x,eye_height+eye,xy.y))

func _exit_door() -> void:
	if absf(vehicle.v)>0.1: return
	var xf := frame()
	for d: float in [2.05,2.45,2.85]:
		var q := xf*Vector3(door.x*d,0,door.y)
		q.y = City.ground_y(q.x,q.z)
		if not City.in_world(q.x,q.z,0.26) or absf(q.y-xf.origin.y)>2.6: continue
		if game.col.hits(q.x,q.z,q.y+0.55,0.28): continue
		_land(q)
		return
	feet.x = door.x*0.88
	game.hud.show_toast("No clear ground at this door")

func _land(pos: Vector3) -> void:
	abandon()
	game.player.x=pos.x
	game.player.y=pos.y
	game.player.z=pos.z
	game.cam.global_position = pos+Vector3.UP*Player.EYE

func _ashore() -> void:
	if absf(vehicle.v)>1.0:
		game.hud.show_toast("Slow down before stepping ashore")
		return
	# The original boarding point is preferable at a narrow concrete pier.
	if vehicle.to_global(entry_local).distance_to(entry)<0.85 and dry_entry:
		_land(entry)
		return
	# Piers can be collision decks above water. Sample both sides, nearest first.
	var first := -1.0 if feet.x<0 else 1.0
	for d: float in [0.85,1.5,2.4,3.0]:
		for side: float in [first,-first]:
			var q: Vector3 = vehicle.to_global(Vector3(side*(vehicle.beam*0.5+d),0,feet.y))
			var deck: float = City.iceland.deck_y(q.x,q.z) if City.iceland else -100.0
			q.y = game.col.floor_y(q.x,q.z,City.WATER_Y+3.0)
			if q.y<=City.WATER_Y+0.4: continue
			if q.y>City.WATER_Y+3.0 and absf(q.y-deck)>0.1: continue
			if game.col.hits(q.x,q.z,q.y+0.55,0.27): continue
			_land(q)
			return
	game.hud.show_toast("Come alongside a jetty or shore to get off")

func _take_control() -> void:
	driving = true
	seated = false
	if vehicle is Vehicle:
		vehicle.cab.d1_t = false
		vehicle.cab.d2_t = false
		vehicle.model.get_meta("shell").visible = true
		game.chase = false
		game._enter_car(vehicle)
	else:
		if coach:
			vehicle.boarding_brake = false
			coach.close()
			coach = null
		game._enter_air(vehicle)
		game.chase = false
		vehicle.set_cockpit(true,game.cam)
		game.cam.near = 0.03

func stand() -> void:
	if vehicle is Vehicle:
		if absf(vehicle.v)>0.2 or vehicle.air:
			game.hud.show_toast("Stop the bus before standing up")
			return
		vehicle.v = 0
		vehicle.cab.parkbrake = true
		vehicle.cab.belt = false
		game.interior.release()
		game.driving = null
		_show_bus()
		feet = Vector2(0,4.81)
		yaw = 0
	else:
		vehicle.set_cockpit(false,game.cam)
		vehicle.occupied = false
		game.flying = false
		game.aircraft = null
		if vehicle is Train:
			var i: int = 0 if vehicle.cab_end==0 else vehicle.cars.size()-1
			coach = Coach.new(vehicle,i)
			feet = Vector2(0,(coach.half-1.86)*coach.cab_side)
			yaw = 0 if i==0 else PI
		else:
			vehicle.throttle = 0.0
			vehicle.rudder = 0.0
			feet = Vector2(0,-1.17) if vehicle.kind=="speedboat" else Vector2(0.27,Boat.WH[vehicle.kind].z+0.68)
			yaw = 0
	driving = false
	game.chase = false
	game.drive_look = 0
	door = Vector2.ZERO
	open = 0
	_start_walk()

# One choice for both the interaction prompt and F, including at a vestibule
# where a seat, an exterior door and a gangway may all be within reach.
func action() -> String:
	if seated: return "stand"
	if vehicle is Caravan: return vehicle.action(feet,yaw)
	var x := feet.x
	var z := feet.y
	var facing := Vector2(-sin(yaw),-cos(yaw))
	if vehicle is Boat:
		if vehicle.kind=="speedboat":
			if facing.y>0.38: return "pilot" if x+facing.x*0.55<0.24 else "passenger"
			if facing.y< -0.5: return "bench"
			return "ashore"
		if z>Boat.WH[vehicle.kind].z+0.25: return "pilot"
		if vehicle.kind=="whaleboat" and z< -1.05 and z> -6.4 and absf(facing.x)>0.42:
			if facing.x*x<0 and z< -2 and z> -6: return "bench"
			if facing.x*x>0 and game.player.pitch< -0.28: return "passenger"
		if absf(x)>0.5 and facing.x*x>0.15: return "ashore"
		return ""
	if coach:
		var end := signf(z)
		var dist := coach.half-absf(z)
		if end==coach.cab_side and dist<2.8 and vehicle.cockpit.get_parent()==coach.root.get_parent(): return "pilot"
		if dist<1.95 and end!=coach.cab_side and facing.y*end>0.48: return "gangway"
	else:
		if z>4.18 and (x> -0.34 or facing.x>0.4) and facing.x> -0.45: return "pilot"
	for dz: float in (coach.door_z if coach else BUS_DOORS):
		if absf(z-dz)>0.96: continue
		var side := signf(x if absf(x)>0.46 else facing.x)
		if not coach and side>=0: continue
		if side==0: continue
		if coach and (absf(vehicle.v)>0.1 or (absf(x)<0.46 and absf(facing.x)<0.45)): continue
		var opened: bool = door==Vector2(side,dz) and (coach!=null or vehicle.cab[_bus_door(dz)+"_t"])
		return "exit" if opened else "open"
	var best := 1.65
	var target := Vector2.INF
	var seats: Array = coach.seats if coach else game.interior.kits.passenger_seats
	for point: Vector2 in seats:
		var diff := point-feet
		if diff.length_squared()>2.25: continue
		var along := facing.dot(diff)
		if along<0.1: continue
		var score := absf(facing.cross(diff))+absf(along-(1.14 if game.player.pitch> -0.69 else 0.55))*0.45
		if score<best:
			best = score
			target = point
	if target!=Vector2.INF:
		seat = target
		return "sit"
	return ""

func use() -> void:
	if vehicle==game.camp:
		_land(entry)
		return
	if driving:
		stand()
		return
	var act := action()
	if vehicle is Caravan and not seated:
		vehicle.use_inside(act,self)
		return
	match act:
		"stand":
			seated = false
			game.player.pitch = 0
		"pilot": _take_control()
		"open":
			var side := signf(feet.x if absf(feet.x)>0.46 else -sin(yaw))
			for z: float in (coach.door_z if coach else BUS_DOORS):
				if absf(feet.y-z)>0.96: continue
				door = Vector2(side,z)
				if coach:
					vehicle.boarding_brake = true
					open = 0
					vehicle.synth.play("thunk")
				else: vehicle.cab[_bus_door(z)+"_t"] = true
				break
		"exit":
			if open>=0.92: _exit_door()
		"ashore": _ashore()
		"gangway":
			var end := signf(feet.y)
			var next := coach.index-int(end)
			coach.close()
			_select_coach(next)
			feet = Vector2(0,-end*(coach.half-1.08))
			door = Vector2.ZERO
			open = 0
			vehicle.synth.play("thunk")
		"sit","bench","passenger":
			seated = true
			yaw = PI
			game.player.pitch = -0.05
			if vehicle is Boat:
				if vehicle.kind=="speedboat":
					seat = Vector2(clampf(feet.x,-0.72,0.72),-2.27) if act=="bench" else Vector2(0.55,-0.2)
				else:
					var side := signf(feet.x)
					seat = Vector2(side*(0.3 if act=="bench" else 2.2),feet.y)
					yaw = side*PI/2*(1 if act=="passenger" else -1)

func hint() -> String:
	if vehicle==game.camp: return "F: stand up  ·  Strandcamp"
	var act := action()
	if vehicle is Caravan:
		return {"stand":"F: stand up","lamp":"F: switch reading light","sleep":"F: sleep until morning",
			"exit van":"F: step outside","sit at table":"F: sit at table"}.get(act,"Look towards the bed, galley, table or door")
	var msg: String = {"stand":"F: stand up","pilot":"F: take the helm" if vehicle is Boat else "F: take the driver's seat",
		"open":"F: open door","exit":"Walk out or press F" if open>=0.92 else "Opening…",
		"sit":"F: sit down","passenger":"F: sit down","bench":"F: sit down","gangway":"F: through to the next carriage",
		"ashore":"F: step ashore beside a jetty"}.get(act,"")
	if vehicle is Train:
		var station: Dictionary = vehicle._next_station()
		var next := "" if station.is_empty() else "  ·  %s %.1f km" % [station.name,station.dist/1000.0]
		return "%s   %d km/h%s  ·  Space: emergency brake" % [msg if msg else "Walk the aisle",roundi(vehicle.speed_kmh()),next]
	if vehicle is Boat:
		if game.fishing.holding and game.fishing.busy(): return game.fishing.hint()
		if msg=="": return "Walk through the open wheelhouse door to steer  ·  I: backpack"
		if game.fishing.holding: msg += "  ·  Click: cast"
	return msg if msg else "Walk the aisle  ·  Look towards a seat or a door"

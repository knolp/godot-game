extends Node3D
## Local X runs from the road towards the water. Keep the two lines at Z +/-5 clear.
const ROAD := Vector2(-6771.6,1158.3)
const YAW := -1.84880838
const WOOD := Color("ae7042")
const GREEN := Color("154a42")
const CREAM := Color("ffedbc")
var seats: Array[Vector3] = []
var pit: Vector3
var flames := Node3D.new()
var glow := OmniLight3D.new()
var time := 0.0
var col: CityCollision

func _at(x: float,z: float) -> Vector3:
	var p := to_global(Vector3(x,0,z))
	return Vector3(x,City.ground_y(p.x,p.z),z)

func _solid(p: Vector3,r: float,h: float) -> void:
	var q := to_global(p)
	col.add_circle(q.x,q.z,r,q.y-0.25,q.y+h)

func _sign(b: MeshBatch,p: Vector3,title: String,width: float) -> void:
	for s: float in [-1,1]:
		b.box(Vector3(0.1,1.8,0.1),p+Vector3(0,0.75,s*width*0.36),WOOD)
	b.box(Vector3(0.12,0.68,width),p+Vector3.UP*1.41,CREAM)
	b.box(Vector3(0.14,0.61,width-0.07),p+Vector3.UP*1.41,GREEN)
	var label := Label3D.new()
	label.position = p+Vector3(-0.08,1.41,0)
	label.rotation.y = -PI/2
	label.text = title
	label.font_size = 48
	label.pixel_size = 0.005
	label.modulate = CREAM
	label.outline_size = 0
	label.visibility_range_end = 70
	add_child(label)
	_solid(p,0.46,1.75)

func _tent(b: MeshBatch,p: Vector3,c: Color) -> void:
	b.box(Vector3(2.6,0.22,2.4),p,GREEN)
	for s: float in [-1,1]:
		b.box(Vector3(2.85,0.09,2.03),p+Vector3(0,0.8,s*0.63),c,Vector3(s*0.86,0,0))
		for end: float in [-1,1]:
			b.rod(p+Vector3(end*1.33,1.54,0),p+Vector3(end*1.9,0,s*1.56),0.015,CREAM)
	for i in 10:
		b.box(Vector3(2.58,0.15,2.29-i*0.226),p+Vector3(0,0.17+0.14*i,0),c.darkened(0.22))
	b.box(Vector3(0.05,0.75,0.66),p+Vector3(-1.3,0.49,0),Color("30283a"))
	_solid(p,1.46,1.55)

func setup(collision: CityCollision) -> void:
	col = collision
	position = Vector3(ROAD.x,0,ROAD.y)
	rotation.y = YAW
	var b := MeshBatch.new()
	_sign(b,_at(7,0),"STRANDCAMP\nPLADS  01  +  02",3.1)
	for side: float in [-1,1]:
		# Low marker posts down the sides of each pitch.
		for x: float in [10,18,26]:
			for edge: float in [1.65,8.35]:
				var foot := _at(x,edge*side)
				b.cyl(0.083,0.7,foot+Vector3.UP*0.28,WOOD)
				b.cyl(0.087,0.12,foot+Vector3.UP*0.55,CREAM)
				_solid(foot,0.08,0.64)
		_tent(b,_at(22,side*12),Color("d48836") if side>0 else Color("367672"))
		var p := _at(15,side*12)
		for s: float in [-1,1]:
			b.box(Vector3(2.3,0.09,0.32),p+Vector3(0,0.48,s*0.78),WOOD)
			b.box(Vector3(0.14,0.13,1.95),p+Vector3(s*0.82,0.36,0),GREEN)
			for leg: float in [-1,1]:
				b.bar(p+Vector3(s*0.82,-0.09,leg*0.66),p+Vector3(s*0.82,0.79,leg*0.24),0.12,GREEN)
		b.box(Vector3(2.3,0.09,0.91),p+Vector3.UP*0.8,WOOD)
		_solid(p,1.02,0.87)
	pit = _at(31,0)
	_solid(pit,0.72,0.4)
	b.cyl(0.76,0.13,pit+Vector3.UP*0.04,Color("383431"))
	for i in 12:
		var a := i*TAU/12
		b.cyl(0.2,0.29,pit+Vector3(cos(a)*0.78,0.11,sin(a)*0.78),Color("807868").lightened(0.07*(i%3)),Vector3.ZERO,6)
	for i in 3:
		var a := i*PI/3
		var d := Vector3(cos(a),0,sin(a))*0.56
		b.rod(pit-d+Vector3.UP*0.18,pit+d+Vector3.UP*0.32,0.12,Color("633b23"))
	for side: float in [-1,1]:
		var p := _at(29.35,1.68*side)
		seats.append(p)
		_solid(p,0.41,0.9)
		b.xf = Transform3D(Basis(Vector3.UP,side*PI/4),p)
		b.box(Vector3(0.54,0.08,0.68),Vector3(0,0.46,0),GREEN)
		b.box(Vector3(0.08,0.55,0.68),Vector3(-0.29,0.74,0),GREEN,Vector3(0,0,0.17))
		for s: float in [-1,1]:
			for j: float in [-1,1]:
				b.bar(Vector3(j*0.27,-0.04,s*0.31),Vector3(-j*0.27,0.47,s*0.31),0.052,WOOD)
	b.xf = Transform3D.IDENTITY
	b.commit(self).visibility_range_end = 260
	add_child(flames)
	flames.position = pit+Vector3.UP*0.21
	var f := MeshBatch.new()
	for i in 7:
		var a := i*TAU/7
		var h := 0.38+0.13*(i%4)
		f.cyl(0.18,h,Vector3(cos(a)*0.24,h/2,sin(a)*0.24),Color("ff7425") if i%2 else Color("ffcf55"),Vector3(0.18,a,0.17),6,0.01)
	var mat := MeshBatch.vc_mat().duplicate() as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f.commit(flames,mat).visibility_range_end = 100
	flames.add_child(glow)
	glow.position.y = 0.65
	glow.light_color = Color("ff943f")
	glow.omni_range = 5
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 32
	glow.distance_fade_length = 15

func tick(dt: float,cam: Vector3) -> void:
	if not flames.visible or cam.distance_squared_to(flames.global_position)>3600: return
	time += dt
	var pulse := 0.14*sin(time*13)+0.09*sin(time*23)
	flames.scale.y = 1+ pulse
	glow.light_energy = 2.4+pulse*3

func target(p: Vector3) -> int:
	if p.distance_squared_to(flames.global_position)>25: return -1
	var q := to_local(p)
	for i in seats.size():
		if q.distance_to(seats[i])<1.38: return i
	if q.distance_to(pit)<2.05: return 2
	return -1

func hint(p: Vector3) -> String:
	match target(p):
		0,1: return "F: sit by the fire"
		2: return "F: put out the fire" if flames.visible else "F: light the fire"
	return ""

func interact(p: Vector3,w) -> bool:
	var i := target(p)
	if i<0: return false
	if i==2:
		flames.visible = not flames.visible
	else:
		w.entry = p
		w.vehicle = self
		w.aboard = true
		w.seated = true
		w.seat = Vector2(seats[i].x,seats[i].z)
		w.yaw = -PI/2+signf(seats[i].z)*PI/4
		w._start_walk()
	return true

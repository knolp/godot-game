extends RefCounted
## Small, fictional destinations. Local +Z points towards the road.
## Name, surveyed centre, yaw, distance to road centre, activity.
const SITES := [
	["Kaffi Hella", Vector2(-6880,-2480), -2.27, 26, "coffee"],
	["Mosatjald", Vector2(-5980,-2280), 0.75, 26, "camp"],
	["Jökulbjörg", Vector2(-5250,-2510), -3.06, 23, "rescue"],
	["Stjörnusel", Vector2(-4470,-3840), 2.67, 25, "stars"],
	["Vindás", Vector2(-4870,-3880), 3.14, 25, "weather"],
	["Ísbúðin", Vector2(-5960,-4230), 2.06, 30, "dairy"],
	["Ullarmarkaður", Vector2(-6940,-4120), 0.57, 26, "wool"],
	["Sjóminjar", Vector2(-7650,-3760), -1.03, 26, "boats"],
]

# Fragments of a small band's summer tour. No fixed reading order.
const CARDS := {
	"coffee": "Mamma, the van died outside Hella. The woman making waffles offered us a lift if we could tune her piano.\n\nWe left at midnight with an extra passenger. She plays a much better left hand than I do.",
	"camp": "We hung the shirts between two tents and projected last summer’s film onto them. When the wind picked up, the mountains started dancing.\n\nThe couple on the bicycles stayed for both screenings.",
	"rescue": "The rescue crew let us rehearse in the garage on one condition. When the phone rang we had to be out in thirty seconds.\n\nWe can pack a drum kit in nineteen now.",
	"stars": "Nobody clapped after the last song. For a terrible moment I thought we’d lost them.\n\nThen the astronomer tapped me on the shoulder and pointed straight up. We sat on the gravel until three.",
	"weather": "On the tape there’s a little ticking behind the second verse. It’s the cups spinning on the weather mast.\n\nWe tried recording it again indoors. I think you’ll like the first one better.",
	"dairy": "They paid us in ice cream. Our drummer put his share in a thermos for the drive west and spent the next hour trying to get it back out.\n\nI can recommend the blueberry.",
	"wool": "The women at the wool market knitted us matching jumpers during the show. Mine has a little orange van across the chest.\n\nEven the dent in the sliding door is there.",
	"boats": "Grandad recognised the blue boat from my photo. He and his brother used to turn it upside down and play cards under it in the rain.\n\nI looked. Their scores are still there in pencil.",
}

const RACK := Vector3(-3.45,0,6.65)

static func card_pos(site: Array) -> Vector2:
	var offset := RACK.rotated(Vector3.UP,site[2])
	return site[1]+Vector2(offset.x,offset.z)

var b
var A: Archipelago
var frame: Transform3D
var yaw: float
var rng: Props.R

func build(builder) -> void:
	b = builder
	A = b.A
	for site in SITES:
		var p: Vector2 = site[1]
		yaw = site[2]
		frame = Transform3D(Basis(Vector3.UP,yaw), Vector3(p.x,b._h(p),p.y))
		rng = Props.R.new(hash(p))
		A._begin(site[0],Rect2(p-Vector2(32,32),Vector2(64,64)))
		_approach(site[0],site[3])
		_postcards()
		_forecourt(site[4])
		Props._pool(_ground(0,1.8),4.3,0.12)
		match site[4]:
			"coffee", "dairy": _cafe(site[4] == "dairy")
			"camp": _camp()
			"rescue": _rescue()
			"stars": _observatory()
			"weather": _weather()
			"wool": _market()
			"boats": _yard()
		A._end()
		b._vis_chunk(A.cur, 750.0)

func _forecourt(kind: String) -> void:
	# Gravel follows the working space. The rescue garage has a wide apron,
	# the camp only a worn patch by the grill. Keep a clear line to the rack.
	var size := 6.7
	var centre := 0.0
	var stone := 0x918575
	match kind:
		"camp":
			size = 3.9
			centre = 1.6
			stone = 0x70624c
		"stars", "weather":
			stone = 0x686366
		"rescue":
			centre = 1.4
			stone = 0x828580
		"boats":
			size = 5.2
			centre = -1.6
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	for j in 17:
		var t := j/8.0-1.0
		var w := size * (1.0 if kind == "rescue" else sqrt(1.05-t*t))
		var z := 1.95+t*4.4
		var a := _ground(centre-w-rng.f()*0.43,z)+Vector3.UP*0.033
		var c := _ground(centre+w+rng.f()*0.43,z)+Vector3.UP*0.033
		if j: A.DEC.face([left,right,c,a],Vector3.UP,City.col(stone))
		left = a
		right = c
	for side: float in [-1,1]:
		var count := 2+rng.i(5)
		for j in count:
			var pos := _ground(side*(6+rng.f()*2.2),5+j*0.96)
			if kind in ["wool","dairy","coffee"] and j%2:
				b._put("lupines",pos-Vector3.UP*0.07,j*1.6,0.75)
			else:
				b._put("lava_moss_1" if j%2 else "lava_bare",pos-Vector3.UP*0.13,rng.f()*TAU,0.22+rng.f()*0.3)

func _at(x: float, z: float, y := 0.0) -> Vector3:
	return frame * Vector3(x,y,z)

func _ground(x: float, z: float) -> Vector3:
	var p := _at(x,z)
	p.y = b.L.terrain(p.x,p.z)
	return p

func _box(x: float, y: float, z: float, w: float, h: float, d: float, paint: int, lit := false) -> void:
	var color := City.col(paint)
	if lit: color.a = 0.5
	Props._obox(A.WIN if lit else A.P, _at(x,z,y), frame.basis.x*w*0.5, frame.basis.z*d*0.5, h*0.5, color)

func _solid(x: float, z: float, width: float, depth: float, height: float) -> void:
	var p := _at(x,z)
	b._solid_box(Vector2(p.x,p.z),yaw,width,depth,p.y-0.4,p.y+height)

func _bar(a: Vector3, end: Vector3, radius: float, paint := 0x423e38) -> void:
	Props.bar(A.P,a,end,radius,City.col(paint))

func _label(words: String, p: Vector3, width: float) -> void:
	var tag := Label3D.new()
	tag.text = words
	tag.font_size = 48
	tag.pixel_size = width / maxf(120.0, words.length()*31.0)
	tag.outline_size = 3
	tag.modulate = Color("fff3cd")
	tag.position = p
	tag.rotation.y = yaw
	City.vis(tag, 105)
	A.cur.add_child(tag)

func _postcards() -> void:
	var p := _ground(RACK.x,RACK.z)
	b.col.add_circle(p.x,p.z,0.43,p.y-0.25,p.y+1.9)
	_box(RACK.x,0.64,RACK.z,0.18,1.68,0.18,0x563728)
	_box(RACK.x,1.38,RACK.z,1.1,0.93,0.16,0x17606b)
	_box(RACK.x,1.88,RACK.z,1.24,0.11,0.54,0xe29b39)
	_label("PÓSTKORT",_at(RACK.x,RACK.z+0.1,1.68),0.94)
	for i in 3:
		var x := RACK.x+(i-1)*0.33
		_box(x,1.31,RACK.z+0.1,0.29,0.37,0.06,0xffefd2)
		_box(x,1.36,RACK.z+0.14,0.24,0.21,0.04,[0x58879c,0xa84c28,0x50736a][i])
	_box(RACK.x,1.12,RACK.z+0.15,1.16,0.07,0.34,0xe29b39)

func _approach(title: String, distance: float) -> void:
	# Two worn wheel tracks follow the actual terrain. Leave the road shoulder clear.
	for side: float in [-1,1]:
		var x := side*0.83
		for z in range(5,int(distance)-5):
			var a := _ground(x-0.32,z)+Vector3.UP*0.04
			var c := _ground(x+0.32,z+1)+Vector3.UP*0.04
			A.DEC.face([a,_ground(x+0.32,z)+Vector3.UP*0.04,c,_ground(x-0.32,z+1)+Vector3.UP*0.04],Vector3.UP,City.col(0x887b66))
	var z0 := distance-8
	var p := _ground(-3,z0)
	for dx: float in [-1.25,1.25]:
		_bar(_ground(-3+dx,z0)-Vector3.UP*0.2,p+frame.basis.x*dx+Vector3.UP*2.15,0.07)
	Props._obox(A.P,p+Vector3.UP*1.72,frame.basis.x*1.65,frame.basis.z*0.09,0.42,City.col(0x643a28))
	_label(title,p+Vector3.UP*1.72+frame.basis.z*0.105,3.0)
	for k in 6:
		var q := _ground(3.2+k*0.39,z0-k*1.4)
		b._put("lupines",q-Vector3.UP*0.07,k*1.3,0.68+rng.f()*0.43)

func _cabin(x: float, z: float, w: float, wall: int, roof: int, title: String) -> void:
	var p := _at(x,z)
	b._shed(Vector2(p.x,p.z),-yaw,w,5,3.2,City.col(wall),City.col(roof),0.32,p.y)
	var front := z+2.5
	_box(x,1.08,front+0.05,1.24,2.18,0.16,0xffefd1)
	_box(x,1.04,front+0.15,1.02,2.08,0.08,0x283942)
	_box(x,1.53,front+0.2,0.8,0.8,0.04,0xffc777,true)
	_box(x+0.38,1,front+0.24,0.16,0.05,0.1,0xe8a948)
	for side: float in [-1,1]:
		var u := x+side*w*0.28
		_box(u,1.52,front+0.06,w*0.28,1.46,0.14,0xffefd1)
		for j: float in [-1,1]:
			_box(u+j*w*0.063,1.52,front+0.14,w*0.114,1.26,0.04,0xe69d55,true)
		_box(u,0.84,front+0.21,w*0.3,0.09,0.32,0xf6e6c6)
		_box(x+side*(w/2-0.08),1.6,front+0.05,0.16,3.2,0.14,0xffefd1)
	_box(x,2.68,front+0.11,w*0.66,0.64,0.22,0x19353b)
	_label(title,_at(x,front+0.24,2.68),w*0.58)
	_box(x-w*0.32,4.52,z,0.52,1.94,0.53,0x484441)
	_box(x-w*0.32,5.48,z,0.66,0.13,0.67,0x232937)
	b._steam(_at(x-w*0.32,z,5.61),6,0.73,2.8,180)
	Props.bike(A.DEC,_ground(x+w*0.5+0.6,z),yaw,rng)

func _garland(z: float) -> void:
	for x: float in [-6,6]:
		Props._pool(_ground(x*0.62,z-1.6),3.7,0.14)
		_bar(_ground(x,z)-Vector3.UP*0.2,_at(x,z,3.5),0.065)
	for k in range(-6,6):
		var a := _at(k,z,2.76+0.02*k*k)
		var c := _at(k+1,z,2.76+0.02*(k+1)*(k+1))
		_bar(a,c,0.018)
		_box(k+0.5,(a.y+c.y)*0.5-frame.origin.y-0.1,z,0.14,0.21,0.14,0xffbe5b if k%3 else 0xff6945,true)

func _cafe(dairy: bool) -> void:
	_cabin(0,-4,9,0x528aa0 if dairy else 0xab3c29,0x293d45,"ÍS  •  SKYR" if dairy else "KAFFI  •  VÖFFLUR")
	_garland(4.5)
	for side: float in [-1,1]:
		var x := 3.4*side
		Props.picnic_table(A.DEC,_ground(x,2),yaw)
		for i in 3:
			Props.cyl(A.DEC,_ground(x+0.34*i-0.32,2)+Vector3.UP*0.78,0.065,0.15,City.col(0xffe7ae),7)
		Props.seat(_ground(x,-0.45),yaw+PI,1)
	if dairy:
		for i in 2:
			var p := _ground(-6.5,-5+i*3)
			Props.cyl(A.WALL,p-Vector3.UP*0.2,1.22,5.8,City.col(0xc9d2cd))
			b._dome(p+Vector3.UP*5.6,1.22,City.col(0xe4eeed),4,12,A.WALL)
			b.col.add_circle(p.x,p.z,1.22,p.y-0.3,p.y+6.6)
		for i in 3: b._put("wrapped",_ground(6.6,-4+i*2),yaw,1.0)
	else:
		for j in 11:
			_box((j-5)*0.8,2.34,-0.8,0.79,0.11,1.54,0xb72821 if j%2 else 0xffefd2)
		Props.kettle_grill(A.DEC,_ground(-5.3,0))
		Props.bin(A.DEC,_ground(5.2,0),yaw,rng)

func _camp() -> void:
	for i in 3:
		var x := (i-1)*5.5
		var z := -5.0 if i==1 else -2.5
		var cloth := City.col([0x227e73,0xde6524,0xe2af30][i])
		var ridge := _at(x,z,2.15)
		for side: float in [-1,1]:
			var foot := _at(x+side*2,z,-0.24)
			var edge := frame.basis.z*2.2
			A.P.face([foot-edge,foot+edge,ridge+edge,ridge-edge],(frame.basis.x*side+Vector3.UP).normalized(),cloth)
			var end := frame.basis.z*(side*2.16)
			A.P.face([_at(x-2,z,-0.24)+end,_at(x+2,z,-0.24)+end,ridge+end],frame.basis.z*side,cloth.darkened(0.18))
			_bar(ridge+end,_ground(x+2.5*side,z+3.1*side),0.022)
		A.P.face([_at(x-0.8,z+2.18),_at(x+0.8,z+2.18),_at(x,z+2.18,1.74)],frame.basis.z,City.col(0x24242c))
		_solid(x,z,3.5,4.25,1.9)
	_garland(5)
	Props.picnic_table(A.DEC,_ground(3.8,3),yaw)
	Props.kettle_grill(A.DEC,_ground(2.1,3))
	Props.washing_line(A.DEC,_ground(-4.4,3.4),yaw,rng)
	Props.bike(A.DEC,_ground(-6,5.4),yaw,rng)

func _rescue() -> void:
	_cabin(-3,-4,6,0xe36324,0x393d43,"BJÖRGUN")
	var q := _at(3.3,-4)
	b._shed(Vector2(q.x,q.z),-yaw,6.4,7,5,City.col(0xa73425),City.col(0x353639),0.34,q.y)
	_box(3.3,4.56,-0.41,1.05,0.91,0.19,0xe36324)
	for k in 8:
		_box(3.3,0.26+k*0.51,-0.4,5.36,0.49,0.18,0x2d434c if k==5 else 0xe7ded1)
	for i in 2:
		_box(3.3,4.56,-0.27+i*0.04,0.74 if i==0 else 0.21,0.21 if i==0 else 0.74,0.12,0xfffdf1)
	for k in 4:
		var p := _ground(1+k*1.5,2)
		b._cone(p,0.26,0.8,City.col(0xff6419),8)
		Props.cyl(A.DEC,p+Vector3.UP*0.36,0.15,0.1,Color.WHITE,8)
	_mast(-7,1)

func _mast(x: float,z: float) -> void:
	for k in 6:
		var y := 2.4*k
		for side: float in [-1,1]:
			var a := _at(x+side*(0.78-0.1*k),z,y)
			var c := _at(x+side*(0.68-0.1*k),z,y+2.4)
			_bar(a,c,0.084,0xd54732 if k%2 else 0xefebd2)
			_bar(a,c-frame.basis.x*side*(1.36-0.2*k),0.034)
	_box(x,14.55,z,0.32,0.32,0.32,0xff3820,true)

func _observatory() -> void:
	var p := _at(-2,-3)
	Props.cyl(A.WALL,p-Vector3.UP*0.4,4.6,5.6,City.col(0x293f4f),24)
	Props.cyl(A.WALL,p+Vector3.UP*4.8,4.8,0.45,City.col(0xb34a25),24)
	b._dome(p+Vector3.UP*5.25,4.65,City.col(0xe4e7de),8,24,A.WALL)
	b.col.add_circle(p.x,p.z,4.6,p.y-0.4,p.y+9)
	for k in 14:
		var a := PI*k/14
		var c := PI*(k+1)/14
		_bar(_at(-2,-3+4.56*cos(a),5.25+4.56*sin(a)),_at(-2,-3+4.56*cos(c),5.25+4.56*sin(c)),0.24,0x1d2d3d)
	_box(-2,1.27,1.6,1.6,2.54,0.24,0xaf4221)
	_box(-2,2.85,1.64,1.6,0.18,0.24,0xff6339,true)
	for j in 3:
		var q := _ground(4.5,-4+j*4)
		var top := q+Vector3.UP*1.35
		for i in 3:
			_bar(top,q+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/3)*0.63,0.043,0xc3bda5)
		var dir := (frame.basis.x+Vector3.UP*(0.6+j*0.38)).normalized()
		_bar(top-dir*0.56,top+dir*0.85,0.125,0xe3ddd2)
		_bar(top+dir*0.71,top+dir*0.9,0.15,0x212730)
	Props.bench(A.DEC,_ground(-3,4),yaw)
	Props.seat(_ground(3.5,-4),yaw+1.57,1)

func _weather() -> void:
	_cabin(-3,-3,6,0xe2a52c,0x3f4544,"VEÐURSTÖÐ")
	_mast(5,-3)
	# Cup anemometer uses the same rotation list as Denmark's mills.
	var rotor := GeoBuilder.new()
	for i in 3:
		var arm := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/3)*1.24
		Props.bar(rotor,Vector3.ZERO,arm,0.046,City.col(0x303a46))
		Props.cyl(rotor,arm-Vector3.UP*0.16,0.26,0.32,City.col(0xe67423),8)
	var cups := MeshInstance3D.new()
	cups.mesh = rotor.to_mesh()
	cups.material_override = b._vcol()
	cups.position = _at(4,2,5.2)
	A.cur.add_child(cups)
	City.vis(cups,300)
	b.spinners.append([cups,Vector3.UP,2.4])
	_bar(_ground(4,2),cups.position,0.079)
	for x in [-5,-3,-1]:
		_bar(_ground(x,3),_at(x,3,1),0.075)
		for j in 6:
			_box(x,0.96+j*0.12,3,1.14,0.086,0.82,0xe5e5da)
		_box(x,1.72,3,1.28,0.14,0.96,0x474e51)

func _market() -> void:
	_cabin(0,-5,9,0x376b64,0xa13c33,"ULL  •  LOPI")
	_garland(4.6)
	for side: float in [-1,1]:
		var x := 3.8*side
		_box(x,0.43,1,3.8,0.86,1.1,0x824936)
		_solid(x,1,3.8,1.1,0.88)
		for j in [-1,1]: _bar(_ground(x+j*1.82,1),_at(x+j*1.82,1,2.57),0.06)
		for k in 7:
			var u := x+(k-3)*0.56
			_box(u,2.51,1,0.56,0.13,1.86,0xf6d095 if k%2 else 0x92483a)
			var color := City.col([0xefe9d3,0x333139,0xc77b36,0x508994][k%4])
			Props.lying(A.DEC,_at(u,1,1.08),frame.basis.z,0.215,0.92,color,color.lightened(0.2),9)
		Props.seat(_ground(x,-0.1),yaw,1)
		Props.seat(_ground(x,2.1),yaw+PI,1)
	for i in 5: b._put("sheep_black" if i==1 else "sheep_white",_ground(-7-i%2,-6+i*1.9),i*1.4,1.0)

func _yard() -> void:
	_cabin(-3,-4,7,0x28485c,0xc04634,"BÁTASAFN")
	for i in 3:
		Props.upturned_boat(A.P,_ground(4.7,-5+i*3.3),yaw+1.22,rng)
		var hull := _ground(4.7,-5+i*3.3)
		b._solid_box(Vector2(hull.x,hull.z),yaw+1.22,1.1,3.4,hull.y-0.2,hull.y+0.56)
	Props.bench(A.DEC,_ground(-4,4),yaw)
	for k in 5:
		var q := _ground(-6+k*1.6,0.4)
		_bar(q,q+Vector3.UP*1.65,0.09)
		Props.ring(A.P,q+Vector3.UP*1.16+frame.basis.z*0.15,frame.basis.x,Vector3.UP,0.44,0.094,City.col(0xef6723 if k%2 else 0xe9ddd2))

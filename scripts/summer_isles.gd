extends RefCounted
## Settlement and shoreline details for the summer archipelago only.
const CENTRE := Vector2(1810,862)
const HOUSES := [0x982e23,0xb33326,0xe3b453,0xf1dfb8,0x972d26,0xc0cbb8]
var market := Vector3.INF
var board := Vector3.INF
var buildings := 0
var launches := []
var clock := 0.0

func layout(a) -> void:
	var state: int = a.R.state
	a.R.state = 271828
	a._isl("Rönnvik",CENTRE,141,116,12,"harbour",NAN,0.06,0.18)
	for site in [
		["Björksund",929,566,113,61,9,-0.36,"summer"],
		["Långskär",849,839,56,112,12,0.39,"summer"],
		["Ängsö",1093,967,86,54,7,0.18,"summer"],
		["Lindholmen",2065,202,73,45,7,-0.31,"summer"],
		["Kummelö",2353,85,47,37,8,0.75,"summer"],
		["Abborrgrund",1080,685,29,18,4,0.65,"rock"],
		["",778,628,31,20,5,0.67,"forest"],
		["",966,748,29,21,5,0.34,"rock"],
		["",1004,801,21,14,3,0.8,"rock"],
		["",1243,965,30,18,5,0.61,"forest"],
		["",1698,1012,21,11,3,0.1,"rock"],
		["",1932,1006,25,15,4,-0.71,"rock"],
		["",2249,272,32,14,4,0.42,"rock"]]:
		a._isl(site[0],Vector2(site[1],site[2]),site[3],site[4],site[5],site[7],NAN,site[6],0.26)
	a.R.state = state
	a._index()
	# Keep the original route through the inner islands. Circle the north side
	# of the new island, calling at Rödholmen again on the return leg.
	var shore: Vector2 = a._shore_from(CENTRE,Vector2.UP)
	var head := shore+Vector2.UP*30
	var p := head+Vector2.UP*5.2
	var last: Dictionary = a.stops[4]
	var i: int = a.route.find_custom(func(r): return r.stop==4)
	# Replace the old offshore turnaround between the last approach and return.
	var stop := {"name":"Rönnvik","shore":shore,"dir":Vector2.UP,"axis":Vector2.RIGHT,
		"len":30.0,"p":p,"gang":head,"yaw":PI/2}
	a.stops.append(stop)
	var back: int = a.route.find_custom(func(r): return r.p==a.stops[3]["out"],i+2)
	while back>i+2:
		a.route.remove_at(i+2)
		back-=1
	# Round Ytterholm south of its rocks on the westbound leg.
	a.route.insert(i+2,{"p":Vector2(1510,323),"stop":-1})
	var at := i+2
	for q in [Vector2(1740,535),Vector2(1722,620),p+Vector2(-68,-11),p,p+Vector2(70,-10),
			Vector2(1930,657),Vector2(1960,552),last.out,last.p,last["in"],Vector2(1750,327)]:
		a.route.insert(at,{"p":q,"stop":5 if q==p else (4 if q==last.p else -1)})
		at+=1

static func relief(dx: float,dz: float,d: float,noise: float) -> float:
	# Two granite arms around a deep inlet with a gently shelving head.
	var bank := (1-d)*98
	var bay := Vector2(dx/0.55,dz-105).length()-76
	var land := minf(bank,bay)
	var ridge := smoothstep(18,76,-dz+absf(dx)*0.46)
	var h := -5.0+7.0*smoothstep(-9,6,land)+smoothstep(4,26,land)*ridge*(9.0+noise*4.5)
	# Grade the approach across the bank, including the actual collision surface.
	if dz>19 and dz<36 and absf(dx-4)<5:
		var ramp := lerpf(2.0,Archipelago.DECK_Y,clampf((dz-20)/12,0,1))
		var weight := (1-smoothstep(2.3,5,absf(dx-4)))*(1-smoothstep(32,36,dz))
		h = lerpf(h,ramp,weight)
	return h

func build(a,isl: Dictionary) -> void:
	if isl.kind=="harbour": _village(a,isl)
	else: _summer(a,isl)

func _ground(a,p: Vector2) -> Vector3:
	return Vector3(p.x,a.terrain(p.x,p.y),p.y)

func _house(a,p: Vector2,w: float,d: float,front: Vector2,i: int) -> void:
	var along := absf(front.y)>0.5
	a._cabin(p.x,p.y,w,d,along,a._c(HOUSES[i%HOUSES.size()]),a._c(0x873f2a if i%3==0 else 0x37373b),0.54,front.x+front.y<0)
	buildings+=1

func _lane(a,points: Array,clear: Array,width:=1.15) -> void:
	for i in range(1,points.size()):
		var p: Vector2 = points[i-1]
		var q: Vector2 = points[i]
		a._path(p,q,width,a._c(0xc0ad89),1.25)
		var n := ceili(p.distance_to(q)/4)
		for j in n+1: clear.append([p.lerp(q,float(j)/n),width+2.6])

func _village(a,isl: Dictionary) -> void:
	var c := CENTRE
	var clear := [[c+Vector2(0,14),31.0]]
	var shore: Vector2 = a.stops[5].shore
	_lane(a,[shore,Vector2(c.x,shore.y+10),c+Vector2(-12,-79),c+Vector2(-8,-53),c+Vector2(5,-30),c+Vector2(3,-9),c+Vector2(4,17)],clear,1.52)
	var road := [Vector2(-82,41),Vector2(-59,14),Vector2(-38,6),Vector2(-19,-5),Vector2(3,-9),Vector2(32,-4),Vector2(52,12),Vector2(60,40),Vector2(77,61)]
	_lane(a,road.map(func(v):return c+v),clear)
	# Lots follow the bends in the village lane, with the back gardens uphill.
	var lots := [[-84,22,0],[-66,4,1],[-45,-6,2],[-29,-15,3],[-13,-22,4],[19,-22,5],[39,-14,6],[59,-1,7],[73,22,8],[82,44,9],
		[-34,-55,4],[11,-58,2],[13,-82,0],[-65,42,5],[49,32,1],[-37,22,3],[32,14,0]]
	for lot in lots:
		var p := c+Vector2(lot[0],lot[1])
		if a.terrain(p.x,p.y)<1.6: continue
		var goal := p+Vector2(0,99)
		for i in range(1,road.size()):
			var q := Geometry2D.get_closest_point_to_segment(p,c+road[i-1],c+road[i])
			if q.distance_to(p)<goal.distance_to(p): goal=q
		if lot[1]< -45: goal=c+Vector2(-10,lot[1])
		var diff := goal-p
		var face := Vector2(signf(diff.x),0) if absf(diff.x)>absf(diff.y) else Vector2(0,signf(diff.y))
		var side := face.orthogonal()
		_house(a,p,8.0+lot[2]%4,6,face,lot[2])
		clear.append([p,10])
		_lane(a,[p+face*4,goal],clear,0.65)
		var rng := Props.R.new(hash(p))
		var spot := _ground(a,p+side*6.8+face*1.5)
		if lot[2]%3==1: Props.washing_line(a.P,spot,atan2(face.x,face.y),rng)
		else: Props.bike(a.P,spot,atan2(face.x,face.y),rng)
		var tree := p-side*7.5
		a._tree("apple",tree.x,tree.y,0.8)
	# Timber shop and outdoor counter. Leave a straight route from the ferry.
	_house(a,c+Vector2(-10,6),11,7,Vector2.DOWN,0)
	_house(a,c+Vector2(18,6),9,6,Vector2.DOWN,2)
	var stall := _ground(a,c+Vector2(-10,15))
	var rng := Props.R.new(771)
	Props.stall(a.P,stall,0,rng,a._c(0x246256))
	market = stall+Vector3(0,0,1.5)
	a.col.add_box(stall.x-1.6,stall.z-0.8,stall.x+1.6,stall.z+0.8,stall.y-0.2,stall.y+2.4)
	_sign(a,stall+Vector3(0,2.7,0),"RÖNNVIKS HANDEL",3.9)
	board = _ground(a,c+Vector2(9,15))
	_sign(a,board+Vector3.UP*1.64,"ANSLAG",1.82)
	for j in 3:
		var x := board.x-0.58+j*0.41
		a.P.box(x,board.y+0.66,board.z,x+0.34,board.y+1.37,board.z+0.04,a._c(0xffe6ae if j==1 else 0xf6f2de))
	a.col.add_circle(board.x,board.z,0.64,board.y,board.y+2)
	a._flag(c.x-2,c.y+15,a.terrain(c.x-2,c.y+15))
	for i in 3:
		Props.picnic_table(a.P,_ground(a,c+Vector2(14+i*4,17+i%2*4)),0.13*i)
	for i in 4:
		Props.bike(a.P,_ground(a,c+Vector2(-19+i*1.1,13)),0.12*i,rng)
	_lane(a,[c+Vector2(-25,17),c+Vector2(4,17),c+Vector2(29,20)],clear)
	_lane(a,[c+Vector2(4,17),c+Vector2(4,20)],clear)
	# A continuous guest pier and two fingers. The eastern edge is left free for players.
	var x := c.x
	var z := c.y
	a._jetty(x+2,z+32,x+6,z+43)
	for k in 40:
		var y0 := 2.0-(2.0-Archipelago.DECK_Y)*k/40.0+0.07
		var sz := z+20+k*0.3
		a.P.box(x+2.55,y0-0.18,sz,x+5.45,y0,sz+0.299,a._c(0x926f4e if k%3 else 0x87674b))
	a._jetty(x-18,z+43,x+16,z+46)
	for dx: float in [-16,14]:
		a._jetty(x+dx-1,z+46,x+dx+1,z+65)
		Props.lifebuoy(a.P,Vector3(x+dx,Archipelago.DECK_Y,z+62),0)
	for dx: float in [-5,1,6]:
		var v := Vector3(x+dx,City.WATER_Y,z+51)
		Props.boat(a.P,v,Vector3.BACK,rng)
		a.col.add_circle(v.x,v.z,1.02,City.WATER_Y-1,City.WATER_Y+0.45)
	for s: float in [-1,1]:
		var p := c+Vector2(s*33,42)
		_house(a,p,5,4,Vector2(-s,0),0)
		clear.append([p,8])
		a._jetty_out(p+Vector2(-s*4,0),Vector2(-s,0),9,2)
	# Keep the village landmarks visible above the woodland.
	var bell := _ground(a,c+Vector2(-25,-77))
	clear.append([c+Vector2(-25,-77),8])
	_tower(a,bell)
	for i in 22:
		var p := c+Vector2(cos(i*2.4)*102,sin(i*2.4)*69)
		if a.terrain(p.x,p.y)>0 and p.y<z-14: a._tree("boulder",p.x,p.y,0.7+i%4*0.2)
	_harbour(a,clear)
	a._forest(isl,2.06,clear)
	a.places.append(["Rönnvik",x,z,128.0,"Handel & gästhamn"])

func _sign(a,p: Vector3,title: String,w: float) -> void:
	for s: float in [-1,1]:
		var x := p.x+s*w*0.43
		a.P.box(x-0.05,p.y-1.74,p.z-0.05,x+0.05,p.y+0.23,p.z+0.05,a._c(0x856548))
	a.P.box(p.x-w/2,p.y-0.24,p.z-0.07,p.x+w/2,p.y+0.24,p.z+0.07,a._c(0x16483f))
	a._label(title,p+Vector3(0,0,0.09),0.29,Color("ffefbf")).visibility_range_end=85

func _tower(a,p: Vector3) -> void:
	var white: Color = a._c(0xfaf2d9)
	var tar: Color = a._c(0x31343d)
	a.WALL.box(p.x-2.2,p.y-1,p.z-2.2,p.x+2.2,p.y+7,p.z+2.2,a._c(0x902d25))
	for s: float in [-1,1]:
		for t: float in [-1,1]:
			var q := p+Vector3(s*2.16,0,t*2.16)
			a.WALL.box(q.x-0.13,p.y-0.5,q.z-0.13,q.x+0.13,p.y+10,q.z+0.13,white)
	a.WALL.box(p.x-2.45,p.y+6.85,p.z-2.45,p.x+2.45,p.y+7.13,p.z+2.45,white)
	a.WALL.pyramid(p.x,p.z,2.86,p.y+9.9,6.8,tar)
	a.P.box(p.x-0.55,p.y+8,p.z-0.5,p.x+0.55,p.y+9.7,p.z+0.5,a._c(0xb3944a))
	a.col.add_box(p.x-2.3,p.z-2.3,p.x+2.3,p.z+2.3,p.y-1,p.y+10)

func _summer(a,isl: Dictionary) -> void:
	var clear := []
	var count := 0
	var rng := Props.R.new(hash(isl.c))
	# Find lots from the water inwards, along the axes supported by walkable docks.
	for i in 60:
		if count>=clampi(int(isl.rx*isl.rz/1100),1,6): break
		var face: Vector2 = [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP][i%4]
		var side := face.orthogonal()
		var start: Vector2 = isl.c+side*(rng.f()-0.5)*minf(isl.rx,isl.rz)*1.3
		if a.terrain(start.x,start.y)<1: continue
		var sh: Vector2 = a._shore_from(start,face)
		var p := sh-face*(13+rng.f()*7)
		var h: float = a.terrain(p.x,p.y)
		if h<1.1 or a._route_dist(sh+face*13)<42: continue
		if clear.any(func(l):return p.distance_to(l[0])<l[1]+13): continue
		var ok := true
		for u: float in [-1,1]:
			for v: float in [-1,1]:
				var q := p+side*u*4+face*v*3
				if absf(a.terrain(q.x,q.y)-h)>1.65: ok=false
		if not ok: continue
		_house(a,p,8.2,5.6,face,count+i)
		clear.append([p,11])
		_lane(a,[p+face*4,sh],clear,0.65)
		var tip: Vector2 = a._jetty_out(sh-face*2,face,13,1.9)
		var v := tip+side*2.35-face*3
		a.col.add_circle(v.x,v.y,0.83,City.WATER_Y-1,City.WATER_Y+0.45)
		Props.boat(a.P,Vector3(v.x,City.WATER_Y,v.y),Vector3(face.x,0,face.y),rng)
		var foot := _ground(a,p+side*6.4+face*3)
		if count%2==0:
			a._flag(foot.x,foot.z,foot.y)
			Props.hammock_chair(a.P,_ground(a,p-side*6.4),atan2(face.x,face.y),rng)
		else:
			Props.washing_line(a.P,foot,atan2(face.x,face.y),rng)
			Props.upturned_boat(a.P,_ground(a,sh-face*5-side*4),atan2(face.x,face.y),rng)
		count+=1
	a._forest(isl,2.45,clear)
	a.places.append([isl.name,isl.c.x,isl.c.y,maxf(isl.rx,isl.rz),"Sommarstugor"])

# A shallow-draught launch or a sloop. Hull, rig and wake share one surface.
func _craft(sail: bool,moving: bool) -> ArrayMesh:
	var b := GeoBuilder.new()
	var navy := City.col(0x243b51)
	var cream := City.col(0xfff9df)
	var teak := City.col(0xa87849)
	var l := 4.1 if sail else 2.85
	var w := 1.37 if sail else 1.05
	var deck := [Vector3(-w,0.65,-l),Vector3(-w,0.65,0.8),Vector3(-w*0.68,0.72,l*0.7),Vector3(0,0.79,l),
		Vector3(w*0.68,0.72,l*0.7),Vector3(w,0.65,0.8),Vector3(w,0.65,-l)]
	for i in range(1,deck.size()-1): b.face([deck[0],deck[i],deck[i+1]],Vector3.UP,teak)
	for i in deck.size():
		var p: Vector3 = deck[i-1]
		var q: Vector3 = deck[i]
		var low := Vector3(0.82,0,0.86)
		b.face([p,q,q*low-Vector3.UP*0.3,p*low-Vector3.UP*0.3],(q-p).cross(Vector3.UP),navy if sail else cream)
		Props.bar(b,p,q,0.052,cream)
	b.box(-0.84,0.62,-0.97,0.84,1.14,1.29,cream)
	b.box(-0.77,1.14,-0.86,0.77,1.45 if sail else 2.04,1.03,navy)
	var top := 1.45 if sail else 2.04
	b.box(-0.9,top,-1,0.9,top+0.09,1.19,cream)
	for x: float in [-0.74,0,0.74]:
		b.box(x-0.037,1.14,-0.94,x+0.037,top,1.1,cream)
	if sail:
		Props.bar(b,Vector3(0,1.42,0.8),Vector3(0,11.4,0.8),0.054,cream)
		Props.bar(b,Vector3(0,11.4,0.8),Vector3(0,0.78,l),0.018,navy)
		if moving:
			var main := [Vector3(0,2.1,0.7),Vector3(0,11.25,0.7),Vector3(1.43,2.36,-3.3)]
			var jib := [Vector3(0,1.72,1.1),Vector3(0,10.02,1.1),Vector3(-0.37,1.38,3.8)]
			for out in [Vector3.LEFT,Vector3.RIGHT]:
				b.face(main,out,cream)
				b.face(jib,out,City.col(0xe5edf6))
		else: Props.bar(b,Vector3(0,2.14,0.8),Vector3(0,2.14,-3),0.16,navy)
	else:
		b.box(-0.31,0.1,-3.35,0.31,0.97,-2.8,navy)
		b.box(-0.66,0.72,-2.13,0.66,0.95,-1.47,City.col(0xaf4132))
	if moving:
		var wake := 9.0 if sail else 21.0
		for side: float in [-1,1]:
			for i in 7:
				var t := i/7.0
				var p := Vector3(side*(w+wake*t*0.23),0.076,0.4-t*wake)
				var q := p+Vector3(side*wake*0.23,0,-wake)*(0.142-i*0.005)
				var edge := Vector3(side*(0.47-0.05*i),0,0)
				b.face([p,q,q+edge,p+edge],Vector3.UP,City.col(0xe5f8ee).lerp(City.col(0x48919b),t))
	return b.to_mesh()

func _boat(a,mesh: ArrayMesh,p: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = MeshBatch.vc_mat()
	node.position = p
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	City.vis(node,720)
	a.root.add_child(node)
	return node

func traffic(a) -> void:
	var launches_mesh := _craft(false,true)
	var sail := _craft(true,true)
	var moored := _craft(true,false)
	for p in [Vector2(1790,917),Vector2(1800,915),Vector2(1820,918)]:
		_boat(a,moored,Vector3(p.x,City.WATER_Y,p.y))
		a.col.add_box(p.x-1.28,p.y-4,p.x+1.28,p.y+4,City.WATER_Y-1,City.WATER_Y+0.6)
	# Curving runs through the sounds, clear of the ferry and of private docks.
	for spec in [[906,400,221,30,0.0,9.3],[685,703,33,185,0.04,4.0],
			[1124,409,40,67,0.36,8.5],[1415,557,119,24,0.04,4.3],
			[1410,823,14,81,0.0,8.2],[1799,1060,131,32,0.05,9.6],
			[2098,545,29,100,0.19,4.5],[2274,410,19,80,0.0,8.8],
			[1933,49,111,20,0.04,8.3],[2513,540,36,142,0.1,4.5]]:
		var curve := Curve3D.new()
		curve.bake_interval = 2.5
		var ok := true
		for k in 121:
			var t := k*TAU/120
			var q := Vector2(spec[0],spec[1])+Vector2(spec[2]*cos(t),spec[3]*sin(t)).rotated(spec[4])
			if a.terrain(q.x,q.y)> -3 or a.deck(q.x,q.y)> -90 or a._route_dist(q)<27:
				ok = false
				break
			curve.add_point(Vector3(q.x,City.WATER_Y,q.y))
		if not ok: continue
		var node := _boat(a,sail if spec[5]<6 else launches_mesh,curve.get_point_position(0))
		launches.append([node,curve,spec[5],float(spec[0])])
	animate(0)

func animate(dt: float) -> void:
	clock+=dt
	for run in launches:
		var line: Curve3D = run[1]
		var length := line.get_baked_length()
		var s := fposmod(clock*run[2]+run[3],length)
		var f := line.sample_baked(fposmod(s+2,length))-line.sample_baked(fposmod(s-2,length))
		run[0].transform = Transform3D(Basis(Vector3.UP,atan2(f.x,f.z)),line.sample_baked(s))

func _harbour(a,clear: Array) -> void:
	var c := CENTRE
	var oak: Color = a._c(0x916a45)
	var pale: Color = a._c(0xf2eee3)
	var red: Color = a._c(0x932c20)
	var rng := Props.R.new(7762)
	# The net lofts stand on piles along the curved high-water mark.
	for dx: float in [-21,-14,19]:
		var sh: Vector2 = a._shore_from(c+Vector2(dx,13),Vector2.DOWN)
		var x := sh.x
		var z := sh.y+0.5
		var y := 0.6
		clear.append([sh,6])
		for sx: float in [-2,2]:
			for sz: float in [-2.7,2.7]:
				Props.cyl(a.P,Vector3(x+sx,-5,z+sz),0.17,5.6,oak,6)
		a.WALL.box(x-2.4,y-0.21,z-3.1,x+2.4,y,z+3.1,oak)
		a.WALL.box(x-2.1,y,z-2.8,x+2.1,y+2.63,z+2.8,City.finish(red,"boards"))
		a.WALL.gable(x-2.12,z-2.84,x+2.12,z+2.84,y+2.63,1.56,0.27,City.finish(a._c(0x373942),"roof"),red,false)
		a.WALL.box(x-1.42,y,z+2.8,x+1.42,y+2.27,z+2.84,a._c(0x364845))
		for s: float in [-1,1]:
			for off: float in [1.46,2.04]:
				var u := x+s*off
				a.WALL.box(u-0.07,y,z+2.76,u+0.07,y+2.61,z+2.88,pale)
			Props.bar(a.P,Vector3(x,y+0.16,z+2.87),Vector3(x+s*1.35,y+2.12,z+2.87),0.043,oak)
		a.WALL.box(x-1.51,y+2.26,z+2.78,x+1.51,y+2.41,z+2.89,pale)
		a.col.add_box(x-2.3,z-3,x+2.3,z+3,-5,y+4)
	for dx: float in [-17,-9,4,12,16]:
		var post := Vector3(c.x+dx,Archipelago.DECK_Y,c.y+45.8)
		Props.cyl(a.P,post,0.14,0.81,oak,8)
		Props.cyl(a.P,post+Vector3.UP*0.81,0.15,0.08,pale,8)
	for dx: float in [-16,13]:
		var pole := Vector3(c.x+dx,Archipelago.DECK_Y,c.y+44)
		Props.cyl(a.P,pole,0.084,3.54,oak,7)
		Props.cyl(a.WIN,pole+Vector3.UP*3.54,0.18,0.46,Color(a._c(0xffc877),0.93),7)
		Props.cyl(a.P,pole+Vector3.UP*4,0.26,0.09,a._c(0x282e31),7)
	# Granite shoulders, low alder and reeds, with a timber rail at the landing.
	for sign_x: float in [-1,1]:
		var x := c.x+sign_x*1.55+4
		var prev := Vector3.ZERO
		for i in 7:
			var p := Vector2(x,c.y+21+i*3)
			var base := Vector3(x,maxf(Archipelago.DECK_Y,a.terrain(p.x,p.y)),p.y)
			Props.cyl(a.P,base-Vector3.UP*0.55,0.067,1.47,oak,6)
			if i: Props.bar(a.P,prev,base+Vector3.UP*0.9,0.057,oak)
			prev = base+Vector3.UP*0.9
		for i in 34:
			var p := c+Vector2(sign_x*(49+rng.f()*68),25+rng.f()*63)
			var h: float = a.terrain(p.x,p.y)
			if h> -1.45 and h<1.6: a._tree("boulder",p.x,p.y,0.6+rng.f()*1.3)
			elif h> -2.95 and h< -1.6: a._tree("reed",p.x,p.y,1.3)
	for dx: float in [-24,-21,-17,9,13,16,19,23]:
		var p := c+Vector2(dx,23+rng.f()*2)
		a._tree("lilac",p.x,p.y,0.86)
		for j in 6: a._tree("flower",p.x+rng.f()*1.8,p.y-1+rng.f(),1.1)

func grove(a,isl: Dictionary) -> void:
	var clear := []
	var c: Vector2 = isl.c
	var beach: Vector2 = a._shore_from(c,Vector2.LEFT)
	var site := beach+Vector2(12,0)
	var rng := Props.R.new(hash(site))
	clear.append([site,13])
	var tip: Vector2 = a._jetty_out(beach+Vector2(2,0),Vector2.LEFT,15,2.2)
	a._jetty(tip.x-2,tip.y-3,tip.x+1,tip.y+3)
	Props.lifebuoy(a.P,Vector3(tip.x,Archipelago.DECK_Y,tip.y-2.3),-PI/2)
	for dx: float in [-0.46,0.46]:
		var base := Vector3(tip.x+dx,Archipelago.DECK_Y,tip.y+3.1)
		Props.bar(a.P,base-Vector3.UP*1.6,base+Vector3.UP*0.69,0.039,a._c(0xe4e5e2))
	for j in 6:
		var base := Vector3(tip.x,Archipelago.DECK_Y-j*0.26,tip.y+3.1)
		Props.bar(a.P,base-Vector3.RIGHT*0.46,base+Vector3.RIGHT*0.46,0.045,a._c(0xa58a67))
	_lane(a,[beach,site,site+Vector2(18,-7),c],clear,0.94)
	if isl.name=="Granö":
		var pier: Vector2 = a.stops[2].shore
		_lane(a,[pier,pier+Vector2(0,-12),c+Vector2(-13,41),c],clear)
		_house(a,site+Vector2(2,7),6.2,4.2,Vector2.UP,0)
		Props.upturned_boat(a.P,_ground(a,site+Vector2(0,-5)),0.1,rng)
		a.places.append(["Granö badbrygga",beach.x,beach.y,26.0,"Klippor & bad"])
	else:
		Props.picnic_table(a.P,_ground(a,site+Vector2(0,-5)),0.4)
		Props.beach_spot(a.P,_ground(a,site+Vector2(-1,4)),rng)
		a.places.append(["Tallholmens rastplats",beach.x,beach.y,26.0,"Skogsstig"])
	Props.bench(a.P,_ground(a,c+Vector2(0,-2.5)),-PI/2)
	a._forest(isl,2.0,clear)

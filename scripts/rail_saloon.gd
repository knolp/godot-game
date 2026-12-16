extends RefCounted
## Only the coach being boarded or ridden needs a hollow shell. Keep its actual
## running gear and the train's working cab, and restore the cheap shell on exit.
var root: Node3D
var hidden := []
var leaves := []
var seats := []
var half: float
var cab_side := 0
var train: Train
var index: int
var lo: float
var hi: float
var door_z: Array
const FLOOR := 1.76

static func doors(t: Train, i: int) -> Array:
	var h: float = t.cars[i][1]*0.5
	if t.dk: return [-h*0.55,h*0.55]
	return [-h+(4.0 if i==t.cars.size()-1 else 1.4),h-(4.0 if i==0 else 1.4)]

func close() -> void:
	for node in hidden: node.visible = true
	train.cockpit.bulkhead.visible = true
	root.visible = false
	root.queue_free()

func slide(z: float, side: float, fraction: float) -> void:
	for leaf in leaves:
		var offset := fraction if leaf[1]==z and leaf[2]==side else 0.0
		leaf[0].position.z = leaf[1]+offset*1.35
		leaf[0].position.x = leaf[2]*(1.46+minf(1,offset*6)*0.11)

func _init(t: Train, i: int) -> void:
	train = t
	index = i
	half = t.cars[i][1]*0.5
	door_z = doors(t,i)
	var body: Node3D = t.bodies[i]
	for child in body.get_children():
		if child is VisualInstance3D and child.visible and child.position.y>1.3 and child.position.y<4.05:
			hidden.append(child)
			child.visible = false
	root = Node3D.new()
	root.name = "WalkableCoach"
	body.add_child(root)
	if i==0: cab_side=1
	elif i==t.cars.size()-1: cab_side=-1
	var open_cab := t.cockpit.get_parent()==body
	t.cockpit.bulkhead.visible = not open_cab
	lo = -half+(2.88 if cab_side==-1 else 0.0)
	hi = half-(2.88 if cab_side==1 else 0.0)
	var mid := (lo+hi)*0.5
	var length := hi-lo
	var mb := MeshBatch.new()
	var glass := MeshBatch.new()
	var lamps := MeshBatch.new()
	var dark := Color("222d39")
	var cream := Color("e1dbca")
	var trim := Color("a75b36") if not t.dk else Color("ad2430")
	var fabric := Color("236174") if t.dk else Color("344980")
	mb.box(Vector3(2.92,0.42,length),Vector3(0,FLOOR-0.21,mid),dark)
	mb.box(Vector3(0.82,0.012,length),Vector3(0,FLOOR,mid),Color("637078"))
	mb.box(Vector3(2.94,0.22,length),Vector3(0,3.98,mid),cream)
	var first: float = door_z[0]+1.72
	var last: float = door_z[1]-1.72
	var rows := maxi(2,floori((last-first)/1.07)+1)
	for side: float in [-1,1]:
		var x := side*1.415
		for span in [[lo,door_z[0]-0.64],[door_z[0]+0.64,door_z[1]-0.64],[door_z[1]+0.64,hi]]:
			var z: float = (span[0]+span[1])*0.5
			var w: float = span[1]-span[0]
			mb.box(Vector3(0.10,0.92,w),Vector3(x,2.14,z),cream)
			mb.box(Vector3(0.14,0.08,w),Vector3(x,2.59,z),trim)
			mb.box(Vector3(0.10,0.4,w),Vector3(x,3.77,z),cream)
			glass.box(Vector3(0.012,0.95,w),Vector3(x,3.10,z),Color(0.48,0.67,0.74,0.10))
		for z: float in door_z:
			var leaf := Node3D.new()
			root.add_child(leaf)
			leaves.append([leaf,z,side])
			var door := MeshBatch.new()
			door.box(Vector3(0.07,0.91,1.27),Vector3(0,2.18,0),trim)
			door.box(Vector3(0.07,0.34,1.27),Vector3(0,3.73,0),trim)
			door.box(Vector3(0.05,0.94,1.24),Vector3(0,3.10,0),Color("263d48"))
			for end: float in [-1,1]:
				door.box(Vector3(0.08,1.04,0.16),Vector3(0,3.10,end*0.56),trim)
				mb.box(Vector3(0.16,2.14,0.09),Vector3(x,2.83,z+end*0.68),dark)
				mb.rod(Vector3(side*1.24,FLOOR,z+end*0.75),Vector3(side*1.24,3.87,z+end*0.75),0.035,Color("f4ad38"),6)
			door.commit(leaf)
			mb.box(Vector3(0.28,0.02,1.27),Vector3(side*1.3,FLOOR,z),Color("e9ab40"))
		var loco := not t.dk and i==0
		if loco:
			mb.box(Vector3(0.89,1.95,last-first+0.9),Vector3(side*0.94,2.75,mid),Color("525e61"))
		else:
			mb.box(Vector3(0.56,0.08,last-first+1.3),Vector3(side*1.09,3.62,mid),dark)
		lamps.box(Vector3(0.15,0.035,length-0.4),Vector3(side*0.56,3.85,mid),Color("fff1cf"))
		for k in rows:
			var z := lerpf(first,last,float(k)/(rows-1))
			if k%2==0: mb.box(Vector3(0.13,1.06,0.15),Vector3(x,3.12,z-0.47),dark)
			if loco:
				mb.box(Vector3(0.05,1.24,0.15),Vector3(side*0.48,2.76,z),dark)
				continue
			mb.box(Vector3(0.82,0.29,0.34),Vector3(side*0.86,1.94,z),dark)
			for offset: float in [-0.23,0.23]:
				var sx := side*(0.86+offset)
				seats.append(Vector2(sx,z))
				mb.box(Vector3(0.44,0.13,0.54),Vector3(sx,2.18,z),fabric)
				mb.box(Vector3(0.44,0.86,0.12),Vector3(sx,2.62,z-0.27),fabric,Vector3(-0.09,0,0))
				mb.box(Vector3(0.35,0.18,0.15),Vector3(sx,2.99,z-0.30),cream)
			mb.box(Vector3(0.06,0.08,0.42),Vector3(side*0.42,2.39,z),dark)
		var end_z := hi if side>0 else lo
		for s: float in [-1,1]:
			mb.box(Vector3(1.05,2.15,0.09),Vector3(s*0.94,2.81,end_z),cream)
		if side==cab_side and open_cab:
			mb.box(Vector3(0.86,0.23,0.42),Vector3(0,1.88,end_z-side*0.18),dark)
		else:
			mb.box(Vector3(0.91,2.12,0.1),Vector3(0,2.81,end_z),dark)
			mb.box(Vector3(0.66,0.84,0.13),Vector3(0,3.08,end_z),Color("526b72"))
		var label := Label3D.new()
		label.text = "CAB" if side==cab_side else ("DSB   •   " if t.dk else "SJ   •   ")+str(i+1)
		label.position = Vector3(0,3.7,end_z-side*0.085)
		label.rotation.y = PI if side>0 else 0.0
		label.pixel_size = 0.004
		label.font_size = 42
		label.modulate = Color("ffc272")
		root.add_child(label)
	mb.commit(root)
	glass.commit(root,MeshBatch.glass_mat())
	var light := MeshBatch.vc_mat().duplicate() as StandardMaterial3D
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamps.commit(root,light)
	slide(0,0,0)

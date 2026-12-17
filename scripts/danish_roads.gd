extends "res://scripts/road_network.gd"
## Danish wayfinding. All distances and turns use the same graph as future navigation.
const NUMBERS := {"Øresundsbron":"E20", "E20":"E20", "E45":"E45", "E45 Syd":"E45",
	"E47":"E47", "Rute 9":"9", "Rute 11":"11", "Rute 15":"15"}
const CLASSES := {"main":"regional", "street":"local", "road":"access", "track":"gravel"}
var signs := []
var board_color := City.col(0x10478a)
var guard_obstacles := false
var _by_name := {}
var _boards := GeoBuilder.new()
var _shared := {}
var _signed := {}
var _plots := {}

func setup(land) -> void:
	build(land.roads,land.D.towns)
	for b in land.D.buildings:
		var cell := Vector2i((Vector2(b[1],b[2])/40).floor())
		if not _plots.has(cell): _plots[cell] = []
		_plots[cell].append(b)
	for i in chains:
		var r: Dictionary = roads[i]
		_by_name[r.name] = i
		r["route_number"] = NUMBERS.get(r.name,"")
		r["road_class"] = "trunk" if r.route_number.begins_with("E") else CLASSES[r.kind]
	# The E45 uses the E20 between the Fredericia and Kolding junctions.
	var trunk: PackedInt64Array = chains[_by_name["E20"]]
	var first := trunk.find(chains[_by_name["E45"]][0])
	var last := trunk.find(chains[_by_name["E45 Syd"]][0])
	if first >= 0:
		for i in range(first,last):
			_shared[Vector2i(mini(trunk[i],trunk[i+1]),maxi(trunk[i],trunk[i+1]))] = true
	# Local anchors only. Never route across an unbuilt border or a stretch of sea.
	gateways = {
		"DK-DE-E45":{"node":chains[_by_name["E45 Syd"]][-1],"mode":"road"},
		"DK-DE-E47":{"node":chains[_by_name["E47"]][-1],"mode":"port"},
		"DK-SE-E20":{"node":chains[_by_name["Øresundsbron"]][0],"mode":"road"}}
	var trip := route("København","Skagen")
	if trip.size() > 1:
		_guide(land,trip,"Skagen")
		trip.reverse()
		_guide(land,trip,"København")
	# Sign the other major approaches before their junctions too.
	for pair in [["Esbjerg","Skagen"],["Esbjerg","København"],["Rødby","København"],
			["Svendborg","København"],["Ribe","Skagen"],["Billund","København"],
			["Silkeborg","København"],["Viborg","Skagen"],["Stege","Rødby"],
			["København","Esbjerg"],["Esbjerg","Løkken"],["Hvide Sande","Aarhus"],
			["Rønne","Gudhjem"],["Gudhjem","Rønne"],["Helsingør","København"],
			["København","Helsingør"],["Roskilde","København"],["København","Roskilde"]]:
		_guide(land,route(pair[0],pair[1]),pair[1],false)
	# The bridge is a real road into Sweden; the southern road and ferry
	# approaches are signed only as far as their existing endpoints.
	_guide(land,graph.get_id_path(towns["København"],gateways["DK-SE-E20"].node),"Sverige")
	_guide(land,graph.get_id_path(towns["Kolding"],gateways["DK-DE-E45"].node),"Tyskland")
	_finish_boards(land.root,"DanishWayfinding")

func _finish_boards(parent: Node3D, mesh_name: String) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = mesh_name
	mesh.mesh = _boards.to_mesh()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = paint
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	_boards = null
	_plots.clear()
	_signed.clear()

func number(a: int,b: int) -> String:
	if _shared.has(Vector2i(mini(a,b),maxi(a,b))): return "E20/E45"
	return roads[road_id(a,b)].route_number

func _guide(land, path: PackedInt64Array, dest: String, primary := true) -> void:
	if path.size() < 2: return
	var dist := PackedFloat32Array([0])
	for i in range(1,path.size()):
		dist.append(dist[-1]+xy(path[i]).distance_to(xy(path[i-1])))
	var last := 0
	for i in range(1,path.size()-1):
		var before: Dictionary = roads[road_id(path[i-1],path[i])]
		var after: Dictionary = roads[road_id(path[i],path[i+1])]
		var main: bool = before.kind == "main"
		var branch := ""
		if main and primary:
			for other in graph.get_point_connections(path[i]):
				if other == path[i-1] or other == path[i+1]: continue
				var side: Dictionary = roads[road_id(path[i],other)]
				if side.kind != "main": continue
				match side.name:
					"E47": branch = "E47  Rødby"
					"Rute 9": branch = "9  Svendborg"
					"Egeskovvej": branch = "Egeskov"
					"Rute 15": branch = "15  Silkeborg"
					"Viborgvej": branch = "Viborg"
					"E20":
						if before.name == "E20" and after.name == "E45": branch = "E20  Esbjerg"
				if branch != "":
					var arm: PackedInt64Array = chains[road_id(path[i],other)]
					var k := arm.find(other)
					var step := 1 if k > arm.find(path[i]) else -1
					var far := arm[clampi(k+step*3,0,arm.size()-1)]
					branch = _arrow(xy(path[i])-xy(path[maxi(i-3,0)]),xy(far)-xy(path[i])) + "  " + branch
					break
		if before.name == after.name and branch == "": continue
		var span := dist[i]-dist[last]
		if primary or main:
			var ahead := minf(54 if main else 28,span*0.68)
			var incoming := xy(path[i])-xy(path[maxi(last,i-3)])
			var outgoing := xy(path[mini(path.size()-1,i+3)])-xy(path[i])
			var arrow := _arrow(incoming,outgoing)
			var ref := number(path[i],path[i+1])
			if after.name == "Vesterbrogade" and dest == "Skagen": ref = "E20"
			var line := arrow+"  "+(ref+"  " if ref != "" else "")+dest
			if branch != "" and primary: line += "\n"+branch
			var key := Vector2i(path[i-1],path[i])
			if span > 9 and not _signed.has(key):
				if _place(land,path,dist,dist[i]-ahead,last,i,line,dest):
					_signed[key] = true
		last = i
	# Repeat the destination along long stretches, including after the main turn.
	var next := 110.0
	var first_main := ""
	for i in range(1,path.size()-1):
		if dist[-1]-dist[i] < 130: continue
		var r: Dictionary = roads[road_id(path[i],path[i+1])]
		if r.kind != "main": continue
		if first_main.is_empty(): first_main = r.name
		if not primary and r.name != first_main: break
		if dist[i] < next: continue
		var ref := number(path[i],path[i+1])
		var line := (ref+"  " if ref != "" else "")+dest
		if _place(land,path,dist,dist[i],i,mini(i+8,path.size()-1),line,dest,true):
			next = dist[i]+650
			if not primary: break
		else: next = dist[i]+65

func _arrow(a: Vector2,b: Vector2) -> String:
	var angle := a.angle_to(b)
	if absf(angle) < 0.46: return "↑"
	return "→" if angle > 0 else "←"

# Check the board and a short sightline against the actual oriented house plots.
func _obstructed(pos: Vector2, d: Vector2, width: float) -> bool:
	var cell := Vector2i((pos/40).floor())
	var right := Vector2(-d.y,d.x)
	for x in range(cell.x-1,cell.x+2):
		for z in range(cell.y-1,cell.y+2):
			for b in _plots.get(Vector2i(x,z),[]):
				var u := Vector2(b[3],b[4])
				var v := Vector2(-u.y,u.x)
				var delta := Vector2(b[1],b[2])-pos+d*2.0
				if absf(delta.dot(u)) > b[5]*0.5+absf(right.dot(u))*width*0.5+absf(d.dot(u))*2: continue
				if absf(delta.dot(v)) > b[6]*0.5+absf(right.dot(v))*width*0.5+absf(d.dot(v))*2: continue
				return true
	return false

func _place(land,path: PackedInt64Array,dist: PackedFloat32Array,at: float,start: int,finish: int,line: String,dest: String,km := false) -> bool:
	for offset in [0,-5,5,-10,10,-16,16,-24,24]:
		var j := clampi(dist.bsearch(at+offset),start,finish-1)
		if not km and (dist[finish]-dist[j] < 6 or dist[j]-dist[start] < 3): continue
		var p := xy(path[j])
		var d := p.direction_to(xy(path[j+1]))
		var r: Dictionary = roads[road_id(path[j],path[j+1])]
		var right := Vector2(-d.y,d.x)
		var urban: bool = r.kind == "street"
		var width := 3.6 if urban else 5.8
		var pos: Vector2 = p+right*(r.w+width*0.5+0.65)
		if land._at_junction(pos,r): continue
		var y := graph.get_point_position(path[j]).y
		var base: float = land.ground(pos.x,pos.y)
		if guard_obstacles and land.col.hits(pos.x,pos.y,base+1.5,width*0.4): continue
		var high: bool = absf(base-y)>2.0 or land.bridge_y(pos.x,pos.y) > -90 or _obstructed(pos,d,width)
		if high and km: continue
		if high:
			pos = p
			if land._at_junction(p,r): continue
		var occupied := false
		for sign in signs:
			if pos.distance_to(sign.pos)<(160 if km else 20) and d.dot(sign.dir)>0.3:
				occupied = true
				break
		if occupied: continue
		if km: line += "  "+("%.1f" % ((dist[-1]-dist[j])/1000.0)).replace(".",",")+" km"
		signs.append({"pos":pos,"dir":d,"text":line,"dest":dest,"road":r.name,"advance":0 if km else dist[finish]-dist[j]})
		_board(land.root,pos,d,y if high else maxf(y,base),base,width,line,urban,r.w if high else 0.0)
		return true
	return false

func _board(parent: Node3D,p: Vector2,d: Vector2,y: float,base: float,width: float,line: String,urban: bool,span: float) -> void:
	var normal := Vector3(-d.x,0,-d.y)
	var right := Vector3.UP.cross(normal)
	var height := (0.83 if urban else 1.08)+(0.83 if line.contains("\n") else 0.0)
	var center := Vector3(p.x,y+(5.6 if span>0 else 2.25)+height/2,p.y)
	if span>0:
		# Anchor a gantry to the edges of the deck on elevated approaches.
		var a := right*(span+0.07)
		var b := Vector3.UP*0.095
		_boards.face([center-a-b,center+a-b,center+a+b,center-a+b],normal,City.col(0x89969a))
	for offset in [-0.31,0.31]:
		var q: Vector3 = center+right*(signf(offset)*span if span>0 else width*offset)
		if span>0: base = y+0.45
		_boards.box(q.x-0.045,base-0.45,q.z-0.045,q.x+0.045,q.y,q.z+0.045,City.col(0x89969a))
	for inset in [0.0,0.055]:
		var a: Vector3 = right*(width/2-inset)
		var b: Vector3 = Vector3.UP*(height/2-inset)
		var c: Vector3 = center+normal*inset*0.4
		_boards.face([c-a-b,c+a-b,c+a+b,c-a+b],normal,City.col(0xfafafa) if inset == 0 else board_color)
	var rows := line.split("\n")
	var directional := rows[0][0] in ["↑","←","→"]
	# The default font lacks the arrows. Batch solid arrowheads with the boards.
	if directional:
		for i in rows.size():
			var direction := Vector3.UP
			if rows[i][0] == "←": direction = -right
			if rows[i][0] == "→": direction = right
			var axis := direction.cross(normal)
			var origin := center+normal*0.052-right*(width/2-0.44)+Vector3.UP*(rows.size()-1-2*i)*0.4
			var tail := origin-direction*0.26
			var a := axis*0.065
			_boards.face([tail-a,tail+a,origin+a,origin-a],normal,Color.WHITE)
			_boards.face([origin-axis*0.23,origin+axis*0.23,origin+direction*0.27],normal,Color.WHITE)
			rows[i] = rows[i].substr(1).strip_edges()
	var label := Label3D.new()
	label.text = "\n".join(rows)
	label.font_size = 48
	label.outline_size = 3
	label.double_sided = false
	label.visibility_range_end = 180
	label.position = center+normal*0.065+right*(0.34 if directional else 0.0)
	label.rotation.y = atan2(normal.x,normal.z)
	var longest := 1
	for row in rows: longest = maxi(longest,ThemeDB.fallback_font.get_string_size(row,HORIZONTAL_ALIGNMENT_LEFT,-1,48).x)
	label.pixel_size = minf(0.013,(width-(1.04 if directional else 0.36))/longest)
	parent.add_child(label)

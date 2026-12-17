extends RefCounted
## Driving graph in world metres. Keep the sampled centre lines for route overlays.
## Junctions are shared vertices. A crossing above another road is not a turn.
var graph := AStar3D.new()
var roads: Array
var chains := {}
var towns := {}
var gateways := {}
var _owners := {}
var _points := {}
var _ends := {}

func _point(p: Vector2, h: float) -> int:
	var pos := Vector3(p.x, h, p.y)
	var key := Vector3i((pos * 100.0).round())
	if not _points.has(key):
		var id := graph.get_point_count()
		graph.add_point(id, pos)
		_points[key] = id
	return _points[key]

func xy(id: int) -> Vector2:
	var p := graph.get_point_position(id)
	return Vector2(p.x, p.z)

func road_id(a: int, b: int) -> int:
	return _owners[Vector2i(mini(a,b), maxi(a,b))]

func _cut(cuts: Dictionary, edge: Vector2i, t: float, id: int) -> void:
	if not cuts.has(edge): cuts[edge] = {}
	cuts[edge][t] = id

func _intersect(cuts: Dictionary, e: Vector2i, f: Vector2i) -> void:
	var r: Dictionary = roads[e.x]
	var s: Dictionary = roads[f.x]
	var a: Vector2 = r.pts[e.y]
	var b: Vector2 = r.pts[e.y+1]
	var c: Vector2 = s.pts[f.y]
	var d: Vector2 = s.pts[f.y+1]
	var p = Geometry2D.segment_intersects_segment(a,b,c,d)
	# Keep only the nearest projection of each terminal onto a through road.
	var terminal := -1
	if p == null:
		if e.y != 0 and e.y != r.pts.size()-2: return
		terminal = 0 if e.y == 0 else r.pts.size()-1
		p = Geometry2D.get_closest_point_to_segment(r.pts[terminal],c,d)
		if p == c or p == d or p.distance_to(r.pts[terminal]) > minf(s.w,1.5): return
	var t := clampf((p-a).dot(b-a)/maxf(0.00001,a.distance_squared_to(b)),0,1)
	var u := clampf((p-c).dot(d-c)/maxf(0.00001,c.distance_squared_to(d)),0,1)
	var h := lerpf(r.h[e.y],r.h[e.y+1],t)
	if absf(h-lerpf(s.h[f.y],s.h[f.y+1],u)) > 0.6: return
	if terminal >= 0:
		var key := Vector2i(e.x,terminal)
		var gap: float = p.distance_to(r.pts[terminal])
		if not _ends.has(key) or gap < _ends[key][0]:
			_ends[key] = [gap, f, u, p, h]
		return
	if e.y == 0 and t < 0.999: _ends[Vector2i(e.x,0)] = [0]
	if e.y == r.pts.size()-2 and t > 0.001: _ends[Vector2i(e.x,e.y+1)] = [0]
	var id := _point(p,h)
	_cut(cuts,e,t,id)
	_cut(cuts,f,u,id)

func build(lines: Array, places: Array) -> void:
	roads = lines
	var cells := {}
	var cuts := {}
	for i in roads.size():
		var r: Dictionary = roads[i]
		if r.kind in ["cycle","walk"]: continue
		var pts: PackedVector2Array = r.pts
		for k in pts.size()-1:
			var e := Vector2i(i,k)
			var low := Vector2i(((pts[k].min(pts[k+1])-Vector2.ONE*1.5)/10).floor())
			var high := Vector2i(((pts[k].max(pts[k+1])+Vector2.ONE*1.5)/10).floor())
			for x in range(low.x,high.x+1):
				for z in range(low.y,high.y+1):
					var key := Vector2i(x,z)
					if not cells.has(key): cells[key] = []
					for f: Vector2i in cells[key]:
						if f.x == i: continue
						_intersect(cuts,e,f)
						if f.y == 0 or f.y == roads[f.x].pts.size()-2:
							_intersect(cuts,f,e)
					cells[key].append(e)
	var snapped := {}
	for key in _ends:
		var end: Array = _ends[key]
		if end.size() == 1: continue
		var shared := _point(end[3],end[4])
		_cut(cuts,end[1],end[2],shared)
		snapped[key] = shared
	_ends.clear()
	for i in roads.size():
		var r: Dictionary = roads[i]
		if r.kind in ["cycle","walk"]: continue
		var chain := PackedInt64Array()
		for k in r.pts.size():
			var edge := Vector2i(i,k)
			chain.append(snapped[edge] if snapped.has(edge) else _point(r.pts[k],r.h[k]))
			if not cuts.has(edge): continue
			var keys: Array = cuts[edge].keys()
			keys.sort()
			for t in keys: chain.append(cuts[edge][t])
		# Trim tiny overhangs where the authored end extended just
		# beyond a crossing. They would appear as a second turn.
		if chain.size() > 2 and cuts.has(Vector2i(i,0)) and xy(chain[0]).distance_to(xy(chain[1])) < 1.5:
			chain.remove_at(0)
		if chain.size() > 2 and cuts.has(Vector2i(i,r.pts.size()-2)) and xy(chain[-1]).distance_to(xy(chain[-2])) < 1.5:
			chain.remove_at(chain.size()-1)
		var ids := PackedInt64Array()
		for id in chain:
			if not ids.is_empty():
				var prev := ids[-1]
				if prev == id: continue
				graph.connect_points(prev,id,not r.get("oneway",false))
				var key := Vector2i(mini(prev,id),maxi(prev,id))
				if not _owners.has(key): _owners[key] = i
			ids.append(id)
		chains[i] = ids
	# Trimming a short overhang can leave an unused point in AStar.
	# Exclude those from nearest-road queries once all junctions are connected.
	for id in graph.get_point_ids():
		if graph.get_point_connections(id).is_empty():
			graph.set_point_disabled(id)
	_points.clear()
	for t in places:
		var p := Vector2(t[1],t[2])
		var best := INF
		for i in chains:
			if roads[i].kind == "track": continue
			for id in chains[i]:
				var dist := p.distance_squared_to(xy(id))
				if dist < best and dist <= t[3]*t[3]:
					towns[t[0]] = id
					best = dist

func route(start: String, finish: String) -> PackedInt64Array:
	if not towns.has(start) or not towns.has(finish): return PackedInt64Array()
	return graph.get_id_path(towns[start],towns[finish])

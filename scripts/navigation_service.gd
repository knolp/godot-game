extends RefCounted
## Device-neutral, offline navigation over authored driving graphs (world metres).
## One service per navigation session; a phone can own one just as a dashboard does.
var networks := {}
var network: RefCounted
var region := ""
var destination := ""
var route_ids := PackedInt64Array()
var route_points := PackedVector2Array()
var position := Vector3.ZERO
var heading := 0.0
var remaining := 0.0
var status := "No road coverage"
var instruction := ""
var _timer := 0.0

func register_network(name: String, data: RefCounted) -> void:
	if data != null:
		networks[name] = data

func destinations() -> Array:
	if network == null: return []
	var names: Array = network.towns.keys()
	names.sort()
	return names

func set_destination(name: String) -> void:
	destination = name
	_recalculate()

func clear_route() -> void:
	destination = ""
	_recalculate()

func update(pos: Vector3, yaw: float, dt: float, force := false) -> void:
	position = pos
	heading = yaw
	_timer -= dt
	if _timer > 0 and not force: return
	_timer = 0.75
	var nearest := INF
	var chosen: RefCounted
	var chosen_name := ""
	for name in networks:
		var candidate: RefCounted = networks[name]
		var id: int = candidate.graph.get_closest_point(pos)
		if id < 0: continue
		var distance: float = candidate.graph.get_point_position(id).distance_to(pos)
		if distance < nearest and distance < 65.0:
			nearest = distance
			chosen = candidate
			chosen_name = name
	if chosen != network:
		network = chosen
		region = chosen_name
		_recalculate()
	elif not destination.is_empty():
		# Recompute periodically; the graph is cached, and A* follows its actual connections.
		_recalculate()

func _recalculate() -> void:
	route_ids.clear()
	route_points.clear()
	remaining = 0.0
	instruction = ""
	if network == null:
		status = "No road coverage"
		return
	if destination.is_empty():
		status = "Choose a destination"
		return
	if not network.towns.has(destination):
		status = "Destination outside covered network"
		return
	var start: int = network.graph.get_closest_point(position)
	if start < 0:
		status = "No road nearby"
		return
	var finish: int = network.towns[destination]
	route_ids = network.graph.get_id_path(start, finish)
	if route_ids.is_empty():
		status = "No connected driving route"
		return
	for id in route_ids: route_points.append(network.xy(id))
	if route_ids.size() <= 1:
		status = "Arrived near " + destination
		instruction = "Destination reached"
		return
	var cumulative := 0.0
	var current_road: int = network.road_id(route_ids[0], route_ids[1])
	var indicated := false
	for i in range(1, route_ids.size()):
		var road: int = network.road_id(route_ids[i-1], route_ids[i])
		if not indicated and road != current_road and i+1 < route_ids.size():
			var a := route_points[i-1] - route_points[maxi(0,i-4)]
			var b := route_points[mini(i+2,route_points.size()-1)] - route_points[i-1]
			var angle := a.angle_to(b)
			var turn := "Continue" if absf(angle) < 0.45 else ("Turn right" if angle > 0 else "Turn left")
			var name: String = network.roads[road].get("name","road")
			instruction = "%s onto %s · %s" % [turn,name,format_distance(cumulative)]
			indicated = true
		cumulative += route_points[i-1].distance_to(route_points[i])
	remaining = cumulative
	if not indicated:
		instruction = "Continue to " + destination
	status = "Navigating"

static func format_distance(metres: float) -> String:
	return "%.1f km" % (metres/1000.0) if metres >= 1000 else "%d m" % roundi(metres)

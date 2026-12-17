extends "res://scripts/road_network.gd"
## Continental road graph: combine only real, graded road centre lines. Denmark's local
## graph remains the source of its advance signs. The Øresund bridge shares its Swedish
## endpoint with Väg 9, so no artificial connector/ferry is needed.
var border_signs := []

func setup(south, denmark) -> void:
	var all_roads: Array = denmark.roads.duplicate()
	for original in south.roads:
		var road: Dictionary = original.duplicate()
		road["route_number"] = road.name if road.kind == "main" else ""
		road["road_class"] = {"main":"regional", "street":"local", "road":"access","track":"gravel"}.get(road.kind, "access")
		all_roads.append(road)
	var places: Array = denmark.D.towns.duplicate()
	# Named population centres, plus authored map locations (not arbitrary points in the sea).
	places.append_array([["Fyrisstad",-575.0,1512.0,200.0],["Ekeby",70.0,1000.0,160.0],
		["Österby",330.0,2990.0,150.0],["Västerhamn",-1380.0,2640.0,90.0],["Visby",2060.0,2080.0,200.0]])
	for p in south.places:
		places.append(p)
	build(all_roads, places)
	# Keep the already-authored future German E45 (road) and E47 (port) ends as
	# open-ended anchors, not fictitious paths. Additional countries can extend
	# this graph by contributing their actual road lines the same way.
	for gateway in denmark.network.gateways:
		var entry: Dictionary = denmark.network.gateways[gateway]
		var at: Vector3 = denmark.network.graph.get_point_position(entry.node)
		var node := graph.get_closest_point(at)
		if node >= 0 and graph.get_point_position(node).distance_to(at) < 0.1:
			gateways[gateway] = {"node":node,"mode":entry.mode}

	# Sign Swedish approaches from the actual route, using the same readable
	# sign builder as Denmark but the Swedish green regional-destination colour.
	if gateways.has("DK-SE-E20"):
		var signer := preload("res://scripts/danish_roads.gd").new()
		signer.graph = graph
		signer.roads = roads
		signer.chains = chains
		signer._owners = _owners
		signer.board_color = City.col(0x17603b)
		signer.guard_obstacles = true
		for town in ["Ekeby","Österby"]:
			if towns.has(town):
				var approach := graph.get_id_path(towns[town],gateways["DK-SE-E20"].node)
				signer._guide(south,approach,"Danmark")
		border_signs = signer.signs
		signer._finish_boards(south.root,"SwedishBorderWayfinding")

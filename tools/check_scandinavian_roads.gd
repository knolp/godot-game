extends SceneTree
## godot --headless --script res://tools/check_scandinavian_roads.gd
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var col := CityCollision.new()
	var sw := SouthLand.new(scene,col,null,"South")
	sw._base()
	sw._layout_roads()
	sw._carve_roads()
	City.south = sw
	var dk := DenmarkLand.new(scene,col,null,"Danmark")
	dk._base()
	dk._layout_roads()
	dk._carve_roads()
	dk.network = preload("res://scripts/danish_roads.gd").new()
	dk.network.setup(dk)
	var merged := preload("res://scripts/scandinavian_roads.gd").new()
	merged.setup(sw,dk)
	var fail := 0
	for pair in [["København","Västerhamn"],["København","Ekeby"],["København","Österby"],["København","Fyrisstad"],["Skagen","Västerhamn"]]:
		var there := merged.route(pair[0],pair[1])
		var back := merged.route(pair[1],pair[0])
		print(pair," -> ",there.size(),", back ",back.size())
		if there.is_empty() or back.is_empty(): fail += 1
	for pair in [["København","Visby"],["Västerhamn","Rønne"]]:
		if not merged.route(pair[0],pair[1]).is_empty(): fail += 1
	for name in ["DK-DE-E45","DK-DE-E47","DK-SE-E20"]:
		if not merged.gateways.has(name): fail += 1
		elif merged.graph.get_id_path(merged.towns["Västerhamn"],merged.gateways[name].node).is_empty(): fail += 1
	var signed_sweden := false
	var signed_germany := false
	for sign in dk.network.signs:
		if sign.dest == "Sverige": signed_sweden = true
		if sign.dest == "Tyskland": signed_germany = true
	print("Danish signs: Sverige ",signed_sweden,", Tyskland ",signed_germany)
	if not signed_sweden or not signed_germany: fail += 1
	var advance_signs := 0
	for sign in merged.border_signs:
		if sign.road == "E4" and sign.advance > 12 and sign.dest == "Danmark": advance_signs += 1
	print("Swedish border boards: ",merged.border_signs.size(),", E4 advance boards: ",advance_signs)
	if advance_signs < 2: fail += 1
	var bridge: Dictionary = dk._road_named("Øresundsbron")
	var road: Dictionary = sw._road_named("Väg 9")
	print("Border seam: ",bridge.pts[0]," vs ",road.pts[-1]," height ",bridge.h[0]," vs ",road.h[-1])
	if bridge.pts[0].distance_to(road.pts[-1])>0.01 or absf(bridge.h[0]-road.h[-1])>0.01: fail += 1
	var nav := preload("res://scripts/navigation_service.gd").new()
	nav.register_network("Scandinavia",merged)
	var spawn := Vector2(-2321.2,2563.8) # parking bay selected by main in the full-world build
	nav.update(Vector3(spawn.x,dk.ground(spawn.x,spawn.y),spawn.y),0,0,true)
	for dest in ["Skagen","Fyrisstad"]:
		nav.set_destination(dest)
		print("EV bay to ",dest,": ",nav.status,", ",nav.remaining," m")
		if nav.status != "Navigating" or nav.route_ids.is_empty(): fail += 1
	print("Failed checks: ",fail)
	quit(1 if fail else 0)

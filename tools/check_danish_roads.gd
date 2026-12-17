extends SceneTree
## godot --headless --script res://tools/check_danish_roads.gd
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		failures += 1

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var col := CityCollision.new()
	var land := DenmarkLand.new(scene,col,Archipelago.new(scene,col),"Danmark")
	land._base()
	land._layout_roads()
	land._carve_roads()
	var g := preload("res://scripts/danish_roads.gd").new()
	var start := Time.get_ticks_msec()
	g.setup(land)
	print("Graph and signs in ",Time.get_ticks_msec()-start," ms. ",g.signs.size()," boards.")
	var mainland := 0
	for t in land.D.towns:
		var town: String = t[0]
		if town == "Ærøskøbing":
			check(not g.towns.has(town),"No driveable road within Ærøskøbing yet")
			continue
		if town in ["Gudhjem","Svaneke","Rønne"]:
			check(g.route("København",town).is_empty(),"Road across water to "+town)
			check(not g.route("Rønne",town).is_empty(),"Missing Bornholm link to "+town)
			continue
		check(not g.route("København",town).is_empty(),"Unreachable "+town)
		check(not g.route(town,"København").is_empty(),"Cannot return from "+town)
		mainland += 1
	print(mainland," towns on the København network")
	for key in g.gateways:
		check(not g.graph.get_id_path(g.towns["København"],g.gateways[key].node).is_empty(),key)
	for expected in [
		["Højbro","←  Skagen"],["H.C. Andersens Boulevard","→  E20  Skagen"],
		["E20","→  E45  Skagen"],["E45","←  11  Skagen"],["Rute 11","→  Skagen"],
		["Skagen 2","←  11  København"],["Rute 11","→  E45  København"],
		["E45","←  E20  København"],["Vesterbrogade","←  København"],
		["H.C. Andersens Boulevard","→  København"],
		["E45","↑  E45  Skagen\n←  Viborg"],["E45","↑  E45  København\n→  Viborg"]]:
		var found := false
		for s in g.signs:
			if s.road == expected[0] and s.text.begins_with(expected[1]) and s.advance >= 12:
				found = true
		check(found,"Missing advance sign "+str(expected))
	for h in [0.0,5.0]:
		var test := preload("res://scripts/road_network.gd").new()
		test.build([{"kind":"main","w":3,"pts":PackedVector2Array([Vector2(-5,0),Vector2(5,0)]),"h":[0,0]},
			{"kind":"main","w":3,"pts":PackedVector2Array([Vector2(0,-5),Vector2(0,5)]),"h":[h,h]}],[])
		var crossing := test.graph.get_id_path(test.chains[0][0],test.chains[1][0])
		check(crossing.is_empty() == (h>0),"Grade separation")
	print("Road checks failed: ",failures)
	quit(1 if failures else 0)

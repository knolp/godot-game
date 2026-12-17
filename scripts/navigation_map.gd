extends Control
## A reusable in-game map renderer. No vehicle, phone, or camera dependency.
var navigation: RefCounted
var metres_per_pixel := 1.0
var base_map: Texture2D
var base_origin := Vector2.ZERO
var base_metres_per_pixel := 4.0
var map_size := Vector2(800, 360)
const ROAD := Color("bdc9ce")
const MAIN := Color("d3b88a")
const ROUTE := Color("227ad6")

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _project(p: Vector2) -> Vector2:
	var here := Vector2(navigation.position.x,navigation.position.z)
	return map_size*0.5+(p-here)/metres_per_pixel

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,map_size),Color("e9eeeb"))
	if navigation != null and base_map:
		var source_size := map_size*metres_per_pixel/base_metres_per_pixel
		var source_center := (Vector2(navigation.position.x,navigation.position.z)-base_origin)/base_metres_per_pixel
		draw_texture_rect_region(base_map,Rect2(Vector2.ZERO,map_size),Rect2(source_center-source_size*.5,source_size),Color(1,1,1,.65))
	if navigation == null or navigation.network == null:
		draw_rect(Rect2(164,125,472,50),Color("e9eeeb"))
		draw_string(ThemeDB.fallback_font,Vector2(185,158),"No mapped roads in this area",HORIZONTAL_ALIGNMENT_LEFT,-1,25,Color("3c5261"))
		return
	var bounds := Rect2(-Vector2.ONE*20,map_size+Vector2.ONE*40)
	for road in navigation.network.roads:
		if road.kind in ["cycle","walk"]: continue
		var main: bool = road.kind == "main"
		var points: PackedVector2Array = road.pts
		for i in range(1,points.size()):
			var a := _project(points[i-1])
			var b := _project(points[i])
			if not bounds.intersects(Rect2(a.min(b), (a-b).abs()+Vector2.ONE)): continue
			draw_line(a,b,MAIN if main else ROAD,5 if main else 2,true)
	var path: PackedVector2Array = navigation.route_points
	for i in range(1,path.size()):
		var a := _project(path[i-1])
		var b := _project(path[i])
		if bounds.intersects(Rect2(a.min(b),(a-b).abs()+Vector2.ONE)):
			draw_line(a,b,ROUTE,7,true)
	for name in navigation.network.towns:
		var p := _project(navigation.network.xy(navigation.network.towns[name]))
		if bounds.has_point(p):
			draw_circle(p,4,Color("536a75"))
			draw_string(ThemeDB.fallback_font,p+Vector2(7,-7),name,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("374c59"))
	var center := map_size*0.5
	var arrow := PackedVector2Array([Vector2(0,-14),Vector2(-10,10),Vector2(0,5),Vector2(10,10)])
	for i in arrow.size(): arrow[i] = center+arrow[i].rotated(PI-navigation.heading)
	draw_circle(center,17,Color.WHITE)
	draw_colored_polygon(arrow,ROUTE)
	draw_rect(Rect2(4,4,52,30),Color("e9eeeb"))
	draw_string(ThemeDB.fallback_font,Vector2(12,26),"N ↑",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("374c59"))
	draw_rect(Rect2(6,map_size.y-48,125,40),Color("e9eeeb"))
	draw_line(Vector2(15,map_size.y-18),Vector2(115,map_size.y-18),Color("374c59"),3)
	draw_string(ThemeDB.fallback_font,Vector2(15,map_size.y-25),"%d m" % (100*metres_per_pixel),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("374c59"))

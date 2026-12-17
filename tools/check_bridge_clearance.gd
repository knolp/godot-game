extends SceneTree
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		failures += 1

func run() -> void:
	var road := {"name":"Bridge","pts":PackedVector2Array([Vector2(-10,0),Vector2(10,0)]),"w":3.0,"h":[0.0,0.0]}
	var branch := {"name":"Branch","pts":PackedVector2Array([Vector2(0,0),Vector2(0,12)]),"w":2.0,"h":[0.0,0.0]}
	var roads := [road,branch]
	var cells := {0:[[0,0],[1,0]],-100000:[[0,0],[1,0]]}
	var a := Vector3(-8,0.12,3.35)
	var b := Vector3(8,0.12,3.35)
	var intervals := NorwayLand.barrier_spans_indexed(a,b,road,roads,cells,0.65)
	check(intervals.size()==2,"T junction must open on either side of the branch")
	if intervals.size()==2:
		check(a.lerp(b,intervals[0].y).x < -2.0 and a.lerp(b,intervals[1].x).x > 2.0,"Full branch width must remain clear")
	branch.h=[-5.0,-5.0]
	check(NorwayLand.barrier_spans_indexed(a,b,road,roads,cells,0.65)==[Vector2(0,1)],"Overpass must retain its guardrail")
	var scene := Node3D.new()
	root.add_child(scene)
	var col := CityCollision.new()
	var land := DenmarkLand.new(scene,col,Archipelago.new(scene,col),"Danmark")
	land._base()
	land._layout_roads()
	land._carve_roads()
	var openings := 0
	var retained := 0
	for run in land.bridge_runs:
		var r: Dictionary = land.roads[run[0]]
		for k in range(run[1],run[2]):
			var p: Vector2 = r.pts[k]
			var q: Vector2 = r.pts[k+1]
			var d := (q-p).normalized()
			var n := Vector2(-d.y,d.x)
			for e: float in [-1,1]:
				var pa: Vector2 = p+n*(r.w+0.35)*e
				var pb: Vector2 = q+n*(r.w+0.35)*e
				var ra := Vector3(pa.x,r.h[k]+0.105,pa.y)
				var rb := Vector3(pb.x,r.h[k+1]+0.105,pb.y)
				var safe := land.barrier_spans(ra,rb,r,0.65)
				if safe != [Vector2(0,1)]: openings += 1
				else: retained += 1
				for s: Vector2 in safe:
					check(not land.barrier_blocked(ra.lerp(rb,(s.x+s.y)*0.5),r,0.65),"Retained guardrail crosses a road")
	check(openings>0 and retained>0,"Real Danish roads must have both junction openings and retained rails")
	print("Danish bridge segments: ",openings," clipped, ",retained," retained; failures: ",failures)
	quit(1 if failures else 0)

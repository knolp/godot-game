class_name Hrafnsnes
extends RefCounted
## Hrafnsnes Experimental Flight Station: a small American research airfield on a bare headland
## east of Húsavík, on Iceland's north coast, where the XF-41 Nightjar is tested (xf41.gd). Found
## by survey() along the coast: the flattest dry strip clear of the towns, the roads, the rivers,
## with the coast road a few hundred metres off.
##
## One runway (02/20, 600 m, lit), a parallel taxiway, an apron; the prototype's big hangar with its
## doors half open, two maintenance hangars, the control tower, the communications hut with its
## mast, the radar dome, fuel tanks, the ground crew's vehicles, a fence round it all with a guarded
## gate, and an access road out to the coast road. Flags at the tower. Inside the hangar: the
## project's emblem across the back wall, work stands and tool carts round the aircraft, the break
## room in the corner with its coffee and its notice board, papers left about. Four documents to
## read (F), with a small mystery in them about test flight 7.
##
## Out over the bay, the training range: holographic targets that hang in the air (shoot them with
## the XF-41's training kit; they come back), and the Raven Run, a timed course of gates round the
## north. Most of it is one mesh (MeshBatch); the lights are unshaded, not lamps.

const C := Vector2(-4850.0, -4780.0)       # the runway's middle
const YAW := 2.88                          # along the runway
const SIDE := -1.0                         # which side of it the station is
const HL := 300.0
const HW := 15.0
const FAR := 2600.0

static var ry := NAN                       # the level everything stands on (set by grade())
static var road_path: Array = []           # [Vector2 points, heights]: the access road, gate to coast road

var L: IcelandLand
var col: CityCollision
var root: Node3D
var u3: Vector3
var n3: Vector3
var w3: Vector3
var s := 1.0                               # n3 in the batch's local z
var targets: Array = []
var gates: Array = []
var docs: Array = []                       # [Vector3, title, text, sig]
var spawn: Transform3D                     # the XF-41's place in the hangar
var bike_at := Vector2.INF
var _holo_mat: StandardMaterial3D
var _gate_mat: StandardMaterial3D
var _t := 0.0

static func u() -> Vector2: return Vector2(cos(YAW), sin(YAW))
static func n() -> Vector2:
	var uu := u()
	return Vector2(-uu.y, uu.x) * SIDE
## A point in the station's frame: a along the runway, b out towards the station, h up.
static func at(a: float, b: float) -> Vector2: return C + u() * a + n() * b

# ======================================================================= the ground
## Level the runway, the taxiway, the apron and the buildings' ground, easing back to the land
## round it; grade the access road out to the coast road. Before the terrain's mesh is made.
static func grade(Ld: IcelandLand) -> void:
	var uu := u()
	var nn := n()
	var y := 0.0
	var cnt := 0
	for k in range(-10, 11):
		var q := C + uu * HL * k / 10.0
		y += Ld.terrain(q.x, q.y); cnt += 1
	ry = maxf(y / cnt, 4.0)
	var a0 := -HL - 60.0
	var a1 := HL + 60.0
	var b0 := -45.0
	var b1 := 255.0
	var CS: float = Ld.CS
	for j in Ld.NZC + 1:
		var z: float = Ld.Z0 + j * CS
		if absf(z - C.y) > 700.0: continue
		for i in Ld.NXC + 1:
			var x: float = Ld.X0 + i * CS
			if absf(x - C.x) > 700.0: continue
			var d := Vector2(x, z) - C
			var a := d.dot(uu)
			var b := d.dot(nn)
			var out := maxf(maxf(a0 - a, a - a1), maxf(b0 - b, b - b1))
			var t := 1.0 - smoothstep(0.0, 70.0, out)
			if t <= 0.0: continue
			if t < 0.99 and not is_nan(Ld.road_y(x, z)): continue
			var nidx: int = j * (Ld.NXC + 1) + i
			Ld.H[nidx] = lerpf(Ld.H[nidx], ry - 0.08, t)
	# keep the scatter (rocks, sheep) off what's paved and built on; the grass stays round it
	for zone in [[-HL - 10.0, HL + 10.0, -22.0, 22.0], [-215.0, 215.0, 62.0, 78.0], [-125.0, 125.0, 75.0, 178.0], [-200.0, 235.0, 160.0, 228.0],
			[-208.0, -192.0, 15.0, 70.0], [-8.0, 8.0, 15.0, 70.0], [192.0, 208.0, 15.0, 70.0]]:
		var s0: float = zone[0]
		while s0 <= zone[1]:
			var bb: float = zone[2]
			while bb <= zone[3]:
				var q := C + uu * s0 + nn * bb
				Ld._stamp(q.x, q.y, 9.0, NorwayLand.M_CLEAR)
				bb += 10.0
			s0 += 10.0
	# the access road: from the gate out to the nearest point of a main road
	var gate := at(120.0, 262.0)
	var best := INF
	var bp := Vector2.ZERO
	var bh := 0.0
	for r in Ld.roads:
		if str(r.get("kind", "")) == "track": continue
		var pts: PackedVector2Array = r.pts
		for k in pts.size():
			var dd := pts[k].distance_to(gate)
			if dd < best: best = dd; bp = pts[k]; bh = float(r.h[k])
	road_path = []
	if best < 1500.0:
		var steps := maxi(2, int(best / 4.0))
		var pts := PackedVector2Array()
		var hs := PackedFloat32Array()
		for k in steps + 1:
			var f := float(k) / steps
			pts.append(gate.lerp(bp, f))
			hs.append(lerpf(ry, bh, smoothstep(0.0, 1.0, f)))
		road_path = [pts, hs]
		for k in pts.size():
			var p := pts[k]
			Ld._stamp(p.x, p.y, 7.0, NorwayLand.M_CLEAR)
			for jj in range(int((p.y - 14 - Ld.Z0) / CS), int((p.y + 14 - Ld.Z0) / CS) + 2):
				for ii in range(int((p.x - 14 - Ld.X0) / CS), int((p.x + 14 - Ld.X0) / CS) + 2):
					if jj < 0 or ii < 0 or jj > Ld.NZC or ii > Ld.NXC: continue
					var q := Vector2(Ld.X0 + ii * CS, Ld.Z0 + jj * CS)
					var e := q.distance_to(p)
					var t2 := 1.0 - smoothstep(5.0, 14.0, e)
					if t2 <= 0.0: continue
					var ni: int = jj * (Ld.NXC + 1) + ii
					Ld.H[ni] = lerpf(Ld.H[ni], hs[k] - 0.1, t2)
	print("  hrafnsnes: graded at %.1f m; the access road %.0f m to the coast road" % [ry, best])

# ======================================================================= building it
func build(Ld: IcelandLand, collision: CityCollision) -> void:
	L = Ld
	col = collision
	if is_nan(ry): return
	root = Node3D.new()
	root.name = "hrafnsnes"
	L.root.add_child(root)
	var uu := u()
	var nn := n()
	u3 = Vector3(uu.x, 0, uu.y)
	n3 = Vector3(nn.x, 0, nn.y)
	w3 = u3.cross(Vector3.UP)
	s = n3.dot(w3)
	var mb := MeshBatch.new()
	mb.xf = Transform3D(Basis(u3, Vector3.UP, w3), Vector3(C.x, ry, C.y))
	var lit := MeshBatch.new()
	lit.xf = mb.xf
	var gl := MeshBatch.new()
	gl.xf = mb.xf
	_runway(mb, lit)
	_hangar(mb, lit)
	_buildings(mb, lit, gl)
	_fence(mb)
	_road(mb)
	var stat := mb.commit(root, null, "hr_static")
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	var lights := lit.commit(root, lm, "hr_lights")
	var glass := gl.commit(root, MeshBatch.glass_mat(), "hr_glass")
	for g in [stat, lights, glass]: (g as GeometryInstance3D).visibility_range_end = FAR
	stat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_labels()
	_range()
	print("  hrafnsnes: built (%d parts), %d targets, %d gates, %d documents" % [mb.n, targets.size(), gates.size(), docs.size()])

## A box in the station's frame: a along, b across (towards the station), h up from the runway's level.
func _b(mb: MeshBatch, a: float, b: float, h: float, sa: float, sb: float, sh: float, c: Color, rot := 0.0) -> void:
	mb.box(Vector3(sa, sh, sb), Vector3(a, h + sh * 0.5, b * s), c, Vector3(0, rot, 0))

func w(a: float, b: float, h := 0.0) -> Vector3:
	var p := at(a, b)
	return Vector3(p.x, ry + h, p.y)

func _solid(a: float, b: float, sa: float, sb: float, hgt: float) -> void:
	# a building's footprint in collision circles (the frame's turned, the boxes wouldn't be)
	var r := minf(sa, sb) * 0.5
	var na := maxi(1, int(ceil(sa / (2.0 * r))))
	var nb := maxi(1, int(ceil(sb / (2.0 * r))))
	for i in na:
		for j in nb:
			var p := at(a - sa * 0.5 + (i + 0.5) * sa / na, b - sb * 0.5 + (j + 0.5) * sb / nb)
			col.add_circle(p.x, p.y, r * 1.05, ry - 1.0, ry + hgt)

func _wall(a0: float, b0: float, a1: float, b1: float, hgt: float) -> void:
	var p0 := Vector2(a0, b0)
	var p1 := Vector2(a1, b1)
	var k := maxi(1, int(p0.distance_to(p1) / 2.5))
	for i in k + 1:
		var q := p0.lerp(p1, float(i) / k)
		var p := at(q.x, q.y)
		col.add_circle(p.x, p.y, 0.9, ry - 1.0, ry + hgt)

# ---------------------------------------------------------------- runway, taxiway, apron, lights
func _runway(mb: MeshBatch, lit: MeshBatch) -> void:
	var asphalt := Color(0.2, 0.205, 0.21)
	var paint := Color(0.88, 0.88, 0.86)
	var yel := Color(0.92, 0.72, 0.12)
	_b(mb, 0, 0, -0.04, HL * 2.0, HW * 2.0, 0.12, asphalt)
	_b(mb, 0, 0, 0.0, HL * 2.0 + 4, HW * 2.0 + 4, 0.06, Color(0.32, 0.32, 0.31))   # the shoulders
	var a := -HL + 60.0
	while a < HL - 60.0:
		_b(mb, a + 6.0, 0, 0.081, 12.0, 0.6, 0.01, paint)
		a += 24.0
	for e: float in [-1.0, 1.0]:
		for k in 8:
			_b(mb, e * (HL - 14.0), -HW + 2.5 + k * (2.0 * HW - 5.0) / 7.0, 0.081, 18.0, 1.4, 0.01, paint)
		for sb: float in [-1.0, 1.0]:
			_b(mb, e * (HL - 70.0), sb * 6.0, 0.081, 22.0, 3.0, 0.01, paint)       # the aiming points
	for sb: float in [-1.0, 1.0]:
		_b(mb, 0, sb * (HW - 0.6), 0.081, HL * 2.0 - 8.0, 0.35, 0.01, paint)
	# the taxiway beside it, its links, the apron
	_b(mb, 0, 70, -0.04, 420, 13, 0.12, asphalt)
	_b(mb, 0, 70, 0.081, 410, 0.3, 0.01, yel)
	for ta: float in [-200.0, 0.0, 200.0]:
		_b(mb, ta, 42, -0.04, 13, 58, 0.12, asphalt)
		_b(mb, ta, 42, 0.081, 0.3, 54, 0.01, yel)
	_b(mb, 0, 125, -0.04, 250, 100, 0.12, Color(0.36, 0.36, 0.35))
	_b(mb, 0, 125, 0.081, 0.3, 96, 0.01, yel)
	for k in range(-5, 6):
		_b(mb, k * 22.0, 125, 0.081, 0.25, 30, 0.01, yel)
	# lights: white along the edges, green across the thresholds, red at the ends, the approach bars
	a = -HL
	while a <= HL:
		for sb: float in [-1.0, 1.0]:
			_b(lit, a, sb * (HW + 1.2), 0.0, 0.3, 0.3, 0.35, Color(1.6, 1.5, 1.2))
		a += 50.0
	for e: float in [-1.0, 1.0]:
		for k in 9:
			var bb := -HW + k * HW * 2.0 / 8.0
			_b(lit, e * (HL + 1.0), bb, 0.0, 0.3, 0.3, 0.3, Color(0.3, 1.6, 0.4))
			_b(lit, e * (HL + 3.0), bb, 0.0, 0.3, 0.3, 0.3, Color(1.6, 0.2, 0.15))
		for k in 6:
			var aa := e * (HL + 30.0 + k * 30.0)
			for j in 5:
				_b(lit, aa, -6.0 + j * 3.0, 0.4, 0.35, 0.35, 0.35, Color(1.6, 1.6, 1.4))
			_b(mb, aa, 0, 0, 0.2, 14.0, 0.4, Color(0.3, 0.3, 0.3))
	for ta: float in [-200.0, 200.0]:
		var bb := 20.0
		while bb < 120.0:
			_b(lit, ta + 7.5, bb, 0.0, 0.25, 0.25, 0.25, Color(0.2, 0.6, 1.8))
			_b(lit, ta - 7.5, bb, 0.0, 0.25, 0.25, 0.25, Color(0.2, 0.6, 1.8))
			bb += 15.0
	# the windsock on its mast by the runway's middle
	_b(mb, 40, -34, 0, 0.18, 0.18, 6.5, Color(0.85, 0.85, 0.82))
	for k in 5:
		_b(mb, 40 + 0.6 + k * 0.7, -34, 6.0 - k * 0.12, 0.7, 0.6 - k * 0.06, 0.6 - k * 0.06, Color(0.95, 0.45, 0.12) if k % 2 == 0 else Color(0.95, 0.95, 0.92))

# ---------------------------------------------------------------- the prototype's hangar
const HA := 0.0          # its middle, along
const HB := 196.0        # and out
const HWD := 46.0        # wide (along the runway)
const HDP := 36.0        # deep
const HHT := 14.0        # high
const JA := -13.5        # where the aircraft stands in it, along (in front of the open half of the doors)

func _hangar(mb: MeshBatch, lit: MeshBatch) -> void:
	var wall := Color(0.42, 0.44, 0.45)
	var roof := Color(0.3, 0.32, 0.33)
	var floor_c := Color(0.55, 0.56, 0.56)
	var bf := HB - HDP * 0.5        # the door side
	var bk := HB + HDP * 0.5
	_b(mb, HA, HB, -0.02, HWD, HDP, 0.12, floor_c)
	# back and ends, the roof (a shallow arch in five panels), the beams under it
	_b(mb, HA, bk, 0, HWD, 0.5, HHT, wall)
	for e: float in [-1.0, 1.0]:
		_b(mb, HA + e * HWD * 0.5, HB, 0, 0.5, HDP, HHT, wall)
		_wall(HA + e * HWD * 0.5, bf, HA + e * HWD * 0.5, bk, HHT)
	_wall(HA - HWD * 0.5, bk, HA + HWD * 0.5, bk, HHT)
	for k in 5:
		var t := (k - 2) / 2.0
		var hh := HHT + 1.6 * (1.0 - t * t)
		_b(mb, HA + t * HWD * 0.4, HB, hh, HWD / 5.0 + 0.4, HDP + 1.0, 0.4, roof)
	for k in 5:
		_b(mb, HA - HWD * 0.4 + k * HWD * 0.2, HB, HHT - 0.6, 0.4, HDP, 0.6, Color(0.25, 0.26, 0.27))
	# the door wall's top, and the two great doors, one rolled most of the way aside
	_b(mb, HA, bf, HHT - 2.5, HWD, 0.5, 2.5 + 1.6, wall)
	var dw := HWD * 0.5 - 0.5
	_b(mb, HA + HWD * 0.25 + 0.3, bf - 0.6, 0, dw, 0.4, HHT - 2.5, Color(0.36, 0.38, 0.4))
	_b(mb, HA + HWD * 0.25 - 6.5, bf - 1.2, 0, dw, 0.4, HHT - 2.5, Color(0.34, 0.36, 0.38))
	_wall(HA - 4.5, bf - 0.8, HA + HWD * 0.5, bf - 0.8, HHT)
	# ceiling lamps (unshaded panels) and the yellow lines to the aircraft's spot
	for i in 3:
		for j in 2:
			_b(lit, HA - 14.0 + i * 14.0, HB - 8.0 + j * 16.0, HHT - 0.75, 4.0, 0.8, 0.1, Color(1.5, 1.5, 1.4))
	_b(mb, JA, HB - 20.25, 0.097, 0.3, 52.5, 0.01, Color(0.92, 0.72, 0.12))
	_b(mb, JA, HB + 6, 0.098, 18, 0.3, 0.01, Color(0.92, 0.72, 0.12))
	# the project's emblem across the back wall: a dark shield, the bird in chevrons
	_b(mb, HA, bk - 0.4, 3.2, 13.0, 0.2, 8.8, Color(0.08, 0.09, 0.1))
	for k in 3:
		for side: float in [-1.0,1.0]:
			var end := Vector3(side*(5.2-k),10.85-k*1.14,(bk-0.64)*s)
			mb.bar(Vector3(0,8.94-k*0.94,(bk-0.64)*s),end,0.26,Color("53cfeb"))
	# Wheel chests, rolling platforms, stairs and the service bench.
	var steel := Color(0.55, 0.57, 0.6)
	# Fixed bays stay clear of the aircraft's full span down the yellow line.
	# Keep the tiny hardware out of the airfield's long-distance mesh.
	# Mark the tow lane, leaving a clear path between the platforms.
	for side: float in [-1.0,1.0]:
		_b(mb,JA+side*7.24,HB,0.094,0.095,35,0.008,Color("f7ce71"))
		for i in 12:
			_b(mb,JA+side*8.15,HB-12+i*1.3,0.094,1.45,0.33,0.008,Color("c39332"),0.45)
	var kit := MeshBatch.new()
	kit.xf = mb.xf
	var frame := Color("303e49")
	var red := Color("ba392c")
	var stripe := Color("e6ad3d")
	for i in 5:
		var b := HB - 15 + i*7.5
		for e: float in [-1.0,1.0]:
			var a := HA + e*22.48
			_b(mb,a,b,0,0.42,0.45,HHT,frame)
			_b(mb,a,b,0,0.46,0.48,1.4,stripe)
			mb.bar(Vector3(a,9.5,b*s),Vector3(a-e*4,13.4,b*s),0.24,frame)
		_b(mb,HA,b,13.0,45,0.32,0.4,frame)
		_b(mb,HA,b,11.86,45,0.18,0.18,frame)
		for j in 18:
			kit.bar(Vector3(-22.5+j*2.5,11.95+(j%2)*1.12,b*s),
				Vector3(-20+j*2.5,13.07-(j%2)*1.12,b*s),0.11,frame)
	for e: float in [-1.0,1.0]:
		_b(mb,e*22.7,HB,3.8,0.07,35,0.5,frame)
		_b(mb,e*22.7,HB,4.35,0.08,35,0.1,stripe)
		_b(mb,e*11.7,bk-0.31,3.8,21,0.08,0.5,frame)
		# Two rolling work platforms, with a chest underneath each one.
		var a := JA + e*8.15
		_b(mb,a,HB+2,1.48,1.18,3.2,0.14,stripe)
		_b(mb,a,HB+2,0.22,0.95,1.9,1.22,frame)
		_b(kit,a,HB+2,0.17,1.15,3.2,0.1,frame)
		for j in 5:
			_b(kit,a,HB+1.02,0.29+j*0.22,0.87,0.06,0.19,red)
			_b(kit,a,HB+0.97,0.42+j*0.22,0.58,0.05,0.028,steel)
		for r: float in [-1.0,1.0]:
			_b(kit,a+e*0.49,HB+2+r*1.48,0.16,0.06,0.06,2.38,stripe)
			_b(kit,a-e*0.49,HB+2+r*1.48,0.16,0.06,0.06,1.37,stripe)
			for k: float in [-1.0,1.0]:
				kit.cyl(0.11,0.085,Vector3(a+k*0.48,0.16,(HB+2+r*1.37)*s),frame,Vector3(0,0,PI/2),8)
		_b(kit,a+e*0.49,HB+2,2.5,0.06,3.02,0.06,stripe)
		_solid(a,HB+2,1.15,3.2,1.6)
		# Keep the existing test card within reach of its cart.
		var cart := JA + e*9.0
		_b(mb,cart,HB+12,0.12,1.2,0.6,0.78,red)
		_b(mb,cart,HB+12,0.9,1.25,0.65,0.05,frame)
		_b(kit,cart,HB+12,0.955,0.27,0.36,0.01,Color.WHITE,0.18)
		for j in 4:
			_b(kit,cart,HB+11.68,0.26+j*0.17,1.05,0.04,0.028,steel)
	# Mobile staircase parked in the adjacent bay, outside the taxi path.
	for i in 9:
		_b(mb,0,HB-7+i*0.31,0.21+i*0.24,1.14,0.34,0.07,steel)
	for e: float in [-1.0,1.0]:
		var a := e*0.56
		for h: float in [0.19,1.21]:
			mb.bar(Vector3(a,h,(HB-7)*s),Vector3(a,h+1.96,(HB-4.48)*s),0.065,stripe)
		_b(mb,a,HB-4.48,0,0.07,0.07,3.16,stripe)
		_b(mb,a,HB-7,0,0.07,0.07,1.22,stripe)
		_b(mb,a,HB-5.74,0.08,0.08,2.76,0.09,frame)
	_solid(0,HB-5.74,1.12,2.76,2.1)
	# A lit test bench and parts bins next to the break room.
	for j in 3:
		var a := 3.0+j*3.0
		_b(mb,a,HB+15,0,2.82,1.25,0.95,frame)
		_b(mb,a,HB+15,0.95,2.9,1.36,0.08,steel)
		_b(mb,a,HB+15.6,1,2.88,0.14,1.85,frame)
		_b(lit,a,HB+15.41,2.76,2.6,0.3,0.055,Color("d9f9ff"))
		_b(kit,a,HB+15.23,1.04,0.08,0.09,0.48,frame)
		_b(kit,a,HB+15.23,1.38,1.15,0.1,0.68,Color("111820"))
		_b(kit,a,HB+15.17,1.42,1.06,0.024,0.58,Color("32728d"))
		for i in 4:
			_b(kit,a-0.38,HB+15.15,1.86-i*0.087,0.21+0.073*i,0.02,0.02,Color("affeef"))
		for e: float in [-1.0,1.0]:
			_b(kit,a+e,HB+15,1.03,0.52,0.65,0.41,stripe if j==1 else red)
	_solid(6,HB+15,8.9,1.3,1)
	_b(mb,8,HB+9,0.12,3,1.6,0.79,frame)
	mb.cyl(0.73,3.4,Vector3(8,1.61,(HB+9)*s),steel,Vector3(0,0,PI/2),14)
	for i in 5:
		kit.cyl(0.76,0.12,Vector3(6.34+i*0.82,1.61,(HB+9)*s),frame,Vector3(0,0,PI/2),14)
	kit.commit(root,null,"shop_detail").visibility_range_end = 85.0
	# the break room, walled off in the back corner: a table, the coffee machine, a couch, the board
	var ra := HA + HWD * 0.5 - 6.0
	var rb := bk - 5.0
	for spec in [[ra - 5.5, rb, 0.2, 10.0], [ra, rb - 5.0, 11.0, 0.2]]:
		_b(mb, spec[0], spec[1], 0, spec[2], spec[3], 3.0, Color(0.78, 0.76, 0.7))
	_b(mb, ra - 5.5, rb - 2.0, 0, 0.25, 1.2, 2.1, Color(0.05, 0.05, 0.06))              # (its doorway, dark)
	_b(mb, ra, rb + 1.0, 0, 1.6, 0.9, 0.75, Color(0.55, 0.42, 0.28))
	_b(mb, ra + 3.5, rb + 3.6, 0, 1.0, 0.6, 1.0, Color(0.8, 0.8, 0.78))
	_b(mb, ra + 3.5, rb + 3.6, 1.0, 0.4, 0.4, 0.45, Color(0.15, 0.15, 0.16))           # the coffee machine
	_b(mb, ra - 3.0, rb + 3.5, 0, 2.2, 0.9, 0.45, Color(0.25, 0.3, 0.45))               # couch
	_b(mb, ra - 3.0, rb + 3.9, 0.45, 2.2, 0.25, 0.5, Color(0.25, 0.3, 0.45))
	_b(mb, ra + 4.8, rb - 1.0, 0, 0.7, 0.7, 1.8, Color(0.85, 0.85, 0.83))               # the fridge
	_b(mb, ra + 1.0, rb + 4.85, 1.2, 1.4, 0.05, 0.9, Color(0.6, 0.45, 0.3))             # the notice board
	for k in 4:
		_b(mb, ra + 0.6 + k * 0.28, rb + 4.8, 1.45 + (k % 2) * 0.25, 0.22, 0.02, 0.28, Color(0.95, 0.95, 0.9))
	for k in 3:
		_b(mb, ra - 0.4 + k * 0.35, rb + 1.0, 0.75, 0.08, 0.08, 0.1, Color(0.9, 0.9, 0.88))   # cups
	_b(mb, ra + 0.3, rb + 0.8, 0.75, 0.3, 0.22, 0.01, Color(0.96, 0.96, 0.93))           # papers
	_b(lit, ra, rb, 2.9, 2.0, 0.5, 0.05, Color(1.4, 1.35, 1.2))
	spawn = Transform3D(Basis(Vector3.UP, atan2(-n3.x, -n3.z)), w(JA, HB + 3.0, 0.0))
	docs.append([w(ra + 1.0, rb + 4.0, 1.2), "On the break room's board", "MAINTENANCE NOTICE\n\nTo whoever keeps leaving a bicycle at the far end of runway 20: it is a RUNWAY. The aircraft does not have a bell.\n\nAlso, the coffee machine is not broken. It is FOD-damaged. Somebody put a brass ring in the bean hopper. Again.\n\nAnd the ravens are not to be fed. They have learned the door code.", "— Sgt. M. Okafor, crew chief"])
	docs.append([w(JA + 9.0, HB + 12.0, 1.0), "A test card on the tool cart", "XF-41  ·  TEST CARD 7  ·  FLUTTER AND HANDLING\n\n1. Take-off rwy 20, climb to 3000 m over the bay.\n2. Roll doublets at 600, 900, 1100 km/h.\n3. Note: at 1100 km/h the radar painted an escort, off the left wingtip. Speed matched. No transponder. Size of a large bird.\n4. Chase plane saw nothing.\n5. On landing, intake inspection: three black feathers, one small brass ring.\n\nCard closed out, sign-off pending.", "test conductor's copy, coffee ring on it"])

# ---------------------------------------------------------------- the other buildings
func _buildings(mb: MeshBatch, lit: MeshBatch, gl: MeshBatch) -> void:
	var white := Color(0.86, 0.87, 0.86)
	var grey := Color(0.5, 0.52, 0.53)
	var dark := Color(0.18, 0.19, 0.2)
	# two maintenance hangars either side of the big one
	for e: float in [-1.0, 1.0]:
		var a := HA + e * 52.0
		_b(mb, a, 190, 0, 26, 22, 9.0, grey)
		_b(mb, a, 190, 9.0, 27, 23, 0.4, dark)
		_b(mb, a, 179.0 - 0.3, 0, 18, 0.3, 7.0, Color(0.34, 0.36, 0.38))
		_solid(a, 190, 26, 22, 9.5)
	# the control tower: a square shaft, the glass cab, the rail and the beacon
	var ta := 150.0
	var tb := 120.0
	_b(mb, ta, tb, 0, 6, 6, 15.0, white)
	_b(mb, ta, tb, 15.0, 8.5, 8.5, 0.4, dark)
	_b(mb, ta, tb, 15.4, 8.0, 8.0, 0.9, white)
	var tint := Color(0.5, 0.65, 0.75, 0.35)
	for e: float in [-1.0, 1.0]:
		_b(gl, ta, tb + e * 3.95, 16.3, 7.6, 0.05, 2.2, tint)
		_b(gl, ta + e * 3.95, tb, 16.3, 0.05, 7.6, 2.2, tint)
	for k in 4:
		var c2 := Vector2(cos(k * PI / 2 + PI / 4), sin(k * PI / 2 + PI / 4)) * 5.5
		_b(mb, ta + c2.x, tb + c2.y, 16.3, 0.2, 0.2, 2.2, dark)
	_b(mb, ta, tb, 18.5, 8.6, 8.6, 0.5, dark)
	_b(lit, ta, tb, 19.0, 0.6, 0.6, 0.6, Color(1.8, 0.3, 0.2))
	_solid(ta, tb, 6.5, 6.5, 19.0)
	docs.append([w(ta + 3.5, tb - 3.0, 1.0), "Tower log, pinned by the door", "HRAFNSNES TWR  ·  LOG\n\n0612  NIGHTJAR 1 airborne rwy 20, test card 7.\n0631  NIGHTJAR 1 reports company at 3000 m. TWR negative traffic.\n0632  Radar: one contact, very small, matching speed. Lost at the coast.\n0633  Pilot: 'It's looking at me.' Recording ends. (Recorder checked: fine.)\n0658  NIGHTJAR 1 landed. Pilot asked who builds boats in the Westfjords.\n\nNB: the ravens were on the dome all morning. All of them, facing the bay.", "duty controller, initials illegible"])
	# the communications hut and its mast; the radar dome on its drum
	_b(mb, 185, 170, 0, 16, 10, 4.0, white)
	_b(mb, 185, 170, 4.0, 16.5, 10.5, 0.3, dark)
	_b(mb, 195, 168, 0, 0.5, 0.5, 30.0, Color(0.8, 0.25, 0.2))
	for k in 6:
		_b(mb, 195, 168, 4.0 + k * 5.0, 1.6 - k * 0.15, 0.08, 0.08, grey)
	_b(lit, 195, 168, 30.0, 0.5, 0.5, 0.5, Color(1.8, 0.2, 0.15))
	_solid(185, 170, 16, 10, 4.5)
	docs.append([w(180, 164.5, 1.0), "A printout taped to the hut's door", "COMMS  ·  INTERCEPT 7-B  ·  UNCLASSIFIED PER NOTE\n\nCarrier at 27.4 MHz, 0631–0633. Not ours. Not Keflavík.\nModulation: a regular tap. Four taps, a pause.\nDecoded as text it reads, over and over:\n\n   S Ó L\n\nNo-one here speaks Icelandic. The station manager says it's a boat's name. The station manager also says not to write that in the log.", "Spc. R. Hale, radio"])
	var dome := Vector2(215, 205)
	_b(mb, dome.x, dome.y, 0, 9, 9, 5.0, white)
	for k in 7:
		var r := 7.0 * cos(asin(clampf(k / 7.0, 0, 0.999)))
		_b(mb, dome.x, dome.y, 5.0 + k * 1.0, r * 1.8, r * 1.8, 1.05, Color(0.93, 0.93, 0.92), k * 0.3)
	_solid(dome.x, dome.y, 9, 9, 12.0)
	# fuel tanks, berm round them
	for k in 3:
		var a := -175.0 + k * 12.0
		mb.cyl(4.2, 7.0, Vector3(a, 3.5, 178 * s), Color(0.82, 0.84, 0.82), Vector3.ZERO, 16)
		_solid(a, 178, 8.0, 8.0, 7.0)
	_b(mb, -163, 178, 0, 40, 16, 0.9, Color(0.4, 0.38, 0.33))
	# the flags by the tower: the Stars and Stripes, Iceland's
	for f in 2:
		var fa := ta - 12.0 - f * 5.0
		var fb := tb - 8.0
		_b(mb, fa, fb, 0, 0.15, 0.15, 11.0, Color(0.85, 0.85, 0.85))
		if f == 0:
			for k in 13:
				_b(mb, fa + 1.45, fb, 10.7 - k * 0.12, 2.6, 0.03, 0.12, Color(0.75, 0.1, 0.15) if k % 2 == 0 else Color(0.95, 0.95, 0.95))
			_b(mb, fa + 0.75, fb, 10.1, 1.1, 0.04, 0.85, Color(0.12, 0.16, 0.42))
		else:
			_b(mb, fa + 1.3, fb, 9.4, 2.4, 0.03, 1.7, Color(0.01, 0.32, 0.61))
			_b(mb, fa + 1.0, fb, 9.4, 0.45, 0.04, 1.7, Color(0.95, 0.95, 0.95))
			_b(mb, fa + 1.3, fb, 10.06, 2.4, 0.04, 0.38, Color(0.95, 0.95, 0.95))
			_b(mb, fa + 1.0, fb, 9.4, 0.22, 0.05, 1.7, Color(0.85, 0.15, 0.15))
			_b(mb, fa + 1.3, fb, 10.15, 2.4, 0.05, 0.2, Color(0.85, 0.15, 0.15))
	# the ground crew's vehicles on the apron: a tug, a fuel bowser, a pickup
	_b(mb, -40, 150, 0.3, 3.2, 2.0, 1.2, Color(0.92, 0.72, 0.12))
	_b(mb, -40.8, 150, 1.5, 1.0, 1.6, 0.9, Color(0.15, 0.15, 0.16))
	_b(mb, 40, 155, 0.4, 8.0, 2.4, 1.0, Color(0.35, 0.37, 0.32))
	mb.cyl(1.1, 5.5, Vector3(40.5, 2.4, 155 * s), Color(0.86, 0.86, 0.84), Vector3(0, 0, PI / 2), 12)
	_b(mb, 37.0, 155, 1.4, 1.8, 2.3, 1.4, Color(0.35, 0.37, 0.32))
	_b(mb, 70, 140, 0.35, 5.2, 2.0, 0.9, Color(0.12, 0.14, 0.18))
	_b(mb, 71, 140, 1.25, 2.4, 1.9, 0.8, Color(0.12, 0.14, 0.18))
	var service := MeshBatch.new()
	service.xf = mb.xf
	# Expansion joints and unevenly patched concrete on the hardstand.
	var seam := Color("44474a")
	for i in 24:
		_b(service,-115+i*10,125,0.082,0.048,100,0.002,seam)
	for j in 9:
		_b(service,0,85+j*10,0.082,250,0.047,0.002,seam)
	for patch in [Vector2(-80,160),Vector2(-70,160),Vector2(10,150),Vector2(90,140),Vector2(-30,100),Vector2(40,90)]:
		_b(service,patch.x,patch.y,0.082,9.92,9.92,0.002,Color("515353"))
	for side: float in [-1.0,1.0]:
		for i in 8:
			_b(service,JA+side*2.7,160+i*2.0,0.086,0.28,1.98,0.002,Color("525355"))

	for spec in [[-40,150,3.2,2.0],[40,155,8.0,2.4],[70,140,5.2,2.0]]:
		var a: float = spec[0]
		var b: float = spec[1]
		_solid(a,b,spec[2],spec[3],2.5)
		for side: float in [-1.0,1.0]:
			_b(mb,a,b+side*2.2,0.089,10,0.13,0.01,Color("cac6af"))
			for axle: float in [-1.0,1.0]:
				var wheel := Vector3(a+axle*spec[2]*0.32,0.48,(b+side*spec[3]*0.48)*s)
				service.cyl(0.41,0.26,wheel,Color("22252a"),Vector3(PI/2,0,0),10)
				service.cyl(0.21,0.28,wheel,grey,Vector3(PI/2,0,0),8)
	for i in 24:
		_b(service,-115+i*10,167,0.09,4,0.19,0.01,Color("c2b9a2"))
	for i in 3:
		_b(service,10+i*3,164,0.08,2.7,2.1,2.4,Color("556771"))
		for j in 8:
			_b(service,8.82+i*3+j*0.33,162.92,0.19,0.064,0.08,2.17,grey)
		_solid(10+i*3,164,2.7,2.1,2.4)
	service.commit(root,null,"service_detail").visibility_range_end = 190.0
	# the bicycle: at the far end of runway 20, by the approach lights, where it shouldn't be
	bike_at = at(-HL - 18.0, 9.0)

# ---------------------------------------------------------------- the fence and the gate
func _fence(mb: MeshBatch) -> void:
	var a0 := -HL - 45.0
	var a1 := HL + 45.0
	var b0 := -50.0
	var b1 := 250.0
	var post := Color(0.5, 0.52, 0.5)
	var wire := Color(0.62, 0.64, 0.62)
	var ga := 120.0
	for side in 4:
		var p0: Vector2 = [Vector2(a0, b0), Vector2(a1, b0), Vector2(a1, b1), Vector2(a0, b1)][side]
		var p1: Vector2 = [Vector2(a1, b0), Vector2(a1, b1), Vector2(a0, b1), Vector2(a0, b0)][side]
		var ln := p0.distance_to(p1)
		var k := int(ln / 8.0)
		for i in k + 1:
			var q := p0.lerp(p1, float(i) / k)
			if side == 2 and absf(q.x - ga) < 6.0: continue
			_b(mb, q.x, q.y, 0, 0.12, 0.12, 2.6, post)
		var dirv := (p1 - p0) / ln
		var mid := (p0 + p1) * 0.5
		var rot := atan2(dirv.y * s, dirv.x) * -1.0
		for hh: float in [0.6, 1.4, 2.2]:
			if side == 2:
				for piece in [[a0, ga - 6.0], [ga + 6.0, a1]]:
					_b(mb, (piece[0] + piece[1]) * 0.5, b1, hh, absf(piece[1] - piece[0]), 0.03, 0.03, wire)
			else:
				mb.box(Vector3(ln, 0.03, 0.03), Vector3(mid.x, hh, mid.y * s), wire, Vector3(0, rot, 0))
	# the checkpoint: a hut, the boom, the sign
	_b(mb, ga + 9.0, b1 - 4.0, 0, 3.2, 3.0, 2.8, Color(0.86, 0.87, 0.86))
	_b(mb, ga + 9.0, b1 - 4.0, 2.8, 3.6, 3.4, 0.25, Color(0.18, 0.19, 0.2))
	_b(mb, ga + 7.3, b1 - 4.0, 1.0, 0.05, 2.2, 1.2, Color(0.3, 0.4, 0.5))
	_b(mb, ga + 5.0, b1 + 1.0, 0, 0.4, 0.4, 1.1, Color(0.85, 0.85, 0.85))
	for k in 8:
		_b(mb, ga + 4.3 - k * 1.25, b1 + 1.0, 1.0, 1.25, 0.14, 0.14, Color(0.85, 0.12, 0.1) if k % 2 == 0 else Color(0.95, 0.95, 0.95))
	_solid(ga + 9.0, b1 - 4.0, 3.2, 3.0, 3.0)
	_b(mb, ga - 9.0, b1 + 3.0, 0, 0.15, 0.15, 2.6, post)
	_b(mb, ga - 5.0, b1 + 3.0, 0, 0.15, 0.15, 2.6, post)
	_b(mb, ga - 7.0, b1 + 3.0, 1.6, 5.2, 0.1, 1.6, Color(0.92, 0.92, 0.9))
	_b(mb, ga, b1 - 2.0, -0.04, 10.0, 16.0, 0.12, Color(0.2, 0.205, 0.21))

func _road(mb: MeshBatch) -> void:
	if road_path.is_empty(): return
	var pts: PackedVector2Array = road_path[0]
	var hs: PackedFloat32Array = road_path[1]
	var save := mb.xf
	mb.xf = Transform3D.IDENTITY
	for k in pts.size() - 1:
		var p0 := pts[k]
		var p1 := pts[k + 1]
		var a := Vector3(p0.x, hs[k] + 0.06, p0.y)
		var b := Vector3(p1.x, hs[k + 1] + 0.06, p1.y)
		var d := b - a
		mb.box(Vector3(7.0, 0.14, d.length() + 0.6), (a + b) * 0.5, Color(0.22, 0.225, 0.23), Vector3(-atan2(d.y, Vector2(d.x, d.z).length()), atan2(d.x, d.z), 0))
		if k % 6 < 3:
			mb.box(Vector3(0.18, 0.15, d.length() + 0.3), (a + b) * 0.5 + Vector3(0, 0.005, 0), Color(0.9, 0.9, 0.86), Vector3(-atan2(d.y, Vector2(d.x, d.z).length()), atan2(d.x, d.z), 0))
	mb.xf = save

## Signs and the runway's numbers.
func _labels() -> void:
	var rw := atan2(u3.x, u3.z)
	for spec in [[-HL + 40.0, "20", 0.0], [HL - 40.0, "02", PI]]:
		var l := Label3D.new()
		l.text = spec[1]
		l.font_size = 256
		l.pixel_size = 0.05
		l.modulate = Color(0.9, 0.9, 0.88)
		l.position = w(spec[0], 0, 0.1)
		l.rotation = Vector3(-PI / 2, rw + spec[2] + PI / 2, 0)
		l.double_sided = false
		l.visibility_range_end = 900.0
		root.add_child(l)
	var g := w(120.0 - 7.0, 253.06, 2.4)
	var sg := Label3D.new()
	sg.text = "HRAFNSNES EXPERIMENTAL FLIGHT STATION\nRESTRICTED AREA  ·  NO ENTRY\nU.S. AIR FORCE  ·  LANDHELGISGÆSLA ÍSLANDS"
	sg.font_size = 48
	sg.pixel_size = 0.012
	sg.modulate = Color(0.1, 0.12, 0.2)
	sg.position = g
	sg.rotation.y = atan2(n3.x, n3.z)
	sg.visibility_range_end = 200.0
	root.add_child(sg)
	var hs := Label3D.new()
	hs.text = "AIRCRAFT  ·  HANGAR 1  ·  AUTHORIZED PERSONNEL"
	hs.font_size = 64
	hs.pixel_size = 0.022
	hs.modulate = Color(0.85, 0.85, 0.82)
	hs.position = w(HA, HB - HDP * 0.5 - 0.35, HHT - 1.2)
	hs.rotation.y = atan2(-n3.x, -n3.z)
	hs.visibility_range_end = 400.0
	root.add_child(hs)
	var em := Label3D.new()
	em.text = "PROJECT NIGHTJAR\nXF-41"
	em.font_size = 96
	em.pixel_size = 0.011
	em.modulate = Color(0.55, 0.85, 0.95)
	em.position = w(HA, HB + HDP * 0.5 - 0.7, 5.2)
	em.rotation.y = atan2(-n3.x, -n3.z)
	em.visibility_range_end = 120.0
	root.add_child(em)
	var tl := Label3D.new()
	tl.text = "HRAFNSNES"
	tl.font_size = 64
	tl.pixel_size = 0.02
	tl.modulate = Color(0.15, 0.17, 0.2)
	tl.position = w(150.0, 120.0 - 3.05, 12.5)
	tl.rotation.y = atan2(-n3.x, -n3.z)
	tl.visibility_range_end = 400.0
	root.add_child(tl)

# ---------------------------------------------------------------- the range
func _range() -> void:
	_holo_mat = StandardMaterial3D.new()
	_holo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_holo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_holo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_holo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_holo_mat.albedo_color = Color(0.25, 0.85, 1.0, 0.55)
	_gate_mat = _holo_mat.duplicate()
	_gate_mat.albedo_color = Color(0.9, 0.45, 1.0, 0.5)
	# the targets hang over the bay, north of the station, at different heights
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var out := -n()
	for k in 10:
		var p := C + out * rng.randf_range(600.0, 2400.0) + u() * rng.randf_range(-1800.0, 1800.0)
		var h := maxf(City.WATER_Y, L.terrain(p.x, p.y)) + rng.randf_range(120.0, 650.0)
		var t := Node3D.new()
		t.position = Vector3(p.x, h, p.y)
		t.set_meta("down", 0.0)
		root.add_child(t)
		var core := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 3.2; sm.height = 6.4; sm.radial_segments = 4; sm.rings = 2      # (an octahedron's worth)
		core.mesh = sm
		core.material_override = _holo_mat
		t.add_child(core)
		for r in 2:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 6.5 + r * 2.5; tm.outer_radius = 6.9 + r * 2.5; tm.rings = 24; tm.ring_segments = 4
			ring.mesh = tm
			ring.material_override = _holo_mat
			ring.rotation = Vector3(PI / 2 * r, 0, 0.4)
			t.add_child(ring)
		for c in t.get_children():
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(c as GeometryInstance3D).visibility_range_end = 4000.0
		targets.append(t)
	# the Raven Run: out over the nearest towns and back, gates 200 m up
	var towns := []
	for tw in L.D.towns: towns.append([Vector2(tw[1], tw[2]).distance_to(C), tw[0], Vector2(tw[1], tw[2])])
	towns.sort_custom(func(a, b): return a[0] < b[0])
	var route := []
	for k in mini(5, towns.size()): route.append([towns[k][1], towns[k][2]])
	route.sort_custom(func(a, b): return (a[1] - C).angle() < (b[1] - C).angle())
	route.append(["Hrafnsnes", C + n() * -400.0])
	for r in route:
		var p: Vector2 = r[1]
		var g := Node3D.new()
		g.position = Vector3(p.x, maxf(City.WATER_Y, L.terrain(p.x, p.y)) + 200.0, p.y)
		g.set_meta("name", r[0])
		root.add_child(g)
		var tor := MeshInstance3D.new()
		var tm2 := TorusMesh.new()
		tm2.inner_radius = 38.0; tm2.outer_radius = 42.0; tm2.rings = 40; tm2.ring_segments = 4
		tor.mesh = tm2
		tor.material_override = _gate_mat
		tor.rotation.x = PI / 2
		tor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tor.visibility_range_end = 6000.0
		g.add_child(tor)
		gates.append(g)
	# each gate turned to face the way from the one before
	for k in gates.size():
		var prev: Vector3 = (gates[k - 1] as Node3D).position if k > 0 else Vector3(C.x, ry, C.y)
		var d: Vector3 = (gates[k] as Node3D).position - prev
		(gates[k] as Node3D).rotation.y = atan2(d.x, d.z)
		(gates[k] as Node3D).visible = false

func waypoints() -> Array:
	var wps := [["HRAFNSNES", C]]
	for g in gates:
		wps.append([str((g as Node3D).get_meta("name")).to_upper(), Vector2((g as Node3D).position.x, (g as Node3D).position.z)])
	return wps

func update(dt: float, xf: XF41) -> void:
	_t += dt
	for t in targets:
		var tn: Node3D = t
		if not tn.visible:
			var dn: float = tn.get_meta("down") - dt
			tn.set_meta("down", dn)
			if dn <= 0.0: tn.visible = true
			continue
		tn.rotation.y = _t * 0.8
		tn.position.y += sin(_t * 0.9 + tn.position.x) * dt * 0.8
	_holo_mat.albedo_color.a = 0.45 + 0.15 * sin(_t * 3.0)
	for k in gates.size():
		(gates[k] as Node3D).visible = xf != null and xf.mission_i >= 0 and k >= xf.mission_i

func nearby_doc(me: Vector3) -> int:
	for i in docs.size():
		if me.distance_to(docs[i][0]) < 2.4: return i
	return -1

## Tests: look along Iceland's north coast for a strip of level dry land for a runway, clear of the
## towns, roads, rivers and lakes, near the sea; print the best (how the station's place was chosen).
static func survey(Ld: IcelandLand) -> void:
	var res := []
	var z: float = Ld.Z0 + 120.0
	while z < -4250.0:
		var x: float = Ld.X0 + 300.0
		while x < Ld.X1 - 300.0:
			var c := Vector2(x, z)
			x += 50.0
			if Ld.sd(c.x, c.y) < 40.0 or Ld.sd(c.x, c.y) > 700.0: continue
			var far := true
			for t in Ld.D.towns:
				if c.distance_to(Vector2(t[1], t[2])) < float(t[3]) + 450.0: far = false
			if not far: continue
			for k in 12:
				var yaw := k * PI / 12.0
				var uu := Vector2(cos(yaw), sin(yaw))
				for side: float in [1.0, -1.0]:
					var nn := Vector2(-uu.y, uu.x) * side
					var hs := PackedFloat32Array()
					var ok := true
					for i in range(-6, 7):
						for e: float in [-25.0, 0.0, 25.0, 70.0, 120.0, 160.0]:
							if e > 40.0 and absi(i) > 3: continue
							var q := c + uu * HL * i / 6.0 + nn * e
							if Ld.sd(q.x, q.y) < 12.0 or not is_nan(Ld.road_y(q.x, q.y)) or not is_nan(Ld.river_at(q.x, q.y, 8.0)) or not Ld.lake_at(q.x, q.y).is_empty():
								ok = false; break
							hs.append(Ld.terrain(q.x, q.y))
						if not ok: break
					if not ok: continue
					var mean := 0.0
					for v in hs: mean += v
					mean /= hs.size()
					var vr := 0.0
					for v in hs: vr += (v - mean) * (v - mean)
					if mean > 2.0: res.append([sqrt(vr / hs.size()), c, yaw, side, mean])
		z += 50.0
	res.sort_custom(func(a, b): return a[0] < b[0])
	for r in res.slice(0, 10):
		print("hrafnsnes survey: (%.0f, %.0f) yaw %.2f side %d: %.1f m rough, %.0f m up" % [r[1].x, r[1].y, r[2], int(r[3]), r[0], r[4]])

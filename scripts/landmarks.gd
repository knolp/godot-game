class_name Landmarks
extends RefCounted
## Places worth the trip, spread over the mainland where it was empty:
##  - Ale stenar: a ship setting of 59 standing stones on the cliff top east of Österby.
##  - Brandtornet: a fire lookout tower on a forest hill above Stora Le, in Dalsland.
##  - Kopparbergs gruva: an abandoned copper mine, its open pit, a red headframe and mine houses.
##  - Ljungbymasten: a 220 m guyed TV mast in Småland, red lights blinking up its length at night.
##  - Hjortsberga borg: a castle ruin on a Småland hilltop.
##  - Jiekŋahotellet: an ice hotel by Isjön northeast of Kiruna, glowing at night.
##  - Lagaåsen (the esker) and the Dalsland lakes are part of the land itself.
##  - Northern lights in the night sky over the north.
## The regions keep these sites free of trees and houses (SITES), then this builds them.

## [name, centre, radius kept clear, map label, fast travel spot offset]
const SITES := [
	["Ale stenar", Vector2(540, 3022), 48.0, "Ale stenar"],
	["Brandtornet", Vector2(-800, 1080), 22.0, "Fire tower"],
	["Kopparbergs gruva", Vector2(-950, 560), 95.0, "Old copper mine"],
	["Ljungbymasten", Vector2(650, 1500), 40.0, "TV mast"],
	["Hjortsberga borg", Vector2(-1080, 1450), 45.0, "Castle ruin"],
	["Jiekŋahotellet", NorthLand.ICE_LAKE + Vector2(0,-232), 45.0, "Ice hotel"],
]

var root: Node3D
var col: CityCollision
var R := RandomNumberGenerator.new()
var g := GeoBuilder.new()
var places: Array = []           # [name, Vector2, label] for the map and the signs
var mast_lamps: Array = []       # unshaded materials that blink
var ice_mat: StandardMaterial3D
var aurora_mat: ShaderMaterial
var _t := 0.0

func _y(x: float, z: float) -> float: return City.ground_y(x, z)

func build(parent: Node3D, collision: CityCollision) -> void:
	R.seed = 4242
	col = collision
	root = Node3D.new()
	root.name = "Landmarks"
	parent.add_child(root)
	_ale_stenar(SITES[0][1])
	_fire_tower(SITES[1][1])
	_mine(SITES[2][1])
	_mast(SITES[3][1])
	_castle(SITES[4][1])
	var ice := GeoBuilder.new()
	_ice_hotel(SITES[5][1], ice)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	mi.material_override = mat
	root.add_child(mi)
	City.vis(mi, 2600.0)
	ice_mat = StandardMaterial3D.new()
	ice_mat.vertex_color_use_as_albedo = true
	ice_mat.roughness = 0.15
	ice_mat.metallic_specular = 0.9
	ice_mat.emission_enabled = true
	ice_mat.emission = Color(0.25, 0.55, 0.9)
	ice_mat.emission_energy_multiplier = 0.0
	var im := MeshInstance3D.new()
	im.mesh = ice.to_mesh()
	im.material_override = ice_mat
	root.add_child(im)
	City.vis(im, 2000.0)
	_aurora()
	for s in SITES: places.append([s[0], s[1], s[3]])
	_signs()

func _c(hex: int) -> Color: return City.col(hex)

# ---------- Ale stenar ----------
func _ale_stenar(c: Vector2) -> void:
	var L := 67.0
	var W := 19.0
	var n := 59
	for k in n:
		var a := TAU * k / n
		# a ship: pointed at both ends, the bow and stern stones the tallest
		var x := cos(a) * L / 2.0
		var z := signf(sin(a)) * pow(absf(sin(a)), 0.75) * W / 2.0
		var p := c + Vector2(x, z)
		var tangent := Vector2(-sin(a) * L, cos(a) * W).normalized()
		var end_k := absf(cos(a))
		var h := lerpf(1.3, 2.4, pow(end_k, 6.0)) + R.randf() * 0.5 + (0.9 if end_k > 0.995 else 0.0)
		var y := _y(p.x, p.y)
		Railway.obox(g, Vector3(p.x, y - 0.4, p.y), tangent, 0.45 + R.randf() * 0.2, 0.3 + R.randf() * 0.12, h + 0.4, _c(0x8a8478).lerp(_c(0x6e6a62), R.randf()))
		col.add_circle(p.x, p.y, 0.5, y - 1, y + h)

# ---------- fire lookout tower ----------
func _fire_tower(c: Vector2) -> void:
	var y := _y(c.x, c.y)
	var wood := _c(0x6a4a30)
	var hw := 2.2
	var top := 22.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			g.box(c.x + sx * hw - 0.15, y - 0.5, c.y + sz * hw - 0.15, c.x + sx * hw + 0.15, y + top, c.y + sz * hw + 0.15, wood)
			col.add_circle(c.x + sx * hw, c.y + sz * hw, 0.25, y - 1, y + top)
	var h := 3.0
	while h < top:
		g.box(c.x - hw, y + h, c.y - hw - 0.08, c.x + hw, y + h + 0.16, c.y - hw + 0.08, wood)
		g.box(c.x - hw, y + h, c.y + hw - 0.08, c.x + hw, y + h + 0.16, c.y + hw + 0.08, wood)
		g.box(c.x - hw - 0.08, y + h, c.y - hw, c.x - hw + 0.08, y + h + 0.16, c.y + hw, wood)
		g.box(c.x + hw - 0.08, y + h, c.y - hw, c.x + hw + 0.08, y + h + 0.16, c.y + hw, wood)
		# a flight of stairs zig-zagging up the inside
		var dir := 1.0 if int(h / 3.0) % 2 == 0 else -1.0
		for s in 10:
			var sx := -1.4 * dir + dir * s * 0.28
			g.box(c.x + sx - 0.14, y + h - 3.0 + s * 0.3, c.y - 0.5, c.x + sx + 0.14, y + h - 3.0 + s * 0.3 + 0.05, c.y + 0.5, wood)
		h += 3.0
	# the cabin on top: windows all round, a pyramid roof, a flag
	var cy := y + top
	g.box(c.x - 2.6, cy, c.y - 2.6, c.x + 2.6, cy + 0.9, c.y + 2.6, _c(0x8b2a1f))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			g.box(c.x + sx * 2.5 - 0.1, cy + 0.9, c.y + sz * 2.5 - 0.1, c.x + sx * 2.5 + 0.1, cy + 2.4, c.y + sz * 2.5 + 0.1, _c(0xe8e4dc))
	g.box(c.x - 2.45, cy + 0.9, c.y - 2.45, c.x + 2.45, cy + 2.4, c.y + 2.45, _c(0x2a3440))
	g.pyramid(c.x, c.y, 3.0, cy + 2.4, 1.6, _c(0x2b2d30))
	g.box(c.x - 0.04, cy + 4.0, c.y - 0.04, c.x + 0.04, cy + 6.5, c.y + 0.04, _c(0xe8e4dc))
	g.box(c.x + 0.04, cy + 5.6, c.y - 0.02, c.x + 1.5, cy + 6.4, c.y + 0.02, _c(0x1d4f9c))
	g.box(c.x + 0.5, cy + 5.6, c.y - 0.03, c.x + 0.75, cy + 6.4, c.y + 0.03, _c(0xf2c400))
	g.box(c.x + 0.04, cy + 5.9, c.y - 0.03, c.x + 1.5, cy + 6.1, c.y + 0.03, _c(0xf2c400))

# ---------- the copper mine ----------
func _mine(c: Vector2) -> void:
	var red := _c(0x8b2a1f)
	var white := _c(0xe8e4dc)
	var dark := _c(0x2b2d30)
	# the headframe on the pit's lip: a tall timber tower with the winding wheel
	var hf := c + Vector2(62, -10)
	var y := _y(hf.x, hf.y)
	g.box(hf.x - 3.0, y - 0.5, hf.y - 3.0, hf.x + 3.0, y + 14.0, hf.y + 3.0, red)
	g.gable(hf.x - 3.2, hf.y - 3.2, hf.x + 3.2, hf.y + 3.2, y + 14.0, 3.0, 0.4, dark, red, true)
	g.box(hf.x - 1.0, y + 17.0, hf.y - 3.4, hf.x + 1.0, y + 19.5, hf.y - 3.2, _c(0x3a3d40))
	var wheel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.6; tm.outer_radius = 1.8; tm.rings = 24; tm.ring_segments = 6
	wheel.mesh = tm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = City.hexc(0x2a2c30)
	wheel.material_override = wm
	wheel.position = Vector3(hf.x, y + 19.0, hf.y - 3.6)
	wheel.rotation.x = PI / 2
	root.add_child(wheel)
	for sx in [-1.0, 1.0]:
		g.box(hf.x + sx * 2.2 - 0.12, y + 14.0, hf.y - 3.7, hf.x + sx * 2.2 + 0.12, y + 19.4, hf.y - 3.5, _c(0x3a3d40))
	col.add_box(hf.x - 3.0, hf.y - 3.0, hf.x + 3.0, hf.y + 3.0, y - 1, y + 14)
	# the mine office and the engine house, Falu red with white trim
	for spec in [[c + Vector2(70, 25), 14.0, 7.0], [c + Vector2(48, 38), 9.0, 6.0]]:
		var p: Vector2 = spec[0]
		var w: float = spec[1]
		var d: float = spec[2]
		var py := _y(p.x, p.y)
		g.box(p.x - w / 2, py - 0.8, p.y - d / 2, p.x + w / 2, py + 4.2, p.y + d / 2, red)
		g.gable(p.x - w / 2, p.y - d / 2, p.x + w / 2, p.y + d / 2, py + 4.2, 2.6, 0.4, dark, red, true)
		var wx := p.x - w / 2 + 1.5
		while wx < p.x + w / 2 - 1.0:
			g.box(wx, py + 1.3, p.y + d / 2, wx + 0.9, py + 2.6, p.y + d / 2 + 0.05, _c(0x26303a))
			g.box(wx - 0.1, py + 1.2, p.y + d / 2 + 0.02, wx + 1.0, py + 1.3, p.y + d / 2 + 0.08, white)
			wx += 2.6
		col.add_box(p.x - w / 2, p.y - d / 2, p.x + w / 2, p.y + d / 2, py - 1, py + 6)
	# a rusty ore cart on a short bit of track at the edge
	var cp := c + Vector2(52, 0)
	var cy := _y(cp.x, cp.y)
	g.box(cp.x - 1.6, cy + 0.0, cp.y - 0.05, cp.x + 6.0, cy + 0.12, cp.y + 0.05, _c(0x5a4a40))
	g.box(cp.x - 1.6, cy + 0.0, cp.y + 0.95, cp.x + 6.0, cy + 0.12, cp.y + 1.05, _c(0x5a4a40))
	g.box(cp.x, cy + 0.3, cp.y - 0.1, cp.x + 1.6, cy + 1.4, cp.y + 1.1, _c(0x6a3a22))
	# a fence round the pit, with a warning sign
	var k := 0
	var a := 0.0
	while a < TAU:
		var q := c + Vector2(cos(a), sin(a)) * 50.0
		var qy := _y(q.x, q.y)
		g.box(q.x - 0.06, qy - 0.2, q.y - 0.06, q.x + 0.06, qy + 1.1, q.y + 0.06, _c(0x7a6a50))
		var q2 := c + Vector2(cos(a + 0.12), sin(a + 0.12)) * 50.0
		var steps := 4
		for s in steps:
			var r0 := q.lerp(q2, float(s) / steps)
			var r1 := q.lerp(q2, float(s + 1) / steps)
			Railway.obox(g, Vector3((r0.x + r1.x) / 2, _y((r0.x + r1.x) / 2, (r0.y + r1.y) / 2) + 0.75, (r0.y + r1.y) / 2), (r1 - r0).normalized(), r0.distance_to(r1) / 2, 0.03, 0.08, _c(0x7a6a50))
		a += 0.12
		k += 1

# ---------- the TV mast ----------
func _mast(c: Vector2) -> void:
	var y := _y(c.x, c.y)
	var H := 220.0
	var red := _c(0xd02a20)
	var white := _c(0xf0f0ec)
	var hw := 0.9
	var lvl := 0.0
	var band := 0
	while lvl < H:
		var colr := red if int(lvl / 22.0) % 2 == 0 else white
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				g.box(c.x + sx * hw - 0.08, y + lvl, c.y + sz * hw - 0.08, c.x + sx * hw + 0.08, y + lvl + 5.6, c.y + sz * hw + 0.08, colr)
		g.box(c.x - hw, y + lvl + 5.5, c.y - hw, c.x + hw, y + lvl + 5.7, c.y + hw, colr)
		lvl += 5.6
		band += 1
	g.box(c.x - 0.25, y + H, c.y - 0.25, c.x + 0.25, y + H + 12.0, c.y + 0.25, white)    # the antenna on top
	col.add_box(c.x - hw, c.y - hw, c.x + hw, c.y + hw, y - 1, y + H)
	# guy wires out to three anchors
	for gi in 3:
		var ang := TAU * gi / 3.0 + 0.3
		var anc := c + Vector2(cos(ang), sin(ang)) * 110.0
		var ay := _y(anc.x, anc.y)
		g.box(anc.x - 1.2, ay - 0.5, anc.y - 1.2, anc.x + 1.2, ay + 0.8, anc.y + 1.2, _c(0x9a968e))
		for top in [70.0, 140.0, 205.0]:
			var a := Vector3(c.x, y + top, c.y)
			var b := Vector3(anc.x, ay + 0.8, anc.y)
			var side := (b - a).cross(Vector3.UP).normalized() * 0.03
			g.face([a - side, b - side, b + side, a + side], (b - a).cross(side).normalized(), _c(0x3a3d40))
			g.face([a + side, b + side, b - side, a - side], -(b - a).cross(side).normalized(), _c(0x3a3d40))
	# red obstruction lights every 50 m and on the top
	for lh in [55.0, 110.0, 165.0, H + 12.0]:
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(0.3, 0.05, 0.04)
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5; sm.height = 1.0; sm.radial_segments = 8; sm.rings = 4
		s.mesh = sm
		s.material_override = lm
		s.position = Vector3(c.x, y + lh + 0.4, c.y)
		root.add_child(s)
		mast_lamps.append(lm)
	# the equipment hut
	g.box(c.x + 4.0, y - 0.5, c.y - 3.0, c.x + 10.0, y + 3.0, c.y + 3.0, _c(0x9a968e))
	col.add_box(c.x + 4.0, c.y - 3.0, c.x + 10.0, c.y + 3.0, y - 1, y + 3)

# ---------- castle ruin ----------
func _castle(c: Vector2) -> void:
	var stone := _c(0x8a857c)
	var stone2 := _c(0x76716a)
	var hw := 24.0
	var y0 := _y(c.x, c.y)
	# curtain walls, broken down to different heights, a gap for the gate on the south side
	for side in 4:
		var n := 12
		for k in n:
			var t0 := -hw + 2.0 * hw * k / n
			var t1 := -hw + 2.0 * hw * (k + 1) / n
			if side == 2 and k in [5, 6]: continue
			var h := 7.0 * (0.35 + 0.65 * absf(sin(k * 1.7 + side * 2.3))) + R.randf() * 1.5
			var x0 := 0.0; var x1 := 0.0; var z0 := 0.0; var z1 := 0.0
			match side:
				0: x0 = t0; x1 = t1; z0 = -hw - 0.9; z1 = -hw + 0.9
				1: x0 = hw - 0.9; x1 = hw + 0.9; z0 = t0; z1 = t1
				2: x0 = t0; x1 = t1; z0 = hw - 0.9; z1 = hw + 0.9
				3: x0 = -hw - 0.9; x1 = -hw + 0.9; z0 = t0; z1 = t1
			var my := _y(c.x + (x0 + x1) / 2, c.y + (z0 + z1) / 2)
			g.box(c.x + x0, my - 1.5, c.y + z0, c.x + x1, my + h, c.y + z1, stone if k % 2 == 0 else stone2)
			col.add_box(c.x + x0, c.y + z0, c.x + x1, c.y + z1, my - 1, my + h)
	# corner towers, round-ish, one still tall
	for ci in 4:
		var q := c + Vector2(-hw if ci % 2 == 0 else hw, -hw if ci < 2 else hw)
		var qy := _y(q.x, q.y)
		var th := 16.0 if ci == 1 else 6.0 + R.randf() * 4.0
		for seg in 8:
			var a := TAU * seg / 8.0
			var p := q + Vector2(cos(a), sin(a)) * 3.6
			Railway.obox(g, Vector3(p.x, qy - 1.5, p.y), Vector2(-sin(a), cos(a)), 1.5, 0.8, th + 1.5 - (seg % 3) * 1.4, stone)
		col.add_circle(q.x, q.y, 4.2, qy - 1, qy + th)
	# the keep's stump in the middle, and fallen blocks
	g.box(c.x - 6, y0 - 1.5, c.y - 5, c.x + 6, y0 + 4.5, c.y + 5, stone2)
	col.add_box(c.x - 6, c.y - 5, c.x + 6, c.y + 5, y0 - 1, y0 + 4.5)
	for k in 14:
		var p := c + Vector2(R.randf() * 2 - 1, R.randf() * 2 - 1) * hw * 1.2
		var py := _y(p.x, p.y)
		var s := 0.5 + R.randf() * 0.7
		g.box(p.x - s, py - 0.3, p.y - s * 0.7, p.x + s, py + s, p.y + s * 0.7, stone)

# ---------- ice hotel ----------
func _ice_hotel(c: Vector2, ice: GeoBuilder) -> void:
	var y := _y(c.x, c.y)
	var blue := _c(0xbfe0f4)
	var deep := _c(0x8cc4ea)
	# three long vaulted halls of ice blocks, side by side, and an entrance hall across their ends
	for hall in 3:
		var hx := c.x - 14.0 + hall * 14.0
		var z0 := c.y - 18.0
		var z1 := c.y + 14.0
		var segs := 8
		for s in segs:
			var a0 := PI * s / segs
			var a1 := PI * (s + 1) / segs
			var p0 := Vector2(hx - 5.0 * cos(a0), y + 5.5 * sin(a0))
			var p1 := Vector2(hx - 5.0 * cos(a1), y + 5.5 * sin(a1))
			var out := Vector3((p0.x + p1.x) / 2 - hx, ((p0.y + p1.y) / 2 - y) * 0.9, 0).normalized()
			ice.face([Vector3(p0.x, p0.y, z0), Vector3(p0.x, p0.y, z1), Vector3(p1.x, p1.y, z1), Vector3(p1.x, p1.y, z0)], out, blue if s % 2 == 0 else deep)
		# block joints: ribs every 2 m
		var z := z0
		while z <= z1:
			for s in segs:
				var a0 := PI * s / segs
				var a1 := PI * (s + 1) / segs
				var q0 := Vector3(hx - 5.08 * cos(a0), y + 5.58 * sin(a0), z)
				var q1 := Vector3(hx - 5.08 * cos(a1), y + 5.58 * sin(a1), z)
				ice.face([q0 - Vector3(0, 0, 0.12), q1 - Vector3(0, 0, 0.12), q1 + Vector3(0, 0, 0.12), q0 + Vector3(0, 0, 0.12)], (q0 + q1) / 2 - Vector3(hx, y, z), _c(0xe6f4fc))
			z += 2.0
		# end walls with a door in the front one
		for ez in [z0, z1]:
			for s in segs:
				var a0 := PI * s / segs
				var a1 := PI * (s + 1) / segs
				ice.face([Vector3(hx, y, ez), Vector3(hx - 5.0 * cos(a0), y + 5.5 * sin(a0), ez), Vector3(hx - 5.0 * cos(a1), y + 5.5 * sin(a1), ez)], Vector3(0, 0, -1 if ez == z0 else 1), deep)
		ice.box(hx - 0.9, y, z1 + 0.01, hx + 0.9, y + 2.3, z1 + 0.08, _c(0x2a4a6a))
		col.add_box(hx - 5.0, z0, hx + 5.0, z1, y - 1, y + 5.5)
	# ice sculptures out front: a reindeer of blocks and a pair of pillars with an ice lantern
	var sp := c + Vector2(0, 22)
	var sy := _y(sp.x, sp.y)
	ice.box(sp.x - 1.4, sy, sp.y - 0.4, sp.x + 1.4, sy + 1.6, sp.y + 0.4, blue)
	ice.box(sp.x + 1.0, sy + 1.6, sp.y - 0.3, sp.x + 1.6, sy + 2.6, sp.y + 0.3, blue)
	for lx in [-0.9, 0.9]:
		ice.box(sp.x + lx - 0.15, sy + 1.6, sp.y - 0.15, sp.x + lx + 0.15, sy - 0.1, sp.y + 0.15, deep)
	for px in [-8.0, 8.0]:
		ice.box(sp.x + px - 0.6, sy, sp.y - 0.6, sp.x + px + 0.6, sy + 3.2, sp.y + 0.6, deep)
		col.add_circle(sp.x + px, sp.y, 0.8, sy - 1, sy + 3.2)

# ---------- northern lights ----------
func _aurora() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float strength = 0.0;
float h(float x) { return fract(sin(x * 127.1) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(h(i), h(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void vertex() {
	VERTEX.z += sin(VERTEX.x * 0.0012 + TIME * 0.05) * 260.0 + sin(VERTEX.x * 0.0031 - TIME * 0.08) * 90.0;
}
void fragment() {
	float x = UV.x * 60.0;
	float rays = n1(x * 3.0 + TIME * 0.6) * 0.6 + n1(x * 11.0 - TIME * 1.3) * 0.4;
	float band = n1(x * 0.4 + TIME * 0.05);
	float v = UV.y;
	float a = smoothstep(0.0, 0.12, v) * pow(1.0 - v, 1.6) * rays * (0.4 + 0.8 * band);
	vec3 c = mix(vec3(0.1, 1.0, 0.45), vec3(0.75, 0.2, 0.9), smoothstep(0.45, 1.0, v));
	ALBEDO = c * a * strength * 1.6;
	ALPHA = 1.0;
}
"""
	aurora_mat = ShaderMaterial.new()
	aurora_mat.shader = sh
	for band in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 80
		var x0 := -4200.0
		var x1 := 5600.0
		var z := -7360.0 - band * 500.0
		var y0 := 500.0 + band * 120.0
		var y1 := 1300.0 + band * 200.0
		for k in n:
			var xa := lerpf(x0, x1, float(k) / n)
			var xb := lerpf(x0, x1, float(k + 1) / n)
			var ua := float(k) / n + band * 0.37
			var ub := float(k + 1) / n + band * 0.37
			st.set_uv(Vector2(ua, 0)); st.add_vertex(Vector3(xa, y0, z))
			st.set_uv(Vector2(ub, 0)); st.add_vertex(Vector3(xb, y0, z))
			st.set_uv(Vector2(ub, 1)); st.add_vertex(Vector3(xb, y1, z))
			st.set_uv(Vector2(ua, 0)); st.add_vertex(Vector3(xa, y0, z))
			st.set_uv(Vector2(ub, 1)); st.add_vertex(Vector3(xb, y1, z))
			st.set_uv(Vector2(ua, 1)); st.add_vertex(Vector3(xa, y1, z))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = aurora_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2000.0
		root.add_child(mi)

## Name boards at each site.
func _signs() -> void:
	for s in SITES:
		var c: Vector2 = s[1]
		var p := c + Vector2(0, float(s[2]) + 6.0)
		var y := _y(p.x, p.y)
		var l := Label3D.new()
		l.text = s[0]
		l.font_size = 64
		l.pixel_size = 0.014
		l.outline_size = 10
		l.modulate = Color(0.95, 0.95, 0.9)
		l.outline_modulate = Color(0.12, 0.2, 0.35)
		l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		l.position = Vector3(p.x, y + 2.4, p.y)
		root.add_child(l)
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 2.0, 0.12)
		post.mesh = bm
		post.position = Vector3(p.x, y + 1.0, p.y)
		root.add_child(post)

## Night glow and blinking (night: 0 day .. 1 night).
func animate(dt: float, night: float) -> void:
	_t += dt
	var on := fmod(_t, 1.6) < 0.6
	for m in mast_lamps:
		(m as StandardMaterial3D).albedo_color = Color(1.0, 0.1, 0.05) if on else Color(0.3, 0.05, 0.04)
	ice_mat.emission_energy_multiplier = night * 0.8
	aurora_mat.set_shader_parameter("strength", smoothstep(0.75, 1.0, night))

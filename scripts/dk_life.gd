class_name DkLife
extends RefCounted
## Boats going about Denmark's waters: the low glass-roofed canal tours round Nyhavn and
## Christianshavn, the yellow harbour bus, sailing boats out on the Sound and among the South Funen
## islands, a speedboat, and the ferries (Svendborg to Ærø, Esbjerg to Fanø, and the big one out to
## Bornholm). Each follows its route, back and forth or round and round, bobbing a little; they are
## children of Denmark's root, so they travel with the map when the planet moves it.

var boats: Array = []       # {node, pts, cum, len, s, v, dir, loop}
var root: Node3D
var _mats := {}

func setup(dk) -> void:
	root = Node3D.new()
	root.name = "Både"
	dk.root.add_child(root)
	for b in dk.D.boats:
		var pts := PackedVector2Array()
		for q in b[2]: pts.append(Vector2(q[0], q[1]))
		_add(b[0], pts, not b[1])
	_add("ferry_small", PackedVector2Array([Vector2(-4605, 3505), Vector2(-4690, 3540), Vector2(-4735, 3640), Vector2(-4770, 3760), Vector2(-4778, 3792)]), false)
	_add("ferry_small", PackedVector2Array([Vector2(-7040, 3725), Vector2(-7130, 3770), Vector2(-7230, 3840)]), false)
	_add("ferry", PackedVector2Array([Vector2(-2440, 3095), Vector2(-2250, 3330), Vector2(-2100, 3460), Vector2(-1500, 3560), Vector2(-700, 3800),
		Vector2(0, 4080), Vector2(300, 4230), Vector2(445, 4295)]), false)
	_add("speed", PackedVector2Array([Vector2(-4520, 3770), Vector2(-4320, 3790), Vector2(-4270, 3700), Vector2(-4420, 3640), Vector2(-4600, 3730),
		Vector2(-4700, 3720), Vector2(-4640, 3880), Vector2(-4460, 3870)]), true)
	_add("sail", PackedVector2Array([Vector2(-4900, 3600), Vector2(-4700, 3640), Vector2(-4550, 3980), Vector2(-4850, 4060), Vector2(-5050, 3900)]), true)
	_add("sail", PackedVector2Array([Vector2(-4000, 3450), Vector2(-3950, 3150), Vector2(-4150, 3050), Vector2(-4250, 3400)]), true)
	_add("sail", PackedVector2Array([Vector2(-2350, 1650), Vector2(-2000, 1600), Vector2(-1900, 1900), Vector2(-2120, 2050)]), true)
	_add("sail", PackedVector2Array([Vector2(-5300, 2350), Vector2(-5100, 2200), Vector2(-4900, 2350), Vector2(-5200, 2550)]), true)
	print("  denmark: %d boats under way" % boats.size())

func _mat() -> StandardMaterial3D:
	if _mats.has("v"): return _mats["v"]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.6
	_mats["v"] = m
	return m

func _glass() -> StandardMaterial3D:
	if _mats.has("g"): return _mats["g"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.7, 0.8, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	m.metallic_specular = 0.9
	_mats["g"] = m
	return m

func _mesh_node(B: GeoBuilder, parent: Node3D, glass := false) -> void:
	if B.p.is_empty(): return
	var mi := MeshInstance3D.new()
	mi.mesh = B.to_mesh()
	mi.material_override = _glass() if glass else _mat()
	parent.add_child(mi)

## A boat of one kind, built round its own origin facing +z.
func _boat(kind: String) -> Node3D:
	var n := Node3D.new()
	var B := GeoBuilder.new()
	var G := GeoBuilder.new()
	var L := 9.0
	var W := 3.0
	var Hs := 1.2
	var hull := Color(0.95, 0.95, 0.93)
	var deck := Color(0.6, 0.5, 0.38)
	var under := Color(0.15, 0.2, 0.3)
	match kind:
		"canal":
			L = 17.0; W = 4.2; Hs = 0.9; hull = Color(0.12, 0.22, 0.42); deck = Color(0.5, 0.42, 0.34)
			# the long low glass roof over the benches
			G.box(-1.7, 0.9, -6.5, 1.7, 2.1, 6.0, Color.WHITE)
			B.box(-1.75, 2.1, -6.6, 1.75, 2.2, 6.1, Color(0.9, 0.9, 0.88))
			for k in 6:
				B.box(-1.5, 0.3, -5.5 + k * 2.0, 1.5, 0.75, -5.0 + k * 2.0, Color(0.2, 0.3, 0.5))
		"harbourbus":
			L = 20.0; W = 5.4; Hs = 1.4; hull = Color(0.95, 0.78, 0.1); deck = Color(0.3, 0.3, 0.32)
			B.box(-2.3, 1.2, -6.5, 2.3, 3.6, 5.0, Color(0.96, 0.96, 0.94))
			G.box(-2.35, 2.0, -6.4, 2.35, 3.3, 4.9, Color.WHITE)
			B.box(-1.2, 3.6, 2.0, 1.2, 4.8, 4.6, Color(0.95, 0.78, 0.1))
		"sail":
			L = 9.0; W = 3.0; Hs = 1.1
			Props.bar(B, Vector3(0, 1.0, 0.6), Vector3(0, 13.0, 0.6), 0.07, Color(0.85, 0.85, 0.85))
			Props.bar(B, Vector3(0, 2.4, 0.6), Vector3(0, 2.4, -3.4), 0.05, Color(0.8, 0.8, 0.8))
			for e: float in [-1.0, 1.0]:
				B.face([Vector3(0, 2.5, 0.5), Vector3(0, 12.8, 0.5), Vector3(0, 2.5, -3.3)], Vector3(e, 0, 0), Color(0.97, 0.96, 0.92))
				B.face([Vector3(0, 1.4, 4.4), Vector3(0, 12.6, 0.7), Vector3(0, 1.4, 0.9)], Vector3(e, 0, 0), Color(0.95, 0.94, 0.9))
		"speed":
			L = 7.5; W = 2.5; Hs = 0.9; hull = Color(0.9, 0.12, 0.12)
			G.box(-1.0, 0.9, 0.4, 1.0, 1.5, 1.0, Color.WHITE)
		"ferry_small":
			L = 34.0; W = 9.0; Hs = 2.6; hull = Color(0.95, 0.95, 0.93); under = Color(0.1, 0.3, 0.6)
			B.box(-4.0, 2.6, -10.0, 4.0, 6.4, 8.0, Color(0.96, 0.96, 0.94))
			G.box(-4.05, 4.6, -9.9, 4.05, 6.0, 7.9, Color.WHITE)
			B.box(-1.0, 6.4, -4.0, 1.0, 9.0, -1.5, Color(0.8, 0.12, 0.12))
		"ferry":
			L = 80.0; W = 16.0; Hs = 4.5; hull = Color(0.95, 0.95, 0.93); under = Color(0.1, 0.25, 0.55)
			B.box(-7.5, 4.5, -32.0, 7.5, 14.0, 20.0, Color(0.96, 0.96, 0.94))
			B.box(-6.5, 14.0, -12.0, 6.5, 18.0, 14.0, Color(0.96, 0.96, 0.94))
			G.box(-7.55, 11.0, -31.0, 7.55, 13.0, 19.0, Color.WHITE)
			G.box(-6.55, 15.5, -11.0, 6.55, 17.0, 13.0, Color.WHITE)
			B.box(-1.8, 18.0, -6.0, 1.8, 24.0, -1.0, Color(0.1, 0.25, 0.55))
			B.box(-7.6, 6.0, -32.0, 7.6, 7.0, 20.0, Color(0.1, 0.25, 0.55))
	var hm := MeshInstance3D.new()
	hm.mesh = Boat.hull_mesh(L, W, Hs, hull, under, deck, kind in ["sail", "speed"])
	hm.material_override = _mat()
	n.add_child(hm)
	_mesh_node(B, n)
	_mesh_node(G, n, true)
	return n

func _add(kind: String, pts: PackedVector2Array, loop: bool) -> void:
	if pts.size() < 2: return
	if loop: pts.append(pts[0])
	var cum := PackedFloat32Array([0.0])
	for k in range(1, pts.size()): cum.append(cum[k - 1] + pts[k].distance_to(pts[k - 1]))
	var n := _boat(kind)
	root.add_child(n)
	var v: float = {"canal": 4.0, "harbourbus": 6.0, "sail": 3.5, "speed": 14.0, "ferry_small": 6.0, "ferry": 9.0}.get(kind, 5.0)
	boats.append({"node": n, "pts": pts, "cum": cum, "len": cum[cum.size() - 1], "s": float(absi(hash(pts[0])) % 1000) / 1000.0 * cum[cum.size() - 1],
		"v": v, "dir": 1.0, "loop": loop, "yaw": 0.0, "pause": 0.0})

func update(dt: float, t: float) -> void:
	for b in boats:
		var n: Node3D = b.node
		if b.pause > 0.0:
			b.pause -= dt
		else:
			b.s += b.v * dt * b.dir
		if b.loop:
			b.s = fposmod(b.s, b.len)
		elif b.s > b.len or b.s < 0.0:
			b.s = clampf(b.s, 0.0, b.len)
			b.dir = -b.dir
			b.pause = 20.0           # tied up a while at each end
		var cum: PackedFloat32Array = b.cum
		var pts: PackedVector2Array = b.pts
		var k := 0
		while k < cum.size() - 2 and cum[k + 1] < b.s: k += 1
		var seg := maxf(cum[k + 1] - cum[k], 0.001)
		var bs: float = b.s
		var bdir: float = b.dir
		var u := clampf((bs - cum[k]) / seg, 0.0, 1.0)
		var p := pts[k].lerp(pts[k + 1], u)
		var d := (pts[k + 1] - pts[k]).normalized() * bdir
		var want := atan2(d.x, d.y)
		b.yaw = lerp_angle(float(b.yaw), want, clampf(dt * 0.8, 0.0, 1.0))
		n.position = Vector3(p.x, City.WATER_Y + 0.15 + 0.08 * sin(t * 1.3 + p.x * 0.1), p.y)
		n.rotation = Vector3(0.015 * sin(t * 0.9 + p.y * 0.1), b.yaw, 0.02 * sin(t * 1.1 + p.x * 0.07))

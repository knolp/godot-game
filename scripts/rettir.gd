class_name Rettir
extends Node3D
## Göngur and réttir in Skagafjörður: in autumn the sheep are brought down off the heath into the
## réttir, a round fold of stone and turf, a ring in the middle (the almenningur) with the farms'
## pens round it, and two long wing walls out from its gate to funnel a flock in.
## The flock grazes up on the heath, drifting, heads down. Ride at them and they bunch together and
## run from you; ride round behind them and you can drive them, steer them with where you put the
## horse. Once a sheep's inside the ring it stays. All of them in, and the round-up's done (paid);
## some minutes later they're back up on the hill for the next one.

const RING := 10.0          # the almenningur's radius
const OUTER := 17.0         # the pens' outer wall
const GATE := 0.42          # the gate's half-angle (rad)
const N := 18

var L: IcelandLand
var col: CityCollision
var main: Node
var c := Vector2.ZERO        # the fold's middle
var gate_dir := Vector2.ZERO  # out through the gate, towards the hill
var hill := Vector2.ZERO      # where the flock grazes
var sheep: Array = []        # {node, p: Vector2, yaw, v: Vector2, penned, t, hop}
var penned := 0
var done := false
var _announced := false
var _reset_t := -1.0
var _rng := RandomNumberGenerator.new()

func setup(m: Node, near: Vector2) -> bool:
	main = m
	L = m.iceland
	col = m.col
	_rng.seed = 4410
	# a flat, open, dry field near `near`, away from roads and buildings
	var best := Vector2.INF
	var bs := INF
	for r in range(80, 420, 20):
		for k in 24:
			var q := near + Vector2(cos(TAU * k / 24.0), sin(TAU * k / 24.0)) * r
			if not L.contains(q.x, q.y) or L.sd(q.x, q.y) < 30.0: continue
			var flat := 0.0
			var bad := false
			for a in 8:
				var e := q + Vector2(cos(TAU * a / 8.0), sin(TAU * a / 8.0)) * (OUTER + 4.0)
				flat = maxf(flat, absf(L.terrain(e.x, e.y) - L.terrain(q.x, q.y)))
				if L.mask_at(e.x, e.y) & NorwayLand.M_ROAD or col.hits(e.x, e.y, L.terrain(e.x, e.y) + 0.5, 3.0) or not is_nan(City.water_surface(e.x, e.y)): bad = true
			if bad or flat > 2.2: continue
			var score := flat + r * 0.004
			if score < bs: bs = score; best = q
	if best == Vector2.INF: return false
	c = best
	# the hill: the highest open grazing 200-380 m off that a sheep could walk down from
	var hb := -INF
	for r: float in [220.0, 280.0, 340.0]:
		for k in 16:
			var q := c + Vector2(cos(TAU * k / 16.0), sin(TAU * k / 16.0)) * r
			if not L.contains(q.x, q.y) or L.sd(q.x, q.y) < 20.0 or not is_nan(City.water_surface(q.x, q.y)): continue
			var kd: int = L.kind_at(q.x, q.y)
			if not kd in [IcelandLand.I_HEATH, IcelandLand.I_PAST, IcelandLand.I_HAY, IcelandLand.I_MOSS]: continue
			# (a way up to it a horse can ride, and down it a flock can be driven: no cliff, no river)
			var ok := true
			var steps := int(r / 5.0)
			for k2 in steps:
				var a := c.lerp(q, float(k2) / steps)
				var b := c.lerp(q, float(k2 + 1) / steps)
				if absf(L.terrain(b.x, b.y) - L.terrain(a.x, a.y)) > 2.0 or not is_nan(City.water_surface(b.x, b.y)): ok = false; break
			if not ok: continue
			var hgt := L.terrain(q.x, q.y) - absf(r - 280.0) * 0.02
			if hgt > hb: hb = hgt; hill = q
	if hb == -INF: hill = c + Vector2(250, 0)
	gate_dir = (hill - c).normalized()
	_build()
	_flock()
	print("  réttir at (%.0f, %.0f), the flock up on the hill at (%.0f, %.0f)" % [c.x, c.y, hill.x, hill.y])
	return true

# ---------- the fold ----------
func _build() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color(0.4, 0.39, 0.35)
	var turf := Color(0.3, 0.38, 0.16)
	var ga := atan2(gate_dir.y, gate_dir.x)
	# the ring, its gate towards the hill; the outer wall of the pens, open in line with it
	for ring in [[RING, GATE], [OUTER, GATE * RING / OUTER * 1.05]]:
		var r: float = ring[0]
		var n := int(TAU * r / 1.6)
		for k in n:
			var a0 := TAU * k / n
			var a1 := TAU * (k + 1) / n
			var mid := wrapf((a0 + a1) * 0.5 - ga, -PI, PI)
			if absf(mid) < float(ring[1]): continue
			_wall(st, c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r, stone, turf)
	# the pens' dividing walls, from the ring out to the outer wall, but not across the way in
	for k in 8:
		var a := ga + PI / 8.0 + TAU * k / 8.0
		if absf(wrapf(a - ga, -PI, PI)) < 0.5: continue
		_wall(st, c + Vector2(cos(a), sin(a)) * RING, c + Vector2(cos(a), sin(a)) * OUTER, stone, turf)
	# the wing walls: out from the gate in a wide V, 34 m long
	for s: float in [-1.0, 1.0]:
		var a := ga + s * GATE * RING / OUTER * 1.05
		var p0 := c + Vector2(cos(a), sin(a)) * OUTER
		var dir := Vector2(cos(ga + s * 0.65), sin(ga + s * 0.65))
		var prev := p0
		for k in range(1, 18):
			var q := p0 + dir * (k * 2.0)
			_wall(st, prev, q, stone, turf)
			prev = q
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	mi.material_override = m
	add_child(mi)
	City.vis(mi, 1600.0)

## One length of wall: stones below, a cap of turf, as solid as a wall is.
func _wall(st: SurfaceTool, a: Vector2, b: Vector2, stone: Color, turf: Color) -> void:
	var d := b - a
	var n := Vector2(-d.y, d.x).normalized() * 0.35
	var ya := L.terrain(a.x, a.y) - 0.2
	var yb := L.terrain(b.x, b.y) - 0.2
	var H := 1.25
	var quad := func(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, colr: Color) -> void:
		st.set_color(colr)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
		st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p3)
	var v := func(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)
	var shade := 0.9 + 0.2 * sin(a.x * 1.7 + a.y * 2.3)
	var sc := stone * shade
	for s: float in [-1.0, 1.0]:
		var o := n * s
		quad.call(v.call(a + o, ya), v.call(b + o, yb), v.call(b + o * 0.8, yb + H), v.call(a + o * 0.8, ya + H), sc)
	quad.call(v.call(a - n * 0.8, ya + H), v.call(b - n * 0.8, yb + H), v.call(b + n * 0.8, yb + H + 0.12), v.call(a + n * 0.8, ya + H + 0.12), turf)
	quad.call(v.call(a - n, ya), v.call(a - n * 0.8, ya + H), v.call(a + n * 0.8, ya + H), v.call(a + n, ya), sc)
	quad.call(v.call(b + n, yb), v.call(b + n * 0.8, yb + H), v.call(b - n * 0.8, yb + H), v.call(b - n, yb), sc)
	var steps := maxi(1, int(d.length() / 0.9))
	for k in steps + 1:
		var q := a.lerp(b, float(k) / steps)
		col.add_circle(q.x, q.y, 0.45, L.terrain(q.x, q.y) - 1.0, L.terrain(q.x, q.y) + 1.25)

# ---------- the flock ----------
func _flock() -> void:
	var meshes := [ModelLib.asset("res://assets/models/iceland/sheep_white.glb"), ModelLib.asset("res://assets/models/iceland/sheep_black.glb")]
	for i in N:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[1 if i % 9 == 4 else 0]
		mi.material_override = ModelLib.asset_mat()
		add_child(mi)
		City.vis(mi, 900.0)
		sheep.append({"node": mi, "p": Vector2.ZERO, "yaw": 0.0, "v": Vector2.ZERO, "penned": false, "t": 0.0, "hop": 0.0, "head": Vector2.ZERO})
	_release()

## The flock back up on the hill, scattered grazing.
func _release() -> void:
	penned = 0
	done = false
	for s in sheep:
		for tries in 20:
			var q := hill + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, 40))
			if is_nan(City.water_surface(q.x, q.y)) and not col.hits(q.x, q.y, L.terrain(q.x, q.y) + 0.4, 0.4):
				s.p = q
				break
		s.yaw = _rng.randf() * TAU
		s.penned = false
		s.v = Vector2.ZERO
		_put(s)

func _put(s: Dictionary) -> void:
	var p: Vector2 = s.p
	(s.node as Node3D).global_transform = Transform3D(Basis(Vector3.UP, s.yaw), Vector3(p.x, City.ground_y(p.x, p.y) + absf(sin(s.hop)) * 0.12, p.y))

## Each frame (near the fold or the flock): threats are where riders (and you, on foot) are.
func update(dt: float, threats: Array, cam_p: Vector3, riding_here: bool) -> void:
	var cp := Vector2(cam_p.x, cam_p.z)
	if not _announced and riding_here and (cp.distance_to(c) < 450.0 or cp.distance_to(hill) < 300.0):
		_announced = true
		main.hud.show_toast("Göngur in Skagafjörður: %d sheep are up on the heath. Ride round behind them and drive them down into the réttir, the round stone fold." % N)
	if _reset_t > 0.0:
		_reset_t -= dt
		if _reset_t <= 0.0: _release()
	if cp.distance_to(c) > 1100.0 and cp.distance_to(hill) > 900.0: return
	# the flock's middle (the ones still out)
	var mid := Vector2.ZERO
	var out := 0
	for s in sheep:
		if not s.penned: mid += s.p; out += 1
	if out > 0: mid /= out
	for s in sheep:
		_sheep_step(s, dt, threats, mid)
	var n := 0
	for s in sheep:
		if s.penned: n += 1
	if n != penned:
		penned = n
		if riding_here and not done: main.hud.show_toast("%d of %d in the réttir" % [n, N])
	if penned == N and not done:
		done = true
		main.inv.earn(8000)
		main.hud.show_toast("All %d in the réttir! The farmers sort them into their pens, and there's coffee and kleinur. 8000 kr for the göngur." % N)
		_reset_t = 300.0

func _sheep_step(s: Dictionary, dt: float, threats: Array, mid: Vector2) -> void:
	var p: Vector2 = s.p
	s.t -= dt
	var want := Vector2.ZERO
	var speed := 0.0
	if s.penned:
		# milling about inside the ring
		if p.distance_to(c) > RING - 3.0: want = (c - p).normalized(); speed = 1.0
		elif s.t <= 0.0:
			s.t = _rng.randf_range(2.0, 6.0)
			s.head = Vector2.from_angle(_rng.randf() * TAU) if _rng.randf() < 0.5 else Vector2.ZERO
		if want == Vector2.ZERO: want = s.head; speed = 0.25
	else:
		var alarm := 0.0
		for t: Vector2 in threats:
			var d := p.distance_to(t)
			if d < 26.0:
				var k := 1.0 - d / 26.0
				want += (p - t).normalized() * k * 2.0
				alarm = maxf(alarm, k)
		if alarm > 0.0:
			# bunch together, and run: along a wall rather than into it; the gate draws them once near
			want += (mid - p) * 0.04
			var to_gate := c + gate_dir * RING * 0.5 - p
			if to_gate.length() < 45.0 and want.dot(-to_gate.normalized()) < 0.2: want += to_gate.normalized() * 0.8
			speed = lerpf(1.6, 4.2, alarm)
		else:
			# grazing: a step or two now and then, never far from the others
			if s.t <= 0.0:
				s.t = _rng.randf_range(3.0, 9.0)
				s.head = Vector2.from_angle(_rng.randf() * TAU) if _rng.randf() < 0.4 else Vector2.ZERO
			want = s.head
			if p.distance_to(mid) > 22.0: want += (mid - p).normalized()
			speed = 0.35 if want != Vector2.ZERO else 0.0
	# keep a little room from the others
	for o in sheep:
		if o == s: continue
		var dd: Vector2 = p - o.p
		var l := dd.length()
		if l < 1.4 and l > 0.001: want += dd / l * (1.4 - l) * 1.5
	var vel: Vector2 = s.v
	var tv := want.normalized() * speed if want.length() > 0.01 else Vector2.ZERO
	vel = vel.lerp(tv, minf(1.0, dt * 3.0))
	# the next step: if it's into a wall, water or a cliff, slide along (try either side)
	var moved := false
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var vv := vel.rotated(turn)
		var np := p + vv * dt
		if vv.length() < 0.01: moved = true; break
		var gy := L.terrain(np.x, np.y)
		if col.hits(np.x, np.y, gy + 0.4, 0.3) or not is_nan(City.water_surface(np.x, np.y)) or absf(gy - L.terrain(p.x, p.y)) > 0.6 * vv.length() * dt + 0.15:
			continue
		p = np
		vel = vv
		moved = true
		break
	if not moved: vel = Vector2.ZERO
	s.v = vel
	s.p = p
	if vel.length() > 0.08: s.yaw = lerp_angle(s.yaw, atan2(vel.x, vel.y), minf(1.0, dt * 6.0))
	s.hop = s.hop + dt * vel.length() * 3.2 if vel.length() > 1.5 else 0.0
	if not s.penned and p.distance_to(c) < RING - 1.5: s.penned = true
	_put(s)

func hint() -> String:
	if done: return "The göngur's done: all %d sheep in the réttir." % N
	return "Göngur: %d of %d sheep in the réttir" % [penned, N]

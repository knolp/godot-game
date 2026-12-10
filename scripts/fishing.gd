class_name Fishing
extends Node3D
## Fishing, on foot, with the rod in your hand (1). Click to cast: the rod swings back and over,
## the float flies out on its line and lands on the water (on a frozen lake you fish through a hole
## in the ice instead, close by). Then you wait and watch it: a few nibbles twitch it, then a fish
## takes it and pulls it under; click then to strike (too early and it's spooked, too late and it's
## gone). Hooked, you reel: hold the left button to wind in, and ease off when the rod bends hard
## and the line goes red, or it snaps; give it too much slack for too long and it shakes the hook.
## What bites depends on the water: Baltic herring, perch, pike and cod round the coasts and the
## archipelago, cod, saithe, mackerel and salmon in the fjords, perch, pike, zander and bream in the
## southern lakes, Arctic char and whitefish through the ice up north, and in the city's harbour
## mostly perch, roach and eels, and a fair amount of rubbish. Caught fish are held up for you to
## admire and go in the backpack.

signal toast(text: String)
signal caught(f: Dictionary)

enum { IDLE, CAST, WAIT, BITE, REEL, SHOW, BACK }

## Per kind of water: [id, name, min kg, max kg, chance, back colour, belly colour, bars]
const FISH := {
	"sea": [["stromming", "Strömming (Baltic herring)", 0.04, 0.16, 28, 0x3a5a78, 0xdfe6ea, false], ["abborre", "Abborre (perch)", 0.1, 1.3, 20, 0x4f6a2a, 0xe8d8a0, true],
		["gadda", "Gädda (pike)", 0.8, 8.0, 12, 0x4a5e2a, 0xe8e4c0, false], ["torsk", "Torsk (cod)", 0.5, 6.0, 12, 0x6a5a3a, 0xe8e0d0, false],
		["havsoring", "Havsöring (sea trout)", 0.8, 4.0, 8, 0x5a6a72, 0xeeeeea, false], ["flundra", "Flundra (flounder)", 0.2, 0.9, 10, 0x5a4a34, 0xf2efe6, false],
		["storgadda", "Storgädda (giant pike)", 10.0, 16.0, 1, 0x3a4a22, 0xe0dcb0, false], ["boot", "", 0, 0, 4, 0, 0, false], ["crown", "", 0, 0, 1, 0, 0, false]],
	"fjord": [["torsk", "Torsk (cod)", 0.8, 10.0, 25, 0x6a5a3a, 0xe8e0d0, false], ["sei", "Sei (saithe)", 0.5, 5.0, 20, 0x2a3a3e, 0xc8ccd0, false],
		["makrell", "Makrell (mackerel)", 0.3, 1.2, 20, 0x2a6a6a, 0xeef2f2, true], ["hyse", "Hyse (haddock)", 0.4, 2.0, 12, 0x5a5a5e, 0xeeeeea, false],
		["laks", "Laks (Atlantic salmon)", 2.0, 12.0, 6, 0x6a7a86, 0xf2f2f0, false], ["boot", "", 0, 0, 3, 0, 0, false]],
	"lake": [["abborre", "Abborre (perch)", 0.1, 1.5, 30, 0x4f6a2a, 0xe8d8a0, true], ["mort", "Mört (roach)", 0.05, 0.4, 25, 0x5a6a72, 0xe8e8e0, false],
		["gadda", "Gädda (pike)", 0.8, 9.0, 14, 0x4a5e2a, 0xe8e4c0, false], ["gos", "Gös (zander)", 0.6, 5.0, 10, 0x5a6a5a, 0xe8e8e0, true],
		["braxen", "Braxen (bream)", 0.5, 3.0, 12, 0x6a5a3a, 0xd8ccb0, false], ["al", "Ål (eel)", 0.3, 1.5, 5, 0x3a3a2a, 0xc8c0a0, false],
		["storgadda", "Storgädda (giant pike)", 10.0, 17.0, 1, 0x3a4a22, 0xe0dcb0, false], ["boot", "", 0, 0, 3, 0, 0, false]],
	"ice": [["roding", "Röding (Arctic char)", 0.2, 2.2, 30, 0x4a5a5a, 0xe86a3a, false], ["abborre", "Abborre (perch)", 0.1, 1.0, 30, 0x4f6a2a, 0xe8d8a0, true],
		["sik", "Sik (whitefish)", 0.3, 2.0, 25, 0x6a7a82, 0xf0f0ee, false], ["harr", "Harr (grayling)", 0.2, 1.2, 10, 0x5a5a6a, 0xe0dcd8, false],
		["boot", "", 0, 0, 2, 0, 0, false]],
	"harbour": [["abborre", "Abborre (perch)", 0.1, 1.0, 25, 0x4f6a2a, 0xe8d8a0, true], ["mort", "Mört (roach)", 0.05, 0.35, 25, 0x5a6a72, 0xe8e8e0, false],
		["al", "Ål (eel)", 0.3, 1.8, 10, 0x3a3a2a, 0xc8c0a0, false], ["gadda", "Gädda (pike)", 1.0, 6.0, 8, 0x4a5e2a, 0xe8e4c0, false],
		["boot", "", 0, 0, 15, 0, 0, false], ["bicycle", "", 0, 0, 5, 0, 0, false]],
}
const JUNK := {"boot": "an old boot", "bicycle": "a rusty bicycle", "crown": "an old silver coin"}

var cam: Camera3D
var water_fn: Callable          # (x, z) -> [surface y, kind, place name] or []
var holding := false
var state := IDLE
var t := 0.0
var rod_pivot: Node3D           # in the camera
var segs: Array = []
var tip: Node3D
var bobber: Node3D              # in the world
var line: MeshInstance3D
var line_mesh: ImmediateMesh
var line_mat: StandardMaterial3D
var hole: MeshInstance3D
var ring: MeshInstance3D
var shown: Node3D               # the fish held up to look at
var target := Vector3.ZERO
var water: Array = []
var origin := Vector3.ZERO      # where you stood when you cast
var fly_from := Vector3.ZERO
var bite_in := 0.0
var nibble_t := 0.0
var nibbles := 0
var fish := {}
var dist := 0.0
var tension := 0.0
var slack := 0.0
var reel_held := false
var surge := 0.0
var surge_in := 0.0
var swim := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var show_time := 3.2
var skill := 1                  # the angling level: quicker bites, a kinder line, bigger fish

func _ready() -> void:
	rng.randomize()
	rod_pivot = Node3D.new()
	_rod(rod_pivot)
	rod_pivot.visible = false
	bobber = Node3D.new()
	bobber.top_level = true
	add_child(bobber)
	var red := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06; sm.height = 0.12; sm.radial_segments = 12; sm.rings = 6
	red.mesh = sm
	red.material_override = _m(Color(0.9, 0.1, 0.08), true)
	red.position.y = 0.03
	bobber.add_child(red)
	var white := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.061; cm.bottom_radius = 0.03; cm.height = 0.08; cm.radial_segments = 12; cm.rings = 1
	white.mesh = cm
	white.material_override = _m(Color(0.95, 0.95, 0.92), true)
	white.position.y = -0.03
	bobber.add_child(white)
	bobber.visible = false
	line_mesh = ImmediateMesh.new()
	line = MeshInstance3D.new()
	line.mesh = line_mesh
	line.top_level = true
	line_mat = _m(Color(0.92, 0.92, 0.88), true)
	line.material_override = line_mat
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.extra_cull_margin = 64.0
	add_child(line)
	hole = MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.28; hm.bottom_radius = 0.28; hm.height = 0.02; hm.radial_segments = 20; hm.rings = 1
	hole.mesh = hm
	hole.material_override = _m(Color(0.04, 0.07, 0.1), true)
	hole.top_level = true
	hole.visible = false
	add_child(hole)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.2; tm.outer_radius = 0.24; tm.rings = 24; tm.ring_segments = 4
	ring.mesh = tm
	var rm := _m(Color(1, 1, 1, 0.6), true)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rm
	ring.top_level = true
	ring.visible = false
	add_child(ring)

func _m(c: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	if unshaded: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

## The rod, built pointing down its own -Z: a cork grip, the reel, and three tapering sections that
## bend at their joints.
static func rod_mesh_parts(parent: Node3D, out_segs: Array) -> Node3D:
	var cork := StandardMaterial3D.new()
	cork.albedo_color = Color(0.72, 0.58, 0.4)
	cork.roughness = 0.95
	var blank := StandardMaterial3D.new()
	blank.albedo_color = Color(0.12, 0.16, 0.22)
	blank.roughness = 0.3
	blank.metallic = 0.4
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.7, 0.72, 0.75)
	metal.metallic = 0.9
	metal.roughness = 0.25
	_cyl(parent, 0.016, 0.014, 0.36, Vector3(0, 0, 0.1), cork)
	var reel := Node3D.new()
	reel.position = Vector3(0, -0.06, -0.08)
	parent.add_child(reel)
	var spool := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 0.04; sc.bottom_radius = 0.045; sc.height = 0.05; sc.radial_segments = 16; sc.rings = 1
	spool.mesh = sc
	spool.material_override = metal
	spool.rotation.x = PI / 2
	reel.add_child(spool)
	var foot := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.01, 0.05, 0.02)
	foot.mesh = fb
	foot.material_override = metal
	foot.position = Vector3(0, 0.03, 0)
	reel.add_child(foot)
	var handle := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.05, 0.008, 0.008)
	handle.mesh = hb
	handle.material_override = metal
	handle.position = Vector3(0.04, 0, 0.02)
	reel.add_child(handle)
	var at: Node3D = parent
	var L := [0.62, 0.6, 0.55]
	var r := [0.011, 0.007, 0.004]
	var z := -0.08
	for k in 3:
		var s := Node3D.new()
		s.position = Vector3(0, 0, z)
		at.add_child(s)
		_cyl(s, r[k], r[k] * 0.65, L[k], Vector3(0, 0, -L[k] * 0.5), blank)
		# line guides
		var g := MeshInstance3D.new()
		var gt := TorusMesh.new()
		gt.inner_radius = 0.008 - k * 0.002; gt.outer_radius = 0.011 - k * 0.002; gt.rings = 10; gt.ring_segments = 4
		g.mesh = gt
		g.material_override = metal
		g.position = Vector3(0, -0.018, -L[k] * 0.6)
		g.rotation.x = PI / 2
		s.add_child(g)
		out_segs.append(s)
		at = s
		z = -L[k]
	var tp := Node3D.new()
	tp.position = Vector3(0, 0, z)
	at.add_child(tp)
	return tp

static func _cyl(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r1; c.bottom_radius = r0; c.height = h; c.radial_segments = 8; c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation.x = -PI / 2
	parent.add_child(mi)
	return mi

func _rod(p: Node3D) -> void:
	tip = rod_mesh_parts(p, segs)

## A rod leaning on a fish crate, for picking up (Österby's pier).
static func prop() -> Node3D:
	var n := Node3D.new()
	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.4, 0.5)
	crate.mesh = bm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.2, 0.4, 0.62)
	crate.material_override = cm
	crate.position = Vector3(0, 0.2, 0)
	n.add_child(crate)
	var rod := Node3D.new()
	rod.position = Vector3(0.3, 0.05, 0.4)
	rod.rotation = Vector3(0.9, 0.3, 0)
	n.add_child(rod)
	rod_mesh_parts(rod, [])
	var lbl := Label3D.new()
	lbl.text = "FISKE"
	lbl.font_size = 64
	lbl.pixel_size = 0.004
	lbl.position = Vector3(0, 0.25, 0.26)
	lbl.modulate = Color(0.95, 0.95, 0.9)
	n.add_child(lbl)
	return n

# ---------- holding ----------
func set_holding(on: bool) -> void:
	if on == holding: return
	holding = on
	if not on: _reset()
	if on and rod_pivot.get_parent() == null and cam: cam.add_child(rod_pivot)
	rod_pivot.visible = on

func _reset() -> void:
	state = IDLE
	bobber.visible = false
	hole.visible = false
	ring.visible = false
	line_mesh.clear_surfaces()
	_drop_shown()

func _drop_shown() -> void:
	if shown:
		shown.queue_free()
		shown = null

func busy() -> bool: return state != IDLE

# ---------- input ----------
func press(down: bool) -> void:
	if not holding: return
	if not down:
		reel_held = false
		return
	match state:
		IDLE: _cast()
		WAIT:
			if nibble_t > 0.0:
				toast.emit("Too early: it's spooked.")
				_new_wait(1.5)
			else:
				_reel_back()
		BITE: _hook()
		REEL: reel_held = true
		SHOW:
			_drop_shown()
			state = IDLE
			bobber.visible = false

func _cast() -> void:
	var p := cam.global_position
	var f := -cam.global_transform.basis.z
	var fh := Vector2(f.x, f.z).normalized()
	origin = p
	water = []
	# where it'll land: the first water out along where you look, near to far (close on ice)
	for d in [14.0, 10.0, 18.0, 7.0, 22.0, 4.5, 3.0]:
		var q: Vector2 = Vector2(p.x, p.z) + fh * float(d)
		var w: Array = water_fn.call(q.x, q.y)
		if not w.is_empty():
			if w[1] == "ice" and d > 4.6: continue
			water = w
			target = Vector3(q.x, w[0], q.y)
			break
	if water.is_empty():
		var q := Vector2(p.x, p.z) + fh * 10.0
		target = Vector3(q.x, City.ground_y(q.x, q.y) + 0.05, q.y)
	state = CAST
	t = 0.0

func _new_wait(extra := 0.0) -> void:
	state = WAIT
	bite_in = rng.randf_range(4.0, 13.0) * (1.0 - 0.05 * (skill - 1)) + extra
	nibbles = rng.randi_range(0, 3)
	nibble_t = 0.0

func _hook() -> void:
	fish = _pick(water[1])
	fish["where"] = water[2]
	state = REEL
	dist = Vector2(bobber.global_position.x - cam.global_position.x, bobber.global_position.z - cam.global_position.z).length()
	tension = 0.35
	slack = 0.0
	surge = 0.0
	surge_in = rng.randf_range(0.5, 1.5)
	reel_held = true
	toast.emit("Fish on!" if fish.sp not in JUNK else "Something heavy…")

func _reel_back() -> void:
	state = BACK
	t = 0.0
	fly_from = bobber.global_position

func _pick(kind: String) -> Dictionary:
	var table: Array = FISH.get(kind, FISH["lake"])
	var total := 0.0
	for e in table: total += e[4]
	var r := rng.randf() * total
	for e in table:
		r -= e[4]
		if r <= 0.0:
			if e[0] in JUNK: return {"sp": e[0], "name": JUNK[e[0]], "kg": 2.0 if e[0] == "bicycle" else 0.6, "fight": 0.15}
			var kg: float = lerpf(e[2], e[3], pow(rng.randf(), 2.3 - 0.1 * (skill - 1)))
			return {"sp": e[0], "name": e[1], "kg": kg, "back": e[5], "belly": e[6], "bars": e[7], "fight": clampf(0.25 + kg / 5.0, 0.25, 1.4)}
	return _pick(kind)

# ---------- running it ----------
func update(dt: float) -> void:
	if not holding: return
	t += dt
	var base := Basis.from_euler(Vector3(0.48, 0.06, 0.0))
	var swing := 0.0
	var bend := 0.02
	match state:
		CAST:
			swing = 0.9 * smoothstep(0.0, 0.3, t) - 1.3 * smoothstep(0.3, 0.5, t) + 0.4 * smoothstep(0.5, 0.9, t)
			if t >= 0.45:
				if not bobber.visible:
					bobber.visible = true
					fly_from = tip.global_position
				var k := clampf((t - 0.45) / 0.85, 0.0, 1.0)
				var p := fly_from.lerp(target, k)
				p.y += sin(k * PI) * 3.5
				bobber.global_position = p
				if k >= 1.0:
					if water.is_empty():
						toast.emit("That's dry ground. Cast into water.")
						_reel_back()
					else:
						if water[1] == "ice":
							hole.global_position = target + Vector3(0, 0.01, 0)
							hole.visible = true
						_splash(target)
						_new_wait()
		WAIT:
			bite_in -= dt
			var dip := 0.0
			if nibble_t > 0.0:
				nibble_t -= dt
				dip = sin(nibble_t * 30.0) * 0.04
			elif nibbles > 0 and bite_in < nibbles * 2.0 + 0.5 and rng.randf() < dt * 0.9:
				nibbles -= 1
				nibble_t = 0.35
			bobber.global_position = target + Vector3(0, sin(t * 2.2) * 0.015 - absf(dip), 0)
			if bite_in <= 0.0:
				state = BITE
				t = 0.0
				_splash(target)
		BITE:
			bobber.global_position = target + Vector3(sin(t * 18.0) * 0.05, -0.22, 0)
			bend = 0.05
			if t > 1.3:
				toast.emit("It took the bait and slipped off.")
				_new_wait(2.0)
		REEL:
			_reel(dt)
			bend = 0.04 + tension * 0.3
		SHOW:
			if shown:
				shown.rotation.y = sin(t * 2.0) * 0.4
				shown.rotation.z = sin(t * 9.0) * 0.12 * maxf(0.0, 1.0 - t / 2.0)
			if t > show_time:
				_drop_shown()
				state = IDLE
		BACK:
			var k := clampf(t / 0.6, 0.0, 1.0)
			var p := fly_from.lerp(tip.global_position, k)
			p.y += sin(k * PI) * 1.2
			bobber.global_position = p
			if k >= 1.0:
				_reset()
	rod_pivot.transform = Transform3D(base * Basis(Vector3.RIGHT, swing), Vector3(0.26, -0.3, -0.38))
	for s in segs: (s as Node3D).rotation.x = -bend
	_draw_line()
	# walked away from it: wind in
	if state in [WAIT, BITE, REEL] and Vector2(cam.global_position.x - origin.x, cam.global_position.z - origin.z).length() > 5.0:
		toast.emit("You walked off; the line's wound in.")
		_reel_back()

func _reel(dt: float) -> void:
	var fight: float = fish.fight
	surge_in -= dt
	if surge_in <= 0.0:
		surge = rng.randf_range(0.6, 1.3)
		surge_in = surge + rng.randf_range(0.8, 2.6) / (0.6 + fight)
		swim = Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var pulling := surge > 0.0
	if pulling: surge -= dt
	# tension climbs while you wind, faster while it runs; falls when you ease off
	# (easing off lets the drag pay out line, so a run can always be ridden out)
	var d_t := ((0.32 + fight * 0.25 if reel_held else -(0.6 + fight * 0.6)) + (fight * 0.6 if pulling else 0.0)) * (1.0 - 0.03 * (skill - 1))
	tension = clampf(tension + d_t * dt, 0.0, 1.2)
	if reel_held and tension < 0.95: dist -= (2.4 - fight * 0.8) * dt
	if pulling: dist += fight * 1.1 * dt
	dist = maxf(dist, 0.0)
	slack = slack + dt if tension < 0.05 else 0.0
	line_mat.albedo_color = Color(0.92, 0.92, 0.88).lerp(Color(1.0, 0.15, 0.1), smoothstep(0.6, 1.0, tension))
	# the float comes in along the water, darting about when it runs
	var me := cam.global_position
	var from := Vector2(target.x - me.x, target.z - me.z).normalized()
	var p := Vector3(me.x, target.y, me.z) + Vector3(from.x, 0, from.y) * dist
	if pulling: target += swim * fight * dt * 1.2
	bobber.global_position = p + Vector3(sin(t * 7.0) * 0.08, -0.05, cos(t * 5.0) * 0.08)
	if tension >= 1.0:
		toast.emit("Snap! The line broke, and it's gone.")
		_reset()
	elif slack > 3.0:
		toast.emit("Too much slack: it shook the hook.")
		_reel_back()
	elif dist < 1.6:
		_land()

func _land() -> void:
	state = SHOW
	t = 0.0
	bobber.visible = false
	hole.visible = false
	line_mesh.clear_surfaces()
	shown = Node3D.new()
	var mi := MeshInstance3D.new()
	if fish.sp in JUNK:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.25, 0.3) if fish.sp == "boot" else (Vector3(0.05, 0.05, 0.01) if fish.sp == "crown" else Vector3(0.06, 0.6, 0.9))
		mi.mesh = bm
		mi.material_override = _m(Color(0.15, 0.17, 0.14) if fish.sp == "boot" else (Color(0.8, 0.8, 0.82) if fish.sp == "crown" else Color(0.45, 0.25, 0.12)))
	else:
		mi.mesh = fish_mesh(fish)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.25
		mat.metallic = 0.2
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
	shown.add_child(mi)
	var L: float = 0.18 + 0.32 * pow(fish.kg, 1.0 / 3.0)
	shown.position = Vector3(0.05, -0.12, -0.45 - L * 0.4)
	cam.add_child(shown)
	if fish.sp in JUNK: toast.emit("You hauled up %s." % fish.name)
	else: toast.emit("%s · %.2f kg" % [fish.name, fish.kg])
	caught.emit(fish)

func _splash(p: Vector3) -> void:
	ring.global_position = p + Vector3(0, 0.02, 0)
	ring.scale = Vector3.ONE
	ring.visible = true
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3(4, 1, 4), 0.9)
	tw.parallel().tween_property(ring.material_override, "albedo_color:a", 0.0, 0.9)
	tw.tween_callback(_ring_done)

func _ring_done() -> void:
	ring.visible = false
	var m := ring.material_override as StandardMaterial3D
	m.albedo_color = Color(1, 1, 1, 0.6)

func _draw_line() -> void:
	line_mesh.clear_surfaces()
	if not bobber.visible: return
	var a := tip.global_position
	var b := bobber.global_position + Vector3(0, 0.06, 0)
	var sag := 0.0 if state == REEL else clampf(a.distance_to(b) * 0.06, 0.0, 1.2) * (1.0 - tension)
	line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for k in 17:
		var u := float(k) / 16.0
		var p := a.lerp(b, u)
		p.y -= sin(u * PI) * sag
		line_mesh.surface_add_vertex(p)
	line_mesh.surface_end()

func hint() -> String:
	match state:
		IDLE: return "Click to cast (aim at water) · 1 puts the rod away · I backpack"
		WAIT: return "A nibble…" if nibble_t > 0.0 else "Watch the float. When it's pulled under, click to strike · click now to wind in"
		BITE: return "NOW! Click to strike!"
		REEL:
			var w := "the rod's bending hard, ease off!" if tension > 0.8 else ("it's running!" if surge > 0.0 else "steady…")
			return "Hold the left button to reel · %d m · %s" % [int(dist), w]
		SHOW: return "Click to put it in the backpack"
	return ""

# ---------- a fish to hold up ----------
## A fish body lofted along X (nose at +X): elliptical sections, a forked tail, a dorsal fin;
## its back colour over a pale belly, dark bars on the striped kinds.
static func fish_mesh(f: Dictionary) -> ArrayMesh:
	var L: float = 0.18 + 0.32 * pow(f.kg, 1.0 / 3.0)
	var eel: bool = f.sp == "al"
	var flat: bool = f.sp == "flundra"
	var back := City.hexc(f.back)
	var belly := City.hexc(f.belly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 12
	var S := 10
	var rings := []
	for i in S + 1:
		var u := float(i) / S            # 0 nose .. 1 tail root
		var x := L * (0.5 - u * 0.85)
		var prof := sin(pow(u, 0.7) * PI) * (1.0 - 0.6 * u)
		var h := L * (0.06 if eel else (0.24 if flat else 0.13)) * prof + 0.004
		var w := L * (0.06 if eel else (0.03 if flat else 0.06)) * prof + 0.003
		var row := []
		for k in N:
			var a := TAU * k / N
			row.append(Vector3(x, cos(a) * h, sin(a) * w))
		rings.append(row)
	for i in S:
		for k in N:
			var k2 := (k + 1) % N
			var vs := [rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k], rings[i + 1][k2], rings[i][k2]]
			for v: Vector3 in vs:
				var c := belly.lerp(back, smoothstep(-0.3, 0.5, v.y / maxf(L * 0.13, 0.001)))
				if f.bars and sin(v.x / L * 30.0) > 0.55 and v.y > 0.0: c = c.darkened(0.45)
				if f.sp == "roding" and v.y < 0.0: c = City.hexc(0xe86a3a)
				st.set_color(c)
				st.add_vertex(v)
	# the tail: a forked fin from the root
	var tr := Vector3(L * (0.5 - 0.85), 0, 0)
	var tl := L * (0.12 if not eel else 0.03)
	var fin := back.darkened(0.2)
	for v in [tr, tr + Vector3(-tl, tl * 0.9, 0), tr + Vector3(-tl * 0.6, 0, 0), tr, tr + Vector3(-tl * 0.6, 0, 0), tr + Vector3(-tl, -tl * 0.9, 0)]:
		st.set_color(fin)
		st.add_vertex(v)
	# a dorsal fin
	var d0 := Vector3(L * 0.1, L * 0.11, 0)
	for v in [d0, d0 + Vector3(-L * 0.25, 0.0, 0), d0 + Vector3(-L * 0.12, L * 0.08, 0)]:
		st.set_color(fin)
		st.add_vertex(v)
	# an eye each side
	st.generate_normals()
	var m := st.commit()
	return m

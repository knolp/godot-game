class_name Interiors
extends Node3D
## Going inside: doors you can open (F or E) on houses in Midtown, Fyrisstad and Åbo, and the
## mouth of Svartholet, the old mine in the Norwegian mountains where something's been going on.
##
## Nothing loads or unloads. Every room is built once, at start, high over the map (y 9000) and
## out of sight: the rooms are drawn on their own render layer, which the camera only shows while
## you're inside, and then shows nothing else (so inside is cheap to draw, and stepping out again
## is instant: the world was never gone). The collision answers questions up there from the room
## you're in alone (collision.gd).
##
## The rooms: two Midtown walk-up flats, a dive bar, a Swedish villa and a Swedish flat (Fyrisstad),
## a Finnish flat with its own sauna (Åbo; F at the stove throws löyly), and the cave.

const Y := 9000.0
const LAYER := 1 << 19             # the rooms
const ME := 1 << 18                # you: the avatar, what you're holding (seen inside and out)
const NEAR := 1.7

static var doors: Array = []       # {p (on the step outside), out, kind, name, sign}

var col: CityCollision
var rooms := {}                    # kind -> {o, i0, i1, floor, spawn, yaw, exit, node, lights, reads, ...}
var inside := ""
var came_from := {}
var _grid := {}
var _P: GeoBuilder
var _E: GeoBuilder
var _O := Vector3.ZERO
var _r: Dictionary
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _fade: ColorRect
var _fade_k := 0.0
var lamp: SpotLight3D              # your head torch (in the cave)
var synth: CarSynth                # the radio, in the bar and the villa
var amb: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _amb_kind := ""
var _amb_t := 0.0
var _lp := [0.0, 0.0, 0.0, 0.0]
var _drip_t := 0.0
var _drip := 0.0
var _whisper := 0.0
var _hiss := 0.0
var _blackout := 0.0
var night := 0.0
var watchers: Array = []           # the cave's robed figures: they turn when you're not looking
var steam: Array = []              # löyly puffs {mi, t}
var bartender: Avatar
var _mat: ShaderMaterial
var _emat: StandardMaterial3D
var _star_mat: StandardMaterial3D

## A door in the world (called while the towns are built).
static func add_door(p: Vector3, out: Vector3, kind: String, name: String, sign := "") -> void:
	doors.append({"p": p + out * 0.75, "door": p, "out": out, "kind": kind, "name": name, "sign": sign})

## The door itself, drawn into a town's mesh: a frame, the door with its glass, a handle, a step.
## base is the foot of the door on the wall, out the wall's outward normal.
static func door_mesh(P: GeoBuilder, base: Vector3, out: Vector3, c: Color, ground := -1e9, w := 1.05, h := 2.15) -> void:
	var right := out.cross(Vector3.UP).normalized()
	var b := base + out * 0.06
	var fr := City.finish(Color(0.92, 0.91, 0.88), "wood")
	c = City.finish(c, "wood")
	var q := func(cx: float, y0: float, hw: float, y1: float, d: float, col: Color) -> void:
		var o := b + out * d
		P.face([o + right * (cx - hw) + Vector3(0, y0, 0), o + right * (cx + hw) + Vector3(0, y0, 0), o + right * (cx + hw) + Vector3(0, y1, 0), o + right * (cx - hw) + Vector3(0, y1, 0)], out, col)
	q.call(0.0, -0.02, w * 0.5 + 0.12, h + 0.14, 0.0, fr)
	q.call(0.0, 0.0, w * 0.5, h, 0.02, c)
	q.call(0.0, h * 0.55, w * 0.32, h * 0.9, 0.03, Color(0.12, 0.16, 0.2))          # the glass
	q.call(w * 0.36, h * 0.45, 0.04, h * 0.5, 0.05, Color(0.75, 0.65, 0.35))      # the handle
	q.call(0.0, h + 0.3, 0.12, h + 0.42, 0.04, Color(1.0, 0.92, 0.7))             # the lamp
	# a step (or steps, down to the ground)
	var top := base.y
	var bot := maxf(ground, top - 1.2) if ground > -1e8 else top - 0.18
	var n := maxi(1, int(ceil((top - bot) / 0.2)))
	for k in n:
		var y := top - (top - bot) * k / n
		var d0 := 0.06 + k * 0.32
		var d1 := d0 + 0.42
		var a0 := base + out * d0
		var a1 := base + out * d1
		var hw := w * 0.5 + 0.35
		P.face([a0 - right * hw + Vector3(0, y, 0) - Vector3(0, base.y, 0), a0 + right * hw + Vector3(0, y, 0) - Vector3(0, base.y, 0),
			a1 + right * hw + Vector3(0, y, 0) - Vector3(0, base.y, 0), a1 - right * hw + Vector3(0, y, 0) - Vector3(0, base.y, 0)], Vector3.UP, City.finish(Color(0.55, 0.54, 0.52), "rock"))
		P.face([a1 - right * hw + Vector3(0, y, 0) - Vector3(0, base.y, 0), a1 + right * hw + Vector3(0, y, 0) - Vector3(0, base.y, 0),
			a1 + right * hw + Vector3(0, y - (top - bot) / n - 0.05, 0) - Vector3(0, base.y, 0), a1 - right * hw + Vector3(0, y - (top - bot) / n - 0.05, 0) - Vector3(0, base.y, 0)], out, City.finish(Color(0.48, 0.47, 0.45), "stone"))

## A rough rock: a squashed, jittered octahedron with a flattened top, flat-shaded.
static func rock(P: GeoBuilder, c: Vector3, s: Vector3, yaw: float, colr: Color, R: RandomNumberGenerator) -> void:
	var B := Basis(Vector3.UP, yaw)
	var ring: Array = []
	for k in 6:
		var a := TAU * k / 6.0 + R.randf_range(-0.2, 0.2)
		var rr := R.randf_range(0.8, 1.15)
		ring.append(c + B * Vector3(cos(a) * s.x * rr, R.randf_range(-0.15, 0.2) * s.y, sin(a) * s.z * rr))
	var top := c + B * Vector3(R.randf_range(-0.2, 0.2) * s.x, s.y, R.randf_range(-0.2, 0.2) * s.z)
	var bot := c - Vector3(0, s.y * 0.9, 0)
	for k in 6:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % 6]
		var shade := colr.lerp(colr.darkened(0.25), R.randf())
		P.face([a, b, top], (a + b) * 0.5 + top - c * 2.0 + Vector3(0, 0.3, 0), shade)
		P.face([b, a, bot], (a + b) * 0.5 + bot - c * 2.0, shade.darkened(0.2))

## Give everything under n the "you" layer as well, so it's seen inside too.
static func tag_me(n: Node) -> void:
	if n is VisualInstance3D: (n as VisualInstance3D).layers |= ME
	for c in n.get_children(): tag_me(c)

static func tag_room(n: Node) -> void:
	if n is VisualInstance3D: (n as VisualInstance3D).layers = LAYER
	for c in n.get_children(): tag_room(c)

func setup(collision: CityCollision) -> void:
	col = collision
	_rng.seed = 6661
	var t0 := Time.get_ticks_msec()
	# the city's own shader, so the rooms get its surfaces: floorboards, plaster, brick, tiles,
	# wood grain, rock (City.finish picks them through the vertex colour's alpha)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/city.gdshader")
	_mat.set_shader_parameter("grime_mode", 2)
	_mat.set_shader_parameter("roughness", 0.8)
	_emat = StandardMaterial3D.new()
	_emat.vertex_color_use_as_albedo = true
	_emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat = StandardMaterial3D.new()
	_star_mat.albedo_color = Color(0.9, 0.05, 0.02)
	_star_mat.emission_enabled = true
	_star_mat.emission = Color(1.0, 0.08, 0.02)
	_star_mat.emission_energy_multiplier = 2.5
	var x := -280.0
	for k in ["flat0", "flat1", "bar", "villa0", "villa1", "sauna", "cave"]:
		_begin(k, Vector3(x, Y, 0.0))
		match k:
			"flat0": _flat(0)
			"flat1": _flat(1)
			"bar": _bar()
			"villa0": _villa(0)
			"villa1": _villa(1)
			"sauna": _sauna()
			"cave": _cave()
		_end()
		x += 90.0
	# the doors: a grid to find them by, and the bars' neon over theirs
	for i in doors.size():
		var d: Dictionary = doors[i]
		var key := Vector2i(floori(d.p.x / 16.0), floori(d.p.z / 16.0))
		if not _grid.has(key): _grid[key] = []
		_grid[key].append(i)
		if d.sign != "":
			var l := Label3D.new()
			l.text = d.sign
			l.font_size = 72
			l.pixel_size = 0.006
			l.modulate = Color(1.0, 0.25, 0.55)
			l.outline_modulate = Color(0.5, 0.0, 0.2)
			l.outline_size = 14
			l.shaded = false
			l.double_sided = false
			add_child(l)
			l.global_position = (d.door as Vector3) + Vector3(0, 2.95, 0) + (d.out as Vector3) * 0.12
			l.look_at(l.global_position + (d.out as Vector3), Vector3.UP)
			l.rotate_object_local(Vector3.UP, PI)
			l.visibility_range_end = 250.0
	# the fade, the head torch, the sounds
	var cl := CanvasLayer.new()
	cl.layer = 30
	add_child(cl)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_fade)
	synth = CarSynth.new()
	add_child(synth)
	amb = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050
	gen.buffer_length = 0.25
	amb.stream = gen
	amb.volume_db = -6.0
	add_child(amb)
	print("  interiors: %d rooms, %d doors, %d ms" % [rooms.size(), doors.size(), Time.get_ticks_msec() - t0])

func make_lamp(cam: Camera3D) -> void:
	lamp = SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.95, 0.85)
	lamp.light_energy = 3.0
	lamp.spot_range = 28.0
	lamp.spot_angle = 26.0
	lamp.spot_attenuation = 0.8
	lamp.shadow_enabled = true
	lamp.light_cull_mask = LAYER | ME
	lamp.position = Vector3(0.15, 0.1, 0.0)
	lamp.visible = false
	lamp.layers = LAYER | ME
	cam.add_child(lamp)

# ---------------------------------------------------------------- finding doors, going in and out
func door_near(me: Vector3) -> int:
	if inside != "": return -1
	var best := -1
	var bd := NEAR
	var c := Vector2i(floori(me.x / 16.0), floori(me.z / 16.0))
	for j in range(c.y - 1, c.y + 2):
		for i in range(c.x - 1, c.x + 2):
			for di in _grid.get(Vector2i(i, j), []):
				var d: Dictionary = doors[di]
				var dd := Vector2(me.x - d.p.x, me.z - d.p.z).length()
				if dd < bd and absf(me.y - d.p.y) < 2.5:
					bd = dd
					best = di
	return best

## What F does here, inside: "exit", "read:N", "loyly", or "".
func interaction(me: Vector3) -> String:
	if inside == "": return ""
	var r: Dictionary = rooms[inside]
	if Vector2(me.x, me.z).distance_to(Vector2(r.exit.x, r.exit.z)) < 1.5: return "exit"
	for i in r.reads.size():
		var rd: Dictionary = r.reads[i]
		if Vector2(me.x, me.z).distance_to(Vector2(rd.p.x, rd.p.z)) < 1.6: return "read:%d" % i
	if r.has("kiuas") and Vector2(me.x, me.z).distance_to(Vector2(r.kiuas.x, r.kiuas.z)) < 1.7: return "loyly"
	return ""

func hint(me: Vector3) -> String:
	var w := interaction(me)
	if w == "exit": return "F / E: go back out" + (" (into the daylight)" if inside == "cave" else "")
	if w.begins_with("read:"): return "F / E: read: " + rooms[inside].reads[int(w.substr(5))].title
	if w == "loyly": return "F / E: throw water on the stones (löyly)"
	return rooms[inside].name + ("  ·  your head torch is on" if inside == "cave" else "")

func door_hint(i: int) -> String:
	var d: Dictionary = doors[i]
	return "F / E: go in (%s)" % d.name

## In through door i: you, the camera, the collision all go up to the room.
func enter(i: int, player: Player, cam: Camera3D) -> void:
	var d: Dictionary = doors[i]
	var kind: String = d.kind
	if not rooms.has(kind): return
	came_from = d
	inside = kind
	var r: Dictionary = rooms[kind]
	col.set_room(r)
	r.node.visible = true
	player.x = r.spawn.x; player.y = r.spawn.y; player.z = r.spawn.z
	player.vx = 0; player.vy = 0; player.vz = 0
	player.ground = true
	player.yaw = r.yaw
	player.pitch = 0.0
	cam.cull_mask = LAYER | ME
	if lamp: lamp.visible = kind == "cave"
	synth.radio_on = r.get("radio", false)
	synth.volume = 0.45
	synth.active = synth.radio_on
	_amb_kind = r.get("amb", "")
	amb.play()
	_pb = amb.get_stream_playback()
	_fade_k = 1.0
	if bartender: bartender.visible = kind == "bar"

func leave(player: Player, cam: Camera3D) -> void:
	if inside == "": return
	rooms[inside].node.visible = false
	inside = ""
	col.clear_room()
	var d := came_from
	var out: Vector3 = d.out
	var p: Vector3 = d.p
	player.x = p.x; player.z = p.z
	player.y = col.floor_y(p.x, p.z, p.y + 1.5)
	player.vx = 0; player.vy = 0; player.vz = 0
	player.ground = true
	player.yaw = atan2(-out.x, -out.z)
	player.pitch = 0.0
	cam.cull_mask = 0xFFFFF & ~LAYER
	if lamp: lamp.visible = false
	synth.active = false
	synth.radio_on = false
	amb.stop()
	_amb_kind = ""
	_fade_k = 1.0

func read(i: int) -> Dictionary:
	var rd: Dictionary = rooms[inside].reads[i]
	if rd.get("scare", false) and _blackout <= 0.0:
		_blackout = 2.6
		_whisper = 1.0
	return rd

func loyly() -> void:
	_hiss = 1.0
	var k: Vector3 = rooms[inside].kiuas
	for n in 6:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.25; sm.height = 0.5; sm.radial_segments = 8; sm.rings = 4
		mi.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.95, 0.95, 0.35)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		mi.layers = LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = k + Vector3(_rng.randf_range(-0.2, 0.2), 0.9 + n * 0.08, _rng.randf_range(-0.2, 0.2))
		steam.append({"mi": mi, "t": -n * 0.12, "v": Vector3(_rng.randf_range(-0.3, 0.3), 1.1, _rng.randf_range(-0.3, 0.3))})

# ---------------------------------------------------------------- every frame
func update(dt: float, cam: Camera3D, me: Vector3) -> void:
	_t += dt
	_fade_k = maxf(0.0, _fade_k - dt * 2.5)
	_fade.color.a = _fade_k
	if inside == "": return
	var r: Dictionary = rooms[inside]
	_blackout = maxf(0.0, _blackout - dt)
	# lights: candles and torches flicker, the telly flickers, the pentagram breathes
	for L in r.lights:
		var l: Light3D = L.l
		var e: float = L.e
		match L.f:
			"candle": e *= 0.82 + 0.18 * sin(_t * 13.0 + L.ph) * sin(_t * 7.3 + L.ph * 2.0) + _rng.randf_range(-0.06, 0.06)
			"tv": e *= 0.75 + 0.25 * sin(_t * 3.1 + sin(_t * 0.7) * 4.0)
			"red": e *= 0.7 + 0.3 * sin(_t * 1.4)
			"window": e *= night if L.get("night", false) else 1.0 - night * 0.8
		if inside == "cave" and _blackout > 0.0 and L.f in ["candle", "red"]: e *= 0.0 if _blackout > 0.6 else (0.6 - _blackout)
		l.light_energy = e
	if inside == "cave":
		_star_mat.emission_energy_multiplier = (2.0 + 1.2 * sin(_t * 1.4)) * (0.15 if _blackout > 0.6 else 1.0)
		# the figures round the circle turn to you while your back's turned
		var fwd := -cam.global_basis.z
		for w in watchers:
			var n: Node3D = w
			var to := me - n.global_position
			to.y = 0
			var seen := fwd.dot((n.global_position - cam.global_position).normalized()) > 0.35
			if not seen and to.length() > 0.5:
				var want := atan2(to.x, to.z)
				n.rotation.y = lerp_angle(n.rotation.y, want, minf(1.0, dt * 1.5))
		var cc: Vector3 = r.chamber
		_whisper = maxf(_whisper - dt * 0.25, clampf(1.0 - me.distance_to(cc) / 14.0, 0.0, 0.5))
	if bartender and inside == "bar":
		bartender.animate(dt, bartender.global_position, Vector3.ZERO, true, false, false)
	for s in steam.duplicate():
		s.t += dt
		var mi: MeshInstance3D = s.mi
		if s.t > 0.0:
			mi.global_position += (s.v as Vector3) * dt
			mi.scale = Vector3.ONE * (1.0 + s.t * 2.5)
			(mi.material_override as StandardMaterial3D).albedo_color.a = 0.35 * maxf(0.0, 1.0 - s.t / 2.2)
		if s.t > 2.2:
			mi.queue_free()
			steam.erase(s)
	_hiss = maxf(0.0, _hiss - dt * 0.5)
	_fill_audio()

## The rooms' sounds, made here: the cave's drone, its drips and the whispering; a fridge's hum
## and the city through the glass; the sauna stove's hiss.
func _fill_audio() -> void:
	if _pb == null: return
	var n := _pb.get_frames_available()
	var dt := 1.0 / 22050.0
	for i in n:
		_amb_t += dt
		var t := _amb_t
		var noise := _rng.randf() * 2.0 - 1.0
		var o := 0.0
		match _amb_kind:
			"cave":
				o += (sin(t * TAU * 41.0) + sin(t * TAU * 43.3) * 0.8 + sin(t * TAU * 61.7) * 0.3) * 0.12
				_lp[0] += (noise - _lp[0]) * 0.01
				o += _lp[0] * 0.9
				_drip_t -= dt
				if _drip_t <= 0.0:
					_drip_t = _rng.randf_range(0.6, 3.5)
					_drip = 1.0
				_drip *= 0.9993
				o += sin(t * TAU * (1400.0 + 900.0 * _drip)) * pow(_drip, 6.0) * 0.25
				if _whisper > 0.01:
					# breathy formants, swelling and fading: words you can't quite catch
					_lp[1] += (noise - _lp[1]) * 0.35
					_lp[2] += (_lp[1] - _lp[2]) * 0.2
					var env := maxf(0.0, sin(t * 2.3) * sin(t * 0.37 + 1.0))
					o += (_lp[1] - _lp[2]) * env * _whisper * 1.4
			"flat":
				o += sin(t * TAU * 50.0) * 0.02 + sin(t * TAU * 100.0) * 0.012
				_lp[0] += (noise - _lp[0]) * 0.004
				o += _lp[0] * 1.2
			"sauna":
				_lp[0] += (noise - _lp[0]) * 0.006
				o += _lp[0] * 0.6
				if _hiss > 0.01:
					_lp[3] += (noise - _lp[3]) * 0.6
					o += (noise - _lp[3]) * _hiss * 0.5
			_:
				_lp[0] += (noise - _lp[0]) * 0.005
				o += _lp[0] * 0.5
		_pb.push_frame(Vector2(o, o) * 0.8)

# ---------------------------------------------------------------- building rooms
func _begin(kind: String, o: Vector3) -> void:
	_O = o
	_P = GeoBuilder.new()
	_E = GeoBuilder.new()
	var node := Node3D.new()
	add_child(node)
	_r = {"o": o, "i0": col.room_count(), "floor": Y, "lights": [], "reads": [], "node": node, "name": kind}
	rooms[kind] = _r

func _end() -> void:
	_r.i1 = col.room_count()
	var node: Node3D = _r.node
	var mi := MeshInstance3D.new()
	mi.mesh = _P.to_mesh()
	mi.material_override = _mat
	node.add_child(mi)
	var em := MeshInstance3D.new()
	em.mesh = _E.to_mesh()
	em.material_override = _emat
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(em)
	tag_room(node)
	for L in _r.lights: (L.l as Light3D).light_cull_mask = LAYER | ME
	node.visible = false

## A box in room coordinates (x along, y up from the floor, z in); solid unless told otherwise.
func _b(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, c: Color, solid := true) -> void:
	_P.box(_O.x + minf(x0, x1), _O.y + minf(y0, y1), _O.z + minf(z0, z1), _O.x + maxf(x0, x1), _O.y + maxf(y0, y1), _O.z + maxf(z0, z1), c)
	if solid: col.add_room_box(_O.x + x0, _O.z + z0, _O.x + x1, _O.z + z1, _O.y + minf(y0, y1), _O.y + maxf(y0, y1))

## A glowing box (lamps, screens, neon, flames).
func _e(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, c: Color) -> void:
	_E.box(_O.x + minf(x0, x1), _O.y + minf(y0, y1), _O.z + minf(z0, z1), _O.x + maxf(x0, x1), _O.y + maxf(y0, y1), _O.z + maxf(z0, z1), c)

## A wall along x (at z) or along z (at x), with gaps [from, to] for doorways.
func _wall_x(z: float, x0: float, x1: float, h: float, c: Color, gaps := []) -> void:
	var cuts := [x0]
	for g in gaps: cuts.append_array([g[0], g[1]])
	cuts.append(x1)
	for k in range(0, cuts.size(), 2):
		if cuts[k + 1] - cuts[k] > 0.01: _b(cuts[k], 0.0, z - 0.08, cuts[k + 1], h, z + 0.08, c)
	for g in gaps: _b(g[0], 2.15, z - 0.08, g[1], h, z + 0.08, c, false)

func _wall_z(x: float, z0: float, z1: float, h: float, c: Color, gaps := []) -> void:
	var cuts := [z0]
	for g in gaps: cuts.append_array([g[0], g[1]])
	cuts.append(z1)
	for k in range(0, cuts.size(), 2):
		if cuts[k + 1] - cuts[k] > 0.01: _b(x - 0.08, 0.0, cuts[k], x + 0.08, h, cuts[k + 1], c)
	for g in gaps: _b(x - 0.08, 2.15, g[0], x + 0.08, h, g[1], c, false)

## The shell: floor, ceiling, four walls; the way out on the near wall (z = 0) at ex.
func _shell(W: float, D: float, h: float, floor_c: Color, wall_c: Color, ceil_c: Color, ex: float, door_c := Color(0.35, 0.22, 0.14)) -> void:
	_b(0, -0.3, 0, W, 0.0, D, floor_c)
	_b(0, h, 0, W, h + 0.3, D, ceil_c)
	_wall_x(0.0, -0.08, W + 0.08, h, wall_c)
	_wall_x(D, -0.08, W + 0.08, h, wall_c)
	_wall_z(0.0, 0.0, D, h, wall_c)
	_wall_z(W, 0.0, D, h, wall_c)
	# the door you came in by, shut behind you
	_b(ex - 0.55, 0.0, 0.08, ex + 0.55, 2.12, 0.13, City.finish(door_c, "wood"), false)
	_b(ex + 0.32, 1.0, 0.13, ex + 0.42, 1.06, 0.18, Color(0.8, 0.7, 0.4), false)
	_r.exit = _O + Vector3(ex, 0, 0.6)
	_r.spawn = _O + Vector3(ex, 0.02, 1.1)
	_r.yaw = PI              # facing in (+z)

func _light(x: float, y: float, z: float, c: Color, e: float, rng: float, shadow := false, f := "") -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	l.position = _O + Vector3(x, y, z)
	(_r.node as Node3D).add_child(l)
	_r.lights.append({"l": l, "e": e, "f": f, "ph": _rng.randf() * TAU})
	return l

func _read(x: float, z: float, title: String, body: String, sig: String, scare := false) -> void:
	_r.reads.append({"p": _O + Vector3(x, 0, z), "title": title, "body": body, "sig": sig, "scare": scare})

## Books on a shelf from x0 to x1 at height y, depth z0..z1.
func _books(x0: float, x1: float, y: float, z0: float, z1: float, along_x := true) -> void:
	var cols := [Color(0.55, 0.12, 0.1), Color(0.12, 0.25, 0.45), Color(0.15, 0.35, 0.2), Color(0.8, 0.7, 0.45), Color(0.2, 0.2, 0.22), Color(0.75, 0.4, 0.15), Color(0.9, 0.88, 0.82)]
	var p := x0 + 0.02
	while p < x1 - 0.06:
		var w := _rng.randf_range(0.025, 0.06)
		var h := _rng.randf_range(0.18, 0.3)
		var c: Color = cols[_rng.randi() % cols.size()]
		if along_x: _b(p, y, z0, p + w, y + h, z1, c, false)
		else: _b(z0, y, p, z1, y + h, p + w, c, false)
		p += w + 0.004
		if _rng.randf() < 0.06: p += 0.12

## A chair at (x, z), seat 0.45 up, facing f (+1: +z, -1: -z).
func _chair(x: float, z: float, f: float, c: Color) -> void:
	_b(x - 0.22, 0.42, z - 0.22, x + 0.22, 0.47, z + 0.22, c)
	for lx in [-0.18, 0.18]:
		for lz in [-0.18, 0.18]: _b(x + lx - 0.02, 0.0, z + lz - 0.02, x + lx + 0.02, 0.42, z + lz + 0.02, c.darkened(0.2), false)
	_b(x - 0.22, 0.47, z - f * 0.22 - 0.025, x + 0.22, 0.95, z - f * 0.22 + 0.025, c, false)

func _rug(x0: float, z0: float, x1: float, z1: float, cols: Array, stripes_along_x := true) -> void:
	var n := cols.size() * 3
	for k in n:
		var c: Color = cols[k % cols.size()]
		if stripes_along_x:
			var a := lerpf(z0, z1, float(k) / n)
			_b(x0, 0.0, a, x1, 0.012, a + (z1 - z0) / n, c, false)
		else:
			var a := lerpf(x0, x1, float(k) / n)
			_b(a, 0.0, z0, a + (x1 - x0) / n, 0.012, z1, c, false)

## A window onto a lit city at night or the day outside: a glowing pane in a frame.
func _window(x0: float, x1: float, y0: float, y1: float, z: float, day: Color, kind := "city") -> void:
	_b(x0 - 0.08, y0 - 0.08, z - 0.02, x1 + 0.08, y1 + 0.08, z + 0.04, Color(0.92, 0.92, 0.9), false)
	# the view: sky, then buildings (or trees) with a few lit windows
	_e(x0, y0, z + 0.045, x1, y1, z + 0.05, day)
	var n := int((x1 - x0) / 0.18)
	for k in n:
		var bx := x0 + k * (x1 - x0) / n
		var top := y0 + (y1 - y0) * (_rng.randf_range(0.3, 0.85) if kind == "city" else _rng.randf_range(0.2, 0.45))
		var bc := Color(0.25, 0.27, 0.32) if kind == "city" else Color(0.18, 0.32, 0.18)
		_e(bx, y0, z + 0.052, bx + (x1 - x0) / n, top, z + 0.054, bc)
		if kind == "city":
			for w in 3:
				if _rng.randf() < 0.4:
					var wy := lerpf(y0 + 0.05, top - 0.05, _rng.randf())
					_e(bx + 0.03, wy, z + 0.056, bx + 0.07, wy + 0.04, z + 0.058, Color(1.0, 0.85, 0.5))
	_b(x0 + (x1 - x0) * 0.5 - 0.025, y0, z + 0.04, x0 + (x1 - x0) * 0.5 + 0.025, y1, z + 0.07, Color(0.92, 0.92, 0.9), false)
	_b(x0 - 0.12, y0 - 0.12, z, x1 + 0.12, y0 - 0.06, z + 0.2, Color(0.92, 0.92, 0.9), false)     # the sill

# ---------------------------------------------------------------- Midtown: the walk-up flats
func _flat(v: int) -> void:
	_r.name = ["Apartment 3B, a walk-up", "Apartment 5F, under the roof"][v]
	_r.amb = "flat"
	var W := 12.0
	var D := 9.0
	var h := 2.9
	var floor_c := City.finish(Color(0.5, 0.33, 0.2) if v == 0 else Color(0.45, 0.4, 0.36), "planks")
	var wall := City.finish(Color(0.88, 0.84, 0.74) if v == 0 else Color(0.82, 0.83, 0.84), "render")
	_shell(W, D, h, floor_c, wall, Color(0.92, 0.92, 0.9), 1.0)
	if v == 1:
		# exposed brick along the living room's long wall
		_b(0.09, 0.0, 0.0, 0.12, h, D, City.finish(Color(0.52, 0.24, 0.17), "brick"), false)
	# the inner walls: the bedroom and the bathroom off the living room, through doorways
	_wall_z(7.5, 0.0, D, h, wall, [[2.0, 3.0], [6.5, 7.4]])
	_wall_x(5.5, 7.5, W, h, wall)
	# living room: the TV on its stand by the near wall, the sofa facing it, the coffee table
	_b(3.0, 0.0, 0.15, 5.0, 0.45, 0.6, Color(0.2, 0.17, 0.15))
	_b(3.3, 0.6, 0.25, 4.7, 1.4, 0.3, Color(0.05, 0.05, 0.06), false)
	_e(3.35, 0.65, 0.305, 4.65, 1.35, 0.31, Color(0.35, 0.5, 0.7))
	_light(4.0, 1.0, 0.9, Color(0.55, 0.7, 1.0), 0.6, 4.0, false, "tv")
	var sofa := Color(0.3, 0.38, 0.45) if v == 0 else Color(0.55, 0.35, 0.2)
	_b(2.2, 0.0, 3.5, 5.8, 0.45, 4.4, sofa)
	_b(2.2, 0.45, 4.15, 5.8, 0.95, 4.45, sofa.darkened(0.1))
	_b(2.0, 0.0, 3.5, 2.25, 0.7, 4.45, sofa.darkened(0.15))
	_b(5.75, 0.0, 3.5, 6.0, 0.7, 4.45, sofa.darkened(0.15))
	for k in 3: _b(2.4 + k * 1.15, 0.45, 3.6, 3.4 + k * 1.15, 0.55, 4.1, sofa.lightened(0.06), false)
	_b(2.6, 0.55, 3.95, 3.0, 0.9, 4.1, Color(0.85, 0.6, 0.2), false)              # a cushion
	_rug(2.4, 1.2, 5.6, 3.3, [Color(0.6, 0.15, 0.12), Color(0.85, 0.75, 0.55), Color(0.2, 0.25, 0.4)])
	_b(3.2, 0.0, 1.9, 4.8, 0.42, 2.7, City.finish(Color(0.42, 0.27, 0.15), "wood"))
	_b(3.5, 0.42, 2.1, 3.8, 0.45, 2.35, Color(0.9, 0.9, 0.85), false)            # a magazine
	_b(4.3, 0.42, 2.2, 4.4, 0.52, 2.3, Color(0.95, 0.95, 0.95), false)          # a mug
	# the bookcase along the side wall, full
	_b(0.1, 0.0, 1.8, 0.45, 2.0, 4.2, City.finish(Color(0.45, 0.3, 0.17), "wood"))
	for sh in 5:
		_b(0.45, 0.05 + sh * 0.4, 1.8, 0.46, 0.07 + sh * 0.4, 4.2, Color(0.35, 0.22, 0.12), false)
		_books(1.85, 4.15, 0.08 + sh * 0.4, 0.5, 0.75, false)
	# an armchair, a floor lamp, plants, the window and radiator
	_b(6.0, 0.0, 1.5, 6.9, 0.45, 2.4, Color(0.55, 0.45, 0.3))
	_b(6.75, 0.45, 1.5, 6.95, 0.95, 2.4, Color(0.5, 0.4, 0.27), false)
	_b(1.9, 0.0, 4.6, 2.0, 1.6, 4.7, Color(0.15, 0.15, 0.15))
	_e(1.75, 1.55, 4.45, 2.15, 1.8, 4.85, Color(1.0, 0.9, 0.7))
	_light(1.95, 1.7, 4.3, Color(1.0, 0.82, 0.6), 1.2, 6.0, false)
	for pz in [0.6, 4.8]:
		_b(6.6, 0.0, pz, 7.1, 0.4, pz + 0.5, Color(0.55, 0.3, 0.2))
		_b(6.55, 0.4, pz - 0.05, 7.15, 1.1, pz + 0.55, Color(0.2, 0.45, 0.2), false)
	_window(5.4, 7.2, 0.95, 2.4, 0.08, Color(0.6, 0.75, 0.9))
	_b(5.5, 0.15, 0.1, 7.1, 0.75, 0.22, Color(0.85, 0.85, 0.85))
	# the kitchen along the back wall: cabinets, the worktop, the stove, the sink, the fridge
	var cab := Color(0.85, 0.82, 0.75) if v == 0 else Color(0.2, 0.3, 0.32)
	_b(0.2, 0.0, 8.35, 5.8, 0.88, 9.0, cab)
	_b(0.15, 0.88, 8.3, 5.85, 0.93, 9.0, Color(0.3, 0.3, 0.32) if v == 0 else City.finish(Color(0.75, 0.6, 0.42), "wood"), false)
	_b(0.2, 0.93, 8.92, 5.8, 1.5, 8.95, City.finish(Color(0.9, 0.9, 0.88) if v == 0 else Color(0.25, 0.32, 0.3), "tiles"), false)    # the splashback
	for k in 7: _b(0.25 + k * 0.8, 0.1, 8.33, 0.95 + k * 0.8, 0.8, 8.35, cab.darkened(0.08), false)
	_b(0.2, 1.5, 8.65, 5.8, 2.2, 9.0, cab)
	_b(2.2, 0.93, 8.45, 2.8, 0.95, 8.95, Color(0.1, 0.1, 0.1), false)              # the hob
	for rx in [2.35, 2.65]:
		for rz in [8.58, 8.82]: _b(rx - 0.08, 0.95, rz - 0.08, rx + 0.08, 0.96, rz + 0.08, Color(0.25, 0.25, 0.25), false)
	_b(3.6, 0.9, 8.5, 4.3, 0.94, 8.9, Color(0.65, 0.67, 0.7), false)              # the sink
	_b(3.9, 0.94, 8.88, 3.95, 1.2, 8.93, Color(0.7, 0.7, 0.72), false)
	_b(1.0, 0.93, 8.55, 1.25, 1.2, 8.8, Color(0.8, 0.1, 0.1), false)              # a red kettle
	_b(6.0, 0.0, 8.25, 6.85, 1.9, 9.0, Color(0.93, 0.93, 0.92))                   # the fridge
	_b(6.75, 0.9, 8.2, 6.8, 1.5, 8.25, Color(0.6, 0.6, 0.6), false)
	_b(6.2, 1.3, 8.24, 6.45, 1.5, 8.25, Color(1.0, 0.95, 0.5), false)            # a note under a magnet
	_read(6.4, 7.8, "a note on the fridge", ["RENT DUE 1st. Super says the boiler's 'fine'.\nDeli on the corner does a good egg-and-cheese.\nCall Mom.", "Plant guy Thursday.\nThe roof door's open again — tell 4A.\nDon't forget: Mike's birthday, the bar downstairs, 9pm."][v], ["— M.", "— J."][v])
	# the table and its chairs, a pendant lamp over it
	_b(1.5, 0.72, 6.1, 3.1, 0.77, 7.1, City.finish(Color(0.5, 0.33, 0.2), "wood"))
	for lx in [1.6, 3.0]:
		for lz in [6.2, 7.0]: _b(lx - 0.03, 0.0, lz - 0.03, lx + 0.03, 0.72, lz + 0.03, Color(0.35, 0.22, 0.12))
	for cx in [1.9, 2.7]:
		_chair(cx, 5.75, 1.0, Color(0.3, 0.2, 0.12))
		_chair(cx, 7.45, -1.0, Color(0.3, 0.2, 0.12))
	_b(2.15, 0.77, 6.45, 2.45, 0.85, 6.75, Color(0.9, 0.6, 0.15), false)          # a fruit bowl
	_b(2.29, 1.9, 6.59, 2.31, h, 6.61, Color(0.1, 0.1, 0.1), false)
	_e(2.05, 1.75, 6.35, 2.55, 1.9, 6.85, Color(1.0, 0.85, 0.6))
	_light(2.3, 1.7, 6.6, Color(1.0, 0.85, 0.65), 1.4, 7.0, true)
	_light(3.8, 2.6, 2.6, Color(1.0, 0.9, 0.78), 1.0, 9.0, true)
	# the bedroom: the bed, the nightstand and its lamp, the wardrobe, a desk with a laptop
	var duvet := Color(0.75, 0.78, 0.82) if v == 0 else Color(0.55, 0.15, 0.15)
	_b(10.2, 0.0, 0.3, 11.85, 0.5, 2.45, Color(0.35, 0.25, 0.18))
	_b(10.25, 0.5, 0.75, 11.8, 0.62, 2.4, duvet)
	_b(10.35, 0.5, 0.35, 11.7, 0.66, 0.72, Color(0.95, 0.95, 0.95), false)
	_b(10.2, 0.0, 0.15, 11.85, 1.1, 0.3, Color(0.3, 0.2, 0.14))
	_b(9.55, 0.0, 0.25, 10.1, 0.55, 0.75, Color(0.4, 0.28, 0.18))
	_e(9.7, 0.55, 0.4, 9.95, 0.85, 0.6, Color(1.0, 0.85, 0.6))
	_light(9.8, 0.9, 0.7, Color(1.0, 0.8, 0.55), 0.8, 4.0, false)
	_b(7.7, 0.0, 4.8, 9.3, 2.2, 5.4, Color(0.75, 0.72, 0.68))
	_b(10.7, 0.72, 4.75, 11.9, 0.76, 5.4, Color(0.85, 0.85, 0.85))
	_b(10.75, 0.0, 4.8, 10.8, 0.72, 5.35, Color(0.85, 0.85, 0.85), false)
	_b(11.8, 0.0, 4.8, 11.85, 0.72, 5.35, Color(0.85, 0.85, 0.85), false)
	_b(11.0, 0.76, 4.95, 11.5, 0.78, 5.3, Color(0.2, 0.2, 0.22), false)
	_e(11.0, 0.78, 5.28, 11.5, 1.08, 5.3, Color(0.4, 0.55, 0.85))
	_chair(11.25, 4.3, 1.0, Color(0.15, 0.15, 0.15))
	_e(8.2, 1.3, 0.09, 9.2, 2.3, 0.1, [Color(0.9, 0.45, 0.2), Color(0.25, 0.6, 0.65)][v])     # a poster
	_light(9.8, 2.6, 2.8, Color(1.0, 0.9, 0.8), 0.6, 6.0, false)
	# the bathroom: tub, toilet, basin and mirror, tiles
	_b(7.6, 0.0, 8.88, W - 0.1, 1.6, 8.92, City.finish(Color(0.9, 0.94, 0.96), "tiles"), false)
	_b(7.6, 0.0, 5.6, W - 0.1, 0.005, 8.9, City.finish(Color(0.75, 0.78, 0.8), "tiles"), false)
	_b(9.7, 0.0, 7.9, 11.9, 0.55, 8.9, Color(0.97, 0.97, 0.97))
	_b(9.8, 0.4, 8.0, 11.8, 0.5, 8.8, Color(0.55, 0.75, 0.85), false)
	_b(8.0, 0.0, 8.3, 8.45, 0.42, 8.9, Color(0.97, 0.97, 0.97))
	_b(8.0, 0.42, 8.7, 8.45, 0.8, 8.9, Color(0.97, 0.97, 0.97))
	_b(10.9, 0.75, 5.62, 11.5, 0.85, 6.05, Color(0.97, 0.97, 0.97))
	_b(11.1, 0.0, 5.62, 11.3, 0.75, 5.8, Color(0.97, 0.97, 0.97))
	_b(10.95, 1.2, 5.6, 11.45, 1.8, 5.62, Color(0.7, 0.78, 0.82), false)
	_light(9.8, 2.6, 7.2, Color(0.9, 0.95, 1.0), 0.7, 5.0, false)

# ---------------------------------------------------------------- Midtown: the bar
func _bar() -> void:
	_r.name = "The Ninth Circle, a dive bar"
	_r.radio = true
	_r.amb = "bar"
	var W := 14.0
	var D := 11.0
	var h := 3.4
	_shell(W, D, h, Color(0.15, 0.12, 0.1), City.finish(Color(0.42, 0.2, 0.14), "brick"), Color(0.1, 0.09, 0.08), 1.0, Color(0.5, 0.1, 0.1))
	# the floor: black and white tiles
	for i in int(W / 0.6):
		for j in int(D / 0.6):
			if (i + j) % 2 == 0: _b(i * 0.6, 0.0, j * 0.6, i * 0.6 + 0.6, 0.005, j * 0.6 + 0.6, Color(0.75, 0.72, 0.65), false)
	# wainscoting
	_b(0.09, 0.0, 0.0, 0.13, 1.1, D, City.finish(Color(0.3, 0.18, 0.1), "wood"), false)
	_b(0.0, 0.0, D - 0.13, W, 1.1, D - 0.09, City.finish(Color(0.3, 0.18, 0.1), "wood"), false)
	# the bar: a long counter, a brass rail, stools; the back bar's bottles lit from below
	var wood := City.finish(Color(0.32, 0.16, 0.08), "wood")
	_b(10.0, 0.0, 1.6, 10.8, 1.1, 9.2, wood)
	_b(9.85, 1.1, 1.5, 10.9, 1.16, 9.3, Color(0.2, 0.1, 0.05))
	_b(9.75, 0.2, 1.6, 9.8, 0.24, 9.2, Color(0.8, 0.65, 0.3), false)
	for k in 8:
		var sz := 2.0 + k * 0.9
		_b(9.1, 0.0, sz - 0.04, 9.18, 0.75, sz + 0.04, Color(0.5, 0.5, 0.5), false)
		_b(8.9, 0.72, sz - 0.2, 9.35, 0.8, sz + 0.2, Color(0.6, 0.08, 0.08))
	_b(13.4, 0.0, 1.0, 13.9, 1.0, 10.0, wood.darkened(0.2))
	_b(13.8, 1.0, 1.0, 13.9, 3.0, 10.0, Color(0.55, 0.58, 0.6), false)          # the mirror
	for sh in 3:
		var sy := 1.25 + sh * 0.5
		_b(13.45, sy - 0.04, 1.0, 13.85, sy, 10.0, wood, false)
		_e(13.75, sy, 1.0, 13.8, sy + 0.02, 10.0, Color(1.0, 0.6, 0.2))
		var bz := 1.1
		while bz < 9.8:
			var c: Color = [Color(0.2, 0.35, 0.15), Color(0.5, 0.25, 0.08), Color(0.85, 0.85, 0.9), Color(0.6, 0.1, 0.1), Color(0.15, 0.15, 0.2)][_rng.randi() % 5]
			var bh := _rng.randf_range(0.25, 0.38)
			_b(13.55, sy, bz, 13.65, sy + bh, bz + 0.09, c, false)
			_b(13.58, sy + bh, bz + 0.03, 13.62, sy + bh + 0.08, bz + 0.06, c, false)
			bz += _rng.randf_range(0.12, 0.22)
	_light(13.0, 1.4, 5.5, Color(1.0, 0.6, 0.3), 1.2, 6.0, false)
	# taps, glasses on the counter
	for k in 4: _b(10.3, 1.16, 4.0 + k * 0.3, 10.36, 1.5, 4.06 + k * 0.3, Color(0.8, 0.7, 0.4), false)
	for k in 5: _b(10.15, 1.16, 6.0 + k * 0.6, 10.25, 1.3, 6.1 + k * 0.6, Color(0.95, 0.75, 0.3), false)
	# booths along the left wall: tables between high-backed red benches
	for k in 3:
		var bz := 2.0 + k * 2.8
		_b(0.15, 0.0, bz, 1.6, 0.45, bz + 0.5, Color(0.55, 0.06, 0.06))
		_b(0.15, 0.45, bz, 1.6, 1.25, bz + 0.15, Color(0.5, 0.05, 0.05), false)
		_b(0.15, 0.0, bz + 1.6, 1.6, 0.45, bz + 2.1, Color(0.55, 0.06, 0.06))
		_b(0.15, 0.45, bz + 1.95, 1.6, 1.25, bz + 2.1, Color(0.5, 0.05, 0.05), false)
		_b(0.2, 0.72, bz + 0.6, 1.4, 0.76, bz + 1.5, wood)
		_e(0.25, 1.6, bz + 0.95, 0.35, 1.75, bz + 1.15, Color(1.0, 0.7, 0.4))
		_light(0.5, 1.6, bz + 1.05, Color(1.0, 0.65, 0.35), 0.7, 3.5, false, "candle")
	# the pool table under its lamp
	_b(4.2, 0.0, 4.8, 6.6, 0.8, 6.2, wood)
	_b(4.35, 0.8, 4.95, 6.45, 0.82, 6.05, Color(0.08, 0.4, 0.2), false)
	for bx in 7:
		var c: Color = [Color(0.95, 0.85, 0.2), Color(0.1, 0.2, 0.7), Color(0.8, 0.1, 0.1), Color(0.4, 0.1, 0.5), Color(0.95, 0.5, 0.1), Color(0.1, 0.45, 0.2), Color(0.95, 0.95, 0.95)][bx]
		var px := 4.9 + _rng.randf() * 1.2
		var pz := 5.1 + _rng.randf() * 0.8
		_b(px - 0.03, 0.82, pz - 0.03, px + 0.03, 0.88, pz + 0.03, c, false)
	_b(4.6, 1.85, 5.3, 6.2, 1.95, 5.7, Color(0.1, 0.25, 0.12), false)
	_e(4.65, 1.84, 5.35, 6.15, 1.85, 5.65, Color(1.0, 0.95, 0.75))
	_light(5.4, 1.75, 5.5, Color(1.0, 0.95, 0.8), 2.0, 5.0, true)
	_b(1.95, 0.0, 9.2, 1.99, 1.5, 9.25, wood, false)                              # cues on the wall
	# the jukebox, the dartboard, neon in the window
	_b(3.0, 0.0, 10.3, 3.9, 1.6, 10.9, Color(0.5, 0.2, 0.1))
	_e(3.1, 0.9, 10.28, 3.8, 1.5, 10.3, Color(0.9, 0.5, 0.95))
	_e(3.1, 0.3, 10.28, 3.8, 0.8, 10.3, Color(1.0, 0.75, 0.2))
	_light(3.45, 1.1, 9.9, Color(1.0, 0.4, 0.8), 0.8, 4.0, false)
	_b(7.0, 1.4, 10.87, 7.5, 1.9, 10.91, Color(0.1, 0.1, 0.1), false)
	_e(7.15, 1.55, 10.85, 7.35, 1.75, 10.86, Color(0.85, 0.15, 0.1))
	_window(4.0, 7.0, 0.9, 2.6, 0.08, Color(0.15, 0.18, 0.28))
	var neon := Label3D.new()
	neon.text = "COLD BEER"
	neon.font_size = 64
	neon.pixel_size = 0.006
	neon.modulate = Color(0.3, 0.9, 1.0)
	neon.outline_modulate = Color(0.0, 0.3, 0.5)
	neon.outline_size = 12
	neon.shaded = false
	neon.position = _O + Vector3(5.5, 2.0, 0.2)
	(_r.node as Node3D).add_child(neon)
	var neon2 := neon.duplicate() as Label3D
	neon2.text = "HAPPY HOUR 4–7"
	neon2.modulate = Color(1.0, 0.3, 0.6)
	neon2.outline_modulate = Color(0.5, 0.0, 0.2)
	neon2.position = _O + Vector3(13.35, 2.75, 5.5)
	neon2.rotation.y = -PI / 2
	(_r.node as Node3D).add_child(neon2)
	_light(5.5, 2.0, 0.6, Color(0.3, 0.9, 1.0), 0.8, 4.0, false)
	_light(12.6, 2.7, 5.5, Color(1.0, 0.3, 0.6), 0.8, 4.0, false)
	_light(7.0, 3.1, 3.0, Color(1.0, 0.75, 0.5), 0.6, 8.0, false)
	_light(7.0, 3.1, 8.0, Color(1.0, 0.75, 0.5), 0.6, 8.0, false)
	# the chalkboard
	_b(8.0, 1.1, 10.88, 9.4, 2.2, 10.92, Color(0.12, 0.14, 0.13), false)
	_read(8.7, 10.2, "the chalkboard", "THE NINTH CIRCLE\nest. 1977, give or take\n\nBoilermaker ........ $8\nDomestic ........... $5\nWell drinks ........ $6\nPickleback ......... $4\n\nKaraoke Thursdays (God help us)\nNO DANCING ON THE POOL TABLE. THIS MEANS YOU, RAY.", "")
	# the bartender, behind the bar, polishing
	bartender = Avatar.new()
	add_child(bartender)
	bartender.global_position = _O + Vector3(11.6, 0.0, 5.0)
	bartender.facing = -PI / 2
	bartender.animate(0.016, bartender.global_position, Vector3.ZERO, true, false, false)
	tag_room(bartender)
	bartender.visible = false
	col.add_room_box(_O.x + 11.3, _O.z + 4.7, _O.x + 11.9, _O.z + 5.3, _O.y, _O.y + 1.8)
	_read(10.9, 5.0, "the bartender", "\"What'll it be? ... Look, kid, we don't do tabs. Not since Ray.\"\n\nHe goes back to polishing the same glass he's been polishing since you came in.", "")

# ---------------------------------------------------------------- Fyrisstad: a villa, a flat
func _villa(v: int) -> void:
	_r.name = ["A villa in Fyrisstad", "A flat in Fyrisstad"][v]
	_r.radio = true
	_r.amb = "flat"
	var W := 11.0
	var D := 8.5
	var h := 2.55
	var pine := City.finish(Color(0.82, 0.66, 0.45), "planks")
	var white := City.finish(Color(0.95, 0.94, 0.9), "render")
	_shell(W, D, h, pine, white, Color(0.97, 0.97, 0.95), 1.0, [Color(0.15, 0.3, 0.22), Color(0.55, 0.45, 0.32)][v])
	# the hall: the shoe rack and the hat shelf (hatthylla) by the door, a rag rug (trasmatta)
	_b(2.0, 0.0, 0.1, 3.0, 0.35, 0.45, Color(0.6, 0.45, 0.3))
	for k in 4: _b(2.05 + k * 0.24, 0.35, 0.15, 2.25 + k * 0.24, 0.45, 0.42, [Color(0.1, 0.1, 0.1), Color(0.5, 0.25, 0.1), Color(0.2, 0.3, 0.6), Color(0.85, 0.85, 0.85)][k], false)
	_b(1.9, 1.75, 0.1, 3.1, 1.78, 0.4, Color(0.7, 0.55, 0.38), false)
	_b(2.1, 1.78, 0.15, 2.4, 1.95, 0.38, Color(0.6, 0.1, 0.1), false)          # a hat
	_rug(0.6, 1.0, 1.5, 4.6, [Color(0.75, 0.2, 0.2), Color(0.95, 0.9, 0.8), Color(0.2, 0.35, 0.6), Color(0.95, 0.85, 0.3)], true)
	# the living room: a kakelugn (the tall tiled stove) in the corner, the sofa, candles
	var tile := Color(0.92, 0.93, 0.95)
	_b(4.6, 0.0, 7.6, 5.5, 2.35, 8.4, tile)
	for row in 9:
		for k in 3: _b(4.6 + k * 0.3, 0.1 + row * 0.25, 7.58, 4.6 + k * 0.3 + 0.28, 0.1 + row * 0.25 + 0.23, 7.6, Color(0.55, 0.7, 0.85) if (row + k) % 2 else tile, false)
	_b(4.85, 0.6, 7.55, 5.25, 1.0, 7.58, Color(0.75, 0.6, 0.3), false)        # the brass doors
	_b(4.55, 2.35, 7.55, 5.55, 2.45, 8.45, tile.darkened(0.05), false)
	var sofa := Color(0.55, 0.58, 0.6) if v == 0 else Color(0.25, 0.35, 0.3)
	_b(7.0, 0.0, 5.0, 10.4, 0.45, 5.9, sofa)
	_b(7.0, 0.45, 5.65, 10.4, 0.9, 5.95, sofa.darkened(0.1))
	_b(7.4, 0.0, 3.4, 9.8, 0.45, 4.3, Color(0.85, 0.7, 0.5))
	_e(8.0, 0.45, 3.75, 8.08, 0.62, 3.83, Color(1.0, 0.75, 0.4))
	_e(9.0, 0.45, 3.75, 9.08, 0.58, 3.83, Color(1.0, 0.75, 0.4))
	_light(8.5, 0.7, 3.8, Color(1.0, 0.7, 0.4), 0.9, 4.0, false, "candle")
	_rug(7.2, 2.6, 10.2, 4.8, [Color(0.85, 0.85, 0.8), Color(0.6, 0.6, 0.58)], false)
	# a white bookcase, a TV, a Dala horse and plants on the sill
	_b(10.5, 0.0, 0.5, 10.9, 2.0, 2.9, white)
	for sh in 5:
		_b(10.48, 0.05 + sh * 0.4, 0.5, 10.5, 0.07 + sh * 0.4, 2.9, white.darkened(0.05), false)
		_books(0.55, 2.85, 0.08 + sh * 0.4, 10.55, 10.85, false)
	_b(7.5, 0.0, 0.15, 9.5, 0.5, 0.55, white)
	_b(7.9, 0.6, 0.25, 9.1, 1.3, 0.3, Color(0.05, 0.05, 0.06), false)
	_e(7.95, 0.65, 0.305, 9.05, 1.25, 0.31, Color(0.4, 0.55, 0.45))
	_light(8.5, 1.0, 0.9, Color(0.6, 0.8, 0.7), 0.4, 4.0, false, "tv")
	_window(4.0, 6.2, 0.9, 2.2, 0.08, Color(0.6, 0.8, 0.95), "garden")
	_b(4.4, 0.83, 0.12, 4.6, 1.15, 0.2, Color(0.8, 0.1, 0.08), false)          # the Dala horse
	_b(4.38, 1.1, 0.12, 4.47, 1.25, 0.2, Color(0.8, 0.1, 0.08), false)
	_b(5.4, 0.83, 0.1, 5.7, 1.2, 0.25, Color(0.2, 0.5, 0.2), false)
	# the kitchen: white fronts, a wooden worktop, the coffee maker, a round table, a PH-ish lamp
	_b(0.1, 0.0, 5.9, 0.75, 0.9, 8.4, white)
	_b(0.1, 0.9, 5.85, 0.8, 0.94, 8.4, City.finish(Color(0.65, 0.45, 0.25), "wood"), false)
	_b(0.1, 1.45, 5.9, 0.45, 2.15, 8.4, white)
	_b(0.3, 0.94, 6.3, 0.55, 1.3, 6.55, Color(0.1, 0.1, 0.12), false)          # the Moccamaster
	_b(0.35, 0.94, 6.6, 0.5, 1.05, 6.75, Color(0.95, 0.95, 0.95), false)
	_b(0.2, 0.94, 7.3, 0.6, 0.97, 7.7, Color(0.9, 0.85, 0.75), false)
	for k in 5: _b(0.25 + (k % 3) * 0.12, 0.97, 7.35 + (k / 3) * 0.15, 0.35 + (k % 3) * 0.12, 1.02, 7.45 + (k / 3) * 0.15, Color(0.6, 0.38, 0.15), false)    # kanelbullar
	_b(0.8, 0.0, 8.0, 1.6, 1.85, 8.45, Color(0.95, 0.95, 0.95))                # the fridge
	_b(2.0, 0.72, 6.3, 3.2, 0.76, 7.5, City.finish(Color(0.85, 0.75, 0.6), "wood"))
	_b(2.55, 0.0, 6.85, 2.65, 0.72, 6.95, Color(0.92, 0.9, 0.85), false)
	for cz in [[2.6, 5.9, 1.0], [2.6, 7.9, -1.0]]: _chair(cz[0], cz[1], cz[2], Color(0.85, 0.75, 0.55))
	_e(2.4, 1.7, 6.7, 2.8, 1.85, 7.1, Color(1.0, 0.85, 0.6))
	_light(2.6, 1.7, 6.9, Color(1.0, 0.85, 0.6), 1.3, 7.0, true)
	_light(7.0, 2.4, 3.0, Color(1.0, 0.92, 0.8), 0.9, 9.0, true)
	_read(1.2, 7.4, "a note on the fridge", ["Glöm inte: soppåsen ut på tisdag!\nFika hos mormor på söndag kl 15.\nRing om valpen.\n\n(Don't forget: the rubbish out Tuesday!\nFika at Gran's on Sunday, 3pm. Call about the puppy.)", "Tvättstugan: torsdag 18–21.\nGlöm inte att boka!\n\n(The laundry room: Thursday 6–9pm. Don't forget to book!)\n— and in different handwriting: \"Någon har tagit min tvättid IGEN.\""][v], "— Anna")
	if v == 0:
		# the stairs up (the upstairs isn't built yet: a stair gate)
		for k in 10: _b(9.2, k * 0.24, 6.0 + k * 0.24, 10.9, k * 0.24 + 0.24, 8.4, City.finish(Color(0.75, 0.6, 0.4), "wood"))
		_b(9.15, 0.0, 5.92, 10.95, 0.75, 5.98, Color(0.95, 0.95, 0.95))
	else:
		# a balcony door and a bike in the hall instead
		_e(9.2, 0.05, 8.38, 10.2, 2.1, 8.4, Color(0.5, 0.65, 0.8))
		_b(0.3, 0.0, 2.2, 0.45, 1.0, 3.9, Color(0.15, 0.15, 0.15), false)
	if v == 1:
		# the flat's sleeping alcove behind a curtain, where the villa has its stairs
		_b(9.3, 0.0, 6.4, 10.9, 0.45, 8.4, Color(0.7, 0.55, 0.35))
		_b(9.35, 0.45, 6.9, 10.85, 0.58, 8.35, Color(0.85, 0.82, 0.7))
		_b(9.4, 0.45, 6.45, 10.8, 0.62, 6.85, Color(0.97, 0.97, 0.97), false)
		for k in 8: _b(9.0, 0.3, 6.2 + k * 0.28, 9.04, 2.3, 6.42 + k * 0.28, Color(0.75, 0.25, 0.2) if k % 2 else Color(0.95, 0.9, 0.85), false)
		_b(8.9, 2.3, 6.1, 9.1, 2.34, 8.4, Color(0.6, 0.6, 0.6), false)

# ---------------------------------------------------------------- Åbo: a flat with a sauna
func _sauna() -> void:
	_r.name = "A flat in Åbo (Turku), with its own sauna"
	_r.amb = "sauna"
	var W := 10.0
	var D := 8.0
	var h := 2.6
	var birch := City.finish(Color(0.88, 0.78, 0.6), "wood")
	var wall := City.finish(Color(0.93, 0.93, 0.9), "render")
	_shell(W, D, h, City.finish(Color(0.75, 0.62, 0.45), "planks"), wall, Color(0.96, 0.96, 0.95), 1.0, Color(0.6, 0.48, 0.3))
	# the sauna, in the far corner behind a glass door: pale wood everywhere, two benches (lauteet),
	# the stove (kiuas) with its stones, a bucket and ladle, a thermometer
	var aspen := City.finish(Color(0.9, 0.8, 0.6), "wood")
	_wall_z(7.0, 5.0, D, h, aspen, [[5.4, 6.2]])
	_wall_x(5.0, 7.0, W, h, aspen)
	_b(7.08, 0.0, 5.08, W - 0.08, 0.02, D - 0.08, aspen.darkened(0.1), false)
	for k in int(3.0 / 0.11):
		_b(9.9, 0.0, 5.0 + k * 0.11, 9.92, h, 5.0 + k * 0.11 + 0.105, aspen.darkened(0.05 * (k % 2)), false)
	_b(8.6, 0.0, 5.1, 9.92, 0.45, D - 0.1, aspen)
	_b(9.2, 0.45, 5.1, 9.92, 0.95, D - 0.1, aspen.lightened(0.05))
	_b(7.2, 0.0, 7.3, 7.8, 0.8, 7.9, Color(0.25, 0.25, 0.27))
	for k in 18:
		var sx := 7.25 + _rng.randf() * 0.5
		var sz := 7.35 + _rng.randf() * 0.5
		_b(sx - 0.06, 0.8, sz - 0.06, sx + 0.06, 0.8 + _rng.randf_range(0.05, 0.18), sz + 0.06, Color(0.35, 0.33, 0.32).lerp(Color(0.5, 0.45, 0.42), _rng.randf()), false)
	_e(7.25, 0.15, 7.28, 7.75, 0.35, 7.3, Color(1.0, 0.35, 0.1))
	_r.kiuas = _O + Vector3(7.5, 0, 7.6)
	_b(8.1, 0.0, 7.5, 8.4, 0.3, 7.8, Color(0.6, 0.45, 0.3))
	_b(8.25, 0.3, 7.62, 8.28, 0.55, 7.66, Color(0.6, 0.45, 0.3), false)
	_light(8.0, 1.8, 6.5, Color(1.0, 0.65, 0.35), 0.9, 4.0, true, "candle")
	_read(7.4, 5.6, "the sauna's door", "Saunavuoro: tiistai 19–20.\n(Your sauna turn: Tuesday 7–8pm.)\n\nThe thermometer by the door reads 82°C. F at the stove throws water on the stones: löyly.", "")
	# the washroom beside it: tiles and a shower
	_wall_z(7.0, 0.0, 5.0, h, wall, [[3.2, 4.0]])
	_b(7.1, 0.0, 0.09, W - 0.1, 2.4, 0.12, City.finish(Color(0.85, 0.9, 0.93), "tiles"), false)
	_b(7.1, 0.0, 0.1, W - 0.1, 0.006, 5.0, City.finish(Color(0.6, 0.62, 0.64), "tiles"), false)
	_b(9.0, 1.8, 0.4, 9.3, 1.85, 0.7, Color(0.7, 0.7, 0.72), false)
	_b(9.1, 1.85, 0.12, 9.2, 2.0, 0.5, Color(0.7, 0.7, 0.72), false)
	_light(8.5, 2.5, 2.5, Color(0.9, 0.95, 1.0), 0.6, 5.0, false)
	# the living room: a rya rug, birch furniture, big flowered curtains, hockey on the telly
	_rug(1.5, 2.0, 5.5, 4.8, [Color(0.8, 0.45, 0.1), Color(0.85, 0.65, 0.2), Color(0.55, 0.25, 0.1)], false)
	var sofa := Color(0.35, 0.4, 0.55)
	_b(1.5, 0.0, 5.0, 5.0, 0.45, 5.9, sofa)
	_b(1.5, 0.45, 5.6, 5.0, 0.9, 5.9, sofa.darkened(0.1))
	_b(2.5, 0.0, 3.0, 4.2, 0.42, 3.8, birch)
	_b(2.2, 0.0, 0.15, 4.6, 0.45, 0.55, birch)
	_b(2.7, 0.6, 0.25, 4.1, 1.35, 0.3, Color(0.05, 0.05, 0.06), false)
	_e(2.75, 0.65, 0.305, 4.05, 1.3, 0.31, Color(0.85, 0.9, 0.95))
	_e(3.0, 0.8, 0.312, 3.8, 1.0, 0.315, Color(0.2, 0.3, 0.65))
	_light(3.4, 1.0, 0.9, Color(0.75, 0.85, 1.0), 0.5, 4.0, false, "tv")
	_window(5.0, 6.6, 0.9, 2.2, 0.08, Color(0.75, 0.82, 0.9))
	for cx in [4.75, 6.85]:
		for k in 6:
			var cy := 0.4 + k * 0.35
			_b(cx - 0.18, cy, 0.12, cx + 0.18, cy + 0.35, 0.16, Color(0.95, 0.95, 0.9), false)
			_b(cx - 0.12, cy + 0.06, 0.16, cx + 0.12, cy + 0.28, 0.17, [Color(0.85, 0.15, 0.15), Color(0.95, 0.6, 0.1), Color(0.15, 0.2, 0.25)][k % 3], false)
	# the kitchen: the dish-drying cabinet over the sink (a Finnish invention), the coffee pot
	_b(0.1, 0.0, 5.6, 0.75, 0.9, D - 0.1, wall)
	_b(0.1, 0.9, 5.55, 0.8, 0.94, D - 0.1, Color(0.4, 0.4, 0.42), false)
	_b(0.1, 1.45, 5.6, 0.42, 2.2, D - 0.1, wall)
	_b(0.42, 1.45, 6.4, 0.44, 2.2, 7.3, Color(0.3, 0.3, 0.3), false)
	for k in 8: _b(0.2, 1.6, 6.45 + k * 0.1, 0.4, 1.9, 6.47 + k * 0.1, Color(0.95, 0.95, 0.95), false)   # plates drying in the rack
	_b(0.2, 0.86, 6.5, 0.7, 0.92, 7.2, Color(0.7, 0.72, 0.75), false)
	_b(0.25, 0.94, 7.5, 0.45, 1.25, 7.7, Color(0.8, 0.75, 0.6), false)
	_b(1.5, 0.72, 6.6, 2.6, 0.76, 7.6, birch)
	for cz in [[2.05, 6.2, 1.0], [2.05, 8.0 - 0.25, -1.0]]: _chair(cz[0], cz[1], cz[2], birch.darkened(0.1))
	_e(1.85, 1.7, 6.9, 2.25, 1.85, 7.3, Color(1.0, 0.85, 0.6))
	_light(2.05, 1.7, 7.1, Color(1.0, 0.85, 0.6), 1.2, 6.0, true)
	_light(3.5, 2.45, 3.0, Color(1.0, 0.92, 0.82), 0.8, 8.0, false)

# ---------------------------------------------------------------- Norway: Svartholet
## An old mine adit into the mountain that someone has been using: timber props near the mouth,
## then the bare rock, red marks on the walls, bones; and at the end, a round chamber with a
## pentagram on the floor among black candles, an altar with a goat's skull, an inverted cross,
## and robed figures standing round the circle.
func _cave() -> void:
	_r.name = "Svartholet"
	_r.amb = "cave"
	# the walkable way: a winding tunnel 2.2 m wide, then the chamber
	var path := PackedVector2Array()
	var p := Vector2(0, 0)
	var dir := 0.0
	for k in 28:
		path.append(p)
		dir += sin(k * 0.55) * 0.18 + _rng.randf_range(-0.08, 0.08)
		p += Vector2(sin(dir), cos(dir)) * 2.0
	var cc := p + Vector2(sin(dir), cos(dir)) * 7.0
	var world_path := PackedVector2Array()
	for q in path: world_path.append(Vector2(_O.x + q.x, _O.z + q.y))
	world_path.append(Vector2(_O.x + cc.x, _O.z + cc.y))
	_r.path = world_path
	_r.w = 1.25
	_r.circles = PackedFloat32Array([_O.x + cc.x, _O.z + cc.y, 8.6])
	_r.chamber = _O + Vector3(cc.x, 1.0, cc.y)
	_r.exit = _O + Vector3(0, 0, 0.4)
	_r.spawn = _O + Vector3(0, 0.02, 1.6)
	_r.yaw = PI
	var rock := func() -> Color: return City.finish(Color(0.3, 0.28, 0.26).lerp(Color(0.42, 0.39, 0.35), _rng.randf()), "rock")
	# the tunnel's walls and roof: rings of rock along the path, rough
	var rings: Array = []
	for k in path.size():
		var q: Vector2 = path[k]
		var d: Vector2 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var side := Vector2(d.y, -d.x)
		var ring: Array = []
		var hw := 1.55 + _rng.randf_range(-0.15, 0.25)
		var hh := 2.6 + _rng.randf_range(-0.2, 0.4)
		for a in 9:
			var th := PI * a / 8.0
			var jit := 1.0 + _rng.randf_range(-0.1, 0.1)
			var o := side * cos(th) * hw * jit
			ring.append(_O + Vector3(q.x + o.x, sin(th) * hh * jit - 0.1, q.y + o.y))
		rings.append(ring)
	for k in rings.size() - 1:
		for a in 8:
			var A: Vector3 = rings[k][a]
			var B: Vector3 = rings[k][a + 1]
			var C: Vector3 = rings[k + 1][a + 1]
			var Dd: Vector3 = rings[k + 1][a]
			var mid := (A + C) * 0.5
			var ctr := _O + Vector3(path[k].x, 1.2, path[k].y)
			_P.face([A, B, C, Dd], ctr - mid, rock.call())
		# the floor: gravel and rock
		var f0: Vector3 = rings[k][0]
		var f1: Vector3 = rings[k][8]
		var g0: Vector3 = rings[k + 1][0]
		var g1: Vector3 = rings[k + 1][8]
		_P.face([Vector3(f0.x, Y - 0.02, f0.z), Vector3(f1.x, Y - 0.02, f1.z), Vector3(g1.x, Y - 0.02, g1.z), Vector3(g0.x, Y - 0.02, g0.z)], Vector3.UP, City.finish(Color(0.24, 0.22, 0.2).lerp(Color(0.34, 0.31, 0.28), _rng.randf()), "rock"))
	# the mouth behind you: daylight through the opening
	var r0: Array = rings[0]
	for a in 8:
		_E.face([r0[a], r0[a + 1], _O + Vector3(0, 1.2, -0.2)], Vector3(0, 0, 1), Color(0.75, 0.8, 0.85))
	_light(0.0, 1.5, 1.0, Color(0.75, 0.8, 0.9), 0.8, 7.0, false, "window")
	# the old mine's timber props, the first stretch in, and a rusted rail
	for k in range(1, 8, 2):
		var q: Vector2 = path[k]
		var d: Vector2 = (path[k + 1] - path[k]).normalized()
		var side := Vector2(d.y, -d.x)
		var wood := Color(0.3, 0.22, 0.14)
		for e in [-1.0, 1.0]:
			var c: Vector2 = q + side * e * 1.2
			_b(c.x - 0.1, 0.0, c.y - 0.1, c.x + 0.1, 2.3, c.y + 0.1, wood, false)
		var l0: Vector2 = q - side * 1.3
		var l1: Vector2 = q + side * 1.3
		_obox(_O + Vector3((l0.x + l1.x) * 0.5, 2.35, (l0.y + l1.y) * 0.5), Vector3(1.35, 0.1, 0.1), atan2(side.x, side.y) - PI / 2, Color(0.3, 0.22, 0.14))
	# red marks on the walls, deeper in, and bones
	for k in range(9, path.size() - 2, 3):
		var q: Vector2 = path[k]
		var d: Vector2 = (path[k + 1] - path[k]).normalized()
		var side := Vector2(d.y, -d.x) * (1.0 if k % 2 else -1.0)
		var at := _O + Vector3(q.x + side.x * 1.35, 1.4, q.y + side.y * 1.35)
		_sigil(at, Vector3(-side.x, 0, -side.y), 0.45)
		for b in 3:
			var bq := q + Vector2(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.8, 0.8))
			_obox(_O + Vector3(bq.x, 0.03, bq.y), Vector3(0.22, 0.03, 0.03), _rng.randf() * TAU, Color(0.85, 0.82, 0.72))
	for k in range(10, path.size(), 5):
		var q: Vector2 = path[k]
		var d: Vector2 = (path[mini(k + 1, path.size() - 1)] - path[k]).normalized()
		var side := Vector2(d.y, -d.x)
		var tp := q + side * 1.3
		_b(tp.x - 0.04, 1.3, tp.y - 0.04, tp.x + 0.04, 1.75, tp.y + 0.04, Color(0.2, 0.15, 0.1), false)
		_e(tp.x - 0.06, 1.75, tp.y - 0.06, tp.x + 0.06, 1.92, tp.y + 0.06, Color(1.0, 0.55, 0.15))
		_light(tp.x - side.x * 0.3, 1.9, tp.y - side.y * 0.3, Color(1.0, 0.5, 0.2), 1.2, 6.0, false, "candle")
	_read(path[4].x, path[4].y, "a note pinned to a prop", "Kari —\n\nIf you get this far, turn back. I heard them again last night, singing down there, and the candles were lit when I came at noon. Nobody's been up the valley since September.\n\nThe ledger's on the stone. I didn't touch it.\n\n— Ivar", "(the paper's damp; the ink's run)")
	# the chamber: a dome of rock with the tunnel coming in
	var R := 9.2
	var ent := atan2(-(cc - p).x, -(cc - p).y)       # the direction back to the tunnel, from the centre
	var nlat := 6
	var nlon := 28
	for i in nlat:
		for j in nlon:
			var a0 := TAU * j / nlon
			var a1 := TAU * (j + 1) / nlon
			var e0 := (PI / 2) * i / nlat
			var e1 := (PI / 2) * (i + 1) / nlat
			var da := absf(wrapf(a0 + PI / nlon - ent, -PI, PI))
			if da < 0.24 and i < 2: continue
			var pt := func(a: float, e: float) -> Vector3:
				var rr := R * (1.0 + 0.06 * sin(a * 5.0 + e * 3.0))
				return _O + Vector3(cc.x + sin(a) * cos(e) * rr, sin(e) * 6.0 - 0.1, cc.y + cos(a) * cos(e) * rr)
			_P.face([pt.call(a0, e0), pt.call(a1, e0), pt.call(a1, e1), pt.call(a0, e1)], _O + Vector3(cc.x, 1.5, cc.y) - pt.call(a0, e0), rock.call())
	for i in 10:
		for j in 10:
			var x0 := cc.x - R + i * 2.0 * R / 10.0
			var z0 := cc.y - R + j * 2.0 * R / 10.0
			_P.top(_O.x + x0, _O.z + z0, _O.x + x0 + 2.0 * R / 10.0, _O.z + z0 + 2.0 * R / 10.0, Y - 0.02, City.finish(Color(0.2, 0.18, 0.17).lerp(Color(0.28, 0.25, 0.23), _rng.randf()), "rock"))
	# the pentagram: a circle and the star, glowing red, set into the floor
	var star := GeoBuilder.new()
	var rc := 3.3
	var segs := 40
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		_strip(star, Vector2(cc.x + sin(a0) * rc, cc.y + cos(a0) * rc), Vector2(cc.x + sin(a1) * rc, cc.y + cos(a1) * rc), 0.06)
		_strip(star, Vector2(cc.x + sin(a0) * (rc + 0.25), cc.y + cos(a0) * (rc + 0.25)), Vector2(cc.x + sin(a1) * (rc + 0.25), cc.y + cos(a1) * (rc + 0.25)), 0.03)
	var pts: Array = []
	for k in 5:
		var a := ent + PI + TAU * k / 5.0       # one point toward the altar, so it's inverted from the door
		pts.append(Vector2(cc.x + sin(a) * rc, cc.y + cos(a) * rc))
	for k in 5: _strip(star, pts[k], pts[(k + 2) % 5], 0.06)
	var smi := MeshInstance3D.new()
	smi.mesh = star.to_mesh()
	smi.material_override = _star_mat
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(_r.node as Node3D).add_child(smi)
	_light(cc.x, 0.25, cc.y, Color(1.0, 0.05, 0.02), 1.8, 7.0, false, "red")
	# thirteen black candles round the circle
	for k in 13:
		var a := TAU * k / 13.0
		var q := Vector2(cc.x + sin(a) * (rc + 0.75), cc.y + cos(a) * (rc + 0.75))
		var ch := _rng.randf_range(0.18, 0.4)
		_b(q.x - 0.04, 0.0, q.y - 0.04, q.x + 0.04, ch, q.y + 0.04, Color(0.05, 0.05, 0.05), false)
		_b(q.x - 0.07, 0.0, q.y - 0.07, q.x + 0.07, 0.03, q.y + 0.07, Color(0.08, 0.06, 0.05), false)    # wax pooled at its foot
		_e(q.x - 0.015, ch, q.y - 0.015, q.x + 0.015, ch + 0.06, q.y + 0.015, Color(1.0, 0.75, 0.35))
		if k % 3 == 0: _light(q.x, ch + 0.2, q.y, Color(1.0, 0.6, 0.3), 0.9, 6.0, k == 0, "candle")
	# the altar, on the far side from the tunnel, with the skull, the ledger, a chalice, a knife
	var fwd := Vector2(-sin(ent), -cos(ent))
	var sd := Vector2(fwd.y, -fwd.x)
	var ac := cc + fwd * 6.4
	var ayaw := atan2(sd.x, sd.y)
	var stone := City.finish(Color(0.2, 0.19, 0.18), "rock")
	_obox(_O + Vector3(ac.x, 0.5, ac.y), Vector3(1.2, 0.5, 0.55), ayaw, stone)
	col.add_room_box(_O.x + ac.x - 1.2, _O.z + ac.y - 1.2, _O.x + ac.x + 1.2, _O.z + ac.y + 1.2, Y, Y + 1.0)
	_obox(_O + Vector3(ac.x, 1.03, ac.y), Vector3(1.3, 0.03, 0.62), ayaw, Color(0.35, 0.05, 0.05))   # a red cloth
	var sk := _O + Vector3(ac.x, 1.06, ac.y) + Vector3(fwd.x, 0, fwd.y) * 0.15
	var bone := Color(0.88, 0.85, 0.76)
	_obox(sk + Vector3(0, 0.13, 0), Vector3(0.11, 0.12, 0.16), ayaw + PI / 2, bone)                      # the goat's skull
	_obox(sk + Vector3(-fwd.x, 0.05, -fwd.y) * 0.22, Vector3(0.06, 0.06, 0.12), ayaw + PI / 2, bone)      # its snout
	_obox(sk + Vector3(-fwd.x * 0.13, 0.16, -fwd.y * 0.13), Vector3(0.025, 0.025, 0.012), ayaw + PI / 2, Color(0.05, 0.03, 0.02))
	for e in [-1.0, 1.0]:
		var base: Vector3 = sk + Vector3(sd.x, 0, sd.y) * 0.07 * e + Vector3(0, 0.25, 0)
		for k in 7:
			var t := float(k) / 6.0
			var hp: Vector3 = base + Vector3(sd.x * e, 0, sd.y * e) * (0.05 + t * 0.18) + Vector3(fwd.x, 0, fwd.y) * (t * t * 0.25) + Vector3(0, sin(t * PI * 0.9) * 0.22, 0)
			_obox(hp, Vector3(0.035 * (1.0 - t * 0.6), 0.035 * (1.0 - t * 0.6), 0.035 * (1.0 - t * 0.6)), ayaw, Color(0.3, 0.26, 0.2))
	var bk := _O + Vector3(ac.x, 1.07, ac.y) - Vector3(fwd.x, 0, fwd.y) * 0.3 + Vector3(sd.x, 0, sd.y) * 0.55
	_obox(bk, Vector3(0.22, 0.025, 0.16), ayaw, Color(0.06, 0.04, 0.04))
	_obox(bk + Vector3(0, 0.03, 0), Vector3(0.2, 0.005, 0.14), ayaw, Color(0.8, 0.74, 0.6))
	var cp := _O + Vector3(ac.x, 1.06, ac.y) + Vector3(sd.x, 0, sd.y) * -0.6
	_b(cp.x - _O.x - 0.04, 1.06, cp.z - _O.z - 0.04, cp.x - _O.x + 0.04, 1.2, cp.z - _O.z + 0.04, Color(0.75, 0.6, 0.25), false)
	_b(cp.x - _O.x - 0.07, 1.2, cp.z - _O.z - 0.07, cp.x - _O.x + 0.07, 1.3, cp.z - _O.z + 0.07, Color(0.75, 0.6, 0.25), false)
	_b(cp.x - _O.x - 0.05, 1.27, cp.z - _O.z - 0.05, cp.x - _O.x + 0.05, 1.29, cp.z - _O.z + 0.05, Color(0.35, 0.0, 0.0), false)
	_obox(_O + Vector3(ac.x, 1.07, ac.y) - Vector3(fwd.x, 0, fwd.y) * 0.35 - Vector3(sd.x, 0, sd.y) * 0.2, Vector3(0.14, 0.008, 0.02), ayaw + 0.4, Color(0.7, 0.72, 0.75))
	_read(ac.x - fwd.x * 1.0, ac.y - fwd.y * 1.0, "the ledger on the altar", "The pages are thick and old, the hand cramped, the ink brown.\n\n1873 — Opened the old working again. The rock answers.\n1911 — Seven of us. The lake under Fyrisstad's cathedral is the same water. He says it runs under all of them.\n1944 — The Germans came up the valley and did not come down.\n1979 — It asked for a bell. We will find one.\n2026 — Six more nights. The mark is drawn. When the ice sings on the lake in the north, the door opens the other way.\n\nThe last line is wet.", "As you close it, every candle in the chamber goes out.", true)
	# the inverted cross on the rock behind the altar
	var cw := cc + fwd * 8.4
	var wood := Color(0.2, 0.12, 0.07)
	_obox(_O + Vector3(cw.x, 2.4, cw.y), Vector3(0.09, 1.5, 0.09), ayaw, wood)
	_obox(_O + Vector3(cw.x, 1.55, cw.y), Vector3(0.65, 0.09, 0.09), ayaw, wood)
	_sigil(_O + Vector3(cw.x, 4.4, cw.y) - Vector3(fwd.x, 0, fwd.y) * 0.4, Vector3(-fwd.x, 0, -fwd.y), 0.7)
	# the robed figures, round the circle
	for k in 4:
		var a := ent + PI + (k - 1.5) * 0.9
		var q := Vector2(cc.x + sin(a) * (rc + 1.8), cc.y + cos(a) * (rc + 1.8))
		var fig := _figure()
		(_r.node as Node3D).add_child(fig)
		fig.position = _O + Vector3(q.x, 0, q.y)
		fig.rotation.y = atan2(cc.x - q.x, cc.y - q.y)
		watchers.append(fig)
		col.add_room_box(_O.x + q.x - 0.35, _O.z + q.y - 0.35, _O.x + q.x + 0.35, _O.z + q.y + 0.35, Y, Y + 1.9)
	# bones heaped by the walls
	for k in 22:
		var a := _rng.randf() * TAU
		var q := cc + Vector2(sin(a), cos(a)) * _rng.randf_range(6.0, 8.0)
		_obox(_O + Vector3(q.x, 0.04, q.y), Vector3(_rng.randf_range(0.12, 0.3), 0.035, 0.035), _rng.randf() * TAU, bone)
		if k % 5 == 0: _obox(_O + Vector3(q.x, 0.1, q.y), Vector3(0.1, 0.1, 0.12), _rng.randf() * TAU, bone)

## A robed figure: a long dark-red robe, the hood, nothing where the face should be.
func _figure() -> Node3D:
	var n := Node3D.new()
	var g := GeoBuilder.new()
	var robe := Color(0.22, 0.04, 0.04)
	g.box(-0.32, 0.0, -0.28, 0.32, 0.3, 0.28, robe.darkened(0.2))
	g.box(-0.28, 0.3, -0.24, 0.28, 1.1, 0.24, robe)
	g.box(-0.25, 1.1, -0.2, 0.25, 1.5, 0.2, robe)
	g.box(-0.3, 1.25, -0.18, 0.3, 1.45, 0.16, robe.darkened(0.1))
	g.box(-0.16, 1.5, -0.15, 0.16, 1.88, 0.18, robe.darkened(0.15))
	g.box(-0.1, 1.55, 0.18, 0.1, 1.8, 0.19, Color(0.0, 0.0, 0.0))
	g.box(-0.08, 0.95, 0.24, 0.08, 1.05, 0.3, Color(0.75, 0.62, 0.5))            # hands clasped
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	mi.material_override = _mat
	n.add_child(mi)
	return n

## A red sigil painted on the rock at p, facing out: a circle, a cross through it and hooks.
func _sigil(p: Vector3, out: Vector3, s: float) -> void:
	var right := out.cross(Vector3.UP).normalized()
	var o := p + out * 0.02
	var paint := Color(0.55, 0.02, 0.02)
	var line := func(a: Vector2, b: Vector2) -> void:
		var A := o + right * a.x * s + Vector3(0, a.y * s, 0)
		var B := o + right * b.x * s + Vector3(0, b.y * s, 0)
		var w := (B - A).cross(out).normalized() * 0.03
		_E.face([A - w, A + w, B + w, B - w], out, paint)
	for k in 16:
		var a0 := TAU * k / 16.0
		var a1 := TAU * (k + 1) / 16.0
		line.call(Vector2(sin(a0), cos(a0)), Vector2(sin(a1), cos(a1)))
	line.call(Vector2(0, -1.3), Vector2(0, 1.3))
	line.call(Vector2(-0.8, 0.4), Vector2(0.8, 0.4))
	line.call(Vector2(-0.8, 0.4), Vector2(-0.8, 0.0))
	line.call(Vector2(0.8, 0.4), Vector2(0.8, 0.8))

## A flat glowing strip on the floor from a to b (room xz), width w.
func _strip(g: GeoBuilder, a: Vector2, b: Vector2, w: float) -> void:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * w
	var y := Y + 0.012
	g.face([_O + Vector3(a.x - n.x, y - Y, a.y - n.y), _O + Vector3(a.x + n.x, y - Y, a.y + n.y), _O + Vector3(b.x + n.x, y - Y, b.y + n.y), _O + Vector3(b.x - n.x, y - Y, b.y - n.y)], Vector3.UP, Color.WHITE)

## A box turned by yaw about the vertical (centre c in world, half extents he).
func _obox(c: Vector3, he: Vector3, yaw: float, colr: Color) -> void:
	var B := Basis(Vector3.UP, yaw)
	var ax := B.x * he.x
	var ay := Vector3.UP * he.y
	var az := B.z * he.z
	var v := func(sx: float, sy: float, sz: float) -> Vector3: return c + ax * sx + ay * sy + az * sz
	_P.face([v.call(-1, -1, 1), v.call(1, -1, 1), v.call(1, 1, 1), v.call(-1, 1, 1)], az, colr)
	_P.face([v.call(1, -1, -1), v.call(-1, -1, -1), v.call(-1, 1, -1), v.call(1, 1, -1)], -az, colr)
	_P.face([v.call(1, -1, 1), v.call(1, -1, -1), v.call(1, 1, -1), v.call(1, 1, 1)], ax, colr)
	_P.face([v.call(-1, -1, -1), v.call(-1, -1, 1), v.call(-1, 1, 1), v.call(-1, 1, -1)], -ax, colr)
	_P.face([v.call(-1, 1, 1), v.call(1, 1, 1), v.call(1, 1, -1), v.call(-1, 1, -1)], ay, colr)
	_P.face([v.call(-1, -1, -1), v.call(1, -1, -1), v.call(1, -1, 1), v.call(-1, -1, 1)], -ay, colr)

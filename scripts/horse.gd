class_name Horse
extends Node3D
## An Icelandic horse to ride: the rigged model from tools/models/iceland/riding_horse.py, in its
## gaits. Tap W to ask for more, S for less: walk, then the tölt (or the trot: T changes between
## them), then the canter; from a fast tölt or the canter, P lets it go into the flying pace for as
## long as it has the breath. A/D the reins. The camera rides on the saddle, so you feel the gait:
## the trot bounces you, the tölt carries you level as a table, the canter rocks.
## It fords rivers a car can't (up to its chest), but won't swim, and won't go at a slope it can't
## climb or into a fence. Same interface as the other vehicles (main treats it like the snowmobile).
## Local +Z forward.

signal toast(text: String)
signal exit_requested

const STAND := 0
const WALK := 1
const MID := 2          # the tölt or the trot
const CANTER := 3
const PACE := 4
# per gait: [animation, top speed m/s, stride (m per animation cycle), turn rate rad/s]
const G := {
	"stand": ["stand", 0.0, 1.0, 1.0], "walk": ["walk", 1.7, 1.95, 1.4], "tolt": ["tolt", 5.0, 2.6, 1.0],
	"trot": ["trot", 3.8, 2.4, 1.0], "canter": ["canter", 7.6, 4.6, 0.8], "pace": ["pace", 12.0, 5.0, 0.45]}
# each gait's footfalls through its stride (for the hoofbeats)
const FALLS := {"walk": [0.0, 0.25, 0.5, 0.75], "tolt": [0.0, 0.22, 0.5, 0.72], "trot": [0.0, 0.5], "canter": [0.0, 0.18, 0.36], "pace": [0.0, 0.5]}

var col: CityCollision
var synth: CarSynth
var model: Node3D
var anim: AnimationPlayer
var skel: Skeleton3D
var saddle: BoneAttachment3D
var rider: Node3D
var home: Transform3D
var horse_name := "Glói"

var yaw := 0.0
var v := 0.0
var w := 0.0
var level := STAND
var tolt := true              # the middle gait: the tölt, or the trot
var gait := "stand"
var breath := 1.0             # for the flying pace
var occupied := false
var steer := 0.0
var bot := Vector2.INF        # tests: (gait level, rein)
var refusals := 0
var last_why := ""
var _exit := Vector3.ZERO
var _refuse_t := 0.0
var _phase := 0.0
var _said := {}
var view_first := false

func setup(collision: CityCollision, at: Transform3D, glb: String, name_s: String) -> void:
	col = collision
	home = at
	horse_name = name_s
	synth = CarSynth.new()
	add_child(synth)
	var ps: PackedScene = load("res://assets/models/iceland/%s.glb" % glb)
	model = ps.instantiate() if ps else Node3D.new()
	add_child(model)
	anim = _find(model, "AnimationPlayer") as AnimationPlayer
	skel = _find(model, "Skeleton3D") as Skeleton3D
	# its colours: each part's colour times the shade baked into its vertices, as ModelLib does
	_colour(model)
	if anim:
		for nm in anim.get_animation_list():
			anim.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		anim.play(_anim_name("stand"))
	if skel:
		saddle = BoneAttachment3D.new()
		saddle.bone_name = "body"
		skel.add_child(saddle)
		rider = _rider()
		saddle.add_child(rider)
		rider.visible = false
	reset()

func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls): return n
	for c in n.get_children():
		var f := _find(c, cls)
		if f: return f
	return null

func _colour(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			var nm := StandardMaterial3D.new()
			nm.albedo_color = (m as StandardMaterial3D).albedo_color if m is StandardMaterial3D else Color.WHITE
			nm.vertex_color_use_as_albedo = true
			nm.vertex_color_is_srgb = true
			nm.roughness = 0.85
			mi.set_surface_override_material(k, nm)
	for c in n.get_children(): _colour(c)

## The animation's name in the player (the importer may have kept a prefix).
func _anim_name(g: String) -> String:
	if anim == null: return ""
	for nm in anim.get_animation_list():
		if nm == g or nm.ends_with(g) or nm.ends_with("/" + g): return nm
	return g

## The rider: a lopapeysa with its yoke, breeches, boots, a black helmet, hands forward on the reins.
## In the bone's space: the saddle's seat at about (0, 1.66, -0.08) over the horse's origin, but the
## attachment sits at the body bone's head, so it's placed back from there.
func _rider() -> Node3D:
	var r := Node3D.new()
	var bone_xf := skel.get_bone_global_rest(skel.find_bone("body")) if skel.find_bone("body") >= 0 else Transform3D.IDENTITY
	var holder := Node3D.new()
	holder.transform = bone_xf.affine_inverse()
	r.add_child(holder)
	var wool := Supercar._mat(Color(0.55, 0.5, 0.44), 0.95)
	var yoke := Supercar._mat(Color(0.92, 0.9, 0.84), 0.95)
	var dark := Supercar._mat(Color(0.12, 0.11, 0.1), 0.8)
	var breeches := Supercar._mat(Color(0.32, 0.34, 0.36), 0.8)
	var skin := Supercar._mat(Color(0.86, 0.68, 0.56), 0.7)
	var B := func(size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> void:
		Supercar._box(holder, size, pos, m, rot)
	B.call(Vector3(0.36, 0.22, 0.26), Vector3(0, 1.8, -0.1), breeches)                 # seat
	B.call(Vector3(0.38, 0.5, 0.24), Vector3(0, 2.1, -0.06), wool, Vector3(0.12, 0, 0))   # body
	B.call(Vector3(0.42, 0.14, 0.27), Vector3(0, 2.3, -0.03), yoke, Vector3(0.12, 0, 0))  # the yoke's pattern band
	for k in 6:
		B.call(Vector3(0.05, 0.05, 0.275), Vector3(-0.15 + k * 0.06, 2.3, -0.03), dark, Vector3(0.12, 0, 0))
	B.call(Vector3(0.14, 0.16, 0.14), Vector3(0, 2.5, 0.0), skin)                         # head
	B.call(Vector3(0.17, 0.09, 0.19), Vector3(0, 2.6, -0.01), dark)                       # helmet
	B.call(Vector3(0.17, 0.02, 0.07), Vector3(0, 2.565, 0.1), dark)                       # its peak
	for sx: float in [-1.0, 1.0]:
		B.call(Vector3(0.12, 0.12, 0.42), Vector3(sx * 0.2, 1.78, 0.06), breeches, Vector3(0.35, sx * 0.25, 0))    # thighs
		B.call(Vector3(0.11, 0.42, 0.11), Vector3(sx * 0.36, 1.42, 0.12), dark, Vector3(-0.15, 0, sx * 0.12))     # boots
		B.call(Vector3(0.1, 0.36, 0.1), Vector3(sx * 0.22, 2.05, 0.12), wool, Vector3(-0.9, 0, 0))                # upper arms
		B.call(Vector3(0.08, 0.08, 0.26), Vector3(sx * 0.16, 1.9, 0.32), wool)                                    # forearms
		B.call(Vector3(0.08, 0.08, 0.08), Vector3(sx * 0.12, 1.88, 0.46), dark)                                    # gloves
	return r

func reset() -> void:
	yaw = home.basis.get_euler().y
	v = 0.0; w = 0.0
	level = STAND
	gait = "stand"
	var p := home.origin
	p.y = City.ground_y(p.x, p.z)
	global_position = p
	_place()

# ---------- the shared vehicle interface ----------
func title() -> String: return "%s, an Icelandic horse. Tap W to go on (walk, tölt, canter), S to come back, A/D the reins, T tölt or trot, P the flying pace." % horse_name
func board_name() -> String: return "%s (mount up)" % horse_name
func heading_yaw() -> float: return yaw
func speed_kmh() -> float: return absf(v) * 3.6
func near(p: Vector3, r := 2.2) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < r and absf(p.y - global_position.y) < 2.5

func enter() -> void:
	occupied = true
	synth.active = true
	if rider: rider.visible = true

func leave() -> bool:
	if absf(v) > 2.2:
		toast.emit("Bring %s back to a walk first (S)" % horse_name)
		return false
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	for o in [side * 1.1, -side * 1.1, Vector3(sin(yaw), 0, cos(yaw)) * -1.8]:
		var q: Vector3 = global_position + o
		if City.in_world(q.x, q.z, 0.3) and not col.hits(q.x, q.z, global_position.y + 0.3, 0.3):
			_exit = q
			occupied = false
			synth.active = false
			level = STAND
			if rider: rider.visible = false
			return true
	toast.emit("No room to get down here")
	return false

func exit_point() -> Vector3: return _exit
func set_cockpit(on: bool, _cam: Camera3D = null) -> void:
	view_first = on
	if rider: rider.visible = occupied and not on

func key(code: int, pressed: bool) -> bool:
	if not pressed: return false
	match code:
		KEY_W:
			_ask(mini(level + 1, CANTER) if level != PACE else PACE)
			return true
		KEY_S:
			_ask(maxi(level - 1, STAND) if level != PACE else MID)
			return true
		KEY_T:
			tolt = not tolt
			toast.emit("Tölt: four beats, smooth as a boat" if tolt else "Trot: two beats, you'll feel it")
			return true
		KEY_P:
			if level >= MID and breath > 0.3:
				_ask(PACE)
				toast.emit("Skeið! The flying pace")
			elif breath <= 0.3:
				toast.emit("%s needs a breather first" % horse_name)
			else:
				toast.emit("Get up into a fast tölt or the canter first")
			return true
	return false

func _ask(l: int) -> void:
	level = l

# ---------- moving ----------
var show := false          # (screenshots: the rider up, the horse tölting on the spot)
func fly(dt: float) -> void:
	_refuse_t -= dt
	if show:
		if rider: rider.visible = true
		if anim and not anim.current_animation.ends_with("tolt"):
			anim.play(_anim_name("tolt"))
			anim.speed_scale = 1.0
		return
	var st := 0.0
	if bot != Vector2.INF:
		level = int(bot.x)
		st = bot.y
	elif occupied:
		st = Input.get_axis("right", "left")
	steer = move_toward(steer, st, dt * 3.0)
	if not occupied and bot == Vector2.INF: level = STAND
	gait = ["stand", "walk", "tolt" if tolt else "trot", "canter", "pace"][level]
	# breath: the pace takes it, the canter a little, walking and standing give it back
	if gait == "pace":
		breath -= dt / 14.0
		if breath <= 0.0:
			breath = 0.0
			level = MID
			toast.emit("%s is blowing: back to the tölt" % horse_name)
	elif gait == "canter": breath = maxf(0.0, breath - dt / 120.0)
	else: breath = minf(1.0, breath + dt * (0.05 if level <= WALK else 0.015))
	var spec: Array = G[gait]
	var top: float = spec[1]
	var p := global_position
	# uphill it slows; steep, it won't
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var ahead := p + f * 1.6
	var rise := City.ground_y(ahead.x, ahead.z) - City.ground_y(p.x, p.z)
	var slope := rise / 1.6
	if slope > 0.18: top *= clampf(1.0 - (slope - 0.18) * 1.4, 0.35, 1.0)
	v = move_toward(v, top, dt * (2.0 if top > v else 3.5))
	# the reins: tight at a walk, wide at the pace; it turns on the spot from a stand
	var turn: float = spec[3]
	var wt := steer * turn * (1.0 if v > 0.3 else 0.7)
	w += (wt - w) * minf(1.0, dt * 4.0)
	var nyaw := yaw + w * dt
	f = Vector3(sin(nyaw), 0, cos(nyaw))
	var np := p + f * v * dt
	var why := _refuses(p, np, f)
	if why.ends_with("in the way") and v > 0.3:
		# a wall or fence across its way: it bends off along it, the way it's nearer to going
		for bend: float in [0.35, -0.35, 0.7, -0.7, 1.1, -1.1]:
			var ty := nyaw + bend * (1.0 if steer >= 0.0 else -1.0)
			var tf := Vector3(sin(ty), 0, cos(ty))
			var tp := p + tf * v * 0.8 * dt
			if _refuses(p, tp, tf) == "":
				nyaw = lerp_angle(nyaw, ty, minf(1.0, dt * 5.0))
				np = tp
				why = ""
				break
	if why != "":
		refusals += 1
		last_why = why
		v = 0.0
		if level > WALK: level = WALK
		if _refuse_t <= 0.0 and occupied:
			toast.emit(why)
			_refuse_t = 3.0
		yaw = nyaw
	else:
		p.x = np.x; p.z = np.z
		yaw = nyaw
	p.y = City.ground_y(p.x, p.z)
	# (in a ford it walks on the river's bed, the water round its legs)
	global_position = p
	_place()
	# the animation: this gait's stride, played at the rate the ground's going by
	var an := _anim_name(spec[0] if (v > 0.25 or gait == "stand") else ("walk" if absf(w) > 0.2 else "stand"))
	if anim:
		if anim.current_animation != an: anim.play(an, 0.25)
		var rate: float = 0.25 if an.ends_with("stand") else maxf(0.35, absf(v) / float(G[spec[0] if v > 0.25 else "walk"][2]))
		anim.speed_scale = rate
		_hooves(an)
	synth.running = false

## Why it won't go on: a fence or wall, water over its chest, a slope it can't climb.
func _refuses(p: Vector3, np: Vector3, f: Vector3) -> String:
	var front := np + f * 1.0
	if not City.in_world(front.x, front.z, 0.2) and is_nan(City.water_surface(front.x, front.z)): return "%s won't go that way" % horse_name
	if col.hits(front.x, front.z, City.ground_y(front.x, front.z) + 1.0, 0.35): return "%s stops: something in the way" % horse_name
	var ws := City.water_surface(front.x, front.z)
	if not is_nan(ws) and ws - City.ground_y(front.x, front.z) > 1.25: return "Too deep: %s won't swim it" % horse_name
	if City.ground_y(front.x, front.z) - p.y > 1.0: return "Too steep for %s" % horse_name
	return ""

## The hoofbeats: one for each foot that comes down, in the gait's own rhythm.
func _hooves(an: String) -> void:
	if anim == null or not anim.is_playing() or not occupied: return
	var g := an.get_slice("/", an.get_slice_count("/") - 1)
	if not FALLS.has(g): return
	var len := anim.current_animation_length
	var ph := fmod(anim.current_animation_position / maxf(len, 0.001), 1.0)
	for fall in FALLS[g]:
		var a := fmod(_phase - fall + 1.0, 1.0)
		var b := fmod(ph - fall + 1.0, 1.0)
		if b < a and absf(ph - _phase) < 0.5: synth.play("tock")
	_phase = ph

func _place() -> void:
	# pitch to the ground under it, front hooves to back
	var fs := sin(yaw)
	var fc := cos(yaw)
	var p := global_position
	var hf := City.ground_y(p.x + fs * 0.8, p.z + fc * 0.8)
	var hr := City.ground_y(p.x - fs * 0.8, p.z - fc * 0.8)
	global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -atan2(hf - hr, 1.6) * 0.8) * Basis(Vector3.BACK, clampf(v * w, -4.0, 4.0) * 0.02)

# ---------- camera and hints ----------
func camera_transform(chase: bool, look: float, pitch_in: float) -> Transform3D:
	var p := global_position
	if chase:
		var H := yaw + look
		var el := clampf(0.28 - pitch_in, -0.05, 1.4)
		var D := 5.2
		var ty := p.y + 1.9
		var c := Vector3(p.x - sin(H) * cos(el) * D, ty + sin(el) * D, p.z - cos(H) * cos(el) * D)
		c.y = maxf(c.y, City.ground_y(c.x, c.z) + 0.6)
		return Transform3D(Basis.looking_at(Vector3(p.x, ty, p.z) - c, Vector3.UP), c)
	# the rider's eyes, on the saddle: they move as the horse's back moves under them
	var base := saddle.global_transform if saddle else global_transform
	var eye: Vector3
	if saddle and skel:
		var bone_xf := skel.get_bone_global_rest(skel.find_bone("body"))
		eye = base * (bone_xf.affine_inverse() * Vector3(0, 2.52, 0.02))
	else:
		eye = global_transform * Vector3(0, 2.5, 0.0)
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_euler(Vector3(pitch_in - 0.12, PI + look, 0), EULER_ORDER_YXZ), eye)

func hint() -> String:
	var g := {"stand": "standing", "walk": "walking", "tolt": "tölting", "trot": "trotting", "canter": "cantering", "pace": "flying pace (breath %d%%)" % roundi(breath * 100.0)}
	return "%s · %s, %.0f km/h · W/S gait (tap), A/D reins, T tölt/trot, P flying pace, V view · F get down" % [horse_name, g[gait], speed_kmh()]

class_name Gear
extends Node3D
## The hunting gear you can hold, on foot: the rifle (2), the laser rangefinder (3) and the wind
## meter (4).
##
## The rifle: a bolt-action 6.5×55 with a 3–12× scope. Right mouse brings the scope up (the
## mouse wheel sets the magnification); left mouse fires. The reticle is a mil reticle in the
## first focal plane, so its marks are true at every magnification: one mark is one milliradian,
## 10 cm at 100 m, 50 cm at 500 m. The turrets click in 0.1 mil: arrow keys up/down dial elevation,
## left/right windage, 0 sets them back to zero. The rifle is zeroed at 100 m: past that, range the
## target, look up its drop (or learn it), and dial it or hold over with the reticle; read the wind
## and hold into it. The bullet is flown for real (ballistics.gd): it takes most of a second to
## reach 500 m, drops two metres on the way, and drifts with the wind; you can watch for the
## puff of dust in the scope when you miss, and the sound of a hit comes back after the bullet's
## flight and the sound's own.
## Holding steady: the crosshair drifts with your breathing and your pulse. Crouch (C) for half
## the wobble; hold your breath (Shift) for a few seconds of near stillness (after that you're
## shakier while you get your breath back); after running your heart pounds for a while. Five
## rounds in the magazine; R reloads; the bolt takes a moment between shots.
##
## The rangefinder: right mouse to look through it (7×), left mouse to lase: the distance to
## whatever's under the box, and the angle up or down.
## The wind meter: held up in front of you, its display gives the wind's speed and where it's
## coming from relative to where you're facing, with how much of it is crossing your line.

signal toast(text: String)
signal shot_fired(at: Vector3)                     # every shot is heard far off
signal hit(result: Dictionary)                     # something was hit (main sorts out what)

const MAG := 5
const ZOOM_MIN := 3.0
const ZOOM_MAX := 12.0

var cam: Camera3D
var player: Player
var col: CityCollision
var inv: Inventory
var hit_fn: Callable               # (a, b) -> {} or {t, kind, ...}: animals, targets
var synth: CarSynth
var mode := ""                     # "", "rifle", "rangefinder", "windmeter"
var aim := 0.0                     # 0 at the hip .. 1 through the scope
var aiming := false
var zoom := 6.0
var elev := 0                      # turret clicks (0.1 mil)
var wind_c := 0
var mag := 0
var cycle := 0.0                   # the bolt: time until the next round's chambered
var reload_t := 0.0
var breath := 1.0                  # 1 full .. 0 out
var holding_breath := false
var recover := 0.0
var heart := 0.0                   # 0 calm .. 1 pounding
var recoil := 0.0
var sway_t := 0.0
var sway := Vector2.ZERO           # the current wobble (rad): x yaw, y pitch
var bullets: Array = []            # {p, v, t, from}
var sounds: Array = []             # [when, kind]
var puffs: Array = []              # [node, age]
var lased := -1.0                  # the rangefinder's last reading (m), -1 none
var lased_angle := 0.0
var lase_t := 0.0
var last_shot := {}
var rifle_n: Node3D
var bolt_n: Node3D
var rf_n: Node3D
var wm_n: Node3D
var wm_lcd: Label3D
var wm_cups: Node3D
var hunter_level := 1

func _ready() -> void:
	synth = CarSynth.new()
	add_child(synth)
	synth.active = true

func setup(c: Camera3D, p: Player, collision: CityCollision, i: Inventory) -> void:
	cam = c
	player = p
	col = collision
	inv = i
	rifle_n = _rifle_model()
	rf_n = _rangefinder_model()
	wm_n = _windmeter_model()
	for n in [rifle_n, rf_n, wm_n]:
		n.visible = false
		cam.add_child(n)

func _m(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _b(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _c(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, m: Material, rot := Vector3(PI / 2, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0; cm.top_radius = r1; cm.height = h; cm.radial_segments = 16; cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## The rifle, pointing down -Z: a walnut stock, the blued action and barrel, the scope with its
## turrets on rings, the bolt handle.
func _rifle_model() -> Node3D:
	var r := Node3D.new()
	var wood := _m(Color(0.36, 0.2, 0.1), 0.45)
	var blue := _m(Color(0.08, 0.085, 0.1), 0.3, 0.8)
	var black := _m(Color(0.05, 0.05, 0.055), 0.6)
	_b(r, Vector3(0.05, 0.11, 0.42), Vector3(0, -0.06, 0.2), wood, Vector3(0.12, 0, 0))      # butt
	_b(r, Vector3(0.045, 0.06, 0.22), Vector3(0, -0.04, -0.06), wood)                         # grip and wrist
	_b(r, Vector3(0.05, 0.06, 0.42), Vector3(0, -0.035, -0.38), wood)                         # fore-end
	_b(r, Vector3(0.035, 0.035, 0.24), Vector3(0, 0.0, -0.18), blue)                          # action
	_c(r, 0.012, 0.009, 0.62, Vector3(0, 0.0, -0.6), blue)                                     # barrel
	_c(r, 0.017, 0.017, 0.3, Vector3(0, 0.055, -0.2), black)                                   # scope tube
	_c(r, 0.026, 0.017, 0.09, Vector3(0, 0.055, -0.4), black)                                  # objective bell
	_c(r, 0.021, 0.017, 0.07, Vector3(0, 0.055, -0.02), black)                                 # eyepiece
	_c(r, 0.012, 0.012, 0.035, Vector3(0, 0.08, -0.2), black, Vector3.ZERO)                     # elevation turret
	_c(r, 0.012, 0.012, 0.035, Vector3(0.025, 0.055, -0.2), black, Vector3(0, 0, PI / 2))       # windage turret
	_b(r, Vector3(0.02, 0.03, 0.015), Vector3(0, 0.03, -0.12), blue)
	_b(r, Vector3(0.02, 0.03, 0.015), Vector3(0, 0.03, -0.28), blue)
	bolt_n = Node3D.new()
	bolt_n.position = Vector3(0.02, 0.0, -0.1)
	r.add_child(bolt_n)
	_b(bolt_n, Vector3(0.06, 0.01, 0.01), Vector3(0.03, 0, 0), blue)
	var knob := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.011; sm.height = 0.022
	knob.mesh = sm
	knob.material_override = blue
	knob.position = Vector3(0.062, 0, 0)
	bolt_n.add_child(knob)
	return r

func _rangefinder_model() -> Node3D:
	var r := Node3D.new()
	var body := _m(Color(0.16, 0.2, 0.14), 0.8)
	_b(r, Vector3(0.11, 0.07, 0.1), Vector3(0, 0, 0), body)
	_c(r, 0.022, 0.024, 0.03, Vector3(-0.025, 0.0, -0.06), _m(Color(0.05, 0.06, 0.08), 0.1, 0.4))
	_c(r, 0.016, 0.016, 0.03, Vector3(0.03, 0.0, -0.06), _m(Color(0.25, 0.08, 0.06), 0.1, 0.4))
	_b(r, Vector3(0.025, 0.012, 0.025), Vector3(0.03, 0.04, 0.01), _m(Color(0.6, 0.1, 0.08), 0.4))
	return r

func _windmeter_model() -> Node3D:
	var r := Node3D.new()
	_b(r, Vector3(0.05, 0.11, 0.018), Vector3(0, 0, 0), _m(Color(0.95, 0.72, 0.1), 0.5))
	_b(r, Vector3(0.04, 0.04, 0.002), Vector3(0, 0.02, 0.0095), _m(Color(0.65, 0.72, 0.62), 0.3))
	wm_lcd = Label3D.new()
	wm_lcd.font_size = 48
	wm_lcd.pixel_size = 0.00028
	wm_lcd.modulate = Color(0.08, 0.1, 0.08)
	wm_lcd.position = Vector3(0, 0.02, 0.0112)
	wm_lcd.outline_size = 0
	r.add_child(wm_lcd)
	wm_cups = Node3D.new()
	wm_cups.position = Vector3(0, 0.075, 0)
	r.add_child(wm_cups)
	_c(wm_cups, 0.018, 0.018, 0.012, Vector3.ZERO, _m(Color(0.2, 0.2, 0.22), 0.4), Vector3.ZERO)
	for k in 3:
		var a := TAU * k / 3.0
		_b(wm_cups, Vector3(0.008, 0.01, 0.008), Vector3(cos(a) * 0.012, 0, sin(a) * 0.012), _m(Color(0.1, 0.1, 0.1)))
	return r

# ---------- holding ----------
func set_mode(m: String) -> void:
	if m == mode: return
	mode = m
	aiming = false
	rifle_n.visible = m == "rifle"
	rf_n.visible = m == "rangefinder"
	wm_n.visible = m == "windmeter"
	if m == "rifle" and mag == 0: _load(true)

func busy() -> bool: return mode != ""

func _load(quiet := false) -> void:
	var want := MAG - mag
	var n := mini(want, inv.count("ammo"))
	if n <= 0:
		if not quiet: toast.emit("No cartridges left. The shop in Ekeby has them." if inv.count("ammo") == 0 else "The magazine's full.")
		return
	inv.take("ammo", n)
	mag += n
	if not quiet:
		reload_t = 0.5 + 0.4 * n
		synth.play("clunk")

# ---------- input ----------
func press(button: int, down: bool) -> void:
	if mode == "": return
	if button == MOUSE_BUTTON_RIGHT:
		if mode in ["rifle", "rangefinder"]: aiming = down
		return
	if button == MOUSE_BUTTON_LEFT and down:
		if mode == "rifle": _fire()
		elif mode == "rangefinder": _lase()
	if mode == "rifle" and aiming and down:
		if button == MOUSE_BUTTON_WHEEL_UP: zoom = minf(ZOOM_MAX, zoom + 1.0)
		elif button == MOUSE_BUTTON_WHEEL_DOWN: zoom = maxf(ZOOM_MIN, zoom - 1.0)

func key(code: int) -> bool:
	if mode != "rifle": return false
	match code:
		KEY_UP:
			elev += 1
		KEY_DOWN:
			elev -= 1
		KEY_RIGHT:
			wind_c += 1
		KEY_LEFT:
			wind_c -= 1
		KEY_0, KEY_KP_0:
			elev = 0
			wind_c = 0
			toast.emit("Turrets back to zero (100 m).")
		KEY_R:
			_load()
			return true
		_:
			return false
	synth.play("tick")
	return true

## The breath (Shift while in the scope).
func set_breath(on: bool) -> void:
	holding_breath = on and aiming and breath > 0.05 and recover <= 0.0

# ---------- the rifle ----------
func _fire() -> void:
	if cycle > 0.0 or reload_t > 0.0: return
	if mag <= 0:
		synth.play("click")
		toast.emit("Click. Empty: R to reload.")
		return
	mag -= 1
	cycle = 1.1
	recoil = 1.0
	var B := cam.global_basis
	var fwd := -B.z
	# the bore: below the scope by its height, angled up by the zero, the dialled elevation and
	# windage; plus the rifle's own scatter (about 0.1 mil) and, from the hip, a lot more
	var up_mil := Ballistics.zero_angle() + elev * 0.0001
	var right_mil := wind_c * 0.0001
	var spread := 0.0001 if aim > 0.9 else 0.02
	var d := fwd.rotated(B.x, up_mil + randfn(0.0, spread)).rotated(B.y, -right_mil + randfn(0.0, spread))
	var p := cam.global_position - B.y * Ballistics.SIGHT_H
	bullets.append({"p": p, "v": d.normalized() * Ballistics.V0, "t": 0.0, "from": p, "aim_fwd": fwd})
	last_shot = {"from": p, "elev": elev, "wind": wind_c, "zoom": zoom}
	synth.play("shot")
	shot_fired.emit(p)

func _fly_bullets(dt: float) -> void:
	var g := Ballistics.G * City.gravity_k(cam.global_position.x, cam.global_position.z)
	for b in bullets.duplicate():
		var left := dt
		var done := false
		while left > 1e-6 and not done:
			var h := minf(left, 1.0 / 240.0)
			left -= h
			var p0: Vector3 = b.p
			var w := Wind.at(p0.x, p0.z)
			var s := Ballistics.step(p0, b.v, w, h, g)
			var p1: Vector3 = s[0]
			b.v = s[1]
			b.t += h
			# what's hit first along this bit of its path: an animal or a target, then the ground
			# or anything solid
			var r: Dictionary = hit_fn.call(p0, p1) if hit_fn.is_valid() else {}
			var n := maxi(1, int(p0.distance_to(p1) / 0.5))
			var solid_t := -1.0
			for k in range(1, n + 1):
				var q := p0.lerp(p1, float(k) / n)
				if q.y < City.ground_y(q.x, q.z) or col.solid_at(q.x, q.y, q.z):
					solid_t = float(k) / n
					break
			if not r.is_empty() and (solid_t < 0.0 or r.t <= solid_t):
				var at := p0.lerp(p1, r.t)
				r["point"] = at
				r["dist"] = (at - (b.from as Vector3)).length()
				r["v"] = (b.v as Vector3).length()
				r["tof"] = b.t
				_impact(at, r.get("kind", ""))
				hit.emit(r)
				done = true
			elif solid_t >= 0.0:
				var at := p0.lerp(p1, solid_t)
				_impact(at, "ground")
				hit.emit({"kind": "miss", "point": at, "dist": (at - (b.from as Vector3)).length(), "tof": b.t})
				done = true
			else:
				b.p = p1
				if b.t > 3.0 or (b.p as Vector3).distance_to(b.from) > 2500.0: done = true
		if done: bullets.erase(b)

## Where it struck: a puff (of dust, or snow, or splinters, or a spark off steel), and the sound
## of it coming back across the distance at the speed of sound.
func _impact(at: Vector3, kind: String) -> void:
	var d := at.distance_to(cam.global_position)
	var snd: String = {"plate": "ding", "animal": "thwack", "ground": ""}.get(kind, "")
	if snd != "": sounds.append([d / Ballistics.SOUND, snd])
	var puff := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5; sm.height = 1.0; sm.radial_segments = 8; sm.rings = 4
	puff.mesh = sm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var c := Color(0.55, 0.48, 0.38, 0.8)
	if kind == "plate": c = Color(1.0, 0.9, 0.6, 0.9)
	elif kind == "animal": c = Color(0.5, 0.05, 0.03, 0.6)
	elif World.winter(at.x, at.z) > 0.5 or City.on_moon(at.x, at.z): c = Color(0.92, 0.92, 0.95, 0.85)
	elif at.y < City.WATER_Y + 0.3: c = Color(0.85, 0.92, 1.0, 0.8)
	m.albedo_color = c
	puff.material_override = m
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.top_level = true
	add_child(puff)
	puff.global_position = at
	puff.scale = Vector3.ONE * 0.2
	puffs.append([puff, 0.0, 0.25 + d * 0.0012])

# ---------- the rangefinder ----------
func _lase() -> void:
	lase_t = 0.4
	synth.play("tick")
	var p := cam.global_position
	var f := -cam.global_basis.z
	lased = -1.0
	lased_angle = rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))
	var step := 1.0
	var t := 2.0
	while t < 1500.0:
		var a := p + f * (t - step)
		var b := p + f * t
		var r: Dictionary = hit_fn.call(a, b) if hit_fn.is_valid() else {}
		if not r.is_empty():
			lased = t - step + step * float(r.t)
			return
		if b.y < City.ground_y(b.x, b.z) or col.solid_at(b.x, b.y, b.z):
			lased = t
			return
		t += step
		step = minf(4.0, 1.0 + t * 0.01)

# ---------- every frame ----------
func update(dt: float, moving: float) -> void:
	sway_t += dt
	cycle = maxf(0.0, cycle - dt)
	reload_t = maxf(0.0, reload_t - dt)
	lase_t = maxf(0.0, lase_t - dt)
	recoil = maxf(0.0, recoil - dt * 3.5)
	heart = clampf(heart + (dt * 0.12 if moving > 6.0 else -dt * 0.05), 0.0, 1.0)
	# the breath
	if holding_breath:
		breath -= dt / (4.0 + 0.4 * hunter_level)
		if breath <= 0.0:
			holding_breath = false
			recover = 3.0
	else:
		breath = minf(1.0, breath + dt * 0.25)
		recover = maxf(0.0, recover - dt)
	var want_aim := 1.0 if aiming and mode in ["rifle", "rangefinder"] else 0.0
	aim = move_toward(aim, want_aim, dt * 5.0)
	# the wobble: slow breathing sway plus the pulse, halved crouching, near still holding breath
	var A := 0.0035 * (1.0 - 0.05 * (hunter_level - 1))
	if player.crouch: A *= 0.5
	if moving > 0.5: A *= 2.5
	A *= 1.0 + heart * 1.5
	if holding_breath: A *= 0.18
	elif recover > 0.0: A *= 1.7
	var beat := pow(maxf(0.0, sin(sway_t * TAU * (1.1 + heart * 0.9))), 8.0) * 0.25
	var sx := sin(sway_t * 0.53) * 0.6 + sin(sway_t * 1.31 + 1.0) * 0.4
	var sy := sin(sway_t * 0.41 + 2.0) * 0.6 + sin(sway_t * 1.07) * 0.3 + (sin(sway_t * TAU * 0.22) * 0.6 if not holding_breath else 0.0) + beat
	sway = Vector2(sx, sy) * A * (aim if mode == "rifle" else 0.5 * aim)
	# the view: the scope's magnification or the rangefinder's 7x
	# (the rangefinder's 7x field is a little over 6°: like a 5.5x rifle scope's)
	player.zoom = lerpf(1.0, zoom if mode == "rifle" else 3.6, aim) if mode in ["rifle", "rangefinder"] else 1.0
	# the held thing's place in the view
	var kick := recoil * recoil
	if mode == "rifle":
		rifle_n.transform = Transform3D(Basis.from_euler(Vector3(kick * 0.25, 0, 0)), Vector3(0.18, -0.2, -0.32).lerp(Vector3(0, -0.06, 0.02), aim) + Vector3(0, 0, kick * 0.05))
		rifle_n.visible = aim < 0.95
		# the bolt: up and back, then home
		var c := 1.0 - cycle / 1.1 if cycle > 0.0 else 1.0
		var open := sin(clampf(c, 0.0, 1.0) * PI) if cycle > 0.0 else 0.0
		bolt_n.rotation.z = open * 1.1
		bolt_n.position.z = -0.1 + open * 0.07
		if cycle > 0.0 and cycle - dt <= 0.55 and cycle > 0.55: synth.play("clunk")
	elif mode == "rangefinder":
		rf_n.transform = Transform3D(Basis.IDENTITY, Vector3(0.12, -0.14, -0.3).lerp(Vector3(0, 0, 0.05), aim))
		rf_n.visible = aim < 0.95
	elif mode == "windmeter":
		wm_n.transform = Transform3D(Basis.from_euler(Vector3(0.15, -0.2, 0)), Vector3(0.12, -0.08, -0.32))
		var w := Wind.at(cam.global_position.x, cam.global_position.z)
		wm_cups.rotation.y += dt * w.length() * 6.0
		wm_lcd.text = wind_text(w)
	_fly_bullets(dt)
	for s in sounds.duplicate():
		s[0] -= dt
		if s[0] <= 0.0:
			synth.play(s[1])
			sounds.erase(s)
	for p in puffs.duplicate():
		p[1] += dt
		var k: float = p[1] / 1.4
		var n: MeshInstance3D = p[0]
		n.scale = Vector3.ONE * float(p[2]) * (1.0 + k * 3.0)
		(n.material_override as StandardMaterial3D).albedo_color.a = 0.8 * (1.0 - k)
		if k >= 1.0:
			n.queue_free()
			puffs.erase(p)

## The wind relative to where you're facing: its speed, the clock it's blowing from, and its
## full-value crossing part (what pushes a bullet).
func wind_text(w: Vector3) -> String:
	var f := -cam.global_basis.z
	f.y = 0.0
	f = f.normalized()
	var right := f.cross(Vector3.UP)
	var from := -w
	var spd := w.length()
	if spd < 0.2: return "%.1f m/s\ncalm" % spd
	var ang := atan2(from.dot(right), from.dot(f))
	var clock := int(round(wrapf(ang / TAU * 12.0, 0.0, 12.0)))
	if clock == 0: clock = 12
	var cross := w.dot(right)
	return "%.1f m/s\nfrom %d o'clock\n%.1f %s" % [spd, clock, absf(cross), "→" if cross > 0.0 else "←"]

## What the scope's turrets read (for the overlay).
func turret_text() -> String:
	return "ELEV %+.1f mil   WIND %+.1f mil   %d×   %d/%d" % [elev * 0.1, wind_c * 0.1, int(zoom), mag, inv.count("ammo")]

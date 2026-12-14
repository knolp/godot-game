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
## The two guns from the gun shop in Fyrisstad (6 and 7): a semi-automatic .308 rifle with a
## red-dot sight and a 20-round magazine, and a 9 mm pistol with 17. Right mouse brings the sights
## up (no scope: 1.6× and 1.25×, so close work), left mouse fires, one shot per click as fast as
## you can click; R reloads. Same real bullets, flown the same way (the pistol's slow, fat bullet
## loses its speed far faster: past 100 m you're lobbing it).
##
## Something to swing (8 changes between what you've got): a baseball bat, an ice hockey stick,
## a crowbar. Left mouse swings. It knocks against walls, and it'll put down a hare.
##
## The rangefinder: right mouse to look through it (7×), left mouse to lase: the distance to
## whatever's under the box, and the angle up or down.
## The wind meter: held up in front of you, its display gives the wind's speed and where it's
## coming from relative to where you're facing, with how much of it is crossing your line.

signal toast(text: String)
signal shot_fired(at: Vector3)                     # every shot is heard far off
signal hit(result: Dictionary)                     # something was hit (main sorts out what)
signal heart_used                                   # left mouse with the Demon Heart in hand

const MAG := 5
## The guns: magazine, muzzle velocity, drag next to the 6.5's, time between shots, scatter aimed
## and from the hip (rad), the sights' magnification, its cartridges.
const GUNS := {
	"rifle": {"mag": 5, "v0": 790.0, "drag": 1.0, "cycle": 1.1, "spread": 0.0001, "hip": 0.02, "zoom": 0.0, "ammo": "ammo", "kick": 1.0},
	"carbine": {"mag": 20, "v0": 820.0, "drag": 1.05, "cycle": 0.11, "spread": 0.0006, "hip": 0.012, "zoom": 1.6, "ammo": "ammo308", "kick": 0.55},
	"pistol": {"mag": 17, "v0": 360.0, "drag": 3.1, "cycle": 0.09, "spread": 0.0015, "hip": 0.018, "zoom": 1.25, "ammo": "ammo9", "kick": 0.7},
}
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
var carbine_n: Node3D
var pistol_n: Node3D
var slide_n: Node3D               # the pistol's slide (back on each shot)
var flash_n: OmniLight3D          # the muzzle flash's light
var flash_t := 0.0
var mags := {"rifle": 0, "carbine": 0, "pistol": 0}
const MELEE := {"bat": 0.55, "klubba": 0.5, "kofot": 0.45}   # time a swing takes
var melee_n := {}                  # kind -> model
var heart_n: Node3D                # the Demon Heart in your hand
var heart_l: OmniLight3D
var _ht := 0.0
var swing := 0.0                   # 1 at the start of a swing, down to 0
var _swung := false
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
	carbine_n = _carbine_model()
	pistol_n = _pistol_model()
	heart_n = Demon.heart_model()
	heart_n.visible = false
	cam.add_child(heart_n)
	heart_l = OmniLight3D.new()
	heart_l.light_color = Color(1.0, 0.2, 0.05)
	heart_l.omni_range = 2.0
	heart_n.add_child(heart_l)
	for k in MELEE:
		melee_n[k] = _melee_model(k)
		(melee_n[k] as Node3D).visible = false
		cam.add_child(melee_n[k])
	flash_n = OmniLight3D.new()
	flash_n.light_color = Color(1.0, 0.75, 0.4)
	flash_n.omni_range = 9.0
	flash_n.light_energy = 0.0
	flash_n.shadow_enabled = false
	cam.add_child(flash_n)
	for n in [rifle_n, rf_n, wm_n, carbine_n, pistol_n]:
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
## The two new ones, pointing down -Z. The rifle: black, a pistol grip, a curved 20-round
## magazine, a ventilated handguard, a red-dot sight on the rail (its dot lit).
func _carbine_model() -> Node3D:
	var r := Node3D.new()
	var black := _m(Color(0.06, 0.06, 0.065), 0.55, 0.2)
	var grey := _m(Color(0.2, 0.21, 0.22), 0.5, 0.5)
	var tan := _m(Color(0.55, 0.48, 0.36), 0.7)
	_b(r, Vector3(0.05, 0.1, 0.26), Vector3(0, -0.05, 0.26), tan)                              # stock
	_b(r, Vector3(0.03, 0.03, 0.12), Vector3(0, -0.01, 0.12), black)                           # buffer tube
	_b(r, Vector3(0.05, 0.075, 0.24), Vector3(0, -0.01, -0.04), black)                          # receiver
	_b(r, Vector3(0.04, 0.1, 0.045), Vector3(0, -0.085, 0.04), tan, Vector3(-0.3, 0, 0))       # grip
	_b(r, Vector3(0.032, 0.17, 0.06), Vector3(0, -0.12, -0.08), black, Vector3(0.25, 0, 0))    # the magazine, curved forward
	_b(r, Vector3(0.055, 0.06, 0.32), Vector3(0, -0.005, -0.32), grey)                          # handguard
	for k in 5: _b(r, Vector3(0.057, 0.012, 0.025), Vector3(0, 0.006, -0.22 - k * 0.05), black)
	_b(r, Vector3(0.024, 0.012, 0.5), Vector3(0, 0.032, -0.18), black)                         # the rail
	_c(r, 0.009, 0.008, 0.28, Vector3(0, 0.0, -0.6), black)                                    # barrel
	_c(r, 0.013, 0.013, 0.05, Vector3(0, 0.0, -0.74), black)                                    # flash hider
	# the red-dot: two rings on a mount (you look through it), the dot lit in the glass
	for rz in [-0.045, -0.115]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.019
		tm.outer_radius = 0.025
		tm.rings = 20
		tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = black
		ring.rotation.x = PI / 2
		ring.position = Vector3(0, 0.068, rz)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(ring)
	_b(r, Vector3(0.03, 0.02, 0.07), Vector3(0, 0.043, -0.08), black)
	var dot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.0016; sm.height = 0.0032
	dot.mesh = sm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(1.0, 0.1, 0.05)
	dm.emission_enabled = true
	dm.emission = Color(1.0, 0.1, 0.05)
	dm.emission_energy_multiplier = 4.0
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material_override = dm
	dot.position = Vector3(0, 0.068, -0.115)
	r.add_child(dot)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.7, 0.6, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_c(r, 0.019, 0.019, 0.002, Vector3(0, 0.068, -0.116), glass)
	return r

## The pistol: a polymer frame and grip, the steel slide (it comes back on each shot), three-dot
## sights.
func _pistol_model() -> Node3D:
	var r := Node3D.new()
	var black := _m(Color(0.07, 0.07, 0.075), 0.6)
	var steel := _m(Color(0.16, 0.16, 0.17), 0.35, 0.8)
	var white := _m(Color(0.95, 0.95, 0.9), 0.4)
	_b(r, Vector3(0.03, 0.12, 0.055), Vector3(0, -0.07, 0.03), black, Vector3(-0.28, 0, 0))     # grip
	_b(r, Vector3(0.03, 0.03, 0.17), Vector3(0, -0.012, -0.04), black)                           # frame
	_b(r, Vector3(0.006, 0.03, 0.05), Vector3(0, -0.035, -0.02), black)                          # trigger guard
	slide_n = Node3D.new()
	r.add_child(slide_n)
	_b(slide_n, Vector3(0.028, 0.032, 0.185), Vector3(0, 0.018, -0.045), steel)
	_b(slide_n, Vector3(0.006, 0.008, 0.006), Vector3(0, 0.038, -0.13), steel)                  # front sight
	_b(slide_n, Vector3(0.002, 0.003, 0.002), Vector3(0, 0.039, -0.1335), white)
	_b(slide_n, Vector3(0.022, 0.008, 0.006), Vector3(0, 0.038, 0.04), steel)                   # rear sight
	for sx in [-0.007, 0.007]: _b(slide_n, Vector3(0.002, 0.003, 0.002), Vector3(sx, 0.039, 0.0365), white)
	return r

## The swung things, held at the grip (the origin), pointing up (+Y) and a little forward.
func _melee_model(kind: String) -> Node3D:
	var r := Node3D.new()
	match kind:
		"bat":
			var wood := _m(Color(0.78, 0.6, 0.38), 0.45)
			_c(r, 0.017, 0.033, 0.84, Vector3(0, 0.38, 0), wood, Vector3.ZERO)
			_c(r, 0.025, 0.025, 0.1, Vector3(0, -0.02, 0), _m(Color(0.1, 0.1, 0.1)), Vector3.ZERO)
		"klubba":
			var blk := _m(Color(0.15, 0.15, 0.18), 0.4)
			_c(r, 0.016, 0.016, 1.0, Vector3(0, 0.45, 0), blk, Vector3.ZERO)
			_b(r, Vector3(0.03, 0.07, 0.3), Vector3(0, 0.95, -0.12), blk, Vector3(0.2, 0, 0))
			_c(r, 0.019, 0.019, 0.12, Vector3(0, 0.0, 0), _m(Color(0.9, 0.9, 0.9)), Vector3.ZERO)
		"kofot":
			var red := _m(Color(0.6, 0.08, 0.06), 0.35, 0.5)
			_c(r, 0.012, 0.012, 0.7, Vector3(0, 0.3, 0), red, Vector3.ZERO)
			_b(r, Vector3(0.025, 0.02, 0.1), Vector3(0, 0.66, -0.04), red, Vector3(0.6, 0, 0))
	return r

func is_melee() -> bool: return MELEE.has(mode)

func set_mode(m: String) -> void:
	if m == mode: return
	if GUNS.has(mode): mags[mode] = mag
	mode = m
	aiming = false
	rifle_n.visible = m == "rifle"
	carbine_n.visible = m == "carbine"
	pistol_n.visible = m == "pistol"
	for k in melee_n: (melee_n[k] as Node3D).visible = m == k
	heart_n.visible = m == "demon_heart"
	rf_n.visible = m == "rangefinder"
	wm_n.visible = m == "windmeter"
	if GUNS.has(m):
		mag = mags[m]
		if mag == 0: _load(true)

func is_gun() -> bool: return GUNS.has(mode)

func busy() -> bool: return mode != ""

func _load(quiet := false) -> void:
	var g: Dictionary = GUNS.get(mode, GUNS.rifle)
	var want: int = g.mag - mag
	var n := mini(want, inv.count(g.ammo))
	if n <= 0:
		if not quiet: toast.emit("No rounds left. Jakt & Fiske in Ekeby has them." if inv.count(g.ammo) == 0 else "The magazine's full.")
		return
	inv.take(g.ammo, n)
	mag += n
	if not quiet:
		reload_t = 0.5 + 0.4 * n if mode == "rifle" else 1.6
		synth.play("clunk")

# ---------- input ----------
func press(button: int, down: bool) -> void:
	if mode == "": return
	if button == MOUSE_BUTTON_RIGHT:
		if mode in ["rifle", "rangefinder", "carbine", "pistol"]: aiming = down
		return
	if button == MOUSE_BUTTON_LEFT and down:
		if mode == "demon_heart":
			heart_used.emit()
			return
		if is_melee() and swing <= 0.0:
			swing = 1.0
			_swung = false
			synth.play("tock")
		if is_gun(): _fire()
		elif mode == "rangefinder": _lase()
	if mode == "rifle" and aiming and down:
		if button == MOUSE_BUTTON_WHEEL_UP: zoom = minf(ZOOM_MAX, zoom + 1.0)
		elif button == MOUSE_BUTTON_WHEEL_DOWN: zoom = maxf(ZOOM_MIN, zoom - 1.0)

func key(code: int) -> bool:
	if mode in ["carbine", "pistol"] and code == KEY_R:
		_load()
		return true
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
	var g: Dictionary = GUNS[mode]
	mag -= 1
	cycle = g.cycle
	recoil = g.kick
	var B := cam.global_basis
	var fwd := -B.z
	# the bore: below the scope by its height, angled up by the zero, the dialled elevation and
	# windage; plus the rifle's own scatter (about 0.1 mil) and, from the hip, a lot more
	var rifle := mode == "rifle"
	var up_mil := Ballistics.zero_angle() + elev * 0.0001 if rifle else 0.0
	var right_mil := wind_c * 0.0001 if rifle else 0.0
	var spread: float = g.spread if aim > 0.9 else g.hip
	var d := fwd.rotated(B.x, up_mil + randfn(0.0, spread)).rotated(B.y, -right_mil + randfn(0.0, spread))
	var p := cam.global_position - B.y * Ballistics.SIGHT_H
	bullets.append({"p": p, "v": d.normalized() * float(g.v0), "t": 0.0, "from": p, "aim_fwd": fwd, "drag": g.drag})
	last_shot = {"from": p, "elev": elev, "wind": wind_c, "zoom": zoom, "gun": mode}
	synth.play({"rifle": "shot", "carbine": "crack", "pistol": "pop"}[mode])
	if not rifle:
		flash_t = 0.05
		flash_n.position = Vector3(0.1, -0.1, -0.8) if mode == "carbine" else Vector3(0.14, -0.1, -0.45)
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
			var s := Ballistics.step(p0, b.v, w, h, g, float(b.get("drag", 1.0)))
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
	puff.layers |= Interiors.ME
	add_child(puff)
	puff.global_position = at
	puff.scale = Vector3.ONE * 0.2
	puffs.append([puff, 0.0, 0.25 + d * 0.0012])

## The swing reaches out to 2 m: an animal, or a wall (a thud and a puff), or nothing.
func _melee_hit() -> void:
	var p := cam.global_position - cam.global_basis.y * 0.3
	var f := -cam.global_basis.z
	for k in 8:
		var a := p + f * (0.3 + k * 0.24)
		var b := a + f * 0.24
		var r: Dictionary = hit_fn.call(a, b) if hit_fn.is_valid() else {}
		if not r.is_empty() and r.get("kind", "") == "animal":
			var at := a.lerp(b, r.t)
			r["point"] = at
			r["dist"] = at.distance_to(p)
			r["v"] = 20.0
			r["tof"] = 0.0
			last_shot = {"from": p, "gun": mode}
			synth.play("thwack")
			_impact(at, "animal")
			hit.emit(r)
			return
		if col.solid_at(b.x, b.y, b.z) or b.y < City.ground_y(b.x, b.z):
			synth.play("thunk")
			_impact(b, "ground")
			recoil = 0.4
			return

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
	var want_aim := 1.0 if aiming and mode in ["rifle", "rangefinder", "carbine", "pistol"] else 0.0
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
	if mode in ["carbine", "pistol"]:
		sway *= 0.6
		player.zoom = lerpf(1.0, GUNS[mode].zoom, aim)
	flash_t = maxf(0.0, flash_t - dt)
	flash_n.light_energy = 6.0 if flash_t > 0.0 else 0.0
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
	elif mode == "carbine":
		# from the hip at the right, or the red dot up to your eye (the dot's on the camera's axis)
		carbine_n.transform = Transform3D(Basis.from_euler(Vector3(kick * 0.12, 0, 0)), Vector3(0.17, -0.19, -0.3).lerp(Vector3(0, -0.068, -0.14), aim) + Vector3(0, 0, kick * 0.05))
	elif mode == "pistol":
		pistol_n.transform = Transform3D(Basis.from_euler(Vector3(kick * 0.45, 0, 0)), Vector3(0.16, -0.17, -0.34).lerp(Vector3(0, -0.04, -0.55), aim) + Vector3(0, kick * 0.02, kick * 0.03))
		slide_n.position.z = 0.03 * clampf(cycle / 0.09, 0.0, 1.0)
	elif mode == "demon_heart":
		# held out in front, beating
		_ht += dt
		var hb := pow(maxf(0.0, sin(_ht * TAU * 1.1)), 12.0)
		heart_n.transform = Transform3D(Basis.from_euler(Vector3(0.2, _ht * 0.3, 0.1)).scaled(Vector3.ONE * 0.75 * (1.0 + hb * 0.12)), Vector3(0.13, -0.15, -0.42))
		heart_l.light_energy = 0.3 + hb * 1.5
	elif is_melee():
		# held up over the right shoulder; a swing comes round and down across to the left
		var n: Node3D = melee_n[mode]
		var k := 1.0 - swing          # 0 at the start .. 1 done
		var arc := sin(clampf(k / 0.55, 0.0, 1.0) * PI * 0.5) if k < 0.55 else 1.0 - (k - 0.55) / 0.45
		var rest := Transform3D(Basis.from_euler(Vector3(-0.35, 0.3, -0.5)), Vector3(0.28, -0.32, -0.35))
		var hit_xf := Transform3D(Basis.from_euler(Vector3(-1.5, -0.2, 1.1)), Vector3(-0.15, -0.25, -0.5))
		n.transform = rest.interpolate_with(hit_xf, arc) if swing > 0.0 else rest
		if swing > 0.0:
			swing = maxf(0.0, swing - dt / float(MELEE[mode]))
			if not _swung and k > 0.3:
				_swung = true
				_melee_hit()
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

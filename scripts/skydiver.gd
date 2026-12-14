class_name Skydiver
extends Node3D
## You, out in the air: bailed out of an aircraft (F in flight), fired out of the VX-1 on its
## ejection seat, or off something high. Freefall, belly to earth at 190 km/h with the wind
## roaring and the ground coming up; W dives head-down (280 km/h), S arches back, A/D turn.
## Space pulls: the pilot chute, the canopy snivelling open, the opening shock. Under the canopy
## A/D are the steering toggles (hold one for a diving spiral), S the brakes, W the front risers;
## and near the ground, S is the flare that turns your speed into a soft landing. The audible
## altimeter beeps as you get low; if you're still in freefall at 230 m the AAD fires your reserve.
## Bailing out of a car at speed is a tumble down the road instead.
##
## The wingsuit: E in freefall spreads its wings (arms to body, between the legs) and you fly. It
## glides about 2.6 to 1 at 160 km/h, sinking 60 km/h; W pitches down for speed (230 km/h and
## more), S pitches up and trades the speed for height (a swoop; hold it and you'll stall). A/D
## bank and turn. Near the ground or a mountainside a proximity readout counts down the gap.
## E again folds it back to freefall, Space pulls from flight.
##
## Positions are the chart's, like yours on foot (planet_move carries it when the chart moves).

signal toast(text: String)

enum { OFF, SEAT, FREEFALL, DEPLOY, CANOPY, TUMBLE, DOWN, WINGSUIT }
const WS_V := 45.0                  # the wingsuit's best-glide airspeed, m/s
const WS_GAMMA := 0.37              # and its glide angle (2.6:1)
const G := 9.8
const TRIM := 11.0                  # canopy airspeed, hands off
const SINK := 4.6
const AAD_ALT := 230.0

var state := OFF
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var t := 0.0
var fpv := false
var col: CityCollision
var done := false                   # landed and up: main hands you back your feet
var reserve := false

var rig: Node3D                     # the jumper (and canopy) as one, at pos
var body: Node3D                    # the jumper, posed
var limbs := {}                     # name -> Node3D pivot
var canopy: Node3D
var pilot: Node3D
var seat: Node3D
var synth: CarSynth
var hud: CanvasLayer
var _alt_l: Label
var _spd_l: Label
var _warn_l: Label
var _lines: Control

var _bank := 0.0
var _dive := 0.0
var _air := TRIM                    # canopy airspeed (it lags, which is what the flare uses)
var _sink := SINK
var _open := 0.0                    # canopy inflation 0..1
var _shake := 0.0
var _beep_t := 0.0
var _seat_up := Vector3.UP
var _debris: Array = []             # {node, v, w, rest_t}
var _puffs: Array = []              # {mi, mat, v, t, life, r0, r1}
var _wall_t := 0.0
var _tumble_w := Vector3.ZERO
var _land_msg := ""
var _rng := RandomNumberGenerator.new()
var _peak := 0.0                    # the fastest you fell
var _t_total := 0.0
var _look_h := 0.0
var _look_p := 0.0
var wings: Node3D                   # the wingsuit's membranes (shown flying it)
var _pitch := 0.0                   # the wingsuit's pitch input, smoothed (-1 up .. 1 down)
var _gap := 1e9                     # how near the ground or the hill ahead is (proximity)
var best_glide := 0.0
var _ws_dist := 0.0                 # how far you've flown it

const SUIT := Color(0.95, 0.42, 0.08)
const SUIT2 := Color(0.12, 0.2, 0.35)
const CANOPY_C := [Color(0.85, 0.1, 0.12), Color(0.97, 0.95, 0.9), Color(0.98, 0.75, 0.1), Color(0.97, 0.95, 0.9), Color(0.85, 0.1, 0.12)]

func setup(collision: CityCollision) -> void:
	col = collision
	_rng.randomize()
	synth = CarSynth.new()
	add_child(synth)
	_build()
	_build_hud()
	rig.visible = false
	hud.visible = false
	set_process(false)

# ---------- starting ----------
## Out of an aircraft (or off something high): freefall from p at velocity v, facing yaw.
func start_freefall(p: Vector3, v: Vector3, facing: float) -> void:
	_begin(p, v, facing)
	state = FREEFALL
	_dive = 0.0
	synth.play("thwack")

## Out of the VX-1 on the seat: the rocket fires along up (the jet's own up).
func start_eject(p: Vector3, v: Vector3, facing: float, up: Vector3, glass: MeshInstance3D) -> void:
	_begin(p, v, facing)
	state = SEAT
	_seat_up = up.normalized()
	seat.visible = true
	_shake = 1.0
	synth.play("shot")
	# the canopy glass goes first, tumbling away
	if glass:
		var g := MeshInstance3D.new()
		g.mesh = glass.mesh
		g.material_override = glass.material_override
		add_child(g)
		g.global_transform = glass.global_transform
		_debris.append({"node": g, "v": v + up * 22.0 + Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3)), "w": Vector3(_rng.randf_range(-6, -2), _rng.randf_range(-2, 2), _rng.randf_range(-2, 2)), "rest_t": -1.0})

## Out of a car at speed: a tumble down the road.
func start_tumble(p: Vector3, v: Vector3, facing: float) -> void:
	_begin(p, v, facing)
	state = TUMBLE
	_tumble_w = Vector3(_rng.randf_range(4, 9), 0, _rng.randf_range(-3, 3))
	_land_msg = "You bailed out at %d km/h. Everything hurts." % int(v.length() * 3.6)
	_shake = 0.8
	synth.play("clunk")

func _begin(p: Vector3, v: Vector3, facing: float) -> void:
	pos = p
	vel = v
	yaw = facing
	t = 0.0
	_t_total = 0.0
	_peak = 0.0
	done = false
	reserve = false
	_open = 0.0
	_air = TRIM
	_sink = SINK
	_bank = 0.0
	_land_msg = ""
	_look_h = 0.0
	_look_p = 0.0
	canopy.visible = false
	pilot.visible = false
	seat.visible = false
	rig.visible = true
	rig.rotation = Vector3.ZERO
	body.rotation = Vector3.ZERO
	body.position = Vector3.ZERO
	hud.visible = true
	synth.active = true
	set_process(true)

func active() -> bool: return state != OFF

# ---------- each frame ----------
func _floor(p: Vector3) -> float:
	return col.floor_y(p.x, p.z, p.y + 0.5)

func agl() -> float: return pos.y - _floor(pos)

func _in_water(p: Vector3) -> bool:
	return not Planet.far and City.land_y(p.x, p.z) < City.WATER_Y - 0.3 and _floor(p) < City.WATER_Y + 0.3

## One frame: the physics, the pose, the camera (look and pitch are the mouse's orbit).
func update(dt: float, cam: Camera3D, look: float, pitch: float, base_fov: float) -> void:
	if state == OFF: return
	t += dt
	_t_total += dt
	_look_h = look
	_look_p = pitch
	var f := Input.get_axis("back", "forward")
	var s := Input.get_axis("left", "right")
	match state:
		SEAT: _seat_phys(dt)
		FREEFALL: _freefall(dt, f, s)
		WINGSUIT: _wingsuit(dt, f, s)
		DEPLOY: _deploy(dt, f, s)
		CANOPY: _canopy(dt, f, s)
		TUMBLE: _tumble(dt)
		DOWN: _down(dt)
	_peak = maxf(_peak, -vel.y)
	_pose(dt)
	_animate_debris(dt)
	_camera(dt, cam, base_fov)
	_hud(dt)
	_sound(dt)

func pull() -> void:
	if state == FREEFALL or state == WINGSUIT:
		if state == WINGSUIT: wings.visible = false
		_start_deploy()

## E: the wingsuit's wings out (or folded again).
func toggle_wings() -> void:
	if state == FREEFALL:
		state = WINGSUIT
		wings.visible = true
		_pitch = 0.0
		_ws_dist = 0.0
		synth.play("thunk")
		toast.emit("Wings out! W down for speed, S up (swoop, but watch the stall), A/D bank. E folds, Space pulls.")
	elif state == WINGSUIT:
		state = FREEFALL
		wings.visible = false

## The wingsuit: a glider whose glide angle you set with its pitch. Flying along direction d
## at airspeed v, drag k·v² balances gravity's pull along the path at best glide; pitch down and
## the speed builds, pitch up and it bleeds off into height. Its wings only turn the flight path
## as fast as there's airspeed to do it, so slow and nose-up it stalls and drops.
func _wingsuit(dt: float, f: float, s: float) -> void:
	var air := Wind.at(pos.x, pos.z)
	var rel := vel - air
	var v := maxf(rel.length(), 0.1)
	var dir := rel / v
	_pitch = move_toward(_pitch, f, dt * 1.6)
	var gamma := WS_GAMMA + (_pitch * 0.55 if _pitch > 0.0 else _pitch * 0.6)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var want := (fwd * cos(gamma) + Vector3.DOWN * sin(gamma)).normalized()
	var auth := clampf(v / 30.0, 0.0, 1.4)
	dir = dir.slerp(want, minf(1.0, auth * 1.6 * dt))
	var k := G * sin(WS_GAMMA) / (WS_V * WS_V)
	v += (-G * dir.y - k * v * v) * dt
	v = maxf(v, 2.0)
	rel = dir * v
	# under 22 m/s the wings lose their bite: you sag (a stall)
	if v < 22.0: rel.y -= G * (1.0 - v / 22.0) * dt * 1.4
	vel = rel + air
	yaw -= s * 1.1 * clampf(v / WS_V, 0.3, 1.4) * dt
	_bank = lerpf(_bank, -s * 0.7, minf(1.0, dt * 3.0))
	_ws_dist += Vector2(vel.x, vel.z).length() * dt
	var vs := maxf(-vel.y, 0.5)
	best_glide = maxf(best_glide, Vector2(vel.x, vel.z).length() / vs)
	# proximity: the gap below, and to the hill ahead along where you're going
	var gap := agl()
	var hv := Vector3(vel.x, 0, vel.z)
	if hv.length() > 1.0:
		for tt in [0.6, 1.2, 2.0]:
			var q: Vector3 = pos + vel * tt
			var gq := q.y - _floor(q)
			gap = minf(gap, maxf(gq, 0.0) + hv.length() * tt * 0.15)
	_gap = gap
	_move(dt)

## How the flight's going, for the bottom line.
func wingsuit_text() -> String:
	var hs := Vector2(vel.x, vel.z).length()
	return "%d km/h · glide %.1f:1 · %.1f km flown" % [int(hs * 3.6), hs / maxf(-vel.y, 0.5), _ws_dist / 1000.0]

func toggle_view() -> void:
	fpv = not fpv

func _start_deploy() -> void:
	state = DEPLOY
	t = 0.0
	pilot.visible = true
	canopy.visible = true
	canopy.scale = Vector3(0.05, 0.05, 0.05)
	_air = Vector2(vel.x, vel.z).length()
	synth.play("thunk")

# freefall: gravity against the drag of a body in the air, steered by how you hold it
func _freefall(dt: float, f: float, s: float) -> void:
	var a := agl()
	var air := Wind.at(pos.x, pos.z) * clampf(1.0 + a / 300.0, 1.0, 3.0)
	var rel := vel - air
	_dive = move_toward(_dive, maxf(f, 0.0), dt * 1.5)
	var vt := lerpf(54.0, 80.0, _dive) - 6.0 * maxf(-f, 0.0)
	var k := G / (vt * vt)
	var acc := Vector3(0, -G, 0) - rel * rel.length() * k
	vel += acc * dt
	# tracking: the body is a wing of sorts, and flies where it points
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var want := fwd * (10.0 + 24.0 * _dive - 8.0 * maxf(-f, 0.0))
	var h := Vector3(rel.x, 0, rel.z).lerp(want, minf(1.0, dt * 0.8))
	vel = Vector3(h.x + air.x, vel.y, h.z + air.z)
	yaw -= s * 1.9 * dt
	_bank = lerpf(_bank, -s * 0.6, minf(1.0, dt * 4.0))
	_move(dt)
	if state != FREEFALL: return
	# the AAD: still going fast this low and it fires the reserve itself
	if a < AAD_ALT and -vel.y > 35.0 and state == FREEFALL:
		reserve = true
		toast.emit("Your AAD fired the reserve at %d m!" % int(a))
		_start_deploy()

# the seat: the rocket, then it falls away
func _seat_phys(dt: float) -> void:
	if t < 0.3:
		vel += _seat_up * 110.0 * dt
		_shake = 1.0
		for k in 2:
			_smoke_puff(pos - _seat_up * 0.8 + Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-0.3, 0.3)), Color(1.0, 0.7, 0.3), 3.0, 0.4, 0.5, 1.6)
	else:
		if int(t * 20.0) != int((t - dt) * 20.0) and t < 1.0:
			_smoke_puff(pos, Color(0.85, 0.85, 0.85, 0.6), 0.0, 0.5, 2.0, 2.5)
	var rel := vel - Wind.at(pos.x, pos.z)
	vel += (Vector3(0, -G, 0) - rel * rel.length() * (G / (62.0 * 62.0))) * dt
	_move(dt)
	if state != SEAT: return
	if t > 1.1:
		# man-seat separation: the seat goes its own way
		seat.visible = false
		var sd := MeshInstance3D.new()
		var sm := seat.get_child(0) as MeshInstance3D
		sd.mesh = sm.mesh
		sd.material_override = sm.material_override
		add_child(sd)
		sd.global_transform = sm.global_transform
		_debris.append({"node": sd, "v": vel + Vector3(0, -3, 0) - Vector3(sin(yaw), 0, cos(yaw)) * 3.0, "w": Vector3(_rng.randf_range(-4, 4), _rng.randf_range(-2, 2), _rng.randf_range(-4, 4)), "rest_t": -1.0})
		state = FREEFALL
		t = 0.0
		synth.play("click")
		if agl() < 1500.0:
			toast.emit("Seat away. Chute's opening!")
			_start_deploy()
		else:
			toast.emit("Seat away. You're in freefall: Space to pull (or the AAD will, low down).")

# the opening: pilot chute, snivel, the shock
func _deploy(dt: float, f: float, s: float) -> void:
	var dur := 1.6
	var k := clampf(t / dur, 0.0, 1.0)
	_open = smoothstep(0.15, 1.0, k)
	var wob := 1.0 + 0.12 * sin(t * 18.0) * (1.0 - _open)
	canopy.scale = Vector3(0.15 + 0.85 * _open * wob, 0.15 + 0.85 * _open, 0.2 + 0.8 * _open)
	pilot.visible = k < 0.95
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var air := Wind.at(pos.x, pos.z)
	var target := fwd * TRIM + air + Vector3(0, -SINK, 0)
	var grip := lerpf(0.3, 4.5, smoothstep(0.35, 0.8, k))
	var before := vel
	vel = vel.lerp(target, 1.0 - exp(-dt * grip))
	vel.y -= G * dt * (1.0 - _open) * 0.5
	var g_load := (vel - before).length() / maxf(dt, 0.001) / G
	if g_load > 2.0:
		_shake = maxf(_shake, clampf(g_load / 6.0, 0.2, 1.0))
		if k > 0.4 and k < 0.6 and int(t * 10.0) != int((t - dt) * 10.0): synth.play("clunk")
	yaw -= s * 0.5 * dt
	_move(dt)
	if state == DEPLOY and k >= 1.0:
		state = CANOPY
		t = 0.0
		canopy.scale = Vector3.ONE
		_air = TRIM
		_sink = SINK
		toast.emit("Good canopy. A/D steer · S brakes, flare near the ground · W front risers")

# under the canopy
func _canopy(dt: float, f: float, s: float) -> void:
	var brakes := maxf(-f, 0.0)
	var risers := maxf(f, 0.0)
	var turn := s * (0.85 + 0.45 * risers) * (1.0 - 0.4 * brakes)
	yaw -= turn * dt
	_bank = lerpf(_bank, -turn * 0.55, minf(1.0, dt * 2.5))
	var air_want := TRIM + 4.0 * risers - 6.5 * brakes + 2.5 * absf(s)
	# airspeed lags: pull the brakes from full speed and the canopy lifts you for a moment
	_air = move_toward(_air, air_want, dt * (1.4 if air_want < _air else 2.0))
	var sink_want := SINK + 2.2 * risers - 1.2 * brakes + 5.0 * absf(s) * (0.5 + 0.5 * risers)
	var flare := maxf(0.0, _air - air_want) * brakes * 1.25
	_sink = lerpf(_sink, sink_want - flare, minf(1.0, dt * 3.0))
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var air := Wind.at(pos.x, pos.z) * clampf(1.0 + agl() / 300.0, 1.0, 2.5)
	vel = vel.lerp(fwd * _air + air + Vector3(0, -_sink, 0), minf(1.0, dt * 3.0))
	_move(dt)

func _tumble(dt: float) -> void:
	vel.y -= G * dt
	var h := Vector3(vel.x, 0, vel.z)
	var fl := _floor(pos)
	if pos.y <= fl + 0.35:
		h = h.move_toward(Vector3.ZERO, 9.0 * dt)
		if vel.y < -2.0:
			vel.y = -vel.y * 0.3
			_shake = maxf(_shake, 0.4)
			synth.play("thunk")
		elif vel.y < 0.0: vel.y = 0.0
	vel = Vector3(h.x, vel.y, h.z)
	var np := pos + vel * dt
	if col.hits(np.x, np.z, np.y + 0.4, 0.3):
		vel = Vector3(-vel.x * 0.3, vel.y, -vel.z * 0.3)
		np = pos
		synth.play("clunk")
		_shake = 0.6
	pos = np
	pos.y = maxf(pos.y, _floor(pos) + 0.3)
	var sp := h.length()
	_tumble_w = _tumble_w.lerp(Vector3(sp * 0.9, 0, 0), minf(1.0, dt * 2.0))
	if sp < 0.4 and t > 0.6:
		state = DOWN
		t = 0.0

func _down(dt: float) -> void:
	vel = Vector3.ZERO
	if t > 1.4: _finish()

## Move, and see what we hit.
func _move(dt: float) -> void:
	var np := pos + vel * dt
	_wall_t -= dt
	if col.hits(np.x, np.z, np.y + 0.2, 0.35) and not col.hits(pos.x, pos.z, pos.y + 0.2, 0.35):
		vel = Vector3(-vel.x * 0.25, vel.y, -vel.z * 0.25)
		np = Vector3(pos.x, np.y, pos.z)
		if _wall_t <= 0.0:
			_wall_t = 2.0
			toast.emit("Ouch! Into the wall.")
			synth.play("clunk")
			_shake = 0.7
	var fl := _floor(np)
	if np.y <= fl:
		np.y = fl
		pos = np
		_touchdown(fl)
		return
	pos = np

func _touchdown(fl: float) -> void:
	if state == WINGSUIT:
		wings.visible = false
	var vs := -vel.y
	var hs := Vector2(vel.x, vel.z).length()
	var water := _in_water(pos)
	if water:
		_splash()
		_land_msg = "Splashdown! You swim for it." if state == CANOPY else "Into the water at %d km/h. That stung." % int(vel.length() * 3.6)
		_collapse()
		state = DOWN
		t = 0.0
		vel = Vector3.ZERO
		return
	if state == CANOPY or (state == DEPLOY and _open > 0.6):
		_collapse()
		if vs < 2.2 and hs < 7.0:
			_land_msg = "Stood it up! Touchdown at %.1f m/s." % vs
			state = DOWN
			t = 0.6
		elif vs < 5.0:
			_land_msg = "A decent landing: a roll and you're up (%.1f m/s down)." % vs
			state = TUMBLE
			t = 0.0
			vel = Vector3(vel.x, 1.0, vel.z)
			_tumble_w = Vector3(5, 0, 0)
		else:
			_land_msg = "Hard landing at %.1f m/s. Flare next time (S, just before the ground)." % vs
			state = TUMBLE
			t = 0.0
			vel = Vector3(vel.x * 1.2, 2.0, vel.z * 1.2)
			_tumble_w = Vector3(9, 0, 3)
			_shake = 0.9
		synth.play("thunk")
	else:
		# the ground, at freefall speed
		_dust(pos, 2.0)
		_shake = 1.0
		synth.play("clunk")
		synth.play("thunk")
		_land_msg = "You hit the ground at %d km/h. You'll want to pull earlier (Space)." % int(vel.length() * 3.6)
		state = DOWN
		t = 0.0
		vel = Vector3.ZERO
		_fade = 1.0

var _fade := 0.0

func _collapse() -> void:
	if not canopy.visible: return
	# the canopy settles on the ground beside you, and stays a while
	var c := canopy
	var xf := c.global_transform
	rig.remove_child(c)
	add_child(c)
	c.global_transform = xf
	_debris.append({"node": c, "v": Vector3(vel.x, 0, vel.z) * 0.5 + Vector3(0, -6, 0), "w": Vector3(1.2, 0, 0), "rest_t": -1.0, "canopy": true})
	canopy = _make_canopy()
	canopy.visible = false
	pilot.visible = false

func _finish() -> void:
	if _land_msg != "":
		var extra := ""
		if _peak > 30.0: extra = "  (top speed %d km/h, %d s in the air)" % [int(_peak * 3.6), int(_t_total)]
		toast.emit(_land_msg + extra)
	state = OFF
	done = true
	wings.visible = false
	rig.visible = false
	hud.visible = false
	synth.active = false
	_fade = 0.0

# ---------- the jumper's pose and the rig's attitude ----------
func _pose(dt: float) -> void:
	var want := {}
	var body_rot := Vector3.ZERO
	match state:
		SEAT:
			want = {"thigh_l": Vector3(-1.5, 0, 0.1), "thigh_r": Vector3(-1.5, 0, -0.1), "shin_l": Vector3(1.5, 0, 0), "shin_r": Vector3(1.5, 0, 0),
				"arm_l": Vector3(-0.3, 0, 0.2), "arm_r": Vector3(-0.3, 0, -0.2), "fore_l": Vector3(-1.2, 0, 0), "fore_r": Vector3(-1.2, 0, 0)}
			body_rot = Vector3(-0.3 * clampf(t, 0.0, 1.0) * 2.0, 0, sin(t * 7.0) * 0.15)
		FREEFALL:
			var d := _dive
			want = {"arm_l": Vector3(0, 0, lerpf(1.45, 0.25, d)), "arm_r": Vector3(0, 0, -lerpf(1.45, 0.25, d)),
				"fore_l": Vector3(lerpf(-1.5, 0.0, d), 0, 0), "fore_r": Vector3(lerpf(-1.5, 0.0, d), 0, 0),
				"thigh_l": Vector3(lerpf(0.3, 0.0, d), 0, lerpf(0.35, 0.05, d)), "thigh_r": Vector3(lerpf(0.3, 0.0, d), 0, -lerpf(0.35, 0.05, d)),
				"shin_l": Vector3(lerpf(1.1, 0.1, d), 0, 0), "shin_r": Vector3(lerpf(1.1, 0.1, d), 0, 0)}
			body_rot = Vector3(PI / 2 + d * 0.9 + sin(_t_total * 9.0) * 0.03, 0, _bank)
		WINGSUIT:
			want = {"arm_l": Vector3(0, 0, 1.35), "arm_r": Vector3(0, 0, -1.35), "fore_l": Vector3(0, 0, 0.05), "fore_r": Vector3(0, 0, -0.05),
				"thigh_l": Vector3(0, 0, 0.22), "thigh_r": Vector3(0, 0, -0.22), "shin_l": Vector3(0.05, 0, 0), "shin_r": Vector3(0.05, 0, 0)}
			var gm := atan2(-vel.y, maxf(Vector2(vel.x, vel.z).length(), 0.1))
			body_rot = Vector3(PI / 2 + gm * 0.6 + sin(_t_total * 5.0) * 0.015, 0, _bank)
		DEPLOY, CANOPY:
			var up := 1.0 - (0.0 if state == CANOPY else 1.0 - _open)
			want = {"arm_l": Vector3(0, 0, lerpf(1.45, 2.7, up)), "arm_r": Vector3(0, 0, -lerpf(1.45, 2.7, up)), "fore_l": Vector3(0, 0, 0), "fore_r": Vector3(0, 0, 0),
				"thigh_l": Vector3(-0.15, 0, 0.08), "thigh_r": Vector3(-0.15, 0, -0.08), "shin_l": Vector3(0.2, 0, 0), "shin_r": Vector3(0.2, 0, 0)}
			body_rot = Vector3(lerpf(PI / 2, 0.0, _open), 0, 0)
		TUMBLE:
			want = {"arm_l": Vector3(-1.0, 0, 0.4), "arm_r": Vector3(-1.0, 0, -0.4), "fore_l": Vector3(-1.8, 0, 0), "fore_r": Vector3(-1.8, 0, 0),
				"thigh_l": Vector3(-1.6, 0, 0.1), "thigh_r": Vector3(-1.6, 0, -0.1), "shin_l": Vector3(2.0, 0, 0), "shin_r": Vector3(2.0, 0, 0)}
		DOWN:
			var up2 := clampf(t / 1.0, 0.0, 1.0)
			want = {"arm_l": Vector3(0, 0, 0.15), "arm_r": Vector3(0, 0, -0.15), "thigh_l": Vector3(-1.4 * (1.0 - up2), 0, 0.05), "thigh_r": Vector3(-1.4 * (1.0 - up2), 0, -0.05),
				"shin_l": Vector3(2.0 * (1.0 - up2), 0, 0), "shin_r": Vector3(2.0 * (1.0 - up2), 0, 0), "fore_l": Vector3(-0.3, 0, 0), "fore_r": Vector3(-0.3, 0, 0)}
	for k in limbs:
		var w: Vector3 = want.get(k, Vector3.ZERO)
		var l: Node3D = limbs[k]
		l.rotation = l.rotation.lerp(w, minf(1.0, dt * 6.0))
	# the rig: the jumper's attitude; under a canopy, the whole thing swings with the turn
	rig.global_position = pos
	if state == TUMBLE:
		body.rotation += _tumble_w * dt
		rig.global_basis = Basis(Vector3.UP, yaw)
		body.position = Vector3(0, 0.35, 0)
	elif state == DOWN:
		body.rotation = body.rotation.lerp(Vector3.ZERO, minf(1.0, dt * 3.0))
		body.position = body.position.lerp(Vector3(0, 0.95, 0), minf(1.0, dt * 3.0))
		rig.global_basis = Basis(Vector3.UP, yaw)
	elif state == DEPLOY or state == CANOPY:
		rig.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, _bank) * Basis(Vector3.RIGHT, -0.08 * sin(_t_total * 1.3))
		body.rotation = body.rotation.lerp(body_rot, minf(1.0, dt * 5.0))
		body.position = Vector3.ZERO
	else:
		rig.global_basis = Basis(Vector3.UP, yaw)
		body.rotation = body.rotation.lerp(body_rot, minf(1.0, dt * (12.0 if state == SEAT else 4.0)))
		body.position = Vector3.ZERO

# ---------- the camera ----------
func _camera(dt: float, cam: Camera3D, base_fov: float) -> void:
	var sp := vel.length()
	_shake = maxf(0.0, _shake - dt * 1.4)
	var buffet := 0.0
	if state == FREEFALL or state == SEAT: buffet = clampf((sp - 25.0) / 60.0, 0.0, 1.0) * 0.25
	if state == WINGSUIT: buffet = clampf((sp - 50.0) / 40.0, 0.0, 1.0) * 0.12 + clampf(1.0 - _gap / 30.0, 0.0, 1.0) * 0.12
	var sh := _shake * _shake * 0.6 + buffet
	var jitter := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * sh * 0.25
	var target := pos + Vector3(0, 0.4, 0)
	if state == CANOPY or state == DEPLOY: target = pos + Vector3(0, 2.2 * _open + 0.4, 0)
	if fpv and state in [FREEFALL, SEAT, DEPLOY, CANOPY, WINGSUIT]:
		var down := -1.05 if state == FREEFALL else (-0.3 if state == WINGSUIT else -0.45)
		var eye := pos + (Vector3(sin(yaw), 0, cos(yaw)) * 1.15 + Vector3(0, 0.1, 0) if state in [FREEFALL, WINGSUIT] else Vector3(0, 1.0, 0.1))
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(clampf(down + _look_p, -1.5, 1.2), yaw + PI + _look_h, -_bank * 0.6), EULER_ORDER_YXZ), eye + jitter * 0.3)
		cam.near = 0.05
	else:
		var D := 4.6
		var el := 0.3
		match state:
			CANOPY, DEPLOY:
				D = lerpf(7.0, 12.0, _open)
				el = 0.18
			TUMBLE, DOWN:
				D = 7.0
				el = 0.45
			SEAT:
				D = 9.0
				el = 0.2
			WINGSUIT:
				D = 4.2
				el = 0.12
		el = clampf(el - _look_p, -0.6, 1.45)
		var H := yaw + _look_h
		var c := target - Vector3(sin(H) * cos(el), -sin(el), cos(H) * cos(el)) * D
		if state == WINGSUIT and _look_h == 0.0 and _look_p == 0.0:
			# behind you along your flight path, so the dive reads
			c = target - vel.normalized() * D + Vector3(0, 0.9, 0)
		var gy := City.ground_y(c.x, c.z) + 0.6
		if c.y < gy: c.y = gy
		cam.global_transform = Transform3D(Basis.looking_at(target - c + Vector3(0, 0.001, 0), Vector3.UP), c + jitter)
		cam.near = 0.1
	var want := base_fov + clampf((sp - 15.0) * 0.4, 0.0, 26.0)
	cam.fov = lerpf(cam.fov, want, minf(1.0, dt * 3.0))

# ---------- the instruments ----------
func _hud(dt: float) -> void:
	var a := agl()
	_alt_l.text = "%d m" % int(maxf(a, 0.0))
	var vs := -vel.y
	_spd_l.text = "↓ %d km/h   → %d km/h" % [int(maxf(vs, 0.0) * 3.6), int(Vector2(vel.x, vel.z).length() * 3.6)]
	var warn := ""
	var col_w := Color(1, 0.3, 0.2)
	if state == FREEFALL:
		if a < 600.0: warn = "PULL!  (Space)"
		elif a < 1000.0:
			warn = "Pull soon"
			col_w = Color(1, 0.75, 0.2)
	elif state == SEAT: warn = "EJECT · EJECT · EJECT"
	elif state == WINGSUIT:
		if a < 500.0: warn = "PULL!  (Space)"
		elif _gap < 40.0:
			warn = "PROXIMITY  %d m" % int(_gap)
			col_w = Color(1, 0.75, 0.2)
	elif state == CANOPY and a < 25.0 and a > 1.0: warn = "FLARE!  (hold S)"
	_warn_l.text = warn
	_warn_l.modulate = Color(col_w.r, col_w.g, col_w.b, 0.55 + 0.45 * absf(sin(_t_total * (9.0 if a < 600.0 else 4.0))))
	_alt_l.modulate = Color(1, 0.35, 0.25) if (state == FREEFALL and a < 600.0) else Color(1, 1, 1)
	_lines.set_meta("k", clampf((vel.length() - 20.0) / 40.0, 0.0, 1.0) if state in [FREEFALL, SEAT, WINGSUIT] else 0.0)
	_lines.set_meta("fade", _fade)
	_fade = maxf(0.0, _fade - dt * 0.6)
	_lines.queue_redraw()

func _sound(dt: float) -> void:
	var sp := vel.length()
	synth.wind = clampf(sp / 60.0, 0.0, 1.4) * (1.0 if state in [FREEFALL, SEAT, WINGSUIT] else 0.35)
	if state == FREEFALL:
		var a := agl()
		_beep_t -= dt
		var every := 0.0
		if a < 300.0: every = 0.12
		elif a < 600.0: every = 0.3
		elif a < 1000.0: every = 0.8
		if every > 0.0 and _beep_t <= 0.0:
			_beep_t = every
			synth.play("ding")

# ---------- smoke, splashes, dust, debris ----------
func _smoke_puff(p: Vector3, c: Color, emit: float, r0: float, r1: float, life: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Kaboom.sphere()
	mi.material_override = Kaboom.puff_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("heat", 1.0 if emit > 0.0 else 0.0)
	mi.set_instance_shader_parameter("col", c)
	mi.set_instance_shader_parameter("seed", _rng.randf() * 10.0)
	mi.set_instance_shader_parameter("alpha", 1.0)
	add_child(mi)
	mi.global_position = p
	mi.scale = Vector3.ONE * r0
	_puffs.append({"mi": mi, "t": 0.0, "life": life, "r0": r0, "r1": r1, "hot": emit > 0.0})

func _splash() -> void:
	for k in 14:
		_smoke_puff(pos + Vector3(_rng.randf_range(-1.5, 1.5), 0.3, _rng.randf_range(-1.5, 1.5)), Color(0.9, 0.95, 1.0, 0.7), 0.0, 0.3, 1.6, 1.2)
	synth.play("thwack")

func _dust(p: Vector3, s: float) -> void:
	for k in 12:
		_smoke_puff(p + Vector3(_rng.randf_range(-2, 2), 0.3, _rng.randf_range(-2, 2)) * s, Color(0.55, 0.47, 0.38, 0.6), 0.0, 0.5 * s, 2.5 * s, 1.8)

func _animate_debris(dt: float) -> void:
	var k := 0
	while k < _puffs.size():
		var p: Dictionary = _puffs[k]
		p.t += dt
		var mi: MeshInstance3D = p.mi
		var u: float = p.t / p.life
		if u >= 1.0:
			mi.queue_free()
			_puffs.remove_at(k)
			continue
		mi.scale = Vector3.ONE * lerpf(p.r0, p.r1, u)
		mi.global_position += Vector3(0, 0.6, 0) * dt
		mi.set_instance_shader_parameter("alpha", 1.0 - u)
		if p.hot: mi.set_instance_shader_parameter("heat", 1.0 - u)
		k += 1
	k = 0
	while k < _debris.size():
		var d: Dictionary = _debris[k]
		var n: Node3D = d.node
		if not is_instance_valid(n):
			_debris.remove_at(k)
			continue
		if d.rest_t >= 0.0:
			d.rest_t += dt
			if d.rest_t > (30.0 if d.has("canopy") else 15.0):
				n.queue_free()
				_debris.remove_at(k)
				continue
			if d.has("canopy"):
				# the canopy settles flat
				n.scale = n.scale.lerp(Vector3(1.0, 0.12, 1.0), minf(1.0, dt * 2.0))
				n.rotation.x = lerpf(n.rotation.x, 1.45, minf(1.0, dt * 2.0))
			k += 1
			continue
		d.v = (d.v as Vector3) + Vector3(0, -G, 0) * dt * (0.25 if d.has("canopy") else 1.0)
		d.v = (d.v as Vector3) * (1.0 - dt * (1.5 if d.has("canopy") else 0.05))
		n.global_position += (d.v as Vector3) * dt
		n.rotation += (d.w as Vector3) * dt
		var gy := _floor(n.global_position)
		if n.global_position.y <= gy + 0.2:
			n.global_position.y = gy + 0.2
			d.rest_t = 0.0
			if not d.has("canopy"): _dust(n.global_position, 0.6)
		k += 1

# ---------- the chart moved ----------
func planet_move(D: Transform3D) -> void:
	var yaw_d := atan2(-D.basis.x.z, D.basis.x.x)
	pos = D * pos
	vel = D.basis * vel
	yaw += yaw_d
	for c in get_children():
		if c is Node3D and c != rig: (c as Node3D).global_transform = D * (c as Node3D).global_transform

## The bottom line's text.
func hint() -> String:
	match state:
		SEAT: return "Ejecting!"
		FREEFALL: return "Freefall · Space: pull · E: wingsuit · W dive · S slow down · A/D turn · V view · mouse looks around"
		WINGSUIT: return "Wingsuit · " + wingsuit_text() + " · W pitch down · S up · A/D bank · E fold · Space pull"
		DEPLOY: return "Opening…"
		CANOPY: return "Canopy · A/D steer (hold for a spiral) · S brakes and, just above the ground, flare · W front risers · V view"
		TUMBLE: return "Tumbling…"
	return ""

# ---------- building it ----------
func _m(c: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

func _pivot(parent: Node3D, nm: String, at: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = at
	parent.add_child(p)
	limbs[nm] = p
	return p

func _build() -> void:
	rig = Node3D.new()
	add_child(rig)
	body = Node3D.new()
	rig.add_child(body)
	var suit := _m(SUIT)
	var suit2 := _m(SUIT2)
	var black := _m(Color(0.06, 0.06, 0.07), 0.5)
	var helmet := _m(Color(0.95, 0.95, 0.95), 0.3)
	var visor := _m(Color(0.1, 0.12, 0.18), 0.1)
	var skin := _m(Color(0.86, 0.68, 0.55))
	# torso (the origin is the hips), the rig on the back, head and helmet
	_box(body, Vector3(0.42, 0.62, 0.26), Vector3(0, 0.33, 0), suit)
	_box(body, Vector3(0.44, 0.12, 0.27), Vector3(0, 0.12, 0), suit2)
	_box(body, Vector3(0.38, 0.5, 0.16), Vector3(0, 0.38, -0.2), black)          # the container
	_box(body, Vector3(0.06, 0.06, 0.06), Vector3(0.12, 0.12, -0.28), _m(Color(0.9, 0.85, 0.1)))   # the handle
	_box(body, Vector3(0.12, 0.08, 0.12), Vector3(0, 0.68, 0), skin)
	_box(body, Vector3(0.26, 0.26, 0.28), Vector3(0, 0.84, 0.0), helmet)
	_box(body, Vector3(0.22, 0.09, 0.04), Vector3(0, 0.84, 0.14), visor)
	for sx in [-1.0, 1.0]:
		var side := "l" if sx > 0 else "r"
		var arm := _pivot(body, "arm_" + side, Vector3(0.24 * sx, 0.58, 0))
		_box(arm, Vector3(0.11, 0.3, 0.11), Vector3(0, -0.15, 0), suit)
		var fore := _pivot(arm, "fore_" + side, Vector3(0, -0.3, 0))
		_box(fore, Vector3(0.1, 0.28, 0.1), Vector3(0, -0.14, 0), suit)
		_box(fore, Vector3(0.09, 0.1, 0.09), Vector3(0, -0.32, 0), black)
		var thigh := _pivot(body, "thigh_" + side, Vector3(0.11 * sx, 0.02, 0))
		_box(thigh, Vector3(0.15, 0.42, 0.16), Vector3(0, -0.21, 0), suit2)
		var shin := _pivot(thigh, "shin_" + side, Vector3(0, -0.42, 0))
		_box(shin, Vector3(0.13, 0.42, 0.14), Vector3(0, -0.21, 0), suit2)
		_box(shin, Vector3(0.13, 0.1, 0.24), Vector3(0, -0.46, 0.04), black)
	# the wingsuit's wings: between each arm and the body, and between the legs
	wings = Node3D.new()
	body.add_child(wings)
	var wmat := _m(SUIT, 0.6)
	var wmat2 := _m(SUIT2, 0.6)
	for sx in [-1.0, 1.0]:
		var w := _box(wings, Vector3(0.62, 0.72, 0.02), Vector3(0.52 * sx, 0.3, 0.0), wmat)
		w.rotation.z = 0.0
		_box(wings, Vector3(0.04, 0.74, 0.03), Vector3(0.84 * sx, 0.28, 0.0), wmat2)       # the wing's edge
	_box(wings, Vector3(0.34, 0.78, 0.02), Vector3(0, -0.36, 0.0), wmat2)
	wings.visible = false
	canopy = _make_canopy()
	# the pilot chute: a small dome up behind on its bridle
	pilot = Node3D.new()
	rig.add_child(pilot)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 0.6
	sm.is_hemisphere = true
	dome.mesh = sm
	dome.material_override = _m(Color(0.9, 0.1, 0.1))
	dome.position = Vector3(0, 3.2, -1.2)
	pilot.add_child(dome)
	_box(pilot, Vector3(0.02, 3.0, 0.02), Vector3(0, 1.8, -0.7), _m(Color(0.9, 0.9, 0.9))).rotation.x = -0.4
	pilot.visible = false
	# the ejection seat, around you
	seat = Node3D.new()
	rig.add_child(seat)
	var g := GeoBuilder.new()
	var grey := Color(0.25, 0.27, 0.25)
	g.box(-0.3, -0.2, -0.35, 0.3, 0.0, 0.25, grey)            # the pan
	g.box(-0.3, -0.2, -0.45, 0.3, 1.05, -0.32, grey)          # the back
	g.box(-0.22, 0.75, -0.5, 0.22, 1.1, -0.42, Color(0.15, 0.15, 0.15))   # the headbox
	g.box(-0.34, -0.25, -0.4, -0.3, 0.6, 0.2, grey)
	g.box(0.3, -0.25, -0.4, 0.34, 0.6, 0.2, grey)
	g.box(-0.08, -0.05, 0.12, 0.08, 0.15, 0.2, Color(0.95, 0.8, 0.1))   # the handle
	g.box(-0.1, -0.5, -0.45, 0.1, -0.2, -0.3, Color(0.4, 0.4, 0.42))    # the rocket pack
	var smi := MeshInstance3D.new()
	smi.mesh = g.to_mesh()
	var smat := StandardMaterial3D.new()
	smat.vertex_color_use_as_albedo = true
	smi.material_override = smat
	seat.add_child(smi)
	seat.visible = false

func _make_canopy() -> Node3D:
	var c := Node3D.new()
	rig.add_child(c)
	var g := GeoBuilder.new()
	var cells := 9
	var span := 8.2
	var chord := 3.2
	var hgt := 6.4
	for i in cells:
		var u := (float(i) + 0.5) / cells - 0.5           # -0.5..0.5 across the span
		var x := u * span
		var y := hgt - 1.4 * u * u * 4.0 * 0.5
		var w := span / cells
		var colr: Color = CANOPY_C[mini(int(absf(u) * 2.0 * 2.5), CANOPY_C.size() - 1)]
		# the cell, slanted to follow the arc, a thick airfoil (nose higher than the tail)
		g.box(x - w * 0.5, y - 0.25, -chord * 0.45, x + w * 0.5, y + 0.25, chord * 0.55, colr.srgb_to_linear())
		g.box(x - w * 0.5, y - 0.1, chord * 0.55, x + w * 0.5, y + 0.35, chord * 0.62, colr.darkened(0.2).srgb_to_linear())
		# lines down to the risers at your shoulders
		if i % 2 == 0:
			for zz in [-1.0, 0.8]:
				var top := Vector3(x, y - 0.25, zz)
				var bot := Vector3(0.22 * signf(x) if absf(x) > 0.01 else 0.0, 0.62, 0.0)
				var mid := (top + bot) * 0.5
				var L := top.distance_to(bot)
				var dir := (top - bot).normalized()
				var b := Basis(Quaternion(Vector3.UP, dir))
				var lm := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.015, L, 0.015)
				lm.mesh = bm
				lm.material_override = _m(Color(0.9, 0.9, 0.85))
				lm.transform = Transform3D(b, mid)
				lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				c.add_child(lm)
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	c.add_child(mi)
	c.visible = false
	return c

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	_lines = Control.new()
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	hud.add_child(_lines)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.position = Vector2(-160, -190)
	box.custom_minimum_size = Vector2(320, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(box)
	_warn_l = _lab(30, Color(1, 0.3, 0.2))
	box.add_child(_warn_l)
	_alt_l = _lab(54, Color.WHITE)
	box.add_child(_alt_l)
	_spd_l = _lab(18, Color(0.85, 0.88, 0.92))
	box.add_child(_spd_l)

func _lab(size: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## Speed lines streaking out from the middle of the view, and the red-black of hitting the ground.
func _draw_lines() -> void:
	var k: float = _lines.get_meta("k", 0.0)
	var fade: float = _lines.get_meta("fade", 0.0)
	var sz := _lines.size
	var c := sz * 0.5
	if k > 0.01:
		var n := int(70 * k) + 10
		for i in n:
			var a := _rng.randf() * TAU
			var r0 := sz.length() * _rng.randf_range(0.18, 0.45)
			var L := sz.length() * _rng.randf_range(0.05, 0.2) * k
			var d := Vector2(cos(a), sin(a))
			_lines.draw_line(c + d * r0, c + d * (r0 + L), Color(1, 1, 1, _rng.randf_range(0.12, 0.45) * k), _rng.randf_range(1.0, 2.5))
	if fade > 0.01:
		_lines.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.35, 0.0, 0.0, minf(1.0, fade) * 0.85))

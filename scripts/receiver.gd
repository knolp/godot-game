class_name Receiver
extends Node3D
## The rävjakt receiver (5): a handheld receiver with a three-element Yagi for 2 m and 70 cm, a
## ferrite loop for 80 m, and (once the club posts it) a helix for 13 cm. It picks the aerial for
## the band by itself.
##
## Right mouse raises the aerial in front of you; turn and listen. The tone is loudest, and the
## S-meter highest, when the aerial points down the path the signal's arriving by, which is the
## direction of the transmitter if nothing's in the way, and the direction of whatever cliff or
## tower is reflecting it to you if something is. Left mouse takes a bearing: a line on the map from
## where you're standing. ←→ change channel, ↑↓ (or the wheel) the attenuator: close in, the signal
## swamps the receiver from every direction until you knock it down. X clears the bearings.
##
## What it measures is worked out from radio_prop.gd's physics: the direct path every few frames,
## and up to 32 reflecting faces round you (cliffs, steep slopes, Midtown's walls) found by
## sweeping outward from you a few directions a frame, each lit or not by the transmitter.

signal toast(text: String)

const N_DIRS := 32
const ATT_MAX := 60

var cam: Camera3D
var player: Player
var inv: Inventory
var hunt: Foxhunt
var on := false                   # held, on foot
var aiming := false
var raise := 0.0
var ch := 0                       # the channel (index into Foxhunt.CH)
var att := 0                      # the attenuator, dB
var bearings: Array = []          # {p: Vector2, d: Vector2 (unit, world xz), ch, t}
var level := -140.0               # what the meter shows (dBm into the receiver, after the attenuator)
var peak := -140.0
var snr := -30.0
var keyed := false
var sky := false                  # (80 m) the sky wave's in it
var noise_db := -128.0
var heading := 0.0                # where the aerial's pointing (degrees from north)

var _refl: Array = []             # per direction: {p: Vector3, loss, rxl, from: Vector3} or {}
var _refl_pow := {}               # direction index -> [tx id, dBm]
var _scan_k := 0
var _direct := {}                 # tx id -> [dBm, rx it was worked out for, time]
var _audio: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _phase := 0.0
var _amp := 0.0
var _hz := 760.0
var _rng := RandomNumberGenerator.new()
var _sky_az := 0.0
var _fade := 0.0
var models := {}
var _peak_t := 0.0

func setup(c: Camera3D, p: Player, i: Inventory, h: Foxhunt) -> void:
	cam = c
	player = p
	inv = i
	hunt = h
	_refl.resize(N_DIRS)
	for k in N_DIRS: _refl[k] = {}
	models["yagi"] = _yagi()
	models["loop"] = _loop()
	models["helix"] = _helix()
	for m in models.values():
		m.visible = false
		cam.add_child(m)
	_audio = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.15
	_audio.stream = gen
	_audio.volume_db = -6.0
	add_child(_audio)

# ---------- the models ----------
func _m(c: Color, metal := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m

func _b(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _handset(n: Node3D) -> void:
	var dark := _m(Color(0.12, 0.12, 0.13))
	_b(n, Vector3(0.07, 0.15, 0.035), Vector3(0, -0.06, 0.05), dark)
	_b(n, Vector3(0.05, 0.03, 0.002), Vector3(0, -0.02, 0.031), _m(Color(0.55, 0.75, 0.45)))   # the screen
	_b(n, Vector3(0.012, 0.03, 0.012), Vector3(0.02, 0.025, 0.05), _m(Color(0.6, 0.6, 0.6), 0.8))

func _yagi() -> Node3D:
	var n := Node3D.new()
	var alu := _m(Color(0.55, 0.57, 0.6), 0.9, 0.35)
	_b(n, Vector3(0.016, 0.016, 0.85), Vector3(0, 0, -0.35), alu)      # the boom
	for e in [[0.06, 1.04], [-0.2, 0.98], [-0.66, 0.88]]:               # reflector, driven element, director
		_b(n, Vector3(e[1], 0.006, 0.006), Vector3(0, 0, e[0]), alu)
	_b(n, Vector3(0.03, 0.12, 0.03), Vector3(0, -0.07, 0.0), _m(Color(0.15, 0.15, 0.15)))    # the grip
	_handset(n)
	return n

func _loop() -> Node3D:
	var n := Node3D.new()
	_handset(n)
	_b(n, Vector3(0.16, 0.025, 0.025), Vector3(0, 0.04, 0.05), _m(Color(0.25, 0.25, 0.27)))    # the ferrite rod, in its tube
	var whip := _b(n, Vector3(0.004, 0.35, 0.004), Vector3(0.03, 0.2, 0.05), _m(Color(0.2, 0.2, 0.2), 0.8))
	whip.name = "sense"
	return n

func _helix() -> Node3D:
	var n := Node3D.new()
	_handset(n)
	var cu := _m(Color(0.75, 0.5, 0.25), 0.9, 0.35)
	_b(n, Vector3(0.18, 0.18, 0.01), Vector3(0, 0, 0.0), _m(Color(0.7, 0.72, 0.74), 0.9, 0.3))    # the ground plane
	for k in 28:
		var a := k * TAU / 7.0
		_b(n, Vector3(0.012, 0.012, 0.03), Vector3(cos(a) * 0.055, sin(a) * 0.055, -0.02 - k * 0.016), cu)
	return n

func _model_for(f: float) -> String:
	if f < 30.0: return "loop"
	if f < 1000.0: return "yagi"
	return "helix"

# ---------- input ----------
func set_on(v: bool) -> void:
	if v == on: return
	on = v
	aiming = false
	if not on:
		for m in models.values(): m.visible = false
		if _audio.playing: _audio.stop()
	else:
		var u := hunt.unlocked()
		if not ch in u: ch = u[0]
		if not _audio.playing:
			_audio.play()
			_pb = _audio.get_stream_playback()

func press(button: int, down: bool) -> void:
	if not on: return
	if button == MOUSE_BUTTON_RIGHT:
		aiming = down
	elif button == MOUSE_BUTTON_LEFT and down:
		_take_bearing()
	elif button == MOUSE_BUTTON_WHEEL_UP and down:
		att = maxi(0, att - 10)
	elif button == MOUSE_BUTTON_WHEEL_DOWN and down:
		att = mini(ATT_MAX, att + 10)

func key(code: int) -> bool:
	if not on: return false
	var u := hunt.unlocked()
	match code:
		KEY_LEFT, KEY_RIGHT:
			var i := u.find(ch)
			i = (i + (1 if code == KEY_RIGHT else -1) + u.size()) % u.size()
			ch = u[i]
			_direct.clear()
			_refl_pow.clear()
			var c: Dictionary = Foxhunt.CH[ch]
			toast.emit("%s · %s" % [c.name, c.what])
			return true
		KEY_UP:
			att = maxi(0, att - 10)
			return true
		KEY_DOWN:
			att = mini(ATT_MAX, att + 10)
			return true
		KEY_X:
			bearings.clear()
			toast.emit("Bearings cleared.")
			return true
	return false

func _take_bearing() -> void:
	if raise < 0.7:
		toast.emit("Raise the aerial first (right mouse).")
		return
	var f := -cam.global_basis.z
	var d := Vector2(f.x, f.z).normalized()
	bearings.append({"p": Vector2(cam.global_position.x, cam.global_position.z), "d": d, "ch": ch, "t": hunt.t})
	if bearings.size() > 14: bearings.pop_front()
	toast.emit("Bearing %03d° on %s, S%s. %s" % [int(round(heading)) % 360, Foxhunt.CH[ch].name, _s_text(peak), "Take another from somewhere else; the lines cross where it is." if bearings.size() < 2 else "It's on your map (Tab)."])

static func _s_text(dbm: float) -> String:
	var s := RadioProp.s_units(dbm)
	if s <= 9.0: return "%d" % clampi(int(round(s)), 0, 9)
	return "9+%d" % int(round((s - 9.0) * 6.0))

## The map's lines for the bearings: [from, to, colour]
func lines() -> Array:
	var out: Array = []
	for b in bearings:
		var c: Color = Foxhunt.CH[b.ch].col
		out.append([b.p, b.p + b.d * 4500.0, c])
	return out

# ---------- the physics, every frame ----------
func _rx() -> Vector3:
	return cam.global_position

func _on_moon(p: Vector3) -> bool:
	return City.moon != null and City.moon.contains(p.x, p.z)

## Sweep a few more directions outward from you for faces that could reflect.
func _scan(rx: Vector3, f: float, count: int) -> void:
	if f < 30.0: return
	var moon := _on_moon(rx)
	for n in count:
		var k := _scan_k
		_scan_k = (_scan_k + 1) % N_DIRS
		var az := k * TAU / N_DIRS + 0.05
		var dir := Vector2(sin(az), cos(az))
		var max_ang := -INF
		var prev := RadioProp.ground(rx.x, rx.z)
		var d := 0.0
		var found := {}
		while d < 1400.0:
			var in_city := rx.x + dir.x * d > City.XMIN and rx.x + dir.x * d < City.XMAX and rx.z + dir.y * d > City.ZMIN and rx.z + dir.y * d < City.ZMAX
			var step := 10.0 if in_city else 25.0
			d += step
			var q := Vector2(rx.x, rx.z) + dir * d
			if in_city and RadioProp.col and RadioProp.col.solid_at(q.x, rx.y + 6.0, q.y) and d > 15.0:
				found = {"p": Vector3(q.x, rx.y + 6.0, q.y), "loss": 5.0}
				break
			var h := RadioProp.ground(q.x, q.y)
			var ang := (h - rx.y) / d
			var slope := (h - prev) / step
			if ang > max_ang:
				if slope > (0.4 if moon else 0.6) and d > 40.0:
					found = {"p": Vector3(q.x, (h + prev) * 0.5, q.y), "loss": 8.0}
					break
				max_ang = ang
			prev = h
		if not found.is_empty():
			var L := RadioProp.path_losses(found.p, rx, f, 12)
			found["rxl"] = L[1] + L[2]
			found["from"] = rx
		_refl[k] = found
		_refl_pow.erase(k)

## All the ways the signal from tr reaches rx: [[arrival direction (unit), dBm, diffuse 0..1], ...]
func _paths(tr: Dictionary, rx: Vector3) -> Array:
	var out: Array = []
	var f: float = tr.f
	var tx_moon: bool = tr.get("world", "") == "moon"
	if tx_moon != _on_moon(rx):
		# the Moon's beacon, heard from the Earth: weak, and from wherever the Moon is in the sky
		if tx_moon and hunt.moon_dir_fn.is_valid():
			var md: Vector3 = hunt.moon_dir_fn.call(rx)
			if md != Vector3.ZERO and md.y > 0.03: out.append([md, -118.0, 0.0])
		return out
	var tp: Vector3 = tr.p
	var dd: Array = _direct.get(tr.id, [])
	if dd.is_empty() or (dd[1] as Vector3).distance_to(rx) > 1.5 or hunt.t - dd[2] > 0.5:
		dd = [RadioProp.direct(tr, rx), rx, hunt.t]
		_direct[tr.id] = dd
	out.append([(tp - rx).normalized(), dd[0], 0.0])
	if f < 30.0:
		# 80 m at night: the sky wave, everywhere, fading, from a direction that wanders round the
		# true one
		if hunt.night > 0.2 and not tx_moon:
			var true_az := atan2(tp.x - rx.x, tp.z - rx.z)
			var az := true_az + _sky_az
			out.append([Vector3(sin(az), 1.2, cos(az)).normalized(), -76.0 + _fade * 9.0 - (1.0 - hunt.night) * 10.0, 0.6])
		return out
	for k in N_DIRS:
		var r: Dictionary = _refl[k]
		if r.is_empty(): continue
		var rp: Array = _refl_pow.get(k, [])
		if rp.is_empty() or rp[0] != tr.id:
			rp = [tr.id, RadioProp.reflected(tr, r.p, r.from, r.rxl, r.loss)]
			_refl_pow[k] = rp
		if rp[1] > -200.0:
			out.append([(r.p - rx).normalized(), rp[1], 0.0])
	return out

func update(dt: float) -> void:
	for nm in models:
		models[nm].visible = false
	if not on:
		return
	var c: Dictionary = Foxhunt.CH[ch]
	var f: float = c.f
	var mn := _model_for(f)
	var model: Node3D = models[mn]
	model.visible = true
	raise = move_toward(raise, 1.0 if aiming else 0.0, dt * 4.0)
	# held low at your side, or raised out in front, level
	var low := Transform3D(Basis.from_euler(Vector3(-0.9, 0.5, 0.25)), Vector3(0.32, -0.42, -0.5))
	var high := Transform3D(Basis.from_euler(Vector3(0.06, 0, 0)), Vector3(0.04, -0.2, -0.42) if mn != "yagi" else Vector3(0.06, -0.34, -0.28))
	model.transform = low.interpolate_with(high, raise)
	var rx := _rx()
	_scan(rx, f, 4)
	# the sky wave's slow wander and fading
	_sky_az = 1.1 * sin(hunt.t * 0.13) + 0.5 * sin(hunt.t * 0.37 + 1.0)
	_fade = sin(hunt.t * 0.21) * 0.7 + sin(hunt.t * 0.83 + 2.0) * 0.3
	noise_db = RadioProp.noise(f, hunt.night)
	var fwd := -cam.global_basis.z
	heading = fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
	var bore := fwd
	var body := 0.0
	if raise < 0.5:
		body = 8.0          # your body's in the way, and the aerial's pointing at the ground
	var total := 0.0
	var best_hz := 0.0
	var best_p := -INF
	sky = false
	for tr in hunt.on_channel(ch):
		var kv: Array = hunt.keying(tr, hunt.t)
		if kv[0] < 0.5: continue
		var sum := 0.0
		for pth in _paths(tr, rx):
			var dir: Vector3 = pth[0]
			var th := bore.angle_to(dir)
			if f < 30.0:
				# the loop works in the horizontal: what matters is the bearing
				var hz := Vector2(dir.x, dir.z).normalized()
				th = Vector2(bore.x, bore.z).normalized().angle_to(hz)
			var g := RadioProp.pattern(f, th)
			if pth[2] > 0.0:
				g = lerpf(g, 0.35, pth[2])
				if pth[1] > -110.0: sky = true
			if raise < 0.5: g = lerpf(g, 0.3, 0.6)
			sum += RadioProp.mw(pth[1]) * g
		var p := RadioProp.db(sum)
		total += sum
		if p > best_p:
			best_p = p
			best_hz = kv[1]
	keyed = total > 0.0
	var inst := RadioProp.db(total) + RadioProp.peak_gain(f) - body - att if keyed else -200.0
	var shown := maxf(inst, noise_db - att * 0.0)
	# the meter: quick up, slower down, and a peak that hangs on a moment
	if shown > level: level = lerpf(level, shown, minf(1.0, dt * 18.0))
	else: level = lerpf(level, shown, minf(1.0, dt * 3.0))
	if level > peak or _peak_t <= 0.0:
		peak = level
		_peak_t = 1.4
	else:
		_peak_t -= dt
		peak = maxf(level, peak - dt * 2.0) if _peak_t < 0.0 else peak
	snr = inst - noise_db
	if best_hz > 0.0: _hz = best_hz
	_mix(clampf((snr + 4.0) / 44.0, 0.0, 1.0) if keyed else 0.0)

## The audio: the tone (its loudness from the signal over the noise, saturating 40 dB up) and the
## receiver's hiss.
func _mix(target: float) -> void:
	if _pb == null: return
	var n := _pb.get_frames_available()
	if n <= 0: return
	var tone_a := pow(target, 1.3) * 0.5
	var hiss := 0.07 * (1.0 - 0.6 * target) + (0.05 if sky else 0.0)
	var inc := TAU * _hz / 22050.0
	for i in n:
		_amp += (tone_a - _amp) * 0.004
		_phase = fmod(_phase + inc, TAU)
		var s := sin(_phase) * _amp + (_rng.randf() * 2.0 - 1.0) * hiss
		_pb.push_frame(Vector2(s, s))

## (Tests) the strongest heading and level, sweeping round from here: [heading°, dBm]
func sweep(rx: Vector3, only: Dictionary = {}, n := 72) -> Array:
	var f: float = Foxhunt.CH[ch].f
	for k in N_DIRS: _scan(rx, f, 1)
	var best := [0.0, -INF]
	for tr in hunt.on_channel(ch):
		if not only.is_empty() and tr != only: continue
		var paths := _paths(tr, rx)
		for i in n:
			var az := i * TAU / n
			var bore := Vector3(sin(az), 0, -cos(az))
			var sum := 0.0
			for pth in paths:
				var dir: Vector3 = pth[0]
				var th := bore.angle_to(dir) if f >= 30.0 else Vector2(bore.x, bore.z).angle_to(Vector2(dir.x, dir.z).normalized())
				sum += RadioProp.mw(pth[1]) * lerpf(RadioProp.pattern(f, th), 0.35, pth[2])
			var p := RadioProp.db(sum) + RadioProp.peak_gain(f)
			if p > best[1]: best = [rad_to_deg(az), p]
	return best

class_name CarSynth
extends Node
## Everything you hear inside the car, synthesised sample by sample into an AudioStreamGenerator:
## engine, starter motor, horn, blinker relay, chimes, door locks, wipers, fan, wind and six radio stations.

const RATE := 22050.0
const STATIONS := [
	{"freq": "88.7", "name": "CITY NEWS", "rds": "TRAFFIC ON 7TH AVE ... WEATHER 9C OVERCAST ... "},
	{"freq": "94.5", "name": "SMOOTH JAZZ", "rds": "LATE NIGHT LOUNGE ... ALL REQUESTS ... "},
	{"freq": "101.1", "name": "BEEP BOOP", "rds": "8-BIT HITS NONSTOP ... BEEP BOOP FM ... "},
	{"freq": "104.3", "name": "CLASSICS", "rds": "ETUDE IN A MINOR ... CLASSICS 104.3 ... "},
	{"freq": "107.9", "name": "CLUB FM", "rds": "MIDTOWN MIX ... 124 BPM ALL NIGHT ... "},
	{"freq": "99.5", "name": "ROCK 99", "rds": "GUITARS LOUD ... ROCK 99 ... "},
]

var player: AudioStreamPlayer
var pb: AudioStreamGeneratorPlayback

# what the car sets every frame
var active := false
var running := false
var cranking := false
var rpm := 0.0
var load := 0.0
var horn := false
var radio_on := false
var station := 0
var volume := 0.5
var seeking := 0.0
var fan := 0
var wind := 0.0
var washer := false
var heli := 0.0           # helicopter rotor speed 0..1 (0 in cars)
var turbine := 0.0        # helicopter gas producer speed 0..1
var stall := false        # aircraft stall warning horn
var alien := 0.0          # the alien craft's hum, 0..1 (its field's strength)
var alien_pitch := 0.0    # 0..1, rises with speed; 2 in warp

var _ev: Array = []          # one-shots: [kind, age]
var _t := 0.0
var _rt := 0.0
var _ph := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _lp := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _seed := 22222
var _midi := PackedFloat32Array()

func _ready() -> void:
	for n in 128: _midi.append(440.0 * pow(2.0, (n - 69) / 12.0))
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.12
	player = AudioStreamPlayer.new()
	player.stream = gen
	player.volume_db = -4.0
	add_child(player)
	player.play()
	pb = player.get_stream_playback()

## One-shot sounds: "tick", "tock", "chime", "clunk", "click", "thunk", and more below (gun, rocket, boom...).
func play(kind: String) -> void:
	_ev.append([kind, 0.0])

func _n() -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
	return float(_seed) / 1073741823.5 - 1.0

func _h(i: int) -> float:
	var x := (i * 374761393 + 668265263) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	return float(x) / 2147483647.0

func _sq(p: float) -> float: return 1.0 if fmod(p, 1.0) < 0.5 else -1.0
func _saw(p: float) -> float: return fmod(p, 1.0) * 2.0 - 1.0
func _tri(p: float) -> float: return absf(fmod(p, 1.0) * 4.0 - 2.0) - 1.0

func _process(_dt: float) -> void:
	if pb == null: return
	var n := pb.get_frames_available()
	if n <= 0: return
	var buf := PackedVector2Array()
	buf.resize(n)          # (silence, unless it's this one making the noise)
	if active:
		for i in n:
			var v := _sample()
			buf[i] = Vector2(v, v)
	pb.push_buffer(buf)

func _sample() -> float:
	var dt := 1.0 / RATE
	_t += dt
	var out := 0.0
	# engine: four cylinders fire twice per revolution; a buzzy fundamental with combustion noise
	if running or cranking:
		var r := 220.0 + 70.0 * sin(_t * 40.0) if cranking else rpm
		var f := r / 30.0
		_ph[0] = fmod(_ph[0] + f * dt, 1.0)
		var pulse := (1.0 - _ph[0]) * (1.0 - _ph[0])
		var raw := _saw(_ph[0]) * 0.35 + _saw(_ph[0] * 2.0) * 0.15 + _n() * pulse * (0.25 + 0.35 * load)
		var cut := 0.05 + 0.25 * load + r / 30000.0
		_lp[0] += (raw - _lp[0]) * cut
		out += _lp[0] * (0.5 + 0.4 * load) * (0.55 if cranking else 1.0)
		if cranking:
			out += _saw(_t * 520.0) * 0.04  # starter whine
	if turbine > 0.01:
		_ph[3] = fmod(_ph[3] + (500.0 + 900.0 * turbine) * dt, 1.0)
		out += (sin(TAU * _ph[3]) * 0.05 + _n() * 0.02) * turbine
	if heli > 0.01:
		# blade slap at the blade-passing rate, and the turbine whine above it
		_ph[1] = fmod(_ph[1] + 3.0 * 6.2 * heli * dt, 1.0)
		var slap := pow(maxf(0.0, cos(TAU * _ph[1])), 6.0)
		var nz := _n()
		_lp[4] += (nz - _lp[4]) * (0.05 + 0.1 * load)
		out += _lp[4] * (0.3 + 1.4 * slap) * heli * (0.6 + 0.6 * load)
	if alien > 0.01:
		# a theremin-like hum: a low fundamental swimming in vibrato, a fifth and an octave above
		# drifting against it, and a glassy shimmer that rises with speed
		var f := 68.0 + 90.0 * alien_pitch + 4.0 * sin(_t * 5.3) + 2.0 * sin(_t * 0.7)
		_ph[4] = fmod(_ph[4] + f * dt, 1.0)
		_ph[5] = fmod(_ph[5] + f * 1.502 * dt, 1.0)
		_ph[6] = fmod(_ph[6] + f * (4.01 + 0.03 * sin(_t * 0.9)) * dt, 1.0)
		out += (sin(TAU * _ph[4]) * 0.11 + sin(TAU * _ph[5]) * 0.05 * (0.5 + 0.5 * sin(_t * 0.37))
			+ sin(TAU * _ph[6]) * 0.025 * minf(1.0, alien_pitch * 1.5)) * alien
	if stall:
		out += (_sq(_t * 430.0) * 0.5 + _saw(_t * 437.0) * 0.5) * 0.07
	if horn:
		out += (_sq(_t * 415.0) + _sq(_t * 494.0)) * 0.13
	# road and wind noise grow with speed and open windows; the blower adds a hiss
	var noise := _n()
	_lp[1] += (noise - _lp[1]) * 0.03
	out += _lp[1] * (wind * 1.6 + fan * 0.08)
	if washer: out += noise * 0.03
	if radio_on and volume > 0.01:
		_rt += dt
		var s := _n() * 0.6 if seeking > 0 else _radio(_rt)
		out += s * volume * 0.55
	for e in _ev:
		e[1] += dt
		out += _oneshot(e[0], e[1], noise)
	if _ev.size() and _ev[0][1] > 1.2: _ev.pop_front()
	return out / (1.0 + absf(out))

func _oneshot(kind: String, a: float, noise: float) -> float:
	match kind:
		"tick": return noise * exp(-a * 900.0) * 0.9 + sin(a * 2200.0) * exp(-a * 300.0) * 0.4
		"tock": return noise * exp(-a * 700.0) * 0.7 + sin(a * 1500.0) * exp(-a * 260.0) * 0.4
		"click": return noise * exp(-a * 1500.0) * 0.6
		"clunk": return sin(a * 560.0) * exp(-a * 30.0) * 0.6 + noise * exp(-a * 120.0) * 0.4
		"thunk": return sin(a * 380.0) * exp(-a * 40.0) * 0.25
		# the rifle: a hard crack and a low boom rolling off; steel ringing far off; a bullet striking
		"shot":
			var crack := noise * exp(-a * 60.0) * 1.6
			var boom := sin(a * TAU * (70.0 - a * 30.0)) * exp(-a * 6.0) * 0.9
			_lp[2] += (noise - _lp[2]) * 0.04
			return crack + boom + _lp[2] * exp(-a * 2.5) * 2.2
		# the semi-auto .308: a sharper, flatter crack; the 9 mm: a short hard pop
		"crack":
			_lp[2] += (noise - _lp[2]) * 0.05
			return noise * exp(-a * 80.0) * 1.5 + sin(a * TAU * (95.0 - a * 40.0)) * exp(-a * 9.0) * 0.6 + _lp[2] * exp(-a * 4.0) * 1.6
		"pop":
			return noise * exp(-a * 110.0) * 1.2 + sin(a * TAU * 160.0) * exp(-a * 25.0) * 0.5
		# the demon: a beat of big wings (a soft low whump of air), and the roar when it takes you
		"flap":
			_lp[5] += (noise - _lp[5]) * 0.03
			return _lp[5] * sin(clampf(a / 0.28, 0.0, 1.0) * PI) * 2.6 + sin(a * TAU * 55.0) * exp(-a * 12.0) * 0.3
		"roar":
			_lp[5] += (noise - _lp[5]) * 0.08
			var env := sin(clampf(a / 1.1, 0.0, 1.0) * PI)
			return (_lp[5] * 1.8 + sin(a * TAU * (70.0 + 25.0 * sin(a * 23.0))) * 0.6 + _saw(a * (46.0 - a * 10.0)) * 0.35) * env
		# the XF-41's cannon (one burst-step of its buzz), a rocket off the rail, a target breaking up
		"gun":
			if a > 0.08: return 0.0
			return (_saw(a * 95.0) * 0.55 + noise * 0.7) * exp(-a * 22.0) * 0.9
		"rocket":
			_lp[2] += (noise - _lp[2]) * 0.12
			return _lp[2] * sin(clampf(a / 1.1, 0.0, 1.0) * PI) * 2.4 + noise * exp(-a * 40.0) * 0.5
		"boom":
			_lp[2] += (noise - _lp[2]) * 0.03
			return _lp[2] * exp(-a * 2.2) * 3.0 + sin(a * TAU * (48.0 - a * 20.0)) * exp(-a * 4.0) * 0.8
		"ding": return (sin(a * TAU * 1240.0) * 0.5 + sin(a * TAU * 1870.0) * 0.3 + sin(a * TAU * 2610.0) * 0.15) * exp(-a * 3.5) * 0.35
		"thwack": return (noise * 0.6 + sin(a * TAU * 120.0)) * exp(-a * 45.0) * 0.55
		"chime":
			var c := sin(a * TAU * 880.0) * exp(-a * 5.0) * 0.25
			if a > 0.3: c += sin((a - 0.3) * TAU * 659.0) * exp(-(a - 0.3) * 5.0) * 0.25
			return c
	return 0.0

func _radio(t: float) -> float:
	match station:
		0:  # talk radio: a voice-like buzz cut into syllables and phrases
			var syl := int(t * 5.3)
			var phrase := int(t / 2.7)
			var on := _h(syl) > 0.22 and fmod(t, 2.7) < 2.3
			var env := sin(PI * fmod(t * 5.3, 1.0)) if on else 0.0
			var f0 := 118.0 * (1.0 + 0.12 * _h(syl * 7) + 0.05 * _h(phrase))
			var raw := _saw(t * f0) * 0.6 + _n() * 0.25
			_lp[2] += (raw - _lp[2]) * (0.18 + 0.15 * _h(syl * 3))
			return _lp[2] * env * 0.9
		1:  # jazz: ii-V-I in sine chords with a brushed swing ride
			var beat := t * 100.0 / 60.0
			var bar := int(beat / 4.0) % 4
			var roots := [62, 67, 60, 57]
			var root: int = roots[bar]
			var env := 0.6 + 0.4 * exp(-fmod(beat, 4.0) * 0.7)
			var ch := sin(TAU * _midi[root] * t) + sin(TAU * _midi[root + 3 + (1 if bar == 2 else 0)] * t) * 0.8 + sin(TAU * _midi[root + 10 - (1 if bar == 2 else 0)] * t) * 0.6
			var walk := [0, 4, 7, 9]
			var bass := _tri(t * _midi[root - 24 + walk[int(beat) % 4]]) * 0.7
			var sw := fmod(beat, 1.0)
			var ride := _n() * (exp(-sw * 18.0) + (exp(-(sw - 0.66) * 22.0) if sw > 0.66 else 0.0)) * 0.25
			return (ch * 0.18 * env + bass * 0.35 + ride) * 0.8
		2:  # chiptune: square arpeggios over a square bass
			var b := t * 140.0 / 60.0
			var prog := [57, 53, 60, 55]
			var rt: int = prog[int(b / 4.0) % 4]
			var arp := [0, 4, 7, 12, 7, 4, 0, 4]
			var lead := _sq(t * _midi[rt + 12 + arp[int(b * 4.0) % 8]]) * 0.22
			var bass := _sq(t * _midi[rt - 12]) * 0.18 * (1.0 if fmod(b * 2.0, 1.0) < 0.6 else 0.3)
			var kp := fmod(b, 1.0)
			var kick := sin(TAU * (60.0 + 200.0 * exp(-kp * 30.0)) * kp) * exp(-kp * 9.0) * 0.5
			return lead + bass + kick
		3:  # classics: a slow triangle melody with a vibrato and arpeggiated left hand
			var b := t * 72.0 / 60.0
			var mel := [69, 72, 76, 74, 72, 71, 72, 69, 68, 71, 74, 72, 71, 69, 68, 69]
			var nt: int = mel[int(b) % 16]
			var vib := 1.0 + 0.004 * sin(t * 33.0)
			var env := 0.4 + 0.6 * exp(-fmod(b, 1.0) * 1.5)
			var lh := [45, 52, 57, 52]
			var low := _tri(t * _midi[lh[int(b * 2.0) % 4]]) * 0.25
			return _tri(t * _midi[nt] * vib) * 0.35 * env + low
		4:  # club: four on the floor, off-beat hats and a saw bass
			var b := t * 124.0 / 60.0
			var p := fmod(b, 1.0)
			var kick := sin(TAU * (50.0 + 160.0 * exp(-p * 35.0)) * p) * exp(-p * 7.0) * 0.7
			var hat := _n() * exp(-absf(p - 0.5) * 60.0) * 0.25
			var bn := [45, 45, 48, 43]
			var bass := _saw(t * _midi[bn[int(b / 4.0) % 4]]) * 0.22 * (1.0 if p > 0.5 else 0.15)
			_lp[3] += (bass - _lp[3]) * 0.12
			return kick + hat + _lp[3] * 1.6
		5:  # rock: distorted power chords, kick and snare
			var b := t * 120.0 / 60.0
			var ch := [40, 40, 43, 45, 40, 40, 47, 45]
			var r: int = ch[int(b / 2.0) % 8]
			var gtr := (_saw(t * _midi[r]) + _saw(t * _midi[r + 7]) + _saw(t * _midi[r + 12]) * 0.5) * 2.2
			gtr = gtr / (1.0 + absf(gtr)) * 0.3 * (0.6 + 0.4 * exp(-fmod(b * 2.0, 1.0) * 3.0))
			var p := fmod(b, 2.0)
			var kick := sin(TAU * (55.0 + 150.0 * exp(-p * 30.0)) * p) * exp(-p * 8.0) * 0.5 if p < 1.0 else 0.0
			var snare := _n() * exp(-(p - 1.0) * 14.0) * 0.35 if p >= 1.0 else 0.0
			return gtr + kick + snare
	return 0.0

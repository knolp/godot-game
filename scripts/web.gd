class_name WebSlinger
extends Node3D
## Web-swinging (Q on foot, as in the old Spider-Man games): hold Q and a line shoots up ahead to
## the nearest building face high enough (or, out in the open, to the sky, as it always did), and
## you swing on it, a pendulum you pump with W and steer with A/D. Let go of Q at the bottom of the
## arc and you fly; Space lets go with a jump; Q again in the air, and the next line goes out.
## Land on a rooftop, or anywhere: no falling damage for a web-slinger.
##
## main hands you over to this while you're swinging or flying from a swing, then back to your
## feet when you land. Positions are the chart's.

enum { OFF, SWING, AIR }
const G := 17.0
const REACH := 75.0

var state := OFF
var pos := Vector3.ZERO           # your feet
var vel := Vector3.ZERO
var anchor := Vector3.ZERO        # what you swing about
var stuck := Vector3.ZERO         # where the line is stuck (on a wall off to the side, say)
var length := 20.0
var length_t := 20.0              # what the line is being reeled in to
var col: CityCollision
var synth: CarSynth
var line: MeshInstance3D
var _t := 0.0
var lines_shot := 0
var top_speed := 0.0
var _cool := 0.0                  # (a moment after letting go before the next line)

func setup(collision: CityCollision) -> void:
	col = collision
	synth = CarSynth.new()
	add_child(synth)
	line = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.045, 1.0, 0.045)
	line.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.95, 0.97)
	m.emission_enabled = true
	m.emission = Color(0.5, 0.5, 0.55)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.material_override = m
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visible = false
	add_child(line)

func active() -> bool: return state != OFF

## Where a line fired from p, looking along look, would stick: the first building face it meets
## high enough up, else a point in the sky ahead (Vector3.INF if there's nothing to be had).
func find_anchor(p: Vector3, look: Vector3) -> Vector3:
	var fwd := Vector3(look.x, 0, look.z).normalized()
	if fwd == Vector3.ZERO: fwd = Vector3.FORWARD
	var hand := p + Vector3(0, 1.6, 0)
	# up and ahead, and up and off to either side (a street's walls are to the sides), at a few
	# angles: of what's built, take the hit furthest ahead and highest, for the longest swing
	var best := Vector3.INF
	var best_k := -1e9
	for yo in [0.0, 0.45, -0.45, 0.85, -0.85]:
		var f2 := fwd.rotated(Vector3.UP, yo)
		for el in [0.95, 0.75, 1.15, 0.6]:
			var dir := (f2 * cos(el) + Vector3.UP * sin(el)).normalized()
			var d := 6.0
			while d < REACH:
				var q := hand + dir * d
				if col.hits(q.x, q.z, q.y, 0.3):
					q -= dir * 0.3
					var k := (q - p).dot(fwd) + 0.6 * (q.y - p.y)
					if q.y - p.y > 9.0 and k > best_k:
						best_k = k
						best = q
					break
				d += 2.0
	if best != Vector3.INF: return best
	# nothing built: the sky hook, 34 m up and 22 ahead
	return p + fwd * 22.0 + Vector3(0, 34.0, 0)

## Q went down (on foot or flying from the last swing).
func fire(p: Vector3, v: Vector3, look: Vector3) -> bool:
	if _cool > 0.0: return false
	var a := find_anchor(p, look)
	if a == Vector3.INF: return false
	stuck = a
	# swing along where you're looking: the pivot is taken ahead of you at the height the line
	# stuck at, only a little to the side it went (so a wall to your right doesn't swing you into it)
	var fwd := Vector3(look.x, 0, look.z).normalized()
	var side := fwd.cross(Vector3.UP)
	var rel := a - p
	anchor = p + fwd * clampf(rel.dot(fwd), 10.0, 32.0) + side * clampf(rel.dot(side), -4.0, 4.0)
	anchor.y = a.y
	a = anchor
	pos = p
	vel = v
	length = maxf(8.0, (p + Vector3(0, 1.6, 0)).distance_to(a))
	# reeled in a little, and never so long that the bottom of the arc drags along the ground
	var fl := col.floor_y(a.x, a.z, p.y + 1.0)
	length_t = clampf(minf(minf(length * 0.8, 30.0), a.y - maxf(fl, p.y - 30.0) - 4.5), 6.0, length)
	# off the ground: a tug up the line to get you going
	if v.y < 1.0 and p.y - col.floor_y(p.x, p.z, p.y + 0.5) < 0.5:
		vel += (a - p).normalized() * 6.0 + Vector3(0, 4.0, 0)
	state = SWING
	_t = 0.0
	lines_shot += 1
	line.visible = true
	synth.active = true
	synth.play("click")
	return true

## Q came up: let go and fly.
func release(jump: bool) -> void:
	if state != SWING: return
	state = AIR
	line.visible = false
	_cool = 0.15
	vel += Vector3(0, 3.0, 0)
	if jump:
		vel += Vector3(0, 7.0, 0) + Vector3(vel.x, 0, vel.z).normalized() * 3.0
		synth.play("thwack")

## One frame. f/s are W/S and A/D, look the camera's forward; returns true when you've landed
## (main puts you back on your feet).
func update(dt: float, f: float, s: float, look: Vector3) -> bool:
	_cool -= dt
	_t += dt
	var fwd := Vector3(look.x, 0, look.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var acc := Vector3(0, -G, 0)
	if state == SWING:
		length = move_toward(length, length_t, 18.0 * dt)
		# pump with W (along where you look), steer with A/D, a touch of drag
		acc += fwd * f * 9.0 + right * s * 6.0
		vel += acc * dt
		vel *= 1.0 - dt * 0.05
		pos += vel * dt
		# the line: never longer than it is (it pulls you round the arc)
		var hand := pos + Vector3(0, 1.6, 0)
		var d := hand - anchor
		var L := d.length()
		if L > length:
			var n := d / L
			hand = anchor + n * length
			pos = hand - Vector3(0, 1.6, 0)
			var out := vel.dot(n)
			if out > 0.0: vel -= n * out
		# and the line itself, hand to anchor
		var mid := (hand + anchor) * 0.5
		mid = (hand + stuck) * 0.5
		var dir := (stuck - hand).normalized()
		line.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)).scaled(Vector3(1, hand.distance_to(stuck), 1)), mid)
	else:
		acc += fwd * f * 4.0 + right * s * 4.0
		vel += acc * dt
		vel *= 1.0 - dt * 0.02
		pos += vel * dt
	vel = vel.limit_length(48.0)
	top_speed = maxf(top_speed, vel.length())
	# walls: you bounce off (no splat for a web-slinger)
	if col.hits(pos.x, pos.z, pos.y + 1.0, 0.35):
		var back := pos - vel * dt
		vel = Vector3(-vel.x * 0.3, vel.y, -vel.z * 0.3)
		pos = Vector3(back.x, pos.y, back.z)
	# the ground (or a roof)
	var fl := col.floor_y(pos.x, pos.z, pos.y + 0.6)
	if pos.y <= fl:
		pos.y = fl
		if state == SWING:
			# running along under the line: it'll lift you as it reels in
			vel.y = maxf(vel.y, 0.0)
			return false
		state = OFF
		synth.active = false
		return true
	return false

## The line from the hand (the avatar's, once it's posed) to where it stuck.
func draw_line(from: Vector3) -> void:
	if state != SWING: return
	var dir := (stuck - from).normalized()
	line.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)).scaled(Vector3(1, from.distance_to(stuck), 1)), (from + stuck) * 0.5)

func stop() -> void:
	state = OFF
	line.visible = false
	synth.active = false

func planet_move(D: Transform3D) -> void:
	pos = D * pos
	vel = D.basis * vel
	anchor = D * anchor
	stuck = D * stuck

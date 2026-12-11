class_name Player
extends RefCounted
## Walking, running and jumping, with the browser version's feel: quick acceleration on the ground,
## light air control, a little head bob and a wider field of view at speed.

const WALK := 4.2
const RUN := 8.5
const JUMP := 5.6
const GRAVITY := 19.0
const EYE := 1.7

var x := City.block_x(3) + City.W - 2
var z := City.block_z(4) + City.D - 3
var y := City.CURB
var vx := 0.0
var vy := 0.0
var vz := 0.0
var yaw := -0.28
var pitch := -0.02
var bob := 0.0
var ground := true
var fov := 70.0
var crouch := false         # C: lower, slower, quieter, steadier with a rifle
var eye_h := EYE
var zoom := 1.0             # a scope or the rangefinder narrows the view (main sets it)
var base_fov := 70.0
var col: CityCollision
var swimming := false       # in water too deep to stand in: you swim, head above it

func _init(collision: CityCollision) -> void:
	col = collision

## The field of view through optics of magnification k, as real optics give it: a 3–12× rifle
## scope shows about 35 m at 100 m divided by the power across its circle (so 10× is 3.5 m),
## blended in from the naked eye as the scope comes up.
static func zoom_fov(k: float, base: float) -> float:
	var real := rad_to_deg(0.38 / k)
	var t := clampf((k - 1.0) / 2.0, 0.0, 1.0)
	return lerpf(base, real, t) if k < 3.0 else real

## How fast you're moving over the ground (for the game's ears).
func speed() -> float: return Vector2(vx, vz).length()

func look(dx: float, dy: float, k: float) -> void:
	k /= maxf(zoom, 1.0)
	yaw -= dx * k
	pitch = clampf(pitch - dy * k, -1.45, 1.45)

## fwd and side are -1..1 (W/S and D/A); jump_tap is true on the frame Space goes down.
func update(dt: float, fwd: float, side: float, run: bool, jump_tap: bool, cam: Camera3D) -> void:
	var mag := Vector2(fwd, side).length()
	if mag > 1:
		fwd /= mag; side /= mag; mag = 1
	var sy := sin(yaw)
	var cy := cos(yaw)
	var wx := -sy * fwd + cy * side
	var wz := -cy * fwd - sy * side
	if ground:
		var sp := (WALK * 0.45) if crouch else (RUN if run else WALK)
		if swimming: sp = 2.6 if run else 1.6
		var ax := wx * sp - vx
		var az := wz * sp - vz
		var m := Vector2(ax, az).length()
		var lim := 45.0 * dt
		if m > lim:
			ax *= lim / m; az *= lim / m
		vx += ax; vz += az
		if jump_tap:
			vy = JUMP; ground = false
	else:
		vx += wx * 5 * dt
		vz += wz * 5 * dt
		vy = maxf(-60, vy - GRAVITY * City.gravity_k(x, z) * dt)   # (a sixth of it on the Moon)
	var px0 := x
	var pz0 := z
	var stuck := col.hits(x, z, y)
	var nx := x + vx * dt
	var nz := z + vz * dt
	if stuck or not col.hits(nx, z, y): x = nx
	else: vx = 0
	if stuck or not col.hits(x, nz, y): z = nz
	else: vz = 0
	if not City.in_world(x, z, 0.8) and City.in_world(px0, pz0, 0.8):
		if City.in_world(x, pz0, 0.8):
			z = pz0; vz = 0
		elif City.in_world(px0, z, 0.8):
			x = px0; vx = 0
		else:
			x = px0; z = pz0; vx = 0; vz = 0
	if ground:
		var fl := col.floor_y(x, z, y + 0.5)
		if fl < y - 0.5:
			ground = false; vy = 0
		else:
			y += (fl - y) * minf(1, dt * 14)
	else:
		var y_prev := y
		y += vy * dt
		var fl2 := col.floor_y(x, z, maxf(y_prev, y))
		if y <= fl2 and vy <= 0:
			y = fl2; vy = 0; ground = true
	# water too deep to stand in: you float, head above the surface, and swim
	var surf := City.WATER_Y - EYE + 0.25
	swimming = y < City.WATER_Y + 0.4 and City.land_y(x, z) < City.WATER_Y - 1.3 and not Planet.far
	if swimming:
		y = surf
		if vy < 0.0: vy = 0.0
		ground = true
	if mag > 0.05 and ground:
		bob += dt * Vector2(vx, vz).length() * (1.2 if swimming else 1.9)
	eye_h = lerpf(eye_h, 1.05 if crouch else EYE, minf(1.0, dt * 8.0))
	cam.position = Vector3(x, y + eye_h + (sin(bob) * (0.02 if crouch else 0.035) if ground else 0.0), z)
	cam.rotation = Vector3(pitch, yaw, 0)
	var want := base_fov + minf(20, maxf(0, Vector3(vx, vy, vz).length() - 9) * 0.7)
	if zoom > 1.01:
		# through glass: the optics decide, exactly (the reticle is drawn to match)
		fov = zoom_fov(zoom, base_fov)
	else:
		fov += (want - fov) * minf(1, dt * 4)

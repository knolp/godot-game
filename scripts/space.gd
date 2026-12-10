class_name Space
extends Node3D
## The planet, space and the Moon, done the cheap way (the world itself stays flat):
##  - The Earth is a globe hanging in black space far off beyond the map, its surface the
##    world's own map pasted over a third of it, ocean everywhere else, ice at the poles, clouds.
##  - Fly high enough (about 2.9 km) in something that can go to space (the alien craft, the
##    rocket) and you leave the atmosphere: you're carried out above the same spot on the globe.
##    On the way up the sky darkens and the stars come out.
##  - The Moon floats above it. Come down on it and you're over its landing country (moon_land.gd)
##    with the Earth hanging in its black sky; climb out again and you're back in space by it.
##  - Come down into the Earth's air and you arrive over the matching spot of the map (or just off
##    its coast if you came down over the open ocean).
## Each frame it also paints the sky for where the camera is: blue down here, black up there.

const E := Vector3(0.0, 0.0, 80000.0)        # the globe's centre
const RE := 3000.0
const RM := 800.0
const MOON_DIST := 16000.0
const EXIT_Y := 2900.0                          # above this over the Earth you're in space
const MOON_EXIT := 2400.0                       # and this far above the Moon's ground
const DEEP := 45000.0                           # how far from the Earth anything may go
## Where the map sits on the globe: longitudes 60° W..60° E, latitudes 70° N..30° S
const LON0 := -PI / 3.0
const LON1 := PI / 3.0
const LAT0 := deg_to_rad(70.0)
const LAT1 := deg_to_rad(-30.0)

var M := Vector3.ZERO           # the Moon's centre
var U := Vector3.UP             # the Moon's "up" where its landing country is
var Fm := Basis.IDENTITY        # the landing country's frame in space
var globe: MeshInstance3D
var atmo: MeshInstance3D
var moon_s: MeshInstance3D
var earth_proxy: Node3D         # the Earth seen from the Moon
var moon_proxy: MeshInstance3D  # the Moon seen from the Earth
var planet_mat: ShaderMaterial
var atmo_mat: ShaderMaterial
var mode := 0                   # where the camera is: 0 the Earth's map, 1 space, 2 the Moon
var earth_far := 3800.0
var sky_mat: ShaderMaterial
var env: Environment
var _cum := 0.35
var _cir := 0.6
var _warn := 0.0
signal toast(text: String)

func setup(map_img: Image, e: Environment, sky: ShaderMaterial) -> void:
	env = e
	sky_mat = sky
	var cu = sky_mat.get_shader_parameter("cumulus")
	var ci = sky_mat.get_shader_parameter("cirrus")
	_cum = cu if cu != null else 0.35
	_cir = ci if ci != null else 0.6
	M = E + Vector3(0.0, 0.5, -0.866).normalized() * MOON_DIST
	U = ((E - M).normalized()).rotated(Vector3.RIGHT, 0.7).normalized()
	var east := Vector3.RIGHT
	east = (east - U * east.dot(U)).normalized()
	var north := U.cross(east)
	Fm = Basis(east, U, -north)
	planet_mat = ShaderMaterial.new()
	planet_mat.shader = preload("res://shaders/planet.gdshader")
	if map_img: planet_mat.set_shader_parameter("map_tex", ImageTexture.create_from_image(map_img))
	planet_mat.set_shader_parameter("win", Vector4(LON0, LON1, LAT0, LAT1))
	var sm := SphereMesh.new()
	sm.radius = RE; sm.height = RE * 2.0; sm.radial_segments = 160; sm.rings = 80
	globe = MeshInstance3D.new()
	globe.mesh = sm
	globe.material_override = planet_mat
	globe.position = E
	add_child(globe)
	atmo_mat = ShaderMaterial.new()
	atmo_mat.shader = preload("res://shaders/atmosphere.gdshader")
	var am := SphereMesh.new()
	am.radius = RE * 1.04; am.height = RE * 2.08; am.radial_segments = 96; am.rings = 48
	atmo = MeshInstance3D.new()
	atmo.mesh = am
	atmo.material_override = atmo_mat
	atmo.position = E
	add_child(atmo)
	var mm := ShaderMaterial.new()
	mm.shader = preload("res://shaders/moon_sphere.gdshader")
	var ms := SphereMesh.new()
	ms.radius = RM; ms.height = RM * 2.0; ms.radial_segments = 96; ms.rings = 48
	moon_s = MeshInstance3D.new()
	moon_s.mesh = ms
	moon_s.material_override = mm
	moon_s.position = M
	add_child(moon_s)
	# stand-ins seen across the sky from the ground (drawn just inside the far plane)
	earth_proxy = Node3D.new()
	add_child(earth_proxy)
	var eg := MeshInstance3D.new()
	eg.mesh = sm
	eg.material_override = planet_mat
	earth_proxy.add_child(eg)
	var ea := MeshInstance3D.new()
	ea.mesh = am
	ea.material_override = atmo_mat
	earth_proxy.add_child(ea)
	earth_proxy.visible = false
	moon_proxy = MeshInstance3D.new()
	moon_proxy.mesh = ms
	var mpm := ShaderMaterial.new()
	mpm.shader = preload("res://shaders/moon_sphere.gdshader")
	moon_proxy.material_override = mpm
	moon_proxy.visible = false
	add_child(moon_proxy)
	for n in [globe, atmo, moon_s, eg, ea, moon_proxy]:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------- the map on the globe ----------
func latlon_of(x: float, z: float) -> Vector2:
	var u := (x - City.WORLD_X0) / (City.WORLD_X1 - City.WORLD_X0)
	var v := (z - City.WORLD_Z0) / (City.WORLD_Z1 - City.WORLD_Z0)
	return Vector2(lerpf(LAT0, LAT1, v), lerpf(LON0, LON1, u))

func xz_of(ll: Vector2) -> Vector2:
	var u := (ll.y - LON0) / (LON1 - LON0)
	var v := (LAT0 - ll.x) / (LAT0 - LAT1)
	return Vector2(lerpf(City.WORLD_X0, City.WORLD_X1, u), lerpf(City.WORLD_Z0, City.WORLD_Z1, v))

## Which way the Moon is in the sky from a point on the Earth's map (a unit vector in the world's
## frame), whether or not it's up.
func moon_dir(p: Vector3) -> Vector3:
	var ll := latlon_of(clampf(p.x, City.WORLD_X0, City.WORLD_X1), clampf(p.z, City.WORLD_Z0, City.WORLD_Z1))
	var F := frame(ll)
	var ps := E + dir_of(ll) * RE
	return F.inverse() * (M - ps).normalized()

static func dir_of(ll: Vector2) -> Vector3:
	return Vector3(cos(ll.x) * sin(ll.y), sin(ll.x), -cos(ll.x) * cos(ll.y))

## The ground's frame at a point of the globe, in space: columns east, up, south (the map's +X, +Y,
## +Z), so a vector in map space times this is the same vector in space.
static func frame(ll: Vector2) -> Basis:
	var up := dir_of(ll)
	var north := Vector3(-sin(ll.x) * sin(ll.y), cos(ll.x), sin(ll.x) * cos(ll.y))
	var east := north.cross(up).normalized()
	return Basis(east, up, -north)

# ---------- moving things between the three ----------
## Carry anything that has gone across a boundary. `v` is a vehicle with global_transform, vel
## and zone (0 Earth, 1 space, 2 Moon); it may also have space_basis (the alien craft keeps its
## yaw and flies relative to that).
func carry(v) -> void:
	var p: Vector3 = v.global_position
	if v.zone == 0 and p.y > EXIT_Y and not City.on_moon(p.x, p.z):
		var ll := latlon_of(p.x, p.z)
		var F := frame(ll)
		_move(v, E + dir_of(ll) * (RE + 260.0), F, 1)
		toast.emit("You leave the atmosphere. The Moon hangs above; the Earth turns below.")
	elif v.zone == 2 and p.y - City.ground_y(p.x, p.z) > MOON_EXIT:
		var o := MoonLand.O
		var ax := clampf((p.x - o.x) / 2600.0, -1.0, 1.0) * PI * 0.45
		var az := clampf((p.z - o.y) / 2600.0, -1.0, 1.0) * PI * 0.45
		var local := Vector3(sin(ax), 1.0, sin(az)).normalized()
		_move(v, M + Fm * local * (RM + 260.0), Fm, 1)
		toast.emit("Off the Moon and into space. The Earth is the blue one.")
	elif v.zone == 1:
		if p.distance_to(E) < RE + 160.0:
			var d := (p - E).normalized()
			var ll := Vector2(asin(clampf(d.y, -1.0, 1.0)), atan2(d.x, -d.z))
			var off := ll.x > LAT0 or ll.x < LAT1 or ll.y < LON0 or ll.y > LON1
			ll.x = clampf(ll.x, LAT1 + 0.03, LAT0 - 0.03)
			ll.y = clampf(ll.y, LON0 + 0.03, LON1 - 0.03)
			var xz := xz_of(ll)
			_move(v, Vector3(xz.x, EXIT_Y - 220.0, xz.y), frame(ll).inverse(), 0)
			toast.emit("Back into the air." + (" Nothing but ocean below where you came in: you come down off the coast." if off else ""))
		elif p.distance_to(M) < RM + 160.0:
			var local := Fm.inverse() * (p - M).normalized()
			var ax := atan2(local.x, maxf(local.y, 0.05))
			var az := atan2(local.z, maxf(local.y, 0.05))
			var o := MoonLand.O
			var q := Vector2(o.x + clampf(ax / (PI * 0.45), -1.0, 1.0) * 2600.0, o.y + clampf(az / (PI * 0.45), -1.0, 1.0) * 2600.0)
			_move(v, Vector3(q.x, City.ground_y(q.x, q.y) + MOON_EXIT - 300.0, q.y), Fm.inverse(), 2)
			toast.emit("Over the Moon. Månbas Ett is in the middle of the mare: the flag by the lander.")
		elif p.distance_to(E) > DEEP:
			var back := (E - p).normalized()
			v.vel = v.vel.slide(-back) + back * 20.0 if v.vel.dot(back) < 0.0 else v.vel
			if _warn <= 0.0:
				toast.emit("Too far out: nothing but dark this way. Turn back.")
				_warn = 4.0

func _move(v, to: Vector3, R: Basis, zone: int) -> void:
	var xf: Transform3D = v.global_transform
	if "space_basis" in v:
		v.space_basis = (R * v.space_basis).orthonormalized() if zone == 1 else Basis.IDENTITY
		v.global_position = to
	else:
		v.global_transform = Transform3D((R * xf.basis).orthonormalized(), to)
	v.vel = R * v.vel
	# coming down into the air, or down to the Moon: the field / the air takes most of the speed off
	if zone != 1: v.vel = v.vel.limit_length(90.0)
	v.zone = zone

# ---------- the sky for where you are ----------
func update(dt: float, cam: Camera3D, cp: Vector3) -> void:
	_warn -= dt
	mode = 1 if cp.distance_to(E) < DEEP + 6000.0 else (2 if City.on_moon(cp.x, cp.z) else 0)
	var k := 1.0 if mode != 0 else smoothstep(1200.0, EXIT_Y, cp.y)
	# the sky goes black and starry
	if k > 0.0:
		sky_mat.set_shader_parameter("top_color", (sky_mat.get_shader_parameter("top_color") as Color).lerp(Color.BLACK, k))
		sky_mat.set_shader_parameter("hor_color", (sky_mat.get_shader_parameter("hor_color") as Color).lerp(Color(0.01, 0.01, 0.02), k))
		var st = sky_mat.get_shader_parameter("star")
		sky_mat.set_shader_parameter("star", maxf(st if st != null else 0.15, k))
		env.fog_density *= 1.0 - k
		env.ambient_light_energy *= lerpf(1.0, 0.3, k)
	sky_mat.set_shader_parameter("cumulus", _cum * (1.0 - k))
	sky_mat.set_shader_parameter("cirrus", _cir * (1.0 - k))
	cam.far = earth_far if mode == 0 else 60000.0
	atmo_mat.set_shader_parameter("sun_dir", _sun_dir())
	# the Moon in the Earth's sky, the Earth in the Moon's
	moon_proxy.visible = false
	earth_proxy.visible = false
	var D := cam.far * 0.85
	if mode == 0:
		var ll := latlon_of(clampf(cp.x, City.WORLD_X0, City.WORLD_X1), clampf(cp.z, City.WORLD_Z0, City.WORLD_Z1))
		var F := frame(ll)
		var ps := E + dir_of(ll) * RE
		var to := M - ps
		var local := F.inverse() * to.normalized()
		if local.y > -0.05:
			moon_proxy.visible = true
			moon_proxy.global_transform = Transform3D(F.inverse().scaled(Vector3.ONE * (D / to.length())), cp + local * D)
	elif mode == 2:
		var ps := M + U * RM
		var to := E - ps
		var local := Fm.inverse() * to.normalized()
		earth_proxy.visible = true
		earth_proxy.global_transform = Transform3D(Fm.inverse().scaled(Vector3.ONE * (D / to.length())), cp + local * D)

var sun: DirectionalLight3D
func _sun_dir() -> Vector3:
	return sun.global_basis.z if sun else Vector3.UP

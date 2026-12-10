class_name Wind
## The wind at ground level, for the rifle (wind drift) and the game's noses (scent carries
## downwind). A prevailing direction and strength that wander slowly over minutes, and gusts on
## top that come and go over seconds; a little stronger out on the open coast and up on the fells,
## calmer in the forest.

static var t := 0.0

static func at(x: float, z: float) -> Vector3:
	var base_dir := 0.9 + 0.8 * sin(t * 0.0031) + 0.4 * sin(t * 0.011 + 1.3)
	var base := 2.6 + 1.6 * sin(t * 0.0047 + 0.4) + 0.9 * sin(t * 0.0173)
	var gust := 1.0 + 0.35 * sin(t * 0.61 + x * 0.01) * sin(t * 0.23 + z * 0.013) + 0.15 * sin(t * 1.7)
	var open := 1.0
	if City.on_moon(x, z): return Vector3.ZERO
	var f := World.forest(x, z)
	open = lerpf(1.25, 0.65, clampf(f, 0.0, 1.0))
	var s := maxf(0.0, base * gust * open)
	return Vector3(sin(base_dir), 0, cos(base_dir)) * s

static func tick(dt: float) -> void:
	t += dt

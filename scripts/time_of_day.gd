class_name TimeOfDay
extends RefCounted
## Dusk, Night and Day presets; switching eases every value toward the new preset
## (sky, fog, ambient and sun light, water, lit windows, street lamps, car lights).

const ORDER := ["Dusk", "Night", "Day"]
var ENV := {
	"Day": {"top": 0x2560bd, "hor": 0xc9def0, "sun_col": 0xfff3e0, "sun_i": 1.25, "glow": 0.9, "amb": 0xc8d8f0, "amb_i": 0.7,
		"emis": 0.0, "lamp": 0.0, "water": 0x163f5c, "star": 0.0, "fog_far": 9000.0, "sun_dir": Vector3(0.45, 0.62, 0.35)},
	"Dusk": {"top": 0x5d82b8, "hor": 0xf2d2b6, "sun_col": 0xffd0a0, "sun_i": 1.05, "glow": 1.0, "amb": 0xb8c0dc, "amb_i": 0.62,
		"emis": 0.6, "lamp": 0.5, "water": 0x4a5a72, "star": 0.0, "fog_far": 5000.0, "sun_dir": Vector3(-0.9, 0.1, 0.3)},
	"Night": {"top": 0x04060f, "hor": 0x1c2748, "sun_col": 0x9fb4ff, "sun_i": 0.2, "glow": 0.3, "amb": 0x4a5a94, "amb_i": 0.52,
		"emis": 1.0, "lamp": 1.0, "water": 0x0c1428, "star": 1.0, "fog_far": 900.0, "sun_dir": Vector3(0.3, 0.75, -0.4)},
}
var idx := 0
var cur := {}
var night := 0.0          # 0 by day .. 1 at night (for the aurora and other night things)
var fog_mult := 1.0       # eased by main: thinner haze out in the mountains
## The planet (planet.gd): the sun is fixed to the planet, so out at sea, far round the world, it
## stands somewhere else in your sky, or has set. This is the chart's rotation from the planet's.
var frame_basis := Basis.IDENTITY

var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var city: CityBuilder
var fleet: CarFleet

func _init(e: Environment, s: DirectionalLight3D, sm: ShaderMaterial, c: CityBuilder, f: CarFleet) -> void:
	env = e; sun = s; sky_mat = sm; city = c; fleet = f
	for name in ENV:
		for k in ENV[name]:
			var v = ENV[name][k]
			if v is int: ENV[name][k] = City.hexc(v)
			elif v is Vector3: ENV[name][k] = v.normalized()
	cur = ENV["Dusk"].duplicate()
	step(1.0, true)

func current_name() -> String: return ORDER[idx]

func next() -> String:
	idx = (idx + 1) % ORDER.size()
	return ORDER[idx]

func step(dt: float, snap := false) -> void:
	var tg: Dictionary = ENV[ORDER[idx]]
	var k := 1.0 if snap else 1.0 - exp(-dt * 2.2)
	for key in tg:
		cur[key] = lerp(cur[key], tg[key], k)
	var sd: Vector3 = cur["sun_dir"].normalized()
	var v := cur
	if frame_basis != Basis.IDENTITY:
		# out at sea, round the planet: one real sun, fixed to the planet (where it stands for
		# home's day, low for dusk, under the world for night), and the sky here goes by how high
		# it stands in this sky: day, dusk or night, whatever home's clock says
		var ds: Vector3 = ENV["Day"]["sun_dir"]
		var true_sun: Vector3 = {"Day": ds, "Dusk": ENV["Dusk"]["sun_dir"], "Night": -ds}[ORDER[idx]]
		var lsun: Vector3 = (frame_basis * true_sun).normalized()
		var e := lsun.y
		var wd := smoothstep(0.06, 0.35, e)
		var wn := smoothstep(0.04, -0.14, e)
		var wk := maxf(0.0, 1.0 - wd - wn)
		v = cur.duplicate()
		for key in ["top", "hor", "sun_col", "sun_i", "glow", "amb", "amb_i", "star", "fog_far"]:
			v[key] = ENV["Day"][key] * wd + ENV["Dusk"][key] * wk + ENV["Night"][key] * wn
		sd = lsun.lerp(ENV["Night"]["sun_dir"], wn).normalized()
	sky_mat.set_shader_parameter("top_color", v["top"])
	sky_mat.set_shader_parameter("hor_color", v["hor"])
	sky_mat.set_shader_parameter("sun_dir", sd)
	sky_mat.set_shader_parameter("sun_color", v["sun_col"] * v["glow"])
	sky_mat.set_shader_parameter("star", v["star"])
	sky_mat.set_shader_parameter("cloud_bright", v["sun_i"])
	env.fog_light_color = (v["hor"] as Color).lerp(v["top"], 0.25)
	env.fog_density = 1.7 / v["fog_far"] * fog_mult
	env.ambient_light_color = v["amb"]
	env.ambient_light_energy = v["amb_i"] * 1.1
	sun.light_color = v["sun_col"]
	sun.light_energy = v["sun_i"] * 1.25
	sun.look_at_from_position(sd * 100.0, Vector3.ZERO, Vector3.UP if absf(sd.y) < 0.99 else Vector3.FORWARD)
	city.water_mat.set_shader_parameter("albedo", cur["water"])
	var emis: float = cur["emis"]
	night = emis
	for m in city.facade_mats: m.set_shader_parameter("emis_energy", emis * 0.75)
	city.shop_mat.set_shader_parameter("emis_energy", 0.15 + emis * 0.55)
	var lamp: float = cur["lamp"]
	city.lamp_mat.albedo_color = City.hexc(0x777777).lerp(City.hexc(0xffe2a8), lamp)
	city.pool_mat.albedo_color = Color(1, 1, 1, lamp * 0.55)
	fleet.set_lights(emis)
	Signs.set_night(emis)
	Props.set_night(emis)
	if City.north: City.north.set_night(emis)
	if City.arch: City.arch.set_night(emis)
	if City.norway: City.norway.set_night(emis)
	if City.south: City.south.set_night(emis)
	if City.denmark: City.denmark.set_night(emis)
	if City.iceland: City.iceland.set_night(emis)

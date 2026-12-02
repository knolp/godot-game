// Sky: a scattering-style gradient (deep blue overhead, milky toward the horizon, warm round the
// sun), a sun disc with a soft halo, stars, and two cloud layers drifting at different heights:
// thin wispy cirrus high up and a few fair-weather cumulus lower down.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.15, 0.2, 0.42);
uniform vec3 hor_color : source_color = vec3(0.91, 0.63, 0.44);
uniform vec3 sun_dir = vec3(-0.9, 0.13, 0.3);
uniform vec3 sun_color : source_color = vec3(1.0, 0.69, 0.44);
uniform float star = 0.15;
uniform float cloud_bright = 0.7;
uniform float cumulus = 0.35;     // how much of the sky the low clouds cover
uniform float cirrus = 0.6;

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int k = 0; k < 5; k++) { s += a * vn(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; } return s; }

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sd = normalize(sun_dir);
	float h = max(d.y, 0.0);
	// the gradient: blue deepens quickly above the horizon band, a little haze stays low
	vec3 c = mix(hor_color, top_color, pow(h, 0.42));
	c = mix(c, hor_color * 1.06, exp(-h * 22.0) * 0.55);
	// below the horizon: the haze colour, slightly darker (seen past the edge of the world)
	if (d.y < 0.0) c = mix(hor_color, hor_color * 0.82, smoothstep(0.0, -0.3, d.y));
	float s = max(dot(d, sd), 0.0);
	// Mie-ish glow round the sun, stronger near the horizon where the air is thick
	float lowsun = 1.0 - smoothstep(0.0, 0.5, sd.y);
	c += sun_color * (pow(s, 4.0) * (0.10 + 0.25 * lowsun) + pow(s, 32.0) * 0.30 + pow(s, 400.0) * 1.2);
	c += sun_color * smoothstep(0.99955, 0.9998, s) * 8.0;
	float st = step(0.9975, hash(floor(d * 220.0))) * star * smoothstep(0.08, 0.4, d.y);
	// cirrus: long thin streaks, stretched along one direction, very high
	vec2 cu = d.xz / (d.y + 0.08);
	vec2 ci = cu * vec2(0.35, 1.6) + vec2(TIME * 0.004, 0.0);
	float wisps = smoothstep(0.52, 0.85, fbm(ci + fbm(cu * 0.6) * 1.2)) * cirrus;
	// cumulus: puffy patches lower down, flattened bases
	vec2 cm = cu * 1.1 + vec2(TIME * 0.008, TIME * 0.003);
	float cb = fbm(cm);
	float puffs = smoothstep(1.0 - cumulus * 0.9, 1.1 - cumulus * 0.6, cb) * cumulus * 1.6;
	float fade = smoothstep(0.015, 0.2, d.y);
	float cl = clamp(max(wisps * 0.7, puffs), 0.0, 1.0) * fade;
	// lit side toward the sun, a grey-blue shade underneath the puffs
	float shade = smoothstep(0.55, 1.0, fbm(cm + vec2(0.07, 0.05)));
	vec3 lit = mix(hor_color, vec3(1.0), 0.75 * cloud_bright) + sun_color * 0.25 * cloud_bright * (0.3 + 0.7 * pow(s, 3.0));
	vec3 cc = mix(lit, mix(top_color, hor_color, 0.6) * 0.95, shade * 0.45 * step(wisps * 0.7, puffs));
	COLOR = mix(c + vec3(st) * (1.0 - cl), cc, cl * 0.9);
}

// Gradient sky with a sun glow, stars and drifting clouds (port of the browser sky shader).
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.15, 0.2, 0.42);
uniform vec3 hor_color : source_color = vec3(0.91, 0.63, 0.44);
uniform vec3 sun_dir = vec3(-0.9, 0.13, 0.3);
uniform vec3 sun_color : source_color = vec3(1.0, 0.69, 0.44);
uniform float star = 0.15;
uniform float cloud_bright = 0.7;

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int k = 0; k < 4; k++) { s += a * vn(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; } return s; }

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 c = mix(hor_color, top_color, pow(h, 0.5));
	float s = max(dot(d, normalize(sun_dir)), 0.0);
	c += sun_color * (pow(s, 6.0) * 0.22 + pow(s, 70.0) * 0.45 + smoothstep(0.9992, 0.9996, s));
	float st = step(0.9975, hash(floor(d * 220.0))) * star * smoothstep(0.08, 0.4, d.y);
	vec2 cu = d.xz / (d.y + 0.22) * 1.3 + vec2(TIME * 0.006, TIME * 0.002);
	float cl = smoothstep(0.46, 0.78, fbm(cu)) * smoothstep(0.02, 0.22, d.y);
	vec3 cc = mix(hor_color, vec3(1.0), 0.62 * cloud_bright) + sun_color * 0.12 * cloud_bright * (0.4 + 0.6 * pow(s, 3.0));
	COLOR = mix(c + vec3(st) * (1.0 - cl), cc, cl * 0.82);
}

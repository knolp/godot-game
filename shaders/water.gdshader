// Open water: the sea, lakes, rivers and fountains. Glossy, so the sky and the sun reflect in it
// (stronger at grazing angles, the Fresnel effect), with small waves made from a few octaves of
// moving noise bent into the normal. The ripples fade with distance so far water reads as one
// calm mirror with a sparkling path under the sun, as in a photo.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;

uniform vec3 albedo : source_color = vec3(0.11, 0.29, 0.40);
uniform float wave = 1.0;
// the planet (scripts/planet.gd): the map's water stops at the edge of its flat circle, where
// the ocean takes over; the waves are the ocean's, and move with it while you're out at sea
uniform mat4 chart_xi = mat4(1.0);
uniform vec2 wave_off = vec2(0.0);
uniform vec3 cap = vec3(-2430.0, 1780.0, 7300.0);

varying vec3 wpos;
varying vec3 wup;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
// value noise that repeats every `per` cells (the ocean's, so the two match at the edge)
float vn(vec2 p, float per) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 i0 = mod(i, per), i1 = mod(i + 1.0, per);
	return mix(mix(h2(i0), h2(vec2(i1.x, i0.y)), f.x), mix(h2(vec2(i0.x, i1.y)), h2(i1), f.x), f.y);
}
float waves(vec2 p, float t) {
	float s = 0.0;
	s += vn(p * 0.06 + vec2(t * 0.02, t * 0.013), 600.0) * 0.5;
	s += vn(p * 0.17 + vec2(-t * 0.05, t * 0.04), 1700.0) * 0.28;
	s += vn(p * 0.45 + vec2(t * 0.09, -t * 0.07), 4500.0) * 0.15;
	s += vn(p * 1.3 + vec2(-t * 0.2, -t * 0.15), 13000.0) * 0.07;
	return s;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wup = normalize(mat3(MODEL_MATRIX) * vec3(0.0, 1.0, 0.0));     // tipped, seen from out at sea
}

void fragment() {
	vec3 tp = (chart_xi * vec4(wpos, 1.0)).xyz;
	if (length(tp.xz - cap.xy) > cap.z + 40.0) discard;     // (overlapping the ocean a little)
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float fade = (1.0 - smoothstep(30.0, 900.0, dist)) * wave;
	vec2 p = wpos.xz + wave_off;
	float e = 0.35;
	float h0 = waves(p, TIME);
	float hx = waves(p + vec2(e, 0.0), TIME);
	float hz = waves(p + vec2(0.0, e), TIME);
	vec3 n = normalize(wup + vec3(-(hx - h0) / e * 1.6 * fade, 0.0, -(hz - h0) / e * 1.6 * fade));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// deeper colour looking straight down, a hint of green-blue in the wave troughs
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = albedo * (0.45 + 0.3 * facing) * (0.92 + 0.16 * h0);
	ROUGHNESS = mix(0.02, 0.08, fade);
	METALLIC = 0.0;
	SPECULAR = 0.6;
}

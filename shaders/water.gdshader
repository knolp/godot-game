// Open water: the sea, lakes, rivers and fountains. Glossy, so the sky and the sun reflect in it
// (stronger at grazing angles, the Fresnel effect), with small waves made from a few octaves of
// moving noise bent into the normal. The ripples fade with distance so far water reads as one
// calm mirror with a sparkling path under the sun, as in a photo.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;

uniform vec3 albedo : source_color = vec3(0.11, 0.29, 0.40);
uniform float wave = 1.0;

varying vec3 wpos;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float waves(vec2 p, float t) {
	float s = 0.0;
	s += vn(p * 0.06 + vec2(t * 0.02, t * 0.013)) * 0.5;
	s += vn(p * 0.17 + vec2(-t * 0.05, t * 0.04)) * 0.28;
	s += vn(p * 0.45 + vec2(t * 0.09, -t * 0.07)) * 0.15;
	s += vn(p * 1.3 + vec2(-t * 0.2, -t * 0.15)) * 0.07;
	return s;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float fade = (1.0 - smoothstep(30.0, 900.0, dist)) * wave;
	vec2 p = wpos.xz;
	float e = 0.35;
	float h0 = waves(p, TIME);
	float hx = waves(p + vec2(e, 0.0), TIME);
	float hz = waves(p + vec2(0.0, e), TIME);
	vec3 n = normalize(vec3(-(hx - h0) / e * 1.6 * fade, 1.0, -(hz - h0) / e * 1.6 * fade));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// deeper colour looking straight down, a hint of green-blue in the wave troughs
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = albedo * (0.75 + 0.35 * facing) * (0.92 + 0.16 * h0);
	ROUGHNESS = mix(0.02, 0.08, fade);
	METALLIC = 0.0;
	SPECULAR = 0.6;
}

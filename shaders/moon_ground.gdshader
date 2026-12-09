// The Moon's ground (scripts/moon_land.gd): the vertex colour (mare, rims, ejecta) broken up by
// fine regolith grain and small pits, matt as dust.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

varying vec3 wp;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	float g = vn(p * 0.9) * 0.5 + vn(p * 3.7) * 0.3 + vn(p * 0.12) * 0.2;
	// little pits: dark centres in a sparse cell pattern
	vec2 c = floor(p * 0.25);
	vec2 o = vec2(h2(c), h2(c + 7.1));
	float d = length(fract(p * 0.25) - o);
	float pit = smoothstep(0.12, 0.05, d) * step(0.55, h2(c + 3.3));
	ALBEDO = COLOR.rgb * (0.78 + 0.35 * g) * (1.0 - 0.35 * pit);
	ROUGHNESS = 1.0;
}

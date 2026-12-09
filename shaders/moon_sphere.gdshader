// The Moon seen from afar (scripts/space.gd): grey highlands, darker maria, craters as rings with
// bright rims, all from the direction on the sphere; lit by the sun.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

varying vec3 op;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float craters(vec3 p) {
	vec3 c = floor(p);
	float best = 0.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 g = c + vec3(float(x), float(y), float(z));
		vec3 o = g + vec3(h3(g), h3(g + 1.7), h3(g + 3.1));
		float r = 0.25 + 0.4 * h3(g + 5.3);
		float d = length(p - o) / r;
		best += smoothstep(0.75, 1.0, d) * smoothstep(1.25, 1.0, d) * 0.6 - smoothstep(1.0, 0.0, d) * 0.15;
	}
	return best;
}

void vertex() { op = VERTEX; }

void fragment() {
	vec3 d = normalize(op);
	float mare = smoothstep(0.45, 0.65, n3(d * 2.5) * 0.6 + n3(d * 5.0) * 0.4);
	float v = mix(0.62, 0.38, mare) + craters(d * 7.0) * 0.25 + craters(d * 19.0) * 0.12 + n3(d * 40.0) * 0.06;
	ALBEDO = vec3(v, v * 0.98, v * 0.95);
	ROUGHNESS = 1.0;
}

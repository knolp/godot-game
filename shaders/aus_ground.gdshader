shader_type spatial;
// Australia's ground: the vertex colour, freckled with scrub. UV is the continent's (x, z) in metres;
// the vertex colour's alpha says how scrubby it is there (0 bare, 1 thick). Close up each scrub is
// a soft dark dot of its own (two sizes: bushes and saltbush); further off, where a dot would be
// smaller than a pixel, it fades to the dots' average darkening, so it never shimmers.

uniform vec3 scrub_col : source_color = vec3(0.22, 0.24, 0.13);

float h21(vec2 c, uint s) {
	uvec2 q = uvec2(ivec2(c) + ivec2(40000));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u ^ s * 2654435761u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	h ^= h >> 13u;
	return float(h & 0xffffu) / 65535.0;
}

float dots(vec2 p, float dens, uint s) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	vec2 o = vec2(h21(c, s + 1u), h21(c, s + 2u)) * 0.5 + 0.25;
	float r = 0.17 + 0.16 * h21(c, s + 3u);
	float on = step(h21(c, s), dens);
	float d = 1.0 - smoothstep(r * 0.55, r, length(f - o));
	// what a pixel's worth of them averages to
	float fw = length(fwidth(p));
	float avg = dens * 0.2;
	return mix(on * d, avg, smoothstep(0.2, 0.7, fw));
}

void fragment() {
	vec3 base = COLOR.rgb;
	float dens = COLOR.a;
	// close in, the real bushes stand on the ground; the freckles take over further out
	float k = smoothstep(35.0, 200.0, length(VERTEX));
	float c = (dots(UV / 6.0, dens, 11u) + dots(UV / 2.6, dens * 0.7, 29u) * 0.7) * k;
	vec3 sc = mix(base * vec3(0.4, 0.47, 0.33), scrub_col, 0.3);
	ALBEDO = mix(base, sc, clamp(c, 0.0, 0.85));
	ROUGHNESS = 0.96;
}

// Rocks and boulders from the model library: their own baked colour is a flat pale grey that
// glared white in the sun, so this darkens it to granite and breaks it up the way natural rock
// shaders do: triplanar noise from the three world planes (weighted by the normal, so nothing
// stretches), dark cracks, lichen on the faces that look up, moss low down.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 wpos;
varying vec3 wn;

float gh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float gvn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(gh(i), gh(i + vec2(1.0, 0.0)), f.x), mix(gh(i + vec2(0.0, 1.0)), gh(i + vec2(1.0, 1.0)), f.x), f.y);
}
float tri(vec3 p, vec3 bw, float sc, float o) {
	return gvn(p.zy * sc + o) * bw.x + gvn(p.xz * sc + o) * bw.y + gvn(p.xy * sc + o) * bw.z;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 bw = pow(abs(wn), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	float n0 = tri(wpos, bw, 0.6, 0.0);
	float n1 = tri(wpos, bw, 2.6, 5.0);
	float n2 = tri(wpos, bw, 9.0, 11.0);
	float crk = smoothstep(0.88, 0.97, 1.0 - abs(tri(wpos, bw, 1.3, 3.0) * 2.0 - 1.0));
	vec3 granite = mix(vec3(0.36, 0.34, 0.33), vec3(0.46, 0.41, 0.38), n0);
	vec3 c = granite * (COLOR.rgb / max(max(COLOR.r, COLOR.g), max(COLOR.b, 0.01))) * 0.9;
	c *= (0.8 + 0.3 * n1) * (0.9 + 0.2 * n2) * (1.0 - 0.45 * crk);
	float lichen = smoothstep(0.62, 0.8, tri(wpos, bw, 1.1, 9.0)) * smoothstep(0.0, 0.8, wn.y);
	c = mix(c, vec3(0.55, 0.56, 0.42), lichen * 0.3);
	float moss = smoothstep(0.4, 0.9, wn.y) * smoothstep(0.55, 0.75, n0);
	c = mix(c, vec3(0.18, 0.24, 0.1), moss * 0.35);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}

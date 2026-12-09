// The Earth seen from space (scripts/space.gd): a globe whose surface is the world's own map
// (pasted over about a third of it, between 60° W and 60° E, 70° N and 30° S) and ocean
// everywhere else, deep blue with a glint where the sun catches it, ice at the poles, and
// a slowly turning cover of cloud. Lit by the sun like anything else.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D map_tex : source_color, filter_linear_mipmap;
uniform vec4 win = vec4(-1.0472, 1.0472, 1.2217, -0.5236);   // lon0, lon1, lat top, lat bottom
uniform float clouds = 1.0;

varying vec3 op;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return n3(p) * 0.5 + n3(p * 2.03) * 0.25 + n3(p * 4.1) * 0.15 + n3(p * 8.3) * 0.1; }

void vertex() { op = VERTEX; }

void fragment() {
	vec3 d = normalize(op);
	float lat = asin(clamp(d.y, -1.0, 1.0));
	float lon = atan(d.x, -d.z);
	// the ocean, a little varied, deeper away from the map
	vec3 sea = mix(vec3(0.02, 0.09, 0.2), vec3(0.04, 0.16, 0.3), fbm(d * 6.0));
	vec3 col = sea;
	float rough = 0.25;
	float u = (lon - win.x) / (win.y - win.x);
	float v = (win.z - lat) / (win.z - win.w);
	if (u > 0.0 && u < 1.0 && v > 0.0 && v < 1.0) {
		vec3 m = texture(map_tex, vec2(u, v)).rgb;
		float water = step(m.b, 0.02) + smoothstep(0.05, 0.2, m.b - max(m.r, m.g));   // black (off-map) or blue
		float edge = smoothstep(0.0, 0.02, min(min(u, 1.0 - u), min(v, 1.0 - v)));
		col = mix(sea, m, (1.0 - clamp(water, 0.0, 1.0)) * edge);
		rough = mix(0.25, 0.9, (1.0 - clamp(water, 0.0, 1.0)) * edge);
	}
	// polar ice
	float ice = smoothstep(1.2, 1.3, abs(lat) + fbm(d * 9.0) * 0.12);
	col = mix(col, vec3(0.9, 0.93, 0.96), ice);
	// cloud
	vec3 cp = d * 3.0 + vec3(TIME * 0.004, 0.0, TIME * 0.002);
	float c = smoothstep(0.52, 0.78, fbm(cp + fbm(cp * 2.0) * 0.6)) * clouds;
	col = mix(col, vec3(0.95), c * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.9, c);
	SPECULAR = mix(0.6, 0.2, c);
}

// The planet's ocean (scripts/planet.gd), outside the map's own circle. Two meshes use it:
// the coarse whole planet (vertices already on the planet, true coordinates, moved into the chart
// by the node), and the fine disc round the camera ("lay"), whose flat vertices are laid here onto
// the true curved surface: out from the point under the camera over a sphere of the planet's
// curvature, then onto the planet's own shape (a flat circle on top, curving round radius R to a
// flat circle underneath). Looks like the map's water: glossy, Fresnel, small waves that fade
// with distance; turquoise over the islands' sand.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;

uniform vec3 albedo : source_color = vec3(0.11, 0.29, 0.40);
uniform bool lay = false;
uniform vec4 cap = vec4(-2430.0, 1780.0, 7300.0, 60000.0);     // C.x, C.y, D0, R
uniform mat4 chart_x;           // true -> chart
uniform mat4 chart_xi;          // chart -> true
uniform vec3 cam_ground;        // the surface under the camera (chart)
uniform vec3 cam_up;
uniform vec3 cam_east;
uniform vec2 wave_off;
uniform vec4 shallow[12];        // true centre xyz, radius

const float SEA = -1.6;

varying vec3 wpos;
varying vec3 tpos;
varying float rho_v;
varying vec3 wnorm;

// the nearest point of the planet's surface to p (true coordinates), its normal, its distance
// over the surface from the middle of the map
vec3 project(vec3 p, out vec3 n, out float rho) {
	vec2 h = p.xz - cap.xy;
	float r = length(h);
	vec2 dir = r > 0.001 ? h / r : vec2(1.0, 0.0);
	float D0 = cap.z;
	float R = cap.w;
	if (r <= D0) {
		if (p.y > SEA - R) { n = vec3(0.0, 1.0, 0.0); rho = r; return vec3(p.x, SEA, p.z); }
		n = vec3(0.0, -1.0, 0.0); rho = D0 + 3.14159265 * R + (D0 - r); return vec3(p.x, SEA - 2.0 * R, p.z);
	}
	float th = clamp(atan(r - D0, p.y - (SEA - R)), 0.0, 3.14159265);
	float rr = D0 + R * sin(th);
	n = vec3(dir.x * sin(th), cos(th), dir.y * sin(th));
	rho = D0 + R * th;
	return vec3(cap.x + dir.x * rr, SEA - R + R * cos(th), cap.y + dir.y * rr);
}

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
// value noise that repeats every `per` cells, so the waves can wrap round with wave_off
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
	vec3 n;
	float rho;
	if (lay) {
		float r = length(VERTEX.xz);
		vec3 zax = cross(cam_east, cam_up);
		vec3 T = r > 0.001 ? (cam_east * VERTEX.x + zax * VERTEX.z) / r : cam_east;
		float a = r / cap.w;
		float s2 = sin(a * 0.5);
		vec3 P = cam_ground + cam_up * (-2.0 * cap.w * s2 * s2) + T * (cap.w * sin(a));
		vec3 tp = (chart_xi * vec4(P, 1.0)).xyz;
		vec3 q = project(tp, n, rho);
		VERTEX = (chart_x * vec4(q - n * 0.06, 1.0)).xyz;     // a hair under the map's water where they overlap
		NORMAL = normalize(mat3(chart_x) * n);
		tpos = q;
	} else {
		tpos = VERTEX;
		project(VERTEX, n, rho);
	}
	rho_v = rho;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	// inside the map's circle the map's own water is drawn (the same test it uses, per pixel)
	if (length(tpos.xz - cap.xy) < cap.z && tpos.y > SEA - cap.w) discard;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(30.0, 900.0, dist);
	vec2 p = wpos.xz + wave_off;
	float e = 0.35;
	float h0 = waves(p, TIME);
	float hx = waves(p + vec2(e, 0.0), TIME);
	float hz = waves(p + vec2(0.0, e), TIME);
	vec3 n = normalize(wnorm + vec3(-(hx - h0) / e * 1.6 * fade, 0.0, -(hz - h0) / e * 1.6 * fade));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 col = albedo * (0.45 + 0.3 * facing) * (0.92 + 0.16 * h0);
	// turquoise over the islands' shallows
	for (int i = 0; i < 12; i++) {
		if (shallow[i].w <= 0.0) continue;
		float d = length(tpos - shallow[i].xyz);
		float k = 1.0 - smoothstep(shallow[i].w * 0.62, shallow[i].w, d);
		col = mix(col, vec3(0.09, 0.42, 0.44) * (0.7 + 0.3 * facing), k * k * 0.7);
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.02, 0.08, fade);
	METALLIC = 0.0;
	SPECULAR = 0.6;
}

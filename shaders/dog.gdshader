// Dogs on leads (scripts/people.gd): one blocky dog, its parts numbered in the vertex colour's red
// channel (0 body, 1-4 legs, 5 tail, 6 lead, 7 head, 8 ears and nose). INSTANCE_CUSTOM:
//   x  phase, y  coat (/ 8), w  the owner's walking speed (m/s)
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

const vec3 COATS[8] = vec3[8](vec3(0.06, 0.05, 0.045), vec3(0.55, 0.38, 0.2), vec3(0.85, 0.75, 0.55), vec3(0.35, 0.22, 0.12),
	vec3(0.75, 0.74, 0.7), vec3(0.2, 0.18, 0.17), vec3(0.62, 0.45, 0.25), vec3(0.4, 0.36, 0.32));
const vec3 LEADS[4] = vec3[4](vec3(0.7, 0.08, 0.06), vec3(0.08, 0.15, 0.4), vec3(0.05, 0.05, 0.05), vec3(0.1, 0.4, 0.2));

varying flat float part;
varying flat vec4 look;

vec3 rot_x(vec3 v, vec3 pivot, float a) {
	vec3 p = v - pivot;
	float c = cos(a), s = sin(a);
	return pivot + vec3(p.x, p.y * c - p.z * s, p.y * s + p.z * c);
}

void vertex() {
	part = floor(COLOR.r * 16.0 + 0.5);
	look = INSTANCE_CUSTOM;
	float t = TIME * (4.0 + min(look.w, 2.2) * 5.0) + look.x * 6.2832;
	// sled dogs (z = 1) run in harness, not on a lead
	if (part == 6.0 && look.z > 0.5) VERTEX = vec3(0.0);
	float sw = sin(t) * 0.5;
	// a trot: diagonal pairs of legs together
	if (part == 1.0 || part == 4.0) VERTEX = rot_x(VERTEX, vec3(0.0, 0.28, VERTEX.z > 0.0 ? 0.18 : -0.22), sw);
	if (part == 2.0 || part == 3.0) VERTEX = rot_x(VERTEX, vec3(0.0, 0.28, VERTEX.z > 0.0 ? 0.18 : -0.22), -sw);
	if (part == 5.0) {
		// the tail wags
		vec3 q = VERTEX - vec3(0.0, 0.42, -0.28);
		float a = sin(TIME * 11.0 + look.x * 20.0) * 0.6;
		VERTEX = vec3(0.0, 0.42, -0.28) + vec3(q.x * cos(a) + q.z * sin(a), q.y + 0.4 * max(0.0, -q.z), -q.x * sin(a) + q.z * cos(a));
	}
	if (part == 7.0 || part == 8.0 || part == 0.0) VERTEX.y += abs(cos(t)) * 0.02;
}

void fragment() {
	int coat = int(floor(look.y * 8.0)) % 8;
	vec3 c = COATS[coat];
	if (part == 8.0) c *= 0.55;
	if (part == 6.0) c = LEADS[int(look.x * 37.0) % 4];
	ALBEDO = c;
	ROUGHNESS = part == 6.0 ? 0.6 : 0.95;
	SPECULAR = 0.15;
}

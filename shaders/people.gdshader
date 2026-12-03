// Pedestrians and cyclists (scripts/people.gd): one blocky person mesh, its parts numbered in the
// vertex colour's red channel, animated here: legs and arms swing from the hip and shoulder as
// they walk, or pedal when riding a bike. INSTANCE_CUSTOM carries each person's look:
//   x  phase of the stride (0..1)
//   y  shirt colour + 16 * trousers colour (/ 256)
//   z  skin + 8 * hair colour (/ 64); in winter the hair is a knitted hat
//   w  stride speed (walking), or 9 for riding a bike
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

const vec3 SHIRTS[16] = vec3[16](vec3(0.08, 0.12, 0.25), vec3(0.6, 0.08, 0.06), vec3(0.75, 0.73, 0.68), vec3(0.05, 0.05, 0.05),
	vec3(0.12, 0.3, 0.16), vec3(0.75, 0.55, 0.1), vec3(0.32, 0.2, 0.42), vec3(0.18, 0.4, 0.6),
	vec3(0.5, 0.5, 0.5), vec3(0.62, 0.3, 0.38), vec3(0.3, 0.22, 0.14), vec3(0.85, 0.85, 0.82),
	vec3(0.1, 0.35, 0.35), vec3(0.7, 0.35, 0.12), vec3(0.2, 0.2, 0.24), vec3(0.45, 0.55, 0.25));
const vec3 TROUSERS[8] = vec3[8](vec3(0.08, 0.1, 0.18), vec3(0.04, 0.04, 0.05), vec3(0.25, 0.25, 0.27), vec3(0.32, 0.26, 0.18),
	vec3(0.1, 0.16, 0.3), vec3(0.45, 0.4, 0.3), vec3(0.15, 0.1, 0.08), vec3(0.2, 0.25, 0.2));
const vec3 SKIN[6] = vec3[6](vec3(0.85, 0.62, 0.5), vec3(0.78, 0.55, 0.42), vec3(0.9, 0.7, 0.6), vec3(0.55, 0.36, 0.24),
	vec3(0.36, 0.22, 0.14), vec3(0.7, 0.5, 0.36));
const vec3 HAIR[8] = vec3[8](vec3(0.85, 0.72, 0.42), vec3(0.3, 0.2, 0.1), vec3(0.08, 0.06, 0.05), vec3(0.6, 0.35, 0.15),
	vec3(0.7, 0.68, 0.65), vec3(0.65, 0.55, 0.35), vec3(0.12, 0.1, 0.09), vec3(0.45, 0.3, 0.2));
const vec3 HATS[8] = vec3[8](vec3(0.6, 0.08, 0.06), vec3(0.08, 0.12, 0.25), vec3(0.85, 0.85, 0.82), vec3(0.12, 0.3, 0.16),
	vec3(0.05, 0.05, 0.05), vec3(0.75, 0.55, 0.1), vec3(0.4, 0.4, 0.42), vec3(0.32, 0.2, 0.42));

uniform float winter = 0.0;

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
	bool bike = look.w > 8.0;
	float t = TIME * (bike ? 6.0 : look.w) + look.x * 6.2832;
	float sw = sin(t);
	vec3 hip = vec3(0.0, 0.9, 0.0);
	vec3 sho = vec3(0.0, 1.42, 0.0);
	if (bike) {
		// sitting: thighs forward, shins pedalling; arms reaching for the handlebars
		if (part == 3.0 || part == 7.0) VERTEX = rot_x(VERTEX, hip, -1.25 + 0.45 * sw);
		if (part == 4.0 || part == 8.0) VERTEX = rot_x(VERTEX, hip, -1.25 - 0.45 * sw);
		if (part == 5.0 || part == 6.0 || part == 9.0 || part == 10.0) VERTEX = rot_x(VERTEX, sho, -0.9);
	} else {
		if (part == 3.0 || part == 7.0) VERTEX = rot_x(VERTEX, hip, 0.45 * sw);
		if (part == 4.0 || part == 8.0) VERTEX = rot_x(VERTEX, hip, -0.45 * sw);
		if (part == 5.0 || part == 9.0) VERTEX = rot_x(VERTEX, sho, -0.38 * sw);
		if (part == 6.0 || part == 10.0) VERTEX = rot_x(VERTEX, sho, 0.38 * sw);
		VERTEX.y += abs(cos(t)) * 0.035;
	}
}

void fragment() {
	int shirt = int(mod(floor(look.y * 256.0 + 0.5), 16.0));
	int trou = int(floor(look.y * 16.0 + 0.01)) % 8;
	int skin = int(mod(floor(look.z * 64.0 + 0.5), 8.0)) % 6;
	int hair = int(floor(look.z * 8.0 + 0.01)) % 8;
	vec3 c = SHIRTS[shirt];
	if (part == 1.0 || part == 9.0 || part == 10.0) c = SKIN[skin];
	if (part == 2.0) c = winter > 0.5 ? HATS[hair] : HAIR[hair];
	if (part == 3.0 || part == 4.0) c = TROUSERS[trou];
	if (part == 7.0 || part == 8.0) c = vec3(0.06, 0.05, 0.05);
	if (part == 9.0 || part == 10.0) c = winter > 0.5 ? vec3(0.08, 0.08, 0.09) : c;     // gloves
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}

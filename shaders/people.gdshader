// Pedestrians and cyclists (scripts/people.gd): one blocky person mesh, its parts numbered in the
// vertex colour's red channel, animated here: legs and arms swing from the hip and shoulder as
// they walk, or pedal when riding a bike. INSTANCE_CUSTOM carries each person's look:
//   x  phase of the stride (0..1)
//   y  shirt colour + 16 * trousers colour (/ 256), + 0.5 when the right hand holds a dog's lead
//   z  skin + 8 * hair colour (/ 64); in winter the hair is a knitted hat
//   w  stride speed when walking (above 9.5 they are jogging), or a pose:
//      -1 riding a bike, -2 sitting, -3 standing about, -4 sitting at a table (forearms on it),
//      -5 skiing (kick and glide, hands on the poles), -6 standing holding a handlebar (musher)
// Parts: 0 torso, 1 head and neck, 2 hair, 3/4 thighs, 11/12 shins, 7/8 shoes, 5/6 arms, 9/10 hands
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
	float mode = look.w;
	vec3 hip = vec3(0.0, 0.9, 0.0);
	vec3 knee = vec3(0.0, 0.5, 0.0);
	vec3 sho = vec3(0.0, 1.42, 0.0);
	bool left_leg = part == 3.0 || part == 11.0 || part == 7.0;
	bool right_leg = part == 4.0 || part == 12.0 || part == 8.0;
	bool shin = part == 11.0 || part == 12.0 || part == 7.0 || part == 8.0;
	bool left_arm = part == 5.0 || part == 9.0;
	bool right_arm = part == 6.0 || part == 10.0;
	if (mode < -0.5) {
		float t = TIME + look.x * 6.2832;
		int pose = int(round(-mode));
		if (pose == 5) {
			float k = sin(TIME * 3.2 + look.x * 6.2832);
			float th = left_leg ? 0.35 * k : -0.35 * k;
			if (shin) VERTEX = rot_x(VERTEX, knee, 0.25);
			if (left_leg || right_leg) VERTEX = rot_x(VERTEX, hip, th - 0.12);
			// the hands stay on the pole grips (the poles are drawn with the skis, so they must)
			if (left_arm || right_arm) VERTEX = rot_x(VERTEX, sho, -0.35);
			VERTEX = rot_x(VERTEX, vec3(0.0), 0.15);
			VERTEX.y += 0.03;
		} else if (pose == 6) {
			// on the sled's runners, both hands on the handlebar, knees soft, bobbing with the ride
			if (left_arm || right_arm) VERTEX = rot_x(VERTEX, sho, -0.9);
			if (shin) VERTEX = rot_x(VERTEX, knee, 0.25);
			if (left_leg || right_leg) VERTEX = rot_x(VERTEX, hip, -0.12);
			VERTEX = rot_x(VERTEX, vec3(0.0), 0.12);
			VERTEX.y += 0.015 * sin(TIME * 7.0 + look.x * 6.2832);
		} else if (pose == 1) {
			// riding: thighs forward, shins pedalling round; arms reaching for the handlebars
			float sw = sin(TIME * 6.0 + look.x * 6.2832);
			float th = left_leg ? -1.25 + 0.45 * sw : -1.25 - 0.45 * sw;
			float kn = left_leg ? 1.1 - 0.5 * sw : 1.1 + 0.5 * sw;
			if (shin) VERTEX = rot_x(VERTEX, knee, kn);
			if (left_leg || right_leg) VERTEX = rot_x(VERTEX, hip, th);
			if (left_arm || right_arm) VERTEX = rot_x(VERTEX, sho, -0.9);
		} else if (pose == 2 || pose == 4) {
			// sitting: knees bent square, the body lowered onto the seat
			bool table = pose == 4;
			float swing = shin ? 0.12 * sin(t * 1.3 + (left_leg ? 0.0 : 2.0)) * step(0.5, fract(look.x * 7.0)) : 0.0;
			if (shin) VERTEX = rot_x(VERTEX, knee, 1.5 + swing);
			if (left_leg || right_leg) VERTEX = rot_x(VERTEX, hip, -1.5);
			// hands in the lap, or forearms on the table; a little gesture now and then
			float talk = 0.15 * max(0.0, sin(t * 0.7)) * step(0.5, fract(look.x * 3.0));
			if (left_arm) VERTEX = rot_x(VERTEX, sho, table ? -1.1 - talk : -0.45);
			if (right_arm) VERTEX = rot_x(VERTEX, sho, table ? -1.0 : -0.45 - talk);
			if (part == 1.0 || part == 2.0) VERTEX = rot_x(VERTEX, vec3(0.0, 1.48, 0.0), 0.08 * sin(t * 0.4));
			VERTEX.y -= 0.42;
		} else {
			// standing about: weight on one foot, a slow sway, looking round
			float sway = sin(t * 0.5);
			if (left_arm) VERTEX = rot_x(VERTEX, sho, -0.05 + 0.04 * sway);
			if (right_arm) VERTEX = rot_x(VERTEX, sho, -0.05 - 0.04 * sway);
			if (part == 1.0 || part == 2.0) {
				vec3 q = VERTEX - vec3(0.0, 1.48, 0.0);
				float a = 0.35 * sin(t * 0.23);
				VERTEX = vec3(0.0, 1.48, 0.0) + vec3(q.x * cos(a) + q.z * sin(a), q.y, -q.x * sin(a) + q.z * cos(a));
			}
			VERTEX.x += 0.015 * sway * VERTEX.y;
		}
	} else {
		bool jog = mode > 9.5;
		float t = TIME * (jog ? mode * 0.75 : mode) + look.x * 6.2832;
		float sw = sin(t);
		float amp = jog ? 0.75 : 0.45;
		float th = left_leg ? amp * sw : -amp * sw;
		// the knee bends as the leg swings through
		float ph = left_leg ? cos(t) : -cos(t);
		float kn = (jog ? 0.9 : 0.35) * max(0.0, ph);
		if (shin) VERTEX = rot_x(VERTEX, knee, kn);
		if (left_leg || right_leg) VERTEX = rot_x(VERTEX, hip, th);
		float ab = jog ? -0.7 : 0.0;
		float aa = jog ? 0.55 : 0.38;
		bool lead = look.y > 0.5;
		if (left_arm) VERTEX = rot_x(VERTEX, sho, ab - aa * sw);
		// holding a lead: the right hand stays put, a little forward, where the lead is tied
		if (right_arm) VERTEX = rot_x(VERTEX, sho, lead ? -0.35 : ab + aa * sw);
		if (jog) VERTEX = rot_x(VERTEX, vec3(0.0), 0.08);
		VERTEX.y += abs(cos(t)) * (jog ? 0.08 : 0.035);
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
	if (part == 3.0 || part == 4.0 || part == 11.0 || part == 12.0) c = TROUSERS[trou];
	if (part == 7.0 || part == 8.0) c = vec3(0.06, 0.05, 0.05);
	if (part == 9.0 || part == 10.0) c = winter > 0.5 ? vec3(0.08, 0.08, 0.09) : c;     // gloves
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}

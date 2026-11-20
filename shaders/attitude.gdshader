// Attitude indicator ball: sky and ground split by the horizon, with a pitch ladder.
// pitch > 0 is nose down, roll > 0 is a right bank (the horizon tilts the other way).
shader_type spatial;
render_mode unshaded, cull_back;

uniform float pitch = 0.0;
uniform float roll = 0.0;
uniform float power = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r = length(p);
	if (r > 1.0) discard;
	float c = cos(roll), s = sin(roll);
	vec2 q = vec2(c * p.x + s * p.y, -s * p.x + c * p.y);
	float hy = q.y - pitch * 2.2;
	vec3 col = hy > 0.0 ? vec3(0.13, 0.43, 0.8) : vec3(0.42, 0.26, 0.12);
	col = mix(vec3(1.0), col, smoothstep(0.006, 0.022, abs(hy)));
	for (int k = -4; k <= 4; k++) {
		if (k == 0) continue;
		float ly = hy - float(k) * 0.192;
		float w = (abs(k) % 2 == 0) ? 0.26 : 0.13;
		if (abs(ly) < 0.011 && abs(q.x) < w) col = vec3(1.0);
	}
	// bank scale on the bezel: marks every 10 / 30 degrees across the top
	float a = atan(p.x, p.y);
	if (r > 0.86) {
		col = vec3(0.07);
		float deg = degrees(a);
		float m = mod(deg + 90.0, 30.0);
		if (abs(deg) < 62.0 && (m < 1.4 || m > 28.6) && r < 0.97) col = vec3(0.95);
		if (abs(deg) < 32.0 && mod(deg + 90.0, 10.0) < 0.9 && r < 0.93) col = vec3(0.95);
	}
	ALBEDO = col * mix(0.15, 1.0, power);
}

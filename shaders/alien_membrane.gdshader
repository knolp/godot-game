// The near-invisible film over the alien craft's window (scripts/alien_cockpit.gd): a soap-bubble
// shimmer at its edges, clear where you look straight through.
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform float power = 1.0;

varying vec3 lp;

vec3 rainbow(float t) { return 0.5 + 0.5 * cos(6.2832 * (t + vec3(0.0, 0.33, 0.67))); }

void vertex() { lp = VERTEX; }

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float n = sin(lp.x * 3.1 + TIME * 0.4) * sin(lp.y * 2.7 - TIME * 0.3) * 0.5 + 0.5;
	ALBEDO = rainbow(fres * 1.5 + TIME * 0.05 + n * 0.6);
	ALPHA = fres * 0.35 * power + 0.02;
	EMISSION = ALBEDO * fres * 0.4 * power;
	ROUGHNESS = 0.05;
}

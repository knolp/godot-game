shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;
// The northern lights: a tall curtain hung in the sky over Iceland. Green at its foot fading up
// into violet, rays running along it and drifting, the whole curtain breathing. `night` (0..1)
// fades it in after dusk.
uniform float t = 0.0;
uniform float night = 0.0;

float hash(float n) { return fract(sin(n) * 43758.5453); }
float noise(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(i), hash(i + 1.0), f);
}

void fragment() {
	float x = UV.x * 60.0;
	// rays: thin vertical streaks drifting along the curtain
	float rays = noise(x * 3.0 + t * 0.6) * 0.6 + noise(x * 9.0 - t * 1.3) * 0.4;
	rays = pow(rays, 2.2) * 1.6;
	// the curtain's brightness along it, slowly moving folds
	float fold = 0.35 + 0.65 * noise(x * 0.35 + t * 0.12);
	float pulse = 0.75 + 0.25 * sin(t * 0.7 + UV.x * 18.0);
	// the foot is sharp and bright, the top fades out
	float y = UV.y;
	float foot = smoothstep(0.0, 0.06, y);
	float top = 1.0 - smoothstep(0.25, 1.0, y);
	vec3 green = vec3(0.18, 1.0, 0.45);
	vec3 violet = vec3(0.55, 0.2, 0.85);
	vec3 c = mix(green, violet, smoothstep(0.35, 0.95, y));
	float a = foot * top * fold * pulse * (0.35 + rays) * night;
	float ends = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x);
	ALBEDO = c * a * ends * 0.9;
}

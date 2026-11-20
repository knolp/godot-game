shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// A waterfall ribbon: streaks of white water racing down, ragged at the edges.
uniform float t = 0.0;
uniform float light = 1.0;

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	float col = floor(UV.x * 12.0);
	float speed = 1.4 + hash(col) * 0.8;
	float v = UV.y * 9.0 - t * speed + hash(col * 7.1) * 4.0;
	float streak = smoothstep(0.15, 0.85, fract(v)) * smoothstep(1.0, 0.85, fract(v));
	float edge = smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
	vec3 c = mix(vec3(0.78, 0.86, 0.9), vec3(1.0), streak);
	ALBEDO = c * light;
	ALPHA = (0.55 + 0.4 * streak) * edge;
}

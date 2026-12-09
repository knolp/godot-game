// The thin blue rim of the Earth's air seen from space (scripts/space.gd): a shell a little
// bigger than the globe, glowing at its edge, brighter on the day side.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;

uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
varying vec3 wn;

void vertex() { wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float day = smoothstep(-0.3, 0.4, dot(wn, normalize(sun_dir)));
	ALBEDO = vec3(0.3, 0.55, 1.0) * rim * (0.15 + 1.2 * day);
}

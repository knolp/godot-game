// What it does to your eyes in there (scripts/alien_cockpit.gd): a quad held just in front of
// the camera while you sit in the alien craft, bending what you see. Always a slow swimming warp
// and a breath of colour fringes at the edges; in warp, the view tunnels: everything streaks out
// from the middle, the colours split apart and the edges go violet.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float warp = 0.0;       // 0..1 the warp drive
uniform float power = 1.0;

void vertex() {
	// fill the whole view, wherever the quad is
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r = length(c);
	// a gentle swimming of the whole view
	vec2 swim = vec2(sin(uv.y * 9.0 + TIME * 0.8), cos(uv.x * 7.0 + TIME * 0.6)) * 0.0025 * power;
	// warp: pull towards the middle, more at the edges, with radial streaking
	vec2 dir = c / max(r, 1e-4);
	float pull = warp * r * r * 0.35;
	vec2 base = uv + swim - dir * pull;
	float split = (0.002 + 0.012 * warp) * r * 2.0 * power;
	vec3 col;
	col.r = texture(screen, base + dir * split).r;
	col.g = texture(screen, base).g;
	col.b = texture(screen, base - dir * split).b;
	if (warp > 0.01) {
		vec3 streak = vec3(0.0);
		for (int i = 1; i <= 6; i++) {
			streak += texture(screen, base - dir * float(i) * 0.012 * warp * r).rgb;
		}
		col = mix(col, streak / 6.0, 0.6 * warp);
		col += vec3(0.5, 0.2, 1.0) * smoothstep(0.35, 0.75, r) * warp * 0.6;
	}
	// a faint teal breath at the rim of sight
	col += vec3(0.1, 0.5, 0.45) * smoothstep(0.45, 0.85, r) * (0.06 + 0.04 * sin(TIME * 1.3)) * power;
	ALBEDO = col;
	ALPHA = 1.0;
}

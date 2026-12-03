// Shop signs from the painted atlas (tools/signs/make_signs.py). Letters-only signs are cut out;
// the vertex colour's alpha says how strongly a sign is lit at night (backlit boxes, neon).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float night = 0.0;

void fragment() {
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.55;
	EMISSION = t.rgb * night * COLOR.a * 1.6;
}

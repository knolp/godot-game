// Wild flowers (scripts/meadow.gd): crossed alpha-cutout cards with a painted sprite. The blooms
// are painted near-white and take the clump's colour (INSTANCE_CUSTOM: lupins purple, pink or
// white; cow parsley white; buttercups yellow); leaves and stems keep their green. The stems
// sway in the wind, more the higher up, each clump on its own beat.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;

varying vec3 tint;

void vertex() {
	tint = INSTANCE_CUSTOM.rgb;
	vec3 wp = MODEL_MATRIX[3].xyz;
	float ph = wp.x * 0.37 + wp.z * 0.23;
	float h = max(VERTEX.y, 0.0);
	float sway = sin(TIME * 1.7 + ph) * 0.6 + sin(TIME * 3.1 + ph * 1.7) * 0.25;
	VERTEX.x += sway * h * h * 0.08;
	VERTEX.z += cos(TIME * 1.3 + ph) * h * h * 0.045;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	// grey-white pixels are bloom: tint them; saturated green ones are leaf and stem
	float sat = max(t.r, max(t.g, t.b)) - min(t.r, min(t.g, t.b));
	float bloom = 1.0 - smoothstep(0.08, 0.2, sat);
	vec3 c = mix(t.rgb, t.rgb * tint * 1.15, bloom);
	ALBEDO = c;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = mix(vec3(0.08, 0.12, 0.04), c * 0.4, bloom);
	// a touch of darkening low down, where the clump shades itself
	ALBEDO *= mix(0.6, 1.0, smoothstep(0.0, 0.6, 1.0 - UV.y));
}

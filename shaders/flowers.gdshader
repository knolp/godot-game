// Wild flowers (scripts/meadow.gd): lupins, cow parsley, buttercups. Vertex colour is the green of
// the stem and leaves; where its alpha is 0 the bloom takes the instance colour. The stems sway
// in the wind, more the higher up, each clump on its own beat.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

varying vec3 tint;
varying float bloom;

void vertex() {
	bloom = 1.0 - COLOR.a;
	tint = bloom > 0.5 ? INSTANCE_CUSTOM.rgb : COLOR.rgb;
	vec3 wp = MODEL_MATRIX[3].xyz;
	float ph = wp.x * 0.37 + wp.z * 0.23;
	float h = max(VERTEX.y, 0.0);
	float sway = sin(TIME * 1.7 + ph) * 0.6 + sin(TIME * 3.1 + ph * 1.7) * 0.25;
	VERTEX.x += sway * h * h * 0.09;
	VERTEX.z += cos(TIME * 1.3 + ph) * h * h * 0.05;
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.85;
	SPECULAR = bloom > 0.5 ? 0.3 : 0.15;
	// a little light through the petals
	BACKLIGHT = bloom > 0.5 ? tint * 0.35 : vec3(0.05, 0.08, 0.02);
}

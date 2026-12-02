// Grass and meadow tufts round the camera (scripts/grass.gd): cards from the foliage atlas,
// tinted to the ground they stand on, lit like the ground (normals mostly up), swaying, and
// sinking into the ground toward the edge of the patch so it has no visible border.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float radius = 60.0;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	float d = length(org.xz - CAMERA_POSITION_WORLD.xz);
	float k = 1.0 - smoothstep(radius * 0.55, radius * 0.95, d);
	float top = UV2.x;
	float ph = org.x * 0.37 + org.z * 0.23;
	VERTEX.x += (sin(TIME * 1.8 + ph) * 0.06 + sin(TIME * 0.6 + ph * 0.3) * 0.05) * top;
	VERTEX.z += sin(TIME * 1.4 + ph * 1.7) * 0.05 * top;
	VERTEX *= k;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.75));
}

void fragment() {
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	BACKLIGHT = t.rgb * COLOR.rgb * 0.35;
}

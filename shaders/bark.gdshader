// Tree trunks and limbs: the bark atlas (columns: spruce, pine, birch, oak), shaded by the
// vertex colour's brightness (the instance tint is meant for the leaves, so it is left out).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float lod_dist = 170.0;
uniform vec3 view_pos;

void vertex() {
	// trunks belong to the detailed trees only (see foliage.gdshader)
	if (length(MODEL_MATRIX[3].xz - view_pos.xz) > lod_dist) VERTEX = vec3(0.0);
}

void fragment() {
	vec3 b = texture(bark, UV).rgb;
	// Scots pine: grey-brown plates low down, the thin orange bark only up in the crown
	if (UV.x > 0.25 && UV.x < 0.5) b = mix(b * vec3(0.72, 0.68, 0.66), b, smoothstep(2.2, 3.4, UV.y));
	ALBEDO = b * (COLOR.r * 0.3 + COLOR.g * 0.59 + COLOR.b * 0.11);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}

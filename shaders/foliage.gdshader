// Leaf and needle cards cut out of the painted foliage atlas. The vertex colour carries the
// tree's own shading (darker inside the crown) times the instance tint; UV2.x says how freely a
// vertex sways in the wind (0 at the trunk). Light coming through the leaves from behind gives
// the yellow-green glow of a backlit birch.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float wind = 1.0;
// per-tree level of detail: the detailed tree (lod 0) within lod_dist of the player's camera, the
// few-card one (lod 1) beyond. view_pos is set from the game each frame (in the shadow pass the
// built-in camera is the sun's), and a tree out of its range collapses to nothing. lod 2 is the
// shadow stand-in (the few-card tree, casting the shadows of all the trees near by), never culled.
uniform int lod = 0;
uniform float lod_dist = 170.0;
uniform vec3 view_pos;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	float vd = length(org.xz - view_pos.xz);
	if (lod < 2 && ((lod == 0) == (vd > lod_dist))) VERTEX = vec3(0.0);
	float ph = org.x * 0.21 + org.z * 0.17;
	float w = UV2.x * wind;
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + org.x * 0.01);
	VERTEX.x += sin(TIME * 1.4 + ph + VERTEX.y * 0.15) * 0.07 * w * gust;
	VERTEX.z += sin(TIME * 1.1 + ph * 1.3 + VERTEX.y * 0.12) * 0.05 * w * gust;
	VERTEX.y += sin(TIME * 2.3 + ph + VERTEX.x * 0.8) * 0.02 * w;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	float dist = length(VERTEX);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	// further away the mip levels blur the cut-outs; lower the cut so the crowns stay full
	ALPHA_SCISSOR_THRESHOLD = mix(0.5, 0.22, smoothstep(15.0, 220.0, dist));
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	BACKLIGHT = t.rgb * COLOR.rgb * 0.55;
}

// Ground, walls and street furniture. Vertex colour carries the tint; an optional texture adds
// windows or shopfronts, and a world-space pattern breaks up flat colour (wear on the ground,
// grime gathering low on walls), as in the browser version.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D emis_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform float emis_energy = 0.0;
uniform int grime_mode = 0; // 0 ground wear, 1 wall grime, 2 none
uniform float roughness = 0.92;

varying vec3 wpos;

float gh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float gvn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(gh(i), gh(i + vec2(1.0, 0.0)), f.x), mix(gh(i + vec2(0.0, 1.0)), gh(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = COLOR.rgb * texture(albedo_tex, UV).rgb;
	if (grime_mode == 0) {
		vec2 q = wpos.xz + wpos.y * vec2(0.73, 1.31);
		float n = gvn(q * 0.09) * 0.5 + gvn(q * 0.7) * 0.32 + gvn(q * 3.1) * 0.18;
		c *= 0.9 + 0.2 * n + (gh(floor(q * 11.0)) - 0.5) * 0.045;
		// grey ground (tarmac, gravel, stone): patched, stained and gritty, not one flat grey
		float grey = 1.0 - smoothstep(0.03, 0.1, max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)));
		float patch = smoothstep(0.55, 0.75, gvn(q * 0.05 + 7.0));
		float stain = gvn(q * 0.35 + 3.0) * gvn(q * 0.11);
		float grit = gh(floor(q * 40.0)) - 0.5;
		c *= mix(1.0, (1.0 - patch * 0.18) * (0.88 + 0.3 * stain) * (1.0 + grit * 0.18), grey);
	} else if (grime_mode == 1) {
		float h = wpos.x + wpos.z;
		float gb = smoothstep(0.2, 6.0, wpos.y);
		float st = gvn(vec2(h * 0.8, wpos.y * 0.035)) * gvn(vec2(h * 0.17, wpos.y * 0.1 + 3.0));
		float bg = gvn(vec2(h * 0.025, wpos.y * 0.04 + 7.0));
		c *= (0.86 + 0.14 * gb) * (1.0 - 0.16 * st) * (0.93 + 0.14 * bg);
	}
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
	if (grime_mode == 0) {
		// dry tarmac and stone hardly mirror the sky (it made the roads look blue)
		float g0 = 1.0 - smoothstep(0.03, 0.1, max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)));
		ROUGHNESS = mix(roughness, 1.0, g0);
		SPECULAR = mix(0.25, 0.08, g0);
	}
	EMISSION = texture(emis_tex, UV).rgb * emis_energy;
}

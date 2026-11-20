// Windows and small lamps in the countryside: vertex colour is the daytime look,
// vertex alpha says whether this window has a light on behind it at night.
shader_type spatial;
render_mode diffuse_lambert;

uniform float night = 0.0;
uniform vec3 glow : source_color = vec3(1.0, 0.78, 0.48);

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.25;
	EMISSION = glow * COLOR.a * night * 1.6;
}

// One digit of the alien numerals (scripts/alien_cockpit.gd): a quad showing glyph `digit` from the
// atlas (ten glyphs in a row, drawn by AlienCockpit.glyph_atlas), floating and glowing.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform sampler2D atlas : filter_linear;
uniform int digit = 0;
uniform vec3 colour : source_color = vec3(0.4, 1.0, 0.85);
uniform float flicker = 0.0;

void fragment() {
	vec2 uv = vec2((float(digit) + UV.x) / 10.0, UV.y);
	float a = texture(atlas, uv).r;
	float f = 0.85 + 0.15 * sin(TIME * 13.0 + float(digit) * 2.0) * flicker;
	ALBEDO = colour * a * f * 1.6;
}

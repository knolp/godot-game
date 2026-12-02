// A light camera look over the 3D view: a soft vignette, a little local contrast (sharpening),
// and a touch of warmth in the highlights, as in a photo straight out of a good camera.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float vignette = 0.28;
uniform float sharpen = 0.35;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 c = texture(screen, SCREEN_UV).rgb;
	vec3 blur = (texture(screen, SCREEN_UV + vec2(px.x, 0)).rgb + texture(screen, SCREEN_UV - vec2(px.x, 0)).rgb
		+ texture(screen, SCREEN_UV + vec2(0, px.y)).rgb + texture(screen, SCREEN_UV - vec2(0, px.y)).rgb) * 0.25;
	c += (c - blur) * sharpen;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, c * vec3(1.03, 1.0, 0.95), smoothstep(0.5, 1.0, l) * 0.6);
	vec2 d = SCREEN_UV - 0.5;
	c *= 1.0 - vignette * smoothstep(0.25, 0.85, dot(d, d) * 2.2);
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}

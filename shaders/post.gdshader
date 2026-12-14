// The camera look over the 3D view, in four flavours (Settings: Look):
//  0 Classic: a soft vignette, a little sharpening, a touch of warmth in the highlights.
//  1 Film: a filmic S-curve, teal shadows and warm highlights, a little colour fringing toward
//    the corners, fine moving grain, a deeper vignette. Like a frame from a film camera.
//  2 Ink: the edges inked in (from the picture's own colour edges), the colours a little flattened
//    and laid on textured paper: an illustrated look that makes the blockiness a style.
//  3 Nordic: muted, cool, the blacks lifted into grey-blue, soft contrast and a bit of grain: the
//    grey northern light of a Scandinavian crime drama.
//  4 Painted: a Kuwahara filter that turns flat faces into brushwork (the dearest: 36 reads a pixel).
// All of it is a handful of texture reads per pixel: cheap.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform int look = 0;
uniform float vignette = 0.28;
uniform float sharpen = 0.35;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

vec3 sat(vec3 c, float s) { return mix(vec3(luma(c)), c, s); }

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV;
	vec3 c = texture(screen, uv).rgb;
	vec3 n0 = texture(screen, uv + vec2(px.x, 0)).rgb;
	vec3 n1 = texture(screen, uv - vec2(px.x, 0)).rgb;
	vec3 n2 = texture(screen, uv + vec2(0, px.y)).rgb;
	vec3 n3 = texture(screen, uv - vec2(0, px.y)).rgb;
	vec3 blur = (n0 + n1 + n2 + n3) * 0.25;
	vec2 d = uv - 0.5;
	float r2 = dot(d, d);
	float grain = hash(floor(FRAGCOORD.xy) + fract(TIME * 7.13) * 97.0) - 0.5;
	if (look == 0) {
		c += (c - blur) * sharpen;
		float l = luma(c);
		c = mix(c, c * vec3(1.03, 1.0, 0.95), smoothstep(0.5, 1.0, l) * 0.6);
		c *= 1.0 - vignette * smoothstep(0.25, 0.85, r2 * 2.2);
	} else if (look == 1) {
		// a touch of colour fringing toward the corners, as old lenses do
		vec2 ca = d * r2 * 0.012;
		c.r = texture(screen, uv + ca).r;
		c.b = texture(screen, uv - ca).b;
		c += (c - blur) * 0.25;
		// a filmic S-curve, gently
		c = clamp(c, 0.0, 1.0);
		c = mix(c, c * c * (3.0 - 2.0 * c), 0.55);
		float l = luma(c);
		// teal in the shadows, warm in the highlights
		c += mix(vec3(-0.02, 0.01, 0.035), vec3(0.035, 0.012, -0.03), smoothstep(0.15, 0.75, l));
		c = sat(c, 0.9);
		c += grain * 0.045;
		c *= 1.0 - 0.42 * smoothstep(0.18, 0.9, r2 * 2.2);
	} else if (look == 2) {
		// ink: a Sobel on the brightness and the colour, drawn as soft dark lines
		vec3 q0 = texture(screen, uv + vec2(-px.x, -px.y)).rgb;
		vec3 q1 = texture(screen, uv + vec2(px.x, -px.y)).rgb;
		vec3 q2 = texture(screen, uv + vec2(-px.x, px.y)).rgb;
		vec3 q3 = texture(screen, uv + vec2(px.x, px.y)).rgb;
		vec3 gx = (q1 + 2.0 * n0 + q3) - (q0 + 2.0 * n1 + q2);
		vec3 gy = (q2 + 2.0 * n2 + q3) - (q0 + 2.0 * n3 + q1);
		float e = length(gx) + length(gy);
		float ink = smoothstep(0.3, 0.75, e);
		// flatter colour: a few steps, softened, a touch more saturated
		vec3 steps = floor(c * 7.0 + 0.5) / 7.0;
		c = mix(c, steps, 0.35);
		c = sat(c, 1.12);
		// the paper: a warm off-white tooth under everything
		float tooth = hash(floor(FRAGCOORD.xy * 0.5)) * 0.6 + hash(floor(FRAGCOORD.xy * 0.125)) * 0.4;
		c *= vec3(1.02, 1.0, 0.95) * (0.96 + 0.06 * tooth);
		c = mix(c, vec3(0.08, 0.06, 0.07), ink * 0.75);
		c *= 1.0 - 0.22 * smoothstep(0.3, 0.9, r2 * 2.2);
	} else if (look == 4) {
		// painted: a Kuwahara filter (each pixel takes the calmest of the four squares round it),
		// which turns flat faces into brushwork and smooths the hard little details away
		vec3 m[4];
		float v[4];
		for (int k = 0; k < 4; k++) {
			vec2 o = vec2(k % 2 == 0 ? -1.0 : 1.0, k < 2 ? -1.0 : 1.0);
			vec3 sum = vec3(0.0);
			vec3 sq = vec3(0.0);
			for (int j = 0; j < 3; j++) {
				for (int i = 0; i < 3; i++) {
					vec3 t = texture(screen, uv + vec2(float(i) * o.x, float(j) * o.y) * px * 1.5).rgb;
					sum += t;
					sq += t * t;
				}
			}
			m[k] = sum / 9.0;
			vec3 var3 = sq / 9.0 - m[k] * m[k];
			v[k] = var3.r + var3.g + var3.b;
		}
		c = m[0];
		float best = v[0];
		for (int k = 1; k < 4; k++) {
			if (v[k] < best) { best = v[k]; c = m[k]; }
		}
		c = sat(c, 1.08);
		float tooth = hash(floor(FRAGCOORD.xy * 0.5));
		c *= 0.97 + 0.05 * tooth;
		c *= 1.0 - 0.25 * smoothstep(0.3, 0.9, r2 * 2.2);
	} else {
		// nordic: cool, muted, lifted blacks, soft
		c += (c - blur) * 0.2;
		c = clamp(c, 0.0, 1.0);
		c = sat(c, 0.72);
		c = c * vec3(0.95, 1.0, 1.05);
		c = mix(vec3(0.075, 0.085, 0.1), vec3(0.97, 0.98, 1.0), c);
		c = mix(c, c * c * (3.0 - 2.0 * c), 0.25);
		c += grain * 0.03;
		c *= 1.0 - 0.3 * smoothstep(0.25, 0.9, r2 * 2.2);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}

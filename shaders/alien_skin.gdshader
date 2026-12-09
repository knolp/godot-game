// The alien craft's skin, outside and in (scripts/alien_craft.gd, alien_cockpit.gd).
// mode 0, hull: a liquid-metal silver that shifts through oil-slick colours with the view angle.
// mode 1, the chamber's flesh: pearly, wet, veined, breathing (the surface swells and settles),
// with slow waves of light crawling through the veins.
// (the membrane over the view is shaders/alien_membrane.gdshader: writing ALPHA here would push
// every mode into the transparent pass, where the warp quad's screen copy can't see it)
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform int mode = 0;
uniform float breathe = 0.04;
uniform float power = 1.0;      // the craft's field: dim and grey when asleep
uniform vec3 tint : source_color = vec3(0.55, 0.9, 0.85);

varying vec3 lp;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return vnoise(p) * 0.55 + vnoise(p * 2.1) * 0.3 + vnoise(p * 4.3) * 0.15; }
vec3 rainbow(float t) { return 0.5 + 0.5 * cos(6.2832 * (t + vec3(0.0, 0.33, 0.67))); }

void vertex() {
	lp = VERTEX;
	if (mode == 1) {
		// breathing: the flesh swells along its normal in slow lumpy waves
		float w = sin(TIME * 0.9 + fbm(VERTEX * 1.3) * 6.0) * 0.5 + 0.5;
		VERTEX += NORMAL * breathe * w * (0.5 + fbm(VERTEX * 2.0 + TIME * 0.1));
	}
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	if (mode == 0) {
		float n = fbm(lp * 0.6);
		vec3 oil = rainbow(fres * 0.9 + n * 0.5 + TIME * 0.02);
		ALBEDO = mix(vec3(0.62, 0.66, 0.7), oil, 0.35 + 0.4 * fres) * mix(0.35, 1.0, power);
		METALLIC = 0.95;
		ROUGHNESS = 0.12 + 0.15 * n;
		EMISSION = tint * fres * 0.15 * power;
	} else {
		float n = fbm(lp * 2.2);
		// veins: thin ridges of the noise, glowing with a pulse that travels along them
		float v = 1.0 - abs(fbm(lp * 3.1 + vec3(0.0, TIME * 0.05, 0.0)) * 2.0 - 1.0);
		v = smoothstep(0.86, 0.98, v);
		float pulse = 0.5 + 0.5 * sin(lp.y * 6.0 - TIME * 2.2 + n * 8.0);
		vec3 pearl = mix(vec3(0.78, 0.72, 0.82), rainbow(fres * 0.6 + n * 0.4 + TIME * 0.01) * 0.9, 0.3 + 0.3 * fres);
		ALBEDO = mix(pearl * (0.75 + 0.3 * n), vec3(0.25, 0.05, 0.2), v * 0.6);
		EMISSION = (tint * v * (0.5 + 1.8 * pulse) + rainbow(n + TIME * 0.03) * fres * 0.25) * power;
		ROUGHNESS = 0.25 + 0.3 * (1.0 - n);
		SPECULAR = 0.8;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.1;
	}
}

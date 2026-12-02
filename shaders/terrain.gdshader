// The open land: Norway, Finland, the south and the islands. The vertex colour is the region's
// own ground colour (meadow, moss, heath, rock, snow, sand, fields); this shader adds what a photo
// has and a flat colour lacks:
//  - grass: patches of dry yellow and lush dark green at several scales, tufts close up;
//  - rock: on steep slopes, granite/gneiss with layered bands, cracks, lichen, and a bumpy normal;
//  - snow: a soft glossy sheen, wind-blown ripples, grey hollows;
//  - everything fades back to smooth macro variation in the distance, so it never shimmers.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float detail = 1.0;
uniform float cliffs = 1.0;     // crag displacement on steep faces
uniform float grass = 1.0;      // the grass tufts are drawn (settings: effects)

varying vec3 wpos;
varying vec3 wnrm;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float vn3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int k = 0; k < 4; k++) { s += a * vn(p); p = p * 2.07 + vec2(13.1, 7.3); a *= 0.5; } return s; }
// rock relief: bedding planes (bent by noise) crossed by near-vertical joints, the way gneiss and
// granite walls break, plus a little grain
float rock_h(vec3 p) {
	float warp = vn3(p * 0.09) * 5.0;
	float bands = sin(p.y * 0.9 + warp) * 0.5 + 0.5;
	float joint = 1.0 - abs(vn3(p * vec3(0.35, 0.05, 0.35)) * 2.0 - 1.0);
	float bed = 1.0 - abs(vn3(p * vec3(0.06, 0.6, 0.06) + 3.0) * 2.0 - 1.0);
	float cr = max(pow(joint, 10.0), pow(bed, 14.0) * 0.7);
	return bands * 0.3 + vn3(p * 1.3) * 0.3 + vn3(p * 4.7) * 0.15 + 0.1 - cr * 0.38;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// cliffs: the grid is 10 m, so a steep face comes out as one flat slab. Push the steep parts in
	// and out by a few metres of crag (only the look: nothing walkable is that steep), in buttresses
	// and ribs running down the slope.
	float st = smoothstep(0.5, 0.8, 1.0 - wnrm.y) * cliffs;
	if (st > 0.0) {
		vec3 q = wpos * vec3(0.035, 0.012, 0.035);
		float crag = vn3(q) * 0.65 + vn3(q * 2.7 + 5.0) * 0.35 - 0.5;
		vec3 out_dir = normalize(vec3(wnrm.x, 0.0, wnrm.z) + vec3(0.0001));
		vec3 d = out_dir * crag * 9.0 * st;
		wpos += d;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(d, 0.0)).xyz;
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec3 n = normalize(wnrm);
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float near = (1.0 - smoothstep(60.0, 260.0, dist)) * detail;
	float mid = (1.0 - smoothstep(250.0, 1400.0, dist)) * detail;
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
	float veg = smoothstep(0.02, 0.12, c.g - max(c.r, c.b) * 0.92);
	float snow = smoothstep(0.62, 0.8, lum) * (1.0 - smoothstep(0.06, 0.16, sat));
	float slope = 1.0 - n.y;
	vec2 p = wpos.xz;
	// the regions' greens are bright and clean; real grass is more olive and varies more
	c = mix(c, vec3(dot(c, vec3(0.4, 0.45, 0.15))) * vec3(0.95, 1.0, 0.7), veg * 0.28) * mix(1.0, 0.72, veg);

	// macro variation everywhere (visible from the air): drier and lusher stretches
	float m1 = fbm(p * 0.006);
	float m2 = fbm(p * 0.031 + 5.0);
	vec3 dry = vec3(lum * 1.12, lum * 1.02, lum * 0.5);
	vec3 lush = c * vec3(0.78, 0.9, 0.7);
	vec3 g = mix(c, dry, smoothstep(0.5, 0.78, m1) * 0.35 * veg);
	g = mix(g, lush, smoothstep(0.45, 0.7, m2) * 0.4 * veg);
	// mid scale: clumps, bare patches, moss
	float m3 = vn(p * 0.17) * 0.6 + vn(p * 0.55) * 0.4;
	g *= mix(1.0, 0.72 + 0.5 * m3, mid);
	// close up: tufts and blades (a fine speckle stretched by distance-fade)
	float t1 = vn(p * 2.3) * 0.55 + vn(p * 7.1) * 0.3 + h2(floor(p * 23.0)) * 0.15;
	g *= mix(1.0, 0.78 + 0.42 * t1, near * mix(0.45, 1.0, veg));
	// where the grass tufts stand (the nearest 60 m) the ground between them is in their shade
	g *= mix(1.0, 0.72, veg * (1.0 - smoothstep(35.0, 75.0, dist)) * grass);
	// a touch of warm ochre in the non-green ground (heath, gravel, sand) so it is not flat
	g = mix(g, g * vec3(1.06, 0.98, 0.9), (1.0 - veg) * (1.0 - snow) * m3 * 0.5);

	// the woods (vertex alpha = 1 - forest cover): a shaded floor of moss and needles under the trees
	// close by; further off, where the trees thin out to a few cards, the canopy itself in the
	// ground colour, crown by crown, so a forested hillside reads dark right to the horizon
	float fc = 1.0 - COLOR.a;
	g = mix(g, g * vec3(0.6, 0.66, 0.52), fc * (1.0 - snow) * 0.75);
	float cn = vn(p * 0.3) * 0.5 + vn(p * 0.09) * 0.3 + vn(p * 0.011) * 0.2;
	vec3 canopy = mix(vec3(0.014, 0.026, 0.013), vec3(0.04, 0.062, 0.026), cn);
	canopy = mix(canopy, vec3(0.07, 0.1, 0.035), smoothstep(0.62, 0.8, vn(p * 0.013 + 3.0)) * 0.7);   // birch stands
	vec3 snowy = mix(c * 0.78, vec3(0.05, 0.07, 0.06), 0.25 + 0.35 * cn);
	canopy = mix(canopy, snowy, snow);
	float cd = smoothstep(140.0, 600.0, dist) * fc;

	// rock on steep ground, unless snow is lying there
	float rh = rock_h(wpos);
	// fine relief only close up: from afar it would read as a brick pattern
	float rhc = mix(0.45, rh, 1.0 - smoothstep(120.0, 500.0, dist));
	float rockw = smoothstep(0.42, 0.72, slope + (m3 - 0.5) * 0.25) * (1.0 - snow * 0.7);
	vec3 rock = mix(vec3(0.075, 0.075, 0.072), vec3(0.2, 0.195, 0.185), rhc);
	rock = mix(rock, vec3(0.04, 0.04, 0.04), smoothstep(0.1, -0.2, rhc) * 0.8);       // cracks
	float lich = smoothstep(0.62, 0.8, vn3(wpos * 0.8 + 11.0));
	rock = mix(rock, vec3(0.22, 0.23, 0.15), lich * 0.4);                        // lichen
	float wet = smoothstep(0.6, 0.85, vn(vec2(wpos.x + wpos.z, wpos.y * 0.08) * 0.35)) * 0.35;
	rock *= 1.0 - wet * smoothstep(0.7, 0.95, slope);                            // dark streaks
	rock = mix(rock, rock * c / max(lum, 0.05) * 0.5 + rock * 0.5, 0.25);       // keep the region's tint
	// big structure seen from afar: pale and dark faces, and gullies running down the slope
	float faces = vn3(wpos * 0.012) * 0.6 + vn3(wpos * 0.03) * 0.4;
	rock *= 0.62 + 0.55 * faces;
	float gully = smoothstep(0.62, 0.8, vn(vec2((wpos.x - wpos.z) * 0.045, wpos.y * 0.006)));
	rock = mix(rock, rock * 0.55, gully);
	// grass and moss hang on in the ledges of all but the sheerest walls
	float ledge = smoothstep(0.55, 0.75, vn3(wpos * 0.07) * 0.6 + vn3(wpos * 0.3) * 0.4) * (1.0 - smoothstep(0.7, 0.9, slope));
	// lower down the walls are greener: moss, grass and scrub in every crack
	ledge = max(ledge, smoothstep(0.45, 0.7, vn3(wpos * 0.05 + 2.0)) * (1.0 - smoothstep(60.0, 220.0, wpos.y)) * (1.0 - smoothstep(0.75, 0.95, slope)));
	rock = mix(rock, vec3(0.05, 0.085, 0.025), ledge * 0.85 * (1.0 - snow));
	g = mix(g, rock, rockw);

	// snow: blue-grey in hollows, wind ripples close up
	float sr = vn(p * vec2(0.6, 2.2)) * 0.5 + vn(p * 0.09) * 0.5;
	vec3 sn = c * (0.93 + 0.1 * sr);
	sn = mix(sn, sn * vec3(0.86, 0.9, 0.98), smoothstep(0.55, 0.3, m3) * 0.5);
	g = mix(g, sn, snow);
	g = mix(g, canopy, cd);

	// the bumpy normal: strong on rock, gentle in grass and snow. Bump mapping from the screen-space
	// change of the relief (one evaluation, not four), so it stays cheap on laptop graphics.
	float bump = (rockw * 0.9 * mid + (1.0 - rockw) * 0.12 * near) * 0.6;
	vec3 dpdx = dFdx(wpos);
	vec3 dpdy = dFdy(wpos);
	// (the rock's relief on rock; soft ripples elsewhere, the bands of the rock would draw rings)
	float bh = mix(sr * 0.6, rh, rockw);
	float dhx = dFdx(bh) * bump;
	float dhy = dFdy(bh) * bump;
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 sg = sign(det) * (dhx * r1 + dhy * r2);
	vec3 nb = normalize(abs(det) * n - sg);
	if (abs(det) > 1e-8) NORMAL = normalize((VIEW_MATRIX * vec4(nb, 0.0)).xyz);
	ALBEDO = g;
	ROUGHNESS = mix(mix(0.95, 0.8, rockw), 0.55, snow);
	SPECULAR = mix(0.3, 0.45, snow);
}

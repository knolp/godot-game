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
	// surface finishes, picked by the vertex colour's alpha (City.finish): the geometry stays plain
	// boxes, the shader draws the boards, tiles, seams, bricks and render on them
	float tag = COLOR.a;
	float rough = roughness;
	if (tag < 0.97) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 hor = normalize(vec3(wn.x, 0.0, wn.z) + vec3(1e-4));
		vec3 tng = vec3(-hor.z, 0.0, hor.x);          // along the wall / across the slope
		float s = dot(wpos, tng);
		float dist = length(wpos - CAMERA_POSITION_WORLD);
		float fine = 1.0 - smoothstep(25.0, 120.0, dist);
		float hgt = 0.0;                              // relief, for the bump below
		bool wall = abs(wn.y) < 0.35;
		if (tag < 0.43) {
			// ceramic tiles (City.finish "tiles"): 15 cm on walls, 30 cm on floors, grout lines,
			// each tile a touch different, glazed
			vec2 tu = wall ? vec2(s, wpos.y) : wpos.xz;
			float tsz = wall ? 0.15 : 0.3;
			vec2 tg = fract(tu / tsz);
			float grout = smoothstep(0.0, 0.05, tg.x) * smoothstep(1.0, 0.95, tg.x) * smoothstep(0.0, 0.05, tg.y) * smoothstep(1.0, 0.95, tg.y);
			c *= 0.93 + 0.1 * gh(floor(tu / tsz));
			c = mix(c * 0.55 + vec3(0.1), c, mix(1.0, grout, fine));
			hgt = grout;
			rough = mix(0.7, 0.18, grout);
		} else if (tag < 0.47 && !wall) {
			// pavement (City.finish "slabs"): 1.5 m concrete flags, the joints, a cracked or
			// patched one here and there, old chewing gum, stains
			vec2 fu = wpos.xz / 1.5;
			vec2 fg = fract(fu);
			vec2 fid = floor(fu);
			float jt = smoothstep(0.0, 0.012, fg.x) * smoothstep(1.0, 0.988, fg.x) * smoothstep(0.0, 0.012, fg.y) * smoothstep(1.0, 0.988, fg.y);
			float r = gh(fid);
			c *= 0.9 + 0.16 * r;
			c *= 0.92 + 0.12 * gvn(wpos.xz * 2.2) * gvn(wpos.xz * 0.4 + r * 9.0);
			float crack = r > 0.85 ? smoothstep(0.96, 0.995, 1.0 - abs(gvn(fu * 3.0 + r * 5.0) * 2.0 - 1.0)) : 0.0;
			float gum = step(0.985, gh(floor(wpos.xz * 9.0))) * fine;
			c *= mix(1.0, 0.62 + 0.38 * jt, fine) * (1.0 - 0.4 * crack * fine);
			c = mix(c, vec3(0.2, 0.2, 0.21), gum * 0.6);
			hgt = jt;
		} else if (tag < 0.53 && !wall) {
			// floorboards (City.finish "planks"): 14 cm boards in staggered lengths, the grain,
			// worn paler where people walk
			float b = wpos.z / 0.14;
			float id = floor(b);
			float f = fract(b);
			float off = gh(vec2(id, 1.0)) * 2.0;
			float seg = fract((wpos.x + off) / 1.7);
			float gap = smoothstep(0.0, 0.06, f) * smoothstep(1.0, 0.94, f) * smoothstep(0.0, 0.006, seg) * smoothstep(1.0, 0.994, seg);
			float grain = gvn(vec2(wpos.x * 0.9, wpos.z * 40.0) + id * 7.0) * 0.6 + gvn(vec2(wpos.x * 4.0, wpos.z * 90.0)) * 0.4;
			c *= (0.84 + 0.22 * gh(vec2(id, floor((wpos.x + off) / 1.7)))) * (0.88 + 0.2 * grain);
			c *= mix(1.0, 0.55 + 0.45 * gap, fine);
			c *= 1.0 + 0.08 * gvn(wpos.xz * 0.6);
			hgt = gap;
			rough = 0.6;
		} else if (tag > 0.6 && tag < 0.66) {
			// wood (City.finish "wood"): doors, counters, furniture, the sauna's panelling: grain
			// running along the piece, knots, the odd darker plank
			float along = wall ? wpos.y : (abs(wn.x) > abs(wn.z) ? wpos.z : wpos.x);
			float across = wall ? s : (abs(wn.x) > abs(wn.z) ? wpos.x : wpos.z);
			float grain = gvn(vec2(across * 38.0 + gvn(vec2(along * 0.7, across * 3.0)) * 3.0, along * 0.9));
			float knot = smoothstep(0.82, 0.95, gvn(vec2(across * 5.0, along * 1.3) + 4.0));
			c *= (0.8 + 0.3 * grain) * (1.0 - 0.3 * knot) * (0.93 + 0.12 * gh(vec2(floor(across / 0.11), 2.0)));
			hgt = grain * 0.4;
			rough = 0.55;
		} else if (tag < 0.53 && wall) {
			// vertical boards (lockpanel / stående panel): a board every 19 cm with a shadow gap,
			// each board a slightly different shade, weathered darker low down and in streaks
			float b = s / 0.19;
			float id = floor(b);
			float f = fract(b);
			float gap = smoothstep(0.0, 0.07, f) * smoothstep(1.0, 0.86, f);
			hgt = gap;
			c *= mix(1.0, 0.72 + 0.28 * gap, fine) * (0.95 + 0.1 * gh(vec2(id, 3.0)));
			c *= 1.0 - 0.12 * gvn(vec2(s * 1.7, wpos.y * 0.15)) * gvn(vec2(s * 0.3, wpos.y * 0.6 + 4.0));
		} else if (tag < 0.58 && wall) {
			// horizontal clapboard (liggande panel): 15 cm boards, a shadow under each lap
			float f = fract(wpos.y / 0.15);
			float lap = smoothstep(0.0, 0.18, f);
			hgt = f;
			c *= mix(1.0, 0.7 + 0.3 * lap, fine) * (0.96 + 0.08 * gh(vec2(floor(wpos.y / 0.15), floor(s / 3.6))));
			c *= 1.0 - 0.1 * gvn(vec2(s * 0.9, wpos.y * 0.3)) * gvn(vec2(s * 0.2, wpos.y + 2.0));
		} else if (tag < 0.75 && !wall) {
			// roofs: red-brown ones are clay/concrete tiles in staggered rows, the rest sheet metal
			// with standing seams running down the slope
			float red = smoothstep(0.02, 0.08, c.r - max(c.g, c.b));
			float ty = wpos.y / 0.24;
			float row = floor(ty);
			float tx = s / 0.3 + row * 0.5;
			float tf = fract(ty);
			float tile = (0.62 + 0.38 * smoothstep(0.0, 0.85, tf)) * (0.85 + 0.3 * smoothstep(0.0, 0.5, abs(fract(tx) - 0.5) * 2.0) * 0.5);
			tile *= 0.92 + 0.16 * gh(vec2(floor(tx), row));
			float sf = abs(fract(s / 0.52) - 0.5);
			float metal = mix(1.0, 0.8, smoothstep(0.47, 0.5, sf)) * mix(1.0, 1.12, smoothstep(0.44, 0.47, sf) * (1.0 - smoothstep(0.47, 0.5, sf)));
			float turf0 = smoothstep(0.015, 0.05, c.g - max(c.r, c.b));
			c *= mix(mix(1.0, mix(metal, tile, red), fine * 0.9 + 0.1), 1.0, turf0);
			hgt = mix(sf, tf, red);
			// turf roofs (torvtak): green ones are grass, tufted and patchy, gone straw-coloured in
			// places, a few flowers in it; no tiles, no seams
			float turf = smoothstep(0.015, 0.05, c.g - max(c.r, c.b));
			if (turf > 0.0) {
				float n1 = gvn(wpos.xz * 1.7 + wpos.y * 0.9);
				float n2 = gvn(wpos.xz * 9.0 + wpos.y * 4.0);
				float dry = smoothstep(0.55, 0.8, gvn(wpos.xz * 0.35 + wpos.y * 0.2 + 11.0));
				vec3 grass = c * (0.78 + 0.32 * n1) * (0.85 + 0.25 * n2);
				grass = mix(grass, vec3(0.32, 0.27, 0.12), dry * 0.55);
				float fl = step(0.93, gh(floor(wpos.xz * 6.0 + wpos.y * 3.0))) * fine;
				grass = mix(grass, gh(floor(wpos.xz * 6.0 + 7.0)) > 0.5 ? vec3(0.9, 0.85, 0.3) : vec3(0.85, 0.85, 0.82), fl * 0.8);
				c = mix(c, grass, turf);
				hgt = mix(hgt, n2, turf);
				rough = mix(rough, 0.95, turf);
			}
			// moss and lichen creep over old roofs, dirt runs down from the ridge
			float moss = smoothstep(0.62, 0.8, gvn(wpos.xz * 0.6 + wpos.y)) * 0.35;
			c = mix(c, vec3(0.08, 0.1, 0.04), moss * red);
			c *= 1.0 - 0.15 * gvn(vec2(s * 2.0, wpos.y * 0.4));
			rough = mix(mix(0.45, 0.85, red), 0.95, turf);
		} else if (tag < 0.83 && wall) {
			// render / plaster: trowel marks, damp staining near the ground and under sills
			float tr = gvn(wpos.xz * 2.3 + wpos.y * 1.7) * 0.5 + gvn(vec2(s, wpos.y) * 7.0) * 0.5;
			c *= 0.93 + 0.1 * tr;
			c *= 1.0 - 0.14 * gvn(vec2(s * 0.8, wpos.y * 0.25)) * smoothstep(0.4, 0.8, gvn(vec2(s * 0.15, 2.0)));
		} else if (tag < 0.88 && wall) {
			// brick: 25 x 6.5 cm bricks in stretcher bond, mortar joints
			float by = wpos.y / 0.075;
			float br = floor(by);
			float bx = s / 0.26 + br * 0.5;
			float mj = smoothstep(0.0, 0.1, fract(by)) * smoothstep(0.0, 0.05, fract(bx)) * smoothstep(1.0, 0.95, fract(bx));
			vec3 brick = c * (0.82 + 0.36 * gh(vec2(floor(bx), br)));
			c = mix(c, mix(vec3(0.5, 0.48, 0.44), brick, mj), fine * 0.85 + 0.15);
			hgt = mj;
		} else if (tag > 0.93) {
			// natural rock (City.finish "rock"): triplanar noise from the three world planes,
			// weighted by the normal, so no face stretches; warped strata, dark ridged cracks,
			// pale lichen and moss settling on the faces that look up
			vec3 bw = pow(abs(wn), vec3(4.0));
			bw /= (bw.x + bw.y + bw.z);
			float n0 = gvn(wpos.zy * 0.35) * bw.x + gvn(wpos.xz * 0.35) * bw.y + gvn(wpos.xy * 0.35) * bw.z;
			float n1 = gvn(wpos.zy * 1.9 + 5.0) * bw.x + gvn(wpos.xz * 1.9 + 5.0) * bw.y + gvn(wpos.xy * 1.9 + 5.0) * bw.z;
			float n2 = gvn(wpos.zy * 7.0) * bw.x + gvn(wpos.xz * 7.0) * bw.y + gvn(wpos.xy * 7.0) * bw.z;
			float strata = sin((wpos.y + n0 * 3.0) * 2.1) * 0.5 + 0.5;
			float crk = 1.0 - abs(gvn(vec2(s * 0.45, wpos.y * 0.12) + n0 * 2.0) * 2.0 - 1.0);
			crk = smoothstep(0.86, 0.97, crk) * (1.0 - bw.y);
			float lichen = smoothstep(0.62, 0.8, gvn(wpos.xz * 0.6 + wpos.y * 0.3 + 9.0)) * (0.35 + 0.65 * smoothstep(0.2, 0.9, wn.y));
			float moss = smoothstep(0.55, 0.9, wn.y) * smoothstep(0.6, 0.8, n0);
			c *= (0.72 + 0.4 * n0) * (0.88 + 0.22 * n1) * (0.94 + 0.12 * n2) * (0.9 + 0.12 * strata);
			c *= 1.0 - 0.55 * crk;
			c = mix(c, vec3(0.58, 0.58, 0.5), lichen * 0.22);
			c = mix(c, vec3(0.2, 0.24, 0.13), moss * 0.22);
			hgt = n1 * 0.6 + n2 * 0.4 - crk;
			rough = 0.95;
		} else if (tag < 0.93 && wall) {
			// rough stone: random blocks, dark joints
			float by = wpos.y / 0.32;
			float br = floor(by);
			float bx = s / (0.45 + 0.3 * gh(vec2(br, 1.0))) + br * 0.37;
			float mj = smoothstep(0.0, 0.08, fract(by)) * smoothstep(0.0, 0.06, fract(bx)) * smoothstep(1.0, 0.94, fract(bx));
			c *= (0.75 + 0.4 * gh(vec2(floor(bx), br))) * mix(0.6, 1.0, mj);
			hgt = mj;
		}
		if (fine > 0.01 && hgt != 0.0) {
			// bump from the screen-space change of the relief, as in the terrain shader
			vec3 dpdx = dFdx(wpos), dpdy = dFdy(wpos);
			float dhx = dFdx(hgt) * 0.012 * fine, dhy = dFdy(hgt) * 0.012 * fine;
			vec3 r1 = cross(dpdy, wn), r2 = cross(wn, dpdx);
			float det = dot(dpdx, r1);
			if (abs(det) > 1e-9) {
				vec3 nb = normalize(abs(det) * wn - sign(det) * (dhx * r1 + dhy * r2));
				NORMAL = normalize((VIEW_MATRIX * vec4(nb, 0.0)).xyz);
			}
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	if (grime_mode == 0) {
		// dry tarmac and stone hardly mirror the sky (it made the roads look blue)
		float g0 = 1.0 - smoothstep(0.03, 0.1, max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)));
		ROUGHNESS = mix(roughness, 1.0, g0);
		SPECULAR = mix(0.25, 0.08, g0);
	}
	EMISSION = texture(emis_tex, UV).rgb * emis_energy;
}

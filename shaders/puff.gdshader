shader_type spatial;
// A puff of fire or smoke (kaboom.gd, skydiver.gd): a lumpy ball, its surface churning, hot in the
// middle of the view and soft at the edges. heat 1 is white-hot fire, 0 cold smoke of colour col;
// alpha fades it out.
render_mode unshaded, depth_draw_never, cull_back, shadows_disabled;

instance uniform float heat = 1.0;
instance uniform float alpha = 1.0;
instance uniform float seed = 0.0;
instance uniform vec4 col : source_color = vec4(0.12, 0.11, 0.1, 1.0);

varying vec3 lp;

float h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
	float n = vnoise(VERTEX * 1.8 + vec3(seed * 13.1));
	VERTEX *= 1.0 + 0.4 * (n - 0.5) + 0.12 * (vnoise(VERTEX * 4.0 + vec3(seed)) - 0.5);
}

void fragment() {
	float fr = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 q = lp * 4.5 + vec3(seed * 7.3, -TIME * 1.4, seed * 3.1);
	float n = vnoise(q) * 0.55 + vnoise(q * 2.7) * 0.3 + vnoise(q * 6.1) * 0.15;
	float core = fr * (0.45 + 0.8 * n);
	float h = clamp(heat * (0.25 + 0.85 * core), 0.0, 1.0);
	vec3 fire = mix(vec3(0.25, 0.02, 0.0), vec3(0.9, 0.22, 0.01), smoothstep(0.05, 0.45, h));
	fire = mix(fire, vec3(1.0, 0.5, 0.06), smoothstep(0.45, 0.78, h));
	fire = mix(fire, vec3(1.0, 0.8, 0.4), smoothstep(0.88, 1.0, h));
	vec3 smoke = col.rgb * (0.55 + 0.75 * n) * (0.75 + 0.35 * fr);
	float burn = smoothstep(0.08, 0.4, heat * (0.3 + core));
	// sooty patches across the fire as it cools
	burn *= smoothstep(0.15, 0.55, n + heat * 0.6);
	ALBEDO = mix(smoke, fire * (0.7 + 0.35 * heat), burn);
	ALPHA = clamp(alpha * col.a * smoothstep(0.02, 0.5, fr) * (0.7 + 0.45 * n), 0.0, 1.0);
}

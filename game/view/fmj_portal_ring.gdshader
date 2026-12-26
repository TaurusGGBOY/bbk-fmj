shader_type spatial;
// Draw the seal directly on the landing. Characters, foliage and the sill
// all participate in the normal scene depth test.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float clock = 0.0;
uniform vec3 gold : source_color = vec3(1.0, 0.78, 0.38);
uniform vec3 jade : source_color = vec3(0.37, 1.0, 0.87);

float stroke(float distance_to_line, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(distance_to_line));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float aa = max(0.002, fwidth(r) * 0.55);
	float a = atan(p.y, p.x + 0.00001);
	float breathe = 0.5 + 0.5 * sin(clock * 1.9);
	float turn = a + clock * 0.13;
	float sector = floor(turn * 8.0 / TAU + 0.5);
	float local = turn - sector * TAU / 8.0;
	vec2 q = vec2(abs(sin(local)), cos(local)) * r;

	// Earlier Heaven bagua, three continuous or broken strokes per direction.
	const int order[8] = {7, 3, 5, 1, 0, 4, 2, 6};
	int bits = order[int(mod(sector + 2.0, 8.0))];
	float signs = 0.0;
	for (int row = 0; row < 3; row++) {
		float segment = max(q.x - 0.143, abs(q.y - (0.589 + float(row) * 0.079)) - 0.021);
		if ((bits & (1 << row)) == 0) {
			segment = max(segment, 0.035 - q.x);
		}
		signs = max(signs, 1.0 - smoothstep(-aa, aa, segment));
	}
	float spoke = abs(abs(local) - PI / 8.0) * r;
	float diamond = 1.0 - smoothstep(0.047 - aa, 0.047 + aa, spoke + 0.62 * abs(r - 0.817));
	float rim = stroke(r - 0.817, 0.012, aa) * (0.65 + 0.35 * cos(8.0 * turn));
	float inner = stroke(r - 0.515, 0.012, aa);
	float thread = stroke(r - 0.895, 0.007, aa) * smoothstep(-0.4, 0.3, cos(turn * 8.0));

	// Counter-rotating lotus: two curved sides meet at each of the eight tips.
	float petal = abs(sin(4.0 * (a - clock * 0.10)));
	float bloom = abs(r - 0.266) + 0.24 * petal * petal;
	float petals = stroke(bloom - 0.191, 0.028, max(aa, 0.55 * fwidth(bloom)));
	float wash = 1.0 - smoothstep(0.035, 0.19, bloom);
	float heart = exp(-35.0 * r * r);
	float star = 1.0 - smoothstep(0.0, 0.078, min(abs(p.x), abs(p.y)) + r * 0.30);

	// A few dim glints following the outer ink wash, with no upright sprites.
	float phase = mod(sector, 8.0);
	float mote = length(vec2(q.x - 0.144, q.y - 0.914 - 0.024 * sin(3.0 * clock + phase)));
	float dust = exp(-1500.0 * mote * mote) * pow(0.5 + 0.5 * cos(3.7 * phase + 2.0 * clock), 3.0);
	float light = max(max(rim, signs), diamond);
	float cool = max(max(petals, inner), thread);
	float halo = exp(-95.0 * (r - 0.75) * (r - 0.75)) + heart;
	vec3 ink = vec3(0.016, 0.075, 0.067);
	vec3 color = mix(ink, jade * 0.36, wash) + jade * (cool * 1.12 + heart * 0.42);
	color += gold * (light * 1.68 + dust + 0.14 * halo) + vec3(1.6, 1.3, 0.70) * star;
	ALBEDO = color * (0.90 + 0.15 * breathe);
	float body = (1.0 - smoothstep(0.76, 0.96, r)) * (0.21 + 0.11 * halo + 0.15 * wash);
	ALPHA = clamp(body + 0.63 * light + 0.52 * cool + 0.55 * star + 0.44 * dust, 0.0, 0.94);
}

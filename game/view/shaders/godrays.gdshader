shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 beam_color : source_color = vec3(1., .82, .51);
uniform float intensity = .125;
varying float phase;

void vertex() {
	phase = dot(MODEL_MATRIX[3].xz, vec2(.76, .39));
}

void fragment() {
	// Overlapping penumbrae widen towards the ground. Leave normal depth
	// testing on so nearer eaves and tree trunks occlude the shaft.
	float t = TIME * .29 + phase;
	float x = (UV.x - .28 - UV.y * .43 + .012 * sin(t)) / (.72 + .42 * UV.y);
	float core = 1. - smoothstep(.018, .135, abs(x));
	float fringe = 1. - smoothstep(.0, .066, abs(x + .156));
	float haze = 1. - smoothstep(.0, .23, abs(x));
	float ends = smoothstep(.0, .23, UV.y) * (1. - smoothstep(.51, 1., UV.y));
	float shimmer = .89 + .07 * sin(t + 31. * x) + .04 * sin(69. * x - t * .61);
	ALBEDO = beam_color;
	ALPHA = intensity * ends * shimmer * (.64 * core + .42 * fringe + .32 * haze);
}

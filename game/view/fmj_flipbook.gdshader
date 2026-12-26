shader_type spatial;
// Flipbook billboard for remastered battle effects.
// Texture: colour = rgb/alpha, alpha = luminance of the generated frame. Premultiplied
// blending lets one material do additive (add=1) or normal alpha (add=0) blending.
// Compatible with both Forward+ and Web gl_compatibility renderers.
render_mode unshaded, cull_disabled, depth_test_disabled, blend_premul_alpha, shadows_disabled, fog_disabled;

uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform int cols = 4;
uniform int rows = 2;
uniform float frame_a = 0.0;
uniform float frame_b = 1.0;
uniform float mix_b = 0.0;
uniform float add = 1.0;
uniform float gain = 1.0;
uniform float fade = 1.0;
uniform float flip = 1.0;
uniform float edge_feather = 0.11;
uniform float top_feather = 0.11;
uniform float bottom_feather = 0.10;
uniform float black_floor = 0.075;

vec4 cell(float f, vec2 uv) {
	int i = int(f);
	int cx = i % cols;
	int cy = i / cols;
	vec2 grid = vec2(float(cols), float(rows));
	vec2 tex_sz = max(vec2(textureSize(atlas, 0)), grid);
	vec2 cell_px = max(tex_sz / grid, vec2(1.0));
	// Half-texel inset prevents linear filtering from bleeding neighboring atlas cells.
	vec2 inset = 0.5 / cell_px;
	vec2 local_uv = mix(inset, 1.0 - inset, clamp(uv, vec2(0.0), vec2(1.0)));
	vec2 p = (vec2(float(cx), float(cy)) + local_uv) / grid;
	return texture(atlas, p);
}

void fragment() {
	vec2 uv = UV;
	if (flip < 0.0) {
		uv.x = 1.0 - uv.x;
	}
	vec4 a = cell(frame_a, uv);
	vec4 b = cell(frame_b, uv);
	vec4 c = mix(a, b, mix_b);

	// Soft edge feather mask kills hard quad boundaries and flat top pillar cuts.
	float fx = smoothstep(0.0, max(edge_feather, 0.001), uv.x)
		* smoothstep(0.0, max(edge_feather, 0.001), 1.0 - uv.x);
	float fy = smoothstep(0.0, max(top_feather, 0.001), uv.y)
		* smoothstep(0.0, max(bottom_feather, 0.001), 1.0 - uv.y);
	float edge_mask = fx * fy;

	// Black-floor clamp smoothly crushes dark-grey background haze to zero.
	float lum = max(c.r, max(c.g, c.b));
	float floor_mask = smoothstep(black_floor, black_floor + 0.10, max(lum, c.a * 0.85));

	float al = clamp(c.a * fade * gain * edge_mask * floor_mask, 0.0, 1.0);
	ALBEDO = c.rgb * al;
	ALPHA = al * (1.0 - add);
	// premul: result = ALBEDO + dst * (1 - ALPHA). add=1 -> ALPHA=0 -> pure additive.
	EMISSION = vec3(0.0);
}

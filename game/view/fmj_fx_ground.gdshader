shader_type spatial;
// Ground light halo & subtle scorch/ring accent under flipbook battle effects.
// Compatible with both Forward+ and Web gl_compatibility renderers.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 ink : source_color = vec3(1.0, 0.72, 0.34);
uniform float strength = 0.0;
uniform float spin = 0.0;
uniform float scorch = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001) + spin;
	float edge_fade = 1.0 - smoothstep(0.68, 1.0, r);
	float outer_ring = exp(-92.0 * abs(r - 0.80));
	float inner_ring = exp(-86.0 * abs(r - 0.52 - 0.09 * cos(a * 8.0))) * 0.62;
	float rays = smoothstep(0.72, 1.0, cos(a * 24.0)) * smoothstep(0.55, 0.72, r) * (1.0 - smoothstep(0.76, 0.94, r)) * 0.58;
	float core_glow = exp(-3.4 * r * r) * (0.42 + scorch * 0.30);
	vec3 warm = mix(ink * 1.45, vec3(1.0, 0.93, 0.76), smoothstep(0.35, 0.0, r) * 0.45);
	float mask = (outer_ring + inner_ring + rays + core_glow) * edge_fade;
	ALBEDO = warm;
	ALPHA = clamp(strength * mask, 0.0, 1.0);
}

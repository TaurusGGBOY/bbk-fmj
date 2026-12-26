shader_type spatial;
render_mode cull_disabled, diffuse_burley, depth_draw_opaque;

uniform sampler2D leaf_tex : source_color, filter_nearest, repeat_disable;
uniform float sway_strength = 0.055;
uniform float emissive_translucency = 0.14;
uniform float saturation_mult = 0.78;
uniform float highlight_mult = 0.84;
uniform vec4 player_focus = vec4(0.0);
uniform vec3 shadow_tint : source_color = vec3(0.58, 0.64, 0.74);

varying vec3 v_world;
varying float v_height;
varying float v_ao;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y / 5.0, 0.0, 1.0);
	float sway_w = smoothstep(0.08, 0.75, h) * sway_strength;
	float phase = TIME * 1.45 + world_origin.x * 0.87 + world_origin.z * 0.63 + VERTEX.x * 0.9;
	VERTEX.x += sway_w * (sin(phase) + 0.35 * sin(TIME * 3.1 + world_pos.z * 1.9));
	VERTEX.z += sway_w * 0.45 * cos(phase * 0.82);
	v_world = world_pos;
	v_height = h;
	v_ao = COLOR.a;
}

void fragment() {
	// Keep the player visible when walking behind a foreground canopy.
	if (player_focus.w > 0.0 && PROJECTION_MATRIX[3][3] == 0.0) {
		vec3 target = (VIEW_MATRIX * vec4(player_focus.xyz, 1.0)).xyz;
		if (VERTEX.z > target.z && target.z < -0.1) {
			vec2 delta = VERTEX.xy * (target.z / VERTEX.z) - target.xy;
			vec2 ellipse = delta * vec2(1.95, 1.16);
			float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.005837))));
			if (dot(ellipse, ellipse) < 1.0 + grain * 1.34) {
				discard;
			}
		}
	}

	vec4 tex = texture(leaf_tex, UV);
	if (tex.a < 0.5) {
		discard;
	}

	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}

	// Vertex RGB holds warm crown/tip lift vs deep interior shade; alpha holds crown AO.
	float crown_ao = mix(0.68, 1.04, clamp(v_ao, 0.0, 1.0));
	vec3 col = tex.rgb * COLOR.rgb * crown_ao;
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(luma), col, saturation_mult);
	col *= mix(1.0, highlight_mult, smoothstep(0.32, 0.85, luma));
	col = mix(col * shadow_tint, col, smoothstep(0.05, 0.68, v_ao));

	ALBEDO = col;
	ROUGHNESS = 0.94;
	SPECULAR = 0.06;
	EMISSION = col * emissive_translucency;
}

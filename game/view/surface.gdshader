shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D finish_map : filter_linear_mipmap_anisotropic;
uniform bool textured = false;
uniform float dusk = 0.;
uniform bool foliage = false;
uniform bool ember = false;
uniform vec4 player_focus = vec4(0.);

void vertex() {
	if (foliage) {
		vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
		float weight = smoothstep(.12,3.3,VERTEX.y)*.048;
		VERTEX.x += weight*(sin(TIME*1.45+p.x*.87)+.34*sin(TIME*3.6+p.z*2.1));
	}
}
void fragment() {
	// Cut only fragments in front of the player. Rocks and trees retain their
	// silhouettes everywhere else, including the directional shadow pass.
	if (player_focus.w > 0. && PROJECTION_MATRIX[3][3] == 0.) {
		vec3 target = (VIEW_MATRIX * vec4(player_focus.xyz, 1.)).xyz;
		if (VERTEX.z > target.z && target.z < -.1) {
			vec2 delta = VERTEX.xy * (target.z / VERTEX.z) - target.xy;
			vec2 ellipse = delta * vec2(1.95, 1.16);
			float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711, .005837))));
			if (dot(ellipse, ellipse) < 1. + grain * 1.34) discard;
		}
	}
	vec3 base = COLOR.rgb;
	float rough = .92;
	float metal = 0.;
	if (textured) {
		base *= texture(pigment,UV).rgb;
		vec3 orm = texture(finish_map,UV).rgb;
		NORMAL_MAP = texture(relief,UV).rgb;
		NORMAL_MAP_DEPTH = foliage ? .32 : .76;
		rough = max(orm.g, ember ? 0.42 : 0.88);
		metal = orm.b;
	}
	if (foliage) {
		if (!FRONT_FACING) NORMAL = -NORMAL;
		rough = max(.88,rough);
		SPECULAR = .09;
		EMISSION = base * .115;
	}
	if (ember) {
		// Ribbed paper-lantern shading: bright warm core, deeper amber rim & subtle vertical ribs,
		// kept restrained in daytime so lanterns never blow out to solid cream balls.
		float heat = smoothstep(.62,.92,COLOR.r)*(1.-smoothstep(.52,.72,COLOR.g));
		float window_warm = smoothstep(.68,.95,COLOR.r)*smoothstep(.35,.78,COLOR.g)*(1.-smoothstep(.42,.68,COLOR.b));
		float core = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
		float paper_falloff = mix(0.58, 1.0, core);
		float ribs = 0.88 + 0.12 * sin(NORMAL.x * 18.0 + NORMAL.z * 18.0);
		float glow_mask = max(heat, window_warm * 0.68) * paper_falloff * ribs;
		float day_night = mix(0.32, 1.15, dusk);
		EMISSION = vec3(1.0,.42,.10) * glow_mask * day_night;
	}
	// Grounded under-eaves / lower-wall contact darkening for crisp Octopath depth.
	float ground_ao = smoothstep(0.0, 0.65, NORMAL.y * 0.5 + 0.5);
	ALBEDO = base * mix(0.76, 1.0, ground_ao);
	ROUGHNESS = clamp(rough,.42,1.);
	METALLIC = metal;
}

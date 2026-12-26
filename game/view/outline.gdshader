shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
// Normalized painted height, sole and unpainted margin of the field leader.
uniform vec3 player_frame = vec3(0.);
uniform vec2 motion_depth = vec2(0.);
uniform sampler2D actor : source_color, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
void fragment() {
	float depth = texture(depth_tex,SCREEN_UV).r;
	// Use view-space separation so the same roof covers the whole silhouette
	// as the field camera pulls back. Leave nearby actors and relief unmarked.
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2. - 1.;
	#endif
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., depth, 1.);
	bool player = player_frame.x > 0.;
	// The first row of stalls and inns can sit much closer than a deep roof.
	// Leave space for the sculpted leader and keep other actors' thresholds.
	float gap = surface.z / surface.w - VERTEX.z;
	float cover = smoothstep(1.2, 2.2, gap);
	// The foreground depth-of-field pass softens thin lines on the gate tiles.
	float radius = max(1.5, VIEWPORT_SIZE.y / 360.);
	vec2 uv = UV;
	if (player) {
		// Invert the human proportions in fmj_ink.gdshader so the coat and
		// face meet the visible relief where a roof only covers half the body.
		float h = (1. - UV.y - player_frame.z) / player_frame.x;
		// The deepest neutral relief is 0.084 units. Exclude only that depth
		// plus the current turn and ankle lift, not a full row of scenery.
		float motion = .13 * motion_depth.x + .08 * motion_depth.y * (1. - smoothstep(.2,.35,h));
		cover = smoothstep(.09, .16, gap - motion);
		float waist = .56 + .079;
		h = h < waist ? .56 * h / waist : 1. - .44 * (1. - h) / (1. - waist);
		uv.x = (UV.x - .5) / (.91 - .075 * smoothstep(.53,.68,h)) + .5;
		uv.y = player_frame.y - h * player_frame.x;
	}
	vec2 d = max(radius * fwidth(uv), .78 / vec2(textureSize(actor,0)));
	vec4 paint = texture(actor, uv);
	float a = paint.a;
	float b = a;
	for (int i=-1; i<=1; i++) {
		for (int j=-1; j<=1; j++) {
			b = max(b,texture(actor,uv+d*vec2(float(i),float(j))).a);
		}
	}
	// Some frames touch the quad at the crown and boots. Keep those parts
	// of the rim inside the sprite, where fragments still exist.
	vec2 margin = min(UV, 1. - UV) / d;
	float cap = 1. - smoothstep(.65, 1., min(margin.x, margin.y));
	float edge = max(smoothstep(.06,.81,b-a), cap);
	vec3 fill = player ? paint.rgb * 1.07 : vec3(.012,.016,.026);
	ALBEDO = mix(fill,vec3(1.15,.74,.25),edge);
	ALPHA = cover*b*mix(player ? .985 : .65,.98,edge);
}

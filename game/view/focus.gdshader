shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
uniform bool lightweight = false;
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

void fragment() {
	float z = texture(depths,SCREEN_UV).r;
	// Reconstruct linear camera distance. Web's OpenGL clip volume includes negative Z.
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV,z)*2.-1.;
	#else
	vec3 ndc = vec3(SCREEN_UV*2.-1.,z);
	#endif
	vec4 view = INV_PROJECTION_MATRIX*vec4(ndc,1.);
	float distance_m = -view.z/view.w;
	float coc = max(smoothstep(0.,4.25,23.99-distance_m),smoothstep(29.,35.4,distance_m));
	if (coc < .025) discard;
	vec2 radius = vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.) * (.0098*coc);
	// A spiral of taps over the original opaque colour buffer. WebGL does
	// not need to generate a mip pyramid, and in-focus pixels need no reads.
	vec3 shade = texture(scene,SCREEN_UV).rgb;
	if (lightweight) {
		vec2 diagonal = radius*.58;
		shade += texture(scene,SCREEN_UV+diagonal).rgb + texture(scene,SCREEN_UV-diagonal).rgb;
		diagonal.x = -diagonal.x;
		shade += texture(scene,SCREEN_UV+diagonal).rgb + texture(scene,SCREEN_UV-diagonal).rgb;
		ALBEDO = shade*.2;
	} else {
		for(int i=0;i<16;i++){
			float theta = float(i)*2.39996323;
			vec2 offset = vec2(cos(theta),sin(theta))*sqrt((float(i)+.5)/16.);
			shade += texture(scene,SCREEN_UV+offset*radius).rgb;
		}
		ALBEDO = shade/17.;
	}
	ALPHA = smoothstep(.025,.145,coc);
}

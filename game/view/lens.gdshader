shader_type canvas_item;
uniform sampler2D frame: hint_screen_texture, filter_linear, repeat_disable;
uniform bool fallback = false;
void fragment(){
	vec2 centered = (SCREEN_UV-.5)*vec2(1.16,1.42);
	float vignette = smoothstep(.38,1.05,length(centered));
	vec3 c = texture(frame,SCREEN_UV).rgb;
	if (fallback) {
		c = mix(c,vec3(dot(c,vec3(.21,.72,.07))),.16);
		c = pow(max(c,vec3(0.)),vec3(.87))*.95+vec3(.033,.043,.061);
	} else {
		// Subtle HD-2D cinematic split-tone: cool deep shadows, restrained warm highlights, gentle saturation trim.
		float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
		c = mix(vec3(luma), c, 0.92);
		vec3 shadow_col = vec3(0.94, 0.97, 1.05);
		vec3 high_col = vec3(1.03, 1.00, 0.95);
		c *= mix(shadow_col, high_col, smoothstep(0.18, 0.80, luma));
		c = pow(max(c, vec3(0.0)), vec3(1.04));
	}
	COLOR = vec4(c*(1.-.46*vignette),1.);
}

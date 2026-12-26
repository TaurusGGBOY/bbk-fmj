shader_type canvas_item;
uniform sampler2D visibility_mask : filter_nearest, repeat_disable;
uniform bool preview = false;
void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float visible = texture(visibility_mask, UV).r;
	if (preview) {
		vec2 edge = smoothstep(vec2(0.),vec2(.2),min(UV,vec2(1.)-UV));
		COLOR = vec4(art.rgb,edge.x*edge.y*visible*.94);
	} else {
		COLOR = mix(vec4(0.052,0.08,0.135,.74),art,visible);
	}
}

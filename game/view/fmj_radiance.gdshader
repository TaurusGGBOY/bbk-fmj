shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
void fragment(){
	ALBEDO=COLOR.rgb*2.8;
	ALPHA=COLOR.a;
}

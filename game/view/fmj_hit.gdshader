shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D frame : source_color, filter_linear, repeat_disable;
void fragment() {
	ALBEDO=vec3(2.);
	ALPHA=texture(frame,UV).a*.8;
}

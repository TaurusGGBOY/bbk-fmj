shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
void fragment(){
	vec2 p = abs(UV-.5)*2.;
	float ray = exp(-16.*min(p.x,p.y)-4.*length(p));
	ALBEDO = vec3(1.,.67,.18)*1.7;
	ALPHA = exp(-6.*dot(p,p))*.58 + ray;
}

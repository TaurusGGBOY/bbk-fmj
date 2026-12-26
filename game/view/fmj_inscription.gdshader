shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float luma = dot(tex.rgb,vec3(.299,.587,.114));
	vec3 paper = mix(vec3(.74,.755,.778),vec3(1.,.991,.937),luma);
	COLOR = vec4(paper,tex.a);
}

shader_type spatial;
uniform bool use_pbr = false;
uniform bool debug_pbr = false;
uniform sampler2D pbr_albedo : source_color, filter_nearest, repeat_enable;
uniform sampler2D pbr_normal : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D pbr_roughness : filter_nearest, repeat_enable;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool wood;
uniform bool dirt;
uniform bool inlay;
uniform bool wet;
varying vec2 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
float noise(vec2 at){
	vec3 h=fract(at.xyx*.1031);
	h+=dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}
float wash(vec2 point) {
	vec2 i = floor(point);
	vec2 t = smoothstep(vec2(0.),vec2(1.),fract(point));
	return mix(mix(noise(i),noise(i+vec2(1.,0.)),t.x),
			mix(noise(i+vec2(0.,1.)),noise(i+vec2(1.)),t.x),t.y);
}
void fragment(){
	vec2 uv=p;
	float grit=wash(uv*42.);
	vec2 course=uv*vec2(.89,1.45);
	course.x+=.5*mod(floor(course.y),2.);
	if(wood) course=uv*vec2(.31,2.73);
	vec2 edge=abs(fract(course)-.5);
	float crack=smoothstep(.463,.50,max(edge.y,edge.x));
	float moss=sin(uv.x*1.1+sin(uv.y*3.))+sin(uv.y*1.7)+wash(uv*3.);
	vec3 pixel = vec3(0.);
	vec3 bump = vec3(.5, .5, 1.);
	float finish = .97;
	vec3 c;
	if (use_pbr) {
		vec2 tile_uv = p / 5.;
		pixel = texture(pbr_albedo, tile_uv).rgb;
		bump = texture(pbr_normal, tile_uv).rgb;
		finish = texture(pbr_roughness, tile_uv).r;
		c = pixel;
	} else {
		c = texture(paint,uv*.59).rgb;
	}
	if(dirt){
		c=mix(c,vec3(.125,.206,.056),smoothstep(1.4,4.5,abs(p.y)+moss*.77+grit*.48)*.86);
	}else if (!use_pbr){
		c*=.84+noise(floor(course))*.26-.32*crack;
		if(wood) c*=.86+.17*sin(uv.y*59.+sin(uv.x*2.));
	}
	if(inlay){
		float r=length(p);
		float ang=atan(p.y,p.x);
		float spokes=step(.48,cos(ang*8.))*step(1.28,r)*step(r,1.72)*step(.48,fract(r*7.));
		float rings=1.-smoothstep(.012,.032,min(abs(r-1.85),abs(r-1.17)));
		float stone_lum = dot(c, vec3(0.299, 0.587, 0.114));
		float carve = clamp(stone_lum * 1.45 + 0.35, 0.45, 1.15);
		vec3 gold_carved = vec3(.76,.53,.24) * carve;
		c=mix(c,gold_carved,.58*max(spokes,rings));
		if(r<1.08){
			float mark=step(0.,p.x);
			if(length(p-vec2(0.,.54))<.54) mark=0.;
			if(length(p+vec2(0.,.54))<.54) mark=1.;
			if(length(vec2(p.x,abs(p.y)-.54))<.145) mark=1.-mark;
			vec3 taiji = mix(vec3(.042,.08,.083),vec3(.89,.72,.44),mark) * carve;
			c=mix(c,taiji,.50);
		}
	}
	ALBEDO=c*(.82+.09*grit+.075*moss);
	float pool = smoothstep(.18, 1.45, moss + .35 * grit);
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = wet ? .48 - .2 * pool : .54;
	ROUGHNESS = wet ? mix(finish, .29, .42+.55*pool) : finish;
	SPECULAR=wet?.45:.05;
	if (use_pbr && debug_pbr) {
		// Alternate unlit albedo and encoded tangent normals in one-tile strips.
		ALBEDO = vec3(0.);
		SPECULAR = 0.;
		EMISSION = mix(pixel, bump, mod(floor(p.x + .5), 2.));
	}
}

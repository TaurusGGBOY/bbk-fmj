shader_type spatial;
render_mode diffuse_burley;
uniform bool use_pbr = false;
uniform bool debug_pbr = false;
uniform sampler2D pbr_albedo : source_color, filter_nearest, repeat_enable;
uniform sampler2D pbr_normal : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D pbr_roughness : filter_nearest, repeat_enable;
uniform sampler2D road_clay : source_color, filter_nearest, repeat_enable;
uniform sampler2D meadow : source_color, filter_nearest, repeat_enable;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D coverage : filter_linear, repeat_disable;
uniform vec3 tint : source_color = vec3(1.);
uniform bool indoors = false;
uniform bool karst = false;
uniform bool trail = false;
uniform bool bank = false;
uniform bool paving = false;
uniform float wet = 0.;
varying vec3 world;
varying float side;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	if (bank) {
		NORMAL = normalize(mix(NORMAL, vec3(0.,1.,0.), COLOR.a));
		// The apron uses vertex colours and has no imported UV tangent frame.
		TANGENT = normalize(cross(NORMAL, vec3(0.,0.,1.)));
		BINORMAL = cross(TANGENT, NORMAL);
	}
	side = 1. - max(NORMAL.y,0.);
}
float noise_cell(vec2 p) {
	vec3 a=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float wash(vec2 point) {
	vec2 i = floor(point);
	vec2 t = smoothstep(vec2(0.),vec2(1.),fract(point));
	return mix(mix(noise_cell(i),noise_cell(i+vec2(1.,0.)),t.x),
			mix(noise_cell(i+vec2(0.,1.)),noise_cell(i+vec2(1.)),t.x),t.y);
}
void fragment() {
	vec2 p=world.xz;
	float grain=wash(p*41.);
	float fleck=wash(p*7.);
	float clump=sin(p.x*1.5+sin(p.y*2.1))*.25+sin(p.y*2.7-p.x*.8)*.21+.5;
	vec2 uv=p*.5+side*world.y*.38;
	vec2 tile_uv = (p + side * world.y * .76) / 5.;
	vec3 pixel = vec3(0.);
	vec3 bump = vec3(.5, .5, 1.);
	float finish = .95 + .04 * fleck;
	vec3 base;
	if (use_pbr) {
		pixel = texture(pbr_albedo, tile_uv).rgb;
		bump = texture(pbr_normal, tile_uv).rgb;
		finish = texture(pbr_roughness, tile_uv).r;
		base = pixel;
		if (trail) {
			// Only the cell mask interpolates. Quantize its broken edge to texel centres.
			vec2 sample_at = (floor(tile_uv * 256.) + .5) * (5. / 256.);
			float turf_weight = texture(coverage, (sample_at + .5) / vec2(textureSize(coverage, 0))).r;
			float edge = smoothstep(.39, .55, turf_weight + (fleck-.5)*.28 + (grain-.5)*.13);
			vec3 clay = texture(road_clay, tile_uv).rgb;
			vec3 grass = texture(meadow, tile_uv).rgb;
			base = mix(pixel, mix(clay, grass, edge), .68);
		}
	} else {
		base = texture(paint,uv).rgb;
	}
	if (!use_pbr && trail) {
		vec2 grid=(p+.5+(.18*grain+.18*fleck+.35*clump-.36))/vec2(textureSize(coverage,0));
		float edge=texture(coverage,grid).r;
		vec3 grass=texture(turf,uv).rgb*mix(vec3(.38,.66,.68),vec3(1.12,1.22,.68),clump);
		float shade=sin(p.x*.69+p.y*.34)+cos(p.y*1.4+sin(p.x*.9))+.51*clump;
		// Deepen worn dirt path with restrained pebble micro-detail.
		float pebble = smoothstep(0.84, 0.94, wash(p * 17.0) * 0.65 + grain * 0.50);
		base=mix(base,vec3(.24,.175,.118),.54);
		base=mix(base,vec3(.36,.32,.27),pebble*.24);
		base=mix(base,grass,smoothstep(.24,.64,edge+.21*fleck-.12));
		base*=.78+.14*shade+.09*smoothstep(.54,.92,fleck)*grain;
		base+=vec3(.028,.020,.008)*smoothstep(.57,.83,clump);
	} else if (!use_pbr && paving) {
		// Irregular worn joints, lichen and sun-bleached blocks (softened seam contrast).
		float chips = wash(p*vec2(13.,21.));
		float stain = wash(p*vec2(2.4,3.7));
		vec2 cell=p*vec2(1.43,2.64)+vec2(fleck,stain)*.076+vec2(grain,chips)*.056;
		cell.x+=.5*mod(floor(cell.y),2.);
		vec2 d=abs(fract(cell)-.5);
		float edge=max(d.x,d.y)+.024*(grain-.5);
		float seam=smoothstep(.432,.497,edge);
		float lip=smoothstep(.36,.45,edge)*(1.-seam);
		float lichen=smoothstep(.80,1.26,stain+.38*chips+.18*seam);
		base=mix(base,vec3(.27,.28,.25),.52);
		base*=.66+.34*noise_cell(floor(cell))-.36*seam+.14*lip+.10*chips;
		if (!indoors && !karst) base*=mix(vec3(.84,.90,.92),vec3(.28,.43,.24),lichen);
		if (!indoors) base*=mix(vec3(1.),vec3(.48,.66,.32),smoothstep(1.02,1.42,clump+.37*fleck+.31*seam));
		if (karst) base*=.68+.38*clump+.22*fleck;
		if (indoors) base*=vec3(.92,.82,.68)*(.68+.30*clump);
	}
	if (!indoors && !karst) {
		float clouds=sin(.48*p.x+.71*p.y+.2*sin(TIME*.43))+.74*sin(p.y*1.38-p.x*.35+.09*TIME);
		base*=mix(vec3(.55,.62,.74),vec3(1.),smoothstep(-1.51,-.46,clouds+.43*clump));
	}
	vec2 extent=vec2(textureSize(coverage,0));
	vec2 jitter=vec2(fleck-.5,grain-.5)*.19;
	vec4 mask=texture(coverage,(p+.5+jitter)/extent);
	float pool=smoothstep(.29,.68,clump+.19*fleck-.11*grain);
	if (indoors || karst) {
		// Ambient contact at the wall and warm pools under hanging lamps.
		float wall=texture(coverage,(p+vec2(.5,-.12))/extent).a;
		base*=mix(vec3(1.),vec3(.46,.4,.37),.62*wall+.38*mask.a);
		base*=mix(vec3(.66,.7,.79),vec3(1.31,1.14,.9),smoothstep(0.,.92,mask.b));
		if (karst) base*=vec3(.82,.96,1.17)*(.78+.48*pool);
	} else {
		base*=1.-.25*mask.a-.34*mask.g;
		if (trail) {
			float shade=sin(.91*p.x+.81*p.y)+cos(.26*p.x-1.16*p.y);
			base*=mix(vec3(.49,.63,.64),vec3(1.1,1.06,.99),smoothstep(-1.88,.31,shade+.36*fleck));
		}
	}
	// Drag lamp reflections down the slick road, broken up by the joints.
	if (wet>.0) {
		vec2 uv=p+.5+vec2(.19*sin(41.*p.y)+jitter.x,jitter.y);
		float streak=texture(coverage,uv/extent).b;
		streak=max(streak,.66*texture(coverage,(uv-vec2(.0,1.21))/extent).b);
		// Small broken rain rings inside the smoother patches of paving.
		vec2 puddle=p*1.27;
		float phase=fract(TIME*1.65+noise_cell(floor(puddle))*7.);
		float ring=1.-smoothstep(.003,.042,abs(length(fract(puddle)-.5)-phase*.31));
		EMISSION=vec3(.19,.35,.65)*ring*(1.-phase)*.22*pool
			+vec3(1.,.34,.064)*pow(streak,1.67)*(.022+.21*pool)*(.1+.9*grain);
	}
	ALBEDO=base*tint*(.78+.10*grain+.13*fleck+.19*clump)*(1.-side*.56)*(1.-wet*.28);
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = .54 * (1. - side) * (1. - wet * pool * .45);
	ROUGHNESS=mix(finish,.32+.30*(1.-pool)+.14*grain,wet);
	SPECULAR=mix(.06,.45,wet);
	if (bank) {
		// Carry the same world-space texture across the lip, fading out within 0.22 tiles.
		float lip = smoothstep(.78, .98, COLOR.a);
		float texture_grain = 1. + (.14 * (grain-.5) + .17 * (fleck-.5)) * COLOR.a;
		ALBEDO = mix(COLOR.rgb * texture_grain, ALBEDO, lip);
		ROUGHNESS = mix(1., ROUGHNESS, lip);
		NORMAL_MAP_DEPTH *= lip;
	}
	if (use_pbr && debug_pbr) {
		// Alternate unlit albedo and encoded tangent normals in one-tile strips.
		ALBEDO = vec3(0.);
		SPECULAR = 0.;
		EMISSION = mix(pixel, bump, mod(floor(p.x + .5), 2.));
	}
}

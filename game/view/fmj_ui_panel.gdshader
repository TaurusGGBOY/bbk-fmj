shader_type canvas_item;
render_mode unshaded;

// A sheet on the same plane as the controls. Fibres use design units so the
// edge stays put under resizing and high-DPI scaling. No animated screen noise.
uniform vec2 extent;
uniform vec2 origin;
uniform float edge = 384.0;
uniform float tilt = -0.09;
uniform int cut = 0;
uniform int layer = 0;
uniform bool reverse = false;
uniform vec4 pigment : source_color = vec4(1.0);
uniform vec4 shadow_tone : source_color = vec4(1.0);

float fibre(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	p3 += dot(p3,p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float soft(vec2 p) {
	vec2 a = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(fibre(a),fibre(a + vec2(1.,0.)),f.x),
		mix(fibre(a + vec2(0.,1.)),fibre(a + vec2(1.,1.)),f.x),f.y);
}

void fragment() {
	vec2 xy = UV * extent + origin;
	vec2 p = cut == 2 ? xy.yx : xy;
	float grain = fibre(floor(xy * 1.5)) - .5;
	float strands = soft(xy * vec2(.085, .83)) - .5;
	float waves = soft(xy * .006) - .5;
	float light = clamp(0.64 - xy.y * .00064 + xy.x * .0002 + .13 * waves, 0., 1.);
	vec4 ink = mix(shadow_tone, pigment, light);
	float d = edge + tilt * (p.y - 360.) - p.x;
	d *= reverse ? -1. : 1.;
	float nick = (soft(vec2(p.y * .052, 7.)) - .5) * 3. + 1.3 * grain;
	float fold = d + nick;
	if (cut != 0) {
		ink.a *= smoothstep(-.65,.65,fold);
		ink.rgb += .035 * (1. - smoothstep(0., 5., abs(fold)));
	}
	if (layer == 1) {
		ink.rgb += vec3(.014 * grain + .01 * strands + .009 * waves);
	} else if (layer == 2) {
		ink.a *= 1. - smoothstep(.03, .95, length((UV - vec2(.4,.4)) * vec2(.8, 1.3)));
	} else {
		ink.rgb += vec3(.042 * grain + .019 * strands + .028 * waves);
	}
	if (layer == 3) {
		COLOR.a *= smoothstep(.02,.59,UV.y) * smoothstep(.01,.17,UV.x);
	} else {
		COLOR *= ink;
	}
}

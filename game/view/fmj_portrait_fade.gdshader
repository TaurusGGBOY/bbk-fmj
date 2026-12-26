shader_type canvas_item;

// Coordinates on an atlas texture span a sub-rectangle, not the full UV range.
// Fade in the local page coordinates used to place the adjacent editable copy.
uniform vec2 fade_y = vec2(250.0, 410.0);
uniform float edge = 390.0;
varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	COLOR.a *= (1.0 - smoothstep(fade_y.x, fade_y.y, local.y))
		* (1.0 - smoothstep(edge * 0.81, edge, local.x));
}

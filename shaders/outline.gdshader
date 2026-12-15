shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
// Inverted-hull outline pass. Assign as next_pass on a toon material.

uniform float outline_width = 0.035;
uniform vec4 outline_color : source_color = vec4(0.055, 0.05, 0.13, 1.0);

void vertex() {
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}

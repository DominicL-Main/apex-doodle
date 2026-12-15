shader_type spatial;
render_mode specular_disabled;
// Procedural cartoon asphalt. UV.x = lateral metres (signed), UV.y = distance along track (metres).

uniform vec4 base_color : source_color = vec4(0.29, 0.31, 0.37, 1.0);
uniform vec4 patch_color : source_color = vec4(0.24, 0.26, 0.33, 1.0);
uniform vec4 line_color : source_color = vec4(0.96, 0.95, 0.9, 1.0);
uniform float half_width = 7.0;
uniform float ambient_boost = 0.4;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash11(i.x + i.y * 57.0);
	float b = hash11(i.x + 1.0 + i.y * 57.0);
	float c = hash11(i.x + (i.y + 1.0) * 57.0);
	float d = hash11(i.x + 1.0 + (i.y + 1.0) * 57.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float au = abs(u);
	// Big soft patches pass by fast and sell motion.
	float patch = noise2(vec2(floor(u * 0.6) * 3.1 + 11.0, floor(v / 14.0)));
	vec3 col = mix(base_color.rgb, patch_color.rgb, step(0.62, patch) * 0.7);
	// Grainy high-frequency speckle.
	float grain = noise2(vec2(u * 2.2, v * 1.6));
	col *= 0.9 + grain * 0.16;
	// Darker racing groove strips where tyres run.
	float groove = (1.0 - smoothstep(0.7, 2.6, abs(au - half_width * 0.42))) * 0.1;
	col *= 1.0 - groove;
	// White edge lines just inside the track edge.
	float edge_line = smoothstep(half_width - 0.42, half_width - 0.36, au) * (1.0 - smoothstep(half_width - 0.16, half_width - 0.1, au));
	col = mix(col, line_color.rgb, edge_line * 0.92);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	EMISSION = col * ambient_boost;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.05, 0.05, ndl) * 0.6 + smoothstep(0.45, 0.55, ndl) * 0.4;
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * band * 0.9;
}

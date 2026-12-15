shader_type spatial;
render_mode specular_disabled;
// Cel-shaded cartoon material: vertex colour * tint with a small stepped light ramp.

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float ambient_boost = 0.38;
uniform float rim_strength = 0.18;
uniform float rim_power = 2.6;

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = 0.95;
	METALLIC = 0.0;
	// Soft self-light keeps the dark side readable and saturated.
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power) * rim_strength;
	EMISSION = (COLOR.rgb * tint.rgb) * ambient_boost + vec3(rim);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Three cartoon bands: shadow, mid, bright.
	float band = smoothstep(-0.02, 0.04, ndl) * 0.58 + smoothstep(0.42, 0.5, ndl) * 0.42;
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * band * 0.92;
}

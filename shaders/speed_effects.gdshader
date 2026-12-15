shader_type canvas_item;
// One full-screen pass: radial blur, edge speed lines, vignette and chromatic aberration.
// All strengths come from config/speed_feel.json through script uniforms.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float radial_blur = 0.0;
uniform float speed_lines = 0.0;
uniform float vignette = 0.0;
uniform float chroma = 0.0;
uniform float line_count = 42.0;
uniform float line_speed = 1.8;
uniform float vignette_inner = 0.42;
uniform float vignette_outer = 0.98;
uniform float aspect = 1.777;
uniform vec4 line_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform float time_scale = 1.0;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

vec2 screen_uv(vec2 uv) {
	return uv;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - vec2(0.5);
	vec2 dir_aspect = dir * vec2(aspect, 1.0);
	float edge = smoothstep(0.22, 0.72, length(dir_aspect));
	vec3 col;
	if (radial_blur > 0.001) {
		vec3 acc = vec3(0.0);
		for (int i = 0; i < 6; i++) {
			float t = float(i) / 5.0;
			vec2 suv = uv - dir * radial_blur * edge * t;
			acc += texture(screen_tex, clamp(suv, vec2(0.001), vec2(0.999))).rgb;
		}
		col = acc / 6.0;
	} else {
		col = texture(screen_tex, uv).rgb;
	}
	if (chroma > 0.0001) {
		vec2 cshift = dir * chroma * edge;
		float r = texture(screen_tex, clamp(uv + cshift, vec2(0.001), vec2(0.999))).r;
		float b = texture(screen_tex, clamp(uv - cshift, vec2(0.001), vec2(0.999))).b;
		col.r = mix(col.r, r, 0.85);
		col.b = mix(col.b, b, 0.85);
	}
	float rad = length(dir_aspect);
	// Cartoon speed lines radiating from the vanishing point.
	if (speed_lines > 0.001) {
		float ang = atan(dir_aspect.y, dir_aspect.x);
		float norm = ang / 6.2831853;
		float cell = floor(norm * line_count);
		float h = hash11(cell * 1.7 + 3.0);
		float frac = fract(norm * line_count) - 0.5;
		float width = mix(0.05, 0.22, h);
		float line = 1.0 - smoothstep(width * 0.5, width, abs(frac));
		float presence = step(0.52, hash11(cell * 3.3 + 9.0));
		float t = TIME * line_speed * time_scale * (0.55 + h * 0.8) + h * 5.0;
		float seg = fract(t);
		float dash = smoothstep(0.0, 0.12, seg) * (1.0 - smoothstep(0.35, 0.7, seg));
		float radial = smoothstep(0.36, 0.82, rad);
		float lines = line * presence * dash * radial * speed_lines;
		col = mix(col, line_color.rgb, clamp(lines, 0.0, 0.85));
	}
	if (vignette > 0.001) {
		float v = smoothstep(vignette_inner, vignette_outer, rad * 1.25);
		col = mix(col, col * vec3(0.16, 0.12, 0.3), v * vignette);
	}
	COLOR = vec4(col, 1.0);
}

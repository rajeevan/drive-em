shader_type canvas_item;

// A glowing pad with chevrons racing along the road (UV.y runs along it).
uniform vec2 half_size = vec2(5.0, 3.5);
varying vec2 luv;

void vertex() {
	luv = vec2(VERTEX.x / half_size.x * 0.5 + 0.5, 0.5 - VERTEX.y / half_size.y * 0.5);
}

void fragment() {
	vec2 uv = luv;
	float x = abs(uv.x - 0.5) * 2.0;
	float v = fract(uv.y * 3.0 + x * 0.6 + TIME * 1.6);
	float chevron = smoothstep(0.0, 0.08, v) * (1.0 - smoothstep(0.35, 0.43, v));
	float edge = smoothstep(0.9, 0.98, x) + (1.0 - smoothstep(0.0, 0.04, uv.y)) + smoothstep(0.96, 1.0, uv.y);
	vec3 base = vec3(0.05, 0.35, 0.6);
	vec3 glow = vec3(0.2, 0.95, 1.0);
	vec3 c = mix(base, glow, max(chevron, edge));
	COLOR = vec4(c * (0.85 + 0.15 * sin(TIME * 6.0)), 0.92);
}

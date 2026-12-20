shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

// A bright boost strip: UV.x across (0..1), UV.y along in metres.
// Arrows race forward so it reads as "go fast" from far away.
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float v = fract(UV.y * 0.5 - x * 0.35 - TIME * 2.2);
	float arrow = smoothstep(0.0, 0.06, v) * (1.0 - smoothstep(0.38, 0.46, v));
	float edge = smoothstep(0.86, 0.94, x);
	vec3 base = vec3(1.0, 0.35, 0.0);
	vec3 hot = vec3(1.0, 0.95, 0.3);
	vec3 c = mix(base, hot, max(arrow, edge));
	c *= 0.9 + 0.2 * sin(TIME * 8.0 + UV.y);
	ALBEDO = c;
}

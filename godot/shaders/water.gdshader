shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.12, 0.55, 0.85);
uniform vec3 shallow : source_color = vec3(0.35, 0.82, 0.95);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float w = sin(p.x * 0.35 + TIME * 1.3) * sin(p.y * 0.3 - TIME * 1.1);
	float sparkle = smoothstep(0.82, 0.98, sin(p.x * 1.7 + TIME * 2.0) * sin(p.y * 1.9 - TIME * 1.7));
	vec3 c = mix(deep, shallow, 0.5 + 0.25 * w);
	ALBEDO = c + sparkle * 0.18;
	ROUGHNESS = 0.3;
	METALLIC = 0.0;
	SPECULAR = 0.35;
	NORMAL_MAP = normalize(vec3(0.5 + 0.08 * cos(p.x * 0.6 + TIME), 0.5 + 0.08 * sin(p.y * 0.6 - TIME), 1.0));
}

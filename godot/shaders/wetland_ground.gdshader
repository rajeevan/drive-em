shader_type spatial;
render_mode specular_disabled;

// Soft marsh ground: mossy greens, dry tan patches and damp brown mud,
// blended with slow noise so it looks painted rather than tiled.
uniform vec3 moss : source_color = vec3(0.49, 0.60, 0.38);
uniform vec3 olive : source_color = vec3(0.42, 0.53, 0.34);
uniform vec3 straw : source_color = vec3(0.68, 0.63, 0.47);
uniform vec3 mud : source_color = vec3(0.46, 0.40, 0.31);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = noise(p * 0.03);
	float n2 = noise(p * 0.09 + 11.0);
	float n3 = noise(p * 0.7);
	float n4 = noise(p * 2.3);
	vec3 c = mix(moss, olive, smoothstep(0.35, 0.75, n1));
	c = mix(c, straw, smoothstep(0.55, 0.85, noise(p * 0.018 + 3.0)) * 0.8);
	c = mix(c, mud, smoothstep(0.62, 0.82, n2) * 0.4);
	c *= 0.9 + 0.12 * n3 + 0.06 * n4;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

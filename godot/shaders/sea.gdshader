shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;

// The Open Sea: deep blue further out, lighter in patches, little glints and
// slow swell, all in world space so the whole ocean is one plane.
uniform vec3 deep : source_color = vec3(0.08, 0.33, 0.56);
uniform vec3 light : source_color = vec3(0.20, 0.52, 0.72);

varying vec3 wpos;
global uniform float wet;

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
	float big = noise(p * 0.012 + vec2(TIME * 0.01, 0.0));
	float swell = sin(p.x * 0.18 + p.y * 0.07 + TIME * 1.2) * 0.5 + 0.5;
	float ripple = sin(p.x * 0.6 - TIME * 1.5) * sin(p.y * 0.55 + TIME * 1.2);
	vec3 c = mix(deep, light, 0.25 + 0.45 * big + 0.12 * swell + 0.06 * ripple);
	float glint = smoothstep(0.86, 0.99, sin(p.x * 1.3 + TIME * 1.8) * sin(p.y * 1.5 - TIME * 1.4) * noise(p * 0.3));
	c += glint * 0.35;
	c *= 1.0 - 0.15 * wet;
	ALBEDO = c;
	ROUGHNESS = 0.6;
	SPECULAR = 0.15;
	NORMAL_MAP = normalize(vec3(0.5 + 0.06 * cos(p.x * 0.5 + TIME), 0.5 + 0.06 * sin(p.y * 0.5 - TIME), 1.0));
}

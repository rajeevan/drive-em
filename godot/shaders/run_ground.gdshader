shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Ground for the run maps: soft patches of three colours (dry grass, sand, moss...).
uniform vec3 c_a : source_color = vec3(0.85, 0.76, 0.48);
uniform vec3 c_b : source_color = vec3(0.79, 0.70, 0.37);
uniform vec3 c_c : source_color = vec3(0.73, 0.78, 0.44);
varying vec2 wpos;

global uniform float snow;
global uniform float wet;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 p = wpos;
	float big = noise(p * 0.02) * 0.65 + noise(p * 0.06) * 0.35;
	vec3 c = mix(c_a, c_b, smoothstep(0.35, 0.65, big));
	c = mix(c, c_c, smoothstep(0.55, 0.8, noise(p * 0.035 + 7.0)));
	float n = noise(p * 0.4) * 0.08 + noise(p * 1.7) * 0.06;
	float tuft = smoothstep(0.78, 0.95, noise(p * 3.1)) * 0.1;
	c *= (0.94 + n) * (1.0 - tuft);
	c *= 1.0 - 0.18 * wet;
	c = mix(c, vec3(0.93, 0.95, 0.98), snow * (0.85 + 0.15 * sin(p.x * 0.7) * sin(p.y * 0.6)));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}

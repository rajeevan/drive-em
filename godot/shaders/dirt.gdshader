shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// A dirt track: earthy colour with pebbles and darker patches.
uniform vec3 base : source_color = vec3(0.78, 0.58, 0.36);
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
	float n = noise(p * 0.25) * 0.12 + noise(p * 1.1) * 0.08;
	float pebble = smoothstep(0.86, 0.93, noise(p * 4.0)) * 0.18;
	vec3 col = base * (0.92 + n) + vec3(pebble);
	col *= 1.0 - 0.22 * wet;
	col = mix(col, vec3(0.92, 0.94, 0.97), snow * clamp(0.55 + n * 3.0, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

shader_type spatial;
render_mode specular_disabled, cull_disabled;

// Roads, pavements and painted lines: matte, with a little speckle so they
// don't look like plastic. Darker when it rains, white-ish under snow.
uniform vec3 base : source_color = vec3(0.43, 0.44, 0.47);
uniform float grain = 0.15;
uniform bool use_vcol = false;

varying vec3 wpos;
varying vec3 vcol;

global uniform float snow;
global uniform float wet;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = COLOR.rgb;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec3 c = use_vcol ? vcol : base;
	float n = noise(wpos.xz * 0.08) * 0.6 + noise(wpos.xz * 1.7) * 0.4;
	c *= 1.0 - grain * 0.5 + grain * n;
	c *= 1.0 - 0.28 * wet;
	c = mix(c, vec3(0.92, 0.94, 0.97), snow * 0.8);
	ALBEDO = c;
	ROUGHNESS = mix(1.0, 0.45, wet);
}

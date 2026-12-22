shader_type canvas_item;

// Grass with soft mowing stripes, tinted per land (same areas as GameData.zone_at).
uniform vec3 c_town : source_color = vec3(0.48, 0.83, 0.54);
uniform vec3 c_candy : source_color = vec3(0.98, 0.62, 0.80);
uniform vec3 c_safari : source_color = vec3(0.80, 0.82, 0.42);
uniform vec3 c_farm : source_color = vec3(0.56, 0.82, 0.36);
uniform vec3 c_beach : source_color = vec3(0.94, 0.80, 0.52);
uniform vec3 c_outside : source_color = vec3(0.40, 0.72, 0.42);

varying vec2 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 p = wpos;
	vec3 c;
	bool town = abs(p.x) < 80.0 && abs(p.y) < 80.0;
	if (town) c = c_town;
	else if (p.x >= 0.0 && p.y >= 0.0) c = c_candy;
	else if (p.x < 0.0 && p.y >= 0.0) c = c_safari;
	else if (p.x < 0.0 && p.y < 0.0) c = c_farm;
	else c = c_beach;
	float edge = max(abs(p.x), abs(p.y));
	c = mix(c, c_outside, smoothstep(300.0, 304.0, edge));
	bool sand = (!town && p.x >= 0.0 && p.y < 0.0);
	float stripes = sand ? 0.0 : step(0.5, fract(p.x / 10.0)) * 0.05;
	float n = noise(p * 0.15) * 0.10 + noise(p * 1.3) * 0.06;
	float tuft = sand ? 0.0 : smoothstep(0.8, 0.95, noise(p * 2.7)) * 0.07;
	c *= (1.0 - stripes) * (0.93 + n) * (1.0 - tuft);
	COLOR = vec4(c, 1.0);
}

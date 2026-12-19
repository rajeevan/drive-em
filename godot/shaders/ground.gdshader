shader_type spatial;
render_mode specular_disabled;

// Grass with soft mowing stripes, tinted per land: Toy Town, Candy Land,
// Safari Park, Happy Farm, Sunny Beach (same areas as GameData.zone_at).
uniform vec3 c_town : source_color = vec3(0.50, 0.68, 0.46);
uniform vec3 c_candy : source_color = vec3(0.86, 0.66, 0.73);
uniform vec3 c_safari : source_color = vec3(0.74, 0.72, 0.47);
uniform vec3 c_farm : source_color = vec3(0.54, 0.68, 0.40);
uniform vec3 c_beach : source_color = vec3(0.88, 0.79, 0.60);
uniform vec3 c_outside : source_color = vec3(0.45, 0.62, 0.42);
// 0 Toy Town lands, 1 Seaside (grass to sand by the sea), 2 Sand Dunes.
uniform int map_mode = 0;

varying vec3 wpos;

global uniform float snow;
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
	vec3 c;
	if (map_mode == 2) {
		// rippled sand
		float rip = sin(p.x * 0.9 + sin(p.y * 0.12) * 4.0) * 0.5 + 0.5;
		float nn = noise(p * 0.05) * 0.12 + noise(p * 0.6) * 0.05;
		c = vec3(0.86, 0.75, 0.53) * (0.9 + nn + rip * 0.05);
	} else if (map_mode == 1) {
		float sand = smoothstep(150.0, 235.0, p.x + noise(p * 0.05) * 20.0);
		vec3 grass = vec3(0.50, 0.68, 0.44);
		vec3 beach = vec3(0.89, 0.81, 0.62);
		float nn = noise(p * 0.15) * 0.10 + noise(p * 1.3) * 0.05;
		c = mix(grass, beach, sand) * (0.93 + nn);
	} else {
	bool town = abs(p.x) < 80.0 && abs(p.y) < 80.0;
	if (town) c = c_town;
	else if (p.x >= 0.0 && p.y >= 0.0) c = c_candy;
	else if (p.x < 0.0 && p.y >= 0.0) c = c_safari;
	else if (p.x < 0.0 && p.y < 0.0) c = c_farm;
	else c = c_beach;
	float edge = max(abs(p.x), abs(p.y));
	c = mix(c, c_outside, smoothstep(300.0, 330.0, edge));
	bool sand = (!town && p.x >= 0.0 && p.y < 0.0);
	float stripes = sand ? 0.0 : step(0.5, fract((p.x + p.y * 0.0) / 10.0)) * 0.05;
	float n = noise(p * 0.15) * 0.10 + noise(p * 1.3) * 0.05;
	c *= (1.0 - stripes) * (0.93 + n);
	}
	c *= 1.0 - 0.18 * wet;
	c = mix(c, vec3(0.93, 0.95, 0.98), snow * (0.85 + 0.15 * sin(p.x * 0.7) * sin(p.y * 0.6)));
	ALBEDO = c;
	ROUGHNESS = 0.95;
}

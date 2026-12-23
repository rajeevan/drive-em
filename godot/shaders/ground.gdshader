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
// the same bend as World.warp_d(), so the lands follow the curvy roads
uniform float warp_a = 0.0;
uniform vec4 warp_ph = vec4(0.0);
uniform vec2 warp_k = vec2(1.0);

// organic outline (same maths as World.edge_f()); beyond it the ground turns to hill colour
uniform bool ol_on = false;
uniform vec4 ol_a = vec4(3.4, 0.1, 0.0, 0.0);
uniform vec4 ol_b = vec4(0.0);
uniform vec3 out_col = vec3(0.43, 0.6, 0.45);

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

vec2 warp_d(vec2 p) {
	float dx = 0.62 * sin(p.y * 0.026 * warp_k.x + 1.3 + warp_ph.x) + 0.38 * sin(p.y * 0.049 * warp_k.y + p.x * 0.012 + 4.0 + warp_ph.y);
	float dz = 0.62 * sin(p.x * 0.029 * warp_k.x + 0.4 + warp_ph.z) + 0.38 * sin(p.x * 0.044 * warp_k.y - p.y * 0.014 + 2.2 + warp_ph.w);
	float wx = clamp((292.0 - abs(p.x)) / 45.0, 0.0, 1.0);
	float wz = clamp((292.0 - abs(p.y)) / 45.0, 0.0, 1.0);
	return vec2(dx * wx, dz * wz) * warp_a;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 wpwp = wpos.xz;
	// back to grid space (two steps are close enough for colours)
	vec2 g = p - warp_d(p);
	g = p - warp_d(g);
	if (map_mode == 0) p = g;
	vec3 c;
	if (map_mode == 2) {
		// rippled sand
		float rip = sin(p.x * 0.9 + sin(p.y * 0.12) * 4.0) * 0.5 + 0.5;
		float nn = noise(p * 0.05) * 0.12 + noise(p * 0.6) * 0.05;
		c = vec3(0.86, 0.75, 0.53) * (0.9 + nn + rip * 0.05);
	} else if (map_mode == 3) {
		// race track lawn: mown stripes
		float st = step(0.5, fract((p.x + p.y) / 16.0));
		float nn = noise(p * 0.15) * 0.08 + noise(p * 1.3) * 0.04;
		c = mix(vec3(0.47, 0.70, 0.40), vec3(0.53, 0.76, 0.44), st) * (0.95 + nn);
	} else if (map_mode == 4) {
		// city: paving slabs
		vec2 t = fract(p / 6.0);
		float joint = step(0.96, max(t.x, t.y));
		float nn = noise(p * 0.2) * 0.08 + noise(p * 1.7) * 0.04;
		c = vec3(0.62, 0.63, 0.66) * (0.92 + nn) * (1.0 - joint * 0.18);
	} else if (map_mode == 5) {
		// the moon: grey dust with little craters
		float nn = noise(p * 0.03) * 0.25 + noise(p * 0.2) * 0.1 + noise(p * 1.5) * 0.05;
		vec2 cp = p / 23.0;
		vec2 ci = floor(cp);
		vec2 cf = fract(cp) - 0.5 - (vec2(hash(ci), hash(ci + 3.1)) - 0.5) * 0.5;
		float cr = 0.12 + 0.2 * hash(ci + 7.7);
		float d = length(cf);
		float crater = smoothstep(cr, cr * 0.7, d) * 0.22 - smoothstep(cr * 1.25, cr, d) * smoothstep(cr * 0.9, cr * 1.1, d) * 0.12;
		c = vec3(0.6, 0.6, 0.62) * (0.8 + nn - crater);
	} else if (map_mode == 6) {
		// Ghost Town: dusky purple-grey grass with darker patches and a few fallen leaves
		float nn = noise(p * 0.06) * 0.35 + noise(p * 0.5) * 0.12 + noise(p * 2.3) * 0.05;
		c = mix(vec3(0.17, 0.16, 0.25), vec3(0.26, 0.25, 0.35), nn);
		vec2 lc = floor(p * 0.9);
		float leaf = step(0.965, hash(lc)) * smoothstep(0.2, 0.1, length(fract(p * 0.9) - 0.5));
		c = mix(c, vec3(0.55, 0.22, 0.04), leaf * 0.8);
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
	if (ol_on) {
		vec2 q = abs(wpwp) / 300.0;
		if (ol_b.y > 0.5 && wpwp.x > 0.0) q.x *= 0.3;
		float a = atan(wpwp.y, wpwp.x);
		float sh = sin(2.0 * a + ol_a.z) * 0.4 + sin(3.0 * a + ol_a.w) * 0.4 + sin(5.0 * a + ol_b.x) * 0.2;
		float f = pow(pow(q.x, ol_a.x) + pow(q.y, ol_a.x), 1.0 / ol_a.x) / (1.0 - ol_a.y * (0.5 + 0.5 * sh));
		c = mix(c, out_col * (0.9 + noise(wpwp * 0.1) * 0.1), smoothstep(0.995, 1.02, f));
	}
	c *= 1.0 - 0.18 * wet;
	c = mix(c, vec3(0.93, 0.95, 0.98), snow * (0.85 + 0.15 * sin(p.x * 0.7) * sin(p.y * 0.6)));
	ALBEDO = c;
	ROUGHNESS = 0.95;
}

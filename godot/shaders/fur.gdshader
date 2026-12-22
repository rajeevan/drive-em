shader_type spatial;
render_mode cull_back;

// Soft matte fur with optional markings, worked out on the model itself so
// the pattern sticks to the animal: 0 plain, 1 tiger stripes, 2 giraffe spots.
uniform vec4 base : source_color = vec4(0.8, 0.6, 0.4, 1.0);
uniform vec4 mark : source_color = vec4(0.15, 0.1, 0.08, 1.0);
uniform int mode = 0;
uniform float scale = 1.0;
varying vec3 lp;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 45.164))) * 43758.5453); }

void vertex() {
	lp = VERTEX * scale;
}

void fragment() {
	vec3 c = base.rgb;
	if (mode == 1) {
		float s = sin(lp.x * 26.0 + sin(lp.y * 11.0) * 1.6 + lp.z * 4.0);
		float st = smoothstep(0.55, 0.7, s);
		c = mix(c, mark.rgb, st);
	} else if (mode == 2) {
		vec3 q = lp * 7.0;
		vec3 i = floor(q);
		float best = 9.0;
		for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
			vec3 o = vec3(float(x), float(y), float(z));
			vec3 cp = i + o + vec3(hash(i + o), hash(i + o + 3.1), hash(i + o + 7.7)) * 0.7 + 0.15;
			best = min(best, length(q - cp));
		}
		c = mix(mark.rgb, c, smoothstep(0.36, 0.42, best));
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
}

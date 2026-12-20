shader_type spatial;
render_mode cull_back;

// Tall boxes with rows of windows, worked out from the world position so
// any box size gets the same window size.
uniform vec4 wall : source_color = vec4(0.6, 0.65, 0.75, 1.0);
varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = wall.rgb;
	if (abs(wnorm.y) < 0.5) {
		float along = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
		vec2 g = vec2(along / 3.0, wpos.y / 3.6);
		vec2 f = fract(g);
		float win = step(0.18, f.x) * step(f.x, 0.82) * step(0.25, f.y) * step(f.y, 0.8);
		float lit = fract(sin(dot(floor(g), vec2(12.9898, 78.233))) * 43758.5453);
		vec3 glass = mix(vec3(0.25, 0.35, 0.5), vec3(1.0, 0.86, 0.55), step(0.82, lit));
		c = mix(c, glass, win * step(2.0, wpos.y));
		EMISSION = glass * win * step(0.82, lit) * 0.6;
	} else {
		c *= 0.8;
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
}

shader_type canvas_item;

uniform vec3 deep : source_color = vec3(0.12, 0.55, 0.88);
uniform vec3 shallow : source_color = vec3(0.38, 0.85, 0.97);
varying vec2 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 p = wpos;
	float w = sin(p.x * 0.35 + TIME * 1.3) * sin(p.y * 0.3 - TIME * 1.1);
	float sparkle = smoothstep(0.82, 0.98, sin(p.x * 1.7 + TIME * 2.0) * sin(p.y * 1.9 - TIME * 1.7));
	vec3 c = mix(deep, shallow, 0.5 + 0.25 * w);
	COLOR = vec4(c + sparkle * 0.25, 1.0);
}

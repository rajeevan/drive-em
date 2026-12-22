shader_type spatial;

// Kenney colour-map material with an optional repaint of one palette cell
// (the car body colour), plus a glossy clear-coat look and a flash for fun.
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 cell = vec4(-1.0);          // u0, v0, u1, v1 of the paint cell
uniform vec3 paint : source_color = vec3(1.0);
uniform float use_paint = 0.0;
uniform float ref_lum = 0.5;
uniform vec3 flash_col : source_color = vec3(1.0);
uniform float flash = 0.0;

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	bool body = UV.x >= cell.x && UV.x <= cell.z && UV.y >= cell.y && UV.y <= cell.w;
	if (use_paint > 0.5 && body) {
		float l = dot(c, vec3(0.299, 0.587, 0.114));
		c = paint * clamp(0.55 + 0.45 * l / ref_lum, 0.6, 1.25);
	}
	ALBEDO = mix(c, flash_col, flash * 0.6);
	EMISSION = flash_col * flash * 0.4;
	ROUGHNESS = body ? 0.22 : 0.5;
	SPECULAR = body ? 0.75 : 0.45;
	RIM = 0.3;
	RIM_TINT = 0.6;
}

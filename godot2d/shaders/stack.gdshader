shader_type canvas_item;

// The "3D look" for the flat 2D world. Every vertex carries, in its colour:
//   b = height above the ground (/ 32), a = kind (0 slice/roof, 0.5 shadow, 1 wall),
//   r = shade for slices, or r,g = the wall's outward normal for walls.
// Tall things lean towards the top of the screen (the camera is high up and a
// little behind the car) and away from the middle of the screen, so stacked
// slices and walls look solid and turn naturally with the camera.

global uniform vec2 cam_center;
global uniform vec2 cam_up;
global uniform float view_tilt;
global uniform float view_persp;
global uniform vec2 sun_dir;

uniform float lift = 0.0;           // hop height for things that jump
uniform vec4 paint = vec4(0.0);     // a > 0: repaint the magenta body colour
uniform vec4 flash = vec4(0.0);     // a = amount
uniform float fade = 1.0;

varying float shade;
varying float kind;

void vertex() {
	vec2 wp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	float k = COLOR.a;
	float h = COLOR.b * 32.0;
	vec2 off = vec2(0.0);
	shade = 1.0;
	kind = k;
	if (k > 0.25 && k < 0.75) {
		off = sun_dir * h;
	} else {
		h += lift;
		vec2 lean = cam_up * view_tilt + (wp - cam_center) * view_persp;
		off = lean * h;
		if (k > 0.75) {
			vec2 n = normalize(mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy) * (COLOR.rg * 2.0 - 1.0));
			if (dot(n, lean) > 0.0) {
				off = vec2(0.0);   // a wall facing away folds flat under its roof
			}
			shade = 0.8 - 0.22 * dot(n, normalize(sun_dir));
		} else {
			shade = COLOR.r;
		}
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp + off, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (kind > 0.25 && kind < 0.75) {
		COLOR = vec4(0.08, 0.12, 0.25, c.a * fade);   // the shadow group makes them see-through
	} else {
		if (paint.a > 0.0 && c.r > 0.12 && abs(c.r - c.b) < 0.16 * max(c.r, 0.3) && c.g < 0.45 * min(c.r, c.b)) {
			float l = (c.r + c.b) * 0.5;
			c.rgb = paint.rgb * clamp(0.35 + 0.95 * l, 0.5, 1.3);
		}
		c.rgb *= shade;
		c.rgb = mix(c.rgb, flash.rgb, flash.a * 0.6);
		COLOR = vec4(c.rgb, c.a * fade);
	}
}

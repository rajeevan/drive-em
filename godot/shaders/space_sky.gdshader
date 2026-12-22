shader_type sky;

// Black sky with stars for the Moon and Space race tracks: the Earth hangs
// over the Moon; in Space there are planets with rings. No textures needed.
uniform int mode = 0;   // 0 Moon, 1 Space

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x), mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x), mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}

float stars(vec3 d, float scale, float keep) {
	vec3 p = d * scale;
	vec3 i = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash3(i);
	return step(keep, h) * smoothstep(0.32, 0.0, length(f)) * (0.6 + 0.4 * fract(h * 91.0));
}

// a lit ball in the sky; returns colour in rgb and cover in a
vec4 planet(vec3 d, vec3 at, float rad, vec3 col, vec3 col2, vec3 light, float ring) {
	vec3 c = normalize(at);
	vec3 t1 = normalize(cross(c, vec3(0.0, 1.0, 0.0)));
	vec3 t2 = cross(t1, c);
	vec2 q = vec2(dot(d, t1), dot(d, t2)) / rad;
	float facing = dot(d, c);
	vec4 o = vec4(0.0);
	if (facing <= 0.0) return o;
	float r = length(q);
	if (r < 1.0) {
		vec3 n = normalize(t1 * q.x + t2 * q.y - c * sqrt(1.0 - r * r));
		float lit = clamp(dot(-n, light) * 0.85 + 0.25, 0.08, 1.0);
		float bands = noise3(vec3(q * 3.0, 1.0)) + 0.5 * noise3(vec3(q * 7.0, 4.0));
		vec3 base = mix(col, col2, smoothstep(0.75, 1.1, bands));
		o = vec4(base * lit, 1.0);
	}
	if (ring > 0.0) {
		vec2 rq = vec2(q.x, (q.y + q.x * 0.25) * 3.2);
		float rr = length(rq);
		bool behind = r < 1.0 && rq.y > 0.0;
		if (rr > 1.35 && rr < 2.1 && !behind) {
			float band = 0.6 + 0.4 * sin(rr * 30.0);
			o = vec4(mix(o.rgb, col2 * 1.1 * band, 0.85), 1.0);
		}
	}
	return o;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col;
	if (mode == 0) {
		col = mix(vec3(0.02, 0.025, 0.05), vec3(0.06, 0.07, 0.12), pow(1.0 - abs(d.y), 6.0));
	} else {
		float neb = noise3(d * 3.0) * 0.6 + noise3(d * 7.0) * 0.4;
		col = mix(vec3(0.03, 0.02, 0.08), vec3(0.22, 0.08, 0.32), smoothstep(0.45, 0.9, neb) * 0.7);
		col += vec3(0.02, 0.06, 0.12) * smoothstep(0.5, 1.0, noise3(d * 2.0 + 7.0));
	}
	col += vec3(1.0, 0.97, 0.9) * (stars(d, 150.0, 0.975) + 0.7 * stars(d, 320.0, 0.985));
	vec3 light = normalize(vec3(0.6, -0.5, 0.6));
	vec4 p;
	if (mode == 0) {
		p = planet(d, vec3(-0.5, 0.42, -0.9), 0.11, vec3(0.15, 0.4, 0.85), vec3(0.25, 0.65, 0.3), light, 0.0);
		col = mix(col, p.rgb + vec3(0.03, 0.06, 0.12), p.a);
	} else {
		p = planet(d, vec3(-0.6, 0.3, -0.8), 0.16, vec3(0.95, 0.62, 0.32), vec3(0.85, 0.45, 0.25), light, 1.0);
		col = mix(col, p.rgb, p.a);
		p = planet(d, vec3(0.75, 0.18, 0.5), 0.07, vec3(0.3, 0.75, 0.92), vec3(0.85, 0.95, 1.0), light, 0.0);
		col = mix(col, p.rgb, p.a);
		p = planet(d, vec3(0.3, 0.45, -0.85), 0.045, vec3(0.9, 0.42, 0.32), vec3(0.6, 0.25, 0.2), light, 0.0);
		col = mix(col, p.rgb, p.a);
		p = planet(d, vec3(-0.8, 0.12, 0.6), 0.09, vec3(0.62, 0.38, 0.9), vec3(0.95, 0.75, 1.0), light, 1.0);
		col = mix(col, p.rgb, p.a);
	}
	COLOR = col;
}

// Ground surfaces made in the shader from world position: grass, asphalt, paving slabs,
// concrete and stone. They never stretch and need no texture memory.
shader_type spatial;
render_mode cull_disabled;

uniform int kind = 0; // 0 grass, 1 asphalt, 2 paving, 3 concrete, 4 stone, 5 sand
uniform vec3 base : source_color = vec3(0.24, 0.36, 0.17);

varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 45758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int k = 0; k < 4; k++) { s += a * vnoise(p); p *= 2.07; a *= 0.5; } return s; }

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	vec3 c; float r = 0.9;
	if (kind == 0) {
		float n = fbm(p * 0.09), m = fbm(p * 0.6 + 7.0), d = vnoise(p * 3.1);
		c = mix(vec3(0.16, 0.25, 0.09), vec3(0.30, 0.42, 0.16), n);
		c = mix(c, vec3(0.38, 0.40, 0.18), smoothstep(0.62, 0.8, m) * 0.5);
		c *= 0.85 + 0.25 * d;
		r = 1.0;
	} else if (kind == 1) {
		float n = fbm(p * 0.35), g = hash(floor(p * 18.0));
		c = vec3(0.13, 0.135, 0.145) * (0.85 + 0.25 * n) + (g - 0.5) * 0.025;
		float patch = smoothstep(0.68, 0.72, fbm(p * 0.05 + 3.0));
		c = mix(c, c * 0.75, patch * 0.6);
		r = 0.82 + 0.1 * n;
	} else if (kind == 2) {
		vec2 t = p / vec2(1.0, 0.75); vec2 f = fract(t); vec2 id = floor(t);
		float joint = step(f.x, 0.05) + step(f.y, 0.06);
		float v = 0.42 + 0.1 * hash(id);
		c = vec3(v, v * 0.99, v * 0.97) * (0.9 + 0.15 * vnoise(p * 6.0));
		c = mix(c, vec3(0.2), clamp(joint, 0.0, 1.0) * 0.7);
	} else if (kind == 3) {
		vec2 f = fract(p / 6.0);
		float joint = step(f.x, 0.008) + step(f.y, 0.008);
		c = vec3(0.36, 0.365, 0.37) * (0.85 + 0.25 * fbm(p * 0.4)) * (0.95 + 0.1 * hash(floor(p / 6.0)));
		c = mix(c, vec3(0.18), clamp(joint, 0.0, 1.0) * 0.6);
	} else if (kind == 4) {
		vec2 t = p / 1.6; t.x += step(1.0, mod(floor(t.y), 2.0)) * 0.5; vec2 f = fract(t); vec2 id = floor(t);
		float joint = step(f.x, 0.05) + step(f.y, 0.05);
		float v = 0.5 + 0.12 * hash(id);
		c = vec3(v, v * 0.95, v * 0.86) * (0.9 + 0.15 * vnoise(p * 5.0));
		c = mix(c, vec3(0.25, 0.23, 0.2), clamp(joint, 0.0, 1.0) * 0.7);
		r = 0.8;
	} else {
		c = vec3(0.72, 0.58, 0.36) * (0.85 + 0.25 * fbm(p * 0.3));
	}
	ALBEDO = c;
	ROUGHNESS = r;
	METALLIC = 0.0;
}

// River and pond water: moving ripples, sky reflections and a darker, deeper body.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.03, 0.1, 0.14);
uniform vec3 shallow : source_color = vec3(0.08, 0.22, 0.26);

varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz; float t = TIME;
	vec2 n = vec2(
		sin(p.x * 0.9 + t * 1.1) * 0.5 + sin(p.y * 1.7 - t * 1.6 + p.x * 0.4) * 0.35 + sin((p.x + p.y) * 3.1 + t * 2.3) * 0.15,
		cos(p.y * 0.8 + t * 0.9) * 0.5 + sin(p.x * 1.4 + p.y * 0.6 + t * 1.8) * 0.35 + cos((p.x - p.y) * 2.7 - t * 2.1) * 0.15);
	NORMAL_MAP = normalize(vec3(n * 0.35 + 0.5, 1.0));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep, shallow, 0.3 + 0.2 * n.x);
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.5 + fres * 0.5;
}

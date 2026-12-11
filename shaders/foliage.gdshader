// Leaves and fronds that sway in the wind; each tree's own colour comes from the MultiMesh.
shader_type spatial;
render_mode cull_disabled;

uniform float sway = 0.06;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = o.x * 0.37 + o.z * 0.23;
	float hgt = max(0.0, VERTEX.y);
	VERTEX.x += sin(TIME * 1.3 + ph) * sway * hgt;
	VERTEX.z += cos(TIME * 0.9 + ph * 1.3) * sway * 0.7 * hgt;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = COLOR.rgb * 0.35;
}

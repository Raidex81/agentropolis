// Head and tail lights of the real vehicle models: white at the front, red at the back (vertex colour),
// glowing at night, a dull lens by day.
shader_type spatial;
global uniform float night;
void fragment() {
	ALBEDO = mix(vec3(0.75), COLOR.rgb * 0.6, 0.5);
	ROUGHNESS = 0.2;
	EMISSION = COLOR.rgb * mix(0.15, 4.5, night);
}

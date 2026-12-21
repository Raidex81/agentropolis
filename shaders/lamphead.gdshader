// A street lamp's lens: lit at night, a dull pale grey by day.
shader_type spatial;
global uniform float night;
void fragment() {
	ALBEDO = vec3(0.75, 0.74, 0.7);
	ROUGHNESS = 0.3;
	EMISSION = vec3(1.0, 0.86, 0.62) * 5.0 * night;
}

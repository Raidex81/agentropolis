// The pool of light a street lamp throws on the street and the pavement at night: a soft warm
// disc, brightest under the lamp, added on top of the ground. Invisible by day.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

global uniform float night;
global uniform float info_mode;
uniform vec3 color : source_color = vec3(1.0, 0.78, 0.5);
uniform float strength = 0.55;

void fragment() {
	if (night < 0.5 || info_mode > 0.5) discard;
	vec2 d = (UV - 0.5) * 2.0;
	float r = length(d * vec2(1.0, 1.25));
	float core = exp(-r * r * 6.0);
	float halo = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	float i = (core * 0.6 + halo * 0.55) * strength;
	ALBEDO = color * i;
}

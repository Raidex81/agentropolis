// A holographic billboard: a translucent sheet of light with scanlines, a moving sweep and edge glow.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

global uniform float cyber;
global uniform float night;
global uniform float info_mode;
uniform vec3 color : source_color = vec3(0.1, 0.9, 1.0);
uniform float seed = 0.0;

void fragment() {
	if (cyber < 0.5 || info_mode > 0.5) discard;
	vec2 uv = UV;
	float scan = 0.6 + 0.4 * sin(uv.y * 260.0 + TIME * 6.0);
	float sweep = smoothstep(0.08, 0.0, abs(fract(uv.y - TIME * 0.18 + seed) - 0.5));
	float edge = max(smoothstep(0.06, 0.0, min(uv.x, 1.0 - uv.x)), smoothstep(0.06, 0.0, min(uv.y, 1.0 - uv.y)));
	float grid = smoothstep(0.03, 0.0, abs(fract(uv.x * 12.0) - 0.5) - 0.47) * 0.25;
	float glitch = step(0.97, fract(sin(floor(TIME * 7.0 + seed) * 12.9898) * 43758.5)) * 0.5;
	float a = (0.12 + 0.18 * scan + sweep * 0.5 + edge * 0.9 + grid) * (1.0 - glitch) * mix(0.25, 1.0, night);
	ALBEDO = color * a * 1.6;
}

// Neon tubes and holographic signs of the cyberpunk look: colour from the vertex, bright enough
// to bloom, with a slow breathing and the odd flicker. Hidden when the classic look is chosen.
shader_type spatial;
render_mode unshaded, cull_disabled;

global uniform float cyber;
global uniform float night;
global uniform float info_mode;
uniform float seed = 0.0;
uniform float power = 3.2;

float h11(float p) { return fract(sin(p * 91.7 + seed * 7.3) * 43758.5453); }

void fragment() {
	if (cyber < 0.5 || info_mode > 0.5) discard;
	float t = TIME * 0.6 + seed;
	float breathe = 0.85 + 0.15 * sin(t * 2.0 + COLOR.a * 6.28);
	// a tube now and then stutters, like old neon
	float k = floor(TIME * 9.0);
	float flick = step(0.985, h11(k + floor(COLOR.a * 40.0))) * 0.75;
	float e = power * breathe * (1.0 - flick) * mix(0.55, 1.0, night);
	ALBEDO = COLOR.rgb * e;
}

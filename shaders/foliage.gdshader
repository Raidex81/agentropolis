// Leaves and fronds that sway in the wind; each tree's own colour comes from the MultiMesh.
// The crowns read as masses of leaves: clumps lit unevenly, dark gaps between them, sunlit tips
// and a ragged outline where leaves thin out at the edge.
shader_type spatial;
render_mode cull_disabled;

uniform float sway = 0.06;
uniform float ragged = 1.0;   // 0 for fronds (keep their shape)

varying vec3 lp;
varying vec3 wpos;

float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = o.x * 0.37 + o.z * 0.23;
	float hgt = max(0.0, VERTEX.y);
	// lumpy crowns: push the surface in and out a little
	float bump = (n3(VERTEX * 2.2 + o * 0.1) - 0.5) * 0.35 * ragged;
	VERTEX += NORMAL * bump;
	VERTEX.x += sin(TIME * 1.3 + ph) * sway * hgt;
	VERTEX.z += cos(TIME * 0.9 + ph * 1.3) * sway * 0.7 * hgt;
	lp = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float clump = n3(lp * 3.1);
	float leaf = n3(lp * 14.0 + 3.7);
	float fine = n3(lp * 37.0);
	// leaves thin out towards the outline: cut holes there so the silhouette is ragged
	float edge = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	if (ragged > 0.5 && leaf * 0.7 + fine * 0.3 < edge * 0.75 - 0.08) discard;
	vec3 c = COLOR.rgb;
	c *= 0.35 + 0.8 * clump;                       // clumps in light and in deep shade
	c *= 0.8 + 0.35 * leaf;                        // single leaves
	c = mix(c, c * vec3(1.15, 1.2, 0.8), smoothstep(0.65, 0.9, fine) * 0.6);   // fresh, yellower tips
	ALBEDO = c;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = c * vec3(0.5, 0.6, 0.25);
	// leaf facets catch the light differently
	NORMAL = normalize(NORMAL + (vec3(n3(lp * 9.0), n3(lp * 9.0 + 11.0), n3(lp * 9.0 + 23.0)) - 0.5) * 0.9 * ragged);
}

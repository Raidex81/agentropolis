// Glass curtain walls drawn entirely in the shader: mullions, floor slabs and offices lit
// floor by floor. No textures to load, so every building costs almost nothing in memory.
// UV is in metres (x: around the building, y: height), set by the mesh builder.
shader_type spatial;
render_mode cull_disabled;

global uniform float info_mode;
global uniform float focus_on;

uniform vec3 tint : source_color = vec3(0.45, 0.52, 0.6);
uniform vec3 cat_color : source_color = vec3(0.6);
uniform float lit = 0.5;
uniform float seed = 0.0;
uniform float style = 0.0;      // 0 grid, 1 ribbon bands, 2 vertical fins
uniform float focused = 0.0;    // 1 = part of what is selected
uniform float glow_boost = 1.0;

varying vec3 wn;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 13.73) * 43758.5453); }

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 alb; float met; float rough; vec3 em = vec3(0.0);
	if (abs(wn.y) > 0.6) {
		// roof: gravel with a few darker patches
		vec2 g = floor(UV * 9.0);
		float n = h21(g) * 0.5 + h21(floor(UV * 1.3)) * 0.5;
		alb = vec3(0.30, 0.31, 0.33) * (0.8 + 0.4 * n);
		met = 0.0; rough = 0.95;
	} else {
		float colw = style > 1.5 ? 1.05 : (style > 0.5 ? 3.0 : 1.55);
		float flh = 1.45;
		vec2 cell = vec2(UV.x / colw, UV.y / flh);
		vec2 f = fract(cell);
		vec2 id = floor(cell);
		float mw = style > 1.5 ? 0.16 : 0.07;
		float mull = step(f.x, mw) + step(1.0 - mw * 0.5, f.x);
		float slab = (style > 0.5 && style < 1.5) ? step(f.y, 0.42) : step(f.y, 0.13);
		float frame = clamp(mull + slab, 0.0, 1.0);
		float floor_on = step(h21(vec2(id.y, floor(id.x / 4.0)) + 0.17), lit);
		float on = floor_on * step(h21(id + 3.1), 0.82);
		float refl = 0.75 + 0.25 * h21(vec2(id.x * 0.37, id.y * 1.7));
		vec3 glass = tint * 0.42 * refl + vec3(0.015);
		vec3 framec = style > 1.5 ? vec3(0.78, 0.8, 0.82) : vec3(0.2, 0.22, 0.25);
		alb = mix(glass, framec, frame);
		met = mix(0.9, 0.45, frame);
		rough = mix(0.06, 0.45, frame);
		float warm = h21(id + 7.7);
		vec3 lc = mix(vec3(1.0, 0.76, 0.48), vec3(0.78, 0.88, 1.0), step(0.62, warm));
		em = (1.0 - frame) * on * lc * (0.6 + 0.5 * h21(id + 1.3)) * 0.85 * glow_boost;
	}
	if (info_mode > 0.5) {
		alb = mix(alb * 0.2, cat_color, 0.8);
		em = cat_color * 0.45;
		met = 0.0; rough = 0.6;
	}
	if (focus_on > 0.5 && focused < 0.5) {
		alb *= 0.28; em *= 0.12;
	}
	ALBEDO = alb;
	METALLIC = met;
	ROUGHNESS = rough;
	EMISSION = em;
}

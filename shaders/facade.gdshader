// Glass curtain walls drawn entirely in the shader: mullions, floor slabs and offices lit
// floor by floor. No textures to load, so every building costs almost nothing in memory.
// UV is in metres (x: around the building, y: height), set by the mesh builder.
shader_type spatial;
render_mode cull_disabled;

global uniform float info_mode;
global uniform float focus_on;
global uniform float night;

uniform vec3 tint : source_color = vec3(0.45, 0.52, 0.6);
uniform vec3 cat_color : source_color = vec3(0.6);
uniform float lit = 0.5;
uniform float seed = 0.0;
uniform float style = 0.0;      // 0 grid, 1 ribbon bands, 2 vertical fins
uniform float focused = 0.0;    // 1 = part of what is selected
uniform float glow_boost = 1.0;
uniform sampler2D roof_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_roof_tex = false;
uniform sampler2D wall_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_wall_tex = false;
uniform vec3 wall_tint : source_color = vec3(1.0);
// real facades (textures/facade_*): colour, normal, and R roughness / G window / B metallic
uniform sampler2D f_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D f_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D f_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_photo = false;
uniform vec2 f_tile = vec2(6.2, 5.8);   // metres covered by one texture (4 bays x 4 floors)
uniform vec3 photo_tint : source_color = vec3(1.0);
global uniform float cyber;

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
		alb = has_roof_tex ? texture(roof_tex, UV / 5.0).rgb * (0.85 + 0.25 * h21(floor(UV * 0.4))) : vec3(0.30, 0.31, 0.33) * (0.8 + 0.4 * n);
		met = 0.0; rough = 0.9;
	} else if (has_photo) {
		vec2 tuv = vec2(UV.x / f_tile.x, -UV.y / f_tile.y);
		vec3 orm = texture(f_orm, tuv).rgb;
		alb = texture(f_alb, tuv).rgb;
		float winm = smoothstep(0.4, 0.7, orm.g);
		alb = mix(alb * photo_tint, alb, winm);
		// each building has its own glass tint
		alb = mix(alb, alb * (tint * 1.6 + 0.25), winm * 0.12);
		rough = orm.r; met = orm.b;
		NORMAL_MAP = texture(f_nrm, tuv).rgb;
		NORMAL_MAP_DEPTH = 0.8;
		// rooms lit at night: one window per bay and floor
		vec2 id = floor(vec2(UV.x / f_tile.x * 4.0, UV.y / f_tile.y * 4.0));
		float floor_on = step(h21(vec2(id.y, floor(id.x / 3.0)) + 0.17), lit);
		float on = floor_on * step(h21(id + 3.1), 0.55);
		float pick = h21(id + 7.7);
		vec3 lc = pick < 0.6 ? vec3(1.0, 0.74, 0.45) : (pick < 0.85 ? vec3(0.8, 0.9, 1.0) : (pick < 0.93 ? vec3(1.0, 0.25, 0.75) : vec3(0.2, 0.9, 1.0)));
		if (cyber < 0.5 && pick >= 0.85) lc = vec3(1.0, 0.8, 0.55);
		// a room is brighter near its ceiling and has a little structure inside
		vec2 cf = fract(vec2(UV.x / f_tile.x * 4.0, UV.y / f_tile.y * 4.0));
		// a lit room: brighter under the ceiling, furniture and people darker against the light lower down,
		// curtains or blinds dimming some of them
		float room = 0.35 + 0.65 * smoothstep(0.1, 0.9, cf.y);
		room *= 1.0 - 0.55 * step(0.55, h21(id + 9.1)) * smoothstep(0.45, 0.2, cf.y) * step(0.3, fract(cf.x * 2.0 + pick));
		float dim = mix(0.25, 1.0, step(0.35, h21(id + 4.4)));
		em = winm * on * lc * room * dim * (0.35 + 0.4 * h21(id + 1.3)) * glow_boost * night * 0.75;
		alb = mix(alb, alb * 0.35, winm * on * night);
	} else {
		bool punched = style > 2.5;                  // walls of brick or plaster with windows cut in
		float colw = punched ? 1.9 : (style > 1.5 ? 1.05 : (style > 0.5 ? 3.0 : 1.55));
		float flh = punched ? 1.6 : 1.45;
		vec2 cell = vec2(UV.x / colw, UV.y / flh);
		vec2 f = fract(cell);
		vec2 id = floor(cell);
		vec2 fw = max(fwidth(cell), vec2(1e-4));
		float frame;
		if (punched) {
			// a window in the middle of each bay, with soft (antialiased) edges
			vec2 dd = abs(f - vec2(0.5, 0.55));
			vec2 hw = vec2(0.26, 0.28);
			vec2 e = smoothstep(hw - fw, hw + fw, dd);
			frame = max(e.x, e.y);
		} else {
			float mw = style > 1.5 ? 0.09 : 0.04;
			float dx = min(f.x, 1.0 - f.x);
			float mull = 1.0 - smoothstep(mw - fw.x, mw + fw.x, dx);
			float sh = (style > 0.5 && style < 1.5) ? 0.42 : 0.13;
			float slab = 1.0 - smoothstep(sh - fw.y, sh + fw.y, f.y);
			frame = clamp(mull + slab, 0.0, 1.0);
		}
		float floor_on = step(h21(vec2(id.y, floor(id.x / 4.0)) + 0.17), lit);
		float on = floor_on * step(h21(id + 3.1), 0.82);
		float refl = 0.8 + 0.2 * h21(vec2(id.x * 0.37, id.y * 1.7));
		vec3 glass = tint * 0.22 * refl + vec3(0.01, 0.012, 0.016);
		vec3 framec;
		if (punched) framec = has_wall_tex ? texture(wall_tex, UV / 3.0).rgb * wall_tint : wall_tint * 0.6;
		else framec = style > 1.5 ? vec3(0.72, 0.74, 0.76) : vec3(0.16, 0.17, 0.19);
		alb = mix(glass, framec, frame);
		met = mix(punched ? 0.3 : 0.78, punched ? 0.0 : 0.45, frame);
		rough = mix(0.06, punched ? 0.85 : 0.4, frame);
		// far away the pattern melts into its average colour instead of shimmering
		float far = smoothstep(0.25, 0.7, max(fw.x, fw.y));
		vec3 avg = mix(glass, framec, punched ? 0.75 : 0.25);
		alb = mix(alb, avg, far);
		float warm = h21(id + 7.7);
		vec3 lc = mix(vec3(1.0, 0.76, 0.48), vec3(0.78, 0.88, 1.0), step(0.62, warm));
		float win = (1.0 - frame) * (1.0 - far * 0.5);
		em = win * on * lc * (0.6 + 0.5 * h21(id + 1.3)) * 0.85 * glow_boost * mix(0.0, 1.0, night);
		alb += win * on * (1.0 - night) * vec3(0.04, 0.036, 0.03);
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

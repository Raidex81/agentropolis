// Photo materials (CC0 textures from Poly Haven) projected from the world, so they never stretch:
// flat ground uses its x/z position, walls use the side the surface faces (triplanar).
// A second, rotated and larger sample is blended in by a slow noise so the tiling never shows.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 6.0;            // metres per texture tile
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_strength = 1.0;
uniform float rough_scale = 1.0;
uniform float wettable = 0.0;       // 1 for streets, pavements and squares: they shine after the rain
global uniform float wet;

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 45758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec4 tri(sampler2D t, vec2 uv) {
	// two samples: the tile, and a rotated larger one, blended by a slow noise (no visible repetition)
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.43 + 0.37;
	float k = smoothstep(0.3, 0.7, vnoise(uv * 0.21));
	return mix(texture(t, uv), texture(t, uv2), k * 0.6);
}

void fragment() {
	vec3 an = abs(wn);
	vec2 uv;
	if (an.y > 0.6) uv = wp.xz / tile;
	else if (an.x > an.z) uv = vec2(wp.z, wp.y) / tile;
	else uv = vec2(wp.x, wp.y) / tile;
	vec3 c = tri(albedo_tex, uv).rgb;
	float big = vnoise(wp.xz * 0.02);   // large patches of slightly different colour, like a real place
	c *= tint * (0.9 + 0.2 * big);
	float rough = clamp(tri(rough_tex, uv).g * rough_scale, 0.04, 1.0);
	float nd = normal_strength;
	float w = wet * wettable * step(0.6, an.y);
	if (w > 0.0) {
		// rain-soaked: darker, glossy, with mirror-like puddles that reflect the neon
		float pud = smoothstep(0.52, 0.66, vnoise(wp.xz * 0.18) * 0.75 + vnoise(wp.xz * 1.1) * 0.25);
		c *= mix(1.0, 0.62, w * (0.5 + 0.5 * pud));
		rough = mix(rough, 0.22, w * 0.7);
		rough = mix(rough, 0.02, w * pud);
		nd *= 1.0 - w * pud * 0.9;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	NORMAL_MAP = tri(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = nd;
	METALLIC = 0.0;
}

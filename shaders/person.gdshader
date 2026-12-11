// People walking: one shared body mesh, animated on the graphics card. Each vertex knows which
// body part it belongs to (UV2.x) and swings around the hip, knee or shoulder, so hundreds of
// people walk with real legs and arms for the cost of a handful of draw calls.
// Instance colour = top (shirt, coat); INSTANCE_CUSTOM: r phase, g speed, b walking 0..1, a skin tone.
shader_type spatial;

varying float part;
varying float sub;
varying vec4 custom;

mat3 rot_x(float a) { float c = cos(a), s = sin(a); return mat3(vec3(1, 0, 0), vec3(0, c, s), vec3(0, -s, c)); }

void vertex() {
	part = UV2.x; sub = UV2.y; custom = INSTANCE_CUSTOM;
	float ph = INSTANCE_CUSTOM.r * 6.2832 + TIME * (4.2 + INSTANCE_CUSTOM.g * 3.0);
	float walk = INSTANCE_CUSTOM.b;
	vec3 v = VERTEX; vec3 n = NORMAL;
	if (part > 0.5 && part < 2.5) {           // legs: 1 left, 2 right
		float sg = part < 1.5 ? 1.0 : -1.0;
		float s = sin(ph) * sg;
		if (v.y < 0.5) {                        // knee bends as the leg swings back
			float k = max(0.0, -sin(ph + 0.9) * sg) * 0.9 * walk;
			mat3 r = rot_x(k);
			v = r * (v - vec3(0, 0.5, 0)) + vec3(0, 0.5, 0); n = r * n;
		}
		mat3 h = rot_x(-s * 0.42 * walk);
		v = h * (v - vec3(0, 0.93, 0)) + vec3(0, 0.93, 0); n = h * n;
	} else if (part > 2.5 && part < 4.5) {    // arms: 3 left, 4 right (opposite to the leg on their side)
		float sg = part < 3.5 ? -1.0 : 1.0;
		float s = sin(ph) * sg;
		if (v.y < 1.15) {                       // elbows bend a little
			mat3 e = rot_x(-0.25 - max(0.0, s) * 0.3 * walk);
			v = e * (v - vec3(0, 1.15, 0)) + vec3(0, 1.15, 0); n = e * n;
		}
		mat3 sh = rot_x(-s * 0.38 * walk);
		v = sh * (v - vec3(0, 1.42, 0)) + vec3(0, 1.42, 0); n = sh * n;
	}
	v.y += abs(cos(ph)) * 0.035 * walk;      // the body rises with each step
	VERTEX = v; NORMAL = n;
}

float h11(float x) { return fract(sin(x * 91.7) * 43758.5453); }

void fragment() {
	vec3 skin = mix(vec3(0.93, 0.74, 0.6), vec3(0.36, 0.22, 0.14), custom.a);
	vec3 pants_choices[5] = vec3[](vec3(0.12, 0.16, 0.26), vec3(0.08, 0.08, 0.09), vec3(0.42, 0.36, 0.26), vec3(0.24, 0.25, 0.28), vec3(0.2, 0.27, 0.4));
	vec3 hair_choices[4] = vec3[](vec3(0.07, 0.05, 0.04), vec3(0.22, 0.13, 0.07), vec3(0.55, 0.42, 0.24), vec3(0.4, 0.4, 0.4));
	vec3 pants = pants_choices[int(h11(custom.r * 13.0) * 4.99)];
	vec3 hair = hair_choices[int(h11(custom.r * 29.0) * 3.99)];
	vec3 c; float r = 0.8;
	if (part > 4.5 && part < 5.5) { c = skin; r = 0.6; }               // head, neck
	else if (part > 5.5) { c = hair; r = 0.7; }                         // hair
	else if (part > 0.5 && part < 2.5) { c = sub > 0.5 ? vec3(0.06) : pants; r = sub > 0.5 ? 0.4 : 0.85; }   // legs, shoes
	else if (part > 2.5 && part < 4.5) { c = sub > 0.5 ? skin : COLOR.rgb; }  // sleeves, hands
	else { c = sub > 0.5 ? COLOR.rgb * 0.55 : COLOR.rgb; }              // body (belt darker)
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.3;
}

// Shared by props.gdshader and outdoor_props.gdshader.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.5;
uniform float grain = 1.0;
uniform vec3 wall_tint = vec3(1.0); // local stone
uniform vec3 grass_dark = vec3(0.085, 0.108, 0.036);
uniform vec3 grass_light = vec3(0.150, 0.158, 0.058);
uniform float snow = 0.0;
#ifdef ALWAYS_OUTDOORS
const float outdoors = 1.0;
#else
instance uniform float outdoors = 0.0; // 1 on things that snow can settle on
#endif

varying vec3 opos;
varying vec3 onrm;
varying float kind;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Coursed stones or slates: x is the tone of this stone, y is 1 on the stone and 0 in the joint.
vec2 courses(vec2 p, vec2 size, float joint) {
	float row = floor(p.y / size.y);
	float shift = hash(vec2(row, 3.0)) * size.x;
	float col = floor((p.x + shift) / size.x);
	float w = size.x * (0.55 + 0.45 * hash(vec2(col, row)));
	vec2 f = vec2(mod(p.x + shift, size.x), mod(p.y, size.y));
	float inside = smoothstep(0.0, joint, f.y) * smoothstep(0.0, joint, size.y - f.y);
	inside *= smoothstep(0.0, joint, abs(f.x - w)) * smoothstep(0.0, joint, f.x);
	return vec2(hash(vec2(col + (f.x > w ? 0.5 : 0.0), row)), inside);
}

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	kind = UV.x;
	if (kind > 3.5) { // a body: the grain stays on the cloth while the limbs bend
		opos = CUSTOM0.xyz;
	}
}

float tri(vec3 p, vec3 w, float s) {
	return texture(noise_tex, p.zy * s).r * w.x + texture(noise_tex, p.xz * s).r * w.y + texture(noise_tex, p.xy * s).r * w.z;
}

void fragment() {
	vec3 w = pow(abs(onrm), vec3(4.0));
	w /= w.x + w.y + w.z;
	float coarse = tri(opos, w, 0.17);
	float fine = tri(opos, w, 0.9);
	float grit = tri(opos, w, 3.1);
	vec3 col = COLOR.rgb;
	float mottled = 0.30 + 0.62 * coarse + 0.50 * fine + 0.30 * grit;
	col *= mix(1.0, mottled, grain);
	float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.0, 1.0);
	float fade = 1.0 - smoothstep(60.0, 180.0, length(VERTEX));
	if (kind > 0.5 && kind < 1.5) {
		vec2 face = abs(onrm.x) > abs(onrm.z) ? opos.zy : opos.xy;
		vec2 s = courses(face + (fine - 0.5) * 0.10, vec2(0.62, 0.27), 0.035);
		col *= mix(1.0, mix(0.50, 0.74 + 0.50 * s.x, s.y), fade);
		col = mix(col, col * vec3(0.55, 0.60, 0.48), smoothstep(1.6, 0.0, opos.y + coarse) * 0.7) * wall_tint;
	} else if (kind > 1.5 && kind < 2.5) {
		vec2 face = abs(onrm.x) > 0.3 ? opos.zy : opos.xy;
		vec2 s = courses(face, vec2(0.36, 0.17), 0.02);
		col *= mix(1.0, mix(0.45, 0.70 + 0.60 * s.x, s.y), fade);
		col = mix(col, vec3(0.11, 0.115, 0.05), smoothstep(0.58, 0.72, coarse) * 0.6);
	} else if (kind > 2.5 && kind < 3.5) {
		vec3 turf = mix(grass_dark * 0.86, grass_light * 0.92, fine);
		col = mix(col, turf * (0.55 + 0.7 * grit), smoothstep(0.52, 0.80, up + (coarse - 0.5) * 0.7));
	}
	col *= mix(1.0, 0.76, wetness * 0.8);
	float white = snow * outdoors * smoothstep(0.55, 0.85, up + (coarse - 0.5) * 0.35);
	col = mix(col, vec3(0.70, 0.74, 0.80), white * 0.92);
	ALBEDO = col;
	ROUGHNESS = clamp(COLOR.a - wetness * up * 0.35 + (grit - 0.5) * 0.12, 0.08, 1.0);
	SPECULAR = 0.35;
}

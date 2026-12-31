shader_type spatial;
// Weapons: colour and roughness come with each point, so do how metallic it is, its grain, how much sky
// it sees and how far its edge is worn. The grain itself is drawn here.
// UV = (metallic, grain: 0 metal, 1 wood, 2 plastic, 3 smooth, 4 cloth, 5 leather), UV2 = (sky seen, wear)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float wear = 1.0;
uniform vec3 cloth = vec3(0.4, 0.38, 0.28);
varying vec3 at;
varying vec3 dir;
varying flat float grain;

void vertex() {
	at = VERTEX;
	dir = abs(NORMAL);
	grain = UV.y;
}

float around(float scale) { // the noise laid on from three sides
	vec3 w = pow(dir, vec3(4.0));
	w /= w.x + w.y + w.z;
	return texture(noise_tex, at.zy * scale).r * w.x + texture(noise_tex, at.xz * scale).r * w.y + texture(noise_tex, at.xy * scale).r * w.z;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float rough = COLOR.a;
	float metal = UV.x;
	float seen = UV2.x;
	float broad = around(1.7);
	float fine = around(23.0);
	if (grain < 0.5) {
		rough = clamp(rough + (fine - 0.5) * 0.10 + (broad - 0.5) * 0.22, 0.12, 0.95);
		col *= 0.82 + 0.36 * broad;
		// Edges rubbed down to bright steel, more where the noise is high
		float rub = smoothstep(0.42, 0.80, UV2.y * smoothstep(0.30, 0.72, broad * 0.6 + fine * 0.4)) * wear;
		col = mix(col, vec3(0.26, 0.25, 0.235), rub * 0.42);
		metal = mix(metal, 0.95, rub);
		rough = mix(rough, 0.34, rub * 0.7);
	} else if (grain < 1.5) {
		// Growth rings: long streaks along the weapon, bent by slow noise
		float bend = texture(noise_tex, vec2(at.z * 0.5, at.y * 1.2 + at.x)).r;
		float ring = texture(noise_tex, vec2(at.z * 0.32 + 0.3, at.y * 13.0 + at.x * 9.0 + bend * 0.7)).r;
		float pore = texture(noise_tex, vec2(at.z * 3.0, (at.y + at.x * 0.8) * 60.0)).r;
		col *= mix(0.62, 1.25, smoothstep(0.2, 0.8, ring)) * (0.72 + 0.46 * pore) * (0.75 + 0.45 * broad);
		rough = clamp(rough + (pore - 0.5) * 0.30, 0.2, 0.9);
		float rub = smoothstep(0.45, 1.0, UV2.y * (0.5 + 0.8 * fine)) * wear;
		col = mix(col, col * 1.9 + 0.02, rub * 0.6);
	} else if (grain < 2.5) {
		float speck = around(95.0);
		rough = clamp(rough + (speck - 0.5) * 0.35, 0.2, 0.98);
		col *= 0.80 + 0.30 * broad + 0.16 * speck;
		col += col * smoothstep(0.4, 1.0, UV2.y) * 0.9 * wear;
	}
	else if (grain > 4.5) { // soft leather: fine creases, rubbed pale and smooth in patches
		float crease = around(38.0);
		col *= mix(0.80, 1.18, smoothstep(0.30, 0.68, crease)) * (0.75 + 0.5 * broad);
		rough = clamp(rough + (crease - 0.5) * 0.4, 0.3, 0.95);
	} else if (grain > 3.5) { // a coarse weave with softer, paler patches
		vec2 thread = dir.x > dir.y && dir.x > dir.z ? at.zy : (dir.y > dir.z ? at.xz : at.xy);
		vec2 weave = sin(thread * 5200.0);
		float near = 1.0 - smoothstep(0.35, 0.8, length(VERTEX));
		col = cloth * (0.70 + 0.55 * broad) * (1.0 + weave.x * weave.y * 0.16 * near) * (0.85 + 0.3 * fine);
	}
	// Dirt keeps in the corners
	float corner = smoothstep(0.75, 0.15, seen);
	col = mix(col, vec3(0.030, 0.026, 0.020), corner * 0.45 * step(grain, 2.5));
	rough = mix(rough, 0.92, corner * 0.6);
	ALBEDO = col;
	METALLIC = metal * (1.0 - corner * 0.6);
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	AO = seen;
	AO_LIGHT_AFFECT = 0.45;
}

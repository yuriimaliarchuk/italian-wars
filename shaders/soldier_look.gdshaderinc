// Матеріали бійця: сукно, розрізи на рукавах, лати, шкіра, кінська шерсть.
varying vec4 v_col;
varying vec3 v_obj;
varying float v_pat;
varying float v_metal;
varying float v_rough;
varying float v_seed;
varying vec3 v_tint;
float h31(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
vec3 look(out float rough, out float metal) {
	int pat = int(v_pat + 0.5);
	vec3 c = pow(v_col.rgb, vec3(2.2));
	// армії ще без одностроїв: кольори загону видно, але кожен убраний по-своєму
	vec3 own = fract(v_seed * 19.0) < 0.5 ? vec3(0.115, 0.070, 0.036) : (fract(v_seed * 23.0) < 0.5 ? vec3(0.235, 0.180, 0.105) : vec3(0.045, 0.046, 0.055));
	vec3 dye = mix(v_tint, own, 0.04 + 0.50 * step(0.84, fract(v_seed * 7.7))) * (0.95 + 0.45 * fract(v_seed * 31.0));
	if (pat == 1) {
		float st = smoothstep(0.35, 0.65, abs(fract((atan(v_obj.z, v_obj.x) * 1.9) + v_obj.y * 0.6) - 0.5) * 2.0);
		dye = mix(dye, mix(vec3(0.52, 0.42, 0.24), dye * 0.30, step(0.5, fract(v_seed * 11.0))), st * 0.75);
	} else if (pat == 5) {
		dye *= mix(1.0, 0.55, step(0.5, fract(v_obj.z * 2.2)) * step(0.5, fract(v_obj.y * 2.4 + 0.2)));
	}
	c = mix(c, dye * c * 2.6, v_col.a);
	if (pat == 4) {
		float k = fract(v_seed * 5.3);
		vec3 coat = k < 0.4 ? vec3(0.105, 0.045, 0.018) : (k < 0.65 ? vec3(0.022, 0.015, 0.012) : (k < 0.85 ? vec3(0.20, 0.105, 0.045) : vec3(0.36, 0.34, 0.30)));
		c = coat * (c / vec3(0.268, 0.119, 0.047));
	}
	if (pat == 6) {
		float k = fract(v_seed * 61.0);
		c = k < 0.5 ? vec3(0.045, 0.024, 0.012) : (k < 0.75 ? vec3(0.13, 0.065, 0.025) : (k < 0.9 ? vec3(0.012, 0.010, 0.009) : vec3(0.22, 0.20, 0.17)));
	}
	float n = h31(floor(v_obj * 170.0)) * 0.5 + h31(floor(v_obj * 60.0)) * 0.5;
	c *= 0.86 + 0.28 * n;
	c *= mix(0.72, 1.0, smoothstep(0.0, 0.75, v_obj.y));       // пил і бруд знизу
	rough = clamp(v_rough + (n - 0.5) * 0.25 * v_metal, 0.12, 1.0);
	metal = v_metal * 0.38;          // повний метал без неба над собою чорніє
	if (v_metal > 0.5) { c = mix(c, vec3(dot(c, vec3(0.333))) * vec3(1.12, 1.06, 0.98), 0.7) * 1.25; rough = max(rough, 0.34); }
	return c;
}

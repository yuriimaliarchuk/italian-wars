shader_type spatial;
render_mode cull_disabled;
// Море біля берега: мілке — прозоріше й піщане, далі синьо-сіре; піна набігає на край.
uniform float edge = 0.0;        // x краю води
uniform float tm = 0.0;
varying vec3 wp;
float hs(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hs(i), hs(i + vec2(1, 0)), f.x), mix(hs(i + vec2(0, 1)), hs(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = edge - wp.x + sin(wp.z * 0.06 + tm * 0.25) * 2.2 + sin(wp.z * 0.021) * 3.0;      // скільки метрів від берега
	float far = smoothstep(60.0, 260.0, length(VERTEX));
	vec3 c = mix(vec3(0.15, 0.17, 0.135), vec3(0.055, 0.115, 0.135), smoothstep(2.0, 60.0, d));
	float n1 = vn(wp.xz * 0.16 + vec2(tm * 0.10, 0.0)) * 0.6 + vn(wp.xz * 0.55 - vec2(0.0, tm * 0.12)) * 0.4;
	float roll = sin(d * 0.26 + tm * 0.7 + vn(vec2(wp.z * 0.035, 3.0)) * 9.0) * 0.5 + 0.5;
	float foam = smoothstep(0.72, 1.0, roll) * smoothstep(0.46, 0.72, n1) * smoothstep(50.0, 4.0, d) * 0.55;
	foam = max(foam, smoothstep(3.5, 0.3, abs(d - 1.2 - n1 * 2.0)) * (0.25 + n1 * 0.5));
	// далі від берега — баранці й тіні хвиль смугами: рівна вода виглядала фарбованою дошкою
	float seaway = smoothstep(25.0, 120.0, d), w1 = vn(vec2(wp.x * 0.050 + tm * 0.10, wp.z * 0.014)), w2 = vn(vec2(wp.x * 0.17 + tm * 0.22, wp.z * 0.06) + 9.0);
	c *= 0.78 + 0.34 * w1 + 0.20 * w2 * (1.0 - 0.6 * far);
	c = mix(c, vec3(0.16, 0.22, 0.24), smoothstep(150.0, 900.0, length(VERTEX)) * 0.55);      // під небом на обрії світліша
	foam = max(foam, seaway * smoothstep(0.71, 0.84, w1 * 0.45 + w2 * 0.35 + vn(wp.xz * vec2(0.42, 0.13) + vec2(tm * 0.35, 2.0)) * 0.20) * 0.60);
	ALBEDO = mix(c, vec3(0.72, 0.72, 0.66), clamp(foam, 0.0, 1.0));
	vec3 n = normalize(vec3(cos(wp.x * 0.34 + tm) * 0.06 + cos(wp.x * 0.9 + wp.z * 0.5 + tm * 1.7) * 0.03, 1.0, sin(wp.z * 0.41 + tm * 0.8) * 0.04) * vec3(1.0 - far, 1.0, 1.0 - far));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.22, 0.9, clamp(foam, 0.0, 1.0)); SPECULAR = 0.45;
	ALPHA = smoothstep(-0.5, 5.0, d) * 0.96;
}

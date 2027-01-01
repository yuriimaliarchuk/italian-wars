shader_type spatial;
render_mode cull_disabled;
// Річка після зливи: каламутна, швидка; на броді мілка, видно рінь і піну.
varying float ford;
float hs(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hs(i), hs(i + vec2(1, 0)), f.x), mix(hs(i + vec2(0, 1)), hs(i + vec2(1, 1)), f.x), f.y); }
void vertex() { ford = COLOR.r; }
void fragment() {
	float mid = 1.0 - abs(UV.y * 2.0 - 1.0);
	float run = TIME * (1.2 + 1.6 * mid);
	vec2 q = vec2(UV.x - run, UV.y * 26.0);
	float n1 = vn(q * vec2(0.16, 0.45)), n2 = vn(q * vec2(0.5, 1.3) + 7.0);
	vec3 deep = mix(vec3(0.085, 0.080, 0.050), vec3(0.135, 0.122, 0.078), n1);
	vec3 c = mix(deep, vec3(0.235, 0.215, 0.160), ford * 0.75);
	float foam = smoothstep(0.66, 0.92, n1 * 0.45 + n2 * 0.55 + ford * 0.16) * (0.10 + 0.50 * ford);
	foam = max(foam, smoothstep(0.20, 0.10, mid) * smoothstep(0.45, 0.8, n2) * 0.45);
	ALBEDO = mix(c, vec3(0.60, 0.59, 0.53), foam);
	vec3 n = normalize(vec3((n1 - 0.5) * 0.30, 1.0, (n2 - 0.5) * 0.24));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.34, 0.8, foam); SPECULAR = 0.28;
	ALPHA = smoothstep(0.0, 0.16, mid) * mix(0.95, 0.80, ford);
}

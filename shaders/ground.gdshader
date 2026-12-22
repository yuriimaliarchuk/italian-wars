shader_type spatial;
// Земля: велика карта кольорів (поля, стежки, рів) + дрібна трава й ґрунт на двох масштабах, щоб не було видно плитки.
uniform sampler2D macro : source_color, filter_linear, repeat_disable;   // rgb — колір, a — скільки трави
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool strip = false;          // смуга рову: колір із вершин
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 m = texture(macro, (wp.xz + 450.0) / 900.0);
	float grass = m.a;
	if (strip) { m.rgb = mix(m.rgb, pow(COLOR.rgb, vec3(2.2)) * 0.8, COLOR.a); grass *= 1.0 - COLOR.a; }
	vec3 a = texture(detail, wp.xz / 2.6).rgb, b = texture(detail, wp.zx / 9.7 + 0.37).rgb, c = texture(detail, wp.xz / 61.0).rgb;
	float far = smoothstep(20.0, 160.0, length(VERTEX));
	float edge = smoothstep(0.10, 0.62, grass + (c.b - 0.5) * 0.9 + (b.g - 0.5) * 0.35);
	float g = mix(a.r * 0.6 + b.r * 0.4, 0.38, far * 0.75), d = mix(a.g * 0.55 + b.g * 0.45, 0.5, far * 0.6);
	vec3 gc = m.rgb * (0.50 + g * 1.25) * mix(vec3(1.0), vec3(1.16, 1.02, 0.74), c.b * 0.7);
	vec3 dc = mix(m.rgb, vec3(0.20, 0.145, 0.075), 0.55) * (0.55 + d * 0.95);
	ALBEDO = mix(dc, gc, edge);
	vec4 n1 = texture(detail_n, wp.xz / 2.6);
	vec2 nn = mix(n1.ba, n1.rg, edge) - 0.5;
	vec3 wn = normalize(INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wn = normalize(wn + vec3(nn.x, 0.0, nn.y) * 1.3 * (1.0 - far));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = 0.95; SPECULAR = 0.15;
}

shader_type spatial;
// Земля: велика карта кольорів (поля, стежки, рів) + дрібна трава й ґрунт на двох масштабах, щоб не було видно плитки.
#include "air.gdshaderinc"
uniform sampler2D macro : source_color, filter_linear, repeat_disable;   // rgb — колір, a — скільки трави
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear, repeat_disable;      // витоптане, кров
global uniform float war_wet;          // 0 суха, 1 розкисла
uniform bool strip = false;          // смуга рову: колір із вершин
varying vec3 wp;
varying float sunny;      // тінь хмари велика й м'яка: досить рахувати у вершинах
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; sunny = sunlit(wp.xz); }
void fragment() {
	vec4 m = texture(macro, (wp.xz + 450.0) / 900.0);
	float grass = m.a;
	if (strip) { m.rgb = mix(m.rgb, mix(vec3(dot(pow(COLOR.rgb, vec3(2.2)), vec3(0.4, 0.4, 0.2))), pow(COLOR.rgb, vec3(2.2)), 0.72) * 0.58, COLOR.a); grass *= 1.0 - COLOR.a; }
	vec3 a = texture(detail, wp.xz / 2.6).rgb, b = texture(detail, wp.zx / 9.7 + 0.37).rgb, c = texture(detail, wp.xz / 61.0).rgb;
	vec2 wr = texture(wear, (wp.xz + 300.0) / 600.0).rg;
	float mud = smoothstep(0.08, 0.95, wr.r * (0.35 + b.g * 0.75 + a.g * 0.55));
	grass *= 1.0 - 0.96 * mud; m.rgb = mix(m.rgb, vec3(0.115, 0.080, 0.042), mud * 0.62);
	float far = smoothstep(20.0, 160.0, length(VERTEX));
	float edge = smoothstep(0.10, 0.62, grass + (c.b - 0.5) * 0.9 + (b.g - 0.5) * 0.35);
	float g = mix(a.r * 0.6 + b.r * 0.4, 0.38, far * 0.75), d = mix(a.g * 0.55 + b.g * 0.45, 0.5, far * 0.6);
	vec3 gc = m.rgb * (0.50 + g * 1.25) * mix(vec3(1.0), vec3(1.05, 1.00, 0.88), c.b * 0.6);
	vec3 dc = mix(m.rgb, vec3(0.20, 0.145, 0.075), 0.55) * (0.55 + d * 0.95);
	// середній масштаб: горбики й куртини, видні й здалеку
	vec3 e = texture(detail, wp.zx / 23.0 + 0.11).rgb, h = texture(detail, wp.xz / 143.0 + 0.53).rgb;
	gc *= 0.60 + 0.50 * e.r + 0.28 * h.g;
	// дрібна трав'яна рябизна тримається й здалеку: інакше поле схоже на сукно
	vec3 fz = texture(detail, wp.xz / 5.7 + 0.19, -0.6).rgb; gc *= 0.80 + 0.42 * fz.r; dc *= 0.82 + 0.36 * fz.g;
	ALBEDO = mix(dc, gc, edge);
	float bl = smoothstep(0.14, 0.80, wr.g * (0.35 + a.g * 1.0 + (b.r - 0.5) * 0.9));
	ALBEDO = mix(ALBEDO, vec3(0.060, 0.010, 0.008) * (0.6 + d * 0.8), bl * 0.68);
	ALBEDO = lit_field(ALBEDO) * sunny;
	float pool = war_wet * smoothstep(0.62, 0.40, a.g * 0.5 + e.g * 0.5) * (0.35 + 0.65 * mud);          // калюжі в низинках, найбільше на витоптаному
	ALBEDO *= 1.0 - 0.26 * war_wet - 0.22 * pool;
	vec4 n1 = texture(detail_n, wp.xz / 2.6);
	vec2 nn = mix(n1.ba, n1.rg, edge) - 0.5;
	vec3 wn = normalize(INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wn = normalize(wn + vec3(nn.x, 0.0, nn.y) * 1.3 * (1.0 - far));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = mix(0.95 - 0.40 * bl - 0.18 * war_wet, 0.10, pool * 0.85); SPECULAR = 0.15;
}

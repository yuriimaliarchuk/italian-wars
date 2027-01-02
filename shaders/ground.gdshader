shader_type spatial;
// Земля з матеріалів: трава, суха трава, глина, щебінь, рілля. Хто переможе — вирішують карта поля, крутість схилу, дорога й висота
// самої фактури (високе виступає крізь низьке), тож межі рвані, а не розмиті. Нормалі на трьох масштабах: низьке сонце малює ними рельєф.
#include "air.gdshaderinc"
uniform sampler2D macro : source_color, filter_linear, repeat_disable;   // rgb — колір, a — скільки трави
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;       // r трава, g ґрунт, b плями
uniform sampler2D detail_n : filter_linear_mipmap_anisotropic, repeat_enable;     // rg трава, ba ґрунт
uniform sampler2D stuff : filter_linear_mipmap_anisotropic, repeat_enable;        // r щебінь, g глина, b солома, a плями
uniform sampler2D stuff_n : filter_linear_mipmap_anisotropic, repeat_enable;      // rg щебінь, ba глина
uniform sampler2D lane : filter_linear, repeat_disable;      // r — відступ від дороги, g — чи вона є, b — висохле
uniform sampler2D wear : filter_linear, repeat_disable;      // витоптане, кров
uniform sampler2D low : filter_linear, repeat_disable;       // r — у скільки разів тут мокріше, ніж на рівному, навпіл; g — болото (battle_soil.gd)
global uniform float war_wet;          // 0 суха, 1 розкисла
uniform bool strip = false;          // смуга рову: колір із вершин
varying vec3 wp;
varying float sunny;      // тінь хмари велика й м'яка: досить рахувати у вершинах
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; sunny = sunlit(wp.xz); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5); }
// горбики від плям: нахил із трьох проб
vec2 bump(float s, float amp) {
	float e = 0.02, a = texture(stuff, wp.xz / s).a;
	return vec2(a - texture(stuff, wp.xz / s + vec2(e, 0.0)).a, a - texture(stuff, wp.xz / s + vec2(0.0, e)).a) * amp / (e * s);
}
void fragment() {
	vec2 at = wp.xz;
	vec3 ln = texture(lane, (at + 450.0) / 900.0).rgb;
	// межі плям рвані на двох масштабах, а не розмиті: карта поля дрібна, і здалеку сухі латки пливли, мов акварель. Дорога лишається де була
	vec2 jag = vec2(texture(stuff, at / 23.0 + 0.13).a, texture(stuff, at.yx / 23.0 + 0.61).a) * 11.0 + texture(detail, at / 9.1 + 0.77).rb * 6.0 - vec2(8.5);
	float keep = (1.0 - ln.g * smoothstep(7.5, 4.0, abs(ln.r - 0.5) * 16.0)) * smoothstep(0.35, 0.80, texture(macro, (at + 450.0) / 900.0).a);      // витоптане й сільські вулиці не рвати
	vec4 m = texture(macro, (at + jag * keep + 450.0) / 900.0);
	float grass = m.a, dist = length(VERTEX);
	vec3 wn = normalize(INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float steep = smoothstep(0.985, 0.93, wn.y);
	if (strip) { m.rgb = mix(m.rgb, mix(vec3(dot(pow(COLOR.rgb, vec3(2.2)), vec3(0.4, 0.4, 0.2))), pow(COLOR.rgb, vec3(2.2)), 0.50) * 0.50, COLOR.a); grass *= 1.0 - COLOR.a; }
	// фактури: зблизька дрібні, на середній віддалі крупніші, щоб не було видно плитки
	vec3 a = texture(detail, at / 2.6).rgb, b = texture(detail, at.yx / 9.7 + 0.37).rgb, big = texture(detail, at / 61.0).rgb;
	vec4 s1 = texture(stuff, at / 3.4), s2 = texture(stuff, at.yx / 13.0 + 0.21), sp = texture(stuff, at / 88.0 + 0.4);
	vec2 wr = texture(wear, (at + 300.0) / 600.0).rg;
	float mud = smoothstep(0.08, 0.95, wr.r * (0.35 + b.g * 0.75 + a.g * 0.55));
	// дорога: дві колії, між ними травичка, обабіч витоптано
	float off = (ln.r - 0.5) * 16.0 + (b.g - 0.5) * 0.5, road = ln.g * step(abs(off), 7.5);
	float bed = road * (1.0 - smoothstep(1.5, 2.6, abs(off) + (sp.a - 0.5) * 1.6)), rut = road * smoothstep(0.42, 0.12, abs(abs(off) - 0.82));
	float mid = road * smoothstep(0.55, 0.15, abs(off)) * 0.7;
	grass *= (1.0 - 0.96 * mud) * (1.0 - bed * (1.0 - mid));
	// поля за межею бою: смуги ріллі й стерні
	float out_f = smoothstep(300.0, 306.0, max(abs(at.x), abs(at.y)));
	float furrow = 0.0;
	if (out_f > 0.0 && dist < 900.0) {
		vec2 cell = floor(at / vec2(70.0, 55.0)); float an = hash(cell + 3.1) * 3.14159;
		furrow = sin(dot(at, vec2(cos(an), sin(an))) * 4.6) * out_f * (1.0 - smoothstep(60.0, 420.0, dist));
	}
	// скільки кожного; висота фактури рве межу
	float hg = a.r * 0.6 + b.r * 0.4;
	float edge = smoothstep(0.18, 0.58, grass * (1.0 - 0.75 * steep) + (big.b - 0.5) * 0.65 + (hg - 0.45) * 0.55);
	float stone = clamp(steep * 1.1 + smoothstep(0.58, 0.80, sp.a) * 0.55 + bed * 0.35 + (s1.r - 0.45) * 0.9, 0.0, 1.0);
	stone = smoothstep(0.35, 0.75, stone);
	if (strip) stone *= 1.0 - 0.85 * COLOR.a;          // викинута з рову земля — без щебеневих смуг
	float fade = smoothstep(25.0, 190.0, dist);
	float g = mix(hg, 0.42, fade * 0.3), d = mix(a.g * 0.5 + s1.g * 0.5, 0.55, fade * 0.3);
	// трава: корінь темний, вістря жовтіше; суха — з соломою
	vec3 gc = m.rgb * mix(vec3(0.50, 0.55, 0.46), vec3(1.46, 1.40, 1.12), g);
	gc *= mix(vec3(0.90, 0.98, 0.94), vec3(1.10, 1.03, 0.84), big.b);
	gc = mix(gc, vec3(0.30, 0.25, 0.115) * (0.55 + 0.8 * s1.b + 0.35 * g), ln.b * (0.35 + 0.65 * s2.b) * 0.8);
	vec3 e = texture(detail, at.yx / 23.0 + 0.11).rgb;
	gc *= 0.80 + 0.30 * e.r + 0.14 * sp.a;
	// куртини тримаються й здалеку: інакше поле розмите, мов сукно
	vec3 tuft = texture(detail, at / 6.3 + 0.19, -0.8).rgb;
	float clump = texture(detail, at.yx / 3.3 + 0.57, -1.2).r;          // кущики: без них середина поля гладка, мов сукно
	gc *= mix(1.0, 0.62 + 0.90 * tuft.r, 0.35 + 0.65 * fade) * mix(1.0, 0.66 + 0.70 * clump, 0.75 * smoothstep(18.0, 45.0, dist)); d = mix(d, d * (0.6 + 0.9 * tuft.g), fade);
	// ґрунт: глина пластинами, крізь неї щебінь
	vec3 soil = mix(m.rgb, vec3(0.175, 0.122, 0.066), 0.62) * mix(0.42, 1.42, d) * mix(vec3(1.08, 0.98, 0.86), vec3(0.94, 0.98, 1.02), s2.a);
	vec3 rock = mix(vec3(0.150, 0.132, 0.108), vec3(0.330, 0.310, 0.275), s1.r * 0.7 + s2.r * 0.3) * (0.75 + 0.5 * s2.a);
	soil = mix(soil, rock, stone * 0.85);
	soil = mix(soil, vec3(0.105, 0.072, 0.038) * (0.6 + 0.7 * d), max(mud * 0.7, rut * 0.75));
	soil *= 1.0 + furrow * 0.35;
	ALBEDO = mix(soil, gc, edge);
	float bl = smoothstep(0.14, 0.80, wr.g * (0.35 + a.g * 1.0 + (b.r - 0.5) * 0.9));
	ALBEDO = mix(ALBEDO, vec3(0.060, 0.010, 0.008) * (0.6 + d * 0.8), bl * 0.68);
	ALBEDO = lit_field(ALBEDO) * sunny;
	// калюжі й темна земля — там, де багно справді в'яже ноги: у низинах і ярах, а не на горбах; трохи — на витоптаному й у коліях
	float lw = texture(low, ((at + 300.0) / 600.0 * 150.0 + 0.5) / 151.0).r * 2.0, wet = clamp(war_wet * lw, 0.0, 1.4);
	float bog = texture(low, ((at + 300.0) / 600.0 * 150.0 + 0.5) / 151.0).g;
	float pool = min(1.0, wet * smoothstep(0.62, 0.40, a.g * 0.5 + e.g * 0.5 - 0.16 * smoothstep(1.1, 1.8, lw)) * (0.10 + 0.90 * smoothstep(1.05, 1.6, lw) + 0.40 * max(mud, rut)));
	float mire = war_wet * smoothstep(1.12, 1.65, lw);          // глибоке багно: трави вже не видно
	ALBEDO = mix(ALBEDO, lit_field(vec3(0.085, 0.058, 0.032) * (0.55 + 0.9 * d)) * sunny, mire * (0.50 + 0.35 * e.g));
	ALBEDO *= 1.0 - 0.30 * min(wet, 1.2) - 0.24 * pool;
	// болото: чорна вода вікнами між купинами, край рваний; мокре й без дощу
	float open = 0.0;
	if (bog > 0.0) {
		float rag = (b.r - 0.5) * 0.45 + (big.b - 0.5) * 0.55 + (e.r - 0.5) * 0.35, soft = smoothstep(0.02, 0.55, bog + rag * 0.6);
		bog = smoothstep(0.30, 0.72, bog + rag);
		open = bog * smoothstep(0.50, 0.40, texture(stuff, at / 21.0 + 0.3).a * 0.60 + e.g * 0.40);
		// довкола — мокра лука, далі купини з осокою, між ними вода, у якій видно небо
		ALBEDO = mix(ALBEDO, lit_field(mix(vec3(0.050, 0.070, 0.022), vec3(0.130, 0.150, 0.048), g)) * sunny, soft * 0.75);
		ALBEDO = mix(ALBEDO, lit_field(mix(vec3(0.050, 0.046, 0.020), vec3(0.120, 0.115, 0.042), d)) * sunny, bog * 0.55);
		ALBEDO = mix(ALBEDO, vec3(0.022, 0.030, 0.026), open);
		pool = max(pool, open);
	}
	// нормалі: травинка, грудка, горбик
	vec4 n1 = texture(detail_n, at / 2.6), n2 = texture(stuff_n, at / 3.4);
	vec2 near_n = mix(mix(n1.ba, n2.ba, 0.6), n2.rg, stone), nn = (mix(near_n, n1.rg, edge) - 0.5) * 1.5 * (1.0 - fade);
	nn += bump(31.0, 0.26) * (1.0 - 0.6 * fade) + bump(88.0, 1.35);          // хвилі поля: їх видно й здалеку
	nn += vec2(road * sign(off) * smoothstep(0.42, 0.0, abs(abs(off) - 0.82)) * 0.25 * (1.0 - fade), 0.0);
	wn = normalize(wn + vec3(nn.x, 0.0, nn.y) * (1.0 - 0.7 * pool));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	AO = mix(1.0, 0.55 + 0.6 * mix(d, g, edge), 1.0 - fade * 0.6); AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(0.95 - 0.40 * bl - 0.18 * min(wet, 1.0) - 0.12 * stone * (1.0 - edge), 0.10, pool * 0.85); SPECULAR = 0.18;
}

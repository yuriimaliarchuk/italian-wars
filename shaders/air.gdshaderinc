// Повітря, спільне для всієї землі: тіні хмар, що поволі пливуть полем.
global uniform float war_now;
global uniform float war_clouds;          // 0 — чисте небо, 1 — важкі тіні
// Поле світліше за людей: інакше темне сукно в ньому тоне. Пісок і так світлий — його майже не чіпаємо.
vec3 lit_field(vec3 c) {
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	return mix(vec3(l), c, 0.90) * mix(vec3(1.66, 1.63, 1.40), vec3(1.0), smoothstep(0.10, 0.28, l));
}
float air_h(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
float air_n(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(air_h(i), air_h(i + vec2(1.0, 0.0)), f.x), mix(air_h(i + vec2(0.0, 1.0)), air_h(i + vec2(1.0, 1.0)), f.x), f.y);
}
// скільки світла лишається в точці
float sunlit(vec2 p) {
	vec2 q = p / 155.0 + war_now * vec2(0.010, 0.0035);
	float c = air_n(q) * 0.62 + air_n(q * 2.3 + 7.1) * 0.27 + air_n(q * 5.1) * 0.11;
	return 1.0 - war_clouds * 0.60 * smoothstep(0.44, 0.60, c);
}

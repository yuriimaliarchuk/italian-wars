// Спільне для об'ємної карти: шум, туман невідомого, пора року.
uniform vec3 eyes[96];                       // де видно: x, y у точках світу, z — радіус
uniform vec4 hurt[12];                       // рани землі: x, y міста, z — облога 0…1, w — згарище 0…1
uniform float big[12];                       // розмах тих ран: мале місце — 0.6
uniform int hurts = 0;
uniform vec3 fields[8];                      // де бились: x, y, z — свіжість 0…1
uniform float winter = 0.0;
uniform float autumn = 0.0;
uniform vec2 WIDE = vec2(2040.0, 1000.0);      // світ сценарію: розмір і ріг
uniform vec2 FROM = vec2(-330.0, -80.0);
const vec3 PAPER = vec3(0.635, 0.565, 0.445);

float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// 0 — невідоме, 1 — на очах; at у точках світу
float seen(vec2 at) {
	float s = 0.0;
	float wob = (noise(at / 38.0) - 0.5) * 46.0 + (noise(at / 9.0) - 0.5) * 14.0;
	for (int i = 0; i < 96; i++) if (eyes[i].z > 0.0) s = max(s, smoothstep(eyes[i].z + 26.0, eyes[i].z - 26.0, distance(at, eyes[i].xy) + wob));
	return s;
}
uniform int many = 6;
uniform vec4 lands[16];                      // краї: x, y, дощ 0…1, туман 0…1
// погода тут: x — дощ, y — туман; на межі країв м'яко переходить
vec2 sky(vec2 at) {
	vec2 sum = vec2(0.0);
	float all = 0.0001;
	for (int i = 0; i < many; i++) {
		vec2 d = (at - lands[i].xy) / 100.0;
		float w = 1.0 / (0.05 + pow(dot(d, d), 3.0));
		sum += lands[i].zw * w;
		all += w;
	}
	return sum / all;
}
// край намальованого світу: далі самий папір
float rim(vec2 at) {
	vec2 a = min(at - FROM, FROM + WIDE - at) + (noise(at / 50.0) - 0.5) * 60.0;
	return smoothstep(10.0, 110.0, min(a.x, a.y));
}

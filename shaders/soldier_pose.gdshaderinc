// Скелет бійця: куди стає кожна кістка. Модель: x — праворуч, y — вгору, z — вперед.
// kind: 0 піка, 1 аркебуза, 2 меч і щит, 3 алебарда, 4 гармаш, 5 жандарм, 6 рейтар.
#include "anim_clips.gdshaderinc"
struct Pose { mat3 r; vec3 o; };         // точка p → r * p + o

mat3 rx(float a) { float c = cos(a), s = sin(a); return mat3(vec3(1, 0, 0), vec3(0, c, s), vec3(0, -s, c)); }     // + нахиляє верх уперед
mat3 ry(float a) { float c = cos(a), s = sin(a); return mat3(vec3(c, 0, -s), vec3(0, 1, 0), vec3(s, 0, c)); }
mat3 rz(float a) { float c = cos(a), s = sin(a); return mat3(vec3(c, s, 0), vec3(-s, c, 0), vec3(0, 0, 1)); }
Pose about(mat3 m, vec3 piv, vec3 mv) { return Pose(m, piv - m * piv + mv); }
Pose mul(Pose a, Pose b) { return Pose(a.r * b.r, a.r * b.o + a.o); }

// вісь y моделі → напрям d; hint — куди дивиться z
mat3 along_y(vec3 d, vec3 hint) { vec3 x = normalize(cross(d, hint) + vec3(1e-5, 0, 0)); return mat3(x, d, cross(x, d)); }

// Що робить боєць: ціла частина cd.y — дія, дробова — наскільки вона пройшла.
// 0 стоїть, 1 іде (1,5 — переступає полеглого), 2 стійка, 3 удар, 4 удар пікою, 5 відбиває, 6 здригнувся, 7 збитий з ніг, 8 кінь дибки,
// 11 поранений на коліні, 12 підпирає передніх.
// mo — котрий удар: 0 згори, 1 навідліг, 2 укол, 3 зворотний, 4 добиває. Хто відбиває, має mo супротивника: пара грає одну сцену. +8 — не встиг.
// Обірваний рух (удар перебили, здригнувся посеред захисту) не зникає вмить: emit кладе в mo ще й попередню дію та скільки тиків лишилось її згасити.
float mo_now(float raw) { return mod(raw, 16.0); }
float mo_fade(float raw, float alpha) { float r = floor(mod(raw, 128.0) / 16.0); return r < 0.5 ? 0.0 : smoothstep(0.0, 1.0, (r - alpha) / 4.0); }
vec2 mo_was(float raw) { float c = floor(raw / 128.0 + 0.001), k = floor(c / 16.0); return vec2(floor(mod(k, 32.0)) + mod(c, 16.0) / 16.0, floor(k / 32.0)); }      // дія, котрий удар
// Симуляція рахує 20 разів на секунду; між тиками дію доводить alpha.
vec4 smooth_act(vec4 cd, float alpha) {
	float k = floor(cd.y + 0.004), f = cd.y - k;
	float rate = k == 3.0 || k == 4.0 ? 0.083 : (k == 5.0 || k == 6.0 ? 0.1 : (k == 7.0 ? 0.026 : (k == 8.0 ? 0.045 : (k == 11.0 ? 0.033 : (k == 12.0 ? 0.0625 : (k == 16.0 ? 0.0625 : (k == 13.0 ? 0.0227 : (k == 15.0 ? 0.0455 : 0.0))))))));
	if (f > 0.004) cd.y = k + min(0.985, f + alpha * rate);
	return cd;
}
// Наскільки боєць вільний цілитись і стояти на коліні: дія (удар, радість) забирає його поступово й поступово віддає.
float free_of(float y) { float k = floor(y + 0.004), f = y - k; return k < 2.9 ? 1.0 : 1.0 - smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.80, 0.97, f)); }
float pulse(float f) { return sin(3.14159 * clamp(f, 0.0, 1.0)); }
#include "horse_pose.gdshaderinc"
varying flat float v_free;      // наскільки гармаш уже став до роботи
varying flat vec4 v_job;      // робота гармаша: котра, хід руки, вага
int how_of(float mo) { return int(mod(mo + 0.1, 8.0)); }
float late_of(float mo) { return step(7.5, mo); }
// наскільки на коліні
float kneel_of(vec4 cd) { float f = cd.y - 11.0; return f >= -0.004 && f < 1.0 ? smoothstep(0.0, 0.14, f) * (1.0 - smoothstep(0.84, 0.985, f)) : 0.0; }
// замах, удар, назад у стійку
vec3 beat(float f) { return vec3(smoothstep(0.0, 0.36, f), smoothstep(0.42, 0.60, f), smoothstep(0.74, 1.0, f)); }

// Усе тіло разом зі зброєю: падіння, випад, здригання, кінь на задніх ногах.
Pose body(int kind, vec4 cd, float now, float speed, float fear, float mo) {
	float k = floor(cd.y + 0.004), f = cd.y - k, s = cd.w;
	float side = fract(s * 41.0) < 0.6 ? -1.0 : 1.0;
	int how = how_of(mo);
	if (k == 7.0) {
		float dn = smoothstep(0.0, 0.16, f), up = smoothstep(0.62, 0.98, f), lie = dn * (1.0 - up);
		if (kind >= 5) return Pose(rz(side * 0.35 * lie), vec3(0.0));
		// падає рвучко, підводиться через коліно
		return Pose(rx(side * 1.48 * lie) * rz((fract(s * 17.0) - 0.5) * 0.9 * lie), vec3(0.0, 0.13 * lie - 0.38 * pulse(up), 0.0));
	}
	if (k == 6.0) {
		// дістав: відхитнувся, крутнуло плечем, зігнувся або поточився назад
		float a = pulse(sqrt(f));
		if (kind >= 5) return Pose(rz(side * 0.08 * a), vec3(0.0));
		if (how == 1) return Pose(ry(side * 0.75 * a) * rx(-0.10 * a), vec3(0.0, -0.05 * a, -0.06 * a));
		if (how == 2) return Pose(rx(0.42 * a), vec3(0.0, -0.12 * a, -0.16 * a));
		if (how == 3) return Pose(rx(-0.34 * a) * rz(side * 0.10 * a), vec3(0.0, -0.05 * a, -0.05 * a));
		return Pose(rx(-0.20 * a) * rz(side * 0.14 * a), vec3(0.0, -0.09 * a, -0.10 * a));
	}
	if (k == 5.0 && kind < 5) {
		// відповідь на той самий удар: присів під замах, відхилився від клинка, пропустив укол повз бік
		float a = pulse(f), l = late_of(mo); a *= 1.0 + 0.5 * l;
		if (how == 1) return Pose(rx(-0.24 * a) * ry(0.22 * a), vec3(0.0, -0.05 * a, -0.16 * a));
		if (how == 2) return Pose(ry(0.65 * a) * rx(-0.05 * a), vec3(0.13 * a, -0.04 * a, -0.05 * a));
		if (how == 3) return Pose(rx(-0.18 * a) * ry(-0.35 * a), vec3(-0.05 * a, -0.05 * a, -0.14 * a));
		return Pose(rx(-0.08 * a + 0.16 * a * (1.0 - l)), vec3(0.0, -0.15 * a, -0.06 * a));
	}
	if (k == 3.0 && kind < 5) {
		float a = smoothstep(0.40, 0.60, f) * (1.0 - smoothstep(0.72, 1.0, f)), w = smoothstep(0.0, 0.35, f) * (1.0 - smoothstep(0.40, 0.58, f));
		if (how == 1) return Pose(ry(0.50 * w - 0.55 * a) * rx(0.10 * a), vec3(0.0, -0.05 * a, 0.22 * a - 0.05 * w));
		if (how == 2) return Pose(rx(0.17 * a - 0.06 * w) * ry(0.30 * w - 0.32 * a), vec3(0.0, -0.13 * a - 0.03 * w, 0.44 * a - 0.10 * w));
		if (how == 3) return Pose(ry(-0.48 * w + 0.50 * a) * rx(0.08 * a), vec3(0.0, -0.04 * a, 0.22 * a - 0.04 * w));
		if (how == 4) return Pose(rx(0.36 * a - 0.14 * w), vec3(0.0, -0.13 * a + 0.03 * w, 0.26 * a));
		return Pose(rx(0.24 * a - 0.13 * w), vec3(0.0, -0.08 * a + 0.02 * w, 0.30 * a - 0.08 * w));
	}
	if (k == 12.0 && kind < 5) { float a = smoothstep(0.0, 0.18, f) * (1.0 - smoothstep(0.7, 1.0, f)); return Pose(rx(0.17 * a), vec3(0.0, -0.07 * a, 0.10 * a)); }
	if (k == 11.0) { float a = kneel_of(cd); return Pose(rx(0.22 * a + 0.05 * sin(now * 5.0 + s * 9.0) * a) * rz(side * 0.12 * a), vec3(0.0)); }
	if (fear > 0.0 && kind < 5) { float a = fear * (0.4 + s) * step(k, 2.5); return Pose(rx(-0.09 * a), vec3(sin(now * 3.0 + s * 70.0) * 0.03 * a, -0.05 * a, 0.0)); }
	return Pose(mat3(1.0), vec3(0.0));
}

// Вага: усе тіло разом, від стоп. lean — інерція, sway — нахил у поворот, dread — на нас летить кіннота (0…1, хвилею від першого ряду).
uniform float dread = 0.0;
uniform vec2 jolt = vec2(-99.0, 0.0);      // коли вдарило й як сильно: поштовх іде від першого ряду до останнього
Pose heft(int kind, int id, vec4 cd, float lean, float sway, float now) {
	float s = cd.w, age = now - jolt.x - cd.z * 0.085 - s * 0.10, j = 0.0;
	if (age > 0.0 && age < 1.0) j = jolt.y * (smoothstep(0.0, kind >= 5 ? 0.18 : 0.10, age) * (1.0 - smoothstep(kind >= 5 ? 0.18 : 0.12, 0.62, age)) - 0.25 * pulse((age - 0.55) / 0.4)) * exp(-cd.z * 0.10);
	if (kind >= 5) {
		// кінь присідає на задні, і коли рве з місця, і коли спиняють; вершника кидає туди, куди несло
		Pose h = about(rx(-0.07 * max(lean, 0.0) - 0.24 * max(-lean, 0.0) - 0.30 * j * (0.4 + s)), vec3(0.0, 0.2, -0.8), vec3(0.0, -0.05 * max(-lean, 0.0), 0.0));
		if (id < 20) h = mul(h, about(rx(-0.30 * lean + 0.55 * j), vec3(0.0, 1.45, 0.0), vec3(0.0)));
		return h;
	}
	float a = 0.27 * lean * (0.75 + 0.5 * fract(s * 19.0)), y = -0.03 * abs(lean) - 0.07 * abs(j);
	a -= 0.34 * j * (0.6 + 0.8 * fract(s * 43.0));
	if (dread > 0.0 && floor(cd.y + 0.004) < 3.0) {
		float w = smoothstep(0.0, 0.45, dread * 1.7 - min(cd.z, 4.0) * 0.17 - s * 0.35);
		// перші впираються ногою; без пік — горбляться й відхиляються; задні підставляють плече
		float to = kind == 0 ? 0.15 : (cd.z < 1.5 ? -0.13 + 0.10 * fract(s * 31.0) : 0.13);
		a += to * w; y -= (kind == 0 ? 0.08 : 0.11) * w;
	}
	return Pose(rx(a) * rz(sway), vec3(0.0, y, 0.0));
}

// Ядро пройшло крізь стрій: хто поруч із його дорогою, відсахується від неї. burst — де врізалось, коли й куди летіло (кут).
uniform vec4 burst = vec4(0.0, 0.0, -99.0, 0.0);
Pose blown(vec2 p, vec2 hd, float s, float now) {
	float age = now - burst.z; if (age < 0.0 || age > 1.6) return Pose(mat3(1.0), vec3(0.0));
	vec2 u = vec2(cos(burst.w), sin(burst.w)), d = p - burst.xy; d -= u * clamp(dot(d, u), 0.0, 6.0); float l = length(d);
	age -= l * 0.04 + s * 0.08; float k = smoothstep(0.0, 0.10, age) * (1.0 - smoothstep(0.35 + 0.4 * s, 1.0 + 0.4 * s, age)) * exp(-l * l / 5.5) * (0.7 + 0.6 * s);
	d /= max(l, 0.05); return Pose(rx(0.44 * k * dot(d, hd)) * rz(-0.44 * k * dot(d, vec2(-hd.y, hd.x))), vec3(0.0, -0.16 * k, 0.0));
}

// Де зараз гармаш і що робить. crew_gun — місце, кут і час пострілу кожної гармати, crew_done — наскільки вона заряджена (−1 — не до того).
uniform vec4 crew_gun[4];
uniform vec4 crew_done = vec4(-1.0);
vec2 crew_path(vec2 a, vec2 m, vec2 b, float w, out vec2 way) {
	float l = distance(a, m), k = l + distance(m, b), s = w * k; way = s < l ? m - a : b - m;
	return s < l ? mix(a, m, s / l) : mix(m, b, (s - l) / (k - l));
}
vec4 crew_work(inout vec2 p, inout vec4 cd, inout vec4 gt, inout float speed, float now, out float at_work) {
	at_work = 0.0; int j = 0; float bd = 1e9; for (int i = 0; i < 4; i++) { float d = distance(p, crew_gun[i].xy); if (d < bd) { bd = d; j = i; } }
	float u = crew_done[j], free = 1.0 - smoothstep(0.15, 0.6, speed); if (u < 0.0 || bd > 6.0 || free <= 0.0 || cd.y >= 2.9) return vec4(0.0);
	at_work = free;
	vec4 g = crew_gun[j]; vec2 f = vec2(cos(g.z), sin(g.z)), r = vec2(-f.y, f.x), q = vec2(dot(p - g.xy, r), dot(p - g.xy, f));
	float side = q.x < 0.0 ? -1.0 : 1.0, since = now - g.w;
	vec2 wheel = vec2(0.95 * side, -0.3), tail = vec2(1.15 * side, -1.7);
	if (distance(q, tail) < 0.9 && distance(q, tail) < distance(q, wheel)) return vec4(3.0, 0.0, free * smoothstep(1.0, 1.4, since) * (1.0 - smoothstep(3.5, 4.2, since)) + 0.001, 0.0);
	if (distance(q, wheel) > 0.9) return vec4(q.y < -2.4 && side > 0.0 && q.y > -3.6 ? 0.0 : 4.0, 0.0, 1.0, 0.0);
	// біля лівого колеса — хто вкладає заряд, біля правого — хто з банником; обидва ходять до дула довкола колеса
	bool ram = side > 0.0; vec4 T = ram ? vec4(0.10, 0.22, 0.80, 0.92) : vec4(0.40, 0.49, 0.58, 0.67);
	float a = clamp((u - T.x) / (T.y - T.x), 0.0, 1.0), b = clamp((u - T.z) / (T.w - T.z), 0.0, 1.0), w = smoothstep(0.0, 1.0, a) - smoothstep(0.0, 1.0, b);
	vec2 way, to = crew_path(wheel, vec2(1.30 * side, 1.2), vec2((ram ? 0.36 : 0.34) * side, 3.2), w, way); way = normalize(way) * (b > 0.0 ? -1.0 : 1.0);
	float go = max(6.0 * a * (1.0 - a), 6.0 * b * (1.0 - b)) / 1.5;          // 0 — стоїть, 1 — посеред дороги
	vec2 look = mix(vec2(0.0, 1.0), vec2(0.001, -1.0), step(0.5, w)); look = normalize(mix(look, way, smoothstep(0.0, 0.5, go)) + vec2(1e-4, 0.0));
	p += (r * (to.x - q.x) + f * (to.y - q.y)) * free * smoothstep(0.0, 0.02, w);
	if (w > 0.0) { vec2 d = r * look.x + f * look.y; float an = atan(d.y, d.x); cd.x += atan(sin(an - cd.x), cos(an - cd.x)) * free; }
	if (go > 0.0) { gt.x = 3.1416 * w * 3.7 * (b > 0.0 ? -1.0 : 1.0) / 0.71 - cd.w * 0.5; gt.z = 1.0; gt.w = 0.0; speed = max(speed, 2.6 * go); }
	if (!ram) return vec4(2.0, 0.5 - 0.5 * cos((u - 0.49) / 0.09 * 6.2832), smoothstep(0.49, 0.51, u) * (1.0 - smoothstep(0.56, 0.58, u)) + 0.001, smoothstep(0.0, 0.10, w));
	float in1 = smoothstep(0.22, 0.25, u) * (1.0 - smoothstep(0.42, 0.45, u)), in2 = smoothstep(0.58, 0.61, u) * (1.0 - smoothstep(0.76, 0.79, u));
	return vec4(1.0, 0.5 - 0.5 * cos((u - 0.22) / (u < 0.5 ? 0.05 : 0.036) * 6.2832), max(in1, in2) + 0.001, 0.0);
}

// Шлях клинка: де руків'я і куди дивиться зброя, u — від кінця замаху до кінця удару.
void swing(int how, bool two, float u, out vec3 g, out vec3 d) {
	float m = sin(3.14159 * u);
	vec3 g0 = vec3(0.34, 1.62, 0.02), g1 = vec3(0.10, 1.12, 0.52), d0 = vec3(0.15, 0.85, -0.5), d1 = vec3(-0.25, -0.10, 1.0);
	if (two) { g0 = vec3(0.20, 1.32, 0.06); g1 = vec3(0.08, 1.08, 0.48); d0 = vec3(0.1, 1.0, -0.45); d1 = vec3(-0.1, 0.02, 1.0); }
	if (how == 1) { g0 = vec3(0.50, 1.34, -0.05); g1 = vec3(-0.14, 1.12, 0.42); d0 = vec3(0.85, 0.45, -0.45); d1 = vec3(-0.90, -0.05, 0.35); if (two) { g0 = vec3(0.38, 1.12, 0.02); g1 = vec3(-0.02, 1.02, 0.44); d0 = vec3(0.85, 0.35, -0.2); d1 = vec3(-0.75, 0.05, 0.65); } }
	if (how == 2) { g0 = vec3(0.32, 1.14, -0.12); g1 = vec3(0.10, 1.22, 0.62); d0 = vec3(-0.08, 0.10, 1.0); d1 = vec3(-0.06, 0.04, 1.0); m = 0.0; }
	if (how == 3) { g0 = vec3(-0.14, 1.26, 0.18); g1 = vec3(0.48, 1.30, 0.34); d0 = vec3(-0.90, 0.35, 0.10); d1 = vec3(0.85, 0.30, 0.45); if (two) { g0 = vec3(0.24, 0.92, 0.12); g1 = vec3(0.10, 1.26, 0.42); d0 = vec3(0.35, -0.30, 0.9); d1 = vec3(-0.15, 0.75, 0.65); } }
	if (how == 4) { g0 = vec3(0.26, 1.72, -0.02); g1 = vec3(0.07, 0.92, 0.60); d0 = vec3(0.10, 0.70, -0.75); d1 = vec3(-0.05, -0.50, 0.9); }
	g = mix(g0, g1, u) + vec3(0.0, 0.0, 0.20) * m; d = normalize(mix(d0, d1, u) + vec3(0.0, 0.0, 1.1) * m);
}

struct Hold { vec3 g; vec3 d; vec3 rh; vec3 lh; float side; };      // зброя: хват, напрям, права й ліва рука

// Школа піки: у кожного війська свій хват (data/formations.json → _pikes).
uniform vec4 pike_st = vec4(1.40, 0.10, 0.02, 0.10);      // висота задньої руки, скільки древка за нею, нахил першого ряду, на скільки вище кожен наступний
uniform vec4 pike_mo = vec4(4.0, 1.0, 0.0, 1.9);          // скільки рядів опускає піки, сила тичка, замах іде згори, нахил на плечі в поході
uniform int duty = 0;      // 1 — барабанщик: від записів лише хода; 2 — прапороносець: обидві руки на древку
uniform float brace = 0.0;        // проти кінноти: тильник у землі під ногою
uniform float carry = 0.0;        // похід: піка на плечі
uniform float lowered = 0.0;

float pike_down(vec4 cd) { return smoothstep(0.0, 1.0, clamp(lowered * 1.9 - min(cd.z * 0.10, 0.6) - cd.w * 0.3, 0.0, 1.0)); }      // спершу перший ряд, за ним решта
float pike_brace(vec4 cd) { return brace * step(cd.z, 2.5) * pike_down(cd); }

// Де піка й руки на ній: той самий розрахунок бере й шейдер жердини. b — тильник, d — напрям.
void pike_line(vec4 cd, float now, float mo, out vec3 b, out vec3 d, out vec3 rh, out vec3 lh) {
	float s = cd.w, k = pike_down(cd), z = cd.z;
	float ck = floor(cd.y + 0.004), cf = cd.y - ck;
	float sway = sin(now * 2.2 + s * 30.0) * 0.02 * (cd.y > 0.5 && cd.y < 2.0 ? 2.0 : 1.0);
	// вгору: стоять — тильник біля ноги, у поході — на плечі
	float up = mix(1.52 + (s - 0.5) * 0.10, pike_mo.w + (s - 0.5) * 0.12, carry) + sway;
	vec3 du = vec3(0.0, sin(up), cos(up));
	// на плечі древко лежить згори, а не йде крізь груди: точка опори — над плечем, а в майже сторчової піки — перед ним
	vec3 rest = vec3(0.24, 1.55, mix(0.19, 0.0, smoothstep(1.62, 1.95, up)));
	vec3 bu = mix(vec3(0.13, 0.05, 0.30), rest - du * 1.02, carry);
	// опущена: перші ряди б'ють, задні тримають дедалі вище понад їхніми головами
	float low = pike_st.z + z * pike_st.w + (s - 0.5) * 0.06;
	if (z >= pike_mo.x) low = min(1.30, 0.62 + (z - pike_mo.x) * 0.16) + (s - 0.5) * 0.08;
	float jab = sin(now * 1.6 + s * 50.0) * 0.08 * step(z, 2.5);
	float hy = 0.0, lunge = 0.0;
	if (ck == 4.0 && cf > 0.004) {
		jab = -0.42 * smoothstep(0.0, 0.40, cf) * (1.0 - smoothstep(0.42, 0.60, cf)) + 0.62 * pike_mo.y * smoothstep(0.42, 0.60, cf) * (1.0 - smoothstep(0.66, 1.0, cf));
		// чотири уколи: повний, два короткі, згори через щит, знизу під руку
		int how = how_of(mo); float on = smoothstep(0.0, 0.34, cf) * (1.0 - smoothstep(0.78, 1.0, cf));
		if (how == 1) jab = (0.40 * pulse((cf - 0.22) / 0.26) + 0.55 * pulse((cf - 0.48) / 0.40)) * pike_mo.y - 0.18 * on;
		if (how == 2) { hy = 0.22 * on; low -= 0.09 * on; }
		if (how == 3) { hy = -0.26 * on; low += 0.09 * on; }
		// у випаді тулуб сідає нижче — піка йде за руками
		lunge = smoothstep(0.20, 0.58, cf) * (1.0 - smoothstep(0.62, 0.95, cf)); hy -= 0.16 * lunge;
	}
	low += pike_mo.z * 0.10 * clamp(-jab, 0.0, 0.4);
	// у тисняві кожен тримає по-своєму: хто під рукою, хто над плечем, хто проштовхує; перший ряд рівніший
	float own = min(z, 2.0) * 0.5; hy += (fract(s * 13.7) - 0.5) * 0.30 * (0.25 + 0.75 * own); low += (fract(s * 27.1) - 0.5) * 0.13 * own; jab += sin(now * (0.7 + 0.5 * fract(s * 5.0)) + s * 80.0) * 0.12 * own;
	if (ck == 13.0) bu.y += (0.22 + 0.22 * sin(now * (7.0 + s * 3.0) + s * 40.0)) * smoothstep(0.0, 0.12, cf) * (1.0 - smoothstep(0.82, 0.97, cf));      // трясуть піками
	vec3 dl = vec3(0.0, sin(low), cos(low));
	// низький хват (ландскнехти) — під правою рукою, збоку від тулуба; високий — біля щоки
	vec3 rl = vec3(mix(0.30, 0.15, smoothstep(1.15, 1.45, pike_st.x)), pike_st.x + min(z, 3.0) * 0.05 + hy, -0.02) + dl * jab;
	// уперта в землю
	float bp = 0.72 + z * 0.13 + (s - 0.5) * 0.05, br = pike_brace(cd);
	vec3 db = vec3(0.0, sin(bp), cos(bp)), bb = vec3(0.12, 0.02, -0.34);
	dl = normalize(mix(dl, db, br)); vec3 bd = mix(rl - vec3(0.0, sin(low), cos(low)) * pike_st.y, bb, br);
	d = normalize(mix(du, dl, k)); b = mix(bu, bd, k);
	rh = mix(b + d * mix(0.98, 0.22, carry), b + d * pike_st.y, k); lh = mix(b + d * mix(1.28, 0.55, carry), b + d * (pike_st.y + 0.62 - 0.16 * lunge), k);
	// проти кінноти піку тримає ліва, права — на руків'ї меча
	rh = mix(rh, vec3(0.16, 0.92, 0.20), br); lh = mix(lh, bb + db * 1.32, br);
}

Hold hold_of(int kind, vec4 cd, float gw, float still, float now, float aim, float couch, float mo) {
	Hold h; h.side = 0.0;
	float s = cd.w;
	float ck = floor(cd.y + 0.004), cf = cd.y - ck;
	bool parry = ck == 5.0, hit = ck == 3.0;
	vec3 bt = beat(cf); int how = how_of(mo);
	float wi = bt.x, cut = bt.y, back = bt.z, sw = mix(-0.4, 1.0, cut), pa = parry ? pulse(cf) * (1.0 - 0.6 * late_of(mo)) : 0.0;
	if (kind == 0) {
		pike_line(cd, now, mo, h.g, h.d, h.rh, h.lh);
		return h;
	}
	if (kind == 1) {
		float rk = clamp(1.0 - cd.z, 0.0, 1.0), k = aim * rk * still, load = aim * (1.0 - rk) * still;
		float ram = 0.5 + 0.5 * sin(now * 3.1 + s * 40.0);
		vec3 g0 = vec3(0.17, 1.02, 0.20), d0 = normalize(vec3(0.10, 0.80, -0.62));
		vec3 g1 = vec3(0.13, 1.43, 0.10), d1 = normalize(vec3(-0.05, 0.03 + (s - 0.5) * 0.06, 1.0));
		vec3 g2 = vec3(0.02, 0.06, 0.34), d2 = normalize(vec3(0.0, 1.0, 0.10));
		h.g = mix(mix(g0, g2, load), g1, k); h.d = normalize(mix(mix(d0, d2, load), d1, k));
		vec3 rl = vec3(0.10, 1.42 + ram * 0.28, 0.42);
		h.rh = mix(mix(h.g + h.d * 0.04, rl, load), h.g + h.d * 0.30 + vec3(0.0, -0.03, 0.0), k);
		h.lh = mix(mix(vec3(-0.25, 0.93, 0.08 + 0.10 * sin(now * 4.0 + s * 9.0) * (1.0 - still)), h.g + h.d * 1.05, load), h.g + h.d * 0.72 + vec3(0.0, -0.03, 0.0), k);
		return h;
	}
	if (kind == 2 && duty == 2) {
		h.g = vec3(0.17, 1.12, 0.24); h.d = vec3(0.0, 1.0, 0.0); h.rh = h.g; h.lh = vec3(0.15, 1.45, 0.24); return h;
	}
	if (kind == 2) {
		vec3 g0 = vec3(0.30, 0.98, 0.16), d0 = normalize(vec3(0.05, 0.55, 0.85));
		vec3 g1 = vec3(0.32, 1.22, 0.26), d1 = normalize(vec3(-0.15, 0.95, 0.45));
		vec3 g2, d2; swing(how, false, cut, g2, d2);
		float m = hit ? wi * (1.0 - back) : 0.0;
		h.g = mix(mix(g0, g1, gw), g2, m); h.d = normalize(mix(mix(d0, d1, gw), d2, m));
		// відбиває: щит угору або клинок упоперек
		vec3 pg = vec3(0.12, 1.55, 0.36), pd = vec3(-0.95, 0.25, 0.20), pl = vec3(-0.02, 1.58, 0.44);
		if (how == 1) { pg = vec3(-0.04, 1.18, 0.42); pd = vec3(-0.25, 0.95, 0.15); pl = vec3(-0.30, 1.26, 0.40); }
		if (how == 2) { pg = vec3(0.12, 1.06, 0.46); pd = vec3(-0.75, -0.30, 0.55); pl = vec3(-0.06, 1.10, 0.48); }
		if (how == 3) { pg = vec3(0.36, 1.16, 0.36); pd = vec3(0.20, 0.95, 0.20); pl = vec3(0.06, 1.24, 0.44); }
		h.g = mix(h.g, pg, pa * 0.9); h.d = normalize(mix(h.d, pd, pa * 0.9));
		h.rh = h.g; h.lh = mix(mix(mix(vec3(-0.27, 1.05, 0.20), vec3(-0.16, 1.20, 0.40), gw), vec3(-0.34, 1.08, 0.12), hit ? wi * (1.0 - back) * 0.7 : 0.0), pl, pa);
		return h;
	}
	if (kind == 3) {
		vec3 g = vec3(0.16, 0.98, 0.26), d = normalize(vec3(0.02, 1.0, 0.05 + (s - 0.5) * 0.06));
		g = mix(g, vec3(0.16, 1.05, 0.22), gw); d = normalize(mix(d, normalize(vec3(-0.05, 0.62, 0.8)), gw));
		if (hit) { float m = wi * (1.0 - back); vec3 g2, d2; swing(how, true, cut, g2, d2); g = mix(g, g2, m); d = normalize(mix(d, d2, m)); }
		vec3 pg = vec3(0.30, 1.42, 0.34), pd = vec3(-1.0, 0.30, 0.10);
		if (how == 1) { pg = vec3(-0.02, 0.95, 0.38); pd = vec3(-0.15, 1.0, 0.15); }
		if (how == 2) { pg = vec3(0.22, 1.10, 0.36); pd = vec3(-0.85, 0.15, 0.45); }
		if (how == 3) { pg = vec3(0.32, 0.95, 0.34); pd = vec3(0.10, 1.0, 0.20); }
		g = mix(g, pg, pa); d = normalize(mix(d, pd, pa * 0.85));
		h.g = g; h.d = d; h.rh = g; h.lh = g + d * 0.38;
		return h;
	}
	if (kind == 4 && v_job.z > 0.0) {
		// обслуга гармати: 1 — банник чи прибійник у дулі, 2 — вкладає заряд, 3 — котить гармату, 4 — без роботи й без жердини
		vec3 up = normalize(vec3(0.05, 1.0, 0.25)); float w = v_job.z;
		h.g = vec3(0.14, 1.05, 0.30); h.d = up; h.rh = vec3(0.27, 0.86, 0.10); h.lh = vec3(-0.27, 0.86, 0.10);
		if (v_job.x == 1.0) {
			vec3 g = vec3(0.36, 1.40, 0.12 + 0.62 * v_job.y), d = normalize(vec3(0.0, -0.10, 1.0));
			h.g = mix(h.g, g, w); h.d = normalize(mix(up, d, w)); h.rh = mix(h.g, h.g + h.d * 0.12, w); h.lh = mix(h.g + h.d * 0.35, vec3(0.16, 1.32, 0.02 + 0.55 * v_job.y), w);
		} else if (v_job.x == 2.0) { h.rh = mix(mix(h.rh, vec3(0.10, 1.10, 0.32), v_job.w), vec3(-0.18, 1.40, 0.22 + 0.25 * v_job.y), w); h.lh = mix(mix(h.lh, vec3(-0.10, 1.10, 0.32), v_job.w), vec3(-0.36, 1.42, 0.22 + 0.25 * v_job.y), w); }
		else if (v_job.x == 3.0) { h.rh = mix(h.rh, vec3(0.20, 0.98, 0.52), w); h.lh = mix(h.lh, vec3(-0.20, 0.98, 0.52), w); }
		vec3 g0 = vec3(0.14, 1.05, 0.30); h.rh = mix(g0, h.rh, v_free); h.lh = mix(g0 + up * 0.35, h.lh, v_free);
		return h;
	}
	if (kind == 4) {
		h.g = vec3(0.14, 1.05, 0.30); h.d = normalize(vec3(0.05, 1.0, 0.25 + 0.15 * sin(now * 1.3 + s * 20.0)));
		h.rh = h.g; h.lh = h.g + h.d * 0.35; return h;
	}
	if (kind == 5) {
		vec3 g0 = vec3(0.30, 1.02, 0.22), d0 = normalize(vec3(0.04 + (s - 0.5) * 0.08, 1.0, 0.12));
		vec3 g1 = vec3(0.26, 1.16, 0.12), d1 = normalize(vec3(-0.06, 0.04 + (s - 0.5) * 0.10, 1.0));
		float k = duty == 2 ? 0.0 : max(couch, gw);
		h.g = mix(g0, g1, k); h.d = normalize(mix(d0, d1, k));
		if (hit) h.g.z += 0.18 * sw;
		h.rh = h.g; h.lh = vec3(-0.08, 1.02, 0.34); return h;
	}
	float a = aim * step(cd.z, 0.8);
	vec3 g0 = vec3(0.27, 1.16, 0.26), d0 = normalize(vec3(0.05, 0.95, 0.35)), g1 = vec3(0.20, 1.42, 0.50), d1 = normalize(vec3(0.0, 0.02, 1.0));
	float u = cut;
	{
		// вершник рубає вперед, праворуч униз або через шию коня ліворуч
		vec3 ge = vec3(0.26, 1.15, 0.52), de = vec3(0.0, -0.1, 1.0);
		if (how == 1) { ge = vec3(0.52, 0.98, 0.30); de = vec3(0.70, -0.65, 0.40); }
		if (how == 2) { ge = vec3(-0.12, 1.12, 0.46); de = vec3(-0.65, -0.45, 0.60); }
		float q = hit ? mix(0.3, u, wi * (1.0 - back)) : 0.3; g0 = mix(g0, mix(vec3(0.34, 1.62, 0.05), ge, q), gw); d0 = normalize(mix(d0, mix(vec3(0.1, 0.9, -0.4), de, q), gw));
	}
	h.g = mix(g0, g1, a); h.d = normalize(mix(d0, d1, a)); h.rh = h.g; h.lh = vec3(-0.08, 1.02, 0.34);
	return h;
}

Pose arm(vec3 sh, vec3 hand, float sd, bool fore) {
	const float A = 0.285, B = 0.275;
	vec3 to = hand - sh; float l = clamp(length(to), 0.12, A + B - 0.004); vec3 d = normalize(to);
	float x = (A * A - B * B + l * l) / (2.0 * l), y = sqrt(max(0.0, A * A - x * x));
	vec3 pole = normalize(vec3(sd * 0.75, -0.8, -0.45)); pole = normalize(pole - d * dot(pole, d));
	vec3 el = sh + d * x + pole * y, end = sh + d * l;
	vec3 a = fore ? el : sh, b = fore ? end : el;
	return Pose(along_y(normalize(a - b), vec3(0.0, 0.0, 1.0)), a);
}

// ---------- Записані рухи (tools/bake_anims.gd) ----------
// Меч і алебарда рухаються за записами цілком; пікінери й стрільці беруть із них ходу, а стрільці ще й прицілювання.
uniform sampler2D anim : filter_nearest, repeat_disable;
uniform bool mocap = false;
uniform float tossed = 0.0;      // яку частку пік уже кинуто
uniform float prayer = 0.0;      // перед боєм стають на коліна (швейцарці й ландскнехти): 0…1
// Хто молиться: майже всі, але встають і стають не разом.
float prays(float s) { return fract(s * 77.0) < 0.85 ? smoothstep(0.55 * fract(s * 23.0), 0.55 * fract(s * 23.0) + 0.45, prayer) : 0.0; }
uniform float repose = 0.0;  // давно стоять, ворога не видно: 0…1
uniform float shot_t = -100.0;      // коли загін вистрілив востаннє
struct Key { vec4 q; vec3 p; };
Key mixk(Key a, Key b, float w) { return Key(normalize(mix(a.q, dot(a.q, b.q) < 0.0 ? -b.q : b.q, w)), mix(a.p, b.p, w)); }
Key clip_at(vec4 c, int id, float u) {
	float x = c.w > 0.5 ? fract(u) * c.y : clamp(u, 0.0, 1.0) * (c.y - 1.0), i = floor(x);
	int r0 = int(c.x + i), r1 = int(c.x + (c.w > 0.5 ? mod(i + 1.0, c.y) : min(i + 1.0, c.y - 1.0)));
	return mixk(Key(texelFetch(anim, ivec2(id * 2, r0), 0), texelFetch(anim, ivec2(id * 2 + 1, r0), 0).xyz), Key(texelFetch(anim, ivec2(id * 2, r1), 0), texelFetch(anim, ivec2(id * 2 + 1, r1), 0).xyz), x - i);
}
Pose key_pose(Key k, int id) {
	vec3 piv = id == 0 ? vec3(0.0, 0.95, 0.0) : (id == 1 ? vec3(0.0, 1.50, 0.0) : vec3(0.0));
	if (id >= 2 && id <= 5) piv = vec3(id < 4 ? -0.105 : 0.105, id % 2 == 0 ? 0.93 : 0.52, 0.0);
	vec4 q = k.q; vec3 a = q.xyz * 2.0;
	float xx = a.x * q.x, yy = a.y * q.y, zz = a.z * q.z, xy = a.x * q.y, xz = a.x * q.z, yz = a.y * q.z, wx = a.x * q.w, wy = a.y * q.w, wz = a.z * q.w;
	mat3 r = mat3(vec3(1.0 - yy - zz, xy + wz, xz - wy), vec3(xy - wz, 1.0 - xx - zz, yz + wx), vec3(xz + wy, yz - wx, 1.0 - xx - yy));
	return Pose(r, k.p - r * piv);
}
Pose mixp(Pose a, Pose b, float w) {
	if (w <= 0.0) return a;
	mat3 m = mat3(mix(a.r[0], b.r[0], w), mix(a.r[1], b.r[1], w), mix(a.r[2], b.r[2], w));
	vec3 y = normalize(m[1]), x = normalize(m[0] - y * dot(m[0], y));
	return Pose(mat3(x, y, cross(x, y)), mix(a.o, b.o, w));
}
// Укол двома руками (запис багнетного випаду): піка й алебарда. Стійка — перший кадр, f — хід дії, за 0.58 влучає.
Pose stab_pose(int id, float f) { return key_pose(clip_at(STAB, id, f < 0.58 ? f / 0.58 * STAB.z : STAB.z + (f - 0.58) / 0.42 * (1.0 - STAB.z)), id); }

// limp > 0 — полеглий: руки й ноги розкидані
// gt: фаза кроку, стійка 0…1, рух уперед і вбік (−1…1)
Pose bone_pose(int id, int kind, vec4 cd, vec4 gt, float now, float speed, float aim, float couch, float limp, float fear, float mo, float kn, float clutch, float kl) {
	bool cav = kind >= 5;
	float s = cd.w, alive = 1.0 - limp, mv = clamp(speed / 1.0, 0.0, 1.0) * alive, run = smoothstep(5.2, 8.0, speed);
	float ph = gt.x + (cav ? s * 40.0 : s * 0.5), gw = gt.y;
	float rk = kind == 1 ? clamp(1.0 - cd.z, 0.0, 1.0) : step(cd.z, 0.5);
	bool high = cd.y > 1.3 && cd.y < 1.7;          // переступає
	// розмах ноги — рівно такий, щоб ступня стояла на землі, а не ковзала
	float amp = min(0.92, 0.55 * (0.45 + 0.15 * speed)) * mv * (high ? 1.5 : 1.0);
	float lean = (0.03 + 0.05 * mv + 0.16 * run) + 0.05 * gw + (kind == 0 ? 0.10 * pike_down(cd) * alive : 0.0);
	float br = kind == 0 ? pike_brace(cd) * (1.0 - mv) * alive : 0.0;
	lean += 0.30 * br;
	float stance = max(gw, max(kind == 0 ? pike_down(cd) : 0.0, aim * rk)) * (1.0 - mv) * alive;
	vec3 bob = vec3(0.0, (1.0 - abs(sin(ph))) * (0.02 + 0.05 * run) * mv - stance * 0.05 - br * 0.17 - (cav ? 0.0 : max(kn, kl) * 0.45), 0.0);
	float idle = sin(now * 1.3 + s * 50.0) * 0.015;
	Pose root = Pose(mat3(1.0), vec3(0.0));
	mat3 seat_r = mat3(1.0); vec3 seat_p = vec3(0.0);
	if (cav) {
		if (id >= 20) return horse_pose(id, cd, gt, now, speed, fear, limp, clutch);
		clutch = 0.0;
		// вершник сидить у сідлі: їде з конем, а нахил гасить тілом; на рисі ледь підводиться в стременах
		vec4 tl = horse_tilt(cd, gt, now, speed) * alive; Pose tr = horse_trunk(tl); float gal = smoothstep(5.2, 7.2, speed) * mv;
		seat_r = tr.r; seat_p = tr.r * vec3(0.0, 1.60, -0.05) + tr.o; mat3 rr = rx(tl.x * 0.45);
		root = Pose(rr, seat_p + vec3(0.0, max(0.0, tl.y) * 0.7, 0.0) - rr * vec3(0.0, 0.94, 0.0));
		lean = 0.02 + 0.20 * gal + 0.10 * couch; mv *= 0.25;
		bob = vec3(0.0);
	}
	// наляканий озирається: спершу голова, за нею плечі
	float look = fear > 0.0 && limp <= 0.0 ? smoothstep(1.0 - 0.75 * fear, 1.15 - 0.6 * fear, sin(now * 0.9 + s * 63.0)) * (fract(s * 19.0) < 0.5 ? -1.0 : 1.0) * (cd.y < 3.0 ? 1.0 : 0.0) : 0.0;
	Pose torso = mul(root, about(rx(lean + idle) * ry(look * 0.55 + sin(ph) * 0.10 * mv + (kind != 1 ? -0.25 * stance : 0.0)), vec3(0.0, 0.95, 0.0), bob));
	// піка опущена: тулуб і ноги — із запису, руки самі дотягуються до древка
	float st = mocap && kind == 0 ? pike_down(cd) * (1.0 - mv) * (1.0 - pike_brace(cd)) * alive * (1.0 - kn) : 0.0, sf = floor(cd.y + 0.004) == 4.0 ? fract(cd.y + 0.004) : 0.0;
	if (st > 0.0 && id != 10 && id != 11) torso = mixp(torso, stab_pose(0, sf), st);
	float cr = mocap && kind == 0 ? pike_down(cd) * mv * (1.0 - smoothstep(2.4, 3.6, speed)) * alive * (1.0 - kn) : 0.0, cph = (gt.x + s * 0.5) / 6.2832;
	if (cr > 0.0 && id != 10 && id != 11) torso = mixp(torso, key_pose(clip_at(CROUCH, 0, cph), 0), cr);
	// корпус теж не під лінійку: хто пхає плечем, хто відхилився, хто глянув убік
	Pose own = Pose(mat3(1.0), vec3(0.0)), nod = own;
	if (st > 0.0 && id != 10 && id != 11) {
		float h1 = fract(s * 33.3), h2 = fract(s * 51.9), hv = sin(now * (0.9 + 0.6 * h2) + s * 60.0);
		own = about(rx(((h1 - 0.40) * 0.34 + 0.05 * hv) * st) * ry((h2 - 0.5) * 0.55 * st), vec3(0.0, 0.95, 0.0), vec3(0.0)); torso = mul(own, torso);
		nod = about(ry(((fract(s * 77.7) - 0.5) * 0.9 - (h2 - 0.5) * 0.55 + 0.12 * hv) * st) * rx((0.22 * (fract(s * 19.9) - 0.3) - (h1 - 0.40) * 0.30) * st), vec3(0.0, 1.5, 0.0), vec3(0.0));
	}
	if (id == 0) return torso;
	if (id == 1 && st > 0.99) return mul(mul(own, stab_pose(1, sf)), nod);
	if (id == 1) return mul(torso, about(ry(look * 1.15 + (s - 0.5) * 0.5 * (1.0 - stance) + sin(now * 0.4 + s * 60.0) * 0.25 * (1.0 - stance) * (1.0 - mv)) * rx(-lean * 0.8 + aim * rk * 0.12 * (kind == 1 ? 1.0 : 0.0)), vec3(0.0, 1.55, 0.0), vec3(0.0)));
	if (id >= 2 && id <= 5) {
		float sd = id < 4 ? -1.0 : 1.0; bool low = id % 2 == 1;
		float w = ph + (sd > 0.0 ? 3.1416 : 0.0);
		float a = sin(w) * amp, bend = max(0.0, cos(w)) * mix(0.55, 1.25, run) * mv;
		// нахил стегна вперед (hx) і вбік (hz): хода, стійка, відпочинок і падіння переходять одне в одне без ривка
		float rest = (1.0 - mv) * (1.0 - stance);
		float hx = -a * (0.35 + 0.65 * abs(gt.z)) + stance * (sd < 0.0 ? -0.42 - 0.55 * br : 0.34 + 0.30 * br) + rest * (s - 0.5) * 0.12 * sd;
		float hz = a * gt.w * 0.45 + sd * (0.10 * stance + (0.05 + s * 0.05) * rest);
		bend = bend * (0.6 + 0.4 * abs(gt.z)) + stance * (sd < 0.0 ? 0.30 + 0.75 * br : 0.12 + 0.10 * br);
		float kk = max(kn, kl); if (kk > 0.0) { hx = mix(hx, sd < 0.0 ? -1.42 : 0.10, kk); hz = mix(hz, sd * 0.12, kk); bend = mix(bend, sd < 0.0 ? 1.45 : 1.55, kk); }
		if (cav) { hx = kind == 5 ? -0.62 : -0.88; hz = sd * 0.40; bend = kind == 5 ? 0.42 : 0.95; }
		hx = mix(hx, (fract(s * 13.0 + sd) - 0.5) * 0.35, limp); hz = mix(hz, sd * (0.10 + 0.35 * fract(s * 29.0)), limp); bend = mix(bend, fract(s * 37.0 + sd * 0.3) * 0.45, limp);
		mat3 th = rz(hz) * rx(hx);
		Pose hip = Pose(mat3(1.0), root.o + bob); if (cav) hip = Pose(seat_r, seat_p - seat_r * vec3(0.0, 0.94, 0.0));
		hip = mul(hip, about(th, vec3(0.105 * sd, 0.93, 0.0), vec3(0.0)));
		if (low) hip = mul(hip, about(rx(bend), vec3(0.105 * sd, 0.52, 0.0), vec3(0.0)));
		if (st > 0.0) hip = mixp(hip, stab_pose(id, sf), st);
		return hip;
	}
	Hold h = hold_of(kind, cd, gw, 1.0 - mv, now, aim, couch, mo);
	if (kl > 0.0 && kind == 1) h.g.y += 0.45 * kl * aim * clamp(cd.z, 0.0, 1.0);      // заряджає на коліні: приклад лишається на землі
	// рана: ліва рука затискає бік, права спирається на зброю
	if (kn > 0.0 && kind != 0 && !cav) { h.g = mix(h.g, vec3(0.30, 1.10, 0.34), kn * 0.8); h.d = normalize(mix(h.d, vec3(0.05, -0.85, 0.45), kn * 0.8)); h.rh = h.g; h.lh = mix(h.lh, vec3(-0.06, 1.10, 0.17), kn); }
	if (clutch > 0.0) { h.rh = mix(h.rh, vec3(0.05, 1.08, 0.18), clutch); h.lh = mix(h.lh, vec3(-0.07, 1.14, 0.17), clutch); }
	if (limp > 0.0) {
		h.rh = mix(h.rh, vec3(0.35 + 0.25 * fract(s * 17.0), 1.45 + 0.35 * (fract(s * 23.0) - 0.5), 0.06), limp); h.lh = mix(h.lh, vec3(-0.40 - 0.2 * fract(s * 7.0), 1.30 + 0.5 * (fract(s * 31.0) - 0.5), 0.05), limp);
		h.g = mix(h.g, vec3(0.75, 0.9, 0.02), limp); h.d = normalize(mix(h.d, normalize(vec3(0.3 - s * 0.8, 1.0, 0.0)), limp));
	}
	vec3 shR = torso.r * vec3(0.205, 1.41, 0.0) + torso.o, shL = torso.r * vec3(-0.205, 1.41, 0.0) + torso.o;
	vec3 wo = root.o + bob; if (cav) { h.g = root.r * h.g; h.rh = root.r * h.rh; h.lh = root.r * h.lh; h.d = mix(h.d, root.r * h.d, 0.6); h.d = normalize(h.d); }
	if (id == 10) return Pose(along_y(h.d, vec3(0.0, h.d.z > 0.7 ? 1.0 : 0.0, h.d.z > 0.7 ? 0.0 : 1.0)), h.g + wo);
	if (id == 11) return Pose(mat3(1.0), h.lh + wo);
	if (id >= 8) return arm(shR, h.rh + wo, 1.0, id == 9);
	return arm(shL, h.lh + wo, -1.0, id == 7);
}

// Наскільки крок бічний. Назад — та сама хода задом наперед: фаза сама йде у зворотний бік (emit), тож ноги не перестрибують.
// Ноги йдуть туди, куди йде людина, хоч тулуб дивиться на ворога: записів лише три — уперед, назад і боком, решту кутів доводить поворот ніг у стегнах.
// x — частка приставного кроку, y — на скільки повернути його, z — на скільки повернути ходу. Назад-навскіс фазу крутить модуль (men.cpp, −0,7).
vec3 heading(vec4 gt, float run) {
	float th = atan(gt.w, gt.z), t = abs(th), sg = gt.w > 0.0 ? 1.0 : -1.0;
	return vec3(smoothstep(0.75, 1.20, t) * (1.0 - smoothstep(2.12, 2.57, t)) * (1.0 - run), th - sg * 1.5708, t > mix(1.5708, 2.3462, step(0.001, run)) ? th - sg * 3.14159 : th);
}
// Той самий запис, повернутий довкола прямовисної осі.
Key yawk(Key k, float a) {
	float s = sin(a * 0.5), c = cos(a * 0.5); vec3 u = vec3(0.0, s, 0.0);
	return Key(vec4(c * k.q.xyz + k.q.w * u + cross(u, k.q.xyz), c * k.q.w - s * k.q.y), ry(a) * k.p);
}
bool recorded(int kind) { return mocap && duty == 0 && (kind == 2 || kind == 3); }

Pose recorded_pose(int id, int kind, vec4 cd, vec4 gt, float now, float speed, float mo) {
	bool two = kind == 3;
	float s = cd.w, mv = clamp(speed, 0.0, 1.0), run = smoothstep(4.4, 7.0, speed), ph = (gt.x + s * 0.5) / 6.2832, tm = now * (0.24 + s * 0.05) + s * 7.0;
	Key k;
	if (mv < 1.0) { k = clip_at(two ? H_IDLE : S_IDLE, id, tm); if (!two) k = mixk(k, clip_at(S_REST, id, tm * 1.4), gt.y); else if (s > 0.5) k = mixk(clip_at(H_IDLE2, id, tm * 0.8), k, gt.y); }      // поки спокійно, кожен другий спирається на алебарду
	if (mv > 0.0) {
		bool leg = id >= 2 && id <= 5;
		Key w = clip_at(two || leg ? H_WALK : S_WALK, id, ph);
		// запис дворучного бігу — біг спиною вперед: крутимо його назад, із тієї ж ноги, що й хода
		if (run > 0.0) w = mixk(w, clip_at(two && !leg ? H_RUN : S_RUN, id, two && !leg ? 0.91 - ph : ph), run);
		vec3 hw = heading(gt, run); if (leg) w = yawk(w, hw.z);
		if (hw.x > 0.0) { Key d = clip_at(gt.w > 0.0 ? (two ? H_RIGHT : S_RIGHT) : (two ? H_LEFT : S_LEFT), id, ph); if (leg) d = yawk(d, hw.y); w = mixk(w, d, hw.x); }
		if (mv < 1.0) k = mixk(k, w, mv); else k = w;
	}
	float a = floor(cd.y + 0.004), f = cd.y - a; int how = how_of(mo); float pick = fract(s * 47.0);
	if (a == 3.0) {
		vec4 c = two ? (how == 2 ? (pick < 0.5 ? THRUST : STAB) : (how == 0 ? H_A2 : (how == 3 ? BUTT : H_A1))) : (how == 1 ? S_A1 : (how == 3 ? S_A2 : (how == 2 ? S_A5 : S_A4)));
		float u = f < 0.58 ? f / 0.58 * c.z : c.z + (f - 0.58) / 0.42 * (1.0 - c.z);
		k = mixk(k, clip_at(c, id, u), smoothstep(0.0, 0.16, f) * (1.0 - smoothstep(0.84, 0.98, f)));
	} else if (a == 5.0) k = mixk(k, clip_at(two ? H_HIT1 : (pick < 0.5 ? DEFEND : S_HIT1), id, f), smoothstep(0.0, 0.14, f) * (1.0 - smoothstep(0.70, 0.98, f)));
	else if (a == 6.0) k = mixk(k, clip_at(two ? (pick < 0.5 ? H_HIT2 : H_HIT3) : (mv > 0.6 ? HIT_WALK : (pick < 0.5 ? S_HIT2 : S_HIT3)), id, f), smoothstep(0.0, 0.10, f) * (1.0 - smoothstep(0.72, 0.98, f)));
	else if (a == 7.0 && pick < 0.6) k = mixk(k, clip_at(KNOCK, id, f), smoothstep(0.0, 0.07, f) * (1.0 - smoothstep(0.88, 0.99, f)));      // збили: перекотився й устав
	else if (a == 7.0) k = mixk(k, clip_at(D1, id, mix(0.56, 0.80, smoothstep(0.0, 0.20, f))), smoothstep(0.0, 0.07, f) * (1.0 - smoothstep(0.60, 0.98, f)));      // збили з ніг: упав навзнак, тоді встає
	else if (a == 9.0 && pick < 0.4) k = mixk(k, clip_at(DIZZY, id, now * 0.42 + s * 7.0), smoothstep(0.0, 0.2, f) * (1.0 - smoothstep(0.8, 1.0, f)));      // приголомшений
	else if (a == 13.0) k = mixk(k, clip_at(pick < 0.55 ? CHEER1 : CHEER2, id, now * (0.42 + 0.2 * s) + s * 9.0), smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.82, 0.97, f)));
	else if (a == 11.0) k = mixk(k, clip_at(D2, id, 0.50 + 0.06 * sin(now * 1.7 + s * 9.0)), kneel_of(cd));
	if (mv < 1.0 && a < 1.9 && gt.y < 1.0) {
		// стоїть без діла: раз на пів хвилини розминає плечі
		float T = 24.0 + s * 14.0, u = fract(now / T + s * 19.0) * T / 3.2;
		if (u < 1.0) k = mixk(k, clip_at(SHAKE, id, u), smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.85, 1.0, u)) * (1.0 - mv) * (1.0 - gt.y));
	}
	return key_pose(k, id);
}

// Поза кістки: запис, формула або їх суміш.
Pose any_pose(int id, int kind, vec4 cd, vec4 gt, float now, float speed, float aim, float couch, float fear, float mo, float low) {
	if (mocap && kind == 0 && (floor(cd.y + 0.004) == 14.0 || cd.w < tossed)) return recorded_pose(id, 2, vec4(cd.x, min(cd.y, 1.0), cd.zw), gt, now, speed, mo);      // без піки руки вільні
	if (recorded(kind)) return recorded_pose(id, kind, cd, gt, now, speed, mo);
	Pose p = bone_pose(id, kind, cd, gt, now, speed, aim, couch, 0.0, fear, mo, max(kneel_of(cd), kind == 0 && prayer > 0.0 ? prays(cd.w) * (1.0 - clamp(speed * 1.5, 0.0, 1.0)) : 0.0), 0.0, low);
	if (!mocap || (kind > 1 && kind < 4 && duty == 0) || kind > 4) return p;          // гармаш ходить, як усі: ноги із запису
	float mv = clamp(speed, 0.0, 1.0);
	if (mv > 0.0 && id >= 2 && id <= 5) {
		float ph = (gt.x + cd.w * 0.5) / 6.2832, run = smoothstep(4.4, 7.0, speed);
		Key w = clip_at(H_WALK, id, ph); if (run > 0.0) w = mixk(w, clip_at(S_RUN, id, ph), run);      // ноги в усіх із двох записів, де ступня найменше їде (tests/steps.tscn)
		vec3 hw = heading(gt, run); w = yawk(w, hw.z);
		if (hw.x > 0.0) w = mixk(w, yawk(clip_at(gt.w > 0.0 ? S_RIGHT : S_LEFT, id, ph), hw.y), hw.x);
		p = mixp(p, key_pose(w, id), mv);
	}
	if (kind == 1 && cd.y < 2.9) {
		// ворог близько: аркебуза вже не на плечі, а в руках
		float al = max(gt.y, aim), run = smoothstep(4.4, 7.0, speed);
		if (al * mv > 0.0 && (id < 2 || id > 5)) p = mixp(p, key_pose(clip_at(G_WALK2, id, (gt.x + cd.w * 0.5) / 6.2832), id), al * mv * (1.0 - run));
		float st = gt.y * (1.0 - aim) * (1.0 - mv) * (1.0 - low);
		if (st > 0.0) p = mixp(p, key_pose(clip_at(G_IDLE, id, now * 0.25 + cd.w * 5.0), id), st);
	}
	if (kind == 1) {
		float k = aim * clamp(1.0 - cd.z, 0.0, 1.0) * (1.0 - mv) * free_of(cd.y), age = now - shot_t - fract(cd.w * 91.0) * 0.2;
		if (k > 0.0) {
			Key a = clip_at(G_AIM, id, now * 0.2 + cd.w * 5.0);
			if (age > 0.0 && age < 1.2) a = mixk(a, clip_at(G_FIRE, id, age / 1.2), 1.0 - smoothstep(0.9, 1.2, age));
			Pose q = key_pose(a, id);
			// аркебуза б'є дужче за гвинтівку із запису: плечі назад, дуло вгору
			float r = smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.07, 0.60, age)) * (0.7 + 0.6 * fract(cd.w * 23.0));
			if (id < 2 || id > 5) q = mul(about(rx(-0.15 * r), vec3(0.0, 0.95, 0.0), vec3(0.0, 0.0, -0.05 * r)), q);
			if (low > 0.0) { if (id >= 2 && id <= 5) k *= 1.0 - low; else q.o.y -= 0.45 * low; }
			p = mixp(p, q, k);
		}
	}
	return p;
}

// Дрібне життя поверх будь-якої пози: переступають, озираються, перемовляються, поправляють капелюх, хрестяться, сідають,
// а в бою — тріумфують і пригинаються від куль.
// Зріст: від 1,60 до 1,90 м, середніх більше. Вершник і кінь ростуть разом, тож у них розкид малий.
float tall(float s, int kind) { return kind < 4 ? 0.915 + 0.085 * (fract(s * 13.31) + fract(s * 41.73)) : 0.95 + s * 0.10; }
float rnd(float x) { return fract(sin(x * 12.9898) * 43758.5453); }
// Сидить на траві: коліна вгору, руки на колінах, зброя поруч.
Pose seat(int id, float s, float now) {
	float lean = 0.16 + 0.14 * fract(s * 31.0) + 0.02 * sin(now * 1.1 + s * 30.0), sd = id < 4 ? -1.0 : 1.0;
	if (id >= 2 && id <= 5) {
		float up = 1.95 + 0.25 * fract(s * 43.0 + sd * 0.3); vec3 hip = vec3(0.105 * sd, 0.93, 0.0), kn = vec3(0.105 * sd, 0.52, 0.0);
		Pose t = about(rz(sd * (0.12 + 0.2 * fract(s * 19.0))) * rx(-up), hip, vec3(0.0, -0.77, 0.0));
		if (id % 2 == 0) return t;
		vec3 k = t.r * kn + t.o; mat3 r = rx(-(0.35 + (up - 1.95) * 1.6)); return Pose(r, k - r * kn);
	}
	Pose b = about(rx(lean), vec3(0.0, 0.95, 0.0), vec3(0.0, -0.77, 0.0));
	if (id == 0) return b;
	if (id == 1) return mul(b, about(rx(-0.1) * ry(0.6 * sin(now * 0.25 + s * 60.0)), vec3(0.0, 1.5, 0.0), vec3(0.0)));
	if (id == 10) return Pose(ry(0.35) * rx(1.54), vec3(0.45, 0.05, -0.55));
	if (id == 11) return Pose(rx(-1.5), vec3(-0.55, 0.08, 0.1));
	sd = id < 8 ? -1.0 : 1.0; bool fore = id == 7 || id == 9;
	return arm(b.r * vec3(0.205 * sd, 1.41, 0.0) + b.o, vec3(0.17 * sd, 0.42, 0.36), sd, fore);
}
Pose lively(int id, int kind, Pose q, vec4 cd, vec4 gt, float now, float speed, float fear) {
	if (!mocap || kind > 3) return q;
	float s = cd.w, a = floor(cd.y + 0.004), f = cd.y - a; bool upper = id < 2 || id > 5;
	const vec3 HIP = vec3(0.0, 0.95, 0.0);
	if (a == 13.0) {
		float e = smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.82, 0.97, f)), pump = sin(now * (7.0 + s * 3.0) + s * 40.0);
		if (kind > 0 && duty == 0) {
			const vec3 SR = vec3(0.205, 1.41, 0.0), SL = vec3(-0.205, 1.41, 0.0);
			vec3 hr = vec3(0.27, 1.84 + 0.10 * pump, 0.10 + 0.06 * pump), hl = vec3(-0.27, 1.82 + 0.10 * sin(now * 8.0 + s * 70.0), 0.12);
			bool both = fract(s * 9.0) > 0.45;
			if (id == 8 || id == 9) q = mixp(q, arm(SR, hr, 1.0, id == 9), e);
			else if (id == 10) q = mixp(q, Pose(rx(0.28 * pump) * rz(-0.18), hr), e);
			else if (both && (id == 6 || id == 7)) q = mixp(q, arm(SL, hl, -1.0, id == 7), e);
			else if (both && id == 11) q = mixp(q, Pose(rx(-0.4), hl), e);
		}
		if (id == 1) q = mul(about(rx(-0.25 * e), vec3(0.0, 1.5, 0.0), vec3(0.0)), q);
		return q;
	}
	if (a == 15.0) {
		float e = smoothstep(0.0, 0.14, f) * (1.0 - smoothstep(0.55, 0.96, f)), side = fract(s * 41.0) - 0.5;
		if (id >= 2 && id <= 5) return mixp(q, key_pose(clip_at(CROUCH, id, 0.30 + s * 0.2), id), e);
		q = mul(about(rx((kind == 0 ? 0.16 : 0.42) * e) * ry(side * 0.5 * e), HIP, vec3(0.0, -0.19 * e, 0.05 * e)), q);
		if (id == 1) q = mul(about(rx(0.30 * e), vec3(0.0, 1.35, 0.1), vec3(0.0)), q);
		return q;
	}
	float calm = (1.0 - clamp(speed * 1.5, 0.0, 1.0)) * (1.0 - gt.y) * free_of(cd.y) * (1.0 - fear);      // сидів і почув тривогу — підводиться, а не опиняється на ногах
	if (calm <= 0.01) return q;
	// сіли відпочити
	if (kind > 0 && duty == 0 && fract(s * 61.0) < 0.42) {
		float w = smoothstep(0.35 + 0.45 * fract(s * 17.0), 0.45 + 0.45 * fract(s * 17.0), repose) * calm;
		if (w > 0.0) { q = mixp(q, seat(id, s, now), w); if (w > 0.5) return q; }
	}
	if (prayer > 0.0 && kind > 0 && duty == 0) {
		// коліна на землі, голова схилена, зброя поруч
		float w = prays(s) * calm;
		if (w > 0.0) {
			Pose r;
			if (id == 10) r = Pose(ry(0.2) * rx(1.54), vec3(0.45, 0.05, -0.35));
			else if (id == 11) r = Pose(rx(-1.5), vec3(-0.5, 0.08, 0.1));
			else r = key_pose(clip_at(PRAY, id, 0.35 + 0.22 * sin(now * 0.35 + s * 20.0)), id);
			q = mixp(q, r, w); if (w > 0.5) return q;
		}
	}
	// вага з ноги на ногу
	float sway = sin(now * (0.35 + s * 0.25) + s * 60.0); sway = sway * abs(sway) * calm;
	if (upper) q = mul(about(rz(-0.035 * sway) * ry(0.05 * sway), HIP, vec3(0.030 * sway, 0.0, 0.0)), q);
	float T = 6.0 + s * 6.0, x = now / T + s * 13.0, u = fract(x), r = rnd(floor(x) + s * 78.2);
	float e = smoothstep(0.0, 0.09, u) * (1.0 - smoothstep(0.34, 0.44, u)) * calm;
	if (e <= 0.0) return q;
	const vec3 NECK = vec3(0.0, 1.5, 0.0);
	if (r < 0.22) {      // заговорив до сусіда
		float sd = s < 0.5 ? -1.0 : 1.0, talk = sin(now * 5.0 + s * 20.0) * 0.06;
		if (upper && kind > 0) q = mul(about(ry(sd * 0.45 * e), HIP, vec3(0.0)), q);
		if (id == 1) q = mul(about(ry(sd * 0.75 * e) * rx(talk * e), NECK, vec3(0.0)), q);
	} else if (r < 0.45) {      // озирнувся
		if (id == 1) q = mul(about(ry(sin(u * 14.0) * 0.9 * e), NECK, vec3(0.0)), q);
	} else if (r < 0.60 && kind != 2 && duty == 0) {      // поправив капелюх
		if (id == 6 || id == 7) q = mixp(q, arm(vec3(-0.205, 1.41, 0.0), vec3(-0.10, 1.74 + 0.02 * sin(now * 9.0), 0.13), -1.0, id == 7), e);
		if (id == 1) q = mul(about(rx(0.14 * e), NECK, vec3(0.0)), q);
	} else if (r < 0.70 && kind < 2) {      // перехрестився
		float c = u / 0.36 * 4.0; vec3 h0 = vec3(0.02, 1.68, 0.15), h1 = vec3(0.02, 1.15, 0.22), h2 = vec3(-0.15, 1.42, 0.17), h3 = vec3(0.17, 1.42, 0.17);
		vec3 h = c < 1.0 ? h0 : (c < 2.0 ? mix(h0, h1, smoothstep(0.0, 0.5, c - 1.0)) : (c < 3.0 ? mix(h1, h2, smoothstep(0.0, 0.5, c - 2.0)) : mix(h2, h3, smoothstep(0.0, 0.5, c - 3.0))));
		if (kind == 0 && (id == 8 || id == 9)) q = mixp(q, arm(vec3(0.205, 1.41, 0.0), h, 1.0, id == 9), e);
		if (kind == 1 && (id == 6 || id == 7)) q = mixp(q, arm(vec3(-0.205, 1.41, 0.0), h * vec3(-1.0, 1.0, 1.0), -1.0, id == 7), e);
		if (id == 1) q = mul(about(rx(0.22 * e), NECK, vec3(0.0)), q);
	} else if (r < 0.80) {      // потягнувся, розправив плечі
		if (upper) q = mul(about(rx(-0.13 * e), HIP, vec3(0.0)), q);
	}
	return q;
}

// чи є ця деталь у цього бійця
bool wears(int va, float s, float rank) {
	if (va == 0) return true;
	// зліплені руками голови (60…) й тіла (160…): десятки — скільки їх, одиниці — котра
	if (va >= 50) { int w = va >= 150 ? va - 150 : va - 50, all = w / 10; return int(floor(fract(s * (va >= 150 ? 67.3 : 91.7)) * float(all))) == w - all * 10; }
	if (va < 20) { int k = int(floor(fract(s * 91.7) * 10.0)); int has = k < 4 ? 10 : (k < 7 ? 13 : (k < 9 ? 11 : 12)); return va == has; }
	if (va == 20) return rank < 3.5 || fract(s * 53.0) < 0.35;
	if (va == 32) return fract(s * 37.0) < 0.45;      // гаманець
	if (va == 33) return fract(s * 71.0) >= 0.68 && fract(s * 71.0) < 0.90;      // самі вуса; решта голені
	if (va == 34) return fract(s * 71.0) < 0.16;      // борода лопатою до грудей
	if (va == 35) return fract(s * 59.0) < 0.34;      // волосся до коміра
	return fract(s * 71.0) < 0.6;
}

float sqr(float a) { return a * a; }
// Обличчя: у кожного свій череп, ніс, щелепа й щоки. Міняє лише те, що нижче від шолома, тож убори сідають, як сиділи; борода їде разом із щелепою.
vec3 phiz(vec3 v, float s) {
	float y = v.y - 1.655, z = v.z - 0.012, x = abs(v.x), under = 1.0 - smoothstep(0.035, 0.060, y), over = smoothstep(-0.150, -0.105, y);
	if (under <= 0.0 || over <= 0.0) return v;
	float a = fract(s * 113.0) - 0.5, b = fract(s * 131.0) - 0.5, c = fract(s * 149.0) - 0.5, d = fract(s * 167.0) - 0.5, e = fract(s * 179.0) - 0.5, front = smoothstep(0.0, 0.05, z), k = under * over;
	float jaw = smoothstep(-0.010, -0.085, y);
	v.x *= 1.0 + k * (0.15 * a + 0.26 * b * jaw);                      // вузьке чи широке; щелепа гостра чи квадратна
	v.y -= k * jaw * 0.020 * c;                                       // коротке чи довге підборіддя
	v.z += k * front * jaw * 0.014 * d;                               // виступає чи втоплене
	float cheek = exp(-(sqr((x - 0.052) / 0.020) + sqr((y + 0.022) / 0.024)));
	v.xz += k * front * cheek * vec2(sign(v.x) * 0.016, 0.010) * (e - 0.12);      // запалі щоки чи повні
	float nose = exp(-sqr(x / 0.016)) * smoothstep(0.034, -0.012, y) * smoothstep(-0.040, -0.024, y) * front;
	v.z += nose * 0.020 * (fract(s * 191.0) - 0.42);                  // довгий чи кирпатий
	v.z += exp(-sqr(x / 0.014)) * exp(-sqr((y - 0.008) / 0.012)) * front * 0.007 * step(0.62, fract(s * 197.0));      // із горбинкою
	v.y -= nose * 0.008 * (fract(s * 199.0) - 0.3);
	v.x += nose * 0.006 * (fract(s * 211.0) < 0.12 ? 1.0 : 0.0);      // колись ламаний
	v.z += exp(-(sqr((x - 0.034) / 0.022) + sqr((y - 0.041) / 0.011))) * front * 0.006 * (fract(s * 223.0) - 0.4);      // надбрів'я
	return v;
}

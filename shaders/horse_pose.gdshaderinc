// Кінь: алюри, ноги, шия, хвіст. Кістки: 20 тулуб, 21 шия, 31 голова, 30 і 36 хвіст; ноги 22…29 (верх і п'ясток), 32…35 копита.
// Копито спершу знає, де стоїть на землі, а вже нога дотягується до нього, — тому воно не ковзає.
// Скільки метрів за один повний крок коня (те саме в emit у men.cpp і block.gd).
float horse_step(float speed) { return 1.2 + 0.35 * max(1.0, speed); }
// Скільки повних кроків за тик (men.cpp рахує так само) і яку частку найдовшого кроку робить нога: d — метрів за тик, sp — згладжена швидкість, da — поворот.
vec2 horse_pace(float d, float sp, float da) {
	float r = max(d / (sp < 1.0 ? 1.55 * max(0.3, sp) : horse_step(sp)), min(0.7, abs(da) * 4.0) / 6.2832);
	return vec2(r, min(1.0, d / max(r, 0.0005) / horse_step(sp)));
}
varying flat float h_spin;      // на скільки радіан кінь завертає за повний крок
float horse_phase(vec4 cd, vec4 gt) { return (gt.x + cd.w * 40.0) / 6.2832; }
#include "horse_clips.gdshaderinc"
uniform sampler2D horse_anim : filter_nearest, repeat_disable;
// Рядок запису r (дробовий) у блоці з 32, що починається з base; loop — по колу.
vec3 horse_row(int col, int base, float x, bool loop) {
	float i = floor(x); int a = int(i), b = loop ? (a + 1) % 32 : min(a + 1, 31);
	return mix(texelFetch(horse_anim, ivec2(col, base + a), 0).xyz, texelFetch(horse_anim, ivec2(col, base + b), 0).xyz, x - i);
}
// Скільки в теперішньому русі кроку, легкого галопу й галопу із записів; решта — рись, її рахує формула.
vec3 horse_gait(float speed) {
	float trot = smoothstep(1.9, 3.0, speed), gal = smoothstep(5.2, 7.2, speed), full = smoothstep(8.5, 11.0, speed);
	return vec3(1.0 - trot, gal * (1.0 - full), gal * full);
}
vec3 horse_loop(int col, vec3 w, float c) {
	vec3 o = vec3(0.0); float x = fract(c) * 32.0;
	for (int g = 0; g < 3; g++) if (w[g] > 0.0) o += w[g] * horse_row(col, g * 32, x, true);
	return o;
}
// Разовий рух: 8 — дибки, 16 — хвицає.
vec3 horse_once(int col, float k, float f) { return horse_row(col, k == 8.0 ? 96 : 128, clamp(f, 0.0, 1.0) * 31.0, false); }
// Копито одного алюру: зсув уперед, угору, нахил. Доки стоїть, земля йде під ним рівно зі швидкістю коня.
vec3 horse_hoof(int g, int leg, float c, float step_m) {
	float v = fract(c - H_OFF[g][leg]), on = min(H_ON[g][leg], H_SWEEP[g][leg] / step_m);
	vec3 r = horse_row(2 + leg, g * 32, v < on ? v / on * 16.0 : 16.0 + (v - on) / (1.0 - on) * 15.999, true);
	r.x *= min(1.0, on * step_m / H_SWEEP[g][leg]);
	return r;
}
// нахил уперед, підскок, зсув уперед, наскільки дибки
vec4 horse_tilt(vec4 cd, vec4 gt, float now, float speed) {
	float mv = clamp(speed, 0.0, 1.0), trot = smoothstep(1.9, 3.0, speed), gal = smoothstep(5.2, 7.2, speed), c = horse_phase(cd, gt);
	float ground = min(0.62, 1.0 / horse_step(speed));
	vec3 rec = mv > 0.0 ? horse_loop(0, horse_gait(speed), c) : vec3(0.0);
	float up = -cos(12.5664 * (c - ground * 0.5)) * 0.034 * trot * (1.0 - gal) + rec.y, fwd = rec.z * mv;
	float p = rec.x, k = floor(cd.y + 0.004), f = cd.y - k, a = 0.0;
	if (k == 8.0) { a = smoothstep(0.0, 0.34, f) * (1.0 - smoothstep(0.58, 0.95, f)); a *= 1.0 + 0.08 * sin(f * 22.0); }
	if (k == 6.0) p -= 0.10 * pulse(sqrt(f));
	vec4 t = vec4(p * mv, up * mv, fwd, a);
	if (k == 8.0 || k == 16.0) t.xyz += horse_once(0, k, f);
	return t;
}
Pose horse_trunk(vec4 t) { return about(rx(t.x), vec3(0.0, 1.20, 0.0), vec3(0.0, t.y, t.z)); }

// fold — ноги підламались, limp — лежить
Pose horse_pose(int id, vec4 cd, vec4 gt, float now, float speed, float fear, float limp, float fold) {
	float s = cd.w, mv = clamp(speed, 0.0, 1.0) * (1.0 - limp), trot = smoothstep(1.9, 3.0, speed), gal = smoothstep(5.2, 7.2, speed), c = horse_phase(cd, gt), alive = 1.0 - limp;
	vec4 t = horse_tilt(cd, gt, now, speed) * vec4(alive, alive, alive, alive);
	Pose tr = horse_trunk(t);
	if (id == 20) return tr;
	// що робить, коли стоїть: опускає голову, мотає нею, озирається, б'є копитом
	float T = 7.0 + s * 7.0, x = now / T + s * 17.0, u = fract(x), r = fract(sin((floor(x) + s * 78.2) * 12.9898) * 43758.5453);
	float ev = smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.42, 0.55, u)) * (1.0 - mv) * alive * (1.0 - t.w), calm = (1.0 - gt.y) * (1.0 - fear);
	float graze = smoothstep(0.3, 0.8, calm);          // у бою не пасеться, а мотає головою
	if (id == 21 || id == 31) {
		float ka = floor(cd.y + 0.004); vec3 rn = mv > 0.0 ? horse_loop(1, horse_gait(speed), c) * mv : vec3(0.0); if (ka == 8.0 || ka == 16.0) rn += horse_once(1, ka, cd.y - ka) * alive;
		float n = 0.05 * trot * (1.0 - gal) + rn.x - 0.10 * gt.y * (1.0 - gal) - 0.12 * fear + (s - 0.5) * 0.14 + 0.02 * sin(now * 0.9 + s * 40.0) * (1.0 - mv);
		float side = 0.0, h = -0.55 * (n - rn.x) + rn.y * 0.6 + 0.10 * gt.y * (1.0 - gal), shake = 0.0;
		if (r < 0.30) { n += 0.95 * ev * graze; h += 0.25 * ev * graze; shake = 0.22 * sin(now * 19.0) * ev * (1.0 - graze); }
		else if (r < 0.62) { float q = sin(now * 7.0 + s * 9.0); n += (0.10 * q - 0.05) * ev; h += 0.24 * q * ev; }
		else if (r < 0.80) side = (s < 0.5 ? -1.0 : 1.0) * 0.50 * ev;
		else if (r < 0.88) shake = 0.22 * sin(now * 19.0) * ev;
		n = mix(n, 0.42 - 0.75 * fold, limp); h = mix(h, 0.15 + s * 0.2, limp);
		Pose nk = mul(tr, about(ry(side) * rx(n), vec3(0.0, 1.26, 0.52), vec3(0.0)));
		if (id == 21) return nk;
		return mul(nk, about(ry(side * 0.7) * rx(h) * rz(shake), vec3(0.0, 1.88, 0.96), vec3(0.0)));
	}
	if (id == 30 || id == 36) {
		float w = now * (1.6 + s) + s * 30.0, sw = sin(w) * max(0.0, sin(w * 0.23 + s * 11.0));
		vec3 gw = horse_gait(speed) * mv; float a = 0.06 + 0.20 * trot * (1.0 - gal) + (gw.y > 0.0 || gw.z > 0.0 ? horse_loop(1, vec3(0.0, gw.yz), c).z * 0.85 + 0.45 * gw.y : 0.0) + 0.05 * sin(6.2832 * c) * mv, b = 0.35 * sw * (1.0 - gal) * alive + 0.08 * sin(6.2832 * c) * mv;
		Pose t0 = mul(tr, about(rz(b) * rx(a), vec3(0.0, 1.38, -0.86), vec3(0.0)));
		if (id == 30) return t0;
		return mul(t0, about(rz(0.9 * sin(w - 0.7) * max(0.0, sin(w * 0.23 + s * 11.0)) * (1.0 - gal) * alive) * rx(-0.10 + 0.25 * gal * sin(6.2832 * c - 1.0)), vec3(0.0, 1.00, -0.99), vec3(0.0)));
	}
	int leg = id >= 32 ? id - 32 : (id - 22) / 2, part = id >= 32 ? 2 : (id - 22) % 2; bool fr = leg < 2; float sd = leg % 2 == 0 ? -1.0 : 1.0, X = 0.15 * sd;
	vec3 H0 = fr ? vec3(X, 1.28, 0.49) : vec3(X, 1.22, -0.52), K0 = fr ? vec3(X, 0.54, 0.530) : vec3(X, 0.55, -0.80), F0 = fr ? vec3(X, 0.14, 0.510) : vec3(X, 0.14, -0.725);
	// черга копит: крок — чотири удари, рись — два навхрест, галоп — задні, передні й політ
	float o1 = leg == 0 ? 0.5 : (leg == 1 ? 1.0 : (leg == 2 ? 0.0 : 0.5));
	float hs = horse_step(speed);
	float ground = min(0.62, 1.0 / hs);
	float reach = min(0.62 * hs, 1.0);
	float v = fract(c - o1 + (s - 0.5) * 0.04), z, up, pa;
	if (v < ground) { float q = v / ground, late = smoothstep(0.62, 1.0, q); z = reach * (0.5 - q); up = 0.07 * late; pa = 0.75 * late - 0.12 * (1.0 - smoothstep(0.0, 0.15, q)); }
	else {
		float w = (v - ground) / (1.0 - ground), b = sin(3.14159 * w);
		z = reach * (w * w * (3.0 - 2.0 * w) - 0.5) ;
		up = 0.07 * (1.0 - smoothstep(0.0, 0.4, w)) + (fr ? 0.22 : 0.16) * sin(3.14159 * pow(w, 0.8));
		pa = mix(0.75, -0.12, w * w) + 0.5 * b * (1.0 - w * 0.5);
	}
	vec3 gw = horse_gait(speed); vec3 hf = vec3(z, up, pa) * trot * (1.0 - gal);
	if (mv > 0.0) for (int g = 0; g < 3; g++) if (gw[g] > 0.0) hf += gw[g] * horse_hoof(g, leg, c + (s - 0.5) * 0.04, hs);
	z = hf.x; up = hf.y; pa = hf.z;
	float lift = min(1.0, speed * 2.5) * (1.0 - limp);          // і дрібний крок — із піднятим копитом
	vec3 F = F0 + vec3(z * gt.w * 0.9 * mv, up * lift, z * gt.z * mv); pa *= mv;
	float tw = h_spin * mv * clamp(-z / hs, -0.3, 0.3); F.xz += vec2(F0.x * cos(tw) - F0.z * sin(tw), F0.x * sin(tw) + F0.z * cos(tw)) - F0.xz;
	if (mv < 1.0 && alive > 0.0) {
		// відпочиває на трьох ногах
		float rest = sin(now * 0.11 + s * 40.0); rest = smoothstep(0.35, 0.6, abs(rest)) * (rest * sd > 0.0 ? 1.0 : 0.0) * (1.0 - mv) * calm * (1.0 - t.w);
		if (!fr) { F += vec3(0.0, 0.075, 0.13) * rest; pa += 0.75 * rest; } else F.z += (fract(s * 37.0 + sd * 0.27) - 0.5) * 0.14 * (1.0 - mv);
		if (!fr) F.z += (fract(s * 53.0 + sd * 0.31) - 0.5) * 0.16 * (1.0 - mv);
		if (fr && r >= 0.88 && (sd > 0.0) == (s > 0.5)) { float q = now * 6.5 + s * 20.0; F += vec3(0.0, 0.10 + 0.10 * max(0.0, cos(q)), 0.12 + 0.20 * sin(q)) * ev; pa += 0.6 * ev; }
	}
	float ka = floor(cd.y + 0.004);
	if (ka == 8.0 || ka == 16.0) {
		// дибки й хвицання — із записів; у повітрі передні ще й гребуть
		vec3 q = horse_once(2 + leg, ka, cd.y - ka) * alive; F += vec3(0.0, q.y, q.x); pa += q.z;
		if (fr && ka == 8.0) { float w = now * 8.0 + sd * 1.3 + s * 30.0; F += vec3(0.0, 0.12 * sin(w), 0.10 * cos(w)) * t.w; }
	}
	if (limp > 0.0) {
		float k = fract(s * 29.0 + float(leg) * 0.37), kick = exp(-max(0.0, gt.w) * 0.25) * sin(now * (5.0 + k * 3.0) + k * 20.0) * gt.y;
		F = mix(F, mix(F0 + vec3(0.0, 0.12 + 0.18 * k, (k - 0.5) * 0.55 + (fr ? 0.12 : -0.10) + 0.22 * kick), vec3(X * 1.2, fr ? 0.72 : 0.62, fr ? 0.36 : -0.42), fold), limp); pa = mix(pa, 0.35 + 0.6 * k + fold * 0.8, limp);
	}
	vec3 h = tr.r * H0 + tr.o, to = F - h;
	float a = distance(H0, K0), b = distance(K0, F0), az = atan(to.x, -to.y); if (to.y > -0.15) az = 0.0;
	float y = length(to.xy), l = sqrt(y * y + to.z * to.z), k = clamp(l / ((a + b) * 0.999), 1.0, 1.08); a *= k; b *= k; l = clamp(l, 0.25, (a + b) * 0.9995);
	float th = atan(to.z, y), A = acos(clamp((a * a + l * l - b * b) / (2.0 * a * l), -1.0, 1.0)), t1 = th + (fr ? A : -A);
	mat3 Z = rz(az), R1 = Z * rx(-(t1 - atan(K0.z - H0.z, H0.y - K0.y))) * k;
	if (part == 0) return Pose(R1, h - R1 * H0);
	vec3 K = h + Z * vec3(0.0, -cos(t1), sin(t1)) * a, e = vec3(0.0, -cos(th), sin(th)) * l + vec3(0.0, cos(t1), -sin(t1)) * a;
	float t2 = atan(e.z, -e.y); mat3 R2 = Z * rx(-(t2 - atan(F0.z - K0.z, K0.y - F0.y))) * k;
	if (part == 1) return Pose(R2, K - R2 * K0);
	vec3 fe = K + Z * e; mat3 R3 = Z * rx(pa); return Pose(R3, fe - R3 * F0);
}
// Попона, грива й віжки не дерев'яні: поділ відстає від коня, волосся летить за вітром.
vec3 horse_cloth(vec3 p, int id, float pat, vec4 cd, vec4 gt, float now, float speed) {
	float gal = smoothstep(3.0, 8.0, speed), mv = clamp(speed, 0.0, 1.0), c = horse_phase(cd, gt) * 6.2832, s = cd.w * 50.0;
	if (id == 20 && (pat == 5.0 || pat == 2.0)) {
		float k = clamp((1.20 - p.y) / 0.6, 0.0, 1.0); k *= k;
		p.z -= k * (0.16 * gal * smoothstep(0.7, -0.5, p.z) + 0.05 * mv * sin(c + 1.0));
		p.y += k * (0.10 + 0.14 * smoothstep(0.3, 0.8, p.z)) * gal * (0.6 + 0.4 * sin(c * 2.0 + p.z * 4.0));
		p.x += sign(p.x) * k * (0.03 * mv + 0.05 * gal) * (1.0 + sin(p.z * 7.0 + c * 2.0 + now * 3.0 * mv)) + k * 0.012 * sin(now * 1.4 + p.z * 5.0 + s);
	} else if (id == 21 && pat == 7.0) {
		float k = clamp(abs(p.x) / 0.14, 0.0, 1.0);
		p += vec3(k * (0.08 * gal + 0.02 * sin(now * 2.0 + p.y * 9.0 + s)), k * (0.09 * gal * (1.0 + 0.6 * sin(c * 2.0 + p.y * 12.0))), -k * 0.10 * gal);
	}
	return p;
}

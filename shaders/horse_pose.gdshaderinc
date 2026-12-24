// Кінь: алюри, ноги, шия, хвіст. Кістки: 20 тулуб, 21 шия, 31 голова, 30 і 36 хвіст; ноги 22…29 (верх і п'ясток), 32…35 копита.
// Копито спершу знає, де стоїть на землі, а вже нога дотягується до нього, — тому воно не ковзає.
// Скільки метрів за один повний крок коня (те саме в emit у men.cpp і block.gd).
float horse_step(float speed) { return 1.2 + 0.35 * speed; }
float horse_phase(vec4 cd, vec4 gt) { return (gt.x + cd.w * 40.0) / 6.2832; }
// нахил уперед, підскок, зсув уперед, наскільки дибки
vec4 horse_tilt(vec4 cd, vec4 gt, float now, float speed) {
	float mv = clamp(speed, 0.0, 1.0), trot = smoothstep(1.9, 3.0, speed), gal = smoothstep(5.2, 7.2, speed), c = horse_phase(cd, gt);
	float ground = min(0.62, 1.0 / horse_step(speed));
	float up = -cos(12.5664 * (c - ground * 0.5)) * mix(0.010, 0.034, trot) * (1.0 - gal) + (0.055 * cos(6.2832 * (c - 0.92)) - 0.03) * gal;
	float p = 0.085 * cos(6.2832 * (c - 0.50 - ground * 0.5)) * gal, k = floor(cd.y + 0.004), f = cd.y - k, a = 0.0;
	if (k == 8.0) { a = smoothstep(0.0, 0.34, f) * (1.0 - smoothstep(0.58, 0.95, f)); a *= 1.0 + 0.08 * sin(f * 22.0); }
	if (k == 6.0) p -= 0.10 * pulse(sqrt(f));
	float kick = k == 16.0 ? pulse(f) : 0.0;      // хвицає: перед униз, зад угору
	return vec4(p * mv + 0.34 * kick - 0.86 * a, up * mv + 0.05 * kick - 0.13 * a, 0.10 * a, a);
}
Pose horse_trunk(vec4 t) { return about(rx(t.x), vec3(0.0, 1.20, mix(0.0, -0.50, clamp(t.w * 4.0, 0.0, 1.0))), vec3(0.0, t.y, t.z)); }

// fold — ноги підламались, limp — лежить
Pose horse_pose(int id, vec4 cd, vec4 gt, float now, float speed, float fear, float limp, float fold) {
	float s = cd.w, mv = clamp(speed, 0.0, 1.0) * (1.0 - limp), trot = smoothstep(1.9, 3.0, speed), gal = smoothstep(5.2, 7.2, speed), c = horse_phase(cd, gt), alive = 1.0 - limp;
	vec4 t = horse_tilt(cd, gt, now, speed) * vec4(alive, alive, alive, alive);
	Pose tr = horse_trunk(t);
	if (id == 20) return tr;
	// що робить, коли стоїть: опускає голову, мотає нею, озирається, б'є копитом
	float T = 7.0 + s * 7.0, x = now / T + s * 17.0, u = fract(x), r = fract(sin((floor(x) + s * 78.2) * 12.9898) * 43758.5453);
	float ev = smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.42, 0.55, u)) * (1.0 - mv) * alive * (1.0 - t.w), calm = (1.0 - gt.y) * (1.0 - fear);
	if (calm < 0.5 && r < 0.30) r += 0.32;          // у бою не пасеться, а мотає головою
	if (id == 21 || id == 31) {
		float n = 0.26 * gal + 0.05 * trot * (1.0 - gal) + 0.055 * cos(12.5664 * (c + 0.12)) * mv * (1.0 - trot) - t.x * 0.7 - 0.10 * gt.y * (1.0 - gal) - 0.12 * fear + (s - 0.5) * 0.14 + 0.02 * sin(now * 0.9 + s * 40.0) * (1.0 - mv);
		float side = 0.0, h = -0.55 * n + 0.10 * gt.y * (1.0 - gal), shake = 0.0;
		if (r < 0.30) { n += 0.95 * ev; h += 0.25 * ev; }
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
		float a = 0.06 + 0.70 * gal + 0.20 * trot + 0.05 * sin(6.2832 * c) * mv, b = 0.35 * sw * (1.0 - gal) * alive + 0.08 * sin(6.2832 * c) * mv;
		Pose t0 = mul(tr, about(rz(b) * rx(a), vec3(0.0, 1.38, -0.86), vec3(0.0)));
		if (id == 30) return t0;
		return mul(t0, about(rz(0.9 * sin(w - 0.7) * max(0.0, sin(w * 0.23 + s * 11.0)) * (1.0 - gal) * alive) * rx(-0.10 + 0.25 * gal * sin(6.2832 * c - 1.0)), vec3(0.0, 1.00, -0.99), vec3(0.0)));
	}
	int leg = id >= 32 ? id - 32 : (id - 22) / 2, part = id >= 32 ? 2 : (id - 22) % 2; bool fr = leg < 2; float sd = leg % 2 == 0 ? -1.0 : 1.0, X = 0.15 * sd;
	vec3 H0 = fr ? vec3(X, 1.28, 0.49) : vec3(X, 1.22, -0.52), K0 = fr ? vec3(X, 0.54, 0.530) : vec3(X, 0.55, -0.80), F0 = fr ? vec3(X, 0.14, 0.510) : vec3(X, 0.14, -0.725);
	// черга копит: крок — чотири удари, рись — два навхрест, галоп — задні, передні й політ
	float o0 = leg == 0 ? 0.25 : (leg == 1 ? 0.75 : (leg == 2 ? 0.0 : 0.5)), o1 = leg == 0 ? 0.5 : (leg == 1 ? 1.0 : (leg == 2 ? 0.0 : 0.5)), o2 = leg == 0 ? 0.43 : (leg == 1 ? 0.57 : (leg == 2 ? 0.0 : 0.13));
	float hs = horse_step(speed);
	float ground = min(0.62, 1.0 / hs);
	float reach = min(0.62 * hs, 1.0);
	float v = fract(c - mix(mix(o0, o1, trot), o2, gal) + (s - 0.5) * 0.04), z, up, pa;
	if (v < ground) { float q = v / ground, late = smoothstep(0.62, 1.0, q); z = reach * (0.5 - q); up = 0.07 * late; pa = 0.75 * late - 0.12 * (1.0 - smoothstep(0.0, 0.15, q)); }
	else {
		float w = (v - ground) / (1.0 - ground), b = sin(3.14159 * w);
		z = reach * (w * w * (3.0 - 2.0 * w) - 0.5) - (fr ? 0.10 : 0.16) * gal * sin(6.2832 * w);
		up = 0.07 * (1.0 - smoothstep(0.0, 0.4, w)) + (fr ? mix(mix(0.12, 0.22, trot), 0.44, gal) : mix(mix(0.09, 0.16, trot), 0.30, gal)) * sin(3.14159 * pow(w, 0.8));
		pa = mix(0.75, -0.12, w * w) + mix(0.5, 1.0, gal) * b * (1.0 - w * 0.5);
	}
	float back = gt.z < -0.35 ? -1.0 : 1.0;
	vec3 F = F0 + vec3(z * gt.w * back * 0.7, up, z * gt.z * back) * mv; pa *= mv;
	if (mv < 1.0 && alive > 0.0) {
		// відпочиває на трьох ногах
		float rest = sin(now * 0.11 + s * 40.0); rest = smoothstep(0.35, 0.6, abs(rest)) * (rest * sd > 0.0 ? 1.0 : 0.0) * (1.0 - mv) * calm * (1.0 - t.w);
		if (!fr) { F += vec3(0.0, 0.075, 0.13) * rest; pa += 0.75 * rest; } else F.z += (fract(s * 37.0 + sd * 0.27) - 0.5) * 0.14 * (1.0 - mv);
		if (!fr) F.z += (fract(s * 53.0 + sd * 0.31) - 0.5) * 0.16 * (1.0 - mv);
		if (fr && r >= 0.88 && (sd > 0.0) == (s > 0.5)) { float q = now * 6.5 + s * 20.0; F += vec3(0.0, 0.10 + 0.10 * max(0.0, cos(q)), 0.12 + 0.20 * sin(q)) * ev; pa += 0.6 * ev; }
	}
	if (t.w > 0.0) {
		if (fr) { float q = now * 9.0 + sd * 1.2 + s * 30.0; F = mix(F, tr.r * vec3(X * 1.1, 0.62 + 0.14 * sin(q), 0.92 + 0.16 * cos(q)) + tr.o, clamp(t.w * 2.5, 0.0, 1.0)); pa = mix(pa, 1.1 - t.w * 0.86, t.w); }
		else F += vec3(0.05 * sd, 0.0, 0.16) * t.w;
	}
	if (!fr && floor(cd.y + 0.004) == 16.0) { float q = pulse(fract(cd.y + 0.004)); F = mix(F, tr.r * vec3(X, 0.92, -1.55) + tr.o, q * q); pa = mix(pa, 1.2, q); }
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

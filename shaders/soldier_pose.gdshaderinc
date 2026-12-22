// Скелет бійця: куди стає кожна кістка. Модель: x — праворуч, y — вгору, z — вперед.
// kind: 0 піка, 1 аркебуза, 2 меч і щит, 3 алебарда, 4 гармаш, 5 жандарм, 6 рейтар.
struct Pose { mat3 r; vec3 o; };         // точка p → r * p + o

mat3 rx(float a) { float c = cos(a), s = sin(a); return mat3(vec3(1, 0, 0), vec3(0, c, s), vec3(0, -s, c)); }     // + нахиляє верх уперед
mat3 ry(float a) { float c = cos(a), s = sin(a); return mat3(vec3(c, 0, -s), vec3(0, 1, 0), vec3(s, 0, c)); }
mat3 rz(float a) { float c = cos(a), s = sin(a); return mat3(vec3(c, s, 0), vec3(-s, c, 0), vec3(0, 0, 1)); }
Pose about(mat3 m, vec3 piv, vec3 mv) { return Pose(m, piv - m * piv + mv); }
Pose mul(Pose a, Pose b) { return Pose(a.r * b.r, a.r * b.o + a.o); }

// вісь y моделі → напрям d; hint — куди дивиться z
mat3 along_y(vec3 d, vec3 hint) { vec3 x = normalize(cross(d, hint) + vec3(1e-5, 0, 0)); return mat3(x, d, cross(x, d)); }

struct Hold { vec3 g; vec3 d; vec3 rh; vec3 lh; float side; };      // зброя: хват, напрям, права й ліва рука

// Де піка: той самий розрахунок бере й шейдер жердини.
void pike_line(vec4 cd, float now, float lowered, out vec3 b, out vec3 d) {
	float up = 1.52 + (cd.w - 0.5) * 0.10 + sin(now * 2.2 + cd.w * 30.0) * 0.02 * (1.0 + min(cd.y, 1.0) * 2.0);
	float low = min(0.03 + cd.z * 0.15, 1.15) + (cd.w - 0.5) * 0.07;
	float jab = sin(now * 4.0 + cd.w * 50.0) * 0.35 * lowered * step(cd.z, 2.5);
	float k = smoothstep(0.0, 1.0, clamp(lowered * 1.5 - cd.w * 0.5, 0.0, 1.0));
	float pitch = mix(up, low, k);
	d = vec3(0.0, sin(pitch), cos(pitch));
	b = vec3(0.13, mix(0.05, 1.30, k), 0.30) + d * (jab - 1.3 * k);
}

Hold hold_of(int kind, vec4 cd, float now, float aim, float lowered, float couch) {
	Hold h; h.side = 0.0;
	float s = cd.w;
	bool guard = cd.y > 1.5 && cd.y < 2.5, hit = cd.y > 2.5;
	float sw = sin(now * 5.0 + s * 40.0);
	if (kind == 0) {
		pike_line(cd, now, lowered, h.g, h.d);
		float k = smoothstep(0.0, 1.0, clamp(lowered * 1.5 - s * 0.5, 0.0, 1.0));
		h.rh = h.g + h.d * mix(0.98, 1.12, k); h.lh = h.g + h.d * mix(1.28, 1.62, k);
		return h;
	}
	if (kind == 1) {
		float k = aim * step(cd.z, 0.5) * step(cd.y, 0.5);
		float load = aim * step(0.5, cd.z) * step(cd.y, 0.5);
		float ram = 0.5 + 0.5 * sin(now * 3.1 + s * 40.0);
		vec3 g0 = vec3(0.17, 1.02, 0.20), d0 = normalize(vec3(0.10, 0.80, -0.62));
		vec3 g1 = vec3(0.13, 1.43, 0.10), d1 = normalize(vec3(-0.05, 0.03 + (s - 0.5) * 0.06, 1.0));
		vec3 g2 = vec3(0.02, 0.06, 0.34), d2 = normalize(vec3(0.0, 1.0, 0.10));
		h.g = mix(mix(g0, g2, load), g1, k); h.d = normalize(mix(mix(d0, d2, load), d1, k));
		vec3 rl = vec3(0.10, 1.42 + ram * 0.28, 0.42);
		h.rh = mix(mix(h.g + h.d * 0.04, rl, load), h.g + h.d * 0.30 + vec3(0.0, -0.03, 0.0), k);
		h.lh = mix(mix(vec3(-0.25, 0.93, 0.08 + 0.10 * sin(now * 4.0 + s * 9.0) * step(0.5, cd.y)), h.g + h.d * 1.05, load), h.g + h.d * 0.72 + vec3(0.0, -0.03, 0.0), k);
		return h;
	}
	if (kind == 2) {
		vec3 g0 = vec3(0.30, 0.98, 0.16), d0 = normalize(vec3(0.05, 0.55, 0.85));
		vec3 g1 = vec3(0.32, 1.22, 0.26), d1 = normalize(vec3(-0.15, 0.95, 0.45));
		float u = smoothstep(-0.4, 0.7, sw);
		vec3 g2 = mix(vec3(0.34, 1.62, 0.02), vec3(0.10, 1.12, 0.52), u), d2 = normalize(mix(vec3(0.15, 0.85, -0.5), vec3(-0.25, -0.10, 1.0), u));
		h.g = hit ? g2 : (guard ? g1 : g0); h.d = hit ? d2 : (guard ? d1 : d0);
		h.rh = h.g; h.lh = (guard || hit) ? vec3(-0.16, 1.20, 0.40) : vec3(-0.27, 1.05, 0.20);
		return h;
	}
	if (kind == 3) {
		float u = smoothstep(-0.4, 0.7, sw);
		vec3 g = vec3(0.16, 0.98, 0.26), d = normalize(vec3(0.02, 1.0, 0.05 + (s - 0.5) * 0.06));
		if (guard) { g = vec3(0.16, 1.05, 0.22); d = normalize(vec3(-0.05, 0.62, 0.8)); }
		if (hit) { g = mix(vec3(0.20, 1.25, 0.10), vec3(0.08, 1.08, 0.42), u); d = normalize(mix(vec3(0.1, 1.0, -0.25), vec3(-0.1, 0.02, 1.0), u)); }
		h.g = g; h.d = d; h.rh = g; h.lh = g + d * 0.38;
		return h;
	}
	if (kind == 4) {
		h.g = vec3(0.14, 1.05, 0.30); h.d = normalize(vec3(0.05, 1.0, 0.25 + 0.15 * sin(now * 1.3 + s * 20.0)));
		h.rh = h.g; h.lh = h.g + h.d * 0.35; return h;
	}
	if (kind == 5) {
		vec3 g0 = vec3(0.30, 1.02, 0.22), d0 = normalize(vec3(0.04 + (s - 0.5) * 0.08, 1.0, 0.12));
		vec3 g1 = vec3(0.26, 1.16, 0.12), d1 = normalize(vec3(-0.06, 0.04 + (s - 0.5) * 0.10, 1.0));
		float k = max(couch, hit || guard ? 1.0 : 0.0);
		h.g = mix(g0, g1, k); h.d = normalize(mix(d0, d1, k));
		if (hit) h.g.z += 0.18 * sw;
		h.rh = h.g; h.lh = vec3(-0.08, 1.02, 0.34); return h;
	}
	float a = aim * step(cd.z, 0.8);
	vec3 g0 = vec3(0.27, 1.16, 0.26), d0 = normalize(vec3(0.05, 0.95, 0.35)), g1 = vec3(0.20, 1.42, 0.50), d1 = normalize(vec3(0.0, 0.02, 1.0));
	float u = smoothstep(-0.4, 0.7, sw);
	if (hit || guard) { g0 = mix(vec3(0.34, 1.62, 0.05), vec3(0.26, 1.15, 0.52), hit ? u : 0.3); d0 = normalize(mix(vec3(0.1, 0.9, -0.4), vec3(0.0, -0.1, 1.0), hit ? u : 0.3)); }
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

// limp > 0 — полеглий: руки й ноги розкидані
Pose bone_pose(int id, int kind, vec4 cd, float now, float speed, float aim, float lowered, float couch, float limp) {
	bool cav = kind >= 5;
	float s = cd.w, mv = limp > 0.0 ? 0.0 : clamp(speed / 1.2, 0.0, 1.0), run = smoothstep(4.6, 6.4, speed);
	float rate = cav ? mix(6.0, 11.0, smoothstep(5.0, 9.0, speed)) : mix(7.2, 11.5, run);
	float ph = now * rate + s * 40.0;
	float amp = mix(0.42, 0.85, run) * mv;
	bool act = cd.y > 1.5;
	float lean = (0.03 + 0.05 * mv + 0.16 * run) + (cd.y > 2.5 ? 0.12 : 0.0) + 0.10 * lowered * (kind == 0 ? 1.0 : 0.0);
	float stance = max(act ? 1.0 : 0.0, max(kind == 0 ? lowered : 0.0, aim * step(cd.z, 0.5))) * (1.0 - mv);
	vec3 bob = vec3(0.0, abs(sin(ph)) * 0.035 * mv - stance * 0.05, 0.0);
	float idle = sin(now * 1.3 + s * 50.0) * 0.015;
	Pose root = Pose(mat3(1.0), vec3(0.0));
	if (cav) {
		float gal = smoothstep(5.0, 9.0, speed) * mv;
		float hb = sin(ph * 1.0) * (0.03 + 0.09 * gal) * mv;
		float hp = cos(ph) * 0.07 * gal;
		if (id >= 20) {
			Pose hr = about(rx(hp), vec3(0.0, 1.1, 0.0), vec3(0.0, hb, 0.0));
			if (id == 20) return hr;
			if (id == 21) return mul(hr, about(rx(0.10 * sin(ph + 1.0) * mv + 0.22 * gal + idle * 2.0 + (s - 0.5) * 0.15), vec3(0.0, 1.35, 0.55), vec3(0.0)));
			if (id == 30) return mul(hr, about(rx(-0.15 - 0.7 * gal + sin(now * 2.0 + s * 30.0) * 0.12), vec3(0.0, 1.30, -0.80), vec3(0.0)));
			int leg = (id - 22) / 2; bool low = (id - 22) % 2 == 1; bool fr = leg < 2;
			float off = gal > 0.5 ? (fr ? 0.0 : 2.6) + float(leg % 2) * 0.55 : (leg == 0 || leg == 3 ? 0.0 : 3.1416);
			float A = mix(0.36, 0.78, gal) * mv;
			float a = -sin(ph + off) * A, bend = max(0.0, cos(ph + off)) * mix(0.7, 1.35, gal) * mv;
			if (limp > 0.0) { a = (s - 0.5) * 1.2 * (fr ? 1.0 : -1.0); bend = 0.5; }
			vec3 hip = vec3(0.0, 1.15, fr ? 0.50 : -0.58);
			Pose up = mul(hr, about(rx(a), hip, vec3(0.0)));
			if (!low) return up;
			return mul(up, about(rx(fr ? bend : bend * 0.8), vec3(0.0, 0.58, fr ? 0.50 : -0.64), vec3(0.0)));
		}
		root = Pose(mat3(1.0), vec3(0.0, 0.66 + hb * 0.8, -0.04));
		lean = 0.02 + 0.22 * gal + 0.10 * couch;
		bob = vec3(0.0);
	}
	Pose torso = mul(root, about(rx(lean + idle) * ry(sin(ph) * 0.10 * mv + (stance > 0.5 && kind != 1 ? -0.25 : 0.0)), vec3(0.0, 0.95, 0.0), bob));
	if (id == 0) return torso;
	if (id == 1) return mul(torso, about(ry((s - 0.5) * 0.5 * (1.0 - stance) + sin(now * 0.4 + s * 60.0) * 0.25 * (1.0 - stance) * (1.0 - mv)) * rx(-lean * 0.8 + aim * step(cd.z, 0.5) * 0.12 * (kind == 1 ? 1.0 : 0.0)), vec3(0.0, 1.55, 0.0), vec3(0.0)));
	if (id >= 2 && id <= 5) {
		float sd = id < 4 ? -1.0 : 1.0; bool low = id % 2 == 1;
		float w = ph + (sd > 0.0 ? 3.1416 : 0.0);
		float a = sin(w) * amp, bend = max(0.0, cos(w)) * mix(0.55, 1.25, run) * mv;
		mat3 th = rx(-a);
		if (stance > 0.01) { th = rx(sd < 0.0 ? -0.42 * stance : 0.34 * stance) * rz(sd * 0.10 * stance); bend = sd < 0.0 ? 0.30 * stance : 0.12 * stance; }
		else if (mv < 0.05) th = rz(sd * (0.05 + s * 0.05)) * rx((s - 0.5) * 0.12 * sd);
		if (cav && limp <= 0.0) { th = rz(sd * 0.42) * rx(-1.05); bend = 1.15; }
		if (limp > 0.0) { th = rx((fract(s * 13.0 + sd) - 0.6) * 0.9) * rz(sd * (0.10 + 0.35 * fract(s * 29.0))); bend = fract(s * 37.0 + sd * 0.3) * 1.2; }
		Pose hip = mul(Pose(mat3(1.0), root.o + (cav ? vec3(0.0) : bob)), about(th, vec3(0.105 * sd, 0.93, 0.0), vec3(0.0)));
		if (!low) return hip;
		return mul(hip, about(rx(bend), vec3(0.105 * sd, 0.52, 0.0), vec3(0.0)));
	}
	Hold h = hold_of(kind, cd, now, aim, lowered, couch);
	if (limp > 0.0) {
		h.rh = vec3(0.35 + 0.25 * fract(s * 17.0), 1.45 + 0.35 * (fract(s * 23.0) - 0.5), 0.06); h.lh = vec3(-0.40 - 0.2 * fract(s * 7.0), 1.30 + 0.5 * (fract(s * 31.0) - 0.5), 0.05);
		h.g = vec3(0.75, 0.9, 0.02); h.d = normalize(vec3(0.3 - s * 0.8, 1.0, 0.0));
	}
	vec3 shR = torso.r * vec3(0.205, 1.41, 0.0) + torso.o, shL = torso.r * vec3(-0.205, 1.41, 0.0) + torso.o;
	vec3 wo = root.o + bob;
	if (id == 10) return Pose(along_y(h.d, vec3(0.0, h.d.z > 0.7 ? 1.0 : 0.0, h.d.z > 0.7 ? 0.0 : 1.0)), h.g + wo);
	if (id == 11) return Pose(mat3(1.0), h.lh + wo);
	if (id >= 8) return arm(shR, h.rh + wo, 1.0, id == 9);
	return arm(shL, h.lh + wo, -1.0, id == 7);
}

// чи є ця деталь у цього бійця
bool wears(int va, float s, float rank) {
	if (va == 0) return true;
	if (va < 20) { int k = int(floor(fract(s * 91.7) * 10.0)); int has = k < 4 ? 10 : (k < 7 ? 13 : (k < 9 ? 11 : 12)); return va == has; }
	if (va == 20) return rank < 3.5 || fract(s * 53.0) < 0.35;
	return fract(s * 71.0) < 0.6;
}

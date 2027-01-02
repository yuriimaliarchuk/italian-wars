shader_type spatial;
render_mode skip_vertex_transform, cull_front;
// Полеглий: падає або летить по дузі, лягає й лишається на полі. Матриця екземпляра — дані, як у corpse.gdshader.
#include "soldier_pose.gdshaderinc"
#include "soldier_look.gdshaderinc"
global uniform vec3 war_sky_c;
uniform vec3 side_a : source_color = vec3(0.6, 0.15, 0.12);
uniform vec3 side_b : source_color = vec3(0.17, 0.33, 0.66);
uniform int kind = 0;
varying float v_age;
varying float v_dust;       // скільки пилу: лежачі в поросі, а кінь, що скаче без вершника, чистий
global uniform float war_now;
#define now war_now
uniform sampler2D hmap : filter_linear, repeat_disable;
void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz, b = MODEL_MATRIX[1].xyz;
	float s = MODEL_MATRIX[2].y; int way = int(MODEL_MATRIX[2].x + 0.5);
	// b.z: 1 + ряд, зі знаком — вперед чи назад упаде; так тіло лишається тією самою людиною, що стояла
	float fw = b.z < 0.0 ? -1.0 : 1.0, row = abs(b.z) - 1.0;
	bool cav = kind >= 5, up = MODEL_MATRIX[2].z > 0.5 && MODEL_MATRIX[2].z < 1.5;      // up — здався: на колінах, без зброї
	int hurt = int(MODEL_MATRIX[2].z + 0.5);      // 2 — поранений на колінах, 3 — повзе до своїх
	int id = int(UV.x + 0.5), va = int(UV.y + 0.5);
	bool horse = id >= 20; v_job = vec4(0.0); v_free = 0.0;
	v_age = clamp((now - a.x) / 30.0, 0.0, 1.0);
	float fly = cav ? 0.0 : step(1.0, b.x), since = max(0.0, now - a.x);
	// скільки триває: ноги підламались — мить, рана в живіт — довше
	float len = cav ? (way == 7 ? 1.5 : (way == 6 || way == 8 ? 1.0 : 1.35)) : (way == 1 ? 1.8 : (way == 2 ? 1.2 : (way == 3 ? 2.1 : 1.05)));
	float T = fly > 0.5 ? max(0.5, 2.0 * b.x / 9.8) : len, t = min(since, T), u = t / T, slide = min(T, 1.05);
	vec3 p = MODEL_MATRIX[3].xyz - vec3(a.y, 0.0, a.z) * max(0.0, slide - t);
	p.y += fly * max(0.0, b.x * t - 4.9 * t * t);
	float side = (fract(s * 57.0) - 0.5) * 1.1, sg = fract(s * 41.0) < 0.5 ? -1.0 : 1.0;
	float limp = smoothstep(0.0, 0.55, u), kn = 0.0, clutch = 0.0, k = 0.0;
	float fear = 0.0; mat3 lay = mat3(1.0); vec3 mv = vec3(0.0); float yaw = b.y;
	vec4 cd = vec4(0.0, 0.0, row, s), gt = vec4(0.0, up ? 0.0 : 1.0, 1.0, 0.0); float speed = 0.0;
	if (up) { kn = smoothstep(0.0, 0.8, u); limp = 0.0; lay = rx(0.20 * kn); }
	else if (cav) {
		float e = u * u * (3.0 - 2.0 * u);
		if ((way == 6 || way == 8) && horse) {
			// кінь без вершника: крутнувся й помчав від бою
			limp = 0.0; const float V = 8.5; float tr = max(0.0, since - 0.25), go = tr < 1.0 ? tr * tr * 0.5 : tr - 0.5, turn = 2.2 + s;
			float ph = min(go * 1.1, turn), R = V / 1.1, rest = max(0.0, go * V - turn * R);
			vec2 f0 = vec2(cos(b.y), sin(b.y)), r0 = vec2(-f0.y, f0.x) * sg;
			vec2 q = f0 * sin(ph) * R + r0 * (1.0 - cos(ph)) * R + (f0 * cos(ph) + r0 * sin(ph)) * rest;
			p.xz += q; yaw = b.y + sg * ph; speed = V * min(1.0, tr); h_spin = 0.0; gt = vec4(go * V * 6.2832 / horse_step(V), 0.0, 1.0, 0.0);
			p.y = textureLod(hmap, (p.xz + 450.0) / 900.0, 0.0).r + 0.08;
			if (rest > 210.0) mv.y = -8.0;
		} else {
			// Куди летить кінь: C — середина тулуба. Спершу підламуються ноги, тоді тулуб валиться набік.
			const vec3 C = vec3(0.0, 1.17, 0.0), S = vec3(0.0, 1.60, -0.05);
			float fold0 = 0.0; mat3 hl = mat3(1.0); vec3 hc = C;
			if (way == 7) {
				float pit = smoothstep(0.0, 0.32, u) * (1.0 - smoothstep(0.50, 0.95, u)), ro = smoothstep(0.42, 0.92, u); ro *= ro;
				hl = rz(-1.50 * ro * sg) * rx(0.78 * pit); hc = vec3(sg * 0.35 * ro, mix(1.17, 0.31, smoothstep(0.05, 0.85, u)) + 0.22 * pit, 1.3 * u * (2.0 - u)); fold0 = smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.6, 1.0, u));
			} else if (way != 6) {
				float ro = smoothstep(0.22, 0.88, u); ro = ro * ro * (1.0 + 0.04 * sin(clamp((u - 0.86) / 0.14, 0.0, 1.0) * 3.14159)); float pit = pulse(u * 1.2);
				hl = rz(-1.50 * ro * sg) * rx((fw > 0.0 ? 0.30 : -0.24) * pit); hc = vec3(sg * 0.45 * ro, mix(1.17, 0.31, pow(smoothstep(0.0, 0.88, u), 1.3)), 0.0); fold0 = smoothstep(0.0, 0.35, u) * (1.0 - smoothstep(0.55, 1.0, u));
			}
			vec3 ho = hc - hl * C;
			if (horse) {
				limp = smoothstep(0.0, 0.18, u); clutch = fold0; lay = hl; mv = ho;
				// дехто ще б'ється ногами й підводить голову
				gt.y = fract(s * 67.0) < 0.45 ? smoothstep(0.7, 1.2, u) : 0.0; gt.w = max(0.0, since - T);
				if ((id == 21 || id == 31) && gt.y > 0.0) fear = 0.5 * exp(-gt.w * 0.16) * max(0.0, sin(now * 1.7 + s * 30.0)) * gt.y * sg;
			} else {
				// вершник: ще в сідлі, вилетів, упав
				float go = way == 7 ? smoothstep(0.16, 0.72, u) : (way == 6 ? smoothstep(0.02, 0.85, u) : smoothstep(0.20, 0.90, u));
				limp = smoothstep(0.05, 0.75, u); k = 1.0;
				Pose from = Pose(hl, hl * S + ho), to;
				if (way == 7) to = Pose(rx(1.52) * rz(side * 0.5), vec3(side * 0.4, 0.17, 3.0));
				else if (way == 6) to = Pose(rz(-sg * 1.52) * ry(side), vec3(sg * 1.05, 0.17, -0.45));
				else to = Pose(ry(side) * rx(fw * 1.50), vec3(-sg * (0.55 + 0.4 * abs(side)), 0.17, fw * 0.5 + side * 0.4));
				float hop = way == 7 ? 1.9 : (way == 6 ? 0.1 : 0.25), g = go;
				Pose at = mixp(from, to, g * g * (3.0 - 2.0 * g)); at.o = mix(from.o, to.o, go); at.o.y = mix(from.o.y, to.o.y, go * go) + hop * go * (1.0 - go);
				lay = at.r; mv = at.o - lay * S;
			}
		}
	} else if (fly > 0.5) {
		k = smoothstep(0.12, 0.86, u); k *= k;
		lay = rx(fw * 1.5 * k + (1.0 - u) * 6.2832 * floor(1.0 + b.x * 0.2)) * rz(side * k); mv.y = 0.14 * k;
	} else if (hurt == 2) {
		// осів на коліна, тримається за живіт і хитається; за хвилину-другу хилиться набік
		float end = 35.0 + s * 70.0, fin = smoothstep(end, end + 2.2, since); fin *= fin;
		kn = smoothstep(0.0, 0.5, u) * (1.0 - fin); clutch = smoothstep(0.1, 0.6, u) * (1.0 - 0.6 * fin); limp = 0.25 * (1.0 - fin) + fin; k = fin;
		float sway = (1.0 - fin) * smoothstep(0.6, 1.0, u);
		lay = rx(0.34 * kn + 0.10 * sway * sin(now * 0.9 + s * 50.0)) * rz(0.07 * sway * sin(now * 0.63 + s * 90.0) + sg * 1.45 * fin); mv = vec3(0.0, 0.14 * fin, 0.0);
	} else if (hurt == 3) {
		// упав долілиць, полежав і поповз: ривок, перепочинок, знову ривок
		float from = T + 1.5 + s * 4.0, go = clamp((since - from) / (22.0 + 30.0 * fract(s * 29.0)), 0.0, 1.0), live = step(0.001, go) * (1.0 - smoothstep(0.92, 1.0, go));
		float tug = now * 2.1 + s * 60.0, way_m = max(0.0, since - from) * step(go, 0.999) + step(0.999, go) * (22.0 + 30.0 * fract(s * 29.0));
		k = smoothstep(0.15, 0.9, u); k *= k; limp = mix(smoothstep(0.1, 0.8, u), 0.15, live);
		lay = rx(1.42 * k + 0.05 * live * sin(tug)) * rz(0.10 * live * sin(tug * 0.5)); mv = vec3(0.0, 0.15 * k, 0.0);
		gt.x = way_m * 2.2; speed = 0.7 * live;
		p += vec3(cos(yaw), 0.0, sin(yaw)) * (way_m * 0.26 + 0.05 * live * sin(tug)); p.y = textureLod(hmap, (p.xz + 450.0) / 900.0, 0.0).r + 0.08;
	} else if (way == 1) {
		// на коліна, похитався — і долілиць
		kn = smoothstep(0.0, 0.30, u) * (1.0 - smoothstep(0.62, 0.92, u)); k = smoothstep(0.50, 0.92, u); k *= k; limp = smoothstep(0.35, 0.8, u);
		lay = rx(0.18 * kn + 1.5 * k) * rz(side * 0.6 * k + 0.10 * sin(u * 9.0) * kn); mv = vec3(0.0, 0.13 * k, -0.25 * k);
	} else if (way == 2) {
		// удар навідліг крутнув і кинув на бік
		k = smoothstep(0.25, 0.90, u); k *= k; limp = smoothstep(0.1, 0.7, u); float tw = smoothstep(0.0, 0.75, u);
		lay = ry(sg * 2.3 * tw) * rx(-0.45 * k) * rz(sg * 1.45 * k); mv = vec3(-sg * 0.35 * tw, 0.14 * k - 0.16 * pulse(u * 1.2) * (1.0 - k), -0.2 * tw);
	} else if (way == 3) {
		// укол: зігнувся, схопившись за живіт, ступив назад і осів
		clutch = smoothstep(0.0, 0.10, u); float bow = clutch * (1.0 - smoothstep(0.60, 0.85, u));
		kn = smoothstep(0.32, 0.55, u) * (1.0 - smoothstep(0.66, 0.92, u)); k = smoothstep(0.58, 0.95, u); k *= k; limp = smoothstep(0.55, 0.9, u) * 0.85;
		lay = rx(0.42 * bow - 1.45 * k) * rz(sg * 0.5 * k); mv = vec3(0.0, 0.14 * k, -0.55 * smoothstep(0.05, 0.40, u) + 0.2 * k); clutch *= 1.0 - 0.5 * k;
		gt.x = u * 9.0; speed = u < 0.35 ? 0.9 : 0.0;
	} else if (way == 4) {
		// добили на коліні
		kn = 1.0 - smoothstep(0.30, 0.80, u); k = smoothstep(0.05, 0.75, u); k *= k; limp = smoothstep(0.0, 0.5, u);
		lay = rx((fract(s * 23.0) < 0.6 ? 1.0 : -0.6) * 1.5 * k + 0.22 * (1.0 - k)) * rz(sg * (fract(s * 23.0) < 0.6 ? 0.5 : 1.0) * k); mv.y = 0.13 * k;
	} else {
		// ноги підламуються, тіло набирає швидкість і вдаряється об землю
		k = smoothstep(0.12, 0.86, u); k = k * k * (1.0 + 0.05 * sin(clamp((u - 0.86) / 0.14, 0.0, 1.0) * 3.14159));
		float buckle = sin(3.14159 * clamp(u / 0.8, 0.0, 1.0));
		lay = rx(fw * 1.5 * k) * rz(side * k) * ry(side * 0.8 * k); mv.y = 0.14 * k - 0.30 * buckle * (1.0 - k);
	}
	// не кожен помирає вмить: поранені ще ворушаться
	if (!up && hurt == 0 && !horse && fract(s * 83.0) < 0.35 && since > T) {
		float w = exp(-(since - T) / 11.0) * smoothstep(0.0, 1.5, since - T);
		limp -= 0.35 * w * (0.5 + 0.5 * sin(now * 1.9 + s * 60.0)); lay = lay * rz(0.10 * w * sin(now * 1.3 + s * 40.0));
	}
	v_dust = cav && (way == 6 || way == 8) && horse ? 0.0 : 0.10 * smoothstep(0.6, 1.0, u) + 0.30 * v_age;
	Pose q = bone_pose(id, kind, cd, gt, up || horse ? now : 0.0, speed, 0.0, 0.0, limp, 0.0, 0.0, kn, clutch, 0.0);
	// записані смерті: чотири різні, після останнього кадру так і лишається
	if (mocap && kind < 5 && !up && hurt == 0 && fly < 0.5) {
		float pk = fract(s * 37.0); vec4 c = pk < 0.27 ? D1 : (pk < 0.52 ? D2 : (pk < 0.68 ? D3 : (pk < 0.78 ? D4 : (pk < 0.90 ? D5 : D6))));
		float v = since * (pk >= 0.27 && pk < 0.52 ? 0.42 : (pk >= 0.90 ? 0.26 : (pk >= 0.78 ? 0.38 : 0.52))); if (way == 4) { c = D4; v = 0.33 + since * 0.45; }
		if (id < 12) q = key_pose(mixk(clip_at(kind == 3 ? H_IDLE : S_REST, id, s), clip_at(c, id, v), smoothstep(0.0, 0.16, since)), id);
		lay = mat3(1.0); mv = vec3(0.0, 0.06, 0.0);
	}
	if (fear != 0.0) q = mul(about(rz(fear), vec3(0.0, 1.26, 0.52), vec3(0.0)), q);
	vec3 vx = VERTEX, nm = NORMAL; if (id == 1 && va < 50) vx = phiz(vx, s); float pat = floor(UV2.x * 0.5 + 0.01);
	if (id == 20 && way != 6 && way != 8 && (pat == 5.0 || pat == 2.0)) {
		// кінь ліг на бік: попона вже не стоїть коробом, а спадає через черево до землі, а з-під коня розстелена полами
		float sag = smoothstep(0.55, 1.0, u), t = clamp((1.10 - vx.y) / 0.50, 0.0, 1.0), fold = sin(vx.z * 11.0 + s * 40.0) * 0.6 + sin(vx.z * 23.0 + s * 90.0) * 0.4, hi = -sg * vx.x;
		if (hi > 0.0) {
			vec3 to = vec3(vx.x + sg * (0.40 * t * t + (0.045 * fold - 0.02) * t), vx.y + 0.24 * t * t, vx.z + 0.05 * t * sin(vx.z * 5.0 + s * 60.0));
			vx = mix(vx, to, sag); nm = normalize(nm + vec3(0.0, -1.3 * t, -0.5 * t * cos(vx.z * 11.0 + s * 40.0)) * sag);
		} else vx = mix(vx, vec3(vx.x - sg * 0.03 * t * (1.0 + fold), vx.y - 0.16 * t * (0.5 + 0.5 * fold), vx.z * (1.0 + 0.10 * t)), sag);
	}
	vec3 w = q.r * vx + q.o, n = q.r * nm;
	w = lay * w + mv; n = lay * n;
	if (!wears(va, s, row) || (cav && way == 8 && !horse) || ((cav || up) && !horse && (id == 10 || (up && id == 11)))) w = vec3(0.0, -8.0, 0.0);
	vec3 f = vec3(cos(yaw), 0.0, sin(yaw)), r = vec3(-f.z, 0.0, f.x);
	v_obj = VERTEX; v_col = COLOR; v_pat = floor(UV2.x * 0.5 + 0.01); v_metal = UV2.x - v_pat * 2.0; v_rough = UV2.y; v_seed = s; v_tint = INSTANCE_CUSTOM.rgb; v_side = INSTANCE_CUSTOM.a > 0.5 ? side_b : side_a; v_part = float(id); v_on = NORMAL;
	vec3 wp = p - vec3(0.0, 0.08, 0.0) + r * w.x + vec3(0.0, w.y, 0.0) + f * w.z;
	// на схилі тіло лежить по землі, а не висить рівно над нею
	if (u > 0.5 && !(cav && (way == 6 || way == 8) && horse)) wp.y += (textureLod(hmap, (wp.xz + 450.0) / 900.0, 0.0).r - textureLod(hmap, (p.xz + 450.0) / 900.0, 0.0).r) * smoothstep(0.5, 1.0, u);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * n.x + vec3(0.0, n.y, 0.0) + f * n.z, 0.0)).xyz);
}
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;          // як у soldier.gdshader: малюємо виворіт
	float ro, me; // порох темний: світлий вибілював червону попону до рожевої
	float h; vec3 c = look(ro, me, h); float close = 1.0 - smoothstep(14.0, 40.0, length(VERTEX));
	if (close > 0.0) NORMAL = dent(NORMAL, VERTEX, h, close);
	if (me > 0.3) c = mirror(c, me, (INV_VIEW_MATRIX * vec4(reflect(-normalize(VIEW), NORMAL), 0.0)).xyz);
	{ float lie = min(1.0, v_dust * 10.0); c = mix(c, mix(vec3(dot(c, vec3(0.33))), c, 0.62) * 0.72, lie); }          // полеглий тьмяніє, щойно ліг: живих видно одразу
	ALBEDO = mix(c * mix(1.0, 0.80, min(1.0, v_dust * 5.0)), vec3(0.075, 0.060, 0.040), v_dust); ROUGHNESS = ro; METALLIC = me * 0.5; SPECULAR = 0.3; EMISSION = ALBEDO * 0.10 * war_sky_c;
}

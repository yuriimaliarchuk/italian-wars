shader_type spatial;
render_mode skip_vertex_transform, cull_front;
// Полеглий: падає або летить по дузі, лягає й лишається на полі. Матриця екземпляра — дані, як у corpse.gdshader.
#include "soldier_pose.gdshaderinc"
#include "soldier_look.gdshaderinc"
uniform int kind = 0;
uniform float now = 0.0;
uniform sampler2D hmap : filter_linear, repeat_disable;
void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz, b = MODEL_MATRIX[1].xyz;
	float s = MODEL_MATRIX[2].y; int way = int(MODEL_MATRIX[2].x + 0.5);
	// b.z: 1 + ряд, зі знаком — вперед чи назад упаде; так тіло лишається тією самою людиною, що стояла
	float fw = b.z < 0.0 ? -1.0 : 1.0, row = abs(b.z) - 1.0;
	bool cav = kind >= 5, up = MODEL_MATRIX[2].z > 0.5;      // up — здався: на колінах, без зброї
	int id = int(UV.x + 0.5), va = int(UV.y + 0.5);
	bool horse = id >= 20;
	float fly = cav ? 0.0 : step(1.0, b.x), since = max(0.0, now - a.x);
	// скільки триває: ноги підламались — мить, рана в живіт — довше
	float len = cav ? (way == 7 ? 1.25 : 1.05) : (way == 1 ? 1.8 : (way == 2 ? 1.2 : (way == 3 ? 2.1 : 1.05)));
	float T = fly > 0.5 ? max(0.5, 2.0 * b.x / 9.8) : len, t = min(since, T), u = t / T, slide = min(T, 1.05);
	vec3 p = MODEL_MATRIX[3].xyz - vec3(a.y, 0.0, a.z) * max(0.0, slide - t);
	p.y += fly * max(0.0, b.x * t - 4.9 * t * t);
	float side = (fract(s * 57.0) - 0.5) * 1.1, sg = fract(s * 41.0) < 0.5 ? -1.0 : 1.0;
	float limp = smoothstep(0.0, 0.55, u), kn = 0.0, clutch = 0.0, k = 0.0;
	mat3 lay = mat3(1.0); vec3 mv = vec3(0.0); float yaw = b.y;
	vec4 cd = vec4(0.0, 0.0, row, s), gt = vec4(0.0, up ? 0.0 : 1.0, 1.0, 0.0); float speed = 0.0;
	if (up) { kn = smoothstep(0.0, 0.8, u); limp = 0.0; lay = rx(0.20 * kn); }
	else if (cav) {
		float e = u * u * (3.0 - 2.0 * u);
		if (way == 6 && horse) {
			// кінь без вершника: крутнувся й помчав від бою
			limp = 0.0; const float V = 8.5; float tr = max(0.0, since - 0.25), go = tr < 1.0 ? tr * tr * 0.5 : tr - 0.5, turn = 2.2 + s;
			float ph = min(go * 1.1, turn), R = V / 1.1, rest = max(0.0, go * V - turn * R);
			vec2 f0 = vec2(cos(b.y), sin(b.y)), r0 = vec2(-f0.y, f0.x) * sg;
			vec2 q = f0 * sin(ph) * R + r0 * (1.0 - cos(ph)) * R + (f0 * cos(ph) + r0 * sin(ph)) * rest;
			p.xz += q; yaw = b.y + sg * ph; speed = V * min(1.0, tr); gt = vec4(go * V * 6.2832 / 2.8, 0.0, 1.0, 0.0);
			p.y = textureLod(hmap, (p.xz + 450.0) / 900.0, 0.0).r + 0.08;
			if (rest > 210.0) mv.y = -8.0;
		} else if (way == 7 && horse) {
			// передні ноги підламались: зарив мордою, тоді перекотився
			float pit = sin(3.14159 * clamp(u * 1.15, 0.0, 1.0)), ro = smoothstep(0.45, 1.0, u);
			lay = rx(0.62 * pit) * rz(-1.45 * ro * sg); mv = vec3(0.0, 0.25 * ro - 0.22 * pit * (1.0 - ro), 1.5 * u * (2.0 - u));
		} else if (horse) { lay = rz(-1.45 * e); mv = vec3(0.0, 0.25 * e, 0.0); }
		else if (way == 6) {
			// зсунувся з сідла
			k = smoothstep(0.10, 0.80, u); k *= k; limp = smoothstep(0.0, 0.7, u);
			lay = ry(-sg * 0.7 * k) * rz(-sg * 1.52 * k); mv = vec3(sg * 0.95 * smoothstep(0.0, 0.8, u), 0.14 * k + 0.10 * pulse(u * 1.6), -0.2 * k);
		} else if (way == 7) {
			// через голову
			k = smoothstep(0.20, 0.85, u); limp = smoothstep(0.1, 0.6, u);
			lay = rx(1.52 * k) * rz(side * 0.5 * k); mv = vec3(0.0, 0.14 * k + 0.75 * pulse(clamp((u - 0.15) / 0.75, 0.0, 1.0)), 1.5 * u * (2.0 - u) + 1.7 * smoothstep(0.25, 0.95, u));
		} else { k = smoothstep(0.12, 0.86, u); k = k * k; lay = rx(fw * 1.5 * k) * rz(side * k) * ry(side * 0.8 * k); mv = vec3(1.1 * u, 0.14 * k, 0.0); }
	} else if (fly > 0.5) {
		k = smoothstep(0.12, 0.86, u); k *= k;
		lay = rx(fw * 1.5 * k + (1.0 - u) * 6.2832 * floor(1.0 + b.x * 0.2)) * rz(side * k); mv.y = 0.14 * k;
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
	if (!up && !horse && fract(s * 83.0) < 0.35 && since > T) {
		float w = exp(-(since - T) / 11.0) * smoothstep(0.0, 1.5, since - T);
		limp -= 0.35 * w * (0.5 + 0.5 * sin(now * 1.9 + s * 60.0)); lay = lay * rz(0.10 * w * sin(now * 1.3 + s * 40.0));
	}
	Pose q = bone_pose(id, kind, cd, gt, up ? now : 0.0, speed, 0.0, 0.0, limp, 0.0, 0.0, kn, clutch);
	// записані смерті: чотири різні, після останнього кадру так і лишається
	if (mocap && kind < 5 && !up && fly < 0.5) {
		float pk = fract(s * 37.0); vec4 c = pk < 0.27 ? D1 : (pk < 0.52 ? D2 : (pk < 0.68 ? D3 : (pk < 0.80 ? D4 : D5)));
		float v = since * (pk >= 0.27 && pk < 0.52 ? 0.42 : (pk >= 0.80 ? 0.38 : 0.52)); if (way == 4) { c = D4; v = 0.33 + since * 0.45; }
		if (id < 12) q = key_pose(mixk(clip_at(kind == 3 ? H_IDLE : S_REST, id, s), clip_at(c, id, v), smoothstep(0.0, 0.16, since)), id);
		lay = mat3(1.0); mv = vec3(0.0, 0.06, 0.0);
	}
	vec3 w = q.r * VERTEX + q.o, n = q.r * NORMAL;
	if (cav && !horse) w.y -= 0.66 * k;
	w = lay * w + mv; n = lay * n;
	if (!wears(va, s, row) || ((cav || up) && !horse && (id == 10 || (up && id == 11)))) w = vec3(0.0, -8.0, 0.0);
	vec3 f = vec3(cos(yaw), 0.0, sin(yaw)), r = vec3(-f.z, 0.0, f.x);
	v_obj = VERTEX; v_col = COLOR; v_pat = floor(UV2.x * 0.5 + 0.01); v_metal = UV2.x - v_pat * 2.0; v_rough = UV2.y; v_seed = s; v_tint = INSTANCE_CUSTOM.rgb;
	VERTEX = (VIEW_MATRIX * vec4(p - vec3(0.0, 0.08, 0.0) + r * w.x + vec3(0.0, w.y, 0.0) + f * w.z, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * n.x + vec3(0.0, n.y, 0.0) + f * n.z, 0.0)).xyz);
}
void fragment() {
	float ro, me; ALBEDO = look(ro, me) * 0.8; ROUGHNESS = ro; METALLIC = me; SPECULAR = 0.3;
}

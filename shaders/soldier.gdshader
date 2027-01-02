shader_type spatial;
render_mode skip_vertex_transform, cull_front;
// Об'ємний боєць. Екземпляр — ті самі дані, що й у спрайтів: де був, де є, куди дивиться, що робить.
#include "motion.gdshaderinc"
#include "soldier_pose.gdshaderinc"
#include "soldier_look.gdshaderinc"
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec3 tint : source_color = vec3(0.7, 0.2, 0.2);
uniform vec3 side_c : source_color = vec3(0.6, 0.15, 0.12);          // барва війська
uniform int kind = 0;
global uniform float war_alpha;
#define alpha war_alpha
global uniform float war_now;
#define now war_now
uniform float aim = 0.0;
uniform float couch = 0.0;
uniform float fear = 0.0;
uniform float loose = 1.0;      // наскільки кожен іде своєю ногою
uniform vec2 gaze = vec2(0.0);          // куди дивиться загроза (кут) і наскільки вона займає думки
uniform vec4 drill = vec4(0.0);          // порядок вогню, чий ряд, скільки рядів уже стріляли, готовність залпу (block.drill_m)
uniform vec3 aim_rank = vec3(0.0, 0.0, 1.0);          // котрий ряд цілився, котрий цілиться, наскільки вже помінялись
float in_rank(float z, float r) { return max(0.0, 1.0 - abs(z - r)); }
void vertex() {
	vec4 cd = INSTANCE_CUSTOM; cd.x = m_ang(MODEL_MATRIX, cd.x, alpha);
	vec2 mv = m_vel(MODEL_MATRIX, alpha), hd = vec2(cos(cd.x), sin(cd.x));
	vec2 p = m_pos(MODEL_MATRIX, alpha) + (fract(vec2(cd.w * 7.3, cd.w * 13.7)) - 0.5) * 0.20;
	float speed = length(mv) / 0.05;
	// крок: фаза від пройденої відстані, стійка, скільки руху вперед і вбік
	vec4 gt = vec4(m_gait(MODEL_MATRIX, alpha), m_guard(MODEL_MATRIX, alpha), dot(mv, hd) / max(length(mv), 1e-4), dot(mv, vec2(-hd.y, hd.x)) / max(length(mv), 1e-4));
	if (kind >= 5) {
		// Алюр — за згладженою швидкістю: з галопу в крок не за одну мить. gt.zw — куди й яку частку повного кроку, h_spin — на скільки радіан завертає за крок.
		// Доки копито стоїть, воно відступає під тулубом і назад, і вбік, тож лишається на місці й тоді, коли кінь крутиться.
		float da = INSTANCE_CUSTOM.x - MODEL_MATRIX[0].y, back = m_step(MODEL_MATRIX) < 0.0 ? -1.0 : 1.0; speed = m_go(MODEL_MATRIX, alpha) * 8.0;
		vec2 was = horse_pace(length(m_vel(MODEL_MATRIX, 0.0)), m_go(MODEL_MATRIX, 0.0) * 8.0, da), is = horse_pace(length(m_vel(MODEL_MATRIX, 1.0)), m_go(MODEL_MATRIX, 1.0) * 8.0, da), pace = mix(was, is, alpha);
		gt.zw *= back * pace.y; h_spin = clamp(da / max(pace.x, 0.003) * back, -2.2, 2.2);
	} else { float go = m_go(MODEL_MATRIX, alpha); speed = go > 0.99 ? max(speed, 1.0) : go; }      // хода набирається й згасає за кілька тиків
	// кожен іде своєю ногою: у ногу зі строєм не ходять, лише вишколені під барабан — трохи разом
	if (kind < 4) gt.x += (fract(cd.w * 61.7) - 0.5) * 6.2832 * loose;
	v_job = vec4(0.0); v_free = 0.0; if (kind == 4) { float at_work; v_job = crew_work(p, cd, gt, speed, now, at_work); v_free = at_work; }
	int id = int(UV.x + 0.5), va = int(UV.y + 0.5);
	cd = smooth_act(cd, alpha);
	vec4 pc = cd; float raw = MODEL_MATRIX[1].y, mo = mo_now(raw), fade = mo_fade(raw, alpha);
	if (kind == 1) pc.z = 1.0 - mix(in_rank(cd.z, aim_rank.x), in_rank(cd.z, aim_rank.y), aim_rank.z);      // 0 — цілиться, 1 — заряджає
	float low = 0.0;      // наскільки на коліні, щоб задні били понад головою
	if (kind == 1 && drill.x > 0.5) {
		float z = cd.z, since = now - shot_t - fract(cd.w * 17.0) * 0.5;
		if (drill.x < 1.5) {
			// drill.w — скільки рядів уже опустилось: росте й спадає плавно, тож ряд стає на коліно й підводиться, а не клацає
			low = clamp(drill.w - z, 0.0, 1.0) * (1.0 - in_rank(z, drill.y) * smoothstep(0.3, 1.5, since));
			if (aim_rank.x != aim_rank.y) low = mix(low, smoothstep(1.1, 2.1, since) * min(1.0, drill.w), in_rank(z, aim_rank.x));
		} else { pc.z = mix(1.0 - drill.w, 1.0, clamp(z - max(3.0, drill.y) + 1.0, 0.0, 1.0)); low = drill.w * drill.z * (z < 1.0 ? mix(1.0, 0.34, z) : 0.34 * max(0.0, 2.0 - z)); }
		low *= aim * (1.0 - clamp(speed, 0.0, 1.0));
	}
	Pose q = any_pose(id, kind, pc, gt, now, speed, aim, couch, fear, mo, low * free_of(cd.y));      // хто дістав удар чи радіє — вже не на коліні, а встає, поки гасне попередній рух
	q = lively(id, kind, q, pc, gt, now, speed, fear);
	if (!recorded(kind)) q = mul(body(kind, cd, now, speed, fear, mo), q);
	if (fade > 0.0) {
		vec2 was = mo_was(raw); vec4 c0 = cd, p0 = pc; c0.y = was.x; p0.y = was.x;
		Pose q0 = any_pose(id, kind, p0, gt, now, speed, aim, couch, fear, was.y, low * free_of(was.x));
		if (!recorded(kind)) q0 = mul(body(kind, c0, now, speed, fear, was.y), q0);
		q = mixp(q, q0, fade);
	}
	if (id == 1 && gaze.y > 0.0 && kind < 5 && cd.y < 3.0) {
		// голови повертаються до ворога: не всі разом і не весь час
		float rel = atan(sin(gaze.x - cd.x), cos(gaze.x - cd.x)), mind = smoothstep(0.25, 0.55, fract(cd.w * 53.0 + now * 0.07 * (0.6 + cd.w)));
		q = mul(about(ry(clamp(rel, -1.15, 1.15) * gaze.y * mind * step(abs(rel), 2.4)), vec3(0.0, 1.5, 0.0), vec3(0.0)), q);
	}
	float roll = m_roll(MODEL_MATRIX, alpha), swing_in = kind < 5 ? -roll : 0.0;
	q = mul(heft(kind, id, cd, m_lean(MODEL_MATRIX, alpha), swing_in, now), q);
	if (kind < 5) q = mul(blown(p, vec2(cos(cd.x), sin(cd.x)), cd.w, now), q);
	vec3 vx = VERTEX; if (id == 1 && va < 50) vx = phiz(vx, cd.w);
	// тінь кидає груба модель: її кути стирчать із гладкої, і на оці чи кірасі лежав чорний трикутник. Тож для тіні тіло трохи вужче
	if (IN_SHADOW_PASS) { if (id == 1) vx = vec3(0.0, 1.67, 0.0) + (vx - vec3(0.0, 1.67, 0.0)) * vec3(0.78, 0.86, 0.78); else if (id < 6) vx.xz *= 0.86; }
	if (kind >= 5) {
		if (id >= 20) vx = horse_cloth(vx, id, floor(UV2.x * 0.5 + 0.01), cd, gt, now, speed);
		// у повороті лягає всередину дуги
		q = mul(Pose(rz(-roll), vec3(0.0)), q);
	}
	vec3 w = q.r * vx + q.o, n = q.r * NORMAL;
	w *= tall(cd.w, kind);
	if (kind > 0 && kind < 4 && id != 10 && id != 11) w.xz *= 0.95 + 0.13 * fract(cd.w * 29.7);      // худіші й кремезніші; пікінер лишається при древку
	if (kind == 4 && v_job.x == 3.0) { mat3 push = rx(0.42 * v_job.z); if (id < 2 || id > 5) { w = push * (w - vec3(0.0, 0.95, 0.0)) + vec3(0.0, 0.95, 0.0); n = push * n; } }      // налягають на колеса
	if (!wears(va, cd.w, cd.z) || (id == 10 && v_job.x > 1.5)) w = vec3(0.0, -5.0, 0.0);
	vec3 f = vec3(cos(cd.x), 0.0, sin(cd.x)), r = vec3(-f.z, 0.0, f.x);
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	v_obj = VERTEX; v_col = COLOR; v_pat = floor(UV2.x * 0.5 + 0.01); v_metal = UV2.x - v_pat * 2.0; v_rough = UV2.y; v_seed = cd.w; v_tint = tint; v_side = mix(vec3(dot(side_c, vec3(0.30, 0.55, 0.15))) * vec3(1.05, 1.0, 0.92), side_c, 0.68) * 0.84; v_on = NORMAL; v_part = float(id);
	vec3 wp = vec3(p.x, h, p.y) + r * w.x + vec3(0.0, w.y, 0.0) + f * w.z;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * n.x + vec3(0.0, n.y, 0.0) + f * n.z, 0.0)).xyz);
}
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;          // малюємо «виворіт» (cull_front), а рушій для нього сам перевертає нормаль: без цього сонце світило знизу
	float ro, me, h; ALBEDO = look(ro, me, h); ROUGHNESS = ro; METALLIC = me; SPECULAR = 0.4;
	float close = 1.0 - smoothstep(14.0, 40.0, length(VERTEX)); vec3 flat_n = NORMAL;
	if (close > 0.0) NORMAL = dent(NORMAL, VERTEX, h, close);          // здалеку рельєф лише мерехтів би
	if (me > 0.3) ALBEDO = mirror(ALBEDO, me, (INV_VIEW_MATRIX * vec4(reflect(-normalize(VIEW), NORMAL), 0.0)).xyz);
	// світло по краю: темні постаті не зливаються з травою
	EMISSION = vec3(1.0, 0.94, 0.82) * (0.006 + min(ALBEDO, vec3(0.2)) * 0.22) * pow(1.0 - abs(dot(normalize(flat_n), normalize(VIEW))), 2.5);
}

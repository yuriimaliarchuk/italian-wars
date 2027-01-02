#include "men.h"
#include <cstring>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <algorithm>
#include <cmath>
#include <cstring>
using namespace godot;

struct V { float x, y; V operator+(V o) const { return {x + o.x, y + o.y}; } V operator-(V o) const { return {x - o.x, y - o.y}; } V operator*(float k) const { return {x * k, y * k}; }
	void operator+=(V o) { x += o.x; y += o.y; } void operator*=(float k) { x *= k; y *= k; } float dot(V o) const { return x * o.x + y * o.y; } float l2() const { return x * x + y * y; } float len() const { return std::sqrt(l2()); } };
static_assert(sizeof(V) == sizeof(Vector2), "потрібна збірка з одинарною точністю");
static inline V v2(const Variant &a) { Vector2 q = a; return {q.x, q.y}; }
static inline float clampf_(float f) { return f < 0 ? 0.f : (f > 0.97f ? 0.97f : f); }
static inline int cl(int v, int a, int b) { return v < a ? a : (v > b ? b : v); }
static inline float clf(float v, float a, float b) { return v < a ? a : (v > b ? b : v); }

static const float REACH[8] = {3.0f, 1.4f, 1.4f, 1.5f, 1.9f, 2.3f, 1.3f, 1.3f};
static const float LEASH[8] = {0.9f, 3.0f, 3.0f, 5.0f, 4.5f, 11.0f, 0.5f, 0.5f};
static const float TRAMPLE[8] = {0.24f, 0.5f, 0.5f, 0.4f, 0.35f, 0.22f, 0.5f, 0.5f};
static const int STRIDE = 16;
// Стан бійця (pk) і скільки він триває: 3 довів удар, 4 — те саме з пікою, 5 відбив, 6 здригнувся, 7 збитий з ніг, 8 кінь став дибки, 9 вагається, 10 тікає сам, 11 поранений на коліні, 12 підпирає передніх, 16 кінь хвицає.
static const float DUR[] = {1, 1, 1, 0.25f, 0.25f, 0.5f, 0.5f, 1.9f, 1.1f, 1, 1, 1.5f, 0.8f, 2.2f, 6.f, 1.1f, 0.8f};
static const float WIND = 0.35f;      // замах перед ударом
static inline float pose(int k, float left) { float f = 1 - left / DUR[k]; if (k == 3 || k == 4) f = 0.58f + 0.42f * f; return k + clampf_(f); }

// Пам'ять тіла (st): куди дивиться, фаза кроку, стійка 0…1, швидкість повороту. Живе з людиною, а не з місцем у ряду.
struct S4 { float a, g, w, v; };
static_assert(sizeof(S4) == sizeof(Vector4), "потрібна збірка з одинарною точністю");
static const float PI2 = 6.2831853f;
// Записати бійця для картинки: три останні місця (плавна крива), поворот, крок, що відповідає пройденій відстані, стійка, дія.
// Стійка й нахили в одному числі: 2·(вперед у сотих + 256·(у поворот у сотих)) + стійка 0…1 (motion.gdshaderinc).
static inline float un_w(float v) { return v - 2.f * std::floor(v * 0.5f); }
static inline float un_roll(float v) { return std::floor((std::floor(v * 0.5f) + 128.f) / 256.f) * 0.01f; }
static inline float un_lean(float v) { return (std::floor(v * 0.5f) - 25600.f * un_roll(v)) * 0.01f; }
static inline float to_guard(float w, float lean, float roll) { return 2.f * (std::round(lean * 100.f) + 256.f * std::round(roll * 100.f)) + clf(w, 0, 1); }
// Крок фази й хода (0 стоїть … 1 іде) на обох кінцях тику в одному числі: dph + 8·(зараз + 64·раніше), хода в тридцять других.
static inline float un_step(float v) { return v - 8.f * std::floor(v / 8.f + 0.5f); }
static inline float un_go(float v) { const float k = std::floor(v / 8.f + 0.5f); return (k - 64.f * std::floor(k / 64.f)) / 32.f; }
static inline float to_step(float dph, float go, float go0) { return clf(dph, -3.9f, 3.9f) + 8.f * (std::round(clf(go, 0, 1.96f) * 32.f) + 64.f * std::round(clf(go0, 0, 1.96f) * 32.f)); }
// Нахил у поворот: turn — на скільки повернувся за тик, sp — м/с. Піхота на повільному кроці не хилиться зовсім.
static inline float bank(float turn, float sp, bool cav) { const float r = turn * 20.f * sp / 9.8f; return cav ? clf(r * 0.6f, -0.30f, 0.30f) : clf(r * 0.4f, -0.12f, 0.12f) * clf((sp - 1.5f) / 3.f, 0, 1); }
// Довжина одного кроку піхоти: рівно та, яку робить нога в записаному русі, інакше ступня їде по землі.
// Повільніше за метр на секунду запис зменшено до частки швидкості (mv у шейдері), з 4,4 до 7 переходить у біг. Та сама — battle_men.step_of.
static inline float step_of(float sp) { const float r = clf((sp - 4.4f) / 2.6f, 0, 1); return sp < 1.f ? std::max(0.18f, 0.71f * sp) : 0.71f + 0.50f * r * r * (3.f - 2.f * r); }
static inline void emit(float *bf, S4 &m, V &pp, V p, V q, float want, float act, float dep, float s, bool cav, float beat, float mo) {
	float a0 = m.a, w0 = m.w, da = std::remainder(want - m.a, PI2);
	// поворот розганяється й гальмує, а не клацає
	const float tm = cav ? std::min(0.17f, 0.6f / std::max(1.f, (q - p).len() * 20.f)) : 0.26f; float tv = clf(da * 0.24f, -tm, tm); m.v += (tv - m.v) * 0.42f; if (std::fabs(da) < 0.03f && std::fabs(m.v) < 0.02f) m.v = 0; m.a += m.v;
	V d = q - p; float dist = d.len(), sp = dist * 20.f, dph;
	// Кінь міняє алюр не за одну мить: у «ході» (bf[7]) лежить згладжена швидкість, за нею й довжина кроку, і поза. Хто завертає на місці, той переступає.
	const float hs0 = cav ? un_go(bf[7]) * 8.f : 0, hs = cav ? hs0 + clf(std::max(sp, std::min(1.f, std::fabs(m.v) * 12.f)) - hs0, -0.6f, 0.95f) : 0;
	if (cav) dph = std::max(PI2 * dist / (hs < 1.f ? 1.55f * std::max(0.3f, hs) : 1.2f + 0.35f * hs), std::min(0.7f, std::fabs(m.v) * 4.f));      // хто завертає, переступає частіше: за повний крок — не більш як чверть кола
	else dph = 3.14159f * dist / step_of(sp);
	if (sp > 0.4f && d.x * std::cos(m.a) + d.y * std::sin(m.a) < -0.7f * dist) dph = -dph;      // задкує — і ноги назад
	if (!cav && sp < 0.5f) dph += clf(std::fabs(m.v) * 1.3f, 0, 0.35f);                    // повертається на місці — переступає
	if (beat > -999.f && sp > 1.f) dph += clf(std::remainder(beat + s * 0.9f - dep * 0.12f - m.g, PI2) * 0.05f, -0.09f, 0.09f);      // у ногу зі строєм
	m.g += dph; if (m.g > 200.f) m.g -= PI2 * 30; else if (m.g < -200.f) m.g += PI2 * 30;
	m.w += ((act >= 1.9f ? 1.f : 0.f) - m.w) * 0.16f;
	// рух обірвали посередині — попередній згасає ще чотири тики: mo + 16·тики + 128·(16·дія + частка) + 65536·котрий удар
	{
		const float was = bf[13], raw = bf[5]; int r = int(raw + 0.1f) / 16 % 8; float keep = std::floor(raw / 128.f + 0.001f); const float wf = was - std::floor(was + 0.004f);
		const bool again = act >= 2.9f && std::floor(was + 0.004f) == std::floor(act + 0.004f) && was - act > 0.12f;      // той самий рух почався знову, не догравши
		if ((again || std::floor(was + 0.004f) != std::floor(act + 0.004f)) && (was >= 2.9f || act >= 2.9f) && was >= 0.f && (cav || wf < 0.96f)) { r = 4; keep = std::floor(was + 0.004f) * 16.f + std::floor(clf(wf, 0.f, 0.94f) * 16.f) + 512.f * std::floor(std::fmod(raw, 16.f)); }
		else if (r > 0) r--;
		mo = std::fmod(mo, 16.f) + (r > 0 ? 16.f * r + 128.f * keep : 0.f);
	}
	bf[0] = p.x; bf[3] = q.x; bf[8] = p.y; bf[11] = q.y; bf[1] = pp.x; bf[9] = pp.y; bf[4] = a0; bf[6] = m.g;
	{ const float g0 = un_go(bf[7]), to = clf(sp, 0, 1); bf[7] = to_step(dph, cav ? clf(hs / 8.f, 0, 1.96f) : g0 + clf(to - g0, -0.22f, 0.28f), g0); }      // рушає й стає за кілька тиків: зброя й ноги не перескакують з однієї пози в іншу
	{	// інерція: прискорення вздовж погляду, згладжене. Дрібне тупцювання тіла не хилить.
		const float was = un_lean(bf[2]), acc = ((q.x - p.x - p.x + pp.x) * std::cos(m.a) + (q.y - p.y - p.y + pp.y) * std::sin(m.a)) * 400.f, dead = cav ? 2.f : 1.6f;
		const float to = act >= 7.f && act < 8.f ? 0.f : clf((acc > dead ? acc - dead : (acc < -dead ? acc + dead : 0.f)) / (cav ? 10.f : 7.f), -1, 1);
		const float ln = was + clf((to - was) * (std::fabs(to) > std::fabs(was) ? 0.30f : 0.13f), -0.15f, 0.15f);      // хилиться швидко, вирівнюється поволі, але ніколи не клює носом за одну мить
		const float r0 = un_roll(bf[2]), rt = bank(m.v, sp, cav), rl = std::fabs(rt) < 0.01f && std::fabs(r0) < 0.03f ? 0.f : r0 + clf((rt - r0) * 0.35f, -0.05f, 0.05f);      // у поворот лягає поступово, а не раз на тик
		bf[10] = to_guard(w0, was, r0); bf[2] = to_guard(m.w, to == 0.f && std::fabs(ln) < 0.04f ? 0.f : ln, rl);
	}
	bf[12] = m.a; bf[13] = act; bf[14] = bf[15] == s ? bf[14] + clf(dep - bf[14], -0.5f, 0.5f) : dep; bf[15] = s;      /* у новий ряд переходить поступово: зброя не клацає з «заряджає» в «цілиться» */ bf[5] = mo; pp = p;
}
// Людина йде лицем уперед: щойно рушила не туди, куди дивиться стрій, повертається за ходом, а ставши — знову до фронту.
// Дрібний крок убік чи назад лишається кроком: заради нього ніхто не крутиться.
static inline float stride(const S4 &m, V u, float base, float l, float going) {
	const float v = u.len(); const bool on = std::fabs(std::remainder(m.a - base, PI2)) > 0.5f;
	if (v < (on ? 0.35f : (going >= 1.f ? 0.5f : 0.9f)) || (l < (on ? 0.5f : 1.7f) && going < 0.6f)) return base;
	const float da = std::remainder(std::atan2(u.y, u.x) - base, PI2), k = clf((std::fabs(da) - 0.35f) / 0.5f, 0, 1);
	return base + da * k;
}
// Квадрат пік, який оббігають, а не проходять наскрізь: середина, лице, пів ширини й пів глибини.
struct Wall { V c, f; float hx, hy; };
// Куди бігти просто зараз: до самого місця або до рогу квадрата, що стоїть на дорозі. Кожен бере ріг ширше чи вужче, тож біжать урозсип.
static inline V detour(const std::vector<Wall> &ws, V p, V g, float s) {
	float bt = 2; V out = g;
	for (const Wall &w : ws) {
		const V r{-w.f.y, w.f.x}, a = p - w.c, b = g - w.c; const float px = a.dot(r), py = a.dot(w.f), gx = b.dot(r), gy = b.dot(w.f), hx = w.hx + 0.3f, hy = w.hy + 0.3f;
		if ((std::fabs(px) < hx && std::fabs(py) < hy) || (std::fabs(gx) < hx && std::fabs(gy) < hy)) continue;
		float t0 = 0, t1 = 1; const float P[2] = {px, py}, D[2] = {gx - px, gy - py}, H[2] = {hx, hy};
		for (int k = 0; k < 2; k++) { if (std::fabs(D[k]) < 1e-4f) { if (std::fabs(P[k]) >= H[k]) t0 = 2; continue; } float u = (-H[k] - P[k]) / D[k], v = (H[k] - P[k]) / D[k]; if (u > v) std::swap(u, v); t0 = std::max(t0, u); t1 = std::min(t1, v); }
		if (t0 >= t1 || t0 >= bt) continue;
		bt = t0; const float m = 0.8f + s * 2.4f; float x = px >= 0 ? 1.f : -1.f, y = py >= 0 ? 1.f : -1.f;
		if (std::fabs(px) < hx) x = px + gx + (s - 0.5f) * 2.f >= 0 ? 1.f : -1.f;
		else if (std::fabs(py) < hy) y = py + gy + (s - 0.5f) * 2.f >= 0 ? 1.f : -1.f;
		else if (std::fabs(gy) > hy && gy * py < 0) y = -y;
		else x = -x;
		out = w.c + r * (x * (w.hx + m)) + w.f * (y * (w.hy + m));
	}
	return out;
}
// Кінь не їздить боком: він повертає туди, куди йде, і лише підступає на крок убік чи назад.
// Хто вже їде до свого місця, доїжджає головою вперед і аж там повертається до фронту. Розвертається дугою, а не дзиґою (arc).
static inline V rein(const S4 &m, V u, V w, float l, float going, float &ang, bool arc) {
	V f{std::cos(m.a), std::sin(m.a)}; const float wl = w.len(), al = w.dot(f) / std::max(wl, 0.01f); float uf = u.dot(f);
	const bool go = wl > 1.5f && (l > 1.2f || going > 1.f || (l > 0.5f && al > 0.3f && uf > 0.5f));
	if (go) ang = std::atan2(w.y, w.x);
	V lat = u - f * u.dot(f); float ll = lat.len(); const float lm = go ? 0.35f : 0.6f; if (ll > lm) lat *= lm / ll;
	if (go && al < 0.35f) uf = arc && l > 2.f ? clf(uf, 1.3f, 2.2f) : std::min(uf, 1.6f);
	return f * std::max(uf, go ? -0.2f : -0.7f) + lat;
}
static inline V soft(V dv, float lim) { float l = dv.len(); return l > lim ? dv * (lim / l) : dv; }

static const float AHEAD = 0.22f;      // на скільки секунд уперед людина бачить свій крок
static const float BRAKE = 1.2f;      // більше за тик кінь не вгальмує: розігнаний проїде ще кілька метрів, а не стане як укопаний. У піхотному строю його спиняють люди, там межі нема: інакше проїде наскрізь
static const int BINS = 24;      // смуг тиску по ширині частини
// Знімок однієї частини: масиви беремо з block.gd, рахуємо й кладемо назад.
struct B {
	Object *o; int n, role, side, gid, gbase = 0, lane, aim_gid;
	PackedVector2Array pos, prev, vel, slots; PackedFloat32Array cd, seeds, sang, sdep, buf, apt; PackedByteArray apk, amo, arx; PackedFloat32Array alu; uint8_t *mo, *rx; float *lu; bool rocks; float killp, low, brace, tip, hold; PackedVector4Array ast; PackedVector2Array app; S4 *st; V *pp; float gait; PackedInt32Array uid, duel; PackedByteArray hot;
	V *p, *pv, *v; const V *sl; float *c_, *bf, *pt; uint8_t *pk; float reach_k, march, press, fear, rout_e; const float *sd, *sa, *sz; const int *u; int *du; uint8_t *ho;
	V c, drift, fw, aim, da, dab; float dw, speed, rag, hw, order, room = 0.25f, seed = 0; bool routed, near_, charge, flee, quit, back, ditch, in_ditch, single;
	std::vector<int32_t> strikes, ask_me, ask_he, hit_who, shove_who; std::vector<Vector3> hit_v; std::vector<Vector2> shove_v;
	float dev = 0; V mean{0, 0};
	V away{0, 1}, panic{0, 0}, chase{0, 0}; float dent = 0, dent_x = 0, mass = 1; float bow = 0, heave_t = 9, heave_a = 0, wave = 0, wph = 0, str = 0;      // куди тікають, звідки пішла паніка, за ким погнались; вигин строю, поштовх рядів, хвиля на марші
	PackedFloat32Array abul; float *bul = nullptr, bw = 1, rate[BINS] = {0};      // тиск крізь ряди: на скільки метрів вигнувся стрій у кожній смузі й куди повзе
	bool crowd = false; int cbase = 0;      // тісно: бійці розминаються й штовхаються плечима
	int bin(float x) const { return cl(int((x / bw) + BINS * 0.5f), 0, BINS - 1); }
	float push_at(float x) const { float q = x / bw + BINS * 0.5f - 0.5f; int k = cl(int(std::floor(q)), 0, BINS - 2); float f = clf(q - k, 0, 1); return bul[k] * (1 - f) + bul[k + 1] * f; }
	bool loose = false; float loose_t = 0; V go{0, 0}, gov{0, 0}; std::vector<Wall> walls;      // перебігають на нове місце врозсип
	PackedFloat32Array aev; float *ev = nullptr, ev_v = 4; int ev_left = 0; bool dress = false; float spin = 0; V ldir{0, 0};      // перебудова: по 6 чисел на місце (evolution.gd)
	// Наскільки боєць вибіг наперед чи відстав. Рветься ряд цілими стовпчиками: хто за ким біжить, ті тримають відстань,
	// а сам по собі кожен гуляє лише настільки, щоб не ввійти в сусіда (room).
	float ragged(float x, float s) const {
		const float own = std::min(rag, room), all = rag - own;
		return own * (s - 0.5f) * 2 + (all > 0.f ? all * (0.6f * std::sin(x * 1.9f + seed) + 0.4f * std::sin(x * 0.73f + seed * 2.3f)) : 0.f);
	}
	bool has_foe = false, foe_pike = false, foe_cav = false, fury = false; V fc{0, 0}, ff{0, 0}, fh{0, 0};      // з ким б'ється частина; щойно врізались
};
struct BattleNative::Mid { std::vector<B> bs; std::vector<B *> nb; std::vector<int> gb; };      // пораховане, та ще не покладене назад
BattleNative::BattleNative() {}
BattleNative::~BattleNative() { delete mid; }
#define SN(x) ([]() -> const StringName & { static const StringName s(x); return s; }())

// Крок рахуємо у два заходи: think лише читає частини й працює на копіях, settle кладе пораховане назад.
// Тож доки йде think, картинка може читати бій (battle_men._men_step, pump.gd).
void BattleNative::step(const Array &blocks, const Array &near_blocks, int tick, int uids, const PackedByteArray &bodies) { think(blocks, near_blocks, tick, uids, bodies); settle(); }
void BattleNative::think(const Array &blocks, const Array &near_blocks, int tick, int uids, const PackedByteArray &bodies) {
	const uint8_t *bod = bodies.size() == 400 * 400 ? bodies.ptr() : nullptr;
	auto on_body = [&](V p) { return bod && bod[cl(int((p.y + HALF) / 1.5f), 0, 399) * 400 + cl(int((p.x + HALF) / 1.5f), 0, 399)] > 0; };
	const float DT = 0.05f;
	// хати й мури: обтікаємо, а не проходимо крізь
	// мур: крізь нього не ходять. Кому треба на той бік — іде в найближчий пролом, кожен на своє місце в ньому
	auto cross = [&](V a, V z) {
		for (const Seg &q : segs) {
			if (std::max(a.x, z.x) < std::min(q.ax, q.bx) || std::min(a.x, z.x) > std::max(q.ax, q.bx) || std::max(a.y, z.y) < std::min(q.ay, q.by) || std::min(a.y, z.y) > std::max(q.ay, q.by)) continue;
			const V e{q.bx - q.ax, q.by - q.ay}, d = z - a; const float k1 = e.x * (a.y - q.ay) - e.y * (a.x - q.ax), k2 = e.x * (z.y - q.ay) - e.y * (z.x - q.ax), k3 = d.x * (q.ay - a.y) - d.y * (q.ax - a.x), k4 = d.x * (q.by - a.y) - d.y * (q.bx - a.x);
			if (k1 * k2 <= 0 && k3 * k4 <= 0) return true;
		}
		return false;
	};
	auto via = [&](V p, V g, float s, V &out) {
		if (segs.empty() || gates.empty() || !cross(p, g)) return false;
		float best = 1e9f; const Gate *w = nullptr;
		for (const Gate &q : gates) { const V c{q.x, q.y}; const float l = (p - c).len() + (g - c).len(); if (l < best) { best = l; w = &q; } }
		const V c = V{w->x, w->y} + V{w->tx, w->ty} * ((s * 2.f - 1.f) * std::max(0.5f, w->w - 1.4f)); V n{-w->ty, w->tx}; if (n.dot(p - V{w->x, w->y}) > 0) n *= -1.f;
		out = c - p; if (std::fabs(n.dot(out)) < 2.5f && out.len() < w->w + 2.f) out = c + n * 4.f - p;
		return true;
	};
	auto around = [&](V p, V u, bool go, float s) {
		for (const Seg &q : segs) {
			const V a{q.ax, q.ay}, ab{q.bx - q.ax, q.by - q.ay}, r = p - a; const float t = clf(r.dot(ab) / std::max(0.01f, ab.l2()), 0, 1); const V d = r - ab * t; const float l = d.len(); if (l > 0.8f || l < 0.001f) continue;
			const V n = d * (1 / l); const float in = u.dot(n); if (in < 0) u += n * -in; u += n * ((0.8f - l) * 3.f);
		}
		for (const Rock &k : rocks) {
			V d{p.x + u.x * DT - k.x, p.y + u.y * DT - k.y}; float l2 = d.l2(); if (l2 > k.r * k.r) continue;
			float l = std::sqrt(l2) + 0.001f; V n = d * (1 / l); float in = u.dot(n); if (in < 0) u += n * -in;
			float side = -n.y * u.x + n.x * u.y; u += n * ((k.r - l) * 4.f); if (go) u += V{-n.y, n.x} * ((std::fabs(side) > 0.2f ? (side > 0 ? 1.f : -1.f) : (s < 0.5f ? 1.f : -1.f)) * 1.6f);
		}
		return u;
	};
	delete mid; mid = new Mid; std::vector<B> &bs = mid->bs; std::vector<B *> &nb = mid->nb; std::vector<int> &gb = mid->gb; bs.resize(blocks.size());
	for (int i = 0; i < blocks.size(); i++) {
		B &b = bs[i]; Object *o = blocks[i]; b.o = o;
		b.n = o->get(SN("n")); b.role = o->get(SN("j_role")); b.side = o->get(SN("j_side")); b.near_ = o->get(SN("near")); b.gid = o->get(SN("gid"));
		b.speed = o->get(SN("j_speed")); b.routed = o->get(SN("j_routed")); b.charge = o->get(SN("j_charge")); b.aim_gid = o->get(SN("j_aim_gid")); b.lane = o->get(SN("j_lane"));
		b.flee = o->get(SN("j_flee")); b.quit = o->get(SN("j_quit")); b.back = o->get(SN("j_back")); b.crowd = o->get(SN("j_crowd"));
		b.abul = o->get(SN("bulge")); if (b.abul.size() != BINS) { b.abul.resize(BINS); b.abul.fill(0); } b.bul = b.abul.ptrw(); b.bw = std::max(0.6f, (2.f * float(o->get(SN("hw"))) + 1.f) / BINS);
		b.away = v2(o->get(SN("j_away"))); b.panic = v2(o->get(SN("j_panic"))); b.chase = v2(o->get(SN("j_chase"))); b.bow = o->get(SN("bow")); b.dent = o->get(SN("dent")); b.dent_x = o->get(SN("dent_x")); b.mass = o->get(SN("j_mass")); b.heave_t = o->get(SN("heave_t")); b.heave_a = o->get(SN("heave_a")); b.wave = o->get(SN("wave")); b.wph = o->get(SN("wave_ph")); b.str = o->get(SN("stretch"));
		b.spin = o->get(SN("spin"));
		b.dress = float(o->get(SN("dress_t"))) > 0.f;
		if (int(o->get(SN("ev_left"))) > 0) { b.aev = o->get(SN("ev")); if (b.aev.size() >= b.n * 6) { b.ev = b.aev.ptrw(); b.ev_v = o->get(SN("ev_v")); } }
		b.loose = o->get(SN("loose")); if (b.loose) { b.ldir = v2(o->get(SN("loose_dir"))); b.loose_t = o->get(SN("loose_t")); b.go = v2(o->get(SN("go"))); b.gov = v2(o->get(SN("go_v"))); PackedFloat32Array w = o->get(SN("j_walls")); for (int q = 0; q + 5 < w.size(); q += 6) b.walls.push_back({V{w[q], w[q + 1]}, V{w[q + 2], w[q + 3]}, w[q + 4], w[q + 5]}); } b.ditch = o->get(SN("j_ditch")); b.da = v2(o->get(SN("j_da"))); b.dab = v2(o->get(SN("j_dab"))); b.dw = o->get(SN("j_dw")); b.in_ditch = o->get(SN("in_ditch"));
		b.c = v2(o->get(SN("c"))); b.drift = v2(o->get(SN("drift"))); b.fw = v2(o->get(SN("face"))); b.aim = v2(o->get(SN("aim"))); b.rag = o->get(SN("rag")); b.seed = std::fmod(float(o->get(SN("bid"))) * 1.7f, PI2); b.room = std::max(0.1f, (std::min(float(o->get(SN("sp"))), float(o->get(SN("spy")))) - (b.role == 5 ? 1.2f : 0.5f)) * 0.5f); b.hw = o->get(SN("hw")); b.order = o->get(SN("order"));
		b.ast = o->get(SN("st")); b.app = o->get(SN("pp")); b.st = (S4 *)b.ast.ptrw(); b.pp = (V *)b.app.ptrw(); b.gait = o->get(SN("gait")); b.reach_k = o->get(SN("j_reach")); b.march = o->get(SN("march")); b.press = o->get(SN("press")); b.fear = o->get(SN("fear")); b.rout_e = o->get(SN("rout_e")); b.apk = o->get(SN("pk")); b.apt = o->get(SN("pt")); b.pk = b.apk.ptrw(); b.pt = b.apt.ptrw();
		b.amo = o->get(SN("mo")); b.arx = o->get(SN("rx")); b.alu = o->get(SN("luck")); b.mo = b.amo.ptrw(); b.rx = b.arx.ptrw(); b.lu = b.alu.ptrw(); b.rocks = bool(o->get(SN("j_rocks"))); b.killp = o->get(SN("kill_p")); b.low = o->get(SN("lowered")); b.brace = o->get(SN("brace")); b.tip = o->get(SN("j_tip")); b.hold = o->get(SN("j_hold"));
		b.single = b.role >= 1 && b.role <= 5;
		b.has_foe = o->get(SN("j_has_foe")); b.fury = o->get(SN("j_fury")); if (b.has_foe) { b.fc = v2(o->get(SN("j_foe"))); b.ff = v2(o->get(SN("j_foe_face"))); b.fh = v2(o->get(SN("j_foe_half"))); b.foe_pike = o->get(SN("j_foe_pike")); b.foe_cav = o->get(SN("j_foe_cav")); }
		b.pos = o->get(SN("pos")); b.prev = o->get(SN("prev")); b.vel = o->get(SN("vel")); b.slots = o->get(SN("slots")); b.cd = o->get(SN("cd")); b.seeds = o->get(SN("seeds"));
		b.sang = o->get(SN("slot_ang")); b.sdep = o->get(SN("slot_dep")); b.buf = o->get(SN("buf")); b.uid = o->get(SN("uid")); b.duel = o->get(SN("duel")); b.hot = o->get(SN("hot"));
		b.p = (V *)b.pos.ptrw(); b.pv = (V *)b.prev.ptrw(); b.v = (V *)b.vel.ptrw(); b.sl = (const V *)b.slots.ptr(); b.sd = b.seeds.ptr(); b.sa = b.sang.ptr(); b.sz = b.sdep.ptr();
		b.bf = b.buf.ptrw(); b.u = b.uid.ptr();
		if (b.near_) { b.c_ = b.cd.ptrw(); b.du = b.duel.ptrw(); b.ho = b.hot.ptrw(); nb.push_back(&b); }
	}
	std::sort(nb.begin(), nb.end(), [](B *a, B *b) { return a->gid < b->gid; });
	// --- сітки сусідів ---
	static thread_local std::vector<int> head[2], fhead, next, fnext, where, gdu, gu; static thread_local std::vector<V> gp; static thread_local std::vector<float> gang, gcd; static thread_local std::vector<uint8_t> gpk, gmo; static thread_local std::vector<float> glu, ghd, gdp; static thread_local std::vector<V> gvl; static thread_local std::vector<uint8_t> gcav, gas;
	int m = 0;
	for (B *b : nb) { b->gbase = m; m += b->n; }
	if (m) {
		head[0].assign(200 * 200, -1); head[1].assign(200 * 200, -1); fhead.assign(400 * 400, -1); where.assign(uids, -1);
		next.resize(m); fnext.resize(m); gb.resize(m); gdu.resize(m); gu.resize(m); gp.resize(m); gang.resize(m); gcav.resize(m); gas.assign(m, 0); gcd.resize(m); gpk.resize(m); gmo.resize(m); glu.resize(m); ghd.resize(m); gdp.resize(m); gvl.resize(m);
		for (size_t g = 0; g < nb.size(); g++) {
			B &b = *nb[g]; float fa = std::atan2(b.fw.y, b.fw.x);
			for (int i = 0; i < b.n; i++) {
				int k = b.gbase + i; V p = b.p[i]; gp[k] = p; gb[k] = int(g); gcav[k] = b.role == 5; gang[k] = fa + b.sa[i]; gdu[k] = b.du[i]; gcd[k] = b.c_[i]; gpk[k] = b.pk[i]; gmo[k] = b.mo[i]; glu[k] = b.lu[i]; ghd[k] = b.st[i].a; gdp[k] = b.sz[i]; gvl[k] = b.v[i]; gu[k] = b.u[i]; where[b.u[i]] = k;
				float x = p.x + HALF, y = p.y + HALF;
				int e = cl(int(y / 3), 0, 199) * 200 + cl(int(x / 3), 0, 199); next[k] = head[b.side][e]; head[b.side][e] = k;
				int f = cl(int(y / 1.5f), 0, 399) * 400 + cl(int(x / 1.5f), 0, 399); fnext[k] = fhead[f]; fhead[f] = k;
			}
		}
	}
	// --- тиснява: лише частини, де справді тісно (battle_men._crowds) ---
	struct C { V p, v; uint8_t cav, rout; };
	static thread_local std::vector<C> cm; static thread_local std::vector<int> chead, cnext; cm.clear(); cnext.clear();
	for (B &b : bs) if (b.crowd) {
		b.cbase = int(cm.size());
		if (cm.empty()) chead.assign(400 * 400, -1);
		for (int i = 0; i < b.n; i++) {
			V p = b.p[i]; int k = int(cm.size()); cm.push_back({p, b.v[i], uint8_t(b.role == 5), uint8_t(b.routed || b.pk[i] == 10)});
			if (b.pk[i] == 7) { cnext.push_back(-1); continue; }      // лежачого переступають
			int f = cl(int((p.y + HALF) / 1.5f), 0, 399) * 400 + cl(int((p.x + HALF) / 1.5f), 0, 399); cnext.push_back(chead[f]); chead[f] = k;
		}
	}
	// Куди відсунутись від сусідів; хто біжить, ще й загодя бере вбік від того, хто на дорозі.
	auto elbow = [&](int me, V p, V u, float s) {
		const C &m0 = cm[me]; const float v = u.len(); const bool runs = v > 1.2f; const V n = runs ? u * (1 / v) : V{0, 0}, sd{-n.y, n.x}; V out{0, 0};
		int sx = cl(int((p.x + HALF) / 1.5f), 1, 398), sy = cl(int((p.y + HALF) / 1.5f), 1, 398);
		for (int yy = sy - 1; yy <= sy + 1; yy++) for (int xx = sx - 1; xx <= sx + 1; xx++) for (int j = chead[yy * 400 + xx]; j >= 0; j = cnext[j]) {
			if (j == me) continue;
			const C &o = cm[j]; V a = p - o.p; if (!m0.cav && !o.cav && (u - o.v).l2() < 16.f) a = a + (u - o.v) * 0.10f; float q = a.len(); const float r = m0.cav && o.cav ? 1.5f : (m0.cav || o.cav ? 1.2f : 0.78f);
			if (q < 0.03f) { float an = s * PI2 + float(me & 7); a = V{std::cos(an), std::sin(an)}; q = 1; out += a * 0.4f; continue; }
			if (q < r) out += a * ((r - q) / q * (o.rout && !m0.rout ? 1.7f : 1.f));      // утікачі пхаються дужче
			if (runs && q < 1.5f) { float ah = -a.dot(n); if (ah > 0.3f && (u - o.v).dot(n) > 0.8f) { float la = a.dot(sd); out += sd * ((la > 0.02f || (std::fabs(la) <= 0.02f && s < 0.5f) ? 1.f : -1.f) * 0.35f * (1.5f - q)); } }
		}
		float l = out.len(); return l > 0.9f ? out * (0.9f / l) : out;
	};
	// Дерева: стовбур обходять, а місце в строю, що припало на стовбур, — поруч із ним.
	auto trunk = [&](V p, float grow, V &off) {
		if (thead.empty()) return false;
		const float fx = (p.x + HALF) / 6, fy = (p.y + HALF) / 6; const int x0 = int(fx) + (fx - std::floor(fx) < 0.5f ? -1 : 0), y0 = int(fy) + (fy - std::floor(fy) < 0.5f ? -1 : 0);
		for (int yy = std::max(0, y0); yy <= std::min(99, y0 + 1); yy++) for (int xx = std::max(0, x0); xx <= std::min(99, x0 + 1); xx++) for (int t = thead[yy * 100 + xx]; t >= 0; t = tnext[t]) {
			const Tree &q = trees[t]; if (q.h < 5.5f && q.r > 1.f) continue;      // хати рахує around
			V d{p.x - q.x, p.y - q.y}; const float r = q.r + grow; float l2 = d.l2(); if (l2 >= r * r) continue;
			float l = std::sqrt(l2) + 0.001f; off = d * ((r - l) / l); return true;
		}
		return false;
	};
	auto past = [&](V p, V u, float s) { V o{0, 0}; if (u.l2() > 0.1f && trunk(p + u * 0.12f, 0.42f, o)) { float l = o.len(); V n = o * (1 / std::max(l, 0.001f)); float in = u.dot(n); if (in < 0) u += n * -in; float sd = -n.y * u.x + n.x * u.y; u += n * (l * 3.f) + V{-n.y, n.x} * ((std::fabs(sd) > 0.15f ? (sd > 0 ? 1.f : -1.f) : (s < 0.5f ? 1.f : -1.f)) * 0.9f); } return u; };
	// Стрій — не лінійка: на марші шеренга хвилюється й тягнеться, у тиску вигинається, а поштовх задніх котиться крізь ряди.
	auto bend = [](const B &b, V sl, float dep, float maxd) {
		float a = b.push_at(sl.x);
		if (b.wave > 0.01f) a += b.wave * (0.6f * std::sin(sl.x * 0.31f + b.wph) + 0.4f * std::sin(sl.x * 0.11f - b.wph * 0.6f + dep * 0.5f)) - dep * b.str;
		if (b.bow != 0) { float x = sl.x / std::max(1.f, b.hw); a += b.bow * (1 - x * x); }
		if (std::fabs(b.dent) > 0.05f) { float x = sl.x / std::max(1.f, b.hw) - b.dent_x; a += b.dent * std::exp(-x * x * 16.f); }      // строй рветься не всюди, а в одному місці
		if (b.heave_t < 3.f) { float t = b.heave_t - (b.heave_a > 0 ? maxd - dep : dep) * 0.055f; if (t > 0 && t < 0.8f) a += b.heave_a * std::sin(t / 0.8f * 3.14159f); }
		return a;
	};
	// Тиск крізь ряди: у кожній смузі задні напирають на передніх. Де за спиною більше люду й кращий лад, там лінія йде вперед,
	// де менше — подається. Середнє по частині — нуль: куди посувається вся частина, вирішує battle_combat.
	static thread_local std::vector<float> gprs; gprs.assign(m, 0);
	for (B *b : nb) if (b->role != 5) {
		float w[BINS] = {0}; for (int i = 0; i < b->n; i++) { int k = b->pk[i]; if (k != 7 && k != 9 && k != 10 && k != 11) w[b->bin(b->sl[i].x)] += 1.f; }
		const float q = (0.35f + 0.65f * b->order) * (1.f - 0.4f * clf(b->fear, 0, 1)) / b->bw;
		for (int i = 0; i < b->n; i++) { int c = b->bin(b->sl[i].x); gprs[b->gbase + i] = (w[c] + 0.5f * (w[std::max(0, c - 1)] + w[std::min(BINS - 1, c + 1)])) * 0.5f * q; }
	}
	for (B &b : bs) {
		float goal[BINS] = {0}, cnt[BINS] = {0}; bool any = false;
		if (b.press >= 0.3f && b.near_) continue;      // передих: лінія стоїть, як вигнулась
		if (b.near_ && b.role != 5 && !b.routed) for (int i = 0; i < b.n; i++) {
			if (b.sz[i] > 1.5f || b.pk[i] == 7 || b.pk[i] == 10) continue;
			V p = b.p[i]; int gx = cl(int((p.x + HALF) / 3), 1, 198), gy = cl(int((p.y + HALF) / 3), 1, 198), f = -1; float best = 30.f;
			for (int yy = gy - 1; yy <= gy + 1; yy++) for (int xx = gx - 1; xx <= gx + 1; xx++) for (int j = head[1 - b.side][yy * 200 + xx]; j >= 0; j = next[j]) { if (gcav[j] || (gp[j] - p).dot(b.fw) < 0) continue; float q = (gp[j] - p).l2(); if (q < best) { best = q; f = j; } }
			if (f < 0) continue;
			const float x = gprs[b.gbase + i], y = gprs[f]; int c = b.bin(b.sl[i].x); goal[c] += (x - y) / std::max(1.f, x + y); cnt[c] += 1; any = true;
		}
		float mean = 0, nn = 0; for (int c = 0; c < BINS; c++) if (cnt[c] > 0) { goal[c] /= cnt[c]; mean += goal[c]; nn += 1; }
		mean /= BINS;      // зчепились усією шириною — середнє знімаємо; вдарили в одне місце — там і подасться
		float g2[BINS]; for (int c = 0; c < BINS; c++) g2[c] = cnt[c] > 0 ? clf((goal[c] - mean) * 5.f, -2.6f, 2.6f) : 0.f;
		for (int c = 0; c < BINS; c++) {
			const float a = g2[std::max(0, c - 1)], z = g2[std::min(BINS - 1, c + 1)], want = any ? 0.25f * a + 0.5f * g2[c] + 0.25f * z : 0.f;
			const float lim = any ? 0.32f * DT : 0.12f * DT; b.rate[c] = any && std::fabs(want - b.bul[c]) < 0.3f ? 0.f : clf(want - b.bul[c], -lim, lim); b.bul[c] += b.rate[c]; b.rate[c] /= DT;
		}
	}
	const bool hilly = hrel > 0.8f;
	// Угору важче, вниз легше: кожен по своєму схилу, а не весь загін однаково.
	auto climb = [&](V p, V u) { if (!hilly) return 1.f; float l = u.len(); if (l < 0.4f) return 1.f; V a = p + u * (1.5f / l); return clf(1.f - (ground(a.x, a.y) - ground(p.x, p.y)) / 1.5f * 2.2f, 0.5f, 1.12f); };
	auto turn = [](V v, float r) { float c = std::cos(r), s = std::sin(r); return V{v.x * c - v.y * s, v.x * s + v.y * c}; };
	// Перебудова: куди цьому бійцеві зараз (у місцях строю). true — ще в дорозі.
	auto evolve = [&](B &b, int i, V p, V rt, V &at) {
		if (!b.ev) return false; float *e = b.ev + i * 6; if (e[0] < 0.5f) return false;
		b.ev_left++; V d = p - b.c, q{d.dot(rt), d.dot(b.fw)};
		if (e[0] > 4.5f) { e[1] -= DT; if (e[1] > 0) { at = V{e[4], e[5]}; return true; } e[0] = 4; }
		if (e[0] > 3.5f) {      // крізь чужий стрій: спершу стати навпроти проміжку, тоді вперед поміж рядами
			const float off = std::fabs(e[2] - q.x), left = e[3] - q.y; if (std::fabs(left) < 0.6f || left * (e[3] - e[5]) < 0) e[0] = 3; else { const float k = off > 0.22f ? 0.35f : 4.f; at = V{e[2], q.y + clf(left, -k, k)}; return true; }
		}
		if (e[0] < 1.5f) { e[1] -= DT; if (e[1] > 0) { at = V{e[4], e[5]}; return true; } e[0] = 2; }
		if (e[0] < 2.5f) { at = V{e[2], e[3]}; if ((at - q).l2() > 0.36f) return true; e[0] = 3; }
		at = b.sl[i]; if ((at - q).l2() < (b.drift.l2() > 1.f ? 0.7f : 0.2f)) { e[0] = 0; return false; }
		return true;
	};
	for (B &b : bs) {
		// стрій повзе поволі — люди не ковзають за ним, а час від часу ступають
		const bool creep = b.drift.l2() < 0.42f && !b.routed; const V dr = creep ? V{0, 0} : b.drift;
		V fw = b.fw, rt{-fw.y, fw.x}; float base = b.aim.l2() > 0 ? std::atan2(b.aim.y, b.aim.x) : std::atan2(fw.y, fw.x);
		float sum = 0; float *bf = b.bf; const float ay = b.side == 0 ? 1.f : -1.f, maxd = std::max(1.f, b.n ? b.sz[b.n - 1] : 1.f), going = b.drift.l2();
		if (!b.near_) {
			float dl2 = std::max(0.001f, b.dab.l2());
			for (int i = 0; i < b.n; i++, bf += STRIDE) {
				V p = b.p[i], u = b.v[i], q; float ang = base, mv = 0, s = b.sd[i];
				int k = b.pk[i]; if (k) { b.pt[i] -= DT; if (b.pt[i] <= 0 && k != 10) b.pk[i] = k = 0; }
				if (k == 7 || k == 11) { u *= 0.8f; q = p + u * DT; mv = pose(k, b.pt[i]); ang = b.st[i].a; }
				else if (b.routed && k != 10 && b.rout_e < std::min(5.f, (p - b.panic).len() / 9.f) + s * 0.9f) {       // паніка котиться від того місця, де найгірше
					u *= 0.7f; q = p + u * DT;
				} else if (b.routed || k == 10) {
					float r = (s - 0.5f) * 1.6f; V dir = turn(b.away, r); V w = dir * (b.speed * (0.7f + s * 0.6f)); u += (w - u) * 0.18f; if (b.crowd) u += elbow(b.cbase + i, p, u, s) * 1.4f; u = past(p, u, s); q = p + u * DT; mv = 1; ang = std::atan2(dir.y, dir.x);
					if (b.rocks) { u = around(p, u, true, s); q = p + u * DT; }
				} else {
					V sl = b.sl[i]; float ah = sl.y + b.ragged(sl.x, s) - (b.sz[i] > 0 ? b.fear * s * s * 1.8f : 0.f) + bend(b, sl, b.sz[i], maxd); V et; const bool evo = !b.loose && evolve(b, i, p, rt, et); const bool still = evo && (b.ev[i * 6] < 1.5f || b.ev[i * 6] > 4.5f); const float left = evo ? (b.c + rt * sl.x + fw * sl.y - p).len() : 0.f; if (evo) { sl = et; ah = et.y; }
					V at = (b.loose ? b.go : b.c) + rt * sl.x + fw * ah, tk; if (trunk(at, 0.45f, tk)) at += tk; V d = at - p; float l = d.len(); bool turned = false;
					// наказ іде від прапора: перші рушають одразу, задні — слідом
					float lag = std::min(1.6f, b.sz[i] * 0.07f + std::fabs(sl.x) * 0.025f + s * 0.3f); if (b.loose) lag = clf((b.hw + 1.f - sl.x * b.ldir.x - sl.y * b.ldir.y) * 0.11f, 0, 3) + s * 0.35f;      // рукав біжить низкою: ближчі до нового місця — першими
					bool wait = k == 9 || (b.loose ? b.loose_t < lag && l > 1.5f : evo ? false : going > 0.16f && b.march < lag);
					if (evo) { sum += std::min(left, 8.f); turned = !still && l > 0.6f; } else sum += std::min(l, 8.f) * (wait || b.loose || (going > 0.16f && b.march < lag + 1.5f) ? 0.3f : 1.f);
					if (b.lane == 1 && l > 1.7f) { d += rt * 0.6f; turned = l > 2.2f; }
					else if (b.lane == 2 && l > 5) { d += rt * ((sl.x >= 0 ? 1.f : -1.f) * (b.hw - std::fabs(sl.x) + 3) * clf((l - 4) / 5, 0, 1) * 1.6f); turned = true; }
					float lim = evo && !still ? std::max(b.ev_v, b.drift.len() + 1.6f) * (0.94f + 0.12f * s) : b.speed;
					if (b.ditch) { V r = p - b.da; float t = clf(r.dot(b.dab) / dl2, 0, 1); if ((r - b.dab * t).l2() < b.dw) lim *= 0.3f + s * 0.35f; }
					bool over = on_body(p); if (over) lim *= 0.75f; lim *= climb(p, u);
					V w = dr + d * 3.2f; if (b.loose && l > 1.5f) { lim = std::max(lim, 4.f) * (0.85f + 0.4f * s); w = b.gov + (detour(b.walls, p, p + d, s) - p) * 3.2f; } if (b.rocks && !segs.empty() && l > 1.5f) { V q2; if (via(p, at, s, q2)) { w = q2 * 3.2f; lim = std::max(lim, 1.5f); } } if (wait) w = {0, 0}; if (k == 6 || k == 13 || k == 15) w *= 0.3f; const bool hunt = k == 14; if (hunt) { if (l > 32.f) b.pk[i] = 0; else { V g = b.chase + V{std::cos(s * 40.f), std::sin(s * 40.f)} * (2.f + s * 5.f) - p; lim = std::max(lim, 4.6f) * (0.9f + 0.25f * s); w = g * 3.f; sum += 0.f; } } float wl = w.len(); if (wl > lim) w *= lim / wl;
					if (creep && !wait && !hunt && !(evo && !still) && (u.l2() < 0.12f ? l < (b.dress ? 0.1f : 0.32f + s * 0.4f) : l < (b.dress ? 0.06f : 0.1f))) w = {0, 0}; else if (creep && l < 0.5f && l > 0.01f && !wait && !hunt) w = d * (1.25f / l);      // став — стоїть, а не доповзає
					if (b.crowd && b.role < 6) { V e = elbow(b.cbase + i, p, u, s); w += e * 5.f; u += e * 0.5f; }
					u += soft((w - u) * (0.16f + s * 0.16f), 0.85f);
					if (l < 0.12f && u.l2() < 0.02f) u = {0, 0};
					float hdg = -99; if (b.role == 5) { hdg = base + b.sa[i]; u = rein(b.st[i], u, w, l, going, hdg, true); }
					if (b.rocks) u = around(p, u, going > 0.4f, s);
					u = past(p, u, s);
					q = p + u * DT; mv = k == 3 || k == 6 || k == 8 || (k == 13 && u.l2() < 4.f) || k == 15 || (k == 12 && u.l2() < 1.f) ? pose(k, b.pt[i]) : (u.l2() > 0.35f ? (hunt ? 14.f : (over ? 1.5f : 1.f)) : 0.f); ang = base + b.sa[i];
					if (hdg > -90) ang = hdg; else if ((turned || b.flee) && u.l2() > 0.5f) ang = std::atan2(u.y, u.x); else if (!b.back) ang = stride(b.st[i], u, ang, l, b.spin * b.sl[i].len() > 1.1f ? std::max(1.f, going) : going);      // стрій заходить плечем: хто йде назад, той повертається й іде
				}
				b.v[i] = u; b.pv[i] = p; b.p[i] = q;
				emit(bf, b.st[i], b.pp[i], p, q, ang, mv, b.sz[i], s, b.role == 5, b.routed || b.role == 5 || b.flee ? -9999.f : b.gait, b.rx[i]);
			}
			b.dev = sum / std::max(1, b.n); continue;
		}
		const bool cav = b.role == 5, pike = b.role == 0, single = b.single;
		const float reach = REACH[b.role] * b.reach_k, leash = LEASH[b.role], lim0 = b.speed * (b.in_ditch ? 0.45f : 1.f), rself = cav ? 1.7f : 0.8f;
		const std::vector<int> &eh = head[1 - b.side]; V tot{0, 0};
		for (int i = 0; i < b.n; i++, bf += STRIDE) {
			int me = b.gbase + i; V p = gp[me], u = b.v[i], sl = b.sl[i]; float s = b.sd[i], ah = sl.y + b.ragged(sl.x, s) + bend(b, sl, b.sz[i], maxd);
			V et; const bool evo = !b.loose && evolve(b, i, p, rt, et); if (evo) { sl = et; ah = et.y; }
			V d = (b.loose ? b.go : b.c) + rt * sl.x + fw * ah - p; float l = d.len(), ang = base + b.sa[i], act = 0; b.c_[i] -= DT;
			int k = b.pk[i]; if (k) { b.pt[i] -= DT; if (b.pt[i] <= 0 && k != 10) b.pk[i] = k = 0; }
			if (k == 7 || k == 9 || k == 10) {       // лежить, вагається або вже тікає
				if (k == 10) { float r = (s - 0.5f) * 1.6f; V dir = turn(b.away, r); u += (dir * (lim0 * (0.8f + s * 0.4f)) - u) * 0.18f; ang = std::atan2(dir.y, dir.x); } else { u *= 0.8f; const float fl = u.len(); if (fl > 13.f) u *= 13.f / fl; if (k == 7) ang = b.st[i].a; }      // збитий летить, та не через пів поля: удари кількох коней не складаються без межі
				b.c_[i] = std::max(b.c_[i], 0.6f);
				if (k == 7 && u.l2() > 5.f && ((tick + i) & 1) == 0) {      // збитий летить у своїх і валить із ніг наступного
					int sx = cl(int((p.x + HALF) / 1.5f), 1, 398), sy = cl(int((p.y + HALF) / 1.5f), 1, 398); bool met = false;
					for (int yy = sy - 1; yy <= sy + 1 && !met; yy++) for (int xx = sx - 1; xx <= sx + 1 && !met; xx++) for (int j = fhead[yy * 400 + xx]; j >= 0; j = fnext[j]) {
						if (j == me || gcav[j] || gpk[j] == 7 || gpk[j] == 11) continue;
						V a = gp[j] - p; if (a.l2() > 0.95f || a.dot(u) <= 0) continue;
						b.shove_who.push_back(j); b.shove_v.push_back(Vector2(u.x * 0.5f, u.y * 0.5f)); u *= 0.55f; met = true; break;
					}
				}
				b.du[i] = -1; V q = p + u * DT; if (k != 10) { sum += std::min(l, 4.f) * 0.3f; tot += q; } else tot += p + d; b.v[i] = u; b.pv[i] = p; b.p[i] = q;
				emit(bf, b.st[i], b.pp[i], p, q, ang, k == 7 ? pose(7, b.pt[i]) : (k == 10 ? 1.f : 0.f), b.sz[i], s, cav, -9999.f, b.rx[i]); continue;
			}
			if (k == 11) {       // поранений, на коліні: чекає, чи доб'ють, чи встигне підвестись
				u *= 0.7f; int j = b.du[i] >= 0 ? where[b.du[i]] : -1; if (j >= 0 && gdu[j] == b.u[i]) { V to = gp[j] - p; ang = std::atan2(to.y, to.x); } else b.du[i] = -1;
				V q = p + u * DT; sum += std::min(l, 4.f) * 0.3f; tot += q; b.v[i] = u; b.pv[i] = p; b.p[i] = q; b.c_[i] = std::max(b.c_[i], 0.6f);
				emit(bf, b.st[i], b.pp[i], p, q, ang, pose(11, b.pt[i]), b.sz[i], s, cav, -9999.f, b.rx[i]); continue;
			}
			float show = b.rx[i]; bool shy = false;
			// хто ще мчить, той не спиняється за наказом: кожен кінь несе свій розгін, доки не розтратить його об людей
			const float v0 = u.len(); const V head = v0 > 3.f ? u * (1.f / v0) : fw;
			// удар несе вершника вперед, та не далі, ніж на вісімнадцять метрів від своїх: інакше проскочить усю баталію
			const bool alone = cav && d.dot(head) < -18.f, charging = !alone && (b.charge || (cav && b.fury && k != 8 && v0 > 6.f && b.ho[i]));
			// натиск і передих: лінія відходить на крок не вся разом, а хвилею
			bool lull = !cav && !charging && b.press > 0.1f + 0.4f * (1 + std::sin(sl.x * 0.3f + b.gid * 1.7f)) + s * 0.1f;
			int e = -1; float el = 36; bool paired = false, turning = false;
			if (b.du[i] >= 0) {
				int j = where[b.du[i]];
				if (j >= 0 && gdu[j] == b.u[i] && (p - gp[j]).l2() < 49 && !charging) { e = j; el = (p - gp[j]).l2(); paired = true; } else b.du[i] = -1;
			}
			if (paired && el > (reach + 0.35f) * (reach + 0.35f) && rf() < 0.03f) { b.du[i] = -1; paired = false; e = -1; el = 36; }      // не пробився до супротивника — шукає іншого
			if (paired) b.ho[i] = 1;
			else if (b.ho[i] == 1 || ((i + tick) & 3) == 0) {
				float best = single ? 74.f : 40.f; const float hx = std::cos(b.st[i].a), hy = std::sin(b.st[i].a); int gx = cl(int((p.x + HALF) / 3), 1, 198), gy = cl(int((p.y + HALF) / 3), 1, 198);
				for (int yy = gy - 1; yy <= gy + 1; yy++) for (int xx = gx - 1; xx <= gx + 1; xx++) for (int j = eh[yy * 200 + xx]; j >= 0; j = next[j]) {
					float q2 = (p - gp[j]).l2(), sc = (!single || gdu[j] < 0) ? q2 : q2 + 30; if (gb[j] == b.aim_gid) sc -= 14;
					if (q2 > 2.5f && b.rocks && !segs.empty() && cross(p, gp[j])) continue;      // через мур не б'ються
					V to = gp[j] - p; sc -= (to.x * hx + to.y * hy) / std::sqrt(q2 + 0.01f) * (pike ? 9.f : (cav ? 14.f : 5.f));      // розвертатись до іншого — лише коли той справді ближче
					if (q2 < 36 && sc < best) { best = sc; el = q2; e = j; }
				}
				b.ho[i] = e >= 0;
			}
			// наказано вийти з бою: завертають геть і не шукають нового двобою — рубають лише його
			if (b.quit && !charging) { if (b.du[i] >= 0) b.du[i] = -1; b.ho[i] = 0; e = -1; paired = false; }
			if (evo) { sum += std::min((b.c + rt * b.sl[i].x + fw * b.sl[i].y - p).len(), 8.f) - std::min(l, 8.f); if (e >= 0) { d = {0, 0}; l = 0; } }      // застали на ходу: б'ється там, де стоїть
			// людина гальмує заздалегідь: рахує не від місця, де стоїть, а від того, де опиниться за чверть секунди
			if (!cav && !b.loose && !charging) d = d - (u - dr) * AHEAD;
			V w = dr + d * 3.2f; if (b.loose && l > 1.5f) w = b.gov + (detour(b.walls, p, p + d, s) - p) * 3.2f; if (b.rocks && !segs.empty() && l > 1.5f) { V q2; if (via(p, p + d, s, q2)) w = q2 * 3.2f; } float grip = 0.2f + s * 0.22f;
			if (e < 0) b.c_[i] = std::max(b.c_[i], WIND);      // без ворога зброя не занесена: перший удар теж починається із замаху
			if (e >= 0) {
				V to = gp[e] - p; el = std::sqrt(el); V dir = to * (1 / std::max(el, 0.01f)); B &vb = *nb[gb[e]]; int vr = vb.role; float va = gang[e], facing = -(dir.x * std::cos(va) + dir.y * std::sin(va)), sp = u.len();
				ang = std::atan2(dir.y, dir.x);
				// п'ятиметрову піку в тісному ряду не розвернеш: дістане лише того, хто перед вістрям
				bool aside = false;
				if (pike && vr == 5) { float home = base + b.sa[i], off = std::remainder(ang - home, PI2); aside = std::fabs(off) > 0.5f || el < 1.8f || b.sz[i] > 3.5f || std::fabs(dir.x * gvl[e].y - dir.y * gvl[e].x) > 2.5f; ang = home + clf(off, -0.4f, 0.4f); }
				const float ek = cav || charging ? el : el - (u - gvl[e]).dot(dir) * AHEAD;      // відстань, якою вона зараз стане
				if (paired) lull = false;                                    // двобій передиху лінії не чекає
				const float arm = std::min(reach, REACH[vr]) * 0.86f, hit = paired ? reach + 0.25f : reach;
				if (el > hit && b.c_[i] < WIND) b.c_[i] = WIND;       // замах — лише коли дістає
				bool busy = false; int aid = 0;
				if (single && !paired && vb.single && !charging) { if (gdu[e] >= 0) { busy = true; if (gas[e] < 2 && el < 4.5f) aid = ++gas[e]; } else if (el < (rf() < 0.1f ? 4.5f : 2.6f)) { b.ask_me.push_back(me); b.ask_he.push_back(e); } }
				const bool extra = busy && cav && vr == 5;      // у кінній сутичці рубає кожен, хто дістає, — та ворог, зайнятий іншим, такий удар здебільшого відбиває
				if (cav && k == 8) {}                                          // дибки: ні вперед, ні рубати
				else if (cav && sp > 4 && el < 2.1f && u.dot(dir) > 0) {
					if (vr == 4 && facing > 0.3f && vb.order > 0.35f + rf() * 0.3f && rf() < 0.35f) {
						b.pk[i] = 8; b.pt[i] = DUR[8];
						if (rf() < 0.22f) { b.hit_who.push_back(-1 - i); b.hit_v.push_back(Vector3(u.x, 2.5f, u.y) * 0.5f); }
						u = u * -0.12f;
					} else if (b.c_[i] <= 0) {
						b.c_[i] = 0.12f; b.lu[i] = rf();
						if (rf() < TRAMPLE[vr] * b.mass * (gpk[e] == 10 ? 1.5f : 1.f)) { b.hit_who.push_back(e); V fl = soft(u * (0.40f + 0.20f * b.mass), 9.f); b.hit_v.push_back(Vector3(fl.x, rr(1.2f, 1.2f + sp * 0.32f), fl.y)); }
						else { V sh = u * 0.9f + V{-dir.y, dir.x} * rr(-5, 5); b.shove_who.push_back(e); b.shove_v.push_back(Vector2(sh.x, sh.y)); }
						// удар іде крізь ряди: ближчих валить, дальші задкують, задні підпирають
						if (vr != 5 && sp > 5) {
							V n = u * (1 / sp); int hx = cl(int((gp[e].x + HALF) / 3), 1, 198), hy = cl(int((gp[e].y + HALF) / 3), 1, 198);
							for (int yy = hy - 1; yy <= hy + 1; yy++) for (int xx = hx - 1; xx <= hx + 1; xx++) for (int j = eh[yy * 200 + xx]; j >= 0; j = next[j]) {
								if (j == e || gcav[j] || gpk[j] == 7 || gpk[j] == 11) continue;
								V a = gp[j] - p; float al = a.dot(n), la = n.x * a.y - n.y * a.x; if (al < 0.4f || al > 4.4f || std::fabs(la) > 0.75f + al * 0.12f) continue;
								if (al > 1.7f && (gpk[j] == 6 || gpk[j] == 12)) continue;
								V f = n * ((al < 1.7f ? 3.3f : (al < 3.0f ? 2.3f : 0.7f)) * (0.55f + 0.5f * b.mass)) + V{-n.y, n.x} * (la > 0 ? 0.8f : -0.8f) * (al < 3.0f ? 1.f : 0.f);
								b.shove_who.push_back(j); b.shove_v.push_back(Vector2(f.x, f.y)); gpk[j] = al < 1.7f && b.mass > 0.7f ? 7 : (al < 3.0f ? 6 : 12);
							}
						}
						u *= vr == 5 ? 0.45f : clf(0.62f + 0.17f * b.mass, 0.6f, 0.86f);
					}
				} else if (el <= hit) {
					if (b.c_[i] < WIND && b.c_[i] >= WIND - DT * 1.01f) {       // замахується: який це буде удар і чи влучить — вирішено вже зараз
						b.lu[i] = rf() * (aside || extra ? 10.f : aid ? 4.f : (pike && vr == 5 ? 1.6f : 1.f)); float r = rf(); b.mo[i] = paired && gpk[e] == 11 ? 4 : (r < 0.34f ? 0 : (r < 0.62f ? 1 : (r < 0.84f ? 2 : 3)));
					}
					// Двоє, що обступили чужий двобій, теж рубають. Раніше жереб «бити чи ні» кидали щотика замаху, і до удару майже не доходило.
					// Та зайнятий іншим відбиває їх частіше, ніж свого супротивника; третій і далі чекають.
					if (b.c_[i] <= WIND && ((busy && !extra && !aid) || (aside && el > 1.8f) || (lull && rf() < 0.9f))) b.c_[i] = rr(0.8f, 1.6f);
					else if (b.c_[i] <= 0) { b.c_[i] = rr(0.6f, 1.3f); b.pk[i] = pike ? 4 : 3; b.pt[i] = DUR[3]; k = b.pk[i]; b.strikes.push_back(e); b.strikes.push_back(facing > 0.25f ? 0 : (facing < -0.45f ? 2 : 1)); b.strikes.push_back(paired); b.strikes.push_back(i); }
					if (!charging) w = dr + d * (l < leash ? 1.6f : 3.2f);
				}
				if (el < reach + 0.8f) {
					float cc = b.c_[i];
					if ((k >= 3 && k <= 6) || k == 12 || k == 15 || k == 16) { act = pose(k, b.pt[i]); if (k <= 4) show = b.mo[i]; }
					else if ((!busy || aid) && cc > 0 && cc < WIND && el <= hit) act = (pike ? 4.f : 3.f) + (WIND - cc) / WIND * 0.58f, show = b.mo[i];
					else if (paired && gcd[e] > 0 && gcd[e] < 0.3f && el <= REACH[vr]) act = 5.f + (0.3f - gcd[e]) / 0.3f * 0.5f, show = gmo[e] + (glu[e] < vb.killp ? 8.f : 0.f), b.rx[i] = uint8_t(show);      // бачить замах — підставляє зброю
					else act = pike ? 4.f : 2.f;
				}
				if (k == 8 || k == 16) act = pose(k, b.pt[i]);
				// коня на стіну вістрів не заженеш: вершники крутяться перед нею, поки не відведуть
				if (cav && !charging && k != 8 && k != 16 && el < 4.5f && !(vr == 0 && vb.low > 0.55f && facing > 0.4f)) {
					// кінь — теж зброя: напирає грудьми, крутиться довкола, збиває копитами
					const float per = 4.2f + s * 2.4f, ph = std::fmod(tick * DT + b.u[i] * 0.773f, per);
					if (ph < 1.3f) {
						w = dir * (el > 1.2f ? 3.2f : 1.6f);
						if (el < 1.75f && ((tick + i) % 5) == 0) { V sh = dir * ((vr == 5 ? 0.7f : rr(1.1f, 2.2f)) * b.mass); b.shove_who.push_back(e); b.shove_v.push_back(Vector2(sh.x, sh.y)); }
						if (vr != 5 && el < 2.0f && k == 0 && facing > -0.3f && rf() < 0.010f) { b.pk[i] = 8; b.pt[i] = DUR[8]; V sh = dir * 3.6f; b.shove_who.push_back(e); b.shove_v.push_back(Vector2(sh.x, sh.y)); }
					} else if (ph < 2.7f) { const float sg = (b.u[i] & 1) ? 1.f : -1.f; w = V{-dir.y, dir.x} * (2.1f * sg) + dir * ((el - 1.6f) * 1.6f); turning = el > 2.4f; }      // впритул обступає кроком, лицем до ворога; боком розвертається, лише коли є куди від'їхати
					if (vr != 5 && (gpk[e] == 7 || gpk[e] == 11) && el < 1.2f && sp > 0.8f && rf() < 0.05f) { b.hit_who.push_back(e); b.hit_v.push_back(Vector3(u.x * 0.3f, 0.2f, u.y * 0.3f)); }      // топче лежачого
				}
				if (cav && !charging && vr == 0 && vb.low > 0.55f && facing > 0.4f && sp < 5 && el < vb.tip + 1.2f) { w = dir * ((el - vb.tip - 1.2f) * 1.6f); if (el > 1.8f) act = 0; }
				else if (lull && vr != 5) { w = dir * ((ek - (paired ? arm + 1.3f : reach + 1.1f)) * 1.5f) + d * (paired ? 0.08f : 0.4f); float q = w.len(); if (q > 1.8f) w *= 1.8f / q; }
				else if (paired) { int pr = std::min(b.u[i], b.du[i]); float turn = (pr & 1) == 0 ? 0.55f : -0.55f, gapv = ek - arm;
					if (std::sin(tick * 0.03f + pr * 1.7f) < 0.80f || b.c_[i] < WIND + 0.1f) turn = 0;      // придивляються, тоді крок убік
					if (std::fabs(gapv) < 0.14f) gapv = 0;
					w = dir * (gapv > 0.3f ? std::min(2.6f, gapv * 4.5f) : gapv * 2.6f) + V{-dir.y, dir.x} * turn + d * 0.08f; }
				else if (aid) {      // двоє допомагають: заходять тому, хто вже б'ється, з боків, решта чекає нагоди
					const float sg = std::cos(va) * -dir.y + std::sin(va) * dir.x >= 0 ? 1.f : -1.f, wa = va + sg * (aid == 1 ? 1.35f : 2.1f), rr0 = std::min(reach, 1.7f) * 0.86f;
					V g = gp[e] + V{std::cos(wa), std::sin(wa)} * rr0 - p; float gl = g.len(); w = dr + g * (std::min(2.6f, gl * 2.4f) / std::max(gl, 0.05f));
				}
				else if (busy && el < 5) w = dr + dir * ((ek - 2.6f) * 1.5f);
				else if (charging) { w = (head * 0.8f + dir * 0.45f) * std::max(lim0, v0); grip *= 0.5f; }
				else if (cav) { if (el > reach * 0.8f && l < leash) w = dr + dir * std::min(lim0 * 0.7f, (el - reach * 0.7f) * 2.6f); }
				else if (el > reach * (u.dot(dir) > 0.3f ? 0.74f : 0.94f) && l < leash) w = dr + dir * (std::min(lim0 * 0.7f, std::max(0.f, ek - reach * 0.66f) * 2.6f) * clf((leash - l) * 1.3f, 0, 1));      // що далі від свого місця, то неохочіше
				else if (el > reach * 0.5f && l < leash) w = dr;      // дістає — стоїть і б'є: місце в ряду назад не тягне, доки не занадто далеко
				else if (!cav && l >= leash) w = dr + d * (std::min(3.2f, 1.f + (l - leash) * 1.6f));      // забіг задалеко — вертається, та не ривком
				int sx = cl(int((p.x + HALF) / 1.5f), 1, 398), sy = cl(int((p.y + HALF) / 1.5f), 1, 398); V push{0, 0};
				for (int yy = sy - 1; yy <= sy + 1; yy++) for (int xx = sx - 1; xx <= sx + 1; xx++) for (int j = fhead[yy * 400 + xx]; j >= 0; j = fnext[j]) {
					if (j == me) continue;
					V a = p - gp[j]; if (!cav && !charging && !gcav[j]) a = a + (u - gvl[j]) * 0.12f; float r = rself;      // розминаються загодя: розходяться — вже не пхаються
					if (cav && k == 0 && nb[gb[j]]->side != b.side && !gcav[j] && a.x * std::cos(b.st[i].a) + a.y * std::sin(b.st[i].a) > 0.7f && a.l2() < 3.4f && rf() < 0.012f) {      // хто зайшов ззаду, дістає копитами
						b.pk[i] = k = 16; b.pt[i] = DUR[16]; float q = a.len() + 0.01f;
						if (rf() < 0.3f) { b.hit_who.push_back(j); b.hit_v.push_back(Vector3(a.x / q * -4.f, 1.6f, a.y / q * -4.f)); } else { b.shove_who.push_back(j); b.shove_v.push_back(Vector2(a.x / q * -4.f, a.y / q * -4.f)); }
					} if (gcav[j]) r = cav ? 1.7f : 1.35f; else if (cav) r = 1.2f; else if (paired && j != e) r = el > hit ? 0.75f : 1.15f;
					float a2 = a.l2(); if (a2 < r * r) { a2 = std::sqrt(a2) + 0.001f; push += a * ((r - a2) / a2 * (cav && !gcav[j] ? 0.35f : (gcav[j] ? 2.f : 1.f))); }
				}
				if (cav) { u += push * 1.1f; w += push * 7.f; }
				else {
					// тиснява: розступаються плавно, а не від кожного дотику смикаються
					const float pl = push.len(); if (pl > 0.6f) u += push * 0.35f;      // дотик — лише відступає, штовхає тільки справжня тиснява
					w += push * 4.f; shy = true;
					// бій — це стояти, ступити й знову стати, а не совгатись. Рушив — доробляє крок, став — стоїть, доки справді не треба
					if (!charging) {
						const V rel = w - dr; const float ul2 = u.l2(), wl2 = w.l2();
						// Рушає не будь-якої миті: у кожного свій такт, коли він зважується на крок. Хіба що справді тягне чи пхають — тоді одразу.
						const bool may = ((tick + b.u[i] * 7) & 15) < 4 || wl2 > 4.f || pl > 0.4f;
						if (creep) { if (ul2 < 0.12f ? !may || wl2 < (paired ? 0.16f : 1.0f) : wl2 < 0.10f) { w = {0, 0}; grip = 0.34f; } }
						else if (rel.l2() < 0.8f) w = dr;
						// назад — лише коли справді треба: півкроку туди-сюди ніхто не тупцює
						const float hx = std::cos(b.st[i].a), hy = std::sin(b.st[i].a), uf = u.x * hx + u.y * hy, wf = w.x * hx + w.y * hy;
						if (uf * wf < 0 && (std::fabs(wf) < 1.1f || (!may && !paired))) { w.x -= hx * wf; w.y -= hy * wf; }
						// спиною не бігають: назад — кроком, хіба що пхають
						const float wb = w.x * hx + w.y * hy; if (wb < -1.2f && pl < 0.4f) { w.x -= hx * (wb + 1.2f); w.y -= hy * (wb + 1.2f); }
						grip *= 0.6f;
					}
				}
			} else if (charging) { w = head * lim0; grip *= 0.5f; }
			else if (cav && !alone && b.fury && v0 > 6.f && (b.fc - p).dot(head) > 0) { w = head * std::max(lim0, v0); grip *= 0.5f; }      // ще мчить на ворога: рано завертати
			else if (b.has_foe && cav && !b.routed) {
				// проскочив повз чи стоїть скраю — не чекає, а завертає до найближчого краю ворожого строю
				V fr{-b.ff.y, b.ff.x}, r = p - b.fc; float gx = clf(r.dot(fr), -b.fh.x, b.fh.x), gy = clf(r.dot(b.ff), -b.fh.y, b.fh.y);
				const float own = b.u[i] * 0.618034f - std::floor(b.u[i] * 0.618034f);      // у кожного своє місце вздовж краю: інакше всі їдуть в одну точку й стають низкою
				if (b.foe_pike && r.dot(b.ff) > b.fh.y * 0.4f) { gx = (r.dot(fr) >= 0 ? 1.f : -1.f) * (b.fh.x + 1.f); gy = b.fh.y * (0.35f - 1.35f * own); }      // не на вістря: об'їжджає збоку
				else if (std::fabs(r.dot(fr)) > b.fh.x && std::fabs(r.dot(b.ff)) > b.fh.y) { if (b.u[i] & 1) gy *= 1.f - 1.6f * own; else gx *= 1.f - 1.6f * own; }
				V g = b.fc + fr * gx + b.ff * gy - p; float gl = g.len();
				if (gl < 60.f && gl > 0.5f) { w = g * (std::min(lim0 * 0.6f, 1.5f + gl * 1.2f) / gl); ang = std::atan2(g.y, g.x); l = std::max(l, 1.f); }
				else if (gl <= 0.5f && !b.foe_pike) { w = V{std::cos(b.st[i].a), std::sin(b.st[i].a)} * 2.6f; ang = b.st[i].a; }      // посеред ворогів, а поряд нікого: їде далі, куди їхав, а не вертає до місця в строю
			}
			else if (creep && !cav) { const bool behind = d.dot(fw) < 0;      // подався вперед із поштовхом — там і лишається, а не відскакує
				if (u.l2() < 0.12f ? l < (behind ? 0.8f : 0.32f) + s * 0.4f : l < 0.1f) w = {0, 0}; else if (l < 0.5f) w = d * (1.25f / std::max(l, 0.01f)); }
			// розгін скінчився посеред живого строю пік: стояти там — смерть. Вершник пробивається до найближчого краю й рубає вже звідти
			if (cav && !charging && k != 8 && b.has_foe && b.foe_pike && v0 < 6.f && !(e >= 0 && nb[gb[e]]->order < 0.3f)) {
				V fr{-b.ff.y, b.ff.x}, r = p - b.fc; const V own = b.mean - b.fc;
				const float x = r.dot(fr), y = r.dot(b.ff), ex = b.fh.x - std::fabs(x), ey = b.fh.y - std::fabs(y), in = std::min(ex, ey);
				// до своїх, а не навиліт крізь чужий стрій
				const float ex2 = ex + (x * own.dot(fr) < 0 ? 6.f : 0.f), ey2 = ey + (y * own.dot(b.ff) < 0 ? 6.f : 0.f);
				if (in > 0.2f && std::min(ex2, ey2) < 6.f) { V n = ex2 < ey2 ? fr * (x >= 0 ? 1.f : -1.f) : b.ff * (y >= 0 ? 1.f : -1.f); w = w * 0.25f + n * (2.6f + std::min(in, 4.f)); grip = std::max(grip, 0.3f); turning = true; ang = std::atan2(n.y, n.x); }
			}
			// налетів на вістря: рахуємо кожну піку, повз яку кінь перетинає лінію вістрів саме в цю мить
			if (cav && u.l2() > 9.f && b.pk[i] != 8) {
				int hx = cl(int((p.x + HALF) / 3), 2, 197), hy = cl(int((p.y + HALF) / 3), 2, 197); bool stop = false;
				for (int yy = hy - 2; yy <= hy + 2 && !stop; yy++) for (int xx = hx - 2; xx <= hx + 2 && !stop; xx++) for (int j = eh[yy * 200 + xx]; j >= 0; j = next[j]) {
					const B &q = *nb[gb[j]]; if (q.role != 0 || q.low < 0.55f || gdp[j] > 3.5f || gpk[j] == 7 || gpk[j] == 9 || gpk[j] == 10 || gpk[j] == 11) continue;
					V f{std::cos(ghd[j]), std::sin(ghd[j])}, a = p - gp[j]; float vin = -u.dot(f); if (vin < 3.f) continue;
					float L = q.tip * (1.f - 0.2f * q.brace), al = a.dot(f); if (al > L || al + vin * DT <= L) continue;
					if (std::fabs(f.x * a.y - f.y * a.x) > 0.55f) continue;
					float hold = q.hold * (0.40f + 0.45f * q.brace) * (0.35f + 0.65f * q.order) * clf(vin / 7.f, 0.6f, 1.15f);
					if (rf() > hold) { u *= 0.88f; if (rf() < 0.5f) { gpk[j] = 6; b.shove_who.push_back(j); b.shove_v.push_back(Vector2(u.x * 0.22f, u.y * 0.22f)); } continue; }      // відбило вбік чи тріснула
					stop = true; b.pk[i] = 8; b.pt[i] = DUR[8];
					if (rf() < (0.34f + 0.26f * q.brace) * clf(vin / 8.f, 0.5f, 1.2f)) { b.hit_who.push_back(-1 - i); b.hit_v.push_back(Vector3(u.x, 2.5f, u.y) * 0.5f); }
					u = u * -0.10f; w = {0, 0}; break;
				}
			}
			if (!cav && e >= 0 && !charging && std::fabs(std::remainder(ang - b.st[i].a, PI2)) < 0.24f) ang = b.st[i].a;      // за кожним рухом ворога всім тілом не крутиться
			// тиск задніх: не ковзання, а крок уперед чи назад, і що дужче тиснуть, то частіше
			if (!cav && !charging && k != 7 && b.sz[i] < 6.5f) { const float rt0 = b.rate[b.bin(sl.x)]; if (std::fabs(rt0) > 0.03f && rf() < std::fabs(rt0) * DT / 0.45f) u += fw * (rt0 > 0 ? 1.9f : -1.9f); }
			float wl = w.len(); { const float lm = lim0 * climb(p, u); if (wl > lm) w *= lm / wl; }
			if (b.crowd && e < 0 && !charging) { V k2 = elbow(b.cbase + i, p, u, s); w += k2 * 5.f; u += k2 * 0.5f; }
			u += soft((w - u) * grip, charging ? 1.6f : (cav ? 0.8f : (shy ? 0.32f : 0.75f)));
			// Кінь — не дзиґа: стоячи, не доводить морду за кожним рухом ворога. Рушає повертатись, коли той справді збоку, і вже тоді довертає до кінця.
			if (cav && b.pk[i] == 16) u *= 0.6f; else if (cav && b.pk[i] != 8) { float hdg = ang; V u2 = rein(b.st[i], u, w, l, going, hdg, e < 0 && !b.fury); if (e < 0 || turning) ang = hdg; if (!charging) u = (e >= 0 ? gcav[e] : !b.has_foe || b.foe_cav) ? u + soft(u2 - u, BRAKE) : u2; } float ul = u.len(); if (ul > (cav ? 24.f : 16.f)) u *= (cav ? 24.f : 16.f) / ul; else if (ul < 0.09f) { u = {0, 0}; ul = 0; }
			if (cav && !charging && b.pk[i] != 8 && ul < 2.5f && std::fabs(std::remainder(ang - b.st[i].a, PI2)) < (std::fabs(b.st[i].v) > 0.012f ? 0.10f : 0.40f)) ang = b.st[i].a;
			// Кінь у коня не в'їде: свої розминаються завжди, чужі — щойно минув перший удар (у ньому лави справді проходять одна крізь одну).
			if (cav && !b.routed) {
				int sx = cl(int((p.x + HALF) / 1.5f), 1, 398), sy = cl(int((p.y + HALF) / 1.5f), 1, 398);
				for (int yy = sy - 1; yy <= sy + 1; yy++) for (int xx = sx - 1; xx <= sx + 1; xx++) for (int j = fhead[yy * 400 + xx]; j >= 0; j = fnext[j]) {
					if (j == me || !gcav[j] || gpk[j] == 7 || gpk[j] == 11) continue;
					const bool own = nb[gb[j]]->side == b.side; if (!own && (charging || b.fury)) continue;
					V a = p - gp[j]; const float al = a.len(), r = own ? 1.35f : 1.2f; if (al > r) continue;
					if (al < 0.05f) { const float an = s * PI2; u += V{std::cos(an), std::sin(an)} * 0.8f; continue; }
					const V n = a * (1.f / al); const float in = -(u - gvl[j]).dot(n); if (in > 0) u += n * (in * 0.5f);
					u += n * ((r - al) * 1.6f);
				}
			}
			if (b.rocks) u = around(p, u, going > 0.4f, s);
			u = past(p, u, s);
			// ворог іще не дістає, а ноги несуть убік: іде лицем туди, куди йде, а розвернеться, коли зійдуться
			if (!cav && !charging && e >= 0 && (!pike || !b.back) && el > (paired ? reach + 1.4f : 3.0f) && u.l2() > 1.7f) ang = std::atan2(u.y, u.x);
			if (!cav && e < 0 && !b.back) ang = stride(b.st[i], u, ang, l, b.spin * b.sl[i].len() > 1.1f ? std::max(1.f, going) : going);
			V q = p + u * DT; sum += (pike ? std::min(l, 8.f) : std::min(l, 4.f) * 0.5f) * (lull ? 0.4f : 1.f); tot += q; b.v[i] = u; b.pv[i] = p; b.p[i] = q;
			emit(bf, b.st[i], b.pp[i], p, q, ang, act >= 5 || ul <= (act > 0 ? 2.6f : 0.6f) ? act : 1.f, b.sz[i], s, cav, -9999.f, show);
		}
		b.dev = sum / std::max(1, b.n); b.mean = tot * (1.f / std::max(1, b.n));
	}
	// --- пари поєдинків ---
	for (B *b : nb) for (size_t a = 0; a < b->ask_me.size(); a++) {
		int me = b->ask_me[a], he = b->ask_he[a]; if (gdu[me] >= 0 || gdu[he] >= 0) continue;
		B *v = nb[gb[he]]; gdu[me] = gu[he]; gdu[he] = gu[me]; b->du[me - b->gbase] = gu[he]; v->du[he - v->gbase] = gu[me];
	}
}

void BattleNative::settle() {
	if (!mid) return;
	std::vector<B> &bs = mid->bs; std::vector<B *> &nb = mid->nb; std::vector<int> &gb = mid->gb;
	for (B &b : bs) {
		Object *o = b.o; o->set(SN("st"), b.ast); o->set(SN("pp"), b.app); o->set(SN("pk"), b.apk); o->set(SN("pt"), b.apt); o->set(SN("mo"), b.amo); o->set(SN("rx"), b.arx); o->set(SN("luck"), b.alu); o->set(SN("pos"), b.pos); o->set(SN("bulge"), b.abul); o->set(SN("prev"), b.prev); o->set(SN("vel"), b.vel); o->set(SN("buf"), b.buf); o->set(SN("dev"), b.dev); if (b.ev) { o->set(SN("ev"), b.aev); o->set(SN("ev_left"), b.ev_left); }
		if (!b.near_) continue;
		o->set(SN("cd"), b.cd); o->set(SN("duel"), b.duel); o->set(SN("hot"), b.hot); o->set(SN("mean"), Vector2(b.mean.x, b.mean.y)); o->set(SN("gbase"), b.gbase);
		// удар: [чия частина, номер у ній, бік, чи в парі]
		PackedInt32Array st, hw, sw; PackedVector3Array hv; PackedVector2Array sv;
		st.resize(b.strikes.size() / 4 * 5); int *s = st.ptrw();
		for (size_t k = 0; k < b.strikes.size(); k += 4) { int e = b.strikes[k]; *s++ = gb[e]; *s++ = e - nb[gb[e]]->gbase; *s++ = b.strikes[k + 1]; *s++ = b.strikes[k + 2]; *s++ = b.strikes[k + 3]; }
		for (size_t k = 0; k < b.hit_who.size(); k++) { int e = b.hit_who[k]; hw.push_back(e < 0 ? -1 : gb[e]); hw.push_back(e < 0 ? -1 - e : e - nb[gb[e]]->gbase); hv.push_back(b.hit_v[k]); }
		for (size_t k = 0; k < b.shove_who.size(); k++) { int e = b.shove_who[k]; sw.push_back(gb[e]); sw.push_back(e - nb[gb[e]]->gbase); sv.push_back(b.shove_v[k]); }
		o->set(SN("strikes"), st); o->set(SN("hit_who"), hw); o->set(SN("hit_v"), hv); o->set(SN("shove_who"), sw); o->set(SN("shove_v"), sv);
	}
	delete mid; mid = nullptr;
}

// ---------- Кулі ----------
// Розкласти бійців частини за віддаллю до камери: lim — межі смуг. Повертає [скільки в кожній смузі, буфер кожної смуги…, буфер усіх, крім останньої].
// Межа в кожного своя, трохи ближче чи далі, тож перехід розсипаний, а не лінією.
Array BattleNative::bands(const PackedFloat32Array &buf, int n, const Vector3 &eye, const PackedFloat32Array &lim) const {
	const int k = int(lim.size()) + 1; const float *s = buf.ptr(); n = std::min(n, int(buf.size()) / STRIDE); std::vector<std::vector<int>> who(k);
	for (int i = 0; i < n; i++) {
		const float *b = s + i * STRIDE; const float dx = b[3] - eye.x, dy = ground(b[3], b[11]) + 1.f - eye.y, dz = b[11] - eye.z, f = b[15] * 61.7f, d = std::sqrt(dx * dx + dy * dy + dz * dz) * (0.94f + 0.12f * (f - std::floor(f)));
		int c = 0; while (c < k - 1 && d > lim[c]) c++; who[c].push_back(i);
	}
	Array out; PackedInt32Array cnt; cnt.resize(k); for (int c = 0; c < k; c++) cnt.set(c, int(who[c].size())); out.push_back(cnt);
	auto pour = [&](int a, int z) { int q = 0; for (int c = a; c < z; c++) q += int(who[c].size()); if (q == 0) return PackedFloat32Array(); if (q == n) return buf; PackedFloat32Array o;      // усі в одній смузі — копіювати нема чого
		 o.resize(buf.size()); float *w = o.ptrw(); size_t at = 0; for (int c = a; c < z; c++) for (int i : who[c]) { std::memcpy(w + at, s + i * STRIDE, sizeof(float) * STRIDE); at += STRIDE; } std::memset(w + at, 0, (size_t(buf.size()) - at) * sizeof(float)); return o; };
	for (int c = 0; c < k; c++) out.push_back(pour(c, c + 1));
	out.push_back(pour(0, k - 1)); return out;
}
// Кому на яке місце, щоб разом пройти найменше (угорський метод). Найкоротші дороги не перетинаються.
PackedInt32Array BattleNative::assign(const PackedVector2Array &men, const PackedVector2Array &slots) const {
	const int n = int(std::min(men.size(), slots.size())); PackedInt32Array out; out.resize(n); const Vector2 *a = men.ptr(), *b = slots.ptr();
	std::vector<float> u(n + 1, 0.f), v(n + 1, 0.f); std::vector<int> p(n + 1, 0), way(n + 1, 0);
	for (int i = 1; i <= n; i++) {
		p[0] = i; int j0 = 0; std::vector<float> mv(n + 1, 1e18f); std::vector<char> used(n + 1, 0);
		do {
			used[j0] = 1; const int i0 = p[j0]; int j1 = 0; float delta = 1e18f;
			for (int j = 1; j <= n; j++) if (!used[j]) { const float dx = a[i0 - 1].x - b[j - 1].x, dy = a[i0 - 1].y - b[j - 1].y, c = std::sqrt(dx * dx + dy * dy) - u[i0] - v[j]; if (c < mv[j]) { mv[j] = c; way[j] = j0; } if (mv[j] < delta) { delta = mv[j]; j1 = j; } }
			for (int j = 0; j <= n; j++) if (used[j]) { u[p[j]] += delta; v[j] -= delta; } else mv[j] -= delta;
			j0 = j1;
		} while (p[j0] != 0);
		do { const int j1 = way[j0]; p[j0] = p[j1]; j0 = j1; } while (j0);
	}
	int *w = out.ptrw(); for (int j = 1; j <= n; j++) w[p[j] - 1] = j - 1; return out;
}
// Хто з бійців частини найближче до точки й на ногах: номер або −1.
int BattleNative::nearest(const PackedVector2Array &pos, const PackedByteArray &pk, int n, const Vector2 &p, float r) const {
	const Vector2 *q = pos.ptr(); const uint8_t *k = pk.ptr(); n = std::min(n, int(std::min(pos.size(), pk.size()))); float best = r * r; int out = -1;
	for (int i = 0; i < n; i++) { if (k[i] == 7) continue; const float x = q[i].x - p.x, y = q[i].y - p.y, d = x * x + y * y; if (d < best) { best = d; out = i; } }
	return out;
}
void BattleNative::set_heights(const PackedFloat32Array &h, int n, float size) { hts.assign(h.ptr(), h.ptr() + h.size()); hn = n; hsize = size; float lo = 1e9f, hi = -1e9f; for (float v : hts) { lo = std::min(lo, v); hi = std::max(hi, v); } hrel = hts.empty() ? 0.f : hi - lo; }
float BattleNative::ground(float x, float y) const {
	if (hn < 2) return 0;
	float u = clf((x + hsize) / (2 * hsize) * (hn - 1), 0, hn - 1.001f), v = clf((y + hsize) / (2 * hsize) * (hn - 1), 0, hn - 1.001f); int i = int(u), j = int(v); u -= i; v -= j;
	const float *a = &hts[j * hn + i]; return (a[0] * (1 - u) + a[1] * u) * (1 - v) + (a[hn] * (1 - u) + a[hn + 1] * u) * v;
}
void BattleNative::set_trees(const PackedFloat32Array &t) {
	trees.clear(); thead.assign(100 * 100, -1); tnext.clear();
	for (int i = 0; i + 3 < t.size(); i += 4) { Tree q{t[i], t[i + 1], t[i + 2], t[i + 3]}; int c = cl(int((q.y + HALF) / 6), 0, 99) * 100 + cl(int((q.x + HALF) / 6), 0, 99); tnext.push_back(thead[c]); thead[c] = int(trees.size()); trees.push_back(q); }
}
void BattleNative::set_walls(const PackedFloat32Array &w, const PackedFloat32Array &g) {
	segs.clear(); gates.clear();
	for (int i = 0; i + 3 < w.size(); i += 4) segs.push_back({w[i], w[i + 1], w[i + 2], w[i + 3]});
	for (int i = 0; i + 4 < g.size(); i += 5) gates.push_back({g[i], g[i + 1], g[i + 2], g[i + 3], g[i + 4]});
}
void BattleNative::set_rocks(const PackedFloat32Array &t) { rocks.clear(); for (int i = 0; i + 2 < t.size(); i += 3) rocks.push_back({t[i], t[i + 1], t[i + 2]}); }
// снаряд: x, y(вгору), z, швидкість ×3, радіус, сила, формація, сторона, рід (0 куля, 1 ядро, 2 картеч), частина
void BattleNative::fire(const PackedFloat32Array &s) {
	for (int i = 0; i + 11 < s.size(); i += 12) { const float *a = s.ptr() + i; Shot q{a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], 0, int(a[8]), int(a[11]), int(a[10]), int(ru()), uint8_t(a[9]), 0, 0}; shots.push_back(q); }
}
PackedFloat32Array BattleNative::fly_all(const Array &blocks, float dt) {
	PackedFloat32Array out; if (shots.empty()) return out;
	men.clear(); mhead.assign(300 * 300, -1); mnext.clear();
	for (int bi = 0; bi < blocks.size(); bi++) {
		Object *o = blocks[bi]; PackedVector2Array ps = o->get(SN("pos")); int n = o->get(SN("n")), side = o->get(SN("j_side")), role = o->get(SN("j_role")); const Vector2 *p = ps.ptr();
		for (int i = 0; i < n; i++) { int c = cl(int((p[i].y + HALF) / 2), 0, 299) * 300 + cl(int((p[i].x + HALF) / 2), 0, 299); mnext.push_back(mhead[c]); mhead[c] = int(men.size()); men.push_back({p[i].x, p[i].y, bi, i, uint8_t(side), uint8_t(role == 5)}); }
	}
	fly(dt, out); return out;
}
// Кожен снаряд іде відрізками по 0,6 м: земля, дерева, люди. Хто на шляху — той і отримав, свій чи чужий.
void BattleNative::fly(float dt, PackedFloat32Array &out) {
	static thread_local std::vector<int> cand; std::vector<uint8_t> dead(men.size(), 0);
	for (Shot &s : shots) {
		float left = dt; s.age += dt; if (s.age > 6) { s.dead = 1; continue; }
		while (left > 0 && !s.dead) {
			float sp = std::sqrt(s.vx * s.vx + s.vy * s.vy + s.vz * s.vz); if (sp < 6) { s.dead = 1; break; }
			float h = std::min(left, 0.6f / sp); left -= h;
			float drag = 1 - (s.kind == 1 ? 0.0009f : 0.0042f) * sp * h; s.vx *= drag; s.vy = s.vy * drag - 9.8f * h; s.vz *= drag;
			s.x += s.vx * h; s.y += s.vy * h; s.z += s.vz * h;
			if (std::fabs(s.x) > 440 || std::fabs(s.z) > 440) { s.dead = 1; break; }
			float g = ground(s.x, s.z);
			if (s.y < g) {
				float ev[9] = {-1, 0, float(s.by), float(s.kind), s.x, g, s.z, sp, 0}; for (float q : ev) out.push_back(q);
				if (s.kind != 1 || s.bounced > 6 || sp < 25) { s.dead = 1; break; }
				// ядро рикошетить і котиться далі, гублячи силу
				float e = 1.5f, nx = -(ground(s.x + e, s.z) - g) / e, nz = -(ground(s.x, s.z + e) - g) / e, nl = 1 / std::sqrt(nx * nx + nz * nz + 1); nx *= nl; nz *= nl;
				float vn = s.vx * nx + s.vy * nl + s.vz * nz; s.vx -= 1.45f * vn * nx; s.vy -= 1.45f * vn * nl; s.vz -= 1.45f * vn * nz; s.vx *= 0.86f; s.vz *= 0.86f; s.y = g + 0.05f; s.bounced++;
				continue;
			}
			float up = s.y - g; if (up > 9) continue;
			if (!trees.empty()) {
				int cx = cl(int((s.x + HALF) / 6), 0, 99), cy = cl(int((s.z + HALF) / 6), 0, 99);
				for (int yy = std::max(0, cy - 1); yy <= std::min(99, cy + 1) && !s.dead; yy++) for (int xx = std::max(0, cx - 1); xx <= std::min(99, cx + 1); xx++) for (int t = thead[yy * 100 + xx]; t >= 0; t = tnext[t]) {
					const Tree &q = trees[t]; float dx = q.x - s.x, dz = q.y - s.z, r = q.r + s.r; if (up < q.h && dx * dx + dz * dz < r * r) { if (s.kind == 1) { s.vx *= 0.35f; s.vz *= 0.35f; s.vy *= 0.35f; s.age += 0.5f; } else s.dead = 1; float ev[9] = {-2, 0, float(s.by), float(s.kind), s.x, s.y, s.z, sp, 0}; for (float k : ev) out.push_back(k); break; }
				}
				if (s.dead) break;
			}
			if (up > 2.6f) continue;
			int cx = cl(int((s.x + HALF) / 2), 0, 299), cy = cl(int((s.z + HALF) / 2), 0, 299);
			for (int yy = std::max(0, cy - 1); yy <= std::min(299, cy + 1) && !s.dead; yy++) for (int xx = std::max(0, cx - 1); xx <= std::min(299, cx + 1) && !s.dead; xx++) for (int k = mhead[yy * 300 + xx]; k >= 0; k = mnext[k]) {
				if (dead[k]) continue; const Man &q = men[k];
				if (q.side == s.side && (s.age < 0.06f || q.blk == s.blk)) continue;            // над плечима свого ряду
				float dx = q.x - s.x, dz = q.y - s.z, r = (q.cav ? 0.62f : 0.27f) + s.r; if (up > (q.cav ? 2.5f : 1.72f) || dx * dx + dz * dz > r * r) continue;
				// куля втрачає силу з відстанню; латник чи товстий камзол може вберегти
				bool kill = s.kind == 1 ? rf() < s.power : rf() < s.power * clf(sp / 160.f, 0.25f, 1.f);
				float ev[9] = {float(q.blk), float(q.idx), float(s.by), float(s.kind), s.vx, s.vy, s.vz, sp, kill ? 1.f : 0.f}; for (float a : ev) out.push_back(a);
				if (kill) dead[k] = 1;
				if (s.kind != 1) { s.dead = 1; break; }
				s.vx *= 0.955f; s.vy *= 0.955f; s.vz *= 0.955f; if (!kill) s.age += 0.02f;
			}
		}
	}
	shots.erase(std::remove_if(shots.begin(), shots.end(), [](const Shot &s) { return s.dead; }), shots.end());
}
// ---------- Повтор бою ----------
// Кадр: на бійця 20 байтів — місце, два попередні кроки, кут, дія, хода, стійка, хто він.
#pragma pack(push, 1)
struct Rec { uint16_t x, y; int8_t ax, ay, bx, by; uint16_t ang; int8_t da; uint8_t act, how, gait; int8_t dg; uint8_t g1, g0, dep; uint16_t seed; };
#pragma pack(pop)
static_assert(sizeof(Rec) == 20, "кадр повтору");
static inline uint8_t lean8(float v) { return uint8_t(cl(int(std::lround(un_w(v) * 15.f)), 0, 15) * 16 + cl(int(std::lround(un_lean(v) * 7.f)) + 8, 0, 15)); }
static inline float un_lean8(uint8_t v) { return to_guard((v >> 4) / 15.f, ((v & 15) - 8) / 7.f, 0); }
static inline int8_t q8(float v) { return int8_t(cl(int(std::lround(v)), -127, 127)); }
PackedByteArray BattleNative::pack(const Array &blocks) {
	std::vector<Rec> out;
	for (int k = 0; k < blocks.size(); k++) {
		Object *o = blocks[k]; int n = o->get(SN("n")); PackedFloat32Array bf = o->get(SN("buf")); const float *p = bf.ptr();
		for (int i = 0; i < n; i++, p += STRIDE) {
			Rec r; float a = std::remainder(p[12], PI2); if (a < 0) a += PI2; float g = std::fmod(p[6], PI2); if (g < 0) g += PI2;
			r.x = uint16_t(clf((p[3] + 340.f) * 96.f, 0, 65535)); r.y = uint16_t(clf((p[11] + 340.f) * 96.f, 0, 65535));
			r.ax = q8((p[3] - p[0]) * 125.f); r.ay = q8((p[11] - p[8]) * 125.f); r.bx = q8((p[0] - p[1]) * 125.f); r.by = q8((p[8] - p[9]) * 125.f);
			r.ang = uint16_t(a / PI2 * 65535.f); r.da = q8(std::remainder(p[12] - p[4], PI2) * 200.f);
			float act = p[13], f = std::floor(act + 0.004f); r.act = uint8_t(cl(int(f), 0, 15) * 16 + cl(int((act - f) * 16.f + 0.01f), 0, 15));
			r.how = uint8_t(int(p[5] + 0.1f) & 15); r.gait = uint8_t(g / PI2 * 255.f); r.dg = q8(un_step(p[7]) * 100.f); r.g1 = lean8(p[2]); r.g0 = lean8(p[10]);
			r.dep = uint8_t(clf(p[14] * 4.f, 0, 255)); r.seed = uint16_t(clf(p[15], 0, 1) * 65535.f); out.push_back(r);
		}
	}
	PackedByteArray b; b.resize(out.size() * sizeof(Rec)); if (!out.empty()) memcpy(b.ptrw(), out.data(), out.size() * sizeof(Rec)); return b;
}
// half: показати тик, якого не записували, — він захований у наступному кадрі як «попереднє місце».
void BattleNative::unpack(const Array &blocks, const PackedInt32Array &counts, const PackedByteArray &data, bool half) {
	const Rec *r = (const Rec *)data.ptr(); size_t left = data.size() / sizeof(Rec);
	static const float RATE[16] = {0, 0, 0, .083f, .083f, .1f, .1f, .026f, .045f, 0, 0, .033f, .0625f, 0, 0, 0};
	for (int k = 0; k < blocks.size() && k < counts.size(); k++) {
		Object *o = blocks[k]; int n = counts[k]; PackedFloat32Array bf = o->get(SN("buf")); PackedVector2Array ps = o->get(SN("pos")), pv = o->get(SN("prev"));
		if (n > ps.size()) n = ps.size(); if (size_t(n) > left) n = int(left); left -= n;
		const bool cav = String(o->get(SN("role"))) == String("cav"); float *p = bf.ptrw(); Vector2 *q = ps.ptrw(), *w = pv.ptrw();
		for (int i = 0; i < n; i++, r++, p += STRIDE) {
			V c{r->x / 96.f - 340.f, r->y / 96.f - 340.f}, b{c.x - r->ax / 125.f, c.y - r->ay / 125.f}, a{b.x - r->bx / 125.f, b.y - r->by / 125.f};
			float ang = r->ang / 65535.f * PI2, da = r->da / 200.f, g = r->gait / 255.f * PI2, dg = r->dg / 100.f, g1 = un_lean8(r->g1), g0 = un_lean8(r->g0); int ka = r->act >> 4; float fr = (r->act & 15) / 16.f;
			if (half) { V z{a.x - (b.x - a.x), a.y - (b.y - a.y)}; c = b; b = a; a = z; ang -= da; g -= dg; g1 = g0; fr = std::max(0.f, fr - RATE[ka]); }
			{ const float r0 = un_roll(p[2]), rl = r0 + clf((bank(da, (c - b).len() * 20.f, cav) - r0) * 0.35f, -0.05f, 0.05f); g1 += 512.f * std::round(rl * 100.f); g0 += 512.f * std::round(r0 * 100.f); }
			p[0] = b.x; p[1] = a.x; p[2] = g1; p[3] = c.x; p[4] = ang - da; p[5] = r->how; p[6] = g; p[7] = to_step(dg, cav ? (c - b).len() * 2.5f : std::min(1.f, (c - b).len() * 20.f), cav ? (b - a).len() * 2.5f : std::min(1.f, (b - a).len() * 20.f)); p[8] = b.y; p[9] = a.y; p[10] = g0; p[11] = c.y; p[12] = ang; p[13] = ka + fr; p[14] = r->dep / 4.f; p[15] = r->seed / 65535.f;
			q[i] = Vector2(c.x, c.y); w[i] = Vector2(b.x, b.y);
		}
		o->set(SN("n"), n); o->set(SN("buf"), bf); o->set(SN("pos"), ps); o->set(SN("prev"), pv);
	}
}
PackedFloat32Array BattleNative::shots_buffer() const {
	PackedFloat32Array o; o.resize(shots.size() * 7); float *p = o.ptrw();
	for (const Shot &s : shots) { *p++ = s.x; *p++ = s.y; *p++ = s.z; *p++ = s.vx; *p++ = s.vy; *p++ = s.vz; *p++ = float(s.kind); }
	return o;
}
void BattleNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("seed", "s"), &BattleNative::seed);
	ClassDB::bind_method(D_METHOD("bands", "buf", "n", "eye", "lim"), &BattleNative::bands);
	ClassDB::bind_method(D_METHOD("assign", "men", "slots"), &BattleNative::assign);
	ClassDB::bind_method(D_METHOD("nearest", "pos", "pk", "n", "p", "r"), &BattleNative::nearest);
	ClassDB::bind_method(D_METHOD("set_heights", "h", "n", "size"), &BattleNative::set_heights);
	ClassDB::bind_method(D_METHOD("set_trees", "t"), &BattleNative::set_trees);
	ClassDB::bind_method(D_METHOD("set_rocks", "t"), &BattleNative::set_rocks);
	ClassDB::bind_method(D_METHOD("set_walls", "w", "g"), &BattleNative::set_walls);
	ClassDB::bind_method(D_METHOD("step", "blocks", "near_blocks", "tick", "uids", "bodies"), &BattleNative::step);
	ClassDB::bind_method(D_METHOD("think", "blocks", "near_blocks", "tick", "uids", "bodies"), &BattleNative::think);
	ClassDB::bind_method(D_METHOD("settle"), &BattleNative::settle);
	ClassDB::bind_method(D_METHOD("fire", "s"), &BattleNative::fire);
	ClassDB::bind_method(D_METHOD("fly_all", "blocks", "dt"), &BattleNative::fly_all);
	ClassDB::bind_method(D_METHOD("pack", "blocks"), &BattleNative::pack);
	ClassDB::bind_method(D_METHOD("unpack", "blocks", "counts", "data", "half"), &BattleNative::unpack);
	ClassDB::bind_method(D_METHOD("shots_buffer"), &BattleNative::shots_buffer);
	ClassDB::bind_method(D_METHOD("shots_alive"), &BattleNative::shots_alive);
}

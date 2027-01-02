class_name WarFort
extends WarSystem
## Мури (ключ поля "walls"). Мур — ламана по зовнішньому лицю; за ним земляний насип, на ньому стоять оборонці, перед ним рів.
##   {"pts": [[x, y], …], "side": 1, "h": 6, "w": 9, "moat": [ширина, глибина], "gaps": [{"at": [x, y], "w": 16, "hp": 0}, …]}
## fills: [[x, y, радіус]] — де насип суцільний (бастіон); towers: [[x, y, 1 — надбрамна]].
## side — чия це фортеця: усередину — туди, де її край поля. gaps — слабкі місця: hp 0 — пролом уже є, більше — стільки ядер ще витримає.
## Крізь мур не ходять, не б'ються й не бачать; лише в проломи. Насип — справжня висота поля, тож кулі й ядра б'ють у нього самі.
## "mine": {"x", "y", "r", "side", "men": 90} — порох під бастіоном: вибухає, коли на ньому стільки ворогів.

const RAMP := 11.0         # м: полога спина насипу
const LIP := 0.5            # м від лиця: звідси насип уже на всю висоту
const RUBBLE := 1.5         # м: висота завалу в проломі
const TALUS := 9.0         # м: наскільки камінь висипався в рів

var on := false
var walls: Array = []           # {pts, in: [нормаль усередину для кожного відрізка], h, w, moat, gaps, box, side}
var _was := {}                  # номер загону → де був минулого тику
var mine := {}
var blown := false


## Прочитати поле. Кличе sketch: до висот.
func build() -> void:
	walls = []
	_was = {}
	blown = false
	mine = war.spec.get("mine", {})
	for q: Dictionary in war.spec.get("walls", []):
		var w := {"h": float(q.get("h", 6.0)), "w": float(q.get("w", 9.0)), "side": int(q.get("side", 1)), "moat": q.get("moat", [9.0, 2.4]), "pts": PackedVector2Array(), "gaps": [], "towers": q.get("towers", []), "fills": q.get("fills", []).map(func(f): return Vector3(f[0], f[1], f[2]))}
		for p in q["pts"]:
			w["pts"].append(Vector2(p[0], p[1]))
		var pts: PackedVector2Array = w["pts"]
		var back := Vector2(0, 1.0 if w["side"] == 0 else -1.0)
		var s := 1.0 if (pts[-1] - pts[0]).orthogonal().dot(back) >= 0.0 else -1.0
		w["in"] = PackedVector2Array()
		var box := Rect2(pts[0], Vector2.ZERO)
		for i in pts.size() - 1:
			w["in"].append((pts[i + 1] - pts[i]).normalized().orthogonal() * s)
			box = box.expand(pts[i + 1])
		w["box"] = box.grow(float(w["w"]) + RAMP + float(w["moat"][0]) + 6.0)
		for g: Dictionary in q.get("gaps", []):
			w["gaps"].append({"p": Vector2(g["at"][0], g["at"][1]), "w": float(g.get("w", 16.0)), "hp": float(g.get("hp", 0.0)), "hp0": maxf(1.0, float(g.get("hp", 0.0))), "name": str(g.get("name", "мур"))})
		walls.append(w)
	on = not walls.is_empty()


## Найближча точка лиця муру: [відстань зі знаком (усередину плюс), сама точка, напрям усередину].
func face_at(w: Dictionary, p: Vector2) -> Array:
	var pts: PackedVector2Array = w["pts"]
	var best := INF
	var at := Vector2.ZERO
	var n := Vector2.ZERO
	var s := 1.0
	for i in pts.size() - 1:
		var ab := pts[i + 1] - pts[i]
		var t := clampf((p - pts[i]).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var c := pts[i] + ab * t
		var d := p.distance_to(c)
		var side: float = (p - c).dot(w["in"][i])
		# на розі ближчих відрізків два: знак бере той, до якого точка стоїть рівніше
		if d < best - 0.001 or d < best + 0.001 and absf(side) > absf((p - at).dot(n)):
			best = d
			at = c
			n = w["in"][i]
			s = signf(side) if side != 0.0 else 1.0
	return [best * s, at, n]


## Наскільки тут пролом: 0 — цілий мур, 1 — суцільний завал.
func open_at(w: Dictionary, at: Vector2) -> float:
	var k := 0.0
	for g in w["gaps"]:
		if g["hp"] <= 0.0:
			k = maxf(k, 1.0 - smoothstep(g["w"] * 0.5 - 1.0, g["w"] * 0.5 + 2.0, at.distance_to(g["p"])))
	return k


## Скільки мур і рів додають до висоти поля.
func height(p: Vector2) -> float:
	var z := 0.0
	for w in walls:
		if not (w["box"] as Rect2).has_point(p):
			continue
		var f := face_at(w, p)
		var d: float = f[0]
		var k := open_at(w, f[1])
		var h: float = w["h"]
		if d >= 0.0:
			var back := 1.0 - clampf((d - float(w["w"])) / RAMP, 0.0, 1.0)
			for q: Vector3 in w["fills"]:      # бастіон засипаний землею весь, а не лише попід муром
				back = maxf(back, 1.0 - clampf((p.distance_to(Vector2(q.x, q.y)) - q.z) / RAMP, 0.0, 1.0))
			var full: float = h * smoothstep(0.0, LIP, d) * back
			# у проломі насип просів: горбом, через який перелазять
			var low: float = RUBBLE * (1.0 - clampf((d - 3.0) / (float(w["w"]) + RAMP - 3.0), 0.0, 1.0))
			z += lerpf(full, low, k)
		else:
			var mw := float(w["moat"][0])
			var md := float(w["moat"][1])
			var q := -d
			var dry := -md * smoothstep(0.0, 1.2, q) * (1.0 - smoothstep(mw - 2.5, mw, q))
			z += lerpf(dry, maxf(dry * 0.25, 0.0) + RUBBLE * (1.0 - clampf(q / TALUS, 0.0, 1.0)), k)
	if blown:            # вирва від міни
		var c := p.distance_to(Vector2(mine["x"], mine["y"])) / float(mine.get("r", 15.0))
		if c < 1.3:
			z += -z * 0.55 * (1.0 - smoothstep(0.15, 1.0, c)) + 0.9 * exp(-pow((c - 1.0) * 5.0, 2.0))
	return z


## Показ: на скільки притопити грубий рельєф, щоб він не стирчав крізь докладну смугу насипу (view/battle_fort.gd).
func drown(p: Vector2) -> float:
	for w in walls:
		if (w["box"] as Rect2).has_point(p):
			var d: float = face_at(w, p)[0]
			if d > -float(w["moat"][0]) - 0.5 and d < float(w["w"]) + RAMP:
				return height(p) + float(w["moat"][1]) + 1.0
	return 0.0


## Чи стоїть мур між двома точками. Пролом не заважає.
func between(a: Vector2, b: Vector2) -> bool:
	for w in walls:
		var pts: PackedVector2Array = w["pts"]
		for i in pts.size() - 1:
			var x = Geometry2D.segment_intersects_segment(a, b, pts[i], pts[i + 1])
			if x != null and not _in_gap(w, x):
				return true
	return false


func _in_gap(w: Dictionary, p: Vector2) -> bool:
	for g in w["gaps"]:
		if g["hp"] <= 0.0 and p.distance_to(g["p"]) < g["w"] * 0.5:
			return true
	return false


## Чи ця точка всередині фортеці (за лицем муру).
func inside(p: Vector2) -> bool:
	for w in walls:
		if (w["box"] as Rect2).grow(400.0).has_point(p) and face_at(w, p)[0] > 0.0:
			return true
	return false


## Чи ця сторона боронить мури.
func ours(side: int) -> bool:
	return walls.any(func(w): return w["side"] == side)


func open_gaps() -> Array:
	var out: Array = []
	for w in walls:
		for g in w["gaps"]:
			if g["hp"] <= 0.0:
				out.append([w, g])
	return out


## Мури для модуля на C++: відрізки без проломів і самі проломи.
func give() -> void:
	var s := PackedFloat32Array()
	var g := PackedFloat32Array()
	for w in walls:
		var pts: PackedVector2Array = w["pts"]
		for i in pts.size() - 1:
			var ab := pts[i + 1] - pts[i]
			var l := ab.length()
			var u := ab / l
			var cuts: Array = []
			for q in w["gaps"]:
				var t: float = (q["p"] - pts[i]).dot(u)
				var off: float = absf((q["p"] - pts[i]).cross(u))
				if q["hp"] <= 0.0 and off < 4.0 and t > -q["w"] * 0.5 and t < l + q["w"] * 0.5:
					cuts.append([maxf(0.0, t - q["w"] * 0.5), minf(l, t + q["w"] * 0.5)])
					if t >= 0.0 and t <= l:
						g.append_array([q["p"].x, q["p"].y, u.x, u.y, q["w"] * 0.5])
			cuts.sort_custom(func(x, y): return x[0] < y[0])
			var from := 0.0
			for c in cuts + [[l, l]]:
				if c[0] - from > 0.3:
					var a := pts[i] + u * from
					var b := pts[i] + u * float(c[0])
					s.append_array([a.x, a.y, b.x, b.y])
				from = maxf(from, c[1])
	war.nat.set_walls(s, g)


# ---------- Хід бою ----------

func step() -> void:
	if not on:
		return
	# центр загону теж не проходить крізь мур, хоч би хто його штовхав
	for f in war.forms:
		if f.gone:
			continue
		var p = _was.get(f.id)
		if p != null and (p as Vector2).distance_to(f.c) < 40.0 and not f.routed and between(p, f.c):
			f.c = p
			f.pace = 0.0
			f.route_t = -1.0
		_was[f.id] = f.c
	if war.ticks % 10 == 0:
		_mine()


## Ядро влучило в землю в точці p: чи не в слабке місце муру.
func hit(p: Vector2, by, light: bool) -> void:
	for w in walls:
		for g in w["gaps"]:
			if g["hp"] > 0.0 and p.distance_to(g["p"]) < g["w"] * 0.5 + 5.0:
				g["hp"] -= 0.35 if light else 1.0
				war.events.append({"k": "chip", "p": p})
				if g["hp"] <= 0.0:
					_fall(w, g, by)
				return


func _fall(w: Dictionary, g: Dictionary, by) -> void:
	g["hp"] = 0.0
	# хто стояв на тому місці, той полетів униз
	for f in war.forms:
		if f.gone or f.side != w["side"]:
			continue
		for b in f.blocks:
			for i in range(b.n - 1, -1, -1):
				if b.pos[i].distance_to(g["p"]) < g["w"] * 0.5 + 2.0 and Dice.r.randf() < 0.6:
					war.combat._kill(b, i, "cannon", 0.4, by, Vector3(Dice.r.randf_range(-3, 3), 3.0, Dice.r.randf_range(-3, 3)))
		if f.active() and f.c.distance_to(g["p"]) < 90.0:
			f.unnerve(9.0, "breached")
	_relief()
	war.route._rworks = -1
	war.route.warm_routes()
	for f in war.forms:
		f.route_t = -1.0
	war.say(-1, "%s: обвалився, пролом відкрито!" % (str(g["name"])[0].to_upper() + str(g["name"]).substr(1)))
	war.events.append({"k": "breach", "p": g["p"], "w": g["w"], "side": 1 - int(w["side"])})
	war.add_smoke(g["p"], 1.3)


## Перерахувати висоти лише довкола проломів: усе поле — надто довго посеред бою.
func _relief() -> void:
	war._hg = war._hg.duplicate()
	var n: int = war.HGRID
	for w in walls:
		for g in w["gaps"] + ([{"p": Vector2(mine["x"], mine["y"]), "w": float(mine.get("r", 15.0)) * 2.0, "hp": 0.0}] if blown else []):
			if g["hp"] > 0.0:
				continue
			var r: float = g["w"] * 0.5 + float(w["w"]) + RAMP + 4.0
			var a: Vector2 = (((g["p"] - Vector2(r, r)) + Vector2(war.HALF, war.HALF)) / (war.HALF * 2.0) * (n - 1.0)).floor()
			var z: Vector2 = (((g["p"] + Vector2(r, r)) + Vector2(war.HALF, war.HALF)) / (war.HALF * 2.0) * (n - 1.0)).ceil()
			for j in range(maxi(0, int(a.y)), mini(n, int(z.y) + 1)):
				for i in range(maxi(0, int(a.x)), mini(n, int(z.x) + 1)):
					war._hg[j * n + i] = war.height_exact(Vector2(i, j) / (n - 1.0) * war.HALF * 2.0 - Vector2(war.HALF, war.HALF))
	war.nat.set_heights(war._hg, n, war.HALF)
	give()


## Порох під бастіоном: підпалюють, коли ворог уже на ньому.
func _mine() -> void:
	if blown or mine.is_empty():
		return
	var at := Vector2(mine["x"], mine["y"])
	var r := float(mine.get("r", 15.0))
	var owner := int(mine.get("side", 1))
	var n := 0
	for f in war.forms:
		if f.side == owner or f.gone:
			continue
		for b in f.blocks:
			if b.n > 0 and b.c.distance_to(at) < r + b.hw + b.hd:
				for i in b.n:
					if b.pos[i].distance_to(at) < r:
						n += 1
	if n < int(mine.get("men", 90)):
		return
	blown = true
	_relief()
	for f in war.forms:
		if f.gone:
			continue
		for b in f.blocks:
			for i in range(b.n - 1, -1, -1):
				var d: float = b.pos[i].distance_to(at)
				if d < r * 1.25 and Dice.r.randf() < lerpf(0.85, 0.15, clampf(d / (r * 1.25), 0.0, 1.0)):
					var u: Vector2 = (b.pos[i] - at).normalized() * Dice.r.randf_range(4.0, 11.0)
					war.combat._kill(b, i, "powder", 0.5, null, Vector3(u.x, Dice.r.randf_range(6.0, 13.0), u.y))
			if b.n > 0 and b.c.distance_to(at) < r * 2.5:
				b.knock(at, r * 2.0, Vector2.ZERO, 16.0)
		if f.active() and f.side != owner and f.c.distance_to(at) < r * 5.0:
			f.unnerve(16.0, "powder")
	war.events.append({"k": "blast", "p": at})
	war.events.append({"k": "crater", "p": at, "w": r * 2.0})
	war.add_smoke(at, 1.5)
	war.say(owner, "Бастіон злетів у повітря! Порох під ним чекав саме на це.")


# ---------- Гармати й комп'ютер ----------

const PARAPET := 0.55      # яку частку куль бере на себе бруствер

## Хто стоїть на насипі під самим лицем, того ховає бруствер від куль ізовні.
func parapet(p: Vector2, from: Vector2) -> float:
	for w in walls:
		if (w["box"] as Rect2).has_point(p):
			var f := face_at(w, p)
			if f[0] > 0.0 and f[0] < 4.0 and (from - p).dot(f[2]) < 0.0 and open_at(w, f[1]) < 0.3:
				return PARAPET
	return 0.0


## Чи затуляє мур постріл a→z: рахуємо пряму від дула до грудей над справжньою землею.
func shuts(a: Vector2, z: Vector2, gun: bool) -> bool:
	if not walls.any(func(w): return (w["box"] as Rect2).has_point(a) or (w["box"] as Rect2).has_point(z)) and not between(a, z):
		return false
	var ya: float = war.height(a) + (1.1 if gun else 1.5)
	var yz: float = war.height(z) + 1.3
	for i in range(1, 8):
		if war.height(a.lerp(z, i / 8.0)) > lerpf(ya, yz, i / 8.0) + 0.1:
			return true
	return false


## Чи клітинка маршруту лежить на мурі.
func cell(p: Vector2) -> bool:
	for w in walls:
		if (w["box"] as Rect2).grow(8.0).has_point(p):
			var f := face_at(w, p)
			if absf(f[0]) < 6.5 and not w["gaps"].any(func(g): return g["hp"] <= 0.0 and p.distance_to(g["p"]) < g["w"] * 0.5 + 2.0):
				return true
	return false


## Котре слабке місце бити батареї: найближче ще ціле з чужого муру, до якого дістає. Порожньо — нема.
func mark(b, from: Vector2, rng: float) -> Dictionary:
	var best := {}
	var bd := rng
	for w in walls:
		if w["side"] == b.f.side:
			continue
		for g in w["gaps"]:
			if g["hp"] > 0.0:
				# спершу те, яке вже побите: одна діра краща за дві щербини
				var d: float = from.distance_to(g["p"]) * (0.5 + 0.5 * g["hp"] / g["hp0"])
				if d < bd:
					bd = d
					best = g
	return best


## Для рядка вгорі: який мур уже б'ють і скільки від нього лишилось.
func note() -> String:
	for w in walls:
		for g in w["gaps"]:
			if g["hp"] > 0.0 and g["hp"] < g["hp0"]:
				return "%s: %d%%" % [g["name"], ceili(g["hp"] / g["hp0"] * 100.0)]
	return ""


## Довга дорога замість прямої: через котрий пролом веде шлях a→b.
func way(a: Vector2, b: Vector2) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	for q in open_gaps():
		var p: Vector2 = q[1]["p"]
		var d := a.distance_to(p) + p.distance_to(b)
		if d < bd:
			bd = d
			best = p
	return best

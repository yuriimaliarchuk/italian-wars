class_name Forecast
extends RefCounted
## Прогноз сутички під курсором: беремо, рівно чи не ліземо, і чому. Підказка, а не вирок: бій про неї не знає.
## Основа — таблиця поєдинків data/matchups.json (рахує tests/matchups.tscn: справжні бої один на один, у лоб і збоку),
## поверх неї — скільки кого лишилось, дух і втома. Змінив баланс — перерахуй таблицю.

const POWER := 0.55          # наскільки важить перевага в силі
static var _t := {}


static func table() -> Dictionary:
	if _t.is_empty():
		_t = JSON.parse_string(FileAccess.get_file_as_string("res://data/matchups.json"))
	return _t


## Сила: частка людей і духу проти того, з чим загін виходить на поле.
static func fresh(f) -> float:
	return clampf(float(f.men()) / maxf(1.0, f.n0), 0.02, 1.0) * (0.35 + 0.65 * f.spirit_share()) * (1.0 - 0.0035 * f.fatigue)


## Звідки заходимо: 0 — у лоб, 1 — у бік, 2 — у спину. Вільний ворог устигне повернутись, зчеплений — ні.
static func way(f, foe) -> int:
	if not foe.engaged or f.engaged and f.target == foe:
		return 0
	var d: float = foe.face.dot((f.c - foe.c).normalized())
	return 0 if d > 0.45 else (1 if d > -0.6 else 2)


const SURE := 0.25         # далі від нуля — вже не «рівно»


static func base(f, foe, side: bool) -> float:
	var t: Dictionary = table()["side" if side else "front"]
	var a := _key(f)
	var b := _key(foe)
	return float(t.get(a, {}).get(b, 0.0))


static func _key(f) -> String:
	if f.is_gen: return "gendarmes"
	return f.unit if table()["front"].has(f.unit) or f.unit == "battery" else f.type


## mine — вибрані загони, foe — ворожий загін під курсором. {v: −1…1, word, why, col}; порожньо, якщо казати нема чого.
static func look(sim, mine: Array, foe) -> Dictionary:
	var us: Array = mine.filter(func(f): return f.active() and not f.is_guns() and f.men() > 0)
	if us.is_empty() or foe == null or foe.men() == 0:
		return {}
	if foe.routed:
		return {"v": 1.0, "word": "тікають", "why": "можна гнати", "col": GOOD}
	var why: Array = []            # [скільки важить, слово]
	var sum := 0.0
	var part := 0.0
	var turned := 0.0
	var back := false
	for f in us:
		var w := way(f, foe)
		var k := fresh(f)
		var front := base(f, foe, false)
		var b := maxf(front, base(f, foe, true)) if w > 0 else front
		sum += k
		part += b * k
		turned += (b - front) * k
		back = back or w == 2
	var kind := part / sum
	turned /= sum
	var edge := POWER * log(sum / fresh(foe))
	var v := kind + edge
	if turned > 0.05: why.append([turned + 0.2, "у спину" if back else "збоку, поки зайняті"])
	var type := kind - turned
	var horse: bool = us.all(func(f): return f.is_cav())
	var guns: bool = us.all(func(f): return f.core_role() == "" and f.has_shot() and not f.is_cav())
	if absf(type) > 0.12:
		if horse and foe.core_role() == "pike" and type < 0.0: why.append([type, "піки проти коней"])
		elif foe.is_guns(): why.append([type, "гармати самі"])
		elif guns: why.append([type, "розстріляємо здалеку" if type > 0.0 else "самим вогнем не взяти"])
		elif foe.is_cav() and not horse and type > 0.0: why.append([type, "коні наших пік не візьмуть" if us[0].core_role() == "pike" else "коні проти нас слабкі"])
		elif type < 0.0 and foe.has_shot() and base(foe, us[0], false) < 0.0: why.append([type, "дорога під їхніми кулями"])      # хто б із двох не пішов, програє той, хто йде
		else: why.append([type, "у сутичці ми сильніші" if type > 0.0 else "у сутичці вони сильніші"])
	if absf(edge) > 0.10:
		var word := ""
		if edge > 0.0:
			word = "нас більше" if us.size() > 1 else ("їх лишилось мало" if foe.men() < foe.n0 * 0.7 else ("вони хитаються" if foe.spirit_share() < 0.65 else "вони втомлені"))
		else:
			var f = us[0]
			word = "нас лишилось мало" if f.men() < f.n0 * 0.7 else ("наші вагаються" if f.spirit_share() < 0.65 else "наші втомлені")
		why.append([edge, word])
	if sim.rain > 0.3 and guns:
		v -= 0.3 * sim.rain
		why.append([-0.3 * sim.rain, "ґноти мокрі"])
	v = clampf(v, -1.0, 1.0)
	var word := "беремо" if v > SURE else ("не лізьмо" if v < -SURE else "рівно")
	# спершу те, що тягне в бік відповіді; рівно — по одному з кожного боку
	why.sort_custom(func(a, b): return absf(a[0]) > absf(b[0]))
	if absf(v) > SURE:
		why = why.filter(func(q): return signf(q[0]) == signf(v))
	return {"v": v, "word": word, "why": ", ".join(why.slice(0, 2).map(func(q): return q[1])), "col": GOOD if v > SURE else (BAD if v < -SURE else EVEN)}


const GOOD := Color("#a5ef9a")
const EVEN := Color("#ffe08a")
const BAD := Color("#ff9c8a")

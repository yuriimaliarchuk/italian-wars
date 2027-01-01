extends RefCounted
## Справи вдома: рада міста будує, табір має завдання. Люди на дорученнях — campaign_staff.gd, чутки й виклик — campaign_hunt.gd.
## Працює лише там, де в сценарії "home": true; числа й слова — data/campaigns/home.json.
## Стан: c.s["towns"][місто]["built"] — що збудовано, "work" — [що, скільки ще ходів], "guns" — гармати, що чекають; a["task"] — чим зайнятий табір.


static func on(c) -> bool:
	return not c.home.is_empty()


static func num(c, what: String) -> float:
	return float(c.home["num"][what])


static func find(c, id: String) -> Dictionary:
	for q in c.home["works"]:
		if q["id"] == id: return q
	return {}


static func has(c, k: String, id: String) -> bool:
	return on(c) and c.s["towns"].has(k) and id in c.s["towns"][k].get("built", [])


## Місто, де є рада: чимале й наше.
static func council(c, side: int, k: String) -> bool:
	return on(c) and c.towns.has(k) and not c.small(k) and c.owner(k) == side and int(c.towns[k]["gold"]) >= int(num(c, "town"))


static func work(c, k: String) -> Array:
	return c.s["towns"][k].get("work", [])


## Чому не можна почати; порожньо — можна.
static func why_not(c, side: int, k: String, id: String) -> String:
	if not council(c, side, k): return "Тут нема ради"
	if has(c, k, id): return "Уже збудовано"
	if not work(c, k).is_empty(): return "Рада вже зайнята"
	if not c.field_foe(k, side).is_empty(): return "Місто в облозі"
	if int(c.s["towns"][k]["looted"]) > 0: return "Місто пограбоване"
	if int(c.s["gold"][side]) < int(find(c, id)["cost"]): return "Бракує грошей"
	return ""


static func build(c, side: int, k: String, id: String) -> bool:
	if why_not(c, side, k, id) != "":
		return false
	c.s["gold"][side] -= int(find(c, id)["cost"])
	c.s["towns"][k]["work"] = [id, int(find(c, id)["turns"])]
	return true


## Міста, де рада могла б щось почати просто зараз.
static func idle(c, side: int) -> Array:
	if not on(c): return []
	return c.towns.keys().filter(func(k): return council(c, side, k) and c.home["works"].any(func(q): return why_not(c, side, k, q["id"]) == ""))


## Початок ходу, після податків і до платні.
static func begin(c, side: int) -> void:
	if not on(c):
		return
	for k in c.towns:
		if c.owner(k) != side:
			continue
		var t: Dictionary = c.s["towns"][k]
		if has(c, k, "foundry") and int(t.get("guns", 0)) < 1:
			t["cast"] = int(t.get("cast", 0)) + 1
			if int(t["cast"]) >= int(num(c, "gun_every")):
				t["cast"] = 0
				t["guns"] = 1
				c.tell("Ливарня відлила гармати: %s. Чекають на армію." % c.title(k), side, k, "lists")
		if work(c, k).is_empty() or not c.field_foe(k, side).is_empty():
			continue                         # під облогою не будують
		t["work"][1] = int(t["work"][1]) - (2 if c.Staff.at_work(c, side, "engineer", "build", k) else 1)
		if int(t["work"][1]) <= 0:
			var q := find(c, t["work"][0])
			t.erase("work")
			t["built"] = t.get("built", []) + [q["id"]]
			c.tell("%s: %s. %s" % [c.title(k), q["name"].to_lower(), q["done"]], side, k, "lists")
			if q["id"] == "foundry": t["cast"] = int(num(c, "gun_every")) - 1      # перші — одразу


## Місто змінило господаря: роботу кинуто. Збудоване лишається новому.
static func taken(c, k: String) -> void:
	if on(c):
		c.s["towns"][k].erase("work")
		c.s["towns"][k].erase("bribed")


## Грабунок: остання будова згоріла.
static func burn(c, k: String) -> void:
	var l: Array = c.s["towns"][k].get("built", [])
	if on(c) and not l.is_empty():
		c.tell("%s: згоріло разом з усім — %s." % [c.title(k), find(c, l[-1])["name"].to_lower()], -1, k, "fire")
		c.s["towns"][k]["built"] = l.slice(0, -1)


static func walls(c, k: String) -> int:
	if not on(c) or not c.s["towns"].has(k): return 0
	return (int(num(c, "walls")) if has(c, k, "walls") else 0) - (int(num(c, "bribe_walls")) if int(c.s["towns"][k].get("bribed", -1)) >= int(c.s["turn"]) else 0)


## Дохід: ринок додає, витрушене місто платить двічі, а тоді мовчить.
static func gold(c, k: String, base: int) -> int:
	if not on(c): return base
	var t: Dictionary = c.s["towns"][k]
	var n := base + (int(num(c, "market")) if has(c, k, "market") else 0)
	var since := int(c.s["turn"]) - int(t.get("squeezed", -99))
	if since >= 0 and since < int(num(c, "squeeze_turns")): return n * 2
	if since >= 0 and since < int(num(c, "squeeze_turns") + num(c, "squeeze_after")): return 0
	return n


static func road(c, k: String) -> float:
	return num(c, "road") if has(c, k, "stores") else 1.0


## Гармати з ливарні: стають до армії, що в місті.
static func why_not_guns(c, side: int, k: String) -> String:
	if not on(c) or c.owner(k) != side or int(c.s["towns"][k].get("guns", 0)) < 1: return "Гармат нема"
	var l: Array = c.at(k, side).filter(func(a): return a["squads"].size() < int(c.d["most_squads"]))
	return "" if not l.is_empty() else "У місті нема армії, де є місце"


static func guns(c, side: int, k: String) -> bool:
	if why_not_guns(c, side, k) != "":
		return false
	c.s["towns"][k]["guns"] = 0
	c.at(k, side).filter(func(a): return a["squads"].size() < int(c.d["most_squads"]))[0]["squads"].append(c.squad("puhy", "Гармати, %s" % c.title(k)))
	return true


# ---------- Табір ----------

static func task(c, id: String) -> Dictionary:
	for q in c.home["camp"]:
		if q["id"] == id: return q
	return {}


## Чим зайнявся табір; порожньо — окопався, як завжди.
static func dug(a: Dictionary) -> bool:
	return a["mode"] == "camp" and a.get("task", "") == ""


static func set_task(c, a: Dictionary, id: String) -> bool:
	if not on(c) or not c.Deeds.set_mode(c, a, "camp"):
		return false
	if a.get("task", "") != id: a["drilled"] = 0
	a["task"] = id
	return true


## Кінець ходу: що дав табір і склади.
static func finish(c, side: int) -> void:
	if not on(c):
		return
	for a in c.armies(side):
		if a["mode"] != "camp":
			a["drilled"] = 0
		else:
			match a.get("task", ""):
				"drill": _drill(c, a)
				"rest":
					a["dread"] = 0
					_heal(a, num(c, "rest_heal"))
				"forage":
					var got: int = roundi(num(c, "forage")) + a["squads"].size() / 2
					c.s["gold"][side] += got
					c._lose(a, num(c, "forage_lose"))
					c.tell("%s: фуражири привезли %d." % [c.called(a), got], side, a["at"], "gold")
		if not a["shut"] and c.towns.keys().any(func(k): return c.owner(k) == side and has(c, k, "stores") and (k == a["at"] or c.place(k).has("x") and Vector2(c.place(k)["x"], c.place(k)["y"]).distance_to(Vector2(c.place(a["at"])["x"], c.place(a["at"])["y"])) <= num(c, "near"))):
			_heal(a, num(c, "heal"))


static func _heal(a: Dictionary, by: float) -> void:
	for q in a["squads"]:
		if q["owed"] == 0: q["part"] = minf(1.0, float(q["part"]) + by)


static func _drill(c, a: Dictionary) -> void:
	a["drilled"] = int(a.get("drilled", 0)) + 1
	if int(a["drilled"]) < int(num(c, "drill_turns")):
		return
	a["drilled"] = 0
	var l: Array = a["squads"].filter(func(q): return int(q["xp"]) < int(num(c, "drill_top")))
	if l.is_empty():
		return
	l.sort_custom(func(x, y): return int(x["xp"]) < int(y["xp"]) if x["xp"] != y["xp"] else int(x["id"]) < int(y["id"]))
	l[0]["xp"] = int(l[0]["xp"]) + 1
	c.tell("%s: муштра дала своє, %s тепер знають більше." % [c.called(a), l[0]["name"]], a["side"], a["at"], "lists")


# ---------- Комп'ютер ----------

## Будує, коли є зайве: ринки вдома, мури там, де мета, збройні там, де наймають.
static func think(c, side: int) -> void:
	if not on(c):
		return
	for k in c.towns:
		if why_not_guns(c, side, k) == "": guns(c, side, k)
	var best: Array = []
	var top := 0.0
	for k in c.towns:
		if not council(c, side, k): continue
		var goal: bool = k in c.d["goal"]["towns"]
		for q in c.home["works"]:
			if why_not(c, side, k, q["id"]) != "": continue
			var w: float = {"market": 3.0 if int(c.s["turn"]) < int(c.d["last"]) - 25 else 0.0, "walls": 3.5 if goal else 1.0, "drill": 1.0 + 0.6 * c.towns[k].get("hire", []).size(), "stores": 1.2, "foundry": 1.6}[q["id"]]
			if w > top:
				top = w
				best = [k, q["id"]]
	if not best.is_empty() and c.Court.spare(c, side) - int(find(c, best[1])["cost"]) >= c.pay_of(side) * 0.8: build(c, side, best[0], best[1])

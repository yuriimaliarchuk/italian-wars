extends RefCounted
## Хроніка: кампанії як розділи однієї гри. Список — data/campaigns/chronicle.json. Підсумок розділу лежить у user://chronicle.json
## і переходить у наступний: виграв — двір щедріший, найславетніший полк іде далі; програв — починаєш у гіршій ласці.
## Світ теж переходить: хто чим володів наприкінці ("towns"), хто загинув ("lost"), як змінився настрій князів ("mood").
## Міста звуться однаково в усіх розділах одної землі. Як саме переходять — _world нижче й README, «Зшивання».

const U := preload("res://scripts/data_util.gd")
static var BOOK := "user://chronicle.json"      # тести пишуть в інше місце


static func all() -> Dictionary:
	return U.load_json("res://data/campaigns/chronicle.json")


## Усі розділи підряд: [{key, years, name, war, school}, …]. Номер у цьому списку — номер у меню.
static func parts() -> Array:
	var out: Array = []
	for w in all()["wars"]:
		for p in w["parts"]: out.append(p.merged({"war": w["id"], "war_name": w["name"], "school": w.get("school", false)}))
	return out


static func find(key: String) -> Dictionary:
	for p in parts():
		if p["key"] == key: return p
	return {}


## Скільки розділів минуло до цього.
static func before(key: String) -> int:
	return parts().filter(func(p): return not p["school"]).find_custom(func(p): return p["key"] == key)


## Сусід у хроніці: step 1 — наступний, -1 — попередній; порожньо — нема. Війни йдуть одна по одній: після Італійських — Нідерланди, тоді Тридцятилітня.
## "only" у розділі — він для однієї сторони (проти Франції там не Габсбурги), друга його минає.
static func beside(key: String, step: int, side := 0) -> Dictionary:
	var me := find(key)
	if me.is_empty() or me["school"]:
		return {}
	if int(me.get("only", side)) != side: return {}
	var l: Array = parts().filter(func(p): return not p["school"] and int(p.get("only", side)) == side)
	var i := l.find_custom(func(p): return p["key"] == key) + step
	return l[i] if i >= 0 and i < l.size() else {}


static func read() -> Dictionary:
	var j = JSON.parse_string(FileAccess.get_file_as_string(BOOK)) if FileAccess.file_exists(BOOK) else null
	return U.whole(j) if j is Dictionary else {}


## Підсумок розділу для сторони: усе, що піде далі.
static func sum_up(c, side: int) -> Dictionary:
	var best := {}
	for a in c.armies(side):
		for q in a["squads"]:
			if not q.has("ally") and not q.has("band") and (best.is_empty() or _fame(q) > _fame(best)): best = q
	var own := {}
	for k in c.towns:
		if c.owner(k) >= 0 and not (c.owner(k) == 1 and find(c.s["key"]).has("only")): own[k] = c.owner(k)      # чужа сторона в розділі "only" — не та, що далі
	var mood := {}
	for q in c.States.list(c):
		mood[q["id"]] = [0, 1].map(func(i): return int(c.States.state(c, q["id"])["mood"][i]) - int(q["mood"][i]))
	var built := {}                          # хто б не володів, будова стоїть
	for k in c.towns:
		if not c.s["towns"][k].get("built", []).is_empty(): built[k] = c.s["towns"][k]["built"]
	return {"lore": c.Lore.known(c, side), "built": built, "side": side, "won": c.s["over"], "year": c.year(), "towns": own, "tally": c.s.get("tally", {}), "mood": mood, "lost": c.s.get("lost", []),
		"squad": {} if best.is_empty() else {"troop": best["troop"], "type": c.troop(best)["type"], "name": best["name"], "xp": best["xp"]}}


## Розділ скінчено: записати, чим. Кличемо раз, коли гравець бачить кінець.
static func close(c) -> void:
	var side: int = c.s["human"]
	if side < 0 or c.s["over"] == -2 or find(c.s["key"]).get("school", true):
		return
	var b := read()
	b[c.s["key"]] = sum_up(c, side)
	var f := FileAccess.open(BOOK, FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(b))


static func _fame(q: Dictionary) -> float:
	return float(q["xp"]) * 2.0 + float(q["part"])


## Що лишилось із попереднього розділу цій стороні; порожньо — нічого.
static func legacy(key: String, side: int) -> Dictionary:
	var was := beside(key, -1, side)
	var b: Dictionary = read().get(was["key"], {}) if not was.is_empty() else {}
	return dress(b, was) if not b.is_empty() and int(b["side"]) == side else {}


static func dress(b: Dictionary, was: Dictionary) -> Dictionary:
	return b.merged({"from": was["key"], "name": was["name"], "years": was["years"]})


## Нова кампанія приймає спадок b (legacy). Порожній — усе за історією.
static func inherit(c, b: Dictionary) -> void:
	if b.is_empty():
		return
	var side: int = b["side"]
	var r: Dictionary = all()["legacy"]
	var won: bool = int(b["won"]) == side
	c.s["heir"] = true
	_world(c, b, r)
	c.Court.trust(c, side, int(r["trust"]) if won else (0 if int(b["won"]) < 0 else int(r["sour"])))
	if won: c.s["gold"][side] += int(r["gold"])
	c.tell("Спадок війни «%s, %s»: %s." % [b["name"], b["years"], "двір пам'ятає перемогу, довіра %+d, скарбниця %+d" % [int(r["trust"]), int(r["gold"])] if won else ("двір не пам'ятає, хто переміг" if int(b["won"]) < 0 else "двір пам'ятає поразку, довіра %+d" % int(r["sour"]))], side, "", "gold")
	var q: Dictionary = b["squad"]
	var l: Array = c.armies(side)
	if q.is_empty() or int(q["xp"]) < int(r["xp"]) or l.is_empty() or l[0]["squads"].size() >= int(c.d["most_squads"]):
		return
	var kind: String = q["troop"] if c.d["troops"].has(q["troop"]) else ""
	for t in c.d["troops"]:                  # назва роду інша, а люди ті самі
		if kind == "" and c.d["troops"][t]["type"] == q["type"]: kind = t
	if kind != "":
		l[0]["squads"].append(c.squad(kind, q["name"], 2))
		c.tell("До війська (%s) стає полк зі славою: %s." % [c.called(l[0]), q["name"]], side, l[0]["at"], "move")


# ---------- Світ ----------

## Чиє місто на початку: як скінчилась минула війна, так і лишилось. Нічиє наприкінці — за історією.
## "treaty" у файлі розділу — землі, що перейшли між війнами за угодою: там, де не воювали, теж за історією.
static func _heir_of(c, b: Dictionary, before: Dictionary, k: String) -> int:
	var now: int = c.owner(k)
	var end: int = b["towns"].get(k, -1)
	if end < 0 or end == 1 and find(c.s["key"]).has("only") or not before.has(k) or k in c.d.get("treaty", {}).get("towns", []) and end == before[k] or not c.may_enter(k, end):
		return now
	return end


static func _world(c, b: Dictionary, r: Dictionary) -> void:
	var side: int = b["side"]
	var before := {}
	for t in c.file(b["from"])["towns"]: before[t["id"]] = int(t["owner"])
	var was: Dictionary = {}
	for k in c.towns: was[k] = c.owner(k)
	var need := [0, 1].map(func(i): return c.needs(i).all(func(k): return was[k] == i))
	for k in c.towns: c.s["towns"][k]["owner"] = _heir_of(c, b, before, k)
	if c.Home.on(c):
		for k in b.get("built", {}):
			if c.towns.has(k): c.s["towns"][k]["built"] = b["built"][k].duplicate()
	for i in 2: _foothold(c, i, was)
	_dead(c, b)
	for i in 2: _settle(c, i)
	# хто починає біднішим, ніж було насправді, той прийшов злий і підготовлений
	for i in 2:
		var less: int = c.towns.keys().reduce(func(n, k): return n + (int(c.towns[k]["gold"]) if was[k] == i else 0) - (int(c.towns[k]["gold"]) if c.owner(k) == i else 0), 0)
		if less > 0:
			c.s["gold"][i] += mini(int(r["spite_gold_most"]), less * int(r["spite_gold"]))
			_spite(c, i, mini(int(r["spite_troops_most"]), less / int(r["spite_troop"])))
	# мету вже взято минулого разу — треба більше
	c.s["need"] = [[], []]
	for i in 2:
		if not need[i] and c.needs(i).all(func(k): return c.owner(k) == i): c.s["need"][i] = c.d["goal"]["towns"].duplicate()
	for q in c.States.list(c):
		var m: Array = b.get("mood", {}).get(q["id"], [0, 0])
		for i in 2:
			c.States.feel(c, q["id"], i, clampi(roundi(float(m[i]) * float(r["mood"])), -int(r["mood_most"]), int(r["mood_most"])))
	var mine: Array = c.towns.keys().filter(func(k): return c.owner(k) == side and was[k] != side)
	var gone: Array = c.towns.keys().filter(func(k): return c.owner(k) != side and was[k] == side)
	if c.s["human"] == side:
		c.s["ask"].append({"kind": "world", "side": side, "army": -1, "at": "", "name": b["name"], "years": b["years"], "mine": _first(c, mine), "gone": _first(c, gone), "dead": b.get("lost", []),
			"far": c.file(b["from"])["land"].get("net", "") != c.d["land"].get("net", "")})


## Спершу великі: вони перші й у списку для гравця.
static func _first(c, l: Array) -> Array:
	l = l.filter(func(k): return not c.small(k))
	l.sort_custom(func(x, y): return int(c.towns[x]["gold"]) > int(c.towns[y]["gold"]))
	return l


static func _base(c, k: String, side: int) -> bool:
	return c.owner(k) == side and not c.small(k) and not c.towns[k].get("hire", []).is_empty()


## Без міста, де наймають, воювати нема як. Кого вигнали зовсім, той устиг висадитись там, де стоїть його перше військо.
static func _foothold(c, side: int, was: Dictionary) -> void:
	if c.towns.keys().any(func(k): return _base(c, k, side)):
		return
	var l: Array = c.armies(side).map(func(a): return a["at"]) + c.towns.keys().filter(func(k): return was[k] == side)
	for k in l:
		if not c.towns[k].get("hire", []).is_empty():
			c.s["towns"][k]["owner"] = side
			return


## Армія, чиє місто тепер чуже, стоїть у найближчому своєму.
static func _settle(c, side: int) -> void:
	for a in c.armies(side):
		if c.owner(a["at"]) == side:
			continue
		var p := Vector2(c.towns[a["at"]]["x"], c.towns[a["at"]]["y"])
		var best := ""
		var near := INF
		for k in c.towns:
			if c.owner(k) != side or c.small(k): continue
			var far := p.distance_to(Vector2(c.towns[k]["x"], c.towns[k]["y"])) + (0.0 if c.at(k).is_empty() else 2000.0)
			if far < near:
				near = far
				best = k
		if best != "": a["at"] = best


## Хто загинув, той не воює. Його військо веде інший.
static func _dead(c, b: Dictionary) -> void:
	c.s["dead"] = b.get("lost", []).duplicate()
	c.s["lost"] = c.s["dead"].duplicate()
	for a in c.s["armies"]:
		if a["lead"] in c.s["dead"]: a["lead"] = ""
	for a in c.s["armies"]:
		if a["lead"] == "": a["lead"] = c._free_lead(a["side"])


## Загони понад історію: по одному до кожної армії, доки є місце. Рід — той, що наймають у своїх містах.
static func _spite(c, side: int, n: int) -> void:
	var kinds: Array = []
	for k in c.towns:
		if c.owner(k) == side:
			for h in c.towns[k].get("hire", []):
				if not h["troop"] in kinds and h["troop"] != "puhy": kinds.append(h["troop"])
	if kinds.is_empty():
		return
	kinds.sort_custom(func(x, y): return float(c.d["troops"][x]["power"]) > float(c.d["troops"][y]["power"]))
	for i in n:
		var l: Array = c.armies(side).filter(func(a): return a["squads"].size() < int(c.d["most_squads"]))
		if l.is_empty():
			return
		l.sort_custom(func(x, y): return x["squads"].size() < y["squads"].size())
		l[0]["squads"].append(c.squad(kinds[i % mini(2, kinds.size())], "", 1))


## Чи згадано в тексті когось, хто вже загинув: таку подію не розповідаємо.
static func haunted(c, text: String) -> bool:
	for n in c.s.get("dead", []):
		for w in str(n).split(" "):
			if w.length() >= 6 and w.left(w.length() - 1) in text: return true
	return false

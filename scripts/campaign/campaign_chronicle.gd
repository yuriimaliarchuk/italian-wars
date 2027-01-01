extends RefCounted
## Хроніка: кампанії як розділи однієї гри. Список — data/campaigns/chronicle.json. Підсумок розділу лежить у user://chronicle.json
## і переходить у наступний: виграв — двір щедріший, найславетніший полк іде далі; програв — починаєш у гіршій ласці.
## Хто чим володів наприкінці, теж записано ("towns"): міста звуться однаково в усіх розділах одної землі — стане в пригоді, коли зшиватимемо.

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


## Сусід по ланцюгу тієї самої війни: step 1 — наступний, -1 — попередній; порожньо — нема.
static func beside(key: String, step: int) -> Dictionary:
	var me := find(key)
	if me.is_empty() or me["school"]:
		return {}
	var l: Array = parts().filter(func(p): return p["war"] == me["war"])
	var i := l.find_custom(func(p): return p["key"] == key) + step
	return l[i] if i >= 0 and i < l.size() else {}


static func read() -> Dictionary:
	var j = JSON.parse_string(FileAccess.get_file_as_string(BOOK)) if FileAccess.file_exists(BOOK) else null
	return U.whole(j) if j is Dictionary else {}


## Розділ скінчено: записати, чим. Кличемо раз, коли гравець бачить кінець.
static func close(c) -> void:
	var side: int = c.s["human"]
	if side < 0 or c.s["over"] == -2 or find(c.s["key"]).get("school", true):
		return
	var best := {}
	for a in c.armies(side):
		for q in a["squads"]:
			if not q.has("ally") and not q.has("band") and (best.is_empty() or _fame(q) > _fame(best)): best = q
	var own := {}
	for k in c.towns:
		if c.owner(k) >= 0: own[k] = c.owner(k)
	var b := read()
	b[c.s["key"]] = {"side": side, "won": c.s["over"], "year": c.year(), "towns": own, "tally": c.s.get("tally", {}),
		"squad": {} if best.is_empty() else {"troop": best["troop"], "type": c.troop(best)["type"], "name": best["name"], "xp": best["xp"]}}
	var f := FileAccess.open(BOOK, FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(b))


static func _fame(q: Dictionary) -> float:
	return float(q["xp"]) * 2.0 + float(q["part"])


## Що лишилось із попереднього розділу цій стороні; порожньо — нічого.
static func legacy(key: String, side: int) -> Dictionary:
	var was := beside(key, -1)
	var b: Dictionary = read().get(was["key"], {}) if not was.is_empty() else {}
	return b.merged({"name": was["name"], "years": was["years"]}) if not b.is_empty() and int(b["side"]) == side else {}


## Нова кампанія приймає спадок. Лише для гравця: комп'ютер завжди починає за історією.
static func inherit(c) -> void:
	var side: int = c.s["human"]
	if side < 0:
		return
	var b := legacy(c.s["key"], side)
	if b.is_empty():
		return
	var r: Dictionary = all()["legacy"]
	var won: bool = int(b["won"]) == side
	c.s["heir"] = true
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

extends RefCounted
## Шукати ворога, а не сподіватись на зустріч: чутки про війська, яких не видно, і виклик на бій.
## Стан: c.s["rumor"][сторона][номер армії] = {"at": місто чи поле, "turn": коли бачили, "big": загонів}; c.s["dared"][сторона] — коли востаннє кидали виклик.


static func fresh() -> Dictionary:
	return {"rumor": [{}, {}], "dared": [-99, -99]}


static func rumor(c, side: int, id: int) -> Dictionary:
	if not c.Home.on(c): return {}
	var q: Dictionary = c.s["rumor"][side].get(str(id), {})
	return q if not q.is_empty() and int(c.s["turn"]) - int(q["turn"]) <= int(c.Home.num(c, "rumor_old")) else {}


## Про кого самі чутки: військо є, а де саме — знаємо приблизно. [[армія, чутка], …]
static func heard(c, side: int) -> Array:
	if not c.Home.on(c): return []
	return c.armies(1 - side).filter(func(b): return not c.sees(side, b) and not rumor(c, side, b["id"]).is_empty()).map(func(b): return [b, rumor(c, side, b["id"])])


static func words(c, q: Dictionary) -> String:
	var n := int(q["big"])
	var ago := int(c.s["turn"]) - int(q["turn"])
	return "%s військо, %s, %s" % ["велике" if n >= 6 else ("чимале" if n >= 4 else "невелике"), c.title(q["at"]), "щойно" if ago == 0 else ("хід тому" if ago == 1 else "ходів тому: %d" % ago)]


## Початок ходу: кого видно — запам'ятати; про інших щось та розкажуть біженці — яке місто від них найближче.
static func begin(c, side: int) -> void:
	if not c.Home.on(c):
		return
	var l: Dictionary = c.s["rumor"][side]
	for id in l.keys():
		if c.army(int(id)).is_empty(): l.erase(id)
	for b in c.armies(1 - side):
		if c.sees(side, b):
			l[str(b["id"])] = {"at": b["at"], "turn": c.s["turn"], "big": b["squads"].size()}
		elif b["mode"] != "ambush" and c.rng.randf() < c.Home.num(c, "rumor"):
			l[str(b["id"])] = {"at": _near(c, b["at"]), "turn": c.s["turn"], "big": b["squads"].size()}


static func _near(c, k: String) -> String:
	if c.towns.has(k): return k
	return c.place(k).get("near", k)


# ---------- Виклик ----------

static func target(c, a: Dictionary) -> Dictionary:
	var best := {}
	var near: float = c.Home.num(c, "dare_reach") * c.Field.ROAD
	for b in c.armies(1 - a["side"]):
		if b["shut"] or not c.sees(a["side"], b) or not c.free: continue
		var far: float = c.Field.far(c, a["at"], b["at"])
		if far <= near:
			near = far
			best = b
	return best


static func why_not(c, a: Dictionary) -> String:
	if not c.Home.on(c) or not c.idle(): return "Не зараз"
	if a["shut"] or a["mode"] != "" or int(a["moves"]) <= 0: return "Армія вже зайнята"
	var wait := int(c.s["dared"][a["side"]]) + int(c.Home.num(c, "dare_every")) - int(c.s["turn"])
	if wait > 0: return "Сурмач ще не вернувся: ходів %d" % wait
	return "Поруч не видно ворога в полі" if target(c, a).is_empty() else ""


## Кинути виклик тому, кого видно поруч. Комп'ютер відповідає сам, гравця питаємо.
static func dare(c, a: Dictionary) -> bool:
	if why_not(c, a) != "":
		return false
	var b := target(c, a)
	c.s["dared"][a["side"]] = c.s["turn"]
	a["moves"] = 0
	var q := {"kind": "dare", "side": b["side"], "army": b["id"], "foe": a["id"], "at": b["at"]}
	if b["side"] == c.s["human"]: c.s["ask"].append(q)
	else: answer(c, q, c.Ai._holds(c, b) >= c.power(a) * c.Home.num(c, "dare_even"))
	return true


## Прийняли — сходяться там, де стояв викликаний. Відмовили — усі це бачили.
static func answer(c, q: Dictionary, yes: bool) -> void:
	c.s["ask"].erase(q)
	var b: Dictionary = c.army(q["army"])
	var a: Dictionary = c.army(q["foe"])
	if a.is_empty() or b.is_empty():
		return
	var till := int(c.s["turn"]) + int(c.Home.num(c, "dare_turns"))
	if yes:
		c.tell("%s приймає виклик, %s чекає в полі." % [c.called(b), c.called(a)], -1, b["at"], "fight")
		a["still"] = 0
		c._meet(a, b, b["at"], a["at"], false)
		if not c.s["fight"].is_empty(): c.s["fight"]["dare"] = true
		return
	b["zeal"] = [int(c.Home.num(c, "dare_coward")), till]
	a["zeal"] = [int(c.Home.num(c, "dare_proud")), till]
	c.tell("Виклику не прийнято: %s лишається в таборі. Сурмач повторив ім'я тричі, щоб усі розчули." % c.called(b), -1, b["at"], "fight")


## Комп'ютер викликає, коли певен, що дужчий, а дістати не може.
static func think(c, a: Dictionary) -> void:
	if why_not(c, a) != "":
		return
	var b := target(c, a)
	if not c.reach(a).has(b["at"]) and c.power(a) > c.Ai._holds(c, b) * 1.1: dare(c, a)

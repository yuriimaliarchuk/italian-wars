extends RefCounted
## Двір і воєнна каса: гроші від короля чи імператора приходять раз на пів року, а не щоходу. Скільки — залежить від довіри двору.
## Раз на пів року двір судить: міста, битви, Мілан, скандали з найманцями. Можна пообіцяти успіх і взяти більше; зірвана обіцянка коштує довіри.
## Числа — "court" у файлі кампанії, сума для кожної сторони — "sides"[i]["court"]. Стан — c.s["court"][сторона].


static func num(c, what: String) -> float:
	return float(c.d["court"][what])


static func every(c) -> int:
	return int(c.d["court"]["every"])


static func state(c, side: int) -> Dictionary:
	return c.s["court"][side]


static func fresh(c) -> Array:
	return [0, 1].map(func(_i): return {"trust": int(c.d["court"]["start"]), "due": int(c.s.get("turn", 0)), "first": true, "begged": false, "pledge": {}, "was": {}})


static func trust(c, side: int, by: int) -> void:
	var t := state(c, side)
	t["trust"] = clampi(int(t["trust"]) + by, 0, 100)


## Скільки двір дав би сьогодні.
static func grant(c, side: int) -> int:
	return roundi(float(c.d["sides"][side]["court"]) * c.Lore.num(c, side, "court", true) * (num(c, "least") + num(c, "swing") * int(state(c, side)["trust"]) / 100.0))


## Скільки ходів платні до наступних грошей, не рахуючи нинішнього.
static func left(c, side: int) -> int:
	return maxi(0, int(state(c, side)["due"]) - int(c.s["turn"]) - 1)


## Частка каси на один хід: так рахує той, хто не хоче розтринькати все за два місяці.
static func share(c, side: int) -> float:
	return float(grant(c, side)) / every(c)


## Скільки грошей справді вільні, коли відкласти на платню до наступної каси. Комп'ютер дивиться сюди, а не в повну скриню.
static func spare(c, side: int) -> int:
	return int(c.s["gold"][side]) - roundi(share(c, side) * left(c, side))


static func flow(c, side: int) -> int:
	return c.income(side) + roundi(c.Feed.total(c, side) * 0.8) + roundi(share(c, side)) - c.pay_of(side)


## На скільки ходів вистачить скрині за нинішніх витрат; 99 — не меншає.
static func lasts(c, side: int) -> int:
	var lose: int = c.pay_of(side) - c.income(side) - c.Feed.total(c, side)
	return 99 if lose <= 0 else int(c.s["gold"][side]) / lose


# ---------- Суд двору ----------

static func _count(c, side: int) -> Dictionary:
	var n: Dictionary = c.s["notes"][side]
	var out := {"towns": c.towns.keys().filter(func(k): return c.owner(k) == side and not c.small(k)).size()}
	for k in ["win", "lose", "cheat"]:
		out[k] = int(n.get(k, [0, 0])[0])
	return out


## За що двір хвалить і лає цього півріччя: [[що, скільки довіри], …].
static func verdict(c, side: int) -> Array:
	var was: Dictionary = state(c, side)["was"]
	var now := _count(c, side)
	var by := func(k: String) -> int: return int(now[k]) - int(was.get(k, now[k]))
	var out: Array = []
	var towns: int = by.call("towns")
	if towns != 0: out.append(["Узято міст: %d" % towns if towns > 0 else "Утрачено міст: %d" % -towns, clampi(towns * int(num(c, "town")), -18, 18)])
	if by.call("win") > 0: out.append(["Виграно битв: %d" % by.call("win"), mini(12, by.call("win") * int(num(c, "win")))])
	if by.call("lose") > 0: out.append(["Програно битв: %d" % by.call("lose"), maxi(-12, -by.call("lose") * int(num(c, "win")))])
	if by.call("cheat") > 0: out.append(["Найманці пішли без платні", maxi(-9, by.call("cheat") * -3)])
	var seat: String = c.d["court"].get("seat", "milan")
	out.append(["%s наш" % c.title(seat), int(num(c, "milan"))] if c.owner(seat) == side else ["%s не наш" % c.title(seat), -int(num(c, "milan"))])
	var calm := roundi((50 - int(state(c, side)["trust"])) * num(c, "forget"))
	if calm != 0: out.append(["Старе забувається", calm])
	return out


## Початок ходу, до платні: обіцянка, суд і гроші.
static func begin(c, side: int) -> void:
	var t := state(c, side)
	_promise(c, side)
	if int(c.s["turn"]) < int(t["due"]):
		return
	var rows: Array = [] if t["first"] else verdict(c, side)
	for q in rows:
		trust(c, side, int(q[1]))
	var got := grant(c, side)
	var stuck := 0
	if not t["first"] and c.rng.randf() < float(c.d["late"]):
		stuck = got / 3
		c.s["late"][side] = stuck
	c.s["gold"][side] += got - stuck
	c.tell("Двір прислав воєнну касу: %d%s. Наступна — за %d ходів." % [got - stuck, ", ще %d застрягло в дорозі" % stuck if stuck > 0 else "", every(c)], side, "", "gold")
	var ask: bool = not t["first"]
	t["first"] = false
	t["begged"] = false
	t["due"] = int(c.s["turn"]) + every(c)
	t["was"] = _count(c, side)
	if not ask:
		return
	var q := {"kind": "court", "side": side, "army": -1, "at": "", "rows": rows, "got": got, "town": prize(c, side)}
	if side == c.s["human"]:
		c.s["ask"].append(q)
	else:
		var p := [0.0, 0.0]
		for a in c.s["armies"]: p[a["side"]] += c.power(a)
		var bold: bool = p[side] > p[1 - side] * 1.1
		choose(c, q, "town" if bold and q["town"] != "" and c.rng.randf() < 0.5 else ("win" if p[side] > p[1 - side] * 0.8 and c.rng.randf() < 0.5 else ""))


# ---------- Обіцянки ----------

## Яке місто двір хоче найбільше: з мети, а тоді найбагатше.
static func prize(c, side: int) -> String:
	var l: Array = c.towns.keys().filter(func(k): return (c.owner(k) == 1 - side or c.prey(k, side)) and not c.small(k) and c.may_enter(k, side) and int(c.towns[k]["gold"]) > 0)
	l.sort_custom(func(x, y): return _want(c, x) > _want(c, y))
	return l[0] if not l.is_empty() else ""


static func _want(c, k: String) -> int:
	return int(c.towns[k]["gold"]) + (20 if k in c.d["goal"]["towns"] else 0)


static func bonus(c, side: int, how: String) -> int:
	return roundi(float(c.d["sides"][side]["court"]) * num(c, "more_" + how)) if how != "" else 0


## how: "" — нічого не обіцяти, "win" — виграти битву, "town" — узяти місто. Строк — до наступної каси.
static func choose(c, q: Dictionary, how: String) -> void:
	c.s["ask"].erase(q)
	if how == "" or how == "town" and q["town"] == "":
		return
	var side: int = q["side"]
	c.s["gold"][side] += bonus(c, side, how)
	state(c, side)["pledge"] = {"kind": how, "town": q["town"] if how == "town" else "", "till": state(c, side)["due"], "had": _count(c, side)["win"]}
	c.tell("Двору пообіцяно: %s. За слово дали ще %d." % [pledged(c, side), bonus(c, side, how)], side, state(c, side)["pledge"]["town"], "gold")


static func pledged(c, side: int) -> String:
	var p: Dictionary = state(c, side)["pledge"]
	return "" if p.is_empty() else ("узяти місто %s" % c.title(p["town"]) if p["kind"] == "town" else "виграти битву")


static func _promise(c, side: int) -> void:
	var t := state(c, side)
	var p: Dictionary = t["pledge"]
	if p.is_empty():
		return
	var kept: bool = c.owner(p["town"]) == side if p["kind"] == "town" else int(_count(c, side)["win"]) > int(p["had"])
	if not kept and int(c.s["turn"]) < int(p["till"]):
		return
	var word := pledged(c, side)
	t["pledge"] = {}
	trust(c, side, int(num(c, "kept" if kept else "broken")))
	c.tell(("Слово дотримано (%s): довіра двору %+d." if kept else "Обіцянку зірвано (%s): довіра двору %+d.") % [word, int(num(c, "kept" if kept else "broken"))], side, p["town"], "gold")


# ---------- Просити ще ----------

static func why_not_beg(c, side: int) -> String:
	return "Цього півріччя вже просили" if state(c, side)["begged"] else ("Каса прийде наступного ходу" if left(c, side) < 1 else "")


static func beg(c, side: int) -> bool:
	if why_not_beg(c, side) != "":
		return false
	state(c, side)["begged"] = true
	c.s["gold"][side] += bonus(c, side, "beg")
	trust(c, side, int(num(c, "begged")))
	c.tell("Двір прислав ще %d і лист, який краще не показувати війську." % bonus(c, side, "beg"), side, "", "gold")
	return true


static func think(c, side: int) -> void:
	if c.s["gold"][side] + c.income(side) < c.pay_of(side) and left(c, side) >= 2:
		beg(c, side)

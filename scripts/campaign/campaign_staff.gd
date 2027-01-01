extends RefCounted
## Четверо людей на дорученнях: шпигун, посланець, інженер, скарбник. Слова й числа — data/campaigns/home.json, "jobs".
## Стан: c.s["staff"][сторона][роль] = {"job": що робить, "at": де чи з ким, "left": скільки ходів; -1 — доки не відкличуть; "away": до якого ходу його нема}.

const ROLES := ["spy", "envoy", "engineer", "purse"]


static func fresh() -> Array:
	return [0, 1].map(func(_i): return {"spy": blank(), "envoy": blank(), "engineer": blank(), "purse": blank()})


static func blank() -> Dictionary:
	return {"job": "", "at": "", "left": 0, "away": -1}


static func who(c, side: int, role: String) -> Dictionary:
	return c.s["staff"][side][role]


static func called(c, side: int, role: String) -> String:
	return c.home["staff"][c.Chronicle.find(c.s["key"])["war"]][side][role]


static func job(c, role: String, id: String) -> Dictionary:
	for q in c.home["jobs"][role]:
		if q["id"] == id: return q
	return {}


static func at_work(c, side: int, role: String, id: String, at := "") -> bool:
	if not c.Home.on(c): return false
	var q := who(c, side, role)
	return q["job"] == id and (at == "" or str(q["at"]) == at)


static func spare(c, side: int, role: String) -> bool:
	return c.Home.on(c) and who(c, side, role)["job"] == "" and int(who(c, side, role)["away"]) < int(c.s["turn"])


static func cost(c, id: String) -> int:
	return int(c.Home.num(c, id + "_cost")) if c.home["num"].has(id + "_cost") else 0


## Де або з ким можна: [[ключ, назва], …].
static func places(c, side: int, pick: String) -> Array:
	var own: Array = c.towns.keys().filter(func(k): return c.owner(k) == side and not c.small(k))
	match pick:
		"army": return c.armies(1 - side).filter(func(b): return c.sees(side, b) or c.Hunt.rumor(c, side, b["id"]).size() > 0).map(func(b): return [str(b["id"]), c.called(b)])
		"foe_town": return c.towns.keys().filter(func(k): return c.prey(k, side) and not c.small(k) and int(c.towns[k]["walls"]) > 2).map(func(k): return [k, "%s, мури %d" % [c.title(k), c.walls(k)]])
		"state": return c.States.list(c).filter(func(q): return not c.States.ally(c, q["id"], 1 - side) and int(c.States.state(c, q["id"])["mood"][side]) < 100).map(func(q): return [q["id"], "%s, ставлення %d" % [q["name"], int(c.States.state(c, q["id"])["mood"][side])]])
		"hire_town": return own.filter(func(k): return not c.towns[k].get("hire", []).is_empty()).map(func(k): return [k, c.title(k)])
		"own_army": return c.armies(side).map(func(a): return [str(a["id"]), c.called(a)])
		"work_town": return own.filter(func(k): return not c.Home.work(c, k).is_empty()).map(func(k): return [k, c.title(k)])
		"rich_town": return own.filter(func(k): return int(c.towns[k]["gold"]) >= 3 and int(c.s["turn"]) - int(c.s["towns"][k].get("squeezed", -99)) > 10).map(func(k): return [k, "%s, дохід %d" % [c.title(k), c.yields(k)]])
	return []


static func why_not(c, side: int, role: String, id: String) -> String:
	var q := who(c, side, role)
	if int(q["away"]) >= int(c.s["turn"]): return "Його нема: ходів %d" % (int(q["away"]) - int(c.s["turn"]) + 1)
	if int(c.s["gold"][side]) < cost(c, id): return "Бракує грошей"
	if id == "loan" and c.s["loan"][side] != 0: return "Старого боргу ще не вернули"
	var pick: String = job(c, role, id)["pick"]
	return "Нема де" if pick != "" and places(c, side, pick).is_empty() else ""


static func send(c, side: int, role: String, id: String, at := "") -> bool:
	var pick: String = job(c, role, id)["pick"]
	if why_not(c, side, role, id) != "" or pick != "" and not places(c, side, pick).any(func(p): return p[0] == at):
		return false
	c.s["gold"][side] -= cost(c, id)
	var q := who(c, side, role)
	q["job"] = id
	q["at"] = at
	q["left"] = int(c.Home.num(c, id + "_turns")) if c.home["num"].has(id + "_turns") and id != "loan" else -1
	match id:
		"loan":                              # справа на мить: гроші вже тут
			c.s["gold"][side] += int(c.Home.num(c, "loan"))
			c.s["loan"][side] = int(c.s["turn"]) + int(c.Home.num(c, "loan_turns"))
			c.s["staff"][side][role] = blank()
		"squeeze": c.s["towns"][at]["squeezed"] = int(c.s["turn"]) + 1
		"watch": c.look()
	return true


static func recall(c, side: int, role: String) -> void:
	c.s["staff"][side][role] = blank()
	c.look()


## Де він і що робить, одним рядком.
static func told(c, side: int, role: String) -> String:
	var q := who(c, side, role)
	if int(q["away"]) >= int(c.s["turn"]): return "нема, вернеться за ходів: %d" % (int(q["away"]) - int(c.s["turn"]) + 1)
	if q["job"] == "": return "чекає доручення"
	var at := str(q["at"])
	var where: String = ""
	if c.towns.has(at): where = c.title(at)
	elif not c.States.find(c, at).is_empty(): where = c.States.find(c, at)["name"]
	elif at != "" and not c.army(int(at)).is_empty(): where = c.called(c.army(int(at)))
	return job(c, role, q["job"])["name"].to_lower() + ("" if where == "" else ": " + where) + (", ще %d" % int(q["left"]) if int(q["left"]) > 0 else "")


## Скільки людей без діла.
static func idle(c, side: int) -> Array:
	return ROLES.filter(func(r): return spare(c, side, r)) if c.Home.on(c) else []


## Чиї війська бачить шпигун.
static func watched(c, side: int) -> Array:
	return [int(who(c, side, "spy")["at"])] if at_work(c, side, "spy", "watch") else []


static func begin(c, side: int) -> void:
	if not c.Home.on(c):
		return
	_debt(c, side)
	if at_work(c, side, "purse", "count"):
		c.s["gold"][side] += roundi(c.pay_of(side) * c.Home.num(c, "count"))
	for r in ROLES:
		var q := who(c, side, r)
		if q["job"] == "":
			continue
		if _lost(c, side, r, q):             # місто здалось, армії нема: справі кінець
			c.tell("%s вертається: там уже нема чого робити." % called(c, side, r), side, "", "envoy")
			c.s["staff"][side][r] = blank()
			continue
		if q["job"] == "guest": c.States.feel(c, q["at"], side, int(c.Home.num(c, "guest_mood")))
		if int(q["left"]) < 0:
			continue
		q["left"] = int(q["left"]) - 1
		if int(q["left"]) > 0:
			continue
		c.s["staff"][side][r] = blank()
		match q["job"]:
			"bribe": _bribe(c, side, q["at"])
			"levy":
				var h: Array = c.towns[q["at"]]["hire"]
				for i in h.size():
					c.s["towns"][q["at"]]["stock"][i] = mini(int(h[i]["n"]) + 1, int(c.s["towns"][q["at"]]["stock"][i]) + 1)
				c.tell("%s: людей скликано (%s), є кого наймати." % [called(c, side, r), c.title(q["at"])], side, q["at"], "envoy")
			_: c.tell("Справу скінчено: %s чекає нової." % called(c, side, r), side, "", "envoy")


static func _lost(c, side: int, role: String, q: Dictionary) -> bool:
	match job(c, role, q["job"])["pick"]:
		"army", "own_army": return c.army(int(q["at"])).is_empty()
		"foe_town": return not c.prey(q["at"], side)
		"state": return c.States.ally(c, q["at"], 1 - side)
		"work_town": return c.owner(q["at"]) != side or c.Home.work(c, q["at"]).is_empty()
		"hire_town", "rich_town": return c.owner(q["at"]) != side
	return false


static func _bribe(c, side: int, k: String) -> void:
	if c.rng.randf() < c.Home.num(c, "bribe_luck"):
		c.s["towns"][k]["bribed"] = int(c.s["turn"]) + int(c.Home.num(c, "bribe_lasts"))
		c.tell("Варту підкуплено: %s. Шість ходів мури слабші на %d." % [c.title(k), int(c.Home.num(c, "bribe_walls"))], side, k, "fall")
		return
	who(c, side, "spy")["away"] = int(c.s["turn"]) + int(c.Home.num(c, "jail"))
	c.tell("%s: упіймано на підкупі (%s). Сидить і вивчає замок зсередини." % [called(c, side, "spy"), c.title(k)], side, k, "envoy")
	c.tell("%s: схоплено чужого шпигуна з торбою монет." % c.title(k), 1 - side, k, "envoy")


static func _debt(c, side: int) -> void:
	if int(c.s["loan"][side]) == 0 or int(c.s["turn"]) < int(c.s["loan"][side]):
		return
	var back := int(c.Home.num(c, "loan_back"))
	c.s["loan"][side] = 0
	if int(c.s["gold"][side]) >= back:
		c.s["gold"][side] -= back
		c.tell("Банкірам вернули %d. Усмішка безкоштовна." % back, side, "", "gold")
		return
	c.s["gold"][side] = 0
	c.Court.trust(c, side, int(c.Home.num(c, "loan_shame")))
	c.s["staff"][side]["purse"] = blank()
	who(c, side, "purse")["away"] = int(c.s["turn"]) + int(c.Home.num(c, "loan_away"))
	c.tell("Банкірам нема чим вернути. Забрали, що було, і скарбника на додачу. Двір уже знає: довіра %d." % int(c.Home.num(c, "loan_shame")), side, "", "gold")


# ---------- Комп'ютер ----------

static func think(c, side: int) -> void:
	if not c.Home.on(c):
		return
	for r in idle(c, side):
		match r:
			"spy":
				var l := places(c, side, "army")
				if not l.is_empty(): send(c, side, r, "watch", l[0][0])
			"envoy":
				var l := places(c, side, "state").filter(func(p): return not c.States.ally(c, p[0], side))
				l.sort_custom(func(x, y): return int(c.States.state(c, x[0])["mood"][side]) > int(c.States.state(c, y[0])["mood"][side]))
				if not l.is_empty(): send(c, side, r, "guest", l[0][0])
			"engineer":
				var a: Array = c.armies(side).filter(func(x): return not x["shut"] and c.prey(x["at"], side))
				var w := places(c, side, "work_town")
				if not a.is_empty(): send(c, side, r, "siege", str(a[0]["id"]))
				elif not w.is_empty(): send(c, side, r, "build", w[0][0])
			"purse": send(c, side, r, "count")
	# армія, з якою ходив інженер, більше нікого не облягає — вільний
	if at_work(c, side, "engineer", "siege") and not c.prey(c.army(int(who(c, side, "engineer")["at"])).get("at", ""), side): recall(c, side, "engineer")

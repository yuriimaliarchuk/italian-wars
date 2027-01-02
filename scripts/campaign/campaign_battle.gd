extends RefCounted
## Місток між картою й боєм: з двох армій робить битву, з підсумку бою — втрати на карті.
## Той, на кого йдуть, завжди army0: рови й вали на полях стоять на його боці.

const Lib := preload("res://scripts/sim/library.gd")
const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
const Air := preload("res://scripts/campaign/campaign_sky.gd")
const Battle := preload("res://scripts/sim/battle.gd")
const KEY := "_campaign"
const FRONT := 88.0              # лінія пік від середини поля
const LIMIT := 480.0            # хто йшов, мусить узяти гору до цього часу: табір устояв — поле за обороною
const HEAL := [0.2, 0.45]        # скільки поранених вертається: хто програв; чиє поле
const TRAP_NEAR := 55.0
const AID_LATE := 40.0           # на якій секунді надходить підмога (на екрані вдвічі пізніше)
const GAPS := [[34, 40, 20, "Великий пролом"], [-70, 15, 17, "бастіон"], [106, 40, 16, "східний мур"]]      # слабкі місця поля padua, від першого пробитого
const RIVER_Y := -14.0
const STREAM := [[-300, -16], [-180, -10], [-60, -18], [60, -12], [180, -18], [300, -12]]
const BACK := 0.7                # скільки втікачів збереться потім до своїх


static func side_of(c, human: int) -> int:
	return 0 if c.army(c.s["fight"]["def"])["side"] == human else 1


static var _arms := {}

## Що це за військо: foot, shot, cav, gun. Читається з файлу роду, тож новий рід у бою карта розуміє сама.
static func arm(type: String) -> String:
	if not _arms.has(type):
		var roles: Array = Battle.era(type, 1525)["blocks"].map(func(b): return b.get("role", ""))
		_arms[type] = "gun" if type == "battery" else ("cav" if "cav" in roles else ("shot" if roles.all(func(r): return r == "shot") else "foot"))
	return _arms[type]


## Опис роду з файлу бою: що він уміє на полі.
static func about(type: String) -> String:
	return Battle.era(type, 1525).get("desc", "")


static func _has(type: String, key: String) -> bool:
	return Battle.era(type, 1525)["blocks"].any(func(b): return b.get(key, false))


## Вага вершника: жандарм 1, страдіот близько половини.
static func heft(type: String) -> float:
	return float(Battle.era(type, 1525)["blocks"][0].get("heft", 1.0))


static func spec(c) -> Dictionary:
	var f: Dictionary = c.s["fight"]
	if f.has("storm"): return _storm(c)
	var b: Dictionary = c.army(f["def"])
	var a: Dictionary = c.army(f["att"])
	var m: int = c.month()
	var out := {"name": "%s, %d" % [c.title(f["at"]), c.year()], "year": c.year(), "tab": "campaign", "map": c.place(f["at"])["map"],
		"desc": "Засідка! Хто йшов — розгублений, його дух нижчий." if f["ambush"] else "", "hints": ["", ""], "spirit": [0, 0], "mood": "morning" if f["ambush"] else "overcast" if m >= 11 or m <= 2 else ["clear", "morning", "overcast"][(c.s["turn"] + m) % 3],
		"sides": [c.d["sides"][b["side"]]["name"], c.d["sides"][a["side"]]["name"]],
		"army0": _line(c, b, "advance" if f["ambush"] else "hold") + _late(c, b["side"], 1), "army1": _line(c, a, "advance") + _late(c, a["side"], 0),
		"goal": {"x": 0, "y": FRONT + 25.0, "r": 26, "name": "Табір", "owner": 0, "limit": LIMIT},
		"works0": (3 if c.Home.dug(b) else 2) if b["still"] > 0 and not f["ambush"] and not f["sortie"] else 0, "works1": 0}
	out["works0"] = mini(3, int(out["works0"]) + c.Lore.works(c, b["side"], not f["ambush"] and not f["sortie"]))
	var sky := Air.at(c, f["at"])
	if sky != "clear":
		out["weather"] = Air.FIELD[sky].duplicate(true)
		if out["mood"] == "clear": out["mood"] = "overcast"
	if Deeds.bad_war(c): out["bad_war"] = true      # швейцарці проти ландскнехтів: полону нема й на полі
	var field: Dictionary = Lib.field(out["map"])
	if Air.marshy(c, f["at"]):
		out["marshes"] = field.get("marshes", []) + Air.marshes(field)
	if f["ambush"]:                          # на марші: стоять боком, шикуватись нема коли
		out["spirit"] = [0, -Deeds.num(c, "ambush_spirit")]
		out["surprise"] = 1
		for q in out["army1"]: if not q.has("later"): q["turn"] = -75
		for q in out["army0"]: if not q.has("later"): q["y"] = float(q["y"]) - TRAP_NEAR      # засідка вискакує зблизька: здалеку колона встигає розвернутись
		if sky != "rain": out["weather"] = [[0, 0, 0.6], [90, 0, 0.35], [200, 0, 0.0]]
	if f.get("ford", false):                # щойно з броду: мокрі, стрій розтягнутий
		var fords := _fords(field, out["army1"])
		if not fords.is_empty(): out["rivers"] = [{"pts": STREAM, "w": 11, "fords": fords}]
		out["spirit"][1] -= Deeds.num(c, "ford_spirit") * (0.5 if not fords.is_empty() else 1.0)      # річка на полі вже коштує своє
		if out["desc"] == "": out["desc"] = "Наступ через річку: броди навпроти загонів, поза ними по груди." if out.has("rivers") else "Наступ через річку: хто йшов, щойно з переправи, і дух у нього нижчий."
	return field.merged(out, true)


## Штурм: поле Падуї, а проломів стільки, скільки наробила облога. Міни тут нема: під мур її ніхто не клав.
static func _storm(c) -> Dictionary:
	var f: Dictionary = c.s["fight"]
	var b: Dictionary = c.army(f["def"])
	var a: Dictionary = c.army(f["att"])
	var open := breaches(c, f["at"])
	var field: Dictionary = Lib.field("padua").duplicate(true)
	field.erase("mine")
	var gaps: Array = []
	for i in GAPS.size():
		gaps.append({"at": [GAPS[i][0], GAPS[i][1]], "w": GAPS[i][2], "hp": 0 if i < open else 14, "name": GAPS[i][3]})
	field["walls"][0]["gaps"] = gaps
	var m: int = c.month()
	var out := {"name": "Штурм: %s, %d" % [c.title(f["at"]), c.year()], "year": c.year(), "tab": "campaign", "map": "padua",
		"desc": "Облога пробила мур у %s. Крізь цілий мур ніхто не пройде." % ["одному місці", "двох місцях", "трьох місцях"][open - 1],
		"hints": ["Тримай проломи, а не мур. Стрільців — на мур, свіжих — за пролом.", "Гармати самі б'ють слабкі місця муру. Іди кількома проломами разом."],
		"spirit": [0, 0], "mood": "overcast" if m >= 11 or m <= 2 else "clear", "deploy0": [42, 235], "deploy1": [70, 240],
		"sides": [c.d["sides"][b["side"]]["name"], c.d["sides"][a["side"]]["name"]], "works0": 0, "works1": 0,
		"army0": _behind(c, b, open), "army1": _before(c, a, open),
		"goal": {"x": 20, "y": 112, "r": 26, "name": "Площа за проломом", "owner": 0, "limit": 420}}
	var sky := Air.at(c, f["at"])
	if sky != "clear": out["weather"] = Air.FIELD[sky].duplicate(true)
	if Deeds.bad_war(c): out["bad_war"] = true
	return field.merged(out, true)


## Скільки проломів наробила облога: третина лічильника — перший, дві — другий, майже все — третій.
static func breaches(c, k: String) -> int:
	var x := float(c.s["towns"][k]["siege"]) / maxf(1.0, c.walls(k))
	return 3 if x >= 0.85 else (2 if x >= 0.6 else (1 if x >= 0.33 else 0))


## Хто боронить: піхота за проломами, стрільці на мурі, решта на площі.
static func _behind(c, a: Dictionary, open: int) -> Array:
	var out := _line(c, a, "hold")
	var foot := 0
	var shot := 0
	var horse := 0
	for q in out:
		if q["type"] == "general": q.merge({"x": -30, "y": 150}, true)
		else:
			match arm(q["type"]):
				"foot":
					var g: Array = GAPS[foot % open]
					q.merge({"x": g[0], "y": (104 if g[1] > 20 else 80) + 44 * (foot / open)}, true)
					foot += 1
				"shot":
					q.merge({"x": [-8, 72, -130, 140][shot % 4], "y": 46 + 26 * (shot / 4)}, true)
					shot += 1
				"gun": q.merge({"x": float(q["x"]) - 6.0, "y": 130}, true)
				"cav":
					q.merge({"x": 110 - 110 * (horse % 3), "y": 180, "stance": "hold"}, true)
					horse += 1
	return out


## Хто йде на мур: піхота колонами навпроти проломів, стрільці попереду, кінноті й гарматам тут лишається чекати.
static func _before(c, a: Dictionary, open: int) -> Array:
	var out := _line(c, a, "advance")
	var foot := 0
	var guns := 0
	for q in out:
		if q["type"] == "general": q.merge({"x": 0, "y": 215}, true)
		else:
			match arm(q["type"]):
				"foot":
					q.merge({"x": GAPS[foot % open][0], "y": 95 + 46 * (foot / open)}, true)
					foot += 1
				"shot": q.merge({"y": 78}, true)
				"gun":
					q.merge({"x": -110 + 190 * (guns % 2), "y": 180 + 22 * (guns / 2)}, true)
					guns += 1
				"cav": q.merge({"y": 205, "stance": "hold"}, true)
	return out


## Річка посеред поля, де для неї є рівне місце. Комп'ютер бродів не шукає, тож вони — навпроти тих, хто йде.
static func _fords(field: Dictionary, army: Array) -> Array:
	for k in ["rivers", "ravines", "sea", "ditch"]: if field.has(k) and not field[k].is_empty(): return []
	for k in ["hills", "villages", "works"]:
		for h in field.get(k, []):
			var y := float(h.get("y", h.get("ay", 0.0)))
			if absf(y - RIVER_Y) < float(h.get("r", 20.0)) + 24.0: return []
	var out: Array = []
	for q in army:
		if q["type"] == "general" or q.has("later"): continue
		var x := clampf(float(q["x"]), -250.0, 250.0)
		if out.all(func(f): return absf(f[0] - x) > 46.0): out.append([x, RIVER_Y, 27])
	return out


## Бойовий порядок: піхота в лінію, стрільці попереду, кіннота на крилах, гармати й полководець позаду.
static func _line(c, a: Dictionary, stance: String) -> Array:
	var rows := {"foot": [], "shot": [], "cav": [], "gun": []}
	for q in a["squads"]:
		rows[arm(c.troop(q)["type"])].append(q)
	rows["cav"].sort_custom(func(x, y): return heft(c.troop(x)["type"]) > heft(c.troop(y)["type"]))       # легкі коні — скраю
	var out: Array = []
	for r in rows:
		var n: int = rows[r].size()
		for i in n:
			var mid := float(i) - (n - 1) / 2.0
			var p := Vector2(mid * 80.0, FRONT + 12.0)
			match r:
				"shot": p = Vector2(mid * 90.0, FRONT - 26.0)
				"gun": p = Vector2(40.0 + mid * 60.0, FRONT + 45.0)
				"cav": p = Vector2((-1.0 if i % 2 == 0 else 1.0) * (150.0 + 45.0 * (i / 2)), FRONT + 20.0)
			out.append(_squad(c, a, rows[r][i], p, "hold" if r in ["shot", "gun"] and stance == "hold" or r == "gun" else stance))
	if a["lead"] != "":
		out.append({"type": "general", "id": "lead", "name": a["lead"], "x": 0, "y": FRONT + 85.0, "stance": "hold", "xp": 2,
			"color": c.d["sides"][a["side"]]["color"], "flag": c.d["sides"][a["side"]]["flag"]})
	return out


## Підмога із сусіднього міста: почула гармати й надходить, коли бій уже почався (battle_late.gd).
static func _late(c, side: int, i: int) -> Array:
	var l := Deeds.aid_squads(c, i)
	if l.is_empty():
		return []
	var a: Dictionary = c.army(c.s["fight"]["aid"][i]["army"])
	var out: Array = []
	for j in l.size():
		var q := _squad(c, a, l[j], Vector2((float(j) - (l.size() - 1) / 2.0) * 95.0, 272.0), "advance")
		q["later"] = AID_LATE
		out.append(q)
	return out


static func _squad(c, a: Dictionary, q: Dictionary, p: Vector2, stance: String) -> Dictionary:
	var t: Dictionary = c.troop(q)
	var out := {"type": t["type"], "id": str(q["id"]), "name": q["name"], "x": p.x, "y": p.y, "stance": stance, "xp": q["xp"]}
	if t.get("flagged", false):
		out["color"] = c.d["sides"][a["side"]]["color"]
		out["flag"] = c.d["sides"][a["side"]]["flag"]
	if t.has("tongue"):
		out["tongue"] = t["tongue"]
	var u: Dictionary = Battle.era(t["type"], c.year())
	var mood: float = Deeds.spirit(c, a) - c.DEBT_SPIRIT * int(q["owed"]) + Deeds.hate(c, q)
	if mood != 0.0:
		out["morale"] = float(u["morale"]) + mood
	if float(q["part"]) < 0.99:
		out["set"] = {"blocks": u["blocks"].map(func(b): return {"id": b["id"], "n": maxi(4, roundi(int(b["n"]) * float(q["part"])))})}
	c.Lore.dress(c, a["side"], t["type"], u, out)
	return out


## Скільки людей у загоні зараз.
static func men(c, q: Dictionary, part := -1.0) -> int:
	var n := 0
	var u: Dictionary = Battle.era(c.troop(q)["type"], c.year())
	for b in u["blocks"]:
		n += int(b["n"])
		if u.get("mount", false): break      # драгуни: частин дві, верхи й пішки, а люди ті самі
	return roundi(n * (float(q["part"]) if part < 0.0 else part))


## Бій зіграно: порахувати, хто вернувся.
static func take(c, sim) -> void:
	var f: Dictionary = c.s["fight"]
	var parts := {}
	var lost: Array = []
	for side in 2:
		var a: Dictionary = c.army(f["def"] if side == 0 else f["att"])
		var rows: Array = sim.spec["army%d" % side]
		var base: int = 0 if side == 0 else sim.spec["army0"].size()
		for i in rows.size():
			var root = sim.by_id[base + i]
			if root.is_gen:
				if root.gen_lost:
					lost.append(a["id"])
				continue
			var q: Dictionary = (a["squads"] + Deeds.aid_squads(c, 1 - side)).filter(func(x): return str(x["id"]) == rows[i]["id"])[0]
			var n0 := 0
			var left := 0.0
			var out := 0                      # вийшли з поля самі: їх ніхто не наздогнав
			for x in sim.late.everyone():       # і ті, що не встигли дійти; разом із частинами, що їх гравець відокремив
				if x != root and _root(x) != root:
					continue
				out += int(x.saved)
				var fled := int(x.losses.get("fled", 0))
				var fell := -fled - int(x.losses.get("taken", 0))
				for k in x.losses:
					fell += int(x.losses[k])
				left += x.men() + x.saved + fled * BACK + fell * HEAL[1 if sim.winner == side else 0]
				n0 += x.men() + x.saved + fled + fell + int(x.losses.get("taken", 0))
			parts[q["id"]] = float(q["part"]) * left / maxf(1.0, n0)
			if out > left * 0.5 or root in sim.late.awaited(side):      # вийшли самі чи ще не дійшли: добивати їх нікому
				f["safe"] = f.get("safe", []) + [q["id"]]
	c.finish_fight(-1 if sim.winner < 0 else sim.winner, parts, lost, minf(12.0, float(sim.ransom[maxi(0, sim.winner)]) / 25.0))


static func _root(x):
	while x.parent != null:
		x = x.parent
	return x


## На мур лізе піхота: вершники й гармати тут важать мало.
static func _foot_power(c, a: Dictionary) -> float:
	var all: float = maxf(0.1, c.sum(a["squads"]))
	var foot: float = c.sum(a["squads"].filter(func(q): return arm(c.troop(q)["type"]) in ["foot", "shot"]))
	return c.power(a) * (foot + (all - foot) * 0.3) / all


## Шанси того, хто йде: за силою, з поправкою на вали.
static func odds(c) -> float:
	var f: Dictionary = c.s["fight"]
	var b: Dictionary = c.army(f["def"])
	var help := func(i: int) -> float: return c.sum(Deeds.aid_squads(c, i)) * Deeds.num(c, "aid_worth")
	var walk: float = 1.0 if Deeds.has_foot(c, c.army(f["att"])["squads"] + Deeds.aid_squads(c, 0)) else Deeds.num(c, "footless")
	# home_worth міряли справжніми боями (README, «Автобій проти поля»); бій змінився — переміряти
	if f.has("storm"):                       # мур варт того більше, що менше в ньому проломів
		return 1.0 / (1.0 + pow(_foot_power(c, c.army(f["att"])) / maxf(0.1, c.power(b) * float(c.d["deeds"]["storm"][breaches(c, f["at"]) - 1])), -3.0))
	var dim := func(who: String, i: int) -> float: return Air.dim(c, f["at"], c.army(f[who])["squads"] + Deeds.aid_squads(c, i))
	var r: float = dim.call("att", 0) / dim.call("def", 1) * walk * (c.power(c.army(f["att"])) * (0.85 if f["ambush"] else 1.0) + help.call(0)) * (Deeds.num(c, "ford") if f.get("ford", false) else 1.0) / maxf(0.1, Deeds.num(c, "home_worth") * c.power(b) * ((1.25 if c.Home.dug(b) else 1.15) if b["still"] > 0 and not f["sortie"] else 1.0) + help.call(1))
	return 1.0 / (1.0 + pow(r, -3.0))


## Без бою на полі: кості за шансами.
static func auto(c, forced := -1) -> void:
	var f: Dictionary = c.s["fight"]
	var p := odds(c)
	var win := (1 if c.rng.randf() < p else 0) if forced < 0 else forced
	var close := 1.0 - absf(p - 0.5) * 2.0          # рівний бій — кривавіший
	var parts := {}
	var lost: Array = []
	for x in [c.army(f["att"]), c.army(f["def"])]:
		var won: bool = (x["id"] == f["att"]) == (win == 1)
		for q in x["squads"] + Deeds.aid_squads(c, 0 if x["id"] == f["att"] else 1):
			var cut: float = c.rng.randf_range(0.14, 0.26) + 0.10 * close if won else c.rng.randf_range(0.36, 0.56)
			parts[q["id"]] = float(q["part"]) * (1.0 - cut)
		if c.Heroes.falls(c, x, won):
			lost.append(x["id"])
	c.finish_fight(win, parts, lost)

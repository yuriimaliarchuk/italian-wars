extends RefCounted
## Місток між картою й боєм: з двох армій робить битву, з підсумку бою — втрати на карті.
## Той, на кого йдуть, завжди army0: рови й вали на полях стоять на його боці.

const Lib := preload("res://scripts/sim/library.gd")
const Battle := preload("res://scripts/sim/battle.gd")
const KEY := "_campaign"
const FRONT := 88.0              # лінія пік від середини поля
const LIMIT := 480.0            # хто йшов, мусить узяти гору до цього часу: табір устояв — поле за обороною
const HEAL := [0.2, 0.45]        # скільки поранених вертається: хто програв; чиє поле
const BACK := 0.7                # скільки втікачів збереться потім до своїх


static func side_of(c, human: int) -> int:
	return 0 if c.army(c.s["fight"]["def"])["side"] == human else 1


static func spec(c) -> Dictionary:
	var f: Dictionary = c.s["fight"]
	var b: Dictionary = c.army(f["def"])
	var a: Dictionary = c.army(f["att"])
	var m: int = c.month()
	var out := {"name": "%s, %d" % [c.title(f["at"]), c.year()], "year": c.year(), "tab": "campaign", "map": c.towns[f["at"]]["map"],
		"desc": "", "hints": ["", ""], "spirit": [0, 0], "mood": "overcast" if m >= 11 or m <= 2 else ["clear", "morning", "overcast"][(c.s["turn"] + m) % 3],
		"sides": [c.d["sides"][b["side"]]["name"], c.d["sides"][a["side"]]["name"]],
		"army0": _line(c, b, "hold"), "army1": _line(c, a, "advance"),
		"goal": {"x": 0, "y": FRONT + 25.0, "r": 26, "name": "Табір", "owner": 0, "limit": LIMIT},
		"works0": 2 if b["still"] > 0 and not f["sortie"] else 0, "works1": 0}
	return Lib.field(out["map"]).merged(out, true)


## Бойовий порядок: піхота в лінію, стрільці попереду, кіннота на крилах, гармати й полководець позаду.
static func _line(c, a: Dictionary, stance: String) -> Array:
	var rows := {"foot": [], "shot": [], "cav": [], "gun": []}
	for q in a["squads"]:
		rows[{"arquebus": "shot", "gendarmes": "cav", "battery": "gun"}.get(c.troop(q)["type"], "foot")].append(q)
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


static func _squad(c, a: Dictionary, q: Dictionary, p: Vector2, stance: String) -> Dictionary:
	var t: Dictionary = c.troop(q)
	var out := {"type": t["type"], "id": str(q["id"]), "name": q["name"], "x": p.x, "y": p.y, "stance": stance, "xp": q["xp"]}
	if t.get("flagged", false):
		out["color"] = c.d["sides"][a["side"]]["color"]
		out["flag"] = c.d["sides"][a["side"]]["flag"]
	if t.has("tongue"):
		out["tongue"] = t["tongue"]
	var u: Dictionary = Battle.era(t["type"], c.year())
	if q["owed"] > 0:
		out["morale"] = float(u["morale"]) - c.DEBT_SPIRIT * int(q["owed"])
	if float(q["part"]) < 0.99:
		out["set"] = {"blocks": u["blocks"].map(func(b): return {"id": b["id"], "n": maxi(4, roundi(int(b["n"]) * float(q["part"])))})}
	return out


## Скільки людей у загоні зараз.
static func men(c, q: Dictionary, part := -1.0) -> int:
	var n := 0
	for b in Battle.era(c.troop(q)["type"], c.year())["blocks"]:
		n += int(b["n"])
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
			var q: Dictionary = a["squads"].filter(func(x): return str(x["id"]) == rows[i]["id"])[0]
			var n0 := 0
			var left := 0.0
			for x in sim.forms:                 # разом із частинами, що їх гравець відокремив
				if x != root and _root(x) != root:
					continue
				var fled := int(x.losses.get("fled", 0))
				var fell := -fled - int(x.losses.get("taken", 0))
				for k in x.losses:
					fell += int(x.losses[k])
				left += x.men() + fled * BACK + fell * HEAL[1 if sim.winner == side else 0]
				n0 += x.men() + fled + fell + int(x.losses.get("taken", 0))
			parts[q["id"]] = float(q["part"]) * left / maxf(1.0, n0)
	c.finish_fight(-1 if sim.winner < 0 else sim.winner, parts, lost)


static func _root(x):
	while x.parent != null:
		x = x.parent
	return x


## Шанси того, хто йде: за силою, з поправкою на вали.
static func odds(c) -> float:
	var f: Dictionary = c.s["fight"]
	var b: Dictionary = c.army(f["def"])
	var r: float = c.power(c.army(f["att"])) / maxf(0.1, c.power(b) * (1.15 if b["still"] > 0 and not f["sortie"] else 1.0))
	return 1.0 / (1.0 + pow(r, -3.0))


## Без бою на полі: кості за шансами.
static func auto(c) -> void:
	var f: Dictionary = c.s["fight"]
	var p := odds(c)
	var win := 1 if c.rng.randf() < p else 0
	var close := 1.0 - absf(p - 0.5) * 2.0          # рівний бій — кривавіший
	var parts := {}
	var lost: Array = []
	for x in [c.army(f["att"]), c.army(f["def"])]:
		var won: bool = (x["id"] == f["att"]) == (win == 1)
		for q in x["squads"]:
			var cut: float = c.rng.randf_range(0.14, 0.26) + 0.10 * close if won else c.rng.randf_range(0.36, 0.56)
			parts[q["id"]] = float(q["part"]) * (1.0 - cut)
		if not won and c.rng.randf() < 0.2:
			lost.append(x["id"])
	c.finish_fight(win, parts, lost)

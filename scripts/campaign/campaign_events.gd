extends RefCounted
## Події: на початку кожного ходу з кожною стороною щось стається. Самі події — у data/campaigns/<ключ>_events.json, як їх писати — там-таки, у "how".
## Черга: спершу обіцяне раніше ("later"), тоді заскриптоване ("script"), тоді випадкове з того, що зараз доречне.
## Стан: s["past"] — коли що вже було, s["due"] — що ще прийде, s["notes"] — вчинки сторін, s["flags"] — позначки.

const Envoys := preload("res://scripts/campaign/campaign_envoys.gd")
const WHEN := ["turn", "months", "side", "gold", "holds", "foe_holds", "after", "flag", "not", "mood", "troop", "both", "owed", "all_paid", "still", "home", "marsh", "lead", "near_foe", "room", "xp_max", "town", "ally", "foe_ally", "on", "who", "foe_who", "friend"]
const DO := ["gold", "foe_gold", "army", "all", "squad", "xp", "leave", "join", "foe_join", "mood", "stock", "loot", "spirit", "foe_spirit", "moves", "spy", "feud", "state", "flag", "later", "chance", "trust", "pact", "come", "gone", "walls"]


static func fresh() -> Dictionary:
	return {"past": [{}, {}], "due": [], "notes": [{}, {}], "flags": [[], []], "spy": [-1, -1]}


static func list(c) -> Array:
	return c.d.get("events", [])


static func find(c, id: String) -> Dictionary:
	for e in list(c):
		if e["id"] == id:
			return e
	return {}


## Запам'ятати вчинок: події "after" дивляться, скільки разів і чи давно.
static func note(c, side: int, what: String) -> void:
	var n: Dictionary = c.s["notes"][side]
	n[what] = [int(n.get(what, [0, 0])[0]) + 1, c.s["turn"]]


static func _in(x: float, r: Array) -> bool:
	return x >= float(r[0]) and x <= float(r[1])


# ---------- Коли подія доречна ----------

## Про кого подія: {army, squad, town}; порожньо — зараз не на часі.
static func fit(c, side: int, e: Dictionary) -> Dictionary:
	var w: Dictionary = e.get("when", {})
	var turn: int = c.s["turn"]
	if w.has("side") and int(w["side"]) != side or w.has("turn") and not _in(turn, w["turn"]) or w.has("gold") and not _in(c.s["gold"][side], w["gold"]):
		return {}
	if w.has("months") and not c.month() in w["months"].map(func(x): return int(x)):
		return {}
	if w.has("flag") and not w["flag"] in c.s["flags"][side] or w.has("not") and w["not"] in c.s["flags"][side]:
		return {}
	if not w.get("holds", []).all(func(k): return c.owner(k) == side) or not w.get("foe_holds", []).all(func(k): return c.owner(k) == 1 - side):
		return {}
	for what in w.get("after", {}):
		var n: Array = c.s["notes"][side].get(what, [0, -99])
		if int(n[0]) < int(w["after"][what][0]) or turn - int(n[1]) > int(w["after"][what][1]):
			return {}
	if w.has("ally") and not c.States.ally(c, w["ally"], side) or w.has("foe_ally") and not c.States.ally(c, w["foe_ally"], 1 - side):
		return {}
	for id in w.get("mood", {}):
		if Envoys.deal(c, id, side).is_empty() or not _in(Envoys.state(c, id)["mood"][side], w["mood"][id]):
			return {}
	if w.has("friend") and c.States.state(c, w["friend"])["with"] != int(w.get("with", -1)):
		return {}
	if w.has("who") and not c.armies(side).any(func(a): return a["lead"] == w["who"]) or w.has("foe_who") and not c.armies(1 - side).any(func(a): return a["lead"] == w["foe_who"]):
		return {}
	if w.has("all_paid") and c.armies(side).any(func(a): return a["squads"].any(func(q): return q["owed"] > 0)):
		return {}
	var out := {"army": -1, "squad": -1, "town": ""}
	if w.has("town"):
		var l: Array = c.towns.keys().filter(func(k): return c.owner(k) == side and not c.small(k) and int(c.towns[k]["gold"]) > 0 and c.s["towns"][k]["looted"] == 0 and c.field_foe(k, side).is_empty() and (w["town"] == "any" or w["town"] == k))
		if l.is_empty():
			return {}
		out["town"] = l[c.rng.randi() % l.size()]
	var all: Array = []                      # [армія, загін]
	for a in c.armies(side):
		if a["shut"] or w.has("lead") and a["lead"] == "" or w.has("still") and int(a["still"]) < int(w["still"]) or w.has("room") and a["squads"].size() >= int(c.d["most_squads"]):
			continue
		if w.has("home") and (c.owner(a["at"]) == side) != bool(w["home"]) or w.has("marsh") and not c.place(a["at"]).get("marsh", false):
			continue
		if w.has("on") and c.States.of(c, a["at"]) != w["on"] or w.has("who") and a["lead"] != w["who"]:
			continue
		if w.has("near_foe") and not c.armies(1 - side).any(func(b): return c.sees(side, b) and c.hops(a["at"], b["at"]) <= (2 if c.free else 1)):
			continue
		if not w.get("both", []).all(func(t): return a["squads"].any(func(q): return q["troop"] == t)):
			continue
		for q in a["squads"]:
			if (not w.has("troop") or q["troop"] in w["troop"]) and int(q["owed"]) >= int(w.get("owed", 0)) and int(q["xp"]) <= int(w.get("xp_max", 3)):
				all.append([a, q])
	if all.is_empty():
		return {}
	var x: Array = all[c.rng.randi() % all.size()]
	out["army"] = x[0]["id"]
	out["squad"] = x[1]["id"]
	return out


## Початок ходу сторони: одна подія, не більше.
static func roll(c, side: int) -> void:
	if int(c.s["turn"]) < 1 or c.armies(side).is_empty():
		return
	for q in c.s["due"]:
		if int(q["side"]) == side and int(q["turn"]) <= int(c.s["turn"]):
			c.s["due"].erase(q)
			var e := find(c, q["id"])
			var who := fit(c, side, e)
			if not who.is_empty():
				_happen(c, side, e, who)
				return
			break
	var past: Dictionary = c.s["past"][side]
	var pool: Array = []
	var sum := 0.0
	for e in list(c):
		var script: bool = e.get("script", false)
		if past.has(e["id"]) and (script and not e.has("every") or int(c.s["turn"]) - int(past[e["id"]]) < int(e.get("every", 16))):
			continue
		if not script and float(e.get("weight", 1.0)) <= 0.0:
			continue                             # приходить лише через "later"
		if not script and e.has("options") and int(c.s["turn"]) - int(past.get("_asked", -9)) < 2:
			continue                             # два ходи поспіль питаннями не мучимо
		var who := fit(c, side, e)
		if who.is_empty() or c.s.has("dead") and not e.get("do", {}).has("come") and c.Chronicle.haunted(c, e["title"] + " " + e["text"]):
			continue
		if script:
			_happen(c, side, e, who)
			return
		sum += float(e.get("weight", 1.0))
		pool.append([sum, e, who])
	var dice: float = c.rng.randf() * sum
	for q in pool:
		if dice <= q[0]:
			_happen(c, side, q[1], q[2])
			return


static func _happen(c, side: int, e: Dictionary, who: Dictionary) -> void:
	c.s["past"][side][e["id"]] = c.s["turn"]
	var at := place(c, who)
	if e.has("rumor"):
		c.tell(words(c, e["rumor"], who), 1 - side, "", "event")
	if not e.has("options"):
		var text := words(c, "%s. %s" % [e["title"], e["text"]], who)
		if c.s.has("dead") and e["do"].has("come") and c.Chronicle.haunted(c, text): text = "Підмога. Двір прислав військо, але веде його не той, кого чекали."
		var gist := told(c, side, e["do"])
		act(c, side, e["do"], who)
		c.tell(text + ("" if gist == "" else " (%s)" % gist), side, at, "event")
		return
	c.s["past"][side]["_asked"] = c.s["turn"]
	var q := {"kind": "event", "side": side, "id": e["id"], "army": who["army"], "squad": who["squad"], "town": who["town"], "at": at}
	if side == c.s["human"]:
		c.s["ask"].append(q)
		return
	var l: Array = range(e["options"].size()).filter(func(i): return why_not(c, q, i) == "")
	var pick: int = l[c.rng.randi() % l.size()]
	if e.has("ai") and int(e["ai"]) in l and c.rng.randf() < 0.85: pick = int(e["ai"])
	choose(c, q, pick)


static func place(c, who: Dictionary) -> String:
	return who["town"] if who["town"] != "" else c.army(who["army"]).get("at", "")


## {army} {squad} {town} {place} у тексті — імена в називному відмінку: пиши так, щоб він пасував.
static func words(c, t: String, who: Dictionary) -> String:
	var a: Dictionary = c.army(who["army"])
	var l: Array = a.get("squads", []).filter(func(q): return q["id"] == who["squad"])
	return t.format({"army": c.called(a) if not a.is_empty() else "", "squad": l[0]["name"] if not l.is_empty() else "", "town": c.title(who["town"]) if who["town"] != "" else "", "place": c.title(a["at"]) if not a.is_empty() else ""})


# ---------- Вибір ----------

static func why_not(c, q: Dictionary, i: int) -> String:
	var need := -int(find(c, q["id"])["options"][i].get("do", {}).get("gold", 0))
	return "Бракує грошей" if need > c.s["gold"][q["side"]] else ""


static func choose(c, q: Dictionary, i: int) -> void:
	c.s["ask"].erase(q)
	var e := find(c, q["id"])
	var o: Dictionary = e["options"][i]
	var gist := told(c, q["side"], o.get("do", {}), false)
	var luck := act(c, q["side"], o.get("do", {}), q)
	var end: String = words(c, o.get("tell", o["name"]), q)
	c.tell("%s. %s%s%s" % [e["title"], end, "" if gist == "" else " (%s)" % gist, "" if luck == "" else " " + luck], q["side"], q["at"], "event")


# ---------- Наслідки ----------

static func _shift(l: Array, by: float) -> void:
	for q in l:
		q["part"] = clampf(float(q["part"]) + by, 0.0, 1.0) if by > 0.0 else float(q["part"]) * (1.0 + by)


## З'являється нова армія: at — де (перше вільне зі своїх), lead, squads.
static func _come(c, side: int, v: Dictionary) -> void:
	var at: Array = v["at"]
	if c.s.has("dead"):                      # світ після минулої війни: звичні місця збору можуть бути чужі
		at = at + c.Chronicle._first(c, c.towns.keys().filter(func(k): return c.owner(k) == side and not k in at))
	for k in at:
		if c.owner(k) != side and c.States.friend(c, k) != side or not c.field_foe(k, side).is_empty() or not c.at(k, side).is_empty():
			continue
		var taken: bool = v["lead"] in c.s.get("dead", []) or c.s["armies"].any(func(x): return x["lead"] == v["lead"])          # він уже при війську — полки веде хтось інший
		var b: Dictionary = c.raise(side, k, c._free_lead(side) if taken else v["lead"])
		b["moves"] = int(c.d["points"])
		b["guest"] = true                    # двір прислав понад лік
		for q in v["squads"]: b["squads"].append(c.squad(q["troop"], q.get("name", ""), int(q.get("xp", 1))))
		c.s["lost"] = c.s.get("lost", []).filter(func(n): return n != v["lead"] or n in c.s.get("dead", []))
		return


## Виконати. Повертає, чим скінчилось випадкове ("chance"), словами.
static func act(c, side: int, fx: Dictionary, who: Dictionary) -> String:
	var a: Dictionary = c.army(who["army"])
	var one: Array = a.get("squads", []).filter(func(q): return q["id"] == who["squad"])
	var out := ""
	for k in fx:
		var v = fx[k]
		match k:
			"gold": c.s["gold"][side] = maxi(0, c.s["gold"][side] + int(v))
			"foe_gold": c.s["gold"][1 - side] = maxi(0, c.s["gold"][1 - side] + int(v))
			"army": _shift(a.get("squads", []), float(v))
			"all":
				for b in c.armies(side): _shift(b["squads"], float(v))
			"squad": _shift(one, float(v))
			"xp":
				for q in one: q["xp"] = clampi(int(q["xp"]) + int(v), 0, 3)
			"leave":
				for q in one: a["squads"].erase(q)
			"join":
				if not a.is_empty() and a["squads"].size() < int(c.d["most_squads"]): a["squads"].append(c.squad(v["troop"], v.get("name", ""), int(v.get("xp", 1))))
			"foe_join":
				var l: Array = c.armies(1 - side).filter(func(b): return b["squads"].size() < int(c.d["most_squads"]))
				if not l.is_empty(): l[0]["squads"].append(c.squad(v["troop"], v.get("name", ""), int(v.get("xp", 1))))
			"mood":
				for id in v:
					if not Envoys.deal(c, id, side).is_empty(): Envoys.feel(c, side, id, int(v[id]))
			"stock":
				for id in v: Envoys.state(c, id)["stock"] = clampi(int(Envoys.state(c, id)["stock"]) + int(v[id]), 0, int(Envoys.land(c, id)["n"]))
			"loot":
				if who["town"] != "": c.s["towns"][who["town"]]["looted"] = maxi(int(v), c.s["towns"][who["town"]]["looted"])
			"spirit":
				if not a.is_empty(): a["zeal"] = [int(v[0]), int(c.s["turn"]) + int(v[1]) - 1]
			"foe_spirit":
				for b in c.armies(1 - side): b["zeal"] = [int(v[0]), int(c.s["turn"]) + int(v[1]) - 1]
			"moves":
				if not a.is_empty(): a["moves"] = maxi(0, int(a["moves"]) + int(v) * (int(c.d["points"]) / 3))
			"spy":
				c.s["spy"][side] = int(c.s["turn"]) + int(v) - 1
			"state":
				for id in v:
					c.States.feel(c, id, side, int(v[id][0]))
					c.States.feel(c, id, 1 - side, int(v[id][1]))
			"feud": c.Deeds.stir(c, int(v))
			"trust": c.Court.trust(c, side, int(v))
			"pact": c.States.join_now(c, v, side)
			"come": _come(c, side, v)
			"walls":
				for id in v: c.s["towns"][id]["loyal"] = int(c.s["towns"][id]["loyal"]) + int(v[id])
			"gone":
				for b in c.armies(side):
					if b["lead"] == v: b["lead"] = ""
				c.s["lost"] = c.s.get("lost", []) + [v]
			"flag":
				if not v in c.s["flags"][side]: c.s["flags"][side].append(v)
			"later": c.s["due"].append({"side": side, "turn": int(c.s["turn"]) + int(v["turns"]), "id": v["id"]})
			"chance":
				var good: bool = c.rng.randf() < float(v["p"])
				var part: Dictionary = v["yes" if good else "no"]
				var gist := told(c, side, part.get("do", {}), false)
				act(c, side, part.get("do", {}), who)
				out = words(c, part.get("tell", ""), who) + ("" if gist == "" else " (%s)" % gist)
	c._sweep()
	c.look()
	return out


## Наслідки словами — для кнопок і новин. Рахує сам, тож напис не розійдеться з ділом.
static func told(c, side: int, fx: Dictionary, luck := true) -> String:
	var l: Array = []
	for k in fx:
		var v = fx[k]
		match k:
			"gold": l.append("скарбниця %+d" % int(v))
			"foe_gold": l.append("скарбниця ворога %+d" % int(v))
			"army": l.append("людей в армії %+d%%" % roundi(float(v) * 100.0))
			"all": l.append("людей у всіх арміях %+d%%" % roundi(float(v) * 100.0))
			"squad": l.append("людей у загоні %+d%%" % roundi(float(v) * 100.0))
			"xp": l.append("загін набирається досвіду")
			"leave": l.append("загін піде зовсім")
			"join": l.append("до армії стане загін: %s" % v.get("name", c.d["troops"][v["troop"]]["name"]))
			"foe_join": l.append("до ворога стане загін: %s" % v.get("name", c.d["troops"][v["troop"]]["name"]))
			"mood":
				for id in v:
					if not Envoys.deal(c, id, side).is_empty(): l.append("%s: ставлення %+d" % [Envoys.land(c, id)["name"], int(v[id])])
			"stock":
				for id in v: l.append("%s: вільних полків %+d" % [Envoys.land(c, id)["name"], int(v[id])])
			"loot": l.append("%d %s без доходу з міста" % [int(v), "хід" if int(v) == 1 else ("ходи" if int(v) < 5 else "ходів")])
			"spirit": l.append("дух армії %+d, ходів: %d" % [int(v[0]), int(v[1])])
			"foe_spirit": l.append("дух ворога %+d, ходів: %d" % [int(v[0]), int(v[1])])
			"moves": l.append("кроків %+d цього ходу" % (int(v) * (int(c.d["points"]) / 3)) if int(v) > -9 else "цього ходу армія стоїть")
			"spy": l.append("видно всі ворожі армії, ходів: %d" % int(v))
			"state":
				for id in v:
					var who: String = c.States.find(c, id)["name"]
					if int(v[id][0]) != 0: l.append("%s: довіра %+d" % [who, int(v[id][0])])
					if int(v[id][1]) != 0: l.append("%s: до ворога %+d" % [who, int(v[id][1])])
			"feud": l.append("ворожнеча швейцарців і ландскнехтів %s" % ("росте" if int(v) > 0 else "вщухає"))
			"trust": l.append("довіра двору %+d" % int(v))
			"pact": l.append("%s стає нашим союзником" % c.States.find(c, v)["name"])
			"come": l.append("приходить %s, загонів: %d" % [v["lead"], v["squads"].size()])
			"walls":
				for id in v: l.append("%s: мури %+d" % [c.title(id), int(v[id]) * 2])
			"gone": l.append("%s лишає військо" % v)
			"later": l.append(v.get("hint", "про це ще нагадають"))
			"chance":
				if luck:
					var no := told(c, side, v["no"].get("do", {}))
					var yes := told(c, side, v["yes"].get("do", {}))
					l.append("%d%%: %s; інакше: %s" % [roundi(float(v["p"]) * 100.0), yes if yes != "" else "без наслідків", no if no != "" else "без наслідків"])
	return ", ".join(l)


## Перевірка файлу подій: одруки в ключах, посилання в нікуди, чи є завжди безплатний вибір.
static func check(c) -> Array:
	var bad: Array = []
	var ids := {}
	for e in list(c):
		if ids.has(e["id"]): bad.append("%s: двічі" % e["id"])
		ids[e["id"]] = true
	for e in list(c):
		for k in e.get("when", {}):
			if not k in WHEN: bad.append("%s: умова %s" % [e["id"], k])
		if not e.has("options") and not e.has("do"): bad.append("%s: нічого не робить" % e["id"])
		var all: Array = e.get("options", []).map(func(o): return o.get("do", {})) + [e.get("do", {})]
		if e.has("options") and all.slice(0, -1).all(func(x): return int(x.get("gold", 0)) < 0): bad.append("%s: без грошей вибрати нічого" % e["id"])
		while not all.is_empty():
			var fx: Dictionary = all.pop_back()
			for k in fx:
				if not k in DO: bad.append("%s: наслідок %s" % [e["id"], k])
			if fx.has("chance"): all.append_array([fx["chance"]["yes"].get("do", {}), fx["chance"]["no"].get("do", {})])
			if fx.has("pact") and c.States.find(c, fx["pact"]).is_empty(): bad.append("%s: нема держави %s" % [e["id"], fx["pact"]])
			for at in fx.get("come", {}).get("at", []) + fx.get("walls", {}).keys():
				if not c.towns.has(at): bad.append("%s: нема міста %s" % [e["id"], at])
			for q in fx.get("come", {}).get("squads", []):
				if not c.d["troops"].has(q["troop"]): bad.append("%s: нема війська %s" % [e["id"], q["troop"]])
			if fx.has("later") and not ids.has(fx["later"]["id"]): bad.append("%s: нема події %s" % [e["id"], fx["later"]["id"]])
			for k in ["join", "foe_join"]:
				if fx.has(k) and not c.d["troops"].has(fx[k]["troop"]): bad.append("%s: нема війська %s" % [e["id"], fx[k]["troop"]])
			for id in fx.get("state", {}):
				if c.States.find(c, id).is_empty(): bad.append("%s: нема держави %s" % [e["id"], id])
			for k in ["mood", "stock"]:
				for id in fx.get(k, {}):
					if Envoys.land(c, id).is_empty(): bad.append("%s: нема землі %s" % [e["id"], id])
	return bad

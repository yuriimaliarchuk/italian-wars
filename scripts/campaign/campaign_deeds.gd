extends RefCounted
## Вчинки на карті: полонені, доля взятого міста, плюндрування, режими армії, підкріплення, вдача полководців, хто що бачить.
## Стан лежить у c.s, числа — у "deeds" і "traits" файлу кампанії. Рішення гравця чекають у c.s["ask"]; комп'ютер вирішує тут-таки.

const HIDE := 8                  # коло таких мурів завжди людно
const MODES := {
	"": ["Звичайний хід", ""],
	"march": ["Марш-кидок", "Ще два кроки цього ходу, та якщо дійде до бою, люди вийдуть на поле втомлені."],
	"camp": ["Табір", "Армія стає й окопується: рови, вози, більше укріплень у бою, пошарпані загони потроху гояться. Ходити сьогодні вже не зможе."],
	"ambush": ["Засідка", "Армія ховається при дорозі. Ворог її не бачить, а як наступить — битись йому розгубленим. Ходити сьогодні вже не зможе. Коло великих міст (мури від %d) не сховаєшся." % HIDE]}


static func num(c, what: String) -> float:
	return float(c.d["deeds"][what])


# ---------- Полководці ----------

static func book(c, lead: String) -> Dictionary:
	if not c.s["lead"].has(lead):
		c.s["lead"][lead] = {"got": []}
	return c.s["lead"][lead]


static func has(c, a: Dictionary, trait_id: String) -> bool:
	return a["lead"] != "" and trait_id in book(c, a["lead"])["got"]


## Ще один вчинок того самого роду; набралось досить — це вже вдача.
static func mark(c, a: Dictionary, trait_id: String, by := 1) -> void:
	if a.is_empty() or a["lead"] == "":
		return
	var b := book(c, a["lead"])
	b[trait_id] = maxi(0, int(b.get(trait_id, 0)) + by)
	var t: Dictionary = c.d["traits"][trait_id]
	if int(b[trait_id]) >= int(t["need"]) and not trait_id in b["got"]:
		b["got"].append(trait_id)
		if t.has("not"):
			b["got"].erase(t["not"])
		c.tell("%s тепер «%s». %s" % [a["lead"], t["name"], t["text"]], a["side"])


## Як платня цього ходу позначилась на славі полководця.
static func paid(c, a: Dictionary) -> void:
	if a["lead"] == "":
		return
	var b := book(c, a["lead"])
	if a["squads"].any(func(q): return q["owed"] > 0):
		b["payer"] = 0
		mark(c, a, "miser")
	else:
		b["miser"] = 0
		mark(c, a, "payer")


## Надбавка до духу всієї армії в бою.
static func spirit(c, a: Dictionary) -> float:
	var n: float = c.Heroes.gift(c, a, "spirit")
	if a["lead"] != "":
		for t in book(c, a["lead"])["got"]:
			n += float(c.d["traits"][t].get("spirit", 0.0))
	if a["mode"] == "march":
		n -= num(c, "march_spirit")
	if a.has("zeal") and int(a["zeal"][1]) >= int(c.s["turn"]):      # подія підняла чи прибила дух
		n += int(a["zeal"][0])
	if a["dread"] > 0:
		n -= num(c, "dread_spirit")
	return n


# ---------- Режими ----------

static func may_mode(c, a: Dictionary, m: String) -> bool:
	return a["mode"] == "" and not a["shut"] and a["moves"] == int(a.get("full", c.d["points"])) and c.s["fight"].is_empty() \
		and (m != "ambush" or c.owner(a["at"]) != 1 - a["side"] and int(c.place(a["at"])["walls"]) < HIDE)


static func set_mode(c, a: Dictionary, m: String) -> bool:
	if not may_mode(c, a, m):
		return false
	a["mode"] = m
	if m == "march":
		a["moves"] += int(num(c, "march"))
	else:
		a["moves"] = 0
	return true


# ---------- Хто що бачить ----------

## Міста, де видно ворожі армії: свої й сусідні з ними та все за дві дороги від своїх армій.
static func eyes(c, side: int) -> Dictionary:
	if c.free:
		return c.Field.eyes(c, side)
	var out := {}
	if int(c.s["spy"][side]) >= int(c.s["turn"]):      # вивідали, де хто стоїть
		for b in c.armies(1 - side):
			out[b["at"]] = true
	for k in c.towns:
		if c.States.friend(c, k) == side:       # союзник показує своє місто, а не що довкола
			out[k] = true
		if c.owner(k) == side:
			out[k] = true
			for w in c.ways[k]:
				out[w[0]] = true
	for a in c.armies(side):
		for k in c.towns:
			if c.hops(a["at"], k) <= 2:
				out[k] = true
	return out


static func seen(c, side: int, b: Dictionary, see: Dictionary) -> bool:
	if side < 0 or b["side"] == side:
		return true
	if b["mode"] == "ambush":
		return c.at(b["at"], side).size() > 0
	return see.has(b["at"])


# ---------- Підкріплення ----------

## Хто встигне на поле: найдужча армія із сусіднього міста (не вся, а передові загони) або свої, зачинені тут-таки за мурами.
static func aid(c, side: int, k: String, but: int) -> Dictionary:
	var best := {}
	for a in c.armies(side):
		if a["id"] == but or a["squads"].is_empty():
			continue
		var near: bool = a["at"] == k          # за мурами чи друга армія тут-таки
		if not near and not a["shut"] and a["mode"] != "ambush" and c.may_enter(k, side):
			near = c.Field.far(c, a["at"], k) <= c.Field.HELP if c.free else c.ways[a["at"]].any(func(w): return w[0] == k and not c.road_shut(w[1]))
		if near and (best.is_empty() or c.power(a) > c.power(best)):
			best = a
	if best.is_empty():
		return {}
	var l: Array = best["squads"].filter(func(q): return c.troop(q)["type"] != "battery")
	l.sort_custom(func(x, y): return float(c.troop(x)["power"]) * float(x["part"]) > float(c.troop(y)["power"]) * float(y["part"]))
	return {"army": best["id"], "squads": l.slice(0, int(num(c, "aid"))).map(func(q): return q["id"])}


static func aid_squads(c, side_of_fight: int) -> Array:
	var x: Dictionary = c.s["fight"]["aid"][side_of_fight]
	if x.is_empty() or c.army(x["army"]).is_empty():
		return []
	return c.army(x["army"])["squads"].filter(func(q): return q["id"] in x["squads"])


## Чи є кому йти на піки: самі стрільці, кіннота й гармати чужого поля не беруть.
static func has_foot(c, l: Array) -> bool:
	return l.any(func(q): return c.Bridge.arm(c.troop(q)["type"]) == "foot")


## Чого варта армія в наступі.
static func push(c, a: Dictionary, k: String) -> float:
	var x := aid(c, a["side"], k, a["id"])
	var help: Array = c.army(x["army"])["squads"].filter(func(q): return q["id"] in x["squads"]) if not x.is_empty() else []
	return (c.power(a) + c.sum(help) * num(c, "aid_worth")) * (1.0 if has_foot(c, a["squads"] + help) else num(c, "footless"))


## Скільки сили додасть підмога. Вага — із 84 справжніх боїв 30.12.2026 (tests/campaign.tscn --real).
static func aid_power(c, side: int, k: String, but: int) -> float:
	var x := aid(c, side, k, but)
	if x.is_empty():
		return 0.0
	return c.sum(c.army(x["army"])["squads"].filter(func(q): return q["id"] in x["squads"])) * num(c, "aid_worth")


# ---------- Погана війна ----------
# Швейцарці й ландскнехти полонених одне в одного не брали: це звалось schlechter Krieg. Числа — "bad_war" у файлі кампанії.

const RIVALS := ["swiss", "lands"]


## Чи зійдуться в цьому бою швейцарці з ландскнехтами. Домовились про полон — це звичайний бій.
static func bad_war(c) -> bool:
	var f: Dictionary = c.s["fight"]
	if f.is_empty() or f.has("truce"):
		return false
	var has := func(i: int, kind: String) -> bool:
		return (c.army(f["att" if i == 0 else "def"])["squads"] + aid_squads(c, i)).any(func(q): return q["troop"] == kind)
	return has.call(0, "swiss") and has.call(1, "lands") or has.call(0, "lands") and has.call(1, "swiss")


## Давня кров: зростає з кожною різаниною, спадає з часом.
static func feud(c) -> int:
	return clampi(int(c.s["feud"][0]) - (int(c.s["turn"]) - int(c.s["feud"][1])) / int(c.d["bad_war"]["cool"]), 0, 3)


static func stir(c, by: int) -> void:
	c.s["feud"] = [clampi(feud(c) + by, 0, 3), int(c.s["turn"])]


## Дух загону, що бачить перед собою тих самих.
static func hate(c, q: Dictionary) -> float:
	return float(c.d["bad_war"]["spirit"]) + float(c.d["bad_war"]["feud_spirit"]) * feud(c) if q["troop"] in RIVALS and bad_war(c) else 0.0


static func truce_cost(c) -> int:
	return int(c.d["bad_war"]["truce"]) + int(c.d["bad_war"]["feud_truce"]) * feud(c)


static func truce(c, side: int) -> bool:
	if not bad_war(c) or c.s["gold"][side] < truce_cost(c):
		return false
	c.s["gold"][side] -= truce_cost(c)
	c.s["fight"]["truce"] = side
	c.tell("Капітани швейцарців і ландскнехтів домовились: полонених цього разу братимуть. Платила %s." % c.d["sides"][side]["name"], -1, c.s["fight"]["at"], "fight")
	return true


## Бій скінчено: розбиті швейцарці чи ландскнехти гинуть майже всі. Міняє частки, вертає силу, за яку не буде викупу.
static func no_quarter(c, win: int, parts: Dictionary) -> float:
	if win < 0 or not bad_war(c):
		return 0.0
	var rule: Dictionary = c.d["bad_war"]
	var f: Dictionary = c.s["fight"]
	var at: String = f["at"]
	var grave := 0.0
	for i in 2:                              # 0 — хто йшов
		var beaten: bool = (i == 0) == (win == 0)
		var a: Dictionary = c.army(f["att" if i == 0 else "def"])
		for q in a["squads"] + aid_squads(c, i):
			if not q["troop"] in RIVALS or q["id"] in f.get("safe", []):
				continue
			var left: float = float(parts.get(q["id"], q["part"])) * float(rule["lost" if beaten else "won"])
			if beaten:
				grave += c.sum([q]) * (1.0 - left / maxf(0.01, float(q["part"])))
			parts[q["id"]] = left
		if beaten:
			c.Events.note(c, a["side"], "slain")
			c.Events.note(c, 1 - a["side"], "slew")
			for l in c.Envoys.lands(c):          # удома знають, хто їх вирізав
				if l["troop"] in RIVALS and (a["squads"] + aid_squads(c, i)).any(func(q): return q["troop"] == l["troop"]):
					c.Envoys.feel(c, 1 - a["side"], l["id"] if not l["sides"][1 - a["side"]].is_empty() else "", int(rule["mood"]))
	stir(c, 1)
	c.tell("Погана війна: швейцарці й ландскнехти полону не брали. Кого розбили, того й добили.", -1, at, "fight")
	return grave


# ---------- Плюндрування ----------

static func why_not_raid(c, a: Dictionary, k: String) -> String:
	if a["shut"] or a["mode"] in ["camp", "ambush"]:
		return "Армія нікуди не йде"
	if c.owner(k) != 1 - a["side"] or int(c.towns[k]["gold"]) <= 0:
		return "Нема чого брати"
	var w: Array = c.around(a["at"]).filter(func(x): return x[0] == k and (c.free or not c.road_shut(x[1])))
	if w.is_empty() or not c.may_enter(k, a["side"]):
		return "Туди не дістати"
	if a["moves"] < (4 if c.free else c.States.toll(c, a["side"], a["at"], k, w[0][1])):
		return "Бракує кроків"
	if c.s["towns"][k]["looted"] > 0:
		return "Там уже все винесли"
	if not c.known_foe(k, a["side"]).is_empty():
		return "Там стоїть вороже військо"
	return ""


## Кінні роз'їзди палять околиці: трохи грошей нам, кілька ходів без доходу їм. Армія вертається, де стояла.
static func raid(c, a: Dictionary, k: String) -> bool:
	if why_not_raid(c, a, k) != "" or not c.idle():
		return false
	c.s["raided"][a["side"]] = c.s["turn"]
	a["moves"] = 0                            # поки роз'їзди вернуться, хід минув
	a["still"] = 0
	if not c.field_foe(k, a["side"]).is_empty():
		c.tell("Роз'їзди наскочили біля міста %s на вороже військо й ледь утекли." % c.title(k), a["side"])
		c.scout(a["side"], k)
		return true
	var got := roundi(int(c.towns[k]["gold"]) * num(c, "raid") * c.Lore.num(c, a["side"], "rob", true) * (1.5 if has(c, a, "burner") else 1.0))
	c.s["gold"][a["side"]] += got
	c.s["towns"][k]["looted"] = int(num(c, "raid_turns"))
	c.Feed.ruin(c, k, 0.45)
	c.tell("%s спустошує околиці міста %s: здобич %d." % [c.called(a), c.title(k), got], -1, k, "fire")
	c.news.append({"at": k, "kind": "fire"})
	mark(c, a, "burner")
	c.Events.note(c, a["side"], "raid")
	return true


# ---------- Полонені ----------

## Після перемоги. fell — скільки сили втратив переможений.
static func captives(c, won: Dictionary, beaten: int, side: int, fell: float, bonus := 0.0) -> void:
	var worth := roundi(fell * num(c, "ransom") + bonus)
	if won.is_empty() or worth < 3:
		return
	var q := {"kind": "spoils", "side": side, "army": won["id"], "foe": beaten, "worth": worth, "at": won["at"]}
	if side == c.s["human"]:
		c.s["ask"].append(q)
	else:
		var low: bool = won["squads"].any(func(x): return float(x["part"]) < 0.7)
		choose(c, q, "kill" if c.s["grim"][side] or c.rng.randf() < 0.12 else ("ransom" if c.Court.spare(c, side) < c.pay_of(side) or not low else "recruit"))


## Скільки людей додасть переманювання: та сама частка кожному найманому загонові.
static func recruit_share(c, q: Dictionary) -> float:
	var l := _hired(c, c.army(q["army"]))
	return clampf(float(q["worth"]) * num(c, "recruit") / maxf(1.0, l.reduce(func(x, y): return x + float(c.troop(y)["power"]), 0.0)), 0.0, 0.35)


static func _hired(c, a: Dictionary) -> Array:
	return a.get("squads", []).filter(func(x): return c.troop(x)["temper"] != "noble" and float(x["part"]) < 1.0)


# ---------- Взяте місто ----------

static func captured(c, a: Dictionary, k: String) -> void:
	var q := {"kind": "town", "side": a["side"], "army": a["id"], "at": k}
	if a["side"] == c.s["human"]:
		c.s["ask"].append(q)
	else:
		var gold: int = c.Court.spare(c, a["side"])
		var pay: int = c.pay_of(a["side"])
		choose(c, q, "sack" if gold < pay * 0.4 else ("tribute" if gold < pay * 2.5 else "spare"))


static func town_gold(c, k: String, how: String) -> int:
	return roundi(int(c.towns[k]["gold"]) * {"sack": num(c, "sack"), "tribute": num(c, "tribute"), "spare": 0.0}[how] * (0.5 if c.s["towns"][k]["looted"] > 0 else 1.0))


## Виконати рішення: чи то щойно вибрав гравець, чи комп'ютер.
static func choose(c, q: Dictionary, how: String) -> void:
	c.s["ask"].erase(q)
	var side: int = q["side"]
	var a: Dictionary = c.army(q["army"])
	c.Events.note(c, side, how)
	if q["kind"] == "town":
		var t: Dictionary = c.s["towns"][q["at"]]
		c.s["gold"][side] += town_gold(c, q["at"], how)
		match how:
			"sack":
				t["looted"] = int(num(c, "sack_turns"))
				c.Feed.ruin(c, q["at"], 0.1)
				for x in a.get("squads", []):
					x["owed"] = 0
					x["ask"] = false
				c.tell("%s віддано на грабунок: здобич %d, борги війську прощено." % [c.title(q["at"]), town_gold(c, q["at"], how)], -1, q["at"], "fire")
				c.news.append({"at": q["at"], "kind": "fire"})
				c.States.shame(c, side)
				c.Home.burn(c, q["at"])
				mark(c, a, "burner")
			"tribute":
				c.Feed.ruin(c, q["at"], 0.7)
				c.tell("%s платить контрибуцію: %d." % [c.title(q["at"]), town_gold(c, q["at"], how)], side)
			"spare":
				t["loyal"] = 1
				c.tell("%s помилувано. Городяни самі стануть на мури." % c.title(q["at"]), side)
		return
	var foe: Dictionary = c.army(q["foe"])
	match how:
		"ransom":
			c.s["gold"][side] += int(q["worth"])
			c.s["gold"][1 - side] = maxi(0, c.s["gold"][1 - side] - int(q["worth"]) / 2)
			for x in foe.get("squads", []):
				x["part"] = minf(1.0, float(x["part"]) + num(c, "ransom_back"))
			c.tell("Полонених відпущено за викуп: %d." % int(q["worth"]))
		"recruit":
			var by := recruit_share(c, q)
			for x in _hired(c, a):
				x["part"] = minf(1.0, float(x["part"]) + by)
			c.tell("Частина полонених перейшла на службу: %s." % c.called(a) if not a.is_empty() else "Полонені розійшлись.", side)
		"kill":
			for x in foe.get("squads", []):
				x["part"] = float(x["part"]) * 0.88
			if not foe.is_empty():
				foe["dread"] = 4
			c.s["grim"][1 - side] = not c.s["grim"][side]      # помстились — квити
			c.s["grim"][side] = false
			c.tell("Полонених страчено. " + ("Ворог наляканий, та помститься за першої нагоди." if c.s["grim"][1 - side] else "Кров за кров."))
	c._sweep()

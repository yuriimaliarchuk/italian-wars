extends RefCounted
## Держави, що стоять осторонь: Венеція, Савойя, Папа. Війська на карту не виводять, та їхня дружба дає гроші, дорогу й очі.
## Союзник — той, кому довіряють понад "need" і більше за іншого; впала довіра нижче "leave" — союзу кінець.
## Вдача: "balance" боїться того, хто забрав усі міста мети; "strong" тягнеться до того, хто тримає Мілан.
## Числа — "states" і "pacts" у файлі кампанії. Стан — c.s["states"][держава]: with — чий союзник (-1 нічий), mood, bid — посол цього ходу.

const Envoys := preload("res://scripts/campaign/campaign_envoys.gd")
const GIFT := -1                 # самі дарунки
const SLUR := -2                 # очорнити ворога


static func list(c) -> Array:
	return c.d.get("states", [])


static func find(c, id: String) -> Dictionary:
	for q in list(c):
		if q["id"] == id:
			return q
	return {}


static func state(c, id: String) -> Dictionary:
	return c.s["states"][id]


static func num(c, what: String) -> float:
	return float(c.d["pacts"][what])


static func fresh(c) -> Dictionary:
	var out := {}
	for q in list(c):
		out[q["id"]] = {"with": int(q["with"]), "mood": q["mood"].map(func(x): return int(x)), "bid": [{}, {}], "set": int(q.get("since", 0))}
	return out


## Чия це земля; порожньо — нічия або воюючих.
static func of(c, k: String) -> String:
	if not c.towns.has(k):                     # поле — чиє найближче місто, якщо воно справді поруч
		var p: Dictionary = c.place(k)
		return of(c, p["near"]) if float(p["way"]) < 80.0 else ""
	if c.owner(k) < 0:
		for q in list(c):
			if k in q["towns"]: return q["id"]
	return ""


## Союзник якої сторони тримає це місто; -1 — нічий.
static func friend(c, k: String) -> int:
	var id := of(c, k)
	return int(state(c, id)["with"]) if id != "" else -1


static func ally(c, id: String, side: int) -> bool:
	return state(c, id)["with"] == side


static func feel(c, id: String, side: int, by: int) -> void:
	var m: Array = state(c, id)["mood"]
	m[side] = clampi(m[side] + by, 0, 100)


## Гроші від союзників: [[хто, скільки], …].
static func gold(c, side: int) -> Array:
	return list(c).filter(func(q): return ally(c, q["id"], side)).map(func(q): return [q["name"], roundi(int(q["gold"]) * whole(c, q))])


## Яка частка земель князя ще в його руках.
static func whole(c, q: Dictionary) -> float:
	if not c.d["pacts"].get("take", false) or q["towns"].is_empty():
		return 1.0
	return float(q["towns"].filter(func(k): return c.owner(k) < 0).size()) / q["towns"].size()


## Кому дістанеться взяте місто: землю союзного князя вертають князеві.
static func heir(c, k: String, side: int) -> int:
	if c.d["pacts"].get("take", false):
		for q in list(c):
			if k in q["towns"] and ally(c, q["id"], side): return -1
	return side


## Княже місто боронить своя залога.
static func guard(c, k: String) -> int:
	return 1 if c.d["pacts"].get("take", false) and c.owner(k) < 0 else 0


## Скільки кроків коштує дорога цій стороні; 99 — не пустять.
static func toll(c, side: int, a: String, b: String, kind: String, cost := 0) -> int:
	if cost == 0: cost = int(c.d["road"][kind]["cost"])
	if kind == "pass":
		for q in list(c):
			if q.get("gate", false) and (a in q["towns"] or b in q["towns"] or c.free and (c.place(a).get("near", "") in q["towns"] or c.place(b).get("near", "") in q["towns"])):
				if ally(c, q["id"], side): return cost - 1
				if ally(c, q["id"], 1 - side): return 99
	return cost


# ---------- Посли ----------

static func price(c, id: String, tier: int) -> int:
	match tier:
		GIFT: return Envoys.num(c, "gift")
		SLUR: return int(num(c, "slur"))
	return int(find(c, id)["fee"]) + int(Envoys.tiers(c)[tier]["gift"])


## Держави гроші купують гірше, ніж найманців: дарунки важать половину.
static func weight(c, side: int, id: String, tier: int) -> int:
	return int(state(c, id)["mood"][side]) + int(Envoys.tiers(c)[tier]["pull"]) / 2


## Чи вистачить слова на союз; порожньо — вистачить.
static func doubt(c, side: int, id: String, tier: int) -> String:
	var t := state(c, id)
	if c.d["pacts"].has("calm") and int(c.s["turn"]) < int(t.get("set", 0)):
		return "ще зважують, не до %d-го ходу" % (int(t["set"]) + 1)
	var w := weight(c, side, id, tier)
	if w < int(num(c, "need")):
		return "довіра %d, треба %d" % [w, int(num(c, "need"))]
	if t["with"] == 1 - side and w < int(t["mood"][1 - side]) + int(num(c, "steal")):
		return "нинішньому союзникові вірять більше"
	return ""


static func why_not(c, side: int, id: String, tier: int) -> String:
	if not state(c, id)["bid"][side].is_empty():
		return "Посол уже в дорозі"
	if tier >= 0 and ally(c, id, side):
		return "Союз уже є"
	if c.s["gold"][side] < price(c, id, tier):
		return "Бракує грошей"
	return ""


static func send(c, side: int, id: String, tier: int) -> bool:
	if why_not(c, side, id, tier) != "":
		return false
	var cost := price(c, id, tier)
	c.s["gold"][side] -= cost
	state(c, id)["bid"][side] = {"tier": tier, "gold": cost}
	return true


static func recall(c, side: int, id: String) -> void:
	var t := state(c, id)
	c.s["gold"][side] += int(t["bid"][side].get("gold", 0))
	t["bid"][side] = {}


static func settle(c) -> void:
	for q in list(c):
		var id: String = q["id"]
		var t := state(c, id)
		var line: Array = []
		for side in 2:
			var b: Dictionary = t["bid"][side]
			if b.is_empty():
				continue
			match int(b["tier"]):
				GIFT:
					feel(c, id, side, Envoys.num(c, "gift_mood"))
					c.tell("%s: дарунки прийнято, довіра тепер %d." % [q["name"], t["mood"][side]], side, q["towns"][0] if not q["towns"].is_empty() else "", "envoy")
				SLUR:
					if c.rng.randf() < num(c, "caught"):
						feel(c, id, side, int(num(c, "slur_mood")))
						c.tell("%s: наклеп розкрито, і соромно тепер нам." % q["name"], side, "", "envoy")
						c.tell("%s: посол ворога зводив на нас наклеп, його викрили." % q["name"], 1 - side, "", "envoy")
					else:
						feel(c, id, 1 - side, int(num(c, "slur_mood")))
						c.tell("%s: про ворога там тепер думають гірше." % q["name"], side, "", "envoy")
				_: line.append(side)
		line.sort_custom(func(x, y): return weight(c, x, id, int(t["bid"][x]["tier"])) > weight(c, y, id, int(t["bid"][y]["tier"])))
		var done := false
		for side in line:
			var tier := int(t["bid"][side]["tier"])
			var gift := int(Envoys.tiers(c)[tier]["gift"])
			var no := doubt(c, side, id, tier) if not done else "ворог дав більше"
			if no == "":
				done = true
				feel(c, id, side, gift / 2)
				_side_with(c, q, side)
			else:
				c.s["gold"][side] += int(q["fee"])
				feel(c, id, side, gift / 2)
				c.tell("%s відмовляє: %s. Гроші вернулись%s." % [q["name"], no, ", дарунки — ні" if gift > 0 else ""], side, "", "envoy")
		t["bid"] = [{}, {}]
		_drift(c, q, t)
		if t["with"] < 0:
			continue
		var was: int = t["with"]
		if c.d["pacts"].has("flip") and int(t["mood"][1 - was]) >= 50 and int(t["mood"][was]) + int(num(c, "flip")) < int(t["mood"][1 - was]):
			_flip(c, q)
		elif int(t["mood"][was]) < int(num(c, "leave")):
			_part(c, q)


static func _side_with(c, q: Dictionary, side: int) -> void:
	if state(c, q["id"])["with"] == 1 - side:
		_part(c, q)
	state(c, q["id"])["with"] = side
	state(c, q["id"])["set"] = int(c.s["turn"]) + int(c.d["pacts"].get("calm", 0))
	if c.d["pacts"].get("take", false):
		for k in q["towns"]:                 # зайняте вертаємо новому другові
			if c.owner(k) == side: c.s["towns"][k]["owner"] = -1
	c.tell("%s стає на бік: %s." % [q["name"], c.d["sides"][side]["name"]], -1, q["towns"][0] if not q["towns"].is_empty() else "", "envoy")
	c.look()


## Князь переходить до ворога просто серед війни, і його військо разом із ним.
static func _flip(c, q: Dictionary) -> void:
	var was: int = state(c, q["id"])["with"]
	var own: Array = c.armies(was).filter(func(a): return a["squads"].all(func(x): return x.get("host", "") == q["id"]))
	for a in own: a["side"] = 1 - was
	c.tell("%s міняє бік! Учора союзник, сьогодні ворог: %s." % [q["name"], c.d["sides"][1 - was]["name"]], -1, q["towns"][0], "envoy")
	_side_with_quiet(c, q, was, own)
	for a in own:
		a["shut"] = false
		if c.s["armies"].has(a) and not c.field_foe(a["at"], a["side"]).is_empty(): c._retreat(a)          # учорашні друзі стоять у тому ж таборі


static func _side_with_quiet(c, q: Dictionary, was: int, keep: Array) -> void:
	state(c, q["id"])["with"] = 1 - was
	state(c, q["id"])["set"] = int(c.s["turn"]) + int(c.d["pacts"].get("calm", 0))
	for a in c.s["armies"]:
		if not a in keep: a["squads"] = a["squads"].filter(func(x): return x.get("ally", "") != q["id"])
	for k in q["towns"]:                     # що зайняв новий друг, те він вертає
		if c.owner(k) == 1 - was: c.s["towns"][k]["owner"] = -1
	c._sweep()
	c.look()


## Союзу кінець: допоміжні загони вертаються додому.
static func _part(c, q: Dictionary) -> void:
	var t := state(c, q["id"])
	var was: int = t["with"]
	t["with"] = -1
	c.tell("%s більше не союзник. Утратила: %s." % [q["name"], c.d["sides"][was]["name"]], -1, q["towns"][0] if not q["towns"].is_empty() else "", "envoy")
	for a in c.s["armies"]:
		a["squads"] = a["squads"].filter(func(x): return x.get("ally", "") != q["id"])
	c._sweep()
	c.look()


## Довіра сама вертається до звичної, а тоді — вдача держави.
static func _drift(c, q: Dictionary, t: Dictionary) -> void:
	for side in 2:
		if int(c.s["turn"]) % 3 == 0:
			t["mood"][side] = int(move_toward(float(t["mood"][side]), float(q["mood"][side]), 1.0))
		if q["soul"] == "balance" and c.d["goal"]["towns"].all(func(k): return c.owner(k) == side):
			feel(c, q["id"], side, -1)
		if q["soul"] == "wind":                  # куди вітер: хто щойно виграв битву, до того й хиляться
			var n: Array = c.s["notes"][side].get("win", [0, -9])
			if int(n[1]) == int(c.s["turn"]):
				feel(c, q["id"], side, int(num(c, "wind")))
				feel(c, q["id"], 1 - side, -int(num(c, "wind")))
		if q["soul"] == "strong" and c.owner(c.d["court"].get("seat", "milan")) == side:
			feel(c, q["id"], side, 1)


# ---------- Чужа земля ----------

## Кінець ходу сторони: хто став на чужій землі, той топче чужі поля; у ворожого союзника ще й гине.
static func trample(c, side: int) -> void:
	for a in c.armies(side):
		var id := of(c, a["at"])
		if id == "" or ally(c, id, side):
			continue
		c.Events.note(c, side, "tread")
		var bad := friend(c, a["at"]) == 1 - side
		feel(c, id, side, int(num(c, "tread")) * (2 if bad else 1))
		if bad:
			c._lose(a, num(c, "bite"))
			c.tell("%s: земля ворожого союзника (%s). Відсталих ріжуть, млини порожні." % [c.called(a), find(c, id)["name"]], side, a["at"], "move")


## Грабунок міста чули всі, а Папа — найгучніше.
static func shame(c, side: int) -> void:
	for q in list(c):
		if q.has("shame"): feel(c, q["id"], side, int(q["shame"]))


## Держава береться за зброю: її землю топче ворог, або ворог забрав забагато, або довіра висока. Своє військо під нашим наказом, без нашої платні.
static func _march(c, side: int, q: Dictionary) -> void:
	var t := state(c, q["id"])
	if t["with"] != side or int(c.s["turn"]) < int(t.get("rest", 2)) or c.armies(side).any(func(a): return a["squads"].any(func(x): return x.get("host", "") == q["id"])):
		return
	var trod: bool = c.armies(1 - side).any(func(b): return of(c, b["at"]) == q["id"])
	var greedy: bool = c.d["goal"]["towns"].filter(func(k): return c.owner(k) == 1 - side).size() >= 2
	if not trod and not greedy and int(t["mood"][side]) < int(num(c, "host")):
		return
	for k in q["towns"]:
		if not c.at(k).is_empty() or c.small(k):
			continue
		var lead: String = q["host"]["lead"]
		if c.s["armies"].any(func(x): return x["lead"] == lead) or lead in c.s.get("lost", []): lead = c._free_lead(side)      # він уже деінде при війську чи загинув
		var a: Dictionary = c.raise(side, k, lead)
		a["moves"] = int(c.d["points"])
		a["guest"] = true                # понад лік, навіть коли союзник піде, а наші загони лишаться
		for x in q["host"]["squads"]:
			var one: Dictionary = c.squad(x["troop"], x["name"], 1)
			one["ally"] = q["id"]
			one["host"] = q["id"]
			a["squads"].append(one)
		t["rest"] = int(c.s["turn"]) + 20
		c.tell("%s береться за зброю (%s)! %s виводить військо: %s." % [q["name"], "її землю топчуть" if trod else ("ворог узяв забагато" if greedy else "союз міцний"), c.called(a), c.title(k)], -1, k, "envoy")
		c.look()
		return


## Союзник, що дає людей: загін без платні, доки союз тримається.
static func arrive(c, side: int) -> void:
	for q in list(c):
		if q.has("host"): _march(c, side, q)
	for q in list(c):
		if not q.has("aid") or not ally(c, q["id"], side) or int(c.s["turn"]) % int(q["aid"]["every"]) != 1:
			continue
		if c.armies(side).any(func(a): return a["squads"].any(func(x): return x.get("ally", "") == q["id"] and not x.has("host"))):
			continue
		var l: Array = c.armies(side).filter(func(a): return not a["shut"] and a["squads"].size() < int(c.d["most_squads"]) and q["towns"].any(func(k): return c.hops(a["at"], k) <= int(q["aid"]["near"])))
		if l.is_empty():
			continue
		var one: Dictionary = c.squad(q["aid"]["troop"], q["aid"]["name"], 1)
		one["ally"] = q["id"]
		l[0]["squads"].append(one)
		c.tell("%s шле допомогу: %s стали до армії (%s)." % [q["name"], q["aid"]["name"], c.called(l[0])], side, l[0]["at"], "envoy")


# ---------- Комп'ютер ----------

static func think(c, side: int) -> void:
	var rich: float = float(c.Court.spare(c, side)) / maxf(1.0, c.pay_of(side))
	for q in list(c):
		var id: String = q["id"]
		var t := state(c, id)
		if rich < 1.2:
			return
		if ally(c, id, side):
			if int(t["mood"][side]) < int(num(c, "leave")) + 12: send(c, side, id, GIFT)
			continue
		for i in Envoys.tiers(c).size():
			if doubt(c, side, id, i) == "":
				send(c, side, id, i)
				break
		if t["bid"][side].is_empty() and rich > 1.6 and c.rng.randf() < 0.15:
			send(c, side, id, SLUR if t["with"] == 1 - side and c.rng.randf() < 0.5 else GIFT)
		rich = float(c.Court.spare(c, side)) / maxf(1.0, c.pay_of(side))


## Ультиматум чи договір: князь стає союзником без посольської торгівлі.
static func join_now(c, id: String, side: int) -> void:
	var t := state(c, id)
	t["mood"][side] = maxi(int(t["mood"][side]), 62)
	if t["with"] != side: _side_with(c, find(c, id), side)

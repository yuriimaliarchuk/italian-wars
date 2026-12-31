extends RefCounted
## Кондотьєри: капітан із власною ватагою й контрактом на кілька ходів. Скінчився контракт — ватага йде до того, хто дав більше, або на вільні хліби.
## Торг такий самий, як за полки земель (campaign_envoys.gd): ставлення, дарунки, відповідь у кінці ходу. Свій наймач має невелику перевагу.
## Числа — "bands" і "condotta" у файлі кампанії. Стан — c.s["bands"][капітан]: side — кому служить (-1 вільний), till — перший хід без контракту,
## wait — найнятий, та ще не дійшов, men — ватага, коли вона не при війську. Загони ватаги мають "band" і "slot".

const Envoys := preload("res://scripts/campaign/campaign_envoys.gd")
const RAW := 0.2                 # з чого капітан набирає загін наново


static func list(c) -> Array:
	return c.d.get("bands", [])


static func find(c, id: String) -> Dictionary:
	for b in list(c):
		if b["id"] == id:
			return b
	return {}


static func state(c, id: String) -> Dictionary:
	return c.s["bands"][id]


static func num(c, what: String) -> float:
	return float(c.d["condotta"][what])


static func fresh(c) -> Dictionary:
	var out := {}
	for b in list(c):
		out[b["id"]] = {"side": -1, "till": 0, "wait": false, "mood": b["mood"].map(func(x): return int(x)), "bid": [{}, {}],
			"men": b["men"].map(func(q): return {"part": 1.0, "xp": int(q["xp"])})}
	return out


static func pay(c, id: String) -> int:
	return find(c, id)["men"].reduce(func(n, q): return n + int(c.d["troops"][q["troop"]]["pay"]), 0)


## Загони ватаги при війську: [[армія, загін], …].
static func squads(c, id: String) -> Array:
	var out: Array = []
	for a in c.s["armies"]:
		for q in a["squads"]:
			if q.get("band", "") == id: out.append([a, q])
	return out


static func feel(c, id: String, side: int, by: int, top := 100) -> void:
	var m: Array = state(c, id)["mood"]
	m[side] = clampi(m[side] + by, 0, maxi(top, m[side]) if by > 0 else 100)


# ---------- Торг ----------

## Останній хід контракту: саме тепер капітан слухає всіх.
static func last_turn(c, id: String) -> bool:
	return state(c, id)["side"] >= 0 and int(state(c, id)["till"]) <= int(c.s["turn"]) + 1


## Скільки людей у ватаги, коли вона не при війську.
static func strength(c, id: String) -> float:
	var l: Array = state(c, id)["men"]
	return l.reduce(func(n, q): return n + float(q["part"]), 0.0) / l.size()


static func price(c, id: String, tier: int) -> int:
	return int(find(c, id)["fee"]) + int(Envoys.tiers(c)[tier]["gift"])


static func weight(c, side: int, id: String, tier: int) -> int:
	return int(state(c, id)["mood"][side]) + int(Envoys.tiers(c)[tier]["pull"]) + (int(num(c, "loyal")) if state(c, id)["side"] == side else 0)


static func why_not(c, side: int, id: String, tier: int) -> String:
	var t := state(c, id)
	if not t["bid"][side].is_empty():
		return "Посол уже в дорозі"
	if t["side"] >= 0 and not last_turn(c, id):
		return "Контракт іще діє"
	if t["side"] < 0 and strength(c, id) < num(c, "ready"):
		return "Капітан набирає нових людей"
	if c.s["gold"][side] < price(c, id, tier):
		return "Бракує грошей"
	return ""


static func send(c, side: int, id: String, tier: int) -> bool:
	if why_not(c, side, id, tier) != "":
		return false
	c.s["gold"][side] -= price(c, id, tier)
	state(c, id)["bid"][side] = {"tier": tier, "gold": price(c, id, tier)}
	return true


static func recall(c, side: int, id: String) -> void:
	var t := state(c, id)
	c.s["gold"][side] += int(t["bid"][side].get("gold", 0))
	t["bid"][side] = {}


## Кінець ходу обох сторін: у кого скінчився контракт, той вибирає.
static func settle(c) -> void:
	for b in list(c):
		var id: String = b["id"]
		var t := state(c, id)
		if t["side"] >= 0 and not t["wait"] and squads(c, id).is_empty():      # ватага полягла
			c.tell("%s лишився без людей і поїхав набирати нових." % b["name"], -1, "", "envoy")
			_free(t)
			for q in t["men"]: q["part"] = RAW
		var was: int = t["side"]
		if was >= 0 and not last_turn(c, id):
			for side in 2: recall(c, side, id)
			continue
		var line: Array = [0, 1].filter(func(x): return not t["bid"][x].is_empty())
		line.sort_custom(func(x, y):
			var wx := weight(c, x, id, int(t["bid"][x]["tier"]))
			var wy := weight(c, y, id, int(t["bid"][y]["tier"]))
			return wx > wy if wx != wy else (x == was or y != was and t["mood"][x] > t["mood"][y]))
		var win := -1
		if not line.is_empty() and weight(c, line[0], id, int(t["bid"][line[0]]["tier"])) >= Envoys.num(c, "need"):
			win = line[0]
		for side in line:
			if side == win:
				continue
			var gift := int(Envoys.tiers(c)[int(t["bid"][side]["tier"])]["gift"])
			c.s["gold"][side] += int(b["fee"])
			feel(c, id, side, gift / 2)
			c.tell("%s: %s. Плата вернулась%s." % [b["name"], "капітан не вірить нашому слову" if win < 0 else "ворог дав більше", ", дарунки — ні" if gift > 0 else ""], side, "", "envoy")
		t["bid"] = [{}, {}]
		if was >= 0 and win != was:
			_leave(c, id)
			c.tell("Контракт скінчився, і %s пішов від нас%s." % [b["name"], " до ворога" if win >= 0 else ""], was, "", "envoy")
			_free(t)
		if win >= 0:
			t["side"] = win
			t["till"] = int(c.s["turn"]) + 1 + int(num(c, "turns"))
			if win != was:
				t["wait"] = true
			c.tell("%s: контракт %s, ходів: %d." % [b["name"], "поновлено" if win == was else "підписано", int(num(c, "turns"))], win, "", "envoy")
		elif t["side"] < 0:                  # на вільних хлібах ватага гоїться
			for q in t["men"]: q["part"] = minf(1.0, float(q["part"]) + num(c, "rest"))


static func _free(t: Dictionary) -> void:
	t["side"] = -1
	t["wait"] = false


## Ватага йде з війська, з тими людьми, що лишились.
static func _leave(c, id: String) -> void:
	var t := state(c, id)
	if t["wait"]:
		return
	for q in t["men"]: q["part"] = RAW
	for x in squads(c, id):
		t["men"][int(x[1]["slot"])] = {"part": maxf(RAW, float(x[1]["part"])), "xp": int(x[1]["xp"])}
		x[0]["squads"].erase(x[1])
	c._sweep()
	c.look()


# ---------- Служба ----------

## Де ватага може стати до війська; порожньо — ніде.
static func place(c, side: int, n: int) -> String:
	for k in c.d["condotta"]["at"][side]:
		if c.owner(k) != side or not c.field_foe(k, side).is_empty():
			continue
		var mine: Array = c.at(k, side)
		if mine.is_empty() and c.armies(side).size() < int(c.d["most_armies"]) or not mine.is_empty() and mine[0]["squads"].size() + n <= int(c.d["most_squads"]):
			return k
	return ""


static func arrive(c, side: int) -> void:
	for b in list(c):
		var t := state(c, b["id"])
		if t["side"] != side:
			continue
		if t["wait"]:
			var k := place(c, side, b["men"].size())
			if k == "":
				c.tell("%s чекає: ніде стати. Потрібне наше місто без ворога й місце в армії." % b["name"], side, "", "envoy")
				continue
			t["wait"] = false
			var mine: Array = c.at(k, side)
			var a: Dictionary = mine[0] if not mine.is_empty() else c.raise(side, k, c._free_lead(side))
			if mine.is_empty():
				a["moves"] = int(c.d["points"])
			for i in b["men"].size():
				var q: Dictionary = c.squad(b["men"][i]["troop"], b["men"][i]["name"], int(t["men"][i]["xp"]))
				q["part"] = float(t["men"][i]["part"])
				q["band"] = b["id"]
				q["slot"] = i
				a["squads"].append(q)
			c.tell("%s із ватагою став до війська: %s." % [b["name"], c.title(k)], side, k, "envoy")
		elif last_turn(c, b["id"]):
			c.tell("%s: контракт скінчиться цього ходу. Поновити — через послів, бо ворог теж спитає." % b["name"], side, "", "envoy")


static func paid(c, side: int) -> void:
	for b in list(c):
		if state(c, b["id"])["side"] == side:
			var l := squads(c, b["id"])
			if not l.is_empty():
				feel(c, b["id"], side, -6 if l.any(func(x): return int(x[1]["owed"]) > 0) else 1, int(b["mood"][side]) + 15)


## Перемога під чиїмось прапором запам'ятовується.
static func won(c, side: int, l: Array) -> void:
	var seen := {}
	for q in l:
		var id: String = q.get("band", "")
		if id != "" and not seen.has(id):
			seen[id] = true
			feel(c, id, side, int(num(c, "win")))


# ---------- Комп'ютер ----------

static func think(c, side: int, spare: int) -> int:
	var more := 0
	for b in list(c):
		if state(c, b["id"])["wait"] and state(c, b["id"])["side"] == side: spare -= pay(c, b["id"])
	for b in list(c):
		var id: String = b["id"]
		var ours: bool = state(c, id)["side"] == side
		if not ours and place(c, side, b["men"].size()) == "":
			continue
		var pick := -1
		for i in Envoys.tiers(c).size():
			if weight(c, side, id, i) >= Envoys.num(c, "need"):
				pick = i
				break
		if pick < 0:
			continue
		if pick + 1 < Envoys.tiers(c).size() and c.rng.randf() < 0.35:
			pick += 1
		var add := 0 if ours else pay(c, id)
		if c.Court.spare(c, side) - price(c, id, pick) + (spare - more - add) * int(num(c, "turns")) >= 0 and send(c, side, id, pick):
			more += add
	return more

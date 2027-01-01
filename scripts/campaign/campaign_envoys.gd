extends RefCounted
## Посольства: швейцарців і ландскнехтів наймають не в місті, а в їхньої землі. Обидві сторони шлють послів, земля вибирає в кінці ходу.
## Важать ставлення (0–100), дарунки й те, чи платили тим, хто вже служить. Числа — "lands" і "envoys" у файлі кампанії.
## Стан — c.s["lands"][земля]: stock — скільки полків готові йти, mood — ставлення до кожної сторони, bid — посол цього ходу, wait — найняті, що чекають на місці збору.

const GIFT := -1                 # посол лише з дарунками, нікого не наймає


static func lands(c) -> Array:
	return c.d.get("lands", [])


static func land(c, id: String) -> Dictionary:
	for l in lands(c):
		if l["id"] == id:
			return l
	return {}


## Умови землі для сторони; порожньо — цій стороні там не служать.
static func deal(c, id: String, side: int) -> Dictionary:
	return land(c, id)["sides"][side]


static func state(c, id: String) -> Dictionary:
	return c.s["lands"][id]


static func num(c, what: String) -> int:
	return int(c.d["envoys"][what])


static func fresh(c) -> Dictionary:
	var out := {}
	for l in lands(c):
		out[l["id"]] = {"stock": int(l["n"]), "mood": l["sides"].map(func(q): return int(q.get("mood", 0))), "bid": [{}, {}], "wait": [0, 0], "sent": [0, 0]}
	return out


## З якої землі загін; порожньо — свої люди, не наймані через послів.
static func home(c, side: int, q: Dictionary) -> String:
	for l in lands(c):
		if l["troop"] == q["troop"] and not l["sides"][side].is_empty():
			return l["id"]
	return ""


static func feel(c, side: int, id: String, by: int, top := 100) -> void:
	if id == "":
		return
	var m: Array = state(c, id)["mood"]
	m[side] = clampi(m[side] + by, 0, maxi(top, m[side]) if by > 0 else 100)


# ---------- Посол ----------

static func tiers(c) -> Array:
	return c.d["envoys"]["tiers"]


## Скільки візьме посол: ціна полку й дарунки.
static func price(c, side: int, id: String, tier: int) -> int:
	return roundi(num(c, "gift") * c.Lore.num(c, side, "gift", true)) if tier == GIFT else int(deal(c, id, side)["cost"]) + int(tiers(c)[tier]["gift"])


## Скільки важить слово посла: стільки й порівнюють із чужим.
static func weight(c, side: int, id: String, tier: int) -> int:
	return int(state(c, id)["mood"][side]) + int(tiers(c)[tier]["pull"])


static func why_not(c, side: int, id: String, tier: int) -> String:
	if deal(c, id, side).is_empty():
		return "Ця земля нам не служить"
	var t := state(c, id)
	if not t["bid"][side].is_empty():
		return "Посол уже в дорозі"
	if tier != GIFT and t["wait"][side] > 0:
		return "Найнятий полк іще чекає на нас"
	if tier != GIFT and t["stock"] <= 0:
		return "Поки нема вільних людей"
	if c.s["gold"][side] < price(c, side, id, tier):
		return "Бракує грошей"
	return ""


static func send(c, side: int, id: String, tier: int) -> bool:
	if why_not(c, side, id, tier) != "":
		return false
	var cost := price(c, side, id, tier)
	c.s["gold"][side] -= cost
	state(c, id)["bid"][side] = {"tier": tier, "gold": cost}
	return true


## Доки хід не скінчено, посла можна завернути.
static func recall(c, side: int, id: String) -> void:
	var b: Dictionary = state(c, id)["bid"][side]
	c.s["gold"][side] += int(b.get("gold", 0))
	state(c, id)["bid"][side] = {}


## Обидві сторони походили: землі вибирають.
static func settle(c) -> void:
	for l in lands(c):
		var id: String = l["id"]
		var t := state(c, id)
		var line: Array = []
		for side in 2:
			var b: Dictionary = t["bid"][side]
			if b.is_empty():
				continue
			if int(b["tier"]) == GIFT:
				feel(c, side, id, num(c, "gift_mood"))
				c.tell("%s: дарунки прийнято, ставлення тепер %d." % [l["name"], t["mood"][side]], side, l["sides"][side]["at"], "envoy")
			else:
				line.append(side)
		line.sort_custom(func(x, y):
			var wx := weight(c, x, id, int(t["bid"][x]["tier"]))
			var wy := weight(c, y, id, int(t["bid"][y]["tier"]))
			return wx > wy if wx != wy else (t["mood"][x] > t["mood"][y] if t["mood"][x] != t["mood"][y] else x < y))
		for side in line:
			var q: Dictionary = l["sides"][side]
			var tier: Dictionary = tiers(c)[int(t["bid"][side]["tier"])]
			var no := ""
			if weight(c, side, id, int(t["bid"][side]["tier"])) < num(c, "need"):
				no = "відмова, нам там не вірять"
			elif t["stock"] <= 0:
				no = "ворог дав більше"
			if no == "":
				t["stock"] -= 1
				t["wait"][side] += 1
				c.tell("%s: згода. Полк збирається, місце збору — %s." % [l["name"], c.title(q["at"])], side, q["at"], "envoy")
			else:                            # платню вернули, а дарунки назад не просять
				c.s["gold"][side] += int(q["cost"])
				feel(c, side, id, int(tier["gift"]) / 2)
				c.tell("%s: %s. Гроші на платню вернулись%s." % [l["name"], no, ", дарунки — ні" if int(tier["gift"]) > 0 else ""], side, q["at"], "envoy")
		t["bid"] = [{}, {}]
		if (int(c.s["turn"]) + 1) % int(l["every"]) == 0:
			t["stock"] = mini(int(l["n"]), t["stock"] + 1)


# ---------- Полк приходить ----------

## Чому полк іще не може стати до війська; порожньо — може.
static func why_wait(c, side: int, k: String) -> String:
	if c.owner(k) == 1 - side or not c.field_foe(k, side).is_empty():
		return "там ворог"
	var mine: Array = c.at(k, side)
	if mine.is_empty():
		return "армій уже досить" if c.crowd(side) >= int(c.d["most_armies"]) else ""
	return "в армії нема місця" if mine[0]["squads"].size() >= int(c.d["most_squads"]) else ""


static func arrive(c, side: int) -> void:
	for l in lands(c):
		var t := state(c, l["id"])
		if t["wait"][side] <= 0:
			continue
		var q: Dictionary = l["sides"][side]
		var k: String = q["at"]
		var why := why_wait(c, side, k)
		if why != "":
			c.tell("%s: найнятий полк чекає, місце збору — %s, та %s." % [l["name"], c.title(k), why], side, k, "envoy")
			continue
		t["wait"][side] -= 1
		var names: Array = q["names"]
		var one: Dictionary = c.squad(l["troop"], names[t["sent"][side] % names.size()])
		t["sent"][side] += 1
		var mine: Array = c.at(k, side)
		var a: Dictionary = mine[0] if not mine.is_empty() else c.raise(side, k, c._free_lead(side))
		if mine.is_empty():
			a["moves"] = int(c.d["points"])
		a["squads"].append(one)
		c.tell("%s стали до війська: %s." % [one["name"], c.title(k)], side, k, "envoy")


# ---------- Слава наймача ----------

## Платня цього ходу: винні — гірше, заплачено всім — трохи краще, та не вище за звичну міру.
static func paid(c, side: int) -> void:
	var owed := {}
	for a in c.armies(side):
		for q in a["squads"]:
			var id := home(c, side, q)
			if id != "":
				owed[id] = owed.get(id, false) or int(q["owed"]) > 0
	for id in owed:
		feel(c, side, id, num(c, "owed") if owed[id] else num(c, "paid"), int(deal(c, id, side)["mood"]) + num(c, "top"))


## Пішли, не дочекавшись платні, або їх розпустили з боргом: удома про це розкажуть.
static func cheated(c, side: int, q: Dictionary) -> void:
	var id := home(c, side, q)
	if id != "":
		feel(c, side, id, num(c, "cheated"))
		c.Events.note(c, side, "cheat")


# ---------- Комп'ютер ----------

## Повертає, скільки платні додасть новий полк.
static func think(c, side: int, spare: int) -> int:
	var more := 0
	for l in lands(c):                       # хто вже найнятий і чекає, теж скоро попросить платні
		spare -= int(state(c, l["id"])["wait"][side]) * int(c.d["troops"][l["troop"]]["pay"])
	var new_at := {}                         # де збереться нова армія: місць для них обмаль
	for l in lands(c):
		var id: String = l["id"]
		if l["sides"][side].is_empty():
			continue
		var k: String = l["sides"][side]["at"]
		var alone: bool = c.at(k, side).is_empty()
		if why_wait(c, side, k) != "" or alone and not new_at.has(k) and c.crowd(side) + new_at.size() >= int(c.d["most_armies"]):
			continue
		var pick := -9
		for i in tiers(c).size():
			if weight(c, side, id, i) >= num(c, "need"):
				pick = i
				break
		if pick < 0:
			continue
		# суперник може перебити: часом даємо більше
		var rival: Dictionary = l["sides"][1 - side]
		if not rival.is_empty() and pick + 1 < tiers(c).size() and weight(c, 1 - side, id, tiers(c).size() - 1) >= weight(c, side, id, pick) and c.rng.randf() < 0.35:
			pick += 1
		var pay := int(c.d["troops"][l["troop"]]["pay"])
		if c.Court.spare(c, side) - price(c, side, id, pick) + (spare - more - pay) * 7 >= 0 and send(c, side, id, pick):
			more += pay
			if alone: new_at[k] = true
	return more

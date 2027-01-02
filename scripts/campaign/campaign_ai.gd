extends RefCounted
## Комп'ютер на стратегічній карті. Не обманює: ті самі гроші, ті самі дороги, ті самі вимоги найманців, і бачить він лише те, що видно його військам.

const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
const Envoys := preload("res://scripts/campaign/campaign_envoys.gd")
const Bands := preload("res://scripts/campaign/campaign_bands.gd")
const States := preload("res://scripts/campaign/campaign_states.gd")
const Court := preload("res://scripts/campaign/campaign_court.gd")
const Air := preload("res://scripts/campaign/campaign_sky.gd")
const STORM := 0.7               # за яких шансів комп'ютер лізе в пролом
const BOLD := 1.0                # на стільки треба бути сильнішим, щоб шукати бою
const ITCH := 0.07               # за кожен хід без діла поріг нижчий: війна коштує грошей, а літо минає
const RASH := 0.65               # але не нижче цього
const DUG := 1.15                # окопаний чи в місті вартий на стільки більше


static func _holds(c, a: Dictionary) -> float:
	return c.power(a) * (DUG if a["still"] > 0 else 1.0)


static func declines(c, a: Dictionary, b: Dictionary) -> bool:
	var k: String = b["at"]
	return _holds(c, b) + Deeds.aid_power(c, b["side"], k, b["id"]) < Deeds.push(c, a, k) * (Deeds.num(c, "ford") if c.s["fight"].get("ford", false) else 1.0) * (0.72 if c.fits(b, b["at"]) else 0.8)


## Платня вже пішла сама; тут борги тим, хто от-от піде, і найм.
static func money(c, side: int) -> void:
	for a in c.armies(side):
		if c.cut(a):
			continue
		for q in a["squads"]:
			if q["ask"]:
				c.settle(side, q)
	Court.think(c, side)
	var spare: int = Court.flow(c, side)
	spare -= Envoys.think(c, side, spare)
	spare -= Bands.think(c, side, spare)
	for k in c.towns:
		var h: Array = c.towns[k].get("hire", [])
		for i in h.size():
			var t: Dictionary = c.d["troops"][h[i]["troop"]]
			# беремо, якщо стане прогодувати бодай сім ходів
			while c.why_not_hire(side, k, i) == "" and Court.spare(c, side) - c.Lore.price(c, side, h[i]["troop"]) + (spare - int(t["pay"])) * 7 >= 0:
				c.hire(side, k, i)
				spare -= int(t["pay"])
	States.think(c, side)
	c.Home.think(c, side)
	c.Staff.think(c, side)


static func act(c, a: Dictionary) -> void:
	var side: int = a["side"]
	var mine: float = c.power(a)
	var urge: bool = a["squads"].any(func(q): return q["ask"])
	if a["shut"]:
		if urge or mine > _holds(c, c.field_foe(a["at"], side)) * BOLD or c.s["towns"][a["at"]]["siege"] + 2 >= c.walls(a["at"]) and mine > c.power(c.field_foe(a["at"], side)) * 0.8:
			c.sortie(a)
		return
	if _storms(c, a):
		return
	var goal: Dictionary = c.d["goal"]
	var best := ""
	var top := _worth(c, a, a["at"], 0.0, mine, urge) + 0.4 - minf(4.0, 0.15 * int(a["still"]))        # щоб не смикатись, та й не сидіти вічно
	var now: Dictionary = c.reach(a)
	# дивимось на три ходи вперед, а йдемо, скільки вийде сьогодні
	var far: Dictionary = c.reach(a, int(c.d["points"]) * 3)
	for k in far:
		if far[k].has("full") or c.free and not c.towns.has(k) and c.known_foe(k, side).is_empty():      # у чисте поле нема чого йти
			continue
		var turns: float = ceilf(float(far[k]["cost"]) / float(c.d["points"]))
		var w := _worth(c, a, k, turns, mine, urge, c.way(far[k]["from"], k) == "river") + (0.5 if k in goal["towns"] else 0.0)
		if w > top:
			top = w
			best = k
	var threat: Array = c.armies(1 - side).filter(func(b): return not b["shut"] and c.sees(side, b) and c.hops(b["at"], a["at"]) <= 3)
	if best == "" and c.free and threat.is_empty() and int(a["still"]) >= 2 and not a["shut"]:
		best = _call(c, a, far)
		if best != "": far = c.reach(a, int(c.d["points"]) * 14)
	if best == "" and c.Home.on(c):
		c.Hunt.think(c, a)
		if not c.idle() or not a in c.s["armies"] or int(a["moves"]) <= 0: return
	if best == "":
		_raid(c, a)
		if threat.any(func(b): return c.power(b) > mine * 0.8):
			if c.rng.randf() < 0.45 and mine > c.power(threat[0]) * 0.6 and Deeds.may_mode(c, a, "ambush"):
				Deeds.set_mode(c, a, "ambush")
			elif Deeds.may_mode(c, a, "camp"):
				Deeds.set_mode(c, a, "camp")
				a["task"] = ""
		elif threat.is_empty() and c.Home.on(c) and Deeds.may_mode(c, a, "camp"):
			c.Home.set_task(c, a, "rest" if a["squads"].any(func(q): return float(q["part"]) < 0.8) else "drill")
		return
	if not now.has(best) and threat.is_empty() and Deeds.set_mode(c, a, "march"):
		now = c.reach(a)          # далеко й спокійно — марш-кидок
	while best != "" and not now.has(best):
		best = far[best]["from"] if far[best]["from"] != a["at"] else ""
	if best != "" and not now[best].has("full"):
		c.go(a, best)
	if c.idle() and a in c.s["armies"]:
		_raid(c, a)


## Лізти в пролом, коли шанси добрі: облога й так візьме місто, лише пізніше.
static func _storms(c, a: Dictionary) -> bool:
	if c.why_not_storm(a) != "" or not c.storm(a):
		return false
	if c.Bridge.odds(c) >= STORM:
		return true
	c.call_off()
	c.news.pop_back()
	return false


## Довкола тихо, а війна десь далеко: іти туди, де мета, завдання двору або свої в облозі. Інакше військо з Неаполя сиділо б там до кінця.
static func _call(c, a: Dictionary, near: Dictionary) -> String:
	var side: int = a["side"]
	var want: Array = c.d["goal"]["towns"].filter(func(k): return c.owner(k) != side) + c.Tale.marks(c, side) + c.towns.keys().filter(func(k): return c.owner(k) == side and int(c.s["towns"][k]["siege"]) > 0)
	if want.is_empty() or want.any(func(k): return near.has(k)):
		return ""
	var all: Dictionary = c.reach(a, int(c.d["points"]) * 14)
	var best := ""
	for k in want:
		if all.has(k) and not all[k].has("full") and (best == "" or all[k]["cost"] < all[best]["cost"]): best = k
	return best


## Спустошити сусіднє вороже місто, якщо лишились кроки, а скарбниця не повна.
static func _raid(c, a: Dictionary) -> void:
	# роз'їзди — коли справді притисло, і не щоходу
	if Court.spare(c, a["side"]) > c.pay_of(a["side"]) * 0.8 or c.s["turn"] - c.s["raided"][a["side"]] < 3:
		return
	var best := ""
	for w in c.around(a["at"]):
		if Deeds.why_not_raid(c, a, w[0]) == "" and (best == "" or c.towns[w[0]]["gold"] > c.towns[best]["gold"]):
			best = w[0]
	if best != "" and int(c.towns[best]["gold"]) >= 3:
		Deeds.raid(c, a, best)


static func _bold(a: Dictionary) -> float:
	return maxf(RASH, BOLD - ITCH * int(a["still"]))


## Стати на переправі: за річкою видно ворога, не набагато дужчого, і він мусить іти через нас.
static func _gate(c, a: Dictionary, k: String, mine: float) -> float:
	if c.free:
		return 0.0
	for w in c.ways[k]:
		if w[1] != "river":
			continue
		for b in c.armies(1 - a["side"]):
			if not b["shut"] and c.sees(a["side"], b) and c.hops(b["at"], w[0]) <= 1 and c.hops(b["at"], w[0]) < c.hops(b["at"], k):
				var p: float = c.power(b)
				if p < mine * 1.35 and p > mine * 0.6:
					return 2.2
	return 0.0


static func _worth(c, a: Dictionary, k: String, turns: float, mine: float, urge: bool, ford := false) -> float:
	var side: int = a["side"]
	var w := -1.3 * turns
	var foe: Dictionary = c.known_foe(k, side)
	if not foe.is_empty():
		var r: float = Deeds.push(c, a, k) / maxf(0.1, _holds(c, foe) + Deeds.aid_power(c, 1 - side, k, foe["id"])) * (Deeds.num(c, "ford") if ford else 1.0)
		if turns <= 1.0:                        # сьогоднішнє небо видно, завтрашнє — ні
			r *= Air.dim(c, k, a["squads"]) / Air.dim(c, k, foe["squads"])
		if urge and turns <= 1.0:
			w += 9.0                                # платити нема чим: бій або підуть
		elif r < _bold(a):
			w -= 8.0
		else:
			w += 3.0 + minf(2.0, r - 1.0)
			if c.free: w += Deeds.num(c, "hunt")       # у полі ворог не чекатиме: дістав — бий, а не йди по село
			if c.owner(k) == side:
				w += 2.0                            # зняти облогу зі свого міста
	if c.small(k):
		if c.owner(k) == 1 - side:           # село саме по собі не варте походу; замок — трохи, бо заступає дорогу
			w += 0.2 if c.open_place(k) else 1.4 - 0.35 * c.walls(k) + 0.8 * int(c.s["towns"][k]["siege"])
		w += _gate(c, a, k, mine)
	elif c.owner(k) == 1 - side or c.prey(k, side):
		w += 2.0 + float(c.towns[k]["gold"]) * 0.35 - 0.35 * c.walls(k) + 0.8 * int(c.s["towns"][k]["siege"])
	elif c.owner(k) == side:
		w += 0.2 + float(c.towns[k]["gold"]) * 0.05
		if a["squads"].any(func(q): return q["part"] < 0.7):
			w += 2.0                                # зализати рани
	# ближче до діла: армія в глибокому тилу лише проїдає платню
	var front := 9
	for x in c.towns:
		if (c.owner(x) == 1 - side or c.prey(x, side)) and not c.small(x):
			front = mini(front, c.hops(k, x))
	w -= 0.4 * front
	w += c.Feed.worth(c, a, k, turns)
	if k in c.Tale.marks(c, side):              # туди шле двір
		w += 1.5
	if States.friend(c, k) == 1 - side:         # там нас ріжуть потроху
		w -= 1.0
	# тримати шлях до своїх; перетяти чужий
	if not c.linked(k, side):
		w -= 1.0 + 0.8 * int(a.get("cut", 0))
	for b in c.armies(1 - side):
		if b != foe and not b["shut"] and c.sees(side, b) and c.hops(k, b["at"]) <= 3 and c.linked(b["at"], 1 - side) and not c.linked(b["at"], 1 - side, k):
			w += 1.2
			break
	# не ставати там, де назавтра дістане хтось дужчий
	for b in c.armies(1 - side):
		if b != foe and not b["shut"] and c.sees(side, b) and c.power(b) > mine * 1.25 * BOLD / _bold(a) and c.reach(b, int(c.d["points"])).has(k):
			w -= 1.0 if c.owner(k) == side else 2.5
	# прикрити важливе місто, до якого ворог дійде
	if c.owner(k) == side and k in c.d["goal"]["towns"] and c.at(k, side).all(func(b): return b == a):
		for b in c.armies(1 - side):
			if not b["shut"] and c.sees(side, b) and c.power(b) < mine * 1.2 and c.reach(b, int(c.d["points"]) * 2).has(k):
				w += 2.5
				break
	return w

extends RefCounted
## Армія живе з землі: край, де вона стоїть, платить контрибуцію, доки не спорожніє. Узимку в полі люди замерзають, у місті — відпочивають.
## Працює лише там, де у файлі кампанії є "feed". Скільки краю ще лишилось — c.s["towns"][місто]["store"], тисячні частки; наскільки він багатий — "rich" міста.


static func on(c) -> bool:
	return c.d.has("feed")


static func num(c, what: String) -> float:
	return float(c.d["feed"][what])


## Котрий край годує військо на цьому місці; порожньо — довкола нікого.
static func land(c, k: String) -> String:
	if c.towns.has(k):
		return k
	var p: Dictionary = c.place(k)
	return p.get("near", "") if float(p.get("way", 999.0)) < 95.0 else ""


static func store(c, k: String) -> float:
	return int(c.s["towns"][k].get("store", 1000)) / 1000.0 if k != "" else 0.0


static func put(c, k: String, v: float) -> void:
	c.s["towns"][k]["store"] = clampi(roundi(v * 1000.0), 0, 1000)


static func _rich(c, k: String) -> float:
	return float(c.towns[k].get("rich", 5)) if k != "" else 0.0


## Скільки армія візьме тут наступного ходу: більше війська — більше рук, але край дає стільки, скільки має.
static func gain(c, a: Dictionary, k := "") -> int:
	var at := land(c, a["at"] if k == "" else k)
	if at == "" or a["shut"]:
		return 0
	var n: float = minf(1.0, a["squads"].size() / 5.0)
	return roundi(_rich(c, at) * store(c, at) * num(c, "worth") * n * c.Lore.num(c, a["side"], "feed", true) * (1.0 + c.Heroes.gift(c, a, "feed")))


## Скільки всього візьмуть армії цієї сторони наступного ходу.
static func total(c, side: int) -> int:
	return c.armies(side).reduce(func(n, a): return n + gain(c, a), 0) if on(c) else 0


static func eats(c, a: Dictionary, k: String) -> float:
	return num(c, "eat") * a["squads"].size() * 7.0 / maxf(3.0, _rich(c, k)) * (1.0 + c.Heroes.gift(c, a, "feed") * 0.5)


## На скільки ще ходів вистачить краю цій армії.
static func lasts(c, a: Dictionary) -> int:
	var k := land(c, a["at"])
	return 0 if k == "" else maxi(0, ceili((store(c, k) - num(c, "lean")) / maxf(0.01, eats(c, a, k))))


static func word(c, k: String) -> String:
	var v := store(c, k)
	return "ситий" if v > 0.75 else ("ще дає" if v > 0.45 else ("об'їдений" if v >= num(c, "lean") else "спустошений"))


static func winter(c) -> bool:
	return on(c) and c.month() in c.d["feed"]["winter"].map(func(x): return int(x))


## Чи є де перезимувати: справжнє місто, своє, союзне або нічиє вільне, і край ще не з'їдено.
static func quarters(c, side: int, k: String) -> bool:
	return c.towns.has(k) and not c.small(k) and (c.owner(k) == side or c.States.friend(c, k) == side) and store(c, k) >= num(c, "lean")


## Початок ходу, до платні: зібрати з краю, що він має. Земля росте сама, крім зими.
static func begin(c, side: int) -> void:
	if not on(c):
		return
	if side == 0 and not winter(c):
		for k in c.towns:
			put(c, k, store(c, k) + num(c, "grow"))
	for a in c.armies(side):
		var k := land(c, a["at"])
		if a["shut"]:
			continue
		if k == "" or store(c, k) < num(c, "lean"):
			c._lose(a, num(c, "hunger"))
			c.tell("%s голодує: край довкола порожній. Треба йти далі." % c.called(a), side, a["at"], "pay")
		var got := gain(c, a)
		a["got"] = got
		if k == "":
			continue
		c.s["gold"][side] += got
		put(c, k, store(c, k) - eats(c, a, k))
		var id: String = c.States.of(c, k)
		if id != "" and c.States.ally(c, id, side) and not a["squads"].all(func(q): return q.get("host", "") == id):      # союзника об'їдаємо теж, і він це бачить
			c.States.feel(c, id, side, int(num(c, "hurt")))
		_frost(c, a, k, side)


static func _frost(c, a: Dictionary, k: String, side: int) -> void:
	if not winter(c):
		return
	if quarters(c, side, a["at"]):
		for q in a["squads"]:
			if q["owed"] == 0: q["part"] = minf(1.0, float(q["part"]) + num(c, "heal"))
		if not a.get("warm", false):
			c.tell("%s стає на зимові квартири: %s." % [c.called(a), c.title(a["at"])], side, a["at"], "move")
		a["warm"] = true
		return
	a["warm"] = false
	var cut := num(c, "hut") if a["still"] > 0 else num(c, "cold")          # хто стоїть, той хоч землянки викопав
	c._lose(a, cut)
	c.tell("%s зимує просто неба: з кожної сотні не стало %d." % [c.called(a), roundi(cut * 100.0)], side, a["at"], "pay")


## Місто дало себе пограбувати чи роз'їзди спалили околиці: краю надовго не стало.
static func ruin(c, k: String, left: float) -> void:
	if on(c): put(c, k, minf(store(c, k), left))


## Скільки варте місце для комп'ютера: хліб, а взимку ще й дах.
static func worth(c, a: Dictionary, k: String, turns: float) -> float:
	if not on(c):
		return 0.0
	var pay := 1.0
	for q in a["squads"]: pay += c.wage(q)
	var w := clampf((gain(c, a, k) / pay - 0.45) * 2.2, -1.6, 1.6)
	if store(c, land(c, k)) < num(c, "lean") + eats(c, a, land(c, k)) if land(c, k) != "" else true: w -= 3.5
	if winter(c) or c.month() == 11:
		w += 2.0 if quarters(c, a["side"], k) else -0.8
		w -= 0.5 * turns
	return w

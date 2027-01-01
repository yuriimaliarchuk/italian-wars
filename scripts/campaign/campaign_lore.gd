extends RefCounted
## Доктрини: чого війна навчила. Слова й числа — data/campaigns/lore.json. Стан: c.s["lore"][сторона] = [id, …].
## Бою самі нічого не кажуть: міняють опис загону ("set"), який карта віддає на поле.

const U := preload("res://scripts/data_util.gd")
static var _book := {}


static func book() -> Dictionary:
	if _book.is_empty(): _book = U.load_json("res://data/campaigns/lore.json")
	return _book


static func find(id: String) -> Dictionary:
	for q in book()["lore"]:
		if q["id"] == id: return q
	return {}


static func known(c, side: int) -> Array:
	return c.s["lore"][side] if c.s.has("lore") and side >= 0 else []


## Три, з яких вибирають: найновіша для свого року і дві навмання з решти, щоб війни не повторювались; skip — що вже є.
static func offer(year: int, skip: Array, rng: RandomNumberGenerator) -> Array:
	var l: Array = book()["lore"].filter(func(q): return int(q["from"]) <= year and not q["id"] in skip)
	if l.size() <= 3: return l
	var out: Array = [l.pop_back()]
	while out.size() < 3: out.append(l.pop_at(rng.randi() % l.size()))
	return out


## Що лежить на столі в цьому питанні: тягнемо раз і записуємо, інакше вийти й зайти — новий вибір.
static func table(c, q: Dictionary) -> Array:
	if not q.has("of"): q["of"] = offer(c.year(), known(c, q["side"]), c.rng).map(func(x): return x["id"])
	return q["of"].filter(func(id): return not id in known(c, q["side"])).map(find)


## Скільки доктрин належить тому, хто починає з цього розділу: по одній за кожну пропущену війну, та не більш як most.
static func owed(before: int) -> int:
	return mini(int(book()["most"]), before)


## Добуток або сума всіх поправок карти: times — множник, інакше доданок.
static func num(c, side: int, what: String, times := false) -> float:
	var n := 1.0 if times else 0.0
	for id in known(c, side):
		var v = find(id).get("do", {}).get(what)
		if v != null: n = n * float(v) if times else n + float(v)
	return n


static func price(c, side: int, kind: String) -> int:
	var t: Dictionary = c.d["troops"][kind]
	var n := float(t["cost"])
	var arm: String = c.Bridge.arm(t["type"])
	for id in known(c, side):
		var by: Dictionary = find(id).get("do", {}).get("cost", {})
		n *= float(by.get("all", 1.0)) * float(by.get(arm, 1.0)) * (float(by.get("heavy", 1.0)) if heavy(c, t["type"]) else 1.0)
	return roundi(n)


static func heavy(c, type: String) -> bool:
	return c.Bridge.arm(type) == "cav" and c.Bridge.heft(type) >= 0.85


static func wage(c, side: int, pay: int) -> int:
	return pay if known(c, side).is_empty() else roundi(pay * num(c, side, "pay", true))


## Поправки самому загонові на полі: u — опис роду того року, out — загін для бою.
static func dress(c, side: int, type: String, u: Dictionary, out: Dictionary) -> void:
	var l := known(c, side)
	if l.is_empty():
		return
	var arm: String = c.Bridge.arm(type)
	var tags: Array = ["all", arm]
	if u["blocks"].any(func(b): return b.get("pistol", false) or b.get("carbine", false)): tags.append("pistol")
	elif heavy(c, type): tags.append("heavy")       # списники; кірасир — то вже пістоль
	var fix: Dictionary = out.get("set", {})
	var men := {}
	for b in fix.get("blocks", u["blocks"]): men[b["id"]] = float(b["n"])
	var rows := {}
	var disc := float(u.get("disc", 0.6))
	var mood := float(out.get("morale", u["morale"]))
	for id in l:
		var q := find(id)
		for b in u["blocks"]:
			var role: String = b.get("role", "")
			if q.get("n", {}).has(role) and (role == "cav" or u["blocks"].size() > 1): men[b["id"]] *= float(q["n"][role])
			if q.get("role", {}).has(role) and arm == "foot": rows[b["id"]] = q["role"][role]
		for t in tags:
			disc += float(q.get("disc", {}).get(t, 0.0))
			mood += float(q.get("morale", {}).get(t, 0.0))
		if q.get("mode", {}).has(type): out["mode"] = q["mode"][type]
	if u.get("mount", false):                # драгуни: верхи й пішки ті самі люди
		var all: float = men[u["blocks"][0]["id"]]
		for id in men: men[id] = all
	fix["blocks"] = u["blocks"].map(func(b):
		var x := {"id": b["id"], "n": maxi(4, roundi(men[b["id"]]))}
		if rows.has(b["id"]): x["role"] = rows[b["id"]]
		return x)
	fix["disc"] = clampf(disc, 0.1, 0.95)
	out["set"] = fix
	if mood != float(u["morale"]): out["morale"] = mood


static func works(c, side: int, still: bool) -> int:
	return known(c, side).reduce(func(n, id): return n + int(find(id).get("works", 0)), 0) if still else 0


# ---------- Вибір ----------

## Дати доктрини на початку розділу: спадкові лишаються, а за пропущені війни вибирають. n — скільки всього належить.
static func begin(c, had: Array, n: int) -> void:
	c.s["lore"] = [[], []]
	var me: int = c.s["human"]
	if me < 0:
		return
	c.s["lore"][me] = had.filter(func(id): return not find(id).is_empty())
	for i in maxi(0, n - c.s["lore"][me].size()):
		c.s["ask"].append({"kind": "lore", "side": me, "army": -1, "at": "", "i": i})
	while c.s["lore"][1 - me].size() < mini(n, int(book()["hold"])):    # ворог теж учився
		var l := offer(c.year(), c.s["lore"][1 - me], c.rng)
		if l.is_empty(): break
		c.s["lore"][1 - me].append(l[c.rng.randi() % l.size()]["id"])


## Чи нова має витіснити стару.
static func full(c, side: int) -> bool:
	return known(c, side).size() >= int(book()["hold"])


static func choose(c, q: Dictionary, id: String, drop := "") -> void:
	c.s["ask"].erase(q)
	if drop != "": c.s["lore"][q["side"]].erase(drop)
	if id != "" and full(c, q["side"]): return
	if id != "" and not id in c.s["lore"][q["side"]]: c.s["lore"][q["side"]].append(id)


static func gist(q: Dictionary) -> String:
	return "%s. %s" % [q["gain"], q["price"]]

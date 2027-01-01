class_name Levy
extends RefCounted
## «Своя битва»: з вибору гравця складає звичайну битву (як файл у data/battles) — поле, доба, дві армії за гроші.
## Ціна роду — ключ cost у data/units. Розставляє сама: піки посередині, стрільці між ними й кіннотою, кіннота на крилах, гармати попереду, полководець позаду.

const KEY := "_own"               # під цією назвою битва лежить у BATTLES
const MAX := 16                   # більше загонів на бік поле й комп'ютер не люблять
const PURSES := {600: "Мала", 1000: "Середня", 1500: "Велика"}
## Доба: рік, яким міряють склад загонів, і хто тоді воював.
const AGES := {
	"first": {"name": "Перші походи, 1495", "year": 1495, "units": ["battaglia", "provisionati", "gascons", "crossbows", "gendarmes", "condottieri", "light_horse", "stradiots", "mounted_crossbows", "battery"], "sides": ["france", "venice", "swiss", "milan", "spain"]},
	"italy": {"name": "Італійські війни", "year": 1522, "units": ["battaglia", "landsknecht", "forlorn", "colunela", "gascons", "italians", "arquebus", "crossbows", "gendarmes", "light_horse", "stradiots", "ginetes", "mounted_arquebus", "battery"], "sides": ["spain", "france", "empire", "swiss", "venice"]},
	"thirty": {"name": "Тридцятилітня війна", "year": 1632, "units": ["tercio", "dutch", "brigade", "arquebus", "musketeers", "reiters", "cuirassiers", "swedes", "dragoons", "croats", "battery"], "sides": ["spain", "france", "empire", "sweden", "dutch"]},
}
const SIDES := {
	"spain": {"name": "Іспанія", "general": "Іспанський полководець", "color": "#c08a2e", "flag": ["#efe2c0", "#a8262c", "saltire"], "love": ["colunela", "tercio", "ginetes"]},
	"france": {"name": "Франція", "general": "Французький полководець", "color": "#4058a8", "flag": ["#33489a", "#f4ecd8", "cross"], "love": ["gascons", "gendarmes", "crossbows", "dutch"]},
	"empire": {"name": "Імперія", "general": "Імперський полководець", "color": "#c08a2e", "flag": ["#e3b93c", "#1c1a18", "saltire"], "love": ["landsknecht", "forlorn", "tercio", "croats", "cuirassiers"]},
	"swiss": {"name": "Швейцарці", "general": "Капітан кантонів", "color": "#a8262c", "flag": ["#a8262c", "#f4ecd8", "swiss"], "love": ["battaglia"]},
	"venice": {"name": "Венеція", "general": "Венеційський кондотьєр", "color": "#a8262c", "flag": ["#a8262c", "#e3b93c", "cross"], "love": ["italians", "provisionati", "condottieri", "stradiots", "light_horse"]},
	"milan": {"name": "Мілан", "general": "Міланський кондотьєр", "color": "#8a3a2c", "flag": ["#f2ead6", "#3b6ea5", "cross"], "love": ["provisionati", "condottieri", "mounted_crossbows"]},
	"sweden": {"name": "Швеція", "general": "Шведський полководець", "color": "#3b6ea5", "flag": ["#2f5f9a", "#e3b93c", "cross"], "love": ["brigade", "swedes", "musketeers", "dragoons"]},
	"dutch": {"name": "Нідерланди", "general": "Нідерландський полководець", "color": "#d9781e", "flag": ["#d9781e", "#f2ead6", "triband"], "love": ["dutch", "cuirassiers"]},
}
const MAPS := ["push", "fornovo", "ceresole", "ravenna", "marignano", "bicocca", "cerignola", "agnadello", "pavia", "landriano", "marciano", "nieuwpoort", "whitemountain", "breitenfeld", "lutzen", "rocroi"]
const SKIES := {"": "ясно", "overcast": "хмарно", "rain": "злива", "fog": "туман", "dusk": "смеркає", "night": "ніч"}


static func cost(forms: Dictionary, k: String) -> int:
	return int(forms[k].get("cost", 100))


static func price(forms: Dictionary, army: Dictionary) -> int:
	var n := 0
	for k: String in army: n += cost(forms, k) * int(army[k])
	return n


static func count(army: Dictionary) -> int:
	return army.values().reduce(func(a, b): return a + b, 0)


static func kind(forms: Dictionary, k: String) -> String:
	var bl: Array = forms[k]["blocks"]
	if bl[0]["role"] == "cav": return "horse"
	if bl[0]["role"] == "gun": return "guns"
	return "foot" if bl.any(func(b): return b["role"] in ["pike", "halberd"]) else "shot"


## Набрати самому: основа — піхота, на крила — кіннота, трохи стрільців і батарея. Улюблені роди своєї землі — частіше.
static func pick(forms: Dictionary, age: String, side: String, purse: int, rng: RandomNumberGenerator) -> Dictionary:
	var army := {}
	var left := purse
	var share := {"foot": rng.randf_range(0.5, 0.64), "horse": rng.randf_range(0.18, 0.3), "shot": rng.randf_range(0.06, 0.14), "guns": 0.1}
	var spent := {"foot": 0, "horse": 0, "shot": 0, "guns": 0}
	for step in 60:
		var can: Array = AGES[age]["units"].filter(func(k): return cost(forms, k) <= left and not (kind(forms, k) == "guns" and int(army.get(k, 0)) >= 2))
		if can.is_empty() or count(army) >= MAX - 1:
			break
		# чого бракує найдужче, з того й беремо
		var need: Array = can.map(func(k): return kind(forms, k))
		need.sort_custom(func(a, b): return float(spent[a]) / share[a] < float(spent[b]) / share[b])
		var of: Array = can.filter(func(k): return kind(forms, k) == need[0])
		# гаманець великий, а місць обмаль: дрібних загонів не набираємо, інакше гроші лишаться
		var each := float(left) / (MAX - 1 - count(army))
		var big: Array = of.filter(func(k): return cost(forms, k) >= each)
		if big.is_empty(): big = can.filter(func(k): return cost(forms, k) >= each)
		if not big.is_empty(): of = big
		var bag: Array = []
		for k: String in of:
			for i in (4 if k in SIDES[side]["love"] else 1): bag.append(k)
		var k: String = bag[rng.randi() % bag.size()]
		army[k] = int(army.get(k, 0)) + 1
		left -= cost(forms, k)
		spent[kind(forms, k)] += cost(forms, k)
	return army


## Місця: перша лінія до 5 загонів піхоти, решта — другою; стрільці по краях; кіннота на крилах.
static func place(forms: Dictionary, army: Dictionary, side: String, stance: String) -> Array:
	var by := {"foot": [], "shot": [], "horse": [], "guns": []}
	for k: String in army:
		for i in int(army[k]): by[kind(forms, k)].append(k)
	var out: Array = []
	var put := func(k: String, x: float, y: float):
		var s: Dictionary = SIDES[side]
		var f := {"type": k, "x": snappedf(clampf(x, -205.0, 205.0), 1.0), "y": y, "stance": "hold" if kind(forms, k) == "guns" else stance, "xp": 1}
		if not k in ["battaglia", "landsknecht"]:          # найманці ходять під своїм прапором
			f["color"] = s["color"]
			f["flag"] = s["flag"]
		out.append(f)
	var row := func(list: Array, y: float, gap: float):
		for i in list.size(): put.call(list[i], (i - (list.size() - 1) / 2.0) * gap, y)
	var front: Array = by["foot"].slice(0, 5)
	var gap := 68.0 if front.size() < 5 else 62.0
	row.call(front, 105.0, gap)
	row.call(by["foot"].slice(5), 158.0, 68.0)
	var edge: float = (front.size() - 1) / 2.0 * gap + 52.0 if not front.is_empty() else 30.0
	for i in by["shot"].size():
		put.call(by["shot"][i], (1.0 if i % 2 == 0 else -1.0) * (edge + 4.0 if i < 2 else 30.0 + 50.0 * (i / 2 - 1)), 98.0 if i < 2 else 132.0)
	var wing: float = edge + (40.0 if by["shot"].size() > 1 else 14.0)
	for i in by["horse"].size():
		put.call(by["horse"][i], (1.0 if i % 2 == 1 else -1.0) * maxf(wing, 150.0), 112.0 + 34.0 * (i / 2))
	for i in by["guns"].size():
		put.call(by["guns"][i], (i - (by["guns"].size() - 1) / 2.0) * 90.0 + 34.0, 74.0)
	var s: Dictionary = SIDES[side]
	out.append({"type": "general", "x": 0, "y": 190, "name": s["general"], "stance": "hold", "xp": 2, "color": s["color"], "flag": s["flag"]})
	return out


## Готова битва. plan: {age, map, sky, sides: [хто, хто], armies: [{рід: скільки}, …]}; перша сторона — гравець.
static func battle(forms: Dictionary, plan: Dictionary) -> Dictionary:
	var a: String = plan["sides"][0]
	var b: String = plan["sides"][1]
	var d := {"year": AGES[plan["age"]]["year"], "mood": {"overcast": "overcast", "rain": "overcast", "fog": "morning", "dusk": "dusk", "night": "dusk"}.get(plan["sky"], "clear"), "tab": "own", "name": "Своя битва", "map": plan["map"],
		"desc": "", "sides": [SIDES[a]["name"], SIDES[b]["name"]], "hints": ["", ""], "bad_war": true, "goal": null, "goals": null,
		"army0": place(forms, plan["armies"][0], a, "hold"), "army1": place(forms, plan["armies"][1], b, "advance")}
	if preload("res://scripts/sim/battle_state.gd").WEATHERS.has(plan["sky"]):
		d["weather"] = preload("res://scripts/sim/battle_state.gd").WEATHERS[plan["sky"]]
	return preload("res://scripts/sim/library.gd").patch(preload("res://scripts/sim/library.gd").under(d, "своя битва"), d)

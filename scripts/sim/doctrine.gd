extends RefCounted
## Доктрини й перки (data/doctrines.json): опис, вибір гравця перед боєм і зміни у формації.

const U := preload("res://scripts/data_util.gd")

static var ALL := {}
static var picks := {}           # "битва:сторона:номер" → перки, які обрав гравець


static func load_data() -> void:
	ALL = U.load_json("res://data/doctrines.json")


static func key(battle: String, side: int, i: int) -> String:
	return "%s:%d:%d" % [battle, side, i]


## Перки загону номер i зі списку військ: вибір гравця, а нема — типові з битви.
static func chosen(battle: String, side: int, i: int, entry: Dictionary, year := 9999) -> Array:
	return fit(entry["doctrine"], picks.get(key(battle, side, i), entry.get("perks", [])), year)


## Лишити тільки дозволене: відомі перки, не більше slots і не більше active активних.
static func fit(doc: String, list: Array, year := 9999) -> Array:
	var out: Array = []
	for p in list:
		if not p in out and can_add(doc, out, p, year):
			out.append(p)
	return out


static func can_add(doc: String, list: Array, p: String, year := 9999) -> bool:
	var d: Dictionary = ALL[doc]
	if not d["perks"].has(p) or list.size() >= int(d["slots"]) or not known(doc, p, year):
		return false
	return not is_active(doc, p) or list.filter(func(q): return is_active(doc, q)).size() < int(d["active"])


## Чи вже придумали цей перк у рік битви.
static func known(doc: String, p: String, year: int) -> bool:
	return year >= int(ALL[doc]["perks"][p].get("from", 0))


static func is_active(doc: String, p: String) -> bool:
	return ALL[doc]["perks"][p]["kind"] != "passive"


## Опис формації з урахуванням перків. Спільного опису не чіпає.
static func apply(def: Dictionary, doc: String, list: Array) -> Dictionary:
	var d: Dictionary = def.duplicate(true)
	var perks: Dictionary = ALL[doc]["perks"]
	for p in perks:
		var q: Dictionary = perks[p]
		if not p in list:
			if q.has("adds"):
				d["blocks"] = d["blocks"].filter(func(b): return b["id"] != q["adds"])
			if q.has("mode"):
				d["modes"].erase(q["mode"])      # цього шикування їх не вчили
			continue
		for b in d["blocks"]:
			b["n"] = q.get("n", {}).get(b["id"], b["n"])
			b["role"] = q.get("roles", {}).get(b["id"], b["role"])
	# місця — після того, як відомо, які шикування лишились
	for p in list:
		var at: Dictionary = perks[p].get("at", {})
		for m in at:
			if d["modes"].has(m):
				for id in at[m]:
					d["modes"][m]["at"][id].merge(at[m][id], true)
	return d


## Те, що перк міняє в усьому загоні: крок, втома, укриття.
static func train_all(f) -> void:
	for p in f.perks:
		var q: Dictionary = ALL[f.doctrine]["perks"][p]
		f.speed_k *= float(q.get("speed", 1.0))
		f.tire_k *= float(q.get("tire", 1.0))
		f.disc_perk += float(q.get("disc", 0.0))
		if q.has("work"):
			f.work = q["work"]
			f.own_work = true


## Вишкіл частини: перезарядка й удар по піках.
static func train(b, doc: String, list: Array) -> void:
	for p in list:
		var q: Dictionary = ALL[doc]["perks"][p]
		b.load_k *= float(q.get("load", {}).get(b.role, 1.0))
		b.edge *= float(q.get("edge", {}).get(b.role, 1.0))

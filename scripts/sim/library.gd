extends RefCounted
## Бібліотека сутностей: кожен рід війська, кожне поле й кожна битва — свій файл.
##   data/units/<ключ>.json     роди військ        data/maps/<ключ>.json      поля: земля, забудова, укриття
##   data/battles/<ключ>.json   битви: війська, назва, рік, погода, і яке поле — "map": "<ключ>"
## Спільне лишилось у data/formations.json (капітани, школи пік, частини) й data/battles.json (вкладки меню, порядок).
## Будь-що може спиратись на інше: "base": "<ключ>" — усе таке саме, крім написаного. Як саме зливається — patch(). Для людей — data/ЧИТАЙ.md.
## Із Godot пишемо в проєкт (щоб файл пішов у git), а зібрана гра — у теку гравця: у свій пакет вона писати не може.

const U := preload("res://scripts/data_util.gd")
const ROOT := "res://data/"
const USER := "user://data/"
const KINDS := ["units", "maps", "battles"]
const FIELD := ["lanes", "peaks", "hills", "ravines", "ditch", "sea", "villages", "forests", "marshes", "rivers", "walls", "mine", "works", "props"]      # що таке «поле»
static var FIELD_MORE: Array = FIELD + ["goal", "goals"]      # мета може лежати і в полі: тоді це запасна, битва має перевагу
static var home := ""            # тести: писати сюди, а не в проєкт
static var raw := {"units": {}, "maps": {}, "battles": {}}      # як у файлах
static var bad: Array[String] = []       # що не прочиталось чи не зійшлось


static func layers() -> Array:
	return [ROOT] + ([USER] if not OS.has_feature("editor") else []) + ([home] if home != "" else [])


static func dir(kind: String) -> String:
	return (home if home != "" else (ROOT if OS.has_feature("editor") else USER)) + kind + "/"


## Ключ → шлях. Пізніша тека заступає ранішу.
static func files(kind: String, where: Array = []) -> Dictionary:
	var out := {}
	for l: String in (where if not where.is_empty() else layers()):
		var d := l + kind + "/"
		for f in DirAccess.get_files_at(d) if DirAccess.dir_exists_absolute(d) else PackedStringArray():
			if f.ends_with(".json"):
				out[f.get_basename()] = d + f
	return out


static func has(kind: String, key: String) -> bool:
	return files(kind).has(key)


## Відбиток усіх файлів: змінився — отже, хтось правив JSON повз гру.
static func stamp() -> int:
	var l: Array = []
	for f in ["balance", "formations", "battles"]:
		l.append(FileAccess.get_modified_time(ROOT + f + ".json"))
	for k in KINDS:
		var d := files(k)
		for q in d:
			l.append([d[q], FileAccess.get_modified_time(d[q])])
	return hash(l)


## Прочитати файл; помилка — зрозумілими словами й з номером рядка.
static func read_file(path: String, called: String) -> Variant:
	var j := JSON.new()
	var t := FileAccess.get_file_as_string(path)
	if t.strip_edges() == "":
		bad.append("%s: файлу нема або він порожній" % called)
	elif j.parse(t) != OK:
		bad.append("%s: рядок %d: не читається (%s). Найчастіше це зайва або забута кома чи лапки" % [called, j.get_error_line() + 1, j.get_error_message()])
	elif not j.data is Dictionary:
		bad.append("%s: усередині має бути { … }" % called)
	else:
		return j.data
	return null


## Перечитати всі файли в raw. Зіпсований пропускаємо: решта гри має працювати.
static func read(where: Array = []) -> void:
	bad = []
	for kind: String in KINDS:
		raw[kind] = {}
		var l := files(kind, where)
		for k: String in l:
			var d = read_file(l[k], "%s/%s.json" % [kind, k])
			if d != null:
				raw[kind][k] = d
	# карти, збережені редактором до поділу на поля й битви: файл у maps, але з військами
	for k: String in raw["maps"]:
		if raw["maps"][k].has("army0") and not raw["battles"].has(k):
			raw["battles"][k] = raw["maps"][k]


# ---------- Злиття ----------

## Покласти зміни поверх основи: словники зливаються вглиб; списки речей із "id" — за id; решта заступає.
## null прибирає; ключ із плюсом ("army0+": […]) дописує в кінець списку.
static func patch(base, over) -> Variant:
	if base is Dictionary and over is Dictionary:
		var out: Dictionary = base.duplicate(true)
		for k in over:
			if over[k] == null:
				out.erase(k)
			elif str(k).ends_with("+") and over[k] is Array:
				var q := str(k).trim_suffix("+")
				out[q] = out.get(q, []) + over[k].duplicate(true)
			else:
				out[k] = patch(out.get(k), over[k])
		return out
	if base is Array and over is Array and not base.is_empty() and not over.is_empty() and base.all(_named) and over.all(_named):
		var out: Array = base.duplicate(true)
		for q: Dictionary in over:
			var at := -1
			for i in out.size():
				if out[i]["id"] == q["id"]:
					at = i
			if at < 0:
				out.append(q.duplicate(true))
			else:
				out[at] = patch(out[at], q)
		return out
	return over.duplicate(true) if over is Array or over is Dictionary else over


static func _named(q) -> bool:
	return q is Dictionary and q.has("id")


## Найменша зміна, що робить із base — full: лише її й пишемо у файл. Обернене до patch().
static func less(full: Dictionary, base: Dictionary) -> Dictionary:
	var out := {}
	for k in full:
		if not base.has(k) or _one(full[k]) != _one(base[k]):
			out[k] = full[k]
	for k in base:
		if not full.has(k):
			out[k] = null
	return out


## Сутність разом з усім, на чому стоїть. seen ловить коло: А спирається на Б, а Б — на А.
static func whole(kind: String, key: String, seen: Array = []) -> Dictionary:
	var d: Dictionary = raw[kind].get(key, {})
	if not d.has("base"):
		return d.duplicate(true)
	var b := str(d["base"])
	var called := "%s/%s.json" % [kind, key]
	if b in seen or b == key:
		_say("%s: «base» ходить по колу: %s" % [called, " → ".join(seen + [key, b])])
		return d.duplicate(true)
	if not raw[kind].has(b):
		_say("%s: «base»: нема «%s».%s" % [called, b, near(b, raw[kind].keys())])
		return d.duplicate(true)
	return patch(whole(kind, b, seen + [key]), d)


static func _say(t: String) -> void:
	if not t in bad:
		bad.append(t)


static func near(x: String, list: Array) -> String:
	var best := ""
	var s := 0.55
	for q in list:
		var k := x.similarity(str(q))
		if k > s:
			s = k
			best = str(q)
	return "" if best == "" else " Може, «%s»?" % best


## Рід війська. kin — на кого він схожий: за kin живуть звички комп'ютера, фігури й картинки, для яких нема своїх.
static func unit(key: String) -> Dictionary:
	var d := whole("units", key)
	if not _stands("units", key):
		d.erase("base")
	elif d.has("base"):
		if not d.has("kin"):
			d["kin"] = whole("units", str(d["base"])).get("kin", d["base"])
		# доби основи враховує era(): тут лише власні
		if raw["units"][key].has("eras"): d["eras"] = raw["units"][key]["eras"].duplicate(true)
		else: d.erase("eras")
	return d


## Чи доходить ланцюжок основ до кінця, без кола й без дірок.
static func _stands(kind: String, key: String) -> bool:
	var seen: Array = []
	while raw[kind].has(key) and not key in seen:
		if not raw[kind][key].has("base"):
			return true
		seen.append(key)
		key = str(raw[kind][key]["base"])
	return false


static func field(key: String) -> Dictionary:
	var out := {}
	var d := whole("maps", key)
	for k in FIELD_MORE:
		if d.has(k):
			out[k] = d[k]
	return out


## Те, на чому стоїть битва: основа плюс поле. Поверх цього лягає написане в її файлі.
static func under(d: Dictionary, called: String) -> Dictionary:
	var out := {}
	if d.has("base"):
		if raw["battles"].has(d["base"]):
			out = battle(str(d["base"]))
			out.erase("tab")
		else:
			_say("%s: «base»: нема «%s».%s" % [called, d["base"], near(str(d["base"]), raw["battles"].keys())])
	if d.get("map") != null:
		var m := str(d["map"])
		if raw["maps"].has(m):
			for k in FIELD:
				out.erase(k)
			out.merge(field(m))
		else:
			_say("%s: «map»: нема поля «%s».%s" % [called, m, near(m, raw["maps"].keys())])
	return out


static func battle(key: String) -> Dictionary:
	var d: Dictionary = raw["battles"][key]
	var called := "battles/%s.json" % key
	if d.has("base") and not _stands("battles", key):
		whole("battles", key)        # скаже, що саме не так
		d = d.duplicate(true)
		d.erase("base")
	return patch(under(d, called), d)


## Що писати у файл битви: лише відмінне від поля й основи.
static func slim(spec: Dictionary) -> Dictionary:
	var out := less(spec, under(spec, "битва"))
	for k in ["map", "base"]:
		if spec.has(k):
			out[k] = spec[k]
	return out


static func slim_field(spec: Dictionary) -> Dictionary:
	var out := {"name": spec.get("name", "Поле")}
	if str(spec.get("desc", "")) != "":
		out["desc"] = spec["desc"]
	for k in FIELD_MORE:
		if spec.has(k):
			out[k] = spec[k]
	return out


## Які битви стоять на цьому полі.
static func users(map: String) -> Array:
	return raw["battles"].keys().filter(func(k): return whole("battles", k).get("map") == map)


static func title(kind: String, key: String) -> String:
	return str(whole(kind, key).get("name", key))


## Усі сутності роду за порядком: спершу названі в _order, тоді решта за абеткою.
static func sorted(kind: String, order: Array) -> Array:
	var l: Array = raw[kind].keys()
	l.sort()
	return order.filter(func(k): return k in l) + l.filter(func(k): return not k in order)


const LAT := {"а": "a", "б": "b", "в": "v", "г": "h", "ґ": "g", "д": "d", "е": "e", "є": "ie", "ж": "zh", "з": "z", "и": "y", "і": "i", "ї": "i", "й": "i", "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch", "ю": "iu", "я": "ia"}

## Назва файлу латиницею; зайнята — з номером.
static func fresh_key(title: String, taken: Array) -> String:
	var s := ""
	for c in title.to_lower():
		s += LAT.get(c, c if c >= "a" and c <= "z" or c >= "0" and c <= "9" else ("" if c in ["ь", "'", "’"] else "_"))
	while "__" in s:
		s = s.replace("__", "_")
	s = s.trim_prefix("_").trim_suffix("_").left(40)
	if s == "":
		s = "novyi"
	var k := s
	var n := 2
	while k in taken:
		k = "%s_%d" % [s, n]
		n += 1
	return k


static func path(kind: String, key: String) -> String:
	return dir(kind) + key + ".json"


static func save(kind: String, key: String, d: Dictionary) -> int:
	DirAccess.make_dir_recursive_absolute(dir(kind))
	var f := FileAccess.open(path(kind, key), FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text(d))
	f.close()
	raw[kind][key] = d.duplicate(true)
	# битву з давнього файлу в maps уже переписано на нове місце: там лишаємо саме поле
	if kind == "battles" and raw["maps"].get(key, {}).has("army0"):
		save("maps", key, slim_field(raw["maps"][key]))
	return OK


static func remove(kind: String, key: String) -> void:
	raw[kind].erase(key)
	var p := path(kind, key)
	if not FileAccess.file_exists(p):
		return
	if home == "":
		OS.move_to_trash(ProjectSettings.globalize_path(p))
	if FileAccess.file_exists(p):            # кошика на цій системі нема
		DirAccess.remove_absolute(p)


## JSON, який зручно читати й порівнювати в git: рядок на загін, пагорб чи хату.
static func text(spec: Dictionary) -> String:
	var rows: Array = []
	for k in spec:
		var v = spec[k]
		var s := _one(v)
		if v is Array and not v.is_empty() and (v[0] is Dictionary or v[0] is Array) and s.length() > 90:
			s = "[\n\t\t" + ",\n\t\t".join(v.map(func(q): return _one(q))) + "\n\t]"
		rows.append("\t%s: %s" % [JSON.stringify(k), s])
	return "{\n" + ",\n".join(rows) + "\n}\n"


## Чи те саме, байдуже до порядку ключів і до того, ціле число чи 5.0.
static func same(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(JSON.parse_string(text(a)), "", true) == JSON.stringify(JSON.parse_string(text(b)), "", true)


static func _one(v) -> String:
	if v is Dictionary:
		return "{" + ", ".join(v.keys().map(func(k): return "%s: %s" % [JSON.stringify(k), _one(v[k])])) + "}"
	if v is Array:
		return "[" + ", ".join(v.map(func(q): return _one(q))) + "]"
	if v is float:
		return str(int(v)) if v == floorf(v) else str(snappedf(v, 0.01))
	return JSON.stringify(v)

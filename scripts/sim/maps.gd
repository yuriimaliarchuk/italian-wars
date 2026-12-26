extends RefCounted
## Карти з редактора: кожна — свій файл data/maps/<назва>.json. Формат той самий, що в битв із data/battles.json.
## Із Godot пишемо в проєкт (щоб карта пішла в git), а зібрана гра — у теку гравця: у свій пакет вона писати не може.

const U := preload("res://scripts/data_util.gd")
const HOME := "res://data/maps/"
const USER := "user://maps/"
static var home := HOME          # тести підставляють свою теку


static func dir() -> String:
	return home if OS.has_feature("editor") else USER


static func files() -> Dictionary:
	var out := {}
	for d: String in ([home] if home != HOME else [HOME, USER]):
		for f in DirAccess.get_files_at(d) if DirAccess.dir_exists_absolute(d) else PackedStringArray():
			if f.ends_with(".json"):
				out[f.get_basename()] = d + f
	return out


static func has(key: String) -> bool:
	return files().has(key)


## Усі карти: ключ → битва. Зіпсований файл пропускаємо: решта гри має працювати.
static func all() -> Dictionary:
	var out := {}
	var l := files()
	for k: String in l:
		var d = U.load_json(l[k])
		if d is Dictionary and d.has("army0") and d.has("army1"):
			d["tab"] = "own"
			out[k] = d
		else:
			push_warning("Карту не прочитати: " + l[k])
	return out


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
		s = "karta"
	var k := s
	var n := 2
	while k in taken:
		k = "%s_%d" % [s, n]
		n += 1
	return k


static func save(key: String, spec: Dictionary) -> int:
	DirAccess.make_dir_recursive_absolute(dir())
	var f := FileAccess.open(dir() + key + ".json", FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text(spec))
	f.close()
	return OK


static func remove(key: String) -> void:
	var l := files()
	if l.has(key):
		OS.move_to_trash(ProjectSettings.globalize_path(l[key])) if home == HOME else DirAccess.remove_absolute(l[key])
		if FileAccess.file_exists(l[key]):      # кошика на цій системі нема
			DirAccess.remove_absolute(l[key])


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


static func _one(v) -> String:
	if v is Dictionary:
		return "{" + ", ".join(v.keys().map(func(k): return "%s: %s" % [JSON.stringify(k), _one(v[k])])) + "}"
	if v is Array:
		return "[" + ", ".join(v.map(func(q): return _one(q))) + "]"
	if v is float:
		return str(int(v)) if v == floorf(v) else str(snappedf(v, 0.01))
	return JSON.stringify(v)

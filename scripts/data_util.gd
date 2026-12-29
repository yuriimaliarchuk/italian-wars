extends RefCounted
## Спільне для читання data/*.json: розділи балансу й приведення типів.


static func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Не вдалося відкрити " + path)
		return {}
	return JSON.parse_string(f.get_as_text())


## Файл балансу поділено на розділи для зручності читання. Повертає пласкі «НАЗВА → значення»,
## без службових ключів, що починаються з «_» (пояснення, примітки).
static func flatten(d: Variant) -> Dictionary:
	var out := {}
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for sec in d:
		if str(sec).begins_with("_") or typeof(d[sec]) != TYPE_DICTIONARY:
			continue
		for k in d[sec]:
			if not str(k).begins_with("_"):
				out[k] = d[sec][k]
	return out


## Приводить значення з JSON до типу запасного значення з коду (JSON усі числа робить дробовими).
static func like(template: Variant, v: Variant) -> Variant:
	match typeof(template):
		TYPE_INT:
			return int(v)
		TYPE_FLOAT:
			return float(v)
		TYPE_ARRAY:
			var a: Array = []
			for i in range(v.size()):
				a.append(like(template[mini(i, template.size() - 1)], v[i]) if template.size() > 0 else v[i])
			return a
		TYPE_DICTIONARY:
			var o: Dictionary = {}
			for k in v:
				o[k] = like(template[k], v[k]) if template.has(k) else v[k]
			return o
	return v


## JSON усі числа робить дробовими; цілі вертаємо цілими, хоч би як глибоко вони лежали.
static func whole(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Array:
		return v.map(whole)
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = whole(v[k])
		return o
	return v

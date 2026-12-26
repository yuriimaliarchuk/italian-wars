extends RefCounted
## Перевірка data/*.json: одрук у числі чи назві має дати зрозуміле повідомлення, а не дивну поведінку в бою.
## Гра показує перші помилки віконцем на старті, тести — усі.

const ROLES := ["pike", "shot", "musket", "sword", "halberd", "cav", "gun", "lightgun"]
const FIRES := ["", "salvo", "ranks", "none", "caracole", "volley"]
const FILES := ["balance", "formations", "battles", "doctrines"]

static var bad: Array[String] = []


static func say(where: String, what: String) -> void:
	bad.append("%s: %s" % [where, what])


static func run(path := "res://data") -> Array[String]:
	bad = []
	var d := {}
	for f in FILES:
		var j := JSON.new()
		var text := FileAccess.get_file_as_string("%s/%s.json" % [path, f])
		if text == "":
			say(f + ".json", "файлу нема або він порожній")
		elif j.parse(text) != OK:
			say(f + ".json", "рядок %d: не читається (%s). Найчастіше це зайва або забута кома чи лапки" % [j.get_error_line() + 1, j.get_error_message()])
		else:
			d[f] = j.data
	if d.size() < FILES.size():
		return bad
	_balance(d["balance"])
	_forms(d["formations"])
	_battles(d["battles"], d["formations"], d["doctrines"])
	return bad


static func num(where: String, o: Dictionary, k: String, lo: float, hi: float, need := true) -> void:
	if not o.has(k):
		if need:
			say(where, "нема «%s»" % k)
	elif not (o[k] is float or o[k] is int):
		say(where, "«%s» має бути числом, а там %s" % [k, JSON.stringify(o[k])])
	elif o[k] < lo or o[k] > hi:
		say(where, "«%s» = %s, а має бути від %s до %s" % [k, str(o[k]), str(lo), str(hi)])


static func near(x: String, list: Array) -> String:
	var best := ""
	var s := 0.55
	for q in list:
		var k := x.similarity(str(q))
		if k > s:
			s = k
			best = str(q)
	return "" if best == "" else " Може, «%s»?" % best


static func _balance(d: Dictionary) -> void:
	var seen := {}
	for sec in d:
		if str(sec).begins_with("_") or not d[sec] is Dictionary:
			continue
		for k in d[sec]:
			if str(k).begins_with("_"):
				continue
			if seen.has(k):
				say("balance.json", "«%s» є двічі: у «%s» і в «%s»" % [k, seen[k], sec])
			seen[k] = sec
			var v = d[sec][k]
			if v is String and str(v).is_valid_float():
				say("balance.json", "«%s» у лапках: %s. Число пишуть без лапок" % [k, v])
			elif v == null:
				say("balance.json", "«%s» порожнє" % k)


static func _forms(d: Dictionary) -> void:
	for t in d:
		if str(t).begins_with("_"):
			continue
		var w := "formations.json, %s" % t
		var f: Dictionary = d[t]
		for k in ["name", "color", "blocks", "modes", "morale"]:
			if not f.has(k):
				say(w, "нема «%s»" % k)
		if not f.has("blocks") or not f.has("modes"):
			continue
		num(w, f, "morale", 1, 200)
		num(w, f, "disc", 0, 1, false)
		var ids: Array = []
		for b in f["blocks"]:
			var id := str(b.get("id", "?"))
			if id in ids:
				say(w, "дві частини з назвою «%s»" % id)
			ids.append(id)
			if not b.get("role", "") in ROLES:
				say(w, "частина «%s»: невідомий рід «%s».%s" % [id, b.get("role", ""), near(str(b.get("role", "")), ROLES)])
			num(w + ", частина " + id, b, "n", 1, 1000)
		if f["modes"].is_empty():
			say(w, "нема жодного шикування")
		for m in f["modes"]:
			var md: Dictionary = f["modes"][m]
			var wm := "%s, шикування %s" % [w, m]
			num(wm, md, "speed", 0, 5)
			num(wm, md, "push", 0, 10)
			var at: Dictionary = md.get("at", {})
			for id in ids:
				if not at.has(id):
					say(wm, "частина «%s» не має місця" % id)
			for id in at:
				if not id in ids:
					say(wm, "місце для «%s», а такої частини нема.%s" % [id, near(id, ids)])
				else:
					num(wm + ", " + id, at[id], "x", -200, 200)
					num(wm + ", " + id, at[id], "y", -200, 200)
					num(wm + ", " + id, at[id], "cols", 1, 400, false)


## Одна карта з редактора: що саме завадить почати бій.
static func map(spec: Dictionary, forms: Dictionary) -> Array[String]:
	bad = []
	_battles({"_": {}, "карта": spec}, forms, preload("res://scripts/sim/doctrine.gd").ALL)
	var out: Array[String] = []
	for l in bad:
		out.append(l.trim_prefix("battles.json, карта").trim_prefix(", ").trim_prefix(": "))
	bad = []
	return out


static func _battles(d: Dictionary, forms: Dictionary, docs: Dictionary) -> void:
	var types := forms.keys().filter(func(k): return not str(k).begins_with("_"))
	for k in d:
		if str(k).begins_with("_") or not d[k] is Dictionary:
			continue
		var b: Dictionary = d[k]
		var w := "battles.json, %s" % k
		for q in ["sides", "hints"]:
			if not b.get(q) is Array or b[q].size() != 2:
				say(w, "«%s» — це два написи: для першої сторони й для другої" % q)
		for p in b.get("props", []):
			if not p is Array or p.size() < 3:
				say(w, "«props»: річ пишеться так: [\"barrel\", x, y, поворот, розмір]")
			elif not FileAccess.file_exists("res://models/%s.glb" % p[0]) and not ResourceLoader.exists("res://models/%s.glb" % p[0]):
				say(w, "«props»: нема файлу models/%s.glb" % p[0])
		for s in 2:
			var army = b.get("army%d" % s)
			if not army is Array or army.is_empty():
				say(w, "«army%d» порожня: у кожної сторони має бути хоч один загін" % s)
				continue
			for i in army.size():
				var a: Dictionary = army[i]
				var wa := "%s, army%d, загін %d (%s)" % [w, s, i + 1, a.get("name", a.get("type", "?"))]
				var t := str(a.get("type", ""))
				if not t in types:
					say(wa, "нема такої формації: «%s».%s" % [t, near(t, types)])
					continue
				num(wa, a, "x", -300, 300)
				num(wa, a, "y", -300, 300)
				num(wa, a, "morale", 1, 200, false)
				num(wa, a, "disc", 0, 1, false)
				num(wa, a, "xp", 0, 3, false)
				if a.has("mode") and not forms[t]["modes"].has(a["mode"]) and not a.has("doctrine"):
					say(wa, "нема шикування «%s».%s" % [a["mode"], near(str(a["mode"]), forms[t]["modes"].keys())])
				if a.has("doctrine"):
					if not docs.has(a["doctrine"]):
						say(wa, "нема доктрини «%s».%s" % [a["doctrine"], near(str(a["doctrine"]), docs.keys())])
						continue
					for p in a.get("perks", []):
						if not docs[a["doctrine"]]["perks"].has(p):
							say(wa, "нема перка «%s».%s" % [p, near(p, docs[a["doctrine"]]["perks"].keys())])

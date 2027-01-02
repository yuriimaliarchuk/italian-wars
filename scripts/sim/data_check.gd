extends RefCounted
## Перевірка data/*.json: одрук у числі чи назві має дати зрозуміле повідомлення, а не дивну поведінку в бою.
## Гра показує перші помилки віконцем на старті, тести — усі.

const ROLES := ["pike", "shot", "musket", "sword", "halberd", "cav", "gun", "lightgun"]
const FIRES := ["", "salvo", "ranks", "none", "caracole", "volley", "dash", "loose"]
const FILES := ["balance", "formations", "battles", "doctrines"]
const Lib := preload("res://scripts/sim/library.gd")
const U := preload("res://scripts/data_util.gd")
# ключі, які гра розуміє: решта — майже завжди одрук. Ключі з «_» попереду — нотатки для людей
static var KNOW_BATTLE: Array = ["base", "map", "tab", "year", "mood", "weather", "spirit", "name", "desc", "sides", "hints", "army0", "army1", "goal", "goals", "works0", "works1", "deploy0", "deploy1", "powder_blast", "bad_war", "surprise", "still", "balance"] + Lib.FIELD
static var KNOW_MAP: Array = ["base", "name", "desc", "goal", "goals"] + Lib.FIELD
const KNOW_SQUAD := ["type", "id", "x", "y", "mode", "stance", "xp", "color", "flag", "name", "pikes", "morale", "disc", "pic", "tongue", "set", "doctrine", "perks", "turn", "later"]
const Doctrine := preload("res://scripts/sim/doctrine.gd")
const KNOW_UNIT := ["base", "kin", "staff", "tongue", "pikes", "name", "short", "nation", "color", "flag", "disc", "morale", "desc", "blocks", "modes", "mode", "eras", "card", "counter", "file", "cost", "mount"]

static var bad: Array[String] = []


static func say(where: String, what: String) -> void:
	bad.append("%s: %s" % [where, what])


## extra — тека, що заступає data (тести кладуть туди навмисне зіпсоване).
static func run(extra := "") -> Array[String]:
	bad = []
	var kept := Lib.raw.duplicate()
	Lib.read(Lib.layers() + ([extra] if extra != "" else []))
	var d := {}
	for f: String in FILES:
		var p := extra + f + ".json"
		d[f] = Lib.read_file(p if extra != "" and FileAccess.file_exists(p) else Lib.ROOT + f + ".json", f + ".json")
	if d.values().all(func(x): return x != null):
		Doctrine.ALL = d["doctrines"]
		_balance(d["balance"])
		var forms: Dictionary = d["formations"]
		var units := {}
		for k: String in Lib.raw["units"]:
			_keys("units/%s.json" % k, Lib.raw["units"][k], KNOW_UNIT)
			units[k] = Lib.unit(k)
			if units[k].has("blocks") and units[k].has("modes"):
				forms[k] = units[k]
		_forms(units)
		for k: String in Lib.raw["maps"]:
			var w := "maps/%s.json" % k
			if not Lib.raw["maps"][k].has("army0"):
				_keys(w, Lib.raw["maps"][k], KNOW_MAP)
			_field(w, Lib.whole("maps", k))
		for k: String in Lib.raw["battles"]:
			_keys("battles/%s.json" % k, Lib.raw["battles"][k], KNOW_BATTLE)
			_battle("battles/%s.json" % k, Lib.battle(k), forms, U.flatten(d["balance"]))
	# спершу причина (не прочиталось, нема основи), тоді те, що з неї випливає
	bad = Lib.bad + bad.filter(func(l): return not l in Lib.bad) as Array[String]
	if extra != "":
		Lib.raw = kept
	return bad


static func _keys(w: String, d: Dictionary, know: Array) -> void:
	for k: String in d:
		if not k.begins_with("_") and not k.trim_suffix("+") in know:
			say(w, "невідомий ключ «%s».%s" % [k, near(k, know)])


static func num(where: String, o: Dictionary, k: String, lo: float, hi: float, need := true) -> void:
	if not o.has(k):
		if need:
			say(where, "нема «%s»" % k)
	elif not (o[k] is float or o[k] is int):
		say(where, "«%s» має бути числом, а там %s" % [k, JSON.stringify(o[k])])
	elif o[k] < lo or o[k] > hi:
		say(where, "«%s» = %s, а має бути від %s до %s" % [k, str(o[k]), str(lo), str(hi)])


static func near(x: String, list: Array) -> String:
	return Lib.near(x, list)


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
		var w := "units/%s.json" % t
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
			num(w + ", частина " + id, b, "arms", 1, 8, false)
			for k in ["hit", "guard", "heft", "chase", "side"]:
				num(w + ", частина " + id, b, k, 0.1, 5, false)
		if f.has("mode") and not f["modes"].has(f["mode"]):
			say(w, "нема шикування «%s».%s" % [f["mode"], near(str(f["mode"]), f["modes"].keys())])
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
					num(wm + ", " + id, at[id], "gap", 1, 5, false)


## Одна битва з редактора: що саме завадить її почати.
static func map(spec: Dictionary, forms: Dictionary) -> Array[String]:
	var was := bad
	bad = []
	_battle("", spec, forms, {})
	_field("", spec)
	var out: Array[String] = []
	for l in bad:
		out.append(l.trim_prefix(", ").trim_prefix(": "))
	bad = was
	return out


## Земля, забудова, укриття: числа на місці й у розумних межах.
static func _field(w: String, d: Dictionary) -> void:
	for q in [["hills", ["x", "y", "r", "h"]], ["forests", ["x", "y", "r"]], ["marshes", ["x", "y", "r"]], ["villages", ["x", "y", "r"]], ["works", ["ax", "ay", "bx", "by"]], ["ravines", ["w", "d"]], ["rivers", ["w"]]]:
		var l = d.get(q[0], [])
		if not l is Array:
			say(w, "«%s» має бути списком [ … ]" % q[0])
			continue
		for i in l.size():
			var wi := "%s, %s, %d-й" % [w, q[0], i + 1]
			if not l[i] is Dictionary:
				say(wi, "має бути { … }")
				continue
			for k in q[1]:
				num(wi, l[i], k, -450, 450)
			if q[0] in ["ravines", "rivers"] and (not l[i].get("pts") is Array or l[i]["pts"].size() < 2):
				say(wi, "«pts» — це бодай дві точки: [[x, y], [x, y]]")
			if q[0] == "villages":
				for h in l[i].get("houses", [null]):
					if not h is Array or h.size() < 3:
						say(wi, "«houses»: хата пишеться так: [x, y, поворот] або [x, y, поворот, \"church\"]")
						break
			if q[0] == "works" and not l[i].get("kind", "") in ["wall", "hedge", "gabions", "stakes"]:
				say(wi, "невідоме укриття «%s».%s" % [l[i].get("kind", ""), near(str(l[i].get("kind", "")), ["wall", "hedge", "gabions", "stakes"])])
	for q in d.get("walls", []):
		if not q is Dictionary or not q.get("pts") is Array or q["pts"].size() < 2:
			say(w, "«walls»: мур — це { \"pts\": [[x, y], [x, y], …], \"side\": 0 чи 1 }")
			continue
		for g in q.get("gaps", []):
			if not g is Dictionary or not g.get("at") is Array or g["at"].size() != 2:
				say(w, "«walls», «gaps»: слабке місце — це { \"at\": [x, y], \"w\": ширина, \"hp\": скільки ядер витримає }")
				continue
			num(w + ", walls, gaps", g, "w", 6, 60)
			var at := Vector2(g["at"][0], g["at"][1])
			var near := INF
			for i in q["pts"].size() - 1:
				near = minf(near, WarState.seg_dist(at, Vector2(q["pts"][i][0], q["pts"][i][1]), Vector2(q["pts"][i + 1][0], q["pts"][i + 1][1])))
			if near > 3.5:
				say(w, "«walls», «gaps»: [%s, %s] стоїть не на мурі, а за %d м від нього" % [g["at"][0], g["at"][1], int(near)])
	if d.has("mine"):
		for k in ["x", "y"]:
			num(w + ", mine", d["mine"], k, -450, 450)
	if d.has("ditch"):
		for k in ["ax", "ay", "bx", "by", "w"]:
			num(w + ", ditch", d["ditch"], k, -450, 450)
	if d.has("sea") and (not d["sea"] is Array or d["sea"].size() != 3):
		say(w, "«sea» — три числа: край води спершу, наприкінці, за скільки секунд")
	for p in d.get("props", []):
		if not p is Array or p.size() < 3:
			say(w, "«props»: річ пишеться так: [\"barrel\", x, y, поворот, розмір]")
		elif not FileAccess.file_exists("res://models/%s.glb" % p[0]) and not ResourceLoader.exists("res://models/%s.glb" % p[0]):
			say(w, "«props»: нема файлу models/%s.glb" % p[0])


static func _battle(w: String, b: Dictionary, forms: Dictionary, balance: Dictionary) -> void:
	var types := forms.keys().filter(func(k): return not str(k).begins_with("_"))
	for q in ["sides", "hints"]:
		if not b.get(q) is Array or b[q].size() != 2:
			say(w, "«%s» — це два написи: для першої сторони й для другої" % q)
	if not b.has("name"):
		say(w, "нема «name»")
	if b.has("goals") and not b.has("goal"):
		say(w, "«goals» — це додаткові мети; спершу потрібна головна, «goal»")
	for g in ([b["goal"]] if b.has("goal") else []) + (b["goals"] if b.get("goals") is Array else []):
		for k in ["x", "y", "r"]:
			num(w + ", мета «%s»" % g.get("name", "?"), g, k, -300, 300)
		if g.has("w"):
			num(w + ", мета «%s»" % g.get("name", "?"), g, "w", 0.1, 1)
	if not balance.is_empty():
		for k in b.get("balance", {}):
			if not balance.has(k):
				say(w, "«balance»: нема числа «%s».%s" % [k, near(str(k), balance.keys())])
	for s in 2:
		var army = b.get("army%d" % s)
		if not army is Array or army.is_empty():
			say(w, "«army%d» порожня: у кожної сторони має бути хоч один загін" % s)
			continue
		for i in army.size():
			var a: Dictionary = army[i]
			var wa := "%s, army%d, загін %d (%s)" % [w, s, i + 1, a.get("name", a.get("type", "?"))]
			_keys(wa, a, KNOW_SQUAD)
			var t := str(a.get("type", ""))
			if not t in types:
				say(wa, "нема такого роду війська: «%s».%s" % [t, near(t, types)])
				continue
			num(wa, a, "x", -300, 300)
			num(wa, a, "y", -300, 300)
			num(wa, a, "morale", 1, 200, false)
			num(wa, a, "disc", 0, 1, false)
			num(wa, a, "xp", 0, 3, false)
			var f: Dictionary = forms[t]
			if a.has("set"):
				if not a["set"] is Dictionary:
					say(wa, "«set» — це { … } з тим, що міняється в роді війська")
					continue
				_keys(wa + ", set", a["set"], KNOW_UNIT)
				for q in a["set"].get("blocks", []):
					if not f["blocks"].any(func(x): return x["id"] == q.get("id")):
						say(wa, "«set»: частини «%s» у цього роду нема.%s" % [q.get("id", "?"), near(str(q.get("id", "")), f["blocks"].map(func(x): return x["id"]))])
				f = Lib.patch(f, a["set"])
			if a.has("doctrine"):
				var docs: Dictionary = Doctrine.ALL
				if not docs.has(a["doctrine"]):
					say(wa, "нема доктрини «%s».%s" % [a["doctrine"], near(str(a["doctrine"]), docs.keys())])
					continue
				for p in a.get("perks", []):
					if not docs[a["doctrine"]]["perks"].has(p):
						say(wa, "нема перка «%s».%s" % [p, near(p, docs[a["doctrine"]]["perks"].keys())])
			elif a.has("mode") and not f["modes"].has(a["mode"]):
				say(wa, "нема шикування «%s».%s" % [a["mode"], near(str(a["mode"]), f["modes"].keys())])

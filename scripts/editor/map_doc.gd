extends RefCounted
## Те, що правлять у редакторі: битва або саме поле. Самі дані (словник, як у data/battles), дії над ними й «скасувати».
## Нічого не знає ні про картинку, ні про кнопки, тож перевіряється тестами без вікна.
##
## Річ на карті називаємо масивом: ["hill", i], ["ravine", i], ["village", i], ["house", село, хата], ["forest", i], ["marsh", i],
## ["work", i], ["prop", i], ["unit", сторона, i], ["ditch"], ["sea"], ["goal"], ["aim", i] — додаткові мети.

const Lib := preload("res://scripts/sim/library.gd")
const EDGE := 295.0
const LISTS := {"hill": "hills", "ravine": "ravines", "village": "villages", "forest": "forests", "marsh": "marshes", "river": "rivers", "work": "works", "prop": "props", "aim": "goals"}
const ONE := ["ditch", "sea", "goal"]
const WORKS := {"wall": "Мур", "hedge": "Живопліт", "gabions": "Тури", "stakes": "Кілки"}
const NATIONS := {
	"Іспанія": ["#c08a2e", ["#efe2c0", "#a8262c", "saltire"]], "Франція": ["#4058a8", ["#33489a", "#f4ecd8", "cross"]],
	"Швейцарія": ["#a8262c", ["#a8262c", "#f4ecd8", "swiss"]], "Ландскнехти": ["#7a4f9a", ["#c9a227", "#1e1a17", "saltire"]],
	"Нідерланди": ["#d9781e", ["#d9781e", "#f2ead6", "triband"]], "Англія": ["#b8402e", ["#f2ead6", "#b8402e", "cross"]],
	"Швеція": ["#3b6ea5", ["#2f5f9a", "#e3b93c", "cross"]], "Чехія": ["#8a2f3a", ["#a8262c", "#f2ead6", "triband"]],
	"Чорні": ["#2e2a28", ["#1e1a17", "#e8e0d0", "cross"]],
}
const UNDO := 200

var spec := {}
var kind := "battles"           # "battles" — битва, "maps" — лише поле
var key := ""                   # файл у data/battles чи data/maps; порожньо — ще не збережено
var nation := ["Іспанія", "Франція"]      # чиї прапори дістане новий загін
var _kept := {}                 # як було після останньої завершеної дії
var _undo: Array = []
var _redo: Array = []
var _saved := ""


static func blank() -> Dictionary:
	return {"year": 1520, "mood": "overcast", "name": "Нова битва", "desc": "", "sides": ["Іспанія", "Франція"], "hints": ["", ""],
		"spirit": [0, 0], "lanes": randi() % 628, "hills": [], "army0": [], "army1": []}


func _init() -> void:
	open(blank())


func open(d: Dictionary, k := "", what := "battles") -> void:
	kind = what
	spec = d.duplicate(true)
	key = k
	_kept = spec.duplicate(true)
	_undo = []
	_redo = []
	_saved = JSON.stringify(spec)


## Копія готової битви: свій файл, свої дороги, а оригінал лишається цілим.
func copy_of(d: Dictionary, k: String) -> void:
	var c := d.duplicate(true)
	c.erase("tab")
	c["name"] = str(d["name"]) + " (копія)"
	if not c.has("lanes"):
		c["lanes"] = hash(k) % 628
	open(c)


## Поставити битву на інше поле; "" — відв'язати: земля лишається, але вже своя. Війська не чіпаємо.
func stand_on(map: String) -> void:
	if map == "":
		spec.erase("map")
		return
	for k in Lib.FIELD:
		spec.erase(k)
	spec["map"] = map
	spec.merge(Lib.field(map))


## Що в цій битві не таке, як у її полі.
func strays() -> Array:
	if not spec.has("map"):
		return []
	var f := Lib.field(str(spec["map"]))
	return Lib.FIELD.filter(func(k): return Lib._one(spec.get(k)) != Lib._one(f.get(k)))


## Скільки людей у частинах із таким id: поправка лише цьому загонові.
static func set_men(o: Dictionary, ids: Array, n: int) -> void:
	var s: Dictionary = o.get("set", {})
	var add: Array = ids.map(func(i): return {"id": i, "n": n})
	s["blocks"] = Lib.patch(s["blocks"], add) if s.has("blocks") else add
	o["set"] = s


func dirty() -> bool:
	return JSON.stringify(spec) != _saved


func saved(k: String) -> void:
	key = k
	_saved = JSON.stringify(spec)


# ---------- Скасувати й повернути ----------

## Дію завершено: від попереднього стану можна вернутись. Нічого не змінилось — нічого й не пишемо.
func commit() -> bool:
	if spec.hash() == _kept.hash():
		return false
	_undo.append(_kept)
	if _undo.size() > UNDO:
		_undo.pop_front()
	_redo = []
	_kept = spec.duplicate(true)
	return true


## Кинути незавершену дію (або почати перетягування з того самого місця).
func rewind() -> void:
	spec = _kept.duplicate(true)


func undo() -> bool:
	rewind()
	if _undo.is_empty():
		return false
	_redo.append(_kept)
	_kept = _undo.pop_back()
	rewind()
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(_kept)
	_kept = _redo.pop_back()
	rewind()
	return true


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


# ---------- Речі ----------

func all() -> Array:
	var out: Array = []
	for s in 2:
		for i in spec["army%d" % s].size():
			out.append(["unit", s, i])
	for i in spec.get("villages", []).size():
		for j in spec["villages"][i]["houses"].size():
			out.append(["house", i, j])
	for k in ["aim", "prop", "work", "ravine", "river", "forest", "marsh", "village", "hill"]:
		for i in spec.get(LISTS[k], []).size():
			out.append([k, i])
	for k in ONE:
		if spec.has(k):
			out.append([k])
	return out


## Словник чи масив самої речі; нема такої — null.
func of(r: Array):
	if r.is_empty():
		return null
	var l: Array
	match r[0]:
		"unit":
			l = spec["army%d" % r[1]]
		"house":
			var v = of(["village", r[1]])
			l = v["houses"] if v != null else []
		"ditch", "sea", "goal":
			return spec.get(r[0])
		_:
			l = spec.get(LISTS[r[0]], [])
	return l[r[-1]] if r[-1] < l.size() else null


static func _v(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func _r1(x: float) -> float:
	return roundf(x * 10.0) / 10.0


func at(r: Array) -> Vector2:
	var o = of(r)
	match r[0]:
		"unit":
			return Vector2(o["x"], float(o["y"]) * (1.0 if r[1] == 0 else -1.0))
		"house":
			return at(["village", r[1]]) + _v(o)
		"prop":
			return Vector2(o[1], o[2])
		"sea":
			return Vector2(o[0], 0)
		"hill":
			return (Vector2(o["x"], o["y"]) + Vector2(o["x2"], o["y2"])) / 2.0 if o.has("x2") else Vector2(o["x"], o["y"])
		"ravine", "river":
			var c := Vector2.ZERO
			for p in o["pts"]:
				c += _v(p) / o["pts"].size()
			return c
		"ditch", "work":
			return Vector2(float(o["ax"]) + float(o["bx"]), float(o["ay"]) + float(o["by"])) / 2.0
	return Vector2(o["x"], o["y"])


func shift(r: Array, d: Vector2) -> void:
	var o = of(r)
	var c := at(r)
	d = (c + d).clamp(Vector2(-EDGE, -EDGE), Vector2(EDGE, EDGE)) - c
	match r[0]:
		"unit":
			o["x"] = roundf(c.x + d.x)
			o["y"] = roundf((c.y + d.y) * (1.0 if r[1] == 0 else -1.0))
		"house":
			o[0] = _r1(float(o[0]) + d.x)
			o[1] = _r1(float(o[1]) + d.y)
		"prop":
			o[1] = _r1(c.x + d.x)
			o[2] = _r1(c.y + d.y)
		"sea":
			o[1] = roundf(float(o[1]) + d.x)
			o[0] = roundf(c.x + d.x)
		"ravine", "river":
			for p in o["pts"] + o.get("fords", []):
				p[0] = _r1(float(p[0]) + d.x)
				p[1] = _r1(float(p[1]) + d.y)
		_:
			for q in [["x", "y"], ["x2", "y2"], ["ax", "ay"], ["bx", "by"]]:
				if o.has(q[0]):
					o[q[0]] = _r1(float(o[q[0]]) + d.x)
					o[q[1]] = _r1(float(o[q[1]]) + d.y)


## За що річ можна тягнути: [[назва, місце], …]. Кінці ліній, радіус, поворот, точки яру; «m…» — серединка: потягнеш — з'явиться нова точка.
func handles(r: Array) -> Array:
	var o = of(r)
	var out: Array = []
	if o == null:
		return out
	match r[0]:
		"hill":
			if o.has("x2"):
				var a := Vector2(o["x"], o["y"])
				var b := Vector2(o["x2"], o["y2"])
				out = [["a", a], ["b", b], ["r", (a + b) / 2.0 + (b - a).normalized().orthogonal() * float(o["r"])]]
			else:
				out = [["r", at(r) + Vector2(o["r"], 0)]]
		"village", "forest", "marsh", "goal", "aim":
			out = [["r", at(r) + Vector2(o["r"], 0)]]
		"ditch", "work":
			out = [["a", Vector2(o["ax"], o["ay"])], ["b", Vector2(o["bx"], o["by"])]]
		"house":
			out = [["turn", at(r) + Vector2.from_angle(deg_to_rad(float(o[2]))) * 13.0]]
		"prop":
			out = [["turn", at(r) + Vector2.from_angle(deg_to_rad(float(o[3]) if o.size() > 3 else 0.0)) * 7.0]]
		"ravine", "river":
			for i in o.get("fords", []).size():
				out.append(["f%d" % i, _v(o["fords"][i])])
			for i in o["pts"].size():
				out.append(["p%d" % i, _v(o["pts"][i])])
			for i in o["pts"].size() - 1:
				out.append(["m%d" % i, (_v(o["pts"][i]) + _v(o["pts"][i + 1])) / 2.0])
	return out


func pull(r: Array, h: String, p: Vector2) -> void:
	var o = of(r)
	p = p.clamp(Vector2(-EDGE, -EDGE), Vector2(EDGE, EDGE))
	match h:
		"r":
			var lim: Array = {"hill": [12, 160], "village": [14, 70], "forest": [6, 90], "marsh": [12, 90], "goal": [10, 60], "aim": [10, 60]}[r[0]]
			var d := at(r).distance_to(p)
			if o.has("x2"):
				d = Geometry2D.get_closest_point_to_segment_uncapped(p, Vector2(o["x"], o["y"]), Vector2(o["x2"], o["y2"])).distance_to(p)
			o["r"] = clampf(roundf(d), lim[0], lim[1])
		"a", "b":
			var ks: Array = [["x", "y"], ["x2", "y2"]] if r[0] == "hill" else [["ax", "ay"], ["bx", "by"]]
			var me: Array = ks[0 if h == "a" else 1]
			var he: Array = ks[1 if h == "a" else 0]
			var q := Vector2(o[he[0]], o[he[1]])
			if q.distance_to(p) < 5.0:
				p = q + (q.direction_to(p) if q != p else Vector2.RIGHT) * 5.0
			o[me[0]] = _r1(p.x)
			o[me[1]] = _r1(p.y)
		"turn":
			var a := roundf(rad_to_deg((p - at(r)).angle()))
			if r[0] == "prop":
				while o.size() < 5:
					o.append(1.0 if o.size() == 4 else 0.0)
				o[3] = a
			else:
				o[2] = a
		_:
			var i := int(h.substr(1))
			if h[0] == "f":          # брід
				o["fords"][i][0] = _r1(p.x)
				o["fords"][i][1] = _r1(p.y)
				return
			if h[0] == "m":
				o["pts"].insert(i + 1, [0, 0])
				i += 1
			o["pts"][i] = [_r1(p.x), _r1(p.y)]


## Прибрати точку яру; з двох останніх не прибираємо.
func drop_point(r: Array, i: int) -> bool:
	var o = of(r)
	if not r[0] in ["ravine", "river"] or o["pts"].size() < 3 or i >= o["pts"].size():
		return false
	o["pts"].remove_at(i)
	return true


func remove(r: Array) -> void:
	if of(r) == null:
		return
	if r[0] == "goal" and not spec.get("goals", []).is_empty():      # головну прибрали — нею стає наступна
		var next: Dictionary = spec["goals"].pop_front()
		next.erase("w")
		next["limit"] = spec["goal"].get("limit", 480)
		spec["goal"] = next
	elif r[0] in ONE:
		spec.erase(r[0])
	elif r[0] == "unit":
		spec["army%d" % r[1]].remove_at(r[2])
	elif r[0] == "house":
		var v = of(["village", r[1]])
		v["houses"].remove_at(r[2])
		if v["houses"].is_empty():
			spec["villages"].remove_at(r[1])
	else:
		spec[LISTS[r[0]]].remove_at(r[1])
	if spec.get("goals", [0]).is_empty():
		spec.erase("goals")


func twin(r: Array) -> Array:
	var o = of(r)
	if o == null or r[0] in ONE:
		return []
	var l: Array = spec["army%d" % r[1]] if r[0] == "unit" else (of(["village", r[1]])["houses"] if r[0] == "house" else spec[LISTS[r[0]]])
	l.append(o.duplicate(true))
	var q := r.duplicate()
	q[-1] = l.size() - 1
	shift(q, Vector2(24 if r[0] != "unit" else 45, 0))
	return q


func _push(k: String, o) -> Array:
	if not spec.has(LISTS[k]):
		spec[LISTS[k]] = []
	spec[LISTS[k]].append(o)
	return [k, spec[LISTS[k]].size() - 1]


## Поставити нову річ у точку p. what: hill, ridge, ravine, ditch, village, house, church, forest, marsh, sea, goal,
## wall|hedge|gabions|stakes, prop:назва, unit0:рід, unit1:рід.
func add(what: String, p: Vector2) -> Array:
	p = p.clamp(Vector2(-EDGE, -EDGE), Vector2(EDGE, EDGE)).round()
	if what == "goal" and spec.has("goal"):     # друга й третя мета — додаткові
		if spec.get("goals", []).size() < 2:
			return _push("aim", {"x": p.x, "y": p.y, "r": 24, "name": "Друга мета" if not spec.has("goals") else "Третя мета", "owner": -1, "w": 0.5})
		shift(["aim", 1], p - at(["aim", 1]))
		return ["aim", 1]
	if what in ONE and spec.has(what):          # рів і море на полі одні: переносимо
		shift([what], p - at([what]))
		return [what]
	if WORKS.has(what):
		return _push("work", {"kind": what, "ax": p.x - 20, "ay": p.y, "bx": p.x + 20, "by": p.y})
	if what.begins_with("prop:"):
		return _push("prop", [what.trim_prefix("prop:"), p.x, p.y, 0, 1])
	if what.begins_with("unit"):
		var s := int(what[4])
		var q: Array = NATIONS[nation[s]]
		spec["army%d" % s].append({"type": what.substr(6), "x": p.x, "y": p.y * (1.0 if s == 0 else -1.0), "color": q[0], "flag": q[1].duplicate()})
		return ["unit", s, spec["army%d" % s].size() - 1]
	match what:
		"hill":
			return _push("hill", {"x": p.x, "y": p.y, "r": 50, "h": 9})
		"ridge":
			return _push("hill", {"x": p.x - 50, "y": p.y, "x2": p.x + 50, "y2": p.y, "r": 38, "h": 8})
		"ravine":
			return _push("ravine", {"pts": [[p.x - 60, p.y - 12], [p.x, p.y + 8], [p.x + 60, p.y - 6]], "w": 9, "d": 3.5})
		"forest":
			return _push("forest", {"x": p.x, "y": p.y, "r": 30})
		"river":
			return _push("river", {"pts": [[p.x - 285 - p.x, p.y - 8], [p.x, p.y + 8], [285, p.y - 6]], "w": 13, "fords": [[p.x, p.y + 8, 26]]})
		"marsh":
			return _push("marsh", {"x": p.x, "y": p.y, "r": 32})
		"village":
			var r := _push("village", {"x": p.x, "y": p.y, "r": 30, "roads": [], "houses": []})
			settle(r, 6)
			return r
		"house", "church":
			var h: Array = [0, 0, 0] if what == "house" else [0, 0, 0, "church"]
			var l: Array = spec.get("villages", [])
			for i in l.size():
				var c := Vector2(l[i]["x"], l[i]["y"])
				if c.distance_to(p) < float(l[i]["r"]) + 12.0:
					h[0] = p.x - c.x
					h[1] = p.y - c.y
					l[i]["houses"].append(h)
					return ["house", i, l[i]["houses"].size() - 1]
			_push("village", {"x": p.x, "y": p.y, "r": 14, "roads": [], "houses": [h]})
			return ["house", spec["villages"].size() - 1, 0]
		"ditch":
			spec["ditch"] = {"ax": p.x - 60, "ay": p.y, "bx": p.x + 60, "by": p.y, "w": 5}
		"sea":
			var x := clampf(p.x, -280.0, -120.0)
			spec["sea"] = [x, x, 1]
		"goal":
			spec["goal"] = {"x": p.x, "y": p.y, "r": 26, "name": "Висота", "owner": -1, "limit": 480}
	return [what]


## Розставити хати наново: уздовж двох вулиць, церква біля перехрестя. Хата на хату не стає.
func settle(r: Array, n: int) -> void:
	var v = of(r)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var a := float(rng.randi_range(0, 17) * 10)
	v["roads"] = [a, fposmod(a + rng.randi_range(75, 105), 180.0)]
	v["houses"] = []
	var spots: Array = []
	for road: float in v["roads"]:
		var u := Vector2.from_angle(deg_to_rad(road))
		var x := 11.0
		while x < maxf(float(v["r"]) + 8.0, 22.0):
			for s: Vector2 in [Vector2(x, 9), Vector2(x, -9), Vector2(-x, 9), Vector2(-x, -9)]:
				spots.append([u * s.x + u.orthogonal() * s.y, road])
			x += 14.5
	spots.sort_custom(func(p, q): return p[0].length_squared() + rng.randf() * 0.01 < q[0].length_squared())
	for q in spots:
		if v["houses"].size() >= n:
			break
		var church: bool = n > 2 and v["houses"].is_empty()
		var free: bool = v["houses"].all(func(h): return _v(h).distance_to(q[0]) > (17.5 if h.size() > 3 else 12.5))
		if free:
			var h: Array = [_r1(q[0].x + rng.randf_range(-1, 1)), _r1(q[0].y + rng.randf_range(-1, 1)), fposmod(q[1] + rng.randi_range(-5, 5), 360.0)]
			if church:
				h.append("church")
			v["houses"].append(h)


# ---------- Що не так ----------

## Те, з чим бій не почнеться.
func errors(forms: Dictionary) -> Array[String]:
	return preload("res://scripts/sim/data_check.gd").map(spec, forms)


## Те, з чим почнеться, але буде дивно. sim — поле, де це видно.
func warnings(sim) -> Array[String]:
	var out: Array[String] = []
	for s in 2:
		var z: Rect2 = sim.phase.deploy_zone(s)
		for i in spec["army%d" % s].size():
			var p := at(["unit", s, i])
			var who := title(["unit", s, i], sim.FORMS)
			var dry: Array = spec.get("ravines", [])
			if dry.any(func(q): return sim.line_dist(p, q["pts"]) < float(q["w"])):
				out.append(who + ": стоїть у яру")
			elif sim.soil.marsh(p) > 0.3:
				out.append(who + ": стоїть у болоті")
			elif not sim.sea.is_empty() and p.x < maxf(sim.sea[0], sim.sea[1]) + 12.0:
				out.append(who + ": стоїть у воді")
			elif sim.over_ditch(p, 1.0):
				out.append(who + ": стоїть у рову")
			elif sim.houses.any(func(h): return h["p"].distance_to(p) < 8.0):
				out.append(who + ": стоїть на хаті")
			elif not z.grow(1.0).has_point(p):
				out.append(who + ": поза своєю смугою розстановки")
	return out


func title(r: Array, forms: Dictionary) -> String:
	var o = of(r)
	if o == null:
		return ""
	match r[0]:
		"unit": return str(o.get("name", forms.get(o["type"], {}).get("name", o["type"])))
		"hill": return "Гряда" if o.has("x2") else "Пагорб"
		"house": return "Церква" if o.size() > 3 and o[3] == "church" else "Хата"
		"work": return WORKS.get(o["kind"], o["kind"])
		"prop": return str(o[0])
		"goal", "aim": return str(o["name"])
	return {"ravine": "Яр", "river": "Річка", "village": "Село", "forest": "Гай", "marsh": "Болото", "ditch": "Рів", "sea": "Море"}[r[0]]

class_name Deploys
extends RefCounted
## Пам'ять розстановки: як гравець поставив військо перед боєм, так воно й стоїть наступного разу. Окремо для кожної битви й сторони.
## Змінилось військо чи поле в битві — старе місце вже не годиться, і гра ставить, як задумано.
## Чернетки редактора й бої кампанії (назва з «_») не пам'ятає: там щоразу інше військо.

static var path := "user://deploys.json"
static var on := false             # вмикає лише справжня гра: у тестах чужа розстановка зіпсувала б заміри


static func _all() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {}


static func _id(sim, side: int) -> String:
	return "%s:%d" % [sim.key, side]


## З чого складалась битва, коли її запам'ятали.
static func _print(sim, side: int) -> String:
	return JSON.stringify([sim.spec["army%d" % side], sim.spec.get("deploy%d" % side), sim.spec.get("map"), sim.spec.get("works%d" % side)]).md5_text()


static func _own(sim, side: int) -> Array:
	return sim.forms.filter(func(f): return f.side == side and f.parent == null)


static func _line(f) -> Array:
	return [snappedf(f.c.x, 0.01), snappedf(f.c.y, 0.01), snappedf(f.face.angle(), 0.0001), f.mode, snappedf(f.wide, 0.001), f.work]


static func take(sim, side: int) -> Array:
	return _own(sim, side).map(_line)


## was — як стояли на початку: не рухав нічого — нічого й не пам'ятаємо.
static func keep(sim, side: int, was: Array) -> void:
	var now := take(sim, side)
	if not on or sim.key.begins_with("_") or now == was:
		return
	var d := _all()
	d[_id(sim, side)] = {"army": _print(sim, side), "at": now}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))


static func forget(sim, side: int) -> void:
	var d := _all()
	d.erase(_id(sim, side))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))


## Поставити, як минулого разу. Наказами гравця, тож запис бою про це знає. Повертає, чи було що ставити.
static func restore(sim, side: int) -> bool:
	if not on or sim.key.begins_with("_"):
		return false
	var q = _all().get(_id(sim, side))
	var own := _own(sim, side)
	if not q is Dictionary or q.get("army", "") != _print(sim, side) or not q.get("at") is Array or q["at"].size() != own.size():
		return false
	# укриття лічені: спершу зняти всі, тоді роздати
	for f in own:
		for i in 3:
			if f.work != "":
				sim.cmd("cycle_work", [f])
	for i in own.size():
		var f = own[i]
		var a: Array = q["at"][i]
		if f.has_mode(str(a[3])):
			sim.cmd("order_mode", [f, str(a[3])])
		sim.cmd("order_wide", [f, float(a[4])])
		sim.cmd("order_move", [f, Vector2(a[0], a[1]), Vector2.from_angle(float(a[2]))])
	sim.cmd("settle", [side])
	for i in own.size():
		for k in 3:
			if own[i].work != str(q["at"][i][5]):
				sim.cmd("cycle_work", [own[i]])
	return true

extends RefCounted
## «Чорна скринька»: зерно бою й усі накази гравця з точним тиком. З такого файлу бій відтворюється наново.
## Файли гра кладе в user://boi (кнопка в панелі F3). Прокрутити без картинки:
##   godot --headless --path . res://tests/tape.tscn -- --file=/шлях/до/файлу.json

const VERSION := 1
const EVERY := 40               # раз на стільки тиків — звірка: де хто стоїть і скільки людей
const DIR := "user://boi"

var head := {}
var cmds: Array = []            # [тик, наказ, аргументи]
var marks: Array = []           # [тик, [[загін, x, y, люди, мораль, наказ, шикування], …]]


static func enc(v):
	if v is Array:
		return v.map(enc)
	if v is Vector2:
		return {"v": [v.x, v.y]}
	if v is int:
		return {"i": v}
	if v is Object:
		return {"f": v.id} if v.get("blocks") != null else {"b": v.bid}
	return v


static func dec(v, sim):
	if v is Array:
		return v.map(func(x): return dec(x, sim))
	if v is Dictionary:
		if v.has("v"):
			return Vector2(v["v"][0], v["v"][1])
		if v.has("i"):
			return int(v["i"])
		if v.has("f"):
			return sim.by_id.get(int(v["f"]))
		for f in sim.forms:
			for b in f.blocks:
				if b.bid == int(v["b"]):
					return b
		return null
	return v


func add(tick: int, what: String, args: Array) -> void:
	# на розстановці «поставити на місця» приходить раз у раз: досить останнього
	if what == "settle" and not cmds.is_empty() and cmds[-1][1] == "settle" and cmds[-1][0] == tick:
		return
	cmds.append([tick, what, enc(args)])


static func state(sim) -> Array:
	return sim.forms.map(func(f): return [f.id, f.c.x, f.c.y, f.men(), f.morale, f.order, f.mode])


func check(sim) -> void:
	if sim.ticks % EVERY == 0:
		marks.append([sim.ticks, state(sim)])


func save(path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"head": head, "cmds": cmds, "marks": marks}, "", true, true))
	return true


static func read(path: String):
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or not d.has("head"):
		return null
	var o = new()
	o.head = d["head"]
	o.cmds = d["cmds"]
	o.marks = d["marks"]
	return o


## Лишити в теці кілька останніх боїв.
static func prune(keep := 12) -> void:
	var l := Array(DirAccess.get_files_at(DIR)).filter(func(n): return n.ends_with(".json"))
	l.sort()
	for n in l.slice(0, maxi(0, l.size() - keep)):
		DirAccess.remove_absolute(DIR + "/" + n)


## Почати той самий бій наново: далі кликати step(sim), доки не вернеться false.
func open(battle_script):
	var s = battle_script.new()
	battle_script.weather_pick = str(head.get("weather", ""))
	var D = battle_script.Doctrine
	if D.ALL.is_empty():
		battle_script.load_data()
	for k in head.get("picks", {}):
		D.picks[k] = head["picks"][k]
	if head.has("spec"):             # бій на своїй карті: її файлу тут може й не бути
		if battle_script.B.is_empty():
			battle_script.load_data()
		battle_script.BATTLES[head["battle"]] = head["spec"]
	s.launch(head["battle"], int(head["side"]), int(head["seed"]))
	_i = 0
	_m = 0
	drift_at = -1
	return s


var _i := 0
var _m := 0
var drift_at := -1              # тик, з якого відтворення розійшлося із записом
var drift_why := ""

## Накази, віддані саме перед цим тиком, і сам тик.
func step(sim) -> bool:
	while _i < cmds.size() and int(cmds[_i][0]) <= sim.ticks:
		sim.cmd(cmds[_i][1], dec(cmds[_i][2], sim))
		_i += 1
	if sim.done:
		return false
	sim.tick()
	if _m < marks.size() and int(marks[_m][0]) == sim.ticks:
		if drift_at < 0:
			_compare(marks[_m][1], state(sim), sim.ticks)
		_m += 1
	return _i < cmds.size() or _m < marks.size()


func _compare(was: Array, now: Array, tick: int) -> void:
	if was.size() != now.size():
		drift_at = tick
		drift_why = "загонів %d, а було %d" % [now.size(), was.size()]
		return
	for k in was.size():
		var a: Array = was[k]
		var b: Array = now[k]
		if absf(a[1] - b[1]) + absf(a[2] - b[2]) > 0.01 or int(a[3]) != b[3] or a[5] != b[5]:
			drift_at = tick
			drift_why = "загін %d: було (%.2f, %.2f) %d %s, стало (%.2f, %.2f) %d %s" % [a[0], a[1], a[2], a[3], a[5], b[1], b[2], b[3], b[5]]
			return

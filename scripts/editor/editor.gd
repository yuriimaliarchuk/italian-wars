class_name MapEditor
extends Control
## Редактор карт: мишею ставиш пагорби, села, річки й загони, а він зберігає битву у файл. Правити можна й саме поле, без битви.
## Дані й «скасувати» — map_doc.gd, поле — map_field.gd, контури поверх поля — map_marks.gd, файли — scripts/sim/library.gd.
## Права панель — editor_props.gd. Тут: інструменти, миша, клавіші й верхній рядок.

signal play(side: int)          # спробувати в бою, не зберігаючи
signal leave

const Doc := preload("res://scripts/editor/map_doc.gd")
const Marks := preload("res://scripts/editor/map_marks.gd")
const Props := preload("res://scripts/editor/editor_props.gd")
const Own := preload("res://scripts/view/own_model.gd")
const Lib := preload("res://scripts/sim/library.gd")
const Battle := preload("res://scripts/sim/battle.gd")
const Style := preload("res://scripts/ui/style.gd")
const DRAFT := "user://maps_draft.json"      # незбережене: лишається й після падіння гри
const TOOLS := [
	["Земля", [["hill", "Пагорб"], ["ridge", "Гряда"], ["ravine", "Яр"], ["ditch", "Рів"], ["sea", "Море"], ["forest", "Гай"], ["marsh", "Болото"], ["river", "Річка"]]],
	["Забудова", [["village", "Село"], ["house", "Хата"], ["church", "Церква"], ["wall", "Мур"], ["hedge", "Живопліт"], ["gabions", "Тури"], ["stakes", "Кілки"], ["goal", "Мета"]]],
]
const WHAT := {"hill": MapField.LAND, "ravine": MapField.LAND, "ditch": MapField.LAND, "sea": MapField.LAND, "forest": MapField.LAND, "marsh": MapField.LAND, "river": MapField.LAND, "village": MapField.LAND,
	"house": MapField.THINGS, "work": MapField.THINGS, "prop": MapField.THINGS, "goal": 0, "aim": 0, "unit": MapField.ARMY}

static var doc                  # переживає пробний бій: вертаєшся до того самого місця
static var _view_at := []       # камера

var field: MapField
var marks: Control
var props: PanelContainer
var tool := ""
var sel: Array = []
var hot: Array = []             # під курсором
var hot_h := ""                 # ручка під курсором
var _drag := ""                 # "", item, a|b|r|turn|p0…, h (висота), pan, turn_cam
var _from := Vector2.ZERO       # де натиснули, на землі
var _press := Vector2.ZERO      # і на екрані
var _moved := false
var _was: Array = []            # що було вибране до натискання
var _stack: Array = []          # що ще лежить під курсором: повторний клік бере наступне
var _hint: Label
var _note_t := 0.0
var _btn := {}
var _pads: Array = []
var _autosave := -1.0
var _pick: PopupMenu
var _ask: ConfirmationDialog
var _then := Callable()
var _own_ask: ConfirmationDialog
var _name_ask: ConfirmationDialog
var _name_line: LineEdit
var _then_name := Callable()
var _tools: PanelContainer


func _init() -> void:
	name = "Editor"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = load("res://scenes/theme.tres")
	mouse_filter = Control.MOUSE_FILTER_STOP
	if Battle.B.is_empty():
		Battle.load_data()
	Battle.weather_pick = ""        # у редакторі погода та, що в карті
	if doc == null:
		doc = Doc.new()
		_rescue()


## Гра закрилась чи впала з незбереженою картою — підняти її.
func _rescue() -> void:
	if not FileAccess.file_exists(DRAFT) or Lib.home != "":
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DRAFT))
	if d is Dictionary and d.get("spec") is Dictionary and d["spec"].has("army0") and d["spec"].has("army1"):
		doc.open(d["spec"], str(d.get("key", "")), str(d.get("kind", "battles")))
		doc._saved = ""
		_note_later = "Підняв незбережену карту «%s»" % doc.spec["name"]


var _note_later := ""


func _ready() -> void:
	field = MapField.new()
	add_child(field)
	field.open(doc.spec)
	if not _view_at.is_empty():
		field.lens.target = _view_at[0]
		field.lens.yaw = _view_at[1]
		field.lens.pitch = _view_at[2]
		field.lens.dist = _view_at[3]
	marks = Marks.new()
	marks.ed = self
	add_child(marks)
	_build_top()
	_build_tools()
	props = Props.new()
	props.ed = self
	add_child(props)
	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -38
	_hint.offset_bottom = -10
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Style.PAPER)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_hint.add_theme_constant_override("outline_size", 7)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_ask = ConfirmationDialog.new()
	_ask.cancel_button_text = "Лишитись"
	_ask.confirmed.connect(func(): _then.call())
	add_child(_ask)
	_own_ask = ConfirmationDialog.new()
	_own_ask.title = "Готова битва"
	_own_ask.ok_button_text = "Змінити її"
	_own_ask.cancel_button_text = "Скасувати"
	_own_ask.add_button("Окремою копією", true, "copy")
	_own_ask.confirmed.connect(func():
		_sure = true
		save())
	_own_ask.custom_action.connect(func(_a):
		_own_ask.hide()
		save_as())
	add_child(_own_ask)
	_name_ask = ConfirmationDialog.new()
	_name_ask.ok_button_text = "Зберегти"
	_name_ask.cancel_button_text = "Скасувати"
	_name_line = LineEdit.new()
	_name_ask.add_child(_name_line)
	_name_ask.register_text_enter(_name_line)
	_name_ask.confirmed.connect(func():
		if _name_line.text.strip_edges() != "":
			_then_name.call(_name_line.text.strip_edges()))
	add_child(_name_ask)
	for w: ConfirmationDialog in [_ask, _own_ask, _name_ask]:
		var paper := StyleBoxFlat.new()
		paper.bg_color = Style.PAPER
		paper.set_content_margin_all(12)
		w.add_theme_stylebox_override("panel", paper)
	_refresh()
	if _note_later != "":
		note(_note_later)


func _exit_tree() -> void:
	_view_at = [field.lens.target, field.lens.yaw, field.lens.pitch, field.lens.dist]
	_write_draft()


# ---------- Кнопки ----------

func _button(box: Container, text: String, tip: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		Snd.play("click")
		get_viewport().gui_release_focus()       # дописане в полях зараховується
		f.call())
	box.add_child(b)
	return b


func _build_top() -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	_button(h, "← Меню", "Карта лишиться такою, як є: вернешся — продовжиш.", func(): leave.emit())
	_button(h, "Нова битва", "Чисте поле, порожні війська", func(): _safe(func(): load_map(Doc.blank())))
	_button(h, "Нове поле", "Лише земля й забудова, щоб ставити на ній різні битви", func(): _safe(new_field))
	_button(h, "Відкрити", "Будь-яка битва або поле", func(): _open_list())
	_pick = PopupMenu.new()
	_pick.id_pressed.connect(_picked)
	add_child(_pick)
	_btn["save"] = _button(h, "Зберегти", "⌘S. Файли — у data/battles і data/maps", save)
	_button(h, "Як нове…", "Зберегти окремою копією під іншою назвою", save_as)
	_btn["undo"] = _button(h, "↶", "Скасувати (⌘Z)", undo)
	_btn["redo"] = _button(h, "↷", "Повернути (⇧⌘Z)", redo)
	_button(h, "Згори", "Подивитись на поле прямо згори, або назад навскоси", func():
		field.lens.yaw = 0.0
		field.lens.pitch = 1.5 if field.lens.pitch < 1.4 else 0.75)
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", 21)
	h.add_child(l)
	_btn["name"] = l
	for s in 2:
		_btn["play%d" % s] = _button(h, "", "Спробувати в бою. Зберігати не треба; кнопка меню в бою верне сюди.", func(): try_out(s))


func _rebuild_tools() -> void:
	_tools.queue_free()
	_pads = []
	_build_tools()
	move_child(_tools, 2)            # під діалогами, над полем
	take_tool("")


func _build_tools() -> void:
	var p := PanelContainer.new()
	_tools = p
	p.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	p.offset_top = 58
	p.offset_bottom = -46
	p.offset_left = 8
	p.offset_right = 232
	add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	sc.add_child(v)
	var groups: Array = TOOLS.duplicate()
	groups.append(["Військо", Battle.FORMS.keys().filter(func(t): return not str(t).begins_with("_")).map(func(t): return ["unit:" + t, Battle.FORMS[t]["name"]])])
	var things: Array = []
	for f in DirAccess.get_files_at("res://models"):
		var n := f.trim_suffix(".import").trim_suffix(".glb")
		if ".glb" in f and not Own.worn(n) and not things.any(func(q): return q[1] == n):
			things.append(["prop:" + n, n])
	if not things.is_empty():
		groups.append(["Твої моделі", things])
	for g in groups:
		var t := Label.new()
		t.text = g[0]
		t.add_theme_font_size_override("font_size", 15)
		t.add_theme_color_override("font_color", Style.RED)
		v.add_child(t)
		if g[0] == "Військо":
			for s in 2:
				_btn["side%d" % s] = _button(v, "", "За кого ставити загони", func(): _take_side(s))
				_btn["side%d" % s].toggle_mode = true
				_btn["side%d" % s].clip_text = true
		var grid := GridContainer.new()
		grid.columns = 1 if g[0] == "Військо" else 2
		grid.add_theme_constant_override("h_separation", 3)
		grid.add_theme_constant_override("v_separation", 3)
		v.add_child(grid)
		for q in g[1]:
			var b := _button(grid, q[1], "Клацни тут, а тоді на полі. Із Shift — ставити кілька поспіль.", func(): take_tool("" if tool == q[0] else q[0]))
			b.toggle_mode = true
			b.clip_text = true
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 14)
			b.set_meta("tool", q[0])
			_pads.append(b)


var _side := 0                  # за кого ставимо загони

func _take_side(s: int) -> void:
	_side = s
	for i in 2:
		_btn["side%d" % i].set_pressed_no_signal(i == s)


func take_tool(t: String) -> void:
	tool = t
	for b: Button in _pads:
		b.set_pressed_no_signal(b.get_meta("tool") == t)


# ---------- Файли ----------

## Спершу спитати, якщо є що втратити.
func _safe(f: Callable) -> void:
	if not doc.dirty():
		f.call()
		return
	_then = f
	_ask.title = "Не збережено"
	_ask.ok_button_text = "Не зберігати"
	_ask.dialog_text = "«%s» має незбережені зміни. Вони зникнуть." % doc.spec["name"]
	_ask.popup_centered()


func load_map(d: Dictionary, key := "", kind := "battles") -> void:
	doc.open(d, key, kind)
	_sure = false
	_show_all()


func new_field() -> void:
	var d := Doc.blank()
	d["name"] = "Нове поле"
	load_map(d, "", "maps")


## Нова битва на готовому полі.
func battle_on(map: String) -> void:
	var d := Doc.blank()
	for k in Lib.FIELD:
		d.erase(k)
	d["map"] = map
	d["name"] = Lib.title("maps", map) + ": нова битва"
	load_map(Lib.patch(Lib.under(d, ""), d))
	doc._saved = ""
	_refresh()


func _show_all() -> void:
	sel = []
	take_tool("")
	field.show_map(doc.spec, MapField.ALL)
	_refresh()


var _listed: Array = []

func _open_list() -> void:
	_pick.clear()
	_listed = []
	var put := func(head: String, kind: String, keys: Array) -> void:
		if keys.is_empty():
			return
		_pick.add_separator(head)
		for k: String in keys:
			_pick.add_item(str(Battle.BATTLES[k]["name"]) if kind == "battles" else Lib.title(kind, k), _listed.size())
			_listed.append([kind, k])
	var all: Array = Battle.BATTLES.keys().filter(func(k): return not k.begins_with("_"))
	put.call("Мої битви", "battles", all.filter(func(k): return Battle.BATTLES[k].get("tab") == "own"))
	put.call("Готові битви", "battles", all.filter(func(k): return Battle.BATTLES[k].get("tab") != "own"))
	put.call("Поля", "maps", Lib.sorted("maps", Battle.BATTLES.get("_order", [])))
	_pick.position = Vector2i(get_screen_position() + Vector2(300, 52))
	_pick.max_size = Vector2i(500, int(size.y) - 80)
	_pick.popup()


func _picked(i: int) -> void:
	ask_open(_listed[i][1], _listed[i][0])


## Відкрити битву чи поле, не гублячи того, що вже на столі.
func ask_open(key: String, kind := "battles") -> void:
	_safe(func(): open_own(key, kind))


func open_own(key: String, kind := "battles") -> void:
	var d := _fresh(key, kind)
	if not d.is_empty():
		load_map(d, key, kind)


func _fresh(key: String, kind: String) -> Dictionary:
	if not Lib.raw[kind].has(key):
		return {}
	if kind == "maps":
		var d := Doc.blank()
		for k in Lib.FIELD:
			d.erase(k)
		var m := Lib.whole("maps", key)
		d.merge(Lib.field(key), true)
		d["name"] = m.get("name", key)
		d["desc"] = m.get("desc", "")
		return d
	var b := Lib.battle(key)
	b.merge({"name": key, "desc": "", "spirit": [0, 0], "sides": ["Сторона 1", "Сторона 2"], "hints": ["", ""], "army0": [], "army1": [], "lanes": hash(key) % 628})      # чого у файлі не дописали
	return b


var _sure := false              # готову битву дозволено переписати

func save() -> void:
	_commit()
	if doc.kind == "battles" and doc.key != "" and doc.spec.get("tab", "own") != "own" and not _sure and Lib.home == "":
		_own_ask.dialog_text = "«%s» — готова битва гри. Змінити її саму чи зберегти окремою копією?" % doc.spec["name"]
		_own_ask.popup_centered()
		return
	_store(doc.key if doc.key != "" else _new_key(str(doc.spec["name"])))


func _new_key(title: String) -> String:
	return Lib.fresh_key(title, Lib.raw[doc.kind].keys())


func save_as() -> void:
	_commit()
	prompt("Назва копії", str(doc.spec["name"]) + (" (копія)" if doc.key != "" else ""), func(t: String):
		doc.spec["name"] = t
		if doc.kind == "battles":
			doc.spec.erase("tab")
		_commit()
		_store(_new_key(t)))


func _store(k: String) -> void:
	var err := Lib.save(doc.kind, k, Lib.slim(doc.spec) if doc.kind == "battles" else Lib.slim_field(doc.spec))
	if err != OK:
		note("Не вдалося зберегти: %s" % error_string(err))
		return
	doc.saved(k)
	_relearn()
	_write_draft()
	_refresh()
	note("Збережено: %s" % Lib.path(doc.kind, k).trim_prefix("res://"))


## Файли змінились — битви й роди військ перечитати. Відкрите на столі лишається.
func _relearn() -> void:
	Battle.load_data()


## JSON правили повз гру: підхопити. Незбережене на столі важливіше за файл.
func reread() -> void:
	var d := _fresh(doc.key, doc.kind) if doc.key != "" else {}
	if not d.is_empty() and not doc.dirty() and not Lib.same(d, doc.spec):
		load_map(d, doc.key, doc.kind)
		note("Файл змінився — перечитав")
	else:
		field.show_map(doc.spec, MapField.ARMY)
	_rebuild_tools()
	props.forget()
	_refresh()


func delete_map() -> void:
	if doc.key == "":
		return
	var on: Array = Lib.users(doc.key) if doc.kind == "maps" else []
	if not on.is_empty():
		note("На цьому полі стоять битви: %s. Спершу дай їм інше" % ", ".join(on.map(func(k): return Lib.title("battles", k))))
		return
	Lib.remove(doc.kind, doc.key)
	_relearn()
	doc.key = ""
	doc._saved = ""
	_refresh()
	note("Файл прибрано. Усе ще відкрите: «Зберегти» створить його знову")


# ---------- Поле окремо від битви ----------

## Записати землю цієї битви в поле, на якому вона стоїть.
func push_field() -> void:
	var m := str(doc.spec["map"])
	_then = func(): _write_field(m, Lib.title("maps", m))
	var on: Array = Lib.users(m).filter(func(k): return k != doc.key or doc.kind != "battles")
	if on.is_empty():
		_then.call()
		return
	_ask.title = "Поле спільне"
	_ask.ok_button_text = "Змінити всюди"
	_ask.dialog_text = "На полі «%s» стоять ще битви: %s. Земля зміниться й там." % [Lib.title("maps", m), ", ".join(on.map(func(k): return Lib.title("battles", k)))]
	_ask.popup_centered()


func field_as_new() -> void:
	prompt("Назва поля", str(doc.spec["name"]), func(t: String):
		_write_field(Lib.fresh_key(t, Lib.raw["maps"].keys()), t))


func _write_field(k: String, title: String) -> void:
	var d := Lib.slim_field(doc.spec)
	d["name"] = title
	d.erase("desc")
	if Lib.raw["maps"].has(k) and Lib.raw["maps"][k].has("desc"):
		d["desc"] = Lib.raw["maps"][k]["desc"]
	d.erase("goal")                 # мети — справа битви
	d.erase("goals")
	var err := Lib.save("maps", k, d)
	if err != OK:
		note("Не вдалося зберегти: %s" % error_string(err))
		return
	doc.spec["map"] = k
	_commit()
	_relearn()
	props.forget()
	_refresh()
	note("Поле «%s» — у файлі %s" % [title, Lib.path("maps", k).trim_prefix("res://")])


# ---------- Свій рід війська ----------

## Із поправок одного загону — окремий рід: файл у data/units, що спирається на теперішній.
func unit_as_new() -> void:
	var o = doc.of(sel)
	prompt("Назва роду війська", str(o.get("name", Battle.FORMS[o["type"]]["name"])), func(t: String): make_unit(sel, t))


func make_unit(r: Array, title: String) -> String:
	var o = doc.of(r)
	var k := Lib.fresh_key(title, Lib.raw["units"].keys())
	var d := {"base": o["type"], "name": title}
	d.merge(o.get("set", {}), true)
	for q in ["morale", "disc", "pikes", "color", "flag"]:
		if o.has(q):
			d[q] = o[q]
	var err := Lib.save("units", k, d)
	if err != OK:
		note("Не вдалося зберегти: %s" % error_string(err))
		return ""
	o["type"] = k
	for q in ["set", "morale", "disc", "pikes"]:
		o.erase(q)
	_relearn()
	_rebuild_tools()
	done(MapField.ARMY)
	note("Новий рід війська — %s. Він уже в списку ліворуч" % Lib.path("units", k).trim_prefix("res://"))
	return k


func prompt(title: String, text: String, f: Callable) -> void:
	_name_ask.title = title
	_name_line.text = text
	_then_name = f
	_name_ask.popup_centered(Vector2i(420, 110))
	_name_line.grab_focus()
	_name_line.select_all()


func _write_draft() -> void:
	_autosave = -1.0
	if Lib.home != "":
		return
	if not doc.dirty():
		DirAccess.remove_absolute(DRAFT)
		return
	var f := FileAccess.open(DRAFT, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"key": doc.key, "kind": doc.kind, "spec": doc.spec}))


func try_out(side: int) -> void:
	_commit()
	var bad: Array = doc.errors(Battle.FORMS)
	if not bad.is_empty():
		note(bad[0])
		return
	play.emit(side)


# ---------- Зміни ----------

func note(t: String) -> void:
	_hint.text = t
	_note_t = 5.0


func _commit() -> void:
	if doc.commit():
		_autosave = 1.0


## Річ r змінено: показати й записати крок.
func done(what: int) -> void:
	_commit()
	field.show_map(doc.spec, what)
	_refresh()


func undo() -> void:
	_step(doc.undo())


func redo() -> void:
	_step(doc.redo())


func _step(ok: bool) -> void:
	if not ok:
		return
	if doc.of(sel) == null:
		sel = []
	_autosave = 1.0
	field.show_map(doc.spec, MapField.ALL)
	_refresh()


func choose(r: Array) -> void:
	sel = r
	_refresh()


func remove_sel() -> void:
	if doc.of(sel) == null:
		return
	var k: String = sel[0]
	doc.remove(sel)
	sel = []
	done(MapField.LAND if k == "house" else WHAT[k])       # остання хата забирає з собою й село


func twin_sel() -> void:
	var r: Array = doc.twin(sel) if doc.of(sel) != null else []
	if not r.is_empty():
		sel = r
		done(WHAT[r[0]])


func _refresh() -> void:
	_btn["undo"].disabled = not doc.can_undo()
	_btn["redo"].disabled = not doc.can_redo()
	_btn["name"].text = ("Поле: " if doc.kind == "maps" else "") + str(doc.spec["name"]) + ("  •" if doc.dirty() else "")
	for s in 2:
		_btn["play%d" % s].text = "Грати: " + str(doc.spec["sides"][s])
		_btn["side%d" % s].text = "%s %s" % ["▼" if s == 0 else "▲", doc.spec["sides"][s]]
		_btn["side%d" % s].set_pressed_no_signal(s == _side)
	props.fill()
	marks.queue_redraw()


# ---------- Миша ----------

func _under(m: Vector2) -> String:
	var best := ""
	var d := 13.0
	for h in marks.knobs():
		var q: float = m.distance_to(h[1])
		# серединка яру поступається справжнім точкам
		if q + (3.0 if h[0][0] == "m" else 0.0) < d:
			d = q
			best = h[0]
	return best


## Усе, що лежить під точкою, від дрібного до великого.
func things_at(p: Vector2, near := 4.0) -> Array:
	var out: Array = []
	for r in doc.all():
		var c: Vector2 = doc.at(r)
		var o = doc.of(r)
		var ok := false
		match r[0]:
			"unit":
				ok = r[2] < field.boxes[r[1]].size() and Rect2(field.boxes[r[1]][r[2]]).has_point(p - c)
			"house":
				ok = c.distance_to(p) < 6.0 + near * 0.3
			"prop":
				ok = c.distance_to(p) < 2.0 + near
			"goal", "aim":
				ok = absf(c.distance_to(p) - float(o["r"])) < near or c.distance_to(p) < near * 2.0
			"work", "ditch":
				ok = Battle.seg_dist(p, Vector2(o["ax"], o["ay"]), Vector2(o["bx"], o["by"])) < near + (float(o["w"]) if o.has("w") else 0.0)
			"ravine", "river":
				ok = Battle.line_dist(p, o["pts"]) < float(o["w"]) + near * 0.5
			"hill":
				ok = (Battle.seg_dist(p, Vector2(o["x"], o["y"]), Vector2(o["x2"], o["y2"])) if o.has("x2") else c.distance_to(p)) < float(o["r"])
			"sea":
				ok = p.x < c.x + near
			_:
				ok = c.distance_to(p) < float(o["r"])
		if ok:
			out.append(r)
	return out


func _near() -> float:
	return clampf(field.lens.dist * 0.022, 1.5, 7.0)


func _gui_input(ev: InputEvent) -> void:
	var lens: ViewLens = field.lens
	if ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_LEFT:
				if ev.pressed: _down(ev)
				else: _up(ev)
			MOUSE_BUTTON_RIGHT:
				if ev.pressed:
					_drag = "turn_cam"
					_moved = false
					_press = ev.position
				else:
					if not _moved:
						_right(ev.position)
					_drag = ""
			MOUSE_BUTTON_MIDDLE:
				_drag = "turn_cam" if ev.pressed else ""
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed:
					lens.zoom_soft(ev.position, 1.12 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
	elif ev is InputEventMouseMotion:
		_motion(ev)
	elif ev is InputEventMagnifyGesture:
		lens.zoom_at(ev.position, ev.factor)
	elif ev is InputEventPanGesture:
		if ev.shift_pressed:
			lens.yaw += ev.delta.x * 0.03
			lens.pitch -= ev.delta.y * 0.02
		else:
			lens.pan(ev.delta * lens.dist * 0.02)


func _down(ev: InputEventMouseButton) -> void:
	get_viewport().gui_release_focus()       # дописане в полях праворуч зараховується
	_press = ev.position
	_from = field.lens.pick(ev.position)
	_moved = false
	_was = sel
	if tool != "":
		sel = doc.add(tool.replace("unit:", "unit%d:" % _side), _from)
		var k: String = sel[0]
		if k in ["house"] and doc.of(["village", sel[1]])["houses"].size() == 1:
			k = "village"
		if not ev.shift_pressed:
			take_tool("")
		done(WHAT[k])
		_drag = "item"            # не відпускаючи, можна одразу посунути
		return
	var h := _under(ev.position)
	if h != "":
		_drag = h
		return
	_stack = things_at(_from, _near())
	if _stack.is_empty():
		_drag = "pan"
		return
	if not sel in _stack:
		choose(_stack[0])
	_drag = "item"


func _motion(ev: InputEventMouseMotion) -> void:
	var lens: ViewLens = field.lens
	if _drag == "":
		hot_h = _under(ev.position)
		var l := things_at(lens.pick(ev.position), _near()) if hot_h == "" and tool == "" else []
		hot = l[0] if not l.is_empty() else []
		marks.queue_redraw()
		return
	if ev.position.distance_to(_press) > 5.0:
		_moved = true
	if not _moved:
		return
	var p := lens.pick(ev.position)
	match _drag:
		"turn_cam":
			lens.yaw -= ev.relative.x * 0.006
			lens.pitch += ev.relative.y * 0.005
			return
		"pan":
			lens.target += lens.pick(ev.position - ev.relative) - p
			return
		"item":
			doc.rewind()
			doc.shift(sel, p - _from)
		"h":
			doc.rewind()
			var o = doc.of(sel)
			o["h"] = clampf(roundf((float(o["h"]) + (_press.y - ev.position.y) * lens.dist * 0.0016) * 2.0) / 2.0, -12.0, 30.0)
		_:
			doc.rewind()
			doc.pull(sel, _drag, p)
	var w: int = WHAT[sel[0]]
	if w != MapField.ARMY:           # загін ставимо наново вже на місці, а доти рухаємо контур
		field.live(doc.spec, w)
	marks.queue_redraw()


func _up(ev: InputEventMouseButton) -> void:
	var d := _drag
	_drag = ""
	if d == "":
		return
	if _moved and d != "pan":
		done(WHAT[sel[0]])
		return
	if d == "pan" and not _moved:
		choose([])
	elif d == "item" and not _moved and sel == _was and sel in _stack and _stack.size() > 1:
		choose(_stack[(_stack.find(sel) + 1) % _stack.size()])
	_motion_after(ev.position)


func _motion_after(_p: Vector2) -> void:
	marks.queue_redraw()


## Права кнопка: на точці яру — прибрати її, інакше — покинути інструмент.
func _right(m: Vector2) -> void:
	var h := _under(m)
	if h != "" and h[0] == "p":
		if doc.drop_point(sel, int(h.substr(1))):
			done(MapField.LAND)
		else:
			note("У яру мусить лишитись бодай дві точки")
	elif tool != "":
		take_tool("")


func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed) or _ask.visible or _own_ask.visible or _name_ask.visible:
		return
	var cmd: bool = ev.is_command_or_control_pressed()
	var k: Key = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode      # літера та сама й на українській розкладці
	if cmd and k == KEY_Z:
		if ev.shift_pressed: redo()
		else: undo()
	elif ev.echo:
		return
	elif cmd and k == KEY_Y: redo()
	elif cmd and k == KEY_S: save()
	elif cmd and k == KEY_D: twin_sel()
	elif k in [KEY_DELETE, KEY_BACKSPACE]: remove_sel()
	elif k == KEY_ESCAPE:
		if tool != "": take_tool("")
		else: choose([])
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var fo := get_viewport().gui_get_focus_owner()
	field.typing = fo is LineEdit or fo is TextEdit
	marks.queue_redraw()             # камера їде сама
	if _autosave > 0.0:
		_autosave -= delta
		if _autosave <= 0.0:
			_write_draft()
	_note_t -= delta
	if _note_t <= 0.0:
		_hint.text = _advice()


func _advice() -> String:
	if tool != "":
		return "Клацни на полі, щоб поставити. Shift — кілька поспіль, Esc — передумав"
	if sel.is_empty():
		return "Вибери річ на полі або ліворуч. Порожнє місце тягне поле, права кнопка чи Q/E обертає, колесо наближає"
	match sel[0]:
		"hill": return "Тягни за середину — посунеш, за білу точку — ширше чи вужче, за жовту — вище чи нижче"
		"river": return "Тягни точки русла й броди (окремі ручки); потягнеш серединку — додасться нова точка"
		"ravine": return "Тягни точки; потягнеш серединку — додасться нова, права кнопка точку прибере"
		"unit": return "Тягни загін на місце. ⌘D — ще один такий самий, Delete — прибрати"
	return "Тягни річ або її білі точки. ⌘D — ще одна, Delete — прибрати"

class_name MapEditor
extends Control
## Редактор карт: мишею ставиш пагорби, села, річки й загони, а він зберігає битву у файл.
## Дані й «скасувати» — map_doc.gd, поле — map_field.gd, контури поверх поля — map_marks.gd, файли — scripts/sim/maps.gd.
## Права панель — editor_props.gd. Тут: інструменти, миша, клавіші й верхній рядок.

signal play(side: int)          # спробувати в бою, не зберігаючи
signal leave

const Doc := preload("res://scripts/editor/map_doc.gd")
const Marks := preload("res://scripts/editor/map_marks.gd")
const Props := preload("res://scripts/editor/editor_props.gd")
const Maps := preload("res://scripts/sim/maps.gd")
const Battle := preload("res://scripts/sim/battle.gd")
const Style := preload("res://scripts/ui/style.gd")
const DRAFT := "user://maps_draft.json"      # незбережене: лишається й після падіння гри
const TOOLS := [
	["Земля", [["hill", "Пагорб"], ["ridge", "Гряда"], ["ravine", "Яр"], ["ditch", "Рів"], ["sea", "Море"], ["forest", "Гай"]]],
	["Забудова", [["village", "Село"], ["house", "Хата"], ["church", "Церква"], ["wall", "Мур"], ["hedge", "Живопліт"], ["gabions", "Тури"], ["stakes", "Кілки"], ["goal", "Мета"]]],
]
const WHAT := {"hill": MapField.LAND, "ravine": MapField.LAND, "ditch": MapField.LAND, "sea": MapField.LAND, "forest": MapField.LAND, "village": MapField.LAND,
	"house": MapField.THINGS, "work": MapField.THINGS, "prop": MapField.THINGS, "goal": 0, "unit": MapField.ARMY}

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
	if not FileAccess.file_exists(DRAFT) or Maps.home != Maps.HOME:
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DRAFT))
	if d is Dictionary and d.get("spec") is Dictionary and d["spec"].has("army0") and d["spec"].has("army1"):
		doc.open(d["spec"], str(d.get("key", "")))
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
	_ask.title = "Карта не збережена"
	_ask.ok_button_text = "Не зберігати"
	_ask.cancel_button_text = "Лишитись"
	_ask.confirmed.connect(func(): _then.call())
	add_child(_ask)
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
	_button(h, "Нова", "Чисте поле", func(): _safe(func(): load_map(Doc.blank())))
	var o := _button(h, "Відкрити", "Своя карта або копія готової битви", func(): _open_list())
	_pick = PopupMenu.new()
	_pick.id_pressed.connect(_picked)
	o.add_child(_pick)
	_btn["save"] = _button(h, "Зберегти", "⌘S. Файл — у data/maps", save)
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


func _build_tools() -> void:
	var p := PanelContainer.new()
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
		if ".glb" in f and n != "mannequin" and not n.begins_with("head") and not n in ["hat", "morion", "cabasset"] and not things.any(func(q): return q[1] == n):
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
	_ask.dialog_text = "«%s» має незбережені зміни. Вони зникнуть." % doc.spec["name"]
	_ask.popup_centered()


func load_map(d: Dictionary, key := "") -> void:
	doc.open(d, key)
	_show_all()


func copy_battle(key: String) -> void:
	doc.copy_of(Battle.BATTLES[key], key)
	doc._saved = ""
	_show_all()
	note("Це копія: сама битва лишилась, як була")


func _show_all() -> void:
	sel = []
	take_tool("")
	field.show_map(doc.spec, MapField.ALL)
	_refresh()


var _listed: Array = []

func _open_list() -> void:
	_pick.clear()
	_listed = []
	var mine: Dictionary = Maps.all()
	if not mine.is_empty():
		_pick.add_separator("Мої карти")
	for k: String in mine:
		_pick.add_item(str(mine[k].get("name", k)), _listed.size())
		_listed.append(["own", k])
	_pick.add_separator("Копія готової битви")
	for k: String in Battle.BATTLES:
		if not k.begins_with("_") and Battle.BATTLES[k].get("tab", "") != "own":
			_pick.add_item(str(Battle.BATTLES[k]["name"]), _listed.size())
			_listed.append(["copy", k])
	_pick.position = Vector2i(get_screen_position() + Vector2(170, 52))
	_pick.max_size = Vector2i(500, int(size.y) - 80)
	_pick.popup()


func _picked(i: int) -> void:
	var q: Array = _listed[i]
	_safe(func():
		if q[0] == "copy":
			copy_battle(q[1])
		else:
			open_own(q[1]))


## З меню: своя карта або копія готової, не гублячи відкритої.
func ask_open(key: String) -> void:
	_safe(func():
		if Maps.has(key): open_own(key)
		else: copy_battle(key))


func open_own(key: String) -> void:
	var m: Dictionary = Maps.all()
	if m.has(key):
		var d: Dictionary = m[key]
		d.erase("tab")
		load_map(d, key)


func save() -> void:
	_commit()
	var k: String = doc.key
	if k == "":
		k = Maps.fresh_key(str(doc.spec["name"]), Battle.BATTLES.keys() + Maps.files().keys())
	var err := Maps.save(k, doc.spec)
	if err != OK:
		note("Не вдалося зберегти: %s" % error_string(err))
		return
	doc.saved(k)
	var own: Dictionary = doc.spec.duplicate(true)
	own["tab"] = "own"
	Battle.BATTLES[k] = own
	_write_draft()
	_refresh()
	note("Збережено: %s%s.json" % [Maps.dir().trim_prefix("res://"), k])


func delete_map() -> void:
	if doc.key == "":
		return
	Maps.remove(doc.key)
	Battle.BATTLES.erase(doc.key)
	doc.key = ""
	doc._saved = ""
	_refresh()
	note("Файл прибрано. Карта ще відкрита: «Зберегти» створить його знову")


func _write_draft() -> void:
	_autosave = -1.0
	if Maps.home != Maps.HOME:
		return
	if not doc.dirty():
		DirAccess.remove_absolute(DRAFT)
		return
	var f := FileAccess.open(DRAFT, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"key": doc.key, "spec": doc.spec}))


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
	_btn["name"].text = str(doc.spec["name"]) + ("  •" if doc.dirty() else "")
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
			"goal":
				ok = absf(c.distance_to(p) - float(o["r"])) < near or c.distance_to(p) < near * 2.0
			"work", "ditch":
				ok = Battle.seg_dist(p, Vector2(o["ax"], o["ay"]), Vector2(o["bx"], o["by"])) < near + (float(o["w"]) if o.has("w") else 0.0)
			"ravine":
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
	if not (ev is InputEventKey and ev.pressed) or _ask.visible:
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
		"ravine": return "Тягни точки; потягнеш серединку — додасться нова, права кнопка точку прибере"
		"unit": return "Тягни загін на місце. ⌘D — ще один такий самий, Delete — прибрати"
	return "Тягни річ або її білі точки. ⌘D — ще одна, Delete — прибрати"

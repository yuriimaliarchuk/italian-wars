class_name OwnBattle
extends ColorRect
## Екран «Своя битва»: доба, поле, погода, гаманець і два війська — своє набираєш сам, ворожому можна звеліти набратись самому.
## Саму битву складає scripts/sim/levy.gd. Вибір лишається, доки гра відкрита.

signal go

const Battle := preload("res://scripts/sim/battle.gd")
const Board := preload("res://scripts/ui/board.gd")
const PAPER := Color(0.937, 0.886, 0.753)
const DIM := Color(0.937, 0.886, 0.753, 0.55)
const KINDS := {"foot": "Піхота", "shot": "Стрільці", "horse": "Кіннота", "guns": "Гармати"}

static var plan := {"age": "italy", "map": "push", "sky": "", "purse": 1000, "sides": ["spain", "france"], "armies": [{}, {}], "foe_self": true}
var rng := RandomNumberGenerator.new()
var _top: HBoxContainer
var _cols: Array = []
var _start: Button


func _init() -> void:
	color = Color(0.03, 0.02, 0.01, 0.72)
	theme = load("res://scenes/theme_wood.tres")
	rng.randomize()
	if Levy.count(plan["armies"][0]) == 0:
		for s in 2: _draw_lot(s)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(mid)
	var back := PanelContainer.new()
	back.set_script(Board)
	back.pad = 26
	mid.add_child(back)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	back.add_child(v)
	_label(v, "Своя битва", 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_top = HBoxContainer.new()
	_top.alignment = BoxContainer.ALIGNMENT_CENTER
	_top.add_theme_constant_override("separation", 10)
	v.add_child(_top)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 34)
	v.add_child(h)
	for s in 2:
		var c := VBoxContainer.new()
		c.custom_minimum_size = Vector2(590, 510)
		c.add_theme_constant_override("separation", 3)
		h.add_child(c)
		_cols.append(c)
	var low := HBoxContainer.new()
	low.alignment = BoxContainer.ALIGNMENT_CENTER
	low.add_theme_constant_override("separation", 16)
	v.add_child(low)
	_button(low, "Назад", 160, queue_free)
	_start = _button(low, "До бою", 240, _begin)
	fill()


func _label(to: Control, text: String, size := 16, ink := PAPER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", ink)
	l.add_theme_font_size_override("font_size", size)
	to.add_child(l)
	return l


func _button(to: Control, text: String, w: float, act: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(w, 34)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func(): Snd.play("click"); act.call())
	to.add_child(b)
	return b


## Випадний список: [ключ, напис] і що робити з вибраним ключем.
func _choice(to: Control, tip: String, w: float, list: Array, now, act: Callable) -> void:
	var o := OptionButton.new()
	o.tooltip_text = tip
	o.custom_minimum_size = Vector2(w, 34)
	o.focus_mode = Control.FOCUS_NONE
	for i in list.size():
		o.add_item(list[i][1])
		if list[i][0] == now: o.select(i)
	o.item_selected.connect(func(i: int): Snd.play("click"); act.call(list[i][0]); fill())
	to.add_child(o)


func _draw_lot(s: int) -> void:
	plan["armies"][s] = Levy.pick(Battle.FORMS, plan["age"], plan["sides"][s], plan["purse"], rng)


func _new_age(k: String) -> void:
	plan["age"] = k
	var of: Array = Levy.AGES[k]["sides"]
	plan["sides"] = [of[0], of[1]]
	for s in 2: _draw_lot(s)


func _new_purse(n: int) -> void:
	plan["purse"] = n
	for s in 2:
		if Levy.price(Battle.FORMS, plan["armies"][s]) > n or s == 1 and plan["foe_self"]:
			_draw_lot(s)


func _take_side(s: int, k: String) -> void:
	if plan["sides"][1 - s] == k:          # та сама земля по обидва боки — міняються місцями
		plan["sides"][1 - s] = plan["sides"][s]
		if plan["foe_self"] or s == 1: _draw_lot(1 - s)
	plan["sides"][s] = k
	_draw_lot(s)


## Усе наново: рядків небагато, а так нічого не розходиться з планом.
func fill() -> void:
	for box in [_top] + _cols:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_choice(_top, "Доба: хто й чим тоді воював", 230, Levy.AGES.keys().map(func(k): return [k, Levy.AGES[k]["name"]]), plan["age"], _new_age)
	_choice(_top, "Поле", 220, Levy.MAPS.filter(func(k): return Battle.Lib.raw["maps"].has(k)).map(func(k): return [k, "Рівнина" if k == "push" else Battle.Lib.title("maps", k)]), plan["map"], func(k): plan["map"] = k)
	_choice(_top, "Погода", 150, Levy.SKIES.keys().map(func(k): return [k, str(Levy.SKIES[k]).capitalize()]), plan["sky"], func(k): plan["sky"] = k)
	_choice(_top, "Скільки грошей у кожного війська", 220, Levy.PURSES.keys().map(func(k): return [k, "%s, по %d" % [Levy.PURSES[k], k]]), plan["purse"], _new_purse)
	for s in 2: _column(_cols[s], s)
	_start.disabled = plan["armies"].any(func(a): return Levy.count(a) == 0)


func _column(c: VBoxContainer, s: int) -> void:
	var army: Dictionary = plan["armies"][s]
	var spent := Levy.price(Battle.FORMS, army)
	var left: int = plan["purse"] - spent
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	c.add_child(h)
	_label(h, "Ти:" if s == 0 else "Ворог:", 18).custom_minimum_size.x = 62
	_choice(h, "Під чиїм прапором", 170, Levy.AGES[plan["age"]]["sides"].map(func(k): return [k, Levy.SIDES[k]["name"]]), plan["sides"][s], func(k): _take_side(s, k))
	_button(h, "Набрати навмання", 190, func(): _draw_lot(s); fill(), "Ще раз — інше військо")
	var sum := _label(h, "лишилось %d" % left, 16, PAPER if left >= 0 else Color("#ff9c8a"))
	sum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var was := ""
	for k: String in Levy.AGES[plan["age"]]["units"]:
		var d: Dictionary = Battle.FORMS[k]
		var kind := Levy.kind(Battle.FORMS, k)
		if kind != was:
			was = kind
			_label(c, KINDS[kind], 13, Color("#d9a441"))
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		r.tooltip_text = "%s\n%s" % [d["nation"], d["desc"]]
		c.add_child(r)
		var n := int(army.get(k, 0))
		var name_l := _label(r, d["name"], 16, PAPER if n > 0 else DIM)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.mouse_filter = Control.MOUSE_FILTER_PASS
		_label(r, "%d людей" % _men(k), 13, DIM)
		_label(r, "%d" % Levy.cost(Battle.FORMS, k), 16, PAPER if Levy.cost(Battle.FORMS, k) <= left else DIM).custom_minimum_size.x = 40
		var minus := _button(r, "−", 34, _change.bind(s, k, -1))
		minus.disabled = n == 0
		var num := _label(r, str(n) if n > 0 else "·", 18, PAPER if n > 0 else DIM)
		num.custom_minimum_size.x = 22
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var plus := _button(r, "+", 34, _change.bind(s, k, 1))
		plus.disabled = Levy.cost(Battle.FORMS, k) > left or Levy.count(army) >= Levy.MAX - 1
		for b in [minus, plus]: b.custom_minimum_size.y = 26


func _men(k: String) -> int:
	return Battle.new().era(k, Levy.AGES[plan["age"]]["year"])["blocks"].reduce(func(a, b): return a + int(b["n"]), 0)


func _change(s: int, k: String, by: int) -> void:
	var a: Dictionary = plan["armies"][s]
	a[k] = int(a.get(k, 0)) + by
	if a[k] <= 0: a.erase(k)
	if s == 1: plan["foe_self"] = false
	fill()


func _begin() -> void:
	Battle.BATTLES[Levy.KEY] = Levy.battle(Battle.FORMS, plan)
	go.emit()
	queue_free()


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		queue_free()

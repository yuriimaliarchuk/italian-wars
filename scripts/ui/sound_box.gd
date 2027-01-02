class_name SoundBox
extends ColorRect
## Гучність: три повзунки — музика, бій, голоси. Одне й те саме віконце з меню й з бою; вибір пам'ятається (Gfx.sound).

const Gfx := preload("res://scripts/view/gfx.gd")
const PAPER := Color(0.937, 0.886, 0.753)
const ROWS := [["music", "Музика", "Мелодії 16 століття. Міняються самі: розстановка, марш, сутичка."], ["sfx", "Бій", "Постріли, удари, тупіт, крик."], ["voice", "Голоси", "Відгуки загонів на накази."]]


## Відкрити над тим, хто кличе.
static func open(by: Control) -> SoundBox:
	var w := SoundBox.new()
	by.add_child(w)
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return w


func _init() -> void:
	color = Color(0.03, 0.02, 0.01, 0.55)
	theme = load("res://scenes/theme_wood.tres")
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mid)
	var back := PanelContainer.new()
	back.set_script(preload("res://scripts/ui/board.gd"))
	back.pad = 22
	back.custom_minimum_size.x = 480
	mid.add_child(back)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	back.add_child(v)
	var top := Label.new()
	top.text = "Звук"
	top.add_theme_color_override("font_color", PAPER)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_theme_font_size_override("font_size", 22)
	v.add_child(top)
	for r: Array in ROWS:
		var h := HBoxContainer.new()
		h.tooltip_text = r[2]
		v.add_child(h)
		var l := Label.new()
		l.text = r[1]
		l.add_theme_color_override("font_color", PAPER)
		l.custom_minimum_size.x = 86
		h.add_child(l)
		var s := HSlider.new()
		s.name = r[0]
		s.max_value = 100
		s.step = 5
		s.value = float(Gfx.sound[r[0]]) * 100.0
		s.focus_mode = Control.FOCUS_NONE
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(s)
		var n := Label.new()
		n.custom_minimum_size.x = 52
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.text = _say(s.value)
		n.add_theme_color_override("font_color", PAPER)
		h.add_child(n)
		s.value_changed.connect(func(x: float):
			Gfx.sound[r[0]] = x / 100.0
			n.text = _say(x)
			Snd.set_levels())
		s.drag_ended.connect(func(_c): if r[0] != "music": Snd.play("shot"))      # одразу чути, як воно
	var say := CheckBox.new()
	say.text = "Слово полководця перед боєм"
	say.button_pressed = Gfx.intro
	say.focus_mode = Control.FOCUS_NONE
	say.add_theme_color_override("font_color", PAPER)
	say.toggled.connect(func(x: bool): Gfx.intro = x)
	v.add_child(say)
	var ok := Button.new()
	ok.text = "Готово"
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.custom_minimum_size = Vector2(140, 36)
	ok.focus_mode = Control.FOCUS_NONE
	ok.pressed.connect(_done)
	v.add_child(ok)


func _say(x: float) -> String:
	return "нема" if x < 1.0 else "%d %%" % int(x)


func _done() -> void:
	Gfx.save()
	queue_free()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:          # клік повз дошку
		accept_event()
		_done()


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_done()

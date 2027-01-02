class_name ViewIntro
extends ViewPart
## Перед розстановкою: камера пролітає від ворога до своїх, а полководець каже кілька слів (speech.gd).
## Пропустити — будь-яка клавіша чи клік. Зовсім вимкнути — кнопка на тому ж екрані, вернути — у віконці «Звук» (Gfx.intro). Бій у цей час ще не йде.

const Gfx := preload("res://scripts/view/gfx.gd")
const Speech := preload("res://scripts/view/speech.gd")
const LINE := 3.1            # с на рядок
const FLY := 5.5            # с: ворог, далі свої
signal over

var on := false
var _t := 0.0
var _long := 0.0
var _path: Array = []           # [мить, ціль, відстань, нахил, поворот]
var _lines: Array = []
var _home: Array = []
var _lay: CanvasLayer
var _text: Label
var _who: Label
var _hud: Control


## hud — панель бою: на цей час ховається.
func play(hud: Control) -> void:
	_lines = Speech.lines(sim, player_side)
	var g = Speech.chief(sim, player_side)
	if g == null or sim.side_forms(1 - player_side).is_empty():
		return
	on = true
	_t = 0.0
	_hud = hud
	hud.visible = false
	field.visible = false
	scene.show_goal(false)
	_home = [lens.target, lens.dist, lens.pitch, lens.yaw]
	_long = FLY + LINE * _lines.size() + 0.6
	var foe := _middle(1 - player_side)
	var mine := _middle(player_side)
	var y: float = lens.yaw
	_path = [
		[0.0, foe + Vector2(-60, 0).rotated(-y), 62.0, 0.24, y - 0.55],
		[FLY * 0.75, foe + Vector2(55, 0).rotated(-y), 78.0, 0.30, y + 0.10],
		[FLY + LINE, mine + Vector2(25, 0).rotated(-y), 48.0, 0.22, y + 0.45],
		[_long - 1.6, g.c, 17.0, 0.14, y + PI * 0.80],
		[_long, g.c, 15.0, 0.13, y + PI * 0.84],
	]
	_screen(g.name)
	_place(0.0)


func _middle(side: int) -> Vector2:
	var c := Vector2.ZERO
	var n := 0.0
	for f in sim.side_forms(side):
		if not f.is_guns():
			c += f.c * f.men()
			n += f.men()
	return c / maxf(1.0, n)


func _screen(name: String) -> void:
	_lay = CanvasLayer.new()
	_lay.layer = 20
	add_child(_lay)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = load("res://scenes/theme_wood.tres")
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_lay.add_child(root)
	for up in [true, false]:            # чорні смуги, як у кіно
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if up else 0.84
		bar.anchor_bottom = 0.09 if up else 1.0
		root.add_child(bar)
	_who = Label.new()
	_who.text = name
	_who.add_theme_color_override("font_color", Color("#d9b56a"))
	_who.add_theme_font_size_override("font_size", 17)
	_text = Label.new()
	_text.add_theme_color_override("font_color", Color("#f4ead0"))
	_text.add_theme_font_size_override("font_size", 23)
	for l: Label in [_who, _text]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.anchor_left = 0.14
		l.anchor_right = 0.86
		root.add_child(l)
	_who.anchor_top = 0.855
	_who.anchor_bottom = 0.89
	_text.anchor_top = 0.89
	_text.anchor_bottom = 0.99
	var off := Button.new()
	off.text = "Більше не показувати"
	off.focus_mode = Control.FOCUS_NONE
	off.add_theme_color_override("font_color", Color("#a99a78"))
	off.add_theme_font_size_override("font_size", 13)
	off.anchor_left = 1.0
	off.anchor_right = 1.0
	off.offset_left = -210
	off.offset_right = -14
	off.offset_top = 8
	off.tooltip_text = "Вернути можна у віконці «Звук»."
	off.pressed.connect(func():
		Gfx.intro = false
		Gfx.save()
		finish())
	root.add_child(off)
	root.gui_input.connect(func(ev: InputEvent): if ev is InputEventMouseButton and ev.pressed: finish())


func _input(ev: InputEvent) -> void:
	if on and ev is InputEventKey and ev.pressed and not ev.echo:
		get_viewport().set_input_as_handled()
		finish()


func finish() -> void:
	if not on:
		return
	on = false
	_lay.queue_free()
	lens.target = _home[0]
	lens.dist = _home[1]
	lens.pitch = _home[2]
	lens.yaw = _home[3]
	_hud.visible = true
	field.visible = true
	scene.show_goal(true)
	over.emit()


func frame_intro(dt: float) -> void:
	if not on:
		return
	_t += dt
	if _t >= _long:
		finish()
		return
	_place(_t)
	var i := int(floorf((_t - FLY * 0.45) / LINE))
	var k := fposmod(_t - FLY * 0.45, LINE)
	_text.text = _lines[i] if i >= 0 and i < _lines.size() else ""
	_who.visible = i >= 0
	_text.modulate.a = smoothstep(0.0, 0.35, k) * (1.0 - smoothstep(LINE - 0.3, LINE, k))


func _place(t: float) -> void:
	var i := 0
	while i < _path.size() - 2 and t > _path[i + 1][0]:
		i += 1
	var a: Array = _path[i]
	var z: Array = _path[i + 1]
	var k := smoothstep(0.0, 1.0, clampf((t - a[0]) / (z[0] - a[0]), 0.0, 1.0))
	lens.target = (a[1] as Vector2).lerp(z[1], k)
	lens.dist = lerpf(a[2], z[2], k)
	lens.pitch = lerpf(a[3], z[3], k)
	lens.yaw = lerpf(a[4], z[4], k)
	lens.place_cam()

extends Control
## Головне меню: битви з data/battles.json за вкладками (_tabs) і вибір сторони.

signal play(key: String, side: int)

const Gfx := preload("res://scripts/view/gfx.gd")
const Cursors := preload("res://scripts/ui/cursors.gd")
const Quality := preload("res://scripts/view/quality.gd")
const Battle := preload("res://scripts/sim/battle.gd")


static var _tab := "italy"


func _ready() -> void:
	Battle.load_data()
	for k in Battle.BATTLES:
		if k.begins_with("_"):
			continue
		var d: Dictionary = Battle.BATTLES[k]
		var c: Control = %Template.duplicate()
		c.show()
		c.set_meta("tab", d.get("tab", "test"))
		%List.add_child(c)
		c.get_node("M/V/Name").text = d["name"]
		c.get_node("M/V/Desc").text = d["desc"]
		for s in 2:
			var b: Button = c.get_node("M/V/Side%d" % s)
			b.text = "Грати за: " + d["sides"][s]
			b.pressed.connect(func(): Snd.play("click"); play.emit(k, s))
	%Template.hide()
	for q in Battle.BATTLES["_tabs"]:
		var b := Button.new()
		b.text = q[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(240, 44)
		b.set_meta("tab", q[0])
		b.pressed.connect(func(): Snd.play("click"); open_tab(q[0]))
		%Tabs.add_child(b)
	open_tab(_tab)
	Gfx.load_settings()
	%Look.pressed.connect(func():
		# об'ємна → гравюра → проста
		if Gfx.full and not Gfx.ink: Gfx.ink = true
		elif Gfx.full: Gfx.full = false
		else:
			Gfx.full = true
			Gfx.ink = false
		Gfx.save()
		Snd.play("click")
		_look())
	%Quality.pressed.connect(func():
		Gfx.quality = {"auto": "high", "high": "fast"}.get(Gfx.quality, "auto")
		Quality.step = 0
		Gfx.save()
		Snd.play("click")
		_look())
	%Window.pressed.connect(func():
		Snd.play("click")
		Gfx.toggle_window())
	%Cursor.pressed.connect(func():
		var ks: Array = Cursors.SIZES.keys()
		Gfx.cursor = ks[(ks.find(Gfx.cursor) + 1) % ks.size()]
		Gfx.save()
		Cursors.refresh()
		Snd.play("click")
		_look())
	Cursors.refresh()
	%Weather.pressed.connect(func():
		var ks: Array = [""] + Battle.WEATHERS.keys()
		Battle.weather_pick = ks[(ks.find(Battle.weather_pick) + 1) % ks.size()]
		Snd.play("click")
		_look())
	%Morale.pressed.connect(func():
		Gfx.simple = not Gfx.simple
		Gfx.save()
		Snd.play("click")
		_look())
	_look()


## Показати битви однієї вкладки. Вибір пам'ятається, доки гра відкрита.
func open_tab(id: String) -> void:
	_tab = id
	for b in %Tabs.get_children():
		b.button_pressed = b.get_meta("tab") == id
	for c in %List.get_children():
		if c != %Template:
			c.visible = c.get_meta("tab") == id
	for q in Battle.BATTLES["_tabs"]:
		if q[0] == id:
			%Sub.text = q[2]


func _process(_d: float) -> void:
	if visible:
		%Window.text = "Екран: %s" % ("увесь" if Gfx.is_full() else "вікно")


func _look() -> void:
	%Cursor.text = "Курсор: %s" % Cursors.SIZES.get(Gfx.cursor, "звичайний")
	%Quality.text = "Якість: %s" % Quality.NAMES.get(Gfx.quality, "сама")
	%Morale.text = "Бойовий дух: %s" % ("однією смужкою" if Gfx.simple else "дух і згуртованість")
	%Look.text = "Картинка: %s" % ("проста, спрайти" if not Gfx.full else ("гравюра" if Gfx.ink else "повна, об'ємна"))
	%Weather.text = "Погода: %s" % {"": "як у битві", "clear": "ясно", "rain": "дощ", "fog": "ранковий туман", "change": "мінлива", "dusk": "вечір і ніч", "night": "ніч"}[Battle.weather_pick]

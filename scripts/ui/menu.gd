extends Control
## Головне меню: битви з data/battles.json за вкладками (_tabs) і вибір сторони.

signal play(key: String, side: int)
signal edit(key: String)        # редактор карт
signal campaign(side: int)      # стратегічна карта: за кого, +10 — велика; -1 — продовжити

const Gfx := preload("res://scripts/view/gfx.gd")
const Cursors := preload("res://scripts/ui/cursors.gd")
const Quality := preload("res://scripts/view/quality.gd")
const Battle := preload("res://scripts/sim/battle.gd")
const DataCheck := preload("res://scripts/sim/data_check.gd")


static var _tab := "italy"


const DARK := preload("res://scenes/theme_wood.tres")


func _ready() -> void:
	Battle.load_data()
	%Template.hide()
	refill()
	for q in Battle.BATTLES["_tabs"]:
		var b := Button.new()
		b.text = q[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(140, 44)
		b.set_meta("tab", q[0])
		b.pressed.connect(func(): Snd.play("click"); open_tab(q[0]))
		%Tabs.add_child(b)
	var school := Button.new()
	school.text = "Навчання"
	school.tooltip_text = "П'ять хвилин: камера, накази, піки проти кінноти, вогонь, удар у бік."
	school.focus_mode = Control.FOCUS_NONE
	school.custom_minimum_size = Vector2(140, 44)
	school.set_meta("tab", "")
	school.pressed.connect(func(): Snd.play("click"); play.emit(Lesson.KEY, 0))
	%Tabs.add_child(school)
	%Tabs.move_child(school, 0)
	var own := Button.new()
	own.text = "Своя битва"
	own.tooltip_text = "Вибрати поле, погоду й набрати два війська за гроші."
	own.focus_mode = Control.FOCUS_NONE
	own.custom_minimum_size = Vector2(140, 44)
	own.set_meta("tab", "")
	own.pressed.connect(func():
		Snd.play("click")
		own.button_pressed = false
		var w := OwnBattle.new()
		add_child(w)
		w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		w.go.connect(func(): play.emit(Levy.KEY, 0)))
	%Tabs.add_child(own)
	var ed := Button.new()
	ed.text = "+  Редактор карт"
	ed.tooltip_text = "Зробити свою битву: пагорби, села, річища, загони — усе мишею."
	ed.focus_mode = Control.FOCUS_NONE
	ed.custom_minimum_size = Vector2(160, 44)
	ed.set_meta("tab", "")
	ed.pressed.connect(func(): Snd.play("click"); edit.emit(""))
	%Tabs.add_child(ed)
	var war := MenuButton.new()
	war.text = "Кампанія"
	war.flat = false
	war.focus_mode = Control.FOCUS_NONE
	war.custom_minimum_size = Vector2(200, 44)
	war.set_meta("tab", "")
	war.about_to_popup.connect(func():
		var p := war.get_popup()
		p.clear()
		if Campaign.saved(): p.add_item("Продовжити", 999)
		var war_id := ""
		var l: Array = Campaign.Chronicle.parts()
		for i in l.size():                       # розділи хроніки по порядку; номер = розділ × 10 + сторона
			if l[i]["war"] != war_id:
				war_id = l[i]["war"]
				p.add_separator(l[i]["war_name"])
			var sides: Array = Campaign.file(l[i]["key"])["sides"]
			for side in 2:
				var called := "%s, %s: %s" % [l[i]["name"], l[i]["years"], sides[side]["name"]]
				var heir: bool = not Campaign.Chronicle.legacy(l[i]["key"], side).is_empty()
				if heir: p.add_item(called + " — твій світ", 1000 + i * 10 + side)      # попередній розділ за цю сторону вже зіграно
				p.add_item(called + (" — за історією" if heir else ""), i * 10 + side))
	war.get_popup().id_pressed.connect(func(id): Snd.play("click"); campaign.emit(-1 if id == 999 else id))
	%Tabs.add_child(war)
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
		Quality.step = Quality.first()
		Gfx.save()
		Snd.play("click")
		_look())
	%Window.pressed.connect(func():
		Snd.play("click")
		Gfx.toggle_window())
	%Sound.pressed.connect(func(): Snd.play("click"); SoundBox.open(self))
	%Cursor.pressed.connect(func():
		var ks: Array = Cursors.SIZES.keys()
		Gfx.cursor = ks[(ks.find(Gfx.cursor) + 1) % ks.size()]
		Gfx.save()
		Cursors.refresh()
		Snd.play("click")
		_look())
	Cursors.refresh()
	%Weather.pressed.connect(func():
		var ks: Array = [""] + Battle.WEATHERS.keys() + ["chance"]
		Battle.weather_pick = ks[(ks.find(Battle.weather_pick) + 1) % ks.size()]
		Snd.play("click")
		_look())
	%Morale.pressed.connect(func():
		Gfx.simple = not Gfx.simple
		Gfx.save()
		Snd.play("click")
		_look())
	_look()


## Картки всіх битв наново: у редакторі могла з'явитись нова карта.
func refill() -> void:
	for c in %List.get_children():
		if c != %Template:
			%List.remove_child(c)
			c.queue_free()
	for k: String in Battle.BATTLES:
		if k.begins_with("_"):
			continue
		var d: Dictionary = Battle.BATTLES[k]
		var own: bool = d.get("tab", "test") == "own"
		var c: Control = %Template.duplicate()
		c.show()
		c.set_meta("tab", d.get("tab", "test"))
		%List.add_child(c)
		c.get_node("M/V/Name").text = d["name"]
		c.get_node("M/V/Desc").text = d.get("desc", "")
		var ok := DataCheck.map(d, Battle.FORMS).is_empty()
		for s in 2:
			var b: Button = c.get_node("M/V/Side%d" % s)
			b.theme = DARK
			b.text = "Грати за: " + str(d["sides"][s])
			b.disabled = not ok
			b.tooltip_text = "" if ok else DataCheck.map(d, Battle.FORMS)[0]
			b.pressed.connect(func(): Snd.play("click"); play.emit(k, s))
		if own:
			var e: Button = c.get_node("M/V/Side1").duplicate(0)
			e.text = "Правити"
			e.disabled = false
			e.pressed.connect(func(): Snd.play("click"); edit.emit(k))
			c.get_node("M/V").add_child(e)
	if %Tabs.get_child_count() > 0:
		open_tab(_tab)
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
	%Weather.text = "Погода: %s" % {"": "як у битві", "clear": "ясно", "rain": "дощ", "fog": "ранковий туман", "chance": "як випаде", "change": "мінлива", "dusk": "вечір і ніч", "night": "ніч"}[Battle.weather_pick]

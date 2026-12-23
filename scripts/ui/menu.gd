extends Control
## Головне меню: битви з data/battles.json і вибір сторони.

signal play(key: String, side: int)

const Gfx := preload("res://scripts/view/gfx.gd")
const Battle := preload("res://scripts/sim/battle.gd")


func _ready() -> void:
	Battle.load_data()
	for k in Battle.BATTLES:
		if k.begins_with("_"):
			continue
		var d: Dictionary = Battle.BATTLES[k]
		var c: Control = %Template.duplicate()
		c.show()
		%List.add_child(c)
		c.get_node("M/V/Name").text = d["name"]
		c.get_node("M/V/Desc").text = d["desc"]
		for s in 2:
			var b: Button = c.get_node("M/V/Side%d" % s)
			b.text = "Грати за: " + d["sides"][s]
			b.pressed.connect(func(): Snd.play("click"); play.emit(k, s))
	%Template.hide()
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
	%Weather.pressed.connect(func():
		var ks: Array = [""] + Battle.WEATHERS.keys()
		Battle.weather_pick = ks[(ks.find(Battle.weather_pick) + 1) % ks.size()]
		Snd.play("click")
		_look())
	_look()


func _look() -> void:
	%Look.text = "Картинка: %s" % ("проста, спрайти" if not Gfx.full else ("гравюра" if Gfx.ink else "повна, об'ємна"))
	%Weather.text = "Погода: %s" % {"": "як у битві", "clear": "ясно", "rain": "дощ", "fog": "ранковий туман", "change": "мінлива", "dusk": "вечір і ніч", "night": "ніч"}[Battle.weather_pick]

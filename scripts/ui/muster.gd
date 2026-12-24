extends Control
## Вишкіл перед боєм: для кожного твого загону з доктриною обираємо перки (data/doctrines.json).

signal go(key: String, side: int)
signal back

const Battle := preload("res://scripts/sim/battle.gd")
const Doctrine := preload("res://scripts/sim/doctrine.gd")
const Perk := preload("res://scripts/ui/perk_button.gd")

var _key := ""
var _side := 0
var _year := 9999            # перки, яких тоді ще не знали, закриті


func _ready() -> void:
	%Go.pressed.connect(func(): Snd.play("click"); go.emit(_key, _side))
	%Back.pressed.connect(func(): Snd.play("click"); back.emit())


## Показати вибір. false — у цій битві обирати нема чого.
func open(key: String, side: int) -> bool:
	_key = key
	_side = side
	_year = int(Battle.BATTLES[key].get("year", 9999))
	for c in %Rows.get_children():
		%Rows.remove_child(c)
		c.queue_free()
	var army: Array = Battle.BATTLES[key]["army%d" % side]
	for i in army.size():
		if army[i].has("doctrine"):
			_row(i, army[i])
	if %Rows.get_child_count() == 0:
		return false
	# більше двох загонів — гортаємо, щоб кнопки лишались на екрані
	var need: Vector2 = %Rows.get_combined_minimum_size()
	%Scroll.custom_minimum_size = Vector2(need.x + 14.0, minf(need.y, 570.0))
	%Scroll.scroll_vertical = 0
	%Title.text = "%s: %s" % [Battle.BATTLES[key]["name"], Battle.BATTLES[key]["sides"][side]]
	show()
	return true


func _row(i: int, a: Dictionary) -> void:
	var doc: String = a["doctrine"]
	var d: Dictionary = Doctrine.ALL[doc]
	var box := PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)
	var head := Label.new()
	head.add_theme_font_size_override("font_size", 21)
	v.add_child(head)
	var base := Label.new()
	base.text = d["base"]
	base.add_theme_font_size_override("font_size", 14)
	v.add_child(base)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	for p in d["perks"]:
		var b := Perk.new()
		b.setup(p, d["perks"][p]["name"], "")
		b.describe(d["perks"][p])
		b.custom_minimum_size.x = minf(b.custom_minimum_size.x, 1290.0 / d["perks"].size() - 8.0)
		b.custom_minimum_size.y = 176 if d["perks"].size() < 6 else 196
		if not Doctrine.known(doc, p, _year):
			b.locked = "ще не придумали: з %d" % int(d["perks"][p]["from"])
		b.pressed.connect(func(): _toggle(i, a, p); _mark(h, head, i, a))
		h.add_child(b)
	%Rows.add_child(box)
	_mark(h, head, i, a)


func _toggle(i: int, a: Dictionary, p: String) -> void:
	var list: Array = Doctrine.chosen(_key, _side, i, a, _year)
	if p in list:
		list.erase(p)
	elif Doctrine.can_add(a["doctrine"], list, p, _year):
		list.append(p)
	Doctrine.picks[Doctrine.key(_key, _side, i)] = list
	Snd.play("click")


func _mark(h: HBoxContainer, head: Label, i: int, a: Dictionary) -> void:
	var doc: String = a["doctrine"]
	var d: Dictionary = Doctrine.ALL[doc]
	var list: Array = Doctrine.chosen(_key, _side, i, a, _year)
	var act := list.filter(func(p): return Doctrine.is_active(doc, p)).size()
	head.text = "%s  ·  %s  ·  перків %d із %d, активних %d із %d" % [a.get("name", d["name"]), ["рекрути", "звичайні", "досвідчені", "ветерани"][int(a.get("xp", 1))], list.size(), int(d["slots"]), act, int(d["active"])]
	for b in h.get_children():
		b.on = b.id in list
		b.disabled = not b.on and not Doctrine.can_add(doc, list, b.id, _year)
		b.tooltip_text = b.locked if b.locked != "" else ("Місця нема: спершу зніми інший перк" if b.disabled else "")
		b.queue_redraw()

class_name CampaignView
extends Control
## Стратегічна карта на екрані: проста мапа, картка армії чи міста праворуч, журнал унизу. Правил тут нема — лише campaign.gd.

signal fight                     # іти на поле бою
signal leave

const S := preload("res://scripts/ui/style.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
const THEME := preload("res://scenes/theme.tres")
const SEA := Color("#8fa9ab")
const LAND := Color("#e2d3a6")
const HILL := Color("#b09c6d")
const RIVER := Color("#6f949c")
const SIDE_W := 372.0
const LOG_H := 104.0

var war: Campaign
var picked := -1                 # вибрана армія
var town := ""                   # вибране місто
var over := ""                   # місто під мишею
var _way := {}
var _wait := 0.0
var _side: VBoxContainer
var _top: Label
var _goal: Label
var _log: RichTextLabel
var _next: Button
var _ask: PanelContainer
var _font: Font


func _init(w: Campaign) -> void:
	war = w


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = THEME
	_font = THEME.default_font
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = 46
	add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	bar.add_child(h)
	_top = _text(h, "", 18)
	_goal = _text(h, "", 15)
	_goal.size_flags_horizontal = SIZE_EXPAND_FILL
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_goal.mouse_filter = MOUSE_FILTER_PASS
	_button(h, "Меню", func(): leave.emit())
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	p.offset_left = -SIDE_W
	p.offset_top = 48
	add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_side = VBoxContainer.new()
	_side.size_flags_horizontal = SIZE_EXPAND_FILL
	_side.add_theme_constant_override("separation", 5)
	sc.add_child(_side)
	_next = _button(v, "Завершити хід  (Enter)", _end)
	_next.custom_minimum_size.y = 48
	_next.add_theme_font_size_override("font_size", 19)
	var lp := PanelContainer.new()
	lp.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	lp.offset_top = -LOG_H
	lp.offset_right = -SIDE_W
	add_child(lp)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	lp.add_child(_log)
	_ask = PanelContainer.new()
	_ask.hide()
	add_child(_ask)
	resized.connect(queue_redraw)
	refresh()


func _text(to: Node, t: String, size := 15, col := S.INK) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	to.add_child(l)
	return l


func _para(to: Node, t: String, size := 14, col := S.INK) -> Label:
	var l := _text(to, t, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = SIDE_W - 60
	return l


func _button(to: Node, t: String, do: Callable, tip := "", off := false) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.disabled = off
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(func(): Snd.play("click"); do.call())
	to.add_child(b)
	return b


func me() -> int:
	return war.s["human"]


func my_turn() -> bool:
	return war.s["side"] == me() and war.s["over"] == -2 and war.s["fight"].is_empty()


# ---------- Панелі ----------

func refresh() -> void:
	var a := war.army(picked)
	if a.is_empty():
		picked = -1
	_way = war.reach(a) if picked >= 0 and a["side"] == me() and my_turn() else {}
	var got := war.income(me())
	var pay := war.pay_of(me())
	_top.text = "%s     Скарбниця %d     за хід +%d − %d платні" % [war.date(), war.s["gold"][me()], got, pay]
	_top.add_theme_color_override("font_color", S.RED if war.s["gold"][me()] + got < pay else S.INK)
	var g: Dictionary = war.d["goal"]
	_goal.text = "Мета: " + ", ".join(g["towns"].map(func(k): return war.title(k) + (" ✓" if war.owner(k) == me() else "")))
	for side in 2:
		if war.s["hold"][side] > 0:
			_goal.text += "   %s тримає %d із %d" % [war.d["sides"][side]["name"], war.s["hold"][side], g["hold"]]
	_goal.tooltip_text = "Тримай ці три міста %d ходів поспіль, починаючи з весни 1522-го, і щоб у герцогстві не було ворожого війська.\nНіхто не зміг до січня 1526-го — перемагає той, у кого з них більше." % int(g["hold"])
	_log.text = ""
	for l in war.s["log"].slice(-14):
		if l["side"] in [-1, me()] or "перемогла" in l["text"] or "здалося" in l["text"]:
			_log.append_text("%s\n" % l["text"] if l["turn"] == war.s["turn"] else "[color=#8a7656]%s[/color]\n" % l["text"])
	_next.disabled = not my_turn()
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	if picked >= 0:
		_show_army(a)
		if war.at(a["at"], a["side"]).size() > 0 and a["side"] == me():
			_show_town(a["at"])
	elif town != "":
		_show_town(town)
	else:
		_text(_side, war.d["name"], 22)
		_para(_side, war.d["desc"])
		_para(_side, "Клацни свою армію, тоді місто з жовтим кільцем — вона піде туди. Дійшла до ворожого міста — почалась облога. Наступила на ворожу армію — бій.")
		for t in war.d["temper"]:
			_para(_side, war.d["temper"][t]["text"], 13, Color("#6a5236"))
	queue_redraw()
	_offer()


func _show_army(a: Dictionary) -> void:
	var mine: bool = a["side"] == me()
	_text(_side, war.called(a), 22, Color(war.d["sides"][a["side"]]["color"]).darkened(0.25))
	var n: int = a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0)
	_para(_side, "%s, %d вояків, сила %d" % [war.title(a["at"]), n, roundi(war.power(a))] + (", за мурами" if a["shut"] else (", окопалась" if a["still"] > 0 else "")) + (". Кроків: %d" % a["moves"] if mine else ""))
	for q in a["squads"]:
		var t := war.troop(q)
		var box := PanelContainer.new()
		box.tooltip_text = war.temper(q)["text"]
		_side.add_child(box)
		var v := VBoxContainer.new()
		v.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_child(v)
		var top := HBoxContainer.new()
		top.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_child(top)
		var named := _text(top, "%s %s" % [q["name"], "★".repeat(int(q["xp"]))], 15, S.RED if q["ask"] else S.INK)
		named.size_flags_horizontal = SIZE_EXPAND_FILL
		if mine and my_turn() and a["squads"].size() > 1:
			var no := _button(top, "×", func(): _sure("Розпустити загін «%s»? Назад не вернеться." % q["name"], func(): war.dismiss(a, q); refresh()), "Розпустити загін: менше платні. Борг пропадає разом із ним.")
			no.flat = true
		var l := "%d із %d" % [Bridge.men(war, q), Bridge.men(war, q, 1.0)]
		if mine:
			l += ", платня %d" % int(t["pay"])
		if q["owed"] > 0:
			l += ", борг за %d %s" % [q["owed"], "хід" if q["owed"] == 1 else "ходи"]
		_text(v, l, 13, Color("#6a5236"))
		if q["ask"]:
			_text(v, "Платня, бій або додому!", 14, S.RED)
		if mine and my_turn():
			if q["owed"] > 0:
				_button(v, "Сплатити борг %d" % war.debt(q), func(): war.settle(me(), q); refresh(), "", war.s["gold"][me()] < war.debt(q))
	if mine and a["shut"] and my_turn():
		_button(_side, "Вийти в поле й дати бій", func(): war.sortie(a); refresh(), "", a["moves"] <= 0)


func _show_town(k: String) -> void:
	var o := war.owner(k)
	_side.add_child(HSeparator.new())
	_text(_side, war.title(k), 20)
	var t: Dictionary = war.s["towns"][k]
	_para(_side, "%s. Дохід %d%s. Мури: %d" % [war.d["sides"][o]["name"] if o >= 0 else "Нейтральне", int(war.towns[k]["gold"]), " (пограбоване)" if t["looted"] > 0 else "", war.walls(k)])
	if t["siege"] > 0:
		_para(_side, "Облога: %d із %d" % [t["siege"], war.walls(k)], 15, S.RED)
	var hl: Array = war.towns[k].get("hire", [])
	if o == 1 - me() or not war.may_enter(k, me()):
		return
	for i in hl.size():
		var tr: Dictionary = war.d["troops"][hl[i]["troop"]]
		var why := war.why_not_hire(me(), k, i)
		_button(_side, "Найняти: %s — %d, платня %d (є %d)" % [tr["name"], int(tr["cost"]), int(tr["pay"]), t["stock"][i]],
			func(): war.hire(me(), k, i); refresh(), why if why != "" else war.d["temper"][tr["temper"]]["text"], why != "" or not my_turn())


func _dialog(title: String, body: String, l: Array) -> void:
	for c in _ask.get_children():
		_ask.remove_child(c)
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	_ask.add_child(v)
	_text(v, title, 24)
	var p := _para(v, body, 16)
	p.custom_minimum_size.x = 460
	for q in l:
		_button(v, q[0], q[1]).custom_minimum_size.y = 38
	_ask.show()
	_ask.reset_size()
	await get_tree().process_frame                # поки рядки не перенеслись, висоти не знаємо
	_ask.reset_size()
	_ask.position = ((size - Vector2(SIDE_W, 0) - _ask.size) / 2.0).max(Vector2(10, 60))


func _sure(what: String, yes: Callable) -> void:
	_dialog("Певен?", what, [["Так", func(): _ask.hide(); yes.call()], ["Ні", func(): _ask.hide()]])


## Чи чекає щось на рішення: бій або кінець війни.
func _offer() -> void:
	_ask.hide()
	if war.s["over"] != -2:
		var o: int = war.s["over"]
		_dialog("Перемога!" if o == me() else ("Нічия" if o < 0 else "Поразка"), war.s["log"][-1]["text"], [["До меню", func(): leave.emit()]])
		return
	if war.s["fight"].is_empty():
		return
	var f: Dictionary = war.s["fight"]
	var a := war.army(f["att"])
	var b := war.army(f["def"])
	var mine: bool = a["side"] == me()
	var p := Bridge.odds(war) if mine else 1.0 - Bridge.odds(war)
	var said := "сили рівні" if absf(p - 0.5) < 0.1 else (("ми дужчі" if p < 0.8 else "ми набагато дужчі") if p > 0.5 else ("вони дужчі" if p > 0.2 else "вони набагато дужчі"))
	var l := [["Дати бій", func(): fight.emit()], ["Порахувати без бою", func(): Bridge.auto(war); _done()]]
	if not mine and war.can_decline():
		l.append(["Зачинитись у місті" if war.fits(b, f["at"]) else "Відійти (загубимо обоз і відсталих)", func(): war.decline(); _done()])
	if mine and not f["sortie"]:
		l.append(["Передумати", func(): war.call_off(); refresh()])
	_dialog("Бій: %s" % war.title(f["at"]), "%s і %s стоять одне проти одного. На око: %s.%s" % [war.called(a), war.called(b), said, "\nТой, хто обороняється, окопався." if b["still"] > 0 and not f["sortie"] else ""], l)


## Бій розв'язано (на полі чи без нього).
func _done() -> void:
	war.save()
	refresh()


func _end() -> void:
	if not my_turn():
		return
	var angry: Array = []
	for a in war.armies(me()):
		for q in a["squads"]:
			if q["ask"]: angry.append(q["name"])
	if not angry.is_empty():
		_sure("Без платні й без бою цього ходу підуть додому: %s. Завершити хід?" % ", ".join(angry), _end_now)
	else:
		_end_now()


func _end_now() -> void:
	war.end_turn()
	_done()


func _process(dt: float) -> void:
	if war.s["side"] == me() or war.s["over"] != -2 or not war.s["fight"].is_empty():
		return
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 0.35                             # щоб встигнути побачити, куди хто пішов
	war.step()
	if war.s["side"] == me() or war.s["over"] != -2 or not war.s["fight"].is_empty():
		war.save()
	refresh()


# ---------- Миша ----------

func _lens() -> Transform2D:
	var room := Rect2(0, 48, size.x - SIDE_W, size.y - 48 - LOG_H)
	var k := minf(room.size.x / 1190.0, room.size.y / 780.0)
	return Transform2D(0.0, Vector2(k, k), 0.0, room.position + (room.size - Vector2(1190, 780) * k) / 2.0)


func spot(k: String) -> Vector2:
	return _lens() * Vector2(war.towns[k]["x"], war.towns[k]["y"])


func _near(p: Vector2) -> String:
	for k in war.towns:
		var c := spot(k)
		if c.distance_to(p) < 17.0 or not war.at(k).is_empty() and Rect2(c + Vector2(-26, -50), Vector2(24 + 24 * war.at(k).size(), 40)).has_point(p):
			return k
	return ""


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var k := _near(ev.position)
		if k != over:
			over = k
			queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and not _ask.visible:
		click(_near(ev.position), ev.button_index == MOUSE_BUTTON_RIGHT)


func click(k: String, send := false) -> void:
	if k != "" and _way.has(k) and (send or war.at(k, me()).is_empty()):
		var a := war.army(picked)
		if not _way[k].has("full") and war.go(a, k):
			Snd.play("click")
			if a["squads"].is_empty():        # влились у чужу армію
				picked = war.at(k, me())[0]["id"] if not war.at(k, me()).is_empty() else -1
			_done()
		return
	if send:
		return
	var here := war.at(k) if k != "" else []
	var i := here.find_custom(func(a): return a["id"] == picked)
	picked = here[(i + 1) % here.size()]["id"] if not here.is_empty() else -1
	town = k
	refresh()


func _unhandled_key_input(ev: InputEvent) -> void:
	if visible and ev.is_pressed() and not ev.is_echo() and ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and not ev.alt_pressed and not _ask.visible:
		_end()


# ---------- Малюнок ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LAND)
	var m := _lens()
	var k := m.get_scale().x
	var line := func(l: Array) -> PackedVector2Array:
		return PackedVector2Array(l.map(func(p): return m * Vector2(p[0], p[1])))
	var shore: PackedVector2Array = line.call(war.d["sea"])
	var deep := size.y + 200.0
	draw_colored_polygon(PackedVector2Array([Vector2(-200, deep), Vector2(-200, shore[0].y)]) + shore + PackedVector2Array([Vector2(shore[-1].x, deep)]), SEA)
	draw_polyline(shore, S.INK.lerp(SEA, 0.4), 2.0, true)
	draw_string(_font, m * Vector2(470, 735), "Лігурійське море", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(S.INK, 0.45))
	for r in war.d["rivers"]:
		var pl: PackedVector2Array = line.call(r.slice(1))
		draw_polyline(pl, RIVER, 3.0, true)
		draw_string(_font, pl[-2] + Vector2(-34, -8), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RIVER.darkened(0.35))
	for h in war.d["hills"]:
		var p: Vector2 = m * Vector2(h[0], h[1])
		var r: float = 21.0 * h[2] * k
		draw_colored_polygon(PackedVector2Array([p + Vector2(-r, r * 0.6), p + Vector2(-r * 0.1, -r * 0.8), p + Vector2(r, r * 0.6)]), HILL.lightened(0.18))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.1, -r * 0.8), p + Vector2(r, r * 0.6), p + Vector2(r * 0.15, r * 0.6)]), HILL)
	for r in war.d["roads"]:
		var kind: String = r.get("kind", "")
		var a := spot(r["a"])
		var b := spot(r["b"])
		if war.road_shut(kind):
			draw_dashed_line(a, b, Color.WHITE, 3.0, 5.0)
		elif kind in ["pass", "hill"]:
			draw_dashed_line(a, b, Color("#7b5c36"), 2.5, 9.0)
		else:
			draw_line(a, b, Color("#8f6d42"), 2.5, true)
		if kind == "river":                   # брід: два рази довше
			var c := (a + b) / 2.0
			draw_circle(c, 4.0, RIVER.darkened(0.15), true, -1.0, true)
	for q in war.towns:
		_draw_town(q)
	for q in war.towns:
		_draw_armies(q)


func _color(side: int) -> Color:
	return Color(war.d["sides"][side]["color"]) if side >= 0 else Color("#8d8672")


func _draw_town(k: String) -> void:
	var c := spot(k)
	var key: bool = k in war.d["goal"]["towns"]
	var r := 12.0 if key else 9.0
	if _way.has(k) and not _way[k].has("full"):
		var foe := not war.field_foe(k, me()).is_empty()
		draw_arc(c, r + 7.0, 0, TAU, 40, S.RED if foe or war.owner(k) == 1 - me() else S.GOLD, 4.0, true)
	draw_circle(c, r + 2.0, S.INK, true, -1.0, true)
	draw_circle(c, r, _color(war.owner(k)), true, -1.0, true)
	if key:
		draw_circle(c, 4.0, S.PAPER, true, -1.0, true)
	var t: Dictionary = war.s["towns"][k]
	if t["siege"] > 0:
		draw_arc(c, r + 4.0, -PI / 2, -PI / 2 + TAU * float(t["siege"]) / war.walls(k), 32, S.RED, 5.0, true)
	var size_f := 17 if key else 14
	var w := _font.get_string_size(war.title(k), HORIZONTAL_ALIGNMENT_LEFT, -1, size_f).x
	var at := c + Vector2(-w / 2.0, r + 17.0)
	draw_string_outline(_font, at, war.title(k), HORIZONTAL_ALIGNMENT_LEFT, -1, size_f, 5, LAND)
	draw_string(_font, at, war.title(k), HORIZONTAL_ALIGNMENT_LEFT, -1, size_f, S.RED if t["looted"] > 0 else S.INK)


func _draw_armies(k: String) -> void:
	var l := war.at(k)
	for i in l.size():
		var a: Dictionary = l[i]
		var r := Rect2(spot(k) + Vector2(-24 + 26 * i, -48), Vector2(38, 27))
		var col := _color(a["side"])
		if a["shut"]:
			col = col.darkened(0.3)
		draw_line(r.position, r.position + Vector2(0, 42), S.INK, 3.0, true)
		draw_rect(r, col)
		draw_rect(r, S.GOLD if a["id"] == picked else S.INK, false, 4.0 if a["id"] == picked else 1.5)
		var t := str(roundi(war.power(a)))
		draw_string(_font, r.position + Vector2(0, 19), t, HORIZONTAL_ALIGNMENT_CENTER, 38, 17, Color.WHITE)
		if a["side"] == me() and a["squads"].any(func(q): return q["owed"] > 0):
			draw_circle(r.end - Vector2(0, 27), 6.0, S.RED if a["squads"].any(func(q): return q["ask"]) else S.GOLD, true, -1.0, true)

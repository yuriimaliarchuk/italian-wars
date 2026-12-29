class_name CampaignView
extends Control
## Екран кампанії: карта (campaign_map.gd), картка армії чи міста праворуч, журнал унизу. Правил тут нема — лише campaign.gd.

signal fight                     # іти на поле бою
signal leave

const S := preload("res://scripts/ui/style.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
const THEME := preload("res://scenes/theme.tres")
const Look := preload("res://scripts/ui/skin.gd")
const Frame := preload("res://scripts/ui/frame.gd")
const DIM := Color("#6a5236")
const SIDE_W := 372.0
const LOG_H := 92.0

var war: Campaign
var picked := -1                 # вибрана армія
var town := ""                   # вибране місто
var map: CampaignMap
var _way := {}
var _wait := 0.0
var _side: VBoxContainer
var _date: Label
var _gold: Label
var _flow: Label
var _goal: Label
var _log: RichTextLabel
var _next: Button
var _ask: PanelContainer


func _init(w: Campaign) -> void:
	war = w


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = THEME
	map = CampaignMap.new(war)
	map.pad = Vector4(0, 46, SIDE_W, LOG_H)
	map.pressed.connect(func(k, send): if not _ask.visible: click(k, send))
	map.hovered.connect(_hover)
	add_child(map)
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = 46
	add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	bar.add_child(h)
	var crest := Control.new()
	crest.custom_minimum_size = Vector2(40, 26)
	crest.draw.connect(func(): CampaignMap.flag(crest, Rect2(3, 4, 34, 22), war.d["sides"][me()]["flag"]))
	h.add_child(crest)
	_date = _text(h, "", 19)
	_coin(h)
	_gold = _text(h, "", 19)
	_flow = _text(h, "", 15, DIM)
	_goal = _text(h, "", 15)
	_goal.size_flags_horizontal = SIZE_EXPAND_FILL
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_goal.mouse_filter = MOUSE_FILTER_PASS
	_button(h, "Меню", func(): leave.emit())
	var p := PanelContainer.new()
	p.set_script(Frame)
	p.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	p.offset_left = -SIDE_W
	p.offset_top = 46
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


func _coin(to: Node, r := 9.0, angry := false) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(r * 2 + 2, r * 2 + 2)
	c.size_flags_vertical = SIZE_SHRINK_CENTER
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.draw.connect(func(): CampaignMap.coin(c, Vector2(r + 1, r + 1), r, angry))
	to.add_child(c)


## Силует роду війська на овалі барви сторони — той самий, що на картках у бою.
func _face(to: Node, type: String, side: int, big := Vector2(46, 60)) -> TextureRect:
	var t := TextureRect.new()
	t.custom_minimum_size = big
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = MOUSE_FILTER_IGNORE
	Look.dress(t, Look.tex("cards/" + CampaignMap.role(type)), Color(war.d["sides"][side]["color"]).lightened(0.12))
	to.add_child(t)
	return t


func _bar(to: Node, share: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 7)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		c.draw_rect(Rect2(0, 1, c.size.x, 5), Color(S.INK, 0.35))
		c.draw_rect(Rect2(0, 1, c.size.x * clampf(share, 0.0, 1.0), 5), S.bar_color(share))
		c.draw_rect(Rect2(0, 1, c.size.x, 5), S.INK, false, 1.0))
	to.add_child(c)


## Заголовок картки: рамка сама малює під ним золоту риску.
func _title(t: String) -> void:
	var l := _text(_side, t, 17)
	l.custom_minimum_size.y = 30
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP


## Прапор і кілька слів поруч.
func _head(side: int, lines: Array) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_side.add_child(h)
	var c := Control.new()
	c.custom_minimum_size = Vector2(62, 46)
	c.draw.connect(func(): CampaignMap.flag(c, Rect2(4, 5, 54, 36), war.d["sides"][side]["flag"] if side >= 0 else ["#8d8672", "#cfc6a8", "cross"]))
	h.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(v)
	for l in lines:
		_para(v, l, 14).custom_minimum_size.x = 0


func _hover(k: String) -> void:
	map.tooltip_text = ""
	if k == "":
		return
	var l: Array = [war.title(k)]
	if war.towns[k]["gold"] > 0: l.append("Дохід %d, мури %d" % [war.towns[k]["gold"], war.walls(k)])
	for a in war.at(k):
		l.append("%s: загонів %d, сила %d%s" % [war.called(a), a["squads"].size(), roundi(war.power(a)), ", за мурами" if a["shut"] else ""])
	if _way.has(k):
		l.append("Своїх там забагато, стати ніде" if _way[k].has("full") else "Кроків: %d із %d" % [_way[k]["cost"], war.army(picked)["moves"]])
	map.tooltip_text = "\n".join(l)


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
	_date.text = war.date()
	_gold.text = str(war.s["gold"][me()])
	_flow.text = "+%d прийде,  −%d платні" % [got, pay]
	_flow.add_theme_color_override("font_color", S.RED if war.s["gold"][me()] + got < pay else DIM)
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
		_title(war.d["name"])
		_para(_side, war.d["desc"])
		_para(_side, "Клацни свою армію, тоді місто із золотим колом — вона піде туди. Дійшла до ворожого міста — почалась облога. Наступила на ворожу армію — бій.\n\nКоліщатко наближає, тягни — карта зсунеться.")
		for t in war.d["temper"]:
			_para(_side, "•  " + war.d["temper"][t]["text"], 13, DIM)
	map.picked = picked
	map.way = _way
	map.refresh()
	_offer()


func _show_army(a: Dictionary) -> void:
	var mine: bool = a["side"] == me()
	_title(war.called(a))
	var n: int = a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0)
	_head(a["side"], ["%s%s" % [war.title(a["at"]), ", за мурами" if a["shut"] else (", окопалась" if a["still"] > 0 else "")],
		"%d вояків, сила %d" % [n, roundi(war.power(a))]] + (["Кроків лишилось: %d" % a["moves"]] if mine else []))
	for q in a["squads"]:
		_squad_card(a, q, mine)
	if mine and a["shut"] and my_turn():
		_button(_side, "Вийти в поле й дати бій", func(): war.sortie(a); refresh(), "", a["moves"] <= 0)


func _squad_card(a: Dictionary, q: Dictionary, mine: bool) -> void:
	var t := war.troop(q)
	var box := PanelContainer.new()
	box.tooltip_text = war.temper(q)["text"]
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#f3dfc0") if q["ask"] else Color(S.PAPER, 0.9)
	st.border_color = S.RED if q["ask"] else Color(S.INK, 0.7)
	st.set_border_width_all(2 if q["ask"] else 1)
	st.set_corner_radius_all(3)
	st.set_content_margin_all(5)
	box.add_theme_stylebox_override("panel", st)
	_side.add_child(box)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 9)
	box.add_child(row)
	_face(row, t["type"], a["side"])
	var v := VBoxContainer.new()
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	row.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_child(top)
	_text(top, q["name"], 15, S.RED if q["ask"] else S.INK)
	var stars := _text(top, "★".repeat(int(q["xp"])), 14, S.GOLD.darkened(0.2))
	stars.size_flags_horizontal = SIZE_EXPAND_FILL
	if mine and my_turn() and a["squads"].size() > 1:
		var no := _button(top, "×", func(): _sure("Розпустити загін «%s»? Назад не вернеться." % q["name"], func(): war.dismiss(a, q); refresh()), "Розпустити загін: менше платні. Борг пропадає разом із ним.")
		no.flat = true
		no.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_bar(v, float(q["part"]))
	var low := HBoxContainer.new()
	low.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_child(low)
	_text(low, "%d із %d" % [Bridge.men(war, q), Bridge.men(war, q, 1.0)], 13, DIM).size_flags_horizontal = SIZE_EXPAND_FILL
	if mine:
		if q["owed"] > 0:
			_text(low, "борг за %d %s" % [q["owed"], "хід" if q["owed"] == 1 else "ходи"], 13, S.RED)
		_coin(low, 6.5, q["owed"] > 0)
		_text(low, str(int(t["pay"])), 13, DIM)
	if q["ask"]:
		_text(v, "Платня, бій або додому!", 14, S.RED)
	if mine and my_turn() and q["owed"] > 0:
		_button(v, "Сплатити борг %d" % war.debt(q), func(): war.settle(me(), q); refresh(), "", war.s["gold"][me()] < war.debt(q))


func _show_town(k: String) -> void:
	var o := war.owner(k)
	var t: Dictionary = war.s["towns"][k]
	if picked >= 0:
		_side.add_child(HSeparator.new())
		var l := _text(_side, war.title(k), 17)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		_title(war.title(k))
	var pic := TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = CampaignMap.PIECES
	at.region = Rect2(map.look_of(k) * 256, 50, 256, 172)
	pic.texture = at
	pic.custom_minimum_size = Vector2(0, 96)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if picked < 0:
		_side.add_child(pic)
	_head(o, [war.d["sides"][o]["name"] if o >= 0 else "Нейтральне", "Дохід %d%s, мури %d" % [int(war.towns[k]["gold"]), " (пограбоване)" if t["looted"] > 0 else "", war.walls(k)]])
	if t["siege"] > 0:
		_para(_side, "Облога: %d із %d" % [t["siege"], war.walls(k)], 15, S.RED)
	var hl: Array = war.towns[k].get("hire", [])
	if o == 1 - me() or not war.may_enter(k, me()):
		return
	for i in hl.size():
		var tr: Dictionary = war.d["troops"][hl[i]["troop"]]
		var why := war.why_not_hire(me(), k, i)
		var b := _button(_side, "", func(): war.hire(me(), k, i); refresh(), why if why != "" else war.d["temper"][tr["temper"]]["text"], why != "" or not my_turn())
		b.custom_minimum_size.y = 56
		var h := HBoxContainer.new()
		h.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 4)
		h.mouse_filter = MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", 8)
		b.add_child(h)
		_face(h, tr["type"], me(), Vector2(38, 48))
		var v := VBoxContainer.new()
		v.mouse_filter = MOUSE_FILTER_IGNORE
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		h.add_child(v)
		_text(v, "Найняти: " + tr["name"], 15)
		_text(v, "платня %d, чекає загонів: %d" % [int(tr["pay"]), t["stock"][i]], 13, DIM)
		_coin(h, 8.0)
		_text(h, str(int(tr["cost"])) + " ", 17)
		if b.disabled: h.modulate.a = 0.5


func _dialog(title: String, body: String, l: Array, foes: Array = []) -> void:
	for c in _ask.get_children():
		_ask.remove_child(c)
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	_ask.add_child(v)
	_text(v, title, 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not foes.is_empty():
		_versus(v, foes)
	var p := _para(v, body, 16)
	p.custom_minimum_size.x = 460
	for q in l:
		_button(v, q[0], q[1]).custom_minimum_size.y = 38
	_ask.show()
	_ask.reset_size()
	await get_tree().process_frame                # поки рядки не перенеслись, висоти не знаємо
	_ask.reset_size()
	_ask.position = ((size - Vector2(SIDE_W, 0) - _ask.size) / 2.0).max(Vector2(10, 60))


## Хто проти кого: прапори, полководці, сила.
func _versus(to: Node, l: Array) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	to.add_child(h)
	for i in 2:
		var a: Dictionary = l[i]
		var v := VBoxContainer.new()
		v.custom_minimum_size.x = 190
		h.add_child(v)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		var c := Control.new()
		c.custom_minimum_size = Vector2(66, 60)
		c.draw.connect(func(): CampaignMap.flag(c, Rect2(4, 12, 58, 38), war.d["sides"][a["side"]]["flag"]))
		row.add_child(c)
		_face(row, {"shot": "arquebus", "gun": "battery"}.get(map.figure_of(a), map.figure_of(a)), a["side"], Vector2(52, 72))
		for t in [[war.called(a), 17, S.INK], ["%d вояків, сила %d" % [a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0), roundi(war.power(a))], 14, DIM]]:
			_text(v, t[0], t[1], t[2]).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i == 0:
			_text(h, "проти", 16, DIM)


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
	_dialog("Бій: %s" % war.title(f["at"]), "На око: %s.%s" % [said, "\nТой, хто обороняється, окопався." if b["still"] > 0 and not f["sortie"] else ""], l, [a, b])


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
	if map.moving():
		_wait = 0.15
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

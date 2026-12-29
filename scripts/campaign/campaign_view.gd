class_name CampaignView
extends Control
## Екран кампанії: карта (campaign_map.gd), картка армії чи міста праворуч, журнал унизу. Правил тут нема — лише campaign.gd.

signal fight                     # іти на поле бою
signal leave

const S := preload("res://scripts/ui/style.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
const THEME := preload("res://scenes/theme.tres")
const Look := preload("res://scripts/ui/skin.gd")
const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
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
var _tip: PanelContainer
var _news := false               # праворуч — підсумок ворожого ходу
var _was := false                # чи був мій хід минулого кадру
const KEYS := "Tab — наступна армія, що ще не ходила\nT — наступне місто з наймом\n1, 2, 3 — марш-кидок, табір, засідка\nПробіл — показати вибране, ще раз — усю карту\nR — що сталось за ворожий хід\nEnter — завершити хід\nEsc — зняти вибір або закрити вікно"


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
	_flow.mouse_filter = MOUSE_FILTER_STOP
	_goal = _text(h, "", 15)
	_goal.size_flags_horizontal = SIZE_EXPAND_FILL
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_goal.mouse_filter = MOUSE_FILTER_PASS
	_button(h, "?", func(): _dialog("Клавіші", KEYS, [["Зрозуміло", func(): _ask.hide()], ["Показувати підказки спочатку", func(): war.s["quiet"] = false; war.s["tips"] = []; _done()]]), KEYS)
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
	_tip = PanelContainer.new()
	_tip.set_script(Frame)
	_tip.hide()
	add_child(_tip)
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
	t.size_flags_vertical = SIZE_SHRINK_CENTER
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
	if not war.sees_town(me(), k): l.append("Що там тепер — невідомо")
	for a in war.at(k).filter(func(x): return war.sees(me(), x)):
		l.append("%s: загонів %d, сила %d%s" % [war.called(a), a["squads"].size(), roundi(war.power(a)), ", за мурами" if a["shut"] else ""])
	if _way.has(k):
		l.append("Своїх там забагато, стати ніде" if _way[k].has("full") else "Кроків: %d із %d" % [_way[k]["cost"], war.army(picked)["moves"]])
	map.tooltip_text = "\n".join(l)


func me() -> int:
	return war.s["human"]


func my_turn() -> bool:
	return war.s["side"] == me() and war.idle()


# ---------- Панелі ----------

func refresh() -> void:
	var a := war.army(picked)
	if a.is_empty() or not war.sees(me(), a):
		picked = -1
	_way = war.reach(a) if picked >= 0 and a["side"] == me() and my_turn() else {}
	var got := war.income(me())
	var pay := war.pay_of(me())
	_date.text = war.date()
	_gold.text = str(war.s["gold"][me()])
	_flow.text = "+%d прийде,  −%d платні" % [got, pay]
	_flow.tooltip_text = "Прийде за хід\n" + "\n".join(war.income_parts(me()).map(func(q): return "   %s: %d" % q)) + "\n\nПлатня за хід\n" + "\n".join(war.armies(me()).map(func(x): return "   %s: %d" % [war.called(x), x["squads"].reduce(func(n, q): return n + int(war.troop(q)["pay"]), 0)]))
	_flow.add_theme_color_override("font_color", S.RED if war.s["gold"][me()] + got < pay else DIM)
	var g: Dictionary = war.d["goal"]
	_goal.text = "Мета: " + ", ".join(g["towns"].map(func(k): return war.title(k) + (" ✓" if war.owner(k) == me() else "")))
	for side in 2:
		if war.s["hold"][side] > 0:
			_goal.text += "   %s тримає %d із %d" % [war.d["sides"][side]["name"], war.s["hold"][side], g["hold"]]
	_goal.tooltip_text = "Тримай ці три міста %d ходів поспіль, починаючи з весни 1522-го, і щоб у герцогстві не було ворожого війська.\nНіхто не зміг до січня 1526-го — перемагає той, у кого з них більше." % int(g["hold"])
	_log.text = ""
	for l in war.s["log"].slice(-14):
		if l["side"] in [-1, me()]:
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
	elif _news:
		_show_news()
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
	_hint()


func _show_army(a: Dictionary) -> void:
	var mine: bool = a["side"] == me()
	_title(war.called(a))
	var n: int = a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0)
	_head(a["side"], ["%s%s" % [war.title(a["at"]), ", за мурами" if a["shut"] else (", окопалась" if a["still"] > 0 else "")],
		"%d вояків" % n] + (["Кроків лишилось: %d" % a["moves"]] if mine else []))
	var sum := _text(_side, "Сила %d: з чого" % roundi(war.power(a)), 13, DIM)
	sum.mouse_filter = MOUSE_FILTER_STOP
	sum.tooltip_text = "\n".join(war.power_parts(a).map(func(q): return "%s: %+.1f" % q))
	_fame(a)
	if mine:
		_orders(a)
	for q in a["squads"]:
		_squad_card(a, q, mine)
	if mine and a["shut"] and my_turn():
		_button(_side, "Вийти в поле й дати бій", func(): war.sortie(a); refresh(), "", a["moves"] <= 0)


## Що зробив ворог, доки ми чекали. Рядок із місцем — клацни, і карта туди полетить.
func _show_news() -> void:
	_title("Поки ходив ворог")
	var l: Array = war.s["log"].filter(func(q): return q["n"] > war.s["mark"] and q["side"] in [-1, me()])
	for k in ["fire", "fall", "fight", "pay"]:       # картинка — до найгучнішого
		if l.any(func(q): return q["kind"] == k):
			var pic := TextureRect.new()
			pic.texture = load("res://assets/campaign/scene_%s.webp" % {"fall": "town"}.get(k, k))
			pic.custom_minimum_size = Vector2(0, 122)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			pic.draw.connect(func(): pic.draw_rect(Rect2(Vector2.ONE, pic.size - Vector2(2, 2)), S.INK, false, 2.0))
			_side.add_child(pic)
			break
	if not l.is_empty():
		_text(_side, "Сталося", 16)
	for q in l:
		_line(q["text"], q["at"], S.RED if q["kind"] == "pay" else S.INK)
	var last := {}                          # одна армія — один рядок: де вона врешті
	for q in war.s["moves"]:
		last[q["who"]] = q["at"]
	if not last.is_empty():
		_text(_side, "Помічено рух", 16)
	for who in last:
		_line("%s — %s" % [who, war.title(last[who])], last[who])
	var ring: Array = war.towns.keys().filter(func(k): return war.s["towns"][k]["siege"] > 0)
	if not ring.is_empty():
		_text(_side, "Облоги", 16)
	for k in ring:
		_line("%s: %d із %d%s" % [war.title(k), war.s["towns"][k]["siege"], war.walls(k), ", наше" if war.owner(k) == me() else ""], k, S.RED if war.owner(k) == me() else S.INK)
	if l.is_empty() and last.is_empty() and ring.is_empty():
		_para(_side, "Тихо. Ворога не видно, і від цього не спокійніше.")
	var owe: Array = []
	for a in war.armies(me()):
		for q in a["squads"]:
			if q["owed"] > 0: owe.append([a, q])
	_text(_side, "Скарбниця: %d" % war.s["gold"][me()], 16)
	if owe.is_empty():
		_para(_side, "Усім заплачено.")
	for q in owe:
		_line("%s чекають %d (%s)" % [q[1]["name"], war.debt(q[1]), war.called(q[0])], q[0]["at"], S.RED, q[0]["id"])


func _line(t: String, at := "", col := S.INK, who := -1) -> void:
	if at == "":
		_para(_side, t, 14, col)
		return
	var b := _button(_side, t, func():
		if who >= 0:
			picked = who
			refresh()
		map.show_town(at), "Показати на карті")
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = SIDE_W - 60
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", col)


# ---------- Підказки першої війни ----------

## Чи настала мить для підказки. Слова — у файлі кампанії, "tips"; тут лише коли.
func _time_for(id: String) -> bool:
	var mine := war.armies(me())
	var squads: Array = []
	for a in mine:
		squads += a["squads"]
	match id:
		"pick": return war.s["turn"] == 0 and picked < 0
		"go": return picked >= 0 and war.army(picked).get("side", -1) == me() and not _way.is_empty()
		"end": return mine.any(func(a): return a["moves"] < int(war.d["points"]))
		"pay": return squads.any(func(q): return q["owed"] > 0 and not q["ask"])
		"swiss": return squads.any(func(q): return q["ask"])
		"late": return war.s["late"][me()] > 0
		"siege": return mine.any(func(a): return war.owner(a["at"]) == 1 - me())
		"besieged": return war.towns.keys().any(func(k): return war.owner(k) == me() and not war.known_foe(k, me()).is_empty())
		"near": return war.s["turn"] >= 1 and mine.size() > 1
		"raid": return war.s["turn"] >= 2 and mine.any(func(a): return war.ways[a["at"]].any(func(w): return Deeds.why_not_raid(war, a, w[0]) == ""))
		"winter": return war.road_shut("pass")
		"goal": return war.s["turn"] >= int(war.d["goal"]["from"])
	return false


func _hint() -> void:
	_tip.hide()
	if war.s["quiet"] or _ask.visible or not my_turn():
		return
	for q in war.d.get("tips", []):
		if q["id"] in war.s["tips"] or not _time_for(q["id"]):
			continue
		for c in _tip.get_children():
			_tip.remove_child(c)
			c.queue_free()
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 7)
		_tip.add_child(v)
		var text: String = q["text"]
		if q["id"] == "pick" and not war.armies(me()).is_empty():
			var first: Dictionary = war.armies(me())[0]
			text = text.replace("Лотрека біля Мілана", "армію: %s, %s" % [war.called(first), war.title(first["at"])])
			map.flash[first["at"]] = ["fall", 4.0]
		var head := _text(v, q["title"] if q["id"] != "pick" else "Почнімо", 17)
		head.custom_minimum_size.y = 28
		head.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_para(v, text, 15).custom_minimum_size.x = 350
		var h := HBoxContainer.new()
		v.add_child(h)
		_button(h, "Зрозуміло", func(): war.s["tips"].append(q["id"]); _done()).size_flags_horizontal = SIZE_EXPAND_FILL
		_button(h, "Без підказок", func(): war.s["quiet"] = true; _done(), "Вернути можна кнопкою «?» угорі")
		_tip.show()
		_tip.reset_size()
		await get_tree().process_frame
		_tip.reset_size()
		_tip.position = Vector2(12, size.y - LOG_H - _tip.size.y - 12)
		return


## Гравець зробив те, про що підказка, — вона більше не потрібна.
func _learn(id: String) -> void:
	if _tip.visible and not id in war.s["tips"]:
		war.s["tips"].append(id)


## Вдача полководця: наведи — скаже, за що і що дає.
func _fame(a: Dictionary) -> void:
	if a["lead"] == "":
		return
	var got: Array = Deeds.book(war, a["lead"])["got"]
	if got.is_empty():
		return
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 5)
	_side.add_child(h)
	for t in got:
		var q: Dictionary = war.d["traits"][t]
		var p := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = S.RED if float(q.get("spirit", 0)) < 0 else Color("#7d5a1e")
		st.set_corner_radius_all(9)
		st.content_margin_left = 9
		st.content_margin_right = 9
		st.content_margin_bottom = 1
		p.add_theme_stylebox_override("panel", st)
		p.tooltip_text = q["text"]
		h.add_child(p)
		_text(p, q["name"], 13, S.PAPER)


## Режими армії й сусідні землі, які можна спустошити.
func _orders(a: Dictionary) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	_side.add_child(h)
	for m in ["march", "camp", "ambush"]:
		var b := _button(h, Deeds.MODES[m][0], func(): Deeds.set_mode(war, a, m); _done(), Deeds.MODES[m][1], not my_turn() or not Deeds.may_mode(war, a, m))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		if a["mode"] == m:
			b.add_theme_stylebox_override("disabled", THEME.get_stylebox("pressed", "Button"))
			b.add_theme_color_override("font_disabled_color", S.INK)
	if not my_turn():
		return
	for w in war.ways[a["at"]]:
		var k: String = w[0]
		if war.owner(k) == 1 - me() and Deeds.why_not_raid(war, a, k) == "":
			_button(_side, "Спустошити околиці: %s" % war.title(k), func(): Deeds.raid(war, a, k); map.flash[k] = ["fire", 1.0]; Snd.play("cannon"); _done(),
				"Роз'їзди спалять села довкола міста: трохи грошей нам, а йому %d ходи без доходу. Армія лишиться тут і цього ходу більше не піде." % int(war.d["deeds"]["raid_turns"])).add_theme_font_size_override("font_size", 14)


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


func _dialog(title: String, body: String, l: Array, foes: Array = [], scene := "") -> void:
	for c in _ask.get_children():
		_ask.remove_child(c)
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	_ask.add_child(v)
	if scene != "":
		var pic := TextureRect.new()
		pic.texture = load("res://assets/campaign/scene_%s.webp" % scene)
		pic.custom_minimum_size = Vector2(560, 200)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.draw.connect(func():
			pic.draw_rect(Rect2(Vector2.ONE, pic.size - Vector2(2, 2)), S.INK, false, 3.0)
			pic.draw_rect(Rect2(Vector2(4, 4), pic.size - Vector2(8, 8)), Color(S.GOLD, 0.8), false, 1.0))
		v.add_child(pic)
	_text(v, title, 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not foes.is_empty():
		_versus(v, foes)
	var p := _para(v, body, 16)
	p.custom_minimum_size.x = 540
	p.visible = body != ""
	for q in l:
		var b := _button(v, q[0], q[1], "", q.size() > 3 and q[3])
		b.custom_minimum_size.y = 36
		if q.size() > 2 and q[2] != "":        # під назвою — що з цього вийде
			b.custom_minimum_size.y = 52
			b.text = ""
			var c := VBoxContainer.new()
			c.mouse_filter = MOUSE_FILTER_IGNORE
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			c.add_theme_constant_override("separation", 0)
			c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			b.add_child(c)
			_text(c, q[0], 16).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_text(c, q[2], 13, DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask.show()
	_ask.reset_size()
	await get_tree().process_frame                # поки рядки не перенеслись, висоти не знаємо
	_ask.reset_size()
	_ask.position = ((size - Vector2(SIDE_W, 0) - _ask.size) / 2.0).max(Vector2(10, 60))


## Хто проти кого: смуга сил, полководці, усі загони й підмога, що в дорозі.
func _versus(to: Node, l: Array) -> void:
	var p := Bridge.odds(war)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 16)
	bar.draw.connect(func():
		var x := bar.size.x * p
		bar.draw_rect(Rect2(0, 2, x, 12), Color(war.d["sides"][l[0]["side"]]["color"]))
		bar.draw_rect(Rect2(x, 2, bar.size.x - x, 12), Color(war.d["sides"][l[1]["side"]]["color"]))
		bar.draw_rect(Rect2(0, 2, bar.size.x, 12), S.INK, false, 1.5)
		bar.draw_line(Vector2(x, 0), Vector2(x, 16), S.PAPER, 3.0))
	to.add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	to.add_child(h)
	for i in 2:
		var a: Dictionary = l[i]
		var v := VBoxContainer.new()
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.custom_minimum_size.x = 268
		v.add_theme_constant_override("separation", 3)
		h.add_child(v)
		var row := HBoxContainer.new()
		v.add_child(row)
		var c := Control.new()
		c.custom_minimum_size = Vector2(52, 40)
		c.draw.connect(func(): CampaignMap.flag(c, Rect2(2, 5, 46, 30), war.d["sides"][a["side"]]["flag"]))
		row.add_child(c)
		var n := VBoxContainer.new()
		n.add_theme_constant_override("separation", 0)
		row.add_child(n)
		_text(n, war.called(a), 17)
		_text(n, "%d вояків, сила %d" % [a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0), roundi(war.power(a))], 13, DIM)
		_faces(v, a["squads"], a["side"])
		var more := Deeds.aid_squads(war, i)
		if not more.is_empty():
			var from := war.army(war.s["fight"]["aid"][i]["army"])
			_text(v, "Підмога в дорозі: %s" % war.called(from), 13, S.GREEN if a["side"] == me() else S.RED)
			_faces(v, more, a["side"])


func _faces(to: Node, l: Array, side: int) -> void:
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 2)
	to.add_child(g)
	for q in l:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		v.tooltip_text = "%s, %d із %d" % [q["name"], Bridge.men(war, q), Bridge.men(war, q, 1.0)]
		g.add_child(v)
		_face(v, war.troop(q)["type"], side, Vector2(31, 42))
		_bar(v, float(q["part"]))


func _sure(what: String, yes: Callable) -> void:
	_dialog("Певен?", what, [["Так", func(): _ask.hide(); yes.call()], ["Ні", func(): _ask.hide()]])


## Чи чекає щось на рішення: бій або кінець війни.
func _offer() -> void:
	_ask.hide()
	if war.s["over"] != -2:
		var o: int = war.s["over"]
		_dialog("Перемога!" if o == me() else ("Нічия" if o < 0 else "Поразка"), war.s["log"][-1]["text"], [["До меню", func(): leave.emit()]])
		return
	if not war.s["ask"].is_empty():
		_choice(war.s["ask"][0])
		return
	if war.s["fight"].is_empty():
		return
	var f: Dictionary = war.s["fight"]
	var a := war.army(f["att"])
	var b := war.army(f["def"])
	var mine: bool = a["side"] == me()
	var p := Bridge.odds(war) if mine else 1.0 - Bridge.odds(war)
	var said := "сили рівні" if absf(p - 0.5) < 0.1 else (("ми дужчі" if p < 0.8 else "ми набагато дужчі") if p > 0.5 else ("вони дужчі" if p > 0.2 else "вони набагато дужчі"))
	if f.has("left"):
		_dialog("Поле покинуто: %s" % war.title(f["at"]), "Військо лишилось без наказів. Кінець бою вирішать капітани.", [["Дізнатись, чим скінчилось", func(): Bridge.auto(war, 0 if mine else 1); _done()]], [a, b], "fight")
		return
	var more := "\nЗасідка! Хто йшов — розгублений." if f["ambush"] else ("\nТой, хто обороняється, окопався." if b["still"] > 0 and not f["sortie"] else "")
	var l := [["Дати бій", func(): fight.emit()], ["Порахувати без бою", func(): Bridge.auto(war); _done()]]
	if not mine and war.can_decline():
		l.append(["Зачинитись у місті" if war.fits(b, f["at"]) else "Відійти (загубимо обоз і відсталих)", func(): war.decline(); _done()])
	if mine and f.has("was"):
		l.append(["Передумати", func(): war.call_off(); refresh()])
	_dialog("Бій: %s" % war.title(f["at"]), "На око: %s.%s" % [said, more], l, [a, b], "fight")


## Після перемоги чи взяття міста: що робити з тими, хто тепер у наших руках.
func _choice(q: Dictionary) -> void:
	var pick := func(how: String) -> Callable:
		return func():
			if how == "sack":
				map.flash[q["at"]] = ["fire", 1.5]
				Snd.play("cannon")
			Deeds.choose(war, q, how)
			_done()
	if q["kind"] == "town":
		var t: String = q["at"]
		_dialog("Місто %s взято" % war.title(t), "Ворота відчинено, магістрат чекає з ключами. Військо теж чекає.", [
			["Взяти контрибуцію", pick.call("tribute"), "+%d до скарбниці, місто платитиме далі" % Deeds.town_gold(war, t, "tribute")],
			["Віддати на грабунок", pick.call("sack"), "+%d і всі борги цієї армії прощено, але %d ходів без доходу" % [Deeds.town_gold(war, t, "sack"), int(war.d["deeds"]["sack_turns"])]],
			["Помилувати", pick.call("spare"), "Ні дуката, зате городяни боронитимуть мури: +2 до облоги"]], [], "town")
		return
	var by := roundi(Deeds.recruit_share(war, q) * 100.0)
	_dialog("Полонені", "Поле за нами. %s питає, що робити з полоненими." % war.called(war.army(q["army"])), [
		["Відпустити за викуп", pick.call("ransom"), "+%d нам, половину цього втратить ворог; частина людей до нього вернеться" % q["worth"]],
		["Переманити на службу", pick.call("recruit"), "Пошарпані найманці цієї армії поповняться на %d%%" % by if by > 0 else "Нема кого поповнювати: наймані загони повні", by <= 0],
		["Стратити", pick.call("kill"), "Ворог два місяці битиметься зі страхом, але помститься за першої нагоди"]], [], "spoils")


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
		_dialog("Платня, бій або додому", "Цього ходу підуть додому: %s." % ", ".join(angry), [["Нехай ідуть, завершити хід", func(): _ask.hide(); _end_now()], ["Стривай", func(): _ask.hide()]], [], "pay")
	else:
		_end_now()


func _end_now() -> void:
	_learn("end")
	_was = false
	war.end_turn()
	_done()


## Показати, що сталось: камера летить туди, де б'ються, палять чи беруть міста.
func _watch() -> bool:
	while not war.news.is_empty():
		var q: Dictionary = war.news.pop_front()
		if not war.sees_town(me(), q["at"]) or q["kind"] == "move":
			continue
		map.flash[q["at"]] = [q["kind"], 1.3]
		map.fly(q["at"])
		Snd.play({"fight": "horn", "fall": "win", "fire": "cannon"}[q["kind"]])
		_wait = 1.0
		return true
	return false


func _process(dt: float) -> void:
	if my_turn():
		war.news.clear()
		if not _was:
			_was = true
			map.back()
			if war.s["turn"] > 0:
				_news = true
				picked = -1
				town = ""
			refresh()
	if war.s["side"] == me() or not war.idle():
		return
	if map.moving():
		_wait = 0.15
		return
	if _watch():
		return
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 0.35                             # щоб встигнути побачити, куди хто пішов
	war.step()
	if war.s["side"] == me() or not war.idle():
		war.save()
	refresh()


# ---------- Миша ----------

func click(k: String, send := false) -> void:
	if k != "" and _way.has(k) and (send or war.at(k, me()).is_empty()):
		var a := war.army(picked)
		if not _way[k].has("full") and war.go(a, k):
			Snd.play("click")
			_learn("go")
			if a["squads"].is_empty():        # влились у чужу армію
				picked = war.at(k, me())[0]["id"] if not war.at(k, me()).is_empty() else -1
			_done()
		return
	if send:
		return
	var here := war.at(k).filter(func(a): return war.sees(me(), a)) if k != "" else []
	var i := here.find_custom(func(a): return a["id"] == picked)
	picked = here[(i + 1) % here.size()]["id"] if not here.is_empty() else -1
	town = k
	if picked >= 0:
		_learn("pick")
	if k == "":
		_news = false
	refresh()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible or not ev.is_pressed() or ev.is_echo() or ev.alt_pressed:
		return
	if _ask.visible:
		if ev.keycode == KEY_ESCAPE and war.idle() and war.s["over"] == -2:
			_ask.hide()
			_hint()
		return
	match ev.keycode:
		KEY_ENTER, KEY_KP_ENTER: _end()
		KEY_TAB: _next_army()
		KEY_T: _next_town()
		KEY_1, KEY_2, KEY_3:
			var a := war.army(picked)
			var m: String = ["march", "camp", "ambush"][ev.keycode - KEY_1]
			if not a.is_empty() and a["side"] == me() and my_turn() and Deeds.set_mode(war, a, m):
				Snd.play("click")
				_done()
		KEY_SPACE:
			var k: String = war.army(picked)["at"] if picked >= 0 else town
			if k == "" or map.near():
				map.whole()
			else:
				map.show_town(k)
		KEY_R:
			_news = true
			picked = -1
			town = ""
			refresh()
		KEY_ESCAPE:
			picked = -1
			town = ""
			_news = false
			refresh()
		_: return
	get_viewport().set_input_as_handled()


## Спершу ті, що ще мають кроки; усі походили — просто по колу.
func _next_army() -> void:
	var l := war.armies(me())
	if l.any(func(a): return a["moves"] > 0):
		l = l.filter(func(a): return a["moves"] > 0 or a["id"] == picked)
	if l.is_empty():
		return
	var i := l.find_custom(func(a): return a["id"] == picked)
	picked = l[(i + 1) % l.size()]["id"]
	town = war.army(picked)["at"]
	_learn("pick")
	Snd.play("click")
	if map.near():
		map.show_town(town)
	refresh()


func _next_town() -> void:
	var l: Array = war.towns.keys().filter(func(k): return war.towns[k].has("hire") and war.owner(k) != 1 - me() and war.may_enter(k, me()))
	if l.is_empty():
		return
	town = l[(l.find(town) + 1) % l.size()]
	picked = -1
	Snd.play("click")
	if map.near():
		map.show_town(town)
	refresh()

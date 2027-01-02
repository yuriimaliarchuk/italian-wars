class_name CampaignView
extends Control
## Екран кампанії за взірцем Empire: Total War. Карта на весь екран (campaign_map.gd); унизу ліворуч радар, праворуч дата, скарбниця
## й кінець ходу, посередині — дошка вибраного з картками; ліворуч падають новини, вгорі ліворуч — радник. Деталі — campaign_ui.gd.
## Правил тут нема — лише campaign.gd.

signal fight                     # іти на поле бою
signal leave
signal onward(id: int)           # наступний розділ хроніки

const S := preload("res://scripts/ui/style.gd")
const Bridge := preload("res://scripts/campaign/campaign_battle.gd")
const Air := preload("res://scripts/campaign/campaign_sky.gd")
const THEME := preload("res://scenes/theme.tres")
const Look := preload("res://scripts/ui/skin.gd")
const Deeds := preload("res://scripts/campaign/campaign_deeds.gd")
const Envoys := preload("res://scripts/campaign/campaign_envoys.gd")
const Events := preload("res://scripts/campaign/campaign_events.gd")
const Bands := preload("res://scripts/campaign/campaign_bands.gd")
const States := preload("res://scripts/campaign/campaign_states.gd")
const Court := preload("res://scripts/campaign/campaign_court.gd")
const Feed := preload("res://scripts/campaign/campaign_feed.gd")
const Heroes := preload("res://scripts/campaign/campaign_heroes.gd")
const Tale := preload("res://scripts/campaign/campaign_tale.gd")
const Home := preload("res://scripts/campaign/campaign_home.gd")
const Staff := preload("res://scripts/campaign/campaign_staff.gd")
const Hunt := preload("res://scripts/campaign/campaign_hunt.gd")
const Frame := preload("res://scripts/ui/frame.gd")
const DIM := Color("#6a5236")
const SIDE_W := 384.0
const LOW := 176.0               # висота дощок унизу
const RADAR_W := 256.0
const DESK_W := 300.0
const Ui := preload("res://scripts/campaign/campaign_ui.gd")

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
var _chest: Label                # коли прийде двір і чи стане до того
var _hold: PanelContainer        # угорі: хто скільки вже тримає три міста
var _next: Button
var _duty: Button                # справи: скільки ще чекає
var _deck: PanelContainer        # дошка вибраного
var _row: HBoxContainer
var _tabs: HBoxContainer
var _tab := "army"
var _envoy := "land"             # розділ сторінки послів
var _chosen := -1                # загін, чию картку розгорнуто
var _info: PanelContainer
var _paper: PanelContainer       # аркуш ліворуч: новина, звіт, списки
var _page := ""                  # що на ньому: "" — сховано
var _open := {}                  # відкрита новина
var _events: Array = []
var _drops: Control
var _ask: PanelContainer
var _tip: PanelContainer
var _was := false                # чи був мій хід минулого кадру
const KEYS := "W A S D або стрілки — рухати карту, коліщатко — ближче й далі\nTab — наступна армія, що ще не ходила\nT — наступне місто з наймом\n1, 2, 3 — марш-кидок, табір, засідка\nПробіл — показати вибране, ще раз — усю карту\nM — об'ємна карта чи пласка\nR — звіт за ворожий хід, L — справи, армії й міста, G — мета, P — посли, C — скарбниця\nEnter — завершити хід\nEsc — зняти вибір або закрити вікно"


func _init(w: Campaign) -> void:
	war = w


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = THEME
	map = CampaignMap.new(war)
	map.pad = Vector4(0, 0, 0, LOW + 24.0)
	map.pressed.connect(func(k, send): if not _ask.visible: click(k, send))
	map.hovered.connect(_hover)
	add_child(map)
	# радар
	var rb := Ui.Board.new(false, 15)
	_pin(rb, 0.0, 1.0, Rect2(0, -LOW, RADAR_W, LOW))
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 7)
	rb.add_child(rh)
	var radar := Ui.Radar.new(map)
	radar.size_flags_vertical = SIZE_EXPAND_FILL
	radar.size_flags_horizontal = SIZE_EXPAND_FILL
	rh.add_child(radar)
	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rh.add_child(rv)
	rv.add_theme_constant_override("separation", 1)
	rv.add_child(Ui.Round.new("3D", "Об'ємна карта чи пласка (M)", func(): map.swap(), 34))
	rv.add_child(Ui.Round.new("plus", "Ближче", func(): map.zoom_at(_mid_screen(), 1.35), 34))
	rv.add_child(Ui.Round.new("all", "Уся карта (пробіл)", func(): map.whole(), 34))
	rv.add_child(Ui.Round.new("minus", "Далі", func(): map.zoom_at(_mid_screen(), 1.0 / 1.35), 34))
	# скарбниця, дата, кінець ходу
	var db := Ui.Board.new(false, 16)
	_pin(db, 1.0, 1.0, Rect2(-DESK_W, -LOW, DESK_W, LOW))
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 8)
	db.add_child(dh)
	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 3)
	dh.add_child(dv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	dv.add_child(top)
	var crest := Control.new()
	crest.custom_minimum_size = Vector2(42, 34)
	crest.draw.connect(func(): CampaignMap.flag(crest, Rect2(2, 5, 38, 25), war.d["sides"][me()]["flag"]))
	top.add_child(crest)
	_date = _text(top, "", 15, Ui.CREAM)
	_date.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_date.size_flags_horizontal = SIZE_EXPAND_FILL
	_date.add_theme_constant_override("line_spacing", -3)
	var purse := HBoxContainer.new()
	purse.mouse_filter = MOUSE_FILTER_PASS
	dv.add_child(purse)
	_coin(purse, 10.0)
	_gold = _text(purse, "", 23, Ui.CREAM)
	_flow = _text(purse, "", 14, Ui.SOFT)
	_flow.size_flags_vertical = SIZE_SHRINK_CENTER
	_chest = _text(dv, "", 13, Ui.SOFT)
	for l in [_gold, _flow, _chest]:
		l.mouse_filter = MOUSE_FILTER_STOP
		l.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		l.gui_input.connect(func(ev): if Look.left(ev): Snd.play("click"); _turn_page("court"))
	var btn := HBoxContainer.new()
	btn.size_flags_vertical = SIZE_EXPAND | SIZE_SHRINK_END
	btn.add_theme_constant_override("separation", 1)
	dv.add_child(btn)
	btn.add_child(Ui.Round.new("goal", "Мета війни (G)", _show_goal, 36))
	_duty = Ui.Round.new("lists", "Справи, армії й міста (L)" if Home.on(war) else "Армії й міста (L)", _turn_page.bind("lists"), 36)
	btn.add_child(_duty)
	btn.add_child(Ui.Round.new("move", "Звіт за ворожий хід (R)", _turn_page.bind("news"), 36))
	btn.add_child(Ui.Round.new("envoy", "Посли й кондотьєри (P)", _turn_page.bind("envoys"), 36))
	_next = Ui.Medal.new(_end, 114.0)
	dh.add_child(_next)
	# дошка вибраного
	_deck = Ui.Board.new(false, 17)
	_deck.anchor_right = 1.0
	_deck.anchor_top = 1.0
	_deck.anchor_bottom = 1.0
	_deck.offset_left = RADAR_W - 6.0
	_deck.offset_right = -DESK_W + 6.0
	_deck.offset_top = -LOW
	add_child(_deck)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 7)
	_deck.add_child(_row)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 2)
	_pin(_tabs, 0.0, 1.0, Rect2(RADAR_W + 14.0, -LOW - 27.0, 400, 30))
	# угорі праворуч — меню й довідка
	var corner := HBoxContainer.new()
	_pin(corner, 1.0, 0.0, Rect2(-104, 8, 96, 46))
	corner.add_child(Ui.Round.new("help", "Клавіші й підказки", _show_help, 44))
	corner.add_child(Ui.Round.new("menu", "До меню. Війну збережено", func(): leave.emit(), 44))
	_hold = PanelContainer.new()
	add_child(_hold)
	_drops = Control.new()
	_drops.mouse_filter = MOUSE_FILTER_IGNORE
	_pin(_drops, 0.0, 0.0, Rect2(10, 96, 56, 500))
	_paper = Ui.Board.new(true, 24)
	_paper.hide()
	add_child(_paper)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_paper.add_child(sc)
	_side = VBoxContainer.new()
	_side.size_flags_horizontal = SIZE_EXPAND_FILL
	_side.add_theme_constant_override("separation", 5)
	sc.add_child(_side)
	_info = Ui.Board.new(true, 24)
	_info.hide()
	add_child(_info)
	_tip = PanelContainer.new()
	_tip.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_tip.hide()
	add_child(_tip)
	var shade := ColorRect.new()            # поки відкрито вікно, решта тьмяніє й мовчить
	shade.color = Color(0.10, 0.06, 0.03, 0.45)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.hide()
	add_child(shade)
	_ask = Ui.Board.new(true, 26)
	_ask.hide()
	_ask.resized.connect(_mid_ask)          # рядки переносяться не одразу: вікно росте — лишається посередині
	_ask.visibility_changed.connect(func():
		shade.visible = _ask.visible
		map.frozen = _ask.visible
		if _ask.visible: _tip.hide())
	add_child(_ask)
	resized.connect(_settle)
	if war.s["turn"] > 0 and my_turn():
		_gather()
	refresh()


## Приколоти до рогу екрана.
func _pin(c: Control, ax: float, ay: float, r: Rect2) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.end.x
	c.offset_bottom = r.end.y
	add_child(c)


func _mid_screen() -> Vector2:
	return Vector2(size.x / 2.0, (size.y - LOW) / 2.0)


func _show_help() -> void:
	_dialog("Клавіші", KEYS, [["Зрозуміло", func(): _shut()], ["Показувати підказки спочатку", func(): war.s["quiet"] = false; war.s["tips"] = []; _shut(); _done()]])


func _show_goal() -> void:
	var g: Dictionary = war.d["goal"]
	var l: Array = war.needs(me()).map(func(k): return "%s — %s" % [war.title(k), "наше" if war.owner(k) == me() else ("вороже" if war.owner(k) >= 0 else "нічиє")])
	for side in 2:
		if war.s["hold"][side] > 0:
			l.append("%s тримає всі три вже %d із %d ходів." % [war.d["sides"][side]["name"], war.s["hold"][side], g["hold"]])
	var e := Tale.now(war, me())
	if not e.is_empty():
		l.append("\nЗавдання «%s», ходів лишилось: %d\n%s" % [e["title"], int(war.s["tale"][me()]["till"]) - int(war.s["turn"]), Tale.told(war, me())])
	if war.s.has("need") and not war.s["need"][me()].is_empty(): l.append("\nСвоє ти взяв іще минулої війни, тож тепер треба всі п'ять міст.")
	_dialog("Мета війни", "\n".join(l) + "\n\n" + g.get("text", "Тримай ці три міста %d ходів поспіль, починаючи з весни 1522-го, і щоб у герцогстві не було ворожого війська. Ніхто не зміг до січня 1526-го — перемагає той, у кого з них більше.").replace(g.get("said", "\n"), war.said(me())).replace("{last}", g.get("last", ["", ""])[me()]) % int(g["hold"]), [["Далі", func(): _shut()]], [], "town")


func _shut() -> void:
	_ask.hide()
	_hint()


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


## Кнопка рішення: темне дерево, латунний обідок.
func _plank(to: Node, t: String, do: Callable, tip := "", off := false) -> Button:
	var b := _button(to, t, do, tip, off)
	b.theme = Ui.DARK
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


func _hover(k: String) -> void:
	map.tooltip_text = ""
	if k == "":
		return
	var l: Array = [war.title(k)]
	if war.place(k)["gold"] > 0: l.append("Дохід %d, мури %d" % [war.towns[k]["gold"], war.walls(k)])
	if war.towns.has(k) and not war.sees_town(me(), k): l.append("Що там тепер — невідомо")
	for a in war.at(k).filter(func(x): return war.sees(me(), x)):
		l.append("%s: загонів %d, сила %d%s" % [war.called(a), a["squads"].size(), roundi(war.power(a)), ", за мурами" if a["shut"] else ""])
	if _way.has(k):
		l.append("Своїх там забагато, стати ніде" if _way[k].has("full") else "Кроків: %d із %d" % [_way[k]["cost"], war.army(picked)["moves"]])
	if States.of(war, k) != "":
		l.append("%s: %s" % [States.find(war, States.of(war, k))["name"], {me(): "союзник, військо тут як удома", 1 - me(): "союзник ворога, військо тут тане", -1: "нейтральна, стояти тут — псувати довіру"}[States.friend(war, k)]])
	l.append(Air.told(war, k))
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
	_duty.count = Home.idle(war, me()).size() + Staff.idle(war, me()).size() if my_turn() else 0
	_duty.queue_redraw()
	_way = war.reach(a) if picked >= 0 and a["side"] == me() and my_turn() else {}
	var got: int = war.income(me()) + Feed.total(war, me())
	var pay := war.pay_of(me())
	var short: bool = war.s["gold"][me()] + got < pay
	_date.text = war.date() if war.s["side"] == me() or war.s["over"] != -2 else "Ходить %s" % war.d["sides"][war.s["side"]]["name"]
	_gold.text = str(war.s["gold"][me()])
	_gold.add_theme_color_override("font_color", Color("#ff9c80") if short else Ui.CREAM)
	_flow.text = "+%d  −%d" % [got, pay]
	_flow.tooltip_text = "Прийде за хід (двір — окремо, раз на пів року)\n" + "\n".join((war.income_parts(me()) + (war.armies(me()).map(func(x): return ["Контрибуція, " + war.called(x), Feed.gain(war, x)]) if Feed.on(war) else [])).map(func(q): return "   %s: %d" % q)) + "\n\nПлатня за хід\n" + "\n".join(war.armies(me()).map(func(x): return "   %s: %d" % [war.called(x), _pay_of(x)]))
	_gold.tooltip_text = ("Наступного ходу на всіх не стане!\n\n" if short else "") + _flow.tooltip_text
	var enough := Court.lasts(war, me()) > Court.left(war, me())
	_chest.text = "Двір за %d · %s" % [Court.left(war, me()) + 1, "стане" if enough else "стане на %d" % Court.lasts(war, me())]
	_chest.tooltip_text = "Наступна каса від двору — за стільки ходів. %s\nКлацни — скарбниця (C)" % ("Нинішніх грошей доти вистачить." if enough else "Нинішніх грошей доти не вистачить!")
	_chest.add_theme_color_override("font_color", Ui.SOFT if enough else Color("#ff9c80"))
	_next.disabled = not my_turn()
	_next.tooltip_text = "Завершити хід (Enter)" if my_turn() else "Ходить ворог"
	_show_hold()
	_show_deck(war.army(picked))
	_show_page()
	_show_drops()
	map.picked = picked
	map.way = _way
	map.refresh()
	_offer()
	_hint()


func _pay_of(a: Dictionary) -> int:
	return a["squads"].reduce(func(n, q): return n + war.wage(q), 0)


static func _clear(c: Node) -> void:
	for x in c.get_children():
		c.remove_child(x)
		x.queue_free()


## Стрічка вгорі посередині: лічба до перемоги. Поки ніхто не тримає — її нема.
func _show_hold() -> void:
	_clear(_hold)
	_hold.hide()
	for side in 2:
		if war.s["hold"][side] > 0:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			_hold.add_child(h)
			var c := Control.new()
			c.custom_minimum_size = Vector2(36, 24)
			c.draw.connect(func(): CampaignMap.flag(c, Rect2(1, 2, 32, 20), war.d["sides"][side]["flag"]))
			h.add_child(c)
			_text(h, "%s тримає %s" % [war.d["sides"][side]["name"], war.said(side)], 15)
			var n: int = war.s["hold"][side]
			var all := int(war.d["goal"]["hold"])
			var dots := Control.new()
			dots.custom_minimum_size = Vector2(all * 13, 24)
			dots.draw.connect(func():
				for i in all:
					dots.draw_circle(Vector2(7 + i * 13, 12), 5.0, S.INK, true, -1.0, true)
					dots.draw_circle(Vector2(7 + i * 13, 12), 3.8, (S.GREEN if side == me() else S.RED) if i < n else S.PAPER_D, true, -1.0, true))
			h.add_child(dots)
			_hold.show()
	if _hold.visible:
		_hold.reset_size()
		_hold.position = Vector2((size.x - _hold.get_combined_minimum_size().x) / 2.0, 10)


# ---------- Дошка вибраного ----------

func _show_deck(a: Dictionary) -> void:
	_clear(_row)
	_clear(_tabs)
	_info.hide()
	var army := picked >= 0
	var k: String = a["at"] if army else town
	_deck.visible = army or k != ""
	_tabs.visible = _deck.visible
	if not _deck.visible:
		return
	if not army:
		_tab = "town"
	elif a["side"] != me():
		_tab = "army"
	for q in [["army", war.called(a) if army else ""], ["town", war.title(k)]]:
		if q[1] == "" or q[0] == "town" and (army and a["side"] != me() or not war.towns.has(k)):
			continue
		var b := _button(_tabs, q[1], func(): _tab = q[0]; _chosen = -1; refresh())
		b.custom_minimum_size = Vector2(120, 30)
		b.add_theme_font_size_override("font_size", 14)
		for st in ["normal", "hover", "pressed"]:
			var f := StyleBoxFlat.new()
			f.bg_color = S.PAPER if _tab == q[0] else (Color("#6b452b") if st == "hover" else Color("#4a2e1d"))
			f.border_color = S.GOLD
			f.set_border_width_all(2)
			f.border_width_bottom = 0
			f.corner_radius_top_left = 6
			f.corner_radius_top_right = 6
			f.content_margin_left = 14
			f.content_margin_right = 14
			b.add_theme_stylebox_override(st, f)
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, S.INK if _tab == q[0] else Ui.CREAM)
	if Feed.on(war): _plate(a, k)
	if _tab == "army" or not war.towns.has(k):
		_show_army(a)
	else:
		_show_town(k)


## Табличка над дошкою: що дає край і надовго його стане.
func _plate(a: Dictionary, k: String) -> void:
	var land := Feed.land(war, k)
	var mine: bool = not a.is_empty() and a["side"] == me()
	if land == "" and not mine:
		return
	var v := Feed.store(war, land)
	var t := "Край порожній: армія голодує"
	if land != "": t = "Край %s, %d%%" % [Feed.word(war, land), roundi(v * 100.0)]
	if mine and land != "":
		var n := Feed.lasts(war, a)
		t += ": %+d за хід" % Feed.gain(war, a) + (", ходів іще %d" % n if n > 0 else ", час іти далі")
	if mine and Feed.winter(war): t += ". Зимові квартири" if Feed.quarters(war, me(), a["at"]) else ". Зимує просто неба"
	var p := PanelContainer.new()
	var f := StyleBoxFlat.new()
	f.bg_color = Color("#3b2717")
	f.border_color = S.GOLD.darkened(0.15)
	f.set_border_width_all(1)
	f.border_width_bottom = 0
	f.content_margin_left = 12
	f.content_margin_right = 12
	p.add_theme_stylebox_override("panel", f)
	p.size_flags_vertical = SIZE_SHRINK_END
	p.mouse_filter = MOUSE_FILTER_STOP
	p.tooltip_text = "Армія живе з землі: що ситіший і багатший край, то більше грошей за хід.\nЩо більше загонів, то швидше він порожніє. З весни до осені земля росте сама.\nУ спустошеному краї люди голодують; узимку в полі ще й мерзнуть — шукай місто."
	_tabs.add_child(p)
	_text(p, t, 14, Color("#ff9c80") if v < Feed.num(war, "lean") or land == "" else (Color("#ecd08a") if v < 0.45 else Color("#c9dca0")))


## Портрет ліворуч, картки загонів, накази праворуч.
func _show_army(a: Dictionary) -> void:
	var mine: bool = a["side"] == me()
	var n: int = a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 96
	v.add_theme_constant_override("separation", 1)
	_row.add_child(v)
	var face := _portrait(v, "general" if a["lead"] != "" else "pike", a["side"], 78.0)
	face.tooltip_text = "%s\n%s%s" % [war.called(a), war.title(a["at"]), ", за мурами" if a["shut"] else (", окопалась" if a["still"] > 0 else "")]
	if Heroes.told(war, a["lead"]) != "": face.tooltip_text += "\n\n" + _wrap(Heroes.told(war, a["lead"]))
	var sum := _text(v, "%d вояків\nсила %d" % [n, roundi(war.power(a))], 13, Ui.CREAM)
	sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sum.add_theme_constant_override("line_spacing", -3)
	sum.mouse_filter = MOUSE_FILTER_STOP
	sum.tooltip_text = "Сила\n" + "\n".join(war.power_parts(a).map(func(q): return "%s: %+.1f" % q))
	if mine and int(a.get("cut", 0)) > 0:
		var no := _text(v, "відрізані", 13, Color("#ff9c80"))
		no.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		no.mouse_filter = MOUSE_FILTER_STOP
		no.tooltip_text = "Ворог перетяв шлях до наших міст. %s" % ("Платня не доходить." if war.cut(a) else "Ще хід — і платні не буде.")
	if mine:                                # кроки — черевиками, як рухи в настільній грі
		var st := Control.new()
		st.custom_minimum_size = Vector2(0, 14)
		st.mouse_filter = MOUSE_FILTER_STOP
		st.tooltip_text = "Кроків лишилось: %d" % a["moves"]
		var all := maxi(int(war.d["points"]), a["moves"])
		st.draw.connect(func():
			if all > 8:                         # кроків багато — смужкою
				var bar := Rect2(8, 4, st.size.x - 16, 8)
				st.draw_rect(bar.grow(1.5), S.INK)
				st.draw_rect(bar, Color("#5a4632"))
				st.draw_rect(Rect2(bar.position, Vector2(bar.size.x * a["moves"] / all, 8)), S.GOLD.lightened(0.2))
				return
			for i in all:
				var c := Vector2(st.size.x / 2.0 + (i - (all - 1) / 2.0) * 15.0, 8)
				st.draw_circle(c, 5.5, S.INK, true, -1.0, true)
				st.draw_circle(c, 4.2, S.GOLD.lightened(0.2) if i < a["moves"] else Color("#5a4632"), true, -1.0, true))
		v.add_child(st)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_child(mid)
	var h := HBoxContainer.new()
	# вісім загонів тісняться: картки заходять одна на одну, під мишею — виходить уперед
	var slots: int = a["squads"].size()
	var room := size.x - RADAR_W - DESK_W + 12.0 - 34.0 - 96.0 - (144.0 if mine else 0.0) - 15.0
	h.add_theme_constant_override("separation", mini(5, floori((room - slots * 76.0) / maxi(1, slots - 1))))
	mid.add_child(h)
	for q in a["squads"]:
		var c := _card(q, a["side"], mine)
		c.on = q["id"] == _chosen
		c.mouse_entered.connect(func(): c.z_index = 1)
		c.mouse_exited.connect(func(): c.z_index = 0)
		c.pressed.connect(func(): _chosen = -1 if _chosen == q["id"] else int(q["id"]); refresh())
		h.add_child(c)
		if c.on:
			_show_info(a, q, mine, c)
	if mine:
		_orders(a)


func _card(q: Dictionary, side: int, mine: bool) -> Button:
	var t := war.troop(q)
	var c := Ui.Card.new(t["type"], Color(war.d["sides"][side]["color"]).lightened(0.12))
	c.word = t.get("short", t["name"])
	c.share = float(q["part"])
	c.men = str(Bridge.men(war, q))
	c.stripes = int(q["xp"])
	if mine:
		c.coin = war.wage(q)
		c.owed = q["owed"]
		c.ask = q["ask"]
	c.tooltip_text = "%s\n%d із %d вояків%s" % [q["name"], Bridge.men(war, q), Bridge.men(war, q, 1.0), "\n" + ("Вимагають: платня, бій або додому" if q["ask"] else "Борг %d" % war.debt(q)) if mine and q["owed"] > 0 else ""]
	return c


## Портрет в овалі; під ним — вдача стрічками.
func _portrait(to: Node, who: String, side: int, wide: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(wide, wide)
	c.size_flags_horizontal = SIZE_SHRINK_CENTER
	c.mouse_filter = MOUSE_FILTER_STOP
	c.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.draw.connect(func():
		var col := Color(war.d["sides"][side]["color"])
		c.draw_texture_rect_region(Ui.ROUND, Rect2(0, 0, wide, wide), Rect2(0, 0, 128, 128))
		c.draw_circle(Vector2(wide, wide) / 2.0, wide * 0.345, col.lightened(0.1), true, -1.0, true)
		c.draw_circle(Vector2(wide / 2.0, wide * 0.42), wide * 0.25, Color(1, 1, 1, 0.14), true, -1.0, true)
		var f := Look.figure(Look.tex("cards/" + who))
		if not f.is_empty():
			var t: Texture2D = f["tex"]
			var s := t.get_height() * 0.62         # по груди: лице має бути видно
			var hh := wide * 0.60
			c.draw_texture_rect_region(t, Rect2((wide - hh) / 2.0, wide * 0.19, hh, hh), Rect2(t.get_width() * f["c"].x - s / 2.0, 0, s, s)))
	to.add_child(c)
	return c


## Розгорнута картка загону: стає над своєю карткою.
func _show_info(a: Dictionary, q: Dictionary, mine: bool, card: Control) -> void:
	_clear(_info)
	var t := war.troop(q)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_info.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_text(head, q["name"], 18).size_flags_horizontal = SIZE_EXPAND_FILL
	_text(head, "★".repeat(int(q["xp"])), 16, S.GOLD.darkened(0.2))
	_bar(v, float(q["part"]))
	_para(v, "%s. Вояків %d із %d, сила %.1f, платня %d за хід." % [t["name"], Bridge.men(war, q), Bridge.men(war, q, 1.0), war.sum([q]), war.wage(q)]).custom_minimum_size.x = 330
	_para(v, Bridge.about(t["type"]), 13, DIM).custom_minimum_size.x = 330
	_para(v, war.temper(q)["text"], 13, DIM).custom_minimum_size.x = 330
	if q.has("band"):
		var left := int(Bands.state(war, q["band"])["till"]) - int(war.s["turn"])
		_para(v, "Ватага капітана: %s.%s" % [Bands.find(war, q["band"])["name"], " Контракту лишилось ходів: %d." % left if mine else ""], 13, DIM).custom_minimum_size.x = 330
	if mine and q["owed"] > 0:
		_text(v, "Платня, бій або додому!" if q["ask"] else "Борг за %d %s: %d" % [q["owed"], "хід" if q["owed"] == 1 else "ходи", war.debt(q)], 15, S.RED)
	if mine and my_turn():
		var h := HBoxContainer.new()
		v.add_child(h)
		if q["owed"] > 0:
			_plank(h, "Сплатити %d" % war.debt(q), func(): war.settle(me(), q); _done(), "Обоз сюди не дійде: шлях до своїх перетято" if war.cut(a) else "", war.s["gold"][me()] < war.debt(q) or war.cut(a)).size_flags_horizontal = SIZE_EXPAND_FILL
		if a["squads"].size() > 1:
			_plank(h, "Розпустити", func(): _sure("Розпустити загін «%s»? Назад не вернеться." % q["name"], func(): war.dismiss(a, q); _chosen = -1; _done()), "Менше платні. Борг пропадає разом із ним.").size_flags_horizontal = SIZE_EXPAND_FILL
	_info.show()
	await get_tree().process_frame
	if not is_instance_valid(card) or not _info.visible:
		return
	_info.reset_size()
	_info.position = Vector2(clampf(card.global_position.x + card.size.x / 2.0 - _info.size.x / 2.0, 8.0, size.x - _info.size.x - 8.0), size.y - LOW - _info.size.y - 30.0)


# ---------- Новини й аркуш ----------

## Початок ходу: усе, що сталось, — окремими значками, як в Empire.
func _gather() -> void:
	_events = []
	for q in war.s["log"].filter(func(x): return x["n"] > war.s["mark"] and x["side"] in [-1, me()]):
		var kind: String = q["kind"] if q["kind"] != "" else "lists"
		var same := _events.filter(func(e): return e["kind"] == kind and (kind == "lists" or e["lines"][0][1] == q["at"]))
		if not same.is_empty():                # один бій — один значок: хто переміг, хто втік, кого втрачено
			same[0]["lines"].append([q["text"], q["at"], -1])
			continue
		_events.append({"kind": kind, "title": {"fire": "Пожежа", "fall": "Місто здалося", "fight": "Битва", "pay": "Платня", "gold": "Скарбниця", "envoy": "Посольство", "event": "Подія", "move": "Рух"}.get(q["kind"], "Звістка"), "lines": [[q["text"], q["at"], -1]]})
	var last := {}
	for q in war.s["moves"]:
		last[q["who"]] = q["at"]
	if not last.is_empty():
		_events.append({"kind": "move", "title": "Помічено рух", "lines": last.keys().map(func(w): return ["%s — %s" % [w, war.title(last[w])], last[w], -1])})
	var ring: Array = war.towns.keys().filter(func(k): return war.s["towns"][k]["siege"] > 0 and war.owner(k) == me())
	if not ring.is_empty():
		_events.append({"kind": "siege", "title": "Наші міста в облозі", "lines": ring.map(func(k): return ["%s: %d із %d" % [war.title(k), war.s["towns"][k]["siege"], war.walls(k)], k, -1])})
	var owe: Array = []
	for a in war.armies(me()):
		for q in a["squads"]:
			if q["owed"] > 0: owe.append(["%s чекають %d (%s)" % [q["name"], war.debt(q), war.called(a)], a["at"], a["id"]])
	if not owe.is_empty():
		_events.append({"kind": "pay", "title": "Кому ми винні", "lines": owe})
	var rank := ["event", "envoy", "fall", "fight", "fire", "pay", "siege", "gold", "move", "lists"]
	_events.sort_custom(func(x, y): return rank.find(x["kind"]) < rank.find(y["kind"]))


## Значки новин ліворуч: наведи — назва, ліва кнопка — прочитати, права — прибрати.
func _show_drops() -> void:
	_clear(_drops)
	var room := maxi(1, int((size.y - LOW - 110.0) / 54.0))
	for i in mini(_events.size(), room):
		var e: Dictionary = _events[i]
		var b := Ui.Round.new(e["kind"], "%s\nПрава кнопка — прибрати" % e["title"], func(): _read(e), 50)
		b.count = e["lines"].size()
		b.lit = _page == "event" and _open == e
		b.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and not ev.ctrl_pressed: _drop(e))
		b.position = Vector2(0, i * 54)
		_drops.add_child(b)
		if not e.get("shown", false):          # падає згори
			e["shown"] = true
			b.position.y = -160.0
			b.create_tween().tween_property(b, "position:y", float(i * 54), 0.45 + i * 0.07).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _read(e: Dictionary) -> void:
	_learn("news")
	if _page == "event" and _open == e:
		_page = ""
		_drop(e)
		return
	_page = "event"
	_open = e
	if e["lines"][0][1] != "":
		map.show_town(e["lines"][0][1])
	refresh()


func _drop(e: Dictionary) -> void:
	_events.erase(e)
	if _open == e:
		_page = ""
	refresh()


func _turn_page(what: String) -> void:
	_page = "" if _page == what else what
	refresh()


func _show_page() -> void:
	_clear(_side)
	_paper.visible = _page != ""
	match _page:
		"event":
			_title(_open["title"])
			_picture([_open["kind"]])
			for q in _open["lines"]:
				_line(q[0], q[1], S.INK, q[2])
			_plank(_side, "Прочитано", func(): _drop(_open))
		"news": _show_news()
		"lists": _show_lists()
		"envoys": _show_envoys()
		"court": _show_court()
	if _page in ["news", "lists", "envoys", "court"]:
		_plank(_side, "Закрити", func(): _turn_page(_page))
	_settle()


## Аркуш заввишки з написане, та не вище за вільне місце.
func _settle() -> void:
	if not _paper.visible:
		return
	await get_tree().process_frame
	var tall := minf(_side.get_combined_minimum_size().y + 50.0, size.y - LOW - 128.0)
	_paper.position = Vector2(74, 96)
	_paper.size = Vector2(SIDE_W, tall)


func _picture(kinds: Array) -> void:
	for k in ["fire", "fall", "fight", "pay"]:       # найгучніше
		if k in kinds:
			var pic := TextureRect.new()
			pic.texture = Ui.scene({"fall": "town"}.get(k, k))
			pic.custom_minimum_size = Vector2(0, 122)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			pic.draw.connect(func(): pic.draw_rect(Rect2(Vector2.ONE, pic.size - Vector2(2, 2)), S.INK, false, 2.0))
			_side.add_child(pic)
			return


## Усі наші армії й міста одним списком.
func _show_lists() -> void:
	if Home.on(war):
		_show_duties()
		_text(_side, "Армії", 17)
	else: _title("Армії")
	for a in war.armies(me()):
		_line("%s — %s. Сила %d, платня %d, кроків %d" % [war.called(a), war.title(a["at"]), roundi(war.power(a)), _pay_of(a), a["moves"]], a["at"], S.RED if a["squads"].any(func(q): return q["owed"] > 0) else S.INK, a["id"])
	_text(_side, "Міста", 17)
	for k in war.towns:
		if war.owner(k) == me() and not war.small(k):
			var t: Dictionary = war.s["towns"][k]
			_line("%s. Дохід %d, мури %d%s" % [war.title(k), int(war.towns[k]["gold"]), war.walls(k), ", в облозі" if t["siege"] > 0 else (", пограбоване" if t["looted"] > 0 else _built(k))], k, S.RED if t["siege"] > 0 else S.INK, -2)


## Що ще можна зробити цього ходу: люди без доручень, ради без діла, чутки про ворога.
func _show_duties() -> void:
	_title("Справи")
	for r in Staff.ROLES:
		var busy: bool = Staff.who(war, me(), r)["job"] != ""
		var h := HBoxContainer.new()
		_side.add_child(h)
		var t := _para(h, "%s, %s: %s" % [Staff.called(war, me(), r), war.home["roles"][r].to_lower(), Staff.told(war, me(), r)], 14, S.INK if busy else S.RED)
		t.custom_minimum_size.x = SIDE_W - 172
		t.size_flags_horizontal = SIZE_EXPAND_FILL
		_plank(h, "Змінити" if busy else "Доручити", _errand.bind(r), "", not my_turn() or int(Staff.who(war, me(), r)["away"]) >= int(war.s["turn"])).size_flags_vertical = SIZE_SHRINK_CENTER
	if int(war.s["loan"][me()]) > 0:
		_para(_side, "Банкірам вернути %d. Ходів лишилось: %d." % [int(Home.num(war, "loan_back")), int(war.s["loan"][me()]) - int(war.s["turn"])], 14, S.RED)
	var idle := Home.idle(war, me())
	if not idle.is_empty():
		_text(_side, "Ради без діла", 17)
		for k in idle: _plank(_side, "%s: почати будову" % war.title(k), _council.bind(k), "", not my_turn())
	var busy_towns: Array = war.towns.keys().filter(func(k): return war.owner(k) == me() and not Home.work(war, k).is_empty())
	for k in busy_towns: _line("%s: %s, ще %d" % [war.title(k), Home.find(war, Home.work(war, k)[0])["name"].to_lower(), int(Home.work(war, k)[1])], k)
	var heard := Hunt.heard(war, me())
	if not heard.is_empty():
		_text(_side, "Чутки про ворога", 17)
		for q in heard: _line("%s: %s" % [war.called(q[0]), Hunt.words(war, q[1])], q[1]["at"])


func _built(k: String) -> String:
	var l: Array = war.s["towns"][k].get("built", [])
	return "" if l.is_empty() or not Home.on(war) else ", є " + ", ".join(l.map(func(id): return Home.find(war, id)["name"].to_lower()))


## Рада міста: що почати.
func _council(k: String) -> void:
	var rows: Array = war.home["works"].map(func(q):
		var no := Home.why_not(war, me(), k, q["id"])
		return ["%s: %d, ходів %d" % [q["name"], int(q["cost"]), int(q["turns"])], func(): Home.build(war, me(), k, q["id"]); _ask.hide(); _done(), q["gist"] + ("" if no == "" else ". " + no), no != "", q["icon"]])
	_dialog("Рада міста %s" % war.title(k), "У скарбниці %d, платня за хід %d. Збудоване лишається місту, хоч би хто його взяв." % [war.s["gold"][me()], war.pay_of(me())], rows + [["Не зараз", func(): _shut()]])


## Табір питає, чим зайнятись; решта режимів — одразу.
func _mode(a: Dictionary, m: String) -> void:
	if m != "camp" or not Home.on(war):
		Deeds.set_mode(war, a, m)
		_done()
		return
	_dialog("Табір: %s" % war.called(a), "Армія цього ходу далі не піде. Чим зайнятись?", war.home["camp"].map(func(q): return [q["name"], func(): Home.set_task(war, a, q["id"]); _ask.hide(); _done(), q["gist"], false, q["icon"]]) + [["Передумати", func(): _shut()]])


## Дати доручення: спершу яке, тоді де.
func _errand(r: String) -> void:
	var rows: Array = war.home["jobs"][r].map(func(q):
		var no := Staff.why_not(war, me(), r, q["id"])
		return [q["name"], func(): _errand_at(r, q), q["gist"] + ("" if no == "" else ". " + no), no != ""])
	if Staff.who(war, me(), r)["job"] != "": rows.append(["Відкликати", func(): Staff.recall(war, me(), r); _ask.hide(); _done()])
	_dialog("%s, %s" % [Staff.called(war, me(), r), war.home["roles"][r].to_lower()], "Зараз: %s." % Staff.told(war, me(), r), rows + [["Хай поки так", func(): _shut()]])


func _errand_at(r: String, q: Dictionary, from := 0) -> void:
	var go := func(at: String) -> void:
		Staff.send(war, me(), r, q["id"], at)
		_ask.hide()
		_done()
	if q["pick"] == "":
		go.call("")
		return
	var l := Staff.places(war, me(), q["pick"])
	if war.towns.has(l[0][0]) and not war.armies(me()).is_empty():      # ближчі до армій — перші
		var near := func(k: String) -> float: return war.armies(me()).reduce(func(n, a): return minf(n, war.Field.far(war, a["at"], k)), INF)
		l.sort_custom(func(x, y): return near.call(x[0]) < near.call(y[0]))
	var rows: Array = l.slice(from, from + 7).map(func(p): return [p[1], func(): go.call(p[0])])
	if l.size() > 7: rows.append(["Інші", func(): _errand_at(r, q, from + 7 if from + 7 < l.size() else 0)])
	_dialog(q["name"], q["gist"] + ".", rows + [["Назад", func(): _errand(r)]])


## Скарбниця: на скільки стане грошей, що про нас думає двір і що він присудив би сьогодні.
func _show_court() -> void:
	var t := Court.state(war, me())
	var lose: int = war.pay_of(me()) - war.income(me()) - Feed.total(war, me())
	_title("Скарбниця: %d" % war.s["gold"][me()])
	_para(_side, "За хід: міста й союзники %d%s, платня %d. %s" % [war.income(me()), ", контрибуції %d" % Feed.total(war, me()) if Feed.on(war) else "", war.pay_of(me()), "Скриня не меншає." if lose <= 0 else "Скриня меншає на %d: стане на ходів %d." % [lose, Court.lasts(war, me())]], 14, S.RED if Court.lasts(war, me()) <= Court.left(war, me()) else S.INK)
	_text(_side, "Довіра двору: %d" % t["trust"], 17)
	_bar(_side, t["trust"] / 100.0)
	_para(_side, "Наступна каса прийде за ходів: %d. За нинішньої довіри — %d." % [Court.left(war, me()) + 1, Court.grant(war, me())], 13, DIM)
	if not t["pledge"].is_empty():
		_para(_side, "Ми обіцяли %s. Лишилось ходів: %d." % [Court.pledged(war, me()), int(t["pledge"]["till"]) - int(war.s["turn"])], 14, S.RED)
	for side in [me(), 1 - me()]:            # доктрини: свої й ворожі
		var l: Array = war.Lore.known(war, side)
		if not l.is_empty():
			_text(_side, "Наші доктрини" if side == me() else "Доктрини ворога", 16)
			for id in l: _para(_side, "%s. %s" % [war.Lore.find(id)["name"], war.Lore.gist(war.Lore.find(id))], 13, DIM)
	_text(_side, "Як двір судив би сьогодні", 16)
	for q in Court.verdict(war, me()):
		_judged(_side, q)
	var no := Court.why_not_beg(war, me())
	_plank(_side, "Просити ще: +%d, довіра %d" % [Court.bonus(war, me(), "beg"), int(Court.num(war, "begged"))], func(): Court.beg(war, me()); _done(), no if no != "" else "Раз на пів року", no != "" or not my_turn())


## Рядок суду: за що і скільки.
func _judged(to: Node, q: Array) -> void:
	var h := HBoxContainer.new()
	to.add_child(h)
	_text(h, q[0], 14).size_flags_horizontal = SIZE_EXPAND_FILL
	_text(h, "%+d" % int(q[1]), 14, S.GREEN.darkened(0.2) if int(q[1]) > 0 else S.RED)


## Землі, що дають найманців: як вони до кого ставляться, скільки в них людей і де наш посол.
func _show_envoys() -> void:
	_title("Посли")
	var tabs := HBoxContainer.new()
	_side.add_child(tabs)
	for q in [["land", "Полки"], ["band", "Капітани"], ["state", "Держави"]]:
		var b := _plank(tabs, q[1], func(): _envoy = q[0]; refresh(), "", _envoy == q[0])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	match _envoy:
		"land": _show_lands()
		"band": _show_bands()
		"state": _show_states()


## Дві смужки: як ставляться до Франції й до Імперії.
func _moods(mood: Array, sides: Array) -> void:
	for side in sides:
		var h := HBoxContainer.new()
		_side.add_child(h)
		var w := _text(h, war.d["sides"][side]["name"], 14)
		w.custom_minimum_size.x = 80
		var b := VBoxContainer.new()
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		h.add_child(b)
		_bar(b, mood[side] / 100.0)
		_text(h, str(mood[side]), 14)


## Держави осторонь: з ким вони, що дають і чого не люблять.
func _show_states() -> void:
	for q in States.list(war):
		var id: String = q["id"]
		var t := States.state(war, id)
		_text(_side, "%s — %s" % [q["name"], "наш союзник" if t["with"] == me() else ("союзник ворога" if t["with"] >= 0 else "осторонь")], 17, S.GREEN.darkened(0.2) if t["with"] == me() else (S.RED if t["with"] >= 0 else S.INK))
		_moods(t["mood"], [0, 1])
		_para(_side, q["gives"], 13, DIM)
		if t["bid"][me()].is_empty():
			_plank(_side, "Послати посла", _pact.bind(id), "", not my_turn())
		else:
			_plank(_side, "Завернути посла (вернеться %d)" % int(t["bid"][me()]["gold"]), func(): States.recall(war, me(), id); _done(), "", not my_turn())


## З чим їде посол до держави: союз, дарунки чи наклеп.
func _pact(id: String) -> void:
	var q := States.find(war, id)
	var rows: Array = []
	var tiers: Array = [States.GIFT, States.SLUR] if States.ally(war, id, me()) else range(Envoys.tiers(war).size()) + [States.GIFT, States.SLUR]
	for tier in tiers:
		var no := States.why_not(war, me(), id, tier)
		var gist := no
		if no == "":
			match tier:
				States.GIFT: gist = "Довіра %+d" % Envoys.num(war, "gift_mood")
				States.SLUR: gist = "Довіра до ворога %d; викриють (%d%%) — упаде до нас" % [int(States.num(war, "slur_mood")), roundi(States.num(war, "caught") * 100.0)]
				_:
					var doubt := States.doubt(war, me(), id, tier)
					gist = "Відмовить: " + doubt if doubt != "" else "Згодиться, якщо ворог не дасть більше"
		rows.append(["%s: %d" % [{States.GIFT: "Лише дарунки", States.SLUR: "Очорнити ворога"}.get(tier, "Союз. " + str(Envoys.tiers(war)[maxi(0, tier)]["name"])), States.price(war, id, tier)], func(): States.send(war, me(), id, tier); _ask.hide(); _done(), gist, no != "", "envoy"])
	rows.append(["Не посилати", func(): _shut()])
	_dialog(q["name"], "%s\n\nЩо дає союз. %s" % [q["text"], q["gives"]], rows)


func _show_lands() -> void:
	for l in Envoys.lands(war):
		var id: String = l["id"]
		var t := Envoys.state(war, id)
		_text(_side, l["name"], 17)
		_moods(t["mood"], [0, 1].filter(func(x): return not l["sides"][x].is_empty()))
		if l["sides"][me()].is_empty():
			_para(_side, "Нам тут не служать.", 13, DIM)
			continue
		var bid: Dictionary = t["bid"][me()]
		_para(_side, "Вільних полків: %d із %d.%s" % [t["stock"], int(l["n"]), " Найнятий полк чекає, місце збору — %s." % war.title(l["sides"][me()]["at"]) if t["wait"][me()] > 0 else ""], 13, DIM)
		if bid.is_empty():
			_plank(_side, "Послати посла", _embassy.bind(id), "", not my_turn())
		else:
			_plank(_side, "Завернути посла (вернеться %d)" % int(bid["gold"]), func(): Envoys.recall(war, me(), id); _done(), "Земля відповість, коли скінчиться хід", not my_turn())


func _show_bands() -> void:
	for b in Bands.list(war):
		var id: String = b["id"]
		var t := Bands.state(war, id)
		_text(_side, "%s · платня %d" % [b["name"], Bands.pay(war, id)], 15)
		var how := "Вільний"
		if t["side"] == me(): how = ("Найнятий, шукає, де стати" if t["wait"] else "Служить нам") + (", останній хід контракту" if Bands.last_turn(war, id) else ", ходів іще %d" % (int(t["till"]) - int(war.s["turn"])))
		elif t["side"] >= 0: how = "Служить ворогові" + (", контракт закінчується" if Bands.last_turn(war, id) else "")
		elif Bands.strength(war, id) < 0.99: how = "Вільний, людей %d%%" % roundi(Bands.strength(war, id) * 100.0)
		_para(_side, "%s. До нас ставиться на %d, до ворога на %d." % [how, t["mood"][me()], t["mood"][1 - me()]], 13, DIM)
		if not t["bid"][me()].is_empty():
			_plank(_side, "Завернути посла (вернеться %d)" % int(t["bid"][me()]["gold"]), func(): Bands.recall(war, me(), id); _done(), "", not my_turn())
		elif t["side"] < 0 or Bands.last_turn(war, id):
			_plank(_side, "Поновити контракт" if t["side"] == me() else "Покликати", _condotta.bind(id), "", not my_turn())


## Контракт із капітаном: чим більше даси, тим важче перебити.
func _condotta(id: String) -> void:
	var b := Bands.find(war, id)
	var t := Bands.state(war, id)
	var top: int = Envoys.tiers(war).size() - 1
	var rows: Array = []
	for i in top + 1:
		var no := Bands.why_not(war, me(), id, i)
		var w := Bands.weight(war, me(), id, i)
		var gist := no
		if no == "":
			if w < Envoys.num(war, "need"): gist = "Відмовить: не довіряє нам"
			else: gist = "Пристане напевно" if w > Bands.weight(war, 1 - me(), id, top) else "Пристане, якщо ворог не дасть більше"
		rows.append(["%s: %d" % [Envoys.tiers(war)[i]["name"], Bands.price(war, id, i)], func(): Bands.send(war, me(), id, i); _ask.hide(); _done(), gist, no != "", "envoy"])
	rows.append(["Не кликати", func(): _shut()])
	var men: Array = []
	for i in b["men"].size():
		men.append(b["men"][i]["name"] + (" (%d%% людей)" % roundi(float(t["men"][i]["part"]) * 100.0) if t["side"] != me() and float(t["men"][i]["part"]) < 0.99 else ""))
	_dialog(b["name"], "%s\n\nВедуть: %s. Контракт на %d ходів, платня %d за хід." % [b["text"], ", ".join(men), int(Bands.num(war, "turns")), Bands.pay(war, id)], rows)


## З чим іде посол. Скільки важить слово, рахуємо при ньому: рішення не наосліп, наосліп лише чужа пропозиція.
func _embassy(id: String) -> void:
	var l := Envoys.land(war, id)
	var t := Envoys.state(war, id)
	var deal := Envoys.deal(war, id, me())
	var foe: Dictionary = l["sides"][1 - me()]
	var pay := int(war.d["troops"][l["troop"]]["pay"])
	var rows: Array = []
	for i in Envoys.tiers(war).size() + 1:
		var tier := i if i < Envoys.tiers(war).size() else Envoys.GIFT
		var cost := Envoys.price(war, me(), id, tier)
		var no := Envoys.why_not(war, me(), id, tier)
		var gist := no
		if no == "" and tier == Envoys.GIFT:
			gist = "Ставлення %+d. Нікого не наймаємо" % Envoys.num(war, "gift_mood")
		elif no == "":
			var w := Envoys.weight(war, me(), id, tier)
			if w < Envoys.num(war, "need"): gist = "Відмовлять: ставлення надто низьке"
			elif foe.is_empty() or w > int(t["mood"][1 - me()]) + int(Envoys.tiers(war)[-1]["pull"]) or t["stock"] > 1: gist = "Пристануть напевно"
			else: gist = "Пристануть, якщо ворог не дасть більше"
		rows.append(["%s: %d" % ["Лише дарунки" if tier == Envoys.GIFT else Envoys.tiers(war)[tier]["name"], cost], func(): Envoys.send(war, me(), id, tier); _ask.hide(); _done(), gist, no != "", "envoy"])
	rows.append(["Не посилати", func(): _shut()])
	_dialog(l["name"], "%s\n\nПолк збереться в місті %s, далі платня %d за хід. Відмовлять — гроші на платню вернуться, дарунки ні." % [l["text"], war.title(deal["at"]), pay], rows)


## Що зробив ворог, доки ми чекали. Рядок із місцем — клацни, і карта туди полетить.
func _show_news() -> void:
	_title("Поки ходив ворог")
	var l: Array = war.s["log"].filter(func(q): return q["n"] > war.s["mark"] and q["side"] in [-1, me()])
	_picture(l.map(func(q): return q["kind"]))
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
			_tab = "army"
		elif who == -2:                 # місто зі списку
			picked = -1
			town = at
		map.show_town(at)
		refresh(), "Показати на карті")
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
		"news": return not _events.is_empty()
		"end": return mine.any(func(a): return a["moves"] < int(war.d["points"]))
		"pay": return squads.any(func(q): return q["owed"] > 0 and not q["ask"])
		"swiss": return squads.any(func(q): return q["ask"])
		"late": return war.s["late"][me()] > 0
		"states": return war.s["turn"] >= 3
		"court": return war.s["turn"] >= 1
		"bands": return war.s["turn"] >= 2 and Bands.list(war).any(func(b): return Bands.why_not(war, me(), b["id"], 0) == "")
		"badwar": return war.s["turn"] >= 1 and mine.any(func(a): return a["squads"].any(func(q): return q["troop"] in Deeds.RIVALS))
		"envoy": return war.s["turn"] >= 1 and Envoys.lands(war).any(func(l): return Envoys.why_not(war, me(), l["id"], 0) == "")
		"siege": return mine.any(func(a): return war.owner(a["at"]) == 1 - me())
		"besieged": return war.towns.keys().any(func(k): return war.owner(k) == me() and not war.known_foe(k, me()).is_empty())
		"ford": return war.s["turn"] >= 1 and mine.any(func(a): return war.small(a["at"]) or war.around(a["at"]).any(func(w): return war.small(w[0])))
		"home": return war.s["turn"] >= 1
		"sky": return war.s["turn"] >= 1 and mine.any(func(a): return Air.at(war, a["at"]) != "clear")
		"supply": return war.s["turn"] >= 3
		"near": return war.s["turn"] >= 1 and mine.size() > 1
		"raid": return war.s["turn"] >= 2 and mine.any(func(a): return war.around(a["at"]).any(func(w): return Deeds.why_not_raid(war, a, w[0]) == ""))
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
		var wide := HBoxContainer.new()
		wide.add_theme_constant_override("separation", 6)
		_tip.add_child(wide)
		_portrait(wide, "general", me(), 74.0).size_flags_vertical = SIZE_SHRINK_BEGIN
		var bubble := Ui.Board.new(true, 24)
		wide.add_child(bubble)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 7)
		bubble.add_child(v)
		var text: String = q["text"]
		if q["id"] == "pick" and not war.armies(me()).is_empty():
			var first: Dictionary = war.armies(me())[0]
			text = text.replace("{army}", "%s, %s" % [war.called(first), war.title(first["at"])]).replace("Густава Адольфа біля Штеттіна", "армію: %s, %s" % [war.called(first), war.title(first["at"])]).replace("Лотрека біля Мілана", "армію: %s, %s" % [war.called(first), war.title(first["at"])])
			map.flash[first["at"]] = ["fall", 4.0]
		_text(v, q["title"] if q["id"] != "pick" else "Почнімо", 18)
		_para(v, text, 15).custom_minimum_size.x = 350
		var h := HBoxContainer.new()
		v.add_child(h)
		_plank(h, "Зрозуміло", func(): war.s["tips"].append(q["id"]); _done()).size_flags_horizontal = SIZE_EXPAND_FILL
		_plank(h, "Без підказок", func(): war.s["quiet"] = true; _done(), "Вернути можна кнопкою «?» угорі праворуч")
		_tip.show()
		_tip.reset_size()
		await get_tree().process_frame
		_tip.reset_size()
		_tip.position = Vector2(8, 8) if _page == "" else Vector2(74 + SIDE_W + 8, 8)
		return


## Гравець зробив те, про що підказка, — вона більше не потрібна.
func _learn(id: String) -> void:
	if _tip.visible and not id in war.s["tips"]:
		war.s["tips"].append(id)


## Круглі кнопки праворуч: режими армії, плюндрування, вилазка; під ними — вдача полководця.
func _orders(a: Dictionary) -> void:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_child(v)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 3)
	g.add_theme_constant_override("v_separation", 3)
	v.add_child(g)
	for m in ["march", "camp", "ambush"]:
		var b := Ui.Round.new(m, "%s (%d)\n%s" % [Deeds.MODES[m][0] + (": " + Home.task(war, a.get("task", ""))["name"].to_lower() if Home.on(war) and m == "camp" and a["mode"] == m else ""), ["march", "camp", "ambush"].find(m) + 1, _wrap(Deeds.MODES[m][1])], func(): _mode(a, m), 46, not my_turn() or not Deeds.may_mode(war, a, m))
		b.lit = a["mode"] == m
		g.add_child(b)
	var prey: Array = war.around(a["at"]).map(func(w): return w[0]).filter(func(k): return war.owner(k) == 1 - me() and Deeds.why_not_raid(war, a, k) == "")
	var rob := func(k: String) -> void:
		Deeds.raid(war, a, k)
		map.flash[k] = ["fire", 1.0]
		Snd.play("cannon")
		_done()
	g.add_child(Ui.Round.new("raid", "Спустошити околиці%s\n%s" % [": " + ", ".join(prey.map(func(k): return war.title(k))) if not prey.is_empty() else "",
		_wrap("Роз'їзди спалять села довкола сусіднього ворожого міста: трохи грошей нам, а йому %d ходи без доходу. Цього ходу армія більше не піде." % int(war.d["deeds"]["raid_turns"]) if not prey.is_empty() else "Поруч нема беззахисного ворожого міста або бракує кроків.")],
		func():
			if prey.size() == 1: rob.call(prey[0])
			else: _dialog("Чиї околиці спустошити?", "", prey.map(func(k): return [war.title(k), func(): _ask.hide(); rob.call(k), "здобич близько %d" % roundi(int(war.towns[k]["gold"]) * Deeds.num(war, "raid"))]) + [["Передумати", func(): _shut()]]),
		46, prey.is_empty() or not my_turn()))
	if Home.on(war):
		var nay := Hunt.why_not(war, a)
		g.add_child(Ui.Round.new("fight", "Викликати на бій%s\n%s" % ["" if nay != "" else ": " + war.called(Hunt.target(war, a)), _wrap(nay if nay != "" else "Сурмач їде до ворога, якого видно поруч. Прийме — буде бій. Відмовить — чотири ходи його люди пам'ятатимуть, хто сховався. Армія сьогодні більше не піде.")],
			func(): Hunt.dare(war, a); _done(), 46, nay != "" or not my_turn()))
	if a["shut"]:
		g.add_child(Ui.Round.new("sortie", "Вийти з міста й дати бій", func(): war.sortie(a); refresh(), 46, not my_turn() or a["moves"] <= 0))
	elif war.prey(a["at"], me()) and int(war.place(a["at"])["walls"]) > 0:
		var nay := war.why_not_storm(a)
		g.add_child(Ui.Round.new("fall", "Штурм\n%s" % _wrap(nay if nay != "" else "Не чекати голоду, а лізти в пролом: %d. Візьмеш — місто твоє сьогодні. Відіб'ють — облога триває, але людей лишиться менше." % Bridge.breaches(war, a["at"])),
			func(): war.storm(a); refresh(), 46, nay != "" or not my_turn()))
	var mate: Array = war.at(a["at"], me()).filter(func(b): return b["id"] != a["id"] and not b["shut"] and not a["shut"] and b["squads"].size() + a["squads"].size() <= int(war.d["most_squads"]))
	if not mate.is_empty():
		g.add_child(Ui.Round.new("plus", "З'єднати з армією поруч: %s" % war.called(mate[0]), func(): war.join(a, mate[0]); picked = mate[0]["id"]; _done(), 46, not my_turn()))
	elif a["squads"].size() > 1:
		var no := war.why_not_split(a)
		g.add_child(Ui.Round.new("minus", "Відокремити загони\n%s" % (no if no != "" else _wrap("Частина армії стане окремою армією тут-таки. Без вільного полководця вона трохи слабша.")), func(): _part(a, []), 46, no != "" or not my_turn()))
	if a["lead"] == "":
		return
	var got: Array = Deeds.book(war, a["lead"])["got"]
	var f := HFlowContainer.new()
	f.custom_minimum_size.x = 144
	f.alignment = FlowContainer.ALIGNMENT_CENTER
	f.add_theme_constant_override("h_separation", 3)
	f.add_theme_constant_override("v_separation", 2)
	v.add_child(f)
	for t in got.slice(-3):
		var q: Dictionary = war.d["traits"][t]
		var p := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = S.RED if float(q.get("spirit", 0)) < 0 or t == "miser" else Color("#7d5a1e")
		st.border_color = S.GOLD
		st.set_border_width_all(1)
		st.set_corner_radius_all(7)
		st.content_margin_left = 6
		st.content_margin_right = 6
		p.add_theme_stylebox_override("panel", st)
		p.tooltip_text = "%s\n%s" % [q["name"], q["text"]]
		f.add_child(p)
		_text(p, q["name"], 11, S.PAPER)


## Кого відокремити: клацаємо загони, доки не досить.
func _part(a: Dictionary, away: Array) -> void:
	var rows: Array = a["squads"].map(func(q): return [("Піде: " if q["id"] in away else "Лишиться: ") + q["name"], func(): _part(a, away.filter(func(x): return x != q["id"]) if q["id"] in away else away + [q["id"]]), "", false, "march" if q["id"] in away else "camp"])
	var fine: bool = not away.is_empty() and away.size() < a["squads"].size()
	rows.append(["Відокремити: %d" % away.size(), func(): picked = war.split(a, away)["id"]; _ask.hide(); _done(), "", not fine])
	rows.append(["Передумати", func(): _shut()])
	_dialog("Поділити армію", "", rows)


## Підказки самі не переносяться: ламаємо рядок десь по 48 літер.
static func _wrap(t: String) -> String:
	var out := ""
	var n := 0
	for w in t.split(" "):
		if n + w.length() > 48:
			out += "\n"
			n = 0
		out += ("" if n == 0 else " ") + w
		n += w.length() + 1
	return out


## Місто: картинка, чиє й що дає, а далі — кого тут можна найняти, такими самими картками.
func _show_town(k: String) -> void:
	var o := war.owner(k)
	var t: Dictionary = war.s["towns"][k]
	var pic := Control.new()
	var many: bool = war.towns[k].get("hire", []).size() > 4       # п'ять карток найму: малюнок міста вужчий, щоб усе влізло
	pic.custom_minimum_size = Vector2(112 if many else 196, 138)
	pic.size_flags_vertical = SIZE_SHRINK_CENTER
	pic.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.clip_contents = true
	pic.draw.connect(func():
		pic.draw_rect(Rect2(Vector2.ZERO, pic.size), Color("#a9b9a4"))
		pic.draw_rect(Rect2(0, 0, pic.size.x, 70), Color("#c7d3cd"))
		pic.draw_colored_polygon(PackedVector2Array([Vector2(0, 78), Vector2(40, 52), Vector2(78, 70), Vector2(120, 44), Vector2(160, 66), Vector2(196, 50), Vector2(196, 138), Vector2(0, 138)]), Color("#9aa883"))
		pic.draw_rect(Rect2(0, 92, pic.size.x, 46), Color("#a8a567"))
		CampaignMap.piece(pic, map.look_of(k), Rect2(-4, 10, 120, 120) if many else Rect2(8, -22, 180, 180), Color(0.6, 0.5, 0.45) if t["looted"] > 0 else Color.WHITE)
		if t["looted"] > 0:
			for i in 3:
				CampaignMap.piece(pic, CampaignMap.FLAME, Rect2(46 + i * 34, 66 + (i % 2) * 8, 34, 34))
		if o >= 0:
			CampaignMap.flag(pic, Rect2(8, 8, 42, 27), war.d["sides"][o]["flag"])
		pic.draw_rect(Rect2(Vector2.ONE, pic.size - Vector2(2, 2)), S.INK, false, 3.0)
		pic.draw_rect(Rect2(Vector2(3, 3), pic.size - Vector2(6, 6)), S.GOLD, false, 1.0))
	_row.add_child(pic)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 170
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 1)
	_row.add_child(v)
	_text(v, war.title(k), 21, Ui.CREAM)
	_text(v, war.d["sides"][o]["name"] if o >= 0 else ("Нейтральне" if States.of(war, k) == "" else "%s, %s" % [States.find(war, States.of(war, k))["name"], {me(): "наш союзник", 1 - me(): "союзник ворога", -1: "нейтральна земля"}[States.friend(war, k)]]), 14, Ui.SOFT if States.friend(war, k) != 1 - me() else Color("#ff9c80"))
	_text(v, "%s, далі %s%s" % [Air.WORDS[Air.at(war, k)].capitalize(), Air.WORDS[Air.omen(war, k)], ". Болото" if Air.marshy(war, k) else ""], 14, Ui.SOFT)
	if war.small(k):
		_text(v, "Мале місце: пройшов — твоє" if war.open_place(k) else "Замок. Мури %d" % war.walls(k), 15, Ui.CREAM)
		if war.ways[k].any(func(w): return w[1] == "river"): _text(v, "Переправа: наступати через річку важче", 14, Ui.SOFT)
	elif o >= 0:
		_text(v, "Дохід %d%s" % [int(war.towns[k]["gold"]), " — пограбоване" if t["looted"] > 0 else ""], 15, Color("#ff9c80") if t["looted"] > 0 else Ui.CREAM)
		_text(v, "Мури %d%s" % [war.walls(k), ", городяни вірні" if t["loyal"] > 0 else ""], 15, Ui.CREAM)
	if t["siege"] > 0:
		_text(v, "Облога: %d із %d" % [t["siege"], war.walls(k)], 15, Color("#ff9c80"))
		_bar(v, 1.0 - float(t["siege"]) / war.walls(k))
	elif Home.council(war, me(), k):
		var w := Home.work(war, k)
		if Home.why_not_guns(war, me(), k) == "":
			_plank(v, "Забрати гармати", func(): Home.guns(war, me(), k); _done(), "Ливарня відлила, стануть до армії в місті", not my_turn())
		else:
			_plank(v, "Рада: без діла" if w.is_empty() else "%s, ще %d" % [Home.find(war, w[0])["name"], int(w[1])], func(): _council(k), "Що місто будує" + _built(k), not my_turn())
	var hl: Array = war.towns[k].get("hire", [])
	if o == 1 - me() or not war.may_enter(k, me()) or hl.is_empty():
		if not Envoys.lands(war).any(func(l): return l["sides"][me()].get("at", "") == k):
			_text(_row, "Тут нікого наймати" if o != 1 - me() else "Чуже місто", 15, Ui.SOFT)
			return
		var ev := VBoxContainer.new()
		ev.alignment = BoxContainer.ALIGNMENT_CENTER
		_row.add_child(ev)
		_text(ev, "Місце збору: %s" % ", ".join(Envoys.lands(war).filter(func(l): return l["sides"][me()].get("at", "") == k).map(func(l): return l["name"])), 15, Ui.CREAM)
		_plank(ev, "Посли", func(): _page = "envoys"; _envoy = "land"; refresh())
		return
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_child(hv)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	hv.add_child(h)
	for i in hl.size():
		var tr: Dictionary = war.d["troops"][hl[i]["troop"]]
		var why := war.why_not_hire(me(), k, i)
		var c := Ui.Card.new(tr["type"], Color(war.d["sides"][me()]["color"]).lightened(0.12))
		c.word = tr.get("short", tr["name"])
		c.stock = t["stock"][i]
		c.coin = war.Lore.price(war, me(), hl[i]["troop"])
		c.disabled = why != "" or not my_turn()
		c.tooltip_text = "Найняти: %s\nЦіна %d, далі платня %d за хід\n\n%s" % [tr["name"], war.Lore.price(war, me(), hl[i]["troop"]), int(tr["pay"]), _wrap(Bridge.about(tr["type"])) + "\n\n" + (why if why != "" else _wrap(war.d["temper"][tr["temper"]]["text"]))]
		c.pressed.connect(func(): war.hire(me(), k, i); _done())
		h.add_child(c)
	var mine := war.at(k, me())
	var who := _para(_row, "Стануть до армії: %s" % war.called(mine[0]) if not mine.is_empty() else "Збереться нова армія", 13, Ui.SOFT)
	who.custom_minimum_size.x = 92
	who.size_flags_horizontal = SIZE_SHRINK_BEGIN
	who.size_flags_vertical = SIZE_SHRINK_CENTER


func _dialog(title: String, body: String, l: Array, foes: Array = [], scene := "", rep := {}) -> void:
	for c in _ask.get_children():
		_ask.remove_child(c)
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	_ask.add_child(v)
	if scene != "":
		var pic := TextureRect.new()
		pic.texture = Ui.scene(scene)
		pic.flip_h = scene == "fight" and me() == 1      # на картині ліворуч синій прапор
		pic.custom_minimum_size = Vector2(560, 200 if foes.is_empty() and rep.is_empty() else 132)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.draw.connect(func():
			pic.draw_rect(Rect2(Vector2.ONE, pic.size - Vector2(2, 2)), S.INK, false, 3.0)
			pic.draw_rect(Rect2(Vector2(4, 4), pic.size - Vector2(8, 8)), Color(S.GOLD, 0.8), false, 1.0))
		v.add_child(pic)
	_text(v, title, 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not foes.is_empty():
		_versus(v, foes)
	if not rep.is_empty():
		_losses(v, rep)
	var p := _para(v, body, 16)
	p.custom_minimum_size.x = 540
	p.visible = body != ""
	for q in l:
		var b := _plank(v, q[0], q[1], "", q.size() > 3 and q[3])
		b.custom_minimum_size.y = 40
		if q.size() > 4:                       # значок ліворуч: рішення видно, ще не прочитавши
			b.draw.connect(func():
				var w := b.size.y - 4.0
				b.draw_texture_rect_region(Ui.ROUND, Rect2(8, 2, w, w), Rect2(128 if b.is_hovered() and not b.disabled else 0, 0, 128, 128))
				Ui.icon(b, q[4], Rect2(8 + w * 0.2, 2 + w * 0.2, w * 0.6, w * 0.6), Color(1, 1, 1, 0.4 if b.disabled else 1.0)))
			b.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if q.size() > 2 and q[2] != "":        # під назвою — що з цього вийде
			b.custom_minimum_size.y = 54
			b.text = ""
			var c := VBoxContainer.new()
			c.mouse_filter = MOUSE_FILTER_IGNORE
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			c.add_theme_constant_override("separation", 0)
			c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			c.offset_left = 60.0 if q.size() > 4 else 0.0
			b.add_child(c)
			_text(c, q[0], 17, Color(Ui.CREAM, 0.45 if b.disabled else 1.0)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var gist: String = q[2]
			if gist.length() > 74:             # довге — у два рядки
				var cut := gist.rfind(" ", gist.length() / 2 + 8)
				gist = gist.left(cut) + "\n" + gist.substr(cut + 1)
				b.custom_minimum_size.y = 72
			_text(c, gist, 13, Color(Ui.SOFT, 0.5 if b.disabled else 1.0)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask.show()
	_ask.reset_size()
	await get_tree().process_frame                # поки рядки не перенеслись, висоти не знаємо
	_ask.reset_size()
	_mid_ask()


func _mid_ask() -> void:
	_ask.position = ((size - _ask.size) / 2.0).max(Vector2(4, 4))


## Хто проти кого: смуга сил, полководці, усі загони й підмога, що в дорозі.
func _versus(to: Node, l: Array) -> void:
	var p := Bridge.odds(war)
	if l[0]["side"] != me():               # ми — завжди ліворуч, як і на картині
		l = [l[1], l[0]]
		p = 1.0 - p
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
		_text(n, "%s · %d вояків, сила %d" % ["наступає" if a["id"] == war.s["fight"]["att"] else "боронить", a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0), roundi(war.power(a))], 13, DIM)
		_faces(v, a["squads"], a["side"])
		var who := 0 if a["id"] == war.s["fight"]["att"] else 1
		var more := Deeds.aid_squads(war, who)
		if not more.is_empty():
			var from := war.army(war.s["fight"]["aid"][who]["army"])
			_text(v, "Підмога в дорозі: %s" % war.called(from), 13, S.GREEN if a["side"] == me() else S.RED)
			_faces(v, more, a["side"])


## Після бою: кожен загін — скільки було, скільки лишилось.
func _losses(to: Node, rep: Dictionary) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	to.add_child(h)
	var l: Array = rep["sides"].duplicate()
	if l[0]["side"] != me(): l.reverse()
	for x in l:
		var v := VBoxContainer.new()
		v.custom_minimum_size.x = 268
		v.add_theme_constant_override("separation", 2)
		h.add_child(v)
		var was := 0
		var now := 0
		for q in x["squads"]:
			was += Bridge.men(war, q, float(q["was"]))
			now += Bridge.men(war, q, float(q["now"]))
		var row := HBoxContainer.new()
		v.add_child(row)
		var c := Control.new()
		c.custom_minimum_size = Vector2(44, 34)
		c.draw.connect(func(): CampaignMap.flag(c, Rect2(2, 4, 38, 25), war.d["sides"][x["side"]]["flag"]))
		row.add_child(c)
		var n := VBoxContainer.new()
		n.add_theme_constant_override("separation", 0)
		row.add_child(n)
		_text(n, x["who"], 16)
		_text(n, "було %d, лишилось %d" % [was, now], 13, DIM)
		for q in x["squads"]:
			var had: int = Bridge.men(war, q, float(q["was"]))
			var left: int = Bridge.men(war, q, float(q["now"]))
			var full: int = Bridge.men(war, q, 1.0)
			var b := Control.new()
			b.custom_minimum_size = Vector2(268, 23)
			b.mouse_filter = MOUSE_FILTER_STOP
			b.tooltip_text = "%s%s\nБуло %d, лишилось %d%s" % [q["name"], " (підмога)" if q["aid"] else "", had, left, "\nНабули досвіду" if q["up"] else ""]
			b.draw.connect(func():
				var f := THEME.default_font
				var dead := left == 0
				b.draw_string(f, Vector2(0, 13), str(war.troop(q).get("short", q["name"])) + (" ▴" if q["up"] else ""), HORIZONTAL_ALIGNMENT_LEFT, 180, 13, Color(S.INK, 0.5) if dead else S.INK)
				b.draw_string(f, Vector2(168, 13), "розбито" if dead else ("−%d" % (had - left) if had > left else "цілі"), HORIZONTAL_ALIGNMENT_RIGHT, 100, 13, S.RED if dead or left < had * 0.6 else S.INK)
				b.draw_rect(Rect2(0, 16, 268, 5), Color(S.INK, 0.18))
				b.draw_rect(Rect2(0, 16, 268.0 * had / full, 5), Color(S.RED, 0.75))
				b.draw_rect(Rect2(0, 16, 268.0 * left / full, 5), S.GREEN))
			v.add_child(b)


## Слова під заголовком: хто куди подався і чого це коштувало.
func _aftermath(rep: Dictionary) -> String:
	var out: Array = []
	for x in rep["sides"]:
		if x["lost_lead"]: out.append("%s: полководця втрачено." % x["who"])
		if x["to"] == "": out.append(("%s: відступати не було куди, рештки склали зброю." if x["squads"].any(func(q): return not q["aid"] and float(q["now"]) > 0.0) else "%s: війська більше нема.") % x["who"])
		elif x["to"] != rep["at"]: out.append("%s відходить: %s." % [x["who"], war.title(x["to"])])
	return "\n".join(out)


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
	_dialog("Певен?", what, [["Так", func(): _ask.hide(); yes.call()], ["Ні", func(): _shut()]])


## Чим скінчилась війна — кількома числами.
func _end_text() -> String:
	var foe := 1 - me()
	var sum := func(what: String) -> Array: return war.s.get("tally", {}).get(what, [0, 0])
	var own: int = war.towns.keys().filter(func(k): return war.owner(k) == me() and not war.small(k)).size()
	var men := func(side: int) -> int: return war.armies(side).reduce(func(n, a): return n + a["squads"].reduce(func(x, q): return x + Bridge.men(war, q), 0), 0)
	return "%s\n\n%s, ходів: %d.\nБитв виграно: %d, програно: %d.\nМіст узято: %d, утрачено: %d. Зараз наших: %d.\nВояків лишилось: у нас %d, у ворога %d." % [
		war.s["log"][-1]["text"], war.d.get("end", "Війна тривала від осені 1521-го"), war.s["turn"], sum.call("won")[me()], sum.call("won")[foe], sum.call("took")[me()], sum.call("took")[foe], own, men.call(me()), men.call(foe)]


## Чи чекає щось на рішення: бій або кінець війни.
func _offer() -> void:
	_ask.hide()
	var rep: Dictionary = war.s.get("report", {})
	if not rep.is_empty():
		var won: bool = rep["win"] >= 0 and rep["sides"][0 if rep["win"] == 1 else 1]["side"] == me()
		_dialog("%s: %s" % [war.title(rep["at"]), "ніхто не взяв гору" if rep["win"] < 0 else ("наша перемога" if won else "ми програли")], _aftermath(rep),
			[["Далі", func(): war.s["report"] = {}; _done()]], [], "fight", rep)
		return
	if war.s["over"] != -2:
		var o: int = war.s["over"]
		if not war.s.has("closed"):
			war.s["closed"] = true
			war.Chronicle.close(war)
			war.save()
		var rows: Array = [["Глянути на карту", func(): _ask.hide(), "", false, "all"], ["До меню", func(): leave.emit(), "", false, "menu"]]
		var next: Dictionary = war.Chronicle.beside(war.s["key"], 1, me())
		if not next.is_empty():
			var id: int = war.Chronicle.parts().find_custom(func(p): return p["key"] == next["key"]) * 10 + me()
			rows.push_front(["Далі: %s, %s" % [next["name"], next["years"]], func(): onward.emit(id), "Твої міста, слава і втрати підуть з тобою", false, "goal"])
		_dialog("Перемога!" if o == me() else ("Нічия" if o < 0 else "Поразка"), _end_text(), rows, [], "town" if o == me() else "fire")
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
	var more := "\nЗасідка! Хто йшов — розгублений." if f["ambush"] else ("\nНаступ через річку: дух у того, хто йшов, нижчий." if f.get("ford", false) else "") + ("\nТой, хто обороняється, окопався." if b["still"] > 0 and not f["sortie"] else "")
	if f.has("storm"): more = "\nШтурм: проломів %d, крізь цілий мур ніхто не пройде. Кіннота й гармати тут майже не поможуть." % Bridge.breaches(war, f["at"])
	if mine and not Deeds.has_foot(war, a["squads"] + Deeds.aid_squads(war, 0)):
		more += "\nПіхоти в нас нема: іти на їхні лави буде нікому."
	var sky := Air.at(war, f["at"])
	if sky != "clear": more += "\n" + {"rain": "Дощ: порох мокне, стрільці й гармати стріляють гірше.", "showers": "Поки сухо, та посеред бою обіцяють дощ.", "fog": "Туман: ворога видно лише зблизька, потім розвидниться."}[sky]
	if Air.marshy(war, f["at"]) and not f.has("storm"): more += "\nНа полі болото: кінноті й гарматам туди не можна."
	var cruel := Deeds.bad_war(war)
	if cruel: more += "\nПогана війна: швейцарці й ландскнехти полону не беруть. Розбитий полк загине майже весь, і викупу за нього не буде."
	elif f.has("truce"): more += "\nКапітани домовились: полонених братимуть."
	var l := [["Дати бій", func(): fight.emit(), "", false, "fight"], ["Порахувати без бою", func(): Bridge.auto(war); _done(), "", false, "lists"]]
	if cruel:
		l.append(["Заплатити капітанам за полон: %d" % Deeds.truce_cost(war), func(): Deeds.truce(war, me()); _done(), "", war.s["gold"][me()] < Deeds.truce_cost(war), "pay"])
	if not mine and war.can_decline():
		l.append(["Зачинитись у місті" if war.fits(b, f["at"]) else "Відійти (загубимо обоз і відсталих)", func(): war.decline(); _done(), "", false, "fall" if war.fits(b, f["at"]) else "march"])
	if mine and f.has("was"):
		l.append(["Передумати", func(): war.call_off(); refresh(), "", false, "minus"])
	_dialog(("Штурм: %s" if f.has("storm") else "Бій: %s") % war.title(f["at"]), "На око: %s.%s" % [said, more], l, [a, b], "fight")


## Що лишилось із минулого розділу: на початку нового.
func _world_text(q: Dictionary) -> String:
	var names := func(l: Array) -> String:
		return ", ".join(l.slice(0, 6).map(func(k): return war.title(k))) + (" і ще %d" % (l.size() - 6) if l.size() > 6 else "")
	var out: Array = ["Війна «%s, %s» скінчилась, як ти її скінчив, і світ це пам'ятає." % [q["name"], q["years"]]]
	if not q["mine"].is_empty(): out.append("Твоє, хоч історія каже інакше: %s." % names.call(q["mine"]))
	if not q["gone"].is_empty(): out.append("Уже не твоє: %s." % names.call(q["gone"]))
	if q.get("far", false): out.append("Земля тепер інша, та військо, слава й доктрини ті самі.")
	elif q["mine"].is_empty() and q["gone"].is_empty(): out.append("Міста там само, де були б і без тебе.")
	if not q["dead"].is_empty(): out.append("Не дожили: %s." % ", ".join(q["dead"].slice(0, 6)))
	if not war.s["need"][me()].is_empty(): out.append("Мету цієї війни ти взяв наперед, тож перемога тепер дорожча: %s." % war.said(me()))
	if war.d.has("treaty"): out.append(war.d["treaty"]["text"])
	return "\n".join(out)


func _adopt(q: Dictionary, id: String, drop: String) -> void:
	war.Lore.choose(war, q, id, drop)
	_done()


## Котру стару забути заради нової.
func _forget(q: Dictionary, x: Dictionary) -> void:
	var rows: Array = war.Lore.known(war, me()).map(func(id):
		var old: Dictionary = war.Lore.find(id)
		return [old["name"], func(): _adopt(q, x["id"], id), war.Lore.gist(old), false, old["icon"]])
	rows.append(["Передумати", func(): _choice(q), "", false, "all"])
	_dialog("Що забути", "Вчимо нове: %s. Котра зі старих доктрин іде в архів?" % x["name"].to_lower(), rows, [], "spoils")


## Після перемоги чи взяття міста: що робити з тими, хто тепер у наших руках.
func _choice(q: Dictionary) -> void:
	if q["kind"] == "lore":
		var l: Array = war.Lore.table(war, q)
		if l.is_empty():
			war.Lore.choose(war, q, "")
			_done()
			return
		var mine: Array = war.Lore.known(war, me())
		var full: bool = war.Lore.full(war, me())
		var rows: Array = l.map(func(x): return [x["name"], func(): _forget(q, x) if full else _adopt(q, x["id"], ""), war.Lore.gist(x), false, x["icon"]])
		if full: rows.append(["Лишити все, як є", func(): _adopt(q, "", ""), "", false, "all"])
		_dialog("Чого навчила війна", ("Вибери одну доктрину: вона піде з тобою далі." if not full else "Більше ніж %d доктрин військо не засвоїть. Нова витіснить котрусь зі старих." % mine.size()) + ("" if mine.is_empty() else " Уже маєш: %s." % ", ".join(mine.map(func(id): return war.Lore.find(id)["name"].to_lower()))), rows, [], "spoils")
		return
	if q["kind"] == "dare":
		var foe := war.army(q["foe"])
		var mine := war.army(q["army"])
		if foe.is_empty() or mine.is_empty():
			war.s["ask"].erase(q)
			_done()
			return
		_dialog("Виклик", "%s шле сурмача: %s має вийти в поле. Їхня сила %d, наша %d." % [war.called(foe), war.called(mine), roundi(war.power(foe)), roundi(war.power(mine))], [
			["Вийти на бій", func(): Hunt.answer(war, q, true); _done(), "Бій там, де ми стоїмо", false, "fight"],
			["Не вийти", func(): Hunt.answer(war, q, false); _done(), "Дух нашої армії %d на чотири ходи, їхньої %+d" % [int(Home.num(war, "dare_coward")), int(Home.num(war, "dare_proud"))], false, "camp"]], [], "fight")
		return
	if q["kind"] == "world":
		_dialog("Світ після твоєї війни", _world_text(q), [["Далі", func(): war.s["ask"].erase(q); _done(), "", false, "all"]], [], "town")
		return
	if q["kind"] == "story":
		var e := Tale.now(war, me())
		if e.is_empty() or int(war.s["tale"][me()]["i"]) != int(q["i"]):       # поки не читали, завдання вже минуло
			war.s["ask"].erase(q)
			_done()
			return
		_dialog("%s. %s" % [Tale.HEADS[mini(int(q["i"]), 9)], e["title"]], "%s\n\n%s\nСтрок: %d ходів. Нагорода: %d до скарбниці, довіра %+d." % [e["tale"], Tale.told(war, me()), int(e["turns"]), int(e["gold"]), int(e["trust"])],
			[["До справи", func(): war.s["ask"].erase(q); _done(), "", false, "goal"]], [], {"fall": "town"}.get(e["scene"], e["scene"]))
		return
	if q["kind"] == "fell":
		var h := Heroes.find(war, q["who"])
		_dialog("%s загинув" % q["who"], "%s\n\n%s" % [h["fall"]["text"], q["gist"].left(1).to_upper() + q["gist"].substr(1)], [["Далі", func(): war.s["ask"].erase(q); _done(), "", false, "fight"]], [], "pay")
		return
	if q["kind"] == "court":
		var mine := func(how: String) -> Callable: return func(): Court.choose(war, q, how); _done()
		var word := "Дамо ще %d. Дотримаєш — довіра %+d, зірвеш — %d" % [0, int(Court.num(war, "kept")), int(Court.num(war, "broken"))]
		var rows: Array = [["Нічого не обіцяти", mine.call(""), "Воюємо за те, що дали", false, "gold"],
			["Пообіцяти перемогу в битві", mine.call("win"), word.replace("ще 0", "ще %d" % Court.bonus(war, me(), "win")), false, "fight"]]
		if q["town"] != "":
			rows.append(["Пообіцяти місто %s" % war.title(q["town"]), mine.call("town"), word.replace("ще 0", "ще %d" % Court.bonus(war, me(), "town")), false, "fall"])
		_dialog("Двір судить війну", "%s\n\nКаса на пів року: %d. Довіра двору: %d. Обіцянка — на %d ходів." % ["\n".join(q["rows"].map(func(x): return "%s: %+d" % [x[0], int(x[1])])), q["got"], Court.state(war, me())["trust"], Court.every(war)], rows, [], "pay")
		return
	if q["kind"] == "event":
		var e := Events.find(war, q["id"])
		var rows: Array = []
		for i in e["options"].size():
			var o: Dictionary = e["options"][i]
			var no := Events.why_not(war, q, i)
			var gist := Events.told(war, me(), o.get("do", {}))
			rows.append([Events.words(war, o["name"], q), func(): Events.choose(war, q, i); _done(), no if no != "" else (gist.left(1).to_upper() + gist.substr(1) if gist != "" else "Без наслідків"), no != ""])
		_dialog(e["title"], Events.words(war, e["text"], q), rows)
		return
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
			["Взяти контрибуцію", pick.call("tribute"), "+%d до скарбниці, місто платитиме далі" % Deeds.town_gold(war, t, "tribute"), false, "gold"],
			["Віддати на грабунок", pick.call("sack"), "+%d і всі борги цієї армії прощено, але %d ходів без доходу" % [Deeds.town_gold(war, t, "sack"), int(war.d["deeds"]["sack_turns"])], false, "raid"],
			["Помилувати", pick.call("spare"), "Ні дуката, зате городяни боронитимуть мури: +2 до облоги", false, "goal"]], [], "town")
		return
	var by := roundi(Deeds.recruit_share(war, q) * 100.0)
	_dialog("Полонені", "Поле за нами. %s питає, що робити з полоненими." % war.called(war.army(q["army"])), [
		["Відпустити за викуп", pick.call("ransom"), "+%d нам, половину втратить ворог; частина людей до нього вернеться" % q["worth"], false, "pay"],
		["Переманити на службу", pick.call("recruit"), "Пошарпані найманці цієї армії поповняться на %d%%" % by if by > 0 else "Нема кого поповнювати: наймані загони повні", by <= 0, "camp"],
		["Стратити", pick.call("kill"), "Ворог два місяці битиметься зі страхом, але помститься за першої нагоди", false, "fight"]], [], "spoils")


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
		_dialog("Платня, бій або додому", "Цього ходу підуть додому: %s." % ", ".join(angry), [["Нехай ідуть, завершити хід", func(): _ask.hide(); _end_now()], ["Стривай", func(): _shut()]], [], "pay")
	else:
		_end_now()


func _end_now() -> void:
	_learn("end")
	_was = false
	_events = []
	_page = ""
	picked = -1
	town = ""
	_chosen = -1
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
				_gather()
				picked = -1
				town = ""
				_chosen = -1
			refresh()
	if war.s["side"] == me() or not war.idle() or not war.s.get("report", {}).is_empty():      # аркуш «Після бою» спершу читають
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
	town = k if war.towns.has(k) else ""
	_tab = "army"
	_chosen = -1
	if picked >= 0:
		_learn("pick")
	if k == "":
		_page = ""
	refresh()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible or not ev.is_pressed() or ev.is_echo() or ev.alt_pressed:
		return
	if _ask.visible:
		if not war.s.get("report", {}).is_empty():
			if ev.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_SPACE]:
				war.s["report"] = {}
				_done()
		elif ev.keycode == KEY_ESCAPE and war.idle() and war.s["over"] == -2:
			_shut()
		return
	match ev.keycode:
		KEY_ENTER, KEY_KP_ENTER: _end()
		KEY_TAB: _next_army()
		KEY_T: _next_town()
		KEY_1, KEY_2, KEY_3:
			var a := war.army(picked)
			var m: String = ["march", "camp", "ambush"][ev.keycode - KEY_1]
			if not a.is_empty() and a["side"] == me() and my_turn() and Deeds.may_mode(war, a, m):
				Snd.play("click")
				_mode(a, m)
		KEY_SPACE:
			var k: String = war.army(picked)["at"] if picked >= 0 else town
			if k == "" or map.near():
				map.whole()
			else:
				map.show_town(k)
		KEY_R: _turn_page("news")
		KEY_L: _turn_page("lists")
		KEY_G: _show_goal()
		KEY_P: _turn_page("envoys")
		KEY_C: _turn_page("court")
		KEY_M: map.swap()
		KEY_ESCAPE:
			picked = -1
			town = ""
			_page = ""
			_chosen = -1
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
	_tab = "army"
	_chosen = -1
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

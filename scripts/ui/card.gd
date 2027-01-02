extends Container
## Картка формації: вкладка зверху — вся формація разом із відокремленими, велика картка — її основа (піки, вершники), малі — решта частин.
## Подвійний клік по будь-якій частині теж вибирає всю формацію. Вигляд — у scenes/card.tscn і scenes/card_part.tscn (розміри, місця, шрифти), тут лише наповнення.
## Картинка: ui/cards/<pic битви>.png, далі <рід загону>.png, далі <рід військ>.png, а нема — намальований боєць (ІНТЕРФЕЙС.md).

signal pick_form(card, ctrl, shift, dbl)
signal pick_part(b, add)
signal wheel(d)

const Style := preload("res://scripts/ui/style.gd")
const Look := preload("res://scripts/ui/skin.gd")
const Gfx := preload("res://scripts/view/gfx.gd")
const PART := preload("res://scenes/card_part.tscn")
const UNITS := preload("res://assets/battle/units.png")
const RIDERS := preload("res://assets/battle/riders.png")
const ROW := {"pike": 0, "shot": 1, "musket": 1, "sword": 2, "halberd": 3, "gun": 1, "lightgun": 1, "officer": 3}
const STEP := 0.15              # як часто освіжати, с

static var _icons := {}

var form
var num := 0
var view: BattleView
var main                        # основа: велика картка
var own := false                # картинка своя, а не намальована
var _t := 0.0


func setup(f, n: int, v) -> void:
	form = f
	num = n
	view = v
	main = f.orig[0]
	var role: String = "officer" if f.is_gen and main.role != "cav" else main.role
	var kind: String = "general" if f.is_gen else main.role
	var pic := Look.first((["cards/" + str(f.pic)] if f.pic != "" else []) + ["cards/" + f.unit, "cards/" + f.type, "cards/" + kind])
	own = pic != null
	%Picture.texture = pic if own else icon(role, Color(f.def["color"]), main.pistol)
	if own:
		%Picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		Look.dress(%Picture, pic, view.units.side_color(f.side))
	var called: String = f.def.get("card", f.name) if f.name == f.def["name"] else f.name
	# вузька картка з однієї частини: номер — кружком на картинці, щоб назва влізла вся
	%Title.text = called if f.orig.size() == 1 else "%d %s" % [n, called]
	%Tab.gui_input.connect(func(ev):
		if _roll(ev): %Tab.accept_event()
		elif Look.left(ev):
			%Tab.accept_event()
			pick_form.emit(self, ev.ctrl_pressed or ev.meta_pressed, ev.shift_pressed, ev.double_click))
	%Main.gui_input.connect(_part_input.bind(%Main, main))
	%Marks.draw.connect(_marks)
	if f.orig.size() > 1:
		%Parts.columns = maxi(1, ceili((f.orig.size() - 1) / 2.0))
		for b in f.orig.slice(1):
			var p := PART.instantiate()
			p.set_meta("b", b)
			%Parts.add_child(p)
			if not Look.dress_part(p.get_node("%Picture"), b.role, view.units.side_color(f.side)):
				p.get_node("%Picture").texture = icon(b.role, Color(f.def["color"]))
			p.get_node("%Marks").draw.connect(_part_marks.bind(p, b))
			p.gui_input.connect(_part_input.bind(p, b))
	else:
		%Parts.hide()
	refresh()


## Спрайт у кольорах формації (пурпур → колір), зі спини до глядача не повертаємо: беремо ракурс в обличчя.
static func icon(role: String, col: Color, pistol := false) -> Texture2D:
	var key := role + col.to_html() + str(pistol)
	if _icons.has(key):
		return _icons[key]
	var cav := role == "cav"
	var src: Image = (RIDERS if cav else UNITS).get_image()
	if src.is_compressed():
		src.decompress()
	var r := Rect2i(0, 208 * (5 if pistol else 2), 224, 208) if cav else Rect2i(0, 160 * (10 + ROW[role]), 128, 160)
	var im := src.get_region(r)
	im.convert(Image.FORMAT_RGBA8)
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.a > 0.0 and minf(c.r, c.b) - c.g > 0.15:
				im.set_pixel(x, y, Color(col.r * (0.35 + c.r), col.g * (0.35 + c.r), col.b * (0.35 + c.r), c.a))
	im.generate_mipmaps()
	_icons[key] = ImageTexture.create_from_image(im)
	return _icons[key]


func _process(d: float) -> void:
	_t -= d
	if _t <= 0.0:
		refresh()


func _roll(ev: InputEvent) -> bool:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		wheel.emit(-1 if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 1)
		return true
	return false


## Частина: клік — лише вона, подвійний — уся формація. З одної частини формація — це вона сама.
func _part_input(ev: InputEvent, node: Control, b) -> void:
	if _roll(ev):
		node.accept_event()
		return
	if not Look.left(ev):
		return
	node.accept_event()
	var ctrl: bool = ev.ctrl_pressed or ev.meta_pressed
	if form.orig.size() == 1 or ev.double_click and not ctrl:
		pick_form.emit(self, ctrl, ev.shift_pressed, ev.double_click)
	else:
		pick_part.emit(b, ctrl or ev.shift_pressed)


## Вибрано всю формацію: і стрій, і все, що від нього відокремили.
func whole() -> bool:
	var l: Array = view.hand.whole(form)
	return not l.is_empty() and l.all(func(f): return f in view.hand.selected)


## Чи картка ще потрібна: загін живий, може зібратись, або живе бодай один відокремлений від нього.
func alive() -> bool:
	return not view.sim.phase.lost_for_good(form) or form.orig.any(func(b): return b.f != form and not view.sim.phase.lost_for_good(b.f))


## Усі живі загони цієї формації розійшлись по групах: тоді вони на картках груп.
func _all_grouped() -> bool:
	return form.orig.all(func(b): return view.sim.phase.lost_for_good(b.f) or view.hand.squad_of(b.f) > 0)


func refresh() -> void:
	_t = STEP
	if form == null or view == null or view.sim == null:
		return
	visible = alive() and not _all_grouped()
	if not visible:
		return
	var col := Color(form.def["color"])
	var on := whole()
	# вкладка: формація загалом
	var men := 0
	var spirit := 0.0
	var bond := 0.0
	var trail := 0.0
	for f in view.hand.whole(form):
		var k: int = f.men()
		men += k
		spirit += k * (f.resolve_share() if Gfx.simple else f.spirit_share())
		trail += k * view.hurt.trail(f)
		bond += k * f.bond_share()
	spirit /= maxf(1.0, men)
	bond /= maxf(1.0, men)
	trail /= maxf(1.0, men)
	if men == 0:
		men = form.men()          # усі тікають: людей однаково видно, а не «0»
	%TabBack.color = Style.INK if on else Style.PAPER_D.lerp(col, 0.40)
	%Title.modulate = Color(Style.PAPER) if on else Color.WHITE
	%Title.add_theme_color_override("font_color", Color.WHITE if on else Style.INK)
	%All.add_theme_color_override("font_color", Style.PAPER if on else Style.INK)
	%All.text = str(men) if form.orig.size() > 1 else ""
	_fit()
	_bar(%TabSpirit, spirit, Style.bar_color(spirit), trail)
	%TabBond.visible = not Gfx.simple
	_bar(%TabBond, bond, Color("#4a6f9c") if bond > 0.35 else Style.RED)
	%Tab.tooltip_text = _tip()
	# основа
	var g = main.f
	var gone: bool = main.n == 0 or view.sim.phase.lost_for_good(g) or view.hand.squad_of(g) > 0
	var dead: bool = gone or not g.active()
	var apart: bool = g != form
	%Back.color = Color("#a89c84") if dead else (Style.PAPER_D.lerp(col, 0.28) if not apart else Color("#dfe8c4"))
	%Apart.visible = apart and not dead
	%Picture.modulate.a = 0.3 if dead else 1.0
	%Men.text = str(main.n)
	%State.text = ("у групі %d" % view.hand.squad_of(g) if view.hand.squad_of(g) > 0 else "нема") if gone else g.state_label()
	var eta: float = form.late - view.sim.t
	if eta > 0.0:                    # ще надходять: картка бліда, на ній — за скільки будуть
		var s := int(eta / float(view.sim.B["PACE"]))
		%Picture.modulate.a = 0.45
		%State.text = "за %d:%02d" % [s / 60, s % 60]
	if g.saved > 0:                  # вийшли строєм: люди цілі
		%Men.text = str(g.saved)
		%State.text = "вийшли"
	_state(g.engaged or dead)
	var v: float = 0.0 if dead else (g.resolve_share() if Gfx.simple else g.spirit_share())
	_bar(%Spirit, v, Style.bar_color(v), 0.0 if dead else view.hurt.trail(g))
	_wound(0 if dead else view.hurt.lost(main))
	%Bond.visible = not Gfx.simple
	var bs: float = 0.0 if dead else clampf(main.coh / maxf(0.01, main.coh0), 0.0, 1.0)
	_bar(%Bond, bs, Color("#4a6f9c") if bs > 0.35 else Style.RED)
	%Chosen.visible = main in view.hand.parts or g in view.hand.selected and (not on or form.orig.size() == 1)
	%Marks.queue_redraw()
	%Main.tooltip_text = _tip() if form.orig.size() == 1 else _part_tip(main)
	queue_redraw()
	for p in %Parts.get_children():
		_part(p, p.get_meta("b"))


## Назва на вкладці: влазить — разом із числом людей, ні — без нього (воно в підказці), тоді дрібніше, а далі у два рядки.
func _fit() -> void:
	var font: Font = %Title.get_theme_font("font")
	var room: float = %Tab.size.x - 6.0
	var num: float = font.get_string_size(%All.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 5.0 if %All.text != "" else 0.0
	var wide := func(px: int) -> float: return font.get_string_size(%Title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 1.0
	%All.visible = num > 0.0 and wide.call(11) <= room - num
	if %All.visible:
		room -= num
	var px := 12
	while px > 10 and wide.call(px) > room:
		px -= 1
	var two: bool = wide.call(px) > room and " " in %Title.text
	%Title.autowrap_mode = TextServer.AUTOWRAP_WORD if two else TextServer.AUTOWRAP_OFF
	%Title.max_lines_visible = 2 if two else 1
	# обидва рядки мають стати над смужкою духу, інакше напис ховає другий: «Кіннота…» замість «Кіннота Гассіона»
	%Title.add_theme_constant_override("line_spacing", -6)
	%Title.offset_top = -2.0 if two else 1.0
	%Title.offset_bottom = 26.0 if two else 25.0
	if two:         # найдовше слово має влізти цілим
		while px > 8 and Array(%Title.text.split(" ")).any(func(q): return font.get_string_size(q, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 1.0 > room):
			px -= 1
	%Title.add_theme_font_size_override("font_size", px)
	%Title.offset_left = 3.0
	%Title.offset_right = -3.0 - (num if %All.visible else 0.0)


## Скільки людей утратила основа за останні секунди: «−23» поруч із їхнім числом.
func _wound(n: int) -> void:
	%Lost.visible = n > 0
	%Lost.text = "−%d" % n
	var font: Font = %Men.get_theme_font("font")
	%Lost.offset_left = %Men.offset_left + font.get_string_size(%Men.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 5.0
	%Lost.offset_right = %Lost.offset_left + 34.0


## Стан понизу картинки. «Чекають» і «стоять» не пишемо: тоді видно картинку.
func _state(red: bool) -> void:
	%StateBack.visible = not %State.text in ["чекають", "стоять"]
	%State.modulate = Style.RED if red else Color(Style.INK, 0.9)


## Вибрана вся формація — золота рамка довкола всього.
func _draw() -> void:
	if view != null and view.sim != null and form.orig.size() > 1 and whole():
		draw_rect(Rect2(Vector2(-3, -3), size + Vector2(6, 6)).intersection(Rect2(Vector2(-3, 0), size + Vector2(6, 0))), Style.GOLD, false, 4.0)


## Смужка: тло й усередині «Fill», ширина якого — частка.
## was — де смужка була мить тому: щойно втрачене ще світиться.
static func _bar(r: Control, v: float, col: Color, was := 0.0) -> void:
	var fill: ColorRect = r.get_node("Fill")
	var lag: ColorRect = r.get_node_or_null("Lag")
	if lag == null and was > v:
		lag = ColorRect.new()
		lag.name = "Lag"
		lag.color = Style.LOST
		lag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lag.anchor_bottom = 1.0
		r.add_child(lag)
	if lag != null:
		lag.visible = was > v
		lag.anchor_left = clampf(v, 0.0, 1.0)
		lag.anchor_right = clampf(was, 0.0, 1.0)
	fill.anchor_right = clampf(v, 0.0, 1.0)
	fill.color = col


func _tip() -> String:
	var now := ""
	if form.active():
		now = "Бойовий дух %d%%: %s\n\n" % [roundi(form.resolve_share() * 100.0), form.resolve_note()] if Gfx.simple else "Дух %d%%: %s\nЗгуртованість %d%%: %s\n\n" % [roundi(form.spirit_share() * 100.0), form.spirit_note(), roundi(form.bond_share() * 100.0), form.bond_note()]
	if not form.colors.is_empty():
		now += "Прапорів: %d із %d%s\n" % [form.colors_left(), form.colors.size(), "" if form.colors_won == 0 else ", узяли ворожих: %d" % form.colors_won]
	return now + "%s%s, %s\n%s" % [form.name, " (%s)" % form.def["nation"] if form.def["nation"] != "" else "", ["рекрути: дух і влучність нижчі", "звичайні вояки", "досвідчені", "ветерани: міцний дух, влучні, швидко заряджають"][form.xp] + ". Дисципліна %s: %s" % [form.disc_name(), "швидко перешиковуються й збирають стрій" if form.disc >= 0.7 else ("після удару довго збираються" if form.disc < 0.56 else "тримають лад як усі")], form.def["desc"] + ("" if form.culture.is_empty() else "\n%s, %s: %s" % [str(form.culture["captain"]).capitalize(), form.culture["music"], form.culture["note"]])]


func _part(p: Control, b) -> void:
	var g = b.f
	var gone: bool = b.n == 0 or view.sim.phase.lost_for_good(g) or view.hand.squad_of(g) > 0
	# місце лишаємо порожнім, щоб сусідні частини не перестрибували під курсором
	p.modulate.a = 0.0 if gone else 1.0
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE if gone else Control.MOUSE_FILTER_STOP
	if gone:
		return
	var apart: bool = g != form
	p.get_node("%Back").color = Style.PAPER if not apart else Color("#dfe8c4")
	p.get_node("%Apart").visible = apart
	p.get_node("%Men").text = str(b.n)
	p.get_node("%Men").modulate = Style.RED if g.engaged else Style.INK
	var v: float = g.resolve_share() if Gfx.simple else g.spirit_share()
	_bar(p.get_node("%Spirit"), v, Style.bar_color(v))
	p.get_node("%Chosen").visible = b in view.hand.parts or g in view.hand.selected and not whole()
	p.get_node("%Marks").queue_redraw()
	p.tooltip_text = _part_tip(b)


func _part_tip(b) -> String:
	var g = b.f
	var apart: bool = g != form
	var st: String = "окремий загін: " + g.state_label() if apart else ("б'ють указану ціль: %s, %s" % [b.mark.f.name, str(view.sim.FORMS["_parts"][b.mark.role]["name"]).to_lower() if view.sim.FORMS["_parts"].has(b.mark.role) else "весь загін"] if b.mark != null else ("у строї. Покажи ворога правою: близького битимуть зі строю, до далекого підуть окремим загоном" if b.role in ["shot", "musket"] else "у строї. Вибери й дай наказ — відокремиться"))
	return "%s, %d із %d%s\n%s" % [view.sim.FORMS["_parts"][b.role]["name"], b.n, b.n0, ", набоїв %d" % b.ammo if b.is_shooter() else "", st] + "\nПодвійний клік — уся формація."


# ---------- Дрібні значки поверх картки ----------

func _marks() -> void:
	var m: Control = %Marks
	var f := get_theme_font("font", "Label")
	var w: float = m.size.x
	if form == null or main.n == 0:
		return
	# капітан, музика: сірі — полягли
	for i in (2 if not form.culture.is_empty() else 0):
		var who: String = ["captain", "music"][i]
		var ok: bool = form.orig[0].crew.has(who) and form.orig[0].crew[who].n > 0
		var q := Vector2(10, 12 + i * 15)
		var cc := Color(Style.INK, 0.95) if ok else Color(Style.RED, 0.8)
		var t := Look.tex("icons/" + who)
		if own and %Picture.material == null:      # на силуеті тло те саме, що й без картинки: світлий кружок під значком лише муляє
			m.draw_circle(q, 8.0, Color(Style.PAPER, 0.85))
		if t != null:
			m.draw_texture_rect(t, Look.fit(t, Rect2(q - Vector2(7, 7), Vector2(14, 14))), false, Color.WHITE if ok else Color(1, 0.4, 0.35, 0.8))
		elif i == 0:
			m.draw_arc(q + Vector2(0, 2), 5.0, PI, TAU, 9, cc, 2.0, true)
			m.draw_line(q + Vector2(-7, 2), q + Vector2(7, 2), cc, 2.0, true)
			m.draw_line(q + Vector2(2, -3), q + Vector2(8, -6), Style.GOLD.darkened(0.2) if ok else cc, 2.5, true)
		else:
			m.draw_rect(Rect2(q - Vector2(5, 4), Vector2(10, 8)), cc, false, 2.0)
			m.draw_line(q + Vector2(-5, -4), q + Vector2(5, 4), cc, 1.3, true)
			m.draw_line(q + Vector2(5, -4), q + Vector2(-5, 4), cc, 1.3, true)
		if not ok:
			m.draw_line(q + Vector2(-7, 6), q + Vector2(7, -6), Style.RED, 2.0, true)
	# нашивки: досвід
	for i in form.xp - 1:
		var q := Vector2(w - 10, 73 - i * 5)
		m.draw_polyline(PackedVector2Array([q + Vector2(-6, -3), q, q + Vector2(6, -3)]), Color("#8a5a12"), 2.5, true)
	# прапори: несуть, лежить (блимає), забрали
	for i in form.colors.size():
		var s = form.colors[i]
		var q := Vector2(w - 11, 5 + i * 14)
		if form.colors.size() < 2 and s.flag_s == 0 or s.flag_s == 1 and int(Time.get_ticks_msec() / 300) % 2 == 0:
			continue
		var pc := Color(Style.INK, 0.9) if s.flag_s == 0 else Style.RED
		m.draw_line(q, q + Vector2(0, 13), pc, 1.6, true)
		if s.flag_s == 2:
			m.draw_line(q + Vector2(-3, 1), q + Vector2(6, 9), Style.RED, 1.8, true)
			m.draw_line(q + Vector2(6, 1), q + Vector2(-3, 9), Style.RED, 1.8, true)
		else:
			m.draw_colored_polygon(PackedVector2Array([q, q + Vector2(8, 3.5), q + Vector2(0, 7)]), Color(form.def["flag"][0]))
			m.draw_polyline(PackedVector2Array([q, q + Vector2(8, 3.5), q + Vector2(0, 7)]), pc, 1.2, true)
	if form.xp == 0:
		m.draw_string(f, Vector2(w - 34, 71), "рекр.", HORIZONTAL_ALIGNMENT_RIGHT, 31, 9, Style.RED)
	if form.led:
		m.draw_string(f, Vector2(3, 48), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a8741a"))
	var g: int = view.hand.group_of(form)
	if form.orig.size() == 1 and num > 0:
		m.draw_circle(Vector2(w - 9, 38), 7.5, Style.INK)
		m.draw_string(f, Vector2(w - 18, 42), str(num), HORIZONTAL_ALIGNMENT_CENTER, 18, 11, Style.PAPER)
	if g > 0 and view.hand.squad_of(form) == 0:      # на картці групи номер уже стоїть у вкладці
		m.draw_circle(Vector2(10, 42), 7.5, Style.INK)
		m.draw_string(f, Vector2(1, 46), str(g), HORIZONTAL_ALIGNMENT_CENTER, 18, 12, Style.GOLD)
	if main.is_shooter() or main.pistol:
		_ammo(m, Vector2(w - 6, 5) if form.colors.size() < 2 else Vector2(19, 5), form.orig[0], 22.0)


func _part_marks(p: Control, b) -> void:
	var m: Control = p.get_node("%Marks")
	if b.n == 0:
		return
	if b.role == "lightgun" and Look.tex("cards/part_lightgun") == null:
		m.draw_circle(Vector2(11, 24), 5, Style.INK, false, 2.0)
		m.draw_line(Vector2(9, 21), Vector2(28, 15), Style.INK, 4.0)
	if b.is_shooter():
		_ammo(m, Vector2(3, 5), b, 22.0)
	if b.mark != null:           # указана ціль
		var c := Vector2(m.size.x - 10, 11)
		m.draw_circle(c, 7.5, Color(Style.PAPER, 0.9))
		m.draw_arc(c, 5.0, 0, TAU, 16, Style.RED, 1.8, true)
		for d in [Vector2(1, 0), Vector2(0, 1)]:
			m.draw_line(c - d * 7.5, c + d * 7.5, Style.RED, 1.4, true)


## Набої: стовпчик, що тане; порожній — червоний.
func _ammo(m: Control, p: Vector2, b, h := 24.0) -> void:
	var v := clampf(float(b.ammo) / maxf(1.0, b.ammo0), 0.0, 1.0)
	m.draw_rect(Rect2(p, Vector2(4, h)), Color(Style.RED, 0.9) if v <= 0.0 else Color(Style.INK, 0.22))
	m.draw_rect(Rect2(p + Vector2(0, h * (1.0 - v)), Vector2(4, h * v)), Style.RED if v < 0.25 else Color("#4a4036"))

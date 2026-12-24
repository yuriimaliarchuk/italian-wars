extends Container
## Картка формації. Вигляд — у scenes/card.tscn і scenes/card_part.tscn (розміри, місця, шрифти), тут лише наповнення.
## Картинка: ui/cards/<pic битви>.png, далі <рід загону>.png, далі <рід військ>.png, а нема — намальований боєць (ІНТЕРФЕЙС.md).

signal pick_form(card, ctrl, shift, dbl)
signal pick_part(b, add)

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
var view
var own := false                # картинка своя, а не намальована
var _t := 0.0


func setup(f, n: int, v) -> void:
	form = f
	num = n
	view = v
	var role: String = "cav" if f.is_cav() else ("gun" if f.is_guns() else "officer")
	var core: String = f.core_role() if f.core_role() != "" else f.orig[0].role
	var pic := Look.first(["cards/" + str(f.pic), "cards/" + f.type, "cards/" + ("general" if f.is_gen else core)] if f.pic != "" else ["cards/" + f.type, "cards/" + ("general" if f.is_gen else core)])
	own = pic != null
	%Picture.texture = pic if own else icon(role, Color(f.def["color"]), f.orig[0].pistol)
	if own:
		%Picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	%Title.text = "%d %s" % [n, f.def.get("card", f.name) if f.name == f.def["name"] else f.name]
	%Main.gui_input.connect(func(ev):
		if Look.left(ev):
			%Main.accept_event()
			pick_form.emit(self, ev.ctrl_pressed or ev.meta_pressed, ev.shift_pressed, ev.double_click))
	%Marks.draw.connect(_marks)
	if f.orig.size() > 1:
		%Parts.columns = ceili(f.orig.size() / 2.0)
		for b in f.orig:
			var p := PART.instantiate()
			p.set_meta("b", b)
			%Parts.add_child(p)
			var t := Look.tex("cards/part_" + b.role)
			p.get_node("%Picture").texture = t if t != null else icon(b.role, Color(f.def["color"]))
			p.get_node("%Marks").draw.connect(_part_marks.bind(p, b))
			p.gui_input.connect(func(ev):
				if Look.left(ev):
					p.accept_event()
					pick_part.emit(b, ev.ctrl_pressed or ev.meta_pressed or ev.shift_pressed))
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


## Чи картка ще потрібна: загін живий, може зібратись, або живе бодай один відокремлений від нього.
func alive() -> bool:
	return not view.sim.lost_for_good(form) or form.orig.any(func(b): return b.f != form and not view.sim.lost_for_good(b.f))


func refresh() -> void:
	_t = STEP
	if form == null or view == null or view.sim == null:
		return
	visible = alive()
	if not visible:
		return
	var col := Color(form.def["color"])
	var dead: bool = not form.active()
	%Back.color = Color("#a89c84") if dead else Style.PAPER_D.lerp(col, 0.28)
	%Picture.modulate.a = 0.35 if dead else 1.0
	%Men.text = str(form.men())
	%State.text = form.state_label()
	%State.modulate = Style.RED if form.engaged or dead else Color(Style.INK, 0.75)
	var v: float = 0.0 if dead else (form.resolve_share() if Gfx.simple else form.spirit_share())
	_bar(%Spirit, v, Style.bar_color(v))
	%Bond.visible = not Gfx.simple
	var bs: float = 0.0 if dead else form.bond_share()
	_bar(%Bond, bs, Color("#4a6f9c") if bs > 0.35 else Style.RED)
	%Chosen.visible = form in view.selected
	%Marks.queue_redraw()
	%Main.tooltip_text = _tip()
	for p in %Parts.get_children():
		_part(p, p.get_meta("b"))


## Смужка: тло й усередині «Fill», ширина якого — частка.
static func _bar(r: Control, v: float, col: Color) -> void:
	var fill: ColorRect = r.get_node("Fill")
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
	var gone: bool = b.n == 0 or view.sim.lost_for_good(g)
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
	p.get_node("%Chosen").visible = b in view.parts or (apart and g in view.selected)
	p.get_node("%Marks").queue_redraw()
	var st: String = "окремий загін: " + g.state_label() if apart else ("б'ють указану ціль: %s, %s" % [b.mark.f.name, str(view.sim.FORMS["_parts"][b.mark.role]["name"]).to_lower() if view.sim.FORMS["_parts"].has(b.mark.role) else "весь загін"] if b.mark != null else ("у строї. Покажи ворога правою: близького битимуть зі строю, до далекого підуть окремим загоном" if b.role in ["shot", "musket"] else "у строї. Вибери й дай наказ — відокремиться"))
	p.tooltip_text = "%s, %d із %d%s\n%s" % [view.sim.FORMS["_parts"][b.role]["name"], b.n, b.n0, ", набоїв %d" % b.ammo if b.is_shooter() else "", st]


# ---------- Дрібні значки поверх картки ----------

func _marks() -> void:
	var m: Control = %Marks
	var f := get_theme_font("font", "Label")
	var w: float = m.size.x
	if form == null or not form.active():
		return
	# капітан, музика: сірі — полягли
	for i in (2 if not form.culture.is_empty() else 0):
		var who: String = ["captain", "music"][i]
		var ok: bool = form.orig[0].crew.has(who) and form.orig[0].crew[who].n > 0
		var q := Vector2(12, 28 + i * 15)
		var cc := Color(Style.INK, 0.95) if ok else Color(Style.RED, 0.8)
		var t := Look.tex("icons/" + who)
		if own:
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
		var q := Vector2(w - 14, 76 - i * 6)
		m.draw_polyline(PackedVector2Array([q + Vector2(-6, -3), q, q + Vector2(6, -3)]), Color("#8a5a12"), 2.5, true)
	# прапори: несуть, лежить (блимає), забрали
	for i in form.colors.size():
		var s = form.colors[i]
		var q := Vector2(w - 10 - i * 12, 23)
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
		m.draw_string(f, Vector2(w - 44, 80), "рекрути", HORIZONTAL_ALIGNMENT_RIGHT, 40, 9, Style.RED)
	if form.led:
		m.draw_string(f, Vector2(6, 80), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#a8741a"))
	var g: int = view.group_of(form)
	if g > 0:
		m.draw_circle(Vector2(w - 13, 48), 9.0, Style.INK)
		m.draw_string(f, Vector2(w - 22, 52), str(g), HORIZONTAL_ALIGNMENT_CENTER, 18, 12, Style.GOLD)
	if form.orig.size() == 1 and (form.orig[0].is_shooter() or form.orig[0].pistol):
		_ammo(m, Vector2(w - 9, 40) if own else Vector2(6, 48), form.orig[0])


func _part_marks(p: Control, b) -> void:
	var m: Control = p.get_node("%Marks")
	if b.n == 0:
		return
	if b.role == "lightgun" and Look.tex("cards/part_lightgun") == null:
		m.draw_circle(Vector2(12, 34), 6, Style.INK, false, 2.0)
		m.draw_line(Vector2(10, 30), Vector2(30, 24), Style.INK, 4.0)
	if b.is_shooter():
		_ammo(m, Vector2(3, 7), b)
	if b.mark != null:           # указана ціль
		var c := Vector2(m.size.x - 10, 11)
		m.draw_circle(c, 7.5, Color(Style.PAPER, 0.9))
		m.draw_arc(c, 5.0, 0, TAU, 16, Style.RED, 1.8, true)
		for d in [Vector2(1, 0), Vector2(0, 1)]:
			m.draw_line(c - d * 7.5, c + d * 7.5, Style.RED, 1.4, true)


## Набої: стовпчик, що тане; порожній — червоний.
func _ammo(m: Control, p: Vector2, b) -> void:
	var h := 30.0
	var v := clampf(float(b.ammo) / maxf(1.0, b.ammo0), 0.0, 1.0)
	m.draw_rect(Rect2(p, Vector2(4, h)), Color(Style.RED, 0.9) if v <= 0.0 else Color(Style.INK, 0.22))
	m.draw_rect(Rect2(p + Vector2(0, h * (1.0 - v)), Vector2(4, h * v)), Style.RED if v < 0.25 else Color("#4a4036"))

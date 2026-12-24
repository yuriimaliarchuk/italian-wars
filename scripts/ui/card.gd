extends Control
## Картка формації: ліворуч командир (вся формація), праворуч — картки її частин. Частину можна вибрати
## окремо: перший же наказ відокремить її. Відокремлений загін лишається тут, із зеленою смужкою.

signal pick_form(f)
signal pick_part(b)

const Style := preload("res://scripts/ui/style.gd")
const UNITS := preload("res://assets/battle/units.png")
const RIDERS := preload("res://assets/battle/riders.png")
const ROW := {"pike": 0, "shot": 1, "musket": 1, "sword": 2, "halberd": 3, "gun": 1, "lightgun": 1, "officer": 3}
const BIG := Vector2(104, 112)
const SMALL := Vector2(46, 54)

static var _icons := {}

var form
var num := 0
var view
var _cols := 0


func setup(f, n: int, v) -> void:
	form = f
	num = n
	view = v
	_cols = 0 if f.orig.size() < 2 else ceili(f.orig.size() / 2.0)
	custom_minimum_size = Vector2(BIG.x + _cols * (SMALL.x + 4), BIG.y)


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


func _slot(i: int) -> Rect2:
	return Rect2(Vector2(BIG.x + 4 + (i % _cols) * (SMALL.x + 4), (i / _cols) * (SMALL.y + 4)), SMALL)


func _process(_d: float) -> void:
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		for i in (form.orig.size() if _cols > 0 else 0):
			if _slot(i).has_point(ev.position):
				pick_part.emit(form.orig[i])
				return
		if ev.position.x < BIG.x:
			pick_form.emit(form)


func _get_tooltip(at: Vector2) -> String:
	for i in (form.orig.size() if _cols > 0 else 0):
		if _slot(i).has_point(at):
			var b = form.orig[i]
			var st: String = "окремий загін: " + b.f.state_label() if b.f != form else "у строї. Вибери й дай наказ — відокремиться"
			return "%s, %d із %d%s\n%s" % [view.sim.FORMS["_parts"][b.role]["name"], b.n, b.n0, ", набоїв %d" % b.ammo if b.is_shooter() else "", st]
	var now := "" if not form.active() else "Дух %d%%: %s\nЗгуртованість %d%%: %s\n\n" % [roundi(form.spirit_share() * 100.0), form.spirit_note(), roundi(form.bond_share() * 100.0), form.bond_note()]
	return now + "%s%s, %s\n%s" % [form.name, " (%s)" % form.def["nation"] if form.def["nation"] != "" else "", ["рекрути: дух і влучність нижчі", "звичайні вояки", "досвідчені", "ветерани: міцний дух, влучні, швидко заряджають"][form.xp] + ". Дисципліна %s: %s" % [form.disc_name(), "швидко перешиковуються й збирають стрій" if form.disc >= 0.7 else ("після удару довго збираються" if form.disc < 0.56 else "тримають лад як усі")], form.def["desc"] + ("" if form.culture.is_empty() else "\n%s, %s: %s" % [str(form.culture["captain"]).capitalize(), form.culture["music"], form.culture["note"]])]


func _draw() -> void:
	if form == null:
		return
	var f := get_theme_font("font", "Label")
	var col := Color(form.def["color"])
	var dead: bool = not form.active()
	var big := Rect2(Vector2.ZERO, BIG)
	draw_rect(big, Color("#a89c84") if dead else Style.PAPER_D.lerp(col, 0.28))
	var role: String = "cav" if form.is_cav() else ("gun" if form.is_guns() else "officer")
	draw_texture_rect(icon(role, col, form.orig[0].pistol), Rect2(BIG.x / 2 - 34, 18, 68, 68) if role == "cav" else Rect2(BIG.x / 2 - 27, 18, 54, 68), false, Color(1, 1, 1, 0.35 if dead else 1.0))
	draw_rect(Rect2(0, 0, BIG.x, 18), Color(Style.PAPER, 0.92))
	draw_string(f, Vector2(5, 14), "%d %s" % [num, form.def.get("card", form.name) if form.name == form.def["name"] else form.name], HORIZONTAL_ALIGNMENT_LEFT, BIG.x - 8, 12, Style.INK)
	draw_rect(Rect2(0, 84, BIG.x, BIG.y - 84), Color(Style.PAPER, 0.92))
	draw_string(f, Vector2(5, 96), "%d" % form.men(), HORIZONTAL_ALIGNMENT_LEFT, 36, 12, Style.INK)
	draw_string(f, Vector2(34, 96), form.state_label(), HORIZONTAL_ALIGNMENT_RIGHT, BIG.x - 39, 11, Style.RED if form.engaged or dead else Color(Style.INK, 0.75))
	_bar(Rect2(5, 100, BIG.x - 10, 4), clampf(form.morale / form.morale0, 0.0, 1.0) if not dead else 0.0)
	# згуртованість — синя, щоб не плутати з духом; розсипаються — червоніє
	var bs: float = form.bond_share() if not dead else 0.0
	draw_rect(Rect2(5, 106, BIG.x - 10, 3), Color(Style.INK, 0.25))
	draw_rect(Rect2(5, 106, (BIG.x - 10) * bs, 3), Color("#4a6f9c") if bs > 0.35 else Style.RED)
	# капітан і музика: сірі — полягли
	for i in (2 if not form.culture.is_empty() and not dead else 0):
		var who: String = ["captain", "music"][i]
		var ok: bool = form.orig[0].crew.has(who) and form.orig[0].crew[who].n > 0
		var q := Vector2(12, 28 + i * 15)
		var cc := Color(Style.INK, 0.95) if ok else Color(Style.RED, 0.8)
		if i == 0:
			draw_arc(q + Vector2(0, 2), 5.0, PI, TAU, 9, cc, 2.0, true)
			draw_line(q + Vector2(-7, 2), q + Vector2(7, 2), cc, 2.0, true)
			draw_line(q + Vector2(2, -3), q + Vector2(8, -6), Style.GOLD.darkened(0.2) if ok else cc, 2.5, true)
		else:
			draw_rect(Rect2(q - Vector2(5, 4), Vector2(10, 8)), cc, false, 2.0)
			draw_line(q + Vector2(-5, -4), q + Vector2(5, 4), cc, 1.3, true)
			draw_line(q + Vector2(5, -4), q + Vector2(-5, 4), cc, 1.3, true)
		if not ok:
			draw_line(q + Vector2(-7, 6), q + Vector2(7, -6), Style.RED, 2.0, true)
	# нашивки: досвід
	for i in form.xp - 1:
		var q := Vector2(BIG.x - 14, 76 - i * 6)
		draw_polyline(PackedVector2Array([q + Vector2(-6, -3), q, q + Vector2(6, -3)]), Color("#8a5a12"), 2.5, true)
	if form.xp == 0 and not dead:
		draw_string(f, Vector2(BIG.x - 44, 80), "рекрути", HORIZONTAL_ALIGNMENT_RIGHT, 40, 9, Style.RED)
	if form.led and not dead:
		draw_string(f, Vector2(6, 80), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#a8741a"))
	var g: int = view.group_of(form)
	if g > 0:
		# значок групи
		draw_circle(Vector2(BIG.x - 13, 30), 9.0, Style.INK)
		draw_string(f, Vector2(BIG.x - 22, 34), str(g), HORIZONTAL_ALIGNMENT_CENTER, 18, 12, Style.GOLD)
	draw_rect(big, Style.GOLD if form in view.selected else Style.INK, false, 4.0 if form in view.selected else 1.5)
	if _cols == 0:
		if not dead and (form.orig[0].is_shooter() or form.orig[0].pistol):
			_ammo(Vector2(6, 48), form.orig[0])
		return
	for i in form.orig.size():
		_part(f, _slot(i), form.orig[i], col)


func _part(f: Font, r: Rect2, b, col: Color) -> void:
	var g = b.f
	var gone: bool = b.n == 0 or not g.active()
	var apart: bool = g != form
	draw_rect(r, Color("#a89c84") if gone else (Style.PAPER if not apart else Color("#dfe8c4")))
	draw_texture_rect(icon(b.role, col), Rect2(r.position + Vector2(7, 1), Vector2(32, 40)), false, Color(1, 1, 1, 0.3 if gone else 1.0))
	if b.role == "lightgun":
		draw_circle(r.position + Vector2(12, 34), 6, Style.INK, false, 2.0)
		draw_line(r.position + Vector2(10, 30), r.position + Vector2(30, 24), Style.INK, 4.0)
	draw_string(f, r.position + Vector2(3, 47), str(b.n), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6, 11, Style.INK if not g.engaged else Style.RED)
	if b.is_shooter() and not gone:
		_ammo(r.position + Vector2(3, 7), b)
	_bar(Rect2(r.position + Vector2(3, 50), Vector2(r.size.x - 6, 2.5)), clampf(g.morale / g.morale0, 0.0, 1.0) if not gone else 0.0)
	if apart and not gone:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Style.GREEN)
	var on: bool = b in view.parts or (apart and g in view.selected)
	draw_rect(r, Color("#4fa060") if b in view.parts else (Style.GOLD if on else Style.INK), false, 3.5 if on else 1.0)


## Набої: стовпчик, що тане; порожній — червоний.
func _ammo(p: Vector2, b) -> void:
	var h := 30.0
	var v := clampf(float(b.ammo) / maxf(1.0, b.ammo0), 0.0, 1.0)
	draw_rect(Rect2(p, Vector2(4, h)), Color(Style.RED, 0.9) if v <= 0.0 else Color(Style.INK, 0.22))
	draw_rect(Rect2(p + Vector2(0, h * (1.0 - v)), Vector2(4, h * v)), Style.RED if v < 0.25 else Color("#4a4036"))


func _bar(r: Rect2, v: float) -> void:
	draw_rect(r, Color(Style.INK, 0.25))
	draw_rect(Rect2(r.position, Vector2(r.size.x * v, r.size.y)), Style.bar_color(v))

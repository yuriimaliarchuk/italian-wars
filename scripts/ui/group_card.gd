extends "res://scripts/ui/card.gd"
## Картка групи гравця (G): велика — головний загін, малі — решта. Головний — найчисельніший, а за майже рівної сили — досвідченіший;
## гравець може обрати його сам правою кнопкою на малій картці. Сцена та сама, що й у картки формації.
## Вкладка — уся група, картка — лише цей загін.

var k := 0                       # номер групи
var _now: Array = []             # склад, за яким картку складено

## Як звуться кілька однакових: за частиною, коли загін з одних пік чи мушкетів, або за формацією.
const MANY := {"pike": "Пікінери", "shot": "Аркебузири", "musket": "Мушкетери", "sword": "Мечники", "halberd": "Алебардники", "lightgun": "Легкі гармати",
	"tercio": "Терції", "colunela": "Колунели", "battaglia": "Баталії", "landsknecht": "Ландскнехти", "gascons": "Гасконці", "brigade": "Бригади", "dutch": "Батальйони",
	"cuirassiers": "Кірасири", "swedes": "Шведська кіннота", "dragoons": "Драгуни", "forlorn": "Забуті", "musketeers": "Мушкетери", "gendarmes": "Жандарми", "reiters": "Рейтари", "mounted_arquebus": "Кінні аркебузири", "stradiots": "Страдіоти", "ginetes": "Хінети", "light_horse": "Легка кіннота",
	"croats": "Хорвати", "crossbows": "Арбалетники", "italians": "Італійці", "condottieri": "Кондотьєри", "mounted_crossbows": "Кінні арбалетники", "provisionati": "Провізіонати"}


## Назва групи за складом. Полководець на назву не впливає.
static func title_of(list: Array) -> String:
	var cav := func(f) -> bool: return f.orig[0].role == "cav"
	var guns := func(f) -> bool: return f.orig[0].role in ["gun", "lightgun"]
	var l: Array = list.filter(func(f): return not f.is_gen)
	if l.is_empty():
		return "Почет"
	if l.all(guns):
		return "Артилерія"
	var kinds := {}
	for f in l:
		var roles := {}
		for b in f.orig:
			roles[b.role] = true
		kinds[roles.keys()[0] if roles.size() == 1 and not cav.call(f) else (f.unit if f.type != "part" and MANY.has(f.unit) else f.type)] = true
	if kinds.size() == 1 and MANY.has(kinds.keys()[0]):
		return MANY[kinds.keys()[0]]
	if l.all(cav):
		return "Кіннота"
	if l.any(func(f): return cav.call(f) or guns.call(f)):
		return "Змішаний загін"
	return "Стрільці" if kinds.keys().all(func(q): return q in ["shot", "musket"]) else "Піхотний полк"


func setup_group(n: int, v) -> void:
	k = n
	view = v
	%Tab.gui_input.connect(func(ev):
		if _roll(ev): %Tab.accept_event()
		elif Look.left(ev):
			%Tab.accept_event()
			_pick(null, ev))
	%Main.gui_input.connect(func(ev):
		if _roll(ev): %Main.accept_event()
		elif Look.left(ev):
			%Main.accept_event()
			_pick(form, ev))
	%Marks.draw.connect(_marks)
	refresh()


func _pick(f, ev: InputEventMouseButton) -> void:
	var add: bool = ev.ctrl_pressed or ev.meta_pressed or ev.shift_pressed
	var all: Array = view.hand.squad(k).filter(func(g): return g.active())
	if f == null or ev.double_click and not add:
		if not add and not all.is_empty() and all.size() == view.hand.selected.size() and whole():
			view.lens.target = all[0].c
		if add and whole():
			view.hand.select(view.hand.selected.filter(func(g): return not g in all))
		else:
			view.hand.select(all, add)
	else:
		view.hand.select([f], add)


## Скласти картку наново: змінився головний або хтось пішов.
func _build(list: Array) -> void:
	_now = list
	form = list[0]
	main = form.blocks[0] if not form.blocks.is_empty() else form.orig[0]
	var role: String = "officer" if form.is_gen and main.role != "cav" else main.role
	var pic := Look.first((["cards/" + str(form.pic)] if form.pic != "" else []) + ["cards/" + form.unit, "cards/" + form.type, "cards/" + ("general" if form.is_gen else main.role)])
	own = pic != null
	%Picture.texture = pic if own else icon(role, Color(form.def["color"]), main.pistol)
	%Picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if own else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	%Picture.material = null
	if own:
		Look.dress(%Picture, pic, view.units.side_color(form.side))
	for p in %Parts.get_children():
		%Parts.remove_child(p)
		p.queue_free()
	%Parts.columns = maxi(1, ceili((list.size() - 1) / 2.0))
	for g in list.slice(1):
		var p := PART.instantiate()
		var b = g.blocks[0] if not g.blocks.is_empty() else g.orig[0]
		p.set_meta("f", g)
		%Parts.add_child(p)
		if not Look.dress_part(p.get_node("%Picture"), b.role, view.units.side_color(g.side)):
			p.get_node("%Picture").texture = icon("officer" if g.is_gen and b.role != "cav" else b.role, Color(g.def["color"]), b.pistol)
		p.get_node("%Marks").draw.connect(_small_marks.bind(p, g))
		p.gui_input.connect(func(ev):
			if _roll(ev): p.accept_event()
			elif Look.left(ev):
				p.accept_event()
				_pick(g, ev)
			elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				p.accept_event()
				view.hand.lead[k] = g
				view.changed.emit())


func whole() -> bool:  # override
	var l: Array = view.hand.squad(k).filter(func(f): return f.active())
	return not l.is_empty() and l.all(func(f): return f in view.hand.selected)


func refresh() -> void:  # override
	_t = STEP
	if view == null or view.sim == null:
		return
	var list: Array = view.hand.squad(k)
	visible = list.size() > 1
	if not visible:
		return
	if list != _now:
		_build(list)
	var on := whole()
	var men := 0
	var spirit := 0.0
	var bond := 0.0
	for f in list:
		var m: int = f.men() if f.active() else 0
		men += m
		spirit += m * (f.resolve_share() if Gfx.simple else f.spirit_share())
		bond += m * f.bond_share()
	spirit /= maxf(1.0, men)
	bond /= maxf(1.0, men)
	%TabBack.color = Style.INK if on else Style.PAPER_D.lerp(Style.GOLD, 0.55)
	%Title.text = "%d %s" % [k, title_of(list)]
	%Title.modulate = Color(Style.PAPER) if on else Color.WHITE
	%Title.add_theme_color_override("font_color", Color.WHITE if on else Style.INK)
	%All.add_theme_color_override("font_color", Style.PAPER if on else Style.INK)
	%All.text = str(men)
	_fit()
	_bar(%TabSpirit, spirit, Style.bar_color(spirit))
	%TabBond.visible = not Gfx.simple
	_bar(%TabBond, bond, Color("#4a6f9c") if bond > 0.35 else Style.RED)
	%Tab.tooltip_text = "%s, %d людей.\nГрупа %d: %s.\nКлавіша %d — вибрати всю, G — розпустити.\nПрава кнопка на малій картці — зробити той загін головним." % [title_of(list), men, k, ", ".join(list.map(func(f): return "%s (%d)" % [f.name, f.men()])), k]
	var dead: bool = not form.active()
	%Back.color = Color("#a89c84") if dead else Style.PAPER_D.lerp(Color(form.def["color"]), 0.28)
	%Apart.visible = false
	%Picture.modulate.a = 0.3 if dead else 1.0
	%Men.text = str(form.men())
	%State.text = form.state_label()
	_state(form.engaged or dead)
	var v: float = 0.0 if dead else (form.resolve_share() if Gfx.simple else form.spirit_share())
	_bar(%Spirit, v, Style.bar_color(v), 0.0 if dead else view.hurt.trail(form))
	_wound(0 if dead else form.blocks.reduce(func(a, b): return a + view.hurt.lost(b), 0))
	%Bond.visible = not Gfx.simple
	_bar(%Bond, 0.0 if dead else form.bond_share(), Color("#4a6f9c") if form.bond_share() > 0.35 else Style.RED)
	%Chosen.visible = form in view.hand.selected and not on
	%Main.tooltip_text = "Головний у групі.\n" + _tip()
	%Marks.queue_redraw()
	queue_redraw()
	for p in %Parts.get_children():
		var g = p.get_meta("f")
		var down: bool = not g.active()
		p.modulate.a = 0.45 if down else 1.0
		p.get_node("%Back").color = Style.PAPER_D.lerp(Color(g.def["color"]), 0.28)
		p.get_node("%Men").text = str(g.men())
		p.get_node("%Men").modulate = Style.RED if g.engaged or down else Style.INK
		var s: float = 0.0 if down else (g.resolve_share() if Gfx.simple else g.spirit_share())
		_bar(p.get_node("%Spirit"), s, Style.bar_color(s), 0.0 if down else view.hurt.trail(g))
		p.get_node("%Chosen").visible = g in view.hand.selected and not on
		p.get_node("%Marks").queue_redraw()
		p.tooltip_text = "%s, %d людей · %s\nПрава кнопка — зробити головним." % [g.name, g.men(), g.state_label()]


func _draw() -> void:  # override
	if view != null and view.sim != null and whole():
		draw_rect(Rect2(Vector2(-3, 0), size + Vector2(6, 0)), Style.GOLD, false, 4.0)


## Досвід і набої — щоб видно було, хто бувалий.
func _small_marks(p: Control, g) -> void:
	var m: Control = p.get_node("%Marks")
	for i in g.xp - 1:
		var q := Vector2(m.size.x - 7, 22 - i * 5)
		m.draw_polyline(PackedVector2Array([q + Vector2(-4, -2), q, q + Vector2(4, -2)]), Color("#8a5a12"), 1.8, true)
	if not g.blocks.is_empty() and g.blocks[0].is_shooter():
		_ammo(m, Vector2(3, 5), g.blocks[0], 22.0)

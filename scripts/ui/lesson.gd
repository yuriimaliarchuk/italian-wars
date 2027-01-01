class_name Lesson
extends PanelContainer
## Навчальна битва (data/battles/lesson.json): підказка просить щось зробити, чекає, доки це справді станеться, і веде далі.
## Ворог сам не воює ("still" у битві): хто й коли рушає, вирішують кроки — звичайними наказами через sim.cmd.

const KEY := "lesson"
const INK := Color("#2a1c10")

var view: BattleView
var at := -1
var was := {}                 # як було на початку кроку: з цим порівнюємо
var _ok := -1.0               # щойно вийшло: мить тішимось і йдемо далі
var _title: Label
var _text: RichTextLabel
var _next: Button
var _ring: MeshInstance3D


static func open(hud: Control, v: BattleView) -> Lesson:
	var l := Lesson.new()
	l.name = "Lesson"
	l.view = v
	hud.add_child(l)
	l._build()
	l.go(0)
	return l


func _build() -> void:
	_paper()
	custom_minimum_size.x = 400
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_right = -14
	offset_left = -414
	offset_top = -250
	offset_bottom = -250
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	_title = Label.new()
	_title.add_theme_color_override("font_color", INK)
	_title.add_theme_font_size_override("font_size", 20)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_color_override("default_color", INK)
	v.add_child(_text)
	_next = Button.new()
	_next.focus_mode = Control.FOCUS_NONE
	_next.size_flags_horizontal = Control.SIZE_SHRINK_END
	_next.pressed.connect(func(): Snd.play("click"); go(at + 1))
	v.add_child(_next)
	_ring = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 11.0
	t.outer_radius = 12.2
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#ffc93a")
	t.material = m
	_ring.mesh = t
	_ring.scale.y = 0.25
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.hide()
	view.add_child(_ring)


## Папір у латунній рамці, як «Керування».
func _paper() -> void:
	var e := StyleBoxFlat.new()
	e.bg_color = Color("#efe0b9")
	e.border_color = Color("#8a5a1c")
	e.set_border_width_all(3)
	e.set_corner_radius_all(4)
	e.set_content_margin_all(16)
	e.shadow_color = Color(0, 0, 0, 0.35)
	e.shadow_size = 6
	add_theme_stylebox_override("panel", e)


func _f(side: int, unit: String):
	for f in view.sim.forms:
		if f.side == side and f.unit == unit and f.parent == null:
			return f
	return null


const SPOT := Vector2(0, 62)          # куди ведемо піхоту

## Кроки: назва, що зробити, коли вийшло; "start" — що стається на полі, коли крок почався.
func steps() -> Array:
	var s = view.sim
	var foot = _f(0, "colunela")
	var guns = _f(0, "arquebus")
	var horse = _f(0, "gendarmes")
	var e_horse = _f(1, "gendarmes")
	var e_shot = _f(1, "crossbows")
	var e_foot = _f(1, "gascons")
	return [
		{"t": "1. Озирнись", "x": "Камера: [b]W A S D[/b] — рухати, [b]колесо[/b] — ближче й далі, [b]Q E[/b] — обертати.\nПідлети до своїх солдатів ближче.",
			"ok": func(): return view.lens.dist < was["dist"] * 0.75 and view.lens.target.distance_to(was["cam"]) + absf(view.lens.yaw - was["yaw"]) * 20.0 > 6.0},
		{"t": "2. Вибери загін", "x": "[b]Ліва кнопка[/b] по солдатах, по прапору чи по картці внизу.\nВибери [b]стрільців[/b]: вони стоять ліворуч окремо. Вибрані — із зеленим ромбом під ногами.",
			"start": func(): view.hand.select([]), "ok": func(): return guns in view.hand.selected},
		{"t": "3. Розстав військо", "x": "До початку бою час стоїть. [b]Права кнопка[/b] по землі — загін одразу стане туди.\nПостав стрільців на інше місце в межах жовтої смуги.",
			"ok": func(): return guns.c.distance_to(was["guns"]) > 8.0},
		{"t": "4. До бою!", "x": "Натисни велику кнопку [b]«До бою!»[/b] угорі.\nПотім пам'ятай про [b]P[/b] — пауза: накази можна давати й тоді.",
			"ok": func(): return not s.phase.deploying},
		{"t": "5. Веди піхоту", "x": "Вибери [b]Колунелу[/b] — велику формацію посередині — і [b]правою кнопкою[/b] пошли її в жовте коло.\nДвічі натиснеш — побіжать, та втомляться.", "ring": SPOT,
			"ok": func(): return foot.c.distance_to(SPOT) < 16.0 and foot.moved < 0.6},
		{"t": "6. Широко чи глибоко", "x": "Затисни [b]праву кнопку й протягни[/b] лінію: довга — стрій ширший і тонший, коротка — вужчий і глибший. Куди протягнеш, туди й стануть.\nПеречекай, доки люди займуть місця: стрій не міняється вмить.",
			"ok": func(): return foot.blocks[0].cols != was["half"] or foot.face.angle_to(was["face"]) > 0.25},
		{"t": "7. Кіннота!", "x": "На твою піхоту мчить важка кіннота. [b]Не тікай і не рухайся[/b]: піки самі опустяться й упруться, а кінь на них не піде.\nЗначок із трьома піками біля прапора — «уперлись».",
			"start": func(): s.cmd("order_hold", [foot]); s.cmd("order_attack", [e_horse, foot, true]), "ok": func(): return e_horse.routed or e_horse.bounced or e_horse.men() < 62 or was["t"] + 60.0 < s.t},
		{"t": "8. Стрільці", "x": "Вибери [b]стрільців[/b] і [b]правою кнопкою[/b] вкажи на ворожих арбалетників навпроти. Самі підійдуть на постріл і стрілятимуть.\nКоли на стрільців скаче кіннота, ховай їх за піки.",
			"start": func(): s.cmd("order_move", [e_horse, Vector2(60, -215), Vector2.ZERO, true]) if e_horse.active() else null,
			"ok": func(): return guns.target == e_shot and (guns.blocks[0].last_fire > was["t"]) or e_shot.routed},
		{"t": "9. Удар у бік", "x": "Ворожа піхота рушила на твою. Візьми [b]свою кінноту[/b] праворуч, заведи її ворогові [b]збоку чи ззаду[/b] і лише тоді [b]правою кнопкою[/b] вкажи на нього.\nУ чоло на піки не бий: саме так щойно обпікся ворог.",
			"start": func(): s.cmd("order_attack", [e_foot, foot, true]), "ok": func(): return e_foot.routed or e_foot.engaged and horse.engaged and horse.target == e_foot},
		{"t": "10. Зламати дух", "x": "Битву виграють не тоді, коли всіх убили, а коли ворог [b]побіг[/b]. Дух — смужка під прапором. Найдужче його ламають удар у бік і в тил, залп зблизька та втеча сусідів.\nДотисни їх: [b]Колунела — в атаку[/b].",
			"start": func(): if e_shot.active(): s.cmd("order_attack", [e_shot, foot, false]), "ok": func(): return e_foot.routed},
		{"t": "Готово!", "x": "Ти вмієш головне: тримати піками, бити вогнем, добивати кіннотою збоку.\n\nДобий решту або йди в меню. Радимо почати з [b]Чериньйоли[/b] за Іспанію. Усі клавіші — кнопка «Керування» вгорі.", "end": true, "ok": func(): return false},
	]


func go(i: int) -> void:
	var l := steps()
	if i >= l.size():
		queue_free()
		return
	at = i
	_ok = -1.0
	var q: Dictionary = l[i]
	# пропустили розстановку кнопкою «Далі» — бій починаємо самі
	if i > 3 and view.sim.phase.deploying:
		view.begin()
	var foot = _f(0, "colunela")
	was = {"dist": view.lens.dist, "cam": view.lens.target, "yaw": view.lens.yaw, "guns": _f(0, "arquebus").c, "half": foot.blocks[0].cols, "face": foot.face, "t": view.sim.t}
	if q.has("start"): q["start"].call()
	_title.text = q["t"]
	_text.text = q["x"]
	_next.text = "Сховати" if q.has("end") else "Далі без цього"
	_ring.visible = q.has("ring")
	if q.has("ring"):
		_ring.position = view.relief.to3(q["ring"], 0.35)
	reset_size()


func _process(d: float) -> void:
	if view == null or not is_instance_valid(view) or view.sim == null:
		queue_free()
		return
	visible = not view.sim.done and not view.film.replaying
	if size.y > get_combined_minimum_size().y + 1.0: reset_size()          # текст коротший — папір менший
	if view.sim.done:
		return
	if _ok >= 0.0:
		_ok += d
		if _ok > 1.3: go(at + 1)
		return
	if steps()[at]["ok"].call():
		_ok = 0.0
		_title.text = "✓ " + _title.text
		Snd.play("click")


func _exit_tree() -> void:
	if is_instance_valid(_ring): _ring.queue_free()

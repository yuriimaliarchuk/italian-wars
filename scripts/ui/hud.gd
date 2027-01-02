extends Control
## Екран бою: верхня смуга, журнал, картки формацій, панель вибраної, підсумок.
## Розкладку можна правити в scenes/hud.tscn; тут лише наповнення.

signal menu
signal again

const Icon := preload("res://scripts/ui/icon_button.gd")
const Card := preload("res://scenes/card.tscn")
const GroupCard := preload("res://scripts/ui/group_card.gd")
const Cursors := preload("res://scripts/ui/cursors.gd")
const Gfx := preload("res://scripts/view/gfx.gd")
const Perk := preload("res://scripts/ui/perk_button.gd")
const RIGHT := 404.0             # ширина дошки наказів
const SPEEDS := [0.5, 1.0, 2.0, 4.0]

var view: BattleView
var _cards: Array = []
var _seen_log := 0
var _abil_key := ""
var _lines: Array = []
var _bar_self := false           # повзунок рухаємо самі, а не гравець

@onready var info: Label = %Info
@onready var log_box: RichTextLabel = %Log
@onready var cards: HBoxContainer = %Cards
@onready var panel: Control = %Panel
@onready var diagram: Control = %Diagram
@onready var modes: HBoxContainer = %Modes
@onready var fname: Label = %FormName
@onready var result: Control = %Result


func _ready() -> void:
	%Stats.mouse_filter = Control.MOUSE_FILTER_STOP
	%Why.mouse_filter = Control.MOUSE_FILTER_STOP
	%Menu.pressed.connect(func(): menu.emit())
	%Again.pressed.connect(func(): again.emit())
	%ResMenu.pressed.connect(func(): menu.emit())
	%ResAgain.pressed.connect(func(): again.emit())
	%ResLook.pressed.connect(func(): result.hide())
	%Pause.pressed.connect(func(): view.paused = not view.paused)
	for i in SPEEDS.size():
		var b: Button = %Speeds.get_child(i)
		b.pressed.connect(func(): view.speed = SPEEDS[i]; view.paused = false)
	%Compass.go.connect(_steer)
	%Hold.pressed.connect(func(): _each(func(f): view.sim.cmd("order_hold", [f])))
	%Charge.pressed.connect(func(): view.hand.order_charge())
	%Give.pressed.connect(func(): view.hand.give_ground())
	%Leave.pressed.connect(func(): view.hand.leave_field())
	%Work.pressed.connect(func(): view.hand.put_work())
	%Run.pressed.connect(func(): view.hand.toggle_run())
	%Auto.pressed.connect(func(): view.hand.toggle_auto())
	%Free.pressed.connect(func(): view.hand.toggle_free())
	%Skirm.pressed.connect(func(): view.hand.toggle_skirmish())
	%Group.pressed.connect(func(): view.hand.toggle_group())
	%Window.pressed.connect(func(): Gfx.toggle_window())
	%Sound.pressed.connect(func(): SoundBox.open(self))
	%Split.pressed.connect(func(): view.hand.do_split())
	%Shell.pressed.connect(func(): view.hand.toggle_shell())
	%Fire.pressed.connect(func(): view.hand.toggle_fire())
	%Merge.pressed.connect(func(): view.hand.do_merge())
	%ResReplay.pressed.connect(func():
		result.hide()
		view.film.start_replay())
	%RExit.pressed.connect(func(): view.film.stop_replay())
	%RBar.value_changed.connect(func(v: float):
		if not _bar_self:
			view.film.seek(int(v)))
	%HelpBtn.pressed.connect(func(): %Help.visible = not %Help.visible)
	%Help.hide()
	_make_arrays()
	%Morale.pressed.connect(func():
		Gfx.simple = not Gfx.simple
		Gfx.save()
		refresh())
	for b in find_children("*", "BaseButton", true, false):
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	%Fresh.pressed.connect(func():
		Deploys.forget(view.sim, view.player_side)
		again.emit())
	%Start.pressed.connect(func(): view.begin(); refresh())


const ARRAYS := {"line": ["Одна лінія", "Піки посередині, стрільці на крилах, кіннота скраю."], "two": ["Дві лінії в шаховому порядку", "Друга стоїть навпроти проміжків: закриє прорив або змінить перших."],
	"echelon": ["Уступами", "Одне крило б'є першим, решта підходить по черзі. Натисни ще раз — почне інше крило."], "column": ["Колона", "Один за одним: для маршу, мосту чи удару в одне місце."]}
var _arrays: PanelContainer

## Готові шикування кількох загонів: смужка над панеллю, коли вибрано хоч два. Миша над кнопкою — видно, де хто стане.
func _make_arrays() -> void:
	_arrays = PanelContainer.new()
	_arrays.set_script(preload("res://scripts/ui/board.gd"))
	_arrays.pad = 10
	_arrays.name = "Arrays"
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	_arrays.add_child(h)
	for i in ViewHand.ARRAYS.size():
		var k: String = ViewHand.ARRAYS[i]
		var b := Icon.new()
		b.kind = k
		b.key = "ZXCV"[i]
		b.tooltip_text = "%s  [Alt+%s]\n%s\nХто б'ється, лишається на місці." % [ARRAYS[k][0], "ZXCV"[i], ARRAYS[k][1]]
		b.pressed.connect(func(): view.hand.order_array(k))
		b.mouse_entered.connect(func(): view.hand.peek = k)
		b.mouse_exited.connect(func(): if view.hand.peek == k: view.hand.peek = "")
		h.add_child(b)
	_arrays.hide()
	add_child(_arrays)
	move_child(_arrays, %Paper.get_index() + 1)


func _place_arrays() -> void:
	var on: bool = panel.visible and not view.film.replaying and view.hand.selected.size() > 1 and view.hand.can_array()
	if _arrays.visible and not on:
		view.hand.peek = ""
	_arrays.visible = on
	if on:
		_arrays.reset_size()
		_arrays.position = Vector2(%Paper.position.x + %Paper.size.x - _arrays.size.x, %Paper.position.y - _arrays.size.y - 2.0)


## Низька панель (вибрав Юрій 30.12.2026): радар менший, час збоку, накази у два рядки, кружало мале. Поле відкрите більше.
## Shift+K — висока.
static var low := true
var _head: HBoxContainer

func lay_low(on: bool) -> void:
	low = on
	%Mini.custom_minimum_size = Vector2(118, 118) if on else Vector2(152, 152)
	%Clock.vertical = on
	%Speeds.columns = 2 if on else 4
	%Clock.reparent(%Mini.get_parent() if on else %Left.get_node("V"), false)
	%Clock.size_flags_vertical = SIZE_SHRINK_CENTER if on else SIZE_FILL
	for b in %Pause.get_children() + [%Pause]:
		if b is Button: b.size_flags_horizontal = SIZE_SHRINK_CENTER
	var v: Control = %Orders.get_parent()
	var r1: Control = %Modes.get_parent()
	if _head == null:                                # низька: назва й шикування ліворуч, кружало поруч праворуч
		_head = HBoxContainer.new()
		_head.add_child(VBoxContainer.new())
		_head.get_child(0).size_flags_horizontal = SIZE_EXPAND_FILL
		_head.get_child(0).add_theme_constant_override("separation", 2)
		panel.add_child(_head)
		panel.move_child(_head, 0)
	_head.visible = on
	for b in [%FormName, %Stats]:
		b.reparent(_head.get_child(0) if on else panel, false)
	r1.reparent(_head.get_child(0) if on else v, false)
	%Compass.reparent(_head if on else v.get_parent(), false)
	%Compass.custom_minimum_size = Vector2(76, 76) if on else Vector2(98, 98)
	%Compass.size_flags_vertical = SIZE_SHRINK_BEGIN if on else SIZE_SHRINK_END
	if not on:
		panel.move_child(%FormName, 0)
		panel.move_child(%Stats, 1)
		v.move_child(r1, 0)
	%Split.reparent(r1 if on else %Orders, false)      # до шикувань: решта наказів тоді влазить в один рядок
	%Orders.custom_minimum_size = Vector2(351, 36) if on else Vector2(264, 84)
	v.custom_minimum_size.x = 351 if on else 264
	for b in %Orders.get_children() + r1.get_children():
		if b is Button: b.custom_minimum_size = Vector2(36, 36) if on else Vector2(40, 40)
	%Orders.add_theme_constant_override("h_separation", 3 if on else 4)
	%Why.visible = not on
	refresh()


## Кружало руху: те саме, що клавіші ' / L ; Backspace.
func _steer(what: String) -> void:
	match what:
		"fwd": view.hand.step(4.0)
		"back": view.hand.step(-4.0)
		"left": view.hand.rotate_sel(-0.2)
		"right": view.hand.rotate_sel(0.2)
		"halt": view.hand.halt()


## Бій закрито: картки прибираємо одразу, бо вони ще раз малювались би за боєм, якого вже нема.
func unbind() -> void:
	view = null
	%Overlay.view = null
	_drop_cards()


func _drop_cards() -> void:
	for c in cards.get_children():
		cards.remove_child(c)
		c.queue_free()
	_cards = []
	_squads = {}


func bind(v) -> void:
	view = v
	%Overlay.view = v
	v.hand.banner_at = %Overlay.banner_at
	%Mini.view = v
	%Power.view = v
	%Mini.pings = []
	view.alert.connect(func(p, side, kind): %Mini.ping(p, Color("#ffd24a") if kind == "clash" else (Color("#7fe07a") if (kind == "rally") == (side == view.player_side) else Color("#ff4a38"))))
	view.changed.connect(refresh)
	view.hand.toggle_ui.connect(func(): visible = not visible)
	view.hand.low_ui.connect(func(): lay_low(not low))
	lay_low(low)
	view.ended.connect(_show_result)
	%Fresh.visible = view.recalled
	%T.text = ("Стоять, як ти поставив минулого разу. " if view.recalled else "Розстановка. ") + "Права кнопка — поставити загін у межах жовтої зони, протягнути — задати ширину й напрям."
	result.hide()
	_lines = []
	_seen_log = 0
	_from = null
	_drop_cards()
	var mine: Array = view.hand.my_cards()
	for i in mine.size():
		var c := Card.instantiate()
		cards.add_child(c)
		c.setup(mine[i], i + 1, view)
		c.pick_form.connect(card_click)
		c.pick_part.connect(view.hand.select_part)
		c.wheel.connect(func(d): %Scroll.scroll_horizontal += d * 60)
		_cards.append(c)
	if str(view.sim.spec.get("desc", "")) != "":
		_say(view.sim.spec["desc"], "#ffffff")
	if str(view.sim.spec["hints"][view.player_side]) != "":
		_say("Порада: " + view.sim.spec["hints"][view.player_side], "#f0c860")
	refresh()


var _squads := {}                # номер групи → її картка

## Картки груп стоять перед карткою першого зі своїх загонів.
func _group_cards() -> void:
	var live: Array = view.hand.groups.keys().filter(func(k): return view.hand.squad(k).size() > 1)
	for k in _squads.keys():
		if not k in live:
			_squads[k].queue_free()
			_squads.erase(k)
	for k in live:
		if _squads.has(k):
			continue
		var c := Card.instantiate()
		c.set_script(GroupCard)
		cards.add_child(c)
		c.setup_group(k, view)
		c.wheel.connect(func(d): %Scroll.scroll_horizontal += d * 60)
		_squads[k] = c
	for k in live:
		var roots: Array = view.hand.squad(k).map(func(f): return f.parent if f.parent != null else f)
		for c in _cards:
			if c.form in roots:
				var to: int = c.get_index()
				cards.move_child(_squads[k], to if _squads[k].get_index() > to else to - 1)
				break
		_squads[k].refresh()


var _from = null                 # від якої картки Shift вибирає ряд

## Картки, як у Total War: Ctrl (Cmd) додає по одній, Shift бере всі від попередньої до цієї, подвійний клік із Ctrl — всі такі самі.
func card_click(c, ctrl: bool, shift: bool, dbl := false) -> void:
	var f = c.form
	if ctrl and dbl:
		view.hand.select(view.sim.side_forms(view.player_side).filter(func(g): return g.unit == f.unit))
	elif shift and _from != null and _from != c and _cards.has(_from):
		var a: int = _cards.find(_from)
		var z: int = _cards.find(c)
		view.hand.select(_cards.slice(mini(a, z), maxi(a, z) + 1).filter(func(q): return q.visible).reduce(func(a2, q): return a2 + view.hand.whole(q.form), []), ctrl)
		return
	else:
		var all: Array = view.hand.whole(f)
		if not (ctrl or shift) and not all.is_empty() and view.hand.selected == all:
			view.lens.target = all[0].c
		if (ctrl or shift) and not all.is_empty() and all.all(func(g): return g in view.hand.selected):
			view.hand.select(view.hand.selected.filter(func(g): return not g in all))
		elif all.size() > 1 or ctrl or shift:
			view.hand.select(all, ctrl or shift)
		else:
			view.hand.pick_form(all[0] if not all.is_empty() else f)
	_from = c


## Вибрано кілька: ціла група — її назва, інакше лише кількість.
func _many() -> String:
	var l: Array = view.hand.selected
	var k: int = view.hand.squad_of(l[0])
	if k > 0 and l.size() == view.hand.squad(k).filter(func(f): return f.active()).size() and l.all(func(f): return view.hand.squad_of(f) == k):
		return "%s, загонів: %d" % [GroupCard.title_of(view.hand.squad(k)), l.size()]
	return "Вибрано формацій: %d" % l.size()


func _each(fn: Callable) -> void:
	view.hand.commit()
	for f in view.hand.selected:
		fn.call(f)
	refresh()


## У журналі — лише останні чотири записи.
func _say(text: String, color: String) -> void:
	_lines.append("[color=%s]%s[/color]" % [color, text])
	if _lines.size() > 4:
		_lines.pop_front()
	log_box.text = "\n".join(_lines)
	log_box.visible = true


const SKIRM := "Перестрілка: %s  [T]\nТак — стрільці не чекають ворога впритул: рукави ховаються за піки, окремі загони відбігають і стріляють знову.\nНаказ «стояти» [H] для окремого загону важливіший."

## Кнопки, що є не в кожного загону.
const CAN := ["Fire", "Shell", "Skirm", "Auto", "Free", "Charge", "Give"]


## Чи вміє загін таке взагалі. Дивимось на склад на початок бою (orig).
static func can(f, what: String) -> bool:
	match what:
		"Fire": return f.orig.any(func(b): return b.is_shooter() or b.pistol)
		"Shell": return f.orig.any(func(b): return b.role in ["gun", "lightgun"])
		"Skirm": return f.orig.any(func(b): return b.role in ["shot", "musket"]) or f.orig.any(func(b): return b.pistol) and f.def["modes"].values().any(func(m): return m["fire"] == "caracole")
		"Free": return f.orig.size() > 1
		"Give", "Auto": return not f.is_guns() and not f.is_cav()          # самостійність нічого не міняє ні кінноті, ні гарматам
	return not f.is_guns()


## Чи скінчились набої в усіх, хто це вміє.
static func _dry(list: Array, what: String) -> bool:
	return list.all(func(f): return not can(f, what) or f.blocks.all(func(b): return b.n == 0 or b.ammo <= 0 or not (b.is_shooter() or b.pistol) or what == "Shell" and not b.role in ["gun", "lightgun"]))


func refresh() -> void:
	_group_cards()
	for c in _cards:
		c.refresh()
	%Morale.text = "Дух: просто" if Gfx.simple else "Дух: докладно"
	%Morale.tooltip_text = "Показувати бойовий дух однією смужкою, як у Total War, чи дух і згуртованість окремо. Правила бою ті самі."
	var piece: bool = not view.hand.parts.is_empty()
	panel.visible = piece or not view.hand.selected.is_empty()
	if not panel.visible:
		return
	var f = view.hand.parts[0].f if piece else view.hand.selected[0]
	var act: String = view.hand.split_action()
	%Split.disabled = act == ""
	%Split.visible = act != "" or (view.hand.selected + view.hand.parts.map(func(b): return b.f)).any(func(g): return g.orig.size() > 1 or g.parent != null)
	%Split.kind = "join" if act in ["join", "gather"] else "split"
	%Split.tooltip_text = {"split": "Відокремити вибрані частини", "join": "Повернути загін у стрій", "gather": "Зібрати всі загони назад", "all": "Роз'єднати формацію на загони", "": "Роз'єднати нічого"}[act] + "  [B]\nОдну частину вибирай малою карткою ліворуч чи Alt+клік на полі."
	diagram.form = f
	var root = f.parent if f.parent != null else f
	var one: bool = view.hand.selected.size() == 1 or view.hand.selected.all(func(g): return g == root or g.parent == root)      # розділена, але та сама формація
	fname.text = (f.name if view.hand.selected.size() == 1 else root.name + ", усі загони") if one else _many()
	for c in modes.get_children():
		modes.remove_child(c)
		c.queue_free()
	if piece:
		var names: Array = []
		for b in view.hand.parts:
			names.append(str(view.sim.FORMS["_parts"][b.role]["name"]).to_lower())
		fname.text = "%s: %s" % [f.name, ", ".join(names) if names.size() < 3 else "%d частини" % names.size()]
	var i := 0
	for m in (f.menu_modes() if not piece else []):
		var b := Icon.new()
		b.kind = "mode"
		b.form = f
		b.mode = m
		b.key = "ZXCV"[i]
		b.tooltip_text = "%s  [%s]\n%s" % [f.def["modes"][m]["name"], "ZXCV"[i], f.def["modes"][m]["desc"]]
		if low: b.custom_minimum_size = Vector2(36, 36)
		b.toggle_mode = true
		b.button_pressed = f.mode == m
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			for g in view.hand.selected:
				if g.has_mode(m):
					view.sim.cmd("order_mode", [g, m])
			refresh())
		modes.add_child(b)
		i += 1
	if not piece:
		fname.text += "  ·  " + str(f.md()["name"])
	fname.tooltip_text = f.md()["desc"] if not piece else "Стрільцям покажи ворога правою: близького битимуть зі строю, до далекого підуть самі. Наказ іти відокремлює частину. Shift — додати ще."
	_abilities(f if not piece else null)
	# кнопка є, коли хоч один із вибраних узагалі це вміє (склад на початок бою, тож посеред бою кнопки не стрибають);
	# сіра — коли вміє, та не зараз. Стан — першого, хто вміє.
	var all: Array = view.hand.selected + view.hand.parts.map(func(b): return b.f)
	var who := {}
	for k in CAN:
		var able: Array = all.filter(func(g): return can(g, k))
		get_node("%" + k).visible = not able.is_empty()
		if not able.is_empty():
			who[k] = able[0]
	if who.has("Fire"):
		%Fire.off = not who["Fire"].fire
		%Fire.disabled = _dry(all, "Fire")
		%Fire.tooltip_text = "Вогонь за готовністю: %s  [Y]" % ("так" if who["Fire"].fire else "ні")
	if who.has("Shell"):
		%Shell.shell = who["Shell"].shell
		%Shell.disabled = _dry(all, "Shell")
		%Shell.tooltip_text = "Чим б'ють гармати: %s  [\\]\nСамі: зблизька картеч, далі ядра. Лише картеч — далі {n} м мовчать, поки ворог не підійде." % ["самі вирішують", "лише ядра", "лише картеч"][who["Shell"].shell]
		%Shell.tooltip_text = %Shell.tooltip_text.replace("{n}", str(int(view.sim.B["CANISTER" if who["Shell"].is_guns() else "CANISTER_LIGHT"])))
	if who.has("Skirm"):
		var sk = who["Skirm"]
		%Skirm.off = not sk.skirmish
		%Skirm.tooltip_text = ("Перестрілка: %s  [T]\nТак — вершники стріляють і відскакують, коли на них ідуть. Караколь вмикає її сама, лава вимикає.\nНаказ «стояти» [H] чи «в атаку» [F] важливіший." if sk.is_cav() else SKIRM) % ("так" if sk.skirmish else "ні")
	%Run.horse = f.is_cav()
	%Run.busy = view.hand.running(f)
	%Run.tooltip_text = "Біг: %s  [R]\nБігом швидше, але загін втомлюється, а піки розладнуються." % ("так" if %Run.busy else "ні")
	%Auto.off = not (who["Auto"].auto if who.has("Auto") else f.auto)
	%Auto.tooltip_text = "Самостійність: %s  [U]\nТвій наказ понад усе: поки загін іде чи атакує, він нічого не міняє сам.\nБез наказу: Так — від кінноти стає їжаком, прибирає стрільців на крила, повертається до ворога збоку, помагає сусідам.\nНі — лише б'є того, хто підійшов упритул, і вертається на місце." % ("так" if not %Auto.off else "ні")
	if who.has("Free"):
		%Free.off = not who["Free"].free
		%Free.tooltip_text = "Ініціатива: %s  [I]\nТак — у бою рукави, мечники й вільні піки самі йдуть у рукопашну на поміч." % ("так" if who["Free"].free else "ні")
		%Free.disabled = who["Free"].blocks.size() < 2
	var gr: int = view.hand.squad_of(f)
	var full: bool = gr > 0 and view.hand.squad(gr).filter(func(g): return g.active()).all(func(g): return g in view.hand.selected)
	%Group.disabled = not full and view.hand.selected.size() + view.hand.parts.size() < 2
	%Group.off = full
	%Group.tooltip_text = "Розпустити групу %d  [G]" % gr if full else "Зібрати вибраних у групу  [G]\nСпільна картка: головний — найчисельніший загін, а за рівної сили досвідченіший. Правою кнопкою на малій картці можна обрати іншого.\nЦифра на картці — її клавіша."
	%Merge.disabled = view.hand.merge_list().size() < 2
	var set_up: bool = view.sim.phase.deploying
	%Work.visible = set_up and view.sim.spec.has("works%d" % view.player_side)
	if set_up:
		%Give.hide()
	%Leave.visible = not set_up and not piece and not f.is_gen
	%Leave.toggle_mode = true
	%Leave.set_pressed_no_signal(f.leaving)
	%Leave.tooltip_text = "Вийти з бою: %s  [Shift+J]\nЗагін іде за свій край поля й більше не вернеться, зате люди цілі. Зчеплений спершу відривається. Будь-який інший наказ або ще раз — лишаються." % ("так" if f.leaving else "ні")
	%Give.tooltip_text = "Поволі відступати  [J]\nКрок за кроком назад, лицем до ворога, не перестаючи битись. Натисни вдруге, щоб стати."
	%Work.disabled = view.sim.land.work_kinds(f).is_empty()
	%Work.tooltip_text = "Укриття: %s  [O]\nКілки гублять кінноту, тури й мури спиняють кулі. Лишилось: %d." % [{"": "нема", "stakes": "кілки", "gabions": "тури"}[f.work], view.sim.land.works_left(view.player_side)]
	for b in [%Shell, %Split, %Skirm, %Fire, %Free, %Group, %Charge, %Hold, %Run, %Auto, %Give, %Leave, %Work, %Merge]:
		b.queue_redraw()


## Кнопки активних перків доктрини.
func _abilities(f) -> void:
	var list: Array = view.sim.doctrine.abilities(f) if f != null else []
	%Abils.visible = not list.is_empty()
	_abil_key = _abil_state(f)
	for c in %Abils.get_children():
		%Abils.remove_child(c)
		c.queue_free()
	for i in list.size():
		var a: Dictionary = list[i]
		var b := Perk.new()
		b.setup(a["id"], a["name"], "-="[i])
		b.on = a["on"]
		b.disabled = not a["can"]
		b.tooltip_text = "%s  [%s]\n+ %s\n− %s%s" % [a["name"], "-="[i], a["gain"], a["cost"], "" if a["can"] else "\nЗараз не можна: %s" % a["why"]]
		b.pressed.connect(func(): view.hand.use_ability(i))
		%Abils.add_child(b)


## Самостійність теж перемикає режими: помітили зміну — оновлюємо кнопки.
func _abil_state(f) -> String:
	return "" if f == null else str(view.sim.doctrine.abilities(f).map(func(a): return [a["id"], a["on"], a["can"]]))

const ECHO := 25.0         # с бою: те саме про того самого не частіше
var _told := {}

func _log_line(l: Dictionary) -> void:
	# у вікні лише чотири рядки: повтори витісняли втечі й прапори
	var k := "%s %s" % [l.get("who", -1), l["text"]]
	if float(l["t"]) >= float(_told.get(k, -99.0)) and float(l["t"]) - float(_told.get(k, -99.0)) < ECHO and _told.has(k) and not view.film.replaying:
		return
	_told[k] = l["t"]
	_say("%d:%02d  %s" % [int(_sec(l["t"])) / 60, int(_sec(l["t"])) % 60, _named(l)], "#ffffff" if l["side"] < 0 else "#c4eba2" if l["side"] == view.player_side else "#ffb8a4")


## Свій загін у журналі — з тим самим номером, що на картці: Колунел буває три.
func _named(l: Dictionary) -> String:
	var f = view.sim.by_id.get(int(l.get("who", -1))) if view.sim.by_id is Dictionary else null
	if f == null or f.side != view.player_side or not str(l["text"]).begins_with(f.name):
		return l["text"]
	var root = f.parent if f.parent != null else f
	for c in _cards:
		if c.form == root:
			return "№%d %s" % [c.num, l["text"]]
	return l["text"]


var _replay_log := -1

## Погода й мета битви у верхньому рядку.
func _field_note(s) -> String:
	var out := ""
	var turn: String = s.weather_turn()
	if s.rain > 0.3:
		out += "   ·   дощ" + (", ущухає" if turn == "ease" else "")
	elif turn == "gather":
		out += "   ·   хмариться"
	if s.night > 0.5:
		out += "   ·   ніч"
	if s.fog > 0.35:
		out += "   ·   туман" + (", рідшає" if turn == "lift" else "")
	var wall: String = s.fort.note() if s.fort.on else ""
	if wall != "":
		out += "   ·   б'ють мур: " + wall
	# тримають чужу чи нічию мету: скільки ще до перемоги. Кілька мет разом — швидше
	for side in 2:
		var held: Array = s.goals.filter(func(g): return int(g["now"]) == side and int(g["owner"]) != side)
		if held.is_empty():
			continue
		var pace := 0.0
		for g in held:
			pace += float(g["w"]) / s.land.goal_need(g)
		out += "   ·   %s: %s, ще %d с" % [" і ".join(held.map(func(g): return g["name"])), "наші" if side == view.player_side else "ворог", int(_sec(maxf(0.0, (1.0 - s.land.goal_share(side)) / pace)))]
		if held.any(func(g): return g.get("hot", false)):
			out += " (стоїть: за неї б'ються)" if held.size() == 1 else " (за них б'ються)"
	return out


## Час бою так, як його бачить гравець.
func _sec(t: float) -> float:
	return t / float(view.sim.B["PACE"])


var _slow := 0.0
var _was_paused := false
var _was_sel: Array = []
var _was_parts: Array = []


func _process(_d: float) -> void:
	Cursors.show(view, self)
	if view == null or view.sim == null:
		return
	var s = view.sim
	# тексти — шість разів на секунду, а не щокадру: кожна зміна напису перераховує всю панель (на RTX 4070 було 2,5 мс із 8,5)
	_slow -= _d
	var now: bool = _slow <= 0.0 or view.paused != _was_paused or view.film.replaying or view.hand.selected != _was_sel or view.hand.parts != _was_parts
	if now:
		_slow = 0.16
		_was_paused = view.paused
		_was_sel = view.hand.selected.duplicate()
		_was_parts = view.hand.parts.duplicate()
	# місця мало, зайве обрізається з кінця: спершу те, від чого залежить бій
	if now: info.text = "%d:%02d%s" % [int(_sec(s.t)) / 60, int(_sec(s.t)) % 60, "   ·   ПАУЗА" if view.paused else ""] + _field_note(s) \
		+ "   ·   бійців %d   ·   FPS %d" % [s.forms.reduce(func(a, f): return a + f.men(), 0), Engine.get_frames_per_second()]
	%Deploy.visible = s.phase.deploying
	if now and s.phase.deploying:
		var om: String = s.omen()
		%Omen.text = "Погода:\n" + om
	%Replay.visible = view.film.replaying
	$Bottom.visible = not view.film.replaying
	%Paper.visible = panel.visible and not view.film.replaying      # нікого не вибрано — і паперу нема
	_lay()
	if now:
		_place_arrays()
	if view.film.replaying:
		var last: int = view.film.rec.frames.size() * 2
		_bar_self = true
		%RBar.max_value = last
		%RBar.value = view.film.r_tick
		_bar_self = false
		var a := int(_sec(view.film.r_tick * s.TICK))
		var z := int(_sec(last * s.TICK))
		%RTime.text = "%d:%02d / %d:%02d" % [a / 60, a % 60, z / 60, z % 60]
		var n: int = view.film.rec.log_size(view.film.r_tick)
		if n != _replay_log:
			_replay_log = n
			_lines = []
			for i in range(maxi(0, n - 4), n):
				_log_line(s.log[i])
	%Pause.disabled = s.phase.deploying
	if %Pause.busy != view.paused:
		%Pause.busy = view.paused
		%Pause.tooltip_text = "Далі  [P]" if view.paused else "Пауза  [P]"
		%Pause.queue_redraw()
	for i in SPEEDS.size():
		%Speeds.get_child(i).button_pressed = view.speed == SPEEDS[i]
	while not view.film.replaying and _seen_log < s.log.size():
		var l: Dictionary = s.log[_seen_log]
		if l["text"] == "До бою!":
			# опис і порада потрібні лише на розстановці
			_lines = []
			log_box.text = ""
			log_box.visible = false
			_seen_log += 1
			continue
		_log_line(l)
		_seen_log += 1
	if now and panel.visible and (not view.hand.selected.is_empty() or not view.hand.parts.is_empty()):
		var f = view.hand.selected[0] if view.hand.parts.is_empty() else view.hand.parts[0].f
		if view.hand.parts.is_empty() and _abil_state(f) != _abil_key:
			_abilities(f)
		var am: int = f.ammo_left() if view.hand.parts.is_empty() else (view.hand.parts[0].ammo if view.hand.parts[0].is_shooter() else -1)
		var pb = null if view.hand.parts.is_empty() else view.hand.parts[0]
		var bond: float = f.bond_share() if pb == null else clampf(pb.coh / maxf(0.01, pb.coh0), 0.0, 1.0)
		%Stats.text = "Бойовий дух %d%%  ·  втома %d%%%s" % [roundi(minf(f.spirit_share(), bond) * 100.0), f.fatigue, "" if am < 0 else "  ·  набоїв %d" % am] if Gfx.simple else "Дух %d%%  ·  Згуртованість %d%%  ·  втома %d%%%s" % [roundi(f.spirit_share() * 100.0), roundi(bond * 100.0), f.fatigue, "" if am < 0 else "  ·  набоїв %d" % am]
		%Stats.tooltip_text = _explain(f)
		var why: String = f.woes()
		%Why.text = ("Гнітить: " + why) if why != "" else "Зараз: " + (f.resolve_note() if Gfx.simple else f.spirit_note()).trim_suffix(".")
		%Why.add_theme_color_override("font_color", Color("#ff9a80") if why != "" and f.spirit_share() < 0.6 else Color("#c9ae7c"))
		%Why.tooltip_text = %Stats.tooltip_text



## Дошка карток — за їхньою шириною, від радара й до місця наказів; далі картки гортаються.
## Місце праворуч тримаємо завжди, щоб картки не стрибали під мишею, коли когось вибрали.
func _lay() -> void:
	var need: Vector2 = cards.get_combined_minimum_size()
	var x: float = %Left.size.x + 2.0
	var room := size.x - x - RIGHT - 22.0
	%Scroll.custom_minimum_size = Vector2(minf(need.x + 8.0, room), need.y + (10.0 if need.x + 8.0 > room else 0.0))
	$Bottom.offset_left = x
	$Bottom.offset_right = x


## Підказка під рядком загону: що означають числа й решта подробиць, яким не місце на екрані.
func _explain(f) -> String:
	if Gfx.simple:
		return "Бойовий дух %d%% — чи тримаються й чи хочуть битись.\nЗараз: %s\n\nДокладніше — кнопка «Дух» угорі." % [roundi(f.resolve_share() * 100.0), f.resolve_note()]
	var s := "Дух %d%% — чи хочуть битись.\nЗараз: %s\n\nЗгуртованість %d%% — чи лишаються разом.\nЗараз: %s" % [roundi(f.spirit_share() * 100.0), f.spirit_note(), roundi(f.bond_share() * 100.0), f.bond_note()]
	if f.blocks.size() > 1:
		var by := {}
		for b in f.blocks:
			if b.n > 0:
				var q: Array = by.get(b.role, [0.0, 0])
				by[b.role] = [q[0] + clampf(b.coh / maxf(0.01, b.coh0), 0.0, 1.0) * b.n, q[1] + b.n]
		var parts: Array = []
		for r in by:
			parts.append("%s %d%%" % [str(view.sim.FORMS["_parts"][r]["name"]).to_lower(), roundi(by[r][0] / by[r][1] * 100.0)])
		s += "\nЧастини: " + ", ".join(parts) + "."
	s += "\n\nЛад %d%% — наскільки рівно стоять саме зараз.\nДисципліна %s — як швидко перешиковуються." % [roundi(f.cohesion() * 100.0), f.disc_name()]
	return s + ("" if f.rigid() else "\nРядів: %d." % f.ranks())


const CAUSES := {"shot": "від вогню", "cannon": "від ядер", "pike": "від пік", "blade": "від мечів і алебард", "cav": "від кінноти", "powder": "від пороху", "hunt": "у погоні", "own": "від своїх куль", "fled": "розбіглось", "taken": "у полоні", "stakes": "на кілках"}


func _show_result() -> void:
	var s: Dictionary = view.sim.summary()
	var me: int = view.player_side
	Snd.play("win" if s["winner"] == view.player_side else "lose")
	%ResTitle.text = "Нічия" if s["winner"] < 0 else ("Перемога!" if s["winner"] == me else "Поразка")
	var bb: String = {"goal": "[b]Утримано: %s.[/b]\n\n" % " і ".join(view.sim.goals.filter(func(g): return int(g["now"]) == int(s["winner"]) and int(g["owner"]) != int(s["winner"])).map(func(g): return str(g["name"]))), "yield": "[b]Військо розбите, рештки відступають.[/b]\n\n", "time": "[b]%s, війська розходяться.[/b]\n\n" % ("Глупа ніч" if view.sim.night > 0.5 else "Сутеніє")}.get(s["why"], "")
	for side in [me, 1 - me]:
		var d: Dictionary = s["sides"][side]
		bb += "[b]%s[/b]: втрати %d із %d\n" % [view.sim.spec["sides"][side], d["down"], d["start"]]
		var parts: Array = []
		var ks: Array = d["by"].keys()
		ks.sort_custom(func(a, b): return d["by"][a] > d["by"][b])
		for k in ks:
			parts.append("%s %d" % [CAUSES.get(k, k), d["by"][k]])
		bb += "[color=#6a5236]%s[/color]\n" % ", ".join(parts)
		var out: int = d["forms"].reduce(func(a, r): return a + int(r["saved"]), 0)
		if out > 0:
			bb += "Вийшли з бою строєм: %d\n" % out
		if d["taken"] > 0:
			bb += "Взяли в полон %d, викуп %d дукатів\n" % [d["taken"], d["ransom"]]
		var fl: Array = d["flags"]
		if fl[0] > 0:
			bb += "Прапори: зберегли %d із %d%s\n" % [fl[0] - fl[1], fl[0], "" if fl[1] == 0 else ", %d у ворога" % fl[1]]
			if fl[1] == 0 and s["winner"] == 1 - side:
				bb += "[i]Поле програли, але відступили під своїми прапорами.[/i]\n"
		bb += "\n"
	var best = null
	for r in s["sides"][me]["forms"]:
		if best == null or r["kills"] > best["kills"]:
			best = r
	if best != null:
		bb += "Найкраще билась формація «%s»: вивела з ладу %d ворогів.\n" % [best["name"], best["kills"]]
	if s["winner"] != me:
		bb += "\n[b]Чому так вийшло.[/b] " + view.sim.lesson(me)
	%ResText.text = bb
	%ResReplay.visible = view.film.can_replay()
	result.show()

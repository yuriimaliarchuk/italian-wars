class_name ViewHand
extends ViewPart

const Gfx := preload("res://scripts/view/gfx.gd")
const Voices := preload("res://scripts/view/voices.gd")
const DRAG := 12.0
var selected: Array = []
var hover                        # ворожа частина під курсором, коли є кому атакувати
var _ghost_t := 0.0
var parts: Array = []            # вибрані частини формацій; наказ відокремить їх
var carry_from := Vector2.INF    # Alt і ліва: перенести вибраних строєм
var carry_turn := false          # разом із Ctrl — повернути
var _ctrl_left := false          # на Mac Ctrl+клік приходить як права кнопка
var _add := false
var drag_from := Vector2.INF     # права кнопка: наказ
var drag_to := Vector2.INF
var box_from := Vector2.INF      # ліва: рамка
var box_to := Vector2.INF
var marks: Array = []            # {p, t, foe}
var _dbl := false
var _rot := false
var banner_at := Callable()      # чий прапорець під курсором: ставить накладка (overlay.gd)


## Формації, з якими вийшли на поле (без відокремлених загонів): картки й клавіші 1–9.
func my_forms() -> Array:
	return sim.forms.filter(func(f): return f.side == player_side and f.parent == null)


## Картки: і ті, що ще надходять.
func my_cards() -> Array:
	return my_forms() + sim.late.awaited(player_side)


## Вибрати частину. Якщо вона вже окремий загін — вибирається загін.
func select_part(b, add := false) -> void:
	if b.n == 0 or not b.f.active():
		return
	if not add:
		selected = []
		parts = []
	if b.f.blocks.size() == 1:
		if add and b.f in selected:
			selected.erase(b.f)
		elif not b.f in selected:
			selected.append(b.f)
	elif b in parts:
		parts.erase(b)
	else:
		selected.erase(b.f)
		parts.append(b)
	if b.f in selected or b in parts:
		Voices.hail(sim, [b.f], "select")
	view.changed.emit()


## Наказ вибраним частинам: вони стають окремими загонами. Вибрано всі частини — іде вся формація.
func commit() -> void:
	if parts.is_empty():
		return
	var by := {}
	for b in parts:
		if b.n > 0 and b.f.active():
			by.get_or_add(b.f, []).append(b)
	parts = []
	for f in by:
		if by[f].size() >= f.blocks.size():
			if not f in selected:
				selected.append(f)
			continue
		for b in by[f]:
			if b.contact:
				sim.refuse(f, "ця частина зв'язана боєм")
				continue
			if not sim.parts.may_split(b):
				sim.refuse(f, "стрільців не вчили діяти без пік")
				continue
			selected.append(sim.cmd("split_part", [b]))
	view.changed.emit()


## Кнопка B: частини — відокремити, загін — вернути в стрій, розділену формацію — зібрати, цілу — розділити.
func split_action() -> String:
	if not parts.is_empty():
		return "split"
	if selected.is_empty():
		return ""
	if selected.any(func(f): return f.parent != null):
		return "join" if selected.any(func(f): return sim.parts.can_rejoin(f)) else ""
	if selected.any(func(f): return not sim.parts.children(f).is_empty()):
		return "gather"
	return "all" if selected.any(func(f): return f.blocks.size() > 1) else ""


func do_split() -> void:
	match split_action():
		"split":
			commit()
		"join":
			var out: Array = []
			for f in selected:
				var g = sim.cmd("rejoin", [f])
				if not g in out:
					out.append(g)
			selected = out
		"gather":
			for f in selected:
				for g in sim.parts.children(f):
					sim.cmd("rejoin", [g])
		"all":
			var out2: Array = []
			for f in selected.duplicate():
				# ядро з корогвою лишається формацією, решта розходиться
				out2.append(f)
				for b in f.blocks.slice(1):
					if b.contact:
						sim.refuse(f, "зв'язані боєм частини лишаються")
						continue
					if not sim.parts.may_split(b):
						continue
					out2.append(sim.cmd("split_part", [b]))
			selected = []
			for g in out2:
				if not g in selected:
					selected.append(g)
	view.changed.emit()


# ---------- Керування ----------

func form_at(w: Vector2, side := -1):
	var best = null
	var bd := 7.0
	for f in sim.forms:
		if not f.active() or not shown(f) or (side >= 0 and f.side != side):
			continue
		for b in f.blocks:
			if b.n == 0:
				continue
			var d: Vector2 = w - b.c
			var o: float = maxf(absf(d.dot(b.face)) - b.hd, absf(d.cross(b.face)) - b.hw)
			if o < bd:
				bd = o
				best = f
	return best


## Позначки: ворог під курсором і крапки на місцях, куди йдуть вибрані.
## Поки тримаєш пробіл, видно, куди йдуть і куди дістають усі твої загони.
func show_all() -> bool:
	return Input.is_physical_key_pressed(KEY_SPACE)


var fresh := 0.0                # 1 — наказ щойно дали, 0 — давно
var _goals: Array = []


func frame_marks(delta: float) -> void:
	hover = null
	if not (selected.is_empty() and parts.is_empty()) and drag_from == Vector2.INF and box_from == Vector2.INF and get_viewport().gui_get_hovered_control() == null:
		var w := lens.pick(get_viewport().get_mouse_position())
		var foe = form_at(w, 1 - player_side)
		if foe != null:
			hover = part_at(w, foe)
	_ghost_t -= delta
	fresh = maxf(0.0, fresh - delta / 4.0)
	if drag_from != Vector2.INF and drag_from.distance_to(drag_to) > DRAG:
		if _ghost_t <= 0.0:
			_ghost_t = 0.04
			units.show_ghosts(line_plan(lens.pick(drag_from), lens.pick(drag_to), Input.is_key_pressed(KEY_ALT)))
	elif carry_from != Vector2.INF and carry_from.distance_to(drag_to) > DRAG:
		if _ghost_t <= 0.0:
			_ghost_t = 0.04
			units.show_ghosts(carry_plan(lens.pick(carry_from), lens.pick(drag_to), carry_turn))
	elif peek != "":
		if _ghost_t <= 0.0:
			_ghost_t = 0.1
			units.show_ghosts(array_plan(peek))
	elif _ghost_t <= 0.0:
		_ghost_t = 0.1
		var plan: Array = []
		var goals: Array = []
		for f in (sim.side_forms(player_side) if show_all() else selected):
			if f.order == "move" and f.c.distance_to(f.dest) > 3.0:
				plan.append([f, f.dest, f.dest_face if f.dest_face != Vector2.ZERO else (f.dest - f.c).normalized(), f.shape()])
				goals.append(f.dest)
				var from: Vector2 = f.dest
				for w in f.path:
					plan.append([f, w[0], w[1] if w[1] != Vector2.ZERO else (w[0] - from).normalized(), f.shape()])
					from = w[0]
		# щойно наказали — видно добре, а далі гаснуть: шлях ще знати треба, та поле має лишатись полем
		if goals != _goals:
			_goals = goals
			fresh = 1.0
		units.show_ghosts(plan, 0.8 if show_all() else 0.16 + 0.55 * clampf(fresh * 1.6, 0.0, 1.0))


func mark_color(b) -> Color:
	var c := _mark(b)
	# на папері яскраві кільця ріжуть око: там вони наче обведені сангіною
	return Color(c.lerp(Color(0.30, 0.17, 0.11), 0.82), c.a * 0.5) if Gfx.ink and Gfx.full and c.a > 0.0 else c


func _mark(b) -> Color:
	if b in parts:
		return Color(0.55, 1.0, 0.45, 1.0)
	if b.f in selected:
		return Color(0.36, 0.92, 0.30, 0.85)
	if b == hover:
		return Color(1.0, 0.35, 0.22, 0.13)
	for f in selected:
		if f.order == "attack" and not f.engaged and (f.tpart == b or (f.tpart == null and f.target == b.f)):
			return Color(0.9, 0.25, 0.18, 0.11)
	return Color(0, 0, 0, 0)


## Найближча до точки частина формації.
func part_at(w: Vector2, f):
	var best = f.blocks[0]
	for b in f.blocks:
		if b.n > 0 and (best.n == 0 or sim.ai._gap(b, w) < sim.ai._gap(best, w)):
			best = b
	return best


func select(list: Array, add := false) -> void:
	if not add:
		selected = []
		parts = []
	var fresh: Array = []
	for f in list:
		if f.active() and f.side == player_side:
			if not f in selected:
				selected.append(f)
				fresh.append(f)
			elif add and list.size() == 1:
				selected.erase(f)
	Voices.hail(sim, fresh, "select")
	view.changed.emit()


func _unhandled_input(ev: InputEvent) -> void:
	if sim == null:
		return
	if ev is InputEventMouseButton:
		var btn: int = ev.button_index
		if btn == MOUSE_BUTTON_RIGHT and (ev.pressed and ev.ctrl_pressed or not ev.pressed and _ctrl_left):
			_ctrl_left = ev.pressed
			btn = MOUSE_BUTTON_LEFT
		match btn:
			MOUSE_BUTTON_WHEEL_UP:
				if ev.pressed: lens.zoom_soft(ev.position, 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed: lens.zoom_soft(ev.position, 1.0 / 1.12)
			MOUSE_BUTTON_MIDDLE:
				_rot = ev.pressed
			MOUSE_BUTTON_LEFT:
				if film.replaying:
					pass
				elif ev.pressed:
					_add = ev.shift_pressed or ev.meta_pressed or ev.ctrl_pressed
					if ev.alt_pressed and not (selected.is_empty() and parts.is_empty()):
						carry_from = ev.position
						carry_turn = ev.ctrl_pressed or ev.meta_pressed
						drag_to = ev.position
					else:
						box_from = ev.position
						box_to = ev.position
				elif carry_from != Vector2.INF:
					if carry_from.distance_to(ev.position) > DRAG:
						carry(lens.pick(carry_from), lens.pick(ev.position), carry_turn, ev.shift_pressed)
					else:
						var w1 := lens.pick(ev.position)
						var f1 = form_at(w1, player_side)
						if f1 != null:
							select_part(part_at(w1, f1), _add)
					carry_from = Vector2.INF
				elif box_from != Vector2.INF:
					var add := _add
					if box_from.distance_to(ev.position) > DRAG:
						var r := Rect2(box_from, Vector2.ZERO).expand(ev.position)
						select(sim.side_forms(player_side).filter(func(f): return f.active() and f.blocks.any(func(b): return b.n > 0 and r.has_point(lens.on_screen(b.c)))), add)
					else:
						var w0 := lens.pick(ev.position)
						var f = banner_at.call(ev.position) if banner_at.is_valid() else null
						if f == null or f.side != player_side:
							f = form_at(w0, player_side)
						if ev.alt_pressed and f != null:
							select_part(part_at(w0, f), add)
						elif f != null and ev.double_click:
							select(sim.side_forms(player_side).filter(func(g): return g.unit == f.unit))
						elif f != null or not add:
							pick_form(f, add)
					box_from = Vector2.INF
			MOUSE_BUTTON_RIGHT:
				if film.replaying:
					pass
				elif ev.pressed:
					drag_from = ev.position
					drag_to = ev.position
					_dbl = ev.double_click
				elif drag_from != Vector2.INF:
					if drag_from.distance_to(ev.position) > DRAG:
						order_line(lens.pick(drag_from), lens.pick(ev.position), ev.shift_pressed, ev.alt_pressed)
					else:
						order_at(lens.pick(ev.position), _dbl, ev.shift_pressed)
					drag_from = Vector2.INF
	elif ev is InputEventMouseMotion:
		if _rot:
			lens.yaw -= ev.relative.x * 0.006
			lens.pitch += ev.relative.y * 0.005
		if box_from != Vector2.INF:
			box_to = ev.position
		var from: Vector2 = drag_from if drag_from != Vector2.INF else carry_from
		if from != Vector2.INF:
			drag_to = ev.position
			if from.distance_to(drag_to) > DRAG:
				commit()             # тягнуть — отже, це наказ іти: вибрані частини відокремлюються
	elif ev is InputEventMagnifyGesture:
		lens.zoom_at(ev.position, ev.factor)
	elif ev is InputEventPanGesture:
		if ev.shift_pressed:
			lens.yaw += ev.delta.x * 0.03
			lens.pitch -= ev.delta.y * 0.02
		else:
			lens.pan(ev.delta * lens.dist * 0.02)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		_key(ev)


# ---------- Групи й клавіші, як у Total War ----------

var groups := {}                # номер → [формації]
signal low_ui
signal toggle_ui


func group_of(f) -> int:
	for k in groups:
		if f in groups[k]:
			return k
	return 0


var lead := {}                  # номер групи → головний, якого обрав гравець


## Хто ще в групі, головний — перший: обраний гравцем, а ні — найчисельніший; за майже рівної сили — досвідченіший. Почет головним не стає сам.
func squad(k: int) -> Array:
	var l: Array = groups.get(k, []).filter(func(f): return not sim.phase.lost_for_good(f))
	if l.size() < 2:
		return l
	var top = lead.get(k)
	if not top in l:
		var most: int = l.reduce(func(m, f): return maxi(m, 0 if f.is_gen else f.men()), 0)
		top = null
		for f in l:
			if not f.is_gen and f.men() >= most * 0.85 and (top == null or f.xp > top.xp or f.xp == top.xp and f.men() > top.men()):
				top = f
		if top == null:
			top = l[0]
	return [top] + l.filter(func(f): return f != top)


## Номер групи з двох і більше: такі загони живуть на спільній картці.
func squad_of(f) -> int:
	var k := group_of(f)
	return k if k > 0 and squad(k).size() > 1 else 0


## Формація разом із відокремленими від неї загонами. Хто пішов у групу, той уже не з ними.
func whole(f) -> Array:
	return ([f] + sim.parts.children(f)).filter(func(g): return sim.t >= g.late and g.active() and not g.blocks.is_empty() and squad_of(g) == 0)


## Клік по загону з групи вибирає всю групу; ще раз по ньому ж — лише його.
func pick_form(f, add := false) -> void:
	if f == null:
		select([], add)
		return
	var g := group_of(f)
	if g > 0 and not add and not (f in selected and selected.size() > 1):
		select(groups[g].filter(func(x): return x.active()))
	else:
		select([f], add)


func set_group(k: int, list: Array) -> void:
	for q in groups.keys():
		groups[q] = groups[q].filter(func(f): return not f in list)
		if groups[q].is_empty():
			groups.erase(q)
	lead.erase(k)
	if not list.is_empty():
		groups[k] = list.duplicate()


## G: зібрати вибраних у групу або розпустити її.
func toggle_group() -> void:
	commit()                 # вибрані рукави стають окремими загонами й ідуть у групу
	if selected.is_empty():
		return
	var g := group_of(selected[0])
	if g > 0 and selected.all(func(f): return f in groups[g]) and selected.size() == groups[g].filter(func(f): return f.active()).size():
		groups.erase(g)
	elif selected.size() > 1:
		set_group(_free_number(), selected)
	view.changed.emit()


## Номер для нової групи: той, що був на картці першого з її загонів, — тоді чужі цифри не зсуваються. Зайнятий — перший вільний.
func _free_number() -> int:
	var mine := my_forms()
	var want: Array = []
	for f in selected:
		if f.parent == null:
			want.append(mine.find(f) + 1)
	want.sort()
	for k in want + range(mini(9, mine.size() + 1), 10) + range(1, 10):
		if k >= 1 and k <= 9 and (not groups.has(k) or groups[k].all(func(f): return f in selected)):
			return k
	return 9


func _select_where(fn: Callable) -> void:
	select(sim.side_forms(player_side).filter(fn))


## Хто стоїть без діла: не б'ється, не йде, не стріляє й не тримає місця за наказом.
func idle_forms() -> Array:
	return sim.side_forms(player_side).filter(func(f): return f.active() and f.order == "idle" and not f.engaged and not f.is_gen and f.blocks.all(func(b): return b.last_fire < sim.t - 12.0))


## Tab: наступний загін без діла — вибрати й показати.
func next_idle() -> void:
	var list := idle_forms()
	if list.is_empty() or sim.phase.deploying:
		return
	var i: int = list.find(selected[0]) if selected.size() == 1 else -1
	var f = list[(i + 1) % list.size()]
	select([f])
	lens.follow = null
	lens.target = f.c


## Чи біжить: увімкнено біг, або саме цей наказ виконують бігом (подвійне клацання).
func running(f) -> bool:
	return f.hurry or f.run and f.order in ["move", "attack"] and not f.evading


## Клавіша \ : чим б'ють гармати, по колу: самі → ядра → картеч.
func toggle_shell() -> void:
	commit()
	var list: Array = selected.filter(func(f): return f.orig.any(func(b): return b.role in ["gun", "lightgun"]))
	if list.is_empty():
		return
	var next: int = (int(list[0].shell) + 1) % 3
	for f in list:
		sim.cmd("put", [f, "shell", next])
	view.changed.emit()


## R: ходою чи бігом, і для теперішнього наказу, і для наступних.
func toggle_run() -> void:
	commit()
	var on: bool = not selected.all(running)
	for f in selected:
		sim.cmd("put", [f, "hurry", on])
		if f.order in ["move", "attack"] or not f.halted.is_empty():      # спинились перед кіннотою — бігом ідуть попри неї
			sim.cmd("put", [f, "run", on])
	view.changed.emit()


func halt() -> void:
	commit()
	for f in selected:
		sim.cmd("order_halt", [f])
	view.changed.emit()


## Крок уперед чи назад, не повертаючись.
func step(d: float) -> void:
	commit()
	for f in selected:
		if _stays(f):
			continue
		sim.cmd("drop_path", [f])
		sim.cmd("order_move", [f, (f.dest if f.order == "move" else f.c) + f.face * d, f.face])
	view.changed.emit()


func rotate_sel(a: float) -> void:
	commit()
	for f in selected:
		var base: Vector2 = f.dest_face if f.dest_face != Vector2.ZERO else f.face
		sim.cmd("drop_path", [f])
		sim.cmd("order_move", [f, f.c, base.rotated(a)])
	view.changed.emit()


func _ctrl_key(kc: int) -> bool:
	match kc:
		KEY_A: select(sim.side_forms(player_side))
		KEY_I: _select_where(func(f): return not f.is_cav() and not f.is_guns())
		KEY_M: _select_where(func(f): return f.has_shot() and not f.is_guns())
		KEY_C: _select_where(func(f): return f.is_cav())
		KEY_B: _select_where(func(f): return f.is_guns())
		KEY_T: view.speed = {0.5: 1.0, 1.0: 2.0, 2.0: 4.0}.get(view.speed, 0.5)
		_:
			if kc < KEY_1 or kc > KEY_9:
				return false
			set_group(kc - KEY_0, selected)
	return true


func _key(ev: InputEventKey) -> void:
	var kc := ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	if film.replaying and not (kc in [KEY_P, KEY_K, KEY_N, KEY_COMMA] or kc == KEY_T and (ev.ctrl_pressed or ev.meta_pressed)):
		return
	if ev.ctrl_pressed or ev.meta_pressed:
		if not _ctrl_key(kc):
			return
	elif sim.phase.deploying and kc in [KEY_ENTER, KEY_KP_ENTER]:
		view.begin()
	elif kc in [KEY_ENTER, KEY_KP_ENTER]:
		select([])
	elif kc == KEY_P:
		if not sim.phase.deploying:
			view.paused = not view.paused
	elif kc == KEY_BACKSPACE:
		halt()
	elif kc == KEY_K and ev.shift_pressed:      # проба: низька панель
		low_ui.emit()
	elif kc == KEY_K:
		toggle_ui.emit()
	elif kc == KEY_HOME:
		if not selected.is_empty():
			lens.follow = null
			lens.target = selected[0].c
	elif kc == KEY_END:
		# камера йде за загоном; ще раз — відпускає
		lens.follow = selected[0] if not selected.is_empty() and lens.follow != selected[0] else null
	elif kc == KEY_0:
		lens.general_view()
	elif kc == KEY_TAB:
		next_idle()
	elif kc == KEY_APOSTROPHE:
		step(4.0)
	elif kc == KEY_SLASH:
		step(-4.0)
	elif kc == KEY_L:
		rotate_sel(-0.2)
	elif kc == KEY_SEMICOLON:
		rotate_sel(0.2)
	elif kc >= KEY_1 and kc <= KEY_9 and groups.has(kc - KEY_0):
		var g: Array = groups[kc - KEY_0].filter(func(f): return f.active())
		if not g.is_empty() and g.all(func(f): return f in selected) and selected.size() == g.size():
			lens.target = g[0].c
		select(g, ev.shift_pressed)
	elif kc >= KEY_1 and kc <= KEY_9:
		var mine := my_forms()
		var i := kc - KEY_1
		if i < mine.size():
			var all := whole(mine[i])
			if not all.is_empty() and not ev.shift_pressed and selected == all:
				lens.target = all[0].c
			select(all, ev.shift_pressed)
	elif kc in [KEY_Z, KEY_X, KEY_C, KEY_V] and ev.alt_pressed:
		order_array(ARRAYS[[KEY_Z, KEY_X, KEY_C, KEY_V].find(kc)])
	elif kc in [KEY_Z, KEY_X, KEY_C, KEY_V]:
		commit()
		for f in selected:
			var ms: Array = f.menu_modes()
			var i: int = [KEY_Z, KEY_X, KEY_C, KEY_V].find(kc)
			if i < ms.size():
				sim.cmd("order_mode", [f, ms[i]])
	elif kc in [KEY_MINUS, KEY_EQUAL]:
		use_ability(0 if kc == KEY_MINUS else 1)
	elif kc == KEY_N:
		Gfx.ink = not Gfx.ink
		Gfx.save()
		night.apply_style()
	elif kc == KEY_COMMA:
		Gfx.lines = (Gfx.lines + 1) % 3
		Gfx.save()
	elif kc == KEY_M:
		do_merge()
	elif kc == KEY_J and ev.shift_pressed:
		leave_field()
	elif kc == KEY_J:
		give_ground()
	elif kc == KEY_O:
		put_work()
	elif kc == KEY_H:
		commit()
		for f in selected: sim.cmd("order_hold", [f])
	elif kc == KEY_R:
		toggle_run()
	elif kc == KEY_F:
		order_charge()
	elif kc == KEY_BRACKETLEFT:
		reshape(-1)
	elif kc == KEY_BRACKETRIGHT:
		reshape(1)
	elif kc == KEY_B:
		do_split()
	elif kc == KEY_G:
		toggle_group()
	elif kc == KEY_I:
		toggle_free()
	elif kc == KEY_U:
		toggle_auto()
	elif kc == KEY_BACKSLASH:
		toggle_shell()
	elif kc == KEY_T:
		toggle_skirmish()
	elif kc == KEY_Y:
		toggle_fire()
	else:
		return
	view.changed.emit()
	get_viewport().set_input_as_handled()


## −1 — вужче й глибше, 1 — ширше й тонше.
func reshape(dir: int) -> void:
	commit()
	for f in selected:
		sim.cmd("order_wide", [f, f.wide * (1.25 if dir > 0 else 0.8)])
	view.changed.emit()


## Ініціатива: чи йдуть рукави й резерв у бій самі.
func toggle_free() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.free)
	for f in selected:
		sim.cmd("put", [f, "free", on])
	view.changed.emit()


## Перестрілка: чи відходять стрільці, коли ворог близько.
func toggle_skirmish() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.skirmish)
	for f in selected:
		sim.cmd("put", [f, "skirmish", on])
	view.changed.emit()


## Самостійність: загін сам відповідає на загрозу.
func toggle_auto() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.auto)
	for f in selected:
		sim.cmd("put", [f, "auto", on])
	view.changed.emit()


## Активний перк номер i першого вибраного загону — усім вибраним, хто його має.
func use_ability(i: int) -> void:
	commit()
	if selected.is_empty():
		return
	var a: Array = sim.doctrine.abilities(selected[0])
	if i < a.size():
		var on: bool = a[i]["on"]
		for f in selected.duplicate():
			if f.knows(a[i]["id"]) and f.perks != null and sim.doctrine.ability_on(f, a[i]["id"]) == on:
				sim.cmd("use_ability", [f, a[i]["id"]])
	view.changed.emit()


func toggle_fire() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.fire)
	for f in selected:
		sim.cmd("put", [f, "fire", on])
	view.changed.emit()


## «В рукопашну»: найближчий ворог або вже обрана ціль, бігом.
## J: поволі відступати, не припиняючи битись.
func give_ground() -> void:
	if sim.phase.deploying:
		return
	commit()
	for f in selected:
		sim.cmd("order_give", [f])
	view.changed.emit()


## Shift+J: вийти з бою за свій край поля; ще раз — лишитись.
func leave_field() -> void:
	if sim.phase.deploying:
		return
	commit()
	var on: bool = not selected.all(func(f): return f.leaving or f.is_gen)
	for f in selected:
		if f.leaving != on:
			sim.cmd("order_leave", [f])
	view.changed.emit()


## M: злити поріділі загони того самого роду, що серед вибраних. Вибрано один — шукаємо йому пару поруч.
func merge_list() -> Array:
	if sim.phase.deploying or selected.is_empty():
		return []
	if selected.size() > 1:
		return selected
	var f = selected[0]
	return [f] + sim.side_forms(player_side).filter(func(g): return g != f and g.c.distance_to(f.c) < 120.0 and (sim.merge.can_merge(f, g) or sim.merge.can_merge(g, f)))


func do_merge() -> void:
	var l := merge_list()
	if l.size() > 1 and selected.size() == 1:
		l.sort_custom(func(a, b): return a == selected[0] or b != selected[0] and a.c.distance_to(selected[0].c) < b.c.distance_to(selected[0].c))
		l = l.slice(0, 2)
	if l.size() < 2 or sim.cmd("order_merge", [l]) == 0:
		if not selected.is_empty():
			sim.refuse(selected[0], "нема з ким злитись: треба поріділий загін того самого роду, вільний від бою")
	view.changed.emit()


## O, лише на розстановці: кілки чи тури перед строєм.
func put_work() -> void:
	if not sim.phase.deploying:
		return
	for f in selected:
		sim.cmd("cycle_work", [f])
	view.changed.emit()


## Відгук на наказ. На розстановці мовчать: там загони переставляють десятки разів.
func _answer(what: String) -> void:
	if not sim.phase.deploying:
		Voices.hail(sim, selected.filter(func(f): return what != "move" or not _stays(f)), what)


func order_charge() -> void:
	if sim.phase.deploying:
		return
	commit()
	for f in selected:
		if f.is_guns():
			continue
		# самі стрільці з набоями атакують вогнем; у рукопашну — коли набоїв нема або з Alt
		sim.cmd("order_attack", [f, f.target if f.target != null else sim.ai.nearest_foe(f), f.core_role() != "" or not f.has_shot()])
	_answer("attack")
	view.changed.emit()


func order_at(w: Vector2, dbl: bool, queue := false) -> void:
	var foe = form_at(w, 1 - player_side) if not sim.phase.deploying else null
	if foe != null and not Input.is_key_pressed(KEY_ALT) and mark_parts(part_at(w, foe), dbl):
		marks.append({"p": part_at(w, foe).c, "t": 0.0, "foe": true})
		view.changed.emit()
		return
	commit()
	if selected.is_empty():
		return
	if foe == null and not sim.phase.deploying and banner_at.is_valid():
		var q = banner_at.call(get_viewport().get_mouse_position())
		if q != null and q.side != player_side:
			foe = q
			w = q.c
	if foe != null:
		for f in selected:
			# Alt — навпаки: стрільці йдуть у рукопашну, а формація з піками лише стріляє
			var alt := Input.is_key_pressed(KEY_ALT)
			var gunmen: bool = f.core_role() == ""
			sim.cmd("order_attack", [f, foe, alt if gunmen else dbl, part_at(w, foe), alt and not gunmen])
			sim.cmd("put", [f, "run", dbl or f.hurry])
		marks.append({"p": part_at(w, foe).c, "t": 0.0, "foe": true})
		_answer("attack")
	else:
		var mid := Vector2.ZERO
		var go: Array = selected.filter(func(f): return not _stays(f))
		for f in go:
			mid += f.c / go.size()
		for f in go:
			# близько або назад — лишаються лицем туди, куди стояли: відійшли, а не показали ворогові спину
			var keep: bool = w.distance_to(mid) < 32.0 or sim.phase.deploying or (w - mid).normalized().dot(f.face) < -0.3
			_go(f, w + f.c - mid, f.face if keep else Vector2.ZERO, dbl or f.hurry, queue)
		marks.append({"p": w, "t": 0.0, "foe": false})
		_answer("move")
	view.changed.emit()


## Рід загону в лінії: піхота з піками посередині, стрільці на крилах, кіннота скраю, гармати й полководець позаду.
func _line_kind(f) -> String:
	if f.is_gen:
		return "gen"
	if f.is_guns():
		return "guns"
	if f.is_cav():
		return "horse"
	return "foot" if f.core_role() != "" else "shot"


const BACK := {"guns": 24.0, "gen": 42.0}          # м за лінією

## Порядок зліва направо. Хто стояв лівіше, той і лишається лівіше: загони не ходять навхрест.
func _line_order(list: Array) -> Array:
	var by := {"horse": [], "shot": [], "foot": []}
	for f in list:
		by[_line_kind(f)].append(f)
	var left: Array = []
	var right: Array = []
	for k in ["horse", "shot"]:
		var q: Array = by[k]
		var half := q.size() / 2
		# непарний іде туди, де він і так ближче, рахуючи від середини вибраних
		if q.size() % 2 == 1 and list.find(q[half]) * 2 < list.size() - 1:
			half += 1
		left.append_array(q.slice(0, half))
		right = q.slice(half) + right
	return left + by["foot"] + right


## Де стане кожна вибрана формація, якщо протягнути лінію a→b: [формація, центр, обличчя, ширина].
## Різні роди шикуються самі (_line_order); plain (Alt) — кожен лишається там, де стояв.
func line_plan(a: Vector2, b: Vector2, plain := false) -> Array:
	var ax := (b - a).normalized()
	var look := ax.orthogonal()
	var foe := Vector2.ZERO
	var n := 0
	for f in sim.side_forms(1 - player_side):
		foe += f.c
		n += 1
	if n > 0 and look.dot(foe / n - (a + b) / 2.0) < 0.0:
		look = -look
	# хто нікуди не поїде, той і місця в лінії не займає
	var list: Array = selected.filter(func(f): return not _stays(f))
	list.sort_custom(func(p, q): return p.c.dot(ax) < q.c.dot(ax))
	var rear: Array = []
	if not plain:
		var line: Array = list.filter(func(f): return not BACK.has(_line_kind(f)))
		if not line.is_empty():
			rear = list.filter(func(f): return BACK.has(_line_kind(f)))
			list = _line_order(line)
	var out: Array = []
	# як у Total War: довжина лінії — це ширина строю; кілька загонів ділять її за своєю звичайною шириною
	var gap := 6.0
	var total := 0.0
	for f in list:
		total += f.width(1.0)
	var room := maxf(6.0, a.distance_to(b) - gap * (list.size() - 1))
	var need := gap * (list.size() - 1)
	for f in list:
		var share: float = room * f.width(1.0) / total
		var lim: Vector2 = f.wide_limits()
		var w := clampf(share / f.width(1.0), lim.x, lim.y)
		# вужче, ніж уміє, загін не стане: йому лишають його ширину, щоб не наліз на сусіда
		share = maxf(share, f.width(w) if list.size() > 1 else 0.0)
		out.append([f, share, look, w])
		need += share
	var x := (a.distance_to(b) - need) / 2.0
	for p in out:
		var share: float = p[1]
		p[1] = a + ax * (x + share / 2.0)
		x += share + gap
	# позаду — навпроти проміжків між загонами: гармати б'ють крізь них, а не своїм у спини
	var slots: Array = []
	for i in range(1, out.size()):
		slots.append((out[i - 1][1] + out[i][1]) / 2.0)
	if slots.is_empty():
		slots.append((a + b) / 2.0)
	var guns: Array = rear.filter(func(f): return f.is_guns())
	for i in guns.size():
		var at: Vector2 = slots[clampi(int((i + 0.5) * slots.size() / guns.size()), 0, slots.size() - 1)]
		var twins := int(guns.size() > slots.size()) * (i % 2)
		out.append([guns[i], at - look * (BACK["guns"] + twins * 14.0), look, 1.0])
	for f in rear:
		if f.is_gen:
			out.append([f, (a + b) / 2.0 - look * BACK["gen"], look, 1.0])
	return out


# ---------- Готові шикування кількох загонів ----------

const ARRAYS := ["line", "two", "echelon", "column"]       # одна лінія, дві в шаховому порядку, уступами, колона
const SECOND := 58.0            # м до другої лінії: резерв устигне, та не під тими самими кулями
const LEDGE := 26.0             # м між уступами
var peek := ""                  # яке шикування показати крапками (миша над кнопкою)
var _slant := 1.0               # котрим боком уперед ідуть уступи; ще раз — іншим


## Кого шикувати: хто б'ється, лишається на місці.
func _array_men() -> Array:
	return selected.filter(func(f): return f.active() and not f.engaged and not _stays(f))


func can_array() -> bool:
	return _array_men().filter(func(f): return not f.is_gen and not f.is_guns()).size() > 1


## Де стане кожен: [формація, центр, обличчя, ширина]. Середина війська — там, де вибрані стоять зараз, лицем до ворога.
func array_plan(kind: String) -> Array:
	var list := _array_men()
	if list.is_empty():
		return []
	var mid := Vector2.ZERO
	for f in list:
		mid += f.c / list.size()
	var foe := Vector2.ZERO
	var seen: Array = sim.side_forms(1 - player_side).filter(func(o): return view.shown(o) and not o.is_gen)
	for o in seen:
		foe += o.c / seen.size()
	var look := Vector2(0, -1.0 if player_side == 0 else 1.0)
	if not seen.is_empty():      # крок 30°: лінія не стає трохи навскіс через один дальній загін
		look = look.rotated(snappedf(look.angle_to(foe - mid), PI / 6.0))
	var ax := look.orthogonal()
	if ax.dot(Vector2.RIGHT.rotated(lens.yaw)) < 0.0:
		ax = -ax
	list.sort_custom(func(p, q): return p.c.dot(ax) < q.c.dot(ax))
	var line: Array = _line_order(list.filter(func(f): return not BACK.has(_line_kind(f))))
	var guns: Array = list.filter(func(f): return f.is_guns())
	var gens: Array = list.filter(func(f): return f.is_gen)
	if line.is_empty():
		return []
	var out: Array = []
	var depth := 0.0            # наскільки назад тягнеться стрій: за ним — гармати й полководець
	match kind:
		"two":
			# непарні — попереду, парні — позаду в проміжках; кіннота лишається на крилах першої лінії
			var foot: Array = list.filter(func(f): return _line_kind(f) in ["foot", "shot"])
			var horse: Array = line.filter(func(f): return f.is_cav())
			if foot.size() < 2:
				foot = line
				horse = []
			var front: Array = []
			var back: Array = []
			for i in foot.size():
				(front if i % 2 == 0 else back).append(foot[i])
			var hole: float = back.reduce(func(m, f): return maxf(m, f.width(1.0)), 0.0) * 0.8
			var need := -hole
			for f in front:
				need += f.width(1.0) + hole
			var x := -need / 2.0
			var gaps: Array = []
			for f in front:
				out.append([f, mid + ax * (x + f.width(1.0) / 2.0), look, 1.0])
				x += f.width(1.0) + hole
				gaps.append(x - hole / 2.0)
			for i in back.size():
				out.append([back[i], mid + ax * gaps[i] - look * SECOND, look, 1.0])
			var lx: float = -need / 2.0 - 10.0
			var rx: float = maxf(need / 2.0, gaps[back.size() - 1] + back[-1].width(1.0) / 2.0 if back.size() == front.size() else 0.0) + 10.0
			for f in horse:
				var w: float = f.width(1.0)
				if line.find(f) * 2 < line.size():
					lx -= w
					out.append([f, mid + ax * (lx + w / 2.0), look, 1.0])
					lx -= 8.0
				else:
					out.append([f, mid + ax * (rx + w / 2.0), look, 1.0])
					rx += w + 8.0
			depth = SECOND
		"column":
			var y := 0.0
			for f in line:
				var d: float = f.body * 2.0 + 14.0
				out.append([f, mid - look * (y + d / 2.0), look, 1.0])
				y += d
			for p in out:
				p[1] += look * y / 2.0
			depth = y / 2.0
		_:
			var need := 8.0 * (line.size() - 1)
			for f in line:
				need += f.width(1.0)
			var x := -need / 2.0
			for i in line.size():
				var w: float = line[i].width(1.0)
				var step := 0.0
				if kind == "echelon":
					step = LEDGE * (i if _slant < 0.0 else line.size() - 1 - i)
				out.append([line[i], mid + ax * (x + w / 2.0) + look * (LEDGE * (line.size() - 1) / 2.0 - step if kind == "echelon" else 0.0), look, 1.0])
				x += w + 8.0
			depth = LEDGE * (line.size() - 1) / 2.0 if kind == "echelon" else 0.0
	# гармати — одразу за найглибшим загоном, одна від одної на свою ширину
	var far: float = depth + maxf(BACK["guns"], line.reduce(func(m, f): return maxf(m, f.body), 0.0) + 14.0)
	var gw: float = guns.reduce(func(m, f): return maxf(m, f.width(1.0)), 0.0) + 8.0
	for i in guns.size():
		out.append([guns[i], mid + ax * (i - (guns.size() - 1) / 2.0) * gw - look * far, look, 1.0])
	for i in gens.size():
		out.append([gens[i], mid + ax * i * 12.0 - look * (far + 18.0), look, 1.0])
	# стрій не лізе за край поля: зсуваємо весь, а не кожного окремо
	var box := Rect2(out[0][1], Vector2.ZERO)
	for p in out:
		box = box.expand(p[1])
	var lim: Rect2 = Rect2(-275, -275, 550, 550) if not sim.phase.deploying else sim.phase.deploy_zone(player_side)
	var off := (lim.position - box.position).max(Vector2.ZERO) - (box.end - lim.end).max(Vector2.ZERO)
	for p in out:
		p[1] += off
	return out


func order_array(kind: String) -> void:
	commit()
	if not can_array():
		return
	for p in array_plan(kind):
		sim.cmd("order_wide", [p[0], p[3]])
		_go(p[0], p[1], p[2], p[0].hurry, false)
		marks.append({"p": p[1], "t": 0.0, "foe": false})
	if kind == "echelon":
		_slant = -_slant
	_answer("move")
	view.changed.emit()


## Гармати не їдуть за військом: у бою їх везуть, лише коли вибрано самі гармати.
func _stays(f) -> bool:
	return f.is_guns() and not sim.phase.deploying and selected.any(func(x): return not x.is_guns())


## Іти зараз або, із Shift, додати точку до шляху.
func _go(f, to: Vector2, look: Vector2, run: bool, queue: bool) -> void:
	if queue and f.order == "move" and not sim.phase.deploying:
		sim.cmd("queue_to", [f, to, look, run])
	else:
		sim.cmd("drop_path", [f])
		sim.cmd("order_move", [f, to, look, run])


## Перенести вибраних так, як вони стоять одне до одного: a → b. turn — не нести, а повернути довкола середини.
func carry_plan(a: Vector2, b: Vector2, turn: bool) -> Array:
	var go: Array = selected.filter(func(f): return f.active() and not _stays(f))
	var mid := Vector2.ZERO
	for f in go:
		mid += f.c / go.size()
	var ang := (a - mid).angle_to(b - mid) if turn else 0.0
	return go.map(func(f): return [f, mid + (f.c - mid).rotated(ang) + (Vector2.ZERO if turn else b - a), f.face.rotated(ang), f.wide])


func carry(a: Vector2, b: Vector2, turn := false, queue := false) -> void:
	commit()
	for p in carry_plan(a, b, turn):
		_go(p[0], p[1], p[2], p[0].hurry, queue)
	_answer("move")
	view.changed.emit()


## Вибрано лише стрільців із формацій і показано на ворога: стріляють саме вони, а формація робить своє.
func mark_parts(e, run := false) -> bool:
	if parts.is_empty() or not selected.is_empty() or not parts.all(func(b): return b.role in ["shot", "musket"] and b.f.blocks.size() > 1):
		return false
	var any := false
	var gone: Array = []
	for b in parts:
		if b.contact or b.ammo <= 0 or sim.fire.mark_gap(b, e) <= sim.fire.STEP_OUT or not sim.parts.may_split(b):
			any = sim.cmd("mark_foe", [b, e]) or any
			continue
		# далеко: рукав іде на постріл окремим загоном; B — вернути в стрій
		var g = sim.cmd("split_part", [b])
		sim.cmd("order_attack", [g, e.f, false, e])
		sim.cmd("mark_foe", [b, e])
		sim.cmd("put", [g, "run", run or g.hurry])
		gone.append(g)
	if not gone.is_empty():
		parts = parts.filter(func(b): return not b.f in gone)
		for g in gone:
			if not g in selected: selected.append(g)
	return any or not gone.is_empty()


func order_line(a: Vector2, b: Vector2, queue := false, plain := false) -> void:
	commit()
	for p in line_plan(a, b, plain):
		if _stays(p[0]):
			continue
		sim.cmd("order_wide", [p[0], p[3]])
		_go(p[0], p[1], p[2], p[0].hurry, queue)
	_answer("move")
	view.changed.emit()

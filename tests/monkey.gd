extends Node
## Мавпочка: грає у справжню гру через клавіші, мишу й кнопки, безладно. Шукає помилки скриптів, хворі числа, розбіжність запису й витоки пам'яті.
## godot --headless --fixed-fps 20 --path . res://tests/monkey.tscn -- [--n=11 --first=1 --sec=150 --battles=pavia,rocroi --speed=6 --editor]
## Друкує МАВПА — рядок на бій, ХИБА — що не так і де (битва, зерно, секунда). Помилки скриптів шукати в самому журналі: SCRIPT ERROR.
const Battle := preload("res://scripts/sim/battle.gd")
const KEYS := [KEY_P, KEY_BACKSPACE, KEY_K, KEY_HOME, KEY_END, KEY_0, KEY_TAB, KEY_APOSTROPHE, KEY_SLASH, KEY_L, KEY_SEMICOLON, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_Z, KEY_X, KEY_C, KEY_V, KEY_N, KEY_COMMA, KEY_M, KEY_J, KEY_O, KEY_H, KEY_R, KEY_F, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_B, KEY_G, KEY_I, KEY_U, KEY_BACKSLASH, KEY_T, KEY_Y, KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_ESCAPE, KEY_ENTER, KEY_F3, KEY_F1, KEY_SPACE]
var rng := RandomNumberGenerator.new()
var m
var at := ""
var said := {}
var did: Array = []              # останні дії: щоб було з чого починати


func _ready() -> void:
	var a := {"n": "11", "first": "1", "sec": "150", "battles": "", "speed": "6"}
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	load("res://scripts/view/gfx.gd").frozen = true
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var list: Array = Battle.BATTLES.keys().filter(func(k): return not k.begins_with("_") and (Battle.BATTLES[k].has("spirit") if a["battles"] == "" else k in a["battles"].split(",")))
	if a.has("editor"):
		for i in int(a["n"]):
			rng.seed = int(a["first"]) + i
			await _edit(list[i % list.size()], int(a["first"]) + i)
		print("МАВПА СКІНЧИЛА")
		get_tree().quit()
		return
	for i in int(a["n"]):
		var sd := int(a["first"]) + i
		rng.seed = sd
		seed(sd)
		await _fight(list[i % list.size()], sd, float(a["sec"]), float(a["speed"]))
	print("МАВПА СКІНЧИЛА")
	get_tree().quit()


func bad(what: String, more := "") -> void:
	if not said.has(what + at.get_slice(" ", 0)):
		said[what + at.get_slice(" ", 0)] = true
		print("ХИБА %s · %s %.1f с · %s · перед тим: %s" % [what, at, m.view.sim.t if m.view != null else 0.0, more, " ".join(did.slice(-6))])


func _fight(key: String, sd: int, sec: float, speed: float) -> void:
	at = "%s зерно %d" % [key, sd]
	Battle.weather_pick = ["", "", "rain", "chance"][rng.randi() % 4]
	m.start(key, rng.randi() % 2)
	await get_tree().process_frame
	var frames := 0
	var deals := 0
	var wait := rng.randi_range(5, 60)          # скільки кадрів вовтузиться на розстановці
	var start: BattleView = m.view
	while m.view == start and m.view != null and not m.view.sim.done and m.view.sim.t < sec and frames < 9000:
		var v: BattleView = m.view
		frames += 1
		if v.sim.phase.deploying and frames > wait:
			v.begin()
		if frames % 40 == 0:
			v.speed = speed
			v.paused = false
		if rng.randf() < 0.35:
			_act(v)
			deals += 1
		await get_tree().process_frame
		if m.view == v and frames % 10 == 0:
			_check(v)
	if m.view == null or m.view != start:
		print("МАВПА %s · вийшла з бою" % at)
	else:
		_tape(start, deals)
	# повтор, якщо бій скінчився, тоді меню чи одразу новий бій
	if m.view != null and m.view.sim.done:
		for i in 60:
			if rng.randf() < 0.3 and m.view != null: _act(m.view)
			await get_tree().process_frame
			if m.view == null: break
	m.to_menu()
	for i in 4: await get_tree().process_frame
	print("     пам'ять %d МБ, об'єктів %d, вузлів %d, сиріт %d" % [OS.get_static_memory_usage() / 1048576, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])


## Редактор карт: ті самі безладні кліки. Файлів не пише: «Зберегти» й усе, що кличе вікна, обходимо.
func _edit(key: String, sd: int) -> void:
	at = "редактор:%s зерно %d" % [key, sd]
	m.edit(key)
	await get_tree().process_frame
	var n := 0
	for i in 500:
		if m.editor == null: break
		var size := get_viewport().get_visible_rect().size
		var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		match rng.randi() % 7:
			0, 1: _click(p, MOUSE_BUTTON_LEFT if rng.randf() < 0.7 else MOUSE_BUTTON_RIGHT, rng.randf() < 0.2)
			2, 3: _drag(p, p + Vector2(rng.randfn(), rng.randfn()) * 150.0, MOUSE_BUTTON_LEFT if rng.randf() < 0.7 else MOUSE_BUTTON_RIGHT)
			4: _key([KEY_Z, KEY_Y, KEY_D, KEY_DELETE][rng.randi() % 4], rng.randf() < 0.3, false, true)
			5: _click(p, MOUSE_BUTTON_WHEEL_UP if rng.randf() < 0.5 else MOUSE_BUTTON_WHEEL_DOWN, false)
			6:
				var all: Array = m.editor.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled and not ["Зберегти", "Меню", "Грати", "Видалити", "Записати"].any(func(w): return w.to_lower() in str(b.get("text")).to_lower()))
				if not all.is_empty():
					var b: BaseButton = all[rng.randi() % all.size()]
					did.append("кнопка:%s" % b.get("text"))
					_click(b.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, false)
		n += 1
		await get_tree().process_frame
	print("МАВПА %s · дій %d · об'єктів %d, вузлів %d" % [at, n, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	m.to_menu()
	for i in 3: await get_tree().process_frame


## Одна дія гравця: клавіша, клік, протягування, кнопка панелі чи коліщатко.
func _act(v: BattleView) -> void:
	var size := get_viewport().get_visible_rect().size
	var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
	match rng.randi() % 10:
		0, 1, 2, 3:
			var k: int = KEYS[rng.randi() % KEYS.size()]
			if k == KEY_ESCAPE and rng.randf() < 0.8: return
			var shift := rng.randf() < 0.15 and k != KEY_J
			_key(k, shift, rng.randf() < 0.08, rng.randf() < 0.08)
		4, 5:
			_click(p, MOUSE_BUTTON_LEFT, rng.randf() < 0.2)
		6:
			_click(p, MOUSE_BUTTON_RIGHT, rng.randf() < 0.2)
		7:
			_drag(p, p + Vector2(rng.randfn(), rng.randfn()) * 160.0, MOUSE_BUTTON_RIGHT if rng.randf() < 0.7 else MOUSE_BUTTON_LEFT)
		8:
			var all: Array = m.get_node("%Hud").find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)
			if not all.is_empty():
				var b: BaseButton = all[rng.randi() % all.size()]
				if rng.randf() < 0.95 and (b.name.to_lower().contains("menu") or b.name.to_lower().contains("again")): return
				did.append("кнопка:" + b.name)
				_click(b.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, false)
		9:
			_click(p, MOUSE_BUTTON_WHEEL_UP if rng.randf() < 0.5 else MOUSE_BUTTON_WHEEL_DOWN, false)
	if did.size() > 40:
		did = did.slice(-12)


func _key(k: int, shift: bool, alt: bool, ctrl: bool) -> void:
	did.append("%s%s%s%s" % ["Shift+" if shift else "", "Alt+" if alt else "", "Ctrl+" if ctrl else "", OS.get_keycode_string(k)])
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		e.shift_pressed = shift
		e.alt_pressed = alt
		e.ctrl_pressed = ctrl
		get_viewport().push_input(e)


func _click(p: Vector2, b: int, shift: bool) -> void:
	_drag(p, p, b, shift)


func _drag(p: Vector2, q: Vector2, b: int, shift := false) -> void:
	did.append("%s%d(%d,%d→%d,%d)" % ["Shift+" if shift else "", b, p.x, p.y, q.x, q.y])
	for i in 6:
		var at_p := p.lerp(q, clampf((i - 1) / 3.0, 0.0, 1.0))
		var e: InputEventMouse
		if i in [1, 5]:
			e = InputEventMouseButton.new()
			e.button_index = b
			e.pressed = i == 1
		else:
			e = InputEventMouseMotion.new()
			e.relative = (q - p) / 3.0
			e.button_mask = (1 << (b - 1)) if i > 1 else 0
		e.position = at_p
		e.global_position = at_p
		e.shift_pressed = shift
		get_viewport().push_input(e)


func _check(v: BattleView) -> void:
	var s = v.sim
	v.pump.finish()
	for f in s.forms:
		if not f.c.is_finite() or not f.face.is_finite() or not is_finite(f.morale) or not is_finite(f.fatigue):
			bad("хворе число в загоні", "%s c=%s дух=%s" % [f.name, f.c, f.morale])
		if f.active() and not f.leaving and maxf(absf(f.c.x), absf(f.c.y)) > 320.0:
			bad("загін за полем", "%s %s" % [f.name, f.c])
		if f.morale < -200.0 or f.fatigue < -1.0 or f.fatigue > 200.0:
			bad("дух чи втома поза межами", "%s дух=%.0f утома=%.0f" % [f.name, f.morale, f.fatigue])
		if f.active() and f.men() == 0:
			bad("порожній загін живий", f.name)
		for b in f.blocks:
			if b.n < 0 or b.n > b.n0 + 400 or not b.c.is_finite():
				bad("частина з дивним числом", "%s/%s n=%d c=%s" % [f.name, b.id, b.n, b.c])
	for f in v.hand.selected:
		if f == null or f.side != v.player_side:
			bad("вибрано чужого", str(f.name if f != null else "null"))
	var cam: Vector3 = v.lens.cam.global_position if "cam" in v.lens and v.lens.cam != null else Vector3.ZERO
	if not cam.is_finite():
		bad("камера зникла", str(cam))


## Запис мусить відтворити бій точно, хоч що натискали.
func _tape(v: BattleView, deals: int) -> void:
	v.pump.finish()
	var s = v.sim
	var path := "user://monkey.json"
	s.tape.save(path)
	var tp = Battle.Tape.read(path)
	if tp == null:
		bad("запис не читається")
		return
	var r = tp.open(Battle)
	while r.ticks < s.ticks and tp.step(r):
		r.events.clear()
	var same: bool = tp.drift_at < 0 and (r.ticks >= s.ticks - Battle.Tape.EVERY)          # наказ, відданий після останнього тику, у звірку ще не потрапив
	if not same:
		bad("запис розійшовся", "тик %d із %d: %s" % [tp.drift_at, s.ticks, tp.drift_why])
	print("МАВПА %s · %.0f с, дій %d, наказів %d, скінчено %s, запис %s" % [at, s.t, deals, tp.cmds.size(), s.done, "збігся" if same else "РОЗІЙШОВСЯ"])
	r.close()
	DirAccess.remove_absolute(path)

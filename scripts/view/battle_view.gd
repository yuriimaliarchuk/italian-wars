extends "res://scripts/view/battle_scars.gd"
## Показ бою: крутить симуляцію, розбирає її події (залпи, ядра, вибухи) на картинку й звук, приймає накази мишею.

signal changed          # змінився вибір
signal ended
signal alert(p, side, kind)   # тривога на мінікарті

const Battle := preload("res://scripts/sim/battle.gd")
const Replay := preload("res://scripts/view/replay.gd")
const Pump := preload("res://scripts/view/pump.gd")
const DRAG := 12.0

var speed := 1.0
var paused := false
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
var _acc := 0.0
var _dbl := false
var _rot := false
var _said := false
var banner_at := Callable()      # чий прапорець під курсором: ставить накладка (overlay.gd)
var rec                          # запис бою (replay.gd)
var replaying := false
var r_tick := 0
var _r_ev := 0                   # скільки подій повтору вже показано


func start(key: String, side: int) -> void:
	player_side = side
	sim = Battle.new()
	sim.launch(key, side)
	sim.record(side)
	pump = Pump.new(_tick)
	_build_world()
	_build_units()
	_build_camera()
	build_scene()
	_upload()
	var mine: Array = my_forms()
	selected = [mine[0]]


## Розстановка: час стоїть, накази переставляють загони миттєво.
func deploy() -> void:
	sim.cmd("deploy", [player_side])
	_upload()
	draw_works()
	show_zone(sim.phase.deploy_zone(player_side))
	changed.connect(_resettle)


func _resettle() -> void:
	if sim != null and sim.phase.deploying:
		sim.cmd("settle", [player_side])
		_upload()
		draw_works()


func begin() -> void:
	if sim.phase.deploying:
		sim.cmd("begin")
		rec = Replay.new(sim)
		draw_works()
		hide_zone()
		Snd.play("horn")
		changed.emit()


## Формації, з якими вийшли на поле (без відокремлених загонів): картки й клавіші 1–9.
func my_forms() -> Array:
	return sim.forms.filter(func(f): return f.side == player_side and f.parent == null)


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
	changed.emit()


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
	changed.emit()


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
	changed.emit()


var tape_path := ""
var pump                        # рахує тик на своєму потоці (pump.gd)
var _step := 0.0                # на скільки бій просунувся за кадр: щоб передбачити наступний


## Один тик бою із записом. Може йти не в головному потоці: картинки тут не чіпати.
func _tick() -> void:
	sim.tick()
	if rec != null and not sim.done:
		rec.add()


## На паузі: рівно один тик, щоб роздивитись, хто що робить.
func one_tick() -> void:
	if sim.phase.deploying or sim.done:
		return
	paused = true
	pump.take()
	_consume()
	_upload()


func _enter_tree() -> void:
	get_tree().process_frame.connect(_sim_wait)
	RenderingServer.frame_pre_draw.connect(_sim_go)


func _exit_tree() -> void:
	get_tree().process_frame.disconnect(_sim_wait)
	RenderingServer.frame_pre_draw.disconnect(_sim_go)
	if pump != null:
		pump.close()
	save_tape()
	if sim != null:
		sim.close()
		sim = null
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	if quality != null and get_viewport().size_changed.is_connected(quality.apply):
		get_viewport().size_changed.disconnect(quality.apply)
	Snd.loop("drums", -80.0, 100.0)
	for s in ["melee", "crowd", "hooves", "trot", "march", "field", "rain"]:
		Snd.loop(s, -80.0, 100.0)


## Далі йдуть ввід, накази й показ: бій мусить стояти.
func _sim_wait() -> void:
	if pump != null:
		pump.stop()


func _input(_ev: InputEvent) -> void:
	_sim_wait()


## Усе, що показ читає, прочитано. Наступний кадр захоче тик — рахуємо його, поки малюється цей.
func _sim_go() -> void:
	if pump == null or paused or replaying or sim.phase.deploying or not is_processing():
		return
	if _acc + _step >= sim.TICK:
		pump.go()


## «Чорна скринька»: файл оновлюється що десять секунд бою, тож лишається й після падіння гри.
func save_tape() -> String:
	if sim == null or sim.tape == null or rec == null or sim.done and _said:
		return tape_path
	if tape_path == "":
		sim.Tape.prune()
		tape_path = "%s/%s_%s.json" % [sim.Tape.DIR, Time.get_datetime_string_from_system().replace(":", "-"), sim.key]
	sim.tape.save(tape_path)
	return tape_path


func _process(delta: float) -> void:
	if sim == null:
		return
	delta = minf(delta, 0.1)
	_sim_wait()
	if sim.phase.deploying:
		clock += delta
	elif paused and pump.ready:      # паузу натиснули, коли тик уже пораховано: показати його, щоб картинка й бій не розійшлись
		pump.take()
		_acc -= sim.TICK
		_consume()
		_upload()
	elif not paused:
		var d := delta * speed
		clock += d
		_step = d * float(sim.B["PACE"])
		_acc += _step
		var k := 0
		while (_acc >= sim.TICK or pump.ready and not replaying) and k < 8:
			_acc -= sim.TICK
			if replaying:
				_replay_step()
			else:
				pump.take()
				if sim.ticks % 200 == 0 or sim.done:
					save_tape()
			k += 1
			_consume()
		if k == 8:
			_acc = 0.0
		if k > 0:
			_upload()
	_frame_camera(delta)       # спершу камера: від неї залежить, хто картинка, а хто модель
	# готовий наперед тик могли взяти на мить раніше: тоді частка трохи від'ємна, і крива просто йде далі без зупинки
	_frame_units(clampf(_acc / sim.TICK, -0.4, 1.0))
	if Gfx.full:
		_frame_nature(cam, target, dist, clock)
		if not sim.phase.deploying or not paused:
			_adapt(delta)
	_frame_weather()
	_frame_night(clampf(_acc / sim.TICK, 0.0, 1.0))
	_frame_goal(delta)
	_frame_shots()
	_frame_scars(delta, not paused and not sim.phase.deploying)
	_frame_marks(delta)
	_frame_ground(delta, sim.side_forms(player_side) if show_all() else (selected if parts.is_empty() or not selected.is_empty() else [parts[0].f]))
	_ambience(delta)
	for m in marks:
		m["t"] += delta
	marks = marks.filter(func(m): return m["t"] < 0.9)
	var n := selected.size()
	selected = selected.filter(func(f): return f.active())
	parts = parts.filter(func(b): return b.n > 0 and b.f.active())
	if selected.size() != n:
		changed.emit()
	if sim.done and not _said:
		_said = true
		get_tree().create_timer(3.0).timeout.connect(func(): ended.emit())


# ---------- Повтор ----------

func can_replay() -> bool:
	return rec != null and rec.ok and rec.frames.size() > 10


func start_replay() -> void:
	if not can_replay():
		return
	selected = []
	parts = []
	marks = []
	sim.contacts = []
	replaying = true
	paused = false
	speed = 1.0
	show_arcs([])
	r_tick = 0
	seek(1, true)
	changed.emit()


func stop_replay() -> void:
	seek(rec.frames.size() * 2)
	replaying = false
	sim.done = true
	changed.emit()
	ended.emit()


func _replay_clock(k: int) -> float:
	return 10.0 + k * sim.TICK / float(sim.B["PACE"])


func _replay_step() -> void:
	var last: int = rec.frames.size() * 2
	if r_tick >= last:
		paused = true
		_acc = 0.0
		return
	r_tick += 1
	rec.show_tick(r_tick)
	sim.events = []
	while _r_ev < rec.events.size() and int(rec.events[_r_ev][0]) < r_tick:
		sim.events.append(rec.events[_r_ev][1])
		_r_ev += 1


## Стрибнути на тик k. Назад — поле чисте, і полеглі лягають наново.
func seek(k: int, fresh := false) -> void:
	k = clampi(k, 1, rec.frames.size() * 2)
	if k < r_tick or fresh:
		_r_ev = 0
		clear_fallen()
		clear_scars()
	for i in PUFFS:
		_puffs.set_instance_transform(i, Transform3D(Basis(Vector3(-999, 0, 0), Vector3.UP, Vector3.BACK), Vector3.ZERO))
	while _r_ev < rec.events.size() and int(rec.events[_r_ev][0]) < k:
		var e: Dictionary = rec.events[_r_ev][1]
		clock = _replay_clock(int(rec.events[_r_ev][0]))
		if e["k"] == "dead":
			corpse(e["p"], e["role"], e["f"], e["v"], e["who"])
			bleed(e["p"], e["role"])
		elif e["k"] == "prisoner":
			kneel(e["p"], e["role"], e["f"], e["who"])
		_r_ev += 1
	r_tick = k
	clock = _replay_clock(k)
	_acc = 0.0
	sim.events = []
	rec.show_tick(k)
	_at.clear()
	_upload()


# ---------- Події ----------

func _gain(p: Vector2) -> float:
	return -clampf((cam.position.distance_to(to3(p)) - 40.0) * 0.045, 0.0, 16.0)


func _consume() -> void:
	for e in sim.events:
		match e["k"]:
			"dead":
				corpse(e["p"], e["role"], e["f"], e["v"], e["who"])
				bleed(e["p"], e["role"])
				if e["role"] == "pike" and randf() < 0.75:
					drop_pike(e["p"], float(e["who"][0]) + randf_range(-0.8, 0.8))
			"volley":
				_fx_volley(e)
			"cannon":
				_fx_cannon(e)
			"clash":
				alert.emit(e["p"], player_side, "clash")
				Snd.play("clash", _gain(e["p"]))
				_yell(e["p"], 2.0)
				for i in 6:
					puff(to3(e["p"] + Vector2(randf_range(-9, 9), randf_range(-5, 5)), 0.5), 4.0, 3.0, 2)
			"impact":
				# удар лави: земля летить уздовж усього фронту, камера здригається
				for i in 34:
					var q: Vector2 = e["p"] + e["side"] * randf_range(-e["w"], e["w"]) + e["dir"] * randf_range(-2.0, 5.0)
					puff(to3(q, randf_range(0.2, 1.2)), randf_range(2.0, 4.6), randf_range(1.2, 2.6), 2, randf() * 0.5)
				shake = maxf(shake, 1.35 * float(e.get("k2", 1.0)) * clampf(1.0 - cam.position.distance_to(to3(e["p"])) / 160.0, 0.0, 1.0))
				Snd.play("clash", _gain(e["p"]) + 7.0, 0.8)
			"scatter":
				Snd.play("panic", _gain(e["p"]) - 4.0)
				alert.emit(e["p"], e["side"], "waver")
			"breach":
				_yell(e["p"], 4.0)
				Snd.play("clash", _gain(e["p"]) + 4.0, 0.85)
				for i in 10:
					puff(to3(e["p"] + Vector2(randf_range(-4, 4), randf_range(-4, 4)), 0.4), 3.0, 2.0, 2)
				shake = maxf(shake, 0.6 * clampf(1.0 - cam.position.distance_to(to3(e["p"])) / 90.0, 0.0, 1.0))
				alert.emit(e["p"], e["side"], "clash")
			"charge":
				Snd.play("neigh", _gain(e["p"]) + 2.0)
				_yell(e["p"], 3.0)
				alert.emit(e["p"], e["side"], "clash")
			"horn":
				Snd.play("horn", _gain(e["p"]) + 3.0)
			"surge":
				_yell(e["p"], -2.0 + minf(3.0, float(e["n"]) / 80.0))
				Snd.play("clash", _gain(e["p"]) - 2.0)
			"groan":
				Snd.play("groan", _gain(e["p"]) + minf(4.0, float(e["n"]) * 0.3))
			"rout":
				Snd.play("panic", _gain(e["p"]))
				if e["side"] != player_side:
					Snd.play("cheer", _gain(e["p"]) - 3.0)
				alert.emit(e["p"], e["side"], "rout")
			"rally":
				Snd.play("cheer", _gain(e["p"]))
				alert.emit(e["p"], e["side"], "rally")
			"works":
				draw_works()
			"prisoner":
				kneel(e["p"], e["role"], e["f"], e["who"])
			"general":
				Snd.play("panic", _gain(e["p"]) + 3.0)
				alert.emit(e["p"], e["side"], "rout")
			"goal":
				Snd.play("cheer", _gain(e["p"]) + 2.0)
				alert.emit(e["p"], player_side, "clash")
			"recoil":
				recoil(e["b"], e["i"])
			"rear":
				Snd.play("neigh", _gain(e["p"]))
			"ping":
				alert.emit(e["p"], e["side"], e["why"])
			"canister":
				_fx_canister(e)
			"blast":
				_fx_blast(e["p"])
			"ground", "tree":
				_fx_hit(e)
	sim.events.clear()
	# гул рукопашної й пил з-під копит
	if randf() < 0.02 * sim.contacts.size():
		var ct: Array = sim.contacts.pick_random()
		Snd.play("clash", _gain(ct[0].c) - 4.0)
	for f in sim.forms:
		if f.is_cav() and f.active() and f.moved > 0.5 and (f.gallop or randf() < 0.35):
			var b = f.blocks[0]
			if f.gallop:         # земля двигтить, коли лава скаче повз камеру
				shake = maxf(shake, 0.55 * clampf(b.n / 60.0, 0.3, 1.0) * clampf(1.0 - cam.position.distance_to(to3(f.c)) / 70.0, 0.0, 1.0))
			for i in (4 if f.gallop else 1):
				puff(to3(b.pos[randi() % int(b.n)], 0.3), 3.2, 2.6, 2)


var _yelled := -9.0

## Клич натовпу; два загони поруч не кричать в ту саму мить.
func _yell(p: Vector2, loud: float) -> void:
	if clock - _yelled < 0.7:
		return
	_yelled = clock
	Snd.play("shout", _gain(p) + loud)


## Кулі й ядра, що зараз у повітрі: короткі риски за рухом.
var _shot_mesh := ImmediateMesh.new()
var _shot_node: MeshInstance3D
var _balls: Array = []

func _frame_shots() -> void:
	if _shot_node == null:
		_shot_node = MeshInstance3D.new()
		_shot_node.mesh = _shot_mesh
		_shot_node.material_override = _flat_mat()
		_shot_node.custom_aabb = AABB(Vector3(-460, -20, -460), Vector3(920, 80, 920))
		add_child(_shot_node)
	_shot_mesh.clear_surfaces()
	var s: PackedFloat32Array = sim.nat.shots_buffer() if not replaying else rec.shots(r_tick)
	var used := 0
	var lead: float = _acc - sim.TICK
	if not s.is_empty():
		_shot_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, s.size(), 7):
		var v := Vector3(s[i + 3], s[i + 4], s[i + 5])
		var p := Vector3(s[i], s[i + 1], s[i + 2]) + Vector3(0, _roll(Vector2(s[i], s[i + 2])), 0) + v * lead
		if s[i + 6] == 1.0:
			if used >= _balls.size():
				var ball := MeshInstance3D.new()
				var sp := SphereMesh.new()
				sp.radius = 0.17
				sp.height = 0.34
				sp.material = _mat("#1c1a18")
				ball.mesh = sp
				add_child(ball)
				_balls.append(ball)
			_balls[used].position = p
			_balls[used].show()
			used += 1
		var tail := p - v.normalized() * (3.2 if s[i + 6] == 1.0 else 2.2)
		var w := (cam.position - p).cross(v).normalized() * maxf(0.02, cam.position.distance_to(p) * 0.0007)
		var c := Color(1.0, 0.93, 0.75, 0.55)
		for q in [[p - w, c], [p + w, c], [tail, Color(c, 0.0)]]:
			_shot_mesh.surface_set_color(q[1])
			_shot_mesh.surface_add_vertex(q[0])
	if not s.is_empty():
		_shot_mesh.surface_end()
	for i in range(used, _balls.size()):
		_balls[i].hide()


## Куди влучило повз людей: фонтанчик землі або тріски.
func _fx_hit(e: Dictionary) -> void:
	var p: Vector3 = e["p"]
	if e["kind"] == 1:
		for i in 3:
			puff(p + Vector3(randf_range(-0.6, 0.6), 0.3 + i * 0.7, randf_range(-0.6, 0.6)), 2.4, 2.4, 2, i * 0.04)
	elif randf() < 0.35:
		puff(p + Vector3(0, 0.15, 0), 0.8, 1.1, 2)


func _fx_volley(e: Dictionary) -> void:
	var b = e["b"]
	var dir: Vector2 = e["dir"]
	var salvo: bool = e["salvo"]
	for v in vis:
		if v["b"] == b:
			v["mats"][1].set_shader_parameter("shot_t", clock)
			break
	Snd.play("salvo" if salvo else "shot", _gain(b.c))
	night_flash(b.c + dir * (b.hd + 1.0), 1.6 if salvo else 0.8)
	var fw: Vector2 = b.face
	var rt := Vector2(-fw.y, fw.x)
	var cnt := mini(int(e["count"]), 40)
	var who: Array = e["who"]
	for i in cnt:
		# спалах — у того, хто справді стріляв
		var m: int = who[randi() % who.size()] if cnt < who.size() else who[i]
		var p: Vector2 = b.pos[m] + dir * 1.3 if m < b.n else b.c + rt * randf_range(-b.hw, b.hw) + fw * b.hd
		var dl := randf() * (0.12 if salvo else 0.22)
		var up := 2.5 if b.pistol else 1.75
		puff(to3(p, up), 0.9, 0.09, 1, dl)
		if i % 2 == 0:
			puff(to3(p + dir * randf_range(0.5, 2.5), up - 0.15), randf_range(3.4, 5.6), randf_range(11.0, 20.0) * (1.2 if salvo else 1.0), 0, dl)


func _fx_cannon(e: Dictionary) -> void:
	var p: Vector2 = e["p"]
	var to: Vector2 = e["to"]
	var dir := (to - p).normalized()
	var k := 0.55 if e["light"] else 1.0
	night_flash(p + dir * 3.0, 2.0 * k)
	Snd.play("cannon", _gain(p) + (0.0 if k == 1.0 else -5.0), 1.0 if k == 1.0 else 1.4)
	puff(to3(p + dir * 1.5, 1.6), 4.5 * k, 0.12, 1)
	for i in int(9 * k) + 2:
		puff(to3(p + dir * (1.0 + i * 1.1) + Vector2(randf() - 0.5, randf() - 0.5) * 2.0, 1.5 + randf()), randf_range(4.5, 7.5) * k, randf_range(10, 20), 0, i * 0.02)
	shake = maxf(shake, 0.25 * k * clampf(1.0 - cam.position.distance_to(to3(p)) / 120.0, 0.0, 1.0))
	if e.has("real"):
		return              # ядро летить саме, його малює _frame_shots
	# ядро: летить і підстрибує, здіймаючи землю
	var ball := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.22 * k + 0.06
	sp.height = sp.radius * 2.0
	sp.material = _mat("#1c1a18")
	ball.mesh = sp
	add_child(ball)
	var L := p.distance_to(to)
	var tw := create_tween()
	tw.tween_method(func(u: float): ball.position = to3(p.lerp(to, u), 0.5 + 2.6 * absf(cos(u * PI * 1.5)) * (1.0 - u)), 0.0, 1.0, L / 260.0)
	tw.tween_callback(ball.queue_free)
	for i in 3:
		puff(to3(p.lerp(to, 0.7 + i * 0.13), 0.4), 2.6 * k, 2.2, 2, L / 260.0 * (0.7 + i * 0.13))


func _fx_canister(e: Dictionary) -> void:
	var p: Vector2 = e["p"]
	var dir: Vector2 = e["dir"]
	var k := 0.55 if e["light"] else 1.0
	Snd.play("cannon", _gain(p) - (5.0 if e["light"] else 0.0), 1.2)
	puff(to3(p + dir * 1.5, 1.6), 5.5 * k, 0.12, 1)
	for i in int(12 * k) + 3:
		puff(to3(p + dir.rotated(randf_range(-0.35, 0.35)) * randf_range(1.0, 13.0), 1.2 + randf()), randf_range(4.0, 7.0) * k, randf_range(9, 17), 0, i * 0.015)


## Фон: барабани на марші, гул натовпу поблизу рукопашної.
func _ambience(delta: float) -> void:
	var quiet: bool = paused or sim.done
	var drums := -60.0
	var roar := -60.0
	var hum := -60.0
	var ride := -60.0
	var trot := -60.0
	var feet := -60.0
	if not quiet:
		for f in sim.forms:
			if not f.active():
				continue
			var g := _gain(f.c)
			if f.moved > 0.4 and not f.is_cav() and not f.engaged and f.blocks.size() > 1:
				drums = maxf(drums, -13.0 + g * 0.8)
			if f.moved > 0.4 and not f.is_cav() and not f.engaged:
				feet = maxf(feet, -12.0 + g * 1.2)
			if not f.is_cav() and not f.is_guns():
				hum = maxf(hum, -17.0 + g * 1.3 + (3.0 if f.engaged else 0.0))
			elif f.is_cav() and f.moved > 0.4:
				if f.run:
					ride = maxf(ride, -6.0 + g * 0.9)
				else:
					trot = maxf(trot, -11.0 + g * 0.9)
			if f.engaged:
				roar = maxf(roar, -11.0 + g)
		if sim.phase.deploying:
			drums = maxf(drums, -21.0)
	Snd.loop("drums", drums, delta)
	Snd.loop("melee", roar, delta)
	Snd.loop("crowd", hum, delta)
	Snd.loop("hooves", ride, delta)
	Snd.loop("trot", trot, delta)
	Snd.loop("march", feet, delta)
	Snd.loop("rain", -60.0 if quiet or sim.rain < 0.05 else -26.0 + 14.0 * sim.rain, delta)
	Snd.loop("field", -60.0 if paused else -20.0, delta)



func _fx_blast(p: Vector2) -> void:
	Snd.play("cannon", 4.0, 0.55)
	Snd.play("cannon", 2.0, 0.8)
	shake = 1.5
	for i in 6:
		puff(to3(p + Vector2(randf_range(-4, 4), randf_range(-4, 4)), 2.0 + i), 14.0, 0.25 + i * 0.04, 1, i * 0.03)
	for i in 60:
		var a := randf() * TAU
		puff(to3(p + Vector2(cos(a), sin(a)) * randf() * 11.0, randf() * 18.0), randf_range(9, 18), randf_range(12, 26), 3 if i % 3 else 0, randf() * 0.5)
	var l := OmniLight3D.new()
	l.light_color = Color("#ffb45a")
	l.light_energy = 14.0
	l.omni_range = 110.0
	l.position = to3(p, 9.0)
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 1.3)
	tw.tween_callback(l.queue_free)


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


func _frame_marks(delta: float) -> void:
	hover = null
	if not (selected.is_empty() and parts.is_empty()) and drag_from == Vector2.INF and box_from == Vector2.INF and get_viewport().gui_get_hovered_control() == null:
		var w := pick(get_viewport().get_mouse_position())
		var foe = form_at(w, 1 - player_side)
		if foe != null:
			hover = part_at(w, foe)
	_ghost_t -= delta
	if drag_from != Vector2.INF and drag_from.distance_to(drag_to) > DRAG:
		if _ghost_t <= 0.0:
			_ghost_t = 0.04
			show_ghosts(line_plan(pick(drag_from), pick(drag_to)))
	elif carry_from != Vector2.INF and carry_from.distance_to(drag_to) > DRAG:
		if _ghost_t <= 0.0:
			_ghost_t = 0.04
			show_ghosts(carry_plan(pick(carry_from), pick(drag_to), carry_turn))
	elif _ghost_t <= 0.0:
		_ghost_t = 0.3
		var plan: Array = []
		for f in (sim.side_forms(player_side) if show_all() else selected):
			if f.order == "move" and f.c.distance_to(f.dest) > 3.0:
				plan.append([f, f.dest, f.dest_face if f.dest_face != Vector2.ZERO else (f.dest - f.c).normalized(), f.shape()])
				var from: Vector2 = f.dest
				for w in f.path:
					plan.append([f, w[0], w[1] if w[1] != Vector2.ZERO else (w[0] - from).normalized(), f.shape()])
					from = w[0]
		show_ghosts(plan)


func mark_color(b) -> Color:      # override
	var c := _mark(b)
	# на папері яскраві кільця ріжуть око: там вони наче обведені сангіною
	return Color(c.lerp(Color(0.30, 0.17, 0.11), 0.82), c.a * 0.5) if Gfx.ink and Gfx.full and c.a > 0.0 else c


func _mark(b) -> Color:
	if b in parts:
		return Color(0.45, 1.0, 0.55, 1.0)
	if b.f in selected:
		return Color(1.0, 0.92, 0.45, 0.95)
	if b == hover:
		return Color(1.0, 0.35, 0.22, 1.0)
	for f in selected:
		if f.order == "attack" and (f.tpart == b or (f.tpart == null and f.target == b.f)):
			return Color(0.9, 0.25, 0.18, 0.75)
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
	for f in list:
		if f.active() and f.side == player_side:
			if not f in selected:
				selected.append(f)
			elif add and list.size() == 1:
				selected.erase(f)
	changed.emit()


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
				if ev.pressed: zoom_soft(ev.position, 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed: zoom_soft(ev.position, 1.0 / 1.12)
			MOUSE_BUTTON_MIDDLE:
				_rot = ev.pressed
			MOUSE_BUTTON_LEFT:
				if replaying:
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
						carry(pick(carry_from), pick(ev.position), carry_turn, ev.shift_pressed)
					else:
						var w1 := pick(ev.position)
						var f1 = form_at(w1, player_side)
						if f1 != null:
							select_part(part_at(w1, f1), _add)
					carry_from = Vector2.INF
				elif box_from != Vector2.INF:
					var add := _add
					if box_from.distance_to(ev.position) > DRAG:
						var r := Rect2(box_from, Vector2.ZERO).expand(ev.position)
						select(sim.side_forms(player_side).filter(func(f): return f.active() and f.blocks.any(func(b): return b.n > 0 and r.has_point(on_screen(b.c)))), add)
					else:
						var w0 := pick(ev.position)
						var f = banner_at.call(ev.position) if banner_at.is_valid() else null
						if f == null or f.side != player_side:
							f = form_at(w0, player_side)
						if ev.alt_pressed and f != null:
							select_part(part_at(w0, f), add)
						elif f != null and ev.double_click:
							select(sim.side_forms(player_side).filter(func(g): return g.type == f.type))
						elif f != null or not add:
							pick_form(f, add)
					box_from = Vector2.INF
			MOUSE_BUTTON_RIGHT:
				if replaying:
					pass
				elif ev.pressed:
					drag_from = ev.position
					drag_to = ev.position
					_dbl = ev.double_click
				elif drag_from != Vector2.INF:
					if drag_from.distance_to(ev.position) > DRAG:
						order_line(pick(drag_from), pick(ev.position), ev.shift_pressed)
					else:
						order_at(pick(ev.position), _dbl, ev.shift_pressed)
					drag_from = Vector2.INF
	elif ev is InputEventMouseMotion:
		if _rot:
			yaw -= ev.relative.x * 0.006
			pitch += ev.relative.y * 0.005
		if box_from != Vector2.INF:
			box_to = ev.position
		var from: Vector2 = drag_from if drag_from != Vector2.INF else carry_from
		if from != Vector2.INF:
			drag_to = ev.position
			if from.distance_to(drag_to) > DRAG:
				commit()             # тягнуть — отже, це наказ іти: вибрані частини відокремлюються
	elif ev is InputEventMagnifyGesture:
		zoom_at(ev.position, ev.factor)
	elif ev is InputEventPanGesture:
		if ev.shift_pressed:
			yaw += ev.delta.x * 0.03
			pitch -= ev.delta.y * 0.02
		else:
			pan(ev.delta * dist * 0.02)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		_key(ev)


# ---------- Групи й клавіші, як у Total War ----------

var groups := {}                # номер → [формації]
signal toggle_ui

func group_of(f) -> int:
	for k in groups:
		if f in groups[k]:
			return k
	return 0


## Формація разом із відокремленими від неї загонами.
func whole(f) -> Array:
	return ([f] + sim.parts.children(f)).filter(func(g): return g.active() and not g.blocks.is_empty())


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
	if not list.is_empty():
		groups[k] = list.duplicate()


## G: зібрати вибраних у групу або розпустити її.
func toggle_group() -> void:
	if selected.is_empty():
		return
	var g := group_of(selected[0])
	if g > 0 and selected.all(func(f): return f in groups[g]) and selected.size() == groups[g].filter(func(f): return f.active()).size():
		groups.erase(g)
	elif selected.size() > 1:
		var k := 1
		while groups.has(k) and k < 9:
			k += 1
		set_group(k, selected)


func _select_where(fn: Callable) -> void:
	select(sim.side_forms(player_side).filter(fn))


## R: ходою чи бігом, і для теперішнього наказу, і для наступних.
func toggle_run() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.hurry)
	for f in selected:
		sim.cmd("put", [f, "hurry", on])
		if f.order in ["move", "attack"]:
			sim.cmd("put", [f, "run", on])
	changed.emit()


func halt() -> void:
	commit()
	for f in selected:
		sim.cmd("order_halt", [f])
	changed.emit()


## Крок уперед чи назад, не повертаючись.
func step(d: float) -> void:
	commit()
	for f in selected:
		if _stays(f):
			continue
		sim.cmd("drop_path", [f])
		sim.cmd("order_move", [f, (f.dest if f.order == "move" else f.c) + f.face * d, f.face])
	changed.emit()


func rotate_sel(a: float) -> void:
	commit()
	for f in selected:
		var base: Vector2 = f.dest_face if f.dest_face != Vector2.ZERO else f.face
		sim.cmd("drop_path", [f])
		sim.cmd("order_move", [f, f.c, base.rotated(a)])
	changed.emit()


func _ctrl_key(kc: int) -> bool:
	match kc:
		KEY_A: select(sim.side_forms(player_side))
		KEY_I: _select_where(func(f): return not f.is_cav() and not f.is_guns())
		KEY_M: _select_where(func(f): return f.has_shot() and not f.is_guns())
		KEY_C: _select_where(func(f): return f.is_cav())
		KEY_B: _select_where(func(f): return f.is_guns())
		KEY_T: speed = {0.5: 1.0, 1.0: 2.0, 2.0: 4.0}.get(speed, 0.5)
		_:
			if kc < KEY_1 or kc > KEY_9:
				return false
			set_group(kc - KEY_0, selected)
	return true


func _key(ev: InputEventKey) -> void:
	var kc := ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	if replaying and not (kc in [KEY_P, KEY_K, KEY_N, KEY_COMMA] or kc == KEY_T and (ev.ctrl_pressed or ev.meta_pressed)):
		return
	if ev.ctrl_pressed or ev.meta_pressed:
		if not _ctrl_key(kc):
			return
	elif sim.phase.deploying and kc in [KEY_ENTER, KEY_KP_ENTER]:
		begin()
	elif kc in [KEY_ENTER, KEY_KP_ENTER]:
		select([])
	elif kc == KEY_P:
		if not sim.phase.deploying:
			paused = not paused
	elif kc == KEY_BACKSPACE:
		halt()
	elif kc == KEY_K:
		toggle_ui.emit()
	elif kc in [KEY_HOME, KEY_END]:
		if not selected.is_empty():
			target = selected[0].c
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
			target = g[0].c
		select(g, ev.shift_pressed)
	elif kc >= KEY_1 and kc <= KEY_9:
		var mine := my_forms()
		var i := kc - KEY_1
		if i < mine.size():
			var all := whole(mine[i])
			if not all.is_empty() and not ev.shift_pressed and selected == all:
				target = all[0].c
			select(all, ev.shift_pressed)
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
		apply_style()
	elif kc == KEY_COMMA:
		Gfx.lines = (Gfx.lines + 1) % 3
		Gfx.save()
	elif kc == KEY_M:
		do_merge()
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
	elif kc == KEY_T:
		toggle_skirmish()
	elif kc == KEY_Y:
		toggle_fire()
	else:
		return
	changed.emit()
	get_viewport().set_input_as_handled()


## −1 — вужче й глибше, 1 — ширше й тонше.
func reshape(dir: int) -> void:
	commit()
	for f in selected:
		sim.cmd("order_wide", [f, f.wide * (1.25 if dir > 0 else 0.8)])
	changed.emit()


## Ініціатива: чи йдуть рукави й резерв у бій самі.
func toggle_free() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.free)
	for f in selected:
		sim.cmd("put", [f, "free", on])
	changed.emit()


## Перестрілка: чи відходять стрільці, коли ворог близько.
func toggle_skirmish() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.skirmish)
	for f in selected:
		sim.cmd("put", [f, "skirmish", on])
	changed.emit()


## Самостійність: загін сам відповідає на загрозу.
func toggle_auto() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.auto)
	for f in selected:
		sim.cmd("put", [f, "auto", on])
	changed.emit()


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
	changed.emit()


func toggle_fire() -> void:
	commit()
	var on: bool = not selected.all(func(f): return f.fire)
	for f in selected:
		sim.cmd("put", [f, "fire", on])
	changed.emit()


## «В рукопашну»: найближчий ворог або вже обрана ціль, бігом.
func selected_list() -> Array:      # override
	return selected


## J: поволі відступати, не припиняючи битись.
func give_ground() -> void:
	if sim.phase.deploying:
		return
	commit()
	for f in selected:
		sim.cmd("order_give", [f])
	changed.emit()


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
	changed.emit()


## O, лише на розстановці: кілки чи тури перед строєм.
func put_work() -> void:
	if not sim.phase.deploying:
		return
	for f in selected:
		sim.cmd("cycle_work", [f])
	changed.emit()


func order_charge() -> void:
	if sim.phase.deploying:
		return
	commit()
	for f in selected:
		if f.is_guns():
			continue
		# самі стрільці, що вже йдуть у рукопашну, вертаються до стрільби
		var back: bool = f.core_role() == "" and f.order == "attack" and f.close_in and f.has_shot() and not f.engaged
		sim.cmd("order_attack", [f, f.target if f.target != null else sim.ai.nearest_foe(f), not back])
	changed.emit()


func order_at(w: Vector2, dbl: bool, queue := false) -> void:
	var foe = form_at(w, 1 - player_side) if not sim.phase.deploying else null
	if foe != null and not dbl and mark_parts(part_at(w, foe)):
		marks.append({"p": part_at(w, foe).c, "t": 0.0, "foe": true})
		changed.emit()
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
			sim.cmd("order_attack", [f, foe, dbl or alt and gunmen, part_at(w, foe), alt and not gunmen])
			sim.cmd("put", [f, "run", dbl or f.hurry])
		marks.append({"p": part_at(w, foe).c, "t": 0.0, "foe": true})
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
	changed.emit()


## Де стане кожна вибрана формація, якщо протягнути лінію a→b: [формація, центр, обличчя].
func line_plan(a: Vector2, b: Vector2) -> Array:
	var ax := (b - a).normalized()
	var look := ax.orthogonal()
	var foe := Vector2.ZERO
	var n := 0
	for f in sim.side_forms(1 - player_side):
		foe += f.c
		n += 1
	if n > 0 and look.dot(foe / n - (a + b) / 2.0) < 0.0:
		look = -look
	var list := selected.duplicate()
	list.sort_custom(func(p, q): return p.c.dot(ax) < q.c.dot(ax))
	var out: Array = []
	# як у Total War: довжина лінії — це ширина строю; кілька загонів ділять її за своєю звичайною шириною
	var gap := 6.0
	var total := 0.0
	for f in list:
		total += f.width(1.0)
	var room := maxf(6.0, a.distance_to(b) - gap * (list.size() - 1))
	var x := 0.0
	for f in list:
		var share: float = room * f.width(1.0) / total
		var lim: Vector2 = f.wide_limits()
		var w := clampf(share / f.width(1.0), lim.x, lim.y)
		out.append([f, a + ax * (x + share / 2.0), look, w])
		x += share + gap
	return out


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
	changed.emit()


## Вибрано лише стрільців із формацій і показано на ворога: стріляють саме вони, а формація робить своє.
func mark_parts(e) -> bool:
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
		sim.cmd("put", [g, "run", g.hurry])
		gone.append(g)
	if not gone.is_empty():
		parts = parts.filter(func(b): return not b.f in gone)
		for g in gone:
			if not g in selected: selected.append(g)
	return any or not gone.is_empty()


func order_line(a: Vector2, b: Vector2, queue := false) -> void:
	commit()
	for p in line_plan(a, b):
		if _stays(p[0]):
			continue
		sim.cmd("order_wide", [p[0], p[3]])
		_go(p[0], p[1], p[2], p[0].hurry, queue)
	changed.emit()

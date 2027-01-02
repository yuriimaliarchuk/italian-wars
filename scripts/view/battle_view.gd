class_name BattleView
extends Node3D
## Показ бою: крутить симуляцію і щокадру по черзі будить свої частини. Кожна — окремий вузол і окремий файл (основа — part.gd):
## relief рельєф, nature природа й світло, units бійці, lens камера, field позначки на землі, village хутори, fort мури, blaze пожежі, intro слово полководця, scene погода й мета,
## night ніч і гравюра, scars сліди бою, signs великі прапори, fx події й звук, film повтор, hand рука гравця: вибір і накази.

signal changed          # змінився вибір
signal ended
signal alert(p, side, kind)   # тривога на мінікарті

const Gfx := preload("res://scripts/view/gfx.gd")
const Battle := preload("res://scripts/sim/battle.gd")
const Pump := preload("res://scripts/view/pump.gd")

var relief := ViewRelief.new()
var nature := ViewNature.new()
var units := ViewUnits.new()
var lens := ViewLens.new()
var field := ViewField.new()
var village := ViewVillage.new()
var fort := ViewFort.new()
var blaze := ViewBlaze.new()
var intro := ViewIntro.new()
var scene := ViewScene.new()
var night := ViewNight.new()
var scars := ViewScars.new()
var signs := ViewSigns.new()
var fx := ViewFx.new()
var film := ViewFilm.new()
var hand := ViewHand.new()
var hurt := Hurt.new()          # кого б'ють просто зараз (hurt.gd)
var _as_was: Array = []         # як військо стояло на початку розстановки
var recalled := false           # розставлено, як минулого разу (deploys.gd)

var sim
var clock := 0.0                # час картинки: стоїть на паузі
var player_side := 0


## Чи бачить гравець цей загін.
func shown(f) -> bool:
	if sim.t < f.late:            # підкріплення ще не дійшло
		return false
	return f.side == player_side or f.routed or not f.active() or sim.known(f) or sim.done or film.replaying


var speed := 1.0
var paused := false
var _acc := 0.0
var _said := false


func _init() -> void:
	var all := {"relief": relief, "nature": nature, "units": units, "lens": lens, "field": field, "village": village, "fort": fort, "blaze": blaze, "intro": intro, "scene": scene, "night": night, "scars": scars, "signs": signs, "fx": fx, "film": film, "hand": hand}
	for k: String in all:
		var p: ViewPart = all[k]
		p.name = k.capitalize()
		p.view = self
		for q: String in all:
			p.set(q, all[q])
		add_child(p)


func start(key: String, side: int) -> void:
	player_side = side
	sim = Battle.new()
	sim.launch(key, side)
	sim.record(side)
	pump = Pump.new([sim.head, sim.think, _tail])
	sim.before_cmd = pump.finish
	nature.build_world()
	units.build_units()
	lens.build_camera()
	night.build_scene()
	units.upload()
	var mine: Array = hand.my_forms()
	hand.selected = [mine[0]]


## Розстановка: час стоїть, накази переставляють загони миттєво.
func deploy() -> void:
	sim.cmd("deploy", [player_side])
	var cur := get_tree().current_scene
	if cur != null and cur.scene_file_path == "res://scenes/main.tscn":
		Deploys.on = true
	_as_was = Deploys.take(sim, player_side)
	recalled = Deploys.restore(sim, player_side)
	units.upload()
	scene.draw_works()
	field.show_zone(sim.phase.deploy_zone(player_side))
	changed.connect(_resettle)


func _resettle() -> void:
	if sim != null and sim.phase.deploying:
		sim.cmd("settle", [player_side])
		units.upload()
		scene.draw_works()


func begin() -> void:
	if sim.phase.deploying:
		Deploys.keep(sim, player_side, _as_was)
		sim.cmd("begin")
		film.rec = ViewFilm.Replay.new(sim)
		scene.draw_works()
		field.hide_zone()
		Snd.play("horn")
		changed.emit()


var tape_path := ""
var pump                        # рахує тик на своєму потоці (pump.gd)
const LEAD := 3.0               # за скільки кадрів до строку братись за тик: довга середина йде, доки малюються кадри
var _step := 0.0                # на скільки бій просунувся за кадр: щоб передбачити наступний


## Кінець тика із записом. Іде не в головному потоці: картинки тут не чіпати.
func _tail() -> void:
	sim.tail()
	if film.rec != null and not sim.done:
		film.rec.add()


## На паузі: рівно один тик, щоб роздивитись, хто що робить.
func one_tick() -> void:
	if sim.phase.deploying or sim.done:
		return
	paused = true
	pump.take()
	fx.consume()
	units.upload()


func _enter_tree() -> void:
	get_tree().process_frame.connect(_sim_wait)
	RenderingServer.frame_pre_draw.connect(_sim_go)


func _exit_tree() -> void:
	if get_tree().process_frame.is_connected(_sim_wait):       # у редакторі карт бій не йде
		get_tree().process_frame.disconnect(_sim_wait)
		RenderingServer.frame_pre_draw.disconnect(_sim_go)
	if pump != null:
		sim.before_cmd = Callable()
		pump.close()
	save_tape()
	if sim != null:
		sim.close()
		sim = null
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	if nature.quality != null and get_viewport().size_changed.is_connected(nature.quality.apply):
		get_viewport().size_changed.disconnect(nature.quality.apply)
	Snd.music("")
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
	if pump == null or paused or film.replaying or sim.phase.deploying or not is_processing():
		return
	# кінець тика кладемо саме до строку: доти в бійців місця старого тика, і картинка з боєм не розходиться
	var due: float = sim.TICK - _acc
	if _step >= due or not pump.begun() and _step * LEAD >= due:
		pump.go()


## «Чорна скринька»: файл оновлюється що десять секунд бою, тож лишається й після падіння гри.
func save_tape() -> String:
	if sim == null or sim.tape == null or film.rec == null or sim.done and _said:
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
	elif paused and pump.begun():      # паузу натиснули, коли тик уже пораховано: показати його, щоб картинка й бій не розійшлись
		pump.take()
		_acc -= sim.TICK
		fx.consume()
		units.upload()
	elif not paused:
		var d := delta * speed
		clock += d
		_step = d * float(sim.B["PACE"])
		_acc += _step
		var k := 0
		while (_acc >= sim.TICK or pump.ready and not film.replaying) and k < 8:
			_acc -= sim.TICK
			if film.replaying:
				film.replay_step()
			else:
				pump.take()
				if sim.ticks % 200 == 0 or sim.done:
					save_tape()
			k += 1
			fx.consume()
		if k == 8:
			_acc = 0.0
		if k > 0:
			units.upload()
	hurt.step(sim)
	intro.frame_intro(delta)
	if not intro.on:
		lens.frame_lens(delta)       # спершу камера: від неї залежить, хто картинка, а хто модель
	# готовий наперед тик могли взяти на мить раніше: тоді частка трохи від'ємна, і крива просто йде далі без зупинки
	units.frame_units(clampf(_acc / sim.TICK, -0.4, 1.0))
	if Gfx.full:
		nature.frame_nature(lens.cam, lens.target, lens.dist, clock)
		if not sim.phase.deploying or not paused:
			nature.adapt(delta)
	night.frame_weather()
	night.frame_night(clampf(_acc / sim.TICK, 0.0, 1.0))
	night.frame_flash(delta)
	scene.frame_goal(delta)
	blaze.frame_blaze()
	fx.frame_shots()
	scars.frame_scars(delta, not paused and not sim.phase.deploying)
	hand.frame_marks(delta)
	field.frame_ground(delta, sim.side_forms(player_side) if hand.show_all() else (hand.selected if hand.parts.is_empty() or not hand.selected.is_empty() else [hand.parts[0].f]))
	fx.ambience(delta)
	for m in hand.marks:
		m["t"] += delta
	hand.marks = hand.marks.filter(func(m): return m["t"] < 0.9)
	var n := hand.selected.size()
	hand.selected = hand.selected.filter(func(f): return f.active())
	hand.parts = hand.parts.filter(func(b): return b.n > 0 and b.f.active())
	if hand.selected.size() != n:
		changed.emit()
	if sim.done and not _said:
		_said = true
		get_tree().create_timer(3.0).timeout.connect(func(): ended.emit())

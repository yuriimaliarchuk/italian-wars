class_name ViewFilm
extends ViewPart

const Replay := preload("res://scripts/view/replay.gd")
var rec                          # запис бою (replay.gd)
var replaying := false
var r_tick := 0
var _r_ev := 0                   # скільки подій повтору вже показано


# ---------- Повтор ----------

func can_replay() -> bool:
	return rec != null and rec.ok and rec.frames.size() > 10


func start_replay() -> void:
	if not can_replay():
		return
	view.pump.finish()
	hand.selected = []
	hand.parts = []
	hand.marks = []
	sim.contacts = []
	replaying = true
	view.paused = false
	view.speed = 1.0
	field.show_arcs([])
	r_tick = 0
	seek(1, true)
	view.changed.emit()


func stop_replay() -> void:
	seek(rec.frames.size() * 2)
	replaying = false
	sim.done = true
	view.changed.emit()
	view.ended.emit()


func _replay_clock(k: int) -> float:
	return 10.0 + k * sim.TICK / float(sim.B["PACE"])


func replay_step() -> void:
	var last: int = rec.frames.size() * 2
	if r_tick >= last:
		view.paused = true
		view._acc = 0.0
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
		units.clear_fallen()
		scars.clear_scars()
	for i in units.PUFFS:
		units.puffs.set_instance_transform(i, Transform3D(Basis(Vector3(-999, 0, 0), Vector3.UP, Vector3.BACK), Vector3.ZERO))
	while _r_ev < rec.events.size() and int(rec.events[_r_ev][0]) < k:
		var e: Dictionary = rec.events[_r_ev][1]
		view.clock = _replay_clock(int(rec.events[_r_ev][0]))
		if e["k"] == "dead":
			units.corpse(e["p"], e["role"], e["f"], e["v"], e["who"])
			scars.bleed(e["p"], e["role"])
		elif e["k"] == "prisoner":
			units.kneel(e["p"], e["role"], e["f"], e["who"])
		_r_ev += 1
	r_tick = k
	view.clock = _replay_clock(k)
	view._acc = 0.0
	sim.events = []
	rec.show_tick(k)
	night.torch_at.clear()
	units.upload()

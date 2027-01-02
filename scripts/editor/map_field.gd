class_name MapField
extends BattleView
## Поле в редакторі карт: ті самі частини показу, що й у бою, тільки час стоїть, а рельєф перероблюється на льоту.
## Доки тягнеш — начерк; відпустив і перепочив — у фоні рахується повна докладність і тихо стає на місце.

const LAND := 1                 # рельєф, рови, гаї, село, море
const ARMY := 2                 # загони
const THINGS := 4               # укриття, речі, хати
const SKY := 8                  # світло й погода
const ALL := 15
const DRAFT := 0.25             # докладність начерку
const REST := 0.5               # стільки секунд спокою перед чистовиком

signal sharpened                # чистовик готовий

var spec := {}
var boxes := [[], []]           # місце, яке займає кожен загін відносно своєї точки
var typing := false             # гравець пише в полі: WASD — літери, а не камера
var _job := {}                  # {view, task}
var _soft := false              # на полі ще начерк
var _rest := 0.0
var _live_cost := 0.0           # скільки триває один начерк: повільному комп'ютерові показуємо рідше
var _live_t := 0.0


func open(d: Dictionary) -> void:
	spec = d
	Gfx.load_settings()
	sim = _muster()
	nature.set_detail(DRAFT)
	nature.build_world()
	units.build_units()
	lens.build_camera()
	night.build_scene()
	units.upload()
	_measure()
	lens.target = Vector2.ZERO
	lens.pitch = 0.95
	lens.dist = 330.0
	_soft = true


## Війська на своїх місцях, але бій не починається.
func _muster():
	var s = Battle.new()
	Battle.BATTLES["_draft"] = spec
	Battle.sketchy = true
	s.ai_sides = [false, false]
	s.setup("_draft", 1)
	s.crowd._men_step()
	Battle.sketchy = false
	for f in s.forms:
		f.late = 0.0            # у редакторі підкріплення видно, як усіх
	return s


func _measure() -> void:
	boxes = [[], []]
	for f in sim.forms:
		var r := Rect2(f.c, Vector2.ZERO)
		for b in f.blocks:
			var h := Vector2(b.hw, b.hd) if absf(b.face.y) > 0.7 else Vector2(b.hd, b.hw)
			r = r.expand(b.c - h).expand(b.c + h)
		if boxes[f.side].size() < spec["army%d" % f.side].size():
			boxes[f.side].append(Rect2(r.position - f.c, r.size).grow(1.5))


## Показати, що змінилось. d — карта, what — які шари зачеплено.
func show_map(d: Dictionary, what: int) -> void:
	spec = d
	if what & ARMY:
		_new_army()
	else:
		Battle.BATTLES["_draft"] = d
		sim.sketch(d)
	if what & LAND:
		_drop_job()
		if Gfx.full:
			nature.set_detail(DRAFT)
			nature.remake()
		else:
			_plain_land()
		_soft = true
		_rest = 0.0
	if what & (LAND | THINGS):
		_things()
	if what & SKY:
		if Gfx.full:
			nature.relight()
		scene.take_light()
		night.fresh_sky()


func _new_army() -> void:
	var old = sim
	sim = _muster()
	var was := units
	units = ViewUnits.new()
	units.name = "Units"
	var parts := [relief, nature, units, lens, field, village, scene, night, scars, signs, fx, film, hand]
	for p: ViewPart in parts:
		p.units = units
	units.view = self
	for q in ["relief", "nature", "lens", "field", "village", "scene", "night", "scars", "signs", "fx", "film", "hand"]:
		units.set(q, get(q))
	hand.selected = []
	hand.parts = []
	night.torch_at = {}
	for n in scars.get_children():
		n.free()
	was.free()
	add_child(units)
	units.build_units()
	units.upload()
	old.close()
	_measure()


func _things() -> void:
	for n in village.get_children():
		n.free()
	village.build_village()
	scene.draw_works()
	scene.remake_sea()


## Проста картинка: увесь рельєф одним шматком, разом зі світлом.
func _plain_land() -> void:
	for n in relief.get_children():
		n.free()
	relief.build_world()
	scene.take_light()
	night.fresh_sky()


## Доки тягнуть пагорб: перемалювати, якщо комп'ютер устигає. Так чи так, на відпусканні буде show_map().
func live(d: Dictionary, what: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if what & LAND and (_live_cost > 0.16 or now - _live_t < _live_cost * 2.5):
		return
	show_map(d, what)
	_live_t = Time.get_ticks_msec() / 1000.0
	if what & LAND:
		_live_cost = _live_t - now


# ---------- Чистовик у фоні ----------

func _sharpen() -> void:
	var v := BattleView.new()
	v.sim = Battle.new()
	v.sim.sketch(spec.duplicate(true))
	_job = {"view": v, "task": WorkerThreadPool.add_task(v.nature.bake)}


func _drop_job() -> void:
	if not _job.is_empty():
		_job["view"].nature.stop = true


func _poll(delta: float) -> void:
	if not _job.is_empty():
		if WorkerThreadPool.is_task_completed(_job["task"]):
			WorkerThreadPool.wait_for_task_completion(_job["task"])
			var v: BattleView = _job["view"]
			_job = {}
			if not v.nature.stop:
				nature.adopt(v.nature)
				_soft = false
				sharpened.emit()
			_bury(v)
	elif _soft and Gfx.full:
		_rest += delta
		if _rest > REST:
			_sharpen()


func _bury(v: BattleView) -> void:
	v.sim.close()
	v.sim = null
	v.free()


func sharp() -> bool:
	return not _soft


# ---------- Замість бойового циклу ----------

func shown(_f) -> bool:
	return true


func _enter_tree() -> void:
	pass


func _exit_tree() -> void:
	if not _job.is_empty():
		_job["view"].nature.stop = true
		WorkerThreadPool.wait_for_task_completion(_job["task"])
		_bury(_job["view"])
		_job = {}
	super()


func _input(_ev: InputEvent) -> void:
	pass


func _process(delta: float) -> void:
	if sim == null:
		return
	delta = minf(delta, 0.1)
	clock += delta
	_poll(delta)
	if typing:
		lens.glide(Vector2.ZERO, 0.0, delta)
		lens.place_cam()
	else:
		lens.frame_lens(delta)
	units.frame_units(1.0)
	if Gfx.full:
		nature.frame_nature(lens.cam, lens.target, lens.dist, clock)
	night.frame_weather()
	night.frame_night(1.0)
	scene.frame_goal(delta)

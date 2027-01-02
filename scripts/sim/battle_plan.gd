class_name WarPlan
extends WarSystem
## Задум битви для комп'ютера: хто в лінії, хто в резерві, хто на крилі, коли бити й кого відвести.
## Кожен загін і далі має власну голову (battle_ai); задум дає йому завдання (f.duty):
##   reserve — іде за лінією, доки не покличуть;  relief — підмінити втомлених;  flank — зайти загрузлому ворогу в бік;
##   plug — заступити на місце зламаного;          rally — відійти з цілими загонами й стати разом (battle_grand.gd);
##   rest — відійти за спини й віддихатись;        wait — підрівнятись зі своїми;  wing — кіннота чекає на крилі слушної миті.

const PLAN_STEP := 0.8
var _plan_t := 0.0
var _planned := [false, false]
var _shot := [0.0, 0.0]         # скільки вже перестрілюється
var _met := [0.0, 0.0]          # скільки вже б'ється піхота цієї сторони


func _field(dt: float) -> void:
	war.land._field(dt)
	_plan_t -= dt
	if _plan_t <= 0.0 and not war.done:
		_plan_t = PLAN_STEP
		for s in 2:
			if war.ai_sides[s]:
				war.merge._plan(s)


func _foot(side: int) -> Array:
	return war.forms.filter(func(f): return f.side == side and f.active() and not f.is_cav() and not f.is_guns() and not f.is_gen and not f.type in ["part", "arquebus"])


func _back(side: int) -> Vector2:
	return Vector2(0, 1.0 if side == 0 else -1.0)


func _set_duty(f, d: String, foe = null) -> void:
	f.duty = d
	f.duty_foe = foe
	f.duty_t = war.t
	f.ai_t = 0.0


## Ворожа піхота, що ось-ось дійде сама.
func _foe_near(f, r: float) -> bool:
	for o in war.forms:
		if o.side != f.side and o.active() and not o.is_gen and not o.is_guns() and war.known(o) and o.c.distance_to(f.c) - o.body - f.body < r and not (war.fort.on and war.fort.between(f.c, o.c)):
			return true
	return false


func _plan(side: int) -> void:
	var foot := _foot(side)
	var back := _back(side)
	if not _planned[side]:
		_planned[side] = true
		_pick_reserve(foot, back)
	war.grand.step(side)
	var line: Array = foot.filter(func(f): return not f.duty in ["reserve", "rest", "rally"])
	var busy: Array = line.filter(func(f): return f.engaged)
	_met[side] = _met[side] + PLAN_STEP if not busy.is_empty() else 0.0
	_shot[side] = _shot[side] + PLAN_STEP if line.any(func(f): return f.blocks.any(func(b): return b.is_shooter() and war.t - b.last_fire < 10.0)) else maxf(0.0, _shot[side] - PLAN_STEP)
	_rest(foot, back)
	_plug(line)
	if war.fort.on:
		_inside(side, foot)
	_retake(side, foot)
	_reserve(side, foot, line, busy)
	_flankers(line)
	_dress(line, back)
	_wings(side, foot, line)


## У резерв іде задній загін із трьох (кожен третій у великій армії) — якщо сторона наступає.
func _pick_reserve(foot: Array, back: Vector2) -> void:
	var go: Array = foot.filter(func(f): return f.stance == "advance")
	var deep := func(f) -> float: return f.c.dot(back) - absf(f.c.x) * 0.12
	if go.size() < 3:
		# і оборонець має резерв: хто від початку стоїть другою лінією
		if foot.size() > 2 and war.grand.can(foot[0].side, "press"):
			var first := INF
			for f in foot:
				first = minf(first, f.c.dot(back))
			for f in foot:
				if f.c.dot(back) - first > 40.0 and f.stance == "advance":
					_set_duty(f, "reserve")
		return
	go.sort_custom(func(a, b): return deep.call(a) > deep.call(b))
	for i in go.size() / 3:
		_set_duty(go[i], "reserve")


func _reserve(side: int, foot: Array, line: Array, busy: Array) -> void:
	for f in foot:
		if f.duty != "reserve":
			continue
		if f.engaged or _foe_near(f, 26.0) or line.is_empty():
			_set_duty(f, "")
			continue
		var hole: Array = war.grand.gap(f)
		if not hole.is_empty():
			_set_duty(f, "plug", hole[0])
			f.duty_id = hole[1]
			war.tell(f, "%s: резерв заступає на місце розбитих" % f.name)
			return
		# хто з наших ледь тримається
		var weak = null
		for o in busy:
			if o.morale < o.morale0 * 0.55 and (weak == null or o.morale / o.morale0 < weak.morale / weak.morale0) and o.c.distance_to(f.c) < 190.0:
				weak = o
		if weak != null:
			var foe = _foe_of(weak)
			if foe != null:
				_set_duty(f, "relief", foe)
				war.tell(f, "%s: резерв іде на підмогу" % f.name)
				return
		# зав'язались — час бити у відкритий бік
		if _met[side] > 4.0:
			var e = _open_flank(f, 170.0)
			if e != null:
				_set_duty(f, "flank", e)
				war.tell(f, "%s: резерв заходить у бік" % f.name)
				return
		# рукопашної нема, самі перестрілюються: резерв теж не стоїть пів бою за спинами
		var shooting: bool = _shot[side] > 45.0 and war.grand.can(side, "press")
		if _met[side] > 14.0 or shooting:
			_shot[side] = 15.0      # наступний — за пів хвилини
			_set_duty(f, "")
			war.tell(f, "%s: резерв вступає в бій" % f.name)
			return


## З ким саме б'ється цей загін.
func _foe_of(f):
	for ct in war.contacts:
		if ct[0].f == f:
			return ct[1].f
		if ct[1].f == f:
			return ct[0].f
	return null


## Ворог, що вже зчепився з нашими й не прикриває котрогось боку.
func _open_flank(f, r: float):
	var best = null
	var bs := -INF
	for o in war.forms:
		if o.side == f.side or not o.active() or not o.engaged or o.is_cav() or o.is_guns() or o.is_gen or o.md().get("closed", false) or not war.known(o):
			continue
		var d: float = o.c.distance_to(f.c)
		if d > r:
			continue
		var taken := 0
		for a in war.forms:
			if a != f and a.side == f.side and a.duty == "flank" and a.duty_foe == o:
				taken += 1
		if taken > 0:
			continue
		var s: float = -d * 0.5 + (1.0 - o.morale / o.morale0) * 40.0
		# сусід стоїть упритул — туди не зайти
		var pt := _flank_point(f, o)
		for a in war.forms:
			if a.side == o.side and a != o and a.active() and not a.is_gen and a.c.distance_to(pt) < a.body + f.body * 0.6:
				s -= 60.0
		if s > bs:
			bs = s
			best = o
	return best if bs > -95.0 else null


func _flank_point(f, o) -> Vector2:
	var rt: Vector2 = o.right()
	var sd := 1.0 if (f.c - o.c).dot(rt) >= 0.0 else -1.0
	return o.c + rt * sd * (o.body + f.body + 16.0) - o.face * 4.0


## Хто лишився без супротивника, не шукає нового через усе поле, а б'є сусідського в бік.
func _flankers(line: Array) -> void:
	for f in line:
		if f.duty != "" or f.engaged or f.stance == "hold" and not _won(f) or _foe_near(f, 55.0) or f.morale < f.morale0 * 0.45:
			continue
		var e = _open_flank(f, 150.0)
		if e != null and e.c.distance_to(f.c) > e.body + f.body + 20.0:
			_set_duty(f, "flank", e)


## Сусіда зламали, а я вільний: стаю на його місце, доки в дірку не зайшли.
func _plug(line: Array) -> void:
	for f in line:
		if f.duty != "" or f.engaged or f.stance == "hold" or _foe_near(f, 40.0) or f.morale < f.morale0 * 0.5:
			continue
		var hole: Array = war.grand.gap(f, 120.0)
		if not hole.is_empty():
			_set_duty(f, "plug", hole[0])
			f.duty_id = hole[1]
			war.tell(f, "%s: заступають на місце розбитих" % f.name)


var _in_t := [0.0, 0.0]

## Ворог уже за муром, а хтось із наших досі стереже пролом, у який ніхто не лізе: хай іде й викидає.
func _inside(side: int, foot: Array) -> void:
	if war.t < _in_t[side]:
		return
	var best = null
	var foe = null
	var bd := 170.0
	for f in foot:
		if f.engaged or f.duty != "" or not war.fort.inside(f.c) or not war.fort.ours(side) or _foe_near(f, 45.0) or f.morale < f.morale0 * 0.45:
			continue
		for o in war.forms:
			if o.side != side and o.active() and not o.is_gen and not o.is_cav() and war.fort.inside(o.c) and o.c.distance_to(f.c) < bd:
				bd = o.c.distance_to(f.c)
				best = f
				foe = o
	if best == null:
		return
	_in_t[side] = war.t + 12.0
	_set_duty(best, "plug", foe)
	war.tell(best, "%s: ідуть викидати ворога з міста" % best.name)


## Перед цим загоном уже нікого.
func _won(f) -> bool:
	var foe = war.ai.nearest_foe(f)
	return foe == null or foe.c.distance_to(f.c) > 120.0


## Хитається, а ворога вже тримає хтось інший: відійти й віддихатись. Раз на бій.
func _rest(foot: Array, back: Vector2) -> void:
	for f in foot:
		if f.duty == "rest":
			var far := not _foe_near(f, 40.0)
			if f.morale > f.morale0 * 0.72 or war.t - f.duty_t > 55.0 or (far and f.engaged == false and war.t - f.duty_t > 12.0 and foot.all(func(o): return o == f or not o.engaged)):
				_set_duty(f, "")
				war.tell(f, "%s: віддихались і вертаються" % f.name)
			continue
		if f.rested or not f.engaged or f.morale > f.morale0 * 0.42 or f.morale < f.morale0 * 0.12 or f.flanked > 0.5 or war.command._enemy_cav_near(f, 70.0):
			continue
		var foe = _foe_of(f)
		if foe == null or foe.is_cav():
			continue
		for o in foot:
			if o != f and o.engaged and _foe_of(o) == foe and o.morale > o.morale0 * 0.5:
				f.rested = true
				_set_duty(f, "rest")
				f.dest = f.c + back * 75.0
				war.tell(f, "%s: відходять за спини свіжих" % f.name)
				break


## Армія йде лінією: хто вирвався вперед, той чекає на своїх.
func _dress(line: Array, back: Vector2) -> void:
	var go: Array = line.filter(func(f): return f.stance == "advance" and not f.engaged and f.duty in ["", "wait"])
	if go.size() < 2:
		for f in go:
			if f.duty == "wait":
				_set_duty(f, "")
		return
	var rear := -INF
	for f in go:
		rear = maxf(rear, f.c.dot(back))
	for f in go:
		var ahead: float = rear - f.c.dot(back)
		var foe = war.ai.nearest_foe(f)
		var far: bool = foe != null and war.known(foe) and foe.c.distance_to(f.c) - foe.body - f.body > 95.0
		if war.grand.waits(f) and far:      # гармати ще працюють
			if f.duty != "wait":
				_set_duty(f, "wait")
			continue
		if f.duty == "wait":
			if ahead < 7.0 or not far or war.t - f.duty_t > 14.0:
				_set_duty(f, "")
		elif far and ahead > 20.0 and ahead < 90.0 and war.t > 2.0 and war.t - f.duty_t > 10.0:
			_set_duty(f, "wait")


## Кіннота б'є тоді, коли піхота вже зв'язала ворога: молот і ковадло. Доти їде на крилі.
func _wings(side: int, foot: Array, line: Array) -> void:
	for f in war.forms:
		if f.side != side or not f.active() or not f.is_cav() or f.is_gen or f.type == "part":
			continue
		var hold := false
		if not line.is_empty() and foot.size() > 0 and _met[side] < 5.0 and war.t < 110.0 and not f.engaged and f.stance == "advance" and not f.ai_state in ["hit", "back"]:
			var best = null
			var bs := -INF
			for o in war.forms:
				if o.side != side and o.active():
					var s := war.ai._cav_score(f, o)
					if s > bs:
						bs = s
						best = o
			hold = best != null and not best.is_cav() and not best.is_guns() and not best.is_gen and best.type != "part" and best.cohesion() > 0.45 and not war.command._enemy_cav_near(f, 105.0)
		if war.t - f.duty_t < 5.0 and war.t > 5.0:
			continue            # не смикатись туди-сюди
		if hold and f.duty != "wing":
			_set_duty(f, "wing")
		elif not hold and f.duty == "wing":
			_set_duty(f, "")


const ALARM := 0.35        # яку частку строку ворог уже втримав, коли йдуть відбивати; з 0,65 — удвох

## Ворог узяв мету й тримає: хтось вільний мусить її відбити. Інакше комп'ютер бився з найближчим і програвав село, не глянувши в його бік.
func _retake(side: int, foot: Array) -> void:
	var g := _losing_goal(side)
	if g.is_empty():
		return
	var share: float = war.land.goal_share(1 - side)
	var gone: int = foot.filter(func(f): return f.duty == "retake").size()
	if share < ALARM or gone >= (1 if share < 0.65 else 2):
		return
	var p := Vector2(g["x"], g["y"])
	var best = null
	for f in foot:
		if f.engaged or f.balk or not f.duty in ["", "reserve", "wait"] or f.morale < f.morale0 * 0.45:
			continue
		if best == null or f.c.distance_to(p) < best.c.distance_to(p):
			best = f
	if best != null:
		_set_duty(best, "retake")
		war.tell(best, "%s: ідуть відбивати «%s»" % [best.name, g["name"]])


## Котру мету відбивати: чужу в наших руках ворог не рахує, а з решти — ту, що дала йому найбільше. Нема такої — порожньо.
func _losing_goal(side: int) -> Dictionary:
	var best := {}
	var most := -1.0
	for g in war.goals:
		if int(g["now"]) == 1 - side and int(g["owner"]) != 1 - side and float(g["w"]) * float(g["score"]) > most:
			best = g
			most = float(g["w"]) * float(g["score"])
	return best


## Хто з ворогів стоїть на меті.
func _holder(side: int, g: Dictionary):
	var p := Vector2(g["x"], g["y"])
	var best = null
	var bd: float = float(g["r"]) + 45.0
	for o in war.forms:
		if o.side != side and o.active() and not o.is_gen and not o.is_guns() and war.known(o) and o.c.distance_to(p) < bd:
			bd = o.c.distance_to(p)
			best = o
	return best


func _ai(f, dt: float) -> void:
	if f.duty != "" and f.engaged and f.duty != "rest":
		_set_duty(f, "")
	if f.duty == "" or f.is_gen or (not f.is_cav() and not f.engaged and f.duty != "rest" and war.ai._cav_threat(f) != null):
		war.ai._ai(f, dt)
		return
	f.ai_t -= dt
	f.ai_mode_t -= dt
	if f.ai_t > 0.0:
		return
	f.ai_t = war.ai.AI_STEP * Dice.r.randf_range(0.8, 1.2)
	var back := _back(f.side)
	match f.duty:
		"wait":
			war.ai._halt(f, -back)
		"reserve":
			var mid := Vector2.ZERO
			var n := 0
			for o in _foot(f.side):
				if o != f and not o.duty in ["reserve", "rest"]:
					mid += o.c
					n += 1
			if n == 0:
				_set_duty(f, "")
				return
			mid /= n
			war.ai._ai_mode(f, "battle")
			# резервів кілька — кожен за своєю ділянкою
			var to := Vector2(lerpf(mid.x, f.c.x, 0.75) + war.grand.aim[f.side] * 35.0, mid.y) + back * 62.0
			if f.c.distance_to(to) > 3.0 if f.order == "move" else ((f.c - to).dot(back) > 14.0 or absf(f.c.x - to.x) > 30.0):
				war.ai._go(f, to, -back)
			elif f.order != "idle":
				war.ai._halt(f, -back)
		"wing":
			var mid := Vector2.ZERO
			var n := 0
			var edge := 0.0
			var sd := 1.0 if f.c.x >= 0.0 else -1.0
			for o in _foot(f.side):
				if o.duty != "reserve":
					mid += o.c
					n += 1
					edge = maxf(edge, o.c.x * sd + o.body)
			if n == 0:
				_set_duty(f, "")
				return
			var to := Vector2(sd * minf(255.0, maxf(edge + 38.0, absf(f.c.x) * 0.9)), mid.y / n) + back * 6.0
			# чекати нагоди — поза вогнем, а не на рівні своєї піхоти під чужими мушкетами
			for i in 5:
				if war.ai.guns_on(f.side, to) < 20.0:
					break
				to += back * 16.0
			if f.c.distance_to(to) > (3.0 if f.order == "move" else 26.0):
				war.ai._go(f, to, -back)
			elif f.order != "idle":
				war.ai._halt(f, -back)
		"rally":
			var near := _foe_near(f, 26.0)
			if near or war.t - f.duty_t > war.grand.RALLY_FOR:
				_set_duty(f, "")
				return
			war.ai._ai_mode(f, "battle")
			if f.c.distance_to(f.rally_to) > (3.0 if f.order == "move" else 12.0):
				war.ai._go(f, f.rally_to, -back, _foe_near(f, 90.0) and f.fatigue < 70.0)
			elif f.order != "idle":
				war.ai._halt(f, -back)
		"relief", "plug":
			var foe = f.duty_foe
			if foe == null or not foe.active() or war.t - f.duty_t > 45.0:
				_set_duty(f, "")
				return
			war.ai._ai_mode(f, "ram" if f.has_mode("ram") else "battle")
			war.ai._hit(f, foe, f.c.distance_to(foe.c) - foe.body - f.body < 40.0 and f.fatigue < 60.0)
		"flank":
			var foe = f.duty_foe
			if foe == null or not foe.active() or not foe.engaged and war.t - f.duty_t > 6.0 or war.t - f.duty_t > 50.0 or _foe_free_near(f, foe, 24.0):
				_set_duty(f, "")
				return
			war.ai._ai_mode(f, "battle")
			var pt := _flank_point(f, foe)
			# уже б'є збоку — не відвертає назад до точки заходу за кожним кроком туди-сюди
			var side_on: bool = absf((f.c - foe.c).normalized().dot(foe.face)) < (0.8 if f.order == "attack" and f.target == foe else 0.55)
			if side_on or f.c.distance_to(pt) < 14.0:
				war.ai._hit(f, foe, f.c.distance_to(foe.c) - foe.body - f.body < 40.0 and f.fatigue < 70.0)
			else:
				war.ai._go(f, pt, (foe.c - pt).normalized())
		"retake":
			var g := _losing_goal(f.side)
			if g.is_empty():
				_set_duty(f, "")
				return
			war.ai._ai_mode(f, "battle")
			var foe = _holder(f.side, g)
			var p := Vector2(g["x"], g["y"])
			if foe != null:
				war.ai._hit(f, foe, f.c.distance_to(foe.c) - foe.body - f.body < 40.0 and f.fatigue < 70.0)
			elif f.c.distance_to(p) > 10.0:
				war.ai._go(f, p, Vector2.ZERO)
			elif f.order != "idle":
				war.ai._halt(f, -back)
		"rest":
			if f.c.distance_to(f.dest) < 8.0 or f.order != "move":
				if not f.engaged:
					war.ai._halt(f, -back)
			elif f.order == "move":
				pass
			if f.engaged or (f.order != "move" and _foe_near(f, 30.0)):
				war.ai._go(f, (f.c + back * 60.0).clamp(Vector2(-280, -280), Vector2(280, 280)), -back)
		_:
			_set_duty(f, "")


func _foe_free_near(f, but, r: float) -> bool:
	for o in war.forms:
		if o != but and o.side != f.side and o.active() and not o.engaged and not o.is_gen and not o.is_guns() and war.known(o) and o.c.distance_to(f.c) - o.body - f.body < r:
			return true
	return false

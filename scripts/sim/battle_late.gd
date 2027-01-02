class_name WarLate
extends WarSystem
## Підкріплення: загін із ключем "later": секунди приходить посеред бою, там, де записано його місце (біля краю поля).
## Доти його нема ні в war.forms, ні на полі: не видно, не воює, не рахується. Своєму війську він додає духу, чужому — страху.

var coming: Array = []          # загони, що ще не дійшли, найближчі спереду
var staff := {}                 # номер загону → його капітани, музики й прапори: теж чекають
const CHEER := 9.0              # скільки духу додає своїм
const WORRY := 5.0              # і скільки забирає в чужих
const HURRY := 6.0              # с: наші розбиті — хто надходить, той поспішає


## Наприкінці setup: пізніх забираємо з поля. Номери бійців і прапори їм уже видано.
func hold_back() -> void:
	for f in war.forms.duplicate():
		if f.late <= 0.0:
			continue
		war.forms.erase(f)
		coming.append(f)
		staff[f.id] = war.crew.staff.filter(func(s): return s.f == f)
	for f in coming:
		for s in staff[f.id]:
			war.crew.staff.erase(s)
	coming.sort_custom(func(a, b): return a.late < b.late or a.late == b.late and a.id < b.id)


func awaited(side: int) -> Array:
	return coming.filter(func(f): return f.side == side)


## Усі загони битви разом із тими, що надійдуть: для показу.
func everyone() -> Array:
	return war.forms + coming


func everyone_staff() -> Array:
	var out: Array = war.crew.staff.duplicate()
	for f in coming:
		out.append_array(staff[f.id])
	return out


func step() -> void:
	while not coming.is_empty() and war.t >= coming[0].late:
		_arrive(coming.pop_front())


## Війська на полі вже нема — чекати далі нема чого: підкріплення з'являється за кілька секунд.
func hurry(side: int) -> bool:
	var mine := awaited(side).filter(func(f): return not f.is_guns() and not f.is_gen)
	if mine.is_empty():
		return false
	mine[0].late = minf(mine[0].late, war.t + HURRY)
	coming.sort_custom(func(a, b): return a.late < b.late or a.late == b.late and a.id < b.id)
	return true


func _arrive(f) -> void:
	war.forms.append(f)
	war.crew.staff.append_array(staff[f.id])
	staff.erase(f.id)
	f.seen_t = war.t
	if not war.ai_sides[f.side]:
		f.order = "hold" if f.stance == "hold" else "idle"
	elif f.stance != "hold":
		# іде до своїх, а там уже дивиться, кого бити: інакше стоїть на краю поля, доки хтось підійде
		var back: Vector2 = war.plan._back(f.side)
		var mid := Vector2.ZERO
		var n := 0
		for o in war.forms:
			if o.side == f.side and o != f and o.active() and not o.is_guns() and not o.is_gen:
				mid += o.c
				n += 1
		if n > 0:
			mid /= n
			war.ai._go(f, Vector2(lerpf(mid.x, f.c.x, 0.6), mid.y) + back * 45.0, -back)
	for o in war.forms:
		if not o.active() or o == f:
			continue
		if o.side == f.side:
			o.morale = minf(o.morale0, o.morale + CHEER)
		else:
			o.unnerve(WORRY, "fresh")
	war.tell(f, "%s: надійшли свіжі сили!" % f.name)
	war.events.append({"k": "fresh", "p": f.c, "side": f.side})

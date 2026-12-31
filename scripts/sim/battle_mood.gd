class_name WarMood
extends WarSystem
## Поведінка гурту: куди тікають, як котиться паніка, хто радіє й хто женеться без наказу, як стрій гнеться в тиску й хвилюється на марші.
## Самі рухи рахує native/src/men.cpp (bend, стани 13–15), тут — лише причини.

const PANIC_SPEED := 9.0        # м/с: як швидко паніка біжить строєм (те саме число в men.cpp)

var _wander := 0.0


func _mood(dt: float) -> void:
	for f in war.forms:
		if f.gone:
			continue
		if f.routed:
			_flee_way(f, dt)
			continue
		_dread(f)
		for k in f.woe:          # давнє забувається: за чверть хвилини лишається третина
			f.woe[k] *= 1.0 - dt / 16.0
		if f.joy > 0.0:
			_rejoice(f, dt)
		var going: bool = f.moved > 0.4 and not f.engaged and f.order in ["move", "attack"]
		var slack: float = clampf(1.25 - f.disc - f.staff_disc, 0.25, 1.0)
		for b in f.blocks:
			if b.n == 0:
				continue
			if b.gone_n > 0 or b.fear > 0.4 and (war.crowd.sh.tick + b.bid) % 10 == 0:      # куди тікати одинакам
				b.j_away = -b.face if not b.near else (b.c - _nearest_to(b)).normalized()
			b.bow = move_toward(b.bow, b.bow_to, dt * 0.45)
			b.bow_to = move_toward(b.bow_to, 0.0, dt * 0.8)
			b.heave_t = minf(9.0, b.heave_t + dt)
			_heave(b, dt)
			# марш: шеренга хвилюється й потроху тягнеться, доки сержант не гукне підтягтись
			b.wave = move_toward(b.wave, (0.75 if b.role != "cav" else 1.1) * slack if going else 0.0, dt * 0.5)
			b.wave_ph += dt * (1.1 if not f.run else 1.9)
			if not going or b.stretch > 0.09 * slack + 0.02:
				b.dressing = true
			if b.dressing:
				b.stretch = move_toward(b.stretch, 0.0, dt * 0.035)
				b.dressing = b.stretch > 0.0
			else:
				b.stretch += dt * 0.006 * slack * (2.0 if f.run else 1.0)
			if b.chasers > 0:
				_chase(f, b)


func _nearest_to(b) -> Vector2:
	var best: Vector2 = b.c + b.face
	var bd := INF
	for o in war.forms:
		if o.side != b.f.side and o.active():
			var d: float = o.c.distance_squared_to(b.c)
			if d < bd:
				bd = d
				best = o.c
	return best


# ---------- Паніка ----------

## Страх від чужої втечі доходить не вмить: спершу бачать найближчі.
func _dread(f) -> void:
	while not f.dread.is_empty() and float(f.dread[0][0]) <= war.t:
		f.unnerve(float(f.dread.pop_front()[1]), "rout")


## Звідки все посипалось: з найгіршої частини, від того боку, де найстрашніше. Спереду ще б'ються — тікати починають задні.
func _on_rout(f) -> void:
	var worst = null
	for b in f.blocks:
		if b.n > 0 and (worst == null or b.order - (0.4 if b.contact else 0.0) < worst.order - (0.4 if worst.contact else 0.0)):
			worst = b
	if worst == null:
		return
	var from: Vector2 = worst.c - worst.face * worst.hd
	for ct in war.contacts:
		var y = ct[1] if ct[0] == worst else (ct[0] if ct[1] == worst else null)
		if y != null and war.side_hit(worst, y) != "front":
			from = worst.c + (y.c - worst.c).limit_length(worst.hw + worst.hd)
	for b in f.blocks:
		b.j_panic = from
		b.bow = 0.0
		b.heave_t = 9.0
	f.flee = Vector2.ZERO
	_flee_way(f, 1.0)
	for o in war.forms:
		if o.side != f.side and o.active() and not o.is_guns() and o.c.distance_to(f.c) < o.body + f.body + 28.0:
			o.joy = 4.5
			_give_chase(o, f)


## Тікають від ворога, а не просто до свого краю поля: хто оточений — туди, де просвіт.
func _flee_way(f, dt: float) -> void:
	var at := Vector2.ZERO
	var m := 0
	for b in f.blocks:
		if b.n > 0:
			at += b.c * b.n
			m += b.n
	if m == 0:
		return
	at /= m
	var want := Vector2(0, 1.0 if f.side == 0 else -1.0) * 0.22
	for o in war.forms:
		if o.side == f.side or not o.active():
			continue
		var d: Vector2 = at - o.c
		var l: float = maxf(6.0, d.length() - o.body * 0.5)
		if l < 130.0:
			want += d.normalized() * minf(2.0, 26.0 / l) * (1.4 if o.is_cav() else 1.0)
	if want.length() < 0.05:
		want = Vector2(1, 0)
	want = want.normalized()
	f.flee = want if f.flee == Vector2.ZERO else f.flee.slerp(want, minf(1.0, dt * 0.9)).normalized()
	for b in f.blocks:
		b.j_away = f.flee


# ---------- Перемога ----------

## Ворог побіг: хто кричить, хто трясе зброєю. Радість теж іде строєм, а не вмить.
func _rejoice(f, dt: float) -> void:
	f.joy -= dt
	for b in f.blocks:
		if b.n == 0 or b.is_shooter() and b.role in ["gun", "lightgun"]:
			continue
		for q in ceili(b.n * 0.55 * dt):
			var i: int = Dice.r.randi() % int(b.n)
			if b.pk[i] == 0 and b.hot[i] == 0:
				b.pk[i] = 13
				b.pt[i] = b.DUR[13] * Dice.r.randf_range(0.6, 1.0)


## Запальні пускаються навздогін без наказу. Що гірша дисципліна, то їх більше; хто тримає місце, той стоїть.
func _give_chase(f, foe) -> void:
	if f.is_cav() or f.order in ["hold", "give", "move"] or f.stance == "hold" or f.blocks[0].allround:
		return
	var part: float = clampf(0.27 - 0.22 * (f.disc + f.staff_disc), 0.03, 0.16)
	# наказ бити когось іншого сильніший за давню ворожнечу
	if war.land.bad_war(f, foe) and (war.ai_sides[f.side] or f.order != "attack" or f.target in [null, foe]):
		part = maxf(0.12, part * 2.0)          # за цими женуться охочіше
	if part < 0.02:
		return
	for b in f.blocks:
		if b.n < 20 or b.is_shooter() or b.c.distance_to(foe.c) > f.body + foe.body + 20.0:
			continue
		b.chase = foe
		var k := 0
		for q in ceili(b.n * part * 3.0):
			var i: int = Dice.r.randi() % mini(b.n, int(b.cols) * 3)      # перші шеренги
			if b.pk[i] == 0 and k < b.n * part:
				b.pk[i] = 14
				b.pt[i] = b.DUR[14] * Dice.r.randf_range(0.6, 1.0)
				k += 1
		b.chasers = k


func _chase(f, b) -> void:
	var foe = b.chase
	if foe == null or not foe.routed or foe.gone:
		b.chasers = 0
		for i in b.n:
			if b.pk[i] == 14:
				b.pk[i] = 0
		return
	var prey = null
	for x in foe.blocks:
		if x.n > 0 and (prey == null or x.c.distance_squared_to(b.c) < prey.c.distance_squared_to(b.c)):
			prey = x
	if prey == null:
		b.chasers = 0
		return
	b.j_chase = prey.c
	if war.crowd.sh.tick % 4 != 0:
		return
	var left := 0
	for i in b.n:
		if b.pk[i] != 14:
			continue
		left += 1
		for q in 5:
			if prey.n == 0:
				break
			var m: int = Dice.r.randi() % int(prey.n)
			if prey.pos[m].distance_squared_to(b.pos[i]) < 2.6:
				b.strike_pose(i, 3)
				if Dice.r.randf() < 0.45:
					if war.land.quarter(foe, f):
						war.land._capture(prey, m, f)
					else:
						war.combat._kill(prey, m, "hunt", 0.0, f)
				break
	b.chasers = left


# ---------- Тиснява ----------

## Задні налягають: поштовх котиться до перших, а в того, кого штовхнули, — назад.
func _heave(b, dt: float) -> void:
	if b.role == "cav" or b.is_shooter() or not b.contact or b.press > 0.4 or b.f.breaking:
		return
	b.heave_n -= dt
	if b.heave_n > 0.0:
		return
	b.heave_n = Dice.r.randf_range(2.2, 4.2)
	b.heave_t = 0.0
	b.heave_a = Dice.r.randf_range(0.45, 0.8) * (0.6 + 0.4 * b.order)
	for q in int(b.n * 0.25):
		var i: int = Dice.r.randi() % int(b.n)
		if b.hot[i] == 0:
			b.strike_pose(i, 12)
	for ct in war.contacts:
		var y = ct[1] if ct[0] == b else (ct[0] if ct[1] == b else null)
		if y != null and y.role != "cav" and y.heave_t > 1.6:
			y.heave_t = -0.25
			y.heave_a = -b.heave_a * (0.5 + 0.5 * (1.0 - y.order))
			y.heave_n = maxf(y.heave_n, 1.6)


# ---------- Під вогнем ----------

## По нас дали залп: перші шеренги пригинаються ще до того, як долетить.
func _duck(b, k: float) -> void:
	if b.n == 0 or b.f.is_cav():
		return
	var brave: float = clampf(1.25 - b.f.disc - 0.08 * b.f.xp, 0.15, 1.0)
	var front: int = mini(b.n, maxi(int(b.cols) * 2, 8))
	for q in int(front * k * brave):
		var i: int = Dice.r.randi() % front
		if b.pk[i] == 0 and b.hot[i] == 0:
			b.pk[i] = 15
			b.pt[i] = b.DUR[15] * Dice.r.randf_range(0.6, 1.0)

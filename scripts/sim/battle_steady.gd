class_name WarSteady
extends WarSystem
## Згуртованість, збір після бою, зімкнений чардж і прорив.
## Дух (f.morale) — чи хочуть битись. Згуртованість (b.coh частини, стеля b.coh0) — чи лишаються разом.
##   дух низький, згуртованість висока — тримають місце, але в атаку не йдуть (_balk);
##   згуртованість низька — розсипаються ще до удару, біжать до своїх пік і збираються знову (_scatter_men). Це не втеча.

const COH := {"pike": 0.76, "halberd": 0.72, "sword": 0.64, "shot": 0.42, "musket": 0.46, "cav": 0.60, "gun": 0.55, "lightgun": 0.55}


func muster_coh() -> void:
	for f in war.forms:
		for b in f.blocks:
			b.coh0 = _coh_max(f, b)
			b.coh = b.coh0


func _coh_max(f, b) -> float:
	var up := 0.0
	if f.perks != null:
		for p in f.perks:
			up += float(Doctrine.ALL[f.doctrine]["perks"].get(p, {}).get("coh", {}).get(b.role, 0.0))
	return clampf(float(COH[b.role]) + (f.disc - 0.6) * 0.5 + (f.xp - 1) * 0.06 + up, 0.2, 1.0)


## Середня по загону, відносно стелі: 1 — як на параді.
func steady(f) -> float:
	var s := 0.0
	var m := 0
	for b in f.blocks:
		s += b.coh * b.n
		m += b.n
	return s / maxf(1.0, m)


func _steady_step(dt: float) -> void:
	for f in war.forms:
		if f.gone or f.routed:
			continue
		_gather(f, dt)
		for b in f.blocks:
			if b.n == 0:
				continue
			_coh_step(f, b, dt)
			if b.contact and not f.is_cav():
				b.dent = move_toward(b.dent, b.dent_to, dt * 0.55)
			else:
				b.dent_to = 0.0
				b.dent = move_toward(b.dent, 0.0, dt * 1.2)
		_balk(f)


# ---------- Згуртованість ----------

func _coh_step(f, b, dt: float) -> void:
	if b.scat > 0.0:
		_scattered(f, b, dt)
		return
	if b.coh0 <= 0.0:          # частина з'явилась посеред бою
		b.coh0 = _coh_max(f, b)
		b.coh = b.coh0
	var fall := 0.0
	if b.contact:
		fall += f.flanked * 0.05 + maxf(0.0, 0.5 - b.order) * 0.06
	else:
		b.coh = minf(b.coh0, b.coh + (0.035 + 0.04 * f.disc) * f.staff_rec * dt)
	var loose_order: bool = b.role in ["shot", "musket", "sword"]
	if loose_order and not b.contact and not b.allround:
		var th := _horse_threat(f, b)
		fall += th * 0.34 * (1.15 - b.coh0)
	b.coh = clampf(b.coh - fall * dt, 0.0, b.coh0)
	if b.coh < 0.10 and loose_order and not b.contact and f.active():
		_scatter_men(f, b)


## Наскільки страшна кіннота, що мчить просто на нас: 0…1. Свої піки поруч, укриття, гай і заряджена зброя тримають людей на місці.
func _horse_threat(f, b) -> float:
	var worst := 0.0
	for o in war.forms:
		if o.side == f.side or not o.active() or not o.is_cav() or o.engaged or o.moved < 0.6:
			continue
		var d: Vector2 = b.c - o.c
		var gap: float = d.length() - b.hw * absf(d.normalized().cross(b.face)) - o.blocks[0].hd
		if gap > 60.0 or o.face.dot(d.normalized()) < 0.75:
			continue
		var k: float = (1.0 if o.gallop else 0.35) * clampf(1.4 - gap / 60.0, 0.4, 1.4)
		if b.face.dot(d.normalized()) > -0.3:
			k *= 1.4           # заходять збоку чи ззаду
		worst = maxf(worst, k)
	if worst == 0.0:
		return 0.0
	if b.is_shooter() and b.ammo > 0 and war.t - b.last_fire > 8.0:
		worst *= 0.7           # ще є чим зустріти
	if war.in_forest(b.c) or not war.works.is_empty() and war.over_work(b.c, 6.0):
		worst *= 0.3
	if _pikes_by(f, b, 16.0) != null:
		worst *= 0.25
	return worst


func _pikes_by(f, b, far: float):
	var best = null
	var bd := far
	for o in war.forms:
		if o.side != f.side or not o.active():
			continue
		for x in o.blocks:
			if x.role == "pike" and x.n > 12:
				var d: float = x.c.distance_to(b.c) - x.hw - b.hd
				if d < bd:
					bd = d
					best = x
	return best


## Не витримали: кожен біжить сам — за свої піки, а як їх нема, то геть від коней.
func _scatter_men(f, b) -> void:
	b.scat = Dice.r.randf_range(5.0, 7.0)
	b.scat_n += 1
	var foe := war.mood._nearest_to(b)
	var away: Vector2 = (b.c - foe).normalized()
	var p = _pikes_by(f, b, 90.0)
	if p != null:
		var back: Vector2 = p.c + (p.c - foe).normalized() * (p.hd + b.hd + 6.0) - b.c
		if back.normalized().dot(away) > -0.2:
			away = back.normalized()
	b.j_away = away
	for i in b.n:
		if b.pk[i] == 0 or b.pk[i] == 15:
			b.pk[i] = 10
			b.pt[i] = 1.0
	f.unnerve(5.0, "scatter")
	war.events.append({"k": "scatter", "p": b.c, "side": f.side})
	war.tell(f, "%s: %s розсипались перед кіннотою!" % [f.name, {"shot": "арбалетники" if b.xbow else "аркебузири", "musket": "мушкетери", "sword": "мечники"}.get(b.role, "бійці")])


func _scattered(f, b, dt: float) -> void:
	b.scat -= dt
	b.order = minf(b.order, 0.1)
	# де люди, там і загін; розсипаних коні доганяють і топчуть далі
	var mid: Vector2 = b.c
	if b.n > 0:
		mid = Vector2.ZERO
		var q := 0
		for i in range(0, b.n, 4):
			mid += b.pos[i]
			q += 1
		mid /= q
		if f.blocks.size() == 1 and war.crowd.sh.tick % 4 == 0:
			f.c = f.c.lerp(mid, 0.35)
	# край поля — не вихід: завертають навскіс назад, бо кожен біжить трохи вбік від гурту
	var h: float = war.HALF - 40.0
	for ax in 2:
		if absf(mid[ax]) > h and mid[ax] * b.j_away[ax] > 0.0:
			var w: Vector2 = b.j_away
			w[ax] = -signf(mid[ax])
			w[1 - ax] = 1.0 if w[1 - ax] > 0.0 else -1.0
			b.j_away = w.normalized()
	for o in war.forms:
		if f.blocks.size() == 1 and o.side != f.side and o.is_cav() and o.active() and (o.target == f or o.charge_t > 0.0) and o.c.distance_to(b.c) < 45.0 and o.fatigue < 90.0:
			o.clash_t = war.t
			if o.engaged and o.order == "attack":
				o.charge_t = maxf(o.charge_t, 0.3)
	if b.scat > 0.0:
		return
	if _horse_threat(f, b) > 0.3 and b.scat_n < 4:
		b.scat = 2.0
		b.scat_n += 1        # коні поряд — ще трохи, та не без кінця: інакше загін добігає аж за край поля
		b.j_away = (mid - war.mood._nearest_to(b)).normalized()
		return
	for i in b.n:
		if b.pk[i] == 10:
			b.pk[i] = 0
	b.coh = b.coh0 * 0.45
	f.gather_t = 12.0
	if f.blocks.size() == 1:
		_home_here(f)
	b.reslot()


## Втрати рвуть загін: що менший, то дужче. Кличе _kill.
func _coh_loss(b, k: float) -> void:
	b.coh = maxf(0.0, b.coh - 0.9 * k / maxf(24.0, b.n0) * (1.3 - 0.6 * b.coh0))


## Битись не хочуть, але стоять разом: наказ іти на ворога не виконують, доки не віддихаються. Їх видно: стають і тримають місце.
func _balk(f) -> void:
	var was: bool = f.balk
	f.balk = false
	if f.engaged or f.evading or f.is_cav() or f.is_guns() or not f.order in ["attack", "move"] or f.morale > f.morale0 * (0.5 if was else 0.36):
		return
	if f.order == "attack" and not f.close_in and f.has_shot():
		return               # постріляти — це не в рукопашну
	var foe = war.ai.nearest_foe(f)
	if foe == null or f.c.distance_to(foe.c) > foe.body + f.body + 45.0:
		return
	var way: Vector2 = (foe.c - f.c) if f.order == "attack" else (f.dest - f.c)
	if way.normalized().dot((foe.c - f.c).normalized()) < 0.4:
		return               # відходити — будь ласка
	f.balk = true
	if not was:
		war.tell(f, "%s: в атаку не йдуть, стоять" % f.name)
		war.events.append({"k": "ping", "p": f.c, "side": f.side, "why": "waver"})


# ---------- Збір ----------

## Бій скінчився: загін збирається там, де люди, а не там, де був до бою. Доки не зібрались, далі йдуть поволі.
func _gather(f, dt: float) -> void:
	if f.engaged:
		f.fought = true
		f.gather_t = 0.0
		return
	if f.fought:
		f.fought = false
		f.gather_t = 12.0
		f.regroup_t = 0.0
		if f.blocks.size() == 1 and not f.evading and not f.pull:
			_home_here(f)
	if f.gather_t <= 0.0:
		return
	f.gather_t -= dt
	f.regroup_t -= dt
	if f.regroup_t <= 0.0:
		f.regroup_t = 1.6
		var far := 0.0
		var m := 0
		for b in f.blocks:
			if b.n < 2 or b.near or b.scat > 0.0:
				continue
			var a := _away(b)
			if a > 1.7:
				b.loose = false
				b.reslot()
			far += a * b.n
			m += b.n
		if m > 0 and far / m < 1.5:
			f.gather_t = 0.0


## Як далеко люди від своїх місць, у середньому.
func _away(b) -> float:
	var rt := Vector2(-b.face.y, b.face.x)
	var s := 0.0
	var st: int = maxi(1, int(b.n) / 40)
	var m := 0
	for i in range(0, b.n, st):
		s += (b.c + rt * b.slots[i].x + b.face * b.slots[i].y).distance_to(b.pos[i])
		m += 1
	return s / maxf(1.0, m)


func _home_here(f) -> void:
	var b = f.blocks[0]
	if b.n == 0:
		return
	# середина людей, без тих, кого занесло далеко
	var xs: Array = []
	var ys: Array = []
	for i in b.n:
		xs.append(b.pos[i].x)
		ys.append(b.pos[i].y)
	xs.sort()
	ys.sort()
	var mid := Vector2(xs[b.n / 2], ys[b.n / 2])
	if mid.distance_to(f.c) > 3.0:
		f.c = mid
		b.c = mid
		if f.order == "idle":
			f.dest = mid


# ---------- Зімкнений чардж ----------

## Чи б'є лава разом: 0,35 — жменьками, 1 — коліно до коліна. Рахуємо зі справжніх вершників: наскільки вони розтяглись углиб проти свого строю.
func formed(f) -> float:
	var b = f.blocks[0]
	if b.n < 4:
		return 0.5
	var fw: Vector2 = b.face
	var mean := 0.0
	var ms := 0.0
	for i in b.n:
		mean += b.pos[i].dot(fw)
		ms += b.slots[i].y
	mean /= b.n
	ms /= b.n
	var v := 0.0
	var vs := 0.0
	for i in b.n:
		v += absf(b.pos[i].dot(fw) - mean)
		vs += absf(b.slots[i].y - ms)
	return clampf(1.12 - maxf(0.0, (v - vs) / b.n - 0.7) * 0.22, 0.35, 1.0) * lerpf(0.7, 1.0, b.order)


# ---------- Прорив ----------

## Лінія не гнеться вся рівно: в одному місці напирають дужче. Западина глибша за стрій — ворог уливається всередину.
func _dent_step(a, b, ax: Vector2) -> void:
	if a.f.is_cav() or b.f.is_cav() or a.n < 12 or b.n < 12 or a.f.is_guns() or b.f.is_guns():
		return
	var pa: float = war.combat._force(a, war.side_hit(a, b))
	var pb: float = war.combat._force(b, war.side_hit(b, a))
	var net := (pa - pb) / maxf(0.01, pa + pb)
	if a.dent_to == 0.0 and b.dent_to == 0.0:
		var at: Vector2 = (a.c + b.c) * 0.5 + ax.orthogonal() * Dice.r.randf_range(-0.6, 0.6) * minf(a.hw, b.hw)
		for x in [a, b]:
			x.dent_x = clampf((at - x.c).dot(Vector2(-x.face.y, x.face.x)) / maxf(1.0, x.hw), -0.85, 0.85)
	var lose = b if net > 0.0 else a
	var win = a if net > 0.0 else b
	var deep: float = clampf(absf(net) * 7.0 + (1.0 - lose.order) * 0.6, 0.15, 1.0) * minf(5.0, lose.hd * 1.5 + 1.6)
	lose.dent_to = -deep
	win.dent_to = deep * 0.85
	if lose.dent < -(lose.hd * 1.25 * (0.45 + 0.75 * lose.order) + 0.9) and war.t - lose.breach_t > 60.0:
		lose.breach_t = war.t
		lose.shake = minf(0.85, lose.shake + 0.18)
		lose.coh = maxf(0.0, lose.coh - 0.18)
		lose.f.unnerve(4.0, "breach")
		win.f.morale = minf(win.f.morale0, win.f.morale + 2.0)
		var p: Vector2 = lose.c + Vector2(-lose.face.y, lose.face.x) * lose.dent_x * lose.hw
		war.events.append({"k": "breach", "p": p, "side": win.f.side})
		war.tell(win.f, "%s: прорив! Стрій ворога розірвано (%s)" % [win.f.name, lose.f.name])

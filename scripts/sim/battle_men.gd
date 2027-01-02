class_name WarCrowd
extends WarSystem
## Рух і бій окремих бійців. Хто далеко від ворога — тримає стрій (block.tick_men).
## Хто поруч — діє сам (block.tick_fight): тут для них будуються сітки сусідів, а потім рахуються вбиті.

const Shared := preload("res://scripts/sim/men_shared.gd")
const DUEL := 1.2       # у парі б'ється лише один на одного, тож удари важать більше

var sh := Shared.new()
var glist: Array = []              # частини, поруч із якими ворог


var _jobs: Array = []

func _men_step() -> void:
	men_head()
	men_think()
	men_tail()


func men_head() -> void:
	sh.tick += 1
	if war.combat.bodies.is_empty():
		war.combat.bodies.resize(400 * 400)
	sh.bodies = war.combat.bodies
	if sh.rocks.is_empty() and not war.houses.is_empty():
		sh.rocks = war.house_rounds()
	var jobs: Array = []
	glist = []
	for f in war.forms:
		if f.gone:
			continue
		for b in f.blocks:
			if b.n > 0:
				jobs.append(b)
				if b.was_near and not b.near and f.active():
					b.reslot()          # бій скінчився: стаємо до ладу найкоротшою дорогою
				b.was_near = b.near
				if b.near and f.active() and not war.done:
					b.gid = glist.size()
					glist.append(b)
				else:
					b.near = false
					b.duel.fill(-1)
	for s in war.crew.staff:
		if s.n > 0:
			jobs.append(s)
	_crowds(jobs)
	for i in jobs.size():
		_prepare(jobs[i])
		jobs[i].job = i
	_jobs = jobs


## Лише читає частини, а рахує на копіях: у цей час бій можна читати (pump.gd).
func men_think() -> void:
	war.nat.think(_jobs, glist, sh.tick, sh.where.size(), sh.bodies)


func men_tail() -> void:
	war.nat.settle()
	_apply_native()
	_land(war.nat.fly_all(_jobs, war.TICK), _jobs)
	_jobs = []


## Де тісно й треба розминатись: хто перебігає врозсип, хто тікає, хто йде крізь своїх — і ті, крізь кого йдуть.
## Рівний стрій на марші сюди не потрапляє: у кожного є місце, і рахувати нема чого.
func _crowds(jobs: Array) -> void:
	if sh.tick % 4 != 0:
		return
	for b in jobs:
		b.j_crowd = false
	var hot: Array = []
	for f in war.forms:
		if f.gone:
			continue
		var stir: bool = f.routed or f.order in ["move", "attack"] and f.moved > 0.0 and not f.engaged
		for b in f.blocks:
			if b.n > 0 and b.loose:
				for x in f.blocks:
					x.j_crowd = true
				stir = true
				break
		if stir:
			hot.append(f)
	for f in hot:
		for o in war.forms:
			if o == f or o.gone or o.side != f.side and not f.routed:
				continue
			if not f.routed and f.c.distance_squared_to(o.c) > (f.radius + o.radius + 4.0) * (f.radius + o.radius + 4.0):
				continue
			for x in f.blocks:
				if x.n == 0:
					continue
				for y in o.blocks:
					if y.n == 0 or x.j_crowd and y.j_crowd and not f.routed:
						continue
					# в утікачів рівного прямокутника нема: міряємо з запасом
					if x.c.distance_to(y.c) < y.hw + y.hd + x.hw + 14.0 if f.routed else not war.overlap(x, y, 2.5).is_empty():
						x.j_crowd = true
						y.j_crowd = true
						if f.routed and not o.routed and o.side == f.side:
							_run_over(x, y)
	# перебудова, поворот і рукопашна: люди одного загону теж ідуть одне повз одного
	for f in war.forms:
		if f.gone or f.routed or not (f.engaged and not f.is_cav() or f.blocks.any(func(b): return b.ev_left > 0 or b.role == "cav" and b.order < 0.93) or absf(f.face.angle_to(f.dest_face)) > 0.05):
			continue
		for b in f.blocks:
			b.j_crowd = b.j_crowd or b.n > 0
	for s in war.crew.staff:
		s.j_crowd = s.host.j_crowd


## Утікачі біжать крізь своїх: що більше їх у строю, то дужче він розхитується. Тому резерв не ставлять просто за спиною.
func _run_over(x, y) -> void:
	var rt := Vector2(-y.face.y, y.face.x)
	var k := 0
	for i in range(0, x.n, 3):
		var d: Vector2 = x.pos[i] - y.c
		if absf(d.dot(rt)) < y.hw + 0.6 and absf(d.dot(y.face)) < y.hd + 0.6:
			k += 3
	if k > 0:
		y.shake = minf(0.6, y.shake + float(war.B["ROUT_SHAKE"]) * float(k) / maxf(30.0, y.n) / y.f.drill(1.2))


## Квадрат довертається чи його зносить убік: з наставленою пікою боком так швидко не ходять — людина повертається й іде.
func _swings(b) -> bool:
	if b.contact and not b.f.breaking:
		return false
	return b.spin > 0.5 and Vector2(b.hw, b.hd).length() > 4.0 or b.drift.length() > 0.9 and b.drift.normalized().dot(b.face) > -0.5


## Довжина одного кроку піхоти — та сама, що в `step_of` у men.cpp: рівно те, що робить нога в записі, інакше ступня ковзає.
static func step_of(sp: float) -> float:
	return maxf(0.18, 0.71 * sp) if sp < 1.0 else 0.71 + 0.50 * smoothstep(4.4, 7.0, sp)


## Усе, що потоку треба знати про формацію, — у типізовані поля частини: до самої формації він не звертається.
func _prepare(b) -> void:
	var f = b.f
	var spd: float = base_speed(f) * (float(war.B["RUN"]) * float(f.md()["speed"]) * 1.35 if f.run and not f.routed else 1.45) + 0.8
	if not f.is_cav() and not f.routed:      # частина швидко переходить на своє місце — люди підбігають, а не волочаться за нею
		spd = maxf(spd, minf(b.drift.length() * 1.2 + 0.6, 6.2))
	if (f.gallop or f.flies()) and not f.routed:      # зламались посеред чарджу — тікають, а не летять удвічі швидше за нього
		spd = maxf(spd, base_speed(f) * float(war.B["GALLOP_RUN"]) * 1.2)
	b.sh = sh
	b.gait = fmod(b.gait + PI * b.drift.length() * war.TICK / step_of(b.drift.length()), TAU * 100.0)
	if f.routed:
		b.rout_e += war.TICK
	else:
		b.rout_e = 0.0
	# рушили: від цієї миті рахуємо, до кого вже дійшов наказ
	if b.drift.length_squared() > 0.16:
		b.march += war.TICK
	else:
		b.march = maxf(0.0, minf(b.march, 2.0) - war.TICK * 4.0)
	b.press = clampf(b.press + (1.6 if b.press_goal == 1 and b.contact else -2.0) * war.TICK, -0.1, 1.1)
	var scare: float = clampf((float(war.B["FEAR_FROM"]) - (0.12 if f.led else 0.0) - f.morale / maxf(1.0, f.morale0)) / 0.35, 0.0, 1.0) if f.active() else 0.0
	b.fear = move_toward(b.fear, scare, war.TICK * 0.5)
	_deserters(b)
	b.j_role = b.CODE[b.role]
	b.j_side = f.side
	b.j_routed = f.routed
	b.j_speed = spd * (1.15 if f.routed else 1.0)
	b.j_charge = f.is_cav() and f.charge_t > 0.0
	b.j_aim_gid = f.tpart.gid if f.tpart != null and f.tpart.near else -1
	b.j_lane = 0
	b.j_quit = f.nimble() and (f.pull and f.order == "move" or f.breaking)
	b.j_flee = f.evading or b.react == "shelter" or b.j_quit
	# задкують навмисне: відриваються, поступаються чи вже наставили піки
	b.j_back = (f.breaking and not f.nimble() or f.order == "give" or b.near and b.lowered > 0.35 and b.role == "pike" and f.order != "move") and not _swings(b)
	if b.aim != Vector2.ZERO and war.t - b.last_fire < 9.0 and f.md()["fire"] in ["roll", "caracole"]:
		b.j_lane = 2 if f.is_cav() else (1 if f.counter else 0)
	if b.staff == "afoot":
		b.j_speed = 4.6
		b.j_has_foe = false
		b.j_rocks = war.fort.on or not sh.rocks.is_empty()
		b.j_ditch = false
		b.j_fury = false
		return
	b.j_fury = f.is_cav() and f.active() and war.t - f.clash_t < 5.0
	_aim_strays(b)
	b.j_rocks = false
	for h: Vector3 in sh.rocks:
		if b.c.distance_to(Vector2(h.x, h.y)) < b.hw + b.hd + h.z + (60.0 if f.routed or f.engaged else 8.0):
			b.j_rocks = true
	if war.fort.on and not b.j_rocks:
		b.j_rocks = war.fort.walls.any(func(w): return absf(war.fort.face_at(w, b.c)[0]) < b.hw + b.hd + (60.0 if f.routed or f.engaged else 25.0))
	b.j_ditch = not war.ditch.is_empty() and not f.routed and war.seg_dist(b.c, war.ditch[0], war.ditch[1]) < b.hw + b.hd + 12.0
	if b.j_ditch:
		b.j_da = war.ditch[0]
		b.j_dab = Vector2(war.ditch[1]) - Vector2(war.ditch[0])
		b.j_dw = float(war.ditch[2]) * float(war.ditch[2])


## Ворожа частина, з якою зчепились: у кінноти — замовлена, інакше найближча. Хто відходить чи тікає, той ні за ким не женеться.
func _aim_strays(b) -> void:
	b.j_has_foe = false
	var f = b.f
	if not b.contact or not f.active() or f.order in ["move", "give"] or b.role in ["pike", "gun", "lightgun"] or f.shut(b):
		return
	var best = null
	var bd := INF
	for ct in war.contacts:
		var y = ct[1] if ct[0] == b else (ct[0] if ct[1] == b else null)
		if y == null or y.n == 0 or not y.f.active():
			continue
		var d: float = y.c.distance_to(b.c) - (100.0 if y == f.tpart else 0.0)
		if d < bd:
			bd = d
			best = y
	if best != null:
		b.j_has_foe = true
		b.j_foe = best.c
		b.j_foe_pike = best.role == "pike" and best.lowered > 0.5
		b.j_foe_cav = best.role == "cav"
		b.j_foe_face = best.face
		b.j_foe_half = Vector2(best.hw, best.hd)


## Першими тікають одинаки із задніх рядів. Дух вернувся — вертаються й вони; хто відбіг далеко, того вже нема.
func _deserters(b) -> void:
	var f = b.f
	if f.is_cav() or f.is_guns() or not f.active():
		return
	if b.fear > 0.45 and b.n > 12 and f.fled < f.n0 * float(war.B["DESERT"]) and Dice.r.randf() < b.fear * war.TICK * 1.6:
		var i: int = b.n - 1 - Dice.r.randi() % mini(b.cols, b.n)
		if b.pk[i] != 10 and b.hot[i] == 0:
			b.pk[i] = 10
			b.pt[i] = 1.0
			b.gone_n += 1
			f.fled += 1
	if b.gone_n == 0 or sh.tick % 10 != 0:
		return
	b.gone_n = 0
	for i in range(b.n - 1, -1, -1):
		if b.pk[i] != 10:
			continue
		if b.scat > 0.0:
			b.gone_n += 1
		elif b.fear < 0.2:
			b.pk[i] = 0
		elif b.pos[i].distance_squared_to(b.c) > 70.0 * 70.0:
			b.kill_at(i)
			f.losses["fled"] = int(f.losses.get("fled", 0)) + 1
		else:
			b.gone_n += 1


func number_men() -> void:
	var k := 0
	var nb := 0
	for f in war.forms:
		for b in f.blocks:
			b.bid = nb
			nb += 1
			for i in b.n:
				b.uid[i] = k
				k += 1
	var w := PackedInt32Array()
	w.resize(k)
	w.fill(-1)
	sh.where = w


## Поштовх бійцеві: від коня падає, від удару відступає на крок і підставляє зброю.
func _jolt(b, i: int, v: Vector2, by, pair: bool, how := -1) -> void:
	b.vel[i] += v
	if by == null:
		return
	if by.f.side == b.f.side:          # на нього впав свій
		b.strike_pose(i, 7 if v.length_squared() > 9.0 and Dice.r.randf() < 0.5 else 6, Dice.r.randf_range(0.6, 0.9))
		return
	if by.role == "cav":
		if b.role != "cav" and v.length_squared() > 9.0:
			b.strike_pose(i, 7, Dice.r.randf_range(0.75, 1.0))
		elif b.role != "cav":
			b.strike_pose(i, 6 if v.length_squared() > 2.5 else 12)
	else:
		b.strike_pose(i, 5 if b.role in ["sword", "halberd", "shot", "musket"] else 6, 0.5 if pair else 1.0, how)
		# у парі б'ють по черзі: відбив — тепер його хід
		if pair:
			b.cd[i] = Dice.r.randf_range(0.42, 0.85)


## Вага удару, м/с: алебарда й кінь відкидають, меч лише хитає.
func _heft(b) -> float:
	return Dice.r.randf_range(0.35, 1.0) * float({"halberd": 2.2, "cav": 2.0, "pike": 1.3}.get(b.role, 1.0))


## Хто лежить, того добивають легше.
func _down(b, i: int) -> float:
	return 2.5 if b.pk[i] in [7, 11] else 1.0


## Удар бійця who частини by, якого зважили ще на замаху. Повертає спосіб смерті або −1 — вижив.
## Частина смертельних ударів у поєдинку спершу кидає на коліно, а тоді супротивник добиває: пара грає сцену до кінця.
func _blow(by, who: int, v, m: int, p: float, pair: bool) -> int:
	var how: int = by.mo[who]
	if pair and v.pk[m] == 11:
		return 4
	if by.luck[who] >= p * _down(v, m):
		return -1
	if pair and v.role != "cav" and by.role != "cav" and v.pk[m] == 0 and Dice.r.randf() < float(war.B["FINISH"]):
		v.pk[m] = 11
		v.pt[m] = v.DUR[11]
		v.rx[m] = how
		by.cd[who] = 0.55
		return -2
	return 3 if by.role == "pike" else [1, 2, 3, 2, 4][how]

## Убиті й відкинуті за цей тик: модуль каже, хто кого вдарив, а чим це скінчилось, вирішуємо тут.
func _apply_native() -> void:
	var dead := {}          # частина * 100000 + номер → [хто вбив, поштовх]
	for b in glist:
		for i in range(0, b.shove_who.size(), 2):
			_jolt(glist[b.shove_who[i]], b.shove_who[i + 1], b.shove_v[i / 2], b, false)
		for i in range(0, b.hit_who.size(), 2):
			var gi: int = b.hit_who[i]
			if gi < 0:
				dead[b.gid * 100000 + b.hit_who[i + 1]] = [null, b.hit_v[i / 2]]
			else:
				var k: int = gi * 100000 + b.hit_who[i + 1]
				if not dead.has(k):
					dead[k] = [b, b.hit_v[i / 2]]
		var power := {}
		for i in range(0, b.strikes.size(), 5):
			var gi: int = b.strikes[i]
			var m: int = b.strikes[i + 1]
			var sv: int = b.strikes[i + 2]
			var v = glist[gi]
			if not power.has(gi * 3 + sv):
				power[gi * 3 + sv] = war.combat.strike_power(b, v, sv)
			var dir: Vector2 = (v.pos[m] - b.c).normalized()
			var pair: bool = b.strikes[i + 3] == 1
			var who: int = b.strikes[i + 4]
			# замахнулись разом: хто перший, той і вдарив, другий відбиває. Інакше обоє вічно б'ють в один тик і удару не видно
			if pair and b.pk[who] in [5, 6]:
				continue
			var pw: float = float(power[gi * 3 + sv]) * (DUEL if pair else 1.0)
			if pair:
				b.kill_p = pw
			var way := _blow(b, b.strikes[i + 4], v, m, pw, pair)
			if way >= 0:
				if not dead.has(gi * 100000 + m):
					dead[gi * 100000 + m] = [b, Vector3(dir.x, 0, dir.y) * _heft(b) * 1.5, 6 if b.role == "halberd" and v.role == "cav" and Dice.r.randf() < 0.75 else way]
			elif way == -1:
				var hv: float = _heft(b)
				_jolt(v, m, dir * hv, b, pair, b.mo[who])
				if hv > 2.0 and not pair and v.role != "cav":
					v.strike_pose(m, 7, Dice.r.randf_range(0.6, 0.85))       # важкий удар збиває з ніг
				if pair:
					b.cd[who] = maxf(b.cd[who], v.cd[m] + 0.45)
	var ids := dead.keys()
	ids.sort()
	ids.reverse()
	for k in ids:
		var v = glist[k / 100000]
		var by = dead[k][0]
		war.combat._kill(v, k % 100000, war.combat.CAUSE[by.role] if by != null else "pike", 1.0, by.f if by != null else null, dead[k][1], dead[k][2] if dead[k].size() > 2 else -1)


## Куди прилетіли кулі й ядра за цей тик: [частина, номер, формація-стрілець, рід, швидкість xyz, модуль, чи насмерть].
func _land(h: PackedFloat32Array, jobs: Array) -> void:
	var dead: Array = []
	var plowed := {}        # у кого ядро врізалось цього тика: лише для картинки й звуку
	for i in range(0, h.size(), 9):
		var kind := int(h[i + 3])
		if h[i] >= 0.0 and (war.fort.on or not war.works.is_empty()):
			# куля вгрузла в мур, тури чи живопліт
			var hb = jobs[int(h[i])]
			var hp: Vector2 = hb.pos[int(h[i + 1])]
			var cv := war.cover_at(hp, hp - Vector2(h[i + 4], h[i + 6]))
			if cv > 0.0 and Dice.r.randf() < (cv if kind != 1 else cv * 0.4):
				war.events.append({"k": "ground", "p": Vector3(hp.x - h[i + 4] * 0.02, 0.8, hp.y - h[i + 6] * 0.02), "kind": 0, "low": true})
				continue
		if h[i] < 0.0:
			if kind == 1 and war.fort.on and h[i] > -1.5:
				war.fort.hit(Vector2(h[i + 4], h[i + 6]), war.by_id.get(int(h[i + 2])), h[i + 7] < 100.0)
			if kind == 1 and h[i] < -1.5 and not war.houses.is_empty():
				war.land.ignite(Vector2(h[i + 4], h[i + 6]))
			war.events.append({"k": "ground" if h[i] > -1.5 else "tree", "p": Vector3(h[i + 4], h[i + 5], h[i + 6]), "kind": kind})
			continue
		var b = jobs[int(h[i])]
		var by = war.by_id.get(int(h[i + 2]))
		var v := Vector3(h[i + 4], 0, h[i + 6])
		if kind == 1 and not plowed.has(b):
			plowed[b] = true
			war.events.append({"k": "plow", "b": b, "p": b.pos[int(h[i + 1])], "dir": Vector2(v.x, v.z).normalized()})
		if kind == 1:
			b.shake = minf(0.7, b.shake + 0.012)
			b.vel[int(h[i + 1])] += Vector2(-v.z, v.x).normalized() * (1.0 if Dice.r.randf() < 0.5 else -1.0) * float(war.B["JOLT_BALL"]) * Dice.r.randf()
		else:
			b.shake = minf(0.75, b.shake + (1.0 if h[i + 8] > 0.0 else 0.25) / maxf(20.0, b.n) * float(war.B["SHOT_SHAKE"]) * (float(war.B["SALVO_FEAR"]) if kind == 3 else 1.0))
		# поруч упав — сусіди здригаються; ядро валить і тих, хто стояв збоку
		var at := int(h[i + 1])
		for j: int in [at - 1, at + 1, at + int(b.cols), at - int(b.cols)]:
			if Dice.r.randf() < (0.35 if kind == 1 else 0.55):
				b.strike_pose(j, 7 if kind == 1 else 6)
		if h[i + 8] > 0.0:
			for j: int in [at - 2, at + 2, at + int(b.cols) + 1, at - int(b.cols) - 1, at + int(b.cols) - 1, at - int(b.cols) + 1]:
				if j >= 0 and j < b.n and b.pk[j] == 0 and Dice.r.randf() < 0.4:
					b.pk[j] = 15
					b.pt[j] = b.DUR[15] * Dice.r.randf_range(0.5, 1.0)
		if h[i + 8] <= 0.0:
			b.strike_pose(at, 6)
		if h[i + 8] > 0.0:
			dead.append([int(h[i]), int(h[i + 1]), by, kind, v])
	if dead.size() >= 4:
		war.events.append({"k": "groan", "p": jobs[dead[0][0]].c, "n": dead.size()})
	# з кінця: убитий міняється місцем з останнім
	dead.sort_custom(func(a, c): return a[1] > c[1])
	for d in dead:
		var b = jobs[d[0]]
		var own: bool = d[2] != null and d[2].side == b.f.side
		var push: Vector3 = d[4].normalized() * Dice.r.randf_range(0.5, 1.8)
		if d[3] == 1:
			push = d[4].normalized() * Dice.r.randf_range(3, 8) + Vector3(Dice.r.randf_range(-2, 2), Dice.r.randf_range(2, 6.5), Dice.r.randf_range(-2, 2))
		if own:
			_own_hit(b.f, d[2])
		war.combat._kill(b, d[1], "own" if own else ("shot" if d[3] in [0, 3] else "cannon"), [1.0, 1.6, 1.5, float(war.B["SALVO_FEAR"])][d[3]], null if own else d[2], push)


## Свої кулі косять своїх: кажемо про це гравцеві, бо збоку цього не видно.
func _own_hit(f, by) -> void:
	if war.t - f.own_t > 6.0:
		f.own_n = 0
		f.own_t = war.t
	f.own_n += 1
	if f.own_n == 4:
		war.tell(f, "%s: у тисняві влучають у своїх!" % f.name if by == f else "%s: по нас стріляють свої (%s)!" % [f.name, by.name])
		war.events.append({"k": "ping", "p": f.c, "side": f.side, "why": "waver"})


func base_speed(f) -> float:
	var who := "HORSE" if f.is_cav() or f.is_guns() else "FOOT"
	var slow: float = 1.0 - float(war.B["SLOW_RAIN_" + who]) * war.rain - float(war.B["SLOW_MUD_" + who]) * war.soil.mud(f.c)
	slow *= 1.0 - float(war.B["SLOW_MARSH_" + who]) * war.soil.marsh(f.c)
	if war.spec.has("rivers"):          # поза бродом — по груди, та ще й тече
		slow *= 1.0 - float(war.B["SLOW_RIVER"]) * smoothstep(0.45, 0.95, war.soil.river(f.c))
	return f.speed_k * slow * float(war.B["SPEED_HORSE"] if f.is_cav() else (war.B["SPEED_GUN"] if f.is_guns() else war.B["SPEED_FOOT"]))

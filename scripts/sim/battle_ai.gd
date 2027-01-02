class_name WarAi
extends WarSystem
## Розум: кожна формація грає так, як билися нею насправді.
## Баталія йде тараном; терція стає на постріл і чекає удару; бригада дає сальву й добиває; кіннота шукає фланг.

const AI_STEP := 0.4


func _ai(f, dt: float) -> void:
	f.ai_t -= dt
	f.ai_mode_t -= dt
	if f.ai_t > 0.0:
		return
	f.ai_t = AI_STEP * Dice.r.randf_range(0.8, 1.2)
	var foe = nearest_foe(f)
	if foe == null:
		return
	if f.reform_t > war.t and _ai_reform(f, foe):
		return
	f.eyed = foe
	f.eyed_t = war.t
	if f.is_gen:
		war.land._ai_general(f)
	elif _bored(f, foe):
		pass
	elif f.type == "part":
		war.command._ai_part(f)
	elif not war.known(foe) and not f.engaged and not f.is_guns():
		_ai_blind(f, foe)
	elif f.spare != null and war.riders.ride_ai(f, foe):
		pass
	elif f.type == "arquebus":
		_ai_shots(f, foe)
	elif f.is_guns():
		_ai_guns(f, foe)
	elif f.is_cav():
		_ai_cav(f)
	else:
		_ai_foot(f, foe)
		war.command._ai_split(f, foe)


const BORED := 20.0        # с: стільки стоять без пострілу й сутички, а тоді шукають собі діла
const ERRAND := 30.0       # с: стільки не кидають знайденого

## Бій у розпалі, а загін стоїть: не стріляє, не б'ється, нікого не чекає (своїх перед ним нема чи заступили, або скінчились набої).
## Іде на того, хто вже зчеплений із нашими, — у бік чи спину, — а без такого на найближчого. Стрільці з набоями лише підходять на постріл.
func _bored(f, foe) -> bool:
	if f.is_cav() or f.is_guns() or f.spare != null or f.stance == "hold" or f.type == "part" or f.engaged or f.reform_t > war.t or _cav_threat(f) != null:
		f.idle_n = 0.0
		f.errand = null
		return false
	if f.errand != null:
		if f.errand.active() and war.t - f.errand_t < ERRAND and war.known(f.errand):
			_hit(f, f.errand, false, not (f.has_shot() and f.core_role() == ""))
			return true
		f.errand = null
		f.idle_n = 0.0
	if not f.order in ["idle", "hold"] or war.t < 40.0 or f.blocks.any(func(b): return war.t - b.last_fire < 12.0):
		f.idle_n = 0.0
		return false
	f.idle_n += AI_STEP
	if f.idle_n < BORED or f.morale < f.morale0 * 0.5:
		return false
	var best = null
	var bd := 170.0
	for o in war.forms:
		if o.side == f.side or not o.active() or o.is_gen or o.is_cav() or not war.known(o):
			continue
		var d: float = f.c.distance_to(o.c) - o.body - (60.0 if o.engaged else 0.0)
		if o.engaged or f.core_role() != "" or f.has_shot():      # самі стрільці без куль на свіжий стрій не йдуть
			if d < bd:
				bd = d
				best = o
	if best == null:
		return false
	f.errand = best
	f.errand_t = war.t
	_ai_mode(f, "battle")
	return true


## Щойно зібрались після втечі: спершу стрій і віддих, а вже потім у бій. Ворог близько — відходять од нього й збираються далі.
func _ai_reform(f, foe) -> bool:
	if f.engaged:
		f.reform_t = 0.0
		return false
	var v: Vector2 = f.c - foe.c
	if v.length() < 60.0 + f.body + foe.body:
		if f.order != "move":
			_go(f, f.c + v.normalized() * 60.0, -v.normalized())
	elif f.order != "idle" and f.order != "hold":
		_halt(f, -v.normalized())
	if f.gather_t <= 0.0 and f.cohesion() > 0.8 and f.morale > f.morale0 * 0.75:
		f.reform_t = 0.0
	return true


## Ворога не видно: оборонець стоїть, наступ іде до мети битви, а без мети — туди, де ворог має бути.
func _ai_blind(f, foe) -> void:
	if f.is_cav() and war.t < 12.0:
		return
	if f.stance == "hold":
		if f.order == "attack":
			_halt(f, f.face)
		return
	var to: Vector2 = foe.c
	if not war.goal.is_empty():
		var g: Dictionary = war.goal
		for q in war.goals:      # кожен іде до тієї, що ближче до його місця в лінії
			if absf(f.c.x - float(q["x"])) < absf(f.c.x - float(g["x"])) - 1.0:
				g = q
		to = Vector2(g["x"], g["y"]) + Vector2(clampf(f.c.x - float(g["x"]), -70.0, 70.0), 0)
		if f.c.distance_to(to) < 14.0:
			to = foe.c if int(g["now"]) == f.side and f.is_cav() else f.c
	if f.c.distance_to(to) > 12.0:
		_go(f, to, Vector2.ZERO)
	elif f.order != "idle":
		_halt(f, (foe.c - f.c).normalized())


## Самі аркебузири: з укриття чи гаю не вилазять, у полі підходять на постріл.
func _ai_shots(f, foe) -> void:
	var d: float = f.c.distance_to(foe.c) - foe.body
	if f.stance == "hold" or d < 62.0:
		_halt(f, (foe.c - f.c).normalized() if d < 110.0 else f.face)
	else:
		_hit(f, foe, false, false)


## peek — лише глянути, нічого не запам'ятовуючи: так питає картинка. Інакше бій залежав би від того, куди дивиться камера, і запис розходився.
func nearest_foe(f, skip_guns := true, peek := false):
	var steady: bool = war.ai_sides[f.side] and not f.is_cav() and not f.is_guns() and f.type != "part"
	var best = null
	var bd := INF
	for o in war.forms:
		if o.side == f.side or not o.active():
			continue
		var v: Vector2 = o.c - f.c
		# пікам за верхівцями з почту не вгнатись: полководець — ціль лише тоді, коли поруч нема кого іншого
		var d: float = v.length() * (3.5 if o.is_gen and not f.is_cav() else (2.0 if skip_guns and o.is_guns() else 1.0))
		if not war.known(o):
			d += 260.0
		if war.ai_sides[f.side] and not f.is_cav() and f.type != "part":
			# битися з тим, хто навпроти, не кидаючись на чужу ціль: так армія йде лінією
			d += absf(v.x) * 0.7
			# і поки стоїть без наказу, пам'ятає, з ким збирався битись: інакше щодумки новий ворог і нове шикування
			if f.target == o or f.target == null and f.eyed == o and war.t - f.eyed_t < 12.0:
				d -= 35.0
			for a in war.forms:
				if a != f and a.side == f.side and a.active() and a.type != "part" and not a.is_cav() and a.target == o:
					d += 70.0
		d += 90.0 * war.soil.marsh(o.c)      # хай сам вилізе
		if war.fort.on and war.fort.between(f.c, o.c):
			d += 130.0           # за муром: іти до нього далі, ніж здається
		if steady and o.active() and f.engaged and war._touches(f, o):
			d -= 60.0            # хто вже рубається з нами, той і ворог, а не сусід, до якого на крок ближче
		if d < bd:
			bd = d
			best = o
	if not steady or best == null or not skip_guns:
		return best
	# двоє сусідів не міняються цілями щосекунди: вибрали — тримаються, хіба новий ворог уже впритул
	var was = f.target if f.order == "attack" else null
	if was != null and was != best and was.active() and war.known(was) and not was.is_gen and war.t - f.pick_t < PICK \
			and not (f.engaged and war._touches(f, best)) and f.c.distance_to(best.c) - f.body - best.body > 6.0:
		return was
	if best != f.pick and not peek:
		f.pick = best
		f.pick_t = war.t
	return best


const PICK := 7.0          # с: стільки піхота тримається вибраної цілі
const AGAIN := 15.0        # с: стільки не вертаються до шикування, яке щойно покинули
const PRICKLY := 9.0       # с: стільки ще стоять їжаком після того, як коней відвернуло

## Перешикуватись. Туди-сюди не ганяють: люди тоді весь час бігають, а не воюють.
## Захисне — звичайний стрій, їжак — беруть коли треба; решту — не раніш як за AGAIN секунд після того, як покинули.
func _ai_mode(f, m: String, wait := 7.0) -> void:
	if f.mode == m or not f.has_mode(m) or f.ai_mode_t > 0.0:
		return
	if not m in ["battle", "hedgehog"] and war.t - float(f.ai_left.get(m, -99.0)) < AGAIN:
		return
	if f.mode == "hedgehog" and not f.engaged and f.cav_on:
		return
	if f.engaged and f.def["modes"][m].get("closed", false):
		return
	# перебудова забирає час: якщо ворог надійде раніше, краще зустріти його як є
	if m != "battle" and not f.engaged and war.evolve.eta(f) < war.evolve.NEED / f.drill(1.0):
		return
	f.ai_left[f.mode] = war.t
	f.set_mode(m, f.engaged)
	f.ai_mode_t = wait


func _go(f, to: Vector2, look: Vector2, run := false) -> void:
	f.order = "move"
	f.dest = war.soil.dry(f, to)
	f.dest_face = look
	f.run = run
	f.target = null


func _hit(f, foe, run := false, close := true) -> void:
	if f.target != foe or f.close_in != close:
		f.in_place = false
	if f.order != "attack" or f.target != foe:
		f.dest_face = Vector2.ZERO       # інакше після перемоги квадрат вертався лицем туди, куди дивився ще до атаки
	f.order = "attack"
	f.target = foe
	if f.tpart != null and f.tpart.f != foe:
		f.tpart = null
	f.run = run
	f.close_in = close
	f.want_range = 0.74


func _halt(f, look: Vector2) -> void:
	# хто вже стоїть, той не ворушить цілим загоном за кожним кроком ворога: довертаються, коли справді треба
	# самі стрільці повертаються до того, в кого цілять: інакше комп'ютер крутить їх в один бік, а вогонь — в інший
	var b = f.blocks[0]
	if f.blocks.size() == 1 and b.is_shooter() and b.aim != Vector2.ZERO and not f.cav_on and f.order in ["hold", "idle"]:
		look = f.dest_face if f.dest_face != Vector2.ZERO else f.face
	if not f.order in ["hold", "idle"] or absf(f.face.angle_to(look)) > 0.3 or f.dest_face == Vector2.ZERO:
		f.dest_face = look
	f.order = "hold" if f.stance == "hold" else "idle"
	f.dest = f.c
	f.run = false
	f.target = null


func _ai_guns(f, _foe) -> void:
	# стоять, де поставили: цілі гармати шукають самі
	if f.order != "idle" or f.dest_face == Vector2.ZERO:
		_halt(f, f.face)


## Ворожа кіннота, що мчить сюди. Полководець з почтом, що їздить полем у своїх справах, — не загроза.
func _cav_threat(f):
	for o in war.forms:
		if o.is_gen and o.target != f:
			continue
		if o.side != f.side and o.active() and o.is_cav() and not (o.caracoles() and not o.close_in):      # наскок не топче: їжаком від нього не сховаєшся, лише прогавиш бій
			var d: Vector2 = f.c - o.c
			if war.fort.on and war.fort.between(f.c, o.c):
				continue
			if d.length() < 115.0 + f.body and (d.normalized().dot(o.face) > 0.6 or d.length() < 35.0 + f.body) and o.order != "idle" and o.order != "hold" and not o.engaged:
				return o
	return null


func _ai_foot(f, foe) -> void:
	var d: float = f.c.distance_to(foe.c) - f.blocks[0].hd - foe.blocks[0].hd
	if war.fort.on and war.fort.between(f.c, foe.c):
		d += 100.0             # він за муром: підпускати чи кидатись нема на кого
	var look: Vector2 = (foe.c - f.c).normalized()
	var cav = _cav_threat(f)
	if cav != null:
		f.cav_t = war.t
		f.cav_who = cav
	elif war.t - f.cav_t < PRICKLY and f.cav_who.active() and f.c.distance_to(f.cav_who.c) < 150.0 + f.body and d > 14.0:
		cav = f.cav_who          # відвернули коней — ще не знак, що минулося
	f.cav_on = cav != null
	if cav != null and not f.engaged:
		if f.type in ["tercio", "battaglia", "landsknecht"]:
			if f.type == "tercio" or not cav.target == null and cav.target == f:
				_ai_mode(f, "hedgehog", 6.0)
				_halt(f, (cav.c - f.c).normalized() if f.type != "tercio" else look)
				return
		else:
			_ai_mode(f, "battle", 6.0)
			_halt(f, (cav.c - f.c).normalized())
			return
	match f.type:
		"battaglia", "landsknecht":
			if f.engaged:
				# тиснемо; алебарди з-за пік самі заходять у бік
				if f.mode == "hedgehog":
					_ai_mode(f, "battle")
				_hit(f, foe)
			else:
				if f.stance == "hold" and d > 34.0:
					# тримає місце; рушить, коли ворог уже поруч
					_halt(f, look if absf(f.face.angle_to(look)) > 0.4 else f.face)
					return
				# перед ровом зібрати стрій, далі — бігом
				var gather: bool = war.path_ditch(f.c, foe.c) and not war.over_ditch(f.c, 18.0) and f.cohesion() < 0.8
				_ai_mode(f, "ram" if d < 150.0 and not war.over_ditch(f.c, 14.0) else f.mode)
				if f.mode == "hedgehog":
					_ai_mode(f, "ram")
				if gather and f.ai_state != "gone":
					_halt(f, look)
					f.order = "idle"
					f.ai_state = "gone"
				else:
					_hit(f, foe, d < 45.0 and f.fatigue < 70.0)
		"tercio":
			# на більший квадрат пік не лізуть: стоять, доки є набої, — рукави б'ють упритул, а піки приймають удар
			var heavy: bool = foe.type in ["battaglia", "landsknecht"] and f.has_shot() and foe.morale > foe.morale0 * 0.45
			if heavy and (f.engaged or d < 92.0) and f.mode != "hedgehog":
				_ai_mode(f, "battle", 9.0)      # перебудова триває довше, ніж думка: не передумує щокілька секунд
				_halt(f, look)
				f.order = "hold"
				return
			if f.engaged or d < 24.0:
				_ai_mode(f, "battle", 9.0)
				_hit(f, foe)
			elif f.stance == "hold" or d < (92.0 if not foe.has_shot() else 70.0):
				_halt(f, look)
				if not _cav_near(f):
					_ai_mode(f, "front" if d > (50.0 if f.mode == "front" else 68.0) else "battle", 9.0)      # вишикуватись фронтом лишень тоді, коли є на це час
			else:
				_ai_mode(f, "battle")
				_hit(f, foe, false, false)
				if foe.has_shot():
					f.ai_wait += AI_STEP
			# перестрілку терція програє — за чверть хвилини йде тиснути масою
			if f.stance != "hold" and d < 76.0 and not f.engaged and (f.ai_wait > 14.0 or foe.cohesion() < 0.45 or foe.morale < 35.0 or not f.has_shot() or f.ai_state == "press"):
				f.ai_state = "press"
				_ai_mode(f, "battle", 9.0)
				_hit(f, foe)
		"colunela":
			if f.engaged:
				_ai_mode(f, "swords" if f.blocks[0].lock_t > 4.0 else "battle", 5.0)
				_hit(f, foe) if f.stance != "hold" else _halt(f, look)
			elif f.stance == "hold":
				_halt(f, f.face if look.dot(f.face) > 0.75 else look)
				_ai_mode(f, "front" if d > (26.0 if f.mode == "front" else 44.0) else "battle", 5.0)
			elif d < 60.0 and d > 22.0 and f.has_shot() and foe.morale > 35.0:
				_halt(f, look)
				if d > 40.0:
					_ai_mode(f, "front", 8.0)
			else:
				_ai_mode(f, "battle", 4.0)
				_hit(f, foe, false, d < 24.0 or foe.morale <= 35.0)
		"dutch":
			# сила голландців — безперервний вогонь тонкими рядами; у рукопашну йдуть добивати
			if f.engaged:
				_ai_mode(f, "battle", 5.0)
				_hit(f, foe)
			elif (foe.morale < foe.morale0 * 0.45 or foe.cohesion() < 0.5 or not f.has_shot()) and not foe.is_cav() and d < 80.0:
				_ai_mode(f, "battle", 3.0)
				_hit(f, foe, d < 30.0)
			elif d < 20.0:
				_ai_mode(f, "battle", 10.0)
				_halt(f, look)
			elif d < (100.0 if f.order in ["idle", "hold"] else 80.0) or f.stance == "hold":
				# тонка лінія — лише коли надовго: підійшли, кінноти нема, ворог ще не під носом
				if f.mode != "line" and d > 32.0 and not _cav_near(f):
					_ai_mode(f, "line", 12.0)
				_halt(f, look)
			else:
				_ai_mode(f, "battle")
				_hit(f, foe, false, false)
		"brigade":
			if f.engaged:
				_ai_mode(f, "battle", 5.0)
				_hit(f, foe)
			elif d > (92.0 if f.order in ["idle", "hold"] else 76.0):      # став — стоїть, а не рушає від кожного кроку ворога
				_ai_mode(f, "battle")
				if f.stance == "hold":
					_halt(f, look)
				else:
					_hit(f, foe, false, false)
			elif (foe.morale < 45.0 or foe.cohesion() < 0.5 or not f.has_shot()) and not foe.is_cav():
				_ai_mode(f, "battle", 3.0)
				_hit(f, foe, d < 30.0)
			elif d < 22.0:
				_ai_mode(f, "battle", 5.0)
				_halt(f, look)
			else:
				_ai_mode(f, "salvo", 12.0)
				_halt(f, look)


func _cav_near(f) -> bool:
	for o in war.forms:
		if o.side != f.side and o.active() and o.is_cav() and o.c.distance_to(f.c) < 130.0:
			return true
	return false


## Наскільки ласа ціль для кінноти: стрільці без пік, розладнаний стрій, фланг. Їжак — ні.
func _cav_score(f, o) -> float:
	var s: float = 40.0 - f.c.distance_to(o.c) * 0.25
	if not war.known(o):
		return -200.0
	if war.fort.on and war.fort.between(f.c, o.c):
		s -= 90.0            # крізь мур не поскачеш
	s -= 110.0 * war.soil.marsh(o.c)      # у трясовину кінноту не ведуть, хоч яка ласа ціль
	if o.is_gen:
		return s + 8.0
	for w in war.works:
		if w["kind"] == "stakes" and int(w["side"]) != f.side and Geometry2D.segment_intersects_segment(f.c, o.c, w["a"], w["b"]) != null:
			s -= 45.0
	var easy: bool = light(f)
	if o.is_cav():
		if not easy and o.blocks[0].carbine and not o.blocks[0].dart and not o.engaged:
			return s - 10.0          # кінного аркебузира латникові не наздогнати
		return s + (-30.0 if easy and not o.engaged and not light(o) else 28.0)
	if o.is_guns():
		return s + (42.0 if f.blocks[0].chase_k >= 1.7 else 22.0)          # гармаші — здобич хорватів і страдіотів
	if f.blocks[0].carbine and o.core_role() == "" and o.cohesion() > 0.4:
		return s - 30.0          # піша шеренга стріляє далі й рівніше: хай нею займаються інші
	s += (1.0 - o.cohesion()) * 60.0 + (1.0 - o.morale / o.morale0) * 40.0
	if o.type == "part" and o.has_shot():
		s += 55.0            # стрільці самі в полі — подарунок
	elif _soft_part(o) != null:
		s += 12.0
	if o.engaged:
		s += 40.0
		if f.blocks[0].side_k >= 1.4 and (f.c - o.c).normalized().dot(o.face) < 0.2:
			s += 20.0          # легкі чекають, доки хтось зчепиться, і б'ють у спину
	if o.mode in ["front", "salvo"]:
		s += 30.0
	if o.mode in ["hedgehog", "wall"] and not (f.blocks[0].pistol and f.blocks[0].ammo > 0):
		s -= 70.0
	if war.path_ditch(f.c, o.c):
		s -= 40.0
	if easy and o.core_role() == "pike" and not o.engaged and o.cohesion() > 0.4:
		s += 15.0 if f.caracoles() or f.blocks[0].carbine and f.blocks[0].ammo > 0 else -45.0
	return s


## Легкі вершники: без лат, зате швидкі. У лоб на стрій і на жандармів не йдуть.
func light(f) -> bool:
	return f.blocks[0].role == "cav" and f.blocks[0].heft < 0.9


## Під'їхати на постріл і крутити караколь; ворог іде впритул — від'їхати.
func _ride_and_fire(f, best) -> void:
	var near := INF
	for b in best.blocks:
		if b.n > 0:
			near = minf(near, _gap(b, f.c + f.face * f.blocks[0].hd))
	if near < (10.0 if f.blocks[0].dart else 30.0 if f.blocks[0].carbine else 9.0) and best.order == "attack":
		f.ai_state = "back"
		_go(f, f.c + (f.c - best.c).normalized() * 55.0, (best.c - f.c).normalized(), true)
		return
	if f.mode != "caracole":
		f.set_mode("caracole")
	f.ai_state = "caracole"
	# дістали б, та заступили свої — не стояти мовчки, а бити того, кого видно
	var p = f.blocks[0]
	if p.target != null and p.target.f != best and p.target.f.active() and p.target.f.role() == "pike" \
			and war.fire._edge(p, best.blocks[0]) < war.fire._stand_range(p) and not war.fire._clear(p, best.blocks[0]):
		best = p.target.f
	_hit(f, best, f.c.distance_to(best.c) > 110.0, false)


## Втікачі поруч — здобич легкої кінноти: летить за ними, доки не заведуть під чужі мушкети.
func _run_down(f) -> bool:
	if f.stance == "hold" or f.blocks[0].carbine and not f.blocks[0].dart or not light(f):
		return false
	var prey = null
	var who = null
	var bd := INF
	for o in war.forms:
		if o.side != f.side and o.routed and not o.gone and o.men() > 0 and o.c.distance_to(f.c) < 130.0:
			var at: Vector2 = _crowd_of(o)
			var d: float = at.distance_to(f.c) - (40.0 if f.ai_state == "chase" and f.prey == o else 0.0)      # не метається між двома юрбами
			if at.distance_to(f.c) < 130.0 and guns_on(f.side, at) < 40.0 and d < bd:
				bd = d
				prey = at
				who = o
	if prey == null:
		return false
	f.prey = who
	f.ai_state = "chase"
	_go(f, prey, (prey - f.c).normalized(), true)
	return true


func _crowd_of(o) -> Vector2:
	var big = null
	for b in o.blocks:
		if b.n > 0 and (big == null or b.n > big.n):
			big = b
	return big.c


## Стрільці, що стоять найдалі від своїх пік: туди й бити кіннотою.
func _soft_part(o):
	if o.blocks.all(o.shut):
		return null
	var best = null
	var bd := 9.0
	for b in o.blocks:
		if b.n < 12 or not b.role in ["shot", "musket"] or o.shut(b):
			continue
		var d := INF
		for x in o.blocks:
			if x.role == "pike" and x.n > 0:
				d = minf(d, _gap(x, b.c))
		if d > bd:
			bd = d
			best = b
	return best


## Відстань від точки до краю частини.
func _gap(x, p: Vector2) -> float:
	var d: Vector2 = p - x.c
	return Vector2(maxf(0.0, absf(d.cross(x.face)) - x.hw), maxf(0.0, absf(d.dot(x.face)) - x.hd)).length()


func _strike_part(f, foe) -> void:
	var blade := "dash" if f.has_mode("dash") else "battle"          # рубати йдуть лавою, а не колоною караколі
	if f.has_mode("caracole") and f.mode != blade:
		f.set_mode(blade)
	_hit(f, foe, f.c.distance_to(foe.c) < 110.0)
	aim_part(f, _soft_part(foe))


## Бити в одну частину: загін без частин звужує фронт, щоб не зачепити сусідніх пік.
func aim_part(f, b) -> void:
	if b == null or b.n == 0:
		return
	f.tpart = b
	if f.blocks.size() > 1 or f.rigid() or f.md()["at"][f.blocks[0].id].has("wedge"):
		return
	var want: float = maxf(b.hw * 2.2, 17.0)
	if f.width(f.wide) > want * 1.15:
		if f.keep_wide == 0.0:
			f.keep_wide = f.wide
		f.set_wide(f.wide * want / f.width(f.wide))


## Повернути звичну ширину, коли удар по частині позаду.
func widen_back(f) -> void:
	f.tpart = null
	if f.keep_wide > 0.0:
		var w: float = f.keep_wide
		f.keep_wide = 0.0
		f.set_wide(w)


## Скільки ворожих рушниць дістає сюди: стрільці, що дивляться в цей бік.
func guns_on(side: int, p: Vector2) -> float:
	var sum := 0.0
	for o in war.forms:
		if o.side == side or not o.active() or not war.known(o):
			continue
		for b in o.blocks:
			if b.n > 0 and b.is_shooter() and b.ammo > 0:
				var v: Vector2 = p - b.c
				if v.length() < war.fire._range(b) + 10.0 and v.normalized().dot(b.face) > 0.35:
					sum += b.n
	return sum


## Куди відскочити з сутички на розгін. Ворог живий — від нього, розбитий — будь-куди, аби не вздовж чужих мушкетів:
## раніше після виграного крила напрям був випадковий, і переможців клали кулями.
func _way_out(f, foe) -> Vector2:
	var live: bool = foe != null and foe.active()
	var base: Vector2 = (f.c - foe.c).normalized() if live else war.plan._back(f.side)
	if base == Vector2.ZERO:
		base = -f.face
	var best := base
	var bs := INF
	for k in [0, 1, -1, 2, -2] if live else [0, 1, -1, 2, -2, 3, -3]:
		var d := base.rotated(k * PI / 5.0)
		var s: float = guns_on(f.side, f.c + d * 85.0) + guns_on(f.side, f.c + d * 42.0) + absf(k) * 12.0
		if s < bs:
			bs = s
			best = d
	return best


func _ai_cav(f) -> void:
	if f.engaged:
		# загрузли без розгону — вирватись і зібратись для нового удару
		if f.charge_t <= 0.0 and f.ai_state == "hit":
			var foe = f.target
			var busy: bool = foe != null and foe.active() and foe.is_cav()
			if not busy:
				f.ai_state = "back"
				var dirv := _way_out(f, foe)
				widen_back(f)
				_go(f, f.c + dirv * 85.0, -dirv)
		return
	if f.ai_state == "back":
		if f.c.distance_to(f.dest) < 12.0 or f.order != "move":
			f.ai_state = ""
			_halt(f, f.dest_face)
			f.ai_t = 3.0
		return
	if _run_down(f):
		return
	var best = null
	var bs := -INF
	var own := 0.0
	for o in war.forms:
		if o.side != f.side and o.active():
			var s := _cav_score(f, o)
			var hold := 0.0
			if f.target == o or f.prey == o:      # і доки їде в обхід, коли цілі в наказі ще нема
				hold = 18.0 if war.t - f.prey_t > 8.0 else 42.0      # щойно вибрав — не перескакує на сусіда
			hold += war.grand.lure(f, o)          # куди б'є все військо: зважає на вибір цілі, та не на те, чи варто взагалі бити
			if s + hold > bs:
				bs = s + hold
				own = hold
				best = o
	bs -= maxf(0.0, own - 12.0)      # звичка тримає вибір, та не робить із поганої цілі добру: інакше лізли в болото
	if f.prey != best:
		f.prey = best
		f.prey_t = war.t
	if best == null:
		return
	# піхоти вже нема — чекати нема на кого
	var alone := true
	for o in war.forms:
		if o.side == f.side and o.active() and not o.is_cav() and not o.is_guns():
			alone = false
	if alone:
		bs += 60.0
	# бій ще не почався — тримаємось на крилі
	if war.t < 12.0 or (f.stance == "hold" and bs < 45.0) or bs < 5.0:
		if f.order == "attack":
			_halt(f, (best.c - f.c).normalized())
		return
	# хінети: хто погнався за ними й розсипався, того рубають, обернувшись
	if f.blocks[0].dart and best.is_cav() and best.order == "attack" and best.target == f and best.cohesion() < 0.5:
		f.evading = false
		_hit(f, best, true)
		return
	var tease: bool = f.blocks[0].dart and (f.blocks[0].ammo <= 0 or best.engaged or best.core_role() == "")      # без дротиків чи по зайнятих — як звичайна легка кіннота
	if f.blocks[0].carbine and not tease and not best.is_guns() and best.cohesion() > 0.4:
		if f.blocks[0].ammo > 0:
			_ride_and_fire(f, best)
		elif f.c.distance_to(best.c) < best.body + 90.0:
			_go(f, f.c + (f.c - best.c).normalized() * 60.0, (best.c - f.c).normalized(), true)
		elif f.order != "idle":
			_halt(f, (best.c - f.c).normalized())
		return
	var stiff: bool = light(f) and not best.engaged and best.cohesion() > 0.4 and (best.is_cav() and not light(best) or best.core_role() == "pike")
	if not stiff and (best.is_cav() or best.is_guns() or best.mode in ["front", "salvo"] or best.cohesion() < 0.4):
		f.ai_state = "hit"
		_strike_part(f, best)
		return
	# пістолями по глибоких піках (тонкий стрій краще змести ударом): стати на постріл і крутити караколь; підійшли впритул — відскочити
	if f.blocks[0].pistol and f.has_mode("caracole") and f.blocks[0].ammo > 0 and best.cohesion() > 0.4 and best.morale > best.morale0 * 0.3 \
			and best.role() == "pike" and best.blocks[0].depth() > 9.0:
		_ride_and_fire(f, best)
		return
	# зайти збоку: точка на фланзі, звідти удар
	var rt: Vector2 = best.right()
	var sd := 1.0 if (f.c - best.c).dot(rt) >= 0.0 else -1.0
	var pt: Vector2 = best.c + rt * sd * (best.body + 60.0) - best.face * 12.0
	if f.c.distance_to(pt) < 28.0 or (f.ai_state == "hit" and f.target == best) or absf((f.c - best.c).normalized().dot(best.face)) < 0.45:
		f.ai_state = "hit"
		_strike_part(f, best)
	else:
		f.ai_state = "round"
		_go(f, pt, (best.c - pt).normalized())

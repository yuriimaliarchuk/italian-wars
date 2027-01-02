class_name War
extends WarState
## Бій: крок симуляції (20 разів на секунду), рух формацій, накази гравця, кінець і підсумок.


const SYSTEMS := ["combat", "fire", "battery", "ai", "react", "skirmish", "crowd", "parts", "command", "phase", "auto", "doctrine", "crew", "land", "plan", "grand", "merge", "route", "mood", "steady", "afoot", "evolve", "serry", "soil", "late", "fort"]

func _init() -> void:
	combat = WarCombat.new(self)
	fire = WarFire.new(self)
	battery = WarBattery.new(self)
	ai = WarAi.new(self)
	react = WarReact.new(self)
	skirmish = WarSkirmish.new(self)
	riders = WarRiders.new(self)
	crowd = WarCrowd.new(self)
	parts = WarParts.new(self)
	command = WarCommand.new(self)
	phase = WarPhase.new(self)
	auto = WarAuto.new(self)
	doctrine = WarDoctrine.new(self)
	crew = WarCrew.new(self)
	land = WarLand.new(self)
	plan = WarPlan.new(self)
	grand = WarGrand.new(self)
	merge = WarMerge.new(self)
	route = WarRoute.new(self)
	mood = WarMood.new(self)
	steady = WarSteady.new(self)
	afoot = WarAfoot.new(self)
	evolve = WarEvolve.new(self)
	serry = WarSerry.new(self)
	soil = WarSoil.new(self)
	late = WarLate.new(self)
	fort = WarFort.new(self)


func tick() -> void:
	head()
	think()
	tail()


# Тик у три заходи (pump.gd). head і tail міняють бій: картинка тоді чекає. think лише читає його, а рахує на своїх копіях:
# це найдовша частина, і картинка в цей час малює далі.
var _late := false              # бій уже скінчено: лише люди доходять

func head() -> void:
	_late = done
	if done:
		crowd.men_head()
		return
	t += TICK
	ticks += 1
	late.step()
	combat._find_contacts()
	for f in forms:
		if f.active():
			f.charge_t = maxf(0.0, f.charge_t - TICK)
			f.face_t = maxf(0.0, f.face_t - TICK)
			f.auto_rest = maxf(0.0, f.auto_rest - TICK)
			f.breaking = false
			evolve.step(f, TICK)
			serry.step(f, TICK)
			f.break_t = 2.5 if f.engaged and _held(f) else maxf(0.0, f.break_t - TICK)
			if f.stale and not f.engaged and not (f.order == "move" and f.break_t > 0.0):      # спершу відірватись, тоді шикуватись
				f.stale = false
				f.set_mode(f.mode)
			if f.target != null and not f.target.active():
				f.target = null
				if f.order == "attack":
					f.order = "idle"
					f.dest = f.c
					f.dest_face = f.face
					if not f.resume.is_empty() and not ai_sides[f.side]:
						var to: Array = f.resume
						var next = _in_way(f, to[0])
						if next != null:      # той утік, та за ним стоять інші: навиліт крізь них не поскачеш
							order_attack(f, next, true)
							f.resume = to
							f.run = false
						else:
							order_move(f, to[0], to[1], to[2])
			if f.tpart != null:
				if f.tpart.n == 0 or not f.tpart.f.active() or f.order != "attack":
					f.tpart = null
				elif f.tpart.f != f.target:
					f.target = f.tpart.f        # частину відокремили чи вернули — йдемо за нею
			if ai_sides[f.side] and not f.evading:
				_decide(f)
	doctrine._react_all(TICK)
	for f in forms:
		if f.active():
			_move(f, TICK)
	_friends_apart()
	combat._fight(TICK)
	combat._ease_apart()
	_steady_press()
	mood._mood(TICK)
	steady._steady_step(TICK)
	afoot._afoot_step(TICK)
	for f in forms:
		if f.active():
			for b in f.blocks:
				if b.is_shooter() or b.pistol:
					fire._shoot(b, TICK)
			combat._morale(f, TICK)
	fire._fire_queue()
	fire._blast()
	phase._phase(TICK)
	combat._shock_step(TICK)
	merge._merging()
	crew._staff_step(TICK)
	riders.step(TICK)
	fort.step()
	crowd.men_head()


func think() -> void:
	crowd.men_think()


func tail() -> void:
	crowd.men_tail()
	if _late:
		return
	_hunt(TICK)
	_departing()
	_smoke_step(TICK)
	plan._field(TICK)
	_check_end()
	if tape != null:
		tape.check(self)


# ---------- Рух ----------

func _turn(f, want: Vector2, dt: float) -> float:
	var ang: float = f.face.angle_to(want)
	if f.is_guns():
		f.face = f.face.rotated(clampf(ang, -0.12 * dt, 0.12 * dt)).normalized()      # цілу батарею котять руками
		return 0.0
	# великий поворот — не дугою: усі повертаються на місці й змикаються. Впритул до ворога так не можна.
	# широка тонка лінія на місці не перешиковується: заходить плечем, а назад — усі кругом
	var thin := _thin(f)
	if absf(ang) > 0.85 and f.face_t <= 0.0:
		f.calm = not f.engaged and evolve.eta(f) >= CALM
	if thin and absf(ang) >= 1.9 and f.face_t <= 0.0 and not f.engaged and not _foe_close(f):
		f.face_t = 1.5
		f.reface(-f.face)
		return 0.0
	if not thin and absf(ang) > 0.85 and f.face_t <= 0.0 and not f.engaged and (not _foe_close(f) or _riding_off(f)):
		f.face_t = 3.0 / f.drill(1.2) / serry.turn(f)
		f.reface(want)
		return 0.0
	var rate := _turn_rate(f)
	# дрібне розходження не варте руху: інакше загін ходить туди-сюди за кожним кроком ворога
	var want_v := 0.0 if absf(ang) < 0.03 else clampf(ang * 3.0, -rate, rate)
	f.omega = move_toward(f.omega, want_v, maxf(rate * 5.0, 0.4) * dt)
	f.face = f.face.rotated(clampf(f.omega * dt, -absf(ang), absf(ang))).normalized()
	return absf(ang)


## Між нами й ворогом уже б'ються (чи стоять і стріляють) свої: не лізти їм у спини, а заходити поруч, з вільнішого боку.
func _beside(f, goal: Vector2) -> Vector2:
	var u: Vector2 = goal - f.c
	var l := u.length()
	# хто вже заходить поруч, той тримається цього трохи далі: інакше на самій межі обхід стрибає з боку на бік
	if l < 1.0:
		f.lane_of = null
		return Vector2.INF
	var far: bool = l > (150.0 if f.lane_of == null else 180.0)      # ціль далеко — зважаємо лише на тих, хто вже перед носом
	u /= l
	var r := Vector2(-u.y, u.x)
	if f.lane_of == null:
		f.sidle = false
	for g in forms:
		var same: bool = g == f.lane_of       # уже заходимо поруч із ним: на мить перестав битись чи трохи збоку — ще не привід вертати
		if g == f or g.side != f.side or not g.active() or not (g.engaged or g.in_place and g.order == "attack") and not (same and t - g.eng_last < 4.0) or g.parent == f or f.parent == g:
			continue
		var d: Vector2 = g.c - f.c
		var al := d.dot(u)
		var lat := d.dot(r)
		var need: float = g.half + f.half
		if al < (-0.4 * need if same else 0.0) or al > l + (20.0 if same else 4.0) or absf(lat) > need * (1.15 if same else 0.8) or far and al > need + (35.0 if same else 15.0):
			continue
		if f.lane_of != g:
			f.lane_of = g
			f.lane_s = -signf(lat) if absf(lat) > 3.0 else (1.0 if f.id % 2 == 0 else -1.0)
			# з того боку вже хтось свій — отже з іншого
			var p: Vector2 = g.c + r * f.lane_s * (need + 3.0)
			if forms.any(func(o): return o != f and o != g and o.side == f.side and o.active() and o.c.distance_to(p) < o.half + f.half * 0.7):
				f.lane_s = -f.lane_s
			# обхід веде за край поля — тоді з іншого боку
			var way: Vector2 = g.c + r * f.lane_s * (need + 3.0)
			if inside(f, way).distance_to(way) > 1.0:
				f.lane_s = -f.lane_s
		# рукави зчепленої терції стирчать далі за її піки: обходять справжній край, а не пів ширини
		var edge := 0.0
		for b in g.blocks:
			if b.n > 0:
				edge = maxf(edge, (b.c - g.c).dot(r) * f.lane_s + b.hw * absf(b.face.dot(u)) + b.hd * absf(b.face.cross(u)))
		var wide: float = maxf(need, edge + f.half) + 3.0
		var out: Vector2 = g.c + r * f.lane_s * wide
		# уже впритул за спинами — спершу вбік, а тоді вперед: навскоси знов упираєшся в тих самих
		f.sidle = al > 0.0 and al < need * (1.2 if f.sidle else 1.0) and -lat * f.lane_s < wide * (0.95 if f.sidle else 0.7)
		if f.sidle:
			return out - u * al
		return out + u * need * 0.6      # і не спинятись поруч, а йти повз
	f.lane_of = null
	return Vector2.INF


func _thin(f) -> bool:
	return f.blocks.size() == 1 and not f.is_cav() and not f.is_guns() and f.blocks[0].hw > f.blocks[0].hd * 2.5


func _turn_rate(f) -> float:
	var r: float = serry.turn(f) * float(B["TURN"]) * (2.6 if f.is_cav() else 1.0) * (0.5 if f.engaged else 1.0) * (clampf(30.0 / f.body, 0.6, 1.2))
	# крайній у шерензі має встигнути пішки: що ширший стрій, то повільніше заходить
	return r if f.is_cav() else minf(r, crowd.base_speed(f) * f.drill(0.6) / f.half)


## Кінноті далеко назад: коні розвертаються й скачуть геть, а не задкують перед списами.
func _riding_off(f) -> bool:
	return f.is_cav() and f.order == "move" and not f.engaged and (f.dest - f.c).dot(f.dest_face if f.dest_face != Vector2.ZERO else f.face) < 0.0


## Як іти до місця: тримати один фронт усю дорогу чи розвернути стрій за ходом. Вирішуємо раз на наказ,
## щоб загін не перешиковувався двічі — спершу за напрямком руху, а тоді знову біля місця.
func _keep_front(f, dir: Vector2, l: float) -> Vector2:
	if f.order != "move" or f.evading:
		return Vector2.ZERO
	if l > 25.0 and _riding_off(f):
		f.leg = Vector2.INF           # доїдуть — тоді й стануть фронтом до ворога
		return Vector2.ZERO
	var near: float = clampf(f.body * 2.5, 75.0, 100.0)
	if f.leg == Vector2.INF or f.leg.distance_to(f.dest) > 8.0:
		f.leg = f.dest
		f.leg_face = Vector2.ZERO
		if f.dest_face != Vector2.ZERO:
			if l < near or absf(dir.angle_to(f.dest_face)) < 0.6:
				f.leg_face = f.dest_face
		elif l < 25.0:
			f.leg_face = f.face
	elif f.leg_face == Vector2.ZERO and f.dest_face != Vector2.ZERO and l < maxf(18.0, f.body * 0.8):
		f.leg_face = f.dest_face      # далека дорога скінчилась: стаємо фронтом, доходячи останні метри
	return f.leg_face


## Найближче місце, де загін може стояти: поле має край, а з одного боку буває море.
func inside(f, p: Vector2) -> Vector2:
	if f.leaving:
		return p
	return p.clamp(Vector2(maxf(-HALF + 15, route.sea_x() + 8.0 + f.body * 0.5), -HALF + 15), Vector2(HALF - 15, HALF - 15))


func _move(f, dt: float) -> void:
	var grip: Vector2 = _grip(f) if f.pull else Vector2.ZERO
	if f.pull and (not f.order in ["move", "attack"] or grip == Vector2.ZERO or f.order == "move" and not f.engaged and f.c.distance_to(f.dest) < 25.0 or f.order == "attack" and (f.target == null or _touches(f, f.target))):
		f.pull = false
	if f.order != "move":
		f.leg = Vector2.INF
	if f.order == "give":
		_give(f, dt)
	var goal: Vector2 = f.c
	var stop := 0.6
	var look := Vector2.ZERO
	match f.order:
		"move":
			f.dest = inside(f, f.dest)       # наказ за край не виконати: стояли б на межі й тупцювали
			goal = f.dest
		"attack":
			if f.target != null:
				goal = _where(f, f.target) if f.tpart == null else f.tpart.c
				var want: Vector2 = goal
				look = (goal - f.c).normalized()
				if f.close_in and f.blocks.size() > 1:
					# на ціль рівняється основа (піки), а не середина формації
					var co = f.core()
					goal -= f.right() * co.off.x + f.face * co.off.y
				if not f.close_in and f.has_shot() and not f.is_cav():
					# стрільці стають, щойно дістають; поки ворог у зоні — ні кроку
					stop = _fire_stop(f, (goal - f.c).length())
					if f.in_place:
						# стоять, як поставлено; довертаються, лише коли ціль вийшла із сектора
						var off := absf(f.face.angle_to(want - f.c))
						f.turning = off > (0.12 if f.turning else 0.75)
						if not f.turning:
							look = f.face
				if f.caracoles() and not f.close_in:
					var q = f.tpart if f.tpart != null else f.target.blocks[0]
					var u: Vector2 = (f.c - q.c).normalized()
					stop = float(B["STOP_" + fire.arm(f.blocks[0])]) + f.blocks[0].hd + q.hw * absf(u.cross(q.face)) + q.hd * absf(u.dot(q.face))
					var way: Array = riders.lead(f, goal, stop)
					goal = way[0]
					stop = way[1]
					if way[2] != Vector2.ZERO: look = way[2]
				# і хто йде лише на постріл, теж обходить своїх, що б'ються попереду: інакше впирається їм у спини назавжди
				var to_shoot: bool = not f.close_in and f.has_shot() and not f.is_cav() and not f.in_place
				if (f.close_in or to_shoot) and f.tpart == null and not f.engaged and not f.evading:
					var by := _beside(f, goal)
					if by != Vector2.INF:
						goal = by
						if to_shoot:
							stop = 0.6
						look = (goal - f.c).normalized()
				if _locked(f) and not (f.is_cav() and f.tpart != null and not f.on_part and f.moved > 0.5):
					stop = INF
				if f.is_cav() and f.tpart != null and not f.on_part and f.close_in:
					goal = _lane(f)
	_gallop(f)
	var charge: bool = f.is_cav() and f.charge_t > 0.0 and f.engaged
	if charge:
		# удар не спиняється на першому ряду: лава врізається й грузне
		goal = f.c + f.face * 40.0
		stop = 0.0
	if f.is_guns():
		if f.order == "attack":
			goal = f.c            # стріляють, звідки стоять
			look = Vector2.ZERO
		if battery._packing(f, battery._hauls(f), dt):
			goal = f.c
	var d: Vector2 = goal - f.c
	var l := d.length()
	if not f.route.is_empty() and (f.engaged or not f.order in ["move", "attack"]):
		f.route = []
	if (l > maxf(stop, 40.0) or fort.on and l > stop and fort.between(f.c, goal)) and f.order in ["move", "attack"] and not charge and not f.engaged and not f.evading:
		# обхід перешкод: ідемо до найближчого повороту, а спиняємось і гальмуємо лише біля цілі
		d = route.route_step(f, goal) - f.c
	if f.pull:
		d = d.normalized() * (12.0 if f.break_t > 0.0 else 40.0) + grip * 60.0      # спершу геть від того, хто тримає, а тоді вже до нової цілі
	var walking: bool = charge or (f.order in ["move", "attack"] and l > stop and not f.balk)
	var spd := 0.0
	if walking:
		var dir := d.normalized()
		# недалеко назад чи вбік — не розвертаючи всієї формації: кожен повертається за ходом сам
		var front := _keep_front(f, dir, l)
		if f.sidle and f.lane_of != null and f.order == "attack" and not f.is_cav():
			front = f.face          # кілька десятків кроків убік — приставним кроком, а не розвертаючи весь квадрат туди й назад
		# хто відбігає, той просто повертається спиною: загін не описує дуги
		# зчеплені боєм не розвертаються й не біжать: задкують, тримаючи ворога на вістрі
		f.breaking = (f.order == "move" or f.pull) and f.break_t > 0.0 and not charge and not f.evading
		# центри майже збіглися: напрям «на ворога» стрибає щотика — коні тримають, куди скакали
		var on_top: bool = f.is_cav() and f.order == "attack" and l < maxf(f.half * 0.45, 7.0)
		var ang := 0.0 if f.evading or f.breaking and not f.is_cav() or on_top else _turn(f, front if front != Vector2.ZERO else dir, dt)
		f.wheel = 0.0
		f.swing = Vector2.ZERO
		if front == Vector2.ZERO and ang > 0.1 and ang < (1.9 if _thin(f) else 0.85) and not f.is_cav() and not f.is_guns() and not f.engaged and not f.evading and not f.breaking and l > f.half * 3.0:
			f.wheel = _turn_rate(f)
		spd = crowd.base_speed(f) * float(f.md()["speed"]) * (lerpf(0.85, 1.0, clampf(f.face.dot(dir), 0.0, 1.0)) if front != Vector2.ZERO else clampf(cos(ang), 0.12, 1.0))
		if f.breaking and (f.engaged or not f.nimble()):      # кінь чи стрілець, що вже вирвався, летить щодуху
			spd *= float(B["BREAK_SPEED"]) * (1.7 if f.nimble() else 1.0)
			f.unnerve(float(B["BREAK_FEAR"]) * dt, "leaving")
			for b in f.blocks:
				if b.contact:
					b.shake = minf(0.7, b.shake + float(B["BREAK_SHAKE"]) / f.drill(1.2) * dt)
		if f.is_cav() and f.order == "attack" and f.close_in and not f.run and not f.engaged:
			spd *= 0.8           # підходять риссю, бережуть коней для галопу
		if f.gather_t > 0.0 and not f.engaged and not f.evading and not _riding_off(f):
			spd *= 0.12 if f.order == "attack" else 0.4        # спершу зібратись
		spd *= serry.pace(f)
		if f.rd_slow and f.order == "attack" and not f.close_in:
			spd *= 0.3
		if (f.run or _riding_off(f) and _foe_close(f)) and f.fatigue < 85.0 and not (f.breaking and (f.engaged or not f.nimble())) and serry.share(f) < 0.6:
			spd *= (FLY if f.flies() else float(B["GALLOP_RUN"] if f.gallop else B["RUN"]))
			f.fatigue = minf(100.0, f.fatigue + dt * (1.0 if f.flies() else 1.6) * f.tire_k)      # без лат кінь довше не втомлюється
			# бігом щільного ряду не втримаєш
			for b in f.blocks:
				if b.role == "pike":
					b.shake += float(B["RUN_SHAKE"]) / f.drill(1.2) * (1.0 - b.shake) * dt
		else:
			f.fatigue = minf(100.0, f.fatigue + dt * 0.25 * f.tire_k)
		# не тікати від власних бійців: розладнаний стрій іде повільніше
		if not f.is_cav() and not f.engaged:
			spd *= 0.55 + 0.45 * f.cohesion()
			spd *= clampf(1.6 - f.lag() * 0.12, 0.15 if _foe_close(f) else 0.5, 1.0)     # чекаємо, поки частини стануть на місця
			if (evolve.busy(f) or f.wheeling()) and not f.evading:
				spd *= 0.35
		if charge:
			spd *= f.charge_t / float(B["CHARGE_TIME"]) * 0.75
		if in_forest(f.c):
			spd *= 0.6
			for b in f.blocks:
				if b.role == "pike" and not b.allround:
					b.shake += 0.03 * (1.0 - b.shake) * dt      # між деревами щільного ряду не втримати
		var ro := rough(f.c)
		if ro > 0.0:
			spd *= 1.0 - (0.5 if f.is_cav() else 0.38) * ro
			if f.is_cav() and ro > 0.5:
				f.moved = minf(f.moved, 1.0)        # ні в яру, ні між хатами не розженешся
			for b in f.blocks:
				if b.role == "pike":
					b.shake += 0.05 * ro * (1.0 - b.shake) * dt
		soil.wade(f, dt)
		if f.is_cav() and soil.marsh(f.c) > 0.3:
			f.moved = minf(f.moved, 0.8)            # з болота не вдариш
		if not works.is_empty() and over_work(f.c, f.blocks[0].hd + 2.0):
			spd *= 0.45
		f.fatigue = minf(100.0, f.fatigue + dt * (0.2 * rain + 0.25 * soil.mud(f.c)))
		for b in f.blocks:
			if b.in_ditch:
				spd *= float(B["DITCH_SPEED"])
				if f.is_cav():
					f.moved = 0.0
				break
		var up := height(f.c + dir * 6.0) - height(f.c)
		spd *= clampf(1.0 - up * 0.14, 0.55, 1.15)
		f.fatigue = minf(100.0, f.fatigue + maxf(0.0, up) * 0.35 * dt * (1.6 if f.run else 1.0))      # угору — захекались
		# рушає й спиняється не вмить
		if not charge and not f.evading:
			spd = minf(spd, maxf(0.7, sqrt(2.0 * 3.0 * maxf(0.0, l - stop))))
			f.pace = move_toward(f.pace, spd, ((9.0 if f.gallop else 5.0) if f.is_cav() else 3.2) * dt)
			spd = f.pace
		else:
			f.pace = spd
		if f.wheel > 0.0:
			# захід плечем: край на місці, другий іде широко, середина — по дузі
			dir = f.face
			spd = minf(spd, f.wheel * f.half)
			f.pace = minf(f.pace, spd + 0.4)
		f.c += dir * minf(l, spd * dt)
		f.way = dir
		if f.is_cav() and f.engaged:
			_sink(f, dir)
		f.moved = minf(3.0, f.moved + dt)
	else:
		# «стій» — це ще крок-два за ходом: центр гальмує разом із людьми, і нікому не треба задкувати на місце
		if f.pace > 0.2 and not f.engaged and not f.evading and not f.is_guns() and f.order != "give" and not (f.order == "move" and l < 1.0):
			f.pace = move_toward(f.pace, 0.0, (8.0 if f.is_cav() else 4.0) * dt)
			f.c += f.way * f.pace * dt
			if f.order != "move":
				f.dest = f.c
		else:
			f.pace = 0.0
		f.moved = maxf(0.0, f.moved - dt * 2.0)
		if f.order == "move" and not battery._hauls(f) and not f.balk:
			f.order = "idle"
			if f.is_gen or not f.is_cav():
				f.stir_t = t          # доїхав — теж «став»: сторож у _decide має це знати
			if not f.path.is_empty():
				var nx: Array = f.path.pop_front()
				order_move(f, nx[0], nx[1], nx[2])
		if look == Vector2.ZERO:
			look = f.dest_face
		if f.engaged and not f.is_cav():
			look = _facing_foe(f)
		if f.swing != Vector2.ZERO:
			look = f.swing
			if f.engaged or absf(f.face.angle_to(f.swing)) < 0.05:
				f.swing = Vector2.ZERO
		if look != Vector2.ZERO and not (f.engaged and f.order == "hold"):
			_turn(f, look, dt)
	if f.is_cav() and f.engaged and not charge and f.order != "move":
		f.c = f.c.lerp(f.blocks[0].mean, 0.06)
	f.c = inside(f, f.c)
	# частини йдуть на свої місця у формації: перешикування займає справжній час
	var rt: Vector2 = f.right()
	var bs: float = (crowd.base_speed(f) * 1.7 + 1.0) * f.drill(1.0)      # вишколені перешиковуються швидше
	# вершники не відстають від центру загону: легкі ніколи, важкі — коли галоп затягнувся (був центр за 100 м попереду своїх людей)
	if f.is_cav() and (f.blocks[0].heft < 0.9 or f.blocks[0].c.distance_to(f.c) > 30.0):
		bs = maxf(bs, f.pace * 1.15)
	if not f.is_cav():
		bs = minf(bs, maxf(5.0 * f.drill(0.7), f.pace * 1.3 + 1.0))                 # і бігом людина не швидша за себе
	for b in f.blocks:
		var g: Vector2 = f.c + rt * (b.off.x + b.tuck) + f.face * (b.off.y + b.tuck_y)
		var look2: Vector2 = f.face
		if b.react != "":
			var rg := react.react_goal(b)
			if rg.is_empty():
				react._calm(b)
			else:
				g = rg[0]
				look2 = rg[1]
		else:
			b.flank = 0.0
			if f.engaged and not walking and not f.breaking and f.blocks.size() > 1 and b.is_shooter() and b.ammo > 0 and not b.contact and f.fire:
				look2 = _wheel(b)
			# ряд стрільців розвертається до цілі: у формації трохи, окремий загін — повністю
			if b.aim != Vector2.ZERO:
				if walking or t - b.last_fire > 14.0 and t - b.target_t > 1.5:
					b.aim = Vector2.ZERO
				elif f.blocks.size() == 1 and (b.pistol or ai_sides[f.side]):
					# окремий загін тримає шеренгу, доки ціль у секторі; людина цілиться сама (block)
					look2 = b.face
					if absf(b.face.angle_to(b.aim)) > 0.6:
						# наказано бити одного, а цілиться в іншого — не крутитись між ними: лице лишається до того, кого наказано
						var torn: bool = f.order == "attack" and f.target != null and b.target != null and b.target.f != f.target
						if f.face_t <= 0.0 and not f.engaged and not torn:
							f.face_t = 3.0
							f.dest_face = b.aim
							if _thin(f) and absf(b.face.angle_to(b.aim)) < 1.9:
								f.swing = b.aim
							else:
								f.reface(b.aim)
						look2 = f.face
		if b.react != "" and b.react != "post":
			b.aim = Vector2.ZERO
		var ba: float = b.face.angle_to(look2)
		var turn_v := 2.2
		if not f.is_cav() and not f.is_guns() and not f.engaged and b.react == "" and b.n > 12 and f.blocks[0].placed:
			turn_v = maxf(minf(2.2, WHEEL * f.drill(0.6) / Vector2(b.hw, b.hd).length()), _turn_rate(f) * 1.2)      # крайній іде пішки
		b.face = b.face.rotated(clampf(ba, -turn_v * dt, turn_v * dt)).normalized()
		b.spin = lerpf(b.spin, minf(absf(ba) / dt, 1.0) if not f.engaged else 0.0, 0.2)
		_scatter(b, g, dt)
		var c0: Vector2 = b.c
		# рукав уже рубається: посувається разом із сутичкою, а не бігає за нею
		b.c = _toward(f, b, g, (minf(bs, 1.4) if b.contact and b.react == "melee" else bs) * dt)
		b.drift = (b.c - c0) / dt
		b.in_ditch = over_ditch(b.c, b.hd * 0.5) if not ditch.is_empty() else false
		var rg2 := 0.25
		if f.is_cav():
			# зімкнена лава тримається коліно до коліна; що гірша дисципліна, то дужче рветься
			rg2 = lerpf(4.6, 1.4, clampf(f.disc + f.staff_disc, 0.0, 1.0)) * clampf(f.moved / 2.5, 0.0, 1.0) if f.run else 1.0
		elif f.run and f.moved > 0.3:
			rg2 = 1.3
		# у сутичці рівних рядів не буває: лава розсипається, мечники й стрільці стоять врозбрід
		if f.engaged:
			rg2 = maxf(rg2, 3.0 if f.is_cav() else (0.8 if b.contact else 0.25))
		b.rag = move_toward(b.rag, rg2 if b.role != "pike" else rg2 * 0.6, dt * 2.5)
		if b.role == "pike":
			var want := 0.0
			if b.contact:
				want = 1.0
			elif f.md()["at"][b.id].get("allround", false):
				want = 1.0 if _foe_close(f) or react._cav_close(f) != null else 0.75
			elif f.order != "move" and _foe_close(f):
				want = 1.0
			if b.ev_left > 0 and not b.contact:
				# перешиковуються з піками вгору, а тоді опускають усі разом; ворог упритул — наставляють, хто де є
				want = 1.0 if evolve.eta(f) < evolve.SCARE else 0.0
			b.lowered = move_toward(b.lowered, want, dt * 0.9)
			# проти кінноти — тильник у землю; з місця не зійдеш
			var still: bool = not walking and f.moved < 0.4
			b.brace = move_toward(b.brace, b.serr if still and b.ev_left == 0 and not _foot_near(b) and react._cav_close(f) != null else 0.0, dt * 1.4)
			b.carry = move_toward(b.carry, 1.0 if want == 0.0 and f.moved > 1.0 and not f.engaged else 0.0, dt * 0.8)


const WHEEL := 3.4         # м/с: з якою швидкістю йде крайній, коли частина довертається плечем
const CALM := 14.0         # стільки секунд до ворога — і рукави переходять строєм, а не бігом поодинці


## Крок частини до свого місця. Рукав, якому треба на інший бік пік, іде довкола них по дузі й заходить за нею обличчям.
func _toward(f, b, g: Vector2, s: float) -> Vector2:
	var v: Vector2 = g - b.c
	if v.length() <= s:
		return g
	var co = f.core()
	if co != null and co != b and not b.loose and b.react == "" and not f.engaged:
		var a: Vector2 = b.c - co.c
		var z: Vector2 = g - co.c
		var turn: float = a.angle_to(z)
		var r := minf(a.length(), z.length())
		if r > 6.0 and absf(turn) > 0.3:
			var out := maxf(a.length(), Vector2(co.hw, co.hd).length() + minf(b.hd, b.hw) + 1.0)      # по дузі повз ріг квадрата
			var da := clampf(turn, -s / out, s / out)
			b.face = b.face.rotated(da).normalized()
			return co.c + a.normalized().rotated(da) * move_toward(a.length(), out, s * 0.5)
	return b.c + v.normalized() * s


## Стрільці й мечники, яким змінилось місце у строю перед самим ворогом, не їдуть туди квадратом: кожен біжить сам, оббігаючи піки.
## Центр частини (b.c) тим часом переходить, як і раніше: за ним рахуються вогонь і сутички.
func _scatter(b, g: Vector2, dt: float) -> void:
	b.go_v = (g - b.go) / dt if g.distance_to(b.go) < 0.5 else Vector2.ZERO
	b.go = g
	var can: bool = b.role in ["shot", "musket", "sword", "halberd"] and b.react != "melee" and b.staff == "" and not b.f.breaking and b.f.order != "give"
	var far: float = g.distance_to(b.c)
	if b.loose:
		b.loose_t += dt
		if not can or far < 0.3 and (b.dev < 0.35 or b.loose_t > 14.0):
			b.loose = false
	elif can and far > 3.5 and (b.f.engaged or b.near or b.f.evading or evolve.eta(b.f) < CALM):
		b.loose = true
		b.loose_t = 0.0
		b.ev_left = 0
		var w: Vector2 = (g - b.c).normalized()
		b.loose_dir = Vector2(w.dot(Vector2(-b.face.y, b.face.x)), w.dot(b.face))
	if b.loose:
		b.j_walls.clear()
		for x in b.f.blocks:
			if x.role == "pike" and x.n > 0:
				b.j_walls.append_array([x.c.x, x.c.y, x.face.x, x.face.y, x.hw, x.hd])


## Чий стрій стоїть просто на дорозі до to, вже під самим носом.
func _in_way(f, to: Vector2):
	var dir: Vector2 = (to - f.c).normalized()
	for o in forms:
		if o.side == f.side or not o.active():
			continue
		for b in o.blocks:
			if b.n > 0 and ai._gap(b, f.c) < 14.0 and (b.c - f.c).dot(dir) > 0.0:
				return o
	return null


## Чардж: з GALLOP метрів до ворога кіннота сама переходить у галоп і опускає списи.
func _gallop(f) -> void:
	if not f.is_cav():
		return
	var go: bool = f.order == "attack" and f.close_in and f.target != null and not f.engaged
	if not go:
		if f.gallop and not (f.engaged and f.charge_t > 0.0):
			f.gallop = false
			if f.order == "attack":
				f.run = f.hurry
		return
	if f.gallop:
		return
	var near := INF
	for b in f.target.blocks:
		if b.n > 0:
			near = minf(near, ai._gap(b, f.c))
	# розсипані спершу змикаються риссю, а тоді вже в галоп
	if near > 60.0 and steady.formed(f) < 0.55:
		return
	if near < float(B["GALLOP"]) + f.staff_gallop and f.fatigue < 85.0 and f.face.dot((f.target.c - f.c).normalized()) > 0.7:
		f.gallop = true
		f.run = true
		events.append({"k": "charge", "p": f.c, "side": f.side})
		tell(f, "%s: у чардж!" % f.name)


## Кіннота вгрузає в стрій, а не проїжджає крізь нього: далі ніж на SINK метрів углиб (чи до середини тонкої лінії) не зайде.
## Хто на марші наїхав на ворога, той уже б'ється з ним.
func _sink(f, dir: Vector2) -> void:
	for ct in contacts:
		var y = ct[1] if ct[0].f == f else (ct[0] if ct[1].f == f else null)
		if y == null or y.n == 0 or not y.f.active():
			continue
		if f.order == "attack" and f.tpart != null and y != f.tpart and y.f == f.tpart.f and not f.on_part:
			continue             # черкнули сусідів дорогою до замовленої частини
		var rt := Vector2(-y.face.y, y.face.x)
		var d: Vector2 = y.c - f.c
		var ext: float = y.hw * absf(rt.dot(dir)) + y.hd * absf(y.face.dot(dir))
		var across: float = y.hw * absf(rt.cross(dir)) + y.hd * absf(y.face.cross(dir))
		if absf(d.cross(dir)) > across + f.blocks[0].hw * 0.6 or d.dot(dir) < -ext:
			continue             # повз них або вже геть від них
		if f.pull or y.f in f.left and f.order == "move":
			continue             # відриваються за наказом гравця: з тим самим ворогом удруге не зчіплюються
		var stop: float = d.dot(dir) - maxf(0.0, ext - float(B["SINK"]))      # скільки ще можна проїхати
		if stop < 0.0:
			f.c += dir * maxf(stop, -minf(1.4, f.pace * TICK + 0.12))      # спиняє не слабше за хід, але й не жбурляє назад того, хто йшов кроком
		if stop < 1.0 or (y.c - f.blocks[0].mean).dot(dir) < maxf(0.0, ext - float(B["SINK"])):
			f.charge_t = 0.0      # удар видихся: далі рубанина
		if f.order == "move" and not f.evading and f.auto_rest <= 0.0 and not f.is_gen and d.normalized().dot(dir) > 0.35:
			# дорогу справді перекрили тілами: пробиваються, а тоді їдуть далі, куди послано
			var foe = y.f
			var way := [f.dest, f.dest_face, f.run]
			order_attack(f, foe, true)
			f.resume = way
			f.run = false
			f.turn_t = t
			tell(f, "%s: зчепились із ворогом на дорозі" % f.name)
			return


## На якій відстані від цілі ставати до стрільби (від центру до центру). Стали — тримаємось, доки ворог не вийде із зони.
func _fire_stop(f, d: float) -> float:
	var b = null
	for x in f.blocks:
		if x.role in ["shot", "musket"] and x.n > 0 and x.ammo > 0 and (b == null or x.c.distance_squared_to(f.target.c) < b.c.distance_squared_to(f.target.c)):
			b = x
	var tg = f.tpart if f.tpart != null else f.target.core()
	for x in f.target.blocks:
		if f.tpart == null and x.n > 0 and x.c.distance_squared_to(b.c) < tg.c.distance_squared_to(b.c):
			tg = x
	var k: float = 0.72 if f.md()["fire"] == "salvo" else f.want_range
	var gap := fire._edge(b, tg)
	var see: bool = fire._clear(b, tg)
	var rng := fire._stand_range(b)
	f.in_place = gap < rng * (0.97 if f.in_place else k) and (see or f.in_place and t - b.last_fire < 12.0) or gap < 30.0 and not (fort.on and not see)
	return INF if f.in_place else d - 1.0


## Чи б'ється ця частина з піхотою: тоді впирати піку в землю не можна.
func _foot_near(b) -> bool:
	for ct in contacts:
		if ct[0] == b and not ct[1].f.is_cav() or ct[1] == b and not ct[0].f.is_cav():
			return true
	return false


## Рукав біля сутички завертає плечем до ворога, щоб бити йому у бік, а не дивитись повз нього.
func _wheel(b) -> Vector2:
	var best = null
	var bd := fire._range(b)
	for o in forms:
		if o.side == b.f.side or not o.active() or b.c.distance_to(o.c) > bd + o.radius:
			continue
		for e in o.blocks:
			var d: float = b.c.distance_to(e.c)
			if e.n > 0 and d < bd:
				bd = d
				best = e
	if best == null:
		return b.f.face
	return b.f.face.rotated(clampf(b.f.face.angle_to(best.c - b.c), -0.9, 0.9))


## Куди дивитись зчепленому загону. Велика формація не крутиться: до ворога збоку повертаються самі бійці.
## Малий загін, якщо спереду нікого, поволі стає лицем до того, хто напав.
func _facing_foe(f) -> Vector2:
	if f.blocks.size() > 1 or f.men() > 150:
		return f.face
	var v := Vector2.ZERO
	for ct in contacts:
		var mine = ct[0] if ct[0].f == f else (ct[1] if ct[1].f == f else null)
		if mine == null or mine.react != "":
			continue
		if mine.front_contact:
			return f.face
		v += ((ct[1] if mine == ct[0] else ct[0]).c - f.c).normalized()
	return v.normalized() if v.length() > 0.2 else f.face


const FEW := 8             # стільки людей ще мають за частину строю
const STALE := 8.0         # с: стільки зчеплені стоять без жодної втрати, перш ніж рушити далі

## Чи пора спинитись: основа вже зчепилась. Якщо ворога торкнулись лише рукави, піки йдуть далі.
func _locked(f) -> bool:
	if not f.engaged or f.pull:
		return false
	# гармати не тримають строю: обслуга розкидана довкола, і хто торкнувся їх самим кутом, мусить іти далі, а не стояти й дивитись
	if f.target != null and f.order == "attack" and f.target.is_guns() and not f.is_cav() and contacts.all(func(ct): return ct[0].f != f and ct[1].f != f or ct[0].f.is_guns() or ct[1].f.is_guns()):
		f.close_in = true
		return false
	# зчепились, а ніхто не падає: торкнулись порожнім краєм строю чи жменькою, що лишилась від рукава. Не стояти, а йти далі
	if f.order == "attack" and f.close_in and combat.idle_for(f) > STALE:
		return false
	if not f.close_in or f.blocks.size() < 2:
		return true
	var r: String = f.core_role()
	if r == "":
		return true
	# кілька вцілілих із чужого рукава не спинять цілої баталії, доки основа їхнього загону стоїть за два кроки
	for ct in contacts:
		var b = ct[0] if ct[0].f == f else (ct[1] if ct[1].f == f else null)
		if b == null or b.role != r or b.react != "":
			continue
		var e = ct[1] if b == ct[0] else ct[0]
		if f.order != "attack" or not _stray(e, f):
			return true
	return false


## Звідки тримає ворог, від якого відриваються: напрям геть від нього, або нуль, коли вже далеко.
func _grip(f) -> Vector2:
	var near := 18.0 if f.is_cav() else 9.0
	var out := Vector2.ZERO
	for o in forms:
		if o.side == f.side or not o.active() or o == f.target:
			continue
		var gap := INF
		for e in o.blocks:
			if e.n > 0 and not _stray(e, f):
				gap = minf(gap, ai._gap(e, f.c) - f.body * 0.7)
		if gap < near:
			near = gap
			out = (f.c - o.c).normalized()
	return out


## Рештки частини, що відбилась від свого загону: такого великого, як f, вони не зупинять.
func _stray(e, f) -> bool:
	return e.n * 3 < e.f.men() and e.n < maxf(FEW, f.men() * 0.05)


## Чи є від кого відриватись. Десяток стрільців, що побігли слідом, загону не тримає: терція через них задкувала по 0,7 м/с аж до втечі.
func _held(f) -> bool:
	return contacts.any(func(ct): return ct[0].f == f and not _stray(ct[1], f) or ct[1].f == f and not _stray(ct[0], f))


## Куди йти, щоб дістати ворога. Піки полягли, лишився рукав збоку — йдуть до людей, а не до порожнього місця посередині.
func _where(f, foe) -> Vector2:
	var best: Vector2 = foe.c
	var bd := INF
	for b in foe.blocks:
		if b.n == 0:
			continue
		if b.c.distance_to(foe.c) < Vector2(b.hw, b.hd).length() + 4.0:
			return foe.c
		if b.c.distance_squared_to(f.c) < bd:
			bd = b.c.distance_squared_to(f.c)
			best = b.c
	return best


func _touches(f, foe) -> bool:
	return contacts.any(func(ct): return ct[0].f == f and ct[1].f == foe or ct[1].f == f and ct[0].f == foe)


## Кіннота, що б'є в певну частину, спершу стає навпроти неї, а тоді скаче прямо: так не чіпляє сусідніх пік.
func _lane(f) -> Vector2:
	var p = f.tpart
	var d: Vector2 = f.c - p.c
	var ax: Vector2 = p.face
	var rt := Vector2(-ax.y, ax.x)
	# вибрали, з якого боку заходити, — на межі двох шляхів не передумують щотика, бо кінь тоді крутиться на місці
	var firm := 1.3 if f.lane_part != p else (0.7 if f.lane_ax else 2.2)
	if f.lane_part != p:
		f.lane_in = false
	f.lane_part = p
	f.lane_ax = absf(d.dot(rt)) > absf(d.dot(ax)) * firm
	if f.lane_ax:
		ax = rt
	if d.dot(ax) < 0.0:
		ax = -ax
	var along := d.dot(ax)
	var off := absf(d.cross(ax))
	# став навпроти — їде на нього; і тут на самій межі не передумує: навпростець і довкола хат — це різні боки, і загін крутився дзиґою
	f.lane_in = off < (14.0 if f.lane_in else 5.0) or f.lane_in and not f.route.is_empty()          # і доки їде до нього в обхід лісу
	if f.lane_in or along < 22.0:
		return p.c
	return p.c + ax * maxf(12.0, along - off * 1.2 - 8.0)


func _foe_close(f) -> bool:
	for o in forms:
		if o.side != f.side and o.active():
			var r: float = o.body + f.body + (28.0 if o.is_cav() else 8.0)
			if f.c.distance_squared_to(o.c) < r * r:
				return true
	return false


## Свої не ходять крізь своїх (кіннота просочується легше).
## Зчеплену піхоту зносить одразу кілька сил: ворог, свої, власний крок. Поодинці кожна смикає, разом — тупцювання.
## Тому центр сутички котиться плавно: набирає хід за чверть секунди й не швидше кроку.
func _steady_press() -> void:
	for f in forms:
		if f.c_was != Vector2.INF and f.engaged and f.active() and not f.is_cav() and not f.is_guns() and f.charge_t <= 0.0 and not f.order in ["move", "give"] and not f.evading:
			var d: Vector2 = f.c - f.c_was
			if d.length() < 1.0:
				f.c_v = f.c_v.lerp(d, 0.14).limit_length(0.06)
				f.c = f.c_was + f.c_v
		else:
			f.c_v = Vector2.ZERO
		f.c_was = f.c


func _friends_apart() -> void:
	for i in forms.size():
		var a = forms[i]
		if not a.active():
			continue
		for j in range(i + 1, forms.size()):
			var b = forms[j]
			if b.side != a.side or not b.active():
				continue
			var r: float = a.radius + b.radius
			if a.c.distance_squared_to(b.c) > r * r:
				continue
			# хто йде — проходить крізь своїх, хто стоїть — не заважає (як у Total War)
			var ma: bool = a.order in ["move", "attack"] and a.moved > 0.0 and not a.engaged
			var mb: bool = b.order in ["move", "attack"] and b.moved > 0.0 and not b.engaged
			# а двоє, що б'ють того самого ворога, стають поруч, а не один в одному
			if ma != mb and not (a.order == "attack" and b.order == "attack"):
				continue
			# двоє йдуть назустріч: кожен бере праворуч і минає, а не впираються лобами навіки
			var va: Vector2 = (a.dest - a.c).normalized() if a.order == "move" else Vector2.ZERO
			var vb: Vector2 = (b.dest - b.c).normalized() if b.order == "move" else Vector2.ZERO
			if ma and mb and va.dot(vb) < -0.3 and (b.c - a.c).dot(va) > 0.0:
				if a.blocks.any(func(x): return b.blocks.any(func(y): return not overlap(x, y, 1.0).is_empty())):
					a.c += va.orthogonal() * -0.05
					b.c += vb.orthogonal() * -0.05
				continue
			if ma and mb and va.dot(vb) < -0.3:
				continue          # уже розминулись: виштовхувати нема чого
			for x in a.blocks:
				for y in b.blocks:
					var o := overlap(x, y, 1.0)
					if not o.is_empty():
						var ga: bool = a.order in ["move", "attack"]
						var gb: bool = b.order in ["move", "attack"]
						var wa := 0.5 if ga == gb else (0.9 if ga else 0.1)
						if a.engaged != b.engaged:
							wa = 0.0 if a.engaged else 1.0
						# місце поступає відокремлений загін, а не його формація
						if a.parent == b:
							wa = 1.0
						elif b.parent == a:
							wa = 0.0
						var s: float = minf(float(o[1]), 0.10 if a.engaged and b.engaged else 0.12)
						a.c -= Vector2(o[0]) * s * wa
						b.c += Vector2(o[0]) * s * (1.0 - wa)


## Утікачі: їх рубає кіннота, решта зникає за краєм поля.
func _hunt(dt: float) -> void:
	for f in forms:
		if not f.routed or f.gone:
			continue
		var left := 0
		var hunters: Array = forms.filter(func(o): return o.side != f.side and o.active() and o.is_cav())
		for b in f.blocks:
			if b.n == 0:
				continue
			# середина юрби, а не кількох навмання: за нею йдуть білий прапор, погоня й напрям утечі
			var m := Vector2.ZERO
			for i in b.n:
				m += b.pos[i]
			b.c = b.c.lerp(m / b.n, 0.3)
			for h in hunters:
				if b.n > 0 and h.c.distance_to(b.c) < 40.0 and Dice.r.randf() < dt * 7.0 * h.blocks[0].chase_k:
					if land.quarter(f, h):
						land._capture(b, combat._pick(b, h.c), h)
					else:
						combat._kill(b, combat._pick(b, h.c), "hunt", 0.0, h)
			for k in 6:
				if b.n > 0:
					var i := Dice.r.randi() % int(b.n)
					var p: Vector2 = b.pos[i]
					if absf(p.y) > HALF or absf(p.x) > HALF:
						b.kill_at(i)
			if b.n > 0 and maxf(absf(b.c.y), absf(b.c.x)) > HALF + 5.0:
				b.n = 0
			left += b.n
		if left == 0:
			f.gone = true


# ---------- Накази гравця ----------

## Почати бій за одну зі сторін: так само в грі й у відтворенні запису.
func launch(k: String, side: int, dice := -1) -> void:
	ai_sides = [side != 0, side != 1]
	if BATTLES[k].get("still", false):          # навчальна битва: ворогом ведуть підказки (ui/lesson.gd)
		ai_sides = [false, false]
	setup(k, dice)
	route.warm_routes()
	for f in forms:
		if f.side == side:
			f.order = "hold" if f.stance == "hold" else "idle"
	crowd._men_step()


func record(side: int) -> void:
	tape = Tape.new()
	var picks := {}
	for p in Doctrine.picks:
		if p.begins_with(key + ":"):
			picks[p] = Doctrine.picks[p].duplicate()
	tape.head = {"v": Tape.VERSION, "battle": key, "side": side, "seed": dice_seed, "weather": weather_pick, "picks": picks, "os": OS.get_name() + " " + Engine.get_architecture_name(), "at": Time.get_datetime_string_from_system()}
	if spec.get("tab", "own") == "own":
		tape.head["spec"] = spec.duplicate(true)


## Накази, які виконує не сам бій, а котрась із систем.
const CMD := {"begin": "phase", "settle": "phase", "split_part": "parts", "rejoin": "parts", "mark_foe": "fire", "use_ability": "doctrine", "cycle_work": "land", "order_merge": "merge", "order_serry": "serry"}

## Усе, що гравець міняє в бою, іде сюди: наказ виконується й лягає в запис.
var before_cmd := Callable()    # показ: дорахувати тик, якщо він посередині

func cmd(what: String, args: Array = []):
	if before_cmd.is_valid():
		before_cmd.call()
	if tape != null:
		tape.add(ticks, what, args)
	if what.begins_with("order_") and what != "order_leave" and not args.is_empty() and args[0] is Object:
		args[0].leaving = false      # новий наказ — отже, лишаються
	return (get(CMD[what]) if CMD.has(what) else self).callv(what, args)


## Прості перемикачі загону: біг, вогонь, перестрілка, чим б'ють гармати…
func put(f, what: String, on) -> void:
	f.set(what, on)


func queue_to(f, to: Vector2, look: Vector2, run: bool) -> void:
	f.path.append([to, look, run])


func drop_path(f) -> void:
	f.path = []


func deploy(side: int) -> void:
	phase.deploying = true
	phase.settle(side)
	land._spot()


func order_move(f, to: Vector2, look := Vector2.ZERO, run := false) -> void:
	if not f.active():
		return
	fire.clear_marks(f)
	f.order = "move"
	f.resume = []
	f.balk = false
	f.merge_to = null
	f.evading = false
	f.auto_home = []
	f.again = []
	f.dest = to.clamp(Vector2(-285, -285), Vector2(285, 285))
	f.dest_face = look
	# кінноті посеред рубанини кажуть «відійди»: спершу геть від ворога, а не навпростець крізь нього й знову в бій
	f.pull = f.engaged and f.is_cav() and not ai_sides[f.side]
	f.left = forms.filter(func(o): return o.side != f.side and _touches(f, o)) if f.pull else []
	f.target = null
	ai.widen_back(f)
	f.run = run


## Формація з піками на наказ «атакувати» веде в рукопашну саме їх; самі стрільці й караколь стають на постріл.
## stand_off — підійти на постріл і стріляти всім складом. part — у яку саме частину ворожої формації бити (null — у будь-яку).
func order_attack(f, foe, close: bool, part = null, stand_off := false) -> void:
	if not f.active() or foe == null or not foe.active():
		return
	fire.clear_marks(f)
	f.order = "attack"
	f.resume = []
	f.merge_to = null
	f.in_place = false
	f.auto_home = []
	f.again = []
	f.bounced = false
	f.path = []
	f.want_range = 0.85
	f.target = foe
	# гравець у сутичці вказав на іншого: відриваються й ідуть туди, а не добивають цього, ніби не чули
	f.pull = f.engaged and not ai_sides[f.side] and not f.is_cav() and not f.is_guns() and not _touches(f, foe)
	f.evading = false
	if f.is_guns():
		f.close_in = false
		f.run = false
		f.tpart = part
		for g in f.blocks[0].guns:
			g["look_t"] = 0.0
		return
	f.close_in = close or not (f.has_shot() or f.caracoles()) or (f.core_role() == "pike" and not stand_off)
	f.run = close
	f.dest_face = Vector2.ZERO
	f.tpart = null
	if part != null and foe.blocks.size() > 1:
		if f.close_in:
			ai.aim_part(f, part)
		else:
			f.tpart = part


const FLY := 2.0           # у скільки разів швидше за крок відскакують легкі вершники
const STAND := 8.0         # с: стільки стоять, перш ніж знову рушити, коли ворог далеко
const NEAR := 4.5          # те саме, коли ворог поруч

## Полководець не смикає загін: щойно рушили чи стали — кілька секунд так і буде, хіба що ворог під носом.
func _decide(f) -> void:
	var was := [f.order, f.dest, f.dest_face, f.run, f.target, f.tpart, f.close_in, f.ai_state, f.prey]
	plan._ai(f, TICK)
	var go: bool = f.order in ["move", "attack"]
	if go == (was[0] in ["move", "attack"]):
		# іти чи атакувати — теж не передумують щопівсекунди, коли дві цілі однаково ласі
		if go and f.order != was[0]:
			if t - f.turn_t < (5.0 if f.is_cav() else 3.0) and not f.engaged and not f.routed and not (f.order == "attack" and plan._foe_near(f, 14.0)) and (was[4] == null or was[4].active()):
				_as_was(f, was)
			else:
				f.turn_t = t
		return
	# квадрат піхоти й полководець передумують повільніше за кінноту: інакше стають від кожного вершника вдалині й тут-таки йдуть далі
	var heavy: bool = f.is_gen or not f.is_cav()
	var calm_for := 5.0
	if plan._foe_near(f, 80.0 if f.is_gen else 45.0):
		calm_for = 3.0 if not heavy else (1.8 if f.is_gen else NEAR)
	elif heavy:
		calm_for = STAND if go else 5.0
	if not go and heavy and ai._cav_threat(f) != null:
		calm_for = 1.8          # мчить кіннота: стати й наїжитись — негайно
	if t - f.stir_t < calm_for and f.order != "give" and not f.engaged and not f.routed and not (go and plan._foe_near(f, 14.0)) and (was[4] == null or was[4].active()):
		_as_was(f, was)
	else:
		f.stir_t = t


func _as_was(f, was: Array) -> void:
	f.order = was[0]
	f.dest = was[1]
	f.dest_face = was[2]
	f.run = was[3]
	f.target = was[4]
	f.tpart = was[5]
	f.close_in = was[6]
	f.ai_state = was[7]         # і задум той самий: інакше вершник скаче в атаку, а гадає, що об'їжджає
	f.prey = was[8]


## Поволі відступати, не перестаючи битись: лицем до ворога, крок за кроком. Удруге — стати.
func order_give(f) -> void:
	if not f.active() or f.is_guns() or f.is_cav():
		return
	if f.order == "give":
		order_halt(f)
		return
	order_halt(f)
	f.order = "give"


## Вийти з бою: загін іде за свій край поля й більше не вернеться, зате люди цілі. Ще раз — лишаються.
## Зчеплені спершу відриваються, як за звичайним наказом «іди».
func order_leave(f) -> void:
	if not f.active():
		return
	if f.leaving:
		f.leaving = false
		order_halt(f)
		return
	if f.is_gen:
		refuse(f, "полководець війська не лишає")
		return
	_to_edge(f)
	tell(f, "%s: виходять з бою" % f.name)


func _to_edge(f) -> void:
	order_move(f, f.c, Vector2.ZERO, f.run)
	f.leaving = true
	f.dest = Vector2(f.c.x, (HALF + f.radius + 12.0) * (1.0 if f.side == 0 else -1.0))


## Хто виходить: самостійність не збиває з дороги, а за краєм загін зникає весь.
func _departing() -> void:
	for f in forms:
		if not f.leaving or not f.active():
			continue
		if (f.order != "move" or absf(f.dest.y) <= HALF) and f.halted.is_empty() and not f.evading and not f.engaged:
			_to_edge(f)
		elif absf(f.c.y) > HALF + f.body + 2.0:
			f.saved = f.men()
			f.gone = true
			f.leaving = false
			f.engaged = false
			for b in f.blocks:
				b.n = 0
			tell(f, "%s: вийшли з бою, людей: %d" % [f.name, f.saved])


func _give(f, dt: float) -> void:
	var near := INF
	for o in forms:
		if o.side != f.side and o.active() and not o.is_guns():
			near = minf(near, f.c.distance_to(o.c) - f.body - o.body)
	if not f.engaged and near > 45.0:
		f.order = "idle"
		return
	var v: float = float(B["GIVE_SPEED"]) * (1.0 if f.engaged else 1.7)
	f.c -= f.face * v * dt
	if f.engaged:
		f.unnerve(0.25 * dt, "leaving")
		for b in f.blocks:
			if b.contact:
				b.shake = minf(0.5, b.shake + 0.02 * dt)


## «Стій»: скасувати наказ, лишитись у тому ж строю й напрямі.
func order_halt(f) -> void:
	if f.active():
		fire.clear_marks(f)
		f.order = "idle"
		f.resume = []
		f.merge_to = null
		f.path = []
		f.auto_home = []
		f.evading = false
		f.dest = f.c
		f.dest_face = Vector2.ZERO
		f.target = null
		ai.widen_back(f)
		f.run = false


## Кіннота не грузне в піках: удар видихся — вийти, розігнатися й ударити знову. У чоло на опущені піки вдруге не йде.
func _auto_cav(f) -> bool:
	if f.engaged:
		if f.order != "attack" or f.charge_t > 0.0 or f.target == null or not f.target.active() or f.auto_rest > 0.0:
			return false
		var stuck: bool = f.bounced
		for ct in contacts:
			if ct[0].f == f and ct[1].role == "pike" or ct[1].f == f and ct[0].role == "pike":
				stuck = true
		if not stuck or f.engage_t < 5.0 and not f.bounced:      # спершу порубатись: врізались не для того, щоб одразу тікати
			return false
		var foe = f.target
		var part = f.tpart
		var d: Vector2 = (f.c - foe.c).normalized()
		if d.dot(f.face) > -0.2:      # вгрузли до середини чи далі: назад тим самим боком, а не навиліт
			d = -f.face
		if not f.resume.is_empty():
			# їхали за наказом, а ворог перекрив дорогу: розгону не беруть, а йдуть, куди послано
			var way: Array = f.resume
			order_move(f, way[0], way[1], way[2])
			f.auto_rest = 5.0
			return true
		tell(f, "%s: назад, на новий розгін" % f.name)
		order_move(f, f.c + d * 70.0, -d, true)
		f.again = [foe, part]
		f.auto_rest = 5.0        # пробивається геть; не вийшло — б'ється далі, а не смикається туди-сюди
		return true
	if f.again.is_empty() or f.order != "idle":
		return false
	var foe2 = f.again[0]
	if not foe2.active():
		f.again = []
		return false
	if f.lag() > 6.0:
		return true
	for b in foe2.blocks:
		if b.role == "pike" and b.n > 0 and b.order > 0.45 and (f.again[1] == null or f.again[1] == b) and side_hit(b, f.blocks[0]) == "front":
			if f.bounced:
				f.bounced = false
				tell(f, "%s: у чоло на піки не піде — веди в бік чи в тил" % f.name)
			return false
	var part2 = f.again[1]
	order_attack(f, foe2, true, part2 if part2 != null and part2.n > 0 else null)
	return true


func order_hold(f) -> void:
	if f.active():
		fire.clear_marks(f)
		f.merge_to = null
		f.order = "hold"
		f.halted = []
		f.resume = []
		f.auto_home = []
		f.again = []
		f.path = []
		f.evading = false
		f.dest = f.c
		f.dest_face = f.face
		f.target = null
		ai.widen_back(f)
		f.run = false


## Змінити глибину строю: w — ширина відносно звичайної.
func order_wide(f, w: float) -> void:
	if f.engaged:
		refuse(f, "у сутичці глибину строю не міняють")
		return
	f.keep_wide = 0.0
	if f.active():
		f.set_wide(w)


func order_mode(f, m: String) -> void:
	if not f.active() or f.mode == m:
		return
	if f.engaged and f.def["modes"][m].get("closed", false):
		refuse(f, "у сутичці так не перешикуватись")
		return
	if f.spare != null and (m == "foot") == riders.on_horse(f):
		riders.order_swap(f, m)
		return
	f.set_mode(m, f.engaged)
	if f.is_cav() and f.blocks[0].pistol:
		f.skirmish = f.md()["fire"] == "caracole"          # караколь — перестрілка, лава — рубання; кнопкою можна змінити


## Наказ, якого зчеплений загін виконати не може: сказати про це, але не щомиті.
func refuse(f, why: String) -> void:
	if t - f.refused_t > 2.0:
		f.refused_t = t
		tell(f, "%s: %s" % [f.name, why])


# ---------- Кінець ----------

func _check_end() -> void:
	if done:
		return
	var alive := [0, 0]
	for f in forms:
		if f.active() and not f.is_guns() and not f.is_gen:
			alive[f.side] += 1
	for s in 2:
		if alive[s] == 0 and late.hurry(s):      # хтось іще надходить: бій не скінчено
			alive[s] = 1
	if alive[0] > 0 and alive[1] > 0 and t < 900.0:
		if ticks % 20 == 0:
			_hopeless()
		return
	done = true
	why_end = "time" if alive[0] > 0 and alive[1] > 0 else "rout"
	if alive[0] > 0 and alive[1] > 0:
		winner = -1
	else:
		winner = 0 if alive[0] > 0 else 1


const LOST := 0.18         # частка сили, з якою бою вже не відвоювати: на 60 боях комп'ютера з комп'ютером нижче 0,2 ніхто не перевернув
const YIELD := 15.0        # с: стільки мусить тривати, щоб не спинити бою через мить слабкості

## Військо розбите, а рештки ще бродять полем: не змушувати доганяти їх п'ять хвилин. Хто саме рубається — дограє.
func _hopeless() -> void:
	var p := [0.0, 0.0]
	var n := [0, 0]
	var n0 := [0, 0]
	var had := [0, 0]
	var busy := [false, false]
	for f in late.everyone():
		if f.is_guns() or f.is_gen or f.merged:
			continue
		n0[f.side] += f.n0
		had[f.side] += 1
		if not f.active():
			continue
		n[f.side] += f.men()
		p[f.side] += f.men() * (3.0 if f.is_cav() else 1.0) * (0.35 + 0.65 * clampf(f.morale / 95.0, 0.0, 1.1))
		busy[f.side] = busy[f.side] or f.engaged
	for s in 2:
		var weak: bool = p[s] < (p[0] + p[1]) * LOST and n[s] < n0[s] * 0.5 and not busy[s] and had[s] > 2      # двобій окремих загонів — до кінця
		lost_t[s] = lost_t[s] + 20 * TICK if weak else 0.0
		if lost_t[s] >= YIELD:
			say(s, "%s: військо розбите, рештки відступають" % spec["sides"][s])
			done = true
			winner = 1 - s
			why_end = "yield"
			return


## Підсумок для екрана після бою: втрати за причинами й висновки, чому так вийшло.
func summary() -> Dictionary:
	var out := {"winner": winner, "t": t, "why": why_end, "sides": []}
	for s in 2:
		var tot := {}
		var n := 0
		var start := 0
		var rows: Array = []
		for f in side_forms(s, false) + late.awaited(s):
			var down := 0
			for k in f.losses:
				tot[k] = int(tot.get(k, 0)) + int(f.losses[k])
				down += int(f.losses[k])
			n += down
			start += f.n0
			rows.append({"name": f.name, "n0": f.n0, "down": down, "saved": f.saved, "kills": f.kills, "routed": f.routed, "why": combat.reason(f)})
		out["sides"].append({"flags": crew.flags_of(s), "ransom": ransom[s], "taken": side_forms(s, false).reduce(func(a, f): return a + f.taken, 0), "down": n, "start": start, "by": tot, "forms": rows})
	return out


func lesson(side: int) -> String:
	var by: Dictionary = summary()["sides"][side]["by"]
	var best := ""
	var m := 0
	for k in by:
		if not k in ["hunt", "fled", "taken"] and int(by[k]) > m:
			m = int(by[k])
			best = k
	match best:
		"shot": return "Найбільше людей забрав вогонь. Скорочуй час під аркебузами: іди швидше, зближуйся там, де дим густий, або бий по стрільцях кіннотою."
		"cannon": return "Найбільше людей забрали ядра. Глибокий стрій для гармат — подарунок: тонше шикування або швидкий удар по батареї."
		"pike": return "Тебе зламали в тиску пік. Вирішують глибина, лад і розгін: не приймай таран розладнаним, бий загрузлого ворога збоку."
		"blade": return "Мечі й алебарди дістались під піки. Коли піки загрузли, їхні боки беззахисні: тримай поруч резерв."
		"cav": return "Кіннота потоптала тебе в розладі або без пік. Стань і дай пікам зімкнутись до удару, а не після."
	return "Бій вирішив дух, а не втрати."


## Бій скінчився й більше не потрібен: розірвати взаємні посилання, інакше пам'ять не звільниться.
## Обходимо все, до чого можна дійти від бою, і забуваємо посилання одне на одного. Дані родів військ і битв спільні — їх не чіпаємо.
func close() -> void:
	var all: Array = [self]
	var seen := {get_instance_id(): true}
	var k := 0
	while k < all.size():
		for x in _kin(all[k]):
			if not seen.has(x.get_instance_id()):
				seen[x.get_instance_id()] = true
				all.append(x)
		k += 1
	for o in all:
		for p in o.get_property_list():
			if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				continue
			var v = o.get(p.name)
			if _ours(v):
				o.set(p.name, null)
			elif (v is Array or v is Dictionary) and not v.is_read_only() and not _within(v).is_empty():
				v.clear()


static func _ours(v) -> bool:
	return v is RefCounted and v.get_script() != null and str(v.get_script().resource_path).begins_with("res://scripts/sim/")


## Наші об'єкти в списку чи словнику, хоч би й на два рівні вглиб (зчеплені пари, хто кого б'є).
static func _within(v, deep := 2) -> Array:
	var out: Array = []
	for x in (v if v is Array else v.keys() + v.values()):
		if _ours(x):
			out.append(x)
		elif deep > 0 and (x is Array or x is Dictionary):
			out.append_array(_within(x, deep - 1))
	return out


static func _kin(o) -> Array:
	var out: Array = []
	for p in o.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v = o.get(p.name)
			if _ours(v):
				out.append(v)
			elif v is Array or v is Dictionary:
				out.append_array(_within(v))
	return out

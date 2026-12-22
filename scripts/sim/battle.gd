extends "res://scripts/sim/battle_react.gd"
## Бій: крок симуляції (20 разів на секунду), рух формацій, накази гравця, кінець і підсумок.

var threads := true


func tick() -> void:
	if done:
		_men_step()
		return
	t += TICK
	_find_contacts()
	for f in forms:
		if f.active():
			f.charge_t = maxf(0.0, f.charge_t - TICK)
			if f.target != null and not f.target.active():
				f.target = null
				if f.order == "attack":
					f.order = "idle"
			if ai_sides[f.side]:
				_ai(f, TICK)
	_react_all(TICK)
	for f in forms:
		if f.active():
			_move(f, TICK)
	_friends_apart()
	_fight(TICK)
	for f in forms:
		if f.active():
			for b in f.blocks:
				if b.is_shooter():
					_shoot(b, TICK)
			_morale(f, TICK)
	_blast()
	_men_step()
	_hunt(TICK)
	_smoke_step(TICK)
	_check_end()


# ---------- Рух ----------

func base_speed(f) -> float:
	return float(B["SPEED_HORSE"] if f.is_cav() else (B["SPEED_GUN"] if f.is_guns() else B["SPEED_FOOT"]))


func _turn(f, want: Vector2, dt: float) -> float:
	var ang: float = f.face.angle_to(want)
	var rate: float = float(B["TURN"]) * (2.6 if f.is_cav() else 1.0) * (0.5 if f.engaged else 1.0) * (clampf(30.0 / f.radius, 0.6, 1.2))
	f.face = f.face.rotated(clampf(ang, -rate * dt, rate * dt)).normalized()
	return absf(ang)


func _move(f, dt: float) -> void:
	var goal: Vector2 = f.c
	var stop := 0.6
	var look := Vector2.ZERO
	match f.order:
		"move":
			goal = f.dest
		"attack":
			if f.target != null:
				goal = f.target.c
				look = (goal - f.c).normalized()
				if not f.close_in and f.has_shot() and not f.is_cav():
					stop = 58.0 + f.target.blocks[0].hd
				if f.engaged:
					stop = INF
	var d: Vector2 = goal - f.c
	var l := d.length()
	var walking: bool = f.order in ["move", "attack"] and l > stop
	var spd := 0.0
	if walking:
		var dir := d / l
		# недалеко назад чи вбік — не розвертаючи всієї формації
		var side_step: bool = f.order == "move" and l < 32.0 and f.dest_face != Vector2.ZERO and not f.is_cav()
		var ang := _turn(f, f.dest_face if side_step else dir, dt)
		spd = base_speed(f) * float(f.md()["speed"]) * (0.6 if side_step else clampf(cos(ang), 0.12, 1.0))
		if f.run and f.fatigue < 85.0:
			spd *= float(B["RUN"])
			f.fatigue = minf(100.0, f.fatigue + dt * 1.6)
			# бігом щільного ряду не втримаєш
			for b in f.blocks:
				if b.role == "pike":
					b.shake += float(B["RUN_SHAKE"]) * (1.0 - b.shake) * dt
		else:
			f.fatigue = minf(100.0, f.fatigue + dt * 0.25)
		# не тікати від власних бійців: розладнаний стрій іде повільніше
		if not f.is_cav() and not f.engaged:
			spd *= 0.55 + 0.45 * f.cohesion()
		if in_forest(f.c):
			spd *= 0.6
		for b in f.blocks:
			if b.in_ditch:
				spd *= float(B["DITCH_SPEED"])
				if f.is_cav():
					f.moved = 0.0
				break
		spd *= clampf(1.0 - (height(f.c + dir * 6.0) - height(f.c)) * 0.12, 0.7, 1.15)
		f.c += dir * minf(l, spd * dt)
		f.moved = minf(3.0, f.moved + dt)
	else:
		f.moved = maxf(0.0, f.moved - dt * 2.0)
		if f.order == "move":
			f.order = "idle"
		if look == Vector2.ZERO:
			look = f.dest_face
		if look != Vector2.ZERO and not (f.engaged and f.order == "hold"):
			_turn(f, look, dt)
	f.c = f.c.clamp(Vector2(-HALF + 15, -HALF + 15), Vector2(HALF - 15, HALF - 15))
	# частини йдуть на свої місця у формації: перешикування займає справжній час
	var rt: Vector2 = f.right()
	var bs := base_speed(f) * 1.7 + 1.0
	for b in f.blocks:
		var g: Vector2 = f.c + rt * b.off.x + f.face * b.off.y
		var look2: Vector2 = f.face
		if b.react != "":
			var rg := react_goal(b)
			if rg.is_empty():
				_calm(b)
			else:
				g = rg[0]
				look2 = rg[1]
		else:
			b.flank = 0.0
		var ba: float = b.face.angle_to(look2)
		b.face = b.face.rotated(clampf(ba, -2.2 * dt, 2.2 * dt)).normalized()
		var v: Vector2 = g - b.c
		var vl := v.length()
		var c0: Vector2 = b.c
		b.c = g if vl < bs * dt else b.c + v / vl * bs * dt
		b.drift = (b.c - c0) / dt
		b.in_ditch = over_ditch(b.c, b.hd * 0.5) if not ditch.is_empty() else false
		if b.role == "pike":
			var want := 0.0
			if b.contact:
				want = 1.0
			elif f.md()["at"][b.id].get("allround", false):
				want = 0.8
			elif f.order != "move" and _foe_close(f):
				want = 0.9
			b.lowered = move_toward(b.lowered, want, dt * 0.9)


func _foe_close(f) -> bool:
	for o in forms:
		if o.side != f.side and o.active():
			var r: float = o.radius + f.radius + (28.0 if o.is_cav() else 8.0)
			if f.c.distance_squared_to(o.c) < r * r:
				return true
	return false


## Свої не ходять крізь своїх (кіннота просочується легше).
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
			for x in a.blocks:
				for y in b.blocks:
					var o := overlap(x, y, 1.0)
					if not o.is_empty():
						var ga: bool = a.order in ["move", "attack"]
						var gb: bool = b.order in ["move", "attack"]
						var wa := 0.5 if ga == gb else (0.9 if ga else 0.1)
						if a.engaged != b.engaged:
							wa = 0.0 if a.engaged else 1.0
						var s: float = minf(float(o[1]), 0.12)
						a.c -= Vector2(o[0]) * s * wa
						b.c += Vector2(o[0]) * s * (1.0 - wa)


## Бійці йдуть до своїх місць. Важкий цикл розкладено на всі ядра.
func _men_step() -> void:
	var jobs: Array = []
	for f in forms:
		if f.gone:
			continue
		for b in f.blocks:
			if b.n > 0:
				jobs.append(b)
	if threads and jobs.size() > 3:
		var g := WorkerThreadPool.add_group_task(func(i: int): _men_job(jobs[i]), jobs.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(g)
	else:
		for b in jobs:
			_men_job(b)


func _men_job(b) -> void:
	var f = b.f
	var away := Vector2(0, 1.0 if f.side == 0 else -1.0)
	var spd: float = base_speed(f) * (float(B["RUN"]) * float(f.md()["speed"]) * 1.35 if f.run and not f.routed else 1.45) + 0.8
	var near: bool = not ditch.is_empty() and seg_dist(b.c, ditch[0], ditch[1]) < b.hw + b.hd + 12.0
	b.tick_men(TICK, f.routed, away, spd * (1.15 if f.routed else 1.0), ditch if near and not f.routed else [])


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
			var m := Vector2.ZERO
			for k in 4:
				m += b.pos[randi() % int(b.n)]
			b.c = m / 4.0
			for h in hunters:
				if h.c.distance_to(b.c) < 40.0 and randf() < dt * 7.0:
					_kill(b, _pick(b, h.c), "hunt", 0.0, h)
			for k in 6:
				if b.n > 0:
					var i := randi() % int(b.n)
					var p: Vector2 = b.pos[i]
					if absf(p.y) > HALF or absf(p.x) > HALF:
						b.kill_at(i)
			if b.n > 0 and absf(b.c.y) > HALF + 5.0:
				b.n = 0
			left += b.n
		if left == 0:
			f.gone = true


# ---------- Накази гравця ----------

func order_move(f, to: Vector2, look := Vector2.ZERO, run := false) -> void:
	if not f.active():
		return
	f.order = "move"
	f.dest = to.clamp(Vector2(-285, -285), Vector2(285, 285))
	f.dest_face = look
	f.target = null
	f.run = run


func order_attack(f, foe, close: bool) -> void:
	if not f.active() or foe == null or not foe.active():
		return
	f.order = "attack"
	f.target = foe
	f.close_in = close or not f.has_shot()
	f.run = close
	f.dest_face = Vector2.ZERO


func order_hold(f) -> void:
	if f.active():
		f.order = "hold"
		f.dest = f.c
		f.dest_face = f.face
		f.target = null
		f.run = false


func order_mode(f, m: String) -> void:
	if f.active() and f.mode != m:
		f.set_mode(m)


# ---------- Кінець ----------

func _check_end() -> void:
	var alive := [0, 0]
	for f in forms:
		if f.active() and not f.is_guns():
			alive[f.side] += 1
	if alive[0] > 0 and alive[1] > 0 and t < 900.0:
		return
	done = true
	if alive[0] > 0 and alive[1] > 0:
		winner = -1
	else:
		winner = 0 if alive[0] > 0 else 1


## Підсумок для екрана після бою: втрати за причинами й висновки, чому так вийшло.
func summary() -> Dictionary:
	var out := {"winner": winner, "t": t, "sides": []}
	for s in 2:
		var tot := {}
		var n := 0
		var start := 0
		var rows: Array = []
		for f in side_forms(s, false):
			var down := 0
			for k in f.losses:
				tot[k] = int(tot.get(k, 0)) + int(f.losses[k])
				down += int(f.losses[k])
			n += down
			start += f.n0
			rows.append({"name": f.name, "n0": f.n0, "down": down, "kills": f.kills, "routed": f.routed, "why": reason(f)})
		out["sides"].append({"down": n, "start": start, "by": tot, "forms": rows})
	return out


func lesson(side: int) -> String:
	var by: Dictionary = summary()["sides"][side]["by"]
	var best := ""
	var m := 0
	for k in by:
		if k != "hunt" and int(by[k]) > m:
			m = int(by[k])
			best = k
	match best:
		"shot": return "Найбільше людей забрав вогонь. Скорочуй час під аркебузами: іди швидше, зближуйся там, де дим густий, або бий по стрільцях кіннотою."
		"cannon": return "Найбільше людей забрали ядра. Глибокий стрій для гармат — подарунок: тонше шикування або швидкий удар по батареї."
		"pike": return "Тебе зламали в тиску пік. Вирішують глибина, лад і розгін: не приймай таран розладнаним, бий загрузлого ворога збоку."
		"blade": return "Мечі й алебарди дістались під піки. Коли піки загрузли, їхні боки беззахисні: тримай поруч резерв."
		"cav": return "Кіннота потоптала тебе в розладі або без пік. Їжак чи стіна пік до удару, а не після."
	return "Бій вирішив дух, а не втрати."

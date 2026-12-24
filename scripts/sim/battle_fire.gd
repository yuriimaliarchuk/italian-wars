extends "res://scripts/sim/battle_combat.gd"
## Вогонь: контрмарш рядами, сальва, гармати, дим, що заступає ціль.

func _range(b) -> float:
	var r := _range_flat(b)
	return r if b.role == "cav" else r * clampf(1.0 + height(b.c) * 0.012, 1.0, 1.15)       # з висоти б'ють далі


## Де ставати до стрільби. Поруч із мушкетами стоять аркебузи: спиняємось там, де дістануть і вони.
func _stand_range(b) -> float:
	var r := _range(b)
	if b.f.perks != null:
		for x in b.f.blocks:
			if x.role in ["shot", "musket"] and x.n > 0 and x.ammo > 0:
				r = minf(r, _range(x))
	return r


func _range_flat(b) -> float:
	match b.role:
		"shot": return float(B["RANGE_SHOT"])
		"cav": return float(B["RANGE_PISTOL"])
		"musket": return float(B["RANGE_MUSKET"])
		"gun": return float(B["RANGE_GUN"])
		"lightgun": return float(B["RANGE_LIGHT"])
	return 0.0


## Найкраща видима ціль: ближчі — перші; гармати люблять глибокий стрій. Крізь своїх не стріляємо.
func find_target(b):
	if b.role in ["shot", "musket"]:
		return _find_foot(b)
	var best = null
	var bs := INF
	var rng := _range(b)
	var fw: Vector2 = b.f.face
	var near: float = float(B["MIN_RANGE"]) if b.role in ["shot", "musket"] else 0.0
	var arc := 0.55 if b.f.blocks.size() > 1 else -1.1      # формація стріляє вперед, окремий загін — куди розвернеться
	for o in forms:
		if o.side == b.f.side or not o.active() or not known(o):
			continue
		if b.c.distance_to(o.c) > rng + o.radius:
			continue
		for e in o.blocks:
			if e.n == 0:
				continue
			var d: Vector2 = e.c - b.c
			var l := d.length()
			var edge: float = maxf(1.0, l - minf(e.hw, e.hd))
			if edge > rng or d.dot(fw) < l * arc:
				continue
			if edge < near:
				continue
			var s := edge
			if b.role == "gun":
				s = l * 0.4 - minf(20.0, e.depth()) * 8.0
			if b.f.target == o:
				s -= 25.0
			if b.target == e:
				s -= 18.0            # не кидатись щоразу на іншого
			if b.f.tpart == e:
				s -= 60.0
			if s < bs and _clear(b, e):
				bs = s
				best = e
	b.target = best
	return best


## Стрільці стоять, як поставлено: ціль — та частина, до якої дістає хоч хтось із шеренги.
func _find_foot(b):
	b.seen = []
	keep_mark(b)
	var best = null
	var bs := INF
	var rng := _range(b)
	var rt := Vector2(-b.face.y, b.face.x)
	for o in forms:
		if o.side == b.f.side or not o.active() or not known(o) or b.c.distance_to(o.c) > rng + o.radius + b.hw + b.hd:
			continue
		for e in o.blocks:
			if e.n == 0:
				continue
			var ok := false
			for k in [0.0, -0.5, 0.5, -0.95, 0.95]:
				if can_hit(b, b.c + rt * b.hw * k + b.face * b.hd, e, rng):
					ok = true
					break
			if not ok:
				continue
			b.seen.append(e)
			var s := _edge(b, e)
			if o == b.f.target:
				s -= 25.0
			if e == b.f.tpart:
				s -= 60.0
			if e == b.target:
				s -= 18.0            # не кидатись щоразу на іншого
			if e == b.mark:
				s -= 500.0           # гравець указав сам
			if s < bs:
				bs = s
				best = e
	if best != null and best == b.mark:
		b.seen = [best]          # б'ють лише вказане: решта шеренги, що не дістає, чекає
	b.target = best
	return best


const STEP_OUT := 30.0          # на скільки рукав виступить зі строю, щоб дістати вказану ціль

## Скільки метрів рукаву бракує до вказаної цілі, якщо міряти від його місця у строю.
func mark_gap(b, e) -> float:
	var f = b.f
	var home: Vector2 = f.c + f.right() * b.off.x + f.face * b.off.y
	return maxf(0.0, home.distance_to(e.c) - e.hd - b.hd - _range(b) * 0.85)


## Гравець указав ціль одній частині формації: вона лишається при строю, виступає щонайбільше на STEP_OUT і б'є. Дальша ціль — справа окремого загону (battle_view.mark_parts).
## Указану частину вибили — далі б'ють найближчу з її загону; загону нема — ціль знято.
func keep_mark(b) -> void:
	var m = b.mark
	if m == null or m.n > 0 and m.f.active():
		return
	b.mark = null
	if m.f.active():
		for x in m.f.blocks:
			if x.n > 0 and (b.mark == null or x.c.distance_squared_to(b.c) < b.mark.c.distance_squared_to(b.c)):
				b.mark = x


func mark_foe(b, e) -> bool:
	if not b.role in ["shot", "musket"] or b.n == 0 or b.contact or e == null or e.n == 0 or not e.f.active():
		return false
	if b.ammo <= 0:
		call("refuse", b.f, "набої скінчились")
		return false
	b.mark = e
	b.target = null
	b.fire_t = minf(b.fire_t, 1.5)
	if mark_gap(b, e) > STEP_OUT:
		say(b.f.side, "%s: стрільці чекають, доки «%s» підійде на постріл" % [b.f.name, e.f.name])
	return true


func clear_marks(f) -> void:
	for b in f.blocks:
		b.mark = null


const FIRE_ARC := 0.643        # косинус 50°: далі вбік боєць із шеренги не стріляє

## Чи дістає боєць, що стоїть у точці p, до частини e: дальність, сектор, і щоб своїх не було на лінії.
func can_hit(b, p: Vector2, e, rng: float) -> bool:
	var d: Vector2 = p - e.c
	var rt := Vector2(-e.face.y, e.face.x)
	var x := clampf(d.dot(rt), -e.hw, e.hw)
	var y := clampf(d.dot(e.face), -e.hd, e.hd)
	if _on_top(p, e):
		return false
	# найближчий край строю, далі середина й дальші кути: з флангу дістати можна не лише найближчого
	for q: Vector2 in [e.c + rt * x + e.face * y, e.c, e.c + rt * x - e.face * e.hd * 0.8, e.c + rt * x + e.face * e.hd * 0.8]:
		var v := q - p
		var l := v.length()
		if l <= rng and l >= float(B["MIN_RANGE"]) and v.dot(b.face) >= l * FIRE_ARC and _clear_line(b, p, q, e):
			return true
	return false


## Хто йде просто на тебе й уже за кілька кроків — не до ґнота. У бік зчепленому ворогу бити можна й зблизька.
func _on_top(p: Vector2, e) -> bool:
	var d: Vector2 = p - e.c
	var rt := Vector2(-e.face.y, e.face.x)
	var v: Vector2 = p - (e.c + rt * clampf(d.dot(rt), -e.hw, e.hw) + e.face * clampf(d.dot(e.face), -e.hd, e.hd))
	var l := v.length()
	return l < float(B["MIN_RANGE"]) and (e.role == "cav" or v.dot(e.face) > l * 0.4)


## Хто з бійців from…to-1 може стріляти: {частина ворога: [номери]}. Спершу по цілі загону, інакше — по кому дістає.
func _ready_men(b, tg, from: int, to: int) -> Dictionary:
	var out := {}
	var rng := _range(b)
	var close: Array = []
	for o in forms:
		if o.side != b.f.side and o.active() and o.c.distance_to(b.c) < o.radius + b.hw + b.hd + 10.0:
			for x in o.blocks:
				if x.n > 0 and x.c.distance_to(b.c) < x.hw + x.hd + b.hw + b.hd + 10.0:
					close.append(x)
	for i in range(from, mini(to, b.n)):
		if close.any(func(x): return _on_top(b.pos[i], x)):
			continue
		for e in [tg] + b.seen:
			if e.n > 0 and can_hit(b, b.pos[i], e, rng):
				if not out.has(e):
					out[e] = []
				out[e].append(i)
				break
	return out


## Чи є куди стріляти: досить, щоб вільною була пряма бодай до однієї третини ворожого строю.
func _clear(b, e) -> bool:
	var rt: Vector2 = Vector2(-e.face.y, e.face.x) * e.hw * 0.7
	var own: Vector2 = Vector2(-b.face.y, b.face.x) * b.hw * 0.6
	return _clear_line(b, b.c, e.c, e) or _clear_line(b, b.c + own, e.c + (rt if rt.dot(own) > 0.0 else -rt), e) or _clear_line(b, b.c - own, e.c - (rt if rt.dot(own) > 0.0 else -rt), e)


## Гравець сам указав стріляти в цього ворога (права кнопка стрільцями чи Alt+права): б'ють і в гущу, де рубаються свої.
## Комп'ютер і ті, хто стріляє без наказу, своїх бережуть. Крізь спини тих, хто стоїть просто перед дулом, не стріляють ніколи.
const MUZZLE := 14.0

func bold(b, e) -> bool:
	var f = b.f
	if e != null and b.mark == e:
		return true
	return e != null and not ai_sides[f.side] and f.order == "attack" and not f.close_in and f.target == e.f


func _clear_line(b, a: Vector2, z: Vector2, e = null) -> bool:
	var wide := 1.06 if b.role in ["shot", "musket"] else 0.85
	if not houses.is_empty() and house_between(a, z):
		return false
	var l := a.distance_to(z)
	for x in _own_near(b):
		if x.n > 0 and a.distance_to(x.c) < l + x.hw + x.hd and blocks_line(x, a, z, wide):
			if bold(b, e) and a.distance_to(x.c) - Vector2(x.hw, x.hd).length() * 0.7 > MUZZLE:
				continue
			return false
	return true


var _own := {}          # частина → [коли порахували, свої довкола]: лінію вогню питають сотні разів за тик

func _own_near(b) -> Array:
	var q: Array = _own.get(b, [])
	if not q.is_empty() and t - float(q[0]) < 0.2 and t >= float(q[0]):
		return q[1]
	var r := _range(b) + 12.0
	var out: Array = []
	for o in forms:
		if o.side == b.f.side and o.active():
			for x in o.blocks:
				if x != b and x.n > 0 and x.c.distance_to(b.c) < r + x.hw + x.hd + b.hw:
					out.append(x)
	_own[b] = [t, out]
	return out


## Перевизначає battle_skirmish.
func _spend(b) -> void:
	b.ammo -= 1


func _shoot(b, dt: float) -> void:
	if b.role in ["gun", "lightgun"]:
		if b.n > 0:
			_battery(b, dt)
		return
	if b.n == 0 or b.ammo <= 0:
		return
	b.fire_t -= dt
	if b.fire_t > 0.0:
		return
	var f = b.f
	if b.pistol and b.contact:
		b.fire_t = maxf(b.fire_t, 2.0)
		return
	if (b.contact or b.blade) and b.role in ["shot", "musket"]:
		b.fire_t = maxf(b.fire_t, 2.0)     # ворог уже тут: не до ґнота
		return
	if b.react != "" and not (b.react in ["shelter", "post"] and b.drift.length() < 0.5):
		b.fire_t = maxf(b.fire_t, 0.6)    # меч у руці або ще біжить в укриття
		return
	if f.perks != null and b.react == "shelter" and b.foe != null and "blocks" in b.foe:
		b.fire_t = maxf(b.fire_t, 0.6)    # сховались від кінноти: під піками не до стрільби
		return
	var how: String = f.md()["fire"]
	# у шикуванні «без вогню» стрільці однаково б'ють, якщо видно ворога: чи не заступають свої, вирішує can_hit
	if how == "hold" and b.role in ["shot", "musket"]:
		how = "roll"
	if not f.fire and b.mark == null or how == "hold":
		b.fire_t = 0.3
		return
	# на марші стріляти ніяк; коли стрій ще перешиковується — теж
	if f.moved > 0.8 and b.react != "post" or b.order < 0.35:
		b.fire_t = 0.3
		return
	var tg = find_target(b)
	if tg == null:
		b.fire_t = 0.5
		b.aim = Vector2.ZERO
		return
	if not _turned(b, tg):
		return
	var d := _edge(b, tg)
	var musket: bool = b.role == "musket"
	var reload: float = float(B["RELOAD_PISTOL"] if b.pistol else (B["RELOAD_MUSKET"] if musket else B["RELOAD_SHOT"])) * f.staff_load * (1.0 + f.fatigue * 0.004) * (1.0 + 0.45 * rain) * (1.0 - 0.06 * (f.xp - 1)) / f.drill(0.6)
	if how == "salvo":
		# сальву бережуть, доки в зоні не буде бодай половина загону
		# спершу навмання питаємо кожного четвертого
		var can := 0
		for i in range(b.turn % 4, b.n, 4):
			if can_hit(b, b.pos[i], tg, _range(b)):
				can += 1
		if can * 4 < b.n * 0.45:
			b.turn += 1
			b.fire_t = 0.4
			return
		var men := _ready_men(b, tg, 0, b.n)
		var cnt := 0
		for e in men:
			cnt += men[e].size()
		if cnt * 2 < b.n or d > _range(b) * 0.85:
			b.fire_t = 0.4
			return
		b.drill_m = 2
		for e in men:
			_volley(b, e, men[e], _edge(b, e), float(B["SALVO_FEAR"]))
		_spend(b)
		b.fire_t = reload
		f.salvos += 1
		if f.salvos % 4 == 1:
			say(f.side, "%s: сальва!" % f.name)
		return
	var rk: int = b.rank_count()
	if not b.pistol and (f.perks != null or f.counter):
		_drilled(b, tg, rk)
		return
	if not b.pistol:
		# вогонь рядами з місця: хто вистрілив, стає на коліно й заряджає, а наступний б'є понад ним. Далі п'ятого ряду зі строю не стріляють
		# (задні передають заряджені аркебузи вперед, тож темп вогню лишається за всіма рядами)
		var all := rk
		rk = mini(rk, KNEEL_RANKS)
		b.drill_m = 1
		if t - b.last_fire > 14.0:
			b.drill_n = 0
		var r: int = b.turn % rk
		var men := _ready_men(b, tg, r * b.cols, (r + 1) * b.cols)
		for e in men:
			_volley(b, e, men[e], _edge(b, e), 1.0)
			b.spent += 1.0 / (all * men.size())
			b.drill_n = clampi(r + 1, b.drill_n, rk)
		b.turn = (r + 1) % rk
		b.fire_t = reload / all
		if b.spent >= 0.999:
			b.spent -= 1.0
			_spend(b)
		return
	_volley(b, tg, range(mini(b.cols, b.n)), d, 1.0)
	b.countermarch()
	b.fire_t = reload / rk
	b.set_meta("ranks_fired", int(b.get_meta("ranks_fired", 0)) + 1)
	if int(b.get_meta("ranks_fired")) >= rk:
		b.set_meta("ranks_fired", 0)
		_spend(b)


const KNEEL_RANKS := 5
const VOLLEY_RANKS := 3        # без контрмаршу стріляють лише перші ряди, і всі разом
const COUNTER_LOAD := 1.3      # на ходу заряджають довше


func _reload_foot(b) -> float:
	var f = b.f
	return float(B["RELOAD_MUSKET"] if b.role == "musket" else B["RELOAD_SHOT"]) * b.load_k * f.staff_load * (1.0 + f.fatigue * 0.004) * (1.0 + 0.45 * rain) * (1.0 - 0.06 * (f.xp - 1)) / f.drill(0.6)


## Вогонь загонів із доктриною. Контрмарш: перший ряд стріляє і йде назад між шеренгами. Без нього — залп трьох рядів і довга тиша.
func _drilled(b, tg, rk: int) -> void:
	var f = b.f
	var rows := 1 if f.counter else mini(VOLLEY_RANKS, rk)
	b.drill_m = 0 if f.counter else 2
	var men := _ready_men(b, tg, 0, rows * b.cols)
	if men.is_empty():
		b.fire_t = 0.5
		return
	for e in men:
		_volley(b, e, men[e], _edge(b, e), 1.0 if f.counter else 1.3)
	b.spent += float(rows) / rk
	if b.spent >= 0.999:
		b.spent -= 1.0
		_spend(b)
	if f.counter:
		b.fire_t = _reload_foot(b) * (COUNTER_LOAD if f.perks != null else 1.0) / rk
		b.rot_t = t
		if nat == null:
			b.countermarch()
		else:
			b.turn_back = true          # номери бійців ще потрібні залпові: ряд рушить, коли він відгримить
	else:
		b.fire_t = _reload_foot(b)


## Спершу розвернутись до цілі, потім стріляти.
func _turned(b, tg) -> bool:
	b.aim = (tg.c - b.c).normalized()
	b.target_t = t
	if b.role in ["shot", "musket"]:
		return true          # хто не дістає зі свого місця, той мовчить
	var room := 1.05 if b.f.blocks.size() > 1 else 0.65
	if absf(b.face.angle_to(b.aim)) < room:
		return true
	b.fire_t = 0.25
	return false


func _edge(b, tg) -> float:
	return maxf(1.0, b.c.distance_to(tg.c) - minf(tg.hw, tg.hd) - b.hd)


func _volley(b, tg, who: Array, d: float, fear: float) -> void:
	var shooters := who.size()
	var musket: bool = b.role == "musket"
	var rng := _range(b)
	var acc: float = float(B["ACC_PISTOL"] if b.pistol else (B["ACC_MUSKET"] if musket else B["ACC_SHOT"])) * maxf(0.12, 1.0 - 0.9 * d / rng)
	acc *= 1.0 - float(B["SMOKE_BLIND"]) * smoke_between(b.c, tg.c)
	acc *= clampf(1.0 + (height(b.c) - height(tg.c)) * 0.04, 0.8, 1.25)
	if in_forest(tg.c):
		acc *= 0.5
	acc *= 1.0 - 0.45 * rain
	acc *= 1.0 - 0.35 * night
	acc *= 1.0 - cover_at(tg.c + tg.face * tg.hd * 0.9, b.c)
	# рідкий стрій — у нього важче влучити
	acc *= clampf(0.55 + tg.depth() * 0.06, 0.6, 1.25)
	if tg.role == "cav":
		acc *= 1.2
	# вогонь уздовж строю, у фланг
	if side_hit(tg, b) != "front":
		acc *= 1.4
	var dir: Vector2 = (tg.c - b.c).normalized()
	events.append({"k": "volley", "b": b, "count": shooters, "who": who, "dir": dir, "salvo": fear > 1.5})
	_duck(tg, clampf(shooters / 60.0, 0.1, 0.45) * (1.6 if fear > 1.5 else 1.0))
	_ambush(tg.f, b.f)
	b.last_fire = t
	for i in 3:
		var side: Vector2 = Vector2(-dir.y, dir.x) * b.hw * (i - 1) * 0.7
		add_smoke(b.c + side + dir * (b.hd + 3.0), shooters * 0.0022)
	if nat != null:
		# залп тріщить кілька десятих секунди, а не лунає однією миттю
		for i in range(0, who.size(), 10):
			_queue.append([b, tg, who.slice(i, i + 10), fear])
		return
	var hits := 0
	for i in shooters:
		if Dice.r.randf() < acc:
			hits += 1
	for i in hits:
		if tg.n == 0:
			break
		_kill(tg, _pick(tg, b.c), "shot", fear, b.f, Vector3(dir.x, 0, dir.y) * Dice.r.randf_range(0.5, 1.8))
	tg.shake = minf(0.75, tg.shake + float(hits) / maxf(20.0, tg.n) * float(B["SHOT_SHAKE"]) * fear)


var _queue: Array = []          # хто ще має вистрілити

func _fire_queue() -> void:
	var left := maxi(5, _queue.size() / 5)
	while left > 0 and not _queue.is_empty():
		left -= 1
		var q: Array = _queue.pop_front()
		if q[0].n > 0 and q[1].n > 0 and q[0].f.active():
			_bullets(q[0], q[1], q[2], q[3])
	for f in forms:
		if not f.counter:
			continue
		for b in f.blocks:
			if b.turn_back and not _queue.any(func(q): return q[0] == b):
				b.turn_back = false
				b.countermarch()


## Кожен стрілець пускає справжню кулю. Влучність — це розкид: віддаль, глибина строю, пагорб, ліс і свої на шляху
## вирішують самі. Дим не заступає кулю, а заважає цілитись.
func _bullets(b, tg, who: Array, fear: float) -> void:
	var s := PackedFloat32Array()
	var v0: float = float(B["SPEED_BALL_MUSKET"] if b.role == "musket" else (B["SPEED_BALL_PISTOL"] if b.pistol else B["SPEED_BALL_SHOT"]))
	var wob: float = float(B["SPREAD_PISTOL"] if b.pistol else B["SPREAD"]) * (1.0 + float(B["SMOKE_SPREAD"]) * smoke_between(b.c, tg.c)) * (1.0 + b.f.fatigue * 0.006) * (1.0 + float(B["NIGHT_SPREAD"]) * night) * (1.0 - 0.08 * (b.f.xp - 1))
	var pw := float(B["LETHAL_MUSKET"] if b.role == "musket" else (B["LETHAL_PISTOL"] if b.pistol else B["LETHAL"]))
	var up0 := 2.0 if b.pistol else 1.45
	for i in who:
		if i >= b.n or tg.n == 0:
			break
		if Dice.r.randf() < float(B["MISFIRE"]) + 0.45 * rain:
			continue
		var m: int = _pick(tg, b.pos[i])
		if not b.pistol:
			# цілиться лише в того, до кого лінія чиста від своїх
			var tries := 0
			while tries < 5 and not ((tg.pos[m] - b.pos[i]).normalized().dot(b.face) > FIRE_ARC - 0.1 and _clear_line(b, b.pos[i], tg.pos[m], tg)):
				m = _pick(tg, b.pos[i])
				tries += 1
			if tries == 5:
				continue
		var at: Vector2 = tg.pos[m] + tg.drift * (b.pos[i].distance_to(tg.pos[m]) / v0)
		_aim(s, b, b.pos[i], up0, at, 1.0, v0, wob, 0.02, pw, 3 if fear > 1.5 else 0)
	nat.fire(s)


## Навести снаряд: брати вище на стільки, на скільки він упаде, і додати розкид руки.
func _aim(s: PackedFloat32Array, b, from: Vector2, up0: float, at: Vector2, up1: float, v0: float, wob: float, r: float, pw: float, kind: int) -> void:
	var d := from.distance_to(at)
	var y0 := height(from) + up0
	var kd := 0.0009 if kind == 1 else 0.0042           # опір повітря, як у native/src/men.cpp
	var drop := 9.8 / (v0 * v0) * (exp(2.0 * kd * d) - 1.0 - 2.0 * kd * d) / (4.0 * kd * kd)
	var rise := (height(at) + up1 - y0 + drop) / maxf(1.0, d)
	var dir := (at - from).normalized().rotated(Dice.r.randfn(0.0, wob))
	var pitch := rise + Dice.r.randfn(0.0, wob * 0.8)
	var vh := v0 / sqrt(1.0 + pitch * pitch)
	s.append_array([from.x + dir.x * 0.8, y0, from.y + dir.y * 0.8, dir.x * vh, pitch * vh, dir.y * vh, r, pw, b.f.id, b.f.side, kind, -1])


## Перевизначає battle_guns.
func _battery(_b, _dt: float) -> void:
	pass


## Гармата: ядро оре все на своїй лінії. У глибокому строю воно проходить крізь десятки людей.
func _ball(b, from: Vector2, aim: Vector2, dir: Vector2, d: float, light: bool) -> void:
	var reach := d + (12.0 if light else 40.0)
	if nat != null:
		var s := PackedFloat32Array()
		_aim(s, b, from, 1.1, aim, 0.5, 150.0 if light else 170.0, 0.006 + 0.02 * smoke_between(from, aim), 0.25 if light else 0.33, float(B["PLOUGH_NATIVE"]) * (0.8 if light else 1.0), 1)
		nat.fire(s)
		events.append({"k": "cannon", "p": from + dir * 2.5, "to": from + dir * reach, "light": light, "real": true})
		b.last_fire = t
		add_smoke(from + dir * 5.0, 0.12 if light else 0.3)
		return
	events.append({"k": "cannon", "p": from + dir * 2.5, "to": from + dir * reach, "light": light})
	b.last_fire = t
	add_smoke(from + dir * 5.0, 0.12 if light else 0.3)
	var left := 6 if light else 16
	for o in forms:
		if o.side == b.f.side or not o.active():
			continue
		for e in o.blocks:
			if e.n == 0 or seg_dist(e.c, from, from + dir * reach) > Vector2(e.hw, e.hd).length():
				continue
			var hits := 0
			var i: int = e.n - 1
			while i >= 0 and left > 0:
				if i < e.n:
					var v: Vector2 = e.pos[i] - from
					var al := v.dot(dir)
					if al > 0.0 and al < reach and absf(v.cross(dir)) < (1.1 if light else 0.6) and Dice.r.randf() < float(B["PLOUGH"]):
						_kill(e, i, "cannon", 1.6, b.f, Vector3(dir.x, 0, dir.y) * Dice.r.randf_range(3, 8) + Vector3(Dice.r.randf_range(-2, 2), Dice.r.randf_range(2, 6.5), Dice.r.randf_range(-2, 2)))
						hits += 1
						left -= 1
					elif al > 0.0 and al < reach and absf(v.cross(dir)) < 2.4:
						# хто поруч — того відкидає вбік
						e.vel[i] += dir.orthogonal() * signf(v.dot(dir.orthogonal())) * float(B["JOLT_BALL"]) * Dice.r.randf()
				i -= 1
			if hits > 0:
				e.shake = minf(0.7, e.shake + 0.05 + hits * 0.012)


## Картеч: зблизька гармата сипле кулями по всьому фронту. Тонкий стрій страждає не менше за глибокий.
func _canister(b, tg, from: Vector2, dir: Vector2, d: float, light: bool) -> void:
	events.append({"k": "canister", "p": from + dir * 2.5, "dir": dir, "light": light, "d": d})
	b.last_fire = t
	add_smoke(from + dir * 5.0, 0.12 if light else 0.3)
	if nat != null:
		var s := PackedFloat32Array()
		for i in (22 if light else 44):
			_aim(s, b, from, 1.1, from + dir * d, 1.0, 150.0, 0.05, 0.03, float(B["LETHAL_CANISTER"]), 2)
		nat.fire(s)
		return
	var hits := 0
	for i in (9 if light else 16):
		if tg.n > 0 and Dice.r.randf() < 0.62 - d * 0.005:
			_kill(tg, _pick(tg, from), "cannon", 1.5, b.f, Vector3(dir.x, 0, dir.y) * Dice.r.randf_range(2, 5) + Vector3.UP * Dice.r.randf_range(0.5, 2.5))
			hits += 1
	if hits > 0:
		tg.shake = minf(0.8, tg.shake + 0.08 + hits * 0.02)


## Чериньйола: в іспанців злетів у повітря порох.
func _blast() -> void:
	var pb: Dictionary = spec.get("powder_blast", {})
	if blast_done or pb.is_empty() or t < float(pb["t"]):
		return
	blast_done = true
	for f in forms:
		if f.side == int(pb["side"]) and f.is_guns():
			for b in f.blocks:
				b.ammo = 0
				for i in 10:
					if b.n > 4:
						_kill(b, Dice.r.randi() % int(b.n), "cannon", 0.5, null, Vector3(Dice.r.randf_range(-7, 7), Dice.r.randf_range(5, 11), Dice.r.randf_range(-7, 7)))
			for o in forms:
				for x in o.blocks:
					if x.n > 0 and x.c.distance_to(f.c) < 45.0:
						x.knock(f.c, 38.0, Vector2.ZERO, 22.0)
			events.append({"k": "blast", "p": f.c})
			add_smoke(f.c, 1.5)
			say(f.side, "Порох злетів у повітря! Гармат більше нема.")
			for o in forms:
				if o.side == f.side and o != f:
					o.morale -= 5.0

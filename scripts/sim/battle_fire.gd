class_name WarFire
extends WarSystem
## Вогонь: контрмарш рядами, сальва, гармати, дим, що заступає ціль.

func _range(b) -> float:
	var r := _range_flat(b)
	if b.role == "cav":
		return r
	# важить не сама висота, а наскільки ми вищі за землю попереду, куди стріляємо: згори далі, угору ближче
	return r * clampf(1.0 + (war.height(b.c) - war.height(b.c + b.face * r * 0.8)) * 0.014, 0.88, 1.18)


## Де ставати до стрільби. Поруч із мушкетами стоять аркебузи: спиняємось там, де дістануть і вони.
func _stand_range(b) -> float:
	var r := _range(b)
	if b.f.perks != null:
		for x in b.f.blocks:
			if x.role in ["shot", "musket"] and x.n > 0 and x.ammo > 0:
				r = minf(r, _range(x))
	return r


## З чого стріляє частина: за цим словом шукаємо числа в balance.json.
func arm(b) -> String:
	if b.dart:
		return "DART"
	if b.xbow:
		return "BOW"
	if b.carbine:
		return "CARBINE"
	return "PISTOL" if b.pistol else ("MUSKET" if b.role == "musket" else "SHOT")


func _range_flat(b) -> float:
	match b.role:
		"shot": return float(war.B["RANGE_" + arm(b)])
		"cav": return float(war.B["RANGE_" + arm(b)])
		"musket": return float(war.B["RANGE_MUSKET"])
		"gun": return float(war.B["CANISTER" if b.f.shell == 2 else "RANGE_GUN"])
		"lightgun": return float(war.B["CANISTER_LIGHT" if b.f.shell == 2 else "RANGE_LIGHT"])
	return 0.0


## Найкраща видима ціль: ближчі — перші; гармати люблять глибокий стрій. Крізь своїх не стріляємо.
func find_target(b):
	if b.role in ["shot", "musket"]:
		return _find_foot(b)
	var best = null
	var bs := INF
	var rng := _range(b)
	var fw: Vector2 = b.f.face
	var near: float = float(war.B["MIN_RANGE"]) if b.role in ["shot", "musket"] else 0.0
	var arc := 0.55 if b.f.blocks.size() > 1 else -1.1      # формація стріляє вперед, окремий загін — куди розвернеться
	for o in war.forms:
		if o.side == b.f.side or not o.active() or not war.known(o):
			continue
		if b.c.distance_to(o.c) > rng + o.radius:
			continue
		for e in o.blocks:
			if e.n == 0:
				continue
			var d: Vector2 = e.c - b.c
			var l := d.length()
			var edge: float = maxf(1.0, l - minf(e.hw, e.hd))
			if b.role == "cav":
				edge = maxf(1.0, _edge(b, e))      # тією ж міркою, якою спиняються на постріл: інакше стоять і мовчать
			if edge > rng or d.dot(fw) < l * arc:
				continue
			if edge < near:
				continue
			var s := edge
			if b.role == "gun":
				s = l * 0.4 - minf(20.0, e.depth()) * 8.0
			if b.f.target == o:
				s -= 25.0 if b.f.close_in else 70.0      # наказано стріляти саме в нього: ближчий сусід не перебиває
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
	for o in war.forms:
		if o.side == b.f.side or not o.active() or not war.known(o) or b.c.distance_to(o.c) > rng + o.radius + b.hw + b.hd:
			continue
		for e in o.blocks:
			if e.n == 0 or swirl(b, e):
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
		war.refuse(b.f, "набої скінчились")
		return false
	b.mark = e
	b.target = null
	b.fire_t = minf(b.fire_t, 1.5)
	if mark_gap(b, e) > STEP_OUT:
		war.tell(b.f, "%s: стрільці чекають, доки «%s» підійде на постріл" % [b.f.name, e.f.name])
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
		if l <= rng and l >= float(war.B["MIN_RANGE"]) and v.dot(b.face) >= l * FIRE_ARC and _clear_line(b, p, q, e):
			return true
	return false


## Хто йде просто на тебе й уже за кілька кроків — не до ґнота. У бік зчепленому ворогу бити можна й зблизька.
func _on_top(p: Vector2, e) -> bool:
	var d: Vector2 = p - e.c
	var rt := Vector2(-e.face.y, e.face.x)
	var v: Vector2 = p - (e.c + rt * clampf(d.dot(rt), -e.hw, e.hw) + e.face * clampf(d.dot(e.face), -e.hd, e.hd))
	var l := v.length()
	return l < float(war.B["MIN_RANGE"]) and (e.role == "cav" or v.dot(e.face) > l * 0.4)


## Хто з бійців from…to-1 може стріляти: {частина ворога: [номери]}. Спершу по цілі загону, інакше — по кому дістає.
func _ready_men(b, tg, from: int, to: int) -> Dictionary:
	return _ready_of(b, tg, range(from, mini(to, b.n)))


func _ready_of(b, tg, list: Array) -> Dictionary:
	var out := {}
	var rng := _range(b)
	var close: Array = []
	for o in war.forms:
		if o.side != b.f.side and o.active() and o.c.distance_to(b.c) < o.radius + b.hw + b.hd + 10.0:
			for x in o.blocks:
				if x.n > 0 and x.c.distance_to(b.c) < x.hw + x.hd + b.hw + b.hd + 10.0:
					close.append(x)
	for i: int in list:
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
	return e != null and not war.ai_sides[f.side] and f.order == "attack" and not f.close_in and f.target == e.f


## Кінна сутичка, де рубаються й свої: лінія збоку буває чиста, та коні перемішані, і залп косить обох. Без наказу туди не стріляють.
func swirl(b, e) -> bool:
	if e.role != "cav" or not e.f.engaged or bold(b, e):
		return false
	for x in _own_near(b):
		if x.n > 0 and x.role == "cav" and x.f.engaged and x.c.distance_to(e.c) < Vector2(x.hw, x.hd).length() + Vector2(e.hw, e.hd).length():
			return true
	return false


func _clear_line(b, a: Vector2, z: Vector2, e = null) -> bool:
	var wide := 1.06 if b.role in ["shot", "musket"] else 0.85
	if not war.houses.is_empty() and war.house_between(a, z):
		return false
	if war.fort.on and war.fort.shuts(a, z, b.role in ["gun", "lightgun"]):
		return false
	var l := a.distance_to(z)
	for x in _own_near(b):
		if x.n > 0 and a.distance_to(x.c) < l + x.hw + x.hd and war.blocks_line(x, a, z, wide):
			if _over(b, a, z, x):
				b.over_t = war.t
				continue
			if bold(b, e) and a.distance_to(x.c) - Vector2(x.hw, x.hd).length() * 0.7 > MUZZLE:
				continue
			return false
	return true


## Чи пройде постріл понад головами своїх (x), що стоять нижче: рахуємо справжній шлях кулі над кожним краєм їхнього строю.
## Запас росте з відстанню: куля летить не за лінійкою, а розкид руки однаковий у всіх.
func _over(b, a: Vector2, z: Vector2, x) -> bool:
	var ya: float = war.height(a) + (1.1 if b.role in ["gun", "lightgun"] else 1.45)
	var yz: float = war.height(z) + 1.0
	if ya - yz < 1.5:
		return false
	var l := a.distance_to(z)
	var ax := (z - a) / maxf(l, 0.1)
	var mid: float = (x.c - a).dot(ax)
	var half: float = x.hw * absf(ax.cross(x.face)) + x.hd * absf(ax.dot(x.face)) + 0.5
	for d: float in [maxf(0.0, mid - half), clampf(mid, 0.0, l), minf(l, mid + half)]:
		var k := d / maxf(l, 0.1)
		var y := lerpf(ya, yz, k) + 4.9 * d * (l - d) / 48000.0
		if y < war.height(a + ax * d) + (2.6 if x.role == "cav" else 1.8) + 0.25 + d * 0.027:
			return false
	return true


## Скільки ще рядів бачить ціль понад плечима передніх: схил під ногами має бути крутіший за лінію пострілу.
func tiers(b, tg) -> int:
	var dir: Vector2 = (tg.c - b.c).normalized()
	var r: float = maxf(3.0, b.hd)
	var slope: float = (war.height(b.c - dir * r) - war.height(b.c + dir * r)) / (2.0 * r)
	var sight: float = (war.height(b.c) + 0.45 - war.height(tg.c)) / maxf(10.0, b.c.distance_to(tg.c))
	return clampi(int((slope - sight) / 0.05), 0, 3)


var _own := {}          # частина → [коли порахували, свої довкола]: лінію вогню питають сотні разів за тик

func _own_near(b) -> Array:
	var q: Array = _own.get(b, [])
	if not q.is_empty() and war.t - float(q[0]) < 0.2 and war.t >= float(q[0]):
		return q[1]
	var r := _range(b) + 12.0
	var out: Array = []
	for o in war.forms:
		if o.side == b.f.side and o.active():
			for x in o.blocks:
				if x != b and x.n > 0 and x.c.distance_to(b.c) < r + x.hw + x.hd + b.hw:
					out.append(x)
	_own[b] = [war.t, out]
	return out


func _shoot(b, dt: float) -> void:
	if b.role in ["gun", "lightgun"]:
		if b.n > 0:
			war.battery._battery(b, dt)
		return
	if b.n == 0 or b.ammo <= 0:
		return
	if b.pistol:
		war.riders.shoot(b, dt)
		return
	b.fire_t -= dt
	if b.fire_t > 0.0:
		return
	var f = b.f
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
	if b.xbow:
		how = "loose"          # арбалет не любить черги: перший залп разом, далі хто коли зарядив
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
	var reload := _reload(b)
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
			_volley(b, e, men[e], _edge(b, e), float(war.B["SALVO_FEAR"]))
		war.skirmish._spend(b)
		b.fire_t = reload
		f.salvos += 1
		if f.salvos % 4 == 1:
			war.tell(f, "%s: сальва!" % f.name)
		return
	if how == "loose":
		_loose(b, tg, reload)
		return
	var rk: int = b.rank_count()
	if f.perks != null or f.counter:
		_drilled(b, tg, rk)
		return
	# вогонь рядами з місця: хто вистрілив, стає на коліно й заряджає, а наступний б'є понад ним. Далі п'ятого ряду зі строю не стріляють
	# (задні передають заряджені аркебузи вперед, тож темп вогню лишається за всіма рядами)
	var all := rk
	rk = mini(rk, KNEEL_RANKS + tiers(b, tg))
	b.drill_m = 1
	if war.t - b.last_fire > 14.0:
		b.drill_n = 0
	var r: int = b.turn % rk
	if r == 0:
		if not _in_step(b):
			return
		b.drill_n = 0
		b.wave_t = war.t
	var men := _ready_men(b, tg, r * b.cols, (r + 1) * b.cols)
	for e in men:
		_volley(b, e, men[e], _edge(b, e), 1.0)
		b.spent += 1.0 / (all * men.size())
		b.drill_n = clampi(r + 1, b.drill_n, rk)
	b.turn = (r + 1) % rk
	# ряд за рядом котиться хвиля, а тоді всі разом заряджають: темп одного бійця той самий, міняється лише ритм
	var gap := minf(float(war.B["WAVE_GAP"]), reload / all)
	b.fire_t = gap if b.turn > 0 else maxf(gap, reload * rk / all - gap * (rk - 1))
	if b.turn == 0:
		b.target_t = war.t + b.fire_t      # заряджають, та цілі не забули
	if b.spent >= 0.999:
		b.spent -= 1.0
		war.skirmish._spend(b)


## Арбалетники: стоять розсипом. Коли всі набиті — перший залп разом, далі кожен стріляє, щойно наклав болт: рівна мжичка замість хвиль.
const LOOSE_GAP := 0.6

func _loose(b, tg, reload: float) -> void:
	b.drill_m = 2
	b.fire_t = LOOSE_GAP
	if b.cock.size() < b.n:
		b.cock.resize(b.n0)
	var list: Array = range(b.n).filter(func(i): return b.cock[i] <= war.t)
	if list.is_empty():
		return
	var men := _ready_of(b, tg, list)
	if list.size() >= b.n * 0.9:
		# усі напоготові: чекають, доки дістане бодай половина, але не довше за кілька секунд
		var can := 0
		for e in men: can += men[e].size()
		if can * 2 < b.n and b.wait_t < 4.0:
			b.wait_t += LOOSE_GAP
			return
	b.wait_t = 0.0
	for e in men:
		_volley(b, e, men[e], _edge(b, e), 1.0)
		for i: int in men[e]:
			b.cock[i] = war.t + reload * Dice.r.randf_range(0.8, 1.25)
		b.spent += float(men[e].size()) / b.n
	if b.spent >= 0.999:
		b.spent -= 1.0
		war.skirmish._spend(b)


const KNEEL_RANKS := 5
const VOLLEY_RANKS := 3        # без контрмаршу стріляють лише перші ряди, і всі разом
const COUNTER_LOAD := 1.3      # на ходу заряджають довше


## Скільки секунд один боєць заряджає: зброя, капітан, втома, дощ, досвід і муштра.
func _reload(b) -> float:
	var f = b.f
	var base: float = war.B["RELOAD_" + arm(b)]
	return base * b.load_k * f.staff_load * (1.0 + f.fatigue * 0.004) * (1.0 if b.xbow or b.dart else 1.0 + float(war.B["RELOAD_RAIN"]) * war.rain) * (1.0 - 0.06 * (f.xp - 1)) / f.drill(0.6)


## Рукави однієї формації стріляють разом: хто зарядив раніше, чекає на решту, але не довше за WAVE_WAIT.
## Контрмарш так не робить: там вогонь рівний і безперервний.
func _in_step(b) -> bool:
	var late := false
	for x in b.f.blocks:
		if x == b or not x.role in ["shot", "musket"] or x.n == 0 or x.ammo <= 0 or x.contact or x.blade or x.react != "":
			continue
		if war.t - x.wave_t < float(war.B["WAVE_GAP"]):
			b.wait_t = 0.0
			return true          # сусід уже почав
		if war.t - x.last_fire < 40.0 and x.fire_t > 0.2 and x.fire_t < float(war.B["WAVE_WAIT"]):
			late = true
	if late and b.wait_t < float(war.B["WAVE_WAIT"]):
		b.fire_t = 0.15
		b.wait_t += 0.15
		b.target_t = war.t
		return false
	b.wait_t = 0.0
	return true


## Вогонь загонів із доктриною. Контрмарш: перший ряд стріляє і йде назад між шеренгами. Без нього — залп трьох рядів і довга тиша.
func _drilled(b, tg, rk: int) -> void:
	var f = b.f
	# у контрмарші голландці міняються по ряду, пізня терція — по три ("file"): рідше, зате важче.
	# Та не більше половини рядів: порідів рукав — на зміну має виходити заряджений ряд, а не той, що сам щойно стріляв
	var rows := mini(int(f.def.get("file", 1)), maxi(1, rk / 2)) if f.counter else mini(VOLLEY_RANKS + tiers(b, tg), rk)      # на схилі задні бачать понад передніми
	b.vol_n = rows
	if rows > 1:
		if not _in_step(b):
			return
		b.wave_t = war.t
	b.drill_m = 0 if rows == 1 else 2
	var men := _ready_men(b, tg, 0, rows * b.cols)
	if men.is_empty():
		b.fire_t = 0.5
		return
	for e in men:
		_volley(b, e, men[e], _edge(b, e), 1.0 if rows == 1 else 1.3)
	b.spent += float(rows) / rk
	if b.spent >= 0.999:
		b.spent -= 1.0
		war.skirmish._spend(b)
	if f.counter:
		b.fire_t = _reload(b) * (COUNTER_LOAD if f.perks != null else 1.0) * rows / rk
		b.rot_t = war.t
		b.turn_back = true          # номери бійців ще потрібні залпові: ряд рушить, коли він відгримить
	else:
		b.fire_t = _reload(b)


## Спершу розвернутись до цілі, потім стріляти.
func _turned(b, tg) -> bool:
	b.aim = (tg.c - b.c).normalized()
	b.target_t = war.t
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
	var rng := _range(b)
	var acc: float = float(war.B["ACC_" + arm(b)]) * maxf(0.12, 1.0 - 0.9 * d / rng)
	acc *= 1.0 - float(war.B["SMOKE_BLIND"]) * war.smoke_between(b.c, tg.c)
	acc *= clampf(1.0 + (war.height(b.c) - war.height(tg.c)) * 0.04, 0.8, 1.25)
	if war.in_forest(tg.c):
		acc *= 0.5
	acc *= 1.0 - float(war.B["ACC_RAIN"]) * war.rain
	acc *= 1.0 - 0.35 * war.night
	acc *= 1.0 - war.cover_at(tg.c + tg.face * tg.hd * 0.9, b.c)
	# рідкий стрій — у нього важче влучити
	acc *= clampf(0.55 + tg.depth() * 0.06, 0.6, 1.25)
	if tg.role == "cav":
		acc *= 1.2
	# вогонь уздовж строю, у фланг
	if war.side_hit(tg, b) != "front":
		acc *= 1.4
	var dir: Vector2 = (tg.c - b.c).normalized()
	war.events.append({"k": "volley", "b": b, "count": shooters, "who": who, "dir": dir, "salvo": fear > 1.5})
	war.mood._duck(tg, clampf(shooters / 60.0, 0.1, 0.45) * (1.6 if fear > 1.5 else 1.0) * (0.5 if b.xbow or b.dart else 1.0))      # стріли не гримлять
	war.land._ambush(tg.f, b.f)
	b.last_fire = war.t
	if war.t - b.over_t < 0.2 and not b.over_said:
		b.over_said = true
		war.tell(b.f, "%s: б'ють згори, понад головами своїх" % b.f.name)
	for i in 0 if b.xbow or b.dart else 3:
		var side: Vector2 = Vector2(-dir.y, dir.x) * b.hw * (i - 1) * 0.7
		war.add_smoke(b.c + side + dir * (b.hd + 3.0), shooters * 0.0022)
	# залп тріщить кілька десятих секунди, а не лунає однією миттю
	for i in range(0, who.size(), 10):
		_queue.append([b, tg, who.slice(i, i + 10), fear])


var _queue: Array = []          # хто ще має вистрілити

func _fire_queue() -> void:
	var left := maxi(5, _queue.size() / 5)
	while left > 0 and not _queue.is_empty():
		left -= 1
		var q: Array = _queue.pop_front()
		if q[0].n > 0 and q[1].n > 0 and q[0].f.active():
			_bullets(q[0], q[1], q[2], q[3])
	for f in war.forms:
		if not f.counter:
			continue
		for b in f.blocks:
			if b.turn_back and not _queue.any(func(q): return q[0] == b):
				b.turn_back = false
				for i in maxi(1, int(b.vol_n)):          # скільки рядів стріляло, стільки й іде назад
					b.countermarch()


## Кожен стрілець пускає справжню кулю. Влучність — це розкид: віддаль, глибина строю, пагорб, ліс і свої на шляху
## вирішують самі. Дим не заступає кулю, а заважає цілитись.
const TRIES := 9

## Скільки пострілів не вийде: ґніт і порох мокнуть.
func misfire() -> float:
	return float(war.B["MISFIRE"]) + float(war.B["MISFIRE_RAIN"]) * war.rain


func _bullets(b, tg, who: Array, fear: float) -> void:
	var s := PackedFloat32Array()
	var v0: float = float(war.B["SPEED_BALL_" + arm(b)])
	var wob: float = float(war.B.get("SPREAD_" + arm(b), war.B["SPREAD"])) * (1.0 + float(war.B["SMOKE_SPREAD"]) * (b.haze if b.carbine else war.smoke_between(b.c, tg.c))) * (1.0 + b.f.fatigue * 0.006) * war.riders.wobble(b) * (1.0 + float(war.B["NIGHT_SPREAD"]) * war.night) * (1.0 - 0.08 * (b.f.xp - 1))
	var pw := float(war.B.get("LETHAL_" + arm(b), war.B["LETHAL"]))
	if (b.xbow or b.dart) and tg.role == "cav" and tg.heft >= 0.9:
		pw *= float(war.B["BOW_PLATE"])          # болт об лати
	var up0 := 2.0 if b.pistol else 1.45
	for i in who:
		if i >= b.n or tg.n == 0:
			break
		if Dice.r.randf() < (float(war.B["MISFIRE_BOW"]) if b.xbow or b.dart else misfire()):
			continue
		var m: int = war.combat._pick(tg, b.pos[i])
		if not b.pistol:
			# цілиться лише в того, до кого лінія чиста від своїх
			var tries := 0
			while tries < TRIES and not ((tg.pos[m] - b.pos[i]).normalized().dot(b.face) > FIRE_ARC - 0.1 and _clear_line(b, b.pos[i], tg.pos[m], tg)):
				# найближчий стоїть біля самих наших пік, і лінія до нього закрита: шукає далі по строю
				m = war.combat._pick(tg, b.pos[i]) if tries < 2 else Dice.r.randi() % int(tg.n)
				tries += 1
			if tries == TRIES:
				continue
		var at: Vector2 = tg.pos[m] + tg.drift * (b.pos[i].distance_to(tg.pos[m]) / v0)
		_aim(s, b, b.pos[i], up0, at, 1.0, v0, wob, 0.02, pw, 3 if fear > 1.5 else 0)
	war.nat.fire(s)


## Навести снаряд: брати вище на стільки, на скільки він упаде, і додати розкид руки.
func _aim(s: PackedFloat32Array, b, from: Vector2, up0: float, at: Vector2, up1: float, v0: float, wob: float, r: float, pw: float, kind: int) -> void:
	var d := from.distance_to(at)
	var y0 := war.height(from) + up0
	var kd := 0.0009 if kind == 1 else 0.0042           # опір повітря, як у native/src/men.cpp
	var drop := 9.8 / (v0 * v0) * (exp(2.0 * kd * d) - 1.0 - 2.0 * kd * d) / (4.0 * kd * kd)
	var rise := (war.height(at) + up1 - y0 + drop) / maxf(1.0, d)
	var dir := (at - from).normalized().rotated(Dice.r.randfn(0.0, wob))
	var pitch := rise + Dice.r.randfn(0.0, wob * 0.8)
	var vh := v0 / sqrt(1.0 + pitch * pitch)
	s.append_array([from.x + dir.x * 0.8, y0, from.y + dir.y * 0.8, dir.x * vh, pitch * vh, dir.y * vh, r, pw, b.f.id, b.f.side, kind, b.job if b.pistol else -1])      # вершники стріляють крізь свої ряди: між кіньми місця досить


## Гармата: ядро оре все на своїй лінії. У глибокому строю воно проходить крізь десятки людей.
func _ball(b, from: Vector2, aim: Vector2, dir: Vector2, d: float, light: bool, tight := 1.0, up := 0.5) -> void:
	var reach := d + (12.0 if light else 40.0)
	var s := PackedFloat32Array()
	_aim(s, b, from, 1.1, aim, up, 150.0 if light else 170.0, 0.006 + 0.02 * war.smoke_between(from, aim), 0.25 if light else 0.33, float(war.B["PLOUGH_NATIVE"]) * tight * (0.8 if light else 1.0), 1)
	war.nat.fire(s)
	war.events.append({"k": "cannon", "p": from + dir * 2.5, "to": from + dir * reach, "light": light, "real": true})
	b.last_fire = war.t
	war.add_smoke(from + dir * 5.0, 0.12 if light else 0.3)


## Картеч: зблизька гармата сипле кулями по всьому фронту. Тонкий стрій страждає не менше за глибокий.
func _canister(b, tg, from: Vector2, dir: Vector2, d: float, light: bool) -> void:
	war.events.append({"k": "canister", "p": from + dir * 2.5, "dir": dir, "light": light, "d": d})
	b.last_fire = war.t
	war.add_smoke(from + dir * 5.0, 0.12 if light else 0.3)
	var s := PackedFloat32Array()
	for i in (22 if light else 44):
		_aim(s, b, from, 1.1, from + dir * d, 1.0, 150.0, 0.05, 0.03, float(war.B["LETHAL_CANISTER"]), 2)
	war.nat.fire(s)


## Чериньйола: в іспанців злетів у повітря порох.
func _blast() -> void:
	var pb: Dictionary = war.spec.get("powder_blast", {})
	if war.blast_done or pb.is_empty() or war.t < float(pb["t"]):
		return
	war.blast_done = true
	for f in war.forms:
		if f.side == int(pb["side"]) and f.is_guns():
			for b in f.blocks:
				b.ammo = 0
				for i in 10:
					if b.n > 4:
						war.combat._kill(b, Dice.r.randi() % int(b.n), "cannon", 0.5, null, Vector3(Dice.r.randf_range(-7, 7), Dice.r.randf_range(5, 11), Dice.r.randf_range(-7, 7)))
			for o in war.forms:
				for x in o.blocks:
					if x.n > 0 and x.c.distance_to(f.c) < 45.0:
						x.knock(f.c, 38.0, Vector2.ZERO, 22.0)
			war.events.append({"k": "blast", "p": f.c})
			war.add_smoke(f.c, 1.5)
			war.tell(f, "Порох злетів у повітря! Гармат більше нема.")
			for o in war.forms:
				if o.side == f.side and o != f:
					o.unnerve(5.0, "powder")

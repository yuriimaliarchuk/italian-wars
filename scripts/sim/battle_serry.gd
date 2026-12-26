class_name WarSerry
extends WarSystem
## Похідний і зімкнений стрій пік. b.serr: 0 — похідний, 1 — зімкнений плече до плеча.
##   похідний — іде швидко, легко повертає, ядро вбиває менше; та в тиску слабкий, і кінь проскочить між піками;
##   зімкнений — тисне й спиняє кінноту, але повзе, втомлюється, не біжить, повертає поволі, і кожне ядро бере більше людей.
## Піки змикаються самі, коли ворог близько (f.serry = 0), та гравець може наказати раніше (1) або заборонити (−1).
## Змикаються SERRY_TIME секунд, у сутичці — ще повільніше, тож кіннота з розгону встигає раніше за самих.
## Школи різняться: ключ serry у _pikes (formations.json) — час, крок, тиск, опір коням.

## На початку бою всі в похідному строю, крім каре й стіни.
func muster() -> void:
	for f in war.forms:
		for b in f.blocks:
			if b.role == "pike" and _solid(f, b):
				b.serr = 1.0
			if b.role == "pike" and b.placed and not b.layout.has("hollow"):
				_tighten(b)
				_follow(f, b)
				b.snap()
		for b in f.blocks:
			if b.tuck != 0.0 or b.tuck_y != 0.0:
				b.snap()


const SLOW := {true: 0.25, false: 1.0}      # у дотику з ворогом шикуватись ніколи


func step(f, dt: float) -> void:
	if f.is_cav() or f.is_guns():
		return
	# плече до плеча з наставленою пікою довго не простоїш: хто зімкнувся зарано, прийде до бою стомлений
	if not f.engaged and not f.md().get("serried", false):
		f.fatigue = minf(100.0, f.fatigue + maxf(0.0, share(f)) * float(war.B["SERRY_TIRE"]) * dt)
	if share(f) < 0.0:
		_untuck(f, dt)
		return
	var want := -1.0
	for b in f.blocks:
		if b.role != "pike" or b.n == 0:
			continue
		if want < 0.0:
			want = 1.0 if _want(f, dt) else 0.0
			f.serry_on = want > 0.0
		var s: Array = school(b)
		var was: float = b.serr
		# каре й стіна вже зімкнені самим шикуванням; доки перешиковуються, рядів не змикають
		if b.layout.has("hollow"):
			b.serr = want if b.ev_left <= b.n * 0.1 else b.serr
		elif b.ev_left <= b.n * 0.1:
			b.serr = move_toward(b.serr, want, dt * f.drill(1.2) * SLOW[b.contact] / (float(war.B["SERRY_TIME"]) * float(s[0])))
		if b.serr != was:
			_tighten(b)
			if b.serr == 1.0 and f.serry == 1:
				war.say(f.side, "%s: зімкнулись" % f.name)
		_follow(f, b)
		# хто перешиковується, за те вже платить у battle_evolve: вдруге за похідний стрій не караємо
		b.j_hold = lerpf(float(war.B["OPEN_HOLD"]), float(s[3]), b.serr if b.ev_left <= b.n * 0.1 else 1.0)


## Місця підтягуються поволі, і люди йдуть за ними. Порожнистий квадрат лишає свою середину: там стоять інші.
func _tighten(b) -> void:
	if b.layout.has("hollow") or b.placed == false:
		return
	var sp: float = lerpf(float(war.B["OPEN_STEP"]), float(war.B["SERRY_STEP"]), b.serr)
	var spy: float = lerpf(float(war.B["OPEN_RANK"]), float(war.B["SERRY_STEP"]), b.serr)
	var k := Vector2(sp / b.sp, spy / b.spy)
	b.sp = sp
	b.spy = spy
	b.hw *= k.x
	b.hd *= k.y
	b.slots = Transform2D(0.0, k, 0.0, Vector2.ZERO) * b.slots


## Піки стягнулись — рукави обабіч підходять слідом, щоб між ними не лишилось щілини для коней.
func _follow(f, core) -> void:
	if f.blocks.filter(func(b): return b.role == "pike").size() != 1 or core.layout.has("hollow"):
		return
	var gap: float = core.hw * (core.SPACING["pike"] / core.sp - 1.0)
	var back: float = core.hd * (float(war.B["OPEN_RANK"]) / core.spy - 1.0)      # квадрат став мілкіший — ті, хто за ним чи перед ним, теж підходять
	for b in f.blocks:
		if b != core:
			b.tuck_y = -signf(b.off.y - core.off.y) * back if absf(b.off.y - core.off.y) > core.hd * 0.9 and absf(b.off.x - core.off.x) < core.hw * 0.8 else 0.0
			b.tuck = -signf(b.off.x) * gap if absf(b.off.x - core.off.x) > core.hw * 0.8 else 0.0


## Пік у загоні більше нема (розійшлись або полягли) — рукавам нема до чого тулитись.
func _untuck(f, dt: float) -> void:
	for b in f.blocks:
		if b.tuck == 0.0 and b.tuck_y == 0.0:
			continue
		if f.blocks.size() == 1:
			f.c += f.right() * b.tuck + f.face * b.tuck_y      # лишився сам — центр загону там, де він стоїть
			b.tuck = 0.0
			b.tuck_y = 0.0
		else:
			b.tuck = move_toward(b.tuck, 0.0, 0.5 * dt)
			b.tuck_y = move_toward(b.tuck_y, 0.0, 0.5 * dt)


func school(b) -> Array:
	return b.style.get("serry", [1.0, 0.75, 1.0, 1.0])


## Каре, їжак і «стіна» зімкнені самим шикуванням.
func _solid(f, b) -> bool:
	return b.allround or f.md().get("serried", false)


func _want(f, dt: float) -> bool:
	if f.routed or f.evading or f.breaking:
		return false
	if f.blocks.any(func(b): return b.role == "pike" and _solid(f, b)):
		return true
	if f.serry != 0:
		return f.serry > 0
	f.serry_t = maxf(0.0, f.serry_t - dt)
	if f.blocks.any(func(b): return b.role == "pike" and b.contact) or danger(f):
		f.serry_t = float(war.B["SERRY_CALM"])
	return f.serry_t > 0.0


## Чи час змикатись: кіннота скаче сюди або піхота вже за кілька кроків.
func danger(f) -> bool:
	if (war.ticks + f.id) % 4 != 0:
		return false
	if war.react._cav_close(f) != null:
		return true
	if f.order == "move":
		return false          # наказано йти — йдуть; зімкнуться, коли зчепляться
	for o in war.forms:
		if o.side == f.side or not o.active() or o.is_cav() or o.is_guns() or o.core_role() == "" or not war.known(o):
			continue
		if o.c.distance_to(f.c) - f.blocks[0].hd - o.blocks[0].hd < float(war.B["SERRY_FOOT"]) * (0.8 + 0.2 * f.xp):      # досвідчені починають раніше
			return true
	return false


## Наскільки зімкнена основа: 0…1, а без пік −1.
func share(f) -> float:
	for b in f.blocks:
		if b.role == "pike" and b.n > 0:
			return b.serr
	return -1.0


func pace(f) -> float:
	var k := 1.0
	for b in f.blocks:
		if b.role == "pike" and b.n > 0 and not b.allround and not f.md().get("serried", false):
			k = minf(k, lerpf(1.0, float(school(b)[1]), b.serr))
	return k


func turn(f) -> float:
	return lerpf(1.0, float(war.B["SERRY_TURN"]), maxf(0.0, share(f)))


func press(b) -> float:
	return lerpf(float(war.B["OPEN_PUSH"]), float(school(b)[2]), b.serr) if b.role == "pike" else 1.0


func ball(b) -> float:
	return lerpf(float(war.B["OPEN_BALL"]), float(war.B["SERRY_BALL"]), b.serr) if b.role == "pike" else 1.0


## Наказ гравця: 0 — самі, 1 — зімкнутись зараз, −1 — не змикатись.
func order_serry(f, v: int) -> void:
	if f.active():
		f.serry = clampi(v, -1, 1)
		f.serry_t = 0.0

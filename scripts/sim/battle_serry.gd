class_name WarSerry
extends WarSystem
## Похідний і зімкнений стрій пік. b.serr: 0 — похідний, 1 — зімкнений плече до плеча.
##   похідний — іде швидко, легко повертає, ядро вбиває менше; та в тиску слабкий, і кінь проскочить між піками;
##   зімкнений — тисне й спиняє кінноту, але повзе, втомлюється, не біжить, повертає поволі, і кожне ядро бере більше людей.
## Піки змикаються самі, коли ворог близько. Кнопки нема (30.12.2026): на замірах вона не давала нічого понад це.
## f.serry (1 — зімкнутись, −1 — не змикатись) лишився для старих записів бою й перевірок.
## Змикаються SERRY_TIME секунд, у сутичці — ще повільніше, тож кіннота з розгону встигає раніше за самих.
## Школи різняться: ключ serry у _pikes (formations.json) — час, крок, тиск, опір коням.

## На початку бою всі в похідному строю, крім каре.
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


const HALT_CALM := 3.5      # стільки секунд без загрози — і йдуть далі
const HALT_FAR := 90.0      # з якої віддалі (від краю до краю) кінноту вже зустрічають стоячи

## Наказано йти, а попереду коні. Піки, що йдуть, тримають угору, і кіннота їх топче, хоч би як зімкнені були
## (30.12.2026: терція втрачала 40 %, стоячи — 1 %). Тож спиняються, відбиваються, а тоді йдуть далі, куди наказано.
## Наказ не зникає, лише чекає. Бігом (R чи подвійне клацання) — йдуть попри все. Комп'ютер спиняється сам (battle_ai).
func _halt_march(f, dt: float) -> void:
	if f.halted.is_empty():
		if f.order != "move" or f.run or f.engaged or f.evading or f.breaking or f.pull or war.ai_sides[f.side] or war.phase.deploying or share(f) < 0.0 or f.merge_to != null:
			return
		if f.c.distance_to(f.dest) < 6.0 or (war.ticks + f.id) % 4 != 0:
			return
		var o = _riders_at(f)
		if o == null:
			return
		var keep := [f.dest, f.dest_face, f.path]
		f.path = []
		war.order_hold(f)
		f.dest_face = (o.c - f.c).normalized() if absf(f.face.angle_to(o.c - f.c)) < 1.2 else f.face
		f.halted = keep
		f.halted_t = HALT_CALM
		war.tell(f, "%s: кіннота! Спинились, піки вперед" % f.name)
		return
	if f.order != "hold" or f.routed:       # новий наказ сильніший за старий
		f.halted = []
		return
	if f.engaged or _riders_at(f) != null:
		f.halted_t = HALT_CALM
	f.halted_t -= dt
	if f.halted_t <= 0.0 or f.run:
		var go: Array = f.halted
		var fast: bool = f.run
		f.halted = []
		war.order_move(f, go[0], go[1], fast)
		f.path = go[2]
		if not fast:
			war.tell(f, "%s: коней нема, йдемо далі" % f.name)


## Ворожа кіннота, що скаче просто сюди: не повз нас і не караколлю.
func _riders_at(f):
	for o in war.forms:
		if o.side == f.side or not o.active() or not o.is_cav() or o.is_gen or not war.known(o) or o.caracoles() and not o.close_in:
			continue
		var v: Vector2 = f.c - o.c
		var gap: float = v.length() - f.body - o.body * 0.6
		if gap > HALT_FAR or o.moved < 0.3:          # хто стоїть, той не загроза: інакше чекали б його вічно
			continue
		if o.face.dot(v.normalized()) > 0.6 and absf(o.face.cross(v)) < f.body + o.body * 0.8:
			return o
	return null


const SLOW := {true: 0.25, false: 1.0}      # у дотику з ворогом шикуватись ніколи


func step(f, dt: float) -> void:
	if f.is_cav() or f.is_guns():
		return
	_halt_march(f, dt)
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
				war.tell(f, "%s: зімкнулись" % f.name)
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


## Каре й їжак зімкнені самим шикуванням.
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

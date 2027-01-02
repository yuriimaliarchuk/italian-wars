class_name WarRiders
extends WarSystem
## Вершники, що стріляють із сідла: набиті пістолі, постріл на ходу й три манери.
##   caracole без карабіна (рейтари) — рухома караколь: колона йде риссю, ряд за рядом стріляє й від'їздить назад, а розрядивши все, загін відходить набивати;
##   caracole з карабіном чи арбалетом (легкі) — наскок: під'їхали чвалом, вистрілили всі, зникли; женуть їх — стріляють назад, через круп;
##   dash (кірасири, шведи) — залп і палаш: пістолі розряджають за кілька кроків до удару.
## Скільки пострілів кожен має напохваті — ключ "arms" у частині. Набивають весь час, поки не рубаються: на ходу вдвічі повільніше.

const GAP := 1.0               # за скільки секунд наступний ряд караколі
const RAID_GAP := 0.35         # …і наскоку: стріляють майже всі разом
const DASH := 15.0             # за скільки метрів до ворога кірасири розряджають пістолі
const SURE := 0.72             # з якої частки дальності починає наскок
const SHAKY := 1.3             # у скільки разів ширший розкид із сідла на ходу
const BACKWARD := 1.7          # …і назад, через круп
const AWAY := 75.0             # куди відходять набивати від тих, хто не стріляє
const AWAY_SHOT := 112.0       # …і від тих, хто стріляє


func full(b) -> int:
	return mini(b.arms, b.ammo) * b.rank_count()


## Скільки рядів ще має чим стріляти, не набиваючи. Спершу — всі й повністю.
func ready(b) -> int:
	if b.loaded < 0:
		b.loaded = full(b)
	return mini(b.loaded, full(b))


func _load(b, dt: float) -> void:
	var top := full(b)
	b.loaded = ready(b)
	if b.contact or b.loaded >= top or war.t - b.last_fire < 1.0:
		return
	b.load_p += dt * (1.0 if b.f.moved <= 0.8 else 0.7)
	var need: float = war.fire._reload(b)
	if b.load_p >= need:
		b.load_p -= need
		b.loaded = mini(top, b.loaded + b.rank_count())


func _spent(b, ranks: int) -> void:
	b.loaded = maxi(0, b.loaded - ranks)
	b.fired += ranks
	if b.fired >= b.rank_count():
		b.fired = 0
		war.skirmish._spend(b)


## Щотику для кожної частини вершників із вогнепальною зброєю чи арбалетом.
func shoot(b, dt: float) -> void:
	_load(b, dt)
	b.fire_t -= dt
	if b.fire_t > 0.0 or b.loaded <= 0:
		return
	var f = b.f
	if b.contact:
		b.fire_t = 1.0
		return
	var how: String = f.md()["fire"]
	if how == "dash":
		_dash(b)
		return
	if not f.fire or how != "caracole" or b.order < 0.15:
		b.fire_t = 0.3
		return
	var tg = war.fire.find_target(b)
	if tg == null:
		b.fire_t = 0.25
		b.aim = Vector2.ZERO
		return
	b.aim = (tg.c - b.c).normalized()
	b.target_t = war.t
	var off := absf(b.face.angle_to(b.aim))
	b.back_shot = f.evading and b.carbine and off > 1.9
	if off > (1.0 if b.carbine else 0.65) and not b.back_shot:
		b.fire_t = 0.15
		return
	var rk: int = b.rank_count()
	var d: float = war.fire._edge(b, tg)
	# на скаку здалеку не влучиш: легкі бережуть постріл, доки не під'їдуть, — хіба ворог сам летить на них
	if b.carbine and not b.back_shot and d > war.fire._range(b) * SURE and b.turn % rk == 0 and f.order == "attack" and not (tg.f.order == "attack" and tg.f.target == f):
		b.fire_t = 0.1
		return
	if b.carbine:
		var r: int = b.turn % rk
		if war.t - b.last_fire > 3.0:
			b.haze = war.smoke_between(b.c, tg.c)
		war.fire._volley(b, tg, range(mini(r * b.cols, b.n), mini((r + 1) * b.cols, b.n)), d, 1.0)
		b.turn = (r + 1) % rk
		b.fire_t = RAID_GAP
	else:
		war.fire._volley(b, tg, range(mini(b.cols, b.n)), d, 1.0)
		b.countermarch()
		b.fire_t = GAP
	_spent(b, 1)


## Залп і палаш: передній ряд розряджає пістолі впритул, на скаку, і врубуються, доки дим не розійшовся.
func _dash(b) -> void:
	var f = b.f
	b.fire_t = 0.05
	if not f.fire or f.order != "attack" or not f.close_in or f.moved < 0.5 or f.target == null or not f.target.active():
		return
	var tg = f.tpart
	if tg == null or tg.n == 0:
		for e in f.target.blocks:
			if e.n > 0 and (tg == null or e.c.distance_squared_to(b.c) < tg.c.distance_squared_to(b.c)):
				tg = e
	var d: float = war.ai._gap(tg, b.c + b.face * b.hd)
	if d > DASH or absf(b.face.angle_to(tg.c - b.c)) > 0.8:
		return
	b.target = tg
	war.fire._volley(b, tg, range(mini(b.cols, b.n)), maxf(1.0, d), 1.0)
	# розрядили — і забули: доки не від'їдуть, набивати нема коли
	b.loaded = maxi(0, b.loaded - b.rank_count())
	b.fired = 0
	war.skirmish._spend(b)
	b.fire_t = 6.0


## Наскільки гірше цілиться вершник: на ходу й назад через круп.
func wobble(b) -> float:
	if not b.pistol:
		return 1.0
	if b.back_shot:
		return BACKWARD
	return SHAKY if b.f.pace > 2.0 and b.f.md()["fire"] != "dash" else 1.0


## Куди їде загін із наказом стріляти: [місце, за скільки метрів спинитись, куди дивитись]. Сам перемикає «до ворога», «геть» і «набиваємо».
func lead(f, goal: Vector2, stop: float) -> Array:
	var b = f.blocks[0]
	var q = f.tpart if f.tpart != null else f.target.blocks[0]
	var to: Vector2 = (goal - f.c).normalized()
	var got := ready(b)
	var far: float = war.fire._range(b)
	if f.rd == "":
		f.rd = "in" if got > 0 else "out"
		f.rd_to = Vector2.INF
	f.rd_slow = false
	match f.rd:
		"in":
			if got <= 0 and not f.engaged:
				f.rd = "out"
				f.rd_to = Vector2.INF
				f.rd_t = war.t
		"out":
			if f.rd_to != Vector2.INF and (f.c.distance_to(f.rd_to) < 6.0 or war.t - f.rd_t > 14.0):
				f.rd = "load"
		"load":
			if got >= mini(full(b), (1 if b.carbine else 2) * b.rank_count()):      # легкі вертаються, щойно набили по одному: наліт за нальотом
				f.rd = "in"
			elif f.target.order == "attack" and f.target.target == f and war.fire._edge(b, q) < far * 0.8 and got >= b.rank_count():
				f.rd = "in"          # самі прийшли: стріляємо, що набито
	if f.rd == "in":
		# караколь під'їздить ступою: кожен наступний ряд стріляє вже ближче
		f.rd_slow = not b.carbine and war.fire._edge(b, q) < far * 0.95
		f.run = b.carbine and f.c.distance_to(goal) > stop - 4.0
		return [goal, stop, Vector2.ZERO]
	if f.rd == "out":
		if f.rd_to == Vector2.INF:
			f.rd_side = -f.rd_side
			var away: Vector2 = (f.c - q.c).normalized().rotated(0.45 * f.rd_side)
			var out: float = (AWAY_SHOT if f.target.has_shot() else AWAY) + f.target.body
			var p: Vector2 = q.c + away * out
			if absf(p.x) > 275.0 or absf(p.y) > 275.0:
				p = war.skirmish._slip(f.c, away, q.c)
			f.rd_to = war.soil.dry(f, p.clamp(Vector2(-280, -280), Vector2(280, 280)))
			f.rd_t = war.t
		f.run = true
		return [f.rd_to, 3.0, Vector2.ZERO]
	f.run = false
	return [f.c, INF, to]


# ---------- Драгуни ----------

const MOUNT := 5.0             # скільки секунд сідають чи злазять
const LED_BACK := 15.0         # де чекають коні

## Опис роду має дві частини: «cav» і «foot». На полі завжди лише одна, друга порожня чекає черги.
func saddle(f) -> void:
	if not bool(f.def.get("mount", false)) or f.blocks.size() != 2:
		return
	var on_foot: bool = f.mode == "foot"
	var a = f.blocks[1 if on_foot else 0]
	f.spare = f.blocks[0 if on_foot else 1]
	f.spare.n = 0
	f.blocks = [a]
	f.orig = [a]
	f.n0 = a.n0
	f.set_mode(f.mode, false, true)
	a.snap()


## Коні спішених: окрема частина без сили, стоїть за спинами.
func muster_led() -> void:
	for f in war.forms:
		if f.spare == null:
			continue
		var h = f.blocks[0]
		var s = h.get_script().new()
		s.staff = "led"
		s.host = h
		s.look = "led"
		s.setup(f, {"id": "led", "role": "cav", "n": h.n0, "pistol": false})
		s.set_layout({"x": 0, "y": 0, "cols": 27})
		f.ponies = s
		war.crew.staff.append(s)
		s.n = h.n if h.role != "cav" else 0
		_lead_ponies(f, false)
		s.snap_here()


func on_horse(f) -> bool:
	return f.blocks[0].role == "cav"


## Наказ сісти чи злізти. Робиться не вмить: підводять коней, і весь цей час загін беззбройний.
func order_swap(f, m: String) -> void:
	if f.engaged:
		war.refuse(f, "у сутичці не сядеш і не злізеш")
		return
	f.swap_to = m
	f.swap_t = war.t + MOUNT
	_stash(f)
	f.order = "idle"
	f.target = null
	f.run = false
	f.dest = f.c
	f.path = []
	war.tell(f, "%s: %s" % [f.name, "злазять із коней" if m == "foot" else "підводять коней"])


## Запам'ятати наказ, з яким їх застала пересадка.
func _stash(f) -> void:
	if f.order == "move":
		f.swap_then = ["move", f.dest, f.dest_face, f.run, f.path.duplicate()]
	elif f.order == "attack" and f.target != null:
		f.swap_then = ["attack", f.target, f.close_in]


func _resume(f) -> void:
	var q: Array = f.swap_then
	f.swap_then = []
	if q.is_empty() or not f.active():
		return
	if q[0] == "move":
		war.order_move(f, q[1], q[2], q[3])
		f.path = q[4]
	elif q[1].active():
		war.order_attack(f, q[1], q[2])


func _swap(f) -> void:
	var a = f.blocks[0]
	var b = f.spare
	b.n = 0
	b.c = a.c
	b.face = a.face
	b.go = a.go
	b.drift = Vector2.ZERO
	b.off = Vector2.ZERO
	b.placed = true
	b.take(a, a.n)
	b.fire_t = 2.0
	b.crew = a.crew
	a.crew = {}
	for s in war.crew.staff:
		if s.host == a:
			s.host = b
	f.blocks = [b]
	f.orig = [b]
	f.spare = a
	f.charge_t = 0.0
	f.gallop = false
	f.evading = false
	f.set_mode(f.swap_to, false, true)
	b.reslot()
	f.swap_to = ""
	var s = f.ponies
	if b.role == "cav":
		s.n = 0
	else:
		s.n = mini(b.n, s.n0)
		for i in s.n:
			s.seeds[i] = b.seeds[i]
		s.c = f.c
		s.face = f.face
		s.rebuild()
		s.snap_here()
	war.tell(f, "%s: %s" % [f.name, "у сідлах" if b.role == "cav" else "спішились"])


func _lead_ponies(f, near: bool) -> void:
	var s = f.ponies
	s.face = f.face
	s.c = f.c if near else f.c - f.face * (f.blocks[0].hd + s.hd + LED_BACK)


func step(_dt: float) -> void:
	for f in war.forms:
		if f.spare == null or not f.active():
			if f.ponies != null and f.routed:
				f.ponies.n = 0
			continue
		if f.ponies.n > 0:
			_lead_ponies(f, f.swap_to == "ride")
		if f.swap_to == "":
			continue
		if f.engaged:
			f.swap_to = ""          # ворог уже тут: не до коней
			_resume(f)
			continue
		if f.order in ["move", "attack"]:
			_stash(f)               # спершу злізти чи сісти, а тоді виконати
			f.order = "idle"
			f.target = null
			f.path = []
			f.dest = f.c
		if war.t >= f.swap_t:
			_swap(f)
			_resume(f)


## Комп'ютер: верхи під'їжджає, пішки б'ється, а коли ворог далеко — знов у сідло. Повертає, чи вже вирішив сам.
func ride_ai(f, foe) -> bool:
	if f.swap_to != "":
		return true
	var d: float = f.c.distance_to(foe.c) - foe.body
	if on_horse(f):
		if d < 105.0 and not f.engaged:
			order_swap(f, "foot")
		elif f.stance != "hold" or d < 170.0:
			war.ai._go(f, foe.c + (f.c - foe.c).normalized() * (foe.body + 92.0), (foe.c - f.c).normalized(), d > 190.0)
		return true
	if d > 210.0 and f.stance != "hold" and not f.engaged:
		order_swap(f, "ride")
		return true
	return false

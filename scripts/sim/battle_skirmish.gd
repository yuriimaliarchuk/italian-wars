class_name WarSkirmish
extends WarSystem
## Перестрілка й набої. Окремий загін стрільців не дає підійти впритул: відбігає за своїх чи просто назад, стає й стріляє знову.
## Рукави всередині формації від піхоти ховаються за піки (це battle_react.gd). Вимикає гравець: f.skirmish = false.
## Не рятує, коли гнати нікуди, коли видихлись або коли наздогнала кіннота.


func _react_all(dt: float) -> void:
	for f in war.forms:
		if f.active() and f.think_t - dt <= 0.0:
			_evade(f)
	war.react._react_all(dt)


func lone_shooters(f) -> bool:
	return f.blocks.size() == 1 and f.blocks[0].role in ["shot", "musket"]


## Кіннота, що стріляє з сідла, теж не чекає, доки до неї добіжать. Рейтарів комп'ютер відводить сам (battle_ai), легких — і він так.
func riders(f) -> bool:
	return f.blocks.size() == 1 and f.blocks[0].pistol and (f.blocks[0].carbine or not war.ai_sides[f.side])


func _evade(f) -> void:
	var ride := riders(f)
	if not ride and not lone_shooters(f):
		return
	var b = f.blocks[0]
	if ride and not f.evading and not f.caracoles() and not (b.carbine and f.skirmish):
		return          # лава йде рубати, а без набоїв відбігати нема чого
	# доїхали, куди відскакували: погоня ще близько — їдуть далі, відстала — вертаються до вогню
	if f.evading and b.carbine and not b.contact and f.skirmish and f.order in ["idle", "hold"] and f.c.distance_to(f.dest) < 3.0:
		f.order = "move"
	if f.evading and (b.contact or not f.skirmish or f.order != "move"):
		f.evading = false        # наздогнали або прийшов новий наказ
		if b.contact and f.order == "move":
			f.order = "idle"
			f.run = false
		return
	# наказ іти, бити врукопаш чи стояти на місці важливіший
	# щойно рубались — уже не відбігти: інакше щопівсекунди то тікають, то стають
	if not f.skirmish or b.contact or (not f.evading and (f.break_t > 0.0 or f.order == "move" or (f.order == "attack" and f.close_in) or (f.order == "hold" and not war.ai_sides[f.side]))):
		return
	var k := 2.2 if f.evading else 1.0
	var away := Vector2.ZERO
	var foe = null
	var near := INF
	for o in war.forms:
		if o.side == f.side or not o.active() or o.is_guns() or o.engaged or lone_shooters(o) and not (o.order == "attack" and o.close_in):
			continue
		if war.fort.on and war.fort.between(o.c, b.c):
			continue          # між нами мур: хай собі йдуть
		if o.is_cav() and war.in_forest(b.c) and not ride:
			continue          # між деревами коні не страшні: стоять і стріляють
		var lim: float = float(war.B["EVADE_HORSE"] if o.is_cav() else war.B["EVADE_FOOT"]) * k
		if b.carbine:
			if o.caracoles() and not o.close_in:
				continue          # такий самий стрілець верхи: перестрілюються, а не ганяють одне одного
			if o.is_cav() and o.order == "attack" and o.target == f:
				lim *= 0.55 if b.dart and war.riders.ready(b) > 0 else 1.7 if war.riders.ready(b) < b.rank_count() else 1.1          # скачуть просто на нас: рушати треба завчасу, та заряджені спершу стріляють
		if o.c.distance_to(b.c) > lim + o.radius + f.radius:
			continue
		var g := INF
		for e in o.blocks:
			if e.n > 0 and (not e.is_shooter() or o.close_in):
				g = minf(g, war.ai._gap(e, b.c))
		var u: Vector2 = (b.c - o.c).normalized()
		# караколь сама під'їжджає впритул: відскакує не від тих, хто стоїть, а від тих, хто йде на неї
		if ride and not f.evading and (o.moved < 0.3 or o.face.dot(u) < 0.4):
			continue
		g -= b.hw * absf(u.cross(b.face)) + b.hd * absf(u.dot(b.face))
		if g > lim or (not f.evading and g > 10.0 and (o.moved < 0.3 or o.face.dot(u) < 0.4)):
			continue
		away += u / maxf(4.0, g)
		if g < near:
			near = g
			foe = o
	if foe == null:
		if f.evading:
			_resume(f)
		return
	away = away.normalized()
	var to: Vector2 = b.c + away * (60.0 if ride else 45.0)
	# свої піки поруч — за них
	var best := 130.0
	for o in war.forms:
		if ride or o.side != f.side or o == f or not o.active() or not o.blocks.any(func(x): return x.role == "pike" and x.n > 0):
			continue
		var back: Vector2 = o.c + (o.c - foe.c).normalized() * (o.radius + b.hd + 8.0)
		var d: float = back.distance_to(b.c)
		if d < best and (back - b.c).normalized().dot(away) > 0.1 and d > 4.0:
			best = d
			to = back
	to = to.clamp(Vector2(-280, -280), Vector2(280, 280))
	if b.carbine and to.distance_to(b.c) < 40.0:
		to = _slip(b.c, away, foe.c)
	if to.distance_to(b.c) < 8.0 or b.carbine and not f.evading and (to.distance_to(b.c) < 25.0 or war.t - f.evade_t < 5.0 and near > 25.0 and foe.target != f):
		if f.evading:
			_resume(f)
		return
	if not f.evading:
		f.evading = true
		f.evade_t = war.t
		f.was_target = f.target if f.order == "attack" else null
		war.tell(f, "%s: відходять від %s" % [f.name, "кінноти" if foe.is_cav() else "піхоти"])
	f.order = "move"
	f.target = null
	f.dest = to
	f.dest_face = -away
	f.run = true


## Притиснули до краю поля: легкі вершники вислизають уздовж нього, туди, де вільніше.
func _slip(c: Vector2, away: Vector2, foe: Vector2) -> Vector2:
	var best := c
	for k in [1, -1, 1.5, -1.5, 2, -2]:
		var p: Vector2 = (c + away.rotated(k * PI / 3.0) * 90.0).clamp(Vector2(-280, -280), Vector2(280, 280))
		if p.distance_to(foe) + p.distance_to(c) * 0.5 > best.distance_to(foe) + best.distance_to(c) * 0.5:
			best = p
	return best


## Відірвались: обличчям до ворога, і знову до вогню.
func _resume(f) -> void:
	# відбігають раз і подалі, а не ривками по кілька кроків
	if war.t - f.evade_t < 3.0 and f.c.distance_to(f.dest) > 4.0:
		return
	f.evading = false
	f.run = false
	f.order = "hold" if f.stance == "hold" and war.ai_sides[f.side] else "idle"
	f.dest = f.c
	if f.was_target != null and f.was_target.active() and (f.has_shot() or f.blocks[0].carbine and f.caracoles()):
		f.order = "attack"
		f.target = f.was_target
		f.close_in = false
	f.was_target = null


## Витратити набій. Скінчились — сказати про це, а окремому загонові ще й спинитись: у рукопашну без наказу не лізти.
func _spend(b) -> void:
	b.ammo -= 1
	if b.ammo > 0:
		return
	var f = b.f
	# порожній рукав міняється місцями зі свіжим, що стоїть за ним
	for x in f.blocks:
		if x != b and x.role == b.role and x.ammo > 0 and x.n > b.n / 2 and x.off.y < b.off.y - 2.0 and not x.contact and not b.contact:
			var i: String = b.id
			b.id = x.id
			x.id = i
			for y in [b, x]:
				y.set_layout(f.md()["at"][y.id], f.shape())
				y.off -= f.pivot
			break
	war.tell(f, "%s: %s" % [f.name, {"shot": "арбалетники без болтів" if b.xbow else "аркебузири без набоїв", "musket": "мушкетери без набоїв", "cav": "дротиків більше нема" if b.dart else "сагайдаки порожні" if b.xbow else "аркебузи порожні" if b.carbine else "пістолі порожні"}.get(b.role, "ядра скінчились")])
	if f.order == "attack" and not f.close_in and lone_shooters(f):
		f.order = "idle"
		f.target = null

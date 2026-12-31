class_name WarAuto
extends WarSystem
## Наказ гравця понад усе: поки загін іде чи атакує за наказом, тут не міняють ні цілі, ні місця, ні шикування.
## Без наказу, завжди: вдарити ворога, що підійшов упритул, і вернутись; стрільцям, які нікого не дістають, — повернутись до ворога.
## Самостійність (f.auto, кнопка U; спершу вимкнена) додає:
##   — кіннота летить на піки: стати їжаком чи звичайним строєм, а минеться — вернути шикування, яке було;
##   — піхота підійшла до вогневої лінії: рукави на крила, піки вперед;
##   — ворог у зоні чи суне збоку, а стріляти нікому: повернутись до нього;
##   — окремі мечники, алебарди й піки: вдарити ворога, що рубається поруч зі своїми, і вернутись на місце.
## Комп'ютер має власну голову (battle_ai.gd).

func _react_all(dt: float) -> void:
	for f in war.forms:
		if f.active() and f.think_t - dt <= 0.0 and (f.alert or f.auto) and not war.ai_sides[f.side] and not war.phase.deploying:
			_auto(f)
	war.skirmish._react_all(dt)


func _auto(f) -> void:
	if f.is_cav() and war._auto_cav(f):
		return
	if f.auto and not f.order in ["move", "attack", "give"]:
		_auto_mode(f)
	if f.evading or f.engaged or not f.order in ["idle", "hold"]:
		f.auto_turn = 0.0
		return
	if f.order == "idle" and (_auto_near(f) or f.auto and _auto_help(f)):
		return
	_auto_face(f)


## Ворог геть поруч, а наказу нема: б'ють самі й вертаються на місце. Хто «тримає місце» (H), той стоїть.
## Кіннота й полководець кидаються на гармати й стрільців, але не на піки в чоло; піхота — на те, до чого кілька кроків.
const NEAR_HORSE := 26.0
const NEAR_FOOT := 9.0

func _auto_near(f) -> bool:
	if f.engaged or f.is_guns() or f.evading or f.morale < f.morale0 * 0.45 or f.fatigue > 85.0 or f.gather_t > 0.0 or not f.again.is_empty():
		return false
	var cav: bool = f.is_cav()
	if not cav and f.core_role() == "":
		return false           # самі стрільці врукопаш не лізуть
	var lim: float = NEAR_HORSE if cav else NEAR_FOOT
	var best = null
	var bs := INF
	for o in war.forms:
		if o.side == f.side or not o.active() or not war.known(o) or o.c.distance_to(f.c) > o.radius + f.radius + lim:
			continue
		if not cav and (o.is_cav() or f.blocks.any(func(b): return b.allround)):
			continue           # піхота кінноту зустрічає стоячи, з їжака не вибігає
		if cav and o.blocks.any(func(b): return b.role == "pike" and b.n > 20 and b.order > 0.45):
			continue           # рукави під живими піками: туди лише за наказом
		if f.is_gen and not o.is_guns() and (not lone(o) or o.men() > f.men() * 6):
			continue           # полководець береже себе: гармати й самотні стрільці, а не ціла баталія
		for e in o.blocks:
			if e.n == 0:
				continue
			var u: Vector2 = (f.c - e.c).normalized()
			var d: float = war.ai._gap(e, f.c) - f.blocks[0].hw * absf(u.cross(f.face)) - f.blocks[0].hd * absf(u.dot(f.face))
			if d > lim or cav and (e.role == "halberd" or e.allround):
				continue
			var s: float = d - (30.0 if e.role in ["gun", "lightgun"] else (15.0 if e.is_shooter() else 0.0))
			if s < bs:
				bs = s
				best = e
	if best != null:
		var home: Array = f.auto_home if not f.auto_home.is_empty() else [f.c, f.face]
		war.order_attack(f, best.f, true, best)
		f.auto_home = home
		war.tell(f, "%s: ворог поруч, б'ють (%s)" % [f.name, best.f.name])
		return true
	if cav and not f.auto_home.is_empty():
		var h: Array = f.auto_home
		war.order_move(f, h[0], h[1])
		return true
	return false


func lone(f) -> bool:
	return f.blocks.size() == 1 and f.blocks[0].role in ["shot", "musket"]


## Хто загрожує: найближчий ворог потрібного роду, що йде на нас. far — з якої відстані (від краю до краю) зважати.
func _threat(f, cav: bool, far: float):
	var best = null
	var bd := far
	for o in war.forms:
		if o.side == f.side or not o.active() or not war.known(o) or o.is_guns() or o.is_cav() != cav or o.core_role() == "":
			continue
		if cav and o.caracoles() and not o.close_in:
			continue
		var v: Vector2 = f.c - o.c
		var d: float = v.length() - f.body - o.body * 0.6
		if d < bd and (d < 14.0 or (o.moved > 0.3 and o.face.dot(v.normalized()) > 0.6)):
			bd = d
			best = o
	return best


func _auto_mode(f) -> void:
	if f.auto_prev != "" and f.mode != f.auto_now:
		f.auto_prev = ""          # гравець перешикував сам — так і лишаємо
	if f.core_role() != "pike" or f.blocks.size() < 2:
		return
	var k: float = (1.35 if f.auto_prev != "" else 1.0) * war.doctrine._alert(f)
	var busy: bool = f.order in ["move", "attack"]
	var m := ""
	var why := ""
	if not f.engaged and _threat(f, true, (30.0 if busy else 95.0) * k) != null:
		if f.has_mode("hedgehog") and not f.md().get("closed", false):
			m = "hedgehog"
			why = "кіннота! Піки на всі боки"
		elif not f.has_mode("hedgehog") and f.md().get("exposed", false):
			m = "battle"
			why = "кіннота! Рукави до пік"
		f.auto_t = 5.0
	elif not f.engaged and not busy and _threat(f, false, 24.0 * k) != null:
		if f.md().get("exposed", false) and f.has_mode("battle"):
			m = "battle"
			why = "ворог близько — рукави на крила"
		f.auto_t = 5.0
	if m != "" and m != f.mode:
		if f.auto_prev == "":
			f.auto_prev = f.mode
		f.auto_now = m
		f.set_mode(m)
		war.tell(f, "%s: %s" % [f.name, why])
		return
	if f.auto_prev != "" and not f.engaged:
		f.auto_t -= war.react.THINK
		if f.auto_t <= 0.0:
			var was: String = f.auto_prev
			f.auto_prev = ""
			if f.has_mode(was):
				f.set_mode(was)


## Є кого стріляти, але всі дивляться не туди; або ворог суне збоку — повернутись до нього.
func _auto_face(f) -> void:
	if f.md().get("closed", false) or f.is_cav() or f.is_guns():
		return
	var to := Vector2.ZERO
	var foe = _threat(f, false, 45.0) if f.auto else null
	if foe != null and f.face.dot((foe.c - f.c).normalized()) < 0.64:
		to = foe.c - f.c
	elif f.fire:
		var bd := INF
		var ahead := false        # є кого стріляти й там, куди вже дивляться
		for b in f.blocks:
			if not b.role in ["shot", "musket"] or b.n == 0 or b.ammo <= 0:
				continue
			if war.t - b.last_fire < 6.0:
				f.auto_turn = 0.0
				return           # хтось уже стріляє — стоїмо, як поставлено
			for o in war.forms:
				if o.side == f.side or not o.active() or not war.known(o) or o.evading:
					continue
				for e in o.blocks:
					if e.n > 0:
						var d := war.fire._edge(b, e)
						if d >= war.fire._range(b) * 0.95:
							continue
						if f.face.dot((e.c - f.c).normalized()) >= 0.70:
							ahead = true
						elif d < bd:
							bd = d
							to = e.c - f.c
		# щойно повернулись самі, і перед очима ворог є — стріляють у нього: між двома ворогами крутились щотри секунди й не стріляли зовсім
		if ahead and war.t - f.auto_faced < 25.0:
			to = Vector2.ZERO
	if to == Vector2.ZERO:
		f.auto_turn = 0.0
		return
	f.auto_turn += war.react.THINK
	if f.auto_turn > 1.4 and f.face_t <= 0.0:
		f.auto_turn = 0.0
		f.auto_faced = war.t
		f.face_t = 3.0
		f.dest_face = to.normalized()
		if not war._foe_close(f):
			f.reface(to)


## Окремий загін рукопашників помагає своїм, що б'ються поруч.
func _auto_help(f) -> bool:
	if f.blocks.size() != 1 or not f.blocks[0].role in ["sword", "halberd", "pike"]:
		return false
	var best = null
	var bd := 26.0
	for o in war.forms:
		if o.side == f.side or not o.active() or not war.known(o) or o.is_cav():
			continue
		for e in o.blocks:
			if e.n > 0 and e.contact:
				var d: float = war.ai._gap(e, f.c) - f.body * 0.5
				if d < bd:
					bd = d
					best = e
	if best != null:
		var home: Array = f.auto_home if not f.auto_home.is_empty() else [f.c, f.face]
		war.order_attack(f, best.f, true, best)
		f.auto_home = home
		war.tell(f, "%s: б'ють загрузлого ворога" % f.name)
		return true
	if not f.auto_home.is_empty():
		var h: Array = f.auto_home
		war.order_move(f, h[0], h[1])
		return true
	return false

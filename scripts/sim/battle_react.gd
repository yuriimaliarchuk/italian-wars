class_name WarReact
extends WarSystem
## Ініціатива частин: коли формація зчепилась, рукави, мечники й вільні піки діють самі.
##   melee   — іти в рукопашну: пікам у бік, решті — в лоб;
##   post    — рубіж вогню: піки йдуть в атаку, а стрільці стали, щойно дістають, і стріляють;
##   shelter — сховатись за свої піки (стрільці від кінноти, легка гармата від будь-кого).
## Хто схований у строї (шикування з "closed": true), той лишається на місці.
## Гравець може вимкнути це для формації: f.free = false.

const THINK := 0.4
const MIND := 3.5            # рішення частини живе щонайменше стільки секунд
const SHEATHE := 5.0         # меч ховають, коли стільки секунд нікого поруч


func _react_all(dt: float) -> void:
	for f in war.forms:
		if not f.active():
			continue
		for b in f.blocks:
			if b.role in ["shot", "musket"] and b.n > 0:
				_blades(b, dt)
		f.engage_t = f.engage_t + dt if f.engaged else 0.0
		f.think_t -= dt
		if f.think_t > 0.0:
			continue
		f.think_t = THINK
		if f.blocks.size() < 2:
			# частину відокремили, коли вона стояла на рубежі: сама вона вже не «відійшла», а йде за своїм наказом
			for b in f.blocks:
				if b.react != "":
					_calm(b)
			continue
		var old: Array = f.blocks.map(func(b): return [b.react, b.foe])
		_think(f)
		for i in f.blocks.size():
			_firm(f, f.blocks[i], old[i])


func _think(f) -> void:
	_post_all(f)
	# наказано йти чи відступати з боєм — ідуть усі разом: інакше піки задкують, а рукави самі кидаються вперед, і загін рветься надвоє
	if not (f.free or f.skirmish) or f.blocks.all(f.shut) or f.order in ["move", "give"] or f.pull:
		for b in f.blocks:
			if b.react != "post":
				_calm(b)
		return
	var cav = _cav_close(f)
	for b in f.blocks:
		if f.shut(b):
			if b.react != "post":
				_calm(b)
		elif b.n > 0:
			_react(f, b, cav)


## Найближчий до нас вершник.
func _rider(b, e) -> Vector2:
	var best: Vector2 = e.c
	var bd := INF
	for i in range(0, e.n, 2):
		var d: float = b.c.distance_squared_to(e.pos[i])
		if d < bd and e.pk[i] != 10:
			bd = d
			best = e.pos[i]
	return best


## Чи зчепилась із нами кіннота, що вже не мчить.
func _bogged(f) -> bool:
	return war.contacts.any(func(ct):
		var e = ct[1] if ct[0].f == f else (ct[0] if ct[1].f == f else null)
		return e != null and e.role == "cav" and not e.f.gallop and e.f.active())


## Не передумувати щомиті: нове рішення раніше ніж за MIND секунд беруть лише з доброї причини.
func _firm(f, b, old: Array) -> void:
	if b.react == old[0]:
		return
	var foe = old[1]
	var why: bool = b.n == 0 or f.order != b.mind_order and (f.order == "move" or not war.ai_sides[f.side]) or f.shut(b) or not f.free and not f.skirmish \
		or b.contact and b.react == "melee" \
		or b.react == "shelter" and b.foe != null and "blocks" in b.foe and b.foe.gallop \
		or old[0] in ["melee", "shelter"] and (foe == null or ("blocks" in foe and not foe.active()) or ("n" in foe and (foe.n == 0 or not foe.f.active()))) \
		or old[0] == "post" and (b.contact or b.ammo <= 0)
	if war.t - b.mind_t < MIND and not why:
		b.react = old[0]
		b.foe = foe
		return
	b.mind_t = war.t
	b.mind_order = f.order


## Меч чи аркебуза. Вихопити меч — мить, сховати й узятись за аркебузу — лише коли ворог справді відійшов.
func _blades(b, dt: float) -> void:
	if b.contact or b.react == "melee":
		b.blade_t = 0.0 if b.blade else b.blade_t + dt
		if b.blade_t > 0.3:
			b.blade = true
			b.blade_t = 0.0
	elif b.blade:
		b.blade_t += dt * (0.25 if b.near else 1.0)          # ворог за кілька кроків: ще не час
		if b.blade_t > SHEATHE:
			b.blade = false
			b.blade_t = 0.0
			b.fire_t = maxf(b.fire_t, 2.0)
	else:
		b.blade_t = 0.0


const SCREEN := 2.2        # розсип перед квадратом тікає від кінноти раніше: до пік далі, та й заступати їх не можна
const TOW := 50.0          # м: далі від свого місця біля пік рукав на рубежі не лишається
const TOW_END := 25.0      # підтягнувшись настільки, стає й стріляє знову

## Наскільки рукав відстав від свого місця у строю.
func _behind(f, b) -> float:
	return b.c.distance_to(f.c + f.right() * b.off.x + f.face * b.off.y)


## Наказано атакувати: піки йдуть, доки не впруться у ворога, а стрільці стають на рубежі вогню.
## Ціль утекла із зони чи її заступили — доганяють своїх і стають знову.
func _post_all(f) -> void:
	var any := false
	var all: bool = f.order == "attack" and not f.pull and f.close_in and f.fire and f.target != null and not f.is_cav() and not f.evading
	# піки полягли — стояти на рубежі нема за ким: інакше до ворога йде порожнє місце, і він рубається з порожнечею
	if all and not f.blocks.any(func(b): return b.n > 0 and not b.role in ["shot", "musket", "lightgun"]):
		all = false
	for b in f.blocks:
		if not b.role in ["shot", "musket", "lightgun"]:
			continue
		var go: bool = all and not f.shut(b)
		b.tow = b.tow and go
		war.fire.keep_mark(b)
		if b.mark != null:
			if b.ammo <= 0:
				b.mark = null
				if b.react in ["post", "melee"]:
					_calm(b)
			elif b.contact:
				if b.react == "post":
					_calm(b)             # відбиваються, а відіб'ються — знову до цілі
			elif f.order == "move" or f.shut(b) or f.evading:
				if b.react == "post":
					_calm(b)             # на марші й у їжаку не до цілі: повернуться до неї потім
			elif b.react in ["", "post", "melee"] and b.n > 0:
				b.react = "post"
				b.post_t = war.t
				b.foe = null
			any = any or b.react == "post"
			continue
		if b.react == "post":
			# піки зайшли далеко — рубіж переносять ближче: інакше здається, що загін розгубив людей
			b.tow = go and _behind(f, b) > TOW
			if b.tow or not go or b.n == 0 or b.ammo <= 0 or b.contact or (war.t - b.last_fire > 9.0 and war.t - b.post_t > 9.0 and war.fire.find_target(b) == null):
				_calm(b)
		elif go and b.react == "" and b.n > 0 and b.ammo > 0 and not b.contact and (b.tow or not f.engaged):
			if b.tow and _behind(f, b) > TOW_END:
				continue
			b.tow = false
			var tg = war.fire.find_target(b)
			if tg != null and war.fire._edge(b, tg) < war.fire._stand_range(b) * float(war.B["POST_RANGE"]):
				b.react = "post"
				b.post = b.c
				b.post_t = war.t
				b.foe = null
				b.fire_t = minf(b.fire_t, Dice.r.randf_range(0.5, 1.5))
		any = any or b.react == "post"
	# частини розійшлись: межі формації — за справжніми місцями
	if any or f.spread:
		f.refresh_radius()
		for b in f.blocks:
			if b.n > 0 and any:
				f.radius = maxf(f.radius, f.c.distance_to(b.c) + Vector2(b.hw, b.hd).length())
	f.spread = any


func _calm(b) -> void:
	b.react = ""
	b.foe = null


func _react(f, b, cav) -> void:
	if b.role == "lightgun":
		if b.react == "post" and cav == null and not b.contact:
			return
		b.react = "shelter" if f.engaged or cav != null else ""
		b.foe = cav
		return
	var shooter: bool = b.is_shooter()
	if f.knows("shelter") and f.skirmish and shooter and cav != null and not b.contact and not f.md().get("exposed", false) and (b.react == "shelter" or war.ai._gap(cav.blocks[0], b.c) < float(war.B["SHELTER"]) * (2.6 if cav.gallop else 1.0) * (SCREEN if b.gap > 1.0 else 1.0)):
		b.react = "shelter"
		b.foe = cav
		return
	# піхота впритул: стрільці за піки, основа приймає удар
	var foot = _foot_close(f, b) if f.skirmish and shooter and not b.contact else null
	if foot != null and (f.engage_t < float(war.B["JOIN_TIME"]) * 2.0 or not f.free or _pick_foe(f, b) == null):
		b.react = "shelter"
		b.foe = foot
		return
	if b.react == "post":
		return
	if b.mark != null and b.n > 0 and f.order != "move" and not b.contact:
		b.react = "post"
		b.foe = null
		return
	if not f.free:
		_calm(b)
		return
	b.react_t = maxf(0.0, b.react_t - THINK)
	# перший удар приймає стрій; за мить решта бачить, куди бити
	# коні б'ють і відскакують: чекати нічого, загрузлого вершника стягують одразу
	var wait := float(war.B["JOIN_TIME"])
	if b.role in ["sword", "halberd"] and _bogged(f):
		wait = 0.8
	if f.engage_t < wait or b.role == "pike":
		_calm(b)
		return
	# є набої й видно ворога — стріляти, а не бігти з мечем
	if shooter and f.skirmish and f.fire and b.ammo > 0 and not b.contact and war.t - b.last_fire < 12.0:
		if foot != null:
			b.react = "shelter"
			b.foe = foot
		else:
			_calm(b)
		return
	# у гравця стрільці з набоями самі за мечі не беруться: хай і чекають, доки відкриється постріл
	if shooter and f.fire and b.ammo > 0 and not b.contact and not war.ai_sides[f.side]:
		_calm(b)
		return
	# піки тримають лінію; рішення частини живе кілька секунд, а не змінюється щомиті
	if b.react == "melee" and b.react_t > 0.0 and b.foe != null and b.foe.n > 0 and b.foe.f.active():
		return
	var foe = _pick_foe(f, b)
	if foe == null:
		_calm(b)
		return
	b.react_t = 5.0
	if b.react != "melee":
		b.react = "melee"
		if shooter:
			_last_shot(b, foe)
		war.tell(f, "%s: %s" % [f.name, {"shot": "%s взялись за мечі" % ("арбалетники" if b.xbow else "аркебузири"), "musket": "мушкетери пішли врукопаш", "sword": "мечники пірнають під піки",
			"halberd": "алебарди б'ють у бік", "pike": "вільні піки йдуть на поміч"}.get(b.role, "резерв іде в бій")])
	b.foe = foe


## Останній постріл упритул, далі — мечі.
func _last_shot(b, foe) -> void:
	if b.f.fire and b.ammo > 0 and war.t - b.last_fire > 3.0 and war.fire._edge(b, foe) >= float(war.B["MIN_RANGE"]) and war.fire._clear(b, foe):
		war.fire._volley(b, foe, range(mini(b.cols, b.n)), war.fire._edge(b, foe), 1.0)


## Ворожа частина, що йде врукопаш просто на цих стрільців.
func _foot_close(f, b):
	var lim := float(war.B["SHELTER_FOOT"]) * (1.6 if b.react == "shelter" else 1.0)
	for o in war.forms:
		if o.side == f.side or not o.active() or o.is_cav() or o.is_guns() or o.c.distance_to(b.c) > o.radius + lim:
			continue
		for e in o.blocks:
			if e.n > 0 and e.role in ["pike", "halberd", "sword"] and war.ai._gap(e, b.c) - b.hd < lim:
				return e
	return null


func _cav_close(f):
	for o in war.forms:
		if o.side == f.side or not o.active() or not o.is_cav():
			continue
		var d: Vector2 = f.c - o.c
		if d.length() < f.radius + 60.0 and (o.engaged or d.normalized().dot(o.face) > 0.5):
			return o
	return null


## Ворожа частина, до якої є сенс іти: та, що вже б'ється з нами, або та, що сама вийшла вперед.
func _pick_foe(f, b):
	var best = null
	var bs := INF
	for o in war.forms:
		if o.side == f.side or not o.active() or f.c.distance_to(o.c) > f.radius + o.radius + 8.0:
			continue
		for e in o.blocks:
			if e.n == 0 or not (e.contact or e.react == "melee"):
				continue
			if b.is_shooter() and (e.role == "cav" or e.allround):
				continue
			var s: float = b.c.distance_to(e.c)
			if e.role == "cav":
				s = b.c.distance_to(_rider(b, e))      # лава широка: рахуємо до найближчого вершника, а не до її середини
			if s > (38.0 if b.is_shooter() else 50.0):
				continue
			if e == b.foe:
				s -= 12.0
			if e.role == "pike":
				if _flank_side(b, e) == 0.0:
					continue
				if b.role in ["sword", "halberd"]:
					s -= 15.0
			if s < bs:
				bs = s
				best = e
	return best


## Довжина ворожого боку, яку вже зайняли наші (крім b).
func _taken(b, e, sd: float) -> float:
	var w := 0.0
	for x in b.f.blocks:
		if x != b and x.foe == e and x.flank == sd and x.n > 0:
			w += x.hw * 2.0 + 0.8
	return w


## З якого боку заходити: −1 ліворуч, 1 праворуч, 0 — місця нема.
func _flank_side(b, e) -> float:
	var room: float = e.hd * 2.0 + 14.0
	var near := 1.0 if (b.c - e.c).dot(Vector2(-e.face.y, e.face.x)) >= 0.0 else -1.0
	if b.foe == e and b.flank != 0.0:
		near = b.flank
	for sd in [near, -near]:
		if _taken(b, e, sd) + b.hw * 2.0 <= room or _taken(b, e, sd) == 0.0:
			return sd
	return 0.0


## Куди стати й куди дивитись частині, що діє сама: [місце, обличчя].
func react_goal(b) -> Array:
	var f = b.f
	if b.react == "post":
		var look: Vector2 = f.face
		if b.mark != null:
			# указана ціль: від свого місця у строю виступають рівно настільки, щоб дістати
			var home: Vector2 = f.c + f.right() * b.off.x + f.face * b.off.y
			var to: Vector2 = (b.mark.c - home).normalized()
			return [home + to * minf(30.0, war.fire.mark_gap(b, b.mark)), (b.mark.c - b.c).normalized()]
		if b.target != null and b.target.n > 0:
			look = (b.target.c - b.c).normalized()
		return [b.post, look]
	if b.react == "shelter":
		var pike = null
		for x in f.blocks:
			if x.role == "pike" and x.n > 0 and (pike == null or b.c.distance_squared_to(x.c) < b.c.distance_squared_to(pike.c)):
				pike = x
		if pike == null:
			return []
		var pikes: Array = f.blocks.filter(func(x): return x.role == "pike" and x.n > 0)
		if pikes.size() == 1 and b.foe != null and not "blocks" in b.foe and b.is_shooter() and b.role != "lightgun":
			# від піхоти — уступом: назад і вбік від пік, щоб бити повз своїх
			var ax: Vector2 = (b.foe.c - pike.c).normalized()
			if ax.dot(f.face) < 0.5:
				ax = f.face
			var rt2 := Vector2(-ax.y, ax.x)
			var sd2 := 1.0 if b.off.x >= 0.0 else -1.0
			var out: float = pike.hw + 2.0 + b.hw
			for x in f.blocks:
				if x == b:
					break
				if x.is_shooter() and x.n > 0 and (x.off.x >= 0.0) == (b.off.x >= 0.0):
					out += x.hw * 2.0 + 1.0
			var at: Vector2 = pike.c + rt2 * sd2 * out - ax * (b.hd + 6.0)
			return [at, (b.foe.c - at).normalized()]
		var away: Vector2 = (pike.c - b.foe.c).normalized() if b.foe != null else -f.face
		# по обидва боки від осі, щоб рукави не лізли один на одного
		var side: Vector2 = away.orthogonal() * signf((b.off.x + 0.01)) * (b.hw + 0.5 if b.role != "lightgun" else 0.0)
		if side.dot(f.right() * b.off.x) < 0.0:
			side = -side
		var back: float = 0.0 if b.off.y >= -1.0 else b.hd * 2.0 + 0.5
		return [pike.c + away * (maxf(pike.hd, pike.hw * 0.8) + b.hd + 1.5 + back) + side, f.face]
	var e = b.foe
	if e == null or e.n == 0:
		return []
	if e.role == "pike":
		var rt := Vector2(-e.face.y, e.face.x)
		var sd := _flank_side(b, e)
		if sd == 0.0:
			return []
		b.flank = sd
		var used := 0.0
		for x in f.blocks:
			if x == b:
				break
			if x.foe == e and x.flank == sd and x.n > 0:
				used += x.hw * 2.0 + 0.8
		return [e.c + rt * sd * (e.hw + b.hd + 0.8) + e.face * (e.hd - b.hw - used), -rt * sd]
	b.flank = 0.0
	if e.role == "cav":
		# до тих вершників, що ближче, а не в середину лави; далеко від своїх не біжать
		var p := _rider(b, e)
		if p.distance_to(f.c) < f.radius + 22.0:
			var w: Vector2 = (b.c - p).normalized()
			return [_clear_of_pikes(b, p + w * (b.hd * 0.5 + 0.8), -w), -w]
	var u: Vector2 = (b.c - e.c).normalized()
	var ext: float = e.hw * absf(u.dot(Vector2(-e.face.y, e.face.x))) + e.hd * absf(u.dot(e.face))
	return [e.c + u * (minf(ext, e.hw + e.hd) + b.hd + 0.8), -u]


## Місце для бою не може бути посеред власних пік: тоді стають під найближчим їхнім боком, а до ворога дотягуються ті, кому зручно.
func _clear_of_pikes(b, at: Vector2, look: Vector2) -> Vector2:
	var rt := Vector2(-look.y, look.x)
	for x in b.f.blocks:
		if x == b or x.role != "pike" or x.n == 0:
			continue
		var xr := Vector2(-x.face.y, x.face.x)
		# півширини нашої частини, якщо дивитись уздовж пік
		var ex: float = x.hw + b.hw * absf(rt.dot(xr)) + b.hd * absf(look.dot(xr)) + 0.4
		var ey: float = x.hd + b.hw * absf(rt.dot(x.face)) + b.hd * absf(look.dot(x.face)) + 0.4
		var d := Vector2((at - x.c).dot(xr), (at - x.c).dot(x.face))
		if absf(d.x) >= ex or absf(d.y) >= ey:
			continue
		var me := Vector2((b.c - x.c).dot(xr), (b.c - x.c).dot(x.face))
		var best := d
		var least := INF
		for q: Vector2 in [Vector2(ex, d.y), Vector2(-ex, d.y), Vector2(d.x, ey), Vector2(d.x, -ey)]:
			var l := q.distance_to(d) + q.distance_to(me) * 0.7
			if l < least:
				least = l
				best = q
		at = x.c + xr * best.x + x.face * best.y
	return at
